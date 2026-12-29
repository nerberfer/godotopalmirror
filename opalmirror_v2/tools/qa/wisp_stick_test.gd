extends SceneTree
## The Unbroken Wisp's upright ring (RingShot GATE) never sticks to you: you dash at it sooner or later, run at it, slide at it, on the
## floor and up in the air, thrown and burst out, and it may stay on you (its curtain within REACH of you) for only a moment.
##   godot --headless --path . --fixed-fps 60 -s tools/qa/wisp_stick_test.gd      QA_LOG=1 prints each
## (No class names in here: a -s script that names one compiles it before the autoloads exist.)
const REACH := 0.5                # m
const MOST := 0.25                # s
const WAYS := ["dash", "run", "slide", "stand", "run+dash"]
const WHEN := [0.7, 0.55, 0.4, 0.25, 0.12]     # s before it is due that the move is made
var _f := 0
var _p = null
var _cases := []
var _k := -1
var _s = null
var _t := 0.0
var _on := 0.0
var _hp := 0.0
var _fails := 0
var _idle := true
var _worst := 0.0


func _physics_process(delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null or _f < 3:
		return false
	if _f == 3:
		game.player_class = "guardian"
		game.sandbox_ruin = true
		game.start_sandbox()
		return false
	if _f == 30:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("wisp_boss")
	if _f < 110:
		return false
	if _f == 110:
		_p = get_first_node_in_group("Player")
		game.god = false
		for n in get_nodes_in_group("Enemy"):
			n.process_mode = Node.PROCESS_MODE_DISABLED
			n.visible = false
			n.global_position.y -= 60.0
		for air in [false, true]:
			for wide in [false, true]:
				for w in WAYS:
					for at in (WHEN if w in ["dash", "slide", "run+dash"] else [0.7]):
						if not (air and (wide or w in ["slide", "run", "run+dash"])):
							_cases.append([air, wide, w, at])
	if _idle:
		return _next()
	_t += delta
	var c: Array = _cases[_k]
	if c[0]:
		_p._hang_t = 0.2
	var left: float = 0.75 - _t
	var go: bool = left <= c[3]
	if c[2] != "stand" and (go or c[2] == "run+dash"):
		Input.action_press("forward")
	if go and c[2].ends_with("dash"):
		Input.action_press("sprint")
	if go and c[2] == "slide":
		Input.action_press("slide")
	if is_instance_valid(_s) and _s._fade < 0.0:
		var gap: float = _s._gap(_p)
		if absf(gap) < REACH:
			_on += delta
	if _t > 1.6:
		for a in ["forward", "sprint", "slide"]:
			Input.action_release(a)
		var hit: bool = _p.health_component.health < _hp - 0.01
		_worst = maxf(_worst, _on)
		if _on > MOST:
			_fails += 1
		if _on > MOST or OS.get_environment("QA_LOG") != "":
			print("%s %-5s %-6s %-9s %.2f before: on you %.2f s, %s" % ["  FAIL" if _on > MOST else "  ok  ", "air" if c[0] else "floor", "burst" if c[1] else "thrown", c[2], c[3], _on, "hit" if hit else "clear"])
		if is_instance_valid(_s):
			_s.queue_free()
		_idle = true
	return false


func _next() -> bool:
	_k += 1
	_idle = false
	if _k >= _cases.size():
		print("%d ways into the curtain, longest on you %.2f s" % [_cases.size(), _worst])
		print("WISP STICK %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
		quit(0 if _fails == 0 else 1)
		return true
	var c: Array = _cases[_k]
	var h := 1.0 + (5.0 if c[0] else 0.0)
	_p.global_position = Vector3(0, h, 3.0)
	_p.velocity = Vector3.ZERO
	_p.health_component.MaxHealth = 1.0e6
	_p.health_component.health = 1.0e6
	_hp = 1.0e6
	_p.stamina = 3.0
	_p._blown_t = 0.0
	_p._dash_cd = 0.0
	_p._air_dashes = 1
	_p.melee._last_move_ago = 99.0
	(_p.get_node("Head") as Node3D).global_rotation.y = 0.0
	_s = load("res://scripts/Enemies/ring_shot.gd").new()
	_s.kind = 2
	_s.wide = c[1]
	_s.damage = 10.0
	_s.floor_y = h - 1.0
	_s.from = Vector3(0, h, -0.5 if c[1] else -3.0)
	_s.look = null
	_p.get_parent().add_child(_s)
	_t = 0.0
	_on = 0.0
	return false
