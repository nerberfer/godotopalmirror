extends SceneTree
## Arcanist staff routes, movement timing, spell impact and the normal cast.
var _frame := 0
var _failed := false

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
	_check("new run starts with three Arcane Bolt assignments",
			game.movement_spells == {"dash": "arcane", "jump": "arcane", "slide": "arcane"})
	game.stats.spells = ["arcane", "blink", "ward", "firebolt", "frost", "firebolt"]
	game.stats.spell_mults = [1.0, 1.0, 1.0, 0.8, 1.0, 1.3]
	game.assign_movement_spell("dash", "firebolt")
	game.assign_movement_spell("slide", "frost")
	game.assign_movement_spell("jump", "ward")
	_check("utility cannot be assigned and stronger matching scroll is used",
			game.movement_spells.jump == "arcane" and game.movement_spell_index("dash") == 5)
	var ui = load("res://scripts/UI/inventory_ui.gd").new()
	root.add_child(ui)
	ui._refresh_movement_spells()
	var picker: OptionButton = ui._movement_spells.jump
	_check("inventory has three slots with equipped damage spells only",
			ui._movement_spells.size() == 3 and picker.item_count == 3 and picker.get_item_metadata(0) == "arcane")
	picker.select(1)
	picker.item_selected.emit(1)
	_check("inventory selection updates the jump assignment", game.movement_spells.jump == "firebolt")
	game.assign_movement_spell("jump", "arcane")
	p.spell_idx = 1
	_check("regular cast uses the selected utility", p._staff_cast_index() == 1)
	for slot in ["dash", "jump", "slide"]:
		m.cancel()
		m.movement(slot)
		var index: int = p._staff_cast_index()
		var expected: String = game.movement_spells[slot]
		_check(slot + " selects its spell before movement strike unlock",
				m.primed_spell_slot() == slot and m._armed_ctx == "" and game.stats.spells[index] == expected)
	m.cancel()
	game.stats.spells = ["arcane", "blink", "ward"]
	game.stats.spell_mults = [1.0, 1.0, 1.0]
	_check("removed scroll falls back to Arcane Bolt", game.movement_spell_index("dash") == 0)
	game.stats.spells.append("firebolt")
	game.stats.spell_mults.append(1.0)
	_check("equipping assigned scroll restores its use", game.movement_spell_index("dash") == 3)
	var target = load("res://scenes/enemies/dune_burrower.tscn").instantiate()
	p.get_parent().add_child(target)
	target.health_component.set_max(10000.0, 10000.0)
	game.stats.crit = 0.0
	var arcanist: Dictionary = p.deal_melee_hit(target, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "")
	game.player_class = "guardian"
	var full: Dictionary = p.deal_melee_hit(target, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "")
	game.player_class = "arcanist"
	_check("weapon damage is still 80 percent", is_equal_approx(float(arcanist.damage), float(full.damage) * 0.8))

	for move in ["ward", "blink"]:
		m.cancel()
		var cast: bool = spells.cast(p, move, 1.0)
		_check(move + " is a regular utility cast that primes the dash slot",
				cast and m.primed_spell_slot() == "dash" and m._armed_ctx == move)
		m.press()
		_check(move + " can still prime a lunging weapon strike", m._ctx == move and m._surge_dist > 0.0)

	m.cancel()
	_on_weapon_beat(m)
	var unchanged: bool = m.begin_spell_link() == 0 and m.streak == 2 and not m._missed
	_check("neutral cast mid-swing leaves the swing and earns no link", unchanged and m.phase == "follow")
	m.cancel()
	_check("neutral cast cannot open a string", m.begin_spell_link() == 0)
	m.movement("dash")
	var kind: String = game.stats.spells[p._staff_cast_index()]
	var fired: bool = spells.cast(p, kind, 1.0)
	var id: int = m._spell_pending
	var bolt = _bolt_for(p.get_parent(), id)
	_check("assigned spell fires and immediately spends the movement opening",
			fired and bolt != null and bolt.kind == "firebolt" and id != 0 and not m.armed)
	m._physics_process(1.0)
	target.health_component._invuln = 0.0
	if bolt != null:
		bolt._on_body_entered(target)
	_check("impact opens the string and leaves weapon step one",
			m._spell_links == 1 and m.step_i == -1 and m._spell_cue > 0.0 and m.streak == 1)
	m._spell_cue = 0.0
	_check("spell cue still requires another move before casting for a link", m.begin_spell_link() == 0)
	m.movement("jump")
	var next: int = m.begin_spell_link(3)
	m.spell_source_finished(next)
	m.spell_landed(next, "frost", 2.0)
	m.spell_landed(next, "frost", 1.0)
	_check("timed movement and volley add one link to the same string",
			next > 0 and m._spell_links == 2 and m.step_i == -1 and m.streak == 2)
	m._spell_cue = 0.0
	m.press()
	_check("the next weapon attack uses step one and continues the string",
			m.step_i == 0 and m._perfect and m._spell_links == 2 and m.streak == 3)
	_on_weapon_beat(m)
	m.movement("slide")
	var miss: int = m.begin_spell_link()
	m.spell_source_finished(miss)
	_check("missed movement spell does not restore a spent prime",
			miss > 0 and not m.armed and m._spell_cue == -INF and m._spell_pending == 0)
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
		p.spell_idx = 1
		p.spell_charges = 2
		p._spell_reload = 0.0
		Input.action_press("block")
	elif _frame == 75:
		Input.action_release("block")
		var p = get_first_node_in_group("Player")
		var routed = _bolt_for(p.get_parent(), p.melee._spell_pending)
		_check("staff input casts the slot instead of the selected Blink and pays one charge",
				routed != null and routed.kind == "firebolt" and p.spell_charges == 1 and p.melee._spell_pending > 0)
		quit(1 if _failed else 0)
	elif _frame > 200:
		quit(1)
	return false
