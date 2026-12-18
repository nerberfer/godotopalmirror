extends AbLeap
class_name AbHop
## TOAD LEAPER - Hop, then pounce (Drayton, Dec 18 2026, picked from four ideas: one arc that steered
## at you the whole way didn't make it clear you needed a last-moment dodge, and without steering it
## was trivial to walk away from).
##   1. HOP: a croak (toad_croak) and a WIND_STD crouch, then a high arc to where you stood as it
##      left the ground. No steering: walk away from it. It still hurts if you stay (land_radius).
##   2. POUNCE: it lands, crouches for POUNCE_GAP, and springs low and fast at you (POUNCE_APEX,
##      about 0.65 s in the air), turning with you all the way (up to POUNCE_STEER m/s), so walking
##      doesn't clear this one: jump or dash as it comes in (within DODGE_TIME of landing): a counter.
## The rhythm is the tell: land, crouch, spring. No marker on the ground.
## Chained (AbTongue sends it straight after the tongue) it's committed, so a hold can't stop it,
## its range limits don't apply, it skips the first hop (wind-up, then the pounce), and its throat
## opens when it lands (AbTongue.THROAT_OPEN).

@export var lead: float = 0.7
var chained := false
const POUNCE_GAP := 0.45           # s it crouches between landing the hop and springing
const POUNCE_APEX := 0.5           # m: a low, flat spring
const POUNCE_STEER := 6.0          # m/s it can add sideways in the air to stay on you
var _target := Vector3.ZERO
var _stage := 1                    # 1 the hop, 2 the pounce
var _again := false                # landed the hop: crouching for the pounce
var _launch_v := Vector3.ZERO


func _init() -> void:
	dodged_by = ["jump", "dash"]
	land_radius = 2.2
	min_range = 3.0
	max_range = 12.0
	cooldown = 2.4
	weight = 3.0
	windup = WIND_STD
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
		Sfx.play_at("toad_croak", enemy.global_position + Vector3.UP * 0.5)
	_stage = 2 if chained else 1
	_again = false
	_aim()
	super()

func exit():
	super()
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
	super(delta)
	if _phase != Phase.AIR or _stage != 2 or not enemy.player_alive():
		return
	# the pounce stays on you: turn the flight toward where you are now, by at most POUNCE_STEER
	_aim()
	var flat := _target - enemy.global_position
	flat.y = 0.0
	var turn := flat / maxf(enemy.strike_in, 0.12) - _launch_v
	if turn.length() > POUNCE_STEER:
		turn = turn.normalized() * POUNCE_STEER
	enemy.velocity.x = _launch_v.x + turn.x
	enemy.velocity.z = _launch_v.z + turn.z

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
	super()
	if _stage == 1 and enemy.player_alive():
		# the hop is down: crouch, then spring at you
		_again = true
		_t = POUNCE_GAP
		enemy.unstoppable = true                     # nothing knocks it out of the sequence now
		enemy.strike_in = POUNCE_GAP + _pounce_time()
		enemy.play_attack_anim("charge_windup", POUNCE_GAP, 2)
		return
	if chained:
		enemy.expose_weak(AbTongue.THROAT_OPEN)    # the sequence is over: its throat sac opens
