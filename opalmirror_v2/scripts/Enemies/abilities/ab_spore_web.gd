extends EnemyAbility
class_name AbSporeWeb
## SPORE PUFFER - Spore web (Drayton, Dec 20 2026; replaces the triple pod volley, which "just puts
## dangerous goo everywhere", and then the seekers' overlaid rings: the cue should be part of the
## attack). It spits three spore pods from its mouth one after another, they hover apart in front of
## it, its tentacles spin a web between them, then they draw back and kick it at you (Drayton: "have
## the balls spawn first out of its mouth then hover apart so that it can use its legs to spin the
## web between them and kick it towards the player"). The web (SporeWeb) hunts you, too wide to
## sidestep and too tall to jump: dash through it. The wind-up runs to the kick (SporeWeb.KICK_AT);
## the web is harmless until then, and a swing tears it. Committed: a combo hold or a stagger can't
## stop it. The model's clip is `spin_web` (the scene maps "Web:charge_spore" to it).

## Often (`then_spore`) a quick spore pod (AbSpore) follows the web: dash through, then don't stand where you land.
@export var then_spore := 0.6
const CUE := preload("res://audio/sfx/enemy/spore_web.wav")

func _init() -> void:
	dodged_by = ["dash"]
	committed = true
	windup = SporeWeb.KICK_AT

var _t := 0.0
var _fired := false
var _web: SporeWeb

func usable(dist: float, sees: bool) -> bool:
	return super.usable(dist, sees) and get_tree().get_nodes_in_group("SporeWeb").is_empty()

func enter():
	_t = 0.0
	_fired = false
	enemy.stop()
	enemy.play_attack_anim("charge_spore", windup)
	enemy.telegraph(windup)
	play_cue(CUE)
	_web = SporeWeb.new()
	enemy.get_parent().add_child(_web)
	_web.hold(enemy, enemy.attack_damage * damage_mult)

func process(delta: float):
	_t += delta
	if is_instance_valid(_web):
		_web.set_spin_time(_t)
	if not _fired and _t >= windup:
		_fired = true
		_kick()
	if _fired and _t - delta < windup + 0.35 and _t >= windup + 0.35:
		var pod := enemy.state_machine.get_node_or_null("Spore") as AbSpore
		if pod and goes_on(then_spore, pod.windup + pod.flight, pod):
			_cd = cooldown
			enemy._ability_sound(pod)
			emit_signal("Transitioned", self, "Spore")
			return
	if _fired and _t >= windup + 0.5:
		finish()

func physics_process(_delta: float):
	enemy.stop()

func exit():
	super.exit()
	if not _fired and is_instance_valid(_web):
		_web.tear()
	_web = null

func _kick() -> void:
	if not is_instance_valid(_web):
		return
	if not enemy.player_alive():
		_web.tear()
		return
	var aim: Vector3 = enemy.player.camera.global_position + Vector3.DOWN * SporeWeb.CHEST_DROP - _web.global_position
	_web.kick(aim)
