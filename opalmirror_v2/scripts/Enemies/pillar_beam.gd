class_name PillarBeam
extends Node3D
## THE OPALBUSTER BOSS - one shot from one of his pillars (OpalPillar). They fire on their own all through the fight (OpalBoss
## fires them, one at a time) and in a row when he claps (AbPillarRing). Drayton, Dec 22 2026: "their attacks should also fire
## more often and be more telegraphed". So for WARN s before it fires:
##   - light climbs its veins to the height of the shot and burns there, and shards circle in on it: they touch it = it fires
##   - that height is the beam's: at its foot = jump, at head height = slide, floor to over your head = dash through
##   - a thin line at that height shows where the beam will start; it swings from there through you
##   - it hums, higher for a high one
## It waits, fully lit, while one of the boss's own blows is about to land (OpalBoss.beam_may_fire): one thing to dodge at a time.

const WARN := 1.5
const AIMED := 0.4                    # s before it fires that the line stops following you
const SWING := 1.5                    # rad the beam sweeps, half of it before you
const SWEEP := 0.95
const HOLD_MAX := 4.0                 # s it waits lit before it gives up
const HUMS := {0: 1.35, 1: 1.0, 2: 0.7}            # the hum's pitch says the height too
const VIOLET := [Color(0.1, 0.03, 0.16), Color(0.1, 0.03, 0.16), Color(0.42, 0.12, 0.62), Color(0.42, 0.12, 0.62),
		Color(0.85, 0.3, 0.8), Color(1.0, 0.5, 0.85), Color(1.0, 0.76, 0.95), Color(1.0, 0.94, 1.0)]
const VEIL := [Color(0.17, 0.05, 0.3), Color(0.9, 0.42, 1.0)]
const PINK := Color(1.0, 0.5, 0.85)

var pillar: OpalPillar
var boss: OpalBoss
var kind := 0
var damage := 10.0
var beam: EyeBeam
var _t := 0.0
var _held := 0.0
var _way := 1.0
var _from := 0.0
var _fired := -1.0                    # s since it fired
var _spark := 0.0


static func from(p: OpalPillar, by: OpalBoss, height: int, dmg: float) -> PillarBeam:
	var b := PillarBeam.new()
	b.pillar = p
	b.boss = by
	b.kind = height
	b.damage = dmg
	p.get_parent().add_child(b)
	b.global_position = p.global_position
	return b


## Lit and only waiting for him to get out of the way.
func ready_to_fire() -> bool:
	return _fired < 0.0 and _t >= WARN


func _ready() -> void:
	add_to_group("PillarBeam")
	_way = 1.0 if randf() < 0.5 else -1.0
	pillar.ring_kind = kind
	pillar.ring_color = PINK
	beam = EyeBeam.new()
	beam.kind = kind
	beam.damage = damage
	beam.source = boss.enemy
	beam.source_name = boss.enemy.display_name
	beam.bands = VIOLET
	beam.veil = VEIL
	add_child(beam)
	beam.eye_at = pillar.global_position + Vector3.UP * float(EyeBeam.Y[kind])
	Sfx.play_at("wall_ring", pillar.global_position + Vector3.UP * 1.5, 1.0, float(HUMS[kind]))


func _physics_process(delta: float) -> void:
	if not is_instance_valid(pillar) or pillar._gone or not is_instance_valid(boss.enemy) or boss.enemy.is_dead \
			or not boss.enemy.player_alive():
		queue_free()
		return
	beam.passes.clear()
	for o in boss.pillars():
		beam.passes.append(o.get_rid())
	if _fired < 0.0:
		_t += delta
		var u := clampf(_t / WARN, 0.0, 1.0)
		pillar.ring = u
		if _t < WARN - AIMED or _t > WARN:
			_from = beam._bearing(boss.enemy.player) - _way * SWING * 0.5
		beam.strength = 0.35 + 0.65 * u
		beam.turn(_from, delta)
		if _t >= WARN:
			if boss.beam_may_fire():
				_fire()
			else:
				_held += delta
				if _held > HOLD_MAX:
					queue_free()
		return
	_fired += delta
	pillar.ring = 1.0 if _fired < SWEEP else maxf(1.0 - (_fired - SWEEP) / 0.2, 0.0)
	beam.turn(_from + _way * SWING * clampf(_fired / SWEEP, 0.0, 1.0), delta)
	_spark -= delta
	if _fired < SWEEP and _spark <= 0.0:                    # it splinters where it leaves the crystal and where it strikes
		_spark = 0.05
		FX.burst(get_parent(), beam.eye_at + beam.dir() * OpalPillar.FLAT, PINK, 3, 3.0, 0.1, -2.0, 0.3)
		if beam._limit < EyeBeam.REACH:
			FX.burst(get_parent(), beam.eye_at + beam.dir() * (beam._limit - 0.1), PINK, 4, 3.5, 0.11, -6.0, 0.4)
	if _fired >= SWEEP:
		beam.live = false
		beam.strength = 0.0
	if _fired >= SWEEP + 0.2:
		queue_free()


func _fire() -> void:
	_fired = 0.0
	beam.live = true
	beam.strength = 1.0
	boss.beam_fired()
	Sfx.play_at("wisp_lance", pillar.global_position + Vector3.UP, 1.0, float(HUMS[kind]))
	FX.burst(get_parent(), beam.eye_at + beam.dir() * OpalPillar.RADIUS, PINK, 14, 5.0, 0.12)


func _exit_tree() -> void:
	if is_instance_valid(pillar):
		pillar.ring = 0.0
