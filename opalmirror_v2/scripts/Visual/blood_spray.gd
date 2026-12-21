extends Node2D
class_name BloodSpray
## Hit-confirm blood for melee hits.
##
## The droplets are simulated in the 3D world (they arc, fall, and splat on the floor
## under the enemy), but drawn on the HUD's full-resolution overlay (group
## "WorldTextLayer"), like ReadableLabel, so they stay smooth and detailed while the
## world itself renders at low resolution. Each droplet is stretched along its on-screen
## motion, so fast ones read as streaks.
##
## One spray = a white-hot contact flash (2-3 frames), a puff of mist, a fan of
## droplets thrown along the swing, and splats where they land.
##
## Splats are real 3D quads lying on whatever a drop flies into (one MultiMesh per spray, in the level; a ray
## along each drop's step finds it): the floor, steps, a ledge below, walls and pillars, so they sit on the
## real ground under a flying enemy and are hidden by whatever stands in front of them. Drops in flight are
## skipped while something solid is between them and the camera (Drayton, Dec 20 2026: blood splatters
## seemed to float above the ground; splats were flat ellipses on the overlay at the enemy's own height,
## drawn over everything, and drops flew on through pillars).

const GRAVITY := 11.0
const DRAG := 1.6
const SPLAT_LIFE := 1.4

static var _drop_tex: Texture2D
static var _mist_tex: Texture2D

var _cam: Camera3D
var _drops: Array = []
var _mists: Array = []
var _flash_pos := Vector3.ZERO
var _flash_dir := Vector3.ZERO
var _flash_t := 0.0
var _floor_y := 0.0
var _color := Color.RED
var _sparks := false             # the same system thrown as hot sparks (weapon glancing off stone)
var _space: PhysicsDirectSpaceState3D
var _world: Node                 # where the splats go (the level)
var _splats: MultiMeshInstance3D

static var _splat_mesh: PlaneMesh
const SPLAT_LIFT := 0.008        # m off the floor along its normal (no z-fighting)
var _spattered := false          # the patter of drops landing plays once, at the first one


## pos: contact point. dir: where the blood flies (world). power: ~1 for a normal hit.
## floor_y: height droplets land at (the enemy's feet). flash: false skips the white contact
## flash (melee hits draw a HitSlash there instead).
static func spawn(from: Node3D, pos: Vector3, dir: Vector3, power: float, color: Color, floor_y: float,
		flash: bool = true) -> void:
	if not from.is_inside_tree():
		return
	var layer := from.get_tree().get_first_node_in_group("WorldTextLayer") as Control
	var cam := from.get_viewport().get_camera_3d()
	if layer == null or cam == null:
		return
	# no blood through walls
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, pos, 1)
	if not from.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return
	var b := BloodSpray.new()
	b._space = from.get_world_3d().direct_space_state
	b._world = from.get_parent() if from.get_parent() is Node3D else from
	# land on the real floor under the hit (a flying enemy's origin hangs in the air), else its feet
	var down := PhysicsRayQueryParameters3D.create(pos, pos + Vector3.DOWN * 40.0, 1)
	var under := b._space.intersect_ray(down)
	b._setup(cam, pos, dir, power, color, under.position.y if not under.is_empty() else floor_y)
	if not flash:
		b._flash_t = 0.0
	layer.add_child(b)
	layer.move_child(b, 0)                       # under damage numbers


## Sparks off a wall: short-lived hot streaks, no mist, no splats. `normal` = the wall's.
static func sparks(from: Node3D, pos: Vector3, normal: Vector3, along: Vector3, power: float = 1.0) -> void:
	if not from.is_inside_tree():
		return
	var layer := from.get_tree().get_first_node_in_group("WorldTextLayer") as Control
	var cam := from.get_viewport().get_camera_3d()
	if layer == null or cam == null:
		return
	var b := BloodSpray.new()
	b._sparks = true
	b._setup_sparks(cam, pos, normal, along, power)
	layer.add_child(b)
	layer.move_child(b, 0)


func _setup_sparks(cam: Camera3D, pos: Vector3, normal: Vector3, along: Vector3, power: float) -> void:
	_cam = cam
	_floor_y = -INF
	_color = Color(1.0, 0.78, 0.4)
	_make_textures()
	process_mode = Node.PROCESS_MODE_PAUSABLE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add
	_flash_pos = pos
	_flash_dir = (along - normal * along.dot(normal)).normalized()
	_flash_t = 0.05
	for i in int(14 * power) + randi_range(0, 4):
		var v := normal * randf_range(1.0, 3.0) - along * randf_range(0.5, 3.5)
		v += Vector3(randf_range(-1, 1), randf_range(-0.2, 1.4), randf_range(-1, 1)) * 1.6
		_drops.append({"p": pos, "v": v, "r": randf_range(0.004, 0.009), "age": 0.0,
			"life": randf_range(0.12, 0.3), "shade": randf_range(0.85, 1.2), "landed": false})


func _setup(cam: Camera3D, pos: Vector3, dir: Vector3, power: float, color: Color, floor_y: float) -> void:
	_cam = cam
	_floor_y = floor_y
	_color = color
	_make_textures()
	process_mode = Node.PROCESS_MODE_PAUSABLE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_flash_pos = pos
	_flash_dir = dir
	_flash_t = 0.05
	var p := clampf(power, 0.4, 2.5)
	var side := dir.cross(Vector3.UP).normalized()
	var n := int(22.0 * p) + randi_range(0, 6)
	for i in n:
		var big := randf() < 0.18
		var speed := randf_range(1.6, 4.6) * pow(p, 0.35)
		var v := dir * speed
		v += side * randf_range(-1.3, 1.3) + Vector3.UP * randf_range(0.2, 1.8)
		v += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.6
		_drops.append({
			"p": pos + Vector3(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05), randf_range(-0.05, 0.05)),
			"v": v,
			"r": randf_range(0.045, 0.07) if big else randf_range(0.014, 0.035),
			"age": 0.0,
			"life": 2.0,                         # until it lands (from a flying enemy it has further to fall)
			"shade": randf_range(0.7, 1.25),
			"landed": false,
			"seen": true,
		})
	for i in 3 + int(p):
		_mists.append({
			"p": pos + dir * randf_range(0.0, 0.15) + Vector3(randf_range(-0.06, 0.06), randf_range(-0.05, 0.08), randf_range(-0.06, 0.06)),
			"v": dir * randf_range(0.4, 1.2) + Vector3.UP * 0.15,
			"age": 0.0,
			"life": randf_range(0.18, 0.3),
			"r": randf_range(0.09, 0.15) * p,
		})


func _process(delta: float) -> void:
	if _cam == null or not is_instance_valid(_cam):
		queue_free()
		return
	_flash_t -= delta
	for d in _drops:
		d.age += delta
		if d.landed:
			continue
		var v: Vector3 = d.v
		v.y -= GRAVITY * delta
		v *= 1.0 - minf(DRAG * delta, 0.5)
		d.v = v
		var p: Vector3 = d.p + v * delta
		# whatever it flies into catches it: the floor, a step, a ledge below, a wall or pillar
		var hit := _hit_between(d.p, p) if not _sparks else {}
		if hit.is_empty():
			if p.y < _floor_y - 6.0:
				d.life = d.age                  # fell out of the world
			elif not _sparks:
				# hidden behind something on the way (the overlay itself has no depth)
				d.seen = _visible(p)
		if not hit.is_empty():
			var n: Vector3 = hit.normal
			p = hit.position + n * SPLAT_LIFT
			var along := v - n * v.dot(n)
			if along.length() < 0.05:
				along = n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.FORWARD)
			var x := along.normalized()
			# a little smeared the way it was going
			var smear := 1.0 + clampf(along.length() * 0.18, 0.0, 0.7)
			d.basis = Basis(x, n, x.cross(n)).rotated(n, randf_range(-0.3, 0.3)) \
					* Basis.from_scale(Vector3(smear, 1.0, 1.0))
			d.landed = true
			d.age = 0.0
			d.life = SPLAT_LIFE * randf_range(0.7, 1.2)
			d.r *= randf_range(1.4, 2.0)          # it spreads as it hits
			if not _spattered and not _sparks:
				_spattered = true
				Sfx.play_at("spatter", p)
		d.p = p
	_drops = _drops.filter(func(d): return d.age < d.life)
	_update_splats()
	for m in _mists:
		m.age += delta
		m.p += m.v * delta
	_mists = _mists.filter(func(m): return m.age < m.life)
	if _drops.is_empty() and _mists.is_empty() and _flash_t <= 0.0:
		queue_free()
		return
	queue_redraw()


func _hit_between(a: Vector3, b: Vector3) -> Dictionary:
	if _space == null:
		return {}
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))


func _visible(p: Vector3) -> bool:
	if _space == null or not is_instance_valid(_cam):
		return true
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(_cam.global_position, p, 1)).is_empty()


## Landed drops as flat quads on the floor, spreading as they hit, then fading.
func _update_splats() -> void:
	var landed := _drops.filter(func(d): return d.landed)
	if landed.is_empty() and _splats == null:
		return
	if _splats == null:
		if _world == null or not is_instance_valid(_world) or not _world.is_inside_tree():
			return
		_splats = MultiMeshInstance3D.new()
		_splats.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _get_splat_mesh()
		mm.instance_count = _drops.size()
		_splats.multimesh = mm
		_world.add_child(_splats)
	var mm := _splats.multimesh
	var n := mini(landed.size(), mm.instance_count)
	for i in n:
		var d: Dictionary = landed[i]
		var k: float = d.age / d.life
		var spread := lerpf(0.55, 1.0, minf(d.age / 0.07, 1.0))
		mm.set_instance_transform(i, Transform3D((d.basis as Basis).scaled_local(Vector3.ONE * d.r * spread), d.p))
		mm.set_instance_color(i, _shade(d.shade * 0.8, 0.92 * (1.0 - k * k)))
	mm.visible_instance_count = n


static func _get_splat_mesh() -> PlaneMesh:
	if _splat_mesh:
		return _splat_mesh
	_make_textures()
	_splat_mesh = PlaneMesh.new()
	_splat_mesh.size = Vector2(2.0, 2.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _drop_tex
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.roughness = 0.25                       # wet
	mat.metallic_specular = 0.7
	_splat_mesh.material = mat
	return _splat_mesh


func _exit_tree() -> void:
	if _splats and is_instance_valid(_splats):
		_splats.queue_free()


# ---------------- drawing ----------------

## World point -> overlay pixels, plus pixels per metre at that depth. Empty if behind.
func _project(p: Vector3) -> Array:
	if _cam.is_position_behind(p):
		return []
	var sub := _cam.get_viewport().get_visible_rect().size
	var lay := get_viewport_rect().size
	var s := _cam.unproject_position(p) / sub * lay
	var depth := -(_cam.global_transform.affine_inverse() * p).z
	var focal := lay.y * 0.5 / tan(deg_to_rad(_cam.fov) * 0.5)
	return [s, focal / maxf(depth, 0.05)]


func _draw() -> void:
	# mist first, underneath
	for m in _mists:
		var pr := _project(m.p)
		if pr.is_empty():
			continue
		var k: float = m.age / m.life
		var rad: float = (m.r * (1.0 + k * 1.6)) * pr[1]
		var c := Color(_color.r * 0.9, _color.g * 0.7, _color.b * 0.7, 0.5 * (1.0 - k))
		draw_set_transform(pr[0], 0.0, Vector2.ONE)
		draw_texture_rect(_mist_tex, Rect2(-rad, -rad, rad * 2.0, rad * 2.0), false, c)
	# droplets in flight, stretched along their motion
	for d in _drops:
		if d.landed or not d.get("seen", true):
			continue
		var pr := _project(d.p)
		if pr.is_empty():
			continue
		var prev := _project(d.p - (d.v as Vector3) * 0.022)
		var rad: float = maxf(d.r * pr[1], 1.2)
		var streak := Vector2.ZERO if prev.is_empty() else (pr[0] as Vector2) - (prev[0] as Vector2)
		var stretch := clampf(streak.length() / (rad * 2.0), 1.0, 9.0 if _sparks else 4.5)
		var ang := streak.angle() if streak.length() > 0.5 else 0.0
		var k: float = d.age / d.life
		var shrink := 1.0 - k * 0.45
		var c := _shade(d.shade, 0.96)
		if _sparks:
			c = Color(1.0, 0.95, 0.8).lerp(_color, k) * Color(1, 1, 1, 1.0 - k * k)
		draw_set_transform(pr[0], ang, Vector2(stretch, 1.0) * shrink)
		draw_texture_rect(_drop_tex, Rect2(-rad, -rad, rad * 2.0, rad * 2.0), false, c)
		if rad > 3.5 and not _sparks:
			# a wet highlight on the bigger drops
			draw_set_transform(pr[0], 0.0, Vector2.ONE * shrink)
			var hr := rad * 0.28
			draw_texture_rect(_drop_tex, Rect2(-rad * 0.35 - hr, -rad * 0.4 - hr, hr * 2.0, hr * 2.0), false,
				Color(1.0, 0.85, 0.85, 0.45))
	# contact flash: a short white-hot slash across the impact, gone in a few frames
	if _flash_t > 0.0:
		var pr := _project(_flash_pos)
		var tip := _project(_flash_pos + _flash_dir * 0.3)
		if not pr.is_empty() and not tip.is_empty():
			var dir2 := ((tip[0] as Vector2) - (pr[0] as Vector2)).normalized()
			var len_px: float = (0.2 if _sparks else 0.42) * pr[1]
			var w_px: float = maxf((0.02 if _sparks else 0.035) * pr[1], 2.0)
			var a := clampf(_flash_t / 0.05, 0.0, 1.0)
			draw_set_transform(pr[0], dir2.angle(), Vector2.ONE)
			var pts := PackedVector2Array([Vector2(-len_px, 0), Vector2(0, -w_px), Vector2(len_px, 0), Vector2(0, w_px)])
			draw_colored_polygon(pts, Color(1.0, 0.96, 0.9, 0.95 * a))
			draw_set_transform(pr[0], dir2.angle() + PI * 0.5, Vector2.ONE)
			var pts2 := PackedVector2Array([Vector2(-len_px * 0.45, 0), Vector2(0, -w_px * 0.7), Vector2(len_px * 0.45, 0), Vector2(0, w_px * 0.7)])
			draw_colored_polygon(pts2, Color(1.0, 0.9, 0.8, 0.7 * a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _shade(k: float, a: float) -> Color:
	var c := _color * k
	# lighter drops lean warmer, darker ones toward near-black
	return Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0), a)


static func _make_textures() -> void:
	if _drop_tex != null:
		return
	# a drop: solid with a crisp, anti-aliased edge
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var mist := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var a := clampf((1.0 - d) / 0.08, 0.0, 1.0)
			# a touch darker toward the rim so drops have some body
			var body := lerpf(1.0, 0.72, smoothstep(0.35, 1.0, d))
			img.set_pixel(x, y, Color(body, body, body, a))
			var ma := clampf(1.0 - d, 0.0, 1.0)
			mist.set_pixel(x, y, Color(1, 1, 1, ma * ma))
	img.generate_mipmaps()
	mist.generate_mipmaps()
	_drop_tex = ImageTexture.create_from_image(img)
	_mist_tex = ImageTexture.create_from_image(mist)
