extends EnemyAbility
class_name AbSightLance
## CRYSTAL WISP - Sight lance, a sweeping beam (Drayton, Dec 20 2026: the first lance, a straight shot down a lane
## locked 0.3 s before it fired, was "cool but ... frustrating for the player because it is so fast and
## uninteractive"). Its two rings swing upright round the eye into a gunsight that follows you (clip `sight`). LOCK_LEFT
## before it fires the rings stop dead with a click and a hairline shows where the beam will open: ARC to one side of
## you (a random side). Then the beam opens there and sweeps across, through where you stand, to ARC on the other side
## over SWEEP s, so you see it coming. Dash through it as it reaches you (the dash's i-frames, a dash counter);
## running only delays it (it sweeps faster than you run), a wall or pillar between you and the wisp shields you (the
## beam stops at the first wall). A curtain hangs from the beam to the floor and rises over your head (DashVeil, the look of every
## dash-through attack; the bare beam looked like the Sentry's, which you slide under). Teaches the dash, and reading an
## attack's direction. The model's clip is `sight` (wisp_rig.py: LANCE_LOCK 0.9, LANCE_FIRE 1.2, LANCE_SWEEP 1.4 s,
## played so that LANCE_FIRE lands at the end of the wind-up).

const CUE := preload("res://audio/sfx/enemy/wisp_sight.wav")
const BEAM_CUE := preload("res://audio/sfx/enemy/wisp_lance.wav")   # held while it sweeps; stops if the attack is cut
const LOCK_LEFT := 0.3          # s before it fires that the start of the sweep locks (LANCE_FIRE - LANCE_LOCK)
const ARC := deg_to_rad(50.0)   # it opens this far to one side of you and sweeps to as far on the other
const SWEEP := 1.4              # s the sweep takes (wisp_rig.py LANCE_SWEEP): ~71 deg/s, faster than you can run round it
const RANGE := 16.0
const RADIUS := 0.3             # the beam's half width
const BODY_R := 0.4             # your half width
const BODY_H := 0.9             # your half height round Player.global_position
const AIM_UP := 0.3             # m above your middle (your chest)
const BEAM_R := 0.1             # its drawn half width
const SHEET_FROM := 0.9         # m from the wisp the curtain starts
const COL := Color(1.0, 0.55, 0.86)
const CORE_COL := Color(1.0, 0.92, 0.97)

var _t := 0.0
var _fired := false
var _locked := false
var _struck := false
var _side := 1.0                # +1: it opens to your left (as the wisp sees you) and sweeps right; -1 the other way
var _aim := Vector3.ZERO        # the point it aims at (world): your chest
var _from := Vector3.ZERO
var _base := Vector3.FORWARD    # from the eye to you at the lock
var _ang := 0.0                 # the beam's turn from _base about UP
var _dir := Vector3.FORWARD
var _len := RANGE
var _line: MeshInstance3D       # the hairline at the lock
var _beam: Node3D
var _glow: MeshInstance3D
var _core: MeshInstance3D
var _light: OmniLight3D
var _sheet: MeshInstance3D      # the curtain that hangs from the beam (DashVeil)
var _veil: ShaderMaterial
var _torn_t := -1.0             # s since you dashed through it
var _torn_at := 0.0
var _floor_y := 0.0
var _spark := 0.0


func _init() -> void:
	dodged_by = ["dash"]
	windup = WIND_QUICK
	clip_windup = WIND_STD
	min_range = 3.0
	max_range = 13.0
	cooldown = 4.5
	weight = 1.5
	damage_mult = 1.3
	return_state = "EnemyKite"


## Without holds it opens up on you point blank too, or a wisp you stay on top of would never attack (all three of its attacks
## start at 3 m, and your hits slow it as it backs off).
func usable(dist: float, sees: bool) -> bool:
	return super.usable(dist if Game.enemy_holds else maxf(dist, min_range), sees)


func enter():
	_t = 0.0
	_fired = false
	_locked = false
	_struck = false
	_side = 1.0 if randf() < 0.5 else -1.0
	if not enemy.killed.is_connected(_on_killed):
		enemy.killed.connect(_on_killed)   # death doesn't run exit(), and the beam lives in the level
	enemy.stop()
	enemy.play_attack_anim("sight", windup)
	enemy.telegraph(windup)
	play_cue(CUE, -8.0, CUE.get_length() - windup)
	_track()


func process(delta: float):
	_t += delta
	if not enemy.player_alive():
		finish()
		return
	if not _locked:
		_track()
		if _t >= windup - LOCK_LEFT:
			_lock()
	if not _fired and _t >= windup:
		_fired = true
		_fire()
	if _fired:
		var k := (_t - windup) / SWEEP
		if k >= 1.0:
			finish()
			return
		_ang = _side * ARC * (1.0 - 2.0 * k)
		_aim_beam()
		_spark -= delta
		if _spark <= 0.0 and _len < RANGE - 0.1:
			_spark = 0.07
			FX.burst(enemy.get_parent(), _from + _dir * _len, COL, 4, 2.5, 0.08)


func physics_process(_delta: float):
	enemy.stop()
	if not _locked:
		return
	var p := enemy.player
	var ahead := _side * (_ang - _bearing(p))
	enemy.strike_in = maxf(windup - _t, 0.0) + _to_you(p) if ahead > -0.2 else 99.0   # until it reaches your bearing
	if _fired and not _struck and _meets(p):
		_struck = true
		if not Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 5.0, dodged_by):
			_torn_t = 0.0
			_torn_at = Vector2(p.global_position.x - _from.x, p.global_position.z - _from.z).length()
			DashVeil.broke(p)


func exit():
	_clear()
	super.exit()


## The eye: where the beam leaves from.
func _eye() -> Vector3:
	var e: Node3D = enemy.model.part("Eye") if enemy.model else null
	return e.global_position if e else enemy.center() + Vector3.UP * 0.3


## Follow you: the sight turns to your chest.
func _track() -> void:
	_aim = enemy.player.global_position + Vector3.UP * AIM_UP
	var flat := _aim - enemy.global_position
	flat.y = 0.0
	if flat.length() > 0.05:
		enemy.face_lock = flat.normalized()


## The rings stop dead: the sweep is fixed, a hairline shows where the beam will open.
func _lock() -> void:
	_locked = true
	_from = _eye()
	_base = (_aim - _from).normalized()
	_ang = _side * ARC
	_line = _rod(0.012, Color(COL.r, COL.g, COL.b, 0.6))
	enemy.get_parent().add_child(_line)
	_aim_beam()
	_place(_line)


## Point the beam at _ang (stopped by the first wall) and turn the wisp with it.
func _aim_beam() -> void:
	_dir = _base.rotated(Vector3.UP, _ang)
	_len = RANGE
	var q := PhysicsRayQueryParameters3D.create(_from, _from + _dir * RANGE, 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_len = _from.distance_to(hit.position)
	var flat := Vector3(_dir.x, 0.0, _dir.z)
	if flat.length() > 0.05:
		enemy.face_lock = flat.normalized()
	if is_instance_valid(_beam):
		_place(_glow)
		_draw_sheet()
		_place(_core)
		_light.global_position = _from + _dir * minf(_len, 3.0)


## The curtain along the beam, over the floor under the wisp.
func _draw_sheet() -> void:
	var p := enemy.player
	if _torn_t >= 0.0:
		_torn_t += get_process_delta_time()
		DashVeil.tear(_veil, _torn_at, _torn_t)
	else:
		var soon := _to_you(p)
		DashVeil.follow(_veil, Vector2(p.global_position.x - _from.x, p.global_position.z - _from.z).length(), 99.0 if _struck else soon)
	var m := _sheet.mesh as ImmediateMesh
	m.clear_surfaces()
	var flat := Vector3(_dir.x, 0.0, _dir.z)
	var far := _len * flat.length()
	if far < SHEET_FROM + 0.1:
		return
	flat = flat.normalized()
	var foot := Vector3(_from.x, _floor_y + 0.03, _from.z)
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _veil)
	DashVeil.piece(m, foot + flat * SHEET_FROM, foot + flat * far, SHEET_FROM, far)
	m.surface_end()


func _fire() -> void:
	_floor_y = enemy.floor_point().y
	_torn_t = -1.0
	if is_instance_valid(_line):
		_line.queue_free()
	_line = null
	enemy.lunge(-0.1, _base)
	play_cue(BEAM_CUE, -1.0)
	_beam = Node3D.new()
	enemy.get_parent().add_child(_beam)
	_glow = _rod(BEAM_R, Color(COL.r, COL.g, COL.b, 0.5))
	_core = _rod(BEAM_R * 0.4, CORE_COL)
	_beam.add_child(_glow)
	_beam.add_child(_core)
	_veil = DashVeil.make(Color(0.36, 0.08, 0.32), COL)
	_veil.set_shader_parameter("along", DashVeil.SWEEPING)
	_sheet = MeshInstance3D.new()
	_sheet.mesh = ImmediateMesh.new()
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.add_child(_sheet)
	_light = OmniLight3D.new()
	_light.light_color = COL
	_light.light_energy = 2.0
	_light.omni_range = 4.0
	_beam.add_child(_light)
	_aim_beam()


## Seconds until the beam reaches your bearing (0 once it has passed it).
func _to_you(p: Player) -> float:
	var left := _side * (_ang - _bearing(p))
	return maxf(left, 0.0) / (2.0 * ARC / SWEEP)


## Your bearing from the eye, as a turn from _base about UP.
func _bearing(p: Player) -> float:
	var a := Vector3(_base.x, 0.0, _base.z)
	var b := p.global_position - _from
	b.y = 0.0
	if a.length() < 0.01 or b.length() < 0.01:
		return 0.0
	return a.signed_angle_to(b, Vector3.UP)


## Does the beam reach you now: at your bearing (within your width), not stopped by a wall before you, and your body
## within the curtain's height.
func _meets(p: Player) -> bool:
	var to := p.global_position - _from
	var flat_d := Vector2(to.x, to.z).length()
	if flat_d < 0.01:
		return true
	var half := atan2(RADIUS + BODY_R, flat_d)
	var ahead := _side * (_ang - _bearing(p))
	if ahead > half or ahead < -half - 0.1:
		return false                                    # not there yet, or long gone
	var flat_dir := Vector2(_dir.x, _dir.z).length()
	if flat_dir < 0.01 or flat_d > _len * flat_dir + BODY_R:
		return false                                    # a wall takes it first
	var feet := p.global_position.y - BODY_H
	return feet < _floor_y + DashVeil.TALL and feet + 2.0 * BODY_H > _floor_y


func _on_killed(_e) -> void:
	_clear()


func _clear() -> void:
	for n in [_line, _beam]:
		if is_instance_valid(n):
			n.queue_free()
	_line = null
	_beam = null


## An unshaded rod (a thin box) of half width `r`, along +Y; _place stands it along the lane.
func _rod(r: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := CylinderMesh.new()
	box.top_radius = r
	box.bottom_radius = r
	box.height = 1.0
	box.radial_segments = 6
	box.rings = 1
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	if col.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	box.material = mat
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _place(mi: Node3D) -> void:
	var y := _dir
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	var b := Basis(x, y * _len, z)
	mi.global_transform = Transform3D(b, _from + _dir * _len * 0.5)
