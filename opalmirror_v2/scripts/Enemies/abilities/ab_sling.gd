extends EnemyAbility
class_name AbSling
## GULPING MOSSBACK - slingshot: it rears up tall, spits its tongue past your shoulder into the wall behind you, hauls back against it and
## flings itself along it at you. Dash out of its path: the tongue lying across the pit is the path. It lands just past you, not at the
## wall: this is the boss you stay close to, and your combo with it (Drayton, Dec 22 2026).
const FIRE := 1.2                # the sling clip: the tongue leaves
const GO := 1.55                 # ...and so does it
const SPEED := 25.0
const FAR := 34.0
const LANE := 1.7                # m either side of the tongue that its body takes (with yours)
const SHOULDER := 0.45           # the tongue passes this far beside you
const PAST := 4.5                # m past you it lands
const STOP_SHORT := 2.3          # m from the wall it lands
const LAND_LEN := 0.7
const CUE := preload("res://audio/sfx/enemy/mossback_sling.wav")

enum Phase { WIND, TAUT, FLY, LAND }
var phase := Phase.WIND
var _t := 0.0
var _dir := Vector3.FORWARD
var _stick := Vector3.ZERO
var _goal := 0.0                 # m it flies
var _gone := 0.0
var _from := Vector3.ZERO
var _passed := false
var _slow := 0.0
var _tongue: ToadTongue


func _init() -> void:
	dodged_by = ["dash"]
	committed = true
	windup = FIRE
	cooldown = 0.0
	max_range = 30.0
	damage_mult = 1.25


func _ready() -> void:
	enemy.killed.connect(func(_e: Enemy) -> void: _drop())


func enter():
	phase = Phase.WIND
	_t = 0.0
	_passed = false
	enemy.stop()
	enemy.play_anim("sling", 1.0, true)
	enemy.telegraph(GO + 0.3)
	play_cue(CUE, 0.0)
	_tongue = ToadTongue.new()
	_tongue.thick = 1.6
	enemy.add_child(_tongue)
	_aim()


func _aim() -> void:
	if enemy.player_alive():
		_dir = enemy.direction_to_player()
	enemy.face_lock = _dir


func process(delta: float):
	_t += delta
	if phase in [Phase.FLY, Phase.LAND] and enemy.player_alive():
		AbGulp.hold_combo(enemy)                 # it flies out from under your counter: the combo waits while it comes to rest
	var mouth := AbBossLash.mouth_of(enemy)
	match phase:
		Phase.WIND:
			_aim()
			enemy.strike_in = GO - _t + enemy.distance_to_player() / SPEED
			if _t >= FIRE:
				_fire()
		Phase.TAUT:
			enemy.strike_in = maxf(GO - _t, 0.0) + enemy.distance_to_player() / SPEED
			_tongue.stretch(mouth, mouth.lerp(_stick, clampf((_t - FIRE) / 0.09, 0.0, 1.0)))
			if _t >= GO:
				_launch()
		Phase.FLY:
			_tongue.stretch(mouth, _stick)
		Phase.LAND:
			_tongue.stretch(mouth, mouth.lerp(_stick, clampf(1.0 - _t / 0.15, 0.0, 1.0)), 1.0)
			if _t >= LAND_LEN:
				finish()


func _fire() -> void:
	phase = Phase.TAUT
	Sfx.play_at("mossback_dart", AbBossLash.mouth_of(enemy), 1.0, 1.15)
	var from := enemy.center() + Vector3.UP * 0.2
	var space := enemy.get_world_3d().direct_space_state
	# past you, by the shoulder with more room beside it
	var across := _dir.cross(Vector3.UP)
	var aim := _dir
	if enemy.player_alive():
		var at := enemy.player.global_position
		var best := -1.0
		for s: float in [1.0, -1.0]:
			var d := at + across * s * SHOULDER - enemy.global_position
			d.y = 0.0
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d.normalized() * FAR, 1))
			var room := from.distance_to(hit.position) if not hit.is_empty() else FAR
			if room > best + 0.3:
				best = room
				aim = d.normalized()
	_dir = aim
	enemy.face_lock = _dir
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + _dir * FAR, 1))
	_stick = hit.position if not hit.is_empty() else from + _dir * FAR
	_goal = maxf(from.distance_to(_stick) - STOP_SHORT, 0.5)
	if enemy.player_alive():
		_goal = minf(_goal, enemy.distance_to_player() + PAST)


func _launch() -> void:
	phase = Phase.FLY
	_gone = 0.0
	_slow = 0.0
	_from = enemy.global_position
	Sfx.play_at("mossback_fling", enemy.center(), 2.0)
	enemy.play_anim("sling_air", 1.0, true)
	if enemy.player:
		enemy.add_collision_exception_with(enemy.player)        # it hits you or misses you, it never shoves you along
		enemy.player.add_collision_exception_with(enemy)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 1.6)


func physics_process(delta: float):
	if phase != Phase.FLY:
		enemy.stop()
		return
	enemy.move(_dir, SPEED)
	var was := _gone
	_gone = (enemy.global_position - _from).dot(_dir)
	_slow = _slow + delta if _gone - was < SPEED * delta * 0.25 else 0.0
	_pass(was)
	if _gone >= _goal or _slow > 0.15:
		_land()


## Going by you: hit, or dodged.
func _pass(was: float) -> void:
	enemy.strike_in = 99.0
	if _passed or not enemy.player_alive():
		return
	var p := enemy.player
	var rel := p.global_position - _from
	rel.y = 0.0
	var along := rel.dot(_dir)
	var beside := (rel - _dir * along).length()
	if along - _gone > 0.0:
		enemy.strike_in = (along - _gone) / SPEED
	if along > _gone + 1.0 or along < was - 1.4:
		return
	_passed = true
	if beside > LANE or p.global_position.y - 1.0 > enemy.floor_point().y + enemy.body_height:
		evade(beside, LANE)
		return
	Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 9.0, dodged_by)


func _land() -> void:
	phase = Phase.LAND
	_t = 0.0
	enemy.stop()
	enemy._knock = Vector3.ZERO
	enemy.velocity = Vector3.ZERO
	enemy.play_anim("land", 1.0, true)
	enemy.face_lock = Vector3.ZERO
	Sfx.play_at("mossback_land", enemy.center(), 1.0)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 2.4)
	FX.debris(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.3, Color(0.42, 0.5, 0.36), 16, 4.0, 0.14)
	if enemy.player_alive() and enemy.distance_to_player() < 14.0:
		enemy.player.add_shake(0.45)
	_part()


func _part() -> void:
	if enemy.player and is_instance_valid(enemy.player):
		enemy.remove_collision_exception_with(enemy.player)
		enemy.player.remove_collision_exception_with(enemy)


func _drop() -> void:
	if is_instance_valid(_tongue):
		_tongue.queue_free()
	_tongue = null


func exit():
	super()
	_drop()
	_part()
