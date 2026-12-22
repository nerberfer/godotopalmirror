extends EnemyAbility
class_name AbSpore
## SPORE PUFFER - Spore Pod. Swells, then lobs a pod at where you're heading; it bursts
## into a poison cloud that lingers for a few seconds. It also bursts into a cloud when
## it dies (the 3D model swells for a moment first), so don't finish it off and then stand there.

const CLOUD := preload("res://scripts/World/spore_cloud.gd")

@export var pods: int = 1
@export var flight: float = 0.9
@export var lead: float = 0.8

var _t := 0.0
var _fired := false

func _ready() -> void:
	var e := enemy
	if e:
		e.killed.connect(_on_killed)

func enter():
	_t = windup
	_fired = false
	enemy.stop()
	enemy.play_attack_anim("charge_spore", windup)
	enemy.telegraph(windup)

func process(delta: float):
	_t -= delta
	if not _fired and _t <= 0.0:
		_fired = true
		_fire()
	if _fired and _t <= -0.4:
		finish()

func physics_process(_delta: float):
	enemy.stop()

func _fire() -> void:
	if not enemy.player_alive():
		return
	var p: Player = enemy.player
	var vel := Vector3(p.velocity.x, 0, p.velocity.z)
	for i in pods:
		var side := vel.cross(Vector3.UP).normalized() * (float(i) - float(pods - 1) * 0.5) * 2.2
		var target := p.global_position + Vector3.DOWN + vel * lead + side
		_spawn(_mouth(), target, flight)

## Between its lips: it used to leave from the middle of the body and rise through the head.
func _mouth() -> Vector3:
	var at := enemy.center()
	if enemy.model and enemy.model.has_method("bone_point"):
		at = enemy.model.bone_point("Mouth", at)
	return at

func _spawn(from: Vector3, to: Vector3, t: float) -> void:
	var c := CLOUD.new()
	enemy.get_parent().add_child(c)
	c.setup(from, to, t, enemy.attack_damage * damage_mult)

func _on_killed(e: Enemy) -> void:
	# a 3D model swells and bursts first (EnemyModel death_end "spores"): its cloud comes with the burst
	if e.model and e.model.get("death_end") == "spores":
		e.model.set("pop_damage", e.attack_damage * damage_mult)
		return
	var to := e.floor_point()
	_spawn(to, to, 0.0)
