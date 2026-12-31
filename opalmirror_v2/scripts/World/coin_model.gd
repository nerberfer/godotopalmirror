extends RefCounted
## The coin lying about to be picked up: a thick, hand-struck gold piece with the Opal Mirror on both faces. Mesh, pixel art and glint
## are made here once and shared by every coin (like flask_model.gd), so there is no asset to import.
## No class_name on purpose: its users preload it.

const R := 0.15                       # m
const HALF := 0.021                   # half its thickness at the rim
const SEGS := 26
const PX := 40                        # pixels across a face
const EDGE_PX := 4                    # rows under the face for the milled edge
const GOLD := ["3d1f0a", "80500f", "bf8a26", "e6b43c", "fad768", "fff3b8"]     # dark to light
const SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform sampler2D art : source_color, filter_nearest;
uniform float glow = 0.34;                  // its own light, so it reads in a dark room
void fragment() {
	vec3 c = texture(art, UV).rgb;
	ALBEDO = c;
	METALLIC = 0.25;
	ROUGHNESS = 0.38;
	SPECULAR = 0.7;
	// a glint that sweeps across the face as it turns past you
	vec3 n = normalize(NORMAL + vec3((UV.x - 0.5) * 0.55, 0.0, 0.0));
	float g = smoothstep(0.985, 0.997, dot(n, normalize(vec3(0.42, 0.0, 0.9))));
	EMISSION = c * glow + vec3(1.0, 0.86, 0.5) * g * 0.75;
}
"""

static var _mesh: ArrayMesh
static var _mat: ShaderMaterial


## A coin standing on its edge round its origin, facing +Z, outlined like everything you can pick up.
static func build() -> Node3D:
	if _mesh == null:
		_make()
	var n := Node3D.new()
	n.name = "Coin"
	var mi := MeshInstance3D.new()
	mi.name = "Gold"
	mi.mesh = _mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF       # (it turns: a shadow would redraw every light on it each frame)
	n.add_child(mi)
	Outline.apply(n, ["Gold"])
	return n


static func _make() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = SHADER
	_mat.set_shader_parameter("art", ImageTexture.create_from_image(_art()))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# rings from the middle of the front out over the rim: [radius, z]
	var rings := [[0.80, HALF * 0.55], [0.88, HALF], [0.97, HALF], [1.0, HALF * 0.6]]
	for side: float in [1.0, -1.0]:
		for i in SEGS:
			var a := TAU * i / SEGS
			var b := TAU * (i + 1) / SEGS
			_tri(st, [_at(a, 0.0, rings[0][1], side), _at(b, rings[0][0], rings[0][1], side), _at(a, rings[0][0], rings[0][1], side)], side)
			for k in rings.size() - 1:
				var p := _at(a, rings[k][0], rings[k][1], side)
				var q := _at(b, rings[k][0], rings[k][1], side)
				var r := _at(b, rings[k + 1][0], rings[k + 1][1], side)
				var s := _at(a, rings[k + 1][0], rings[k + 1][1], side)
				_tri(st, [p, q, r], side)
				_tri(st, [p, r, s], side)
	var z: float = rings[-1][1]
	for i in SEGS:
		var a := TAU * i / SEGS
		var b := TAU * (i + 1) / SEGS
		var u := Vector2(float(i % 2) * 0.5, (PX + 0.5) / float(PX + EDGE_PX))
		var v := u + Vector2(0.5, (EDGE_PX - 1.0) / (PX + EDGE_PX))
		var c := [_at(a, 1.0, z, 1.0)[0], _at(b, 1.0, z, 1.0)[0], _at(b, 1.0, z, -1.0)[0], _at(a, 1.0, z, -1.0)[0]]
		var uv := [u, Vector2(v.x, u.y), v, Vector2(u.x, v.y)]
		for k: int in [0, 2, 1, 0, 3, 2]:
			var p: Vector3 = c[k]
			st.set_normal(Vector3(p.x, p.y, 0.0).normalized())
			st.set_uv(uv[k])
			st.add_vertex(p)
	st.set_material(_mat)
	_mesh = st.commit()


## [place, uv] at angle `a`; struck by hand, so the rim isn't quite round.
static func _at(a: float, r: float, z: float, side: float) -> Array:
	var wob := 1.0 + (0.018 * sin(a * 3.0 + 0.7) + 0.012 * sin(a * 5.0 + 2.1)) * r
	var p := Vector2(sin(a), cos(a)) * r * wob
	var uv := Vector2(0.5 + p.x * side * 0.48, (0.5 - p.y * 0.48) * PX / float(PX + EDGE_PX))
	return [Vector3(p.x * R, p.y * R, z * side), uv]


## Flat-shaded, wound to be seen from outside.
static func _tri(st: SurfaceTool, c: Array, side: float) -> void:
	var n: Vector3 = (c[1][0] - c[0][0]).cross(c[2][0] - c[0][0])
	if n.z * side > 0.0:                  # (Godot's front faces go clockwise)
		c = [c[0], c[2], c[1]]
	else:
		n = -n
	for v in c:
		st.set_normal(n.normalized())
		st.set_uv(v[1])
		st.add_vertex(v[0])


## How high the relief stands at (x, y), each -1..1 with y up: the oval hand mirror.
static func _height(x: float, y: float) -> float:
	var r := Vector2(x, y).length()
	if r > 0.76:
		return 0.0
	var m := Vector2(x / 0.33, (y - 0.17) / 0.42).length()
	if m < 0.72:
		return 0.35 + 0.35 * (x + y - 0.17)                 # the glass, tilted to the light
	if m < 1.12:
		return 1.0                                          # its frame
	if absf(x) < 0.09 and y < -0.2 and y > -0.68:
		return 0.95                                         # the handle
	if Vector2(x, y + 0.66).length() < 0.15:
		return 1.0                                          # and its knob
	return 0.0


## The face, lit from its upper left and cut down to a few golds, with the edge's strip below it.
static func _art() -> Image:
	var im := Image.create_empty(PX, PX + EDGE_PX, false, Image.FORMAT_RGB8)
	var e := 2.0 / PX
	for j in PX:
		for i in PX:
			var x := (i + 0.5) * e - 1.0
			var y := 1.0 - (j + 0.5) * e
			var h := _height(x, y)
			var lit := _height(x + e * 0.7, y - e * 0.7) - _height(x - e * 0.7, y + e * 0.7)      # rising away from the light: bright
			var tone := 1.75 + h * 1.15 + lit * 1.9
			if h > 0.0 and h < 0.9 and Vector2(x / 0.33, (y - 0.17) / 0.42).length() < 0.72 and absf(x - y + 0.17) < 0.09:
				tone += 1.6                                     # a streak on the glass
			var r := Vector2(x, y).length()
			if r > 0.85:
				tone = 3.6                                      # the rim
			elif r > 0.78:
				tone = 1.0                                      # its shadow on the field
			else:
				for k in 11:                                    # light coming off the mirror: a ring of struck dots
					var a := TAU * (k - 5) / 13.0
					var d := (Vector2(x, y) - Vector2(sin(a), cos(a)) * 0.64).length()
					if d < 0.055:
						tone = 4.2
			im.set_pixel(i, j, Color(GOLD[clampi(roundi(tone), 0, GOLD.size() - 1)]))
	for j in EDGE_PX:
		for i in PX:
			im.set_pixel(i, PX + j, Color(GOLD[1] if i < PX / 2 else GOLD[3]))
	return im
