extends SceneTree
## Geodeback boss (geodeback_boss.tscn, AbShellPhase, PlateShell modes): armoured hits do nothing and it can't be
## held; its attacks come in sequences; in the shell phase the plates take damage and a bare side only a little
## (PlateShell.HEART_CHIP), each break winds up one of three rings (low, high, wall: all three before a repeat) and
## sends it, then it rests with an intact plate toward you; the last break flips it onto its back, open and Exposed;
## it rights itself with every plate back. A shell phase that runs out keeps its broken plates broken, their stones
## lying on the floor, and the next Shell Roll takes some of them back (PlateShell.collect_step). The high ring
## cuts a standing player and the wall can't be jumped. And a boss floor's exit is a fighting pit (RuinGraph.boss_exit).
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/boss_test.gd
var _attack = null                  # (Attack, loaded once the autoloads exist: a class named here compiles before them)
var _f := 0
var _game = null
var _p = null
var _e = null
var _fails := 0
var _step := ""
var _pin := Vector3.ZERO
var _wait := 0
var _breaks := 0
var _rings := 0
var _turned_ok := true
var _saw_ring := false
var _kinds := []
var _chip_ok := true


var _lay := 0
var _whole := 0.0
var _rubble := []


## Plates' worth of stone still on the shell.
func _shell_left() -> float:
	var n := 0.0
	for i in _e.plate_shell.plates:
		n += _e.plate_shell.plate_frac(i)
	return n


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _state() -> String:
	return String(_e.state_machine.current_state.name)


func _phase():
	return _e.state_machine.get_node("ShellPhase")


func _rings_now() -> int:
	var n := 0
	for c in _e.get_parent().get_children():
		if c.get_script() and (String(c.get_script().resource_path).ends_with("shockwave.gd")
				or String(c.get_script().resource_path).ends_with("shell_burst.gd")):
			n += 1
	return n


func _initialize() -> void:
	# the arena: a boss floor's exit is always a fighting pit
	var all_pit := true
	for sd in [3, 11, 27, 40, 58, 91]:
		var g = load("res://scripts/World/Ruin/ruin_graph.gd").new()
		g.boss_exit = true
		g.generate(7 + sd % 3, sd)
		if String(g.spaces[g.exit].kind) != "pit":
			all_pit = false
			print("  seed %d: exit is %s" % [sd, g.spaces[g.exit].kind])
	_check(all_pit, "a boss floor's exit is a fighting pit (6 seeds)")
	_attack = load("res://scripts/Components/attack.gd")
	_check(load("res://scripts/World/level_theme.gd").boss_for("amethyst", 6) in ["geodeback_boss", "opalbuster_boss", "wisp_boss"] and load("res://scripts/World/level_theme.gd").boss_for("amethyst", 5) == "",
		"an Amethyst boss, one of its three, comes at the end of its second floor")


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.start_sandbox()
		return false
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("geodeback_boss", [])
		return false
	if _f == 60:
		_e = get_first_node_in_group("Enemy")
		_check(_e != null and _e.boss, "the boss spawned")
		if _e == null:
			return _end()
		_p.set_physics_process(false)            # (rings would knock the player about)
		var fr: Transform3D = _e.model._model.global_transform
		_p.global_position = fr * Vector3(0, 0, 4.5)
		var ps = _e.plate_shell
		_check(ps.mode == 1, "it starts armoured")
		var hp0: float = _e.health_component.health
		_check(not _e.take_hit(_attack.new(50.0, _p, 0.0)), "an armoured hit draws no blood")
		_check(is_equal_approx(hp0 - _e.health_component.health, 2.5), "but costs it a little (%.1f of 50)" % (hp0 - _e.health_component.health))
		_check(ps.broken_count() == 0 and is_equal_approx(ps.plate_frac(0), 1.0),
			"and no plate takes anything")
		_check(not _e.beat_hold(1.0, 0.5) and not _e.beat_hold(1.0, 0.0, true), "a boss can't be held, even by a counter")
		_e.attack_timer = 0.0
		var first: String = _e.pick_ability()
		# (out of sight from the sandbox spot it waits, the sequence still drawn: its next attack is its first)
		var nxt: String = first if first != "" else String(_e._seq[0]) if not _e._seq.is_empty() else ""
		_check(nxt in ["Stomp", "Eruption"] and _e._seq.size() >= 2 and String(_e._seq.back()) == "ShellSpin",
			"its attacks come in a sequence ending in the Shell Roll (%s then %s)" % [first, str(_e._seq)])
		_e.state_machine.on_child_transitioned(_e.state_machine.current_state, "ShellPhase")
		_step = "shell"
		_wait = 30
		return false
	if _step == "shell":
		_wait -= 1
		if _wait > 0:
			return false
		var ps = _e.plate_shell
		if _breaks == 0:
			_check(_state() == "ShellPhase" and ps.mode == 2, "the shell phase: shut in, the plates breakable")
			var hp0: float = _e.health_component.health
			var i: int = ps.plate_toward(_p.global_position)
			var tough: float = ps.hp[i]
			_check(not _e.take_hit(_attack.new(tough * 0.5, _p, 0.0)) and ps.intact(i) and ps.plate_frac(i) < 0.6,
				"a hit wears down the plate facing you")
			_check(is_equal_approx(_e.health_component.health, hp0), "and the body takes nothing")
		if _phase().phase == 0:
			var i: int = ps.plate_toward(_p.global_position)
			if _breaks > 0 and not ps.intact(i):
				_turned_ok = false
			if _breaks == 1:
				# a hit on the bare heart (a broken plate's side) while still shelled: a little gets through
				var broken := -1
				for k in ps.plates:
					if not ps.intact(k):
						broken = k
				var a: float = ps.plate_angle(broken)
				var fr: Transform3D = _e.model._model.global_transform
				var keep: Vector3 = _p.global_position
				_p.global_position = fr * Vector3(sin(a) * 4.5, 0, cos(a) * 4.5)
				var hp0: float = _e.health_component.health
				_check(_e.take_hit(_attack.new(100.0, _p, 0.0)), "a hit on the bare heart draws blood")
				var took: float = hp0 - _e.health_component.health
				_check(took > 5.0 and took < 20.0, "but only a little (took %.1f of 100)" % took)
				_p.global_position = keep
			_rings = _rings_now()
			_e.take_hit(_attack.new(1.0e5, _p, 0.0))
			_breaks += 1
			if _breaks < ps.plates:
				_step = "spin"
				_wait = 0
			else:
				_step = "flip"
				_wait = 0
		return false
	if _step == "spin":
		_wait += 1
		_saw_ring = _saw_ring or _rings_now() > _rings
		if _wait == 2:
			_kinds.append(_phase()._kind)
			if _breaks == 1:
				_check(_phase().phase == 1, "a break winds it up")
				_check(_phase()._ring_at >= 1.2, "with a wind-up of at least 1.2 s (%.2f s)" % _phase()._ring_at)
			if _breaks == 3:
				_kinds.sort()
				_check(_kinds == [0, 1, 2], "the first three breaks bring all three rings (%s)" % str(_kinds))
		if _wait == 200:
			if _breaks == 1:
				_check(_saw_ring, "and sends a ring along the floor")
			_check(_phase().phase == 0 or _breaks > 1, "then it rests again")
			_step = "shell"
			_wait = 30
		return false
	if _step == "flip":
		_wait += 1
		if _wait == 2:
			_check(_turned_ok, "after every spin an intact plate faced the player")
			_check(_phase().phase == 2, "the last break flips it")
		if _wait == 70:
			_check(_e.plate_shell.mode == 3 and _e.fallen(), "on its back: open and Exposed")
			var hp0: float = _e.health_component.health
			_check(_e.take_hit(_attack.new(20.0, _p, 0.0)), "a hit draws blood")
			_check(hp0 - _e.health_component.health > 25.0, "x1.3 while Exposed (took %.1f)" % (hp0 - _e.health_component.health))
		if _wait == 60 + int((_phase().flip_time + 1.4 + 1.4) * 60.0):
			_check(_state() != "ShellPhase", "it rights itself and fights on (state %s)" % _state())
			_check(_e.plate_shell.broken_count() == 0 and _e.plate_shell.mode == 1, "with every plate back, armoured")
			_check(not _e.exposed(), "no longer Exposed")
			_phase().shell_time = 1.0
			_e.state_machine.on_child_transitioned(_e.state_machine.current_state, "ShellPhase")
			_step = "timeout"
			_wait = 0
		return false
	if _step == "timeout":
		_wait += 1
		if _wait == 20:
			_e.take_hit(_attack.new(1.0e5, _p, 0.0))       # one plate down, then wait it out
		if _wait > 30 and (_state() != "ShellPhase" or _wait == 600):   # (the break's wind-up and ring don't count)
			_check(_state() != "ShellPhase" and _e.plate_shell.broken_count() == 1,
				"a shell phase that runs out keeps its broken plate broken (%d broken)" % _e.plate_shell.broken_count())
			# its stones lie on the floor, and the next Shell Roll takes some of them back: some progress lost, not all
			var ps = _e.plate_shell
			_lay = ps.lying().size()
			var rest := 0
			for st in ps.lying():
				if st.going == 1:                        # (FallingPiece.Go.REST; a few may lie on a ledge or a block)
					rest += 1
				else:
					print("    still moving: ", st.going, " at ", st.global_position, " v ", st.velocity)
			_check(_lay == ps.stones(0).size() and rest == _lay, "its %d stones lie on the floor (%d at rest)" % [_lay, rest])
			_whole = _shell_left()
			_e.state_machine.on_child_transitioned(_e.state_machine.current_state, "ShellSpin")
			_step = "roll"
			_wait = 0
		return false
	if _step == "roll":
		_wait += 1
		if _wait == int((1.2 + 2.8 + 0.9) * 60.0):
			var ps = _e.plate_shell
			var back: int = _lay - ps.lying().size()
			_check(back >= ceili(_lay * ps.COLLECT_MIN) and back <= ceili(_lay * ps.COLLECT_MAX),
				"the roll takes back some of them (%d of %d)" % [back, _lay])
			_check(_shell_left() > _whole and _shell_left() < float(ps.plates) - 0.3,
				"so the shell is part mended (%.2f of %d plates, was %.2f)" % [_shell_left(), ps.plates, _whole])
			var shown := 0
			for i in ps.plates:
				for st in ps.stones(i):
					shown += int(st.visible)
			var all := 0
			for i in ps.plates:
				all += ps.stones(i).size()
			_check(shown == all - ps.lying().size(), "every stone is on the shell or on the floor (%d + %d of %d)" % [shown, ps.lying().size(), all])
			_rubble = ps.lying().duplicate()
			_step = "bursts"
			_wait = 0
		return false
	if _step == "bursts":
		# the high ring at a standing player, then the wall at one in the air
		_wait += 1
		if _wait > 1 and _wait < 40:
			_p.global_position = _pin                     # (held still: the rings before this can still be knocking it about)
			_p.velocity = Vector3.ZERO
		if _wait == 1:
			_e.queue_free()
			_p.velocity = Vector3.ZERO
			_pin = _p.global_position
			var b = load("res://scripts/Enemies/shell_burst.gd").new()
			b.setup(_p.global_position + Vector3(3.0, -1.0, 0), 0, 9.0, 8.0, 10.0, null)
			_p.get_parent().add_child(b)
			_p.health_component.health = 1000.0
			_p.health_component._invuln = 0.0              # (no i-frames left over from an earlier ring)
		if _wait == 40:
			_check(_p.health_component.health < 1000.0, "the high ring cuts a standing player")
			_p.health_component.health = 1000.0
			_p.health_component._invuln = 0.0
			_p.global_position += Vector3.UP * 1.0          # (feet a metre up, as in a jump)
			var b = load("res://scripts/Enemies/shell_burst.gd").new()
			b.setup(_p.global_position + Vector3(3.0, -2.0, 0), 1, 9.0, 8.0, 10.0, null)
			_p.get_parent().add_child(b)
		if _wait == 80:
			_check(_p.health_component.health < 1000.0, "and the wall catches a jump")
		if _wait == 140:
			_check(_rubble.filter(func(r) -> bool: return is_instance_valid(r)).is_empty(), "its rubble goes with it")
			return _end()
		return false
	if _f > 6000:
		_check(false, "the test finished (stuck at %s)" % _step)
		return _end()
	return false


func _end() -> bool:
	print("BOSS %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(0)
	return true
