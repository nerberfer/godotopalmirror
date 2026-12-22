extends SceneTree
## The Toad Leaper's pounce against real player movement (Drayton, Dec 21 2026: after a timed dodge its body could still
## land on you and do no damage). Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/hop_dodge_test.gd
##   jump, dash:  made 0.25 s before it reaches you: no damage, a counter, and its body never blocks or stands on you
##   early dash:  0.55 s before, on the edge of the window: it follows and hits, or it counts as a clean dodge
##   stand: it hits as its body reaches you; walk: it follows and hits the same way
## Prints one PASS/FAIL line per case.
const CASES := [["warm up", 9.0], ["jump", 0.25], ["dash side", 0.25], ["dash away", 0.25], ["jump", 0.12], ["early dash", 0.55], ["walk", 9.0], ["stand", 9.0]]
var _f := 0
var _game = null
var _p = null
var _e = null
var _hop = null
var _i := -1
var _t := 0
var _acted := false
var _hp := 0.0
var _hit_gap := -1.0       # how far apart the bodies were when it hurt
var _blocked := false
var _start := Vector3.ZERO
var _fails := 0
var _counter := ""
var _held: Array = []


func _release() -> void:
	for a in _held:
		Input.action_release(a)
	_held.clear()


func _press(a: String) -> void:
	Input.action_press(a)
	_held.append(a)


func _gap() -> float:
	var to: Vector3 = _p.global_position - _e.global_position
	return Vector2(to.x, to.z).length() - _e.body_radius - 0.35


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.player_class = "guardian"
		_game.start_sandbox()
	if _f < 50:
		return false
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_game.god = false
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		var ground := StaticBody3D.new()             # its own flat floor: the sandbox has ledges and pillars
		var box := CollisionShape3D.new()
		box.shape = BoxShape3D.new()
		box.shape.size = Vector3(60, 1, 60)
		ground.add_child(box)
		root.add_child(ground)
		ground.global_position = _p.global_position + Vector3.UP * 60.0
		_start = ground.global_position + Vector3.UP * 1.52
		_p.global_position = _start
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("toad", [])
	if _f == 58:
		_e = get_first_node_in_group("Enemy")
		_hop = _e.state_machine.get_node("Hop")
		_e.global_position = _start + Vector3(0, -0.9, -5)
	if _f == 90:
		_next()
	if _f < 91 or _i >= CASES.size():
		return _i >= CASES.size() and _f > 60
	_step()
	return false


func _next() -> void:
	_release()
	_i += 1
	_t = 0
	_acted = false
	_hit_gap = -1.0
	_blocked = false
	_counter = ""
	if _i >= CASES.size():
		quit(1 if _fails > 0 else 0)
		return
	_p.global_position = _start
	_p.velocity = Vector3.ZERO
	_p.melee.cancel()
	_p.melee._last_move = ""
	_p.melee._counter_kind = ""
	_p.melee._counter_pending = false
	_p.health_component.clear_invuln()
	_hp = _p.health_component.health
	var f: Vector3 = -(_p.get_node("Head") as Node3D).global_transform.basis.z
	f.y = 0.0
	_e.global_position = _start + f.normalized() * 5.0 + Vector3.DOWN
	_e.velocity = Vector3.ZERO
	_e.close_weak()
	_e._hard_stun = 0.0
	_e.state_machine.transition_to("EnemyChase")
	_hop.chained = true
	_e.state_machine.transition_to("Hop")


func _step() -> void:
	_t += 1
	var kind: String = CASES[_i][0]
	var air: bool = _hop._phase == _hop.Phase.AIR
	if kind == "walk" and air and not _acted:
		_acted = true
		_press("right")
	if air and _hop._air_t > 0.05 and not _acted and _e.strike_in <= float(CASES[_i][1]) and kind != "stand":
		_acted = true
		if kind == "jump":
			_press("jump")
		else:
			_press("back" if kind == "dash away" else "right")
			_press("sprint")
	elif _acted and kind != "walk" and _t % 6 == 0:
		_release()
	if _p.melee._counter_kind != "":
		_counter = _p.melee._counter_kind
	if _p.health_component.health < _hp and _hit_gap < -0.9:
		_hit_gap = _gap()
	for b in [_p, _e]:
		for k in b.get_slide_collision_count():
			if _t > 10 and b.get_slide_collision(k).get_collider() == (_e if b == _p else _p):
				_blocked = true
	if _e.state_machine.current_state != _hop and _t > 90 or _t > 260:
		var hurt: bool = _p.health_component.health < _hp
		var dodge: bool = kind in ["jump", "dash side", "dash away"]
		if _i == 0:
			_next()                                  # the first one only settles everything on the test floor
			return
		var ok: bool = (not hurt and not _blocked and _counter != "" and _gap() > 0.0) if dodge else (hurt and _hit_gap < (1.3 if kind in ["walk", "early dash"] else 0.35))
		if kind == "early dash":
			ok = ok or (not hurt and not _blocked and _counter != "")
		_fails += 0 if ok else 1
		print("HOP %s %s (%.2f s before): hurt %s, counter '%s', bodies touched %s, %s, ends %.1f m away" % ["PASS" if ok else "FAIL", kind,
				float(CASES[_i][1]), hurt, _counter, _blocked, "gap at the hit %.2f m" % _hit_gap if hurt else "-", _gap()])
		_next()
