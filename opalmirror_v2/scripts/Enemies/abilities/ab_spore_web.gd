extends EnemyAbility
class_name AbSporeWeb
## SPORE PUFFER - Spore web (Drayton, Dec 20 2026; replaces the triple pod volley, which "just puts
## dangerous goo everywhere", and then the seekers' overlaid rings: the cue should be part of the
## attack). The tentacles open and the mouth swells (WIND_STD, a gurgling cue), then it spits three
## spores that fly apart with sticky strands stretched between them: one net (SporeWeb) that hunts
## you, too wide to sidestep and too tall to jump. Dash through it. Committed: a combo hold or a
## stagger can't stop the spit.

const CUE := preload("res://audio/sfx/enemy/spore_web.wav")

func _init() -> void:
	dodged_by = ["dash"]
	committed = true
	windup = WIND_STD

var _t := 0.0
var _fired := false

func usable(dist: float, sees: bool) -> bool:
	return super.usable(dist, sees) and get_tree().get_nodes_in_group("SporeWeb").is_empty()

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
	var to: Vector3 = enemy.player.global_position - enemy.global_position
	to.y = 0.0
	var fwd := to.normalized() if to.length() > 0.1 else Vector3.FORWARD
	var w := SporeWeb.new()
	enemy.get_parent().add_child(w)
	w.launch(enemy.center(), fwd * 2.5 + Vector3.DOWN * 0.3, enemy.attack_damage * damage_mult, enemy)
	Sfx.play_at("web_launch", enemy.center())
