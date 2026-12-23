extends AbWisp
class_name AbWispSpent
## UNBROKEN WISP - spent at the end of a chain: it sinks within your reach, its rings turning slowly round it, long enough for one loop of
## your combo if you go straight in.

const TIME := [3.2, 3.0, 2.8]
const STAY := 2.0                 # s more at most, while a combo is still going
const NEAR := 5.0                 # m: hitting it, not the air across the island
const LOW := 0.25                 # m it hovers
var _hover := 0.0


func enter():
	_t = 0.0
	_hover = enemy.hover_height
	enemy.hover_height = LOW
	enemy.strike_in = 99.0
	enemy.winding = 0.0
	stay_facing()
	enemy.play_anim("spent", 1.0, true)
	Sfx.play_at("ring_spent", enemy.center())


func step(_delta: float) -> void:
	enemy.strike_in = 99.0
	var more := 0.0
	if enemy.player_alive() and to_you().length() < NEAR and enemy.player.melee.live_streak() + int(enemy.player.melee.phase != "") > 0:
		more = STAY
	if _t >= TIME[mini(boss().stage, 2)] + more:
		finish()


func finish() -> void:
	super()
	enemy.attack_timer = 0.0


func exit():
	super()
	enemy.face_lock = Vector3.ZERO
	enemy.hover_height = _hover
