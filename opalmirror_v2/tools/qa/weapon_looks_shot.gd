extends SceneTree
## Not a pass/fail test: the weapon in your hand wearing its statuses (WeaponLooks), cropped to the weapon and laid out in
## one sheet: a row per look, a column per number of pips.
## QA_HEAD (default hatchet: hatchet, pick, maul, spear, sickle). QA_LOOKS: rows, comma-separated, join two statuses with +
## (default every status). QA_PIPS: columns (default 1,2,3,4,5,6,7). QA_OUT: file (default /tmp/weapon_looks.png).
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 -s tools/qa/weapon_looks_shot.gd
const FIRST := 120
const HOLD := 12
const BOX := Rect2i(700, 90, 330, 430)
var _f := 0
var _i := -1
var _sheet: Image


func _env(k: String, d: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else d


func _process(_d: float) -> bool:
	_f += 1
	RenderingServer.render_loop_enabled = _f >= FIRST - 2
	var game = root.get_node_or_null("Game")
	if _f == 3:
		seed(5)
		game.player_class = "grappler"
		game.start_sandbox()
		game.god = true
	if _f == 60:
		for n in get_nodes_in_group("HUD"):
			n.visible = false
		game.equipped.head.type = _env("QA_HEAD", "hatchet")
		game.equipped.haft.type = "wood"
	if _f < FIRST or (_f - FIRST) % HOLD != 0:
		return false
	var rows := _env("QA_LOOKS", "burn,poison,chill,charge,crit,blood").split(",")
	var pips := _env("QA_PIPS", "1,2,3,4,5,6,7").split(",")
	if _i < 0:
		_sheet = Image.create(BOX.size.x * pips.size(), BOX.size.y * rows.size(), false, Image.FORMAT_RGB8)
	else:
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		_sheet.blit_rect(img, BOX, Vector2i(_i % pips.size(), _i / pips.size()) * BOX.size)
	_i += 1
	if _i >= rows.size() * pips.size():
		_sheet.save_png(_env("QA_OUT", "/tmp/weapon_looks.png"))
		quit()
		return false
	game.dev_looks = {}
	var row: String = rows[_i / pips.size()]
	game.dev_perks = {}
	for key in game.tree.get_script().FUSIONS:             # a Fusion's name: its two statuses, blended
		if game.tree.get_script().perk_id(game.tree.get_script().FUSIONS[key][0]) == row:
			game.dev_perks[row] = true
			row = key
	for st in row.split("+"):
		game.dev_looks[st] = int(pips[_i % pips.size()])
	game.recalc()
	return false
