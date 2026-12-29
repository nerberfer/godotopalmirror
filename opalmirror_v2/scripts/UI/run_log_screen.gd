extends CanvasLayer
## Past runs (Drayton, Dec 22 2026): the runs in RunLog down the left, newest first, and the picked one beside them:
## the symbol its skill tree path drew, what was worn (hover for each part's text), and its numbers, floors and
## skills. Opened from the title screen and from the end of a run. No class_name on purpose: they preload it.

const PathSymbol := preload("res://scripts/UI/path_symbol.gd")
const RunLog := preload("res://scripts/Important/run_log.gd")
const C_TEXT := Color(0.93, 0.9, 0.84)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_GOLD := Color(1.0, 0.85, 0.4)
const C_LINE := Color("453d59")
const C_END := {"won": Color(1.0, 0.85, 0.4), "died": Color(0.95, 0.42, 0.4), "left": Color(0.62, 0.6, 0.66)}
const TIER := {"gold": Color(1.0, 0.85, 0.4), "silver": Color(0.82, 0.88, 1.0), "bronze": Color(0.85, 0.58, 0.38)}
const C_OPAL := Color(0.62, 0.9, 1.0)
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const SIZE := Vector2(468, 258)
const LIST_W := 126.0
const MID_X := 142.0
const MID_W := 158.0
const SIDE_X := 308.0
const SLOT := 22.0

var _runs: Array = []
var _sel := -1
var _rows: Array[Button] = []
var _list: VBoxContainer
var _symbol: PathSymbol
var _head: Label
var _sub: Label
var _gear: HFlowContainer
var _text: RichTextLabel
var _empty: Label
var _detail: Control
var _tip: HoverTip


func _ready() -> void:
	layer = 14
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var back := ColorRect.new()
	back.color = Color(0.03, 0.02, 0.05)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(back)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_CENTER)
	root.offset_left = -SIZE.x * 0.5
	root.offset_right = SIZE.x * 0.5
	root.offset_top = -SIZE.y * 0.5
	root.offset_bottom = SIZE.y * 0.5
	back.add_child(root)
	var title := _label("Past Runs", 15, C_GOLD)
	title.position = Vector2(4, -3)
	root.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "Back"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", Game.font_px(10))
	_style(close_btn, false)
	close_btn.position = Vector2(SIZE.x - 50, 0)
	close_btn.size = Vector2(50, 17)
	close_btn.pressed.connect(close)
	root.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, 21)
	scroll.size = Vector2(LIST_W + 8, SIZE.y - 21)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	scroll.add_child(_list)

	_detail = Control.new()
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_detail)
	_head = _label("", 12, C_TEXT)
	_head.position = Vector2(MID_X, 16)
	_head.size = Vector2(MID_W, 16)
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.add_child(_head)
	_sub = _label("", 9, C_DIM)
	_sub.position = Vector2(MID_X, 31)
	_sub.size = Vector2(MID_W, 12)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.clip_text = true
	_detail.add_child(_sub)
	_symbol = PathSymbol.new()
	_symbol.position = Vector2(MID_X, 48)
	_symbol.size = Vector2(MID_W, MID_W)
	_detail.add_child(_symbol)
	_gear = HFlowContainer.new()
	_gear.alignment = FlowContainer.ALIGNMENT_CENTER
	_gear.add_theme_constant_override("h_separation", 2)
	_gear.add_theme_constant_override("v_separation", 2)
	_gear.position = Vector2(MID_X, 211)
	_gear.size = Vector2(MID_W, SLOT * 2 + 2)
	_gear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.add_child(_gear)
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.09)
	sb.border_color = C_LINE
	sb.set_border_width_all(1)
	frame.add_theme_stylebox_override("panel", sb)
	frame.position = Vector2(SIDE_X, 21)
	frame.size = Vector2(SIZE.x - SIDE_X, SIZE.y - 21)
	_detail.add_child(frame)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("normal_font_size", Game.font_px(9))
	_text.add_theme_color_override("default_color", C_TEXT)
	ScrollText.setup(_text)
	_text.position = frame.position + Vector2(6, 3)
	_text.size = frame.size - Vector2(9, 6)
	_detail.add_child(_text)
	_empty = _label("No runs yet. Every run you finish is kept here.", 10, C_DIM)
	_empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(_empty)
	_tip = HoverTip.new()
	add_child(_tip)


func open() -> void:
	_runs = RunLog.runs()
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	for i in _runs.size():
		var b := _row(_runs[i])
		b.pressed.connect(_select.bind(i))
		_rows.append(b)
		_list.add_child(b)
	_empty.visible = _runs.is_empty()
	_detail.visible = not _runs.is_empty()
	visible = true
	_sel = -1
	if not _runs.is_empty():
		_select(0)
		Game.pad.select_control.call_deferred(_rows[0])


func close() -> void:
	visible = false
	_tip.hide_tip()


func _input(event: InputEvent) -> void:
	if visible and _text.get_global_rect().has_point(_text.get_global_mouse_position()) and ScrollText.wheel(_text, event):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_action_pressed("quit"):
		close()
	get_viewport().set_input_as_handled()              # nothing under it hears the keys (R restarts the run)


# ---------------- the list ----------------

func _row(run: Dictionary) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(LIST_W, 32)
	_style(b, false)
	var s := PathSymbol.new()
	s.position = Vector2(2, 2)
	s.size = Vector2(28, 28)
	s.show_symbol(run.get("symbol", {}))
	b.add_child(s)
	var top := _label("%s · Floor %d" % [_class_name(run), int(run.get("floor", 1))], 9, C_TEXT)
	top.position = Vector2(34, 1)
	b.add_child(top)
	var end: String = run.get("end", "left")
	var under := _label("%s · %s" % [_day(run), {"won": "Complete", "died": "Died", "left": "Left"}.get(end, end)], 8, C_END.get(end, C_DIM))
	under.position = Vector2(34, 15)
	b.add_child(under)
	return b


func _select(i: int) -> void:
	if i == _sel:
		return
	_sel = i
	for k in _rows.size():
		_style(_rows[k], k == i)
	var run: Dictionary = _runs[i]
	var end: String = run.get("end", "left")
	_head.text = {"won": "Run Complete", "died": "Died on Floor %d", "left": "Left on Floor %d"}.get(end, "Floor %d").replace("%d", str(int(run.get("floor", 1))))
	_head.add_theme_color_override("font_color", C_END.get(end, C_DIM))
	var sub := PackedStringArray([_class_name(run), "%s %s" % [_day(run), String(run.get("date", "")).substr(11, 5)]])
	if run.get("dev", false):
		sub.append("Developer run")
	_sub.text = "  ·  ".join(sub)
	_symbol.show_symbol(run.get("symbol", {}))
	_fill_gear(run)
	ScrollText.set_text(_text, _details(run))


func _fill_gear(run: Dictionary) -> void:
	_tip.hide_tip()
	for c in _gear.get_children():
		_gear.remove_child(c)
		c.queue_free()
	for g: Dictionary in run.get("gear", []):
		var col := Color.from_string(String(g.get("color", "")), C_DIM)
		var p := Panel.new()
		p.custom_minimum_size = Vector2(SLOT, SLOT)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.085, 0.14)
		sb.border_color = col
		sb.set_border_width_all(1)
		p.add_theme_stylebox_override("panel", sb)
		var path := ItemDB.icon_path(g)
		if ResourceLoader.exists(path):
			var t := TextureRect.new()
			t.texture = load(path)
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			t.position = Vector2(1, 1)
			t.size = Vector2(SLOT - 2, SLOT - 2)
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p.add_child(t)
		p.mouse_entered.connect(func(): _tip.show_for(p, String(g.get("tip", g.get("name", ""))), col))
		_gear.add_child(p)


func _details(run: Dictionary) -> String:
	var out := PackedStringArray()
	if String(run.get("killer", "")) != "":
		out.append(_bb(C_END.died, "Killed by %s" % run.killer))
	var links := int(run.get("best_links", 0))
	var rows := [["Time", clock(float(run.get("time", 0)))], ["Level", int(run.get("level", 1))], ["Kills", int(run.get("kills", 0))],
			["Max health", int(run.get("max_health", 0))], ["Damage taken", int(run.get("damage_taken", 0))], ["Coins left", int(run.get("coins", 0))],
			["Best combo", "x%d" % links if links > 0 else "none"]]
	if links > 0 and run.has("best_links_damage"):
		rows.append(["Combo damage", int(run.best_links_damage)])
	else:                                               # (an older run: only the most damage of any combo was kept)
		rows.append(["Top combo damage", int(run.get("best_string", 0))])
	var cells := ""
	for r: Array in rows:
		cells += "[cell expand=3]%s[/cell][cell expand=2]%s[/cell]" % [_bb(C_DIM, r[0]), r[1]]
	out.append("[table=2]%s[/table]" % cells)
	var floors: Array = run.get("floors", [])
	if not floors.is_empty():
		out.append(_section("Floors cleared"))
		for f: Dictionary in floors:
			var tier: String = f.get("tier", "bronze")
			var opal: bool = f.get("opal", false)
			out.append("Floor %d  %s  %s" % [int(f.get("floor", 0)), clock(float(f.get("time", 0))),
					_bb(C_OPAL if opal else TIER.get(tier, C_TEXT), ("Opal " + tier) if opal else tier.capitalize())])
	out.append(_section("Skills (%d learned)" % int(run.get("points", 0))))
	var big: Array = run.get("skills", [])
	big = big.filter(func(s): return s.get("kind", "") != "notable") + big.filter(func(s): return s.get("kind", "") == "notable")
	for s: Dictionary in big:                           # Fusions, Wildcards and keystones first
		out.append("%s  %s" % [_bb(Color.from_string(String(s.get("color", "")), C_TEXT), String(s.get("name", ""))), _bb(C_DIM, String(s.get("desc", "")))])
	var sums: Array = run.get("tree", [])
	if not sums.is_empty():
		out.append(_section("The tree added up to"))
		for l in sums:
			out.append(_bb(SkillTreeView.C_GOOD, String(l)))
	return "\n".join(out)


# ---------------- helpers ----------------

## 1 -> "1st", 12 -> "12th", 23 -> "23rd".
static func ordinal(n: int) -> String:
	return "%d%s" % [n, "th" if n / 10 % 10 == 1 else {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")]


static func clock(t: float) -> String:
	var s := int(t)
	return "%d:%02d:%02d" % [s / 3600, s / 60 % 60, s % 60] if s >= 3600 else "%d:%02d" % [s / 60, s % 60]


## "Dec 21" from "2026-12-21 20:19:13".
static func _day(run: Dictionary) -> String:
	var d := String(run.get("date", "")).substr(0, 10).split("-")
	return "%s %d" % [MONTHS[clampi(d[1].to_int() - 1, 0, 11)], d[2].to_int()] if d.size() == 3 else ""


static func _class_name(run: Dictionary) -> String:
	var id := String(run.get("class", ""))
	return ItemDB.CLASSES[id].name if ItemDB.CLASSES.has(id) else id.capitalize()


static func _bb(col: Color, text: String) -> String:
	return "[color=#%s]%s[/color]" % [col.to_html(false), text]


static func _section(text: String) -> String:
	return "[font_size=5] [/font_size]\n%s" % _bb(C_GOLD, text)


func _label(text: String, px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", Game.font_px(px))
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _style(b: Button, on: bool) -> void:
	for st: String in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.17, 0.14, 0.24) if on or st != "normal" else Color(0.09, 0.075, 0.13)
		sb.border_color = C_GOLD if on else (Color(0.55, 0.9, 0.95) if st != "normal" else Color(0.25, 0.22, 0.34))
		sb.set_border_width_all(1)
		sb.set_content_margin_all(0)
		b.add_theme_stylebox_override(st, sb)
