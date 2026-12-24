extends Control
## The workbench (Drayton, Dec 23 2026): a status from a weaker item goes on a stronger one of its kind. Everything is on one
## screen, and you start from the item you want to improve (Drayton, Dec 23 2026: "the workbench is kind of confusing with how
## it works. especially for gems"; it used to start from the item to use up): your items on the left, the one to improve in the
## middle, every effect it could get listed on the right, and what it keeps, gains and loses below. What can't be improved is
## dim, and says why when you point at it. Nothing changes before the Add button.
## No class_name on purpose: the HUD preloads it.

signal left
signal made(old: Dictionary, item: Dictionary, color: Color)

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const MenuList := preload("res://scripts/UI/menu_list.gd")
const LOOK := {"saturation": 0.8, "tint": Color(0.86, 0.8, 0.76), "left": 0.94, "left_reach": 0.75, "right": 0.9, "right_reach": 0.8}
const FADE := 0.15
const CELL := 30.0
const COLS := 5
const ITEM_CARD := Rect2(174, 42, 134, 124)
const FX_CARD := Rect2(314, 42, 154, 124)
const INFO := Rect2(174, 171, 294, 64)
const LINE_H := 22.0
const FX_H := 32.0
const SUM_H := 14.0
const HOW := "Pick an item to improve, then an effect to add from a weaker item of the same kind. The weaker item is used up, and this bench works once."

var cells: Array[Dictionary] = []     # {button, item}: what you have
var picks: Array[Dictionary] = []     # {button, old, move}: the effects the item could get
var lines: Array[Dictionary] = []     # {button, line}: the item's bonuses
var item = null                       # the one to improve
var old = null                        # the weaker one the effect comes from, used up
var move := 0
var line := 0
var make: Button
var info: RichTextLabel

var _back: ColorRect
var _stuff: Control                   # everything that changes with a choice
var _fx: ScrollContainer
var _sum: Control                     # what it keeps, gains and loses, in the place of `info`
var _make_label: Label
var _tw: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_back = MenuArt.backdrop(LOOK)
	add_child(_back)
	var title := MenuArt.title("Workbench", 21)
	title.position = Vector2(14, 4)
	_back.add_child(title)
	for r: Rect2 in [ITEM_CARD, FX_CARD, INFO]:
		var box := Panel.new()
		box.add_theme_stylebox_override("panel", MenuArt.box(6))
		box.mouse_filter = MOUSE_FILTER_IGNORE
		box.position = r.position
		box.size = r.size
		_back.add_child(box)
	_text("1. Item to improve", ITEM_CARD.position + Vector2(7, -15), 120, MenuArt.C_GOLD, _back)
	_text("2. Effect to add", FX_CARD.position + Vector2(7, -15), 140, MenuArt.C_GOLD, _back)
	_stuff = Control.new()
	_stuff.mouse_filter = MOUSE_FILTER_IGNORE
	_back.add_child(_stuff)
	_fx = ScrollContainer.new()
	_fx.position = FX_CARD.position + Vector2(4, 4)
	_fx.size = FX_CARD.size - Vector2(7, 8)
	_fx.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ScrollText.style_bar(_fx.get_v_scroll_bar())
	_back.add_child(_fx)
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	ScrollText.setup(info)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("normal_font_size", Game.FONT_SMALL)
	info.add_theme_font_size_override("bold_font_size", Game.FONT_SMALL)
	info.add_theme_color_override("default_color", MenuArt.C_TEXT)
	info.mouse_filter = MOUSE_FILTER_IGNORE
	info.position = INFO.position + Vector2(7, 5)
	info.size = INFO.size - Vector2(12, 9)
	_back.add_child(info)
	_sum = Control.new()
	_sum.mouse_filter = MOUSE_FILTER_IGNORE
	_sum.position = INFO.position
	_back.add_child(_sum)
	var leave := MenuList.new()
	leave.position = Vector2(12, 242)
	_back.add_child(leave)
	var b := leave.add("Leave", left.emit)
	leave.set_hot(-1)                                   # (lit only while it's picked)
	b.mouse_exited.connect(leave.set_hot.bind(-1))
	make = MenuArt.flat_button(Vector2(FX_CARD.size.x, 20))
	make.position = Vector2(FX_CARD.position.x, 240)
	make.pressed.connect(_make)
	_back.add_child(make)
	make.add_child(MenuArt.bar(make.size))
	_make_label = MenuArt.title("Add", 13)
	_make_label.size = make.size
	_make_label.position.y = -1
	_make_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_make_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	make.add_child(_make_label)
	make.mouse_entered.connect(func(): make.modulate = Color(1.25, 1.2, 1.1))
	make.mouse_exited.connect(func(): make.modulate = Color.WHITE)


func open() -> void:
	old = null
	item = null
	visible = true
	_fill()
	if not cells.is_empty():
		var first := cells.filter(func(c): return _usable(c.item))
		Game.pad.select_control.call_deferred((first if not first.is_empty() else cells)[0].button)
	if _tw:
		_tw.kill()
	modulate.a = 0.0
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 1.0, FADE)


## The wheel scrolls the effects while the mouse is on them, else the text below.
func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and not _fx.get_global_rect().has_point(get_global_mouse_position()) and ScrollText.wheel(info, event):
		get_viewport().set_input_as_handled()


# ---------------- the rules, as the screen needs them ----------------

## Every effect `it` could get: [the weaker item it is on, which of its statuses].
func _offers(it: Dictionary) -> Array:
	var out: Array = []
	for e in Game.owned():
		for m in ItemDB.transfer_moves(e[1]):
			if not ItemDB.transfer_lines(e[1], m, it).is_empty():
				out.append([e[1], m])
	return out


func _usable(it: Dictionary) -> bool:
	return not _offers(it).is_empty()


## Why an item is dim.
func _why(it: Dictionary) -> String:
	var kind: String = ItemDB.KIND_NAMES[it.kind].to_lower()
	if it.get("rusted", false):
		return "Rusted items can't be improved."
	var from := Game.owned().filter(func(e): return e[1].kind == it.kind and not is_same(e[1], it) and not ItemDB.transfer_moves(e[1]).is_empty())
	if from.is_empty():
		return "You have no other %s with a status to add." % kind
	if not from.any(func(e): return ItemDB.item_power(e[1]) < ItemDB.item_power(it)):
		return "The effect has to come from a weaker %s, and yours aren't." % kind
	if it.kind != "gem" and it.affixes.is_empty():
		return "Has no bonus to replace."
	return "Already has what your weaker items could add, or is too common to hold it."


# ---------------- choices ----------------

func _click(it: Dictionary) -> void:
	if is_same(it, item):
		item = null
	elif _usable(it):
		item = it
	else:
		Sfx.play("combo_miss")
		return
	old = null
	_fx.scroll_vertical = 0
	Sfx.play("ui_select")
	_refill(it)


func _pick(from: Dictionary, m: int) -> void:
	if is_same(from, old) and m == move:
		old = null
	else:
		old = from
		move = m
		_first_line()
	Sfx.play("ui_select")
	_refill(null)


func _set_line(l: int) -> void:
	line = l
	Sfx.play("ui_select")
	_refill(null)


## To start with, the status takes the place of a plain bonus rather than another status.
func _first_line() -> void:
	line = _line_for(old, move)


func _line_for(from: Dictionary, m: int) -> int:
	var can := ItemDB.transfer_lines(from, m, item)
	for l in can:
		if l >= 0 and not ItemDB.AFFIX_THEMES.has(item.affixes[l].id):
			return l
	return can[0]


func _make() -> void:
	if old == null:
		return
	var was: Dictionary = old
	var col := _color(ItemDB.transfer_affix(old, move, item))
	Game.transfer(old, move, item, line)
	made.emit(was, item, col)
	left.emit()


## Esc: takes back the last choice first, then leaves.
func back() -> void:
	if old != null:
		_pick(old, move)
	elif item != null:
		_click(item)
	else:
		left.emit()


# ---------------- drawing it up ----------------

## Draws it up again; a controller's selection goes on to the next choice: the first effect, then Add.
func _refill(on) -> void:
	_fill()
	var to: Control = make if old != null else (picks[0].button if not picks.is_empty() else null)
	if to == null:
		for c in cells:
			if on != null and is_same(c.item, on):
				to = c.button
	if to:
		Game.pad.select_control.call_deferred(to)


func _fill() -> void:
	var at := _fx.scroll_vertical
	for from: Control in [_stuff, _fx]:
		for c in from.get_children():
			from.remove_child(c)
			c.queue_free()
	cells.clear()
	picks.clear()
	lines.clear()
	var have := Game.owned()
	var y := 40.0
	for part: Array in [["Worn", have.filter(func(e): return e[0] != "")], ["Bag", have.filter(func(e): return e[0] == "")]]:
		_text(part[0], Vector2(16, y - 3), 100, MenuArt.C_DIM)
		y += 13
		for i in part[1].size():
			_cell(part[1][i][1], Vector2(15 + (i % COLS) * CELL, y + (i / COLS) * CELL))
		y += ceilf(maxf(part[1].size(), 1) / COLS) * CELL + 5
	_item_card()
	_fx_card()
	_fx.set_deferred("scroll_vertical", at)
	make.visible = old != null
	if old != null:
		var a := ItemDB.transfer_affix(old, move, item)
		_make_label.text = "Add %s" % ItemDB.THEMES[ItemDB.AFFIX_THEMES[a.id][0]].name
	_tell(null)


## Gold: the item to improve. Red: the one that gets used up.
func _cell(it: Dictionary, at: Vector2) -> void:
	var b := MenuArt.flat_button(Vector2(28, 28))
	b.position = at
	var s := InvSlot.new()
	s.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(s)
	s.set_item(it)
	var chosen := is_same(it, item) or is_same(it, old)
	var lit: bool = chosen or (_usable(it) if item == null else picks_from(it))
	s.modulate = Color.WHITE if lit else Color(0.42, 0.4, 0.44)
	var ring := ReferenceRect.new()
	ring.editor_only = false
	ring.border_color = MenuArt.C_NO if is_same(it, old) else (MenuArt.C_GOLD if chosen else MenuArt.C_TEXT)
	ring.border_width = 2.0 if chosen else 1.0
	ring.position = Vector2(-1, -1)
	ring.size = Vector2(30, 30)
	ring.mouse_filter = MOUSE_FILTER_IGNORE
	ring.visible = chosen
	b.add_child(ring)
	b.mouse_entered.connect(func(): ring.visible = true; _tell(it))
	b.mouse_exited.connect(func(): ring.visible = chosen; _tell(null))
	b.pressed.connect(_click.bind(it))
	_stuff.add_child(b)
	cells.append({"button": b, "item": it})


## Whether one of the effects on offer comes from `it`.
func picks_from(it: Dictionary) -> bool:
	return _offers(item).any(func(o): return is_same(o[0], it))


## What `it` does (and why it can't be improved), or with nothing pointed at, what the choice changes or how the bench works.
func _tell(it) -> void:
	_sum.visible = it == null and old != null
	info.visible = not _sum.visible
	if it != null:
		var bad := "" if _usable(it) or is_same(it, old) else "[color=#%s]%s[/color]\n" % [MenuArt.C_NO.to_html(false), _why(it)]
		ScrollText.set_text(info, bad + ItemDB.tooltip_bb(it, Game.equipped, Game.boons, false, false))
	elif old != null:
		_summary(old, move, line)
	elif item != null:
		ScrollText.set_text(info, "Now pick an effect to add. The item it comes from is used up.")
	elif cells.any(func(c): return _usable(c.item)):
		ScrollText.set_text(info, HOW)
	else:
		ScrollText.set_text(info, HOW + "\n[color=#%s]Nothing you have can be improved yet.[/color]" % MenuArt.C_NO.to_html(false))


## What adding that effect would keep, gain, lose and use up.
func _summary(from: Dictionary, m: int, l: int) -> void:
	_sum.visible = true
	info.visible = false
	for c in _sum.get_children():
		_sum.remove_child(c)
		c.queue_free()
	var a := ItemDB.transfer_affix(from, m, item)
	var keeps: Array[String] = []
	if item.kind == "gem":
		keeps.append(ItemDB.gem_hit_text(item))
	for i in item.affixes.size():
		if i != l:
			keeps.append(ItemDB.affix_text(item.affixes[i]))
	if item.has("prop"):
		keeps.append(ItemDB.LEGENDARY_PROPS[item.prop].name)
	var others: int = from.affixes.size() + int(from.kind == "gem") + int(from.has("prop")) - 1
	var rows := [["Keeps", ", ".join(keeps) if not keeps.is_empty() else "Its damage and other numbers" if item.kind == "head" else "Everything else", MenuArt.C_TEXT],
		["Gains", ItemDB.affix_text(a), _color(a)],
		["Loses", ItemDB.affix_text(item.affixes[l]) if l >= 0 else "Nothing", MenuArt.C_NO if l >= 0 else MenuArt.C_DIM],
		["Uses up", "Your %s%s" % [ItemDB.item_name(from), "" if others < 1 else " and its other effect" if others == 1 else " and its %d other effects" % others], MenuArt.C_NO]]
	for i in rows.size():
		_text(rows[i][0], Vector2(8, 3 + i * SUM_H), 44, MenuArt.C_DIM, _sum)
		var t := _text(rows[i][1], Vector2(52, 3 + i * SUM_H), INFO.size.x - 58, rows[i][2], _sum)
		t.clip_text = true
		t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		t.set_size.call_deferred(Vector2(INFO.size.x - 58, SUM_H))


## The item with the effect on it.
func finished() -> Dictionary:
	var it: Dictionary = item.duplicate(true)
	ItemDB.transfer_apply(old, move, it, line)
	return it


func _item_card() -> void:
	var r := ITEM_CARD
	if item == null:
		_text("Pick one of your items", r.position + Vector2(10, 9), r.size.x - 16, MenuArt.C_DIM)
		return
	var s := InvSlot.new()
	s.mouse_filter = MOUSE_FILTER_IGNORE
	s.position = r.position + Vector2(6, 5)
	_stuff.add_child(s)
	s.set_item(item)
	_wrap(_text(ItemDB.item_name(item), r.position + Vector2(39, 5), r.size.x - 44, ItemDB.rarity_color(item)), Vector2(r.size.x - 44, 28))
	var y := 0
	if item.kind == "gem":
		_line_row(y, ItemDB.gem_hit_text(item), _color({"id": "g_" + item.type}), false, false, Callable())
		y += 1
	var could: Array = ItemDB.transfer_lines(old, move, item) if old != null else []
	for i in item.affixes.size():
		var a: Dictionary = item.affixes[i]
		lines.append({"button": _line_row(y, ItemDB.affix_text(a), _color(a), old != null and i == line, i in could and could.size() > 1, _set_line.bind(i)), "line": i})
		y += 1


func _color(a: Dictionary) -> Color:
	return ItemDB.reforge_color(a)


## A bonus of the item: crossed out if the effect takes its place, and a button if another could go instead.
func _line_row(i: int, text: String, col: Color, goes: bool, can: bool, press: Callable) -> Button:
	var b := MenuArt.flat_button(Vector2(ITEM_CARD.size.x - 8, LINE_H - 1))
	b.position = ITEM_CARD.position + Vector2(4, 35 + i * LINE_H)
	b.mouse_filter = MOUSE_FILTER_STOP if can else MOUSE_FILTER_IGNORE
	b.focus_mode = FOCUS_ALL if can else FOCUS_NONE
	var bar := MenuArt.bar(b.size)
	bar.visible = false
	b.add_child(bar)
	var w := b.size.x - 8
	var room: bool = Game.ui_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.FONT_SMALL).x < w - 38.0    # (for a word beside it)
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.scroll_active = false
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", Game.FONT_SMALL)
	l.add_theme_constant_override("line_separation", -3)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = Vector2(6, -1)
	l.size = Vector2(w, LINE_H)
	l.text = "[color=#%s]%s[/color]" % [(MenuArt.C_DIM if goes else col).to_html(false), "[s]%s[/s]" % text if goes else text]
	b.add_child(l)
	if goes and room:
		var t := _text("replaced", Vector2(b.size.x - 40, -1), 38, MenuArt.C_NO, b)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		t.set_size.call_deferred(Vector2(38, LINE_H))
	if can:
		b.mouse_entered.connect(func(): bar.visible = true; _summary(old, move, press.get_bound_arguments()[0]))
		b.mouse_exited.connect(func(): bar.visible = false; _tell(null))
		b.pressed.connect(press)
	_stuff.add_child(b)
	return b


## The effects it could get, each with the item it would come from, as strong as it would be.
func _fx_card() -> void:
	if item == null:
		return
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 1)
	_fx.add_child(list)
	for o in _offers(item):
		var a := ItemDB.transfer_affix(o[0], o[1], item)
		var on: bool = is_same(o[0], old) and o[1] == move
		var b := MenuArt.flat_button(Vector2(_fx.size.x - 7, FX_H))
		b.custom_minimum_size = b.size
		var bar := MenuArt.bar(b.size)
		bar.visible = on
		b.add_child(bar)
		var s := InvSlot.new()
		s.mouse_filter = MOUSE_FILTER_IGNORE
		s.position = Vector2(3, 2)
		b.add_child(s)
		s.set_item(o[0])
		var col := _color(a)
		_wrap(_text(ItemDB.affix_text(a), Vector2(35, 0), b.size.x - 37, col if on or old == null else col.darkened(0.25), b), Vector2(b.size.x - 37, FX_H))
		b.mouse_entered.connect(func(): bar.visible = true; _summary(o[0], o[1], line if on else _line_for(o[0], o[1])))
		b.mouse_exited.connect(func(): bar.visible = on; _tell(null))
		b.pressed.connect(_pick.bind(o[0], o[1]))
		list.add_child(b)
		picks.append({"button": b, "old": o[0], "move": o[1]})


func _wrap(l: Label, to: Vector2) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("line_spacing", -3)
	l.set_size.call_deferred(to)


func _text(text: String, at: Vector2, w: float, col: Color, to: Control = _stuff) -> Label:
	var l := MenuArt.label(text, 9, col)
	l.add_theme_font_size_override("font_size", Game.FONT_SMALL)
	l.position = at
	l.size.x = w
	to.add_child(l)
	return l
