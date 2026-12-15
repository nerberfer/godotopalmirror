extends CanvasLayer
class_name InventoryUI
## Tab: equipped gear (weapon parts, armour, boots), a 15-slot bag and a salvage bin.
##   Drag items anywhere: between bag slots, onto the matching gear slot, or into
##   the salvage bin. Left-click drags; right-click = quick-equip / take off; X = salvage.
##   The details panel shows your character stats whenever you're not hovering an item.

signal closed

const C_TEXT := Color(0.93, 0.9, 0.84)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_HEAD := Color(0.55, 0.9, 0.95)

var _equip := {}                  # slot name (ItemDB.SLOT_DEFS) -> InvSlot
var _bag: Array[InvSlot] = []
var _salvage: InvSlot
var _abilities: Label
var _spell_keys: Label       # Arcanist: key reminder under the spell slots
var _popup: HoverTip
var _tip: RichTextLabel
var _hint: Label
var _bag_title: Label
var _hover: InvSlot = null


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()
	_popup = HoverTip.new()
	add_child(_popup)
	Game.inventory_changed.connect(refresh)
	Game.stats_changed.connect(refresh)
	Game.item_crumbled.connect(func(n: String): _set_hint.call_deferred("Your %s crumbled to rust." % n))


func open() -> void:
	Sfx.play("inventory_open")
	visible = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_hover = null
	refresh()
	_show_tip(null)
	_hint.text = "Drag items to move them. Right-click to equip."


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# wheel scrolls the stats box when over it, otherwise the details box (even while hovering a slot)
	if event is InputEventMouseButton:
		if _kit_fx and _kit_fx.get_global_rect().has_point(_kit_fx.get_global_mouse_position()) and ScrollText.wheel(_kit_fx, event):
			get_viewport().set_input_as_handled()
			return
		if ScrollText.wheel(_tip, event):
			get_viewport().set_input_as_handled()
			return
	# Shift unfolds the item details (descriptions, how-tos) while held
	if event is InputEventKey and event.keycode == KEY_SHIFT and not event.is_echo():
		if _hover and _hover.item != null:
			_show_popup(_hover)
			_show_tip(_hover.item)
	if event.is_action_pressed("reforge") and not event.is_echo():
		if _hover and _hover.area in ["bag", "equip"] and _hover.item != null:
			var why := Game.reforge_item(_hover.item)
			_hint.text = why if why != "" else "Reforged: new bonuses. %d charge%s left." % [Game.reforge_charges, "" if Game.reforge_charges == 1 else "s"]
			if why == "":
				refresh()
				_show_tip(_hover.item)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("salvage") and not event.is_echo():
		if _hover and _hover.area == "bag":
			_salvage_bag(_hover.index)
		get_viewport().set_input_as_handled()


# ---------------- refresh ----------------

func refresh() -> void:
	if not visible:
		return
	_refresh_style()
	if _spell_keys:     # read each time, so it follows rebinding
		_spell_keys.text = "Cast: %s     Switch spell: %s / %s" % [Game.key_name("block"), Game.key_name("spell_prev"), Game.key_name("spell_next")]
	for slot in ItemDB.SLOT_DEFS:
		if _equip.has(slot):          # only the current class's off-hand slots exist
			_equip[slot].set_item(Game.equipped.get(slot))
	for i in _bag.size():
		_bag[i].set_item(Game.bag[i])
	_salvage.set_item(null)
	if _hover and _popup.visible_for(_hover):
		_show_popup(_hover)    # the part under the cursor changed (equip / swap)
	_bag_title.text = "Bag  %d / %d" % [Game.bag_count(), Game.BAG_SIZE]
	var st: Dictionary = Game.stats
	var ab: Array[String] = [
		"Long slide" if st.long_slide else "Slide",
		("High jump" if st.high_jump else "Jump") + (" + double jump" if st.double_jump else ""),
		"Dash" + (" (quick)" if st.get("quick_dash", false) else ""),
		"Air dash x%d" % int(st.air_dashes),
		"Wall jump x%d" % int(st.wall_jumps),
		"Mantle",
	]
	_abilities.text = "Moves: " + ", ".join(ab)
	var smax: float = float(st.get("stamina_max", 3.0)) + (1.0 if Game.has_ability("double_dash") else 0.0)
	_abilities.text += "\nStamina %.1f bars, %.2f / s" % [smax, float(st.get("stamina_regen", 0.5))]
	if _hover == null or _hover.item == null:
		_show_tip(null)


## Character stats (what the details panel shows when nothing is hovered).
func _stats_bb() -> String:
	var st: Dictionary = Game.stats
	# a two-column table so the numbers line up (the pixel font isn't monospaced)
	var rows := [
		["Damage", "%d" % st.damage],
		["Swing speed", "x%.2f" % st.attack_speed],
		["Reach", "%.1fm" % st.reach],
		["Arc", "%d°" % (st.arc * 2.0)],
		["Crit", "%d%%  x%.2f" % [st.crit * 100.0, st.crit_mult]],
		["Max health", "%d" % st.max_health],
		["Armor", "%d  (-%d%% dmg)" % [st.armor, st.damage_reduction * 100.0]],
		["Move speed", "x%.2f" % st.move_speed],
	]
	var table := "[table=2]"
	for row in rows:
		table += "[cell]%s  [/cell][cell][color=#f4e6b8]%s[/color][/cell]" % row
	table += "[/table]"
	var lines: Array[String] = ["[color=#8ee6f2][b]Character[/b][/color]", table]
	if not st.quick_dash and not st.high_jump and int(st.air_dashes) < 2 and int(st.wall_jumps) <= ItemDB.BASE_WALL_JUMPS:
		lines.append("[color=#a8a2b4]Boots (and rare armour) enhance your dash, air dash, wall jumps and jump.[/color]")
	return "\n".join(lines)


func _full() -> bool:
	return Input.is_key_pressed(KEY_SHIFT)


func _show_tip(item) -> void:
	if item == null:
		ScrollText.set_text(_tip, _stats_bb())
		return
	ScrollText.set_text(_tip, ItemDB.tooltip_bb(item, Game.equipped, Game.boons, true, _full(), true))


# ---------------- interactions ----------------

## Floating popup next to the cursor with the hovered part's full details.
func _show_popup(s: InvSlot) -> void:
	if s.area == "salvage":
		_popup.show_for(s, "[b]Salvage bin[/b]\nDrop a part here to break it down into coins.")
	elif s.item == null:
		_popup.hide_tip()
	else:
		_popup.show_for(s, ItemDB.tooltip_bb(s.item, Game.equipped, Game.boons, s.area == "bag", _full(), true), ItemDB.rarity_color(s.item))

func _on_hover(s: InvSlot) -> void:
	_hover = s
	_show_popup(s)
	if s.area == "salvage":
		ScrollText.set_text(_tip, "[b]Salvage bin[/b]\nDrop a part here to break it\ndown into coins.")
		return
	_show_tip(s.item)
	if s.area == "bag" and s.item != null:
		_hint.text = "Right-click: equip   %s: salvage (+%d coins)" % [Game.key_name("salvage"), ItemDB.salvage_value(s.item)] + _reforge_hint()
	elif s.area == "equip":
		var label: String = ItemDB.SLOT_DEFS[s.slot_name].label
		if s.item == null:
			if s.slot_name in ItemDB.MOVEMENT_SCROLL_SLOTS.values():
				_hint.text = "%s casts Arcane Bolt until a scroll is equipped." % label
			else:
				_hint.text = "Empty %s slot. Drag a matching item here." % label
		elif ItemDB.SLOT_DEFS[s.slot_name].required:
			_hint.text = "Equipped %s. Drag a matching part here to swap." % label
		else:
			_hint.text = "Equipped %s. Right-click to take it off." % label
		if s.item != null:
			_hint.text += _reforge_hint()

func _reforge_hint() -> String:
	if Game.reforge_charges <= 0:
		return ""
	return "   %s: reforge (%d left)" % [Game.key_name("reforge"), Game.reforge_charges]


func _on_click(s: InvSlot) -> void:
	if s.area == "bag" and s.item != null:
		var slot := Game.slot_for(s.item)
		if slot.is_empty():
			return
		var had = Game.equipped.get(slot)
		Game.equip_from_bag(s.index)
		_hint.text = ("Equipped. The old %s went into that bag slot." % ItemDB.SLOT_LABELS[slot]) if had != null else "Equipped."
		_show_tip(Game.equipped[slot])
	elif s.area == "equip" and Game.is_rusted(s.item):
		_hint.text = "Rusted parts can't be stored. Equip something over it (it crumbles) or salvage it."
	elif s.area == "equip" and s.item != null and not ItemDB.SLOT_DEFS[s.slot_name].required:
		_hint.text = "Returned to your bag." if Game.unequip(s.slot_name) else "Bag is full."


func _salvage_bag(i: int) -> void:
	if Game.bag[i] == null:
		return
	_hint.text = "Salvaged for %d coins." % Game.salvage(i)
	_show_tip(null)

func _set_hint(t: String) -> void:
	_hint.text = t

## Drag-and-drop rules.
func _on_drop(from: InvSlot, to: InvSlot) -> void:
	var it = from.item
	if it == null:
		return
	match [from.area, to.area]:
		["bag", "bag"]:
			Game.swap_bag(from.index, to.index)
			_hint.text = "Moved."
		["bag", "equip"]:
			if not ItemDB.slot_accepts(to.slot_name, it):
				_hint.text = "That doesn't fit the %s slot." % ItemDB.SLOT_DEFS[to.slot_name].label
				return
			Game.equip_from_bag(from.index, to.slot_name)
			_hint.text = "Equipped %s." % ItemDB.item_name(it)
		["equip", "bag"]:
			if Game.unequip_to(from.slot_name, to.index):
				_hint.text = "Swapped." if Game.equipped.get(from.slot_name) != null else "Taken off."
			elif Game.is_rusted(it):
				_hint.text = "Rusted parts can't be stored. Equip something over it (it crumbles) or salvage it."
			elif ItemDB.SLOT_DEFS[from.slot_name].required:
				_hint.text = "Your weapon needs a %s. Swap it with another one." % ItemDB.SLOT_LABELS[from.slot_name]
			else:
				_hint.text = "Drop it on an empty slot or a matching item."
		["equip", "equip"]:
			if Game.swap_equipped(from.slot_name, to.slot_name):
				_hint.text = "Moved."
			else:
				_hint.text = "That doesn't go in the %s slot." % ItemDB.SLOT_LABELS[to.slot_name]
		["bag", "salvage"]:
			_salvage_bag(from.index)
		["equip", "salvage"]:
			if ItemDB.SLOT_DEFS[from.slot_name].required:
				_hint.text = "Can't salvage your only %s." % ItemDB.SLOT_LABELS[from.slot_name]
			else:
				_hint.text = "Salvaged for %d coins." % Game.salvage_equipped(from.slot_name)


# ---------------- construction ----------------

# ---------------- combo moves and opal chest (bottom of the details column) ----------------
## A chip per special move, Encore included (every run has them all), whose hover tip says how to
## use it, and one line for this floor's opal chest (no health lost yet?) with its rewards in a tip.
const C_GOLD := Color(1.0, 0.9, 0.62)
const C_OPAL := Color(0.62, 0.9, 1.0)
const C_ENCORE := Color(1.0, 0.7, 0.86)
var _chips: Array = []          # [chip, move id]
var _opal_label: Label


func _build_style(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)
	box.add_child(_label("Combo moves", 10, C_GOLD))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	box.add_child(row)
	for u in Game.STYLE_MOVES:
		var chip := _chip(Game.move_title(u).get_slice(" ", 0), _chip_color(u))
		row.add_child(chip)
		chip.mouse_entered.connect(func(): _popup.show_for(chip, _chip_bb(u), _chip_accent(u)))
		_chips.append([chip, u])
	_opal_label = _label("", 8, C_DIM)
	_opal_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_opal_label.mouse_entered.connect(func(): _popup.show_for(_opal_label, _opal_bb(), C_OPAL))
	box.add_child(_opal_label)


## A small framed word. Its background is split into equal vertical bands, one per colour in
## meta "bands" (Drayton, Dec 15 2026: a move with several themed effects shows each, half and half).
func _chip(text: String, color: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.1, 0.09, 0.14)
	st.set_border_width_all(1)
	st.set_content_margin_all(1)
	st.content_margin_left = 3
	st.content_margin_right = 3
	st.border_color = color.darkened(0.3)
	chip.add_theme_stylebox_override("panel", st)
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.set_meta("bands", [])
	chip.draw.connect(_draw_bands.bind(chip))
	var l := _label(text, 8, color)
	chip.add_child(l)
	return chip


func _draw_bands(chip: PanelContainer) -> void:
	var bands: Array = chip.get_meta("bands")
	if bands.is_empty():
		return
	# Drayton, Dec 15 2026: the outline follows the bands too, so each colour reads on its own
	var w := chip.size.x / bands.size()
	for i in bands.size():
		var x0 := roundf(w * i)
		var x1 := roundf(w * (i + 1))
		var c: Color = bands[i]
		chip.draw_rect(Rect2(x0, 0, x1 - x0, chip.size.y), c)
		var l := 1.0 if i == 0 else 0.0
		var r := 1.0 if i == bands.size() - 1 else 0.0
		chip.draw_rect(Rect2(x0 + l, 1, x1 - x0 - l - r, chip.size.y - 2), c.darkened(0.45))
		if i > 0:
			chip.draw_rect(Rect2(x0, 1, 1, chip.size.y - 2), Color(0.06, 0.05, 0.09))


## Colour a chip: plain (its own colour) with no themes, else theme bands with light text.
func _paint_chip(chip: PanelContainer, base: Color, themes: Array) -> void:
	var cols: Array = []
	for th in themes:
		cols.append(ItemDB.theme_color(th))
	chip.set_meta("bands", cols)
	var st: StyleBoxFlat = chip.get_theme_stylebox("panel")
	st.border_color = base.darkened(0.3) if cols.is_empty() else Color(0, 0, 0, 0)    # bands draw their own outline
	var l: Label = chip.get_child(0)
	l.add_theme_color_override("font_color", base if cols.is_empty() else C_TEXT)
	chip.queue_redraw()


func _refresh_style() -> void:
	if _opal_label == null:
		return
	_opal_label.visible = not Game.sandbox
	_opal_label.text = "Opal chest: no damage so far" if Game.opal_on() else "Opal chest: lost (hit taken)"
	_opal_label.add_theme_color_override("font_color", C_OPAL if Game.opal_on() else C_DIM)
	var kit := _kit()
	var mt := ItemDB.move_themes(kit)
	for c in _chips:
		_paint_chip(c[0], _chip_color(c[1]), mt.get(c[1], []))
	_refresh_kit(kit)


func _chip_color(u: String) -> Color:
	return C_ENCORE if u == "encore" else C_OPAL


## The hover tip's accent: the move's first theme, if any.
func _chip_accent(u: String) -> Color:
	var th: Array = ItemDB.move_themes(_kit()).get(u, [])
	return _chip_color(u) if th.is_empty() else ItemDB.theme_color(th[0])


## The equipped kit, plus the F1 Effects tab's switches as stand-in items (sandbox and dev runs).
func _kit() -> Dictionary:
	var kit: Dictionary = Game.equipped.duplicate()
	if Game.sandbox or Game.dev_run:
		for id in Game.dev_effects.props:
			kit["dev_prop_" + id] = {"kind": "dev", "prop": id}
		for id in Game.dev_effects.affix:
			kit["dev_affix_" + id] = {"kind": "dev", "affixes": [{"id": id}]}
	return kit


# ---------------- Build block (under the bag) ----------------
## Drayton, Dec 15 2026: the build's details sit under the bag, not at the bottom of the
## character panel; the theme/role list went (the item pips already show it); reactions stay,
## each hoverable for what it does.
var _kit_fx: RichTextLabel
var _kit_rx: HFlowContainer
var _kit_tips := {}           # meta id -> tooltip text (legendary properties)

func _build_kit(parent: Control) -> void:
	parent.add_child(_label("Build", 12, C_HEAD))
	_kit_fx = _rich(Vector2(150, 30))
	_kit_fx.add_theme_font_size_override("normal_font_size", Game.font_px(8))
	_kit_fx.add_theme_font_size_override("bold_font_size", Game.font_px(8))
	_kit_fx.mouse_filter = Control.MOUSE_FILTER_PASS     # legendary names are hoverable links
	_kit_fx.meta_underlined = false
	_kit_fx.meta_hover_started.connect(func(m):
		if _kit_tips.has(str(m)):
			_popup.show_for(_kit_fx, _kit_tips[str(m)][0], _kit_tips[str(m)][1]))
	_kit_fx.meta_hover_ended.connect(func(_m): _popup.hide_tip())
	parent.add_child(_kit_fx)
	_kit_rx = HFlowContainer.new()
	_kit_rx.add_theme_constant_override("h_separation", 2)
	_kit_rx.add_theme_constant_override("v_separation", 2)
	_kit_rx.custom_minimum_size = Vector2(150, 0)
	parent.add_child(_kit_rx)


## Drayton, Dec 15 2026: list every effect the build has (gem hits, infusions and triggers,
## amplifiers, legendaries by name with a hover), in theme colours, then the reaction chips.
func _refresh_kit(kit: Dictionary) -> void:
	if _kit_fx == null:
		return
	var lines: Array[String] = []
	_kit_tips.clear()
	for fx in ItemDB.kit_effects(Game.stats):
		var col: Color = ItemDB.theme_color(fx[0])
		if fx[2] != "":
			var id := "prop%d" % _kit_tips.size()
			_kit_tips[id] = ["[b]%s[/b]  [color=#a8a2b4]legendary[/color]\n%s" % [fx[1], fx[2]], col]
			lines.append("[url=%s][color=#ffb347]%s[/color] [color=#%s]%s[/color][/url]" % [id, fx[1], col.to_html(false), ItemDB.THEMES[fx[0]].name])
		else:
			lines.append("[color=#%s]%s[/color]" % [col.to_html(false), fx[1]])
	for c in _kit_rx.get_children():
		c.queue_free()
	var rx := ItemDB.kit_reactions(ItemDB.kit_roles(kit))
	var es: GDScript = load("res://scripts/Enemies/enemy_status.gd")
	for r in rx:
		var col: Color = es.REACTIONS[r].color
		var chip := _chip(es.REACTIONS[r].name, col)
		var bb := "[b]%s[/b]  [color=#a8a2b4]reaction[/color]\n%s" % [es.REACTIONS[r].name, ItemDB.REACTION_TEXT[r]]
		chip.mouse_entered.connect(func(): _popup.show_for(chip, bb, col))
		_kit_rx.add_child(chip)
	if lines.is_empty():
		lines.append("[color=#9e99a8]No status effects yet. Two different status sources set off a reaction.[/color]")
	ScrollText.set_text(_kit_fx, "\n".join(lines))


func _chip_bb(u: String) -> String:
	var bb := "[b]%s[/b]\n%s" % [Game.move_title(u), Game.move_howto(u)]
	var fx: Array = ItemDB.move_effects(_kit()).get(u, [])
	if not fx.is_empty():
		bb += "\n[color=#a8a2b4]Your gear adds:[/color]"
		for e in fx:
			bb += "\n[color=#%s]%s[/color]" % [ItemDB.theme_color(e[0]).to_html(false), e[1]]
	return bb


func _opal_bb() -> String:
	return "[b]Opal chest[/b]\nClear the floor without losing any health and its clear chest turns opal.\nOpal gold: a legendary part, 3 reforges\nOpal silver: an epic part, 2 reforges\nOpal bronze: a better part, 1 reforge\nA reforge rerolls an item's bonuses (and a legendary's property).\nPerfect blocks, Ward and a blood shield don't count as hits."


func _label(text: String, size: int, color: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", Game.font_px(size))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l

func _rich(min_size: Vector2) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false        # fixed height so hovering never resizes the panel
	ScrollText.setup(r)          # long text scrolls (mouse wheel) instead of overflowing
	r.custom_minimum_size = min_size
	r.add_theme_font_size_override("normal_font_size", Game.font_px(9))
	r.add_theme_font_size_override("bold_font_size", Game.font_px(9))
	r.add_theme_color_override("default_color", C_TEXT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _slot(area: String) -> InvSlot:
	var s := InvSlot.new()
	s.area = area
	s.hovered.connect(_on_hover)
	s.right_clicked.connect(_on_click)   # left-click only drags
	s.dropped.connect(_on_drop)
	return s

func _gear_row(parent: Control, title: String, slots: Array) -> void:
	parent.add_child(_label(title, 12, C_HEAD))
	var eq := HBoxContainer.new()
	eq.add_theme_constant_override("separation", 6)
	parent.add_child(eq)
	for slot_name in slots:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		var s := _slot("equip")
		s.slot_name = slot_name
		_equip[slot_name] = s
		v.add_child(s)
		var cap := _label(ItemDB.SLOT_DEFS[slot_name].label, 10, C_DIM)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(cap)
		eq.add_child(v)

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)

	var panel := PanelContainer.new()
	# fixed size: the panel must not resize (and re-centre) when tooltip text changes
	panel.custom_minimum_size = Vector2(470, 282)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.09, 0.96)
	sb.border_color = Color(0.35, 0.3, 0.45)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	panel.add_child(cols)

	# ---- column 1: weapon + stats
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	cols.add_child(left)
	_gear_row(left, "Weapon", ["head", "haft", "gem"])
	_gear_row(left, "Gear", ["armor", "boots", "flask"])
	# the off-hand row depends on the class
	match Game.player_class:
		"guardian": _gear_row(left, "Shield  (right mouse)", ["face", "rim", "emblem", "sgem"])
		"grappler": _gear_row(left, "Grapple  (right mouse)", ["hook", "chain", "glove", "sgem"])
		"arcanist":
			# Drayton, Dec 13 2026: the movement scroll sockets sit in the staff row, staff > dash > jump > slide > gem
			_gear_row(left, "Staff", ["staff", "scroll1", "scroll2", "scroll3", "sgem"])
			_spell_keys = _label("", 9, C_DIM)
			left.add_child(_spell_keys)
	_abilities = _label("", 9, C_DIM)
	_abilities.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_abilities.custom_minimum_size = Vector2(120, 0)
	left.add_child(_abilities)

	# ---- column 2: bag + salvage
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 4)
	cols.add_child(mid)
	_bag_title = _label("Bag", 12, C_HEAD)
	mid.add_child(_bag_title)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	mid.add_child(grid)
	for i in Game.BAG_SIZE:
		var s := _slot("bag")
		s.index = i
		_bag.append(s)
		grid.add_child(s)
	var bin_row := HBoxContainer.new()
	bin_row.add_theme_constant_override("separation", 6)
	mid.add_child(bin_row)
	_salvage = _slot("salvage")
	bin_row.add_child(_salvage)
	bin_row.add_child(_label("< drop here\n   to salvage", 10, C_DIM))
	_hint = _label("", 10, C_DIM)
	_hint.custom_minimum_size = Vector2(150, 28)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.max_lines_visible = 3      # never grow the panel
	mid.add_child(_hint)
	_build_kit(mid)

	# ---- column 3: details
	var right := VBoxContainer.new()
	cols.add_child(right)
	right.add_child(_label("Details", 12, C_HEAD))
	_tip = _rich(Vector2(140, 168))                 # (scrolls; leaves room for the style block)
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_tip)
	_build_style(right)
	_hint.text = "Tab / Esc to close"
