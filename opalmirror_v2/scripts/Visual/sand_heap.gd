extends RefCounted
class_name SandHeap
## A natural heap of sand or soil for the deaths that pour into the floor ("sand", "swallow" in EnemyModel).
## Drayton, Dec 20 2026: the old heap, a speckled hemisphere spun round, read as a circular dome; this one has
## an uneven outline with a few tongues of sand spilling further out, a lumpy, slightly lopsided top, a skirt
## that thins onto the floor, lighter crests and darker hollows, grain fixed in world space (so it doesn't
## stretch as the heap grows), and while `churn` is up, ripples running in toward the middle as the sand drains
## (instead of spinning the mesh). Unit radius and height, base at its origin.

const SEG := 36          # around
const RINGS := 9         # centre to edge

const SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec3 dust : source_color = vec3(0.78, 0.67, 0.5);
uniform float churn = 0.0;        // 0..1: ripples running inward as it drains
uniform float scatter = 0.0;      // 0..1: thins out into scattered grains, then nothing
uniform float flow = 1.0;         // 1: the ripples run in to the middle; -1: out from it
uniform sampler2D grain : filter_nearest, repeat_enable;
varying vec3 wpos;
varying float groove;
void vertex() {
	float r = length(VERTEX.xz);
	// stronger on the slopes than at the rim (which stays on the floor) or the very top
	float w = smoothstep(1.05, 0.55, r) * smoothstep(0.0, 0.25, r);
	float ripple = sin(r * 15.0 + TIME * 9.0 * flow + sin(atan(VERTEX.z, VERTEX.x) * 3.0) * 1.3);
	VERTEX.y += churn * w * 0.09 * ripple;
	VERTEX.xz *= 1.0 - churn * w * 0.04 * ripple;
	groove = churn * w * ripple;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float g = texture(grain, wpos.xz * 3.0).r;
	float g2 = texture(grain, wpos.xz * 0.9 + vec2(0.37, 0.61)).r;
	vec3 c = dust * COLOR.rgb * 0.95 * (0.86 + 0.18 * g) * (0.94 + 0.1 * g2) * (1.0 + 0.14 * groove);
	ALBEDO = c;
	// the skirt breaks up into scattered grains instead of ending in a clean edge
	ALPHA = COLOR.a + (g - 0.5) * 0.7 - scatter * 0.9;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
"""

static var _shader: Shader
static var _grain: Texture2D


static func make(dust: Color) -> MeshInstance3D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("dust", dust)
	mat.set_shader_parameter("grain", grain())
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(randi())
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Speckle for sand shaders (LiveSand and SandTrail use the same).
static func grain() -> Texture2D:
	if _grain == null:
		var img := Image.create(32, 32, false, Image.FORMAT_L8)
		for y in 32:
			for x in 32:
				img.set_pixel(x, y, Color.from_hsv(0.0, 0.0, randf()))
		_grain = ImageTexture.create_from_image(img)
	return _grain


## 1: the ripples run in as it drains (a death); -1: out, as something under it pushes up.
static func set_flow(mi: MeshInstance3D, k: float) -> void:
	(mi.material_override as ShaderMaterial).set_shader_parameter("flow", k)


## 0..1: it thins out into scattered grains and is gone.
static func set_scatter(mi: MeshInstance3D, k: float) -> void:
	(mi.material_override as ShaderMaterial).set_shader_parameter("scatter", k)


static func set_churn(mi: MeshInstance3D, k: float) -> void:
	(mi.material_override as ShaderMaterial).set_shader_parameter("churn", k)


static func _mesh(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var ph := []
	for i in 6:
		ph.append(rng.randf() * TAU)
	# tongues of sand that ran further out, lower than the heap
	var tongues := []
	for i in rng.randi_range(2, 4):
		tongues.append([rng.randf() * TAU, rng.randf_range(0.2, 0.42), rng.randf_range(0.25, 0.45)])
	# lumps on the slopes, and the peak pushed a little off centre
	var lumps := []
	for i in rng.randi_range(3, 5):
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.25, 0.7)
		lumps.append([Vector2(cos(a), sin(a)) * d, rng.randf_range(0.14, 0.26), rng.randf_range(0.06, 0.14)])
	var peak := Vector2(cos(ph[5]), sin(ph[5])) * rng.randf_range(0.08, 0.2)
	var jitter := []
	for i in SEG:
		jitter.append(rng.randf_range(-1.0, 1.0))

	var pos := PackedVector3Array()
	var col := PackedColorArray()
	pos.append(Vector3(peak.x, _height(peak, 0.0, lumps, peak), peak.y))
	col.append(Color(0.86, 0.86, 0.86, 1.0))      # shades are stored x0.8 (vertex colours clamp at 1)
	for s in SEG:
		var a := TAU * float(s) / SEG
		# the outline: a few slow waves, a little smoothed jitter, and the tongues
		var j: float = (jitter[s] * 0.5 + jitter[(s + 1) % SEG] * 0.25 + jitter[(s + SEG - 1) % SEG] * 0.25)
		var edge := 1.0 + 0.13 * sin(2.0 * a + ph[0]) + 0.08 * sin(3.0 * a + ph[1]) + 0.05 * sin(5.0 * a + ph[2]) + 0.04 * j
		var tongue := 0.0
		for t in tongues:
			var da := wrapf(a - t[0], -PI, PI)
			tongue += t[1] * exp(-pow(da / t[2], 2.0))
		edge += tongue
		for r in range(1, RINGS + 1):
			var u := float(r) / RINGS
			var xz := peak * (1.0 - u) + Vector2(cos(a), sin(a)) * edge * u
			var y := _height(xz, u, lumps, peak) * (1.0 - 0.6 * clampf(tongue / 0.3, 0.0, 1.0) * u)
			if r == RINGS:
				y = -0.015                      # the rim sinks a hair into the floor
			pos.append(Vector3(xz.x, y, xz.y))
			# crests lighter, the skirt a touch darker and damper where it meets the floor
			var shade := 1.04 + 0.08 * clampf(y, 0.0, 1.0) - 0.12 * smoothstep(0.7, 1.0, u) + 0.03 * j
			# alpha: solid inside, thinning to nothing over the outer skirt (the shader breaks it into grains)
			col.append(Color(shade * 0.8, shade * 0.8, shade * 0.8, 1.0 - smoothstep(0.72, 1.0, u)))
	var idx := PackedInt32Array()
	for s in SEG:
		var s2 := (s + 1) % SEG
		idx.append_array([0, 1 + s * RINGS, 1 + s2 * RINGS])      # clockwise from above: Godot's front face
		for r in range(RINGS - 1):
			var a0 := 1 + s * RINGS + r
			var b0 := 1 + s2 * RINGS + r
			idx.append_array([a0, b0 + 1, b0, a0, a0 + 1, b0 + 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pos.size():
		st.set_color(col[i])
		st.add_vertex(pos[i])
	for i in idx:
		st.add_index(i)
	st.generate_normals()
	return st.commit()


## Height at a point, u = 0 at the peak .. 1 at the rim: a rounded cone (sand's slope, softened at the top)
## that flattens into a thin skirt, plus lumps.
static func _height(xz: Vector2, u: float, lumps: Array, peak: Vector2) -> float:
	var cone := 1.0 - u
	var h := pow(cone, 1.35) * (1.0 - 0.18 * (1.0 - cone) * (1.0 - cone))
	h = lerpf(h, 1.0 - u * u, 0.25)                 # rounder shoulders
	h *= 1.0 - smoothstep(0.75, 1.0, u) * 0.6
	for l in lumps:
		var d := (xz - (l[0] as Vector2)).length()
		h += l[2] * exp(-pow(d / l[1], 2.0)) * (1.0 - u)
	return maxf(h, 0.0)
