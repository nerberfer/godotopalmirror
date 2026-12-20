extends EnemyAbility
class_name AbThrow
## OPALBUSTER - Crystal Toss. Rips a crystal off its hump and lobs it at you. It arcs, so keep moving.
## Where it lands it grows into a CrystalPillar (Dec 20 2026): cover from shots, and something to bait the Wrecker
## charge (AbCharge) into.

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
	c.landed.connect(_plant)


## The crystal hit the level: a pillar grows from the floor under where it struck (not on a wall or a ledge).
func _plant(at: Vector3, vel: Vector3) -> void:
	if not is_instance_valid(enemy) or enemy.is_dead:
		return
	var from := at - vel.normalized() * 0.3 + Vector3.UP * 0.4
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.5, 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7 or hit.collider is CrystalPillar:
		return
	CrystalPillar.plant(enemy.get_parent(), hit.position, enemy)
