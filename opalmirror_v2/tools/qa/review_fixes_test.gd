extends SceneTree
## Fixes from the Dec 15 2026 code review:
##   dash:    an attack a dash can't avoid skips only the dash's i-frames; the post-hit timer still stops a second
##            hit in the same frame, and Blink/fall/Last Stand protection still holds
##   levels:  a hazard (Volatile blast, shockwave ring, eruption spikes) on another level doesn't reach you
##   level-up: the level-up heal reaches the live player, not just the saved copy
##   head swap: a new weapon head ends the live string (Drayton: like a normal finish); a same-head stat change doesn't
## Usage: godot --headless --path . -s tools/qa/review_fixes_test.gd
var BLAST = null
var WAVE = null
var ERUPTION = null
var _f := 0
var _failed := false
var p = null
var e = null


func check(label: String, ok: bool, info: String = "") -> void:
	print("REVIEW ", "PASS " if ok else "FAIL ", label, ("  " + info) if info != "" else "")
	_failed = _failed or not ok


func _fresh() -> float:
	p.health_component.clear_invuln()
	p._dash_ago = 99.0
	p.melee.cancel()
	p.melee._last_move = ""
	p.health_component.health = 1000.0
	return p.health_component.health


func _dashing() -> void:
	p._dash_ago = 0.05
	p.health_component.grant_dash_invuln(0.15)


func _test_dash() -> void:
	var hp := _fresh()
	e.strike_player(p, 10.0, e, 0.0, [])
	e.strike_player(p, 10.0, e, 0.0, [])
	check("two strikes in one frame cost one hit", is_equal_approx(hp - p.health_component.health, 10.0 * p.health_component.damage_mult), "lost %.0f" % (hp - p.health_component.health))
	hp = _fresh()
	_dashing()
	e.strike_player(p, 10.0, e, 0.0, [])
	e.strike_player(p, 10.0, e, 0.0, [])
	check("same two strikes while dashing cost one hit too", is_equal_approx(hp - p.health_component.health, 10.0 * p.health_component.damage_mult), "lost %.0f" % (hp - p.health_component.health))
	hp = _fresh()
	_dashing()
	e.strike_player(p, 10.0, e, 0.0, ["dash"])
	check("a dash still avoids attacks it dodges", is_equal_approx(hp, p.health_component.health))
	hp = _fresh()
	p.health_component.grant_invuln(1.0)          # Blink, fall recovery, Last Stand
	_dashing()
	e.strike_player(p, 10.0, e, 0.0, [])
	check("dashing doesn't strip recovery immunity", is_equal_approx(hp, p.health_component.health))


func _test_levels() -> void:
	var feet: Vector3 = p.global_position + Vector3.DOWN * p.FEET
	for dy in [-8.0, 0.0, 8.0]:
		var hp := _fresh()
		var b = BLAST.new()
		p.get_parent().add_child(b)
		b.setup(feet + Vector3.UP * dy + Vector3.RIGHT * 0.5, 3.2, 20.0, 9.0)
		b._explode()
		var hit: bool = p.health_component.health < hp
		check("Volatile blast %+.0f m %s" % [dy, "hits" if dy == 0.0 else "misses"], hit == (dy == 0.0))
	for dy in [-8.0, 0.0, 8.0]:
		var hp := _fresh()
		var w = WAVE.new()
		p.get_parent().add_child(w)
		w.setup(feet + Vector3.UP * dy + Vector3.RIGHT * 3.0, 8.0, 9.0, 10.0, e)
		w.global_position = feet + Vector3.UP * (dy + 0.08) + Vector3.RIGHT * 3.0
		w._r = 3.0
		w.speed = 1.0
		var eta: float = w.time_to_contact(p)
		w._physics_process(0.0)
		var hit: bool = p.health_component.health < hp
		check("ring %+.0f m %s" % [dy, "hits" if dy == 0.0 else "misses"], hit == (dy == 0.0) and (eta < 99.0) == (dy == 0.0),
				"eta %.1f" % eta)
		w.queue_free()
	for dy in [-8.0, 0.0]:
		var hp := _fresh()
		var s = ERUPTION.new()
		p.get_parent().add_child(s)
		s.global_position = feet + Vector3.UP * dy
		s._erupt()
		var hit: bool = p.health_component.health < hp
		check("eruption %+.0f m %s" % [dy, "hits" if dy == 0.0 else "misses"], hit == (dy == 0.0))
		s.queue_free()


func _test_level_up(game) -> void:
	_fresh()
	p.health_component.health = 30.0
	game.health = 30.0
	game.add_xp(game.xp_need(), true)
	check("level-up heal reaches the live player", is_equal_approx(p.health_component.health, game.health),
			"player %.1f, saved %.1f" % [p.health_component.health, game.health])
	p.health_component.clear_invuln()
	e.strike_player(p, 5.0, e, 0.0, [])
	check("and they still agree after the next hit", is_equal_approx(p.health_component.health, game.health))


func _test_head_swap(game) -> void:
	var db = load("res://scripts/Items/item_db.gd")
	var m = p.melee
	game.equipped["head"] = db.make_item("head", "sickle", 1, 1)
	game.recalc()
	m.step_i = 3                       # the sickle's fourth step is next
	m.streak = 4
	m.combo = 4
	m.phase = "ret"
	game.recalc()                      # a stat change with the same head
	check("same-head stat change keeps the swing", m.step_i == 3 and m.streak == 4 and m.phase == "ret")
	game.equipped["head"] = db.make_item("head", "maul", 1, 1)
	game.recalc()
	check("swapping to the mace ends the string", m.step_i == 0 and m.streak == 0 and m.phase == "" and m.live_count() == 0
			and not m.armed and not m._counter_pending, "step %d streak %d phase '%s'" % [m.step_i, m.streak, m.phase])


func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.player_class = "guardian"
		game.start_sandbox()
	elif _f == 50:
		p = get_first_node_in_group("Player")
		game.god = false
		p.health_component.MaxHealth = 1000.0
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("sentry", [])
	elif _f == 55:
		BLAST = load("res://scripts/World/volatile_blast.gd")
		WAVE = load("res://scripts/World/shockwave.gd")
		ERUPTION = load("res://scripts/World/eruption.gd")
		e = get_first_node_in_group("Enemy")
		e.set_physics_process(false)
		e.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
		e.global_position = p.global_position + Vector3(0, 0, 30)
		p.set_physics_process(false)
		_test_dash()
		_test_levels()
		p.health_component.MaxHealth = game.stats.max_health
		_test_level_up(game)
		_test_head_swap(game)
		quit(1 if _failed else 0)
	return false
