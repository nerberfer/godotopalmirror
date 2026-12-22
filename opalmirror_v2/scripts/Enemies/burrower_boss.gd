extends Node
class_name BurrowerBoss
## THE ELDER BURROWER, the Sandstone boss (Dec 22 2026). Drayton asked for bosses that are "variants of existing enemies
## in the level that encourage long sequences of dodging attacks, combo buildups, unique mechanics, and skill
## expression". It is a first boss, so nothing in it needs a dodge counter (Drayton): it teaches dodging one thing after
## another, any way that works.
##
##   ABOVE    a sequence of attacks: Sand Wave (jump), Scythe (slide under, or jump the low one), Bite (dash or slide).
##            Every blow does its full damage.
##   HUNT     then it goes under and leaps out from beneath you again and again (AbHunt), leaving quicksand where it
##            came out. Get off the last leap and it overreaches and comes down on its back (AbBeach): Exposed. Let that
##            one hit you and it digs itself in unhurt.
## Every time it has been on its back the next round is longer: more waves to a slam, a scythe that swings back low,
## more leaps.
##
## A child node of the enemy, named "Boss".

const STUCK_TIME := 2.5          # s you can keep out of its sight or reach before it comes after you (AbHunt, one leap)
const SEQUENCES := [
	[["SandWave", "Scythe", "Bite", "Hunt"], ["Scythe", "SandWave", "Bite", "Hunt"], ["Bite", "Scythe", "SandWave", "Hunt"]],
	[["SandWave", "Bite", "Scythe", "Hunt"], ["Scythe", "Bite", "SandWave", "Hunt"], ["Bite", "SandWave", "Scythe", "Hunt"]],
	[["SandWave", "Scythe", "SandWave", "Hunt"], ["Scythe", "Bite", "Scythe", "Hunt"], ["Bite", "SandWave", "Scythe", "Hunt"]],
]
const SCYTHES := [["high", "low"], ["both", "high", "both"], ["both"]]
const WAVES := [1, 2, 3]
const LEAPS := [3, 4, 5]

var enemy: Enemy
var round_n := 0                 # times it has been on its back
var _stuck := 0.0
var _skel: Skeleton3D
var _bones: Array[int] = []


func _ready() -> void:
	enemy = get_parent() as Enemy
	_set_round.call_deferred(0)


func next_round() -> void:
	_set_round(round_n + 1)


func _set_round(n: int) -> void:
	round_n = n
	var i := mini(n, SEQUENCES.size() - 1)
	enemy.sequences = SEQUENCES[i]
	enemy._seq = []
	(enemy.state_machine.get_node("SandWave") as AbSandWave).waves = WAVES[i]
	(enemy.state_machine.get_node("Scythe") as AbScythe).set_kinds(SCYTHES[i])
	_hunt().leaps = LEAPS[i]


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


func _process(delta: float) -> void:
	if enemy == null or enemy.is_dead:
		return
	# hide behind a pillar or stay out of its reach and it goes under and comes for you
	if enemy.state_machine.current_state is EnemyChase and enemy.attack_timer <= 0.0 and absf(enemy.height_gap()) < 1.5:
		_stuck += delta
		if _stuck > STUCK_TIME:
			_stuck = 0.0
			come_after(false)
	else:
		_stuck = 0.0
