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
const GIVE := 3.4                 # m: nearer than this it drifts back as it winds up, so you see all of it and what it sends
const GIVE_SPEED := 3.0
const EDGE := 4.0                 # m from the island's edge it stops drifting back
const TWIN_GAP := 0.45            # s between two sent together
const AFTER_HIT := 1.2            # s at least from being hit to the next ring leaving
@export var ring := 0
var _late := false
var _twin := false                # it brings the upright one along (WispBoss.twin)
var _second := -1.0               # s until that one leaves


func enter():
	_late = false
	_twin = boss().twin
	boss().twin = false
	_second = -1.0
	windup = boss().wind_for(ring)
	boss().opening = false
	boss().last = ring
	_wind()


func _wind() -> void:
	_t = 0.0
	enemy.play_attack_anim(CLIPS[ring], windup)
	enemy.telegraph(windup)
	enemy.strike_in = windup + RingShot.FLIGHT
	enemy.winding = windup
	play_cue(CUES[ring], -3.0, CUE_LEN - windup)


func step(delta: float) -> void:
	if not enemy.player_alive():
		finish()
		return
	if _second >= 0.0:
		if boss().hurt:                          # the first one hit you: the other isn't sent
			done()
		elif not boss().holding():
			_second -= delta
			enemy.strike_in = maxf(_second, 0.0) + RingShot.FLIGHT
			if _second <= 0.0:
				_send(WispBoss.GATE, true)
				boss().last = WispBoss.GATE
				done()
		return
	if boss().holding():                         # the last ring still waits for you to land: this one starts over after it
		_late = true
		return
	if boss().hurt:
		boss().hurt = false
		if windup - _t < AFTER_HIT:              # never a second one while the first still has you
			windup = maxf(windup, AFTER_HIT)
			_late = true
	if _late:
		_late = false
		_wind()
	enemy.strike_in = windup - _t + RingShot.FLIGHT
	boss().hot[ring] = smoothstep(0.0, windup * 0.7, _t)
	if _twin:
		boss().hot[WispBoss.GATE] = boss().hot[ring]
	if _t >= windup:
		_send(ring)
		if _twin:
			_second = TWIN_GAP
			play_cue(CUES[WispBoss.GATE], -3.0, CUE_LEN - TWIN_GAP)
		else:
			done()


func physics_process(_delta: float):
	if enemy.player_alive() and enemy.distance_to_player() > FAR:
		enemy.move(enemy.direction_to_player(), enemy.run_speed)
	elif enemy.player_alive() and enemy.distance_to_player() < GIVE and _room():
		enemy.face_lock = enemy.direction_to_player().slide(Vector3.UP).normalized()
		enemy.move(-enemy.direction_to_player(), GIVE_SPEED)
	else:
		enemy.face_lock = Vector3.ZERO
		enemy.stop()


## Not back over the edge, with you after it.
func _room() -> bool:
	var isle := BossIsland.of(enemy)
	if isle == null:
		return true
	var out := (enemy.global_position - isle.global_position).slide(Vector3.UP)
	return out.length() < isle.radius() - EDGE or out.dot(enemy.direction_to_player()) > 0.0


func _send(which: int, second: bool = false) -> void:
	var b := boss()
	var shot := RingShot.new()
	shot.kind = which
	shot.twin = second
	shot.wide = enemy.distance_to_player() < CLOSE
	shot.damage = enemy.attack_damage * damage_mult
	shot.shooter = enemy
	shot.source_name = enemy.display_name
	shot.floor_y = enemy.floor_point().y
	shot.from = b.ring_at(which)
	if shot.wide:                                # (round the wisp itself, not where the clip has carried the ring)
		shot.from.x = enemy.global_position.x
		shot.from.z = enemy.global_position.z
		shot.off = b.ring_at(which) - shot.from
		shot.body = b.ring_basis(which)
	shot.look = b.ring_copy(which)
	enemy.get_parent().add_child(shot)
	b.send(which, shot)


func exit():
	super()
	enemy.face_lock = Vector3.ZERO
	boss().hot[ring] = 0.0
	if _twin:
		boss().hot[WispBoss.GATE] = 0.0
