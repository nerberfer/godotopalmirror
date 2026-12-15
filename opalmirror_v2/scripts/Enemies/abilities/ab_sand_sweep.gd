extends EnemyAbility
class_name AbSandSweep
## A low fan of sand. Jump above it or step clear of the marked sector.
## The Toad Leaper's Swipe reuses it (AbToadSwipe) with its own colours, direction and early marker.
const ARC_SEGMENTS := 36
const RIM_WIDTH := 0.22
const FLOOR_OFFSET := 0.055
var REACH := 4.0
var HALF_ANGLE := deg_to_rad(90.0)
var CLEAR_HEIGHT := 0.55
var SWEEP_TIME := 0.4
var EDGE_WIDTH := deg_to_rad(10.0)
## +1: the edge travels left to right (Burrower); -1: right to left.
var sweep_sign := 1.0
## Show the sector for the whole wind-up, turning with you until it locks (else only once locked).
var early_marker := false
var fill_col := Color(0.9, 0.46, 0.13, 0.15)
var rim_col := Color(1.0, 0.83, 0.40, 0.85)
var edge_col := Color(1.0, 0.75, 0.3, 0.9)
var edge_bright := Color(1.0, 0.96, 0.75, 1.0)
var dust_col := Color(0.94, 0.53, 0.15, 0.0)
var cue_sound := "sand_blast"
var cue_anim := "burrow"

var _left := 0.0
var _locked := false
var _struck := false
var _resolved := false
var _edge: MeshInstance3D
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
	enemy.play_attack_anim(cue_anim, windup)
	if cue_sound != "":
		Sfx.play_at(cue_sound, enemy.center(), -2.0, 1.1)
	_sprite = enemy.sprite.mesh as QuadMesh
	_left = windup
	_locked = false
	_struck = false
	_resolved = false
	if early_marker:
		_dir = enemy.direction_to_player()
		_show_arc()

func process(delta: float):
	var previous := _angle()
	_left -= delta
	if not enemy.player_alive():
		finish()
		return
	if not _struck:
		_sprite.center_offset = Vector3.LEFT * (0.35 * clampf(1.0 - _left / windup, 0.0, 1.0))
	if not _locked and early_marker and is_instance_valid(_arc):
		_dir = enemy.direction_to_player()
		_arc.global_transform = Transform3D(_facing(), enemy.floor_point())
		_arc_material.albedo_color.a = lerpf(0.25, 0.45, 1.0 - _left / windup)
		_wind_up(delta)
	if not _locked and _left <= MeleeCombo.DODGE_TIME:
		_locked = true
		_dir = enemy.direction_to_player()
		enemy.face_lock = _dir                   # the model (its tail is the tell) faces the locked sector
		if is_instance_valid(_arc):
			_arc.queue_free()
		_show_arc()
	if _locked:
		var p := enemy.player
		var angle := _angle()
		var target := p.global_position
		if not _inside(target) and p.melee.can_evade() and _inside(p.melee.move_origin):
			target = p.melee.move_origin
		var target_angle := _angle_to(target)
		var in_path := _inside(target) and sweep_sign * (target_angle - angle) >= -EDGE_WIDTH
		enemy.strike_in = 99.0
		if not _resolved and in_path and _left > -SWEEP_TIME:
			var travel := maxf(sweep_sign * (target_angle - angle), 0.0) * SWEEP_TIME / (2.0 * HALF_ANGLE)
			enemy.strike_in = maxf(_left, 0.0) + travel
		if not _struck and _left <= 0.0:
			_struck = true
			_sprite.center_offset = Vector3.ZERO
			_edge = _make_edge()
			Sfx.play_at("whoosh_heavy", enemy.center(), 0.0, 0.9)
		_arc.global_transform = Transform3D(_facing(), enemy.floor_point())
		_arc_material.albedo_color.a = 0.35 if _struck else lerpf(0.45, 0.95, 1.0 - _left / MeleeCombo.DODGE_TIME)
		if _struck:
			_edge.global_transform = Transform3D(Basis(Vector3.UP, atan2(-_dir.x, -_dir.z) + angle), enemy.floor_point())
			if not _resolved and _left + delta >= -SWEEP_TIME and _inside(target) \
					and sweep_sign * (target_angle - previous) >= -EDGE_WIDTH and sweep_sign * (target_angle - angle) <= 0.0:
				_resolved = true
				enemy.strike_in = 99.0
				_sweep(p)
			_edge.visible = _left > -SWEEP_TIME and not enemy.has_node("Model")     # a 3D model's tail shows the sweep itself
	if _left <= -(SWEEP_TIME + 0.45):
		finish()

## Called each frame of the wind-up while the early marker turns with you (AbToadSwipe creeps in).
func _wind_up(_delta: float) -> void:
	pass

func _angle() -> float:
	return sweep_sign * lerpf(-HALF_ANGLE, HALF_ANGLE, clampf(-_left / SWEEP_TIME, 0.0, 1.0))

func _angle_to(pos: Vector3) -> float:
	var offset := pos - enemy.global_position
	offset.y = 0.0
	return _dir.signed_angle_to(offset, Vector3.UP)

func _make_effect(mesh: ImmediateMesh) -> MeshInstance3D:
	var effect := MeshInstance3D.new()
	effect.mesh = mesh
	effect.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	effect.material_override = material
	enemy.add_child(effect)
	effect.top_level = true
	return effect

## The ground marker shows the full sector before its leading edge moves.
func _show_arc() -> void:
	var mesh := ImmediateMesh.new()
	var floor := Vector3.UP * FLOOR_OFFSET
	var fill := fill_col
	var edge := rim_col
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ARC_SEGMENTS:
		var a := Vector3.FORWARD.rotated(Vector3.UP, lerpf(-HALF_ANGLE, HALF_ANGLE, float(i) / ARC_SEGMENTS))
		var b := Vector3.FORWARD.rotated(Vector3.UP, lerpf(-HALF_ANGLE, HALF_ANGLE, float(i + 1) / ARC_SEGMENTS))
		var outer_a := floor + a * REACH
		var outer_b := floor + b * REACH
		var inner_a := outer_a - a * RIM_WIDTH
		var inner_b := outer_b - b * RIM_WIDTH
		_triangle(mesh, floor, inner_a, inner_b, fill, fill, fill)
		_triangle(mesh, inner_a, outer_a, outer_b, fill, edge, edge)
		_triangle(mesh, inner_a, outer_b, inner_b, fill, edge, fill)
	mesh.surface_end()
	_arc = _make_effect(mesh)
	_arc_material = _arc.material_override as StandardMaterial3D
	_arc.global_transform = Transform3D(_facing(), enemy.floor_point())
	_arc.visible = not enemy.has_node("Model")      # a 3D model's tail is the tell; no floor sector under it

## Turns the marker (built facing FORWARD) to face _dir.
func _facing() -> Basis:
	return Basis(Vector3.UP, atan2(-_dir.x, -_dir.z))

## A low, bright edge from the Burrower's body to the rim, with a short sand trail.
func _make_edge() -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	var floor := Vector3.UP * FLOOR_OFFSET
	var tip := floor + Vector3.FORWARD * REACH
	var base := floor + Vector3.FORWARD * enemy.body_radius
	var tail := floor + Vector3.FORWARD.rotated(Vector3.UP, -EDGE_WIDTH * sweep_sign) * REACH
	var top := Vector3.UP * (CLEAR_HEIGHT - FLOOR_OFFSET)
	var gold := edge_col
	var bright := edge_bright
	var dust := dust_col
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_triangle(mesh, base, tip, tip + top, gold, gold, bright)
	_triangle(mesh, base, tip + top, base + top, gold, bright, bright)
	_triangle(mesh, base, tail, tip, gold, dust, gold)
	_triangle(mesh, base + top, tip + top, tail, bright, bright, dust)
	mesh.surface_end()
	return _make_effect(mesh)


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
	return offset.length() <= REACH and absf(_angle_to(pos)) <= HALF_ANGLE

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
	if is_instance_valid(_edge):
		_edge.hide()
		_edge.queue_free()
		_edge = null
	if is_instance_valid(_arc):
		_arc.hide()
		_arc.queue_free()
		_arc = null
	if _sprite:
		_sprite.center_offset = Vector3.ZERO
	super.exit()
