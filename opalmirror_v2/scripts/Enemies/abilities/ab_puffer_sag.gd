extends AbPuffer
class_name AbPufferSag
## SPOREMOTHER - spent at the end of a chain: she sinks to the floor and hangs there panting, long enough to run in and hit her. Any hit throws your spores into her, and she is up
## again right after it (Drayton, Dec 23 2026, wanted the fight less repetitive and harder where the throw got easier: no lying there for a
## whole combo that hardly hurts her).

const TIME := [2.6, 2.3, 2.1, 1.9]
const EMPTY := 1.3                # with nothing on your weapon there is nothing to wait for
const AFTER := 0.9                # s after your hit: the spores are in by then
const STAY := 0.5                 # s more at most, while a swing is on its way
const NEAR := 5.0                 # m: hitting her, not the air across the room
const LOW := 0.05
var _hover := 0.0
var _thrown := 0
var _hit_at := -1.0


func enter():
	_thrown = boss().thrown.size()
	_hit_at = -1.0
	_t = 0.0
	_hover = enemy.hover_height
	enemy.hover_height = LOW
	enemy.strike_in = 99.0
	enemy.winding = 0.0
	stay_facing()                                    # (spent: she doesn't turn after you)
	enemy.play_anim("sag", 1.0, true)
	Sfx.play_at("mother_sag", enemy.center())


func step(_delta: float) -> void:
	enemy.strike_in = 99.0
	var b := boss()
	if _hit_at < 0.0 and b.thrown.size() > _thrown:
		_hit_at = _t
	var time: float = TIME[mini(b.stage, 3)]
	if _hit_at >= 0.0:
		time = _hit_at + AFTER
	elif is_instance_valid(b.carried) and b.carried.count == 0 and _t > 0.7:
		time = EMPTY
	else:
		time += _more()
	if _t >= time:
		finish()


## Longer while a swing at her is on its way.
func _more() -> float:
	if not enemy.player_alive() or to_you().length() > NEAR:
		return 0.0
	return STAY if enemy.player.melee.phase in ["wind", "active"] else 0.0


func exit():
	super()
	enemy.face_lock = Vector3.ZERO
	enemy.hover_height = _hover
