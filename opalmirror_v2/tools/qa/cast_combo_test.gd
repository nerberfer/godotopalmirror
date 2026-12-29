extends SceneTree
## Arcanist staff routes, spell countdowns, combo continuity and cast input.
var _frame := 0
var _failed := false
var _first_input_cast: Node

func _check(label: String, ok: bool) -> void:
	print("CAST ", "PASS " if ok else "FAIL ", label)
	_failed = _failed or not ok

func _last_bolt(parent: Node, kind: String):
	var bolt: Node
	for child in parent.get_children():
		if child.get("kind") == kind and child.get("spell_string") != null:
			bolt = child
	return bolt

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
	_check("equipped Ward and Blink sit in their assigned movement routes",
			p._staff_spell("jump").kind == "ward" and p._staff_spell("slide").kind == "blink"
			and "blink" in game.stats.spells and "ward" in game.stats.spells)
	_check("without a movement the staff casts Arcane Bolt, whatever is equipped", p._staff_spell("").kind == "arcane")
	_check("no spell switching keys are left", not InputMap.has_action("spell_next") and not InputMap.has_action("spell_prev"))
	game.unequip("scroll2")
	game.unequip("scroll3")
	game.equipped.scroll3 = frost
	game.recalc()
	_check("unequipping Ward and Blink removes them from the staff",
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
		_check(slot + " selects its socket's spell",
				m.primed_spell_slot() == slot and p._staff_spell(slot).kind == expected[slot])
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

	var test_origin: Vector3 = p.global_position
	p.global_position += Vector3.UP * 100.0
	for scroll in [ward, blink]:
		game.equipped.scroll2 = scroll
		game.recalc()
		m.cancel()
		m.movement("jump")
		var route_spell: Dictionary = p._staff_spell(m.staff_spell_route())
		var cast: bool = spells.cast(p, route_spell.kind, route_spell.mult)
		_check(scroll.type + " spends the movement spell opening without adding a damage link",
				cast and route_spell.kind == scroll.type and m.primed_spell_slot().is_empty()
				and m._spell_ctx == scroll.type and m.ring_state().mode == "armed" and m.streak == 0)
		m.press()
		_check(scroll.type + " primes a lunging weapon strike", m._ctx == scroll.type and m._surge_dist > 0.0)
	m.cancel()
	spells.cast(p, "ward", 1.0)
	m._physics_process(0.2)
	var before_fizzle: float = m._spell_time
	var fizzled: bool = not spells.cast(p, "spark", 1.0)
	_check("a cast without a target leaves the existing countdown alone",
			fizzled and is_equal_approx(m._spell_time, before_fizzle))
	p.global_position = test_origin

	var vault = load("res://scripts/World/jump_puzzle.gd").new()
	vault.cls = "arcanist"
	vault.floor_n = 5
	_check("vault does not require Blink before the scroll is available", "grate" not in vault._deck())
	vault._has_blink = true
	_check("vault can still use a grate once Blink is available", "grate" in vault._deck())

	_on_weapon_beat(m)
	_check("a cast on the weapon cue is Arcane Bolt", p._staff_spell(m.staff_spell_route()).kind == "arcane")
	m._spell_socket = "dash"
	_check("...even with a scroll cast earlier in the string", p._staff_spell(m.staff_spell_route()).kind == "arcane")
	spells.cast(p, "arcane", 1.0)
	_check("...and so is its repeat", p._staff_spell(m.staff_spell_route()).kind == "arcane")
	m.cancel()
	for on_beat in [true, false]:
		if on_beat:
			_on_weapon_beat(m)
		m.movement("dash")
		m._last_move = "dash"
		m._last_move_ago = 0.05
		var dodged: bool = m.try_dodge(["dash"])
		_check("a dash that dodges still picks its scroll (on the beat: %s)" % on_beat,
				dodged and m.counter_ready() and p._staff_spell(m.staff_spell_route()).kind == "firebolt")
		spells.cast(p, "firebolt", 1.0)
		_check("...casting it leaves the counter for the weapon and is no longer a fresh movement",
				m.counter_ready() and m.primed_spell_slot().is_empty() and m.staff_spell_route() == "dash")
		m.cancel()
	var neutral: bool = spells.cast(p, "arcane", 1.0)
	var open_ring: Dictionary = m.ring_state()
	_check("successful neutral cast opens the spell countdown immediately, in spell colour",
			neutral and open_ring.mode == "armed" and is_equal_approx(open_ring.k, 1.0)
			and open_ring.get("spell", false) and m.step_i == -1 and m.streak == 0)
	var neutral_string: int = m._string_serial
	m._physics_process(0.4)
	_check("countdown shrinks before the projectile resolves", m.ring_state().k < 1.0)
	var retimed: bool = spells.cast(p, "arcane", 1.0)
	_check("another cast refreshes the countdown without adding a step",
			retimed and is_equal_approx(m.ring_state().k, 1.0) and m.step_i == -1
			and m.streak == 0 and m._string_serial == neutral_string)
	m.press()
	_check("the first weapon swing uses step one",
			m.step_i == 0 and not m._perfect and m._spell_time == 0.0 and m._string_serial == neutral_string)

	_on_weapon_beat(m)
	m.movement("dash")
	var hud = get_first_node_in_group("HUD")
	p._update_staff(0.0)
	_check("a movement prime keeps its scroll without previewing the name",
			not hud._primed_spell_label.visible and m.primed_spell_slot() != "")
	var kind: String = p._staff_spell(m.staff_spell_route()).kind
	var fired: bool = spells.cast(p, kind, 1.0)
	var bolt = _last_bolt(p.get_parent(), "firebolt")
	_check("socket cast spends the movement prime and opens its own countdown",
			fired and bolt != null and not m.armed and m.primed_spell_slot().is_empty()
			and m.ring_state().mode == "armed" and m.staff_spell_route() == "dash")
	p._update_staff(0.0)
	m._physics_process(0.1)
	var ring_before_hit: float = m.ring_state().k
	target.health_component.clear_invuln()
	if bolt != null:
		bolt._on_body_entered(target)
	_check("spell damage scores without changing the streak, weapon step or timer",
			m.string_damage > 0.0 and m.streak == 2 and m.step_i == 0 and m._string_hits == 1
			and is_equal_approx(m.ring_state().k, ring_before_hit))
	m.movement("slide")
	_check("another move selects its socket during the countdown",
			m.staff_spell_route() == "slide" and p._staff_spell(m.staff_spell_route()).kind == "frost")
	var slid: bool = spells.cast(p, "frost", 1.0)
	_check("the new spell refreshes the ring and preserves the string",
			slid and is_equal_approx(m.ring_state().k, 1.0) and m.streak == 2
			and m.step_i == 0 and m.staff_spell_route() == "slide")
	m.press()
	_check("attack in the countdown continues the weapon string",
			m.step_i == 1 and m._perfect and m.streak == 3 and m._spell_time == 0.0)

	_on_weapon_beat(m)
	m.movement("dash")
	spells.cast(p, "firebolt", 1.0)
	var old_string: int = m._string_serial
	m._physics_process(1.0)
	_check("countdown expiry drops the window", m.ring_state().mode.is_empty())
	spells.cast(p, "arcane", 1.0)
	var score: float = m.string_damage
	m.spell_landed(old_string, 10.0)
	_check("after expiry, cast opens a fresh string and ignores old projectile score",
			m.step_i == -1 and m.streak == 0 and m.staff_spell_route().is_empty() and m.string_damage == score)
	m.cancel()
	_check("cancel clears the spell countdown", m.ring_state().mode.is_empty())

	_on_weapon_beat(m)
	m.step_i = m._chain().size() - 1
	m.phase = "ret"
	m._t = 0.0
	spells.cast(p, "ward", 1.0)
	m.press()
	_check("cast cannot skip finisher recovery", m.phase == "ret" and m._spell_swing_queued)
	m._finish(false)
	_check("after the finisher, the queued attack starts a fresh weapon string",
			m.step_i == 0 and not m._perfect and m._ctx == "ward")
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
		p.spell_charges = 2
		p._spell_reload = 0.0
		Input.action_press("block")
	elif _frame == 75:
		Input.action_release("block")
		var p = get_first_node_in_group("Player")
		_first_input_cast = _last_bolt(p.get_parent(), "firebolt")
		_check("staff input casts its movement scroll, opens the ring and pays one charge",
				_first_input_cast != null and p.spell_charges == 1 and p.melee._spell_time > 0.0)
		var hud = get_first_node_in_group("HUD")
		_check("the movement-primed cast flashes its spell name as it fires",
				hud._primed_spell_label.visible and hud._primed_spell_label.text == "Firebolt")
	elif _frame == 80:
		get_first_node_in_group("HUD")._primed_spell_t = 0.5      # a re-flash would reset it to SPELL_FLASH
		Input.action_press("block")
	elif _frame == 85:
		Input.action_release("block")
		var p = get_first_node_in_group("Player")
		var repeat = _last_bolt(p.get_parent(), "firebolt")
		_check("a repeat cast from the remembered socket doesn't flash the name again",
				get_first_node_in_group("HUD")._primed_spell_t < 0.5)
		_check("staff input repeats the scroll before impact and spends the second charge",
				repeat != null and repeat != _first_input_cast and p.spell_charges == 0
				and p.melee._spell_time > 0.0 and p.melee.streak == 0)
		quit(1 if _failed else 0)
	elif _frame > 200:
		quit(1)
	return false
