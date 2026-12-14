extends SceneTree
## Arcanist staff routes, movement timing, spell impact and the normal cast.
var _frame := 0
var _failed := false
var _first_input_cast := 0

func _check(label: String, ok: bool) -> void:
	print("CAST ", "PASS " if ok else "FAIL ", label)
	_failed = _failed or not ok

func _bolt_for(parent: Node, id: int):
	for child in parent.get_children():
		if child.get("kind") in ["arcane", "firebolt", "frost"] and child.get("spell_link") == id:
			return child
	return null

func _on_weapon_beat(m) -> void:
	m.cancel()
	m.press()
	m.phase = "follow"
	m._clock = m._wind_len + float(m._step.active)
	m._contact = m._clock
	m._step_hit = true
	m._string_hits = 1
	m.streak = 2

func _test(game, p) -> void:
	var m = p.melee
	var spells = load("res://scripts/Player/spells.gd")
	game.style_unlocks = 0
	var items = load("res://scripts/Items/item_db.gd")
	var physical: Dictionary = game.stats.movement_spells
	_check("all three empty sockets cast Arcane Bolt at the start",
			physical.dash.kind == "arcane" and physical.jump.kind == "arcane" and physical.slide.kind == "arcane")
	_check("Arcane Bolt is the only inherent staff spell", game.stats.spells == ["arcane"])
	var fire: Dictionary = items.make_item("scroll", "firebolt", 0, 1)
	var frost: Dictionary = items.make_item("scroll", "frost", 0, 1)
	var ward: Dictionary = items.make_item("scroll", "ward", 0, 1)
	game.bag[0] = fire
	game.bag[1] = frost
	var blink: Dictionary = items.make_item("scroll", "blink", 0, 1)
	game.bag[2] = ward
	game.bag[3] = blink
	game.equip_from_bag(0, "scroll1")
	game.equip_from_bag(1, "scroll3")
	for slot in items.MOVEMENT_SCROLL_SLOTS.values():
		_check(slot + " accepts Ward and Blink", items.slot_accepts(slot, ward) and items.slot_accepts(slot, blink))
	game.equip_from_bag(2, "scroll2")
	game.equip_from_bag(3, "scroll3")
	_check("equipped Ward and Blink appear on the wheel and in their assigned movement routes",
			p._staff_spell("jump").kind == "ward" and p._staff_spell("slide").kind == "blink"
			and "blink" in game.stats.spells and "ward" in game.stats.spells)
	p.spell_idx = game.stats.spells.find("blink")
	_check("neutral cast can select equipped Blink", p._staff_spell("").kind == "blink")
	game.unequip("scroll2")
	game.unequip("scroll3")
	game.equipped.scroll3 = frost
	game.recalc()
	_check("unequipping Ward and Blink removes them from the wheel",
			"ward" not in game.stats.spells and "blink" not in game.stats.spells)
	var ui = load("res://scripts/UI/inventory_ui.gd").new()
	root.add_child(ui)
	_check("inventory has named sockets instead of assignment menus",
			ui._equip.has("scroll1") and ui._equip.has("scroll2") and ui._equip.has("scroll3") and not ui._equip.has("scroll_utility")
			and items.SLOT_DEFS.scroll1.label == "Dash" and items.SLOT_DEFS.scroll2.label == "Jump"
			and items.SLOT_DEFS.scroll3.label == "Slide")
	_check("all staff types get a 15 percent common socket bonus",
			is_equal_approx(items.staff_socket_bonus(items.make_item("staff", "crystal", 0, 1)), 0.15)
			and is_equal_approx(items.staff_socket_bonus(items.make_item("staff", "bone", 0, 1)), 0.15))
	var staff = game.equipped.staff
	game.equipped.staff = items.make_item("staff", "ash", 2, 1)
	game.recalc()
	_check("Rare Ashwood boosts only Dash, independently of base staff power",
			is_equal_approx(game.stats.movement_spells.dash.mult, items.scroll_mult(fire) * 1.2)
			and is_equal_approx(game.stats.movement_spells.slide.mult, items.scroll_mult(frost)))
	game.equipped.staff = items.make_item("staff", "crystal", 4, 1)
	game.recalc()
	_check("Legendary Crystal boosts even an empty Jump socket",
			is_equal_approx(game.stats.movement_spells.jump.mult, 1.25)
			and is_equal_approx(game.stats.movement_spells.dash.mult, items.scroll_mult(fire)))
	game.equipped.staff = staff
	game.recalc()
	var expected := {"dash": "firebolt", "jump": "arcane", "slide": "frost"}
	for slot in expected:
		m.cancel()
		m.movement(slot)
		_check(slot + " selects its spell before movement strike unlock",
				m.primed_spell_slot() == slot and m._armed_ctx == "" and p._staff_spell(slot).kind == expected[slot])
	m.cancel()
	var removed: bool = game.unequip("scroll3")
	_check("taking off a scroll restores Arcane Bolt in that socket",
			removed and game.stats.movement_spells.slide.kind == "arcane")
	game.equipped.scroll3 = frost
	game.recalc()

	var target = load("res://scenes/enemies/dune_burrower.tscn").instantiate()
	p.get_parent().add_child(target)
	target.health_component.set_max(10000.0, 10000.0)
	game.stats.crit = 0.0
	var arcanist: Dictionary = p.deal_melee_hit(target, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "")
	game.player_class = "guardian"
	var full: Dictionary = p.deal_melee_hit(target, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "")
	game.player_class = "arcanist"
	_check("weapon damage is still 80 percent", is_equal_approx(float(arcanist.damage), float(full.damage) * 0.8))

	for scroll in [ward, blink]:
		game.equipped.scroll2 = scroll
		game.recalc()
		m.cancel()
		m.movement("jump")
		var route_spell: Dictionary = p._staff_spell(m.staff_spell_route())
		var cast: bool = spells.cast(p, route_spell.kind, route_spell.mult)
		_check(scroll.type + " spends the movement spell opening without adding a damage link",
				cast and route_spell.kind == scroll.type and m.primed_spell_slot().is_empty()
				and m._armed_ctx == scroll.type and m._spell_pending == 0)
		m.press()
		_check(scroll.type + " primes a lunging weapon strike", m._ctx == scroll.type and m._surge_dist > 0.0)

	var vault = load("res://scripts/World/jump_puzzle.gd").new()
	vault.cls = "arcanist"
	vault.floor_n = 5
	_check("vault does not require Blink before the scroll is available", "grate" not in vault._deck())
	vault._has_blink = true
	_check("vault can still use a grate once Blink is available", "grate" in vault._deck())

	m.cancel()
	_on_weapon_beat(m)
	var route: String = m.staff_spell_route()
	var timed_id: int = m.begin_spell_link()
	_check("before choosing a socket, the weapon beat defaults to Arcane Bolt",
			route == "arcane" and p._staff_spell(route).kind == "arcane" and timed_id > 0)
	m.cancel()
	_check("neutral cast cannot open a string", m.begin_spell_link() == 0)
	m.movement("dash")
	var hud = get_first_node_in_group("HUD")
	p._update_staff(0.0)
	_check("movement prime shows its spell next to the reticle",
			hud._primed_spell_label.visible and hud._primed_spell_label.text == "Firebolt")
	var kind: String = p._staff_spell(m.staff_spell_route()).kind
	var fired: bool = spells.cast(p, kind, 1.0)
	var id: int = m._spell_pending
	var bolt = _bolt_for(p.get_parent(), id)
	_check("socket cast immediately spends the movement opening",
			fired and bolt != null and bolt.kind == "firebolt" and id != 0 and not m.armed)
	m._physics_process(1.0)
	target.health_component._invuln = 0.0
	if bolt != null:
		bolt._on_body_entered(target)
	_check("impact opens the string and remembers Dash without consuming a weapon step",
			m._spell_links == 1 and m.step_i == -1 and m._spell_cue > 0.0 and m.streak == 1
			and m.staff_spell_route() == "dash" and p._staff_spell(m.staff_spell_route()).kind == "firebolt")
	p._update_staff(0.0)
	_check("repeat timing cue leaves the reticle spell name hidden", not hud._primed_spell_label.visible)
	m._spell_cue = 0.0
	var repeat: int = m.begin_spell_link()
	m.spell_landed(repeat, "firebolt", 2.0)
	_check("on-beat cast repeats the socket without another move",
			repeat > 0 and m._spell_links == 2 and m.streak == 2 and m.staff_spell_route() == "dash")
	m._spell_cue = 0.0
	m.movement("slide")
	_check("a new movement overrides the old socket",
			m.staff_spell_route() == "slide" and p._staff_spell(m.staff_spell_route()).kind == "frost")
	var next: int = m.begin_spell_link(3)
	m.spell_source_finished(next)
	m.spell_landed(next, "frost", 2.0)
	m.spell_landed(next, "frost", 1.0)
	_check("volley adds one link and remembers Slide",
			next > 0 and m._spell_links == 3 and m.step_i == -1 and m.streak == 3 and m.staff_spell_route() == "slide")
	m._spell_cue = 0.0
	m.press()
	_check("the next weapon attack uses step one and continues the string",
			m.step_i == 0 and m._perfect and m._spell_links == 3 and m.streak == 4)
	m.phase = "follow"
	m._clock = m._wind_len + float(m._step.active)
	m._step_hit = true
	_check("socket choice carries through a weapon hit", m.staff_spell_route() == "slide")
	_on_weapon_beat(m)
	m.movement("slide")
	var miss: int = m.begin_spell_link()
	m.spell_source_finished(miss)
	_check("missed movement spell does not restore a spent prime",
			miss > 0 and not m.armed and m._spell_cue == -INF and m._spell_pending == 0)
	_on_weapon_beat(m)
	var cue: float = m._clock
	m._clock = cue - 0.65 * m._speed
	_check("very early repeat still costs the chance to extend",
			m.begin_spell_link() == 0 and m._missed)
	_on_weapon_beat(m)
	m._clock += 0.35 * m._speed
	var late: int = m.begin_spell_link()
	m.spell_landed(late, "arcane", 2.0)
	var waiting: bool = m._spell_pending == late and m._spell_links == 0
	m.phase = "hold"
	m._tick_spell_restart(0.2)
	_check("late spell waits for recovery and starts a fresh string",
			late > 0 and waiting and m._spell_links == 1 and m.streak == 1 and m.step_i == -1)
	m.cancel()
	m.movement("dash")
	var old_slot: int = m.begin_spell_link()
	m.spell_landed(old_slot, "firebolt", 2.0)
	m._spell_cue = 0.23
	var restart: int = m.begin_spell_link()
	m.spell_landed(restart, "firebolt", 2.0)
	m._tick_spell_restart(0.6)
	_check("a fresh string forgets the previous socket", m.staff_spell_route() == "arcane" and m.streak == 1)
	ui.queue_free()

func _physics_process(_delta: float) -> bool:
	_frame += 1
	var game = root.get_node_or_null("Game")
	if _frame == 3:
		game.player_class = "arcanist"
		game.start_sandbox()
	elif _frame == 60:
		_test(game, get_first_node_in_group("Player"))
	elif _frame == 70:
		var p = get_first_node_in_group("Player")
		p.set_physics_process(false)
		p.global_position += Vector3.UP * 100.0
		p.melee.cancel()
		p.melee.movement("dash")
		p.spell_idx = game.stats.spells.find("blink")
		p.spell_charges = 2
		p._spell_reload = 0.0
		Input.action_press("block")
	elif _frame == 75:
		Input.action_release("block")
		var p = get_first_node_in_group("Player")
		var routed = _bolt_for(p.get_parent(), p.melee._spell_pending)
		_check("staff input casts the slot instead of the selected Blink and pays one charge",
				routed != null and routed.kind == "firebolt" and p.spell_charges == 1 and p.melee._spell_pending > 0)
		_first_input_cast = p.melee._spell_pending
		p.melee.spell_landed(_first_input_cast, "firebolt", 2.0)
	elif _frame == 80:
		var p = get_first_node_in_group("Player")
		p.melee._spell_cue = 0.05
		Input.action_press("block")
	elif _frame == 85:
		Input.action_release("block")
		var p = get_first_node_in_group("Player")
		var id: int = p.melee._spell_pending
		var repeat = _bolt_for(p.get_parent(), id)
		_check("next real cast on the cue repeats Firebolt with one charge",
				id > 0 and id != _first_input_cast and repeat != null and repeat.kind == "firebolt" and p.spell_charges == 0)
		quit(1 if _failed else 0)
	elif _frame > 200:
		quit(1)
	return false
