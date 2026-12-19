extends Control
## Title screen: Start Run / Sandbox / Quit.

const C_TEXT := Color(0.93, 0.9, 0.84)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_ACCENT := Color(0.55, 0.9, 0.95)

var _wisp: TextureRect
var _settings: SettingsPanel
var _classes: Control
var _t := 0.0


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = false
	Sfx.stop_ambience()
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.025, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# a floating crystal wisp for some life on the title screen
	var atlas := AtlasTexture.new()
	atlas.atlas = load("res://assets/sprites/crystal_wisp.png")
	atlas.region = Rect2(0, 0, 64, 64)
	_wisp = TextureRect.new()
	_wisp.texture = atlas
	_wisp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_wisp.scale = Vector2(2, 2)
	add_child(_wisp)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	center.add_child(box)

	var title := _label("Opal Mirror", 36, C_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label("a crystal-cave dungeon crawl", 11, C_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	box.add_child(Control.new())

	var start := _button("Start Run")
	start.pressed.connect(func():
		Game.dev_floor = 1
		Game.dev_start = false
		_classes.visible = true)
	box.add_child(start)
	var sandbox := _button("Sandbox  (test weapons & enemies)")
	sandbox.pressed.connect(Game.start_sandbox)
	box.add_child(sandbox)
	# dev tool: start a run on any floor with a typical level, coins and gear (best-run records off)
	var dev := HBoxContainer.new()
	dev.add_theme_constant_override("separation", 4)
	var dev_go := _button("Start developer run on floor:")
	dev_go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dev.add_child(dev_go)
	var spin := SpinBox.new()
	spin.min_value = 1
	spin.max_value = LevelTheme.LAST_FLOOR
	spin.value = 5
	dev.add_child(spin)
	dev_go.pressed.connect(func():
		Game.dev_floor = int(spin.value)
		Game.dev_start = true
		_classes.visible = true)
	box.add_child(dev)
	var settings_btn := _button("Settings")
	box.add_child(settings_btn)
	var quit := _button("Quit")
	quit.pressed.connect(func(): get_tree().quit())
	box.add_child(quit)

	if Game.best_floor > 0:
		var best := _label("Best run: floor %d, level %d" % [Game.best_floor, Game.best_level], 10, C_DIM)
		best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(best)

	_settings = SettingsPanel.new()
	add_child(_settings)
	settings_btn.pressed.connect(_settings.open)
	_build_class_picker()


## Start Run -> pick a class (decides your off-hand, passive and starting kit).
func _build_class_picker() -> void:
	_classes = ColorRect.new()
	(_classes as ColorRect).color = Color(0.02, 0.015, 0.04, 0.94)
	_classes.set_anchors_preset(Control.PRESET_FULL_RECT)
	_classes.visible = false
	add_child(_classes)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_classes.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	center.add_child(col)
	# title row: Back on the left (so it's never pushed off the bottom)
	var top := HBoxContainer.new()
	col.add_child(top)
	var back := _button("< Back")
	back.custom_minimum_size = Vector2(60, 0)
	back.pressed.connect(func(): _classes.visible = false)
	top.add_child(back)
	var head := _label("Choose Your Class", 14, C_ACCENT)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(head)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(60, 0)
	top.add_child(pad)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	for id in ItemDB.CLASSES:
		row.add_child(_class_card(id))
	# never taller than the screen: shrink the whole picker to fit if it would be
	col.resized.connect(func():
		var vp := get_viewport_rect().size
		var k := minf(1.0, minf((vp.y - 8.0) / maxf(col.size.y, 1.0), (vp.x - 8.0) / maxf(col.size.x, 1.0)))
		col.pivot_offset = col.size * 0.5
		col.scale = Vector2(k, k))


func _class_card(id: String) -> Control:
	var c: Dictionary = ItemDB.CLASSES[id]
	var locked: bool = c.get("locked", false)
	# a framed panel with the text, and a Play button at the bottom
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.085, 0.15)
	sb.border_color = Color(0.3, 0.28, 0.4) if locked else C_ACCENT.darkened(0.35)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(5)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(150, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	panel.add_child(v)
	v.add_child(_label(String(c.name), 12, C_DIM if locked else C_ACCENT))
	v.add_child(_label("Off-hand: " + String(c.offhand), 9, C_DIM if locked else C_TEXT))
	for text in [String(c.desc), String(c.passive), "Starts with: " + _kit_text(c.kit)]:
		var l := _label(text, 8, C_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(140, 0)
		v.add_child(l)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)
	var b := _button("Coming next" if locked else "Play " + String(c.name))
	b.custom_minimum_size = Vector2(140, 0)
	b.disabled = locked
	b.pressed.connect(func(): Game.start_run_as(id))
	v.add_child(b)
	return panel


## Back (Esc, or B on a controller) closes the class picker.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quit") and _classes.visible and not _settings.visible:
		_classes.visible = false
		get_viewport().set_input_as_handled()


func _kit_text(kit: Dictionary) -> String:
	var names: Array[String] = []
	for slot in kit:
		var t: Dictionary = ItemDB.table_for(ItemDB.SLOT_DEFS[slot].kind)
		if t.has(kit[slot]):
			names.append(String(t[kit[slot]].name))
	return ", ".join(names)


func _process(delta: float) -> void:
	_t += delta
	var atlas := _wisp.texture as AtlasTexture
	atlas.region = Rect2((int(_t * 8.0) % 6) * 64, 0, 64, 64)
	var screen := get_viewport_rect().size
	_wisp.position = Vector2(screen.x * 0.72, screen.y * 0.3 + sin(_t * 1.6) * 6.0)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", Game.font_px(size))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(200, 0)
	b.add_theme_font_size_override("font_size", Game.font_px(13))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.1, 0.18)
	normal.border_color = Color(0.3, 0.28, 0.4)
	normal.set_border_width_all(1)
	normal.set_content_margin_all(5)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.2, 0.3, 0.36)
	hover.border_color = C_ACCENT
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	# highlight only under the cursor (no keyboard-focus highlight left behind)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", C_TEXT)
	return b
