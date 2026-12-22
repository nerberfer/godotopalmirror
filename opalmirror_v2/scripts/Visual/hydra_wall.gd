extends MeshInstance3D
class_name HydraWall
## The curtain of thorns strung between the Thorn Hydra's two sweeping necks (AbHydra, blow X): creepers knotted from the low
## one on the floor to the high one over your head, so neither a jump nor a slide gets by. As it reaches you a pale blue
## slit parts right in front of you: go through there, now.

const COLS := 26
const ROWS := 7
const SHADER := """
shader_type spatial;
render_mode cull_disabled, unshaded;
uniform float grown = 1.0;
uniform float gap = 0.0;           // how far the slit has opened
uniform float gap_at = 0.5;        // where along it
varying float along;
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float strand(vec2 uv, float k, float w) {
	float x = uv.x + 0.028 * sin(uv.y * 9.0 + k * 3.1) + 0.012 * sin(uv.y * 23.0 + k);
	float c = abs(fract(x * (13.0 + k * 4.0) + uv.y * (k - 1.5) * 1.3) - 0.5);
	return 1.0 - smoothstep(w * 0.5, w, c);
}
void fragment() {
	vec2 uv = floor(UV * vec2(420.0, 64.0)) / vec2(420.0, 64.0);
	float a = strand(uv, 0.0, 0.2);
	float b = strand(uv, 1.0, 0.16);
	float c = strand(uv, 3.0, 0.13);
	float thorn = step(0.93, hash(floor(uv * vec2(130.0, 18.0)))) * step(0.3, a + b + c + 0.25);
	float on = max(max(a, b), max(c, thorn));
	vec3 col = mix(vec3(0.05, 0.075, 0.035), vec3(0.2, 0.25, 0.09), b);
	col = mix(col, vec3(0.12, 0.2, 0.15), c);
	col = mix(col, vec3(0.42, 0.13, 0.12), a * 0.75);
	col = mix(col, vec3(0.78, 0.7, 0.55), thorn);
	// creepers climb from both necks and meet
	float reach = abs(uv.y - 0.5) * 2.0;
	if (reach < 1.0 - grown * 1.02 || UV.x < 0.1) discard;
	float d = abs(uv.x - gap_at) * 12.0;
	float w = gap * (0.55 + 0.45 * sin(uv.y * 3.1416)) * (0.85 + 0.3 * hash(vec2(floor(uv.y * 24.0), 2.0)));
	if (gap > 0.01 && d < w) discard;
	float lit = gap * (1.0 - smoothstep(w, w + 0.4, d));
	if (on < 0.5 && lit < 0.55) discard;
	ALBEDO = mix(col, vec3(0.55, 0.85, 1.0), lit);
}
"""
static var _shader: Shader
var _mat: ShaderMaterial
var _im := ImmediateMesh.new()
var _falling := -1.0


func _init() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 30, 80))


static func _at(pts: PackedVector3Array, u: float) -> Vector3:
	var f := clampf(u, 0.0, 1.0) * (pts.size() - 1)
	var i := mini(int(f), pts.size() - 2)
	return pts[i].lerp(pts[i + 1], f - i)


func draw_between(lo: PackedVector3Array, hi: PackedVector3Array, grown: float, gap: float, you: Vector3) -> void:
	if lo.size() < 2 or hi.size() < 2 or not is_inside_tree():
		return
	var from := lo[0]
	global_transform = Transform3D(Basis.IDENTITY, from)      # (drawn round here: its box is what the camera culls by)
	_mat.set_shader_parameter("grown", grown)
	_mat.set_shader_parameter("gap", gap)
	if gap > 0.0:
		var best := 0.5
		var near := INF
		for i in 41:
			var u := i / 40.0
			var d := ((_at(lo, u) + _at(hi, u)) * 0.5 - you)
			d.y = 0.0
			if d.length() < near:
				near = d.length()
				best = u
		_mat.set_shader_parameter("gap_at", best)
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	for c in COLS:
		var u0 := float(c) / COLS
		var u1 := float(c + 1) / COLS
		var a0 := _at(lo, u0) - Vector3.UP * 0.35
		var a1 := _at(lo, u1) - Vector3.UP * 0.35
		var b0 := _at(hi, u0)
		var b1 := _at(hi, u1)
		for r in ROWS:
			var v0 := float(r) / ROWS
			var v1 := float(r + 1) / ROWS
			for q in [[u0, v0], [u1, v0], [u1, v1], [u0, v0], [u1, v1], [u0, v1]]:
				var a := a0 if q[0] == u0 else a1
				var b := b0 if q[0] == u0 else b1
				_im.surface_set_uv(Vector2(q[0], q[1]))
				_im.surface_add_vertex(a.lerp(b, q[1]) - from)
	_im.surface_end()


## Torn down: the creepers shrink back to the necks.
func fall() -> void:
	_falling = 0.18


func _process(delta: float) -> void:
	if _falling < 0.0:
		return
	_falling -= delta
	_mat.set_shader_parameter("grown", maxf(_falling / 0.18, 0.0))
	if _falling <= 0.0:
		queue_free()
