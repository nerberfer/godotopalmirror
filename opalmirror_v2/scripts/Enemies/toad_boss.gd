extends Node
class_name ToadBoss
## THE GULPING MOSSBACK, the Grotto's Toad boss (Dec 22 2026). Drayton wanted floor 4's bosses "mechanically more difficult than those on
## floor 2 but also still possible to no-hit for a very seasoned player", teaching "more complicated mechanics", and picked the gulp out of
## five ideas ("i like the gulp"). What it teaches: some things you can't dodge: read the opening and hit.
##
##   DODGES   a run of attacks, each answered by one move: tongue lash (slide or duck under), claw swipe (jump), leaping bite (dash
##            out of its path). It is never Exposed in them.
##   GULP     then it hops back, stares, and snaps you in on its tongue, which nothing avoids (AbGulp). Swing as your ring closes and you
##            wedge its jaws; two more hits on the beat tear them open, and it lies stunned, Exposed. Swing too early or not at all and
##            it chews you; miss a beat in its jaws and it spits you across the pit.
## Every gulp you win makes the next run longer (DODGES). Below half its health the runs are longer again, the lash can whip back, and
## the gulp comes twice (AbGulp.twice).
## Plain hits do their full damage at any time (Drayton, of the Elder Burrower: "i just don't want the player's ability to damage the
## enemy to be gated").
##
## A child node of the enemy, named "Boss".

const DODGES := [2, 3, 3, 4]             # attacks before a gulp, by the gulps you have won, above half its health
const DODGES_LOW := [4, 5, 6]            # ...and below
const CLAW_NEAR := 4.4                   # m: it claws only at someone this close...
const CLAW_GIVE_UP := 6.0                # ...and does something else if you back off before it starts
const CLAW_ODDS := 0.6
const AGAIN_ODDS := 0.65                 # below half health: a lash that whips back

var enemy: Enemy
var won := 0                             # gulps won in this half of its health
var low := false
var left := 2                            # attacks to go before the gulp
var next := ""
var last := ""
var _was: State = null


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.sequences = [["Lash"]]         # (it always has its next attack set: _choose)
	_begin.call_deferred()


func _begin() -> void:
	gulp().over.connect(_on_gulp_over)
	_choose()


func gulp() -> AbGulp:
	return enemy.state_machine.get_node("Gulp") as AbGulp


func _process(_delta: float) -> void:
	if enemy == null or enemy.is_dead:
		return
	var hp := enemy.health_component
	if not low and hp.health < hp.MaxHealth * 0.5:
		low = true
		won = 0
		left = maxi(left, 1)
	var st := enemy.state_machine.current_state
	if st != _was:
		_was = st
		if st is AbBossLash or st is AbBossClaw or st is AbLunge:
			last = String(st.name)
			left -= 1
			_choose()
	if st is EnemyChase:
		var d := enemy.distance_to_player()
		if next == "Claw" and (d > CLAW_GIVE_UP or enemy.height_gap() > EnemyWander.BOSS_WAKE_GAP + 1.0):    # (up over its head, too)
			_set_next("Lunge" if last == "Lash" else "Lash")
		enemy._seq = [next]


func _choose() -> void:
	if left <= 0:
		_set_next("Gulp")
		return
	var near := enemy.distance_to_player() < CLAW_NEAR if enemy.player else false
	if near and last != "Claw" and randf() < CLAW_ODDS:
		_set_next("Claw")
	elif last == "Lash":
		_set_next("Lunge")
	elif last == "Lunge":
		_set_next("Lash")
	else:
		_set_next("Lash" if randf() < 0.5 else "Lunge")


func _set_next(n: String) -> void:
	next = n
	enemy._seq = [n]
	if n == "Lash":
		(enemy.state_machine.get_node("Lash") as AbBossLash).again = low and randf() < AGAIN_ODDS
	elif n == "Gulp":
		gulp().twice = low


## A gulp is over: won (its jaws smashed), lost (you were chewed), or it never had you (`missed`: a pillar took the tongue).
func _on_gulp_over(smashed: bool, missed: bool) -> void:
	last = ""
	if missed:
		left = 0
		_choose()
		return
	if smashed:
		won += 1
	var runs := DODGES_LOW if low else DODGES
	left = runs[mini(won, runs.size() - 1)]
	_choose()
