extends SceneTree
## Films an opal chest being opened, sound and all: godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60
##   --write-movie /tmp/reel.avi -s tools/qa/opal_reel_film.gd   (under xvfb-run). QA_PART: what it lands on (default phantom).
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
var _on := false


func _process(_d: float) -> bool:
	if not _on and root.get_node_or_null("Game"):
		_on = true
		_film()
	return false


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _film() -> void:
	SaveSlots.dir = "user://saves_reel_film_%d" % OS.get_process_id()
	var g = root.get_node("Game")
	var part := OS.get_environment("QA_PART") if OS.has_environment("QA_PART") else "phantom"
	g.open_slot(3)
	g.progress["runs"] = 5
	g.progress["opal"] = 48
	g.progress["named"] = ["air_jump", "blitz", "loosed_edge", "avalanche"]
	g.go_hub()
	await _wait(12)
	get_first_node_in_group("HUD").show_opal_pool()
	var s = get_first_node_in_group("HUD")._opal_screen
	var slot: String = load("res://scripts/Items/part_fx.gd").PARTS[part][0]
	s.shelf.pick(slot)
	await _wait(4)
	for v in root.find_children("*", "SubViewport", true, false):      # (paused behind the menu: its last picture is enough)
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	print("FILM from frame ", Engine.get_process_frames())
	await _wait(50)
	var from: Array = s.shelf.left(slot)
	s.reel.spin(slot, part, from, 14, true)
	while s.reel.spinning:
		await process_frame
	await _wait(150)
	quit()
