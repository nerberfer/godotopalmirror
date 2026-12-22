class_name OpalBoss
extends Node
## THE OPALBUSTER BOSS (Dec 22 2026), a child node named "Boss". Drayton's idea: "attacks that force players to keep extended
## airtime (jump, dash, and a couple of wall jumps on crystal walls that he throws)", and "the stun goal should also be getting
## him to charge into his own crystal walls". So his walls are both your way up and your way to open him, and every stun costs
## you some of them:
##   WALLS    (AbWallThrow)   he throws them where you stand, so you choose where they go
##   CLUBS    (AbClubs)       his three blows in a changing order, up close
##   RING     (AbWallRing)    every wall left standing rings in turn and throws a beam: hoarding them costs
##   FLOOR    (AbLiveFloor)   the floor goes live: stay off it, walls and all
##   BACK     (AbBackstep)    a leap back before each big one, so you see all of him
##   CHARGE   (AbWallCharge)  only his walls stop him; smash enough of them and he lies stunned
## He takes full damage all the time and more while stunned (Drayton agreed). A stage a third of his health: more walls,
## more of each attack, more walls to stun him.

const SEQUENCES := [
	[["Back", "Walls", "Clubs", "Back", "Floor", "Back", "Charge"]],
	[["Back", "Walls", "Back", "Ring", "Clubs", "Back", "Floor", "Back", "Charge"],
			["Back", "Walls", "Clubs", "Back", "Floor", "Back", "Ring", "Back", "Charge"]],
	[["Back", "Walls", "Back", "Ring", "Back", "Floor", "Clubs", "Back", "Charge"],
			["Back", "Walls", "Clubs", "Back", "Ring", "Back", "Floor", "Back", "Charge"]],
]
const WALLS := [2, 3, 4]          # he throws until this many stand
const NEED := [1, 2, 3]           # walls he has to go through to be stunned
const GIVE_UP := 4.0              # s he follows you for his clubs before he goes on to the next thing
const MARK := Color(0.85, 0.55, 1.0)

var enemy: Enemy
var stage := 0
var middle := Vector3.ZERO        # the pit's floor, where he was put
var smashed := 0
var _chase := 0.0
var glow: ClubGlow                # which fist is coming


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.boss_mark_color = MARK
	enemy.killed.connect(func(_e: Enemy) -> void:
		for w in CrystalWall.all_of(enemy):
			w.shatter(Vector3.ZERO))
	_begin.call_deferred()


func _begin() -> void:
	middle = enemy.floor_point()
	var m := enemy.model as EnemyModel
	glow = ClubGlow.new()
	enemy.add_child(glow)
	if m:
		glow.setup(m)
	enemy.sequences = SEQUENCES[0]
	reset_marks()


func walls() -> Array[CrystalWall]:
	return CrystalWall.all_of(enemy)


func need() -> int:
	return int(NEED[stage])


func reset_marks() -> void:
	smashed = 0
	_marks()


## He went through one of his walls. True: that was the last one he could take.
func smash() -> bool:
	smashed += 1
	_marks()
	return smashed >= need()


func _marks() -> void:
	var m: Array[float] = []
	for i in need():
		m.append(1.0 if i < smashed else 0.0)
	enemy.boss_marks = m


func _physics_process(delta: float) -> void:
	if enemy.is_dead:
		return
	var hc := enemy.health_component
	var now := clampi(int((1.0 - hc.health / maxf(hc.MaxHealth, 1.0)) * 3.0), 0, 2)
	var st := enemy.state_machine.current_state
	if now > stage and st is EnemyChase and enemy._seq.is_empty():      # once this round is over, a stage at a time: no
		stage += 1                                                      # round is cut short of its charge, no stage skipped
		enemy.sequences = SEQUENCES[stage]
		_marks()
	# you keep away from his clubs: on with the next thing
	if st is EnemyChase and not enemy._seq.is_empty() and String(enemy._seq[0]) == "Clubs" and enemy.attack_timer <= 0.0:
		_chase += delta
		if _chase > GIVE_UP:
			enemy._seq.pop_front()
			_chase = 0.0
	else:
		_chase = 0.0
