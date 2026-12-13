extends EnemyAbility
## A low fan of sand. Jump above it or step clear of the marked sector.
const REACH := 3.25
const HALF_ANGLE := deg_to_rad(75.0)
const CLEAR_HEIGHT := 0.55
const ARC_SEGMENTS := 36
const RIM_WIDTH := 0.22
const FLOOR_OFFSET := 0.055
const FLASH_TIME := 0.2

var _left := 0.0
var _locked := false
var _struck := false
var _dir := Vector3.FORWARD
var _sprite: QuadMesh
var _arc: MeshInstance3D
var _arc_material: StandardMaterial3D

func _init() -> void:
	dodged_by = ["jump"]
	windup = WIND_STD

func enter():
	enemy.stop()
	enemy.telegraph(windup)
	enemy.play_attack_anim("burrow", windup)
	Sfx.play_at("sand_blast", enemy.center(), -2.0, 1.1)
	_sprite = enemy.sprite.mesh as QuadMesh
	_left = windup
	_locked = false
	_struck = false

func process(delta: float):
	_left -= delta
	if not enemy.player_alive():
		finish()
		return
	if not _struck:
		_sprite.center_offset = Vector3.LEFT * (0.35 * clampf(1.0 - _left / windup, 0.0, 1.0))
	if not _locked and _left <= MeleeCombo.DODGE_TIME:
		_locked = true
		_dir = enemy.direction_to_player()
		_show_arc(false)
	if not _struck and _left <= 0.0:
		_struck = true
		_sprite.center_offset = Vector3.ZERO
		enemy.lunge(0.45, _dir.rotated(Vector3.UP, HALF_ANGLE))
		_show_arc(true)
		_sweep(enemy.player)
	if is_instance_valid(_arc):
		_arc.global_position = enemy.floor_point()
		if _struck:
			_arc_material.albedo_color.a = clampf(1.0 + _left / FLASH_TIME, 0.0, 1.0)
		else:
			_arc_material.albedo_color.a = lerpf(0.45, 0.95, 1.0 - _left / MeleeCombo.DODGE_TIME)
	if _left <= -0.45:
		finish()

## Draw the same 150-degree sector used by _inside. A solid rim shows where
## the sweep ends. At impact the rim rises to the height a jump must clear.
func _show_arc(impact: bool) -> void:
	if not is_instance_valid(_arc):
		_arc = MeshInstance3D.new()
		_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arc_material = StandardMaterial3D.new()
		_arc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_arc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_arc_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_arc_material.vertex_color_use_as_albedo = true
		_arc.material_override = _arc_material
		enemy.add_child(_arc)
		_arc.top_level = true
	var mesh := ImmediateMesh.new()
	var floor := Vector3.UP * FLOOR_OFFSET
	var fill := Color(0.9, 0.46, 0.13, 0.26 if impact else 0.15)
	var edge := Color(1.0, 0.83, 0.40, 1.0 if impact else 0.85)
	var crest := Color(1.0, 0.62, 0.19, 0.10)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ARC_SEGMENTS:
		var a := _dir.rotated(Vector3.UP, lerpf(-HALF_ANGLE, HALF_ANGLE, float(i) / ARC_SEGMENTS))
		var b := _dir.rotated(Vector3.UP, lerpf(-HALF_ANGLE, HALF_ANGLE, float(i + 1) / ARC_SEGMENTS))
		var outer_a := floor + a * REACH
		var outer_b := floor + b * REACH
		var inner_a := outer_a - a * RIM_WIDTH
		var inner_b := outer_b - b * RIM_WIDTH
		_triangle(mesh, floor, inner_a, inner_b, fill, fill, fill)
		_triangle(mesh, inner_a, outer_a, outer_b, fill, edge, edge)
		_triangle(mesh, inner_a, outer_b, inner_b, fill, edge, fill)
		if impact:
			var top := Vector3.UP * (CLEAR_HEIGHT - FLOOR_OFFSET)
			_triangle(mesh, outer_a, outer_b, outer_b + top, edge, edge, crest)
			_triangle(mesh, outer_a, outer_b + top, outer_a + top, edge, crest, crest)
	mesh.surface_end()
	_arc.mesh = mesh

func _triangle(mesh: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	mesh.surface_set_color(ca)
	mesh.surface_add_vertex(a)
	mesh.surface_set_color(cb)
	mesh.surface_add_vertex(b)
	mesh.surface_set_color(cc)
	mesh.surface_add_vertex(c)


func _inside(pos: Vector3) -> bool:
	var offset := pos - enemy.global_position
	offset.y = 0.0
	return offset.length() <= REACH and offset.dot(_dir) >= offset.length() * cos(HALF_ANGLE)

func _sweep(p: Player) -> void:
	if _inside(p.global_position):
		if not enemy.can_see_player():
			return
		if enemy.height_gap() >= CLEAR_HEIGHT:
			p.melee.try_dodge(dodged_by)
		elif enemy.height_gap() > -1.0:
			Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 5.0, [])
	elif _inside(p.melee.move_origin):
		p.melee.try_evade()

func exit():
	if is_instance_valid(_arc):
		_arc.hide()
		_arc.queue_free()
		_arc = null
	if _sprite:
		_sprite.center_offset = Vector3.ZERO
	super.exit()
