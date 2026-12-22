extends AbPuffer
class_name AbPufferSag
## SPOREMOTHER - spent at the end of a chain: she sinks to the floor and hangs there panting, long enough for one combo if you go straight in. If a web still
## hangs behind you it comes now, before she is safe to turn to.

const TIME := [3.0, 2.7, 2.4]
const STAY := 1.6                 # s more at most, while a combo is still going: one swing caught on a step must not cost you the finisher
const LAST := 1.4                 # and this much on top while the finisher itself is on its way
const NEAR := 5.0                 # m: hitting her, not the air across the room
const LOW := 0.05
var _hover := 0.0


func enter():
	_t = 0.0
	_hover = enemy.hover_height
	enemy.hover_height = LOW
	enemy.strike_in = 99.0
	enemy.winding = 0.0
	stay_facing()                                    # (spent: she doesn't turn after you)
	enemy.play_anim("sag", 1.0, true)
	Sfx.play_at("mother_sag", enemy.center())
	boss().call_web(0.0)                             # (if the last attack never got as far as calling it)


func step(_delta: float) -> void:
	enemy.strike_in = 99.0
	if boss().web_coming() and enemy.player_alive():
		enemy.strike_in = boss().hung.eta(enemy.player)
		_t = 0.0                                     # (your time with her starts once it is past)
	var time: float = TIME[mini(boss().stage, 2)]
	if _t >= time + _more():
		finish()


## Longer while you are at her: no longer to stand about in, but a combo you got going in time lands.
func _more() -> float:
	if not enemy.player_alive() or to_you().length() > NEAR:
		return 0.0
	var m := enemy.player.melee
	if m.phase == "":
		return 0.0
	var last := m.step_i >= m._chain().size() - 1 and m.phase in ["wind", "active"]
	return STAY + (LAST if last else 0.0)


func exit():
	super()
	enemy.face_lock = Vector3.ZERO
	enemy.hover_height = _hover
