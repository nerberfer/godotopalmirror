extends EnemyAbility
class_name AbEruption
## GEODEBACK - Crystal Eruption. Roars and slams its head down; glowing runes appear
## under you (and where you're heading), then amethyst spikes burst out of the floor.
## Keep moving when you see the runes.

const ERUPTION := preload("res://scripts/World/eruption.gd")

@export var spikes: int = 3
@export var spike_delay: float = 0.85
@export var stagger: float = 0.22

var _t := 0.0
var _cast := false

func enter():
	_t = windup
	_cast = false
	enemy.stop()
	enemy.play_attack_anim("roar", windup)
	enemy.telegraph(windup)

func process(delta: float):
	_t -= delta
	if not _cast and _t <= 0.0:
		_cast = true
		_spawn()
		if enemy.player and enemy.distance_to_player() < 16.0:
			enemy.player.add_shake(0.3)
	if _cast and _t <= -0.7:
		finish()

func physics_process(_delta: float):
	enemy.stop()

func _spawn() -> void:
	if not enemy.player_alive():
		return
	var p: Player = enemy.player
	var feet := p.global_position + Vector3.DOWN * 1.0
	var vel := Vector3(p.velocity.x, 0, p.velocity.z)
	var spots: Array[Vector3] = [feet, feet + vel * 0.7]
	var side := vel.cross(Vector3.UP).normalized() if vel.length() > 0.5 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	spots.append(feet + side * 2.0 * (1 if randf() < 0.5 else -1))
	var island := BossIsland.of(enemy)
	for i in mini(spikes, spots.size()):
		if island and (spots[i] - island.global_position).slide(Vector3.UP).length() > island.radius() - 0.5:
			continue                              # off the edge
		var e := ERUPTION.new()
		enemy.get_parent().add_child(e)
		e.setup(spots[i], spike_delay + i * stagger, enemy.attack_damage * damage_mult)
