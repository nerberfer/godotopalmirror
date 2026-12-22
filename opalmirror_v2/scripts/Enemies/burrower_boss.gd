extends Node
class_name BurrowerBoss
## THE ELDER BURROWER, the Sandstone boss (Dec 22 2026). Drayton asked for bosses that are "variants of existing enemies
## in the level that encourage long sequences of dodging attacks, combo buildups, unique mechanics, and skill
## expression". It is a first boss, so nothing in it needs a dodge counter (Drayton): every blow does its full damage, all the
## time, and the hunt opens it up for anyone. Counters are a second, quicker way there: "i do like the idea of dodge counters
## being added in again i just don't want the player's ability to damage the enemy to be gated by hitting 4 successful
## dodge counters".
##
##   ABOVE    a sequence of attacks: Sand Wave (jump), Scythe (slide under, or jump the low one), Bite (dash or slide).
##            Each counter strike hauls it a notch out of the sand (the marks under its bar), each hit on you digs it back in
##            one. NOTCHES of them and it is dragged right out onto its back there and then, without the hunt.
##   HUNT     then it goes under and leaps out from beneath you again and again (AbHunt), leaving quicksand where it
##            came out. Only a dash gets you off a leap. Get off the last one and it overreaches and comes down on its back (AbBeach): Exposed. Let that
##            one hit you and it digs itself in unhurt.
## Every time it has been on its back the next round is longer: more waves to a slam, a scythe that swings back low,
## more leaps.
##
## A child node of the enemy, named "Boss".

const STUCK_TIME := 2.5          # s you can keep out of its sight or reach before it comes after you (AbHunt, one leap)
const SEQUENCES := [
	[["SandWave", "Scythe", "Bite", "Hunt"], ["Scythe", "SandWave", "Bite", "Hunt"], ["Bite", "Scythe", "SandWave", "Hunt"]],
	[["SandWave", "Bite", "Scythe", "Bite", "Hunt"], ["Scythe", "Bite", "SandWave", "Scythe", "Hunt"], ["Bite", "SandWave", "Scythe", "SandWave", "Hunt"]],
	[["SandWave", "Scythe", "Bite", "Scythe", "Hunt"], ["Scythe", "Bite", "SandWave", "Scythe", "Hunt"], ["Bite", "SandWave", "Scythe", "Bite", "Hunt"]],
]
const SCYTHES := [["both", "low", "high"], ["both", "both", "triple"], ["triple"]]
const WAVES := [2, 2, 3]
const LEAPS := [4, 5, 6]
const LEAP_GAP := [1.25, 1.2, 1.15]
const NOTCHES := 4
const RAISE := 0.17              # m its body stands higher for each notch
const ONE_STRIKE := 0.5          # s: the passes and the cleave of one counter haul it once
const HURT_GRACE := 1.0          # s: one attack digs it in once
const MARK := Color(0.94, 0.78, 0.5)

var enemy: Enemy
var round_n := 0                 # times it has been on its back
var notch := 0
var _struck := false             # a counter strike landed
var _strike_grace := 0.0
var _hp_was := -1.0
var _max_was := 0.0
var _grace := 0.0
var _stuck := 0.0
var _skel: Skeleton3D
var _bones: Array[int] = []


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.boss_mark_color = MARK
	enemy.boss_marks.assign([0.0, 0.0, 0.0, 0.0])
	enemy.countered.connect(func() -> void: _struck = true)      # (hauled in _process, not in the middle of the blow)
	_set_round.call_deferred(0)


func next_round() -> void:
	_set_round(round_n + 1)


func _set_round(n: int) -> void:
	round_n = n
	notch = 0
	_marks()
	var i := mini(n, SEQUENCES.size() - 1)
	enemy.sequences = SEQUENCES[i]
	enemy._seq = []
	(enemy.state_machine.get_node("SandWave") as AbSandWave).waves = WAVES[i]
	(enemy.state_machine.get_node("Scythe") as AbScythe).set_kinds(SCYTHES[i])
	_hunt().leaps = LEAPS[i]
	_hunt().gap = LEAP_GAP[i]


func _hunt() -> AbHunt:
	return enemy.state_machine.get_node("Hunt") as AbHunt


## It comes after you underground with one leap that opens nothing. `under`: it is down there already.
func come_after(under: bool) -> void:
	_hunt().chase(under)
	enemy.state_machine.transition_to("Hunt")


## Its body as drawn, for the strikes (Enemy.parts), while it leaps or lies: the upright body stands at one spot, and
## Drayton couldn't hit it as it flailed on the floor (Dec 22 2026).
func _physics_process(_delta: float) -> void:
	var st := enemy.state_machine.current_state
	if enemy.is_dead or enemy.collision_layer == 0 or not (st is AbBeach or (st is AbHunt and (st as AbHunt).leaping())):
		if not enemy.parts.is_empty():
			enemy.parts = PackedVector3Array()
		return
	enemy.parts = body_points()


func body_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	if _skel == null:
		for sk in enemy.model.find_children("*", "Skeleton3D", true, false):
			_skel = sk
			for i in range(0, 51, 2):
				var b := _skel.find_bone("W%02d" % i)
				if b >= 0:
					_bones.append(b)
	if _skel == null:
		return out
	var floor_y := enemy.floor_point().y
	for b in _bones:
		var at := (_skel.global_transform * _skel.get_bone_global_pose(b)).origin
		if at.y > floor_y:
			out.append(at)
	return out


## Fighting above ground: counters haul it, its hits dig it back in.
func _rooted() -> bool:
	var st := enemy.state_machine.current_state
	return not (st is AbHunt or st is AbBeach or st is EnemyWander)


func _haul() -> void:
	notch += 1
	_marks()
	var at := enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), at, 1.4 + 0.3 * notch, SandWave.DUST)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.3, SandWave.DUST, 14 + 6 * notch, 4.0 + notch, 0.18, -10.0, 0.7)
	if enemy.player_alive():
		enemy.player.add_shake(0.16 + 0.05 * notch)
	if notch >= NOTCHES:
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


func _count_notches(delta: float) -> void:
	_grace -= delta
	_strike_grace -= delta
	if _struck:
		_struck = false
		if _rooted() and _strike_grace <= 0.0:
			_strike_grace = ONE_STRIKE
			_haul()
	if is_instance_valid(enemy.player):
		var hc := enemy.player.health_component
		if hc.MaxHealth != _max_was:         # (a level or a change of gear, not a blow)
			_max_was = hc.MaxHealth
			_hp_was = -1.0
		if _hp_was >= 0.0 and hc.health < _hp_was - 0.5 and _grace <= 0.0 and _rooted():
			_grace = HURT_GRACE
			_dig_in()
		_hp_was = hc.health
	# the further out it is, the taller it stands; it bears down again for its attacks
	if enemy.model:
		var want := RAISE * notch if enemy.state_machine.current_state is EnemyChase else 0.0
		enemy.model.raise = lerpf(enemy.model.raise, want, 1.0 - exp(-delta * (5.0 if want > enemy.model.raise else 9.0)))


func _process(delta: float) -> void:
	if enemy == null or enemy.is_dead:
		return
	_count_notches(delta)
	# hide behind a pillar or stay out of its reach and it goes under and comes for you
	if enemy.state_machine.current_state is EnemyChase and enemy.attack_timer <= 0.0 and absf(enemy.height_gap()) < 1.5:
		_stuck += delta
		if _stuck > STUCK_TIME:
			_stuck = 0.0
			come_after(false)
	else:
		_stuck = 0.0
