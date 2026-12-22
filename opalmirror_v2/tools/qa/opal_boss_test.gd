extends SceneTree
## Pass/fail for the Opalbuster boss (scripts/Enemies/opal_boss.gd), about 30 s:
##   - walls: he throws until enough stand, one pair facing each other a kick apart
##   - wherever you and he stand, no wall lands in another and one pair always faces each other
##   - floor: standing on it hurts once a time, being off it doesn't, and it asks for nothing but a jump and a kick
##   - ring: one beam a wall
##   - charge: his walls stop him and stun him at the last mark, the pit's stone never does, marks last between charges
##   - stages: more walls and marks, and nothing left behind when he dies
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/opal_boss_test.gd
var _f := 0
var _step := 0
var _since := 0
var _game = null
var _p = null
var _e = null
var _boss = null
var _bad := 0
var _hits := 0
var _hp := 0.0
var _seen := {}
var _wall = null                 # crystal_wall.gd, loaded once the game is up


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_bad += 1


func _state() -> String:
	return String(_e.state_machine.current_state.name)


func _force(what: String) -> void:
	_e._seq.clear()
	_e.state_machine.current_state.emit_signal("Transitioned", _e.state_machine.current_state, what)


func _next() -> void:
	_step += 1
	_since = _f
	_hits = 0
	_seen.clear()


func _put(at: Vector3) -> void:
	_p.global_position = at
	_p.velocity = Vector3.ZERO


## Four walls picked for each of 40 places you and he could stand, the pit's very middle among them.
func _spots() -> void:
	var st = _e.state_machine.get_node("Walls")
	st.boss = _boss
	var me: Vector3 = _p.global_position
	var him: Vector3 = _e.global_position
	var near := 99.0
	var lone := 0
	for i in 40:
		_put(_boss.middle + Vector3.UP + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (i % 8) * 1.6)
		_e.global_position = _boss.middle + Vector3(cos(i * 1.7 + 1.0), 0, sin(i * 1.7 + 1.0)) * (3.0 + i % 5 * 1.8)
		for left in [4, 3, 2, 1]:
			st._left = left
			st._aim()
			for w in _boss.walls():
				near = minf(near, w.global_position.distance_to(st._at))
			_wall.plant(_e.get_parent(), st._at, st._yaw, _e)
		if not _boss.walls().any(st._paired):
			lone += 1
		for w in _boss.walls():
			w.free()
	st._left = 0
	_put(me)
	_e.global_position = him
	_check(near > 3.5, "walls never land in each other (nearest two %.1f m)" % near)
	_check(lone == 0, "always a pair to kick between (%d of 40 without)" % lone)


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		seed(4)
		_game.set_meta("ruin_seed", 7)
		for i in load("res://scripts/World/level_theme.gd").THEMES.size():
			if load("res://scripts/World/level_theme.gd").THEMES[i].id == "amethyst":
				_game.sandbox_theme = i
		_game.start_sandbox()
		return false
	if _f == 20:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("opalbuster_boss")
		return false
	if _f < 80:
		return false
	if _f == 80:
		_p = get_first_node_in_group("Player")
		_game.god = false
		for n in get_nodes_in_group("Enemy"):
			if n.boss:
				_e = n
			else:
				n.queue_free()
		_boss = _e.get_node("Boss")
		_wall = load("res://scripts/Enemies/crystal_wall.gd")
		_e.sequences = []
		_hp = _p.health_component.MaxHealth
		_spots()
		_next()
		_force("Walls")
		return false
	if _f - _since > 60 * 25:
		_check(false, "step %d finished in 25 s (he is in %s)" % [_step, _state() if is_instance_valid(_e) else "none"])
		return _end()
	var hurt: bool = _p.health_component.health < _hp - 0.5
	if hurt:
		_hits += 1
	_p.health_component.health = _p.health_component.MaxHealth
	_hp = _p.health_component.health
	match _step:
		1:                                                       # walls, the player walking about under them
			_put(_boss.middle + Vector3(5.0 * cos(_f * 0.02), 1.0, 5.0 * sin(_f * 0.02)))
			if _state() != "Walls":
				var w: Array = _boss.walls()
				_check(w.size() == 2, "first stage: 2 walls stand (%d)" % w.size())
				if w.size() == 2:
					var l: Vector2 = w[0].flat_local(w[1].global_position)
					_check(absf(l.x) < 0.6 and absf(absf(l.y) - _wall.GAP - _wall.THICK) < 0.3, "they face each other a kick apart (%.1f, %.1f)" % [l.x, l.y])
				_next()
				_force("Floor")
		2:                                                       # standing on it
			_put(_clear_spot())
			_note_floor()
			if _state() != "Floor":
				_check(_seen.has("live"), "the floor went live")
				_check(_hits == 1, "standing on it hurts once (%d)" % _hits)
				_next()
				_force("Floor")
		3:                                                       # off it
			_put(_clear_spot() + Vector3.UP * (1.2 if _e.strike_in < 0.2 or _live() else 0.0))
			if _state() != "Floor":
				_check(_hits == 0, "being off the ground is safe (%d hits)" % _hits)
				_check(float(_e.state_machine.get_node("Floor").LIVE[0]) < 1.5, "a jump and a free kick (1.8 s) cover the first stage")
				_next()
				_force("Ring")
		4:
			_put(_clear_spot())
			for n in _e.get_parent().get_children():
				if n.get_script() and String(n.get_script().resource_path).ends_with("eye_beam.gd") and not _seen.has(n.get_instance_id()):
					_seen[n.get_instance_id()] = true
			if _state() != "Ring":
				_check(_seen.size() == _boss.walls().size(), "one beam a wall (%d of %d)" % [_seen.size(), _boss.walls().size()])
				_next()
				_boss.stage = 1
				_boss.reset_marks()
				_place_for_charge(true)
				_force("Charge")
		5:                                                       # one wall, two needed: a mark, no stun
			_keep_behind()
			if _down():
				_check(false, "one wall of two doesn't stun")
				return _end()
			if _state() != "Charge":
				_check(_boss.smashed == 1 and _boss.walls().is_empty(), "one wall of two: a mark kept, no stun (%d)" % _boss.smashed)
				_next()
				_place_for_charge(false)
				_force("Charge")
		6:                                                       # no wall: the pit's stone turns him
			_put(_boss.middle + Vector3(13.0, 1.0, 0))
			if _down():
				_check(false, "the pit's stone doesn't stun")
				return _end()
			if _state() != "Charge":
				_check(_boss.smashed == 1, "the pit's stone gives nothing, and the mark stays (%d)" % _boss.smashed)
				_next()
				_place_for_charge(true)
				_force("Charge")
		7:                                                       # the second wall
			_keep_behind()
			if _down():
				if not _seen.has("down"):
					_check(_e.exposed(), "the last wall stuns him and leaves him Exposed")
				_seen["down"] = true
			if _state() != "Charge":
				_check(_seen.has("down"), "he went down")
				_check(_boss.smashed == 0, "and the marks start again (%d)" % _boss.smashed)
				_next()
				_wall.plant(_e.get_parent(), _boss.middle + Vector3(6, 0, 6), 0.0, _e)
				_e.health_component.health = _e.health_component.MaxHealth * 0.1
		8:                                                       # stages one at a time, only between rounds
			_put(_boss.middle + Vector3(6.0, 1.0, 0))
			if _boss.stage == 2:
				_check(_boss.need() == 3 and _e.boss_marks.size() == 3, "last stage: three walls to stun him")
				_next()
				_e.health_component.damage(load("res://scripts/Components/attack.gd").new(1.0e9, null, 0.0))
		9:
			if _f - _since > 90:
				_check(get_nodes_in_group("CrystalWall").is_empty(), "his walls fall with him")
				return _end()
	return false


func _live() -> bool:
	return _state() == "Floor" and int(_e.state_machine.current_state.phase) == 1


func _note_floor() -> void:
	if _live():
		_seen["live"] = true


func _down() -> bool:
	return _state() == "Charge" and int(_e.state_machine.current_state._phase) == 2


## Ground that is off his walls and himself.
func _clear_spot() -> Vector3:
	for a in 16:
		var at: Vector3 = _boss.middle + Vector3(cos(a * TAU / 16.0), 0, sin(a * TAU / 16.0)) * 6.0
		var ok: bool = at.distance_to(_e.floor_point()) > 4.0
		for w in _boss.walls():
			ok = ok and at.distance_to(w.global_position) > 2.6
		if ok:
			return at + Vector3.UP
	return _boss.middle + Vector3(6, 1, 0)


func _place_for_charge(wall: bool) -> void:
	for w in _boss.walls():
		w.shatter(Vector3.ZERO)
	_e.global_position = _boss.middle + Vector3(-6.0, _e.global_position.y - _e.floor_point().y, 0)
	_put(_boss.middle + Vector3(4.5, 1.0, 0))
	if wall:
		_wall.plant(_e.get_parent(), _boss.middle + Vector3(1.5, 0, 0), PI * 0.5, _e)


func _keep_behind() -> void:
	_put(_boss.middle + Vector3(4.5, 1.0, 0))


func _end() -> bool:
	print("opal_boss_test: %s" % ("all good" if _bad == 0 else "%d failed" % _bad))
	quit(1 if _bad else 0)
	return true
