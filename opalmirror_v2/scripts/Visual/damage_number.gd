extends ReadableLabel
class_name DamageNumber
## Floating combat text. DamageNumber.spawn(parent, position, 23, Color.WHITE, crit)
## Drawn crisp on the HUD overlay (see ReadableLabel), sized like 3D text.

const CRIT_COLOR := Color(1.0, 0.86, 0.25)
const BURN_COLOR := Color(1.0, 0.55, 0.2)
const BLOCK_COLOR := Color(0.6, 0.9, 1.0)
const HEAL_COLOR := Color(0.45, 1.0, 0.5)
const BEAT_COLOR := Color(1.0, 0.68, 0.28)     # combo step on the beat (amber; crits stay yellow)


static func spawn(parent: Node, pos: Vector3, value, color: Color = Color.WHITE, big: bool = false) -> void:
	var n := DamageNumber.new()
	n.text = str(value) if value is String else str(int(round(float(value))))
	if big:
		n.text += "!"
	n.color = color
	n.font_size = 12 if big else 9
	n.show_within = 16.0
	n.full_size_at = 4.0
	n.occlude = false
	parent.add_child(n)
	n.global_position = pos + Vector3(randf_range(-0.25, 0.25), randf_range(0.0, 0.2), randf_range(-0.25, 0.25))
	var tw := n.create_tween()
	if big:
		n.pop = 1.6
		tw.tween_property(n, "pop", 1.0, 0.12)
	tw.parallel().tween_property(n, "global_position:y", n.global_position.y + 0.9, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(n, "alpha", 0.0, 0.35).set_delay(0.4)
	tw.tween_callback(n.queue_free)
