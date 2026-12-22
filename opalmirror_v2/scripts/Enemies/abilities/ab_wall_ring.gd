class_name AbWallRing
extends EnemyAbility
## THE OPALBUSTER BOSS - his walls ring. He claps his two fists of crystal together like a bell and every wall that stands answers in turn, nearest first and each passing
## it on to the next: it hums, a band lights up on it at the height its beam will have, and the beam (EyeBeam) sweeps through
## you: low = jump, high = slide under, floor to ceiling = dash through. As many beams as walls, so leaving them all up costs.
## The beams go through his other walls; the pit's stone stops them.

const HUM := 0.85                    # s a wall rings before its beam
const SWING := 1.5                   # rad the beam sweeps, half of it before you
const SWEEP := 0.95
const BEAT := 1.2                    # s from one beam to the next
const REST := 0.8
const CUE := preload("res://audio/sfx/enemy/opal_wreck.wav")
const HUMS := {0: 1.35, 1: 1.0, 2: 0.7}            # the hum's pitch says the height too
const VIOLET := [Color(0.1, 0.03, 0.16), Color(0.1, 0.03, 0.16), Color(0.42, 0.12, 0.62), Color(0.42, 0.12, 0.62),
		Color(0.85, 0.3, 0.8), Color(1.0, 0.5, 0.85), Color(1.0, 0.76, 0.95), Color(1.0, 0.94, 1.0)]
const VEIL := [Color(0.17, 0.05, 0.3), Color(0.9, 0.42, 1.0)]
const PINK := Color(1.0, 0.5, 0.85)

var boss: OpalBoss
var _t := 0.0
var _order: Array[CrystalWall] = []
var _kinds: Array[int] = []
var _beams: Array = []               # EyeBeam or null, one a wall
var _from: Array[float] = []
var _way: Array[float] = []
var _hummed: Array[bool] = []
var _clapped := false


func _init() -> void:
	committed = true
	needs_sight = false
	max_range = 60.0
	windup = WIND_STD


func enter():
	boss = enemy.get_node("Boss") as OpalBoss
	enemy.stop()
	_t = 0.0
	_order.clear()
	_kinds.clear()
	_beams.clear()
	_from.clear()
	_way.clear()
	_hummed.clear()
	_clapped = false
	var left := boss.walls()
	var at := enemy.global_position
	while not left.is_empty():
		left.sort_custom(func(a, b): return a.global_position.distance_to(at) < b.global_position.distance_to(at))
		_order.append(left.pop_front())
		at = _order.back().global_position
	if _order.is_empty():
		finish()
		return
	var bag: Array[int] = [0, 1, 2]
	bag.shuffle()
	for i in _order.size():
		_kinds.append(bag[i % 3])
		_beams.append(null)
		_from.append(0.0)
		_way.append(1.0 if randf() < 0.5 else -1.0)
		_hummed.append(false)
	enemy.play_attack_anim("clash", windup)
	boss.glow.charge("RL", windup, 0.05)
	enemy.telegraph(_beam_at(0) + SWEEP * 0.5)
	play_cue(CUE, -4.0, maxf(CUE.get_length() - windup, 0.0))


func _beam_at(i: int) -> float:
	return windup + HUM + i * BEAT


func physics_process(delta: float):
	enemy.stop()
	_t += delta
	if not enemy.player_alive():
		finish()
		return
	enemy.winding = maxf(windup - _t, 0.0)
	if not _clapped and _t >= windup:
		_clap()
	enemy.player.melee.keep_counter()
	var soon := 99.0
	for i in _order.size():
		var w := _order[i]
		if not is_instance_valid(w):
			continue
		var at := _beam_at(i)
		w.ring_color = PINK
		w.ring_y = float(EyeBeam.Y[_kinds[i]])
		w.ring = clampf((_t - at + HUM) / HUM, 0.0, 1.0) if _t < at else maxf(1.0 - (_t - at - SWEEP) / 0.2, 0.0) if _t > at + SWEEP else 1.0
		if _t >= at - HUM and not _hummed[i]:
			_hummed[i] = true
			Sfx.play_at("wall_ring", w.global_position + Vector3.UP * 1.5, 0.0, float(HUMS[_kinds[i]]))
		if _t < at:
			soon = minf(soon, at - _t + SWEEP * 0.5)
		elif _t < at + SWEEP:
			if _beams[i] == null:
				_open(i)
			var b: EyeBeam = _beams[i]
			if is_instance_valid(b):
				b.turn(_from[i] + _way[i] * SWING * clampf((_t - at) / SWEEP, 0.0, 1.0), delta)
				soon = minf(soon, b.eta(enemy.player))
		elif _beams[i] != null and is_instance_valid(_beams[i]):
			(_beams[i] as EyeBeam).queue_free()
	enemy.strike_in = soon
	if _t >= _beam_at(_order.size() - 1) + SWEEP + REST:
		finish()


func _clap() -> void:
	_clapped = true
	var at := enemy.floor_point() + enemy.direction_to_player().slide(Vector3.UP).normalized() * 2.7 \
			+ Vector3.UP * enemy.body_height * 1.02
	FX.burst(enemy.get_parent(), at, PINK, 26, 7.0, 0.13)
	FX.debris(enemy.get_parent(), at, CrystalWall.COLOR, 12, 4.5, 0.13, -10.0, 0.6)
	Sfx.play_at("opal_crash", at, -2.0, 1.25)
	Sfx.play_at("wall_ring", at, 0.0, 0.85)
	enemy.player.add_shake(0.4)


func _open(i: int) -> void:
	var w := _order[i]
	var b := EyeBeam.new()
	b.kind = _kinds[i]
	b.damage = enemy.attack_damage * damage_mult
	b.source = enemy
	b.source_name = enemy.display_name
	b.bands = VIOLET
	b.veil = VEIL
	for o in boss.walls():
		b.passes.append(o.get_rid())
	enemy.get_parent().add_child(b)
	b.global_position = w.global_position
	b.eye_at = w.global_position + Vector3.UP * float(EyeBeam.Y[b.kind])
	b.live = true
	b.strength = 1.0
	_from[i] = b._bearing(enemy.player) - _way[i] * SWING * 0.5
	b.angle = _from[i]
	_beams[i] = b
	Sfx.play_at("wisp_lance", w.global_position + Vector3.UP, 0.0, float(HUMS[b.kind]))


func exit():
	boss.glow.off()
	super.exit()
	for b in _beams:
		if b != null and is_instance_valid(b):
			b.queue_free()
	_beams.clear()
	for w in _order:
		if is_instance_valid(w):
			w.ring = 0.0
	_order.clear()
