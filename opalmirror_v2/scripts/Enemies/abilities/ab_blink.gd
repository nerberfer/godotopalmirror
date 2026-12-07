extends EnemyAbility
class_name AbBlink
## CRYSTAL WISP - Blink (traversal). If you're up on a platform, below it, or out
## of its sight, it folds into a flash of light and reappears a few metres from
## you at your level, with a clear line of fire.

@export var min_height_gap := 0.8

enum Phase { OUT, IN }
var _phase := Phase.OUT
var _t := 0.0

func _init() -> void:
	min_range = 0.0
	max_range = 22.0
	cooldown = 4.0
	weight = 4.0
	windup = 0.35
	needs_sight = false
	return_state = "EnemyKite"

func usable(dist: float, sees: bool) -> bool:
	return _cd <= 0.0 and dist <= max_range and enemy.player_alive() \
		and (absf(enemy.height_gap()) > min_height_gap or not sees)

func enter():
	_phase = Phase.OUT
	_t = windup
	enemy.stop()
	enemy.telegraph(windup)
	var tw := enemy.create_tween()
	tw.tween_property(enemy.sprite, "scale", Vector3(0.05, 1.4, 0.05), windup)

func process(delta: float):
	_t -= delta
	if _phase == Phase.OUT and _t <= 0.0:
		FX.burst(enemy.get_parent(), enemy.center(), Color(0.6, 0.9, 1.0), 14, 3.0)
		_teleport()
		FX.burst(enemy.get_parent(), enemy.center(), Color(0.6, 0.9, 1.0), 14, 3.0)
		_phase = Phase.IN
		_t = 0.3
		var tw := enemy.create_tween()
		tw.tween_property(enemy.sprite, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	elif _phase == Phase.IN and _t <= 0.0:
		finish()

func physics_process(_delta: float):
	enemy.stop()

## A spot 3.5-6 m from the player, in the open, that it can see the player from.
func _teleport() -> void:
	var space := enemy.get_world_3d().direct_space_state
	var p_eye := enemy.player.global_position + Vector3.UP * 0.5
	for attempt in 16:
		var a := randf() * TAU
		var r := randf_range(3.5, 6.0)
		var spot := p_eye + Vector3(cos(a), 0, sin(a)) * r
		var sight := PhysicsRayQueryParameters3D.create(p_eye, spot, 1)
		if not space.intersect_ray(sight).is_empty():
			continue
		var down := PhysicsRayQueryParameters3D.create(spot, spot + Vector3.DOWN * 5.0, 1)
		var hit := space.intersect_ray(down)
		if hit.is_empty():
			continue
		enemy.global_position = Vector3(spot.x, hit.position.y + enemy.hover_height, spot.z)
		return

func exit():
	super()
	if enemy and enemy.sprite:
		enemy.sprite.scale = Vector3.ONE
