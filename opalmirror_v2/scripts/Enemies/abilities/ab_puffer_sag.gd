extends AbPuffer
class_name AbPufferSag
## SPOREMOTHER - spent at the end of a chain: she sinks to the floor and hangs there panting, long enough for a whole combo. If a web still
## hangs behind you it comes now, before she is safe to turn to.

const TIME := [4.6, 4.4, 4.2]
const STAY := 2.0                 # s more at most, while a combo is still going: one swing caught on a step must not cost you the finisher
const NEAR := 5.0                 # m: hitting her, not the air across the room
const LOW := 0.05
var _hover := 0.0


func enter():
	_t = 0.0
	_hover = enemy.hover_height
	enemy.hover_height = LOW
	enemy.strike_in = 99.0
	enemy.winding = 0.0
	enemy.play_anim("sag", 1.0, true)
	Sfx.play_at("mother_sag", enemy.center())
	boss().call_web(0.0)                             # (if the last attack never got as far as calling it)


func step(_delta: float) -> void:
	enemy.strike_in = 99.0
	if boss().web_coming() and enemy.player_alive():
		enemy.strike_in = boss().hung.eta(enemy.player)
		_t = 0.0                                     # (your time with her starts once it is past)
	var time: float = TIME[mini(boss().stage, 2)]
	var at_it := enemy.player_alive() and enemy.player.melee.phase != "" and to_you().length() < NEAR
	if _t >= time + (STAY if at_it else 0.0):
		finish()


func exit():
	super()
	enemy.hover_height = _hover
