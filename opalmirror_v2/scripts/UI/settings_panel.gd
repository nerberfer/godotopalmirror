extends Control
class_name SettingsPanel
## Settings overlay, shared by the main menu and the pause menu.
## Every change is applied and saved immediately (Game.set_setting).

signal closed

const C_TEXT := Color(0.93, 0.9, 0.84)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_ACCENT := Color(0.55, 0.9, 0.95)
const C_PANEL := Color(0.06, 0.05, 0.09, 0.95)

var _sens_value: Label
var _pad_value: Label
var _pad_status: Label
var _fov_value: Label
var _vol_value: Label
var _amb_value: Label
var _main: Control              # the settings panel itself
var _controls: Control          # the key bindings panel
var _bind_btns: Dictionary = {} # "action:slot" -> Button
var _listening := ""            # "action:slot" waiting for a key, or ""
var _controls_hint: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0, 0, 0, 0.6)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL
	sb.border_color = Color(0.35, 0.3, 0.45)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	_main = panel
	_controls = _build_controls(sb)
	center.add_child(_controls)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title := _label("Settings", Game.FONT_TITLE, C_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)

	# look sensitivity: 0..1, 0.5 = original feel
	_sens_value = _label("", Game.FONT_BODY, C_DIM)
	_add_slider(grid, "Look sensitivity", 0.0, 1.0, 0.01, Game.settings.look_sensitivity, _sens_value, _on_sens)
	_sens_value.text = "%d" % int(round(float(Game.settings.look_sensitivity) * 100.0))

	_pad_value = _label("", Game.FONT_BODY, C_DIM)
	_add_slider(grid, "Controller look", 0.0, 1.0, 0.01, Game.settings.get("pad_sensitivity", 0.5), _pad_value, _on_pad_sens)
	_pad_value.text = "%d" % int(round(float(Game.settings.get("pad_sensitivity", 0.5)) * 100.0))

	_fov_value = _label("", Game.FONT_BODY, C_DIM)
	_add_slider(grid, "Field of view", 60.0, 100.0, 1.0, Game.settings.fov, _fov_value, _on_fov)
	_fov_value.text = "%d°" % int(Game.settings.fov)

	_vol_value = _label("", Game.FONT_BODY, C_DIM)
	_add_slider(grid, "Volume", 0.0, 1.0, 0.01, Game.settings.volume, _vol_value, _on_vol)
	_vol_value.text = "%d" % int(round(float(Game.settings.volume) * 100.0))
	_amb_value = _label("", Game.FONT_BODY, C_DIM)
	_add_slider(grid, "Ambience", 0.0, 1.0, 0.01, Game.settings.get("ambience_volume", 0.7), _amb_value, _on_amb)
	_amb_value.text = "%d" % int(round(float(Game.settings.get("ambience_volume", 0.7)) * 100.0))

	# switches two to a row, so the panel fits the 270 px screen
	var toggles := GridContainer.new()
	toggles.columns = 4
	toggles.add_theme_constant_override("h_separation", 8)
	toggles.add_theme_constant_override("v_separation", 2)
	box.add_child(toggles)
	_add_toggle(toggles, "Invert look Y", "invert_y")
	_add_toggle(toggles, "Screen shake", "screen_shake")
	_add_toggle(toggles, "Fullscreen", "fullscreen")
	_add_toggle(toggles, "Controller rumble", "rumble")

	_pad_status = _label("", Game.FONT_BODY, C_DIM)
	_pad_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_pad_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var keys := _button("Controls")
	keys.pressed.connect(_show_controls.bind(true))
	row.add_child(keys)
	var back := _button("Back")
	back.pressed.connect(close)
	row.add_child(back)


func _on_sens(v: float) -> void:
	Game.set_setting("look_sensitivity", v)
	_sens_value.text = "%d" % int(round(v * 100.0))


func _on_pad_sens(v: float) -> void:
	Game.set_setting("pad_sensitivity", v)
	_pad_value.text = "%d" % int(round(v * 100.0))


func _on_vol(v: float) -> void:
	Game.set_setting("volume", v)
	_vol_value.text = "%d" % int(round(v * 100.0))
	Sfx.play("hit_flesh", -6.0)                       # a sample so you can hear the level


func _on_amb(v: float) -> void:
	Game.set_setting("ambience_volume", v)
	_amb_value.text = "%d" % int(round(v * 100.0))


func _on_fov(v: float) -> void:
	Game.set_setting("fov", v)
	_fov_value.text = "%d°" % int(v)


func open() -> void:
	visible = true
	_pad_status.text = "Sensitivity 50 = original feel     " + Gamepad.status_text()
	_show_controls(false)


func close() -> void:
	_listening = ""
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("quit"):
		if _controls.visible:
			_show_controls(false)
		else:
			close()
		get_viewport().set_input_as_handled()


# ---------------- controls (key bindings) ----------------

func _build_controls(sb: StyleBox) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", sb)
	panel.visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title := _label("Controls", Game.FONT_TITLE, C_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(300, 150)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2 + Game.BINDS_PER_ACTION      # name, the rebindable keys, the controller button
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 3)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for pair in Game.KEYBINDS:
		var name_l := _label(pair[1], Game.FONT_BODY, C_TEXT)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(name_l)
		for slot in Game.BINDS_PER_ACTION:
			var b := _button("")
			b.custom_minimum_size = Vector2(72, 0)
			b.clip_text = true
			b.pressed.connect(_listen.bind(pair[0], slot))
			grid.add_child(b)
			_bind_btns["%s:%d" % [pair[0], slot]] = b
		var pad_l := _label(Gamepad.button_name(pair[0]), Game.FONT_BODY, C_DIM)     # fixed, not rebindable
		pad_l.custom_minimum_size = Vector2(54, 0)
		pad_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(pad_l)
	_controls_hint = _label("", Game.FONT_BODY, C_DIM)
	_controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls_hint.custom_minimum_size = Vector2(300, 0)
	box.add_child(_controls_hint)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var reset := _button("Reset to defaults")
	reset.pressed.connect(func():
		Game.reset_keybinds()
		_listening = ""
		_refresh_binds()
		_controls_hint.text = "Controls reset to defaults.")
	row.add_child(reset)
	var back := _button("Back")
	back.pressed.connect(_show_controls.bind(false))
	row.add_child(back)
	return panel


func _show_controls(on: bool) -> void:
	_listening = ""
	_main.visible = not on
	_controls.visible = on
	if on:
		_refresh_binds()
		_controls_hint.text = "Click a binding, then press a key or mouse button.\nEsc cancels, Backspace clears."


func _refresh_binds() -> void:
	for pair in Game.KEYBINDS:
		var binds: Array = Game.get_binds(pair[0])
		for slot in Game.BINDS_PER_ACTION:
			var key := "%s:%d" % [pair[0], slot]
			var b: Button = _bind_btns[key]
			b.text = "press..." if key == _listening else Game.event_name(binds[slot])


func _listen(action: String, slot: int) -> void:
	_listening = "%s:%d" % [action, slot]
	_refresh_binds()
	_controls_hint.text = "Press a key or mouse button for this binding.\nEsc cancels, Backspace clears."


## While listening, the next key / mouse button becomes the binding (and nothing else sees it).
func _input(event: InputEvent) -> void:
	if _listening == "" or not visible:
		return
	if event.device == Gamepad.CURSOR_DEVICE or event is InputEventJoypadButton:
		# the controller's cursor click would bind "Left click": controller buttons are fixed
		if event.is_pressed():
			_listening = ""
			_refresh_binds()
			_controls_hint.text = "Controller buttons are fixed (right column). Rebind with the keyboard and mouse."
		get_viewport().set_input_as_handled()
		return
	var ev: InputEvent = null
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.physical_keycode == KEY_ESCAPE:
			_listening = ""
			_refresh_binds()
			_controls_hint.text = "Cancelled."
			get_viewport().set_input_as_handled()
			return
		var nk := InputEventKey.new()
		if k.physical_keycode == KEY_BACKSPACE or k.physical_keycode == KEY_DELETE:
			nk = null
		else:
			nk.physical_keycode = k.physical_keycode
		ev = nk
		if nk == null:
			_apply_bind(null)
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseButton and event.pressed:
		var mb := InputEventMouseButton.new()
		mb.button_index = (event as InputEventMouseButton).button_index
		ev = mb
	if ev != null:
		_apply_bind(ev)
		get_viewport().set_input_as_handled()


func _apply_bind(ev: InputEvent) -> void:
	var parts := _listening.split(":")
	var action := parts[0]
	var slot := parts[1].to_int()
	_listening = ""
	var stolen := Game.set_bind(action, slot, ev)
	_refresh_binds()
	if ev == null:
		_controls_hint.text = "Binding cleared."
	elif stolen != "":
		_controls_hint.text = "%s set (taken off %s)." % [Game.event_name(ev), stolen]
	else:
		_controls_hint.text = "%s set." % Game.event_name(ev)


func _add_slider(grid: GridContainer, text: String, lo: float, hi: float, step: float,
		value, value_label: Label, on_change: Callable) -> void:
	grid.add_child(_label(text, Game.FONT_BODY, C_TEXT))
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(value)
	s.custom_minimum_size = Vector2(120, 12)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.14, 0.12, 0.2)
	track.border_color = Color(0.3, 0.28, 0.4)
	track.set_border_width_all(1)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Color(0.25, 0.5, 0.56)
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.value_changed.connect(on_change)
	grid.add_child(s)
	value_label.custom_minimum_size = Vector2(30, 0)
	grid.add_child(value_label)


func _add_toggle(grid: GridContainer, text: String, key: String) -> void:
	grid.add_child(_label(text, Game.FONT_BODY, C_TEXT))
	var c := CheckButton.new()
	c.button_pressed = bool(Game.settings[key])
	c.focus_mode = Control.FOCUS_ALL
	c.toggled.connect(_on_toggle.bind(key))
	grid.add_child(c)
	if grid.columns == 3:
		grid.add_child(Control.new())


func _on_toggle(on: bool, key: String) -> void:
	Game.set_setting(key, on)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)          # Game.FONT_* pixels
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", Game.FONT_BODY)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.14, 0.12, 0.2)
	normal.border_color = Color(0.3, 0.28, 0.4)
	normal.set_border_width_all(1)
	normal.set_content_margin_all(4)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.2, 0.3, 0.36)
	hover.border_color = C_ACCENT
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	return b
