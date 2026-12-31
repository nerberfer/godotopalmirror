extends StaticBody3D
## A whole column out in a fight, on its own so that it can come down (RuinRigging.column): you swing round it on the hook, and a
## rolling Geodeback smashes it (AbShellSpin; Drayton, Dec 31 2026). Nothing of it is left on the floor to trip over.
## No class_name: RuinRigging loads it.

const STONE := Color(0.5, 0.45, 0.42)

var parts: Array = []            # what is drawn of it (RuinBuilder's meshes)
var top := 6.0
var radius := 0.5


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	add_to_group("FightColumn")


## Down it comes. Whoever hangs on it by the hook is let go (Player.stone_gone).
func smash(way: Vector3 = Vector3.ZERO) -> void:
	if is_queued_for_deletion():
		return
	for p in parts:
		if is_instance_valid(p):
			p.queue_free()
	parts.clear()
	var to := get_parent()
	var y := 0.4
	while y < top:
		var at := global_position + Vector3.UP * y + way * y * 0.12
		FX.debris(to, at, STONE, 14, 4.5, 0.2, -13.0, 0.9)
		FX.puffs(to, at, STONE.lightened(0.15), 5, 1.6)
		y += 1.3
	FX.dust_ring(to, global_position, 1.6)
	Sfx.play_at("opal_crash", global_position + Vector3.UP, 1.0, 0.75)
	get_tree().call_group("Player", "stone_gone", global_position, radius + 0.7)
	queue_free()
