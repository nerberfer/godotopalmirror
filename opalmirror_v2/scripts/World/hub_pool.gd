class_name HubPool
extends HubStation
## The opal pool, a ring round the mirror (RuinHub.POOL): used from anywhere at the water, but not from the stone way or the
## steps, where Interact is the mirror's. Its name hangs over the water nearest you.

const NEAR := 1.3                # how far outside the rim you use it from


func _on_body(_body: Node3D, _on: bool) -> void:       # (a ring, not a circle: _process looks)
	pass


func at_water(p: Vector3) -> bool:
	var r := Vector2(p.x, p.z).length()
	return r > RuinHub.POOL.x + 0.25 and r < RuinHub.POOL.y + NEAR and p.y < 2.5 \
			and not (p.z > 0.0 and absf(p.x) < RuinHub.POOL_WAY)


func _process(delta: float) -> void:
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	if p:
		var on := at_water(p.global_position)
		if on != inside:
			inside = on
			refresh()
			near.emit(on)
		tag.position = tag.position.lerp(RuinHub.pool_edge(p.global_position) + Vector3.UP * tag_y, 1.0 - exp(-8.0 * delta))
	super(delta)
