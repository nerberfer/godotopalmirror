extends SceneTree
## The island beyond floor 6's mirror (BossIsland) in a real run:
##   way in:   floor 6 has no boss pit; its mirror banks your levels, opens the level-up screen, and leads to the island
##   edge:     stepping off costs health and puts you back on it
##   geodeback: the Elder Geodeback's roll turns at the edge, and it never leaves the island
##   way home: the boss dead, the mirror and the chest are there; through it, the run is won
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/boss_island_test.gd
var _f := 0
var _t := 0                          # frame this step began
var _step := 0
var _game = null
var _p = null
var _e = null
var _mine = null                     # the boss this run drew
var _island = null
var _fails := 0
var _hp := 0.0
var _far := 0.0
var _turns := 0
var _was := Vector3.ZERO


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _next() -> void:
	_step += 1
	_t = _f


func _flat(v: Vector3) -> float:
	return Vector2(v.x - _island.global_position.x, v.z - _island.global_position.z).length()


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	var since := _f - _t
	match _step:
		0:
			if _f == 3:
				seed(5)
				_game.start_run_as("guardian")
				_game.floor_num = 5
				_game.next_floor()
			if _f > 10 and _f > 90:
				var d = get_first_node_in_group("Dungeon")
				_check(_game.floor_num == 6 and not _game.island and d._boss == "", "floor 6 has no boss of its own")
				_check(not get_nodes_in_group("Enemy").any(func(n): return n.boss), "nobody stands in a pit there")
				_game.add_xp(_game.xp_need())
				_game.next_floor()
				_next()
		1:
			if since == 90:
				_island = get_first_node_in_group("BossIsland")
				_check(_game.island and _island != null and _game.floor_num == 6, "its mirror leads to the island")
				if _island == null:
					return _end()
				var hud = get_first_node_in_group("HUD")
				_check(paused and hud._skill_panel.visible and _game.level >= 2, "you spend your last levels first (level %d)" % _game.level)
				hud._close_skills()
				paused = false
				_game.at_mirror = false
				_next()
		2:
			if since == 5:
				_p = get_first_node_in_group("Player")
				for n in get_nodes_in_group("Enemy"):
					if n.boss:
						_e = n
				_check(_e != null and _flat(_p.global_position) < _island.radius(), "you stand on it, and so does a boss (%s)" % (_e.display_name if _e else "none"))
				if _e == null:
					return _end()
				_hp = _p.health_component.health
				_p.global_position = _island.global_position + Vector3(_island.radius() + 4.0, 1.0, 0)
			if since > 5 and _p.global_position.y > 0.0 and since > 40 and _flat(_p.global_position) < _island.radius():
				_check(_p.health_component.health < _hp, "falling off costs health and puts you back on it")
				_mine = _e
				_e.process_mode = Node.PROCESS_MODE_DISABLED
				_next()
			elif since > 600:
				_check(false, "you were put back")
				return _end()
		3:                                                       # the Elder Geodeback instead
			if since == 3:
				_e = load("res://scenes/enemies/geodeback_boss.tscn").instantiate()
				_e.collision_mask |= _island.FENCE
				_island.get_parent().add_child(_e)
				_e.global_position = _island.global_position + Vector3(_island.radius() - 4.0, 1.0, 0)
				_game.god = true
			if since == 30:
				_e.sequences = [["ShellSpin"]]
				_e._seq.clear()
				var st = _e.state_machine.current_state
				st.emit_signal("Transitioned", st, "ShellSpin")
			if since > 30:
				_p.global_position = _island.global_position + Vector3(_island.radius() + 6.0, 1.0, sin(_f * 0.02) * 2.0)
				_p.velocity = Vector3.ZERO
				_far = maxf(_far, _flat(_e.global_position))
				var st = _e.state_machine.current_state
				if String(st.name) == "ShellSpin" and int(st._phase) == 1:
					if _was != Vector3.ZERO and _was.angle_to(st._dir) > 0.6:
						_turns += 1
					_was = st._dir
			if since > 60 * 12:
				_check(_far < _island.radius() and _e.global_position.y > -0.5, "its roll stays on the island (%.1f m out at most of %.0f)" % [_far, _island.radius()])
				_check(_turns > 0, "the edge turns it (%d times)" % _turns)
				_e.queue_free()
				_game.god = false
				_next()
		4:
			if since == 3:
				_mine.process_mode = Node.PROCESS_MODE_INHERIT
				_mine.health_component.damage(load("res://scripts/Components/attack.gd").new(1.0e9, null, 0.0))
			if since == 240:
				var d = get_first_node_in_group("Dungeon")
				_check(is_instance_valid(d._portal) and not get_nodes_in_group("Chest").is_empty(), "the way home and its chest stand there")
				_game.next_floor()
			if since == 250:
				var hud = get_first_node_in_group("HUD")
				_check(paused and hud._death_panel.visible, "through it, the run is over and won")
				return _end()
	return false


func _end() -> bool:
	print("BOSS ISLAND " + ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)
	return true
