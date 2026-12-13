extends EnemyAbility
class_name AbSlam
## OPALBUSTER - Overhead Slam. Raises both fists, then smashes down in front of it.
## Back off during the wind-up and it whiffs.

@export var reach: float = 2.3
@export var anim: String = "slam"

var _t := 0.0
var _struck := false


func _init() -> void:
	dodged_by = ["dash", "slide"]

func enter():
	_t = windup
	_struck = false
	enemy.stop()
	enemy.play_attack_anim(anim, windup)
	enemy.telegraph(windup)

func process(delta: float):
	_t -= delta
	if not _struck and _t <= 0.0:
		_struck = true
		enemy.lunge(0.3)
		FX.dust_ring(enemy.get_parent(), enemy.floor_point() + enemy.direction_to_player() * 1.2, 0.8)
		if enemy.distance_to_player() <= reach + 0.4:
			enemy.hit_player(damage_mult, 5.0)
		else:
			evade(enemy.distance_to_player(), reach + 0.4)   # dodged back out of it in time: a counter
		if enemy.player:
			enemy.player.add_shake(0.4)
	if _struck and _t <= -0.45:
		finish()

func physics_process(_delta: float):
	enemy.stop()
