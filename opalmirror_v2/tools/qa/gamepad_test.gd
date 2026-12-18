extends SceneTree
## Controller support (Gamepad, Game.pad): every action has its controller button, rebinding
## a key keeps it, the right stick turns the view, and the menu cursor clicks real Buttons
## (a synthetic left click at window pixels) and B sends "quit".
## Usage: godot --headless --path . -s tools/qa/gamepad_test.gd
var _f := 0
var _results: Array = []
var _btn: Button
var _hits := 0

func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])

func _has_pad(action: String) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			return true
	return false

func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null: return false
	if _f == 3:
		for a in ["jump", "attack", "block", "forward", "look_left", "inventory", "quit", "salvage"]:
			_check("pad bind " + a, _has_pad(a))
		_check("ui_accept has no pad", not _has_pad("ui_accept"))
		var before: int = InputMap.action_get_events("jump").size()
		var k := InputEventKey.new(); k.physical_keycode = KEY_J
		game.set_bind("jump", 0, k)
		_check("rebind keeps pad", _has_pad("jump"), "events %d -> %d" % [before, InputMap.action_get_events("jump").size()])
		_check("get_binds has only keys", game.get_binds("jump").all(func(e): return e == null or e is InputEventKey or e is InputEventMouseButton))
		game.reset_keybinds()
		_check("reset keeps pad", _has_pad("jump") and InputMap.action_get_events("jump").size() == before)
		game.pad.active = true
		_check("hint names pad", game.key_name("attack") == "RT", game.key_name("attack"))
		game.pad.active = false
		_check("hint names key", game.key_name("attack") != "RT", game.key_name("attack"))
		# right stick: full tilt right turns right, about look_rate a second
		Input.action_press("look_right", 1.0)
		var t: Vector2 = game.pad.look_step(0.1)
		Input.action_release("look_right")
		_check("stick look", t.x > 0.0 and absf(t.y) < 0.001, str(t))
		# a Button under the cursor, clicked through the menu cursor
		var layer := CanvasLayer.new()
		root.add_child(layer)
		_btn = Button.new()
		_btn.position = Vector2(100, 100)
		_btn.size = Vector2(80, 30)
		_btn.pressed.connect(func(): _hits += 1)
		layer.add_child(_btn)
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return false
	if _f == 6:
		var c: Vector2 = _btn.get_global_rect().get_center()
		game.pad._cursor = root.get_final_transform() * c
		game.pad._click(MOUSE_BUTTON_LEFT, true)
	if _f == 8:
		game.pad._click(MOUSE_BUTTON_LEFT, false)
	if _f == 10:
		_check("cursor click", _hits == 1, "pressed %d" % _hits)
		game.pad._action("quit", true)
	if _f == 12:
		_check("B sends quit", Input.is_action_pressed("quit"))
		game.pad._action("quit", false)
		for r in _results: print(r)
		var fails := _results.filter(func(r): return r.begins_with("FAIL")).size()
		print("gamepad_test: %d checks, %d failed" % [_results.size(), fails])
		quit(1 if fails > 0 else 0)
	return false
