extends EnemyAbility
class_name AbSightLance
## CRYSTAL WISP - Sight lance (Drayton, Dec 20 2026; replaces the plain Bolt). Its two rings swing upright round
## the eye into a gunsight and spin; the sight follows you, aiming a little ahead of where you are walking. LOCK_LEFT
## before it fires the rings stop dead with a click and a hairline shows the locked lane; then a lance of light runs
## down it. Dash: through it (the dash's i-frames, a counter) or out of the lane at the click (an exit counter).
## Walking steadily keeps you in the lane (it leads you); changing course at the click can get you out, without a
## counter. Teaches the dash, next to the Ring saw (jump) and the Shard volley (slide). The model's clip is `sight`
## (wisp_rig.py: LANCE_LOCK 0.9, LANCE_FIRE 1.2 s, played so that LANCE_FIRE lands at the end of the wind-up).

const CUE := preload("res://audio/sfx/enemy/wisp_sight.wav")
const LOCK_LEFT := 0.3          # s before it fires that the aim locks (LANCE_FIRE - LANCE_LOCK)
const LEAD := 0.8               # share of your walk until it fires that the sight aims ahead of you
const LEAD_MAX := 2.5           # m
const RANGE := 16.0
const RADIUS := 0.3             # the lance's half width; you're in it within RADIUS + BODY_R of its line
const BODY_R := 0.4
const AIM_UP := 0.3             # m above your middle (your chest)
const BEAM_TIME := 0.3          # s the lance shows
const BEAM_R := 0.12            # its drawn half width
const COL := Color(1.0, 0.55, 0.86)
const CORE_COL := Color(1.0, 0.92, 0.97)

var _t := 0.0
var _fired := false
var _locked := false
var _aim := Vector3.ZERO        # the point it aims at (world)
var _from := Vector3.ZERO
var _dir := Vector3.FORWARD
var _len := RANGE
var _line: MeshInstance3D       # the locked hairline
var _beam: Node3D


func _init() -> void:
	dodged_by = ["dash"]
	windup = WIND_STD
	min_range = 2.5
	max_range = 13.0
	cooldown = 2.6
	weight = 1.5
	damage_mult = 1.3
	return_state = "EnemyKite"


func enter():
	_t = 0.0
	_fired = false
	_locked = false
	enemy.stop()
	enemy.play_attack_anim("sight", windup)
	enemy.telegraph(windup)
	play_cue(CUE, -1.0)
	_track(0.0)


func process(delta: float):
	_t += delta
	if not enemy.player_alive():
		finish()
		return
	if not _locked:
		_track(delta)
		if _t >= windup - LOCK_LEFT:
			_lock()
	if not _fired and _t >= windup:
		_fired = true
		_fire()
	if _fired:
		_fade_beam()
		if _t >= windup + 0.45:
			finish()


func physics_process(_delta: float):
	enemy.stop()


func exit():
	_clear()
	super.exit()


## The eye: where the lance leaves from.
func _eye() -> Vector3:
	var e: Node3D = enemy.model.part("Eye") if enemy.model else null
	return e.global_position if e else enemy.center() + Vector3.UP * 0.3


## Follow you, a little ahead of your walk (by the time it would fire).
func _track(_delta: float) -> void:
	var p := enemy.player
	var v := Vector3(p.velocity.x, 0.0, p.velocity.z)
	var left := maxf(windup - _t, 0.0)
	_aim = p.global_position + Vector3.UP * AIM_UP + (v * left * LEAD).limit_length(LEAD_MAX)
	var flat := _aim - enemy.global_position
	flat.y = 0.0
	if flat.length() > 0.05:
		enemy.face_lock = flat.normalized()        # the sight turns to where it aims, ahead of you


## The rings stop dead: the lane is fixed, a hairline shows it.
func _lock() -> void:
	_locked = true
	_from = _eye()
	_dir = (_aim - _from).normalized()
	_len = RANGE
	var q := PhysicsRayQueryParameters3D.create(_from, _from + _dir * RANGE, 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_len = _from.distance_to(hit.position)
	_line = _rod(0.012, Color(COL.r, COL.g, COL.b, 0.55))
	enemy.get_parent().add_child(_line)
	_place(_line)


func _fire() -> void:
	if is_instance_valid(_line):
		_line.queue_free()
	_line = null
	enemy.lunge(-0.15, _dir)
	Sfx.play_at("wisp_lance", _from)
	_beam = Node3D.new()
	enemy.get_parent().add_child(_beam)
	var glow := _rod(BEAM_R, Color(COL.r, COL.g, COL.b, 0.5))     # drawn thinner than it hits: it runs through your eyes
	var core := _rod(BEAM_R * 0.4, CORE_COL)
	_beam.add_child(glow)
	_beam.add_child(core)
	_place(glow)
	_place(core)
	var light := OmniLight3D.new()
	light.light_color = COL
	light.light_energy = 2.5
	light.omni_range = 4.0
	_beam.add_child(light)
	light.global_position = _from + _dir * minf(_len, 3.0)
	FX.burst(enemy.get_parent(), _from + _dir * _len, COL, 10, 3.0, 0.1)
	_hit_check()


## In the lane: hit (a dash just before dodges through it, a counter). Out of it after a dash or slide that
## started in it: an exit counter.
func _hit_check() -> void:
	var p := enemy.player
	var dmg := enemy.attack_damage * damage_mult
	if _in_lane(p.global_position + Vector3.UP * 0.2):
		Enemy.strike_player(p, dmg, enemy, 5.0, dodged_by)
	elif p.melee.can_evade() and _in_lane(p.melee.move_origin + Vector3.UP * 0.2):
		p.melee.try_evade()


func _in_lane(at: Vector3) -> bool:
	var along := (at - _from).dot(_dir)
	if along < 0.0 or along > _len + BODY_R:
		return false
	return (_from + _dir * along).distance_to(at) < RADIUS + BODY_R


func _fade_beam() -> void:
	if not is_instance_valid(_beam):
		return
	var k := clampf((_t - windup) / BEAM_TIME, 0.0, 1.0)
	if k >= 1.0:
		_beam.queue_free()
		_beam = null
		return
	for c in _beam.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			mi.scale = Vector3(1.0 - 0.8 * k, 1.0, 1.0 - 0.8 * k)
		elif c is OmniLight3D:
			(c as OmniLight3D).light_energy = 2.5 * (1.0 - k)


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
