extends RefCounted
class_name FX
## Small one-shot visual effects, created in code so any script can spawn them.

## Particle shapes (Drayton, Dec 20 2026: no more plain squares; "mix by kind of burst"):
## STREAK  sparks, hit sprays, embers, magic pops: a tapered pixel line along its flight, bright head first.
## PUFF    dust, smoke, spores, bubbles: a soft round pixel blob that grows and fades.
## GRAIN   sand, stone, debris, clay, crystal chips: irregular little pebbles, tumbling.
const STREAK := 0
const PUFF := 1
const GRAIN := 2

static var _mats: Dictionary = {}

## Streaks lie along their flight (the particle's Y, set to its velocity by
## particle_flag_align_y) and turn about that line to face the camera. A plain
## billboard can't: FIXED_Y stands every streak upright.
const STREAK_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D tex : source_color, filter_nearest;
void vertex() {
	vec3 axis = MODEL_MATRIX[1].xyz;
	float len = max(length(axis), 1e-5);
	vec3 up = axis / len;
	vec3 mid = MODEL_MATRIX[3].xyz;
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - mid);
	vec3 c = cross(up, to_cam);
	float cl = length(c);
	vec3 side = cl > 0.001 ? c / cl : INV_VIEW_MATRIX[0].xyz;
	float wid = length(MODEL_MATRIX[0].xyz);
	vec3 world = mid + side * VERTEX.x * wid + up * VERTEX.y * len;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = COLOR.rgb * t.rgb;
	ALPHA = COLOR.a * t.a;
}
"""
static var _ramps: Dictionary = {}
static var _grow_curve: Curve


## Sparks: streaks flying out of a point (hit sparks, magic pops, embers).
static func burst(parent: Node, pos: Vector3, color: Color, amount: int = 16, speed: float = 3.0,
		size: float = 0.18, gravity: float = -6.0, lifetime: float = 0.7) -> void:
	_emit(STREAK, parent, pos, color, amount, speed, size, gravity, lifetime)


## Dust, smoke and spores: soft puffs that swell and fade.
static func puffs(parent: Node, pos: Vector3, color: Color, amount: int = 12, speed: float = 2.0,
		size: float = 0.22, gravity: float = -1.0, lifetime: float = 0.9) -> void:
	_emit(PUFF, parent, pos, color, amount, speed, size, gravity, lifetime)


## Sand, stone and debris: grains thrown out that fall.
static func debris(parent: Node, pos: Vector3, color: Color, amount: int = 16, speed: float = 3.0,
		size: float = 0.16, gravity: float = -10.0, lifetime: float = 0.8) -> void:
	_emit(GRAIN, parent, pos, color, amount, speed, size, gravity, lifetime)


static func _emit(style: int, parent: Node, pos: Vector3, color: Color, amount: int, speed: float,
		size: float, gravity: float, lifetime: float) -> void:
	var p := CPUParticles3D.new()
	shape(p, style, size)
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, gravity, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	if style == PUFF:
		p.damping_min = speed * 0.35      # they slow and hang like dust
		p.damping_max = speed * 0.7
	p.color = color
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.get_tree().create_timer(lifetime + 0.8).timeout.connect(p.queue_free)


## Gives a particle system one of the shapes above: its mesh, material, fade and, for
## puffs, the swell. `size` is the old square's size; each shape is sized to read about as big.
## A caller with its own color_ramp sets it afterwards (keep its alpha falling to 0).
static func shape(p: CPUParticles3D, style: int, size: float) -> void:
	var quad := QuadMesh.new()
	match style:
		STREAK:
			quad.size = Vector2(size * 0.45, size * 2.4)
			p.particle_flag_align_y = true
		PUFF:
			quad.size = Vector2(size * 1.3, size * 1.3)
			p.scale_amount_curve = _grow()
			p.anim_offset_min = 0.0
			p.anim_offset_max = 1.0
		GRAIN:
			quad.size = Vector2(size * 1.4, size * 1.4)
			p.angle_min = 0.0
			p.angle_max = 360.0
			p.angular_velocity_min = -360.0
			p.angular_velocity_max = 360.0
			p.anim_offset_min = 0.0
			p.anim_offset_max = 1.0
	quad.material = material(style)
	p.mesh = quad
	p.color_ramp = _ramp(style)


## The shared material for a shape (tinted by the particle colour).
static func material(style: int) -> Material:
	if _mats.has(style):
		return _mats[style]
	if style == STREAK:
		var sm := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = STREAK_SHADER
		sm.shader = sh
		sm.set_shader_parameter("tex", _tex_streak())
		_mats[style] = sm
		return sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	match style:
		PUFF:
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			mat.albedo_texture = _tex_puff()
			mat.particles_anim_h_frames = 2
			mat.particles_anim_v_frames = 1
			mat.particles_anim_loop = false
		GRAIN:
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			mat.albedo_texture = _tex_grains()
			mat.particles_anim_h_frames = 4
			mat.particles_anim_v_frames = 1
			mat.particles_anim_loop = false
	_mats[style] = mat
	return mat


## White to clear over the particle's life (multiplied with its colour).
static func _ramp(style: int) -> Gradient:
	if _ramps.has(style):
		return _ramps[style]
	var g := Gradient.new()
	var hold: float = {STREAK: 0.45, PUFF: 0.25, GRAIN: 0.75}[style]
	g.set_offset(0, 0.0)
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(hold, Color(1, 1, 1, 1))
	_ramps[style] = g
	return g


static func _grow() -> Curve:
	if _grow_curve == null:
		_grow_curve = Curve.new()
		_grow_curve.max_value = 2.0
		_grow_curve.add_point(Vector2(0.0, 0.55))
		_grow_curve.add_point(Vector2(0.4, 1.2))
		_grow_curve.add_point(Vector2(1.0, 1.6))
	return _grow_curve


## A tapered line, 3 x 14 px: a bright head with a faint glow either side, then a 1-px
## tail thinning out behind it.
static func _tex_streak() -> ImageTexture:
	var img := Image.create(3, 14, false, Image.FORMAT_RGBA8)
	for y in 14:
		for x in 3:
			var a := 0.0
			if x == 1:
				a = 1.0 if y < 3 else 0.95 - 0.85 * float(y - 3) / 10.0
			elif y <= 1:
				a = 0.3
			if a > 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## Two soft blobs, 12 x 12 px each: round-ish, lit from the top left, solid pixels (no
## dither speckle); the fade comes from the colour ramp.
static func _tex_puff() -> ImageTexture:
	var img := Image.create(24, 12, false, Image.FORMAT_RGBA8)
	var lobes := [
		[Vector2(6.0, 6.5), 4.6, Vector2(4.0, 7.8), 3.0, Vector2(8.2, 3.8), 2.8],
		[Vector2(6.0, 6.0), 4.4, Vector2(3.8, 4.2), 2.6, Vector2(8.4, 7.8), 2.8]]   # lobes on a diagonal (two on top read as a heart)
	for f in 2:
		var L: Array = lobes[f]
		for y in 12:
			for x in 12:
				var c := Vector2(x + 0.5, y + 0.5)
				var d := 9.0
				for k in 3:
					d = minf(d, c.distance_to(L[k * 2]) / float(L[k * 2 + 1]))
				if d > 1.0:
					continue
				var lit := (c.x + c.y) / 24.0           # 0 top left .. 1 bottom right
				var v := 1.0 if lit < 0.42 else (0.86 if lit < 0.62 else 0.74)
				var a := 1.0 if d < 0.8 else 0.6        # a lighter rim pixel softens the edge
				img.set_pixel(f * 12 + x, y, Color(v, v, v, a))
	return ImageTexture.create_from_image(img)


## Four irregular pebbles, 8 x 8 px each, lit from the top left with a darker edge.
static func _tex_grains() -> ImageTexture:
	var shapes := [
		["..##....", ".####...", "######..", "#######.", ".######.", "..####..", "........", "........"],
		["........", "...##...", "..####..", ".#####..", ".######.", "..####..", "...##...", "........"],
		["........", ".##.....", "####....", "#####...", ".#####..", "..###...", "........", "........"],
		["........", "....###.", "...####.", "..#####.", ".#####..", ".####...", "..##....", "........"]]
	var img := Image.create(32, 8, false, Image.FORMAT_RGBA8)
	for s in 4:
		var rows: Array = shapes[s]
		for y in 8:
			for x in 8:
				if (rows[y] as String)[x] != "#":
					continue
				var edge := x >= 7 or y >= 7 or (rows[y] as String)[x + 1] != "#" or (rows[y + 1] as String)[x] != "#"
				var lit := y == 0 or (rows[y - 1] as String)[x] != "#" or x == 0 or (rows[y] as String)[x - 1] != "#"
				var v := 0.62 if edge else (1.0 if lit else 0.84)
				img.set_pixel(s * 8 + x, y, Color(v, v, v, 1.0))
	return ImageTexture.create_from_image(img)


## Flat ring of dust kicked out along the floor.
static func dust_ring(parent: Node, pos: Vector3, radius: float = 1.5, color: Color = Color(0.75, 0.7, 0.72)) -> void:
	var p := CPUParticles3D.new()
	shape(p, PUFF, 0.3)
	p.amount = 28
	p.lifetime = 0.8
	p.one_shot = true
	p.explosiveness = 0.95      # 1.0 emits nothing in 4.8 (the ring was invisible)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius
	p.emission_ring_inner_radius = radius * 0.8
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.5
	p.gravity = Vector3(0, -3, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.1
	var grad := Gradient.new()
	grad.set_color(0, Color(color, 0.9))
	grad.set_color(1, Color(color * 0.66, 0.0))
	p.color_ramp = grad
	parent.add_child(p)
	p.global_position = pos + Vector3.UP * 0.1
	p.emitting = true
	p.get_tree().create_timer(2.0).timeout.connect(p.queue_free)


## Glowing flat circle on the floor (telegraphs, impact flashes). Returns it so the
## caller can animate it; it does not free itself.
static func floor_decal(parent: Node, pos: Vector3, tex: Texture2D, size: float, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = tex
	mat.albedo_color = color
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mat.emission_energy_multiplier = 1.5
	mat.emission_texture = tex
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	plane.material = mat
	mi.mesh = plane
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos + Vector3.UP * 0.04
	return mi


## A flat ring of pale streaks flying outward round a point (a spinning slash's reach).
static func slash_ring(parent: Node, pos: Vector3, radius: float, color: Color) -> void:
	var p := CPUParticles3D.new()
	shape(p, STREAK, 0.12)
	p.amount = 48
	p.lifetime = 0.32
	p.one_shot = true
	p.explosiveness = 0.85
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius
	p.emission_ring_inner_radius = radius * 0.55
	p.emission_ring_height = 0.05
	p.gravity = Vector3.ZERO
	p.spread = 0.0
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.0
	p.radial_accel_min = 8.0
	p.radial_accel_max = 12.0
	var fade := Gradient.new()
	fade.set_color(0, color)
	fade.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = fade
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
