extends AbBlink
class_name AbWispBlink
## UNBROKEN WISP - between two chains it folds away and comes back near you, always somewhere in front of you: a glint and a chime
## mark the place first. That is all it does with it: it never comes at you from behind (Drayton on the Sporemother's web: "weird").

const NEAR := 4.6
const FAR := 6.0
const SIDE := deg_to_rad(38.0)


func _init() -> void:
	super()
	return_state = "BossHover"


func usable(_dist: float, _sees: bool) -> bool:
	return false


func finish() -> void:
	(enemy.get_node("Boss") as WispBoss).next(self)


func process(delta: float):
	if enemy.player_alive():
		enemy.player.melee.keep_counter()
	super(delta)


func _spot() -> Vector3:
	var p := enemy.player
	var look := -(p.camera as Node3D).global_transform.basis.z
	look.y = 0.0
	look = look.normalized() if look.length() > 0.05 else enemy.direction_to_player() * -1.0
	var isle := BossIsland.of(enemy)
	var space := enemy.get_world_3d().direct_space_state
	for attempt in 24:
		# (wider the longer it finds nothing: at the edge, looking out, there is no floor straight ahead)
		var off := look.rotated(Vector3.UP, randf_range(-SIDE, SIDE) * (1.0 + attempt * 0.1))
		var spot := p.global_position + Vector3.UP * 0.5 + off * randf_range(NEAR, FAR)
		if isle and Vector2(spot.x - isle.global_position.x, spot.z - isle.global_position.z).length() > isle.radius() - 1.5:
			continue
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 0.5, spot, 1)).is_empty():
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(spot, spot + Vector3.DOWN * 4.0, 1))
		if not hit.is_empty():
			return Vector3(spot.x, hit.position.y + enemy.hover_height, spot.z)
	return Vector3.INF
