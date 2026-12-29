extends CanvasLayer
class_name ChestScreen
## A chest's choice (Drayton, Dec 21 2026: a choice at every chest, on a screen that lets you make it against
## what you're wearing; from his pick of the mockups). The options are on the left: 2 items on the floor, 2 to 5
## at the end of it, then bonus XP and a healing draught. The one you point out is set beside what you wear on
## the right, with what your build gains and loses. The game is paused, and the screen stays until one is taken
## (Drayton, Dec 22 2026); the inventory and the skill tree open from it, by key or button, and close back to it.
##   Mouse: click an option, then a button (double-click takes and equips). Keys: 1-7 and Enter.
##   Controller: the stick previews options, A goes to the option's button, A again takes it.

signal closed

const C_TEXT := Color(0.93, 0.9, 0.84)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_HEAD := Color(0.55, 0.9, 0.95)
const C_XP := Color(0.55, 0.85, 1.0)
const C_DRAUGHT := Color(1.0, 0.5, 0.5)
const C_SELECT := Color(1.0, 0.85, 0.4)
const DIM_BB := "#a8a2b4"

const SIZE := Vector2(464, 256)
const LIST_W := 216.0
const ROW_H := 34.0
const ROW_TIGHT := 30.0       # with more than 5 items (Treasure Map on an opal gold chest)
const CARD_MIN_H := 40.0         # the item cards' text never gets shorter than this
const LINES_MAX_H := 96.0        # "If equipped" grows with its lines up to this, then scrolls
const REVEAL := 0.38            # s the lid takes to open before the screen comes up

const ICON_XP := preload("res://assets/ui/xp_icon.png")
const ICON_DRAUGHT := preload("res://assets/sprites/potion.png")

var gear: Button                  # opens the inventory (HUD)
var tree: Button                  # opens the skill tree (HUD)
var aside := false                # put away while the inventory or the skill tree is up
var chest: Area3D                 # the chest being opened (chest.gd; untyped on purpose, see CLAUDE.md "Engine")
var _sel := -1
var _rows: Array[Button] = []

var _back: ColorRect
var _root: Control               # everything but the backdrop: hidden until the lid is open
var _title: Label
var _note: Label
var _one: Label                  # "Choose one"
var _list: VBoxContainer
var _cards: HBoxContainer        # an item beside the one it replaces
var _old_slot: InvSlot
var _old_cap: Label
var _old_name: Label
var _old_text: RichTextLabel
var _new_slot: InvSlot
var _new_name: Label
var _new_text: RichTextLabel
var _lines_head: Label
var _lines: RichTextLabel        # "If equipped", or what the XP or the draught does
var _build_row: HFlowContainer
var _take: Button
var _bag: Button
var _tw: Tween
var _nudge: Tween


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


# ---------------- opening and closing ----------------

func open(c: Area3D) -> void:
	chest = c
	chest.open_lid()
	visible = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	gear.text = "Inventory  (%s)" % Game.key_name("inventory")
	# (in a menu the D-pad selects, so on a controller the tree has only its button)
	tree.text = "Skill tree" if Game.pad.active else "Skill tree  (%s)" % Game.key_name("skills")
	_fill()
	_root.visible = false
	_root.modulate.a = 0.0
	_back.color = Color(0.03, 0.02, 0.05, 0.0)    # (watch the lid go up first)
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_interval(REVEAL)
	_tw.tween_callback(_reveal)
	_tw.tween_property(_root, "modulate:a", 1.0, 0.12)
	_tw.parallel().tween_property(_back, "color:a", 0.88, 0.12)


func _reveal() -> void:
	_root.visible = true
	_select(0)
	Game.pad.select_control.call_deferred(_rows[0])


## The options are up (not the lid still opening, nor put aside).
func is_up() -> bool:
	return visible and _root.visible


## Out of the way for the inventory or the skill tree; the game stays paused.
func put_aside() -> void:
	if not is_up():
		return
	aside = true
	visible = false


## Back from them, on the same option: what you wear, your bag or your flask may have changed.
func bring_back() -> void:
	aside = false
	visible = true
	var was := _sel
	_fill()
	_select(0 if _rows[was].disabled else was)
	Game.pad.select_control.call_deferred(_rows[_sel])


## Esc or B: there's no leaving without a choice, so "Choose one" flashes.
func nudge() -> void:
	if not is_up():
		return
	Sfx.play("combo_miss")
	if _nudge:
		_nudge.kill()
	_one.modulate = Color(2.4, 2.1, 1.0)
	_nudge = create_tween()
	_nudge.tween_property(_one, "modulate", Color.WHITE, 0.6)


## Once something is taken.
func close() -> void:
	if not visible:
		return
	if _tw:
		_tw.kill()
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if is_instance_valid(chest):
		chest._prompt()
	closed.emit()


func _take_selected(equip: bool) -> void:
	if _sel < 0 or (_take.disabled and equip) or not is_instance_valid(chest):
		return
	var c := chest
	var i := _sel
	close()
	c.take(i, equip)


func _input(event: InputEvent) -> void:
	if not visible or not _root.visible:
		return
	if event is InputEventMouseButton:           # the wheel scrolls the text under the mouse
		for r: RichTextLabel in [_old_text, _new_text, _lines]:
			if r.is_visible_in_tree() and r.get_global_rect().has_point(r.get_global_mouse_position()) and ScrollText.wheel(r, event):
				get_viewport().set_input_as_handled()
				return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var n := k.keycode - KEY_1
	if n >= 0 and n < _rows.size():
		if not _rows[n].disabled:
			_select(n)
	elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
		_take_selected(true)
	else:
		return
	get_viewport().set_input_as_handled()


# ---------------- the options ----------------

func _fill() -> void:
	_title.text = chest.title()
	_title.add_theme_color_override("font_color", chest.color())
	_note.text = chest.note()
	_note.add_theme_color_override("font_color", chest.color())
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	_sel = -1
	var extras := HBoxContainer.new()
	extras.add_theme_constant_override("separation", 4)
	for i in chest.options.size():
		var o: Dictionary = chest.options[i]
		var row := _row(i, o)
		_rows.append(row)
		(_list if o.type == "item" else extras).add_child(row)
	_list.add_child(extras)
	_rows[0].set_meta("pad_next", {Vector2.UP: gear})      # (the buttons are too far aside to be "up" from it)


func _row(i: int, o: Dictionary) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(LIST_W, ROW_TIGHT if _tight() else ROW_H)
	_style_row(b, false)
	b.pressed.connect(_on_row.bind(i))
	b.mouse_entered.connect(func():
		if Game.pad.active:                      # a controller previews as it moves
			_select(i))
	b.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.double_click and e.button_index == MOUSE_BUTTON_LEFT:
			_select(i)
			_take_selected(true))
	if o.type == "item":
		_item_row(b, o.item)
	else:
		b.custom_minimum_size.x = (LIST_W - 4.0) / 2.0
		var xp: bool = o.type == "xp"
		var use: String = chest.draught_use()
		_extra_row(b, ICON_XP if xp else ICON_DRAUGHT, "Bonus XP" if xp else "Healing Draught",
				("+%d, %s" % [_with_gain(o.xp), _level_share(_with_gain(o.xp))]) if xp else {"dose": "+1 flask dose", "drink": "Drink it now", "": "Nothing to heal"}[use],
				C_XP if xp else C_DRAUGHT)
		if not xp and use == "":
			b.disabled = true
			b.modulate = Color(0.5, 0.5, 0.5)
	if _tight():
		for c: Control in b.get_children():
			c.position.y -= 2.0
	_ignore_mouse(b)
	return b


func _tight() -> bool:
	return chest.options.size() > 7                  # (bonus XP and the draught share the last row)


func _item_row(b: Button, item: Dictionary) -> void:
	var slot := InvSlot.new()
	b.add_child(slot)
	slot.position = Vector2(3, 3)
	slot.size = Vector2(28, 28)
	slot.set_item(item)
	var into := Game.slot_for(item)
	var after := Game.equipped.duplicate()
	after[into] = item
	# right: the statuses it brings or takes, over the first number it changes
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	chips.alignment = BoxContainer.ALIGNMENT_END
	b.add_child(chips)
	for d in _status_changes(Game.equipped, after):
		if d[1] != d[2] and chips.get_child_count() < 2:
			chips.add_child(_status_tag(ItemDB.THEMES[d[0]].name, ItemDB.theme_color(d[0]), d[2] - d[1]))
	chips.size = chips.get_combined_minimum_size()
	chips.position = Vector2(LIST_W - 4 - chips.size.x, 3)
	var nm := _line(b, ItemDB.item_name(item), 10, ItemDB.rarity_color(item), Vector2(36, 2), LIST_W - 44 - chips.size.x)
	nm.size.y = 14
	var head := _rich(8)
	head.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.scroll_active = false
	b.add_child(head)
	head.text = _headline(item, after)
	# (its sign is an icon: count its width apart)
	var plain := RegEx.create_from_string("\\[img.*?\\[/img\\]|\\[[^\\]]*\\]").sub(head.text, "", true)
	var room := ceilf(Game.ui_font.get_string_size(plain, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.font_px(8)).x) + (10.0 if head.text.contains("[img") else 2.0)
	head.position = Vector2(LIST_W - 4 - room, 18)
	head.size = Vector2(room, 13)
	_line(b, _summary(item, into), 8, C_DIM, Vector2(36, 18), LIST_W - 44 - room)


func _extra_row(b: Button, icon: Texture2D, title: String, sub: String, col: Color) -> void:
	var t := TextureRect.new()
	t.texture = icon
	t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.add_child(t)
	t.position = Vector2(3, 3)
	t.size = Vector2(20, 28)
	_line(b, title, 10, col, Vector2(27, 2), b.custom_minimum_size.x - 30)
	_line(b, sub, 8, C_DIM, Vector2(27, 18), b.custom_minimum_size.x - 30)


## What stands out about an item, in a few words: its legendary property, else the first thing it does.
func _summary(item: Dictionary, slot: String) -> String:
	var fx := ItemDB.item_status_lines(item, slot)
	for l in fx:
		if l[1] == "legend":
			return l[2]
	if item.has("curse"):
		return Curses.BOONS[item.curse.boon].name + ", " + Curses.PRICES[item.curse.price].name
	if not fx.is_empty():
		return fx[0][2]
	var worn := {slot: item}
	for m in ItemDB.kit_moves(worn):
		return m[0]
	for c in ItemDB.kit_combo(worn):
		return c[0]
	for a in item.get("affixes", []):
		return ItemDB.affix_text(a)
	return ItemDB.KIND_NAMES[item.kind]


## The first change equipping it makes: both statuses of one of this run's Fusions, else a number.
func _headline(item: Dictionary, after: Dictionary) -> String:
	var before := ItemDB.kit_fusions(ItemDB.kit_roles(Game.equipped))
	for r in ItemDB.kit_fusions(ItemDB.kit_roles(after)):
		if not r in before:
			return "[color=#7ee08a]feeds %s[/color]" % Game.tree.nodes[r].name
	var lines := ItemDB.compare_lines(Game.stats, ItemDB.compute_stats(after, Game.boons))
	return lines[0] if lines[0].contains(" > ") else ""


## [status, lines feeding it now, lines after] for each status either kit has.
func _status_changes(before: Dictionary, after: Dictionary) -> Array:
	var a := ItemDB.kit_status(before)
	var b := ItemDB.kit_status(after)
	var out: Array = []
	for th in ItemDB.THEME_ORDER:
		if a.has(th) or b.has(th):
			out.append([th, a.get(th, []).size(), b.get(th, []).size()])
	return out


## XP as it lands, with your gear's XP gain (Game.add_xp).
func _with_gain(xp: int) -> int:
	return int(xp * (1.0 + float(Game.stats.get("xp_gain", 0.0))))


func _level_share(xp: int) -> String:
	var k := float(xp) / Game.xp_need(Game.level + Game.pending_levels())
	return "a whole level" if k >= 0.97 else "%d%% of a level" % roundi(k * 100.0)


func _style_row(b: Button, on: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.15, 0.11, 0.2) if on else Color(0.085, 0.07, 0.12)
	sb.border_color = C_SELECT if on else Color(0.2, 0.18, 0.28)
	sb.set_border_width_all(1)
	var hi := sb.duplicate() as StyleBoxFlat
	if not on:
		hi.bg_color = Color(0.12, 0.1, 0.17)
		hi.border_color = Color(0.45, 0.4, 0.58)
	for st in ["normal", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	for st in ["hover", "pressed"]:
		b.add_theme_stylebox_override(st, hi)


func _on_row(i: int) -> void:
	_select(i)
	Game.pad.select_control(_take)               # (a controller goes on to the button)


# ---------------- the chosen option ----------------

func _select(i: int) -> void:
	if i == _sel:
		return
	_sel = i
	for r in _rows.size():
		_style_row(_rows[r], r == i)
	var o: Dictionary = chest.options[i]
	_cards.visible = o.type == "item"
	_build_row.visible = o.type == "item"
	_bag.visible = o.type == "item"
	_take.disabled = false
	match o.type:
		"item": _show_item(o.item)
		"xp": _show_xp(o.xp)
		"draught": _show_draught()
	_fit_lines()
	_fit_lines.call_deferred()                   # (again once the panel has its width)


## The "If equipped" box is as tall as its lines (up to LINES_MAX_H, then it scrolls); the two item cards
## above take the rest, so they don't scroll while there's room (Drayton, Dec 23 2026).
func _fit_lines() -> void:
	_cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for t: RichTextLabel in [_old_text, _new_text]:
		t.size_flags_vertical = Control.SIZE_EXPAND_FILL
		t.custom_minimum_size.y = CARD_MIN_H
	_lines.size_flags_vertical = Control.SIZE_FILL
	var h := float(_lines.get_content_height()) if _lines.size.x > 0.0 else LINES_MAX_H
	_lines.custom_minimum_size.y = clampf(ceilf(h) + 1.0, 12.0, LINES_MAX_H)


func _show_item(item: Dictionary) -> void:
	var into := Game.slot_for(item)
	var cur = Game.equipped.get(into)
	_old_cap.text = "Equipped: %s" % ItemDB.src_label(into)
	_old_slot.set_item(cur)
	_old_name.text = ItemDB.item_name(cur) if cur != null else "Nothing"
	_old_name.add_theme_color_override("font_color", ItemDB.rarity_color(cur) if cur != null else C_DIM)
	ScrollText.set_text(_old_text, _card_text(cur) if cur != null else "[color=%s]The %s slot is empty.[/color]" % [DIM_BB, ItemDB.src_label(into)])
	_new_slot.set_item(item)
	_new_name.text = ItemDB.item_name(item)
	_new_name.add_theme_color_override("font_color", ItemDB.rarity_color(item))
	ScrollText.set_text(_new_text, _card_text(item))
	_lines_head.text = "If equipped"
	ScrollText.set_text(_lines, "\n".join(ItemDB.compare_bb_lines(item, Game.equipped, Game.boons, into)))
	# how many effects feed each status, before and after
	for c in _build_row.get_children():
		_build_row.remove_child(c)
		c.queue_free()
	var after := Game.equipped.duplicate()
	after[into] = item
	for d in _status_changes(Game.equipped, after):
		var nm: String = ItemDB.THEMES[d[0]].name
		_build_row.add_child(_status_tag(nm + (" %d" % d[1] if d[1] == d[2] else " %d > %d" % [d[1], d[2]]),
				ItemDB.theme_color(d[0]), d[2] - d[1]))
	_build_row.visible = _build_row.get_child_count() > 0
	_take.text = "Take and equip"
	var no := Game.cant_equip(item, into)
	_take.disabled = no != ""
	if no != "":
		ScrollText.set_text(_lines, "[color=%s]%s[/color]\n%s" % [ItemDB.LOSS, no, _lines.text])
	_bag.text = "Take to bag" if Game.bag_count() < Game.BAG_SIZE else "Bag full: put it down"


## The inventory's tooltip without its first line (the name is beside the icon already), a legendary
## property first: it is the reason to take one, and the box is small.
func _card_text(item: Dictionary) -> String:
	var lines := ItemDB.tooltip_bb(item, {}, {}, false, false).split("\n").slice(1)
	var at := lines.find(ItemDB.cat_head_bb("curse" if item.has("curse") else "legend"))
	if at > 0:
		lines = lines.slice(at) + lines.slice(0, at)
	return "\n".join(lines)


func _show_xp(xp: int) -> void:
	_lines_head.text = "Bonus XP"
	var gain := _with_gain(xp)
	var t := "[color=#8cd9ff]+%d XP[/color], %s." % [gain, _level_share(gain)]
	var now := Game.pending_levels()
	var then := Game.pending_levels(gain)
	t += "\n\n[b]%d / %d[/b] toward level %d." % [Game.xp_toward(), Game.xp_need(Game.level + now), Game.level + now + 1]
	if then > now:
		t += "\nAt the mirror: [b]%d level%s[/b] instead of %d." % [then, "" if then == 1 else "s", now]
	elif now > 0:
		t += "\nAt the mirror: [b]%d level%s[/b] either way. The rest carries over." % [now, "" if now == 1 else "s"]
	else:
		t += "\nNot a level yet, but it carries over."
	ScrollText.set_text(_lines, t)
	_take.text = "Take the XP"


func _show_draught() -> void:
	_lines_head.text = "Healing Draught"
	var heal := roundi(float(Game.stats.flask_heal) * 100.0)
	var t := ""
	match chest.draught_use():
		"dose":
			t = "[color=#ff8080]+1 flask dose[/color], [b]%d / %d[/b] now.\n\nEach heals %d%% health." % [Game.potions, Game.max_potions(), heal]
			_take.text = "Take the draught"
		"drink":
			t = "Flask full, so you drink it here: [color=#ff8080]heals %d%%[/color] health." % heal
			_take.text = "Drink it"
		_:
			t = "Flask full, and you aren't hurt."
			_take.text = "Take the draught"
			_take.disabled = true
	ScrollText.set_text(_lines, t)


# ---------------- construction ----------------

func _build() -> void:
	_back = ColorRect.new()
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_back)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.add_child(center)
	_root = VBoxContainer.new()
	_root.custom_minimum_size = SIZE
	_root.add_theme_constant_override("separation", 5)
	center.add_child(_root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	_root.add_child(top)
	_title = _label("", 18, C_TEXT)
	top.add_child(_title)
	_note = _label("", 9, C_TEXT)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.clip_text = true                       # (a long one never widens the screen)
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_note.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_note.size_flags_vertical = Control.SIZE_FILL
	top.add_child(_note)
	gear = _button("", false, 9)
	tree = _button("", false, 9)
	for b: Button in [gear, tree]:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(b)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 6)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(cols)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 3)
	_list.custom_minimum_size.x = LIST_W
	cols.add_child(_list)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.09, 0.96)
	sb.border_color = Color(0.35, 0.3, 0.45)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	cols.add_child(panel)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 3)
	panel.add_child(side)

	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 8)
	_cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_cards)
	var a := _card("Equipped")
	_old_cap = a[0]; _old_slot = a[1]; _old_name = a[2]; _old_text = a[3]
	var b := _card("This item")
	_new_slot = b[1]; _new_name = b[2]; _new_text = b[3]

	_lines_head = _label("", 10, C_HEAD)
	side.add_child(_lines_head)
	_lines = _rich(8)
	side.add_child(_lines)                       # (sized to its lines by _fit_lines)
	_build_row = HFlowContainer.new()
	_build_row.add_theme_constant_override("h_separation", 6)
	_build_row.add_theme_constant_override("v_separation", 2)
	side.add_child(_build_row)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 6)
	side.add_child(btns)
	_take = _button("Take and equip", true)
	_take.pressed.connect(_take_selected.bind(true))
	btns.add_child(_take)
	_bag = _button("Take to bag", false)
	_bag.pressed.connect(_take_selected.bind(false))
	btns.add_child(_bag)
	_one = _label("Choose one", 10, C_DIM)
	_one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_one.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_one.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btns.add_child(_one)


## Icon, name and effects of one item: [caption, slot, name, text].
func _card(cap: String) -> Array:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.custom_minimum_size.x = 108
	_cards.add_child(v)
	var c := _label(cap, 8, C_DIM)
	v.add_child(c)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	v.add_child(h)
	var slot := InvSlot.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(slot)
	var n := _label("", 10, C_TEXT)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.max_lines_visible = 2
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	n.add_theme_constant_override("line_spacing", -2)
	h.add_child(n)
	var t := _rich(8)
	t.custom_minimum_size = Vector2(108, CARD_MIN_H)
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(t)
	return [c, slot, n, t]


func _label(text: String, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", Game.font_px(px))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


## A one-line label placed inside a row, cut with dots if it's too long.
func _line(parent: Control, text: String, px: int, color: Color, at: Vector2, width: float) -> Label:
	var l := _label(text, px, color)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(l)
	l.position = at
	l.size = Vector2(width, 13)
	return l


func _rich(px: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ScrollText.setup(r)
	r.add_theme_font_size_override("normal_font_size", Game.font_px(px))
	r.add_theme_font_size_override("bold_font_size", Game.font_px(px))
	r.add_theme_color_override("default_color", C_TEXT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A status in its own colour, behind a bold green + or red - when the choice adds to it or takes from it
## (`change` above or below 0). No frame: framed in its own colour, a gained red Siphon looked like a loss and
## a lost green Poison like a gain (Drayton, Dec 21 2026).
func _status_tag(text: String, color: Color, change: int) -> HBoxContainer:
	var tag := HBoxContainer.new()
	tag.add_theme_constant_override("separation", 2)
	if change != 0:
		var t := TextureRect.new()
		t.texture = load(ItemDB.sign_icon(change > 0))
		t.modulate = Color(ItemDB.GAIN if change > 0 else ItemDB.LOSS)
		t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tag.add_child(t)
	tag.add_child(_label(text, 8, color if change != 0 else color.darkened(0.35)))
	_ignore_mouse(tag)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tag


func _button(text: String, main: bool, px: int = 10) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", Game.font_px(px))
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.89, 0.85, 0.76) if main else Color(0.12, 0.1, 0.17)
	n.border_color = Color(1.0, 0.97, 0.88) if main else Color(0.35, 0.3, 0.45)
	n.set_border_width_all(1)
	n.set_content_margin_all(3)
	n.content_margin_left = 7
	n.content_margin_right = 7
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(1.0, 0.96, 0.86) if main else Color(0.2, 0.17, 0.28)
	h.border_color = C_SELECT
	var off := n.duplicate() as StyleBoxFlat
	off.bg_color = Color(0.2, 0.19, 0.22)
	off.border_color = Color(0.28, 0.26, 0.3)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_stylebox_override("disabled", off)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color(0.1, 0.07, 0.12) if main else C_TEXT)
	b.add_theme_color_override("font_disabled_color", C_DIM)
	return b


func _ignore_mouse(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_mouse(c)
