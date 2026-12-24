extends SceneTree
## Real swings at the Elder Burrower on its back, in the boss pit: from 8 sides, standing against its body and looking
## at the nearest stretch of it, then level ahead: every one lands (Drayton, Dec 22 2026: "when on the ground flailing i
## can't hit him"). And a boss in its pit looks at you whichever way its body was put in.
## OLD=1: without Enemy.parts, to see it fail.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/burrower_lie_test.gd
var _f := 0
var _p = null
var _e = null
var _fails := 0
var _i := -1
var _t := 0
var _hp := 0.0
var _hits := [0, 0]
var _pos := Vector3.ZERO
var _offs := []


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	_fails += int(not ok)


func _look(at: Vector3) -> void:
	var to: Vector3 = at - _p.camera.global_position
	_p.get_node("Head").global_rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())


func _physics_process(_delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if _f == 3:
		game.set_meta("ruin_seed", 8)
		game.start_sandbox()
	if _f == 20:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("burrower_boss")
	if _f < 80:
		return false
	if _f == 80:
		_p = get_first_node_in_group("Player")
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		for n in get_nodes_in_group("Enemy"):
			if n.boss:
				_e = n
			else:
				n.queue_free()
		_e.health_component.MaxHealth = 1.0e6
		_e.health_component.health = 1.0e6
		_e.state_machine.transition_to("EnemyChase")
		_e.attack_timer = 1.0e6
		_e.get_node("Boss").set_process(false)
		return false
	# facing: the body turned four ways, the model keeps to the same side of the line to the player
	if _f <= 380:
		_e.attack_timer = 1.0e6
		var k := (_f - 81) / 75
		if (_f - 81) % 75 == 0:
			_e.global_rotation.y = TAU * k / 4.0
		if (_f - 81) % 75 == 74:
			var m = _e.model
			var fwd: Vector3 = m._model.global_transform.basis * m.forward
			fwd.y = 0.0
			_offs.append(rad_to_deg(fwd.signed_angle_to(_e.direction_to_player(), Vector3.UP)))
			if k == 3:
				var spread := 0.0
				for o in _offs:
					spread = maxf(spread, absf(wrapf(o - _offs[3], -180.0, 180.0)))
				_check(spread < 30.0, "turned any way in its pit, the model faces you the same (%s deg off its mouth's line)" % str(_offs.map(func(o): return roundi(o))))
		return false
	if _f == 381:
		_e.state_machine.transition_to("Beach")
		_e.state_machine.get_node("Beach").lie_time = 60.0
		if OS.get_environment("OLD") != "":
			_e.get_node("Boss").set_physics_process(false)
	if _f < 381 + 100:
		return false
	if _i >= 16:
		_check(_hits[0] == 8, "looking at its body: %d of 8 swings land" % _hits[0])
		_check(_hits[1] == 8, "looking level ahead at it: %d of 8 land" % _hits[1])
		print("BURROWER LIE %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
		quit(0 if _fails == 0 else 1)
		return true
	_t -= 1
	var pts: PackedVector3Array = _e.get_node("Boss").body_points()
	if _t <= 0:
		if _i >= 0 and _e.health_component.health < _hp:
			_hits[_i % 2] += 1
		elif _i >= 0:
			print("    miss: side %d, %s" % [_i / 2, "body" if _i % 2 == 0 else "level"])
		_i += 1
		_t = 75
		_p.melee.cancel()
		# out from the middle on this side until just clear of its body
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * (_i / 2) / 8.0)
		var d := 0.0
		for q in pts:
			var o: Vector3 = q - _e.global_position
			o.y = 0.0
			var across: float = absf(o.cross(dir).y)
			if across < 1.0 and o.dot(dir) > 0.0:
				d = maxf(d, o.dot(dir) + sqrt(1.0 - across * across))
		_pos = _e.global_position + dir * maxf(d, 1.8) + Vector3.UP
		_hp = _e.health_component.health
	_p.global_position = _pos
	_p.velocity = Vector3.ZERO
	var near: Vector3 = pts[0]
	for q in pts:
		if q.distance_to(_pos) < near.distance_to(_pos):
			near = q
	if _i % 2 == 1:
		near.y = _p.camera.global_position.y - 0.7
	_look(near)
	if _t == 70:
		_p.melee.press()
	return false
