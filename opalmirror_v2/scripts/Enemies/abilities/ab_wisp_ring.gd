extends AbWisp
class_name AbWispRing
## UNBROKEN WISP - one of its rings (WispBoss.LOW, HIGH, GATE), wound up and sent at you (RingShot): thrown when you are away from it,
## swelling out all round it when you are close. The next ring of the chain begins to wind up as this one leaves. The body says which it
## is before the ring does: it crouches over the low one, stretches up under the high one, draws back behind the upright one.
## Clips `low`, `high`, `gate` (wisp_boss_rig.py: the ring leaves at RELEASE 1.2 s, played to the wind-up).

const CUES := [preload("res://audio/sfx/enemy/ring_low.wav"), preload("res://audio/sfx/enemy/ring_high.wav"), preload("res://audio/sfx/enemy/ring_gate.wav")]
const CLIPS := ["low", "high", "gate"]
const CUE_LEN := 1.4              # s, each ends as the ring leaves
const CLOSE := 4.2                # m: nearer than this it bursts
const FAR := 7.0                  # m: farther than this it drifts in as it winds up
@export var ring := 0


func enter():
	_t = 0.0
	windup = boss().wind_for(ring)
	boss().opening = false
	boss().last = ring
	enemy.play_attack_anim(CLIPS[ring], windup)
	enemy.telegraph(windup)
	enemy.strike_in = windup + RingShot.FLIGHT
	enemy.winding = windup
	play_cue(CUES[ring], -3.0, CUE_LEN - windup)


func step(_delta: float) -> void:
	if not enemy.player_alive():
		finish()
		return
	enemy.strike_in = windup - _t + RingShot.FLIGHT
	boss().hot[ring] = smoothstep(0.0, windup * 0.7, _t)
	if _t >= windup:
		_send()
		done()


func physics_process(_delta: float):
	if enemy.player_alive() and enemy.distance_to_player() > FAR:
		enemy.move(enemy.direction_to_player(), enemy.run_speed)
	else:
		enemy.stop()


func _send() -> void:
	var b := boss()
	var shot := RingShot.new()
	shot.kind = ring
	shot.wide = enemy.distance_to_player() < CLOSE
	shot.damage = enemy.attack_damage * damage_mult
	shot.shooter = enemy
	shot.source_name = enemy.display_name
	shot.floor_y = enemy.floor_point().y
	shot.from = b.ring_at(ring)
	if shot.wide:                                # (round the wisp itself, not where the clip has carried the ring)
		shot.from.x = enemy.global_position.x
		shot.from.z = enemy.global_position.z
		shot.off = b.ring_at(ring) - shot.from
		shot.body = b.ring_basis(ring)
	shot.look = b.ring_copy(ring)
	enemy.get_parent().add_child(shot)
	b.send(ring, shot)


func exit():
	super()
	boss().hot[ring] = 0.0
