class_name SinkHole
extends Node3D
## The Burrower's sinkhole (AbSinkhole): a funnel of running sand that takes back every step, dash and jump away from its middle and
## draws you in besides. Only the rope is stronger: while it reels or swings you, the sand has no hold.

const REACH := 5.5
const PULL := Vector2(3.0, 1.0)   # m/s inward, near the middle and at the edge
const LET_GO := 0.35              # s after the rope before the sand has you again
const HIGH := 2.6                 # feet this far over it are clear of it: no jump gets there

const SHADER := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform vec3 dust : source_color = vec3(0.78, 0.67, 0.5);
uniform float open = 0.0;
uniform float run = 0.0;          // how far the sand has run
uniform sampler2D grain : filter_nearest, repeat_enable;
varying vec2 at;
float rim(float q) { return 0.3 * smoothstep(1.0, 0.86, q) * smoothstep(0.1, 0.86, q); }
void vertex() {
	at = VERTEX.xz;
	float q = length(at);
	float a = atan(at.y, at.x);
	float wob = 1.0 + 0.05 * sin(a * 3.0 + 1.0) + 0.04 * sin(a * 7.0);
	float arm = sin(a * 5.0 + log(q + 0.05) * 7.0 + run * 2.0);
	VERTEX.y = (rim(q) + 0.05 * arm * q * smoothstep(1.0, 0.8, q)) * open + 0.03 - 0.06 * step(0.99, q);
	VERTEX.xz *= wob * mix(0.25, 1.0, open);
}
void fragment() {
	float q = length(at);
	float a = atan(at.y, at.x);
	float turns = a / 6.28318;
	float lq = log(q + 0.05);
	float arm = sin(a * 5.0 + lq * 7.0 + run * 2.0);
	float fine = sin(a * 11.0 + lq * 16.0 + run * 5.0);
	float g = texture(grain, vec2(turns * 6.0 + lq * 0.9 + run * 0.12, lq * 1.4 + run * 0.35)).r;
	float shade = 0.34 + 0.12 * g + 0.15 * floor(arm * 2.0 + 0.5) / 2.0 + 0.05 * step(0.4, fine);
	vec3 c = dust * shade;
	c = mix(vec3(0.05, 0.035, 0.03), c, smoothstep(0.08, 0.5, q + (g - 0.5) * 0.06));     // down into the dark
	ALBEDO = c;
	ALPHA = open * 1.6 - smoothstep(0.86, 1.0, q) * 1.5 + (g - 0.5) * 0.7 + 0.5;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
"""
static var _shader: Shader

var pulling := false
var _open := 0.0
var _want := 1.0
var _run := 0.0
var _free := 0.0
var _grit := 0.0
var _mat: ShaderMaterial
var _dust := Color(0.78, 0.67, 0.5)


static func skin() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	return m


static func make(where: Node, at: Vector3, dust: Color) -> SinkHole:
	var h := SinkHole.new()
	h._dust = dust
	where.add_child(h)
	h.global_position = at
	return h


func _ready() -> void:
	_mat = skin()
	_mat.set_shader_parameter("dust", _dust)
	_mat.set_shader_parameter("grain", SandHeap.grain())
	var mi := MeshInstance3D.new()
	mi.mesh = _disc()
	mi.material_override = _mat
	mi.scale = Vector3(REACH, 1.0, REACH)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1.2, -0.2, -1.2), Vector3(2.4, 1.0, 2.4))
	add_child(mi)


func close() -> void:
	pulling = false
	_want = 0.0


func _process(delta: float) -> void:
	_open = move_toward(_open, _want, delta * 1.8)
	if _open <= 0.0 and _want <= 0.0:
		queue_free()
		return
	_run += delta * (2.4 if pulling else 1.0)
	_mat.set_shader_parameter("open", _open)
	_mat.set_shader_parameter("run", _run)
	_grit -= delta
	if _grit <= 0.0 and _want > 0.0:
		_grit = 0.12
		var a := randf() * TAU
		var off := Vector3(cos(a), 0.0, sin(a)) * REACH * randf_range(0.5, 0.9)
		FX.debris(get_parent(), global_position + off + Vector3.UP * 0.3, SandWave.DUST, 3, 1.5, 0.08, -9.0, 0.5)


func _physics_process(delta: float) -> void:
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null:
		return
	_free = LET_GO if p.on_rope() else _free - delta
	var off := p.global_position - global_position
	var feet := off.y - Player.FEET
	off.y = 0.0
	var r := off.length()
	if not pulling or not p.alive or _free > 0.0 or r > REACH or r < 0.05 or feet > HIGH or feet < -1.0:
		p.undertow = Vector3.ZERO
		return
	var out := off / r
	var flee := maxf(0.0, p.velocity.dot(out))
	var speed := lerpf(PULL.x, PULL.y, r / REACH) * smoothstep(0.0, 1.0, r)
	p.undertow = -out * (flee + speed)


func _exit_tree() -> void:
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p:
		p.undertow = Vector3.ZERO


static func _disc() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEG := 56
	const RINGS := 18
	for r in RINGS + 1:
		for s in SEG:
			var a := TAU * s / SEG
			var q := maxf(float(r) / RINGS, 0.001)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a) * q, 0.0, sin(a) * q))
	for r in RINGS:
		for s in SEG:
			var a := r * SEG + s
			var b := r * SEG + (s + 1) % SEG
			for i: int in [a, a + SEG, b, b, a + SEG, b + SEG]:
				st.add_index(i)
	return st.commit()
