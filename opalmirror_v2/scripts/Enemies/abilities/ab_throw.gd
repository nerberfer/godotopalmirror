extends EnemyAbility
class_name AbThrow
## OPALBUSTER - Crystal Toss. Rips a crystal off its shoulder and lobs it at you.
## It arcs, so keep moving.

const CRYSTAL := preload("res://scenes/enemies/projectiles/thrown_crystal.tscn")

@export var throw_speed: float = 10.0
@export var arc_gravity: float = 14.0

var _t := 0.0
var _thrown := false

func enter():
	_t = windup
	_thrown = false
	enemy.stop()
	enemy.play_attack_anim("throw", windup)
	enemy.telegraph(windup)

func process(delta: float):
	_t -= delta
	if not _thrown and _t <= 0.0:
		_thrown = true
		_throw()
	if _thrown and _t <= -0.5:
		finish()

func physics_process(_delta: float):
	enemy.stop()

func _throw() -> void:
	if not enemy.player_alive():
		return
	var from := enemy.global_position + Vector3.UP * enemy.body_height * 0.9 + enemy.direction_to_player() * 0.6
	# lead the target a little
	var target: Vector3 = enemy.player.global_position + enemy.player.velocity * 0.35
	var flat := Vector3(target.x - from.x, 0, target.z - from.z)
	var t := clampf(flat.length() / throw_speed, 0.25, 1.6)
	var vy := (target.y - from.y + 0.5 * arc_gravity * t * t) / t
	var vel := flat / t + Vector3.UP * vy
	var c = CRYSTAL.instantiate()
	enemy.get_parent().add_child(c)
	c.global_position = from
	c.launch(vel, enemy.attack_damage * damage_mult, enemy, arc_gravity)
