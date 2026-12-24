class_name OpalStalk
extends EnemyChase
## The Opalbuster boss coming after you: he gallops you down, faster than you run, round his own pillars (OpalPath), and only
## walks once he is near. He stops stop_distance off, all of him in view (AbDuel does the rest). Drayton, Dec 22 2026: "he should be running the player down enough that they can't attack super
## consistently (they should be focused on dodging and avoidance instead)".

const GALLOP := 8.4                   # m/s (you run 6.2)
const GALLOP_CLIP := 11.0             # what the charge's clip was made for
const FAR := 7.5                      # m of way left: he gallops from here...
const NEAR := 6.0                     # ... until here

const PAUSE := 0.3                    # s at most between his attacks (EnemyAbility.RECOVER_MIN is 0.9; every one of his winds up
                                      # for longer than a counter takes to land)

var _fast := false
var _far := 0.0


func enter():
	super.enter()
	_fast = false
	enemy.attack_timer = minf(enemy.attack_timer, PAUSE)


func physics_process(_delta: float):
	if _hold or not enemy.player_alive():
		enemy.stop()
		return
	var boss := enemy.get_node("Boss") as OpalBoss
	var w := boss.way_to(enemy.player.global_position)
	_far = w.w
	if enemy.distance_to_player() < stop_distance and enemy.can_see_player():
		enemy.stop()
		_pace(false)
		return
	_pace(_far > (NEAR if _fast else FAR))
	enemy.move(Vector3(w.x, 0, w.z), GALLOP if _fast else enemy.run_speed)


func _pace(fast: bool) -> void:
	if fast == _fast:
		return
	_fast = fast
	if fast:
		enemy.play_anim("gallop", GALLOP / GALLOP_CLIP, true)
	else:
		enemy.play_anim("walk", 1.0)
