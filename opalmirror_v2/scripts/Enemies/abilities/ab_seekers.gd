extends EnemyAbility
class_name AbSeekers
## SPORE PUFFER - Seeker spores (Drayton, Dec 20 2026; replaces the triple pod volley, which "just
## puts dangerous goo everywhere"). The tentacles open and the mouth swells (WIND_STD, a gurgling
## cue), then it spits `count` glowing spores that fan out, hang a moment and hunt you, a little
## faster than you run and turning after you (SporeSeeker). Running, sidestepping or jumping only
## delays them: dash through them as their opal ring closes for the counter. Committed: a combo
## hold or a stagger can't stop the spit.

const CUE := preload("res://audio/sfx/enemy/spore_seekers.wav")

@export var count: int = 3
@export var stagger: float = 0.14     # s between one seeker starting its hunt and the next
@export var max_alive: int = 4        # no new volley while this many are still out

var _t := 0.0
var _fired := false

func _init() -> void:
	dodged_by = ["dash"]
	committed = true
	windup = WIND_STD

func usable(dist: float, sees: bool) -> bool:
	if not super.usable(dist, sees):
		return false
	return get_tree().get_nodes_in_group("SporeSeeker").size() + count <= max_alive

func enter():
	_t = windup
	_fired = false
	enemy.stop()
	enemy.play_attack_anim("charge_spore", windup)
	enemy.telegraph(windup)
	play_cue(CUE)

func process(delta: float):
	_t -= delta
	if not _fired and _t <= 0.0:
		_fired = true
		_fire()
	if _fired and _t <= -0.5:
		finish()

func physics_process(_delta: float):
	enemy.stop()

func _fire() -> void:
	if not enemy.player_alive():
		return
	var p: Player = enemy.player
	var to := p.global_position - enemy.global_position
	to.y = 0.0
	var fwd := to.normalized() if to.length() > 0.1 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP)
	var from := enemy.center()
	for i in count:
		var s := float(i) - float(count - 1) * 0.5
		# fan out sideways and up from the mouth, then hang a moment before hunting
		var v := (fwd * 1.6 + side * s * 3.2 + Vector3.UP * (1.4 + 0.5 * absf(s)))
		var sd := SporeSeeker.new()
		enemy.get_parent().add_child(sd)
		sd.launch(from + side * s * 0.2, v, enemy.attack_damage * damage_mult, stagger * i, enemy)
	Sfx.play_at("seeker_launch", from)
