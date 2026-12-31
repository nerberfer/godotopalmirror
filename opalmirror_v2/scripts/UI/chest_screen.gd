extends CanvasLayer
class_name ChestScreen
## A chest's choice (Drayton, Dec 21 2026: a choice at every chest, on a screen that lets you make it against
## what you're wearing; from his pick of the mockups). The items stand in a row as cards: 2 on the floor, 2 to 5 at the end of it;
## bonus XP and a healing draught are under them (Drayton, Dec 30 2026, "torchlit gold"). The one you point out is set beside
## what you wear below the cards, with what your build gains and loses. The game is paused, and the screen stays until one is taken
## (Drayton, Dec 22 2026); the inventory and the skill tree open from it, by key or button, and close back to it.
##   Mouse: click an option, then a button (double-click takes and equips). Keys: 1-7 and Enter.
##   Controller: the stick previews options, A goes to the option's button, A again takes it.

signal closed

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const C_TEXT := MenuArt.C_TEXT
const C_DIM := MenuArt.C_DIM
const C_HEAD := MenuArt.C_GOLD
const C_XP := Color(0.55, 0.85, 1.0)
const C_DRAUGHT := Color(1.0, 0.5, 0.5)
const C_SELECT := Color(1.0, 0.85, 0.4)
const DIM_BB := "#a8a2b4"

const SIZE := Vector2(464, 258)
const GAP := 5.0
const CARD := Vector2(112, 94)    # an item's card, narrower when there are many
const EXTRA := Vector2(112, 28)   # bonus XP, the draught
const NARROW := 84.0              # a card thinner than this has no room for the number it changes
const REVEAL := 0.38            # s the lid takes to open before the screen comes up

const ICON_XP := preload("res://assets/ui/symbols/xp.tres")

var gear: Button                  # opens the inventory (HUD)
var tree: Button                  # opens the skill tree (HUD)
var aside := false                # put away while the inventory or the skill tree is up
var chest: Area3D                 # the chest being opened (chest.gd; untyped on purpose, see CLAUDE.md "Engine")
var _sel := -1
var _rows: Array[Button] = []

var _back: ColorRect
var _dark := 0.0: set = _set_dark      # 0 the plain game .. 1 the menu's backdrop
var _root: Control               # everything but the backdrop: hidden until the lid is open
var _title: Label
var _note: Label
var _one: Label                  # "Choose one"
var _list: HBoxContainer         # the items
var _extras: HBoxContainer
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
	tree.visible = Game.tree_rules
	tree.text = "Skill tree" if Game.pad.active else "Skill tree  (%s)" % Game.key_name("skills")
	_fill()
	_root.visible = false
	_root.modulate.a = 0.0
	_dark = 0.0                                  # (watch the lid go up first)
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_interval(REVEAL)
	_tw.tween_callback(_reveal)
	_tw.tween_property(_root, "modulate:a", 1.0, 0.12)
	_tw.parallel().tween_property(self, "_dark", 1.0, 0.12)


func _set_dark(k: float) -> void:
	_dark = k
	MenuArt.set_look(_back, {"amount": k})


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
	for box: Control in [_list, _extras]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	_rows.clear()
	_sel = -1
	for i in chest.options.size():
		var o: Dictionary = chest.options[i]
		var row := _row(i, o)
		_rows.append(row)
		(_list if o.type == "item" else _extras).add_child(row)
	_rows[0].set_meta("pad_next", {Vector2.UP: gear})      # (the buttons are too far aside to be "up" from it)


func _row(i: int, o: Dictionary) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = EXTRA
	b.pressed.connect(_on_row.bind(i))
	b.mouse_entered.connect(func():
		if Game.pad.active:                      # a controller previews as it moves
			_select(i))
	b.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.double_click and e.button_index == MOUSE_BUTTON_LEFT:
			_select(i)
			_take_selected(true))
	if o.type == "item":
		var many: int = chest.options.filter(func(p): return p.type == "item").size()
		b.custom_minimum_size = Vector2(minf(CARD.x, floorf((SIZE.x - (many - 1) * GAP) / many)), CARD.y)
		_item_card(b, o.item)
	else:
		var xp: bool = o.type == "xp"
		var use: String = chest.draught_use()
		_extra_row(b, ICON_XP if xp else ItemDB.picture(ItemDB.PICTURE % "potion"), "Bonus XP" if xp else "Healing Draught",
				("+%d, %s" % [_with_gain(o.xp), _level_share(_with_gain(o.xp))]) if xp else {"dose": "+1 flask dose", "drink": "Drink it now", "": "Nothing to heal"}[use],
				C_XP if xp else C_DRAUGHT)
		if not xp and use == "":
			b.disabled = true
			b.modulate = Color(0.5, 0.5, 0.5)
	_style_row(b, false)
	_ignore_mouse(b)
	return b


## An item's card: its picture in its rarity's light, its name, what stands out about it, and the first thing it changes.
func _item_card(b: Button, item: Dictionary) -> void:
	var wide := b.custom_minimum_size.x
	var col := ItemDB.rarity_color(item)
	b.set_meta("rarity", col)
	var glow := TextureRect.new()
	glow.texture = InvSlot._make_glow()
	glow.flip_v = true
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.modulate = Color(col, 0.34)
	glow.position = Vector2.ONE
	glow.size = Vector2(wide - 2.0, 62)
	b.add_child(glow)
	_picture(b, ItemDB.icon(item), Rect2((wide - 44.0) * 0.5, 4, 44, 44), ItemDB.RUST_TINT if item.get("rusted", false) else Color.WHITE)
	var into := Game.slot_for(item)
	var after := Game.equipped.duplicate()
	after[into] = item
	# the statuses it brings or takes, in the corner
	var y := 3.0
	for d in _status_changes(Game.equipped, after):
		if d[1] != d[2] and y < 26.0:
			var tag := _status_tag(ItemDB.THEMES[d[0]].name if wide >= NARROW + 20.0 else "", ItemDB.theme_color(d[0]), d[2] - d[1], d[0])
			b.add_child(tag)
			tag.size = tag.get_combined_minimum_size()
			tag.position = Vector2(3, y)
			y += 11.0
	var name_ := ItemDB.item_name(item)
	var two: bool = Game.ui_font.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.font_px(10)).x > wide - 6.0
	var nm := _line(b, name_, 8 if two else 10, col, Vector2(3, 47 if two else 49), wide - 6.0)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if two:
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.max_lines_visible = 2
		nm.add_theme_constant_override("line_spacing", -2)
		nm.size.y = 22
	var head := _fit_headline(_headline(item, after), wide - 6.0) if wide >= NARROW else ""
	var sum := _line(b, _summary(item, into), 8, C_DIM, Vector2(3, 68), wide - 6.0)
	sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if (item.has("part") or not ItemDB.ability_line(item).is_empty()) and not two:                     # (what it does, whole: two lines)
		sum.position.y = 60
		sum.size.y = 21
		sum.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sum.max_lines_visible = 2
		sum.add_theme_constant_override("line_spacing", -2)
	var change := _rich(8)
	change.autowrap_mode = TextServer.AUTOWRAP_OFF
	change.scroll_active = false
	b.add_child(change)
	change.text = "[center]%s[/center]" % head
	change.position = Vector2(2, 80)
	change.size = Vector2(wide - 4.0, 13)


func _picture(b: Control, tex: Texture2D, at: Rect2, tint := Color.WHITE) -> void:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.modulate = tint
	b.add_child(t)
	t.position = at.position
	t.size = at.size


func _extra_row(b: Button, icon: Texture2D, title: String, sub: String, col: Color) -> void:
	_picture(b, icon, Rect2(3, 3, 22, 22))
	_line(b, title, 8, col, Vector2(29, 2), EXTRA.x - 31.0)
	_line(b, sub, 8, C_DIM, Vector2(29, 13), EXTRA.x - 31.0)


## What stands out about an item, in a few words: its legendary property, else the first thing it does.
func _summary(item: Dictionary, slot: String) -> String:
	if item.has("part"):
		return ItemDB.PartFX.row(item.part)[1]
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
	var does := ItemDB.ability_line(item)
	if not does.is_empty():
		return String(does[1]).trim_suffix(".")
	return ItemDB.KIND_NAMES[item.kind]


## The first change equipping it makes: both statuses of one of this run's Fusions, else a number.
func _headline(item: Dictionary, after: Dictionary) -> String:
	if not Game.tree_rules:
		var had := ItemDB.PartFX.fusions(Game.equipped).map(func(f): return f[0])
		for f: Array in ItemDB.PartFX.fusions(after):
			if not f[0] in had:
				return "[color=#7ee08a]Fusion: %s[/color]" % f[0]
	var before := ItemDB.kit_fusions(ItemDB.kit_roles(Game.equipped))
	for r in ItemDB.kit_fusions(ItemDB.kit_roles(after)):
		if not r in before:
			return "[color=#7ee08a]feeds %s[/color]" % Game.tree.nodes[r].name
	var lines := ItemDB.compare_lines(Game.stats, ItemDB.compute_stats(after, Game.boons))
	return lines[0] if lines[0].contains(" > ") else ""


## That line on a card `wide` across: without the old number when both won't fit, else nothing (the panel below has it all).
func _fit_headline(line: String, wide: float) -> String:
	var tags := RegEx.create_from_string("\\[img.*?\\[/img\\]|\\[[^\\]]*\\]")
	var room := func(t: String) -> bool:
		return Game.ui_font.get_string_size(tags.sub(t, "", true), HORIZONTAL_ALIGNMENT_LEFT, -1, Game.font_px(8)).x + (11.0 if t.contains("[img") else 0.0) <= wide
	if room.call(line):
		return line
	var short := RegEx.create_from_string("  \\S+ > ").sub(line, "  ")
	return short if room.call(short) else ""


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
	sb.bg_color = Color(0.13, 0.088, 0.055, 0.95) if on else Color(0.06, 0.043, 0.037, 0.88)
	sb.border_color = C_SELECT if on else Color(MenuArt.C_BRONZE, 0.55)
	sb.set_border_width_all(1)
	if on:                                       # torchlight round the one you're looking at
		sb.shadow_color = Color(1.0, 0.62, 0.2, 0.16)
		sb.shadow_size = 7
	var hi := sb.duplicate() as StyleBoxFlat
	if not on:
		hi.bg_color = Color(0.1, 0.07, 0.05, 0.92)
		hi.border_color = MenuArt.C_BAR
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
	var lines := ItemDB.tooltip_bb(item, Game.equipped, {}, false, false).split("\n").slice(1)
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
	_back = MenuArt.backdrop(MenuArt.SOFT)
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

	_list = HBoxContainer.new()
	_list.alignment = BoxContainer.ALIGNMENT_CENTER
	_list.add_theme_constant_override("separation", int(GAP))
	_list.custom_minimum_size.y = CARD.y
	_root.add_child(_list)

	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = MenuArt.C_PANEL
	sb.border_color = Color(MenuArt.C_BRONZE, 0.55)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(5)
	panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(panel)
	var across := HBoxContainer.new()
	across.add_theme_constant_override("separation", 8)
	panel.add_child(across)

	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 8)
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.size_flags_stretch_ratio = 2.0
	across.add_child(_cards)
	var a := _card("Equipped")
	_old_cap = a[0]; _old_slot = a[1]; _old_name = a[2]; _old_text = a[3]
	var b := _card("This item")
	_new_slot = b[1]; _new_name = b[2]; _new_text = b[3]

	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 2)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	across.add_child(side)
	_lines_head = _label("", 10, C_HEAD)
	side.add_child(_lines_head)
	_lines = _rich(8)
	_lines.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_lines)
	_build_row = HFlowContainer.new()
	_build_row.add_theme_constant_override("h_separation", 6)
	_build_row.add_theme_constant_override("v_separation", 0)
	side.add_child(_build_row)

	var last := HBoxContainer.new()
	last.add_theme_constant_override("separation", 6)
	_root.add_child(last)
	_extras = HBoxContainer.new()
	_extras.add_theme_constant_override("separation", int(GAP))
	last.add_child(_extras)
	_one = _label("Choose one", 10, C_DIM)
	_one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_one.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_one.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	last.add_child(_one)
	_bag = _button("Take to bag", false)
	_bag.pressed.connect(_take_selected.bind(false))
	_take = _button("Take and equip", true)
	_take.pressed.connect(_take_selected.bind(true))
	for go: Button in [_bag, _take]:
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		last.add_child(go)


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
	t.custom_minimum_size.x = 108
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
func _status_tag(text: String, color: Color, change: int, theme := "") -> HBoxContainer:
	var tag := HBoxContainer.new()
	tag.add_theme_constant_override("separation", 1)
	for p: Array in [[ItemDB.sign_icon(change > 0), Color(ItemDB.GAIN if change > 0 else ItemDB.LOSS), change != 0], [ItemDB.status_icon(theme), color, theme != ""]]:
		if not p[2]:
			continue
		var t := TextureRect.new()
		t.texture = load(p[0])
		t.modulate = p[1]
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.custom_minimum_size = Vector2.ONE * 8.0
		tag.add_child(t)
	if text != "":
		tag.add_child(_label(text, 8, color if change != 0 else color.darkened(0.35)))
	_ignore_mouse(tag)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tag


func _button(text: String, main: bool, px: int = 10) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", Game.font_px(px))
	MenuArt.dress(b, main, 4 if main else 3)
	return b


func _ignore_mouse(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_mouse(c)
