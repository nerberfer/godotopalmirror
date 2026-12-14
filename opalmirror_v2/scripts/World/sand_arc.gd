extends MeshInstance3D
## The mesh stays centred on the launch point. Each angular slice stops at its first wall.
const HEIGHT := 1.7
const HALF_WIDTH := 0.095
const SPEED := 7.0
const REACH := 10.0
const HALF_ANGLE := PI / 4.0
const SLICES := 64
const START := 1.0
## Hard pixel bands across the beam, edge to core (the 3D enemy style: the Sentry's bleeding reds, dark rim).
const BLOOD := [Color(0.16, 0.03, 0.06), Color(0.16, 0.03, 0.06), Color(0.62, 0.08, 0.1), Color(0.62, 0.08, 0.1),
		Color(0.9, 0.2, 0.15), Color(1.0, 0.42, 0.28), Color(1.0, 0.72, 0.55), Color(1.0, 0.93, 0.82)]
const MIRROR := [Color(0.03, 0.12, 0.2), Color(0.03, 0.12, 0.2), Color(0.08, 0.45, 0.62), Color(0.08, 0.45, 0.62),
		Color(0.2, 0.75, 0.9), Color(0.4, 0.9, 1.0), Color(0.7, 0.97, 1.0), Color(0.92, 1.0, 1.0)]

var damage := 0.0
var source_name := ""
var shooter: Enemy:
	get:
		return _source if is_instance_valid(_source) else null
var _source: Enemy
var _moves: Array[String]
var _radius := START
var _forward := Vector3.FORWARD
var _limits := PackedFloat32Array()
var _beam := ImmediateMesh.new()
var _material := StandardMaterial3D.new()
var _passed := false
var _clipped := false
var _returning := false
var _reflector: Player
var _hits := {}

func _ready() -> void:
	mesh = _beam
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.vertex_color_use_as_albedo = true
	_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_material.albedo_texture = _bands(BLOOD)
	_limits.resize(SLICES)
	_limits.fill(REACH)
	set_physics_process(false)

func launch(e: Enemy, mult: float, moves: Array[String]) -> void:
	global_transform = Transform3D(Basis.IDENTITY, e.floor_point() + Vector3.UP * HEIGHT)
	_forward = e.direction_to_player()
	_draw_arc(1.0)
	_source = e
	source_name = e.display_name
	damage = e.attack_damage * mult
	_moves = moves
	add_to_group("EnemyShot")
	set_physics_process(true)

func _ray(fraction: float) -> Vector3:
	return _forward.rotated(Vector3.UP, (2.0 * fraction - 1.0) * HALF_ANGLE)

func _clip_walls() -> void:
	var space := get_world_3d().direct_space_state
	for i in SLICES:
		var tip := global_position + _ray((i + 0.5) / SLICES) * REACH
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, tip, 1))
		if not hit.is_empty():
			_limits[i] = global_position.distance_to(hit.position)

func _draw_arc(alpha: float) -> void:
	_beam.clear_surfaces()
	var tint := Color(1, 1, 1, alpha)
	var up := Vector3.UP * HALF_WIDTH
	var started := false
	for i in SLICES:
		if _limits[i] < _radius:
			continue
		if not started:
			_beam.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
			started = true
		var a := _ray(float(i) / SLICES) * _radius
		var b := _ray(float(i + 1) / SLICES) * _radius
		# Crossed ribbons keep the beam visible even at eye level. v runs 1 (core) to 0 (rim) across each half.
		for offset in [up, -up, a.normalized() * HALF_WIDTH, -a.normalized() * HALF_WIDTH]:
			_beam.surface_set_color(tint)
			_beam.surface_set_uv(Vector2(0.5, 1.0)); _beam.surface_add_vertex(a)
			_beam.surface_set_uv(Vector2(0.5, 1.0)); _beam.surface_add_vertex(b)
			_beam.surface_set_uv(Vector2(0.5, 0.0)); _beam.surface_add_vertex(a + offset)
			_beam.surface_set_uv(Vector2(0.5, 0.0)); _beam.surface_add_vertex(a + offset)
			_beam.surface_set_uv(Vector2(0.5, 0.0)); _beam.surface_add_vertex(b + offset)
			_beam.surface_set_uv(Vector2(0.5, 1.0)); _beam.surface_add_vertex(b)
	if started:
		_beam.surface_end()

## A 1 x n strip of the band colours, rim at v=0, core at v=1.
static func _bands(cols: Array) -> ImageTexture:
	var img := Image.create(1, cols.size(), false, Image.FORMAT_RGBA8)
	for k in cols.size():
		img.set_pixel(0, k, cols[k])
	return ImageTexture.create_from_image(img)

## Negative outside the fan or behind cover.
func _distance(pos: Vector3) -> float:
	var d := pos - global_position
	d.y = 0.0
	var angle := _forward.signed_angle_to(d, Vector3.UP)
	if absf(angle) > HALF_ANGLE:
		return -1.0
	var i := clampi(int((angle / HALF_ANGLE + 1.0) * 0.5 * SLICES), 0, SLICES - 1)
	return d.length() if d.length() <= _limits[i] else -1.0

func eta(p: Node3D) -> float:
	if _passed or _returning:
		return 99.0
	var d := _distance(p.global_position)
	return (d - _radius) / SPEED if d >= _radius else 99.0

func _physics_process(delta: float) -> void:
	if not _clipped:
		_clipped = true
		_clip_walls()
	var previous := _radius
	_radius = clampf(_radius + delta * SPEED * (-1.0 if _returning else 1.0), 0.0, REACH)
	if _returning:
		_hit_enemies(previous)
	elif not _passed:
		var p := get_tree().get_first_node_in_group("Player") as Player
		if p and p.alive:
			_cross_player(p, previous)
	if _radius <= 0.0 or (_radius >= REACH and not _returning):
		queue_free()
		return
	_draw_arc(_opacity())

func _opacity() -> float:
	return 1.0 - smoothstep(REACH - 1.5, REACH, _radius)

func _cross_player(p: Player, previous: float) -> void:
	var d := _distance(p.global_position)
	if d < 0.0 and p.melee.can_evade():
		var start := p.melee.move_origin
		var old := _distance(start)
		if old >= previous and old <= _radius and absf(start.y + HEIGHT - Player.FEET - global_position.y) <= 0.6:
			_passed = p.melee.try_evade()
		return
	if d < previous - 0.5 or d > _radius:
		return
	_passed = true
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var half := (body.shape as CapsuleShape3D).height * 0.5
	if body.global_position.y + half < global_position.y - HALF_WIDTH:
		p.melee.try_dodge(_moves)
	elif body.global_position.y - half <= global_position.y + HALF_WIDTH and not p.try_reflect(self):
		Enemy.strike_player(p, damage, self, 4.0, [])

func reflect(by: Player, mult: float) -> void:
	_returning = true
	_material.albedo_texture = _bands(MIRROR)
	_reflector = by
	damage *= mult
	FX.burst(get_parent(), by.global_position + Vector3.UP * (HEIGHT - Player.FEET), Color(0.6, 0.95, 1.0), 12, 3.0)

func _hit_enemies(previous: float) -> void:
	for node in get_tree().get_nodes_in_group("Enemy"):
		var e := node as Enemy
		if not e or e.is_dead or _hits.has(e.get_instance_id()):
			continue
		var d := _distance(e.global_position)
		if e.global_position.distance_to(global_position - Vector3.UP * HEIGHT) < e.body_radius:
			d = 0.0
		if d < 0.0 or d - e.body_radius > previous or d + e.body_radius < _radius:
			continue
		var h := global_position.y - e.global_position.y
		if h >= -HALF_WIDTH and h <= e.body_height + HALF_WIDTH:
			_hits[e.get_instance_id()] = true
			e.take_hit(Attack.new(damage, _reflector if is_instance_valid(_reflector) else self, 4.0))
