extends SceneTree
## The boss pit's gates slam shut once the boss fights and you're inside, and rise when it dies (Dungeon._watch_pit,
## PitGate.slam). On real boss floors: shut to the hallway's enemies, open; the boss woken from the hallway: still open;
## you in the doorway: still open; one step onto the landing: shut, you can't push out, and the climb's platforms
## have fallen (PitDeck); put outside: open again
## (nobody is locked out); back in: shut; the boss waiting again and struck from the hallway: you're brought in and they shut;
## the boss dead: open.
## Usage: godot --headless --fixed-fps 60 --path . -s tools/qa/pit_shut_test.gd [-- floor=2 seeds=1,2,3]
var _floor := 2
var _seeds := [1, 2, 3]
var _k := -1
var _t := 0
var _f := 0
var _fails := 0
var _ran := 0
var _wait := 0             # frames spent waiting for a second wave
const RISE := 170            # frames the gates get to rise
var _at := Vector3.ZERO      # the gate's sill
var _in := Vector3.ZERO      # into the pit
var _dg
var _p


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("floor="):
			_floor = int(a.trim_prefix("floor="))
		elif a.begins_with("seeds="):
			_seeds = Array(a.trim_prefix("seeds=").split(",", false)).map(func(s): return int(s))


func _check(ok: bool, what: String) -> void:
	print("  %s  floor %d seed %d: %s" % ["ok  " if ok else "FAIL", _floor, _seeds[_k], what])
	if not ok:
		_fails += 1


func _shut() -> bool:
	return _dg._pit_gates.all(func(g): return not g._shape.disabled and g.up < 0.01)


func _open() -> bool:
	return _dg._pit_gates.all(func(g): return g._shape.disabled and g.up > 3.5)


func _decks(state: int) -> bool:
	return not _dg._pit_decks.is_empty() and _dg._pit_decks.all(func(d): return d.state == state and d._shapes[0].disabled == (state != 0))


func _put(depth: float) -> void:      # metres into the pit from the gate (negative: out in the hallway)
	_p.global_position = _at + _in * depth + Vector3.UP * 1.05
	_p.velocity = Vector3.ZERO


func _depth() -> float:
	return (_p.global_position - _at).dot(_in)


func _wake(boss) -> void:             # (one that loses sight of you in the hallway goes back to waiting: no fight, no gate)
	var st = boss.state_machine.current_state
	if st.name == &"EnemyWander":
		st.emit_signal("Transitioned", st, st.alert_state)


func _kill(e) -> void:
	e._born_t = INF
	e.elite_traits = []
	e.health_component._invuln = 0.0
	e.health_component.damage(Attack.new(1.0e9, null, 0.0))


func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null or _f < 3:
		return false
	_t += 1
	if _k < 0 or _t > 1480:
		_k += 1
		_t = 0
		if _k >= _seeds.size():
			print("PIT SHUT " + ("ALL PASS" if _fails == 0 and _ran == _seeds.size() else "%d FAILED, %d of %d floors ran" % [_fails, _ran, _seeds.size()]))
			quit(0 if _fails == 0 and _ran == _seeds.size() else 1)
			return true
		game.set_meta("ruin_seed", _seeds[_k])
		game.dev_floor = _floor
		game.start_run_as("guardian")
		game.god = true
		return false
	if _t < 90:
		return false
	if _t == 90:
		paused = false                                # (a dev run opens on the level-up screen)
		_wait = 0
		_dg = get_first_node_in_group("Dungeon")
		_p = get_first_node_in_group("Player")
		var hud = get_first_node_in_group("HUD")
		if hud._skill_panel.visible:
			hud._close_skills()
		if _dg._pit_gates.is_empty():
			_check(false, "no pit here (its boss fights on the island?)")
			_t = 5000
			return false
		var g = _dg._pit_gates[0]
		_at = g.global_position
		for d in _dg.ruin.spaces[_dg.ruin.exit].doors:
			if Vector3(d.pos).distance_to(_at) < 0.1:
				_in = -Vector3(d.normal)
		_check(_shut(), "the gates start shut")
	var boss = _dg._boss_enemy
	if _t > 90 and _t < 320 and not _dg._pit_sealed:
		_t = 320 - RISE if _t < 320 - RISE else _t
	elif _t == 320 - RISE and _dg._pit_sealed and _wait < 900:        # (a second wave is still on its way up)
		_t -= 1
		_wait += 1
	if _t == 92:                                      # enemies hidden under the floor wait for you to walk in: up they come
		for r in _dg.find_children("*", "Node3D", true, false):
			if "sprung" in r and r.kind == "buried":       # (RoomSurprise; naming it here breaks its compile)
				r.spring()
	if _t > 90 and _t < 320 and _f % 10 == 0:         # (again and again for Splitting copies and second waves)
		for e in get_nodes_in_group("Enemy"):
			if e != boss and not e.is_dead:
				_kill(e)
	match _t:
		320:
			_check(_open(), "they rise once the rest is dead (%d left, %d hidden)" % [_dg._others_alive(), _dg.hidden])
			_put(-3.0)
		322, 340, 360, 380, 400, 412, 425, 435:
			_wake(boss)
		410:
			_check(_open(), "still open with you in the hallway")
			_put(0.0)
		440:
			_check(_open(), "still open with you in the doorway")
			_put(1.6)
			_wake(boss)
		480:
			_check(_shut() and _depth() > 0.9, "shut behind you on the landing (%.1f m in)" % _depth())
			_check(get_first_node_in_group("HUD")._floor_bar.pit == "shut", "the bar no longer says the pit is open")
			_put(1.2)
			(_p.head if "head" in _p else _p).rotation.y = 0.0
			_p.rotation.y = atan2(_in.x, _in.z)       # facing the gate
			Input.action_press("forward")
		600:
			Input.action_release("forward")
			_check(_shut() and _depth() > 0.3, "you can't walk out (%.1f m in)" % _depth())
			_check(_dg._pit_decks.all(func(d): return d.state >= 2 and d.state <= 3 and d._shapes[0].disabled), "the climb's platforms have fallen")
			_put(-3.0)
		840:
			_check(_open(), "ended up outside: they rise")
			_put(1.6)
			_wake(boss)
		900:
			_check(_shut(), "back in: shut again")
			_p.global_position = _dg.ruin.spaces[_dg.ruin.exit].center + Vector3(8, 1.1, 0)
		950:
			boss.state_machine.transition_to("EnemyWander")
			_dg._shut_pit(false)
			_put(-3.0)
		1100:                                         # (risen again)
			_check(_open(), "the boss waits: open")
			_check(_decks(0), "and the platforms are back")
			boss.health_component.clear_invuln()
			boss.take_hit(Attack.new(1.0, _p, 0.0))
			_check(boss.state_machine.current_state.name != &"EnemyWander", "a hit from the hallway starts the fight")
		1160:
			_check(_shut() and _dg._in_pit(_p.global_position), "and you're inside with the gates shut")
			_kill(boss)
		1390:
			_check(_open(), "the boss dead: they rise")
			_check(_decks(0), "and so do the platforms: you can climb out")
			_check(_dg._portal != null, "the mirror is there")
			_ran += 1
	return false
