extends SceneTree
## A boss can't be bounced on to death without a fight (Drayton, Dec 28 2026): each boss, struck asleep by down stab after down stab
## from overhead with you hardly ever landing, must wake, show its bar, shut the gates and keep attacking. Then you stand up on a
## ledge: it goes on fighting, and only waits below again if it was never hurt. Also: only the spear has a pogo.
## `-- boss=toad_boss` for one boss.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/boss_pogo_test.gd
const BOUNCE := 720              # frames of bouncing
const RIM := 600                 # frames up on a ledge as high as the pit's doorways
const ORDER := ["scarab_boss", "sentry_boss", "burrower_boss", "toad_boss", "hydra_boss", "puffer_boss", "geodeback_boss", "opalbuster_boss", "wisp_boss"]
const IDLE := ["EnemyWander", "EnemyChase", "BossHover", "EnemyKite"]
var _f := 0
var _fails := 0
var _todo: Array = ORDER.duplicate()
var _kind := ""
var _t := 0
var _p = null
var _e = null
var _d = null
var _states := {}
var _attacks := 0
var _was := ""
var _hits := 0
var _high := 0
var _landed := 0
var _ledge: StaticBody3D = null
var _home := Vector3.ZERO


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _next() -> void:
	if _todo.is_empty():
		print("BOSS POGO %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
		quit(1 if _fails else 0)
		return
	_kind = _todo.pop_front()
	_t = 0
	get_first_node_in_group("Dungeon").sandbox_boss_pit(_kind)


func _find() -> bool:
	_e = null
	for n in get_nodes_in_group("Enemy"):
		if n.get("boss") == true and not n.is_dead and n.scene_file_path.contains(_kind):
			_e = n
	_p = get_first_node_in_group("Player")
	_d = get_first_node_in_group("Dungeon")
	return _e != null and _p != null


func _begin() -> void:
	_states = {}
	_attacks = 0
	_was = ""
	_hits = 0
	_high = 0
	_landed = 0
	_e.health_component.MaxHealth = 1.0e6
	_e.health_component.health = 1.0e6
	_p.health_component.MaxHealth = 1.0e6
	_p.health_component.health = 1.0e6
	_e.state_machine.transition_to("EnemyWander")
	_e.attack_timer = 0.0
	if _ledge:
		_ledge.free()
		_ledge = null
	_over(_head() + 2.5)
	_p.velocity = Vector3.ZERO


func _head() -> float:
	return _e.floor_point().y + _e.body_height + (_e.hover_height if _e.flying else 0.0)


func _over(y: float) -> void:
	_p.global_position = Vector3(_e.global_position.x, y, _e.global_position.z)


func _bounce() -> void:
	_over(_p.global_position.y)
	if _p.is_on_floor():
		_landed += 1
	if _e.height_gap() > 3.5:
		_high += 1
	if _p.velocity.y <= 0.0 and _p.global_position.y < _head() + 1.6:
		_p.global_position.y = _head() + 1.6
		_p.velocity.y = 0.0
		_p.combo_pogo()
		_e.health_component.clear_invuln()
		_e.take_hit(load("res://scripts/Components/attack.gd").new(10.0, _p, 0.0))
		_hits += 1
	_note()


func _note() -> void:
	var s := String(_e.state_machine.current_state.name)
	if _hits > 0:
		_states[s] = int(_states.get(s, 0)) + 1
	if s != _was and not s in IDLE:
		_attacks += 1
	_was = s


func _state_now() -> String:
	return String(_e.state_machine.current_state.name)


func _to_rim() -> void:
	_states = {}
	_p.health_component.health = 1.0e6
	_ledge = StaticBody3D.new()                              # a ledge 6 m up beside it, as high as the pit's doorways
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3, 0.5, 3)
	col.shape = box
	_ledge.add_child(col)
	root.add_child(_ledge)
	_home = _e.global_position
	_ledge.global_position = _e.floor_point() + Vector3(5, 5.75, 0)
	_p.global_position = _ledge.global_position + Vector3.UP * 1.4
	_p.velocity = Vector3.ZERO


func _physics_process(_delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("boss="):
				_todo = [a.trim_prefix("boss=")]
		var sets = load("res://scripts/Player/weapon_movesets.gd").MOVESETS
		_check(sets.keys().filter(func(k): return sets[k].get("down", {}).get("pogo", false)) == ["spear"], "only the spear has a pogo")
		_check(sets.pick.down == sets.pick.air, "the war pick's jump strike is the same looking down")
		game.sandbox_ruin = true
		game.start_sandbox()
	if _f == 60:
		_next()
	if _f > 16000:
		_check(false, "stuck at %s" % _kind)
		quit(1)
		return true
	if _f <= 60 or _kind == "":
		return false
	if _t == 0 and not _find():                                # (an island boss reloads the scene)
		return false
	_t += 1
	if _t == 40:
		_begin()
	elif _t > 40 and _t <= 40 + BOUNCE:
		if not is_instance_valid(_e) or not _find():
			_check(false, "%s is gone" % _kind)
			_next()
			return false
		_bounce()
		if _t == 40 + BOUNCE:
			print("%s: %d bounces, %d%% of the time over 3.5 m up, lost %.0f health, %s" % [_kind, _hits, 100 * _high / BOUNCE, 1.0e6 - _p.health_component.health, str(_states)])
			_check(_landed < 120 and _hits >= 6, "bounced on it the whole time (%d hits)" % _hits)
			_check(int(_states.get("EnemyWander", 0)) < 5, "the first hit wakes it")
			var busy := 0
			for s: String in _states:
				if not s in IDLE:
					busy += int(_states[s])
			_check(_attacks >= 1 and busy > BOUNCE / 3, "it fights back (attacking %d%% of the time)" % (100 * busy / BOUNCE))
			if not _d._pit_gates.is_empty():
				_check(_d._pit_shut, "the gates are shut")
			_to_rim()
	elif _t > 40 + BOUNCE and _t <= 40 + BOUNCE + RIM:
		_note()
		if _t == 40 + BOUNCE + RIM:
			var busy := 0
			for s: String in _states:
				if not s in IDLE:
					busy += int(_states[s])
			print("%s, you up on a ledge: lost %.0f health, %s" % [_kind, 1.0e6 - _p.health_component.health, str(_states)])
			_check(busy > RIM / 4, "it keeps attacking with you up on a ledge (%d%% of the time)" % (100 * busy / RIM))
	elif _t > 40 + BOUNCE + RIM and _t < 40 + BOUNCE + RIM + 40:
		_p.global_position = _ledge.global_position + Vector3.UP * 1.3        # (the Sentry's wind can blow you off it)
		_p.velocity = Vector3.ZERO
		if _t == 40 + BOUNCE + RIM + 10:
			_e.global_position = _home                   # (a flyer may be over the ledge itself: its floor)
			_e.state_machine.transition_to("EnemyWander")
	elif _t > 40 + BOUNCE + RIM + 40:
		_check(_states.size() > 0 and _e.out_of_pit() and _state_now() == "EnemyWander", "unhurt, it waits below for you to come down (%s, provoked %s)" % [_state_now(), _e.provoked])
		_next()
	return false
