extends SceneTree
## Pictures of the parts on screen (PartFX): the inventory with a build of named parts on each tab that lists them, and a chest's choice.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 2560x1440 -s tools/qa/parts_shot.gd   (QA_OUT=/tmp/parts)
var _f := 0
var _started := false
var game


func _process(_d: float) -> bool:
	_f += 1
	game = root.get_node_or_null("Game")
	if game and not _started and _f > 3:
		_started = true
		_run()
	return false


func _shot(n: String) -> void:
	for i in 12:
		await process_frame
	var dir := OS.get_environment("QA_OUT") if OS.has_environment("QA_OUT") else "/tmp/parts"
	DirAccess.make_dir_recursive_absolute(dir)
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, n])


func _run() -> void:
	game.player_class = "guardian"
	game.start_sandbox()
	for i in 90:
		await process_frame
	var FX = load("res://scripts/Items/part_fx.gd")
	for id: String in ["loosed_edge", "quicksilver", "domino", "wildfire", "reprisal", "wake", "aegis_strike"]:
		game.equipped[FX.PARTS[id][0]] = FX.make(id, 2)
	game.equipped["sgem"] = FX.make("shatter", 2)
	for id: String in ["standing_ovation", "full_moon", "last_stand", "phantom", "grit"]:
		game.add_to_bag(FX.make(id, 2))
	game.add_to_bag(FX.plain("haft", "long", 2))
	game.add_to_bag(FX.cursed("timeless", 2))
	game.recalc()
	var hud = get_first_node_in_group("HUD")
	hud._open_inventory()
	hud._inventory._set_tab("skill")
	await _shot("inventory")
	hud._inventory._show_compare(game.bag[1])
	await _shot("compare")
	hud._inventory.close()
	await process_frame
	var chest = load("res://scripts/World/chest.gd").new()
	chest.tier = "gold"
	get_first_node_in_group("Dungeon").add_child(chest)
	chest.lid_up = true
	chest.options.clear()
	for id: String in ["mirror_twin", "meteor_strike", "live_current"]:
		chest.options.append({"type": "item", "item": FX.make(id, 2)})
	chest.options.append({"type": "draught"})
	hud.show_chest(chest)
	for i in 60:
		await process_frame
	await _shot("chest")
	quit()
