extends CanvasLayer
class_name InventoryUI
## Tab: equipped gear (weapon parts, armour, boots), a 15-slot bag and a salvage bin.
##   Drag items anywhere: between bag slots, onto the matching gear slot, or into
##   the salvage bin. Left-click drags; right-click = quick-equip / take off; X = salvage.
##   The Character column shows your build in tabs (Stats, Skills, Effects, Moves, Combo; Drayton, Dec 23 2026);
##   under the bag a Build summary, which turns into "If equipped" while you hover a bag item.

signal closed

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const ItemView := preload("res://scripts/UI/item_view.gd")
const C_TEXT := MenuArt.C_TEXT
const C_DIM := MenuArt.C_DIM
const C_HEAD := MenuArt.C_GOLD
const SIZE := Vector2(480, 270)

var _equip := {}                  # slot name (ItemDB.SLOT_DEFS) -> InvSlot
var _bag: Array[InvSlot] = []
var _salvage: InvSlot
var _weapon: ItemView            # your weapon and what your other hand holds, whole
var _offhand: ItemView
var _popup: HoverTip
var _tip: RichTextLabel        # the Character tab's text
var _hint: Label
var _bag_title: Label            # "5 / 15"
var _hover: InvSlot = null
var _over := false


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


func _process(_d: float) -> void:
	if visible and _hover != null and _hover.area == "bag" and _cmp != null and _cmp.visible \
			and not _hover.get_global_rect().has_point(_hover.get_global_mouse_position()):
		_show_build()


## `over`: on top of another menu (the skill tree), which is still there and still paused when this closes.
func open(over: bool = false) -> void:
	_over = over
	Sfx.play("inventory_open")
	visible = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_hover = null
	refresh()
	_hint.text = _rest_hint()


## What the hint line says until you point at something (the keys are read each time, so it follows rebinding).
func _rest_hint() -> String:
	if Game.player_class == "arcanist":
		return "%s: Arcane Bolt. Dash, jump or slide first: its scroll." % Game.key_name("block")
	return "Drag to move, right-click to equip."


func close() -> void:
	visible = false
	if not _over:
		get_tree().paused = false
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# wheel scrolls the stats box when over it, otherwise the details box (even while hovering a slot)
	if event is InputEventMouseButton:
		if _cmp.visible and _cmp.get_global_rect().has_point(_cmp.get_global_mouse_position()) and ScrollText.wheel(_cmp, event):
			get_viewport().set_input_as_handled()
			return
		if ScrollText.wheel(_tip, event):
			get_viewport().set_input_as_handled()
			return
	# controller: LB / RB step through the character sheet tabs
	if event is InputEventJoypadButton and event.pressed \
			and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		var ids: Array = TABS.map(func(t): return t[0])
		var step := 1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1
		_set_tab(ids[posmod(ids.find(_tab) + step, ids.size())])
		get_viewport().set_input_as_handled()
		return
	# Shift unfolds the item details (descriptions, how-tos) while held
	if event is InputEventKey and event.keycode == KEY_SHIFT and not event.is_echo():
		if _hover and _hover.item != null:
			_show_popup(_hover)
	# typing in a text field (the Claude console) must not salvage
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if event.is_action_pressed("salvage") and not event.is_echo():
		if _hover and _hover.area == "bag":
			_salvage_bag(_hover.index)
		get_viewport().set_input_as_handled()


# ---------------- refresh ----------------

func refresh() -> void:
	if not visible:
		return
	_weapon.show_weapon(Game.equipped)
	_offhand.show_offhand(Game.equipped)
	for slot in ItemDB.SLOT_DEFS:
		if _equip.has(slot):          # only the current class's off-hand slots exist
			_equip[slot].set_item(Game.equipped.get(slot))
	for i in _bag.size():
		_bag[i].set_item(Game.bag[i])
	_salvage.set_item(null)
	if _hover and _popup.visible_for(_hover):
		_show_popup(_hover)    # the part under the cursor changed (equip / swap)
	_bag_title.text = "%d / %d" % [Game.bag_count(), Game.BAG_SIZE]
	_show_sheet()
	if _hover != null and _hover.area == "bag" and _hover.item != null:
		_show_compare(_hover.item)
	else:
		_show_build()


# ---------------- Character tabs (right column) ----------------
## Drayton, Dec 17 2026 (from the inventory categories mockups): the character sheet is split into
## tabs by category, the same categories item tooltips use, and it stays on your own build while
## you hover items (the hover popup has the item, the compare shows under the bag).
const TABS := [["stats", "Stats"], ["skill", "Parts"], ["status", "Effects"], ["move", "Moves"], ["combo", "Combo"]]
const C_SRC := "#6f6a7a"          # the source item, right-aligned on a line
var _tab := "stats"
var _tab_btns := {}               # tab id -> [panel, icon, label]
var _sheet_tips := {}             # meta id -> [bbcode, accent colour]


func _set_tab(id: String) -> void:
	_tab = id
	for t in _tab_btns:
		var on: bool = t == id
		var b: Array = _tab_btns[t]
		var col: Color = ItemDB.CATEGORIES[t].color
		b[1].modulate = col if on else Color(0.55, 0.51, 0.48)
		b[2].add_theme_color_override("font_color", C_TEXT if on else C_DIM)
		b[3].color = col if on else Color(MenuArt.C_BRONZE, 0.5)
		b[3].custom_minimum_size.y = 1.0 if on else 0.4
	_show_sheet()


## Drayton, Dec 17 2026 (tab mockup D): an outlined icon over a small label, the tabs spread across
## the column, the active one underlined in its category colour. Icons: rising bars, boot, hourglass, star.
func _tab_button(id: String, title: String) -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	var ic := TextureRect.new()
	ic.texture = load(ItemDB.cat_icon(id))
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size.y = 12
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(ic)
	var l := _label(title, Game.FONT_SMALL, C_DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(l)
	var line := ColorRect.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.size_flags_vertical = Control.SIZE_SHRINK_END
	box.add_child(line)
	box.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_set_tab(id))
	_tab_btns[id] = [box, ic, l, line]
	return box


## A line with its source item after it, dimmed.
func _row(text: String, src: String) -> String:
	return "%s  [color=%s]%s[/color]" % [text, C_SRC, src]

func _rows(cells: Array[String]) -> String:
	return "\n".join(cells)

## A hoverable bit of text: the popup shows `tip` (accent `col`).
func _tip_link(text: String, tip: String, col: Color) -> String:
	var id := "t%d" % _sheet_tips.size()
	# (its shown text and the width of its icons, for the controller's targets below)
	var imgs := 0.0
	var plain := text
	var rx := RegEx.create_from_string("\\[img=(\\d+)x\\d+[^\\]]*\\].*?\\[/img\\]")
	for m in rx.search_all(text):
		imgs += float(m.get_string(1))
	plain = rx.sub(plain, "", true)
	plain = RegEx.create_from_string("\\[[^\\]]*\\]").sub(plain, "", true)
	_sheet_tips[id] = [tip, col, plain, imgs]
	return "[url=%s]%s[/url]" % [id, text]


## Controller selection on the character sheet: one target per hoverable line or chip in
## view (Gamepad puts the cursor on it, which shows its popup). RichTextLabel has no way to
## ask where a link is, so it is measured from the parsed text and the links' icon widths.
func _sheet_pad_targets() -> Array:
	var out: Array = []
	var txt := _tip.get_parsed_text()
	var font := _tip.get_theme_font("normal_font")
	var fs := _tip.get_theme_font_size("normal_font_size")
	var top := _tip.get_v_scroll_bar().value
	var from := 0
	var line_imgs := {}               # line -> icon width of the links already on it
	for id in _sheet_tips:            # (made in text order)
		var t: Array = _sheet_tips[id]
		var plain: String = t[2]
		var i := txt.find(plain, from) if plain != "" else -1
		if i < 0:
			continue
		from = i + plain.length()
		var line := _tip.get_character_line(i)
		var start := _tip.get_line_range(line).x
		var x := font.get_string_size(txt.substr(start, i - start), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		x += float(line_imgs.get(line, 0.0))
		var w := float(t[3]) + font.get_string_size(plain, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		line_imgs[line] = float(line_imgs.get(line, 0.0)) + float(t[3])
		var y := _tip.get_line_offset(line) - top
		var h := float(_tip.get_line_height(line))
		if y < 0.0 or y + h > _tip.size.y + 0.5:
			continue
		out.append(Rect2(x, y, w, h))
	return out


func _show_sheet() -> void:
	if _tip == null:
		return
	_sheet_tips.clear()
	var bb := ""
	match _tab:
		"stats": bb = _stats_bb()
		"move": bb = _moves_bb()
		"status": bb = _effects_bb()
		"combo": bb = _combo_bb()
		"skill": bb = _skills_bb()
	ScrollText.set_text(_tip, bb)


## Tree bonuses already in a number on the Stats or Moves tab.
const SHOWN_STATS := ["damage", "speed", "reach", "crit", "crit_mult", "max_health", "move", "heal_on_kill", "stam_max", "stam_regen"]

## Tree bonuses to a status, on the Effects tab: the stat -> its status.
const STATUS_STATS := {"burn_pct": "burn", "burn_time": "burn", "poison_pct": "poison", "poison_cap": "poison", "poison_time": "poison",
	"chill_pct": "chill", "chill_time": "chill", "shock_pct": "charge", "shock_time": "charge", "arc_range": "charge",
	"expose_time": "crit", "siphon_pct": "blood", "siphon_time": "blood", "blood_cap": "blood"}
## Tree bonuses to strikes and milestones, on the Combo tab.
const COMBO_STATS := ["c_dash", "c_jump", "c_slide", "c_line", "c_shield", "c_encore", "c_link", "c_prime", "dash_surge", "slide_surge"]
## Skills that put their status on an enemy that didn't have it; a status's other skills boost it.
const APPLYING := ["kindling", "ash_walker", "searing_crescendo", "venom_edge", "live_wire", "live_current", "seam_finder", "red_tide", "sanguine_crescendo"]

## Plain numbers, grouped.
func _stats_bb() -> String:
	var st: Dictionary = Game.stats
	var groups := [
		["Offense", [["Damage", "%d" % st.damage], ["Swing speed", "x%.2f" % st.attack_speed],
			["Reach", "%.1f m" % st.reach], ["Arc", "%d°" % (st.arc * 2.0)],
			["Crit chance", "%d%%" % (st.crit * 100.0)], ["Crit damage", "x%.2f" % st.crit_mult]]],
		["Defense", [["Max health", "%d" % st.max_health], ["Armor", "%d  (-%d%% dmg)" % [st.armor, st.damage_reduction * 100.0]]]],
		["Other", [["Move speed", "%+d%%" % roundi((float(st.move_speed) - 1.0) * 100.0)]]],
	]
	if float(st.get("heal_pct", 0.0)) > 0.0: groups[1][1].append(["Healing", "+%d%%" % (st.heal_pct * 100.0)])
	if float(st.heal_on_kill) > 0.0: groups[1][1].append(["Heal on kill", "%d" % st.heal_on_kill])
	if float(st.coin_find) > 0.0: groups[2][1].append(["Coin find", "+%d%%" % (st.coin_find * 100.0)])
	if float(st.xp_gain) > 0.0: groups[2][1].append(["XP gain", "+%d%%" % (st.xp_gain * 100.0)])
	var out: Array[String] = []
	for g in groups:
		out.append("[color=%s]%s[/color]" % [ItemDB._hex(C_HEAD), g[0]])
		var t := "[table=3]"
		var named := 0.0
		var widest := 0.0
		for r in g[1]:
			named = maxf(named, Game.ui_font.get_string_size(r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, Game.FONT_SMALL).x)
			widest = maxf(widest, Game.ui_font.get_string_size(r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, Game.FONT_SMALL).x)
		for r in g[1]:
			# (an expanding column stops short of the sheet's edge, so the gap is measured)
			var gap: float = RIGHT_W - 12.0 - named - widest
			t += "[cell]%s[/cell][cell][img width=%d height=1 color=#00000000]%s[/img][/cell][cell][right][color=#fff3d2]%s[/color][/right][/cell]" % [r[0], maxi(int(gap), 4), ItemDB.cat_icon("pip"), r[1]]
		out.append(t + "[/table]")
	# what the tree's nodes give that has no number above (Drayton, Dec 23 2026: plain node bonuses belong here)
	var rest: Array[String] = []
	var sums: Dictionary = Game.tree.stat_sums(Game.skills.keys(), Game.road_mult()) if Game.tree else {}
	for k: String in sums:
		if not (k in SHOWN_STATS or k in COMBO_STATS or STATUS_STATS.has(k)):
			rest.append(Game.tree.stat_text(k, sums[k]))
	if not rest.is_empty():
		out.append(ItemDB.cat_head_bb("skill", "Skill tree"))
		out.append(_rows(rest))
	return "\n".join(out)


## Learned skills that do something of their own (Drayton, Dec 23 2026: "only the major effects"), Fusions first, then
## keystones and Wildcards, then notables. Nodes that only add to a number are on the Stats tab.
func _skills_bb() -> String:
	if not Game.tree_rules:
		return _parts_bb()
	var t := Game.tree
	var rows := _skill_rows()
	var out: Array[String] = [ItemDB.cat_head_bb("skill", "", str(rows.size()) if not rows.is_empty() else "")]
	if rows.is_empty():
		out.append("[color=#a8a2b4]None yet. Learned notables, keystones, Wildcards and Fusions show here.[/color]")
	for r: Array in rows:
		var note: String = t.REGION_NAMES[r[3]] + (" · " + r[4] if r[4] != "" else "")
		out.append(_row("[color=%s]%s[/color]" % [ItemDB._hex(t.COLORS[r[3]]), r[1]], note))
		out.append("[color=#a8a2b4]%s[/color]" % r[2])
	return "\n".join(out)


## What your parts do, Fusions first (PartFX).
func _parts_bb() -> String:
	var rows: Array = ItemDB.PartFX.rows(Game.equipped)
	var out: Array[String] = [ItemDB.cat_head_bb("skill", "Parts", str(rows.size()) if not rows.is_empty() else "")]
	if rows.is_empty():
		out.append("[color=#a8a2b4]None yet. Parts from Uncommon up each do something of their own, and gems of 2 statuses make a Fusion.[/color]")
	for r: Array in rows:
		out.append(_row("[color=%s]%s[/color]" % [ItemDB._hex(r[2]), r[0]], r[3]))
		out.append("[color=#a8a2b4]%s[/color]" % r[1])
	return "\n".join(out)


## Those skills, in order: [order, name, text, region, note, perk].
func _skill_rows() -> Array:
	var rows: Array = []
	var t := Game.tree
	for id: String in Game.skills if t else {}:
		var n: Dictionary = t.nodes[id]
		if n.perk != "":
			rows.append([["fusion", "key", "wild", "notable"].find(n.kind), n.name, n.desc, n.region, t.needs_text(id), n.perk])
	if t and (Game.sandbox or Game.dev_run):
		for perk: String in Game.dev_perks:                        # F1 > Skills
			var s: Array = t.skill_of(perk)
			if not s.is_empty() and not Game.perks.has(perk):
				rows.append([4, s[0], s[1], s[2], "test", perk])
	var out: Array = []
	for order in 5:
		out += rows.filter(func(r): return r[0] == order)
	return out


## What the skill tree does with statuses (Drayton, Dec 23 2026), by status: its skills by name (hover: what one does),
## then its nodes' bonuses added up. Fusions last.
func _tree_status_rows() -> Array[String]:
	var out: Array[String] = []
	var t := Game.tree
	if t == null:
		return out
	var skills := _skill_rows()
	var sums: Dictionary = t.stat_sums(Game.skills.keys(), Game.road_mult())
	for th: String in ItemDB.THEME_ORDER + ["fusion"]:
		for r: Array in skills:
			if r[3] == th:
				var mark := "[img=9x9 color=%s]%s[/img] " % [ItemDB._hex(t.COLORS.fusion), ItemDB.cat_icon("role_off")] if th == "fusion" \
						else ItemDB.role_bb(th, "causes" if r[5] in APPLYING else "boosts")
				var link := _tip_link("[color=%s]%s[/color]" % [ItemDB._hex(t.COLORS[th]), r[1]], "[b]%s[/b]\n%s" % [r[1], r[2]], t.COLORS[th])
				out.append(_row(mark + link, t.REGION_NAMES[th] + (" · " + r[4] if r[4] != "" else "")))
		for k: String in sums:
			if STATUS_STATS.get(k, "") == th:
				out.append(ItemDB.role_bb(th, "boosts") + t.stat_text(k, sums[k]))
	return out


## The move set, its upgrades (and where they come from) and stamina.
func _moves_bb() -> String:
	var st: Dictionary = Game.stats
	var ups := ItemDB.kit_moves(_kit())
	var out: Array[String] = [ItemDB.cat_head_bb("move", "", "%d upgrade%s" % [ups.size(), "" if ups.size() == 1 else "s"] if not ups.is_empty() else "")]
	var up := "[color=#9ee6ff]%s[/color]"
	var moves: Array[String] = [
		"Dash" + ((" · " + up % "Quick") if st.get("quick_dash", false) else ""),
		"Air dash" + ((" · " + up % ("x%d" % int(st.air_dashes))) if int(st.air_dashes) > 1 else ""),
		("Jump" + (" · " + up % "High" if st.high_jump else "")) + (" · " + up % "Double" if st.double_jump else ""),
		"Wall jump" + ((" · " + up % ("x%d" % int(st.wall_jumps))) if int(st.wall_jumps) > ItemDB.BASE_WALL_JUMPS else " x%d" % int(st.wall_jumps)),
		"Slide" + (" · " + up % "Long" if st.long_slide else ""),
		"Mantle",
	]
	out.append("\n".join(moves))
	var smax: float = float(st.get("stamina_max", 3.0))
	out.append("Stamina  [color=#f4e6b8]%d bars[/color]  [color=#a8a2b4]%.2f / s in combat[/color]" % [roundi(smax), float(st.get("stamina_regen", 0.5))])
	if not ups.is_empty():
		var cells: Array[String] = []
		for u in ups:
			cells.append(_row(_tip_link(up % u[0], "[b]%s[/b]\n%s" % [u[0], u[1]], ItemDB.CATEGORIES.move.color), u[2]))
		out.append(_rows(cells))
	else:
		out.append("[color=#a8a2b4]Boots and rare armor upgrade moves.[/color]")
	return "\n".join(out)


## Status effects, one block per status: what causes it, what boosts it, its legendaries.
func _effects_bb() -> String:
	var ks := ItemDB.kit_status(_kit())
	# the key for the markers sits on the header line, so it doesn't read as one more effect (Drayton)
	var tree := _tree_status_rows()
	var key := "" if ks.is_empty() and tree.is_empty() else "    [font_size=%d][color=#6f6a7a]%sapplies  %sboosts[/color][/font_size]" % [
		Game.FONT_SMALL, ItemDB.role_bb("", "causes", true), ItemDB.role_bb("", "boosts", true)]
	var out: Array[String] = [ItemDB.cat_head_bb("status", "", str(ks.size()) if not ks.is_empty() else "") + key]
	if ks.is_empty():
		out.append("[color=#a8a2b4]%s Gems apply a status on hit; other parts apply or boost one.[/color]" % ("None yet." if tree.is_empty() else "None from your gear."))
	for th in ks:
		var col := ItemDB.theme_color(th)
		out.append("[color=%s]%s[/color]" % [ItemDB._hex(col), ItemDB.THEMES[th].name])
		var cells: Array[String] = []
		for l in ks[th]:
			if l[0] == "legend":
				var bb := "[b]%s[/b]  [color=#a8a2b4]legendary[/color]\n%s" % [l[1], l[3]]
				cells.append(_row(_tip_link("%s[color=#ffb347]%s[/color]" % [ItemDB.role_bb(th, "legend"), l[1]], bb, col), l[2]))
			else:
				cells.append(_row(ItemDB.role_bb(th, l[0]) + l[1], l[2]))
		out.append(_rows(cells))
	if not tree.is_empty():
		out.append(ItemDB.cat_head_bb("skill", "Skill tree"))
		out.append(_rows(tree))
	return "\n".join(out)


## Combo bonuses (rewards for how you strike), the special strikes and legendary properties.
func _combo_bb() -> String:
	var kit := _kit()
	var cbs := ItemDB.kit_combo(kit)
	var out: Array[String] = [ItemDB.cat_head_bb("combo", "", str(cbs.size()) if not cbs.is_empty() else "")]
	var tree: Array[String] = []
	var sums: Dictionary = Game.tree.stat_sums(Game.skills.keys(), Game.road_mult()) if Game.tree else {}
	for k: String in sums:
		if k in COMBO_STATS:
			tree.append(Game.tree.stat_text(k, sums[k]))
	if cbs.is_empty():
		out.append("[color=#a8a2b4]" + ("None yet" if tree.is_empty() else "None from your gear") + ": rewards for killing blows, timed hits, dash strikes...[/color]")
	else:
		var cells: Array[String] = []
		for c in cbs:
			var txt: String = c[0]
			if c[2] != "":
				txt = _tip_link(txt, "[b]%s[/b]\n%s" % [Game.move_title(c[2]), Game.move_howto(c[2])], C_OPAL)
			cells.append(_row(txt, c[1]))
		out.append(_rows(cells))
	if not tree.is_empty():
		out.append(ItemDB.cat_head_bb("skill", "Skill tree"))
		out.append(_rows(tree))
	# the special strikes (each run has them all): hover for how to use one and what your gear adds
	out.append(ItemDB.cat_head_bb("combo", "Special strikes"))
	var mt := ItemDB.move_themes(kit)
	var chips: Array[String] = []
	for u in Game.STYLE_MOVES:
		var name: String = "Milestones" if u == "milestone" else "%s strike" % String(u).capitalize()
		var t := "[color=%s]%s[/color]" % [ItemDB._hex(_chip_color(u)), name]
		for th in mt.get(u, []):
			t += " [img=5x5 color=%s]%s[/img]" % [ItemDB._hex(ItemDB.theme_color(th)), ItemDB.cat_icon("pip")]
		chips.append(_tip_link(t, _chip_bb(u), _chip_accent(u)))
	out.append("%s    %s\n%s    %s" % chips)          # two to a line
	var props: Array[String] = []
	for slot in kit:
		var it = kit[slot]
		if it is Dictionary and ItemDB.LEGENDARY_PROPS.has(it.get("prop", "")):
			var pr: Dictionary = ItemDB.LEGENDARY_PROPS[it.prop]
			props.append(_row(_tip_link("[color=#ffb347]%s[/color]" % pr.name, "[b]%s[/b]  [color=#a8a2b4]legendary[/color]\n%s" % [pr.name, pr.text], ItemDB.theme_color(pr.theme)), ItemDB.src_label(slot)))
	if not props.is_empty():
		out.append(ItemDB.cat_head_bb("legend", "", str(props.size())))
		out.append(_rows(props))
	var cursed: Array[String] = []
	for slot in kit:
		if not Curses.of(kit[slot]).is_empty():
			var both := ItemDB.curse_lines(kit[slot])
			cursed.append(_row(both[0], ItemDB.src_label(slot)))
			cursed.append(_row(both[1], ItemDB.src_label(slot)))
	if not cursed.is_empty():
		out.append(ItemDB.cat_head_bb("curse"))
		out.append(_rows(cursed))
	return "\n".join(out)


func _full() -> bool:
	return Input.is_key_pressed(KEY_SHIFT)


# ---------------- interactions ----------------

## Floating popup next to the cursor with the hovered part's full details.
func _show_popup(s: InvSlot) -> void:
	if s.area == "salvage":
		_popup.show_for(s, "[b]Salvage bin[/b]\nDrop a part here for coins.")
	elif s.item == null:
		_popup.hide_tip()
	else:
		var bag := s.area == "bag"     # (over the character sheet, clear of what it would change)
		_popup.show_for(s, ItemDB.tooltip_bb(s.item, Game.equipped, Game.boons, false, _full(), true), ItemDB.rarity_color(s.item),
				null if bag else ItemDB.icon(s.item), _root.global_position.x + MID + MID_W + 2.0 if bag else -1.0)

func _on_hover(s: InvSlot) -> void:
	_hover = s
	_show_popup(s)
	if s.area == "bag" and s.item != null:
		_show_compare(s.item)
	else:
		_show_build()
	if s.area == "salvage":
		return
	if s.area == "bag" and s.item != null:
		_hint.text = Game.input_word("Right-click", Gamepad.XBOX_NAMES[JOY_BUTTON_X] if not Gamepad.playstation else "Square") + ": equip   %s: salvage (+%d coins)" % [Game.key_name("salvage"), ItemDB.salvage_value(s.item)]
	elif s.area == "equip":
		var label: String = ItemDB.SLOT_DEFS[s.slot_name].label
		if s.item == null:
			if s.slot_name in ItemDB.MOVEMENT_SCROLL_SLOTS.values():
				_hint.text = "Empty %s slot: casts Arcane Bolt." % label
			else:
				_hint.text = "Empty %s slot. Drag one here." % label
		elif Game.bound(s.item):
			_hint.text = Game.cant_equip(s.item, s.slot_name)
		elif ItemDB.SLOT_DEFS[s.slot_name].required:
			_hint.text = "Equipped %s. Drag another here to swap." % label
		else:
			_hint.text = "Equipped %s. Right-click to remove." % label


func _on_click(s: InvSlot) -> void:
	if s.area == "bag" and s.item != null:
		var slot := Game.slot_for(s.item)
		if slot.is_empty():
			return
		var had = Game.equipped.get(slot)
		var no := Game.cant_equip(s.item, slot)
		if not Game.equip_from_bag(s.index):
			_hint.text = no
			return
		_hint.text = ("Equipped. The old %s took its bag slot." % ItemDB.SLOT_LABELS[slot]) if had != null else "Equipped."
	elif s.area == "equip" and Game.bound(s.item):
		_hint.text = Game.cant_equip(s.item, s.slot_name)
	elif s.area == "equip" and Game.is_rusted(s.item):
		_hint.text = "Rusted parts can't be stored. Replace it (it crumbles) or salvage it."
	elif s.area == "equip" and s.item != null and not ItemDB.SLOT_DEFS[s.slot_name].required:
		_hint.text = "Returned to your bag." if Game.unequip(s.slot_name) else "Bag is full."


func _salvage_bag(i: int) -> void:
	if Game.bag[i] == null:
		return
	_hint.text = "Salvaged for %d coins." % Game.salvage(i)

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
			var no := Game.cant_equip(it, to.slot_name)
			_hint.text = "Equipped %s." % ItemDB.item_name(it) if Game.equip_from_bag(from.index, to.slot_name) else no
		["equip", "bag"]:
			if Game.unequip_to(from.slot_name, to.index):
				_hint.text = "Swapped." if Game.equipped.get(from.slot_name) != null else "Taken off."
			elif Game.bound(it):
				_hint.text = Game.cant_equip(it, from.slot_name)
			elif to.item != null and ItemDB.slot_accepts(from.slot_name, to.item):
				_hint.text = Game.cant_equip(to.item, from.slot_name)
			elif Game.is_rusted(it):
				_hint.text = "Rusted parts can't be stored. Replace it (it crumbles) or salvage it."
			elif ItemDB.SLOT_DEFS[from.slot_name].required:
				_hint.text = "Your weapon needs a %s. Swap in another." % ItemDB.SLOT_LABELS[from.slot_name]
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
			elif Game.bound(it):
				_hint.text = Game.cant_equip(it, from.slot_name)
			else:
				_hint.text = "Salvaged for %d coins." % Game.salvage_equipped(from.slot_name)


# ---------------- construction ----------------

# ---------------- Build block (under the bag) ----------------
## Drayton, Dec 17 2026: under the bag, a Build summary when nothing is hovered (a chip per status
## with how many effects feed it, this run's three Fusions, the opal chest line); hovering a
## bag item turns it into "If equipped", what you'd gain and lose (the popup no longer repeats it).
const C_GOLD := Color(1.0, 0.9, 0.62)
const C_OPAL := Color(0.62, 0.9, 1.0)
const C_MILE := Color(1.0, 0.7, 0.86)
var _kit_title: Label
var _kit_box: VBoxContainer       # the summary: status chips, Fusions, opal chest
var _kit_th: HFlowContainer
var _kit_rx: HFlowContainer
var _rx_label: Label
var _opal_label: Label
var _cmp: RichTextLabel           # "If equipped" lines while a bag item is hovered


func _build_kit(parent: Control) -> void:
	var head := MenuArt.heading("Build", Game.FONT_HEAD)
	_kit_title = head[1]
	parent.add_child(head[0])
	_kit_box = VBoxContainer.new()
	_kit_box.add_theme_constant_override("separation", 2)
	parent.add_child(_kit_box)
	_kit_th = _flow()
	_kit_box.add_child(_kit_th)
	_rx_label = _label("Fusions this run" if Game.tree_rules else "What your parts do", Game.FONT_SMALL, C_DIM)
	_kit_box.add_child(_rx_label)
	_kit_rx = _flow()
	_kit_box.add_child(_kit_rx)
	_opal_label = _label("", Game.FONT_SMALL, C_OPAL)
	_opal_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_opal_label.mouse_entered.connect(func(): _popup.show_for(_opal_label, _opal_bb(), C_OPAL))
	_kit_box.add_child(_opal_label)
	_cmp = _rich(Vector2(MID_W, 72))
	_cmp.add_theme_font_size_override("normal_font_size", Game.FONT_SMALL)
	_cmp.add_theme_font_size_override("bold_font_size", Game.FONT_SMALL)
	_cmp.visible = false
	parent.add_child(_cmp)


func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 2)
	f.add_theme_constant_override("v_separation", 2)
	f.custom_minimum_size = Vector2(MID_W, 0)
	return f


## The summary (nothing hovered).
func _show_build() -> void:
	if _kit_box == null:
		return
	_kit_title.text = "Build"
	_cmp.visible = false
	_kit_box.visible = true
	var kit := _kit()
	for c in _kit_th.get_children():
		c.queue_free()
	var ks := ItemDB.kit_status(kit)
	for th in ks:
		var col := ItemDB.theme_color(th)
		var chip := _chip("%s %d" % [ItemDB.THEMES[th].name, ks[th].size()], col)
		var bb := "[b]%s[/b]" % ItemDB.THEMES[th].name
		for l in ks[th]:
			bb += "\n%s%s  [color=%s]%s[/color]" % [ItemDB.role_bb(th, l[0]), l[1], C_SRC, l[2]]
		chip.mouse_entered.connect(func(): _popup.show_for(chip, bb, col))
		chip.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				_set_tab("status"))
		_kit_th.add_child(chip)
	if ks.is_empty():
		var none := _label("No status effects yet", Game.FONT_SMALL, C_DIM)
		_kit_th.add_child(none)
	for c in _kit_rx.get_children():
		c.queue_free()
	for r: Array in ItemDB.PartFX.rows(Game.equipped) if not Game.tree_rules else []:
		var part := _chip(r[0], r[2])
		part.mouse_entered.connect(func(): _popup.show_for(part, "[b]%s[/b]  [color=#a8a2b4]%s[/color]\n%s" % [r[0], r[3], r[1]], r[2]))
		_kit_rx.add_child(part)
	# this run's Fusions (skill tree): bright once learned, and whether your gear applies both statuses
	var fed := ItemDB.kit_fusions(ItemDB.kit_roles(kit))
	for id: String in Game.tree.fusions if Game.tree and Game.tree_open() else []:
		var n: Dictionary = Game.tree.nodes[id]
		var names: Array = n.pair.map(func(th): return "[color=#%s]%s[/color]" % [Color(Game.tree.COLORS[th]).to_html(false), Game.tree.REGION_NAMES[th]])
		var on := Game.has_skill(id)
		var col: Color = (Game.tree.COLORS[n.pair[0]] as Color).lerp(Game.tree.COLORS[n.pair[1]], 0.5)
		if not on:
			col = col.lerp(C_DIM, 0.65)
		var chip := _chip(n.name, col)
		var bb := "[b]%s[/b]  %s + %s\n%s\n[color=#a8a2b4]%s%s[/color]" % [n.name, names[0], names[1], n.desc,
				"Learned." if on else "Not learned.", " Your gear applies both." if id in fed else ""]
		chip.mouse_entered.connect(func(): _popup.show_for(chip, bb, col))
		_kit_rx.add_child(chip)
	_opal_label.visible = not Game.sandbox
	_opal_label.text = "Opal chest: no damage taken" if Game.opal_on() else "Opal chest: lost to a hit"
	_opal_label.add_theme_color_override("font_color", C_OPAL if Game.opal_on() else C_DIM)


## What equipping a bag item would change.
func _show_compare(item: Dictionary) -> void:
	if _cmp == null:
		return
	var slot := Game.slot_for(item)
	var lines := ItemDB.compare_bb_lines(item, Game.equipped, Game.boons, slot)
	var cur = Game.equipped.get(slot) if slot != "" else null
	_kit_title.text = "If equipped"
	_kit_box.visible = false
	_cmp.visible = true
	var head := "[color=#a8a2b4]replaces %s[/color]" % ItemDB.item_name(cur) if cur != null else "[color=#a8a2b4]into the empty %s slot[/color]" % ItemDB.src_label(slot)
	if slot == "":
		head = "[color=#a8a2b4]Can't be equipped by this class.[/color]"
	ScrollText.set_text(_cmp, head + "\n" + "\n".join(lines))


func _chip_color(u: String) -> Color:
	return C_MILE if u == "milestone" else C_OPAL


## The hover tip's accent: the move's first theme, if any.
func _chip_accent(u: String) -> Color:
	var th: Array = ItemDB.move_themes(_kit()).get(u, [])
	return _chip_color(u) if th.is_empty() else ItemDB.theme_color(th[0])


## The equipped kit, plus the F1 Effects tab's switches as stand-in items (sandbox and dev runs).
func _kit() -> Dictionary:
	return Game.kit()


## A small framed word.
func _chip(text: String, color: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.07, 0.05, 0.042, 0.85)
	st.set_border_width_all(1)
	st.set_content_margin_all(1)
	st.content_margin_left = 3
	st.content_margin_right = 3
	st.border_color = color.darkened(0.3)
	chip.add_theme_stylebox_override("panel", st)
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.add_child(_label(text, Game.FONT_SMALL, color))
	return chip


func _chip_bb(u: String) -> String:
	var bb := "[b]%s[/b]\n%s" % [Game.move_title(u), Game.move_howto(u)]
	var fx: Array = ItemDB.move_effects(_kit()).get(u, [])
	if not fx.is_empty():
		bb += "\n[color=#a8a2b4]Your gear adds:[/color]"
		for e in fx:
			bb += "\n[color=#%s]%s[/color]" % [ItemDB.theme_color(e[0]).to_html(false), e[1]]
	return bb


func _opal_bb() -> String:
	return "[b]Opal chest[/b]\nClear a floor without taking a hit and its clear chest offers 1 more item:\nOpal gold: a legendary\nOpal silver: epic or better\nOpal bronze: uncommon or better\nPerfect blocks, falls, and hits soaked by Ward or a blood shield don't count."


func _label(text: String, size: int, color: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)          # Game.FONT_* pixels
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
	r.add_theme_font_size_override("normal_font_size", Game.FONT_SMALL)
	r.add_theme_font_size_override("bold_font_size", Game.FONT_SMALL)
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

## A gear slot with its name under it.
func _gear_slot(slot_name: String, at: Vector2) -> void:
	var s := _slot("equip")
	s.slot_name = slot_name
	_equip[slot_name] = s
	s.position = at
	_root.add_child(s)
	var cap := _label(ItemDB.SLOT_DEFS[slot_name].label, Game.FONT_SMALL, C_DIM)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.position = at + Vector2(-6, 27.5)
	cap.size = Vector2(40, 12)
	_root.add_child(cap)


func _heading(text: String, note: String, at: Vector2, wide: float) -> Array:
	var h := MenuArt.heading(text, Game.FONT_HEAD, note)
	h[0].position = at
	h[0].size.x = wide
	_root.add_child(h[0])
	return h


func _view(at: Vector2, size_: Vector2) -> ItemView:
	var v := ItemView.new()
	v.position = at
	v.size = size_
	_root.add_child(v)
	return v


func _column(at: Vector2, wide: float, gap: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.position = at
	v.custom_minimum_size.x = wide
	v.add_theme_constant_override("separation", gap)
	_root.add_child(v)
	return v


const LEFT := 12.0                # the three columns: where each starts and how wide it is
const LEFT_W := 138.0
const MID := 165.0
const MID_W := 152.0
const RIGHT := 332.0
const RIGHT_W := 138.0
var _root: Control


## Drayton, Dec 30 2026: "torchlit gold", picked from three mockups (/mnt/project-files/menu-art-overhaul/): no panel, the game
## out of focus behind, gold headings with a fading rule, what you carry shown whole beside its parts.
func _build() -> void:
	var back := MenuArt.backdrop(MenuArt.SOFT)
	add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(center)
	_root = Control.new()
	_root.custom_minimum_size = SIZE
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_root)

	# ---- left: what you wear
	_heading("Weapon", "", Vector2(LEFT, 6), LEFT_W)
	_weapon = _view(Vector2(LEFT, 23), Vector2(LEFT_W, 42))
	var x := LEFT + 6.0
	for slot in ["head", "haft", "gem"] if Game.tree_rules else ["head", "haft", "pommel", "gem"]:
		_gear_slot(slot, Vector2(x, 67))
		x += 48.0 if Game.tree_rules else 37.0
	# (the off-hand's parts depend on the class)
	var off: Array = {"guardian": ["Shield", ["face", "rim", "emblem", "sgem"]], "grappler": ["Grapple", ["hook", "chain", "glove", "sgem"]],
		# Drayton, Dec 13 2026: the movement scroll sockets sit in the staff row, staff > dash > jump > slide > gem
		"arcanist": ["Staff", ["staff", "scroll1", "scroll2", "scroll3", "sgem"]]}.get(Game.player_class, ["", []])
	if off[0] != "":
		_heading(off[0], "right mouse", Vector2(LEFT, 108), LEFT_W)
	var three: bool = off[1].size() > 4
	_offhand = _view(Vector2(LEFT, 126), Vector2(22 if three else 56, 76))
	for i in off[1].size():
		var across := 3 if three else 2
		_gear_slot(off[1][i], Vector2(LEFT + (28.0 + (i % across) * 40.0 if three else 66.0 + (i % across) * 42.0), 125.0 + (i / across) * 41.0))
	_heading("Gear", "", Vector2(LEFT, 209), LEFT_W)
	x = LEFT + 6.0
	for slot in ["armor", "boots", "flask"]:
		_gear_slot(slot, Vector2(x, 226))
		x += 48.0

	# ---- middle: the bag, what your build is (or what the hovered item would change), the salvage bin
	_bag_title = _heading("Bag", " ", Vector2(MID, 6), MID_W)[2]
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	grid.position = Vector2(MID, 24)
	_root.add_child(grid)
	for i in Game.BAG_SIZE:
		var s := _slot("bag")
		s.index = i
		_bag.append(s)
		grid.add_child(s)
	_build_kit(_column(Vector2(MID, 118), MID_W, 3))
	_salvage = _slot("salvage")
	_salvage.position = Vector2(MID, 214)
	_root.add_child(_salvage)
	var bin := _label("Drop here to salvage", Game.FONT_SMALL, C_DIM)
	bin.position = Vector2(MID + 34, 222)
	_root.add_child(bin)
	_hint = _label("", Game.FONT_SMALL, C_DIM)
	_hint.position = Vector2(MID, 243)
	_hint.size = Vector2(MID_W, 24)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.max_lines_visible = 2
	_hint.add_theme_constant_override("line_spacing", -1)
	_root.add_child(_hint)

	# ---- right: the character sheet, in category tabs
	_heading("Character", "", Vector2(RIGHT, 6), RIGHT_W)
	var right := _column(Vector2(RIGHT, 25), RIGHT_W, 4)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	tabs.custom_minimum_size = Vector2(RIGHT_W, 0)
	right.add_child(tabs)
	for t in TABS:
		tabs.add_child(_tab_button(t[0], t[1]))
	_tip = _rich(Vector2(RIGHT_W, 208))             # scrolls
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.mouse_filter = Control.MOUSE_FILTER_PASS    # hoverable lines
	_tip.meta_underlined = false
	_tip.meta_hover_started.connect(func(m):
		if _sheet_tips.has(str(m)):
			_popup.show_for(_tip, _sheet_tips[str(m)][0], _sheet_tips[str(m)][1]))
	_tip.meta_hover_ended.connect(func(_m): _popup.hide_tip())
	_tip.set_meta("pad_targets", _sheet_pad_targets)
	right.add_child(_tip)
	_set_tab(_tab)
