extends CanvasLayer
## What the last floor's chest holds (Drayton, Dec 22 2026): the symbol your skill tree path drew this run, over the
## whole screen, drawing itself from your class's start outwards. A click (or Interact, Enter, Esc) finishes the
## drawing, another closes it. The game is paused. No class_name on purpose: the HUD preloads it.

signal closed

const PathSymbol := preload("res://scripts/UI/path_symbol.gd")
const RunLog := preload("res://scripts/Important/run_log.gd")
const REVEAL := 0.45             # s the lid takes to open first
const DRAW_TIME := 3.2

var symbol: PathSymbol
var _back: ColorRect
var _title: Label
var _what: Label
var _go: Button
var _tw: Tween
var _ready_t := 0                # msec from which input counts (not the press that opened the chest)


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_back = ColorRect.new()
	_back.color = Color(0.03, 0.02, 0.05)
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.mouse_filter = Control.MOUSE_FILTER_STOP
	_back.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_on_go())
	add_child(_back)
	symbol = PathSymbol.new()
	symbol.set_anchors_preset(Control.PRESET_FULL_RECT)
	symbol.offset_top = 27.0
	symbol.offset_bottom = -41.0
	_back.add_child(symbol)
	_title = _label(16, Color(1.0, 0.85, 0.4))
	_title.text = "The Path You Took"
	_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 3.0
	_back.add_child(_title)
	_what = _label(9, Color(0.75, 0.72, 0.8))
	_what.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_what.offset_top = -40.0
	_what.offset_bottom = -26.0
	_back.add_child(_what)
	_go = Button.new()
	_go.text = "Continue"
	_go.focus_mode = Control.FOCUS_NONE
	_go.add_theme_font_size_override("font_size", Game.font_px(11))
	_go.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_go.offset_left = -40.0
	_go.offset_right = 40.0
	_go.offset_top = -24.0
	_go.offset_bottom = -5.0
	for st in [["normal", Color(0.14, 0.12, 0.2), Color(0.3, 0.28, 0.4)], ["hover", Color(0.2, 0.3, 0.36), Color(0.55, 0.9, 0.95)],
			["pressed", Color(0.2, 0.3, 0.36), Color(0.55, 0.9, 0.95)]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = st[1]
		sb.border_color = st[2]
		sb.set_border_width_all(1)
		_go.add_theme_stylebox_override(st[0], sb)
	_go.pressed.connect(_on_go)
	_back.add_child(_go)


func _label(px: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", Game.font_px(px))
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func open() -> void:
	symbol.show_symbol(RunLog.symbol_of(Game.tree, Game.skills))
	symbol.progress = 0.0
	var n := Game.skills.size()
	_what.text = "%s  ·  %s" % [ItemDB.CLASSES[Game.player_class].name,
			"no skills learned" if n == 0 else "%d skill%s learned" % [n, "" if n == 1 else "s"]]
	visible = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_ready_t = Time.get_ticks_msec() + int(REVEAL * 1000.0)
	_back.modulate.a = 0.0                             # (watch the lid go up first)
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_interval(REVEAL)
	_tw.tween_property(_back, "modulate:a", 1.0, 0.35)
	_tw.tween_callback(func(): Sfx.play("skill_unlock"))
	_tw.tween_property(symbol, "progress", 1.0, DRAW_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_callback(func(): Sfx.play("mirror_awaken"))


func _on_go() -> void:
	if not visible or Time.get_ticks_msec() < _ready_t:
		return
	if symbol.progress < 1.0:                          # still drawing: show all of it first
		_tw.kill()
		_back.modulate.a = 1.0
		symbol.progress = 1.0
		return
	close()


func close() -> void:
	if not visible:
		return
	_tw.kill()
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_action_pressed("quit") or event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		_on_go()
	get_viewport().set_input_as_handled()              # nothing under it hears the keys
