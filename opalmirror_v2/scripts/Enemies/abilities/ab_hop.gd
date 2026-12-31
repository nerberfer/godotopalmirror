extends AbLeap
class_name AbHop
## TOAD LEAPER - Hop, then pounce (Drayton, Dec 18 2026, picked from four ideas: one arc that steered
## at you the whole way didn't make it clear you needed a last-moment dodge, and without steering it
## was trivial to walk away from).
##   1. HOP: a croak (toad_croak) and a WIND_TOAD crouch, then a high arc to where you stood as it
##      left the ground. No steering: walk away from it. It still hurts if you stay (land_radius).
##   2. POUNCE: it lands, crouches for POUNCE_GAP, and springs low and fast at you (POUNCE_APEX,
##      about 0.65 s in the air), turning with you all the way (up to POUNCE_STEER m/s), so walking
##      doesn't clear this one: jump or dash as it comes in (within DODGE_TIME of reaching you): a counter.
##      Its body is the attack: touching you is the hit. A dodge made in time ends the steering at once:
##      it holds its line, can't touch you any more, and slides on past if you jumped over it (Drayton,
##      Dec 21 2026: it kept tracking, so after a timed dodge its body could still land on you and do no
##      damage). An early dodge is followed, like the Sand Wave.
## The rhythm is the tell: land, crouch, spring. No marker on the ground.
## Chained (AbTongue sends it straight after the tongue) it's committed, so a hold can't stop it,
## its range limits don't apply, it skips the first hop (wind-up, then the pounce), and its throat
## opens when it lands (AbTongue.THROAT_OPEN).

@export var lead: float = 0.7
var chained := false
const POUNCE_GAP := 0.45           # s it crouches between landing the hop and springing
const POUNCE_APEX := 0.5           # m: a low, flat spring
const POUNCE_STEER := 6.0          # m/s it can add sideways in the air to stay on you
const POUNCE_LOCK := 0.12          # s before it reaches you it stops steering (you walk 0.74 m in that time)
const TOUCH := 0.45                # m beyond its own body_radius at which its body is on you (yours is 0.35)
const SLIDE_PAST := 1.8            # m past you it slides on after you jumped over it
const SLIDE_SLOW := 14.0           # m/s2 that slide loses
var _target := Vector3.ZERO
var _stage := 1                    # 1 the hop, 2 the pounce
var _again := false                # landed the hop: crouching for the pounce
var _launch_v := Vector3.ZERO
var _cleared := false              # dodged in time: this pounce can't hit or touch you
var _struck := false               # its body has reached you: the landing doesn't strike again
var _slide := Vector3.ZERO         # sliding on past you after the landing
var _ghost: Player = null          # the player its body passes through after a dodge, until it is clear of you


func _init() -> void:
	dodged_by = ["jump", "dash"]
	land_radius = 2.2
	min_range = 3.0
	max_range = 12.0
	cooldown = 2.4
	weight = 3.0
	windup = WIND_TOAD
	clip_windup = WIND_STD
	start_pitch = WIND_STD / WIND_TOAD
	damage_mult = 1.2
	needs_sight = true

func usable(dist: float, sees: bool) -> bool:
	return _cd <= 0.0 and dist >= min_range and dist <= max_range and sees and enemy.player_alive() \
			and absf(enemy.height_gap()) < MAX_GAP and _arc_clear()

## Can it follow the tongue? Any distance up to its max range, if the arc is clear.
func chain_ok() -> bool:
	return enemy.player_alive() and enemy.distance_to_player() <= max_range and absf(enemy.height_gap()) < MAX_GAP \
			and _arc_clear()

func enter():
	committed = chained
	if chained:
		Sfx.play_at("toad_croak", enemy.global_position + Vector3.UP * 0.5, 0.0, start_pitch)
	_stage = 2 if chained else 1
	_again = false
	_cleared = false
	_struck = false
	_slide = Vector3.ZERO
	_aim()
	super()

func exit():
	super()
	_slide = Vector3.ZERO
	chained = false
	committed = false
	_again = false

## Where it is going: under you (the pounce: a little ahead of where you're heading).
func _aim() -> void:
	if not enemy.player_alive():
		return
	var p: Player = enemy.player
	_target = p.global_position + Vector3.DOWN * Player.FEET
	if _stage == 2:
		_target += Vector3(p.velocity.x, 0, p.velocity.z) * lead * 0.5

func process(delta: float):
	if _phase == Phase.WINDUP:
		_aim()                                       # it turns its aim with you until it leaves the ground
	if _phase == Phase.LAND and _again:
		_t -= delta
		enemy.strike_in = maxf(_t, 0.0) + _pounce_time()
		if _t <= 0.0:
			_again = false
			_stage = 2
			_aim()
			_launch()
		return
	super(delta)

func physics_process(delta: float):
	if _phase == Phase.LAND and _slide != Vector3.ZERO:
		_slide = _slide.move_toward(Vector3.ZERO, SLIDE_SLOW * delta)
		if enemy._drop_ahead(_slide):
			for turn in [PI * 0.5, -PI * 0.5]:       # a ledge past you: off to one side instead
				if not enemy._drop_ahead(_slide.rotated(Vector3.UP, turn)):
					_slide = _slide.rotated(Vector3.UP, turn)
					break
		enemy.move(_slide, _slide.length())
		return
	super(delta)
	if _phase != Phase.AIR or _stage != 2 or not enemy.player_alive():
		return
	var lands_in := maxf(enemy.strike_in, 0.0)
	enemy.strike_in = 99.0 if _struck else minf(lands_in, _touch_in())     # its body reaches you a little before it lands
	if _struck:
		return
	if not _cleared:
		_cleared = _dodged_now()
		if _cleared or (_ghost == null and enemy.strike_in < 0.15 and _just_moved()):
			_pass_through(enemy.player)          # (just moved: the dodge may only count on the very frame it arrives)
	if _touching():
		_strike()
		return
	if _cleared or enemy.strike_in < POUNCE_LOCK:
		return
	# the pounce stays on you: turn the flight toward where you are now, by at most POUNCE_STEER
	_aim()
	var flat := _target - enemy.global_position
	flat.y = 0.0
	var turn := flat / maxf(lands_in, 0.12) - _launch_v
	if turn.length() > POUNCE_STEER:
		turn = turn.normalized() * POUNCE_STEER
	enemy.velocity.x = _launch_v.x + turn.x
	enemy.velocity.z = _launch_v.z + turn.z

## From it to you along the floor.
func _to_player() -> Vector3:
	var to := enemy.player.global_position - enemy.global_position
	to.y = 0.0
	return to

## Seconds until its body is on you at the speed it is closing (99 if it isn't).
func _touch_in() -> float:
	var to := _to_player()
	var closing := enemy.velocity.dot(to.normalized())
	return maxf(to.length() - enemy.body_radius - TOUCH, 0.0) / closing if closing > 0.5 else 99.0

func _touching() -> bool:
	var feet := enemy.player.global_position.y - Player.FEET - enemy.global_position.y
	return _to_player().length() < enemy.body_radius + TOUCH and feet < enemy.body_height and feet > -2.0 * Player.FEET

## Did you just jump or dash close enough to the pounce reaching you for it to count?
func _dodged_now() -> bool:
	var m := enemy.player.melee
	return _just_moved() and enemy.strike_in + m._last_move_ago <= m._dodge_time()

func _just_moved() -> bool:
	var m := enemy.player.melee
	return m._last_move in dodged_by and m._last_move_ago <= m._dodge_time()

## The pounce reaches you: a hit, or the counter you earned.
func _strike() -> void:
	_struck = true
	enemy.strike_in = 99.0
	if _cleared:
		enemy.player.melee.try_dodge(dodged_by, 1.0)
	else:
		_solid_again()
		enemy.hit_player(damage_mult, 6.0)

## Its body can't push or land on you until it is clear of you again.
func _pass_through(p: Player) -> void:
	_ghost = p
	enemy.add_collision_exception_with(p)
	p.add_collision_exception_with(enemy)

func _process(delta: float) -> void:
	super(delta)
	if _ghost == null:
		return
	if not is_instance_valid(_ghost):
		_ghost = null
	elif (_phase != Phase.AIR or enemy.state_machine.current_state != self) and _to_ghost() > enemy.body_radius + TOUCH + 0.4:    # well clear: it may still be sliding
		_solid_again()

func _solid_again() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		enemy.remove_collision_exception_with(_ghost)
		_ghost.remove_collision_exception_with(enemy)
	_ghost = null

func _to_ghost() -> float:
	var to := _ghost.global_position - enemy.global_position
	return Vector2(to.x, to.z).length()

func _pounce_time() -> float:
	return 2.0 * sqrt(2.0 * POUNCE_APEX / Enemy.GRAVITY)

func _launch() -> void:
	_phase = Phase.AIR
	_air_t = 0.0
	if _target == Vector3.ZERO:
		_aim()
	enemy.kinematic = true
	enemy.unstoppable = true
	enemy.velocity = enemy.ballistic_velocity(_target, POUNCE_APEX if _stage == 2 else apex)
	_launch_v = Vector3(enemy.velocity.x, 0.0, enemy.velocity.z)
	enemy.play_anim("charge", 1.0, true)
	if _stage == 2:
		Sfx.play_at("toad_croak", enemy.global_position + Vector3.UP * 0.5, 0.0, 1.25)
	else:
		Sfx.play_at("toad_spring", enemy.global_position + Vector3.UP * 0.5)   # leaving the ground
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.9)

func _land() -> void:
	var v := Vector3(enemy.velocity.x, 0.0, enemy.velocity.z)
	if v.length() < 1.0:
		v = _launch_v                                # something stopped it as it touched down
	if _stage == 2:
		_touch_down(v)
	else:
		super()
	if _stage == 1 and enemy.player_alive():
		# the hop is down: crouch, then spring at you
		_again = true
		_t = POUNCE_GAP
		enemy.unstoppable = true                     # nothing knocks it out of the sequence now
		enemy.strike_in = POUNCE_GAP + _pounce_time()
		enemy.play_attack_anim("charge_windup", POUNCE_GAP, 2)
		enemy._anim_made_for = 0.0               # (a crouch this short plays the whole clip at one pace)
		return
	if chained:
		enemy.expose_weak(AbTongue.THROAT_OPEN)    # the sequence is over: its throat sac opens

## The pounce comes down: the ground round it still hurts if its body never reached you and you didn't dodge.
func _touch_down(v: Vector3) -> void:
	_phase = Phase.LAND
	_t = 0.45
	enemy.kinematic = false
	enemy.velocity = Vector3.ZERO
	enemy.unstoppable = false
	enemy.play_anim("land", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.global_position, land_radius)
	if not enemy.player_alive():
		return
	var d := enemy.global_position.distance_to(enemy.player.global_position + Vector3.DOWN * Player.FEET)
	if not _struck and (_cleared or d < land_radius):
		_strike()
	elif not _struck:
		evade(d, land_radius)
	if d < 12.0:
		enemy.player.add_shake(0.6)
	# you jumped over it: slide on far enough that you don't come down on its back
	var past := (enemy.global_position - enemy.player.global_position).dot(v.normalized())
	if _cleared and _to_player().length() < enemy.body_radius + TOUCH + 0.6 and past < SLIDE_PAST:
		_slide = v.normalized() * sqrt(2.0 * SLIDE_SLOW * (SLIDE_PAST - past))
		_t = 0.6
