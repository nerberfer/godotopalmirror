extends SceneTree
## The F1 menu (SandboxUI): it fits the 480x270 UI, footer included; the sandbox and developer runs show the right
## tabs; "In the boss pit" shows only for a boss; Music sets both switches; the old test hub's choices show only there.
## Usage: godot --headless --path . -s tools/qa/f1_menu_test.gd
var _f := 0
var _phase := 0
var _wait := 0
var _game = null
var _fails := 0
var _seed := 0


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _menu():
	var hud = get_first_node_in_group("HUD")
	return hud.get("_sandbox_ui") if hud else null


func _button(page: Node, text: String) -> Button:
	for b in page.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null


func _next() -> void:
	_phase += 1
	_wait = _f + 20


func _process(_d: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null or _f < 3 or _f < _wait:
		return false
	if _phase == 0:
		_game.start_sandbox()
		_next()
		return false
	var m = _menu()
	if m == null:
		return false
	match _phase:
		1:
			m.open()
			_next()
		2:
			_check(m._pages.keys() == ["Items", "Effects", "Skills", "Enemies", "Player", "World"], "the sandbox has six tabs")
			for t in m._pages:
				m._show_tab(t)
			_fits(m)
			var boss := -1
			for i in m.ENEMIES.size():
				if m._is_boss(i):
					boss = i
			m._pick_enemy(0)
			_check(not m._pit_btn.visible, "no pit button for a normal enemy")
			m._pick_enemy(boss)
			_check(m._pit_btn.visible, "a pit button for a boss")
			var p: Node = m._pages["Player"]
			_button(p, "Ambience only").pressed.emit()
			_check(not _game.music_v2 and not _game.combo_groove, "Ambience only turns both kinds of music off")
			_button(p, "Combo beat").pressed.emit()
			_check(not _game.music_v2 and _game.combo_groove, "Combo beat is the classic music")
			_button(p, "2.0").pressed.emit()
			_check(_game.music_v2, "2.0 switches back")
			_button(p, "Drop to 40%").pressed.emit()
			var hc = get_first_node_in_group("Player").health_component
			_check(is_equal_approx(hc.health, hc.MaxHealth * 0.4), "Drop to 40% lowers health")
			var lv: int = _game.level
			_button(p, "+5 levels").pressed.emit()
			_check(_game.level == lv + 5, "+5 levels")
			_check(_button(m._pages["World"], "Mix") == null, "no old hub choices on a new floor")
			_button(m._pages["World"], "Old test hub").toggled.emit(true)
			_next()
		3:
			_check(not _game.sandbox_ruin and _button(m._pages["World"], "Mix") != null, "the old test hub shows its choices")
			_game.sandbox_ruin = true
			_game.settings.new_look = false
			_game.dev_start = true
			_game.start_run_as("guardian")
			_next()
		4:
			m.open()
			_next()
		5:
			_check(not _game.sandbox and not m._pages.has("World") and m._pit_btn == null, "a developer run has no World tab or pit button")
			_fits(m)
			m._opal.button_pressed = false
			_check(_game.floor_hurt, "the opal chest can be lost")
			m._opal.button_pressed = true
			_check(not _game.floor_hurt, "and restored")
			_check(not get_first_node_in_group("Dungeon").ruin_builder.heights, "the old look")
			_seed = _game.floor_seed
			_button(m._pages["Player"], "New").toggled.emit(true)
			_next()
		6:
			_check(get_first_node_in_group("Dungeon").ruin_builder.heights and _game.floor_seed == _seed and not _game.sandbox, "Look: New rebuilds the same floor of the run in the new look")
			_button(m._pages["Player"], "Old").toggled.emit(true)
			_next()
		7:
			_check(not get_first_node_in_group("Dungeon").ruin_builder.heights and _game.floor_seed == _seed, "and Old puts it back")
			print("PASS" if _fails == 0 else "%d FAILED" % _fails)
			quit(1 if _fails else 0)
			return true
	return false


## (Measured against the panel, since a headless window isn't 16:9.)
func _fits(m) -> void:
	var panel: Control = m.find_children("*", "PanelContainer", true, false)[0]
	var b := _button(m, "Close")
	_check(panel.size.y <= 270.0 and panel.get_global_rect().encloses(b.get_global_rect()), "the panel, footer included, fits in 270 px (%d)" % panel.size.y)
