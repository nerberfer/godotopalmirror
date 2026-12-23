extends MeshInstance3D
class_name Quicksand
## A pit of quicksand (Drayton, Dec 22 2026: where the Elder Burrower leaps out "can be quicksand pits that get you
## stuck", and "the burrower comes for you and tries to bite you"). The sand turns for FORMS s before it can hold
## anyone, so a jump off the leap that made it still lands you free. Then walking into it holds you
## until the Burrower comes up under you (Player.mire): the next eruption always hits (Drayton, Dec 23 2026); a dash, a slide or a jump carries you across. It holds you once, until you have left it.
signal caught

const FORMS := 1.0
const HOLD := 1.3                # s: a little past AbHunt.CAUGHT_BITE, whose eruption is what gets you out
const LIFE := 9.0
const FADE := 0.6
const GRIP := 0.72               # of its radius: the churned rim doesn't hold
const SEG := 32
const RINGS := 7

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 dust : source_color = vec3(0.78, 0.67, 0.5);
uniform float open = 0.0;         // 0..1: how far it has formed (and back, as it closes)
uniform float spin = 0.0;
uniform sampler2D grain : filter_nearest, repeat_enable;
varying vec2 at;
varying vec3 wpos;
float rim(float r) {
	return exp(-pow((r - 0.8) / 0.13, 2.0)) * 0.13;
}
void vertex() {
	at = VERTEX.xz;
	float r = length(at);
	float a = atan(at.y, at.x);
	float h = rim(r) * (1.0 + 0.35 * sin(a * 3.0 + 1.0) + 0.2 * sin(a * 7.0));
	VERTEX.y += (h + 0.012) * open;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float r = length(at);
	float a = atan(at.y, at.x);
	// wet and dark next to the dry floor, so it reads as a place not to step; arms of sand winding in to the middle, faster the closer they are
	float arm = sin(a * 4.0 + log(r + 0.08) * 7.0 + spin);
	float fine = sin(a * 9.0 + log(r + 0.08) * 15.0 + spin * 1.6);
	float in_ = 1.0 - smoothstep(0.62, 0.85, r);
	float g = texture(grain, wpos.xz * 3.0).r;
	float lit = mix(1.0, 0.2 + 0.3 * smoothstep(0.0, 0.7, r) + 0.12 * arm + 0.05 * fine, in_);
	lit = mix(lit, 0.03, (1.0 - smoothstep(0.08, 0.3, r)) * in_);
	ALBEDO = dust * floor(lit * 9.0 + g * 0.9) / 9.0;
	float edge = 0.98 + 0.05 * sin(a * 5.0) + 0.04 * sin(a * 11.0 + 2.0);
	ALPHA = (1.0 - smoothstep(edge * 0.82 * open, edge * open + 0.001, r)) + (g - 0.5) * 0.6;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
"""

static var _shader: Shader

var radius := 1.7
var player: Player
var _t := 0.0
var _spin := 0.0
var _open := 0.0
var _held := false               # it has had you, and you haven't left yet
var _closing := false
var _mat: ShaderMaterial


static func make(parent: Node, at: Vector3, r: float, dust: Color, p: Player) -> Quicksand:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var q := Quicksand.new()
	q.radius = r
	q.player = p
	q._mat = ShaderMaterial.new()
	q._mat.shader = _shader
	q._mat.set_shader_parameter("dust", dust)
	q._mat.set_shader_parameter("grain", SandHeap.grain())
	q.material_override = q._mat
	q.mesh = _disc()
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(q)
	q.global_position = at
	q.scale = Vector3(r, 1.0, r)
	return q


static func _disc() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in RINGS:
		for s in SEG:
			var c := []
			for k in [[r, s], [r, s + 1], [r + 1, s + 1], [r + 1, s]]:
				# (rings packed toward the rim, where it has a shape)
				var d := pow(float(k[0]) / RINGS, 0.6) * 1.1
				var a := TAU * float(k[1]) / SEG
				c.append(Vector3(cos(a) * d, 0.0, sin(a) * d))
			for i in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(c[i])
	st.index()
	st.generate_normals()
	return st.commit()


## The sand settles and it is gone.
func close() -> void:
	_closing = true


func holding() -> bool:
	return not _closing and _t >= FORMS


func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		close()
	_open = move_toward(_open, 0.0 if _closing else 1.0, delta / (FADE if _closing else FORMS))
	_spin += delta * (2.0 + 2.5 * float(_held))
	_mat.set_shader_parameter("open", _open)
	_mat.set_shader_parameter("spin", _spin)
	if _closing and _open <= 0.0:
		queue_free()
		return
	if not holding() or not is_instance_valid(player):
		return
	var off := player.global_position - global_position
	var inside := Vector2(off.x, off.z).length() < radius * GRIP and absf(off.y - Player.FEET) < 0.6
	if not inside:
		_held = _held and Vector2(off.x, off.z).length() < radius
	elif not _held and player.is_on_floor() and not player.dashing_or_sliding():
		_held = true
		player.mire(HOLD)
		Sfx.play_at("elder_dive", global_position, -3.0, 1.5)
		FX.puffs(get_parent(), global_position + Vector3.UP * 0.15, SandWave.DUST, 12, 1.4, 0.3)
		caught.emit()
