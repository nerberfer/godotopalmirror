extends Control
## The workbench (Drayton, Dec 23 2026): move a status from an old item to a stronger one of its kind. Everything is on one
## screen (it was a list with a step for each choice; Drayton: "we need a better workbench menu"): your items on the left, the
## old item and the stronger one joined by the bench's opal vein, and what the item under the mouse does below them.
## Click an item to put it on the bench, again to take it off. What can't be used is dim, and says why when you point at it.
## The stronger item's card already shows the result: the status in place of the bonus you picked. Nothing changes before Make.
## No class_name on purpose: the HUD preloads it.

signal left
signal made(old: Dictionary, item: Dictionary)

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const MenuList := preload("res://scripts/UI/menu_list.gd")
const LOOK := {"saturation": 0.8, "tint": Color(0.86, 0.8, 0.76), "left": 0.94, "left_reach": 0.75, "right": 0.9, "right_reach": 0.8}
const FADE := 0.15
const CELL := 30.0
const COLS := 5
const OLD_CARD := Rect2(174, 42, 136, 108)
const NEW_CARD := Rect2(332, 42, 136, 108)
const INFO := Rect2(174, 156, 294, 74)
const LINE_H := 22.0
const VEIN_IDLE := Color(0.3, 0.42, 0.46)
const HOW := "Pick an item with a status, then a stronger one of the same kind. The status takes the place of a bonus you choose. The old item is used up, and this bench works once."

var cells: Array[Dictionary] = []     # {button, item}: what you have
var moves: Array[Dictionary] = []     # {button, move}: the old item's statuses
var lines: Array[Dictionary] = []     # {button, line}: the stronger item's bonuses
var old = null
var item = null                       # the stronger one
var move := 0
var line := 0
var make: Button
var info: RichTextLabel

var _back: ColorRect
var _stuff: Control                   # everything that changes with a choice
var _vein: Control
var _make_bar: TextureRect
var _make_label: Label
var _uses: Label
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
	for r: Rect2 in [OLD_CARD, NEW_CARD, INFO]:
		var box := Panel.new()
		box.add_theme_stylebox_override("panel", MenuArt.box(6))
		box.mouse_filter = MOUSE_FILTER_IGNORE
		box.position = r.position
		box.size = r.size
		_back.add_child(box)
	_text("Old item, used up", OLD_CARD.position + Vector2(7, -15), 120, MenuArt.C_DIM, _back)
	_text("Stronger item", NEW_CARD.position + Vector2(7, -15), 120, MenuArt.C_DIM, _back)
	_stuff = Control.new()
	_stuff.mouse_filter = MOUSE_FILTER_IGNORE
	_back.add_child(_stuff)
	_vein = Control.new()
	_vein.mouse_filter = MOUSE_FILTER_IGNORE
	_vein.draw.connect(_draw_vein)
	_back.add_child(_vein)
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
	var leave := MenuList.new()
	leave.position = Vector2(12, 242)
	_back.add_child(leave)
	var b := leave.add("Leave", left.emit)
	leave.set_hot(-1)                                   # (lit only while it's picked)
	b.mouse_exited.connect(leave.set_hot.bind(-1))
	make = MenuArt.flat_button(Vector2(NEW_CARD.size.x, 20))
	make.position = Vector2(NEW_CARD.position.x, 238)
	make.pressed.connect(_make)
	_back.add_child(make)
	_make_bar = MenuArt.bar(make.size)
	make.add_child(_make_bar)
	_make_label = MenuArt.title("Move the status", 13)
	_make_label.size = make.size
	_make_label.position.y = -1
	_make_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_make_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	make.add_child(_make_label)
	make.mouse_entered.connect(func(): make.modulate = Color(1.25, 1.2, 1.1))
	make.mouse_exited.connect(func(): make.modulate = Color.WHITE)
	_uses = _text("", Vector2(OLD_CARD.position.x, 241), 150, MenuArt.C_NO, _back)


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


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and ScrollText.wheel(info, event):
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if visible:
		_vein.queue_redraw()


# ---------------- the rules, as the screen needs them ----------------

## The statuses of `it` that another of your items could take.
func _moves(it: Dictionary) -> Array:
	return ItemDB.transfer_moves(it).filter(func(m): return Game.owned().any(func(e): return not ItemDB.transfer_lines(it, m, e[1]).is_empty()))


func _usable(it: Dictionary) -> bool:
	if old == null:
		return not _moves(it).is_empty()
	return is_same(it, old) or is_same(it, item) or not _moves_to(it).is_empty()


## The old item's statuses that `it` could take.
func _moves_to(it: Dictionary) -> Array:
	return ItemDB.transfer_moves(old).filter(func(m): return not ItemDB.transfer_lines(old, m, it).is_empty())


## Why an item is dim.
func _why(it: Dictionary) -> String:
	var kind: String = ItemDB.KIND_NAMES[it.kind].to_lower()
	if it.get("rusted", false):
		return "Rusted items can't be used here."
	if old == null:
		if ItemDB.transfer_moves(it).is_empty():
			return "Has no status to move."
		return "You have no stronger %s that can take its status." % kind
	if it.kind != old.kind:
		return "Must be the same kind: %s." % ItemDB.KIND_NAMES[old.kind].to_lower()
	if ItemDB.item_power(it) <= ItemDB.item_power(old):
		return "Must be stronger than the old item."
	if it.kind == "gem":
		return "A legendary gem can't change." if it.has("prop") else "It already has this status."
	if it.affixes.is_empty():
		return "Has no bonus to replace."
	return "Already has this bonus, as strong, or is too common to hold it."


# ---------------- choices ----------------

func _click(it: Dictionary) -> void:
	if is_same(it, old):
		old = null
		item = null
	elif is_same(it, item):
		item = null
	elif old != null and not _moves_to(it).is_empty():
		item = it
		if not move in _moves_to(it):
			move = _moves_to(it)[0]
		_first_line()
	elif not _moves(it).is_empty():
		old = it
		item = null
		move = _moves(it)[0]
	else:
		Sfx.play("combo_miss")
		return
	Sfx.play("ui_select")
	_refill(it)


func _set_move(m: int) -> void:
	move = m
	if item != null:
		if ItemDB.transfer_lines(old, move, item).is_empty():
			item = null
		else:
			_first_line()
	Sfx.play("ui_select")
	_refill(null)


func _set_line(l: int) -> void:
	line = l
	Sfx.play("ui_select")
	_refill(null)


## To start with, the status takes the place of a plain bonus rather than another status.
func _first_line() -> void:
	var can := ItemDB.transfer_lines(old, move, item)
	line = can[0]
	for l in can:
		if l >= 0 and not ItemDB.AFFIX_THEMES.has(item.affixes[l].id):
			line = l
			return


func _make() -> void:
	if item == null:
		return
	var was: Dictionary = old
	Game.transfer(old, move, item, line)
	made.emit(was, item)
	left.emit()


## Esc: takes what's on the bench off first, then leaves.
func back() -> void:
	if old != null:
		_click(item if item != null else old)
	else:
		left.emit()


# ---------------- drawing it up ----------------

## Draws it up again; a controller's selection goes back to the item it was on, or to Make once that's possible.
func _refill(on) -> void:
	_fill()
	var to: Control = make if item != null else null
	if to == null:
		for c in cells:
			if on != null and is_same(c.item, on):
				to = c.button
	if to:
		Game.pad.select_control.call_deferred(to)


func _fill() -> void:
	for c in _stuff.get_children():
		_stuff.remove_child(c)
		c.queue_free()
	cells.clear()
	moves.clear()
	lines.clear()
	var have := Game.owned()
	var y := 40.0
	for part: Array in [["Worn", have.filter(func(e): return e[0] != "")], ["Bag", have.filter(func(e): return e[0] == "")]]:
		_text(part[0], Vector2(16, y - 3), 100, MenuArt.C_DIM)
		y += 13
		for i in part[1].size():
			_cell(part[1][i][1], Vector2(15 + (i % COLS) * CELL, y + (i / COLS) * CELL))
		y += ceilf(maxf(part[1].size(), 1) / COLS) * CELL + 5
	_old_card()
	_new_card()
	make.visible = item != null
	_uses.text = "Uses up your %s" % ItemDB.item_name(old) if item != null else ""
	_tell(null)


func _cell(it: Dictionary, at: Vector2) -> void:
	var b := MenuArt.flat_button(Vector2(28, 28))
	b.position = at
	var s := InvSlot.new()
	s.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(s)
	s.set_item(it)
	s.modulate = Color.WHITE if _usable(it) else Color(0.42, 0.4, 0.44)
	var chosen := is_same(it, old) or is_same(it, item)
	var ring := ReferenceRect.new()
	ring.editor_only = false
	ring.border_color = MenuArt.C_GOLD if chosen else MenuArt.C_TEXT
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


## What `it` does (and why it can't be used), or with nothing pointed at, the finished item or how the bench works.
func _tell(it) -> void:
	if it != null:
		var bad := "" if _usable(it) else "[color=#%s]%s[/color]\n" % [MenuArt.C_NO.to_html(false), _why(it)]
		ScrollText.set_text(info, bad + ItemDB.tooltip_bb(it, Game.equipped, Game.boons, false, false))
	elif item != null:
		var swap := ""
		if line >= 0:
			swap = "Replaces [color=#%s]%s[/color]" % [MenuArt.C_NO.to_html(false), ItemDB.affix_text(item.affixes[line])]
			swap += ". Click another bonus to replace that instead.\n" if ItemDB.transfer_lines(old, move, item).size() > 1 else ".\n"
		ScrollText.set_text(info, swap + ItemDB.tooltip_bb(finished(), Game.equipped, Game.boons, false, false))
	elif old != null:
		ScrollText.set_text(info, "Now pick a stronger %s to put it on." % ItemDB.KIND_NAMES[old.kind].to_lower())
	elif cells.any(func(c): return _usable(c.item)):
		ScrollText.set_text(info, HOW)
	else:
		ScrollText.set_text(info, HOW + "\n\n[color=#%s]Nothing you have can be used yet.[/color]" % MenuArt.C_NO.to_html(false))


## The stronger item with the status on it.
func finished() -> Dictionary:
	var it: Dictionary = item.duplicate(true)
	ItemDB.transfer_apply(old, move, it, line)
	return it


## The item's square by the vein, and its name beside it.
func _head(r: Rect2, it, right: bool, hint: String) -> void:
	var s := InvSlot.new()
	s.mouse_filter = MOUSE_FILTER_IGNORE
	s.position = Vector2(r.end.x - 34 if right else r.position.x + 6, r.position.y + 6)
	_stuff.add_child(s)
	s.set_item(it)
	var l := _text(ItemDB.item_name(it) if it != null else hint, Vector2(r.position.x + (7 if right else 39), r.position.y + 6), r.size.x - 48, ItemDB.rarity_color(it) if it != null else MenuArt.C_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("line_spacing", -2)
	l.set_size.call_deferred(Vector2(r.size.x - 48, 28))


func _old_card() -> void:
	_head(OLD_CARD, old, true, "Pick an item with a status")
	if old == null:
		return
	var could: Array = _moves(old) if item == null else _moves_to(item)
	var all := ItemDB.transfer_moves(old)
	for i in all.size():
		var m: int = all[i]
		var txt: String = ItemDB.gem_hit_text(old) if m == ItemDB.GEM_LINE else ItemDB.affix_text(old.affixes[m])
		var b := _line_row(OLD_CARD, i, txt, _color(m), m == move, m in could and all.size() > 1, _set_move.bind(m))
		moves.append({"button": b, "move": m})


func _new_card() -> void:
	_head(NEW_CARD, finished() if item != null else null, false, "Then a stronger one")
	if item == null:
		return
	if move == ItemDB.GEM_LINE:
		lines.append({"button": _line_row(NEW_CARD, 0, ItemDB.gem_hit_text(finished()), _color(move), true, false, Callable()), "line": line})
		return
	var could := ItemDB.transfer_lines(old, move, item)
	for l in item.affixes.size():
		var on: bool = l == line
		var a: Dictionary = finished().affixes[l] if on else item.affixes[l]
		var b := _line_row(NEW_CARD, l, ItemDB.affix_text(a), ItemDB.reforge_color(a), on, l in could and could.size() > 1, _set_line.bind(l))
		lines.append({"button": b, "line": l})


func _color(m: int) -> Color:
	return ItemDB.theme_color(ItemDB.GEM_THEMES[old.type][0]) if m == ItemDB.GEM_LINE else ItemDB.reforge_color(old.affixes[m])


## A bonus on a card. Lit: the status that moves, or the bonus it takes the place of (whose words it already shows).
func _line_row(r: Rect2, i: int, text: String, col: Color, lit: bool, can: bool, press: Callable) -> Button:
	var b := MenuArt.flat_button(Vector2(r.size.x - 8, LINE_H - 1))
	b.position = r.position + Vector2(4, 38 + i * LINE_H)
	b.mouse_filter = MOUSE_FILTER_STOP if can else MOUSE_FILTER_IGNORE
	b.focus_mode = FOCUS_ALL if can else FOCUS_NONE
	var bar := MenuArt.bar(b.size)
	bar.visible = lit
	b.add_child(bar)
	var l := _text(text, Vector2(6, -1), b.size.x - 8, col if lit or can else col.darkened(0.35), b)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.max_lines_visible = 2
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("line_spacing", -3)
	l.set_size.call_deferred(Vector2(b.size.x - 8, LINE_H))
	if can:
		b.mouse_entered.connect(func(): bar.visible = true)
		b.mouse_exited.connect(func(): bar.visible = lit)
		b.pressed.connect(press)
	_stuff.add_child(b)
	return b


func _text(text: String, at: Vector2, w: float, col: Color, to: Control = _stuff) -> Label:
	var l := MenuArt.label(text, 9, col)
	l.add_theme_font_size_override("font_size", Game.FONT_SMALL)
	l.position = at
	l.size.x = w
	to.add_child(l)
	return l


## The bench's vein of opal, from the old item to the stronger one: the status runs along it once both are there.
func _draw_vein() -> void:
	var a := Vector2(OLD_CARD.end.x - 5, OLD_CARD.position.y + 20)
	var b := Vector2(NEW_CARD.position.x + 5, a.y)
	var col := _color(move) if old != null else VEIN_IDLE
	var t := Time.get_ticks_msec() * 0.001
	var n := int(b.x - a.x)
	for i in n:
		var tri: float = absf(fmod(i * 0.25, 4.0) - 2.0) - 1.0
		var p := Vector2(a.x + i, a.y + roundf(tri * 3.0))
		var on: bool = item != null or (old != null and i < n * 0.45)
		_vein.draw_rect(Rect2(p - Vector2(0, 2), Vector2(1, 5)), Color(MenuArt.C_GOLD.darkened(0.45), 1.0))
		var glow := maxf(0.0, 1.0 - absf(fposmod(i / float(n) - t * 0.9, 1.0) - 0.5) * 5.0) if item != null else 0.0
		_vein.draw_rect(Rect2(p - Vector2(0, 1), Vector2(1, 3)), (col if on else VEIN_IDLE).lerp(Color.WHITE, glow * 0.8))
