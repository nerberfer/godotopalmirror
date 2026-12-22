extends Node
class_name BurrowerBoss
## THE ELDER BURROWER, the Sandstone boss (Dec 22 2026). Drayton asked for bosses that are "variants of existing enemies
## in the level that encourage long sequences of dodging attacks, combo buildups, unique mechanics, and skill
## expression". The Elder Geodeback teaches long combos; this one teaches the dodge counter.
##
##   ROOTED   dug into the sand. Its hide turns blows (HIDE of the damage gets through), but a counter strikes home
##            and hauls it a notch out of the ground. Any hit it lands digs it back in a notch.
##            Attacks come in sequences: Sand Wave (jump), Scythe (slide under, or jump the low one), Bite (dash or
##            slide). The counters carry one combo through all of it.
##   BEACHED  NOTCHES counters and it is dragged right out (AbBeach): Exposed, every hit in full. The combo you built is
##            what makes this window count.
##   HUNT     it dives and leaps out from under you, again and again (AbHunt), then digs itself in anew.
## Every round is longer: more waves to a slam, a scythe that swings back low, more leaps.
##
## A child node of the enemy, named "Boss". The boss bar shows the notches (Enemy.boss_marks).

const NOTCHES := 4
const HIDE := 0.25               # of a blow that lands while it is dug in
const RAISE := 0.17              # m its body stands higher for each notch
const ONE_STRIKE := 0.5         # s: the passes and the cleave of one counter haul it once
const HURT_GRACE := 1.0          # s: one attack digs it in once
const STUCK_TIME := 2.5          # s you can keep out of its sight or reach before it comes after you (AbHunt, one leap)
const MARK := Color(0.94, 0.78, 0.5)

const SEQUENCES := [
	[["SandWave", "Scythe", "Bite"], ["Scythe", "SandWave", "Bite"], ["Bite", "Scythe", "SandWave"]],
	[["SandWave", "Bite", "Scythe"], ["Scythe", "Bite", "SandWave"], ["Bite", "SandWave", "Scythe"]],
	[["SandWave", "Scythe", "SandWave"], ["Scythe", "Bite", "Scythe"], ["Bite", "SandWave", "Scythe"]],
]
const SCYTHES := [["high", "low"], ["both", "high", "both"], ["both"]]
const WAVES := [1, 2, 3]
const LEAPS := [3, 4, 5]

var enemy: Enemy
var notch := 0
var round_n := 0                 # times it has been beached
var open := false                # beached: every blow in full
var rooted := true               # dug in: counters haul it, its hits dig it back in
var _struck := false             # a counter strike landed this frame
var _strike_grace := 0.0
var _hp_was := -1.0
var _max_was := 0.0
var _grace := 0.0
var _stuck := 0.0


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.hide = _through
	enemy.boss_mark_color = MARK
	enemy.boss_marks.assign([0.0, 0.0, 0.0, 0.0])
	_set_round.call_deferred(0)


func _set_round(n: int) -> void:
	round_n = n
	var i := mini(n, SEQUENCES.size() - 1)
	enemy.sequences = SEQUENCES[i]
	enemy._seq = []
	(enemy.state_machine.get_node("SandWave") as AbSandWave).waves = WAVES[i]
	(enemy.state_machine.get_node("Scythe") as AbScythe).set_kinds(SCYTHES[i])
	(enemy.state_machine.get_node("Hunt") as AbHunt).leaps = LEAPS[i]


## The share of a blow that gets through its hide. Counters strike home; anything else glances off in a spit of sand.
func _through(attack: Attack) -> float:
	if open:
		return 1.0
	if attack.status_tick:
		return HIDE
	var pl := attack.attacker as Player if attack.attacker != null and is_instance_valid(attack.attacker) else null
	if pl and pl.melee and attack.slashed and pl.melee._step_counter:
		_struck = true                   # (hauled in _process: not in the middle of the blow, which may kill it)
		return 1.0
	var at := enemy.center() + enemy.direction_to_player() * enemy.body_radius
	FX.debris(enemy.get_parent(), at, SandWave.DUST, 5, 2.2, 0.12)
	Sfx.play_at("hit_stone", at, -5.0, 0.75)
	return HIDE


func _haul() -> void:
	notch += 1
	_marks()
	var at := enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), at, 1.4 + 0.3 * notch, SandWave.DUST)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.3, SandWave.DUST, 14 + 6 * notch, 4.0 + notch, 0.18, -10.0, 0.7)
	if enemy.player_alive():
		enemy.player.add_shake(0.16 + 0.05 * notch)
	if notch >= NOTCHES:
		round_n += 1
		enemy.state_machine.transition_to("Beach")
		return
	Sfx.play_at("elder_hauled", enemy.center(), -1.0, 0.92 + 0.06 * notch)
	# wrenched up, unless an attack is on its way (nothing but the last notch stops one)
	var cur := enemy.state_machine.current_state
	var coming: bool = enemy.winding > 0.0 or (cur.has_method("pending") and cur.pending())
	if not coming:
		enemy.state_machine.transition_to("Hauled")
	elif enemy.model:
		enemy.model.press(-3.0)


## It hurt you: it digs itself back in a notch.
func _dig_in() -> void:
	if notch <= 0:
		return
	notch -= 1
	_marks()
	FX.puffs(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.2, SandWave.DUST, 10, 1.6, 0.35)
	Sfx.play_at("burrow", enemy.floor_point(), -2.0, 1.2)


func _marks() -> void:
	for i in NOTCHES:
		enemy.boss_marks[i] = 1.0 if i < notch else 0.0


## Dug in afresh after the hunt.
func root() -> void:
	open = false
	rooted = true
	notch = 0
	_marks()
	_set_round(round_n)


func _process(delta: float) -> void:
	if enemy == null or enemy.is_dead:
		return
	_grace -= delta
	_strike_grace -= delta
	if _struck:
		_struck = false
		if rooted and _strike_grace <= 0.0:
			_strike_grace = ONE_STRIKE
			_haul()
	if enemy.player:
		var hc := enemy.player.health_component
		var hp := hc.health
		if hc.MaxHealth != _max_was:         # (a level or a change of gear, not a blow)
			_max_was = hc.MaxHealth
			_hp_was = -1.0
		if _hp_was >= 0.0 and hp < _hp_was - 0.5 and _grace <= 0.0 and rooted \
				and not enemy.state_machine.current_state is EnemyWander:
			_grace = HURT_GRACE
			_dig_in()
		_hp_was = hp
	# the further out it is, the taller it stands; it bears down again for its attacks
	if enemy.model:
		var idle := enemy.state_machine.current_state is EnemyChase
		var want := RAISE * notch if rooted and idle else 0.0
		enemy.model.raise = lerpf(enemy.model.raise, want, 1.0 - exp(-delta * (5.0 if want > enemy.model.raise else 9.0)))
	# hide behind a pillar or stay out of its reach and it goes under and comes for you
	if rooted and enemy.state_machine.current_state is EnemyChase and enemy.attack_timer <= 0.0 \
			and absf(enemy.height_gap()) < 1.5:
		_stuck += delta
		if _stuck > STUCK_TIME:
			_stuck = 0.0
			enemy.state_machine.transition_to("Hunt")
	else:
		_stuck = 0.0
