extends ColorRect
## The skill tree's screen (HUD opens it on the skills key and after the mirror; Drayton, Dec 21 2026, from the
## mockups): the map (SkillTreeView), the points to spend, and on the right everything the tree gives you so far.
## The HUD owns pausing and closing. No class_name on purpose (see skill_tree.gd).

const C_TEXT := Color(0.93, 0.9, 0.84)
const C_LINE := Color("453d59")
const SIDE_W := 106.0
const TOP := 30.0
const GEAR_W := 82.0
const M := 8.0

var view: SkillTreeView
var title: Label
var close: Button
var gear: Button                # opens the inventory over this
var _gain: Label
var _points: Label
var _points_box: StyleBoxFlat
var _hint: Label
var _leave := ""                 # what the button says when you can leave
var _nudge: Tween
var _totals: RichTextLabel


func _init() -> void:
	color = Color("0d0a14")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	title = _label(16, Color.WHITE)
	_put(title, 0, 0, 0, 0, M, 3, 150, 26)
	_gain = _label(9, Color("b8aa88"))
	_put(_gain, 0, 0, 0, 0, 90, 10, 330, 26)
	_points = _label(10, SkillTreeView.C_GOLD)
	_points.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_points_box = StyleBoxFlat.new()
	_points_box.draw_center = false
	_points_box.set_border_width_all(1)
	_points.add_theme_stylebox_override("normal", _points_box)
	_put(_points, 1, 0, 1, 0, -M - SIDE_W, 8, -M, 25)
	view = SkillTreeView.new()
	_put(view, 0, 0, 1, 1, M, TOP, -M - SIDE_W - 6, -M - 10)
	_frame(0, 0, 1, 1, M, TOP, -M - SIDE_W - 6, -M - 10)
	_hint = _label(8, Color("7d7393"))
	_put(_hint, 0, 1, 1, 1, M + 2, -M - 9, -M - SIDE_W - 7, -M + 4)
	var head := _label(10, Color.WHITE)
	head.text = "Your tree gives you"
	_frame(1, 0, 1, 1, -M - SIDE_W, TOP, -M, -M - 24)
	_put(head, 1, 0, 1, 0, -M - SIDE_W + 5, TOP + 2, -M, TOP + 16)
	_totals = RichTextLabel.new()
	_totals.bbcode_enabled = true
	_totals.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_totals.add_theme_font_size_override("normal_font_size", Game.font_px(8))
	_totals.add_theme_color_override("default_color", C_TEXT)
	ScrollText.setup(_totals)
	_put(_totals, 1, 0, 1, 1, -M - SIDE_W + 5, TOP + 17, -M - 2, -M - 27)
	close = _button(11)
	_put(close, 1, 1, 1, 1, -M - SIDE_W, -M - 19, -M, -M)
	gear = _button(9)
	_put(gear, 1, 0, 1, 0, -M - SIDE_W - 6 - GEAR_W, 8, -M - SIDE_W - 6, 25)
	view.pop_room = SIDE_W + 6.0
	view.lit.connect(_show_points)
	view._pop.reparent(self)                     # over everything here, and not cut off at the map's edge


func _button(px: int) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", Game.font_px(px))
	for st in [["normal", Color(0.14, 0.12, 0.2), Color(0.3, 0.28, 0.4)], ["hover", Color(0.2, 0.3, 0.36), Color(0.55, 0.9, 0.95)],
			["pressed", Color(0.2, 0.3, 0.36), Color(0.55, 0.9, 0.95)]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = st[1]
		sb.border_color = st[2]
		sb.set_border_width_all(1)
		b.add_theme_stylebox_override(st[0], sb)
	return b


func _label(px: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", Game.font_px(px))
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Add a control with its anchors (0 or 1: which edges it follows) and offsets.
func _put(c: Control, al: float, at: float, ar: float, ab: float, l: float, t: float, r: float, b: float) -> void:
	add_child(c)
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b


func _frame(al: float, at: float, ar: float, ab: float, l: float, t: float, r: float, b: float) -> void:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = C_LINE
	sb.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", sb)
	_put(p, al, at, ar, ab, l, t, r, b)


func open(heading: String, gain: String, button: String) -> void:
	title.text = heading
	_gain.text = gain
	_gain.offset_left = M + ceilf(title.get_theme_font("font").get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.font_px(16)).x) + 10.0
	_leave = button
	gear.text = "Inventory  (%s)" % Game.key_name("inventory")
	visible = true
	view.open_at_you()
	refresh()


## The points box counts down as a path lights up.
func _show_points() -> void:
	var n := Game.skill_points + view.waiting()
	_points.text = "%d point%s to spend" % [n, "" if n == 1 else "s"]
	var col: Color = SkillTreeView.C_GOLD if n > 0 else Color("7d7393")
	_points.add_theme_color_override("font_color", col)
	_points_box.border_color = col


func refresh() -> void:
	_show_points()
	var stay := Game.must_spend()                # (the level-up screen: every point first)
	close.text = "Spend all points" if stay else _leave
	close.add_theme_color_override("font_color", Color("7d7393") if stay else C_TEXT)
	close.add_theme_color_override("font_hover_color", Color("7d7393") if stay else Color.WHITE)
	if Game.pad.active:
		_hint.text = "%s learns the path, or undoes it · %s and %s zoom" % [Gamepad.XBOX_NAMES.get(JOY_BUTTON_A, "A") if not Gamepad.playstation else Gamepad.PS_NAMES.get(JOY_BUTTON_A, "X"),
				"L2" if Gamepad.playstation else "LT", "R2" if Gamepad.playstation else "RT"]
	else:
		_hint.text = "Drag to pan · Scroll to zoom · Click to learn the path, again to undo it"
	var t := Game.tree
	var lines := PackedStringArray()
	var ids: Array = Game.skills.keys()
	for l: String in t.stat_lines(ids, Game.road_mult()):
		lines.append("[color=#%s]%s[/color]" % [SkillTreeView.C_GOOD.to_html(false), l])
	for id: String in ids:
		var nd: Dictionary = t.nodes[id]
		if nd.perk != "":
			lines.append("[url=%s][color=#%s]%s[/color][/url]" % [id, (t.COLORS[nd.region] as Color).to_html(false), nd.name])
	# hovering a key skill's name shows its window on the map, as if you hovered the node (Drayton, Dec 23 2026)
	_totals.meta_underlined = false
	if not _totals.meta_hover_started.is_connected(_on_skill_hover):
		_totals.meta_hover_started.connect(_on_skill_hover)
		_totals.meta_hover_ended.connect(func(_m): view._set_hover(""))
	if lines.is_empty():
		lines.append("[color=#7d7393]Nothing yet. Every level gives points to spend at the mirror.[/color]")
	_totals.text = "\n".join(lines)
	view.refresh()


func _on_skill_hover(m) -> void:
	if Game.tree.nodes.has(str(m)):
		view._set_hover(str(m))


## You tried to leave with points left: the points box flashes.
func nudge() -> void:
	Sfx.play("combo_miss")
	if _nudge:
		_nudge.kill()
	_points.modulate = Color(2.0, 2.0, 2.0)
	_points_box.draw_center = true
	_points_box.bg_color = Color(SkillTreeView.C_GOLD, 0.45)
	_nudge = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	_nudge.tween_property(_points, "modulate", Color.WHITE, 0.45)
	_nudge.tween_property(_points_box, "bg_color", Color(SkillTreeView.C_GOLD, 0.0), 0.45)


func _input(event: InputEvent) -> void:
	if visible and _totals.get_global_rect().has_point(_totals.get_global_mouse_position()) and ScrollText.wheel(_totals, event):
		get_viewport().set_input_as_handled()
