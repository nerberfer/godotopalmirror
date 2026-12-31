extends CanvasLayer
class_name SandboxUI
## The developer run's F1 menu, on its floors and its test floors (Game.test_floor).
## Items: pick a slot, then a part. Enemies: pick a type or a boss, toggle up to two elite traits, then spawn; bosses in their pit.
## Player: class, health, rewards, looks. World: test floors and rooms, and back. Compare: trial rules against how it was before.
## With Game.tree_rules also Effects and Skills, on without the gear or the points; without it no item or tree gives those.
## The panel must stay under the UI's 270 px, or its footer runs off the screen; long pages scroll.

signal closed

const C_TEXT := Color(0.93, 0.9, 0.84)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_HEAD := Color(0.55, 0.9, 0.95)
const C_GOLD := Color(1.0, 0.85, 0.4)
const C_CHIP := Color(0.12, 0.1, 0.18)
const C_CHIP_ON := Color(0.18, 0.32, 0.38)
const C_BORDER := Color(0.3, 0.28, 0.4)
const PANEL_SIZE := Vector2(464, 262)
## In floor order (LevelTheme.ROUTE), a row of three per environment; the bosses too, among themselves.
const ENEMIES := [["scarab", "Scarab"], ["sentry", "Sand Sentry"], ["burrower", "Dune Burrower"],
		["puffer", "Spore Puffer"], ["lasher", "Vine Lasher"], ["toad", "Toad Leaper"],
		["opalbuster", "Opalbuster"], ["geodeback", "Geodeback"], ["wisp", "Crystal Wisp"],
		["scarab_boss", "Scarab Queen (boss)"], ["sentry_boss", "Unblinking Sentry (boss)"],
		["burrower_boss", "Elder Burrower (boss)"], ["toad_boss", "Gulping Mossback (boss)"],
		["hydra_boss", "Thorn Hydra (boss)"], ["puffer_boss", "Sporemother (boss)"],
		["geodeback_boss", "Elder Geodeback (boss)"], ["opalbuster_boss", "Opalbuster Tyrant (boss)"],
		["wisp_boss", "Unbroken Wisp (boss)"],
		["dummy", "Test Dummy"]]
const MAX_TRAITS := 2
const ENEMY_DESC := {
	"opalbuster": "Crystal brute. Slams the ground, charges and hurls crystal chunks.",
	"geodeback": "Armoured shell beast. Stomps shockwaves, spins in its shell, raises crystal spikes.",
	"wisp": "Floating caster. Keeps away and fires crystal bolts.",
	"scarab": "Flying beetle, in packs of 3. Circles, rears back, then dives in a straight line.",
	"sentry": "Rooted stone eye. Never moves; fires bolts and wide fans. Close in or break line of sight.",
	"burrower": "Armoured sandworm. Bites up close, or tunnels and erupts where the dust stops.",
	"puffer": "Floating fungus. Lobs pods that leave poison clouds, and bursts into one on death.",
	"lasher": "Rooted thorn hydra. Within 7 m, vines whip low (jump) and high (slide) in either order, then stick in the floor, leaving it open. From range a vine head lunges: dash through or get yanked in.",
	"sentry_boss": "Floor 2 boss. Never moves. Slide under the top eye's attacks, dash the middle two's, jump the bottom one's: any hit throws you back. Up close, each hit shuts one eye, then it blasts you to the wall. Shut all 4 and it falls open for full damage.",
	"geodeback_boss": "Floor 6 boss. Armoured, so hits do very little. Dodge its stomps, eruptions and shell roll (which takes back some stones you knocked off). When it shuts in its shell, break all 4 plates, dodging the ring after each, then burst it on its back.",
	"opalbuster_boss": "Floor 6 boss. Throws crystal walls where you stand. When the floor turns to crystal, jump and kick off a wall to stay off it. Charging through his own walls stuns him; walls left standing ring and throw beams at you.",
	"wisp_boss": "Floor 6 boss. Throws rings in chains: jump the low one, slide under the high one, dash through the upright one. Then it flies up and its rings hang as a path: slide, jump and dash through them, each throws you on. Strike it up there and it falls, Exposed. After that some rings come in twos, and it throws rings at you on the way up: dash through the one in midair.",
	"scarab_boss": "Sandstone boss. Attacks in runs of 3 to 5: dash out of the lit lane, slide under the blade, jump the ring. Then hit its sun ball back on your beat until it can't return it, and burst it on its back. Longer combos keep it down longer.",
	"puffer_boss": "Grotto boss. Hardly anything hurts her until she bursts. Clean dodges leave live spores on your weapon; any hit sends them into her, and enough burst her: Exposed, full damage. Over 14, or held too long, they go off on you. Dash through her web and out from under her, jump the ring and the thorns, slide under the cap. Each burst makes her harder.",
	"toad_boss": "Grotto boss. Slide under the tongue when a cheek swells, jump the claw, dash out of the tongue's path when it rears up. Then it hops back, goes still and always snaps you in: swing as your ring closes to turn it Exposed, or it bites. In its jaws, 2 more hits on the beat stun it; miss one and it spits you out. Below half health it grabs twice.",
	"burrower_boss": "Sandstone boss. After each run of attacks it hunts you from below, leaping out and leaving quicksand that holds you for its bite. Then it crashes on its back, open for 1 s per attack you dodged and 1 s more per counter.",
	"hydra_boss": "Grotto boss. Jump the low sweep, slide under the high one, dash the lunge or the wall of thorns. A head that misses sticks in the floor: hit it enough to cut it off. Cut all 3 and the bulb opens. Near death it hides behind a hedge: jump onto the stuck neck to be thrown over.",
	"dummy": "A Sand Sentry that never attacks or dies. Knockback and pulls move it, then it slides back.",
	"toad": "Hulking toad. Pounces where you're headed: change direction once it's airborne.",
}

var _rarity_btns: Array[Button] = []
var _enemy_btns: Array[Button] = []
var _trait_btns: Dictionary = {}    # trait id ("random" too) -> Button
var _summary: Label
var _pit_btn: Button
var _run_btn: Button
var _opal: Button
const HandMotion := preload("res://scripts/Player/hand_motion.gd")
const HitFlinch := preload("res://scripts/Visual/hit_flinch.gd")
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
	_refresh_player()
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_refresh_weapon()
	_say("Click anything to apply it. F1 / Esc to close.")


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	closed.emit()


# ---------------- items: pick a slot, then a part and its rarity ----------------

var _sel_slot := "head"
var _sel_rarity := 1
var _slot_btns: Dictionary = {}
var _type_row: VBoxContainer     # a line for the plain parts, one for the named, one for the cursed
var _part_btns: Dictionary = {}  # PartFX.key -> its chip
var _type_btns: Dictionary = {}
var _item_name: RichTextLabel

func _rarity() -> int:
	return _sel_rarity

## Slots this class can fill (its off-hand parts after the shared ones).
func _slot_list() -> Array:
	var out: Array = ["head", "haft", "gem", "armor", "boots", "flask"] if Game.tree_rules else ["head", "haft", "pommel", "gem", "armor", "boots", "flask"]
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
	if cur.has("curse"):
		_put_curse(cur.curse.boon, cur.curse.price)
		_say("Random bonuses re-rolled.")
		return
	_pick_rarity(int(cur.rarity))
	_say("Random bonuses re-rolled.")

## Dev: curse the selected slot's item (a fresh Epic one); again: the next boon, or the next price that boon can have.
func _next_boon() -> void:
	_step_curse(true)

func _next_price() -> void:
	_step_curse(false)

func _step_curse(boon: bool) -> void:
	var cur = Game.equipped.get(_sel_slot)
	if cur == null or not String(cur.kind) in Curses.KINDS:
		_say("Only heads, shafts, gems, armor and boots can be cursed." if cur != null else "Nothing in that slot.")
		return
	var boons := Curses.boons_for(cur)
	if not cur.has("curse"):
		_put_curse(boons[0], "")
	elif boon:
		_put_curse(boons[(boons.find(cur.curse.boon) + 1) % boons.size()], cur.curse.price)
	else:
		var prices := Curses.prices_for(cur, cur.curse.boon)
		_put_curse(cur.curse.boon, prices[(prices.find(cur.curse.price) + 1) % prices.size()])
	var c: Dictionary = Game.equipped[_sel_slot].curse
	_say("%s: %s. %s: %s." % [Curses.BOONS[c.boon].name, Curses.boon_text(Game.equipped[_sel_slot]), Curses.PRICES[c.price].name, Curses.PRICES[c.price].text])

## `price`: kept if this boon can have it, else rolled.
func _put_curse(boon: String, price: String) -> void:
	var item := ItemDB.make_item(_slot_kind(_sel_slot), Game.equipped[_sel_slot].type, 3, Game.floor_num)
	Game.equipped[_sel_slot] = Curses.put(item, boon, price if price in Curses.prices_for(item, boon) else "")
	_sel_rarity = 3
	Game.recalc()
	Game.inventory_changed.emit()
	_refresh_weapon()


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
	close()
	Game.dev_restart.call_deferred(id)      # after this click finishes, not mid-signal

## The part icons for the selected slot (plus "none" where the slot can be empty).
func _fill_types() -> void:
	if _type_row == null:
		return
	for c in _type_row.get_children():
		_type_row.remove_child(c)
		c.queue_free()
	_type_btns.clear()
	_part_btns.clear()
	var kind := _slot_kind(_sel_slot)
	var plain := _row(_type_row, "Part" if Game.tree_rules else "Plain")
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
		plain.add_child(b)
		_type_btns[t] = b
	if not Game.tree_rules:
		var FX_ := ItemDB.PartFX
		var named: Array = FX_.PARTS.keys().filter(func(id): return FX_.PARTS[id][0] == kind)
		named.sort_custom(func(a, b): return FX_.PARTS[a][2] < FX_.PARTS[b][2])
		_part_chips("Named", named.map(func(id): return FX_.make(id, Game.floor_num)))
		_part_chips("Cursed", FX_.CURSED.keys().filter(func(b): return Curses.BOONS[b].kind == kind).map(func(b): return FX_.cursed(b, Game.floor_num)))
	_refresh_weapon()


func _part_chips(title: String, items: Array) -> void:
	items = items.filter(func(it): return ItemDB.slot_accepts(_sel_slot, it))
	if items.is_empty():
		return
	var line := _row(_type_row, title)
	for item: Dictionary in items:
		var b := _chip(ItemDB.item_name(item), ItemDB.rarity_color(item))
		b.pressed.connect(func():
			Game.equipped[_sel_slot] = item.duplicate(true)
			Game.recalc()
			Game.inventory_changed.emit()
			_say("Equipped %s." % ItemDB.item_name(item)))
		b.mouse_entered.connect(func(): _popup.show_for(b, ItemDB.tooltip_bb(item, Game.equipped, Game.boons, true), ItemDB.rarity_color(item)))
		line.add_child(b)
		_part_btns[ItemDB.PartFX.key(item)] = b

func _refresh_weapon() -> void:
	if not visible or _item_name == null:
		return
	for sl in _slot_btns:
		(_slot_btns[sl] as Button).set_pressed_no_signal(sl == _sel_slot)
		var it = Game.equipped.get(sl)
		(_slot_btns[sl] as Button).modulate = Color.WHITE if it != null else Color(1, 1, 1, 0.55)
	var cur = Game.equipped.get(_sel_slot)
	for t in _type_btns:
		(_type_btns[t] as Button).set_pressed_no_signal((cur == null and t == "") or (cur != null and cur.type == t and not cur.has("part") and not cur.has("curse")))
	for k in _part_btns:
		(_part_btns[k] as Button).set_pressed_no_signal(cur != null and ItemDB.PartFX.key(cur) == k)
	for i in _rarity_btns.size():
		_rarity_btns[i].set_pressed_no_signal(i == _sel_rarity and not (cur != null and cur.has("curse")))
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
	if _pit_btn:
		_pit_btn.visible = _is_boss(i)
		_run_btn.visible = _is_boss(i)

func _is_boss(i: int) -> bool:
	return String(ENEMIES[i][0]).ends_with("_boss")

func _fight_in_pit() -> void:
	close()
	get_tree().call_group("Dungeon", "sandbox_boss_pit", ENEMIES[_enemy][0])

## With what a run has by then (Game.fight_boss).
func _fight_as_run() -> void:
	close()
	Game.fight_boss.call_deferred(ENEMIES[_enemy][0])      # after this click finishes, not mid-signal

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

func _coins() -> void:
	Game.add_coins(100)
	_say("+100 coins.")

func _lower_health() -> void:
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p:
		p.health_component.health = p.health_component.MaxHealth * 0.4
		p.health_component.health_changed.emit(p.health_component.health, p.health_component.MaxHealth)
	_say("Health at 40% (to test healing).")

func _level_up(count: int) -> void:
	if not Game.tree_rules:
		for i in count:
			Game.mirror_gain()
		_say("Grown as by %d mirrors." % count)
		return
	for i in count:
		Game.add_xp(maxi(Game.xp_need() - Game.xp, 0), true)
	_say("Level %d, %d skill points. %s opens the skill tree." % [Game.level, Game.skill_points, Game.key_name("skills")])

func _loot() -> void:
	get_tree().call_group("Dungeon", "sandbox_loot", 6)
	_say("Dropped 6 random parts around you.")

## A new test floor (after a World choice).
func _reload() -> void:
	close()
	Game.test_floor.call_deferred()

## Somewhere the test floor has: at once on one, else on a new one (Dungeon._test_go).
func _go(what: String, args: Array, go: Dictionary) -> void:
	close()
	if Game.sandbox and not Game.island:
		get_tree().call_group.callv(["Dungeon", what] + args)
	else:
		Game.test_floor.call_deferred(go)

## In the old test hub only (Game.sandbox_ruin off): the new generator ignores all three.
func _pick_vault(f: int) -> void:
	Game.sandbox_vault_floor = f
	_reload()

func _pick_layout(k: String) -> void:
	Game.sandbox_layout = k
	_reload()

func _pick_great(k: String) -> void:
	Game.sandbox_great = k
	_reload()

func _pick_theme(i: int) -> void:
	close()
	Game.test_floor.call_deferred({}, {"sandbox_theme": i})

## A floor from the new generator with this many rooms; 0 = the old test hub.
func _pick_floor(rooms: int) -> void:
	close()
	Game.test_floor.call_deferred({}, {"sandbox_ruin": true, "ruin_rooms": rooms} if rooms > 0 else {"sandbox_ruin": false})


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
	top.add_child(_label("Developer", Game.FONT_HEAD, C_GOLD))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	# tabs: one category at a time
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	top.add_child(tabs)
	outer.add_child(_rule())
	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.clip_contents = true
	outer.add_child(body)
	for tname in _tabs():
		# each page scrolls, so long ones (Effects) don't run off the panel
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
		tb.custom_minimum_size = Vector2(68 if _tabs().size() < 6 else 52, 0)          # all of them and the title in PANEL_SIZE
		tb.toggled.connect(func(_on: bool): _show_tab(tname))
		tabs.add_child(tb)
		_tab_btns[tname] = tb
	_build_weapon()
	if Game.tree_rules:
		_build_effects()
		_build_skills()
	_build_enemies()
	_build_player()
	_build_world()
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
	foot.add_child(_button("To the hub", Game.go_hub))
	foot.add_child(_button("Close", close))


const TABS := ["Items", "Effects", "Skills", "Enemies", "Player", "World", "Compare"]

func _tabs() -> Array:
	return TABS if Game.tree_rules else TABS.filter(func(t): return not t in ["Effects", "Skills"])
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
	w.add_child(_label("Pick a slot, then its part and rarity." if Game.tree_rules else "Pick a slot, then a part.", Game.FONT_SMALL, C_DIM))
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
	_type_row = VBoxContainer.new()
	_type_row.add_theme_constant_override("separation", 4)
	w.add_child(_type_row)
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 2)
	w.add_child(rrow)
	rrow.visible = Game.tree_rules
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
	if Game.tree_rules:
		acts.add_child(_button("Re-roll this item's bonuses", _reroll))
		acts.add_child(_button("Next legendary property", _next_prop))
	acts.add_child(_button("Drop 6 random parts", _loot))
	var curses := HBoxContainer.new()
	curses.add_theme_constant_override("separation", 3)
	w.add_child(curses)
	curses.visible = Game.tree_rules
	curses.add_child(_row_label("Cursed"))
	curses.add_child(_button("Next boon", _next_boon))
	curses.add_child(_button("Next price", _next_price))
	_fill_types()


func _build_enemies() -> void:
	var r: VBoxContainer = _pages["Enemies"]
	# one row per environment, in floor order, then the bosses
	var types := GridContainer.new()
	types.columns = 3
	types.add_theme_constant_override("h_separation", 2)
	types.add_theme_constant_override("v_separation", 2)
	var bosses := HFlowContainer.new()
	for i in ENEMIES.size():
		var boss := _is_boss(i)
		var b := _chip(String(ENEMIES[i][1]).replace(" (boss)", ""), C_GOLD if boss else C_TEXT)
		b.toggled.connect(func(_on: bool): _pick_enemy(i))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]%s[/b]\n%s" % [ENEMIES[i][1], ENEMY_DESC[ENEMIES[i][0]]]))
		if boss:
			bosses.add_child(b)
		else:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			types.add_child(b)
		_enemy_btns.append(b)
	r.add_child(types)
	_row(r, "Bosses", bosses)

	var flow := _row(r, "Elite traits")
	_trait_ids = Enemy.ELITE_TRAITS.keys()
	for id in ["random"] + _trait_ids:
		var b := _chip(_trait_name(id), C_GOLD if id != "random" else C_TEXT)
		b.toggled.connect(_toggle_trait.bind(id))
		b.mouse_entered.connect(_tip_trait.bind(b, id))
		flow.add_child(b)
		_trait_btns[id] = b

	var spawn := _row(r, "Spawn")
	spawn.add_child(_button("1", _spawn.bind(1)))
	spawn.add_child(_button("3", _spawn.bind(3)))
	spawn.add_child(_button("5", _spawn.bind(5)))
	_pit_btn = _button("In the boss pit", _fight_in_pit)
	_pit_btn.mouse_entered.connect(func(): _popup.show_for(_pit_btn, "[b]In the boss pit[/b]\nTakes you to the pit with only this boss, which wakes once you reach the pit floor. The last floor's bosses wait on the island beyond the mirror."))
	spawn.add_child(_pit_btn)
	_run_btn = _button("With average gear", _fight_as_run)
	_run_btn.mouse_entered.connect(func(): _popup.show_for(_run_btn, "[b]With average gear[/b]\nThe gear, levels and matching skills an average run has by this boss, at its own floor's strength. Replaces yours. Click again for another build; retrying after death keeps it."))
	spawn.add_child(_run_btn)
	spawn.add_child(_button("Kill all", _kill_all))
	_pick_enemy(0)

	r.add_child(_rule())
	var sts := _row(r, "Statuses")
	for id in ["Burn", "Poison", "Chill", "Shock", "Siphon"]:
		var b := _button(id, _put_status.bind(id))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]%s[/b]\nPuts it on every enemy on the floor. Poison and Chill stack per press." % id))
		sts.add_child(b)


func _build_player() -> void:
	var r: VBoxContainer = _pages["Player"]
	var crow := _row(r, "Class")
	for id in ItemDB.CLASSES:
		var cdef: Dictionary = ItemDB.CLASSES[id]
		var cb := _chip(String(cdef.name), C_TEXT)
		cb.set_pressed_no_signal(Game.player_class == id)
		cb.disabled = cdef.get("locked", false)
		cb.toggled.connect(func(_on: bool): _pick_class(id))
		cb.mouse_entered.connect(func(): _popup.show_for(cb, "[b]%s[/b] (%s)\n%s\n%s\n[color=#a8a2b4]Starts this floor again as that class.[/color]" % [cdef.name, cdef.offhand, cdef.desc, cdef.passive]))
		crow.add_child(cb)

	var health := _row(r, "Health")
	_god = _chip("God mode", C_GOLD)
	_god.toggled.connect(_toggle_god)
	health.add_child(_god)
	health.add_child(_button("Full heal and flask", _heal))
	health.add_child(_button("Drop to 40%", _lower_health))

	var prog := _row(r, "Build")
	prog.add_child(_button("+1 level" if Game.tree_rules else "+1 mirror", _level_up.bind(1)))
	prog.add_child(_button("+5 levels" if Game.tree_rules else "+5 mirrors", _level_up.bind(5)))
	var bare := _button("Starting gear", func():
		close()
		Game.dev_restart.call_deferred(Game.player_class, true))
	bare.mouse_entered.connect(func(): _popup.show_for(bare, "[b]Starting gear[/b]\nStarts this floor again with what a new run has."))
	prog.add_child(bare)
	if Game.tree_rules:
		prog.add_child(_button("New skill tree", func():       # as a new run would roll it; the points come back
			Game.skill_points += Game.skills.size()
			Game.new_tree(randi())
			Game.recalc()
			_say("A new skill tree, %d points to spend. %s opens it." % [Game.skill_points, Game.key_name("skills")])))

	var purse := _row(r, "Rewards")
	purse.add_child(_button("+100 coins", _coins))
	if not Game.sandbox:                             # (the sandbox has no floor chest to earn)
		_opal = _chip("Opal chest", C_HEAD)
		_opal.toggled.connect(func(on: bool): Game.floor_hurt = not on)
		_opal.mouse_entered.connect(func(): _popup.show_for(_opal, "[b]Opal chest[/b]\nOn while you've lost no health this floor. Click to toggle."))
		purse.add_child(_opal)

	if not Game.tree_rules:
		_build_looks(r)

	r = _pages["Compare"]
	r.add_child(_label("Trial rules and how it was before. Your pick stays until you quit.", Game.FONT_SMALL, C_DIM))
	# the combo timer (MeleeCombo.running), or the rules before it: to compare
	var rules := _row(r, "Combo rules")
	var kinds: Array[Button] = []
	for opt in [["Timer", true], ["Before", false]]:
		var b := _chip(opt[0], C_TEXT)
		b.set_pressed_no_signal(Game.combo_timer == opt[1])
		b.pressed.connect(func():
			Game.combo_timer = opt[1]
			for c in kinds:
				c.set_pressed_no_signal(c == b))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]Combo rules[/b]\nTimer: hits fill it, misses don't end a combo, losing health does (not through a block). The multiplier tops out at x4 and enemies have +50% health from floor 3.\nBefore: as it was. Health changes on enemies that appear after you switch."))
		rules.add_child(b)
		kinds.append(b)

	# whether your hits hold enemies (Enemy.beat_hold), or they fight back on their own rhythm: to compare
	var en := _row(r, "Enemies")
	var moods: Array[Button] = []
	for opt in [["No holds", false], ["Holds", true]]:
		var b := _chip(opt[0], C_TEXT)
		b.set_pressed_no_signal(Game.enemy_holds == opt[1])
		b.pressed.connect(func():
			Game.enemy_holds = opt[1]
			for c in moods:
				c.set_pressed_no_signal(c == b))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]Enemies[/b]\nNo holds: your hits don't delay their attacks, only slow their feet. Groups take turns, with a breather after 3 attacks.\nHolds: as it was. A few hits in a row keep an enemy from attacking."))
		en.add_child(b)
		moods.append(b)

	# the wind that leads to the nearest enemies between fights (GuideWind)
	var air := _row(r, "Wind")
	var airs: Array[Button] = []
	for opt in [["On", true], ["Off", false]]:
		var b := _chip(opt[0], C_TEXT)
		b.set_pressed_no_signal(Game.guide_wind == opt[1])
		b.pressed.connect(func():
			Game.guide_wind = opt[1]
			for c in airs:
				c.set_pressed_no_signal(c == b))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]Wind[/b]\nWhile you hold a combo, between fights, a soft wind blows the shortest way to the nearest enemies."))
		air.add_child(b)
		airs.append(b)

	# the animation rework (HandMotion: hands that trail your moves; HitFlinch: enemies flinch where hit): to compare
	var hm := _row(r, "Animation")
	var hands: Array[Button] = []
	for opt in [["Rework", true], ["Before", false]]:
		var b := _chip(opt[0], C_TEXT)
		b.set_pressed_no_signal(HandMotion.on == opt[1])
		b.pressed.connect(func():
			HandMotion.on = opt[1]
			HitFlinch.on = opt[1]
			for c in hands:
				c.set_pressed_no_signal(c == b))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]Animation[/b]\nRework: your hands trail a turn, dip as you land and pull back in a dash. Enemies flinch where you hit them and reel when staggered.\nBefore: as it was."))
		hm.add_child(b)
		hands.append(b)

	# what a Flawless hit takes (MeleeCombo._judge): to compare
	var fl := _row(r, "Flawless")
	var ways: Array[Button] = []
	for opt in [["Timing + spacing", true], ["Spacing", false]]:
		var b := _chip(opt[0], C_TEXT)
		b.set_pressed_no_signal(Game.flawless_timing == opt[1])
		b.pressed.connect(func():
			Game.flawless_timing = opt[1]
			for c in ways:
				c.set_pressed_no_signal(c == b))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]Flawless[/b]\nTiming + spacing: click right as the ring meets the circle, at a good distance. Its own soft note climbs with each one this combo, with opal on the blade, and each makes the combo timer 1 s longer (up to 5 s). A last-moment dodge or a perfect block gives a Flawless counter.\nSpacing: as it was."))
		fl.add_child(b)
		ways.append(b)

	# what the big moment is (KillBlows): to compare. Gear and skill texts only describe killing blows
	var big := _row(r, "Big moment")
	var bigs: Array[Button] = []
	for opt in [["Killing blows", true], ["Finishers", false]]:
		var b := _chip(opt[0], C_TEXT)
		b.set_pressed_no_signal(Game.kill_blows == opt[1])
		b.pressed.connect(func():
			Game.kill_blows = opt[1]
			for c in bigs:
				c.set_pressed_no_signal(c == b))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]Big moment[/b]\nKilling blows: a weapon hit that kills sets off gear and skills, never on bosses. All timed hits deal a bit more.\nFinishers: as it was, on the last swing of a loop. Texts still describe killing blows."))
		big.add_child(b)
		bigs.append(b)

	# the music (MusicDirector), the classic combo beat (ComboGroove), or neither: the floor's own ambience
	var music := _row(r, "Music")
	var chips: Array[Button] = []
	for opt in [["Music", true, true], ["Combo beat", false, true], ["Ambience only", false, false]]:
		var b := _chip(opt[0], C_TEXT)
		b.set_pressed_no_signal(Game.music_v2 == opt[1] and (Game.music_v2 or Game.combo_groove == opt[2]))
		b.pressed.connect(func():
			Game.music_v2 = opt[1]
			Game.combo_groove = opt[2]
			Sfx.switch_music()
			for c in chips:
				c.set_pressed_no_signal(c == b))
		music.add_child(b)
		chips.append(b)


func _refresh_player() -> void:
	_god.set_pressed_no_signal(Game.god)
	if _opal:
		_opal.set_pressed_no_signal(Game.opal_on())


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
	var go := _row(r, "Go to")
	if Game.sandbox:
		go.add_child(_button("Back to floor %d" % Game.floor_num, func():
			close()
			Game.leave_test.call_deferred()))
	var tf := _button("New test floor" if Game.sandbox else "Test floor", _reload)
	tf.mouse_entered.connect(func(): _popup.show_for(tf, "[b]Test floor[/b]\nNo goal or clock, a few enemies and an empty boss pit. Your gear comes along."))
	go.add_child(tf)
	go.add_child(_button("Movement range", _go.bind("sandbox_movement_range", [], {"range": true})))
	go.add_child(_button("Boss pit", func():
		close()
		get_tree().call_group("Dungeon", "sandbox_boss_pit", "")))
	for biome: String in TestRooms.SETS:
		var tr := _row(r, biome.capitalize() + " rooms")
		for i in TestRooms.SETS[biome].size():
			var rb := _button(TestRooms.SETS[biome][i].name, _go.bind("sandbox_test_room", [i, biome], {"room": i, "biome": biome}))
			tr.add_child(rb)
	var fr := _row(r, "In that room")
	var fb := _button("Put a fight in this room", func():
		close()
		get_tree().call_group("Dungeon", "sandbox_test_fight"))
	fb.mouse_entered.connect(func(): _popup.show_for(fb, "[b]Put a fight in this room[/b]\nThe biome's enemies, in a room above. Press again to restart."))
	fr.add_child(fb)

	r.add_child(_rule())
	r.add_child(_label("These build a new test floor.", Game.FONT_SMALL, C_DIM))
	var tflow := _row(r, "Theme")
	for i in LevelTheme.THEMES.size():
		var t: Dictionary = LevelTheme.THEMES[i]
		var b := _chip(String(t.id).capitalize(), C_TEXT)
		b.set_pressed_no_signal(Game.sandbox and i == Game.sandbox_theme)
		b.toggled.connect(func(_on: bool): _pick_theme(i))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]%s[/b]\nThis floor's textures, lighting, props and wall details." % t.name))
		tflow.add_child(b)

	var nflow := _row(r, "Floor")
	for opt in [["4 rooms", 4], ["6 rooms", 6], ["7 rooms", 7], ["Old test hub", 0]]:
		var nb := _chip(opt[0], C_TEXT)
		nb.set_pressed_no_signal(Game.sandbox and opt[1] == (Game.ruin_rooms if Game.sandbox_ruin else 0))
		nb.toggled.connect(func(_on: bool): _pick_floor(opt[1]))
		if opt[1] == 0:
			nb.mouse_entered.connect(func(): _popup.show_for(nb, "[b]Old test hub[/b]\nOld grid rooms that runs no longer use: room types, great rooms and the vault jump puzzle. Choices show here once you're in it."))
		nflow.add_child(nb)
	if Game.sandbox and not Game.sandbox_ruin:
		_build_old_hub(r)


## The old grid generator's choices: only shown in the old test hub, since the new generator ignores them.
func _build_old_hub(r: VBoxContainer) -> void:
	r.add_child(_rule())
	r.add_child(_label("Old test hub", Game.FONT_SMALL, C_DIM))
	var lflow := _row(r, "Room type")
	for k in [""] + RoomLayout.KINDS:
		var nm: String = "Mix" if k == "" else String(RoomLayout.NAMES[k])
		var lb := _chip(nm, C_TEXT)
		lb.set_pressed_no_signal(k == Game.sandbox_layout)
		lb.toggled.connect(func(_on: bool): _pick_layout(k))
		lb.mouse_entered.connect(func(): _popup.show_for(lb, "[b]%s[/b]\n%s" % [nm, "Each test room a different room type." if k == "" else "Every test room as this type, if it fits there. Some need big rooms, and Floating Islands and Broken Bridge need depth 2 or more."]))
		lflow.add_child(lb)
	var gflow := _row(r, "Great room")
	for k in [""] + RoomLayout.GREAT_KINDS + ["vertical_shaft"]:
		var gn: String = "Off" if k == "" else String(RoomLayout.NAMES[k])
		var gb := _chip(gn, C_TEXT)
		gb.set_pressed_no_signal(k == Game.sandbox_great)
		gb.toggled.connect(func(_on: bool): _pick_great(k))
		gb.mouse_entered.connect(func(): _popup.show_for(gb, "[b]%s[/b]\n%s" % [gn, "The usual test hub." if k == "" else "Walk east into a great room of this type, with its shard trail, high cache and ambush."]))
		gflow.add_child(gb)
	var vflow := _row(r, "Depth")
	for f in range(1, LevelTheme.ROUTE_FLOORS + 1):
		var vb := _chip(str(f), C_TEXT)
		vb.set_pressed_no_signal(f == Game.sandbox_vault_floor)
		vb.toggled.connect(func(_on: bool): _pick_vault(f))
		vb.mouse_entered.connect(func(): _popup.show_for(vb, "[b]Floor %d[/b]\nThe north room becomes this floor's vault jump puzzle, and the test rooms are built this deep." % f))
		vflow.add_child(vb)


# ---- effects: legendary properties, infusions and amplifiers without gear (Drayton, Dec 15 2026) ----

func _build_effects() -> void:
	var r: VBoxContainer = _pages["Effects"]
	var intro := _label("Item effects without the gear, added to yours until cleared. Gems are on the Items tab.", Game.FONT_SMALL, C_DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(10, 0)
	r.add_child(intro)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 3)
	r.add_child(top)
	var chips: Array = []
	var look_chips := {}
	top.add_child(_button("Clear all effects", func():
		Game.dev_effects = {"props": {}, "affix": {}}
		Game.dev_reflections.clear()
		Game.dev_looks.clear()
		Game.dev_off_looks.clear()
		for at: Array in look_chips:
			look_chips[at].text = _look_text(at[1], {})
		for c in chips:
			(c as Button).set_pressed_no_signal(false)
		Game.recalc()
		Game.inventory_changed.emit()
		_say("All test effects off.")))
	var glass := Color(0.72, 0.88, 1.0)
	r.add_child(_label("Reflections (test)", Game.FONT_BODY, glass))
	var refl := HFlowContainer.new()
	refl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refl.add_theme_constant_override("h_separation", 2)
	refl.add_theme_constant_override("v_separation", 2)
	r.add_child(refl)
	for id: String in Reflections.LIST:
		var d: Dictionary = Reflections.LIST[id]
		var b := _chip(d.name, glass)
		b.set_pressed_no_signal(Game.dev_reflections.has(id))
		b.mouse_entered.connect(func(): _popup.show_for(b, "[b]%s[/b]\n%s" % [d.name, d.text], glass))
		b.toggled.connect(func(on: bool):
			if on:
				Game.dev_reflections[id] = true
			else:
				Game.dev_reflections.erase(id)
			_say("%s %s." % [d.name, "on" if on else "off"]))
		refl.add_child(b)
		chips.append(b)
	look_chips.merge(_build_looks(r))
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
		var ids: Array = ItemDB.AFFIX_THEMES.keys().filter(func(i): return ItemDB.AFFIX_THEMES[i][0] == th and ItemDB.gem_of(i) == "")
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


## How the weapon and the off-hand look with more of a status on your gear (Drayton, Dec 23 2026). Returns its chips.
func _build_looks(r: VBoxContainer) -> Dictionary:
	var look_chips := {}
	for hand: Array in [["Weapon look", "dev_looks"], ["Offhand look", "dev_off_looks"]]:
		var looks := _row(r, hand[0])
		for st in ItemDB.THEME_ORDER:
			var b := _button(_look_text(st, Game.get(hand[1])), func():
				var on: Dictionary = Game.get(hand[1])
				on[st] = posmod(int(on.get(st, 0)) + 1, LOOK_PIPS + 1)
				if on[st] == 0:
					on.erase(st)
				look_chips[[hand[0], st]].text = _look_text(st, on)
				Game.stats_changed.emit())
			b.mouse_entered.connect(func(): _popup.show_for(b, "[b]%s[/b]\nLook only: +1 of the status per click, as the inventory counts it. The 2 strongest show." % hand[0], ItemDB.theme_color(st)))
			looks.add_child(b)
			look_chips[[hand[0], st]] = b
	return look_chips


## Every notable and keystone that does something of its own, switched on without learning it (Drayton, Dec 23 2026: to see
## what each looks like). Its small bonuses, if it has any, come only with the real node.
func _build_skills() -> void:
	var r: VBoxContainer = _pages["Skills"]
	var intro := _label("Skills without learning them, on until cleared. Class skills need that class.", Game.FONT_SMALL, C_DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(10, 0)
	r.add_child(intro)
	var chips: Array = []
	var top := HBoxContainer.new()
	r.add_child(top)
	top.add_child(_button("Clear all skills", func():
		Game.dev_perks.clear()
		for c in chips:
			(c as Button).set_pressed_no_signal(false)
		Game.recalc()
		_say("All test skills off.")))
	var T: Script = Game.tree.get_script()
	var groups: Array = []                         # [title, colour, skills]
	for st: String in T.STATUS:
		groups.append([T.REGION_NAMES[st], T.COLORS[st], T.STATUS[st].notables + T.STATUS[st].keys])
	groups.append(["Fusions", T.COLORS.fusion, T.FUSIONS.values()])
	for mv: String in T.MOVES:
		groups.append([T.MOVES[mv].name, T.COLORS.move, T.MOVES[mv].notables + T.MOVES[mv].keys])
	groups.append(["Combo", T.COLORS.combo, T.COMBO_NOTABLES + [T.COMBO_KEY]])
	for cls: String in T.CLASSES:
		groups.append([T.CLASSES[cls].name, T.COLORS["class"], T.CLASSES[cls].notables + T.CLASSES[cls].keys])
	groups.append(["Wildcards", T.COLORS.wild, T.WILDCARDS])
	for g: Array in groups:
		r.add_child(_label(g[0], Game.FONT_BODY, g[1]))
		var row := HFlowContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("h_separation", 2)
		row.add_theme_constant_override("v_separation", 2)
		r.add_child(row)
		for sk: Array in g[2]:
			if String(sk[1]) == "":
				continue                           # a plain bonus
			var id: String = T.perk_id(sk[0])
			var b := _chip(sk[0], g[1])
			b.set_pressed_no_signal(Game.dev_perks.has(id))
			b.mouse_entered.connect(func(): _popup.show_for(b, "[b]%s[/b]\n%s" % [sk[0], sk[1]], g[1]))
			b.toggled.connect(func(on: bool):
				if on:
					Game.dev_perks[id] = true
				else:
					Game.dev_perks.erase(id)
				Game.recalc()
				_say("%s %s." % [sk[0], "on" if on else "off"]))
			row.add_child(b)
			chips.append(b)


const LOOK_PIPS := 5               # full strength (WeaponLooks.FULL)
func _look_text(st: String, on: Dictionary) -> String:
	return "%s %d" % [ItemDB.THEMES[st].name, int(on.get(st, 0))]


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
	l.custom_minimum_size = Vector2(54, 14)          # a chip's height, so it lines up with the first line of chips
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return l

## A labelled line of controls that wraps; returns the box to add them to.
func _row(page: VBoxContainer, text: String, flow: HFlowContainer = null) -> HFlowContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 2)
	page.add_child(line)
	line.add_child(_row_label(text))
	if flow == null:
		flow = HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 2)
	flow.add_theme_constant_override("v_separation", 2)
	line.add_child(flow)
	return flow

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
	b.expand_icon = true
	if type == "":
		b.text = "-"
		b.add_theme_color_override("font_color", C_DIM)
	else:
		b.icon = ItemDB.icon({"kind": kind, "type": type})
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
