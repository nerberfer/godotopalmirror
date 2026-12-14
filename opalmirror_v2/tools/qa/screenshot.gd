extends SceneTree
## Starts a run on QA_FLOOR, waits, saves a screenshot from the player's view.
## QA_INVENTORY=1 opens the inventory first (to check UI text); QA_STYLE=n sets n strikes learned. QA_SANDBOX=1: the sandbox hub.
## QA_UNLOCK=n shows the opal chest reward note for the nth unlock (1 dash .. 4 Encore).
## QA_COMBO=1 fills the string list (a full 8 rows, with a dodge counter) and the style panel's
## score and Encore lines, to check the right side of the HUD.
## QA_ARCS=1 drains some stamina and guard first, so the crosshair arcs show.
## QA_SPELLRING=1 holds the Arcanist cast countdown ring (violet) in combat; QA_SPELLRING=out
## holds it out of combat, where it should be hidden. Use with QA_CLASS=arcanist.
## QA_CLASS=grappler (etc.) starts the run as that class (default guardian).
## QA_RICHTEXT=1 overlays a rich-text line, normal and [b]bold[/b], to check the UI font weights.
var _f := 0
var _shot_at := -1
func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.dev_floor = int(OS.get_environment("QA_FLOOR")) if OS.get_environment("QA_FLOOR") != "" else 1
		if OS.get_environment("QA_SANDBOX") != "":
			game.start_sandbox()
		else:
			game.start_run_as(OS.get_environment("QA_CLASS") if OS.get_environment("QA_CLASS") != "" else "guardian")
		game.god = true
		_shot_at = _f + 200
	if _f == _shot_at - 31 and OS.get_environment("QA_STYLE") != "":
		var gs = root.get_node("Game")
		gs.style_unlocks = int(OS.get_environment("QA_STYLE"))   # QA_STYLE=n: n strikes learned
		if OS.get_environment("QA_MASTERY") != "":               # QA_MASTERY=m (with QA_STYLE=4): m opal chests since
			gs.style_mastery = int(OS.get_environment("QA_MASTERY"))
			gs.style_strings = int(OS.get_environment("QA_BEST"))  # QA_BEST=b: the floor's best Encore so far
	if _f == _shot_at - 30 and OS.get_environment("QA_INVENTORY") != "":
		for n in get_nodes_in_group("HUD"):
			var inv = n.get("_inventory")
			if inv != null and inv.has_method("open"):
				inv.open()
				break
	if _f == _shot_at - 30 and OS.get_environment("QA_UNLOCK") != "":
		var g = root.get_node("Game")
		g.style_unlocks = int(OS.get_environment("QA_UNLOCK")) - 1   # QA_UNLOCK=n: the nth unlock (4 = Encore)
		call_group("HUD", "show_unlock", g.opal_reward("gold"))
	if _f == _shot_at - 25 and OS.get_environment("QA_COMBO") != "":
		call_group("HUD", "combo_string_start")
		call_group("HUD", "combo_hit", 1, "Forehand", [], false, 1.12, 2, "")
		call_group("HUD", "combo_hit", 3, "Passing cut", ["Dash", "Counter"], false, 1.3, 1, "dash")
		call_group("HUD", "combo_hit", 5, "Fall reap", ["Jump"], false, 1.5, 2, "")
		call_group("HUD", "encore", 2, false)
		call_group("HUD", "combo_hit", 7, "Hamstring", ["Slide", "Encore"], true, 2.1, 1, "")
		call_group("HUD", "combo_score", 1234.0)
	if _f == _shot_at - 1 and OS.get_environment("QA_BURST") != "":
		call_group("HUD", "encore", 3, true)       # QA_BURST=1: the Encore burst mid-flight (Full Circle)
	if _f == _shot_at - 20 and OS.get_environment("QA_RICHTEXT") != "":
		var layer := CanvasLayer.new()
		layer.layer = 50
		root.add_child(layer)
		var r := RichTextLabel.new()
		r.bbcode_enabled = true
		r.fit_content = true
		r.position = Vector2(20, 120)
		r.size = Vector2(440, 60)
		r.add_theme_font_size_override("normal_font_size", root.get_node("Game").font_px(9))
		r.add_theme_font_size_override("bold_font_size", root.get_node("Game").font_px(9))
		r.text = "normal: Heals 34% max health at once\n[b]bold: Heals 34% max health at once[/b]"
		layer.add_child(r)
	if OS.get_environment("QA_ARCS") != "" and _f > _shot_at - 40 and _f < _shot_at:
		var pl = get_first_node_in_group("Player")
		if pl:
			pl.stamina = 1.4             # part-used stamina and guard, so the crosshair arcs show
			pl.guard = float(root.get_node("Game").stats.guard_max) * 0.6
	if OS.get_environment("QA_SPELLRING") != "" and _f > _shot_at - 40 and _f < _shot_at:
		var sp = get_first_node_in_group("Player")
		if sp:
			sp.melee._spell_time = sp.melee.ARM_TIME * 0.7
			sp._combat_t = 0.0 if OS.get_environment("QA_SPELLRING") == "out" else sp.COMBAT_LINGER
			sp._combat_scan = 1.0
	if _f == _shot_at:
		var img := root.get_texture().get_image()
		img.save_png(OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/shot.png")
		print("saved ", img.get_size())
		quit(0)
	return false
