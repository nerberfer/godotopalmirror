extends SceneTree
## Controller drag and drop and gem quick-equip in the inventory: A held on a bag slot, the
## selection moved to an equip slot, A let go, equips it (Gamepad._select passes the motion's
## relative, which Godot needs to start a drag). Then gems: an empty socket first, else the
## lower-rarity socket, the weapon's on a tie (Game.slot_for).
## Usage: xvfb-run -a -s "-screen 0 2560x1440x24" godot --path . --resolution 2560x1440 -s res://tools/qa/pad_drag_test.gd
## (a smaller screen works too: the window is fitted to it before the character sheet checks)
var _f := 0
var _g; var _inv; var _pad
var _results: Array = []
var _sheet: Array = []
var _seen: Array = []
var _tips: Array = []
var _hovered := ""
var _end := -1
var _con
var IDB

func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])

func _process(_d: float) -> bool:
	_f += 1
	_g = root.get_node_or_null("Game")
	if _g == null: return false
	if _f == 3:
		_g.start_sandbox()
	if _f == 90:
		IDB = load("res://scripts/Items/item_db.gd")
		_g.equipped["armor"] = null
		_g.bag[0] = IDB.make_item("armor", "chain", 1, 1)
		_g.recalc()
		var hud = get_first_node_in_group("HUD")
		hud._menu_open = true
		hud._inventory.open()
		_inv = hud._inventory
		_pad = _g.pad
		_pad.active = true
	if _f == 95:
		var i: int = _g.bag.find_custom(func(it): return it != null and it.kind == "armor")
		_check("armor in bag", i >= 0)
		var s = _inv._bag[i]
		_pad._select(s, _pad._screen_rect(s))
	if _f == 98:
		_pad._prev[JOY_BUTTON_A] = true
		_pad._click(MOUSE_BUTTON_LEFT, true)
	if _f == 101:
		var e = _inv._equip["armor"]
		_pad._select(e, _pad._screen_rect(e))
	if _f == 104:
		var e = _inv._equip["armor"]
		_pad._select(e, _pad._screen_rect(e).grow(-2))     # a second motion over the target
	if _f == 107:
		_pad._prev[JOY_BUTTON_A] = false
		_pad._click(MOUSE_BUTTON_LEFT, false)
	if _f == 112:
		_check("dragged armor on", _g.equipped.get("armor") != null)
		# gem quick-equip
		var low: Dictionary = IDB.make_item("gem", "ruby", 1, 1)
		var high: Dictionary = IDB.make_item("gem", "ruby", 3, 1)
		_g.equipped["gem"] = null; _g.equipped["sgem"] = null
		_check("empty: weapon first", _g.slot_for(low) == "gem")
		_g.equipped["gem"] = high
		_check("empty off-hand next", _g.slot_for(low) == "sgem")
		_g.equipped["sgem"] = low
		_check("lower rarity (off-hand)", _g.slot_for(high) == "sgem")
		_g.equipped["gem"] = low; _g.equipped["sgem"] = high
		_check("lower rarity (weapon)", _g.slot_for(high) == "gem")
		_g.equipped["sgem"] = IDB.make_item("gem", "ruby", 1, 1)
		_check("tie: weapon", _g.slot_for(high) == "gem")
		_inv._set_tab("combo")
		# The cursor jump is a real warp_mouse, which the OS clamps to the screen: with a 2560x1440 window on a
		# smaller monitor (or Xvfb's default 1280x1024) the character sheet, on the right, is off screen and the
		# hover lands short (Codex review, Dec 2026: "empty hover" on Windows). Fit the window on the screen.
		var scr := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		if root.size.x > scr.size.x or root.size.y > scr.size.y:
			var k := minf(float(scr.size.x) / root.size.x, float(scr.size.y) / root.size.y)
			root.size = Vector2i(int(root.size.x * k), int(root.size.y * k))
			root.position = scr.position
			print("pad_drag_test: window fitted to the screen, %s" % root.size)
	# character sheet links: each controller target puts the cursor on its own link
	if _f == 116:
		_inv._tip.meta_hover_started.connect(func(m): _hovered = str(m))
		for t in _pad._targets():
			if t[0] == _inv._tip:
				_sheet.append(t[1])
		_check("sheet targets", _sheet.size() >= 4, str(_sheet.size()))
	if _f >= 120 and _f < 120 + 4 * _sheet.size() and (_f - 120) % 4 == 0:
		_hovered = ""
		_pad._select(_inv._tip, _sheet[(_f - 120) / 4])
	if _f >= 120 and _f <= 120 + 4 * _sheet.size() and (_f - 120) % 4 == 3:
		_seen.append(_hovered)
		_tips.append(_inv._popup.visible_for(_inv._tip))
	if _f == 124 + 4 * _sheet.size():
		var distinct := {}
		for h in _seen:
			if h != "": distinct[h] = true
		_check("each sheet target hovers its link", distinct.size() == _sheet.size(), str(_seen))
		_check("each sheet target shows its tooltip", not _tips.has(false), str(_tips))
		_inv.close()
		_end = _f
	# the F2 console owns the pad: B closes it, and its "quit" never opens the pause menu
	if _end > 0 and _f == _end + 5:
		_con = root.get_node("ClaudeConsole")
		_con.open()
	if _end > 0 and _f == _end + 8:
		var b := InputEventJoypadButton.new()
		b.button_index = JOY_BUTTON_B
		b.pressed = true
		Input.parse_input_event(b)
	if _end > 0 and _f == _end + 9:      # its "quit" a frame later must not open the pause menu
		_pad._action("quit", true)
	if _end > 0 and _f == _end + 10:
		_pad._action("quit", false)
	if _end > 0 and _f == _end + 14:
		var hud = get_first_node_in_group("HUD")
		_check("B closed the console", not _con._root.visible)
		_check("no pause menu under it", not hud._pause_panel.visible)
		_check("game unpaused", not paused, str(paused))
		for r in _results: print(r)
		var fails: int = _results.filter(func(r): return r.begins_with("FAIL")).size()
		print("pad_drag_test: %d checks, %d failed" % [_results.size(), fails])
		quit(1 if fails > 0 else 0)
	return false
