extends SceneTree
## The sandbox's boss pit (F1 Enemies: a boss, "In the boss pit"; Dungeon.sandbox_boss_pit): every new-generator sandbox floor ends in
## the fighting pit, empty; the button stands you on its floor with the boss in the middle, which
## wakes; and from the old test hub (no pit) the button reloads as a new-generator sandbox and goes there. A last-floor boss's
## button goes to the island (BossIsland), and another's back to a pit.
## Usage: godot --headless --path . -s tools/qa/boss_pit_sandbox_test.gd
var _f := 0
var _game = null
var _fails := 0
var _phase := 0


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _in_pit(d, p: Vector3) -> bool:
	var sp: Dictionary = d.ruin.spaces[d.ruin.exit]
	return Vector2(p.x - sp.center.x, p.z - sp.center.z).length() < float(sp.radius) \
		and absf(p.y - (sp.center.y + float(sp.get("tier_h", 0.0)))) < 2.0


func _bosses() -> Array:
	var out := []
	for n in get_nodes_in_group("Enemy"):
		if n.get("boss") == true and not n.is_dead:
			out.append(n)
	return out


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.sandbox_ruin = false          # start in the old hub: the button must reload into a pit
		_game.start_sandbox()
		return false
	if _f == 60 and _phase == 0:
		var d = get_first_node_in_group("Dungeon")
		_check(d.ruin == null, "the old test hub has no ruin (no pit)")
		_phase = 1
		d.sandbox_boss_pit("toad_boss")
		_f = 100
		return false
	if _f == 220 and _phase == 1:
		var d = get_first_node_in_group("Dungeon")
		_check(d != null and d.ruin != null, "the button reloaded as a new-generator sandbox")
		if d == null or d.ruin == null:
			return _end()
		_check(String(d.ruin.spaces[d.ruin.exit].kind) == "pit", "its last room is the fighting pit")
		var p: Node3D = get_first_node_in_group("Player")
		_check(_in_pit(d, p.global_position), "you stand on the pit floor")
		var b := _bosses()
		_check(b.size() == 1, "one boss, the toad (%d)" % b.size())
		if b.size() == 1:
			_check(_in_pit(d, b[0].global_position), "the boss is in the pit")
			_check(String(b[0].state_machine.current_state.name) != "EnemyWander", "it woke (%s)" % b[0].state_machine.current_state.name)
		_check(d._pit_gates.all(func(g): return not g._shape.disabled and g.up < 0.01), "the gates slammed shut behind you")
		var others := 0
		for n in get_nodes_in_group("Enemy"):
			if n.get("boss") == false and _in_pit(d, n.global_position):
				others += 1
		_check(others == 0, "nothing else in the pit")
		b[0].health_component.damage(Attack.new(1.0e9, null, 0.0))
		_phase = 10
		_f = 230
		return false
	if _f == 420 and _phase == 10:                      # a boss put there with the plain F1 spawn
		var d = get_first_node_in_group("Dungeon")
		_check(d._pit_gates.all(func(g): return g._shape.disabled), "the boss dead: the gates rise")
		d.sandbox_spawn("toad_boss", [])
	if _f == 560 and _phase == 10:
		var d = get_first_node_in_group("Dungeon")
		_check(d._pit_gates.all(func(g): return not g._shape.disabled and g.up < 0.01), "they shut for a boss spawned in the pit from F1 too")
		# again on the same floor: still one boss
		d.sandbox_boss_pit("toad_boss")
		_phase = 2
		_f = 300
		return false
	if _f == 330 and _phase == 2:
		_check(_bosses().size() == 1, "fighting again replaces the boss (%d)" % _bosses().size())
		get_first_node_in_group("Dungeon").sandbox_boss_pit("opalbuster_boss")
		_phase = 3
		_f = 400
		return false
	if _f == 520 and _phase == 3:
		var d = get_first_node_in_group("Dungeon")
		var isl = get_first_node_in_group("BossIsland")
		_check(isl != null and _bosses().size() == 1 and String(_bosses()[0].display_name) == "Opalbuster Tyrant", "a last-floor boss waits on the island")
		d.sandbox_boss_pit("toad_boss")
		_phase = 4
		_f = 600
		return false
	if _f == 720 and _phase == 4:
		var d = get_first_node_in_group("Dungeon")
		_check(get_first_node_in_group("BossIsland") == null and d.ruin != null and _bosses().size() == 1, "and another boss's button goes back to a pit")
		return _end()
	return false


func _end() -> bool:
	print("BOSS PIT SANDBOX " + ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)
	return true
