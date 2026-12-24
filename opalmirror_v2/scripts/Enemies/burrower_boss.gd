extends Node
class_name BurrowerBoss
## THE ELDER BURROWER, the Sandstone boss (Dec 22 2026). Drayton asked for bosses that are "variants of existing enemies
## in the level that encourage long sequences of dodging attacks, combo buildups, unique mechanics, and skill
## expression". It is a first boss, so nothing in it needs a dodge counter (Drayton): every blow does its full damage, all the
## time, and it goes over on its back at the end of a hunt, whoever is fighting it (Drayton, Dec 23 2026: something "a bit
## more consistent", "at least for newer players"), for as long as the attacks you dodged add up to ("the number of dodges
## entirely determine the stun time").
##
##   ABOVE    a sequence of attacks: Sand Wave (jump), Scythe (slide under, or jump the low one), Bite (dash or slide).
##   HUNT     then it goes under and leaps out from beneath you again and again (AbHunt), leaving quicksand where it
##            came out. Only a dash gets you off a leap. After the last it overreaches and comes down on its back
##            (AbBeach): Exposed for LIE_MARK s for each dodge since the last time and each counter landed after one (the marks under its bar, NOTCHES at
##            most; being hit takes none away), and the marks run down as it lies there. No dodge at all: it doesn't fall.
## Get off the last leap and the next round is longer: more waves to a slam, a scythe that swings back low, more leaps.
## Let it hit you and the round stays as it was.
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
const NOTCHES := 10
const RAISE := 0.065              # m its body stands higher for each mark
const LIE_MARK := 1.0            # s on its back for each mark
const MARK := Color(0.94, 0.78, 0.5)

var enemy: Enemy
var round_n := 0
var clean := false               # you got off the last leap
var notch := 0                   # marks: dodges, and the counters after them, since it was last on its back
var _owed := false               # a dodge whose counter hasn't landed yet
var _heard: Player              # whose dodges are counted
var _stuck := 0.0
var _skel: Skeleton3D
var _bones: Array[int] = []


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.boss_mark_color = MARK
	enemy.boss_marks.resize(NOTCHES)
	enemy.boss_marks.fill(0.0)
	enemy.countered.connect(_on_countered)
	_set_round.call_deferred(0)


func next_round() -> void:
	_set_round(round_n + (1 if clean else 0))
	clean = false


func _set_round(n: int) -> void:
	round_n = n
	notch = 0
	_owed = false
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


## You dodged one of its attacks: a mark more, a second more on its back. It never stops an attack or staggers it, so
## it is the same every time.
func _on_dodged(_kind: String) -> void:
	if enemy.is_dead or enemy.state_machine.current_state is AbBeach or enemy.state_machine.current_state is EnemyWander:
		return
	_owed = true
	_mark()


## The counter after a dodge landed: one more, once a dodge however many passes the strike has. The last leap's counter often
## lands as it goes over, so it still counts then.
func _on_countered() -> void:
	if not _owed or enemy.is_dead:
		return
	_owed = false
	var beach := enemy.state_machine.current_state as AbBeach
	if (beach == null or beach.phase != AbBeach.Phase.DIVE) and _mark() and beach:
		beach.extend(LIE_MARK)


func _mark() -> bool:
	if notch >= NOTCHES:
		return false
	notch += 1
	if not enemy.state_machine.current_state is AbBeach:
		_marks()
	var full := notch == NOTCHES
	var at := enemy.floor_point()
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.3, SandWave.DUST, 24 if full else 10, 4.0, 0.18, -10.0, 0.7)
	Sfx.play_at("elder_hauled" if full else "burrow", at + Vector3.UP, -1.0 if full else -5.0, 1.0 if full else 0.9 + 0.05 * notch)
	return true


## s it lies on its back this time.
func lie_time() -> float:
	return LIE_MARK * notch


## The marks are the clock while it lies there (Drayton: "the gold bars can slowly deplete and act as a timer"): the last
## one runs down first. `left`: s to go.
func run_down(left: float) -> void:
	for i in NOTCHES:
		enemy.boss_marks[i] = clampf(left / LIE_MARK - i, 0.0, 1.0)


func _marks() -> void:
	for i in NOTCHES:
		enemy.boss_marks[i] = 1.0 if i < notch else 0.0


func _count_marks(delta: float) -> void:
	if _heard == null and is_instance_valid(enemy.player):
		_heard = enemy.player
		_heard.melee.dodged.connect(_on_dodged)
	# the more you have dodged, the taller it stands out of the sand; it bears down again for its attacks
	if enemy.model:
		var want := RAISE * notch if enemy.state_machine.current_state is EnemyChase else 0.0
		enemy.model.raise = lerpf(enemy.model.raise, want, 1.0 - exp(-delta * (5.0 if want > enemy.model.raise else 9.0)))


func _process(delta: float) -> void:
	if enemy == null or enemy.is_dead:
		return
	_count_marks(delta)
	# hide behind a pillar or stay out of its reach and it goes under and comes for you
	if enemy.state_machine.current_state is EnemyChase and enemy.attack_timer <= 0.0 and absf(enemy.height_gap()) < 1.5:
		_stuck += delta
		if _stuck > STUCK_TIME:
			_stuck = 0.0
			come_after(false)
	else:
		_stuck = 0.0
