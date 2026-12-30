extends Control
class_name SettingsPanel
## Settings overlay, shared by the main menu and the pause menu.
## Every change is applied and saved immediately (Game.set_setting).

signal closed

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const MenuList := preload("res://scripts/UI/menu_list.gd")
const LOOK := {"saturation": 0.35, "tint": Color(0.3, 0.26, 0.25), "left": 0.75, "left_reach": 1.0}
const COL_W := 206.0            # each of the two columns
const NAME_W := 88.0
const VALUE_W := 26.0

var _sens_value: Label
var _pad_value: Label
var _pad_status: Label
var _fov_value: Label
var _vol_value: Label
var _amb_value: Label
var _main: Control              # the settings page itself
var _controls: Control          # the key bindings page
var _main_list: MenuList
var _lit: Label                 # the name of the setting under the cursor
var _bind_btns: Dictionary = {} # "action:slot" -> Button
var _listening := ""            # "action:slot" waiting for a key, or ""
var _controls_hint: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# with the offsets: inside the tree, anchors alone keep the size it had (none), which left the whole panel at
	# 0 x 0 in the top left corner
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	add_child(MenuArt.backdrop(LOOK))
	_main = _page("Settings")
	_controls = _page("Controls")
	_controls.visible = false
	_build_controls()

	var look := _column(0, 58)
	_section(look, "Look")
	# look sensitivity: 0..1, 0.5 = original feel
	_sens_value = _add_slider(look, "Look sensitivity", 0.0, 1.0, 0.01, Game.settings.look_sensitivity, _on_sens)
	_sens_value.text = "%d" % int(round(float(Game.settings.look_sensitivity) * 100.0))
	_pad_value = _add_slider(look, "Controller look", 0.0, 1.0, 0.01, Game.settings.get("pad_sensitivity", 0.5), _on_pad_sens)
	_pad_value.text = "%d" % int(round(float(Game.settings.get("pad_sensitivity", 0.5)) * 100.0))
	_add_toggle(look, "Invert look Y", "invert_y")
	_add_toggle(look, "Controller rumble", "rumble")
	var screen := _column(1, 58)
	_section(screen, "Screen")
	_fov_value = _add_slider(screen, "Field of view", 60.0, 100.0, 1.0, Game.settings.fov, _on_fov)
	_fov_value.text = "%d°" % int(Game.settings.fov)
	_add_toggle(screen, "Fullscreen", "fullscreen")
	_add_toggle(screen, "Screen shake", "screen_shake")
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	screen.add_child(gap)
	_section(screen, "Sound")
	_vol_value = _add_slider(screen, "Volume", 0.0, 1.0, 0.01, Game.settings.volume, _on_vol)
	_vol_value.text = "%d" % int(round(float(Game.settings.volume) * 100.0))
	_amb_value = _add_slider(screen, "Ambience", 0.0, 1.0, 0.01, Game.settings.get("ambience_volume", 0.7), _on_amb)
	_amb_value.text = "%d" % int(round(float(Game.settings.get("ambience_volume", 0.7)) * 100.0))

	_pad_status = MenuArt.label("", 8, MenuArt.C_DIM)
	_pad_status.position = Vector2(38, 152)
	_main.add_child(_pad_status)
	_main_list = MenuList.new()
	_main_list.position = Vector2(30, 214)
	_main.add_child(_main_list)
	for b: Button in [_main_list.add("Controls", _show_controls.bind(true)), _main_list.add("Back", close)]:
		b.mouse_entered.connect(_light.bind(null))
		b.focus_entered.connect(_light.bind(null))


## A full-screen page with its heading.
func _page(text: String) -> Control:
	var page := Control.new()
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	page.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(page)
	var title := MenuArt.title(text, 28)
	title.position = Vector2(34, 10)
	page.add_child(title)
	return page


func _column(i: int, y: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.position = Vector2(38 + i * (COL_W + 14.0), y)
	box.custom_minimum_size.x = COL_W
	_main.add_child(box)
	return box


func _section(box: VBoxContainer, text: String) -> void:
	box.add_child(MenuArt.label(text, 11, MenuArt.C_GOLD))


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
	_pad_status.text = "Sensitivity 50 = original feel\n" + Gamepad.status_text()
	_show_controls(false)
	_light(null)
	_main_list.set_hot(1)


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

func _build_controls() -> void:
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(38, 50)
	scroll.size = Vector2(400, 126)          # (whole rows)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ScrollText.style_bar(scroll.get_v_scroll_bar())
	_controls.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2 + Game.BINDS_PER_ACTION      # name, the rebindable keys, the controller button
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 3)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for pair in Game.KEYBINDS:
		if pair[0] == "skills" and not Game.tree_rules:
			continue
		var name_l := MenuArt.label(pair[1], 10)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(name_l)
		for slot in Game.BINDS_PER_ACTION:
			var b := _key_button()
			b.pressed.connect(_listen.bind(pair[0], slot))
			grid.add_child(b)
			_bind_btns["%s:%d" % [pair[0], slot]] = b
		var pad_l := MenuArt.label(Gamepad.button_name(pair[0]), 10, MenuArt.C_DIM)     # fixed, not rebindable
		pad_l.custom_minimum_size = Vector2(66, 0)
		pad_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(pad_l)
	_controls_hint = MenuArt.label("", 8, MenuArt.C_DIM)
	_controls_hint.position = Vector2(38, 188)
	_controls.add_child(_controls_hint)
	var list := MenuList.new()
	list.position = Vector2(30, 222)
	_controls.add_child(list)
	list.add("Reset to Defaults", func():
		Game.reset_keybinds()
		_listening = ""
		_refresh_binds()
		_controls_hint.text = "Controls reset to defaults.")
	list.add("Back", _show_controls.bind(false))
	list.set_hot(1)


func _show_controls(on: bool) -> void:
	_listening = ""
	_main.visible = not on
	_controls.visible = on
	if on:
		_refresh_binds()
		_controls_hint.text = "Click a binding, then press a key or mouse button.\nEsc cancels, Backspace clears."


func _refresh_binds() -> void:
	for pair in Game.KEYBINDS:
		if pair[0] == "skills" and not Game.tree_rules:
			continue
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


func _row(box: VBoxContainer, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(row)
	var l := MenuArt.label(text, 10)
	l.custom_minimum_size.x = NAME_W
	row.add_child(l)
	return row


## The setting under the mouse, the controller or the focus has its name in gold (and the menu rows go dark).
func _lights(c: Control, row: HBoxContainer) -> void:
	c.mouse_entered.connect(_light.bind(row.get_child(0)))
	c.focus_entered.connect(_light.bind(row.get_child(0)))


func _light(l: Label) -> void:
	if _lit:
		_lit.add_theme_color_override("font_color", MenuArt.C_TEXT)
	_lit = l
	if l:
		l.add_theme_color_override("font_color", MenuArt.C_MARK)
		_main_list.set_hot(-1)


## Returns the label its value goes in.
func _add_slider(box: VBoxContainer, text: String, lo: float, hi: float, step: float, value, on_change: Callable) -> Label:
	var row := _row(box, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(value)
	s.custom_minimum_size = Vector2(COL_W - NAME_W - VALUE_W - 8.0, 12)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.0, 0.0, 0.0, 0.6)
	track.border_color = Color(MenuArt.C_GOLD.darkened(0.45), 0.8)
	track.set_border_width_all(1)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = MenuArt.C_BAR
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.add_theme_icon_override("grabber", _diamond(MenuArt.C_GOLD))
	s.add_theme_icon_override("grabber_highlight", _diamond(Color(1.0, 0.95, 0.8)))
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.value_changed.connect(on_change)
	row.add_child(s)
	_lights(s, row)
	var v := MenuArt.label("", 10, MenuArt.C_DIM)
	v.custom_minimum_size.x = VALUE_W
	row.add_child(v)
	return v


func _add_toggle(box: VBoxContainer, text: String, key: String) -> void:
	var row := _row(box, text)
	var c := Button.new()
	c.toggle_mode = true
	c.set_pressed_no_signal(bool(Game.settings[key]))
	c.alignment = HORIZONTAL_ALIGNMENT_LEFT
	c.add_theme_font_size_override("font_size", Game.font_px(10))
	c.add_theme_constant_override("h_separation", 4)
	c.custom_minimum_size.x = 46
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for st: String in ["normal", "pressed", "hover", "hover_pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(MenuArt.C_BAR, 0.35 if st.begins_with("hover") else 0.0)
		sb.content_margin_left = 1
		sb.content_margin_right = 4
		c.add_theme_stylebox_override(st, sb)
	c.toggled.connect(_on_toggle.bind(key, c))
	row.add_child(c)
	_lights(c, row)
	_show_toggle(c)


func _show_toggle(c: Button) -> void:
	var on := c.button_pressed
	c.text = "On" if on else "Off"
	c.icon = _switch(on)
	for col: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
		c.add_theme_color_override(col, MenuArt.C_GOLD if on else MenuArt.C_DIM)


func _on_toggle(on: bool, key: String, c: Button) -> void:
	Game.set_setting(key, on)
	_show_toggle(c)


## A pixel diamond, the menus' marker, as a slider's handle.
static func _diamond(col: Color) -> ImageTexture:
	var img := Image.create_empty(11, 11, false, Image.FORMAT_RGBA8)
	_draw_diamond(img, Vector2i(5, 5), 5, col)
	return ImageTexture.create_from_image(img)


## A small track with the diamond at its lit (right) or dark (left) end.
static func _switch(on: bool) -> ImageTexture:
	var img := Image.create_empty(20, 9, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(1, 3, 18, 3), MenuArt.C_BAR if on else Color(0.25, 0.23, 0.27))
	_draw_diamond(img, Vector2i(15 if on else 4, 4), 4, MenuArt.C_GOLD if on else Color(0.5, 0.48, 0.53))
	return ImageTexture.create_from_image(img)


static func _draw_diamond(img: Image, mid: Vector2i, r: int, col: Color) -> void:
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var d := absi(x) + absi(y)
			if d <= r:
				img.set_pixel(mid.x + x, mid.y + y, MenuArt.C_INK if d == r else (col.lightened(0.35) if x + y < -1 else col))


func _key_button() -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(76, 0)
	b.clip_text = true
	b.add_theme_font_size_override("font_size", Game.font_px(10))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.055, 0.04, 0.035, 0.85)
	normal.border_color = Color(MenuArt.C_GOLD.darkened(0.45), 0.8)
	normal.set_border_width_all(1)
	normal.content_margin_top = 0
	normal.content_margin_bottom = 1
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.2, 0.13, 0.06, 0.95)
	hover.border_color = MenuArt.C_MARK
	b.add_theme_stylebox_override("normal", normal)
	for st: String in ["hover", "focus", "pressed"]:
		b.add_theme_stylebox_override(st, hover)
	b.add_theme_color_override("font_color", MenuArt.C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	return b
