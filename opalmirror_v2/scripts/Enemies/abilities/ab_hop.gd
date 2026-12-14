extends AbLeap
class_name AbHop
## TOAD LEAPER - Pounce (Drayton, Dec 13 2026). A croak (toad_croak) and a WIND_STD crouch, then it
## leaps in a high arc to where you're about to be and lands on you. Jump just before it lands, or
## dash out from under it: either is a counter. (Its old landing shockwave ring is gone: rings are
## the Sentry's thing.)
## Chained (AbTongue sends it straight after the tongue) it's committed, so a hold can't stop it,
## its range limits don't apply, and its throat opens when it lands (AbTongue.THROAT_OPEN).

@export var lead: float = 0.7
var chained := false


func _init() -> void:
	dodged_by = ["jump", "dash"]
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
	super()

func exit():
	super()
	chained = false
	committed = false

func _launch() -> void:
	_phase = Phase.AIR
	_air_t = 0.0
	var p: Player = enemy.player
	var vel := Vector3(p.velocity.x, 0, p.velocity.z)
	var target := p.global_position + Vector3.DOWN + vel * lead
	enemy.kinematic = true
	enemy.unstoppable = true
	enemy.velocity = enemy.ballistic_velocity(target, apex)
	enemy.play_anim("charge", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.9)

func _land() -> void:
	super()
	if chained:
		enemy.expose_weak(AbTongue.THROAT_OPEN)    # the sequence is over: its throat sac opens
