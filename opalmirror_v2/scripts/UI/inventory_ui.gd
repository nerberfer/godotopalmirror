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
var _movement_spells: Dictionary = {}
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
		if ScrollText.wheel(_tip, event):
			get_viewport().set_input_as_handled()
			return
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
		_refresh_movement_spells()
		_spell_keys.text = "Cast: %s     Switch spell: %s / %s" % [Game.key_name("block"), Game.key_name("spell_prev"), Game.key_name("spell_next")]
	for slot in ItemDB.SLOT_DEFS:
		if _equip.has(slot):          # only the current class's off-hand slots exist
			_equip[slot].set_item(Game.equipped.get(slot))
			_equip[slot].modulate = Color(1, 1, 1, 0.35) if _locked(slot) else Color.WHITE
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
	var fx: Array[String] = []
	if st.heal_on_kill > 0.0: fx.append("Heal %d on kill" % st.heal_on_kill)
	if st.lifesteal > 0.0: fx.append("Lifesteal %d%%" % (st.lifesteal * 100.0))
	if st.burn > 0.0: fx.append("Burn %d%% of hits" % (st.burn * 100.0))
	if st.slow > 0.0: fx.append("Slow foes %d%%" % (st.slow * 100.0))
	if st.stagger > 0.0: fx.append("Stagger %.1fs" % st.stagger)
	if st.coin_find > 0.0: fx.append("Coin find +%d%%" % (st.coin_find * 100.0))
	if st.xp_gain > 0.0: fx.append("XP gain +%d%%" % (st.xp_gain * 100.0))
	if not fx.is_empty():
		lines.append("[color=#7ee08a]" + "\n".join(fx) + "[/color]")
	if not st.quick_dash and not st.high_jump and int(st.air_dashes) < 2 and int(st.wall_jumps) <= ItemDB.BASE_WALL_JUMPS:
		lines.append("[color=#a8a2b4]Boots (and rare armour) enhance your dash, air dash, wall jumps and jump.[/color]")
	return "\n".join(lines)


func _show_tip(item) -> void:
	if item == null:
		ScrollText.set_text(_tip, _stats_bb())
		return
	ScrollText.set_text(_tip, ItemDB.tooltip_bb(item, Game.equipped, Game.boons, true))


# ---------------- interactions ----------------

## Floating popup next to the cursor with the hovered part's full details.
func _show_popup(s: InvSlot) -> void:
	if s.area == "salvage":
		_popup.show_for(s, "[b]Salvage bin[/b]\nDrop a part here to break it down into coins.")
	elif s.item == null:
		_popup.hide_tip()
	else:
		_popup.show_for(s, ItemDB.tooltip_bb(s.item, Game.equipped, Game.boons, s.area == "bag"), ItemDB.rarity_color(s.item))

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
		if _locked(s.slot_name):
			_hint.text = "Locked: your staff opens %d scroll slot%s. A scroll here won't cast." % [ItemDB.scroll_slots(Game.equipped.get("staff")), "" if ItemDB.scroll_slots(Game.equipped.get("staff")) == 1 else "s"]
		elif s.item == null:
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

## A scroll slot the equipped staff hasn't opened.
func _locked(slot: String) -> bool:
	return slot.begins_with("scroll") and int(slot.substr(6)) > ItemDB.scroll_slots(Game.equipped.get("staff"))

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
			var want: String = ItemDB.SLOT_DEFS[to.slot_name].kind
			if it.kind != want:
				_hint.text = "That's %s - it goes in the %s slot." % [ItemDB.KIND_NAMES[it.kind].to_lower(), ItemDB.SLOT_LABELS[Game.slot_for(it)]]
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
				_hint.text = "Moved." if not _locked(to.slot_name) else "Moved, but your staff hasn't opened that slot yet."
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

# ---------------- style rank (bottom of the details column) ----------------
## Your skill rank and its diamonds, a chip per strike Encore included (lit once learned), and
## one short line for what's next. The detail lives in hover tips: each chip says how to use
## that strike, the "next" line says how to earn it.
const C_GOLD := Color(1.0, 0.9, 0.62)
const C_OPAL := Color(0.62, 0.9, 1.0)
const C_ENCORE := Color(1.0, 0.7, 0.86)
const C_LOCKED := Color(0.4, 0.38, 0.44)
var _rank_label: Label
var _rank_pips: Control
var _chips: Array = []          # [chip, label, unlock id]
var _next_label: Label


func _build_style(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	box.add_child(top)
	_rank_label = _label("", 12, C_GOLD)
	top.add_child(_rank_label)
	_rank_pips = Control.new()
	_rank_pips.custom_minimum_size = Vector2(44, 12)
	_rank_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rank_pips.draw.connect(_draw_pips)
	top.add_child(_rank_pips)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	box.add_child(row)
	for u in Game.STYLE_UNLOCKS:
		var chip := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.1, 0.09, 0.14)
		st.set_border_width_all(1)
		st.set_content_margin_all(1)
		st.content_margin_left = 3
		st.content_margin_right = 3
		chip.add_theme_stylebox_override("panel", st)
		chip.mouse_filter = Control.MOUSE_FILTER_STOP
		var l := _label(Game.unlock_title(u).get_slice(" ", 0), 8)
		chip.add_child(l)
		row.add_child(chip)
		chip.mouse_entered.connect(func(): _popup.show_for(chip, _chip_bb(u), _chip_color(u)))
		_chips.append([chip, l, u])
	_next_label = _label("", 8, C_DIM)
	_next_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_next_label.mouse_entered.connect(func(): _popup.show_for(_next_label, _next_bb(), C_OPAL))
	box.add_child(_next_label)


func _refresh_style() -> void:
	if _rank_label == null:
		return
	_rank_label.text = Game.STYLE_RANKS[Game.style_rank()]
	_rank_pips.queue_redraw()
	for c in _chips:
		var learned := Game.STYLE_UNLOCKS.find(c[2]) < Game.style_unlocks
		var col := _chip_color(c[2]) if learned else C_LOCKED
		(c[1] as Label).add_theme_color_override("font_color", col)
		var st: StyleBoxFlat = (c[0] as PanelContainer).get_theme_stylebox("panel")
		st.border_color = col.darkened(0.3) if learned else Color(0.22, 0.2, 0.26)
	var nxt := _next_unlock()
	var need := Game.opal_strings()
	if Game.opal_full_circle():
		_next_label.text = "Next: reforge charges  (Full Circle %d/1)" % mini(Game.style_strings, 1)
	elif Game.opal_counts_encores():
		_next_label.text = "Next: reforge charges  (best Encore x%d / x%d)" % [mini(Game.style_strings, need), need]
	else:
		_next_label.text = "Next: %s  (%d/%d strings)" % [Game.unlock_title(nxt) if nxt != "" else "reforge charges",
			mini(Game.style_strings, need), need]


func _draw_pips() -> void:
	var n: int = Game.STYLE_RANKS.size()
	var rank := Game.style_rank()
	for i in n:
		var c := Vector2(4.0 + i * 8.0, 6.0)
		var pts := PackedVector2Array([c + Vector2(0, -3), c + Vector2(3, 0), c + Vector2(0, 3), c + Vector2(-3, 0)])
		if i <= rank:
			_rank_pips.draw_colored_polygon(pts, C_GOLD)
		var o := pts.duplicate()
		o.append(pts[0])
		_rank_pips.draw_polyline(o, Color.WHITE if i == rank else (C_GOLD if i <= rank else C_LOCKED), 1.0)


func _next_unlock() -> String:
	return "" if Game.style_unlocks >= Game.STYLE_UNLOCKS.size() else String(Game.STYLE_UNLOCKS[Game.style_unlocks])


func _chip_color(u: String) -> Color:
	return C_ENCORE if u == "encore" else C_OPAL


func _chip_bb(u: String) -> String:
	var learned := Game.STYLE_UNLOCKS.find(u) < Game.style_unlocks
	var title := Game.unlock_title(u)
	var head := "[b]%s[/b]  %s\n" % [title, "[color=#9be6ff]learned[/color]" if learned else "[color=#77737f]not learned yet[/color]"]
	return head + Game.unlock_howto(u)


## The "Next" tooltip: what the next opal chest gives and the two steps to earn it.
const GOAL_STEPS := ["", "a full string, every click on time", "a full string with a dash strike in it",
	"a string with two different special strikes", "a string with all three special strikes"]
func _next_bb() -> String:
	var need := Game.opal_strings()
	var have := mini(Game.style_strings, need)
	var nxt := _next_unlock()
	var title := ("Next: %s" % Game.unlock_title(nxt)) if nxt != "" else "Next: reforge charges"
	var gives := ("It teaches the %s." % Game.unlock_title(nxt)) if nxt != "" \
		else "It gives reforge charges: 3 for gold, 2 for silver, 1 for bronze."
	var step1: String
	if Game.opal_full_circle():                      # the first chest after Unbroken teaches the Full Circle
		step1 = "Land a Full Circle: in one loop of the chain use a dash, a jump and a slide strike, then Encore. It counts as two Encores (more damage, and faster to the next chests)"
	elif Game.opal_counts_encores():                 # then: one long Encore string
		step1 = "Reach Encore x%d in one string (each loop: a move on the beat after a timed finisher; a Full Circle counts two)" % need
	else:
		var many := "" if need == 1 else ("%d times: " % need)
		step1 = "Land %s%s, with every strike hitting" % [many, GOAL_STEPS[Game.style_cap()]]
	return "[b]%s[/b]\nEarn an opal chest:\n1. %s  [color=#9be6ff](%d/%d)[/color]\n2. Clear the floor\nThe floor's chest turns opal. %s" % [
		title, step1, have, need, gives]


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

func _build_movement_spells(parent: Control) -> void:
	for slot in Game.MOVEMENT_SPELL_SLOTS:
		var row := HBoxContainer.new()
		var caption := _label(String(slot).capitalize(), 9, C_DIM)
		caption.custom_minimum_size.x = 30
		row.add_child(caption)
		var picker := OptionButton.new()
		picker.add_theme_font_size_override("font_size", 9)
		picker.get_popup().add_theme_font_size_override("font_size", 9)
		picker.custom_minimum_size.x = 87
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picker.item_selected.connect(_assign_movement_spell.bind(slot, picker))
		row.add_child(picker)
		parent.add_child(row)
		_movement_spells[slot] = picker


func _refresh_movement_spells() -> void:
	var choices := Game.movement_spell_options()
	for slot in _movement_spells:
		var picker: OptionButton = _movement_spells[slot]
		picker.clear()
		for kind in choices:
			picker.add_item(ItemDB.spell_info(kind).spell)
			picker.set_item_metadata(picker.item_count - 1, kind)
		picker.select(maxi(0, choices.find(Game.movement_spells[slot])))


func _assign_movement_spell(index: int, slot: String, picker: OptionButton) -> void:
	Game.assign_movement_spell(slot, String(picker.get_item_metadata(index)))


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
			_gear_row(left, "Staff", ["staff", "scroll1", "scroll2", "scroll3", "sgem"])
			_spell_keys = _label("", 9, C_DIM)
			left.add_child(_spell_keys)
			_build_movement_spells(left)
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
	_hint.custom_minimum_size = Vector2(150, 60)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.max_lines_visible = 4      # never grow the panel
	mid.add_child(_hint)

	# ---- column 3: details
	var right := VBoxContainer.new()
	cols.add_child(right)
	right.add_child(_label("Details", 12, C_HEAD))
	_tip = _rich(Vector2(140, 168))                 # (scrolls; leaves room for the style block)
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_tip)
	_build_style(right)
	_hint.text = "Tab / Esc to close"
