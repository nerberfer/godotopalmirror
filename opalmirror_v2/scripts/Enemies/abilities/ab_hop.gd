extends AbLeap
class_name AbHop
## TOAD LEAPER - Pounce (Drayton, Dec 13 2026). A croak (toad_croak) and a WIND_STD crouch, then it
## leaps in a high arc and lands on you. A moss-green rune (land_radius) marks the landing from the
## start of the wind-up and follows you, and the toad steers in the air to stay over it, until the
## last LOCK s before it lands (Drayton, Dec 14 2026: the first version could be walked away from).
## Then the rune flares and stays put: jump just before it lands, or dash out of the rune: either is
## a counter. (Its old landing shockwave ring is gone: rings are the Sentry's thing.)
## Chained (AbTongue sends it straight after the tongue) it's committed, so a hold can't stop it,
## its range limits don't apply, and its throat opens when it lands (AbTongue.THROAT_OPEN).

@export var lead: float = 0.7
var chained := false
const LOCK := 0.35                 # s before landing that the rune stops following you
const STEER_MAX := 11.0            # m/s of sideways speed it can steer to in the air
const RUNE := preload("res://assets/sprites/rune_circle.png")
const RUNE_COL := Color(0.55, 0.95, 0.35, 0.55)
const RUNE_LOCK := Color(0.8, 1.0, 0.55, 1.0)
var _rune: MeshInstance3D
var _target := Vector3.ZERO
var _locked := false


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
	_locked = false
	_aim()
	_rune = FX.floor_decal(enemy, _target, RUNE, land_radius * 2.0, RUNE_COL)
	_rune.top_level = true
	_rune.global_position = _target + Vector3.UP * 0.06
	super()

func exit():
	super()
	chained = false
	committed = false
	if is_instance_valid(_rune):
		_rune.hide()
		_rune.queue_free()
	_rune = null

## Where it will land: under you, a little ahead of where you're going.
func _aim() -> void:
	if _locked or not enemy.player_alive():
		return
	var p: Player = enemy.player
	_target = p.global_position + Vector3.DOWN * Player.FEET + Vector3(p.velocity.x, 0, p.velocity.z) * lead * 0.5

func process(delta: float):
	_aim()
	if is_instance_valid(_rune):
		_rune.global_position = _target + Vector3.UP * 0.06
	super(delta)

func physics_process(delta: float):
	super(delta)
	if _phase != Phase.AIR:
		return
	if not _locked and enemy.strike_in <= LOCK:
		_locked = true
		if is_instance_valid(_rune):
			var m := (_rune.mesh as PlaneMesh).material as StandardMaterial3D
			m.albedo_color = RUNE_LOCK
			m.emission = Color(RUNE_LOCK.r, RUNE_LOCK.g, RUNE_LOCK.b)
	# steer to come down on the rune
	var flat := _target - enemy.global_position
	flat.y = 0.0
	var v := flat / maxf(enemy.strike_in, 0.12)
	if v.length() > STEER_MAX:
		v = v.normalized() * STEER_MAX
	enemy.velocity.x = v.x
	enemy.velocity.z = v.z

func _launch() -> void:
	_phase = Phase.AIR
	_air_t = 0.0
	var p: Player = enemy.player
	var vel := Vector3(p.velocity.x, 0, p.velocity.z)
	var target := _target if _target != Vector3.ZERO else p.global_position + Vector3.DOWN + vel * lead
	enemy.kinematic = true
	enemy.unstoppable = true
	enemy.velocity = enemy.ballistic_velocity(target, apex)
	enemy.play_anim("charge", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.9)

func _land() -> void:
	super()
	if chained:
		enemy.expose_weak(AbTongue.THROAT_OPEN)    # the sequence is over: its throat sac opens
