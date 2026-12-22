extends CanvasLayer
class_name SandboxUI
## F1 test panel (sandbox mode only).
## Items: pick a slot, then a part and a rarity for just that slot.
## Enemies: pick a type, toggle up to two elite traits, then spawn.
## Everything fits a fixed 464x258 panel so nothing can run off screen.

signal closed

const C_TEXT := Color(0.93, 0.9, 0.84)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_HEAD := Color(0.55, 0.9, 0.95)
const C_GOLD := Color(1.0, 0.85, 0.4)
const C_CHIP := Color(0.12, 0.1, 0.18)
const C_CHIP_ON := Color(0.18, 0.32, 0.38)
const C_BORDER := Color(0.3, 0.28, 0.4)
const PANEL_SIZE := Vector2(464, 296)
const ENEMIES := [["opalbuster", "Opalbuster"], ["geodeback", "Geodeback"], ["wisp", "Crystal Wisp"],
		["scarab", "Scarab"], ["sentry", "Sand Sentry"], ["burrower", "Dune Burrower"],
		["puffer", "Spore Puffer"], ["lasher", "Vine Lasher"], ["toad", "Toad Leaper"],
		["geodeback_boss", "Elder Geodeback (boss)"], ["dummy", "Test Dummy"]]
const MAX_TRAITS := 2
const ENEMY_DESC := {
	"opalbuster": "Crystal brute. Slams the ground, charges at you and hurls crystal chunks.",
	"geodeback": "Armoured shell beast. Stomps out shockwaves, spins in its shell and raises crystal spikes.",
	"wisp": "Floating caster. Keeps its distance and fires crystal bolts.",
	"scarab": "Flying beetle, comes in packs of three. Circles overhead, rears back, then dives at you in a straight line.",
	"sentry": "Rooted stone eye. Never moves; fires bolts and wide fans. Close in or break line of sight.",
	"burrower": "Armoured sandworm. Bites up close, or tunnels under and erupts where the dust stops.",
	"puffer": "Floating fungus. Lobs spore pods that leave poison clouds, and bursts into one when it dies.",
	"lasher": "Rooted thorn hydra. Up close its two vines whip low (jump) and high (slide), either first, out to 7 m, then bite the floor and it is open. From range a vine head lunges at you: dash through it or get yanked in.",
	"geodeback_boss": "Floor 6 boss. Armoured: dodge its stomps, eruptions and shell roll. When it shuts in its shell, break all 4 plates (dodge the ring after each), then burst it while it lies on its back. Its shell roll takes back some of the stones you knocked off.",
	"dummy": "An Opalbuster that never attacks and can't die. It takes knockback and pulls, then walks back to its spot. For testing hits, combos and damage.",
	"toad": "Hulking toad. Pounces to where you're about to be. Change direction once it's airborne.",
}

var _rarity_btns: Array[Button] = []
var _enemy_btns: Array[Button] = []
var _trait_btns: Dictionary = {}    # trait id ("random" too) -> Button
var _summary: Label
var _god: Button
var _status: Label

var _enemy := 0
var _traits: Array[String] = []     # selected elite traits, in click order
var _trait_ids: Array = []
var _popup: HoverTip


func _ready() -> void:
	layer = 13
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()
	_popup = HoverTip.new()
	add_child(_popup)
	Game.inventory_changed.connect(_refresh_weapon)


func open() -> void:
	visible = true
	_refresh_style()
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_refresh_weapon()
	_god.set_pressed_no_signal(Game.god)
	_say("Click anything to apply it. F1 / Esc to close and test.")


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	closed.emit()


# ---------------- items: pick a slot, then a part and its rarity ----------------

var _sel_slot := "head"
var _sel_rarity := 1
var _slot_btns: Dictionary = {}
var _type_row: HFlowContainer
var _type_btns: Dictionary = {}
var _item_name: RichTextLabel

func _rarity() -> int:
	return _sel_rarity

## Slots this class can fill (its off-hand parts after the shared ones).
func _slot_list() -> Array:
	var out: Array = ["head", "haft", "gem", "armor", "boots", "flask"]
	match Game.player_class:
		"guardian": out += ["face", "rim", "emblem", "sgem"]
		"grappler": out += ["hook", "chain", "glove", "sgem"]
		"arcanist": out += ["staff", "scroll1", "scroll2", "scroll3", "sgem"]
	return out

func _slot_kind(slot: String) -> String:
	return String(ItemDB.SLOT_DEFS[slot].kind)

func _pick_slot(slot: String) -> void:
	_sel_slot = slot
	var cur = Game.equipped.get(slot)
	if cur != null and not cur.get("rusted", false):
		_sel_rarity = int(cur.rarity)
	_fill_types()
	_refresh_weapon()

## Equip `type` in the selected slot at the selected rarity ("" = take it off).
func _equip_type(type: String) -> void:
	var slot := _sel_slot
	if type == "":
		if ItemDB.SLOT_DEFS[slot].required:
			_say("Your weapon needs a %s." % ItemDB.SLOT_LABELS[slot])
			_refresh_weapon()
			return
		Game.equipped[slot] = null
		_say("Took off the %s." % ItemDB.SLOT_LABELS[slot])
	else:
		Game.equipped[slot] = ItemDB.make_item(_slot_kind(slot), type, _sel_rarity, Game.floor_num)
		_say("Equipped %s." % ItemDB.item_name(Game.equipped[slot]))
	Game.recalc()
	Game.inventory_changed.emit()

## Change just the selected slot's item to this rarity (bonuses re-rolled).
func _pick_rarity(r: int) -> void:
	_sel_rarity = r
	var cur = Game.equipped.get(_sel_slot)
	if cur != null:
		Game.equipped[_sel_slot] = ItemDB.make_item(_slot_kind(_sel_slot), cur.type, r, Game.floor_num)
		Game.recalc()
		Game.inventory_changed.emit()
		_say("%s is now %s." % [ItemDB.SLOT_LABELS[_sel_slot].capitalize(), ItemDB.item_name(Game.equipped[_sel_slot])])
	else:
		_refresh_weapon()

func _reroll() -> void:
	var cur = Game.equipped.get(_sel_slot)
	if cur == null:
		_say("Nothing in that slot.")
		return
	_pick_rarity(int(cur.rarity))
	_say("Random bonuses re-rolled.")

## Dev: make the selected slot's item legendary and step through its slot's legendary properties.
func _next_prop() -> void:
	var cur = Game.equipped.get(_sel_slot)
	if cur == null:
		_say("Nothing in that slot.")
		return
	if int(cur.rarity) < 4:
		cur = ItemDB.make_item(_slot_kind(_sel_slot), cur.type, 4, Game.floor_num)
		Game.equipped[_sel_slot] = cur
		_sel_rarity = 4
	var pool := ItemDB.props_for(cur)
	if pool.is_empty():
		_say("No legendary property for a %s." % ItemDB.SLOT_LABELS[_sel_slot])
		return
	var i := pool.find(cur.get("prop", ""))
	cur["prop"] = pool[(i + 1) % pool.size()]
	Game.recalc()
	Game.inventory_changed.emit()
	_say("%s: %s" % [ItemDB.LEGENDARY_PROPS[cur.prop].name, ItemDB.LEGENDARY_PROPS[cur.prop].text])
	_refresh_weapon()

func _offhand_gem_text(t: String) -> String:
	var it := {"kind": "gem", "type": t, "rarity": _rarity()}
	match Game.player_class:
		"grappler": return ItemDB.hook_gem_text(it)
		"arcanist": return ItemDB.staff_gem_text(it)
	return ItemDB.shield_gem_text(it)

func _pick_class(id: String) -> void:
	if id == Game.player_class:
		return
	Game.player_class = id
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	Game.start_sandbox.call_deferred()      # after this click finishes, not mid-signal

## The part icons for the selected slot (plus "none" where the slot can be empty).
func _fill_types() -> void:
	if _type_row == null:
		return
	for c in _type_row.get_children():
		_type_row.remove_child(c)
		c.queue_free()
	_type_btns.clear()
	var kind := _slot_kind(_sel_slot)
	var types: Array = ItemDB.table_for(kind).keys()
	if kind == "scroll":
		types = types.filter(func(t): return ItemDB.slot_accepts(_sel_slot, {"kind": kind, "type": t}))
	if not ItemDB.SLOT_DEFS[_sel_slot].required:
		types = [""] + types
	for t in types:
		var b: Button
		if t == "":
			b = _chip("none", C_DIM)
			b.mouse_entered.connect(func(): _popup.show_for(b, "[b]Empty[/b]\nTake the %s off." % ItemDB.SLOT_LABELS[_sel_slot]))
		else:
			b = _icon_chip(kind, t)
			if _sel_slot == "sgem":
				b.mouse_entered.connect(func(): _popup.show_for(b, "[b]%s in the off-hand[/b]\n%s" % [ItemDB.GEMS[t].name, _offhand_gem_text(t)]))
			else:
				b.mouse_entered.connect(func(): _tip_part(b, kind, t))
		b.toggled.connect(func(_on: bool): _equip_type(t))
		_type_row.add_child(b)
		_type_btns[t] = b
	_refresh_weapon()

func _refresh_weapon() -> void:
	if not visible or _item_name == null:
		return
	for sl in _slot_btns:
		(_slot_btns[sl] as Button).set_pressed_no_signal(sl == _sel_slot)
		var it = Game.equipped.get(sl)
		(_slot_btns[sl] as Button).modulate = Color.WHITE if it != null else Color(1, 1, 1, 0.55)
	var cur = Game.equipped.get(_sel_slot)
	for t in _type_btns:
		(_type_btns[t] as Button).set_pressed_no_signal((cur == null and t == "") or (cur != null and cur.type == t))
	for i in _rarity_btns.size():
		_rarity_btns[i].set_pressed_no_signal(i == _sel_rarity)
	if cur == null:
		_item_name.text = "[color=#a8a2b4]%s: empty[/color]" % ItemDB.SLOT_LABELS[_sel_slot].capitalize()
	else:
		_item_name.text = "[color=#a8a2b4]%s:[/color] [color=#%s]%s[/color]" % [ItemDB.SLOT_LABELS[_sel_slot].capitalize(),
			ItemDB.rarity_color(cur).to_html(false), ItemDB.item_name(cur)]
	var st: Dictionary = Game.stats
	_summary.text = "%d dmg   x%.2f speed   %.1fm reach   %d%% crit   %d hp" % [
		st.damage, st.attack_speed, st.reach, st.crit * 100.0, st.max_health]


# ---------------- hover popups ----------------

func _tip_part(b: Control, kind: String, type: String) -> void:
	if type == "":
		_popup.show_for(b, "[b]No gem[/b]\nRemove the gem from your weapon.")
		return
	# show the equipped part (with its real bonuses) or a preview of the one you'd get
	var eq = Game.equipped.get(kind)
	var item: Dictionary
	if eq != null and eq.type == type:
		item = eq
	else:
		item = ItemDB.make_item(kind, type, _rarity(), Game.floor_num)
	var text := ItemDB.tooltip_bb(item, Game.equipped, Game.boons, item != eq)
	if item != eq:
		text += "\n[color=#a8a2b4]Click to equip (random bonuses are rolled).[/color]"
	_popup.show_for(b, text, ItemDB.rarity_color(item))

func _tip_rarity(b: Control, i: int) -> void:
	var r: Dictionary = ItemDB.RARITIES[i]
	var n: int = r.affixes
	_popup.show_for(b, "[b][color=#%s]%s[/color][/b]\nBase stats x%.2f\n%s per part" % [
		r.color.to_html(false), r.name, r.mult,
		"No random bonuses" if n == 0 else "%d random bonus%s" % [n, "" if n == 1 else "es"]], r.color)

func _tip_trait(b: Control, id: String) -> void:
	if id == "random":
		_popup.show_for(b, "[b]Random[/b]\nEach spawned enemy rolls a random elite trait.")
		return
	var t: Dictionary = Enemy.ELITE_TRAITS[id]
	_popup.show_for(b, "[b][color=#%s]%s[/color][/b]\n%s\n[color=#a8a2b4]Elites also hit 20%% harder and drop more XP and coins.[/color]" % [
		t.color.to_html(false), t.name, t.desc], t.color)


# ---------------- enemies ----------------

func _pick_enemy(i: int) -> void:
	_enemy = i
	for j in _enemy_btns.size():
		_enemy_btns[j].set_pressed_no_signal(j == i)

func _toggle_trait(on: bool, id: String) -> void:
	if on:
		_traits.append(id)
		if _traits.size() > MAX_TRAITS:
			var dropped: String = _traits.pop_front()
			(_trait_btns[dropped] as Button).set_pressed_no_signal(false)
	else:
		_traits.erase(id)
	var names := PackedStringArray()
	for t in _traits:
		names.append(_trait_name(t))
	_say("Elite traits: " + (", ".join(names) if not names.is_empty() else "none (normal enemy)"))

func _trait_name(id: String) -> String:
	return "Random" if id == "random" else Enemy.ELITE_TRAITS[id].name

func _spawn(count: int) -> void:
	var kind: String = ENEMIES[_enemy][0]
	for i in count:
		var traits: Array = []
		for t in _traits:
			var id: String = _trait_ids.pick_random() if t == "random" else t
			if not id in traits:
				traits.append(id)
		get_tree().call_group("Dungeon", "sandbox_spawn", kind, traits)
	_say("Spawned %d %s. Close the panel to fight." % [count, ENEMIES[_enemy][1]])

func _kill_all() -> void:
	get_tree().call_group("Dungeon", "sandbox_kill_all")
	_say("All enemies killed.")


# ---------------- player ----------------

func _toggle_god(on: bool) -> void:
	Game.god = on
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p:
		p.health_component.god = on
	_say("God mode " + ("on." if on else "off."))

func _heal() -> void:
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p:
		p.health_component.heal(p.health_component.MaxHealth)
	Game.potions = Game.max_potions()
	Game.potions_changed.emit(Game.potions)
	_say("Healed and flask refilled.")

func _shards() -> void:
	Game.add_coins(100)
	_say("+100 coins.")

func _level_up() -> void:
	Game.add_xp(maxi(Game.xp_need() - Game.xp, 0), true)
	_say("Level %d. %s opens the skill tree." % [Game.level, Game.key_name("skills")])

func _loot() -> void:
	get_tree().call_group("Dungeon", "sandbox_loot", 6)
	_say("Dropped 6 random parts around you.")

func _pick_vault(f: int) -> void:
	Game.sandbox_vault_floor = f
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	get_tree().reload_current_scene()

func _pick_layout(k: String) -> void:
	Game.sandbox_layout = k
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	get_tree().reload_current_scene()

func _pick_great(k: String) -> void:
	Game.sandbox_great = k
	Game.sandbox_ruin = false      # great rooms live in the old test hub
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	get_tree().reload_current_scene()

func _pick_theme(i: int) -> void:
	Game.sandbox_theme = i
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	get_tree().reload_current_scene()


func _say(text: String) -> void:
	_status.text = text


# ---------------- construction ----------------

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = PANEL_SIZE
	panel.size = PANEL_SIZE
	panel.clip_contents = true
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.09, 0.96)
	sb.border_color = Color(0.35, 0.3, 0.45)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(7)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 5)
	panel.add_child(outer)

	# header
	var top := HBoxContainer.new()
	outer.add_child(top)
	top.add_child(_label("Sandbox" if Game.sandbox else "Dev menu", Game.FONT_HEAD, C_GOLD))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	top.add_child(_label("F1 / Esc to close", Game.FONT_SMALL, C_DIM))
	outer.add_child(_rule())

	# tabs: one category at a time
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	outer.add_child(tabs)
	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.clip_contents = true
	outer.add_child(body)
	for tname in _tabs():
		# each page scrolls, so long ones (World) don't run off the panel
		var scroll := ScrollContainer.new()
		scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.visible = false
		body.add_child(scroll)
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 4)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(page)
		_pages[tname] = page
		var tb := _chip(tname, C_HEAD)
		tb.custom_minimum_size = Vector2(70, 0)
		tb.toggled.connect(func(_on: bool): _show_tab(tname))
		tabs.add_child(tb)
		_tab_btns[tname] = tb
	_build_weapon()
	_build_right()
	_build_style()
	_build_effects()
	if not _pages.has(_tab):
		_tab = "Items"
	_show_tab(_tab)

	# footer: one-line status + nav buttons
	outer.add_child(_rule())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 4)
	outer.add_child(foot)
	_status = _label("", Game.FONT_SMALL, C_DIM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.custom_minimum_size = Vector2(10, 0)
	foot.add_child(_status)
	foot.add_child(_button("Main menu", Game.to_menu))
	foot.add_child(_button("Close", close))


const TABS := ["Items", "Effects", "Enemies", "Player", "Style", "World"]

## The tabs this menu shows: in a dev run (a real run started past floor 1) the world
## generation tab is left out; it only rebuilds the sandbox.
func _tabs() -> Array:
	return TABS if Game.sandbox else TABS.filter(func(t): return t != "World")
var _pages: Dictionary = {}
var _tab_btns: Dictionary = {}
static var _tab := "Items"       # remembered while the sandbox reloads

func _show_tab(tname: String) -> void:
	_tab = tname
	for k in _pages:
		((_pages[k] as Control).get_parent() as Control).visible = k == tname     # the page's scroll box
		(_tab_btns[k] as Button).set_pressed_no_signal(k == tname)


func _build_weapon() -> void:
	var w: VBoxContainer = _pages["Items"]
	w.add_child(_label("Pick a slot, then a part and a rarity for it. Only that slot changes.", Game.FONT_SMALL, C_DIM))
	var srow := HFlowContainer.new()
	srow.add_theme_constant_override("h_separation", 2)
	srow.add_theme_constant_override("v_separation", 2)
	w.add_child(srow)
	for sl in _slot_list():
		var nm: String = "off-hand gem" if sl == "sgem" else String(ItemDB.SLOT_LABELS[sl])
		var b := _chip(nm.capitalize(), C_TEXT)
		b.toggled.connect(func(_on: bool): _pick_slot(sl))
		srow.add_child(b)
		_slot_btns[sl] = b
	w.add_child(_rule())
	_type_row = HFlowContainer.new()
	_type_row.add_theme_constant_override("h_separation", 2)
	_type_row.add_theme_constant_override("v_separation", 2)
	w.add_child(_type_row)
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 2)
	w.add_child(rrow)
	rrow.add_child(_row_label("Rarity"))
	for i in ItemDB.RARITIES.size():
		var r: Dictionary = ItemDB.RARITIES[i]
		var b := _chip(r.name, r.color)
		b.toggled.connect(func(_on: bool): _pick_rarity(i))
		b.mouse_entered.connect(func(): _tip_rarity(b, i))
		rrow.add_child(b)
		_rarity_btns.append(b)
	_item_name = RichTextLabel.new()
	_item_name.bbcode_enabled = true
	_item_name.fit_content = true
	_item_name.scroll_active = false
	_item_name.add_theme_font_size_override("normal_font_size", Game.FONT_SMALL)
	_item_name.add_theme_color_override("default_color", C_TEXT)
	w.add_child(_item_name)
	_summary = _label("", Game.FONT_SMALL, C_GOLD)
	_summary.clip_text = true
	w.add_child(_summary)
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 3)
	w.add_child(acts)
	acts.add_child(_button("Re-roll this item's bonuses", _reroll))
	acts.add_child(_button("Next legendary property", _next_prop))
	acts.add_child(_button("Drop 6 random parts", _loot))
	_fill_types()


func _build_right() -> void:
	var r: VBoxContainer = _pages["Enemies"]
	r.add_child(_label("Pick a type and up to 2 elite traits, then spawn in front of you.", Game.FONT_SMALL, C_DIM))

	# one row per environment (ENEMIES is listed three per environment), so it never runs off screen
	var types := GridContainer.new()
	types.columns = 3
	types.add_theme_constant_override("h_separation", 2)
	types.add_theme_constant_override("v_separation", 2)
	r.add_child(types)
	for i in ENEMIES.size():
		var b := _chip(ENEMIES[i][1], C_TEXT)
		b.toggled.connect(func(_on: bool): _pick_enemy(i))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]%s[/b]\n%s" % [ENEMIES[i][1], ENEMY_DESC[ENEMIES[i][0]]]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		types.add_child(b)
		_enemy_btns.append(b)
	_enemy_btns[0].set_pressed_no_signal(true)

	r.add_child(_label("Elite traits (pick up to 2)", Game.FONT_SMALL, C_DIM))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 2)
	flow.add_theme_constant_override("v_separation", 2)
	r.add_child(flow)
	_trait_ids = Enemy.ELITE_TRAITS.keys()
	for id in ["random"] + _trait_ids:
		var b := _chip(_trait_name(id), C_GOLD if id != "random" else C_TEXT)
		b.toggled.connect(_toggle_trait.bind(id))
		b.mouse_entered.connect(_tip_trait.bind(b, id))
		flow.add_child(b)
		_trait_btns[id] = b

	var spawn := HBoxContainer.new()
	spawn.add_theme_constant_override("separation", 3)
	r.add_child(spawn)
	spawn.add_child(_button("Spawn 1", _spawn.bind(1)))
	spawn.add_child(_button("x3", _spawn.bind(3)))
	spawn.add_child(_button("x5", _spawn.bind(5)))
	spawn.add_child(_button("Kill all", _kill_all))

	r.add_child(_label("Put a status on every enemy here (Poison and Chill stack with each press)", Game.FONT_SMALL, C_DIM))
	var sts := HBoxContainer.new()
	sts.add_theme_constant_override("separation", 3)
	r.add_child(sts)
	for id in ["Burn", "Poison", "Chill", "Shock", "Siphon"]:
		sts.add_child(_button(id, _put_status.bind(id)))

	r = _pages["Player"]
	if Game.sandbox:                                 # a class switch restarts the sandbox
		_build_class_row(r)
	_build_cheats(r)
	if not _pages.has("World"):
		return
	_build_world()


func _build_class_row(r: VBoxContainer) -> void:
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 2)
	r.add_child(crow)
	crow.add_child(_row_label("Class"))
	for id in ItemDB.CLASSES:
		var cdef: Dictionary = ItemDB.CLASSES[id]
		var cb := _chip(String(cdef.name), C_TEXT)
		cb.set_pressed_no_signal(Game.player_class == id)
		cb.disabled = cdef.get("locked", false)
		cb.toggled.connect(func(_on: bool): _pick_class(id))
		cb.mouse_entered.connect(func(): _popup.show_for(cb, "[b]%s[/b] (%s)\n%s\n%s\n[color=#a8a2b4]Restarts the sandbox with that class's kit.[/color]" % [cdef.name, cdef.offhand, cdef.desc, cdef.passive]))
		crow.add_child(cb)


func _build_cheats(r: VBoxContainer) -> void:
	r.add_child(_label("Cheats for testing.", Game.FONT_SMALL, C_DIM))
	var pl := HBoxContainer.new()
	pl.add_theme_constant_override("separation", 3)
	r.add_child(pl)
	_god = _chip("God mode", C_GOLD)
	_god.toggled.connect(_toggle_god)
	pl.add_child(_god)
	pl.add_child(_button("Full heal", _heal))
	pl.add_child(_button("+100 coins", _shards))
	pl.add_child(_button("+1 level", _level_up))
	pl.add_child(_button("+5 levels", func():
		for i in 5:
			Game.add_xp(maxi(Game.xp_need() - Game.xp, 0), true)
		_say("Level %d, %d skill points. %s opens the skill tree." % [Game.level, Game.skill_points, Game.key_name("skills")])))
	pl.add_child(_button("New tree", func():       # as a new run would roll it; the points come back
		Game.skill_points += Game.skills.size()
		Game.new_tree(randi())
		Game.recalc()
		_say("A new skill tree, %d points to spend. %s opens it." % [Game.skill_points, Game.key_name("skills")])))


## Long enough to look at; the damage is next to nothing.
func _put_status(id: String) -> void:
	var n := 0
	for e in get_tree().get_nodes_in_group("Enemy"):
		var s: EnemyStatus = e.status
		match id:
			"Burn": s.add_burn(e.health_component.MaxHealth * 0.02, 12.0)
			"Poison": s.add_poison(1, 0.2, 12.0)
			"Chill": s.add_chill(0.3, 12.0)
			"Shock": s.add_charge(12.0)
			"Siphon": s.add_siphon(0.5, 12.0)
		n += 1
	_say("%s on %d enemies. Close the menu to see it." % [id, n])


func _build_world() -> void:
	var r: VBoxContainer = _pages["World"]
	r.add_child(_label("Theme (reloads the sandbox)", Game.FONT_SMALL, C_DIM))
	var tflow := HFlowContainer.new()
	tflow.add_theme_constant_override("h_separation", 2)
	tflow.add_theme_constant_override("v_separation", 2)
	r.add_child(tflow)
	for i in LevelTheme.THEMES.size():
		var t: Dictionary = LevelTheme.THEMES[i]
		var b := _chip(String(t.id).capitalize(), C_TEXT)
		b.set_pressed_no_signal(i == Game.sandbox_theme)
		b.toggled.connect(func(_on: bool): _pick_theme(i))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]%s[/b]\nReload the sandbox with this floor's textures, lighting, props and wall details." % t.name))
		tflow.add_child(b)

	r.add_child(_label("Room type for the test rooms (reloads; depth = the vault floor below)", Game.FONT_SMALL, C_DIM))
	var lflow := HFlowContainer.new()
	lflow.add_theme_constant_override("h_separation", 2)
	lflow.add_theme_constant_override("v_separation", 2)
	r.add_child(lflow)
	for k in [""] + RoomLayout.KINDS:
		var nm: String = "Mix" if k == "" else String(RoomLayout.NAMES[k])
		var lb := _chip(nm, C_TEXT)
		lb.set_pressed_no_signal(k == Game.sandbox_layout)
		lb.toggled.connect(func(_on: bool): _pick_layout(k))
		lb.mouse_entered.connect(func(): _popup.show_for(lb, "[b]%s[/b]\n%s" % [nm, "Each test room a different room type." if k == "" else "Rebuild every test room as this type (if it fits there; some need big rooms, and Floating Islands / Broken Bridge need depth 2+)."]))
		lflow.add_child(lb)

	r.add_child(_label("Movement range: a huge open arena with pillars, gaps, ledges and wall-jump walls", Game.FONT_SMALL, C_DIM))
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 2)
	r.add_child(mrow)
	var mgo := _chip("Teleport to movement range", C_GOLD)
	mgo.toggle_mode = false
	mgo.pressed.connect(func():
		get_tree().call_group("Dungeon", "sandbox_movement_range")
		close())
	mrow.add_child(mgo)
	var mback := _chip("Back to test hub (reload)", C_TEXT)
	mback.toggle_mode = false
	mback.pressed.connect(func():
		get_tree().paused = false
		get_tree().reload_current_scene())
	mrow.add_child(mback)

	r.add_child(_label("Sandstone test rooms: plain shapes, one movement idea each, to play and rate", Game.FONT_SMALL, C_DIM))
	var sflow := HFlowContainer.new()
	sflow.add_theme_constant_override("h_separation", 2)
	sflow.add_theme_constant_override("v_separation", 2)
	r.add_child(sflow)
	for i in TestRooms.ROOMS.size():
		var info: Dictionary = TestRooms.ROOMS[i]
		var sb := _chip("%d. %s" % [i + 1, info.name], C_GOLD)
		sb.toggle_mode = false
		sb.pressed.connect(func():
			close()
			get_tree().call_group("Dungeon", "sandbox_test_room", i))
		sb.mouse_entered.connect(func(): _popup.show_for(sb, "[b]%s[/b]\n%s. The rooms join up in order, so you can also walk on to the next." % [info.name, info.idea]))
		sflow.add_child(sb)
	var sfight := _chip("Put a fight in this room", C_TEXT)
	sfight.toggle_mode = false
	sfight.pressed.connect(func():
		close()
		get_tree().call_group("Dungeon", "sandbox_test_fight"))
	sfight.mouse_entered.connect(func(): _popup.show_for(sfight, "[b]Put a fight in this room[/b]\nThree scarabs, a sentry and a burrower in the middle of the test room you are in. Press it again to start over."))
	sflow.add_child(sfight)

	r.add_child(_label("Boss pit: every sandbox floor ends in the fighting pit, the portcullis arena (the old hub reloads first)", Game.FONT_SMALL, C_DIM))
	var bflow := HFlowContainer.new()
	bflow.add_theme_constant_override("h_separation", 2)
	bflow.add_theme_constant_override("v_separation", 2)
	r.add_child(bflow)
	var pgo := _chip("Teleport to boss pit", C_GOLD)
	pgo.toggle_mode = false
	pgo.pressed.connect(func():
		close()
		get_tree().call_group("Dungeon", "sandbox_boss_pit", ""))
	bflow.add_child(pgo)
	for ek in ENEMIES:
		if not String(ek[0]).ends_with("_boss"):
			continue
		var bname := String(ek[1]).replace(" (boss)", "")
		var fb := _chip("Fight %s in the pit" % bname, C_GOLD)
		fb.toggle_mode = false
		fb.pressed.connect(func():
			close()
			get_tree().call_group("Dungeon", "sandbox_boss_pit", ek[0]))
		fb.mouse_entered.connect(func(): _popup.show_for(fb, "[b]%s[/b]\nInto the boss pit with %s in the middle (other enemies there are removed). It wakes once you are down on the pit floor." % [bname, bname]))
		bflow.add_child(fb)

	r.add_child(_label("Sandbox floor: the new generator (default; rooms per floor) or Off for the old test hub (reloads; the theme above still applies)", Game.FONT_SMALL, C_DIM))
	var nflow := HFlowContainer.new()
	nflow.add_theme_constant_override("h_separation", 2)
	r.add_child(nflow)
	for opt in [["Old test hub", 0], ["4 rooms", 4], ["6 rooms", 6], ["7 rooms", 7]]:
		var nb := _chip(opt[0], C_TEXT)
		nb.set_pressed_no_signal((opt[1] == 0 and not Game.sandbox_ruin) or (Game.sandbox_ruin and opt[1] == Game.ruin_rooms))
		nb.toggled.connect(func(_on: bool):
			Game.sandbox_ruin = opt[1] > 0
			if opt[1] > 0:
				Game.ruin_rooms = opt[1]
			visible = false
			get_tree().paused = false
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			get_tree().reload_current_scene())
		nflow.add_child(nb)

	r.add_child(_label("Big room test: a hub + one great room of this type (reloads; Off = the usual hub)", Game.FONT_SMALL, C_DIM))
	var gflow := HFlowContainer.new()
	gflow.add_theme_constant_override("h_separation", 2)
	gflow.add_theme_constant_override("v_separation", 2)
	r.add_child(gflow)
	for k in [""] + RoomLayout.GREAT_KINDS + ["vertical_shaft"]:
		var gn: String = "Off" if k == "" else String(RoomLayout.NAMES[k])
		var gb := _chip(gn, C_TEXT)
		gb.set_pressed_no_signal(k == Game.sandbox_great)
		gb.toggled.connect(func(_on: bool): _pick_great(k))
		gb.mouse_entered.connect(func(): _popup.show_for(gb, "[b]%s[/b]\n%s" % [gn, "The usual test hub." if k == "" else "Walk east into a great room built as this type, with its shard trail, high cache, ambush (on entry) and maybe launch vents. Depth = the vault floor below."]))
		gflow.add_child(gb)

	r.add_child(_label("Vault jump puzzle: floor (north room, reloads)", Game.FONT_SMALL, C_DIM))
	var vflow := HFlowContainer.new()
	vflow.add_theme_constant_override("h_separation", 2)
	vflow.add_theme_constant_override("v_separation", 2)
	r.add_child(vflow)
	for f in range(1, LevelTheme.ROUTE_FLOORS + 1):
		var vb := _chip(str(f), C_TEXT)
		vb.set_pressed_no_signal(f == Game.sandbox_vault_floor)
		vb.toggled.connect(func(_on: bool): _pick_vault(f))
		vb.mouse_entered.connect(func(): _popup.show_for(vb, "[b]Floor %d vault[/b]\nRebuild the north room as this floor's jump puzzle. Deeper floors are taller, with more of your class's challenges and wall-jump chimneys." % f))
		vflow.add_child(vb)



# ---- style: the opal chest (no damage this floor) and the swing settings ----
var _style_info: Label

func _build_style() -> void:
	var r: VBoxContainer = _pages["Style"]
	r.add_child(_label("Every run has the whole combo system. The opal chest needs a floor with no health lost.", Game.FONT_SMALL, C_DIM))
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 3)
	r.add_child(arow)
	arow.add_child(_button("Lose opal (hit taken)", func():
		Game.floor_hurt = true
		_refresh_style()))
	arow.add_child(_button("Restore opal", func():
		Game.floor_hurt = false
		_refresh_style()))
	arow.add_child(_button("+3 reforge charges", func():
		Game.reforge_charges += 3
		_refresh_style()))
	_style_info = _label("", Game.FONT_SMALL, C_DIM)
	r.add_child(_style_info)
	# compare the 3D swing paths (sickle so far) with the old flat swings
	var swing_btn := _button("3D swings: on" if Game.swing3d else "3D swings: off (old flat)", func(): pass)
	swing_btn.pressed.connect(func():
		Game.swing3d = not Game.swing3d
		swing_btn.text = "3D swings: on" if Game.swing3d else "3D swings: off (old flat)")
	r.add_child(swing_btn)
	# the combo beat (ComboGroove): off = the old half-step ticks and the floor's own ambience
	var groove_btn := _button("Combo beat: on" if Game.combo_groove else "Combo beat: off", func(): pass)
	groove_btn.pressed.connect(func():
		Game.combo_groove = not Game.combo_groove
		Sfx.refresh_ambience()
		groove_btn.text = "Combo beat: on" if Game.combo_groove else "Combo beat: off")
	r.add_child(groove_btn)
	# music 2.0 (ComboLayers) or the classic combo beat, for demos
	var music_btn := _button("Music: 2.0" if Game.music_v2 else "Music: classic", func(): pass)
	music_btn.pressed.connect(func():
		Game.music_v2 = not Game.music_v2
		Sfx.switch_music()
		music_btn.text = "Music: 2.0" if Game.music_v2 else "Music: classic")
	r.add_child(music_btn)
	# per weapon: the values for whatever head is equipped when pressed
	var len_btn := _button("Strike length", func(): pass)
	var cam_btn := _button("Swing camera", func(): pass)
	var show := func():
		var h: String = Game.equipped.head.type
		len_btn.text = "%s strike x%.1f" % [h.capitalize(), Game.swing_len_of(h)]
		cam_btn.text = "%s camera x%.1f" % [h.capitalize(), Game.swing_cam_of(h)]
	show.call()
	len_btn.pressed.connect(func():
		var h: String = Game.equipped.head.type
		var opts := [1.0, 1.5, 2.0, 2.5]
		Game.swing_len[h] = opts[(opts.find(Game.swing_len_of(h)) + 1) % opts.size()]
		show.call())
	cam_btn.pressed.connect(func():
		var h: String = Game.equipped.head.type
		var opts := [0.0, 0.5, 1.0, 1.5, 2.0]
		Game.swing_cam[h] = opts[(opts.find(Game.swing_cam_of(h)) + 1) % opts.size()]
		show.call())
	r.visibility_changed.connect(show)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 3)
	r.add_child(srow)
	srow.add_child(len_btn)
	srow.add_child(cam_btn)


func _refresh_style() -> void:
	if _style_info == null:
		return
	_style_info.text = "Opal chest this floor: %s.  Reforge charges: %d." % [
		"still on" if Game.opal_on() else "lost", Game.reforge_charges]


# ---- effects: legendary properties, infusions and amplifiers without gear (Drayton, Dec 15 2026) ----

func _build_effects() -> void:
	var r: VBoxContainer = _pages["Effects"]
	var intro := _label("Switch effects on without gear: they add to what you wear and stay until cleared. Hover one for what it does. Spawn enemies or the dummy to try them; gems are on the Items tab.", Game.FONT_SMALL, C_DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(10, 0)
	r.add_child(intro)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 3)
	r.add_child(top)
	var chips: Array = []
	top.add_child(_button("Clear all effects", func():
		Game.dev_effects = {"props": {}, "affix": {}}
		for c in chips:
			(c as Button).set_pressed_no_signal(false)
		Game.recalc()
		Game.inventory_changed.emit()
		_say("All test effects off.")))
	top.add_child(_button("Lower my health", func():
		var p := get_tree().get_first_node_in_group("Player")
		if p:
			p.health_component.health = p.health_component.MaxHealth * 0.4
			p.health_component.health_changed.emit(p.health_component.health, p.health_component.MaxHealth)
		_say("Health at 40% (to test healing).")))
	for th in ItemDB.THEME_ORDER:
		var col: Color = ItemDB.theme_color(th)
		r.add_child(_label(ItemDB.THEMES[th].name, Game.FONT_BODY, col))
		# legendary properties
		var lrow := HFlowContainer.new()
		lrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lrow.add_theme_constant_override("h_separation", 2)
		lrow.add_theme_constant_override("v_separation", 2)
		r.add_child(lrow)
		for id in ItemDB.LEGENDARY_PROPS:
			var pr: Dictionary = ItemDB.LEGENDARY_PROPS[id]
			if pr.theme != th:
				continue
			var b := _chip(pr.name, Color(1.0, 0.7, 0.3))
			b.set_pressed_no_signal(Game.dev_effects.props.has(id))
			var slot: String = ItemDB.KIND_NAMES[pr.kind] + ((" (%s)" % ItemDB.GEMS[pr.type].name) if pr.has("type") else "")
			b.mouse_entered.connect(func(): _popup.show_for(b, "[b]%s[/b]  [color=#a8a2b4]legendary %s[/color]\n%s" % [pr.name, slot, pr.text], col))
			b.toggled.connect(func(on: bool): _set_effect("props", id, on, 1.0, pr.name))
			lrow.add_child(b)
			chips.append(b)
		# its sources and amplifiers (infusions, gem triggers, stat affixes)
		var arow := HFlowContainer.new()
		arow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		arow.add_theme_constant_override("h_separation", 2)
		arow.add_theme_constant_override("v_separation", 2)
		r.add_child(arow)
		var ids: Array = ItemDB.AFFIX_THEMES.keys().filter(func(i): return ItemDB.AFFIX_THEMES[i][0] == th)
		for id in ids:
			var v: float
			var text: String
			if ItemDB.COMBO_AFFIXES.has(id):
				v = float(ItemDB.COMBO_AFFIXES[id].max)
				text = String(ItemDB.COMBO_AFFIXES[id].text) % v
			else:
				v = float(ItemDB.AFFIXES[id][2])
				text = String(ItemDB.AFFIXES[id][0]) % v
			var role: String = ItemDB.AFFIX_THEMES[id][1] if ItemDB.AFFIX_THEMES.has(id) else "boost"
			var b := _chip(text, col if role == "source" else col.lerp(C_TEXT, 0.5))
			b.set_pressed_no_signal(Game.dev_effects.affix.has(id))
			b.mouse_entered.connect(func(): _popup.show_for(b, "[b]%s[/b]\n[color=#a8a2b4]%s (top roll)[/color]" % [text,
				"Status source" if role == "source" else "Amplifier"], col))
			b.toggled.connect(func(on: bool): _set_effect("affix", id, on, v, text))
			arow.add_child(b)
			chips.append(b)


func _set_effect(group: String, id: String, on: bool, v: float, label: String) -> void:
	if on:
		Game.dev_effects[group][id] = v
	else:
		Game.dev_effects[group].erase(id)
	Game.recalc()
	Game.inventory_changed.emit()
	_say(("On: " if on else "Off: ") + label)


# ---- widgets ----

func _label(text: String, size: int, color: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)          # Game.FONT_* pixels
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l

func _row_label(text: String) -> Label:
	var l := _label(text, Game.FONT_SMALL, C_DIM)
	l.custom_minimum_size = Vector2(30, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l

func _rule() -> ColorRect:
	var c := ColorRect.new()
	c.color = C_BORDER
	c.custom_minimum_size = Vector2(0, 1)
	return c

func _box(bg: Color, border: Color, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	return s

func _style(b: Button, margin: int) -> void:
	var off := _box(C_CHIP, C_BORDER, margin)
	var hover := _box(Color(0.17, 0.15, 0.25), Color(0.5, 0.48, 0.62), margin)
	var on := _box(C_CHIP_ON, C_HEAD, margin)
	b.add_theme_stylebox_override("normal", off)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_size_override("font_size", Game.FONT_SMALL)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

## Toggle chip with text.
func _chip(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	_style(b, 3)
	b.add_theme_color_override("font_color", color.darkened(0.25))
	b.add_theme_color_override("font_hover_color", color)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	return b

## Toggle chip showing a part icon ("" type = empty gem socket).
func _icon_chip(kind: String, type: String) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	_style(b, 1)
	b.custom_minimum_size = Vector2(24, 24)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if type == "":
		b.text = "-"
		b.add_theme_color_override("font_color", C_DIM)
	else:
		b.icon = load(ItemDB.icon_path({"kind": kind, "type": type}))
	return b

## Plain action button.
func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	_style(b, 4)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.pressed.connect(cb)
	return b
