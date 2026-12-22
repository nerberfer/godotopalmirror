extends MeshInstance3D
class_name SandTrail
## The sand over something moving through it, as one piece: a steep-nosed swell travelling over the body, then a
## furrow with a bank on each side that slumps back to the floor behind it. Drayton, Dec 21 2026: how the Burrower
## looks underground needed cleaning up (it was a dome sliding over the floor, dropping separate bumps).
## One ribbon laid along the way it went. The shader raises it from how far each row is behind the nose and how
## long ago it was laid, so only the rows change here. AbBurrow and the title screen use it for tunnelling (with
## the heap that swells before it erupts), EnemyModel for the low track it leaves above ground.
##
## go() each frame while it travels, swell() while it rumbles, burst() as it breaks out, release() if it stops
## some other way. After those last two it settles by itself and frees itself.

const STEP := 0.2                # m between rows
const NOSE := 0.75               # m the swell reaches ahead of the body
const HALF := 1.0                # m from the middle to the ribbon's edge
const ACROSS := 13               # points across
const SETTLE := 2.4              # s until a stretch of furrow has slumped away
const HEAP_R := 0.85             # the heap's radius as the rumble starts (m)
const POP_TIME := 0.4

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 dust : source_color = vec3(0.78, 0.67, 0.5);
uniform float now = 0.0;
uniform float nose = 0.0;         // m along the way where the swell ends
uniform float swell = 1.0;        // the swell's height, 0..1
uniform float depth = 1.0;        // how deep the furrow is, 0..1
uniform float from_ = 0.8;        // m behind the nose the furrow opens
uniform float settle = 2.4;
uniform sampler2D grain : filter_nearest, repeat_enable;
varying vec3 wpos;
varying float rise;
varying float hollow;

float lumps(vec2 p) {             // p: metres along the way, metres across
	return sin(p.x * 4.1 + sin(p.y * 3.7) * 1.6) * 0.5 + sin(p.x * 9.3 - p.y * 7.9 + 1.0) * 0.3 + sin(p.x * 6.7 + p.y * 11.0) * 0.2;
}
// x: height, y: how much of a hollow it is
vec2 sand(float s, float x, float born) {
	float d = nose - s;
	float n = lumps(vec2(s, x));
	// the swell over the body: a steep nose, a long back; slides of sand run back over it
	float front = smoothstep(0.0, 0.5, d);
	float back = 1.0 - smoothstep(0.75, 2.3, d);
	float w = mix(0.45, 0.78, front) * (1.0 + 0.10 * n);
	float a = clamp(1.0 - (x * x) / (w * w), 0.0, 1.0);
	float top = pow(a, 1.25) * front * back * swell;
	float slides = sin(d * 11.0 - now * 13.0 + abs(x) * 5.0 + n * 1.5);
	float h = top * (0.44 + 0.06 * n + 0.022 * slides);
	// the furrow it leaves: banks each side, sunk in the middle, slumping flat
	float age = clamp((now - born) / settle, 0.0, 1.0);
	float left_ = smoothstep(from_, from_ + 1.2, d) * (1.0 - smoothstep(0.25, 1.0, age)) * smoothstep(0.0, 0.9, s) * depth;
	float at = 0.47 + 0.06 * sin(s * 3.3) + 0.16 * age;
	float bank = exp(-pow((abs(x) - at) / 0.17, 2.0));
	float mid = 1.0 - smoothstep(0.1, 0.42, abs(x));
	h += left_ * (bank * (0.17 + 0.07 * n) + 0.035 * (1.0 - smoothstep(0.5, 0.75, abs(x))));
	return vec2(h, left_ * mid);
}
void vertex() {
	float s = UV.x;
	float x = UV.y;
	float born = UV2.x;
	vec2 c = sand(s, x, born);
	float e = 0.06;
	float hs = sand(s + e, x, born).x - sand(s - e, x, born).x;
	float hx = sand(s, x + e, born).x - sand(s, x - e, born).x;
	// NORMAL holds the way the row faces; its right is across
	vec3 f = NORMAL;
	vec3 r = vec3(-f.z, 0.0, f.x);
	NORMAL = normalize(vec3(0.0, 2.0 * e, 0.0) - f * hs - r * hx);
	VERTEX.y += c.x - 0.012;
	rise = c.x;
	hollow = c.y;
	wpos = VERTEX;
}
void fragment() {
	float g = texture(grain, wpos.xz * 3.0).r;
	float g2 = texture(grain, wpos.xz * 0.9 + vec2(0.37, 0.61)).r;
	float lit = mix(0.8, 1.04, smoothstep(0.0, 0.3, rise)) * (1.0 - 0.3 * hollow);
	ALBEDO = dust * lit * (0.86 + 0.18 * g) * (0.94 + 0.1 * g2);
	// thin sand breaks up into scattered grains
	ALPHA = smoothstep(0.0, 0.06, rise) + (g - 0.5) * 0.7;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
"""

static var _shader: Shader

var _mat: ShaderMaterial
var _dust := Color.WHITE
var _rows: Array = []            # [point on the floor, facing, metres along, s it was laid]
var _at := Vector3.INF
var _way := Vector3.FORWARD
var _s := 0.0                    # metres travelled
var _now := 0.0
var _swell := 0.0
var _swell_to := 1.0
var _heap: MeshInstance3D
var _heap_r := HEAP_R
var _pop := -1.0
var _done := false


## `mound`: the swell of something under the sand; without it, only a low track.
static func make(parent: Node, dust: Color, mound: bool = true) -> SandTrail:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var t := SandTrail.new()
	t._dust = dust
	t._mat = ShaderMaterial.new()
	t._mat.shader = _shader
	t._mat.set_shader_parameter("dust", dust)
	t._mat.set_shader_parameter("grain", SandHeap.grain())
	t._mat.set_shader_parameter("settle", SETTLE)
	t._mat.set_shader_parameter("depth", 1.0 if mound else 0.7)
	t._mat.set_shader_parameter("from_", 0.8 if mound else 0.3)
	t._swell_to = 1.0 if mound else 0.0
	t.material_override = t._mat
	t.mesh = ArrayMesh.new()
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.top_level = true
	parent.add_child(t)
	return t


## The body is now at `at` (on the floor).
func go(at: Vector3) -> void:
	if _at == Vector3.INF:
		_at = at
		return
	var step := at - _at
	step.y = 0.0
	var d := step.length()
	if d < 0.0005:
		return
	_way = _way.slerp(step / d, 1.0 - exp(-d * 6.0)).normalized() if _rows.size() and _way.dot(step) > -0.9 * d else step / d
	_s += d
	_at = at
	if _rows.is_empty() or _s - float(_rows[-1][2]) >= STEP:
		_rows.append([at, _way, _s, _now])


## It has stopped below `at`: the swell gathers into a heap `radius` across that trembles harder as `k` goes 0..1.
func swell(at: Vector3, radius: float, k: float) -> void:
	if _heap == null:
		_heap = SandHeap.make(_dust)
		_heap.top_level = true
		add_child(_heap)
		SandHeap.set_flow(_heap, -1.0)                  # the sand runs off it, not in
	_swell_to = 0.0
	var ease_in := smoothstep(0.0, 0.25, k)
	_heap_r = lerpf(HEAP_R, radius, k * k * (3.0 - 2.0 * k))
	var shake := 0.035 * k * sin(_now * 60.0)
	_heap.global_position = at + Vector3(shake, -0.02, shake * 0.7)
	_heap.scale = Vector3(_heap_r, lerpf(0.05, 0.42 + 0.16 * k, ease_in) * (1.0 + 0.05 * k * sin(_now * 41.0)), _heap_r)
	SandHeap.set_churn(_heap, 0.25 + 0.75 * k)


## It broke out: the heap is thrown open and lies flat.
func burst() -> void:
	_pop = 0.0
	release()


## Nothing pushes it any more: what is left settles, then this goes.
func release() -> void:
	_swell_to = 0.0
	_done = true
	if _heap and _pop < 0.0:
		_pop = 0.0


func _process(delta: float) -> void:
	_now += delta
	_swell = move_toward(_swell, _swell_to, delta * (7.0 if _swell_to > 0.0 else 4.0))
	while _rows.size() and _now - float(_rows[0][3]) > SETTLE:
		_rows.pop_front()
	if _pop >= 0.0 and _heap:
		_pop += delta
		var u := clampf(_pop / POP_TIME, 0.0, 1.0)
		var out := 1.0 - (1.0 - u) * (1.0 - u)
		_heap.scale = Vector3(_heap_r * (1.0 + 0.3 * out), 0.58 * (1.0 - out) + 0.001, _heap_r * (1.0 + 0.3 * out))
		SandHeap.set_churn(_heap, 1.0 - u)
		SandHeap.set_scatter(_heap, u)
		if u >= 1.0:
			_heap.queue_free()
			_heap = null
	if _done and _heap == null and _swell <= 0.0 and _rows.is_empty():
		queue_free()
		return
	_mat.set_shader_parameter("now", _now)
	_mat.set_shader_parameter("nose", _s + NOSE)
	_mat.set_shader_parameter("swell", _swell)
	_rebuild()


func _rebuild() -> void:
	var am := mesh as ArrayMesh
	am.clear_surfaces()
	if _at == Vector3.INF or (_rows.is_empty() and _swell <= 0.0):
		return
	var rows := _rows.duplicate()
	if _swell > 0.0 and rows.size() < 8:              # just set off: the swell's back needs sand to stand on
		var first: Array = rows[0] if rows.size() else [_at, _way, _s, _now]
		for i in range(1, 9):
			rows.push_front([first[0] - first[1] * STEP * i, first[1], float(first[2]) - STEP * i, _now - SETTLE])
	rows.append([_at, _way, _s, _now])
	if _swell_to > 0.0 or _swell > 0.0:
		for i in range(1, 7):
			rows.append([_at + _way * NOSE * i / 6.0, _way, _s + NOSE * i / 6.0, _now])
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in rows.size():
		var row: Array = rows[j]
		var f: Vector3 = row[1]
		var side := Vector3(-f.z, 0.0, f.x)
		for i in ACROSS:
			var x := lerpf(-HALF, HALF, float(i) / (ACROSS - 1))
			pos.append((row[0] as Vector3) + side * x)
			nor.append(f)
			uv.append(Vector2(row[2], x))
			uv2.append(Vector2(row[3], 0.0))
			if j > 0 and i > 0:
				var a := (j - 1) * ACROSS + i - 1
				idx.append_array([a, a + ACROSS, a + 1, a + 1, a + ACROSS, a + ACROSS + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	custom_aabb = am.get_aabb().grow(0.6)
