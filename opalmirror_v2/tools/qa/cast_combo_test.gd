extends SceneTree
## Arcanist: a spell cast mid-swing goes off and leaves the melee combo running (Drayton, Dec 2026:
## casting used to wait for the swing, which broke combos up).
## Usage: godot --headless --path . -s tools/qa/cast_combo_test.gd
var _f := 0
var _p = null
var _phase0 := ""
var _charges0 := 0

func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.player_class = "arcanist"
		game.start_sandbox()
	elif _f == 60:
		_p = get_first_node_in_group("Player")
		_p.spell_charges = 3
		_p.melee.press()
	elif _f > 60 and _f < 140 and _p.melee.phase in ["wind", "strike"] and _phase0 == "":
		_phase0 = _p.melee.phase
		_charges0 = _p.spell_charges
		Input.action_press("block")
	elif _phase0 != "" and Input.is_action_pressed("block"):
		Input.action_release("block")
		var cast_ok: bool = _p.spell_charges < _charges0
		var still: bool = _p.melee.phase != ""
		print("CAST %s cast mid-swing (in %s): charges %d -> %d, combo still running: %s (%s)" % [
				"PASS" if cast_ok and still else "FAIL", _phase0, _charges0, _p.spell_charges, still, _p.melee.phase])
		var utility_ok := true
		var spells = load("res://scripts/Player/spells.gd")
		game.style_unlocks = 0
		for spell in ["ward", "blink"]:
			_p.melee.cancel()
			var cast: bool = spells.cast(_p, spell, 1.0)
			var primed: bool = _p.melee.armed and _p.melee._armed_ctx == spell
			_p.melee.press()
			var ok: bool = cast and primed and _p.melee._ctx == spell and _p.melee._specials.has("dash") and _p.melee._surge_dist > 0.0
			print("CAST ", "PASS " if ok else "FAIL ", spell, " primes dash strike with dash locked")
			utility_ok = utility_ok and ok
		var target = load("res://scenes/enemies/dune_burrower.tscn").instantiate()
		_p.get_parent().add_child(target)
		target.health_component.set_max(10000.0, 10000.0)
		game.stats.crit = 0.0
		var arcanist: Dictionary = _p.deal_melee_hit(target, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "")
		game.player_class = "guardian"
		var full: Dictionary = _p.deal_melee_hit(target, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "")
		var scaled := is_equal_approx(float(arcanist.damage), float(full.damage) * 0.8)
		print("CAST ", "PASS " if scaled else "FAIL ", "arcanist weapon damage is 80%")
		game.player_class = "arcanist"
		var links_ok := _test_spell_links(spells, target)
		var movement_ok := _test_movement_casts(game, spells, target)
		var misses_ok := _test_offbeat_casts(spells, target)
		quit(0 if cast_ok and still and utility_ok and scaled and links_ok and movement_ok and misses_ok else 1)
	elif _f > 200:
		print("CAST FAIL never got a swing going")
		quit(1)
	return false

func _timed_weapon() -> void:
	var m = _p.melee
	m.cancel()
	m.press()
	m.phase = "follow"
	m._clock = m._wind_len + float(m._step.active)
	m._step_hit = true
	m._string_hits = 1
	m.streak = 1

func _test_spell_links(spells, target) -> bool:
	_timed_weapon()
	var m = _p.melee
	spells.cast(_p, "arcane", 1.0)
	var id: int = m._spell_pending
	var bolt = _bolt_for(id)
	var reserved: bool = id > 0 and bolt != null and m.streak == 1
	target.health_component._invuln = 0.0
	if reserved:
		bolt._on_body_entered(target)
	var first_hit: bool = m.streak == 2 and m._spell_links == 1 and m.step_i == 0 and m.string_damage > 0.0
	var score: float = m.string_damage
	target.health_component._invuln = 0.0
	spells._hurt(_p, target, 2.0, false, "frost", id)
	var multi_hit: bool = m.streak == 2 and m._spell_links == 1 and m.string_damage > score
	m._lower()
	m._spell_cue = 0.0
	var second: int = m.begin_spell_link()
	target.health_component._invuln = 0.0
	spells._hurt(_p, target, 2.0, false, "spark", second)
	var chained: bool = second != 0 and second != id and m.streak == 3 and m._spell_links == 2 and m.step_i == 0
	m._spell_cue = 0.0
	m.press()
	var weapon: bool = m._perfect and m.step_i == 1 and m._spell_links == 2 and m.streak == 4
	_timed_weapon()
	var travelling: int = m.begin_spell_link()
	m._lower()
	m._physics_process(1.15)
	var waited: bool = travelling != 0 and m._spell_pending == travelling
	target.health_component._invuln = 0.0
	spells._hurt(_p, target, 2.0, false, "arcane", travelling)
	var late_hit: bool = waited and m._spell_links == 1 and m._spell_cue > 0.0
	_timed_weapon()
	var missed: int = m.begin_spell_link()
	m._lower()
	m.spell_source_finished(missed)
	target.health_component._invuln = 0.0
	spells._hurt(_p, target, 2.0, false, "arcane", missed)
	var expired: bool = missed != 0 and m._spell_links == 0 and m._spell_pending == 0 and m._spell_cue == -INF
	_timed_weapon()
	m._clock = 0.0
	var offbeat: bool = m.begin_spell_link() == 0
	m.cancel()
	spells.cast(_p, "arcane", 1.0)
	var open_id: int = m._spell_pending
	var opener = _bolt_for(open_id)
	var reserved_open: bool = opener != null and open_id > 0 and m._spell_links == 0 and m._spell_cue == -INF
	if reserved_open:
		target.health_component._invuln = 0.0
		opener._on_body_entered(target)
	var opened: bool = reserved_open and m._spell_links == 1 and m.streak == 1 and m._spell_cue > 0.0 and m.step_i == -1 and m.ring_state().mode == "approach"
	m._spell_cue = 0.0
	m.press()
	var first_swing: bool = m._perfect and m.step_i == 0 and m._spell_links == 1 and m.streak == 2
	m.cancel()
	var replaced: int = m.begin_spell_link()
	m.press()
	target.health_component._invuln = 0.0
	spells._hurt(_p, target, 2.0, false, "arcane", replaced)
	var replacement: bool = replaced != 0 and m._spell_pending == 0 and m._spell_links == 0 and m.phase == "wind"
	m.cancel()
	var volley: int = m.begin_spell_link(3)
	m.spell_source_finished(volley)
	m.spell_source_finished(volley)
	var volley_pending: bool = volley != 0 and m._spell_pending == volley
	m.spell_source_finished(volley)
	var volley_miss: bool = volley_pending and m._spell_pending == 0 and m._spell_cue == -INF
	var results := {
		"timed cast waits for a damaging hit": reserved and first_hit,
		"one link per cast even when it hits again": multi_hit,
		"spell chains to spell then weapon without spending a weapon step": chained and weapon,
		"travelling spell can confirm after the old cutoff": late_hit,
		"resolved misses and offbeat casts add no link": expired and offbeat,
		"spell impact opens the string and preserves weapon step one": opened and first_swing,
		"new attack abandons the pending cast": replacement,
		"volley stays pending until the last miss": volley_miss,
	}
	var ok := true
	for label in results:
		print("CAST ", "PASS " if results[label] else "FAIL ", label)
		ok = ok and results[label]
	return ok


func _test_movement_casts(game, spells, target) -> bool:
	var m = _p.melee
	var all_ok := true
	game.style_unlocks = 3
	for move in ["dash", "slide", "jump", "blink", "ward"]:
		_timed_weapon()
		m.movement(move)
		var primed: bool = m.armed and m.phase == ""
		# Start the spell at the very end of the movement window.
		m._armed_t = m.ARM_TIME - 0.01
		var cast: bool = spells.cast(_p, "arcane", 1.0)
		var id: int = m._spell_pending
		var bolt = _bolt_for(id)
		var consumed: bool = id > 0 and not m.armed and m._armed_ctx == "" and m.streak == 1
		m._physics_process(1.0)
		target.health_component._invuln = 0.0
		if bolt != null:
			bolt._on_body_entered(target)
		var result: bool = primed and cast and consumed and m.streak == 2 and m._spell_links == 1 and m._spell_cue > 0.0
		print("CAST ", "PASS " if result else "FAIL ", move, " spends the prime on cast and resumes on impact")
		all_ok = all_ok and result
	m.cancel()
	game.style_unlocks = 0
	m.movement("blink")
	var opener: int = m.begin_spell_link()
	m.spell_landed(opener, "arcane", 1.0)
	var opener_ok: bool = opener > 0 and m.step_i == -1 and m.streak == 1 and not m.armed
	print("CAST ", "PASS " if opener_ok else "FAIL ", "primed opener leaves the first weapon step available")
	_timed_weapon()
	m.movement("ward")
	var miss: int = m.begin_spell_link()
	m.spell_source_finished(miss)
	var miss_ok: bool = miss > 0 and not m.armed and m._spell_cue == -INF and m._spell_pending == 0
	print("CAST ", "PASS " if miss_ok else "FAIL ", "missed spell does not restore a spent prime")
	return all_ok and opener_ok and miss_ok


func _place_cast_on_weapon_cue(m, seconds_early: float) -> void:
	m._clock = m._wind_len + float(m._step.active) - seconds_early * m._speed

func _test_offbeat_casts(spells, target) -> bool:
	var m = _p.melee
	_timed_weapon()
	_place_cast_on_weapon_cue(m, m.CLICK_EARLY + m.NEAR_MISS + 0.1)
	var early: int = m.begin_spell_link()
	var closed: bool = early == 0 and m._missed
	_place_cast_on_weapon_cue(m, 0.0)
	var on_same_beat: int = m.begin_spell_link()
	# A second cast can now only make a fresh opener, even though this one was on cue.
	var early_ok: bool = closed and on_same_beat > 0 and m._spell_opener and m.spell_damage_multiplier(on_same_beat) == 1.0
	print("CAST ", "PASS " if early_ok else "FAIL ", "very early spell closes the chance to extend")
	var all_ok := early_ok
	for offset in [0.24, -0.36]:
		_timed_weapon()
		m.streak = 5
		_place_cast_on_weapon_cue(m, offset)
		var id: int = m.begin_spell_link()
		var base_damage: bool = id > 0 and m.spell_damage_multiplier(id) == 1.0
		target.health_component._invuln = 0.0
		spells._hurt(_p, target, 5.0, false, "arcane", id)
		m.spell_source_finished(id)
		m._tick_spell_restart(0.01)
		var still_recovering: bool = m._spell_pending == id and m._spell_links == 0
		m.phase = "hold"
		_place_cast_on_weapon_cue(m, -m.MISS_DELAY - 0.01)
		m._tick_spell_restart(0.6)
		var restarted: bool = m.streak == 1 and m._spell_links == 1 and m.step_i == -1 and m._spell_cue > 0.0 and m.string_damage > 0.0
		var ok := base_damage and still_recovering and restarted
		print("CAST ", "PASS " if ok else "FAIL ", "near or late spell waits for recovery and restarts (", offset, " s early)")
		all_ok = all_ok and ok
	m.cancel()
	var opening: int = m.begin_spell_link()
	m.spell_landed(opening, "arcane", 2.0)
	m._spell_cue = 0.22
	var second: int = m.begin_spell_link()
	m.spell_landed(second, "arcane", 2.0)
	m._tick_spell_restart(0.1)
	var waits: bool = m._spell_pending == second
	m._tick_spell_restart(0.5)
	var spell_only: bool = second > 0 and waits and m.streak == 1 and m._spell_links == 1 and m._spell_cue > 0.0
	print("CAST ", "PASS " if spell_only else "FAIL ", "offbeat cast also restarts a spell-only string after recovery")
	_timed_weapon()
	m._step_hit = false
	var fresh: int = m.begin_spell_link()
	var fresh_ok: bool = fresh > 0 and m._spell_opener and not m._missed
	print("CAST ", "PASS " if fresh_ok else "FAIL ", "on-beat cast after a missed swing can start fresh")
	return all_ok and spell_only and fresh_ok


func _bolt_for(id: int):
	for child in _p.get_parent().get_children():
		if child.get("kind") == "arcane" and child.get("spell_link") == id:
			return child
	return null
