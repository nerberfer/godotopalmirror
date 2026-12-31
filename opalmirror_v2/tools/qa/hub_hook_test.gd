extends SceneTree
## The Grappler's movement course in the hub (RuinHub.HOOK_*), run by a bot with real input: a swing, the wall you are pulled up, two swings,
## round the pillars of the low hall, the slamming stones, the window, the last swing. The clock runs from line to line, the best is kept
## apart from the old course's, and each part can't be done without the hook.
## QA_FROM=80 starts it there (s), QA_LOG=1 prints the flight.
## godot --headless --path . --fixed-fps 60 -s tools/qa/hub_hook_test.gd
const FEET := 1.15
## At s, on the ground: [s, off] to run at; "hook": jump, then [s, off, y] to fire at, held (or a tap), let go past `off_at`.
const STEPS := [
	{"to": 28.5, "jump": 7.8, "hook": [17.5, -2.0, 11.8], "off_at": 20.0, "land": 35.0},
	{"to": 41.0, "jump": 34.9, "hook": [42.0, 0.0, 5.2], "tap": true, "up": true},
	{"to": 62.0, "jump": 44.3, "hook": [55.0, -2.0, 11.8], "off_at": 58.0},
	{"to": 79.0, "jump": 0.0, "hook": [71.0, -2.0, 11.8], "off_at": 74.0, "land": 84.0},
	{"to": 97.0, "jump": 83.9, "hook": [92.5, 1.5, 3.4], "off_at": 94.0, "key": "left"},
	{"to": 110.0, "jump": 0.0, "hook": [102.5, -1.5, 3.4], "off_at": 104.5, "key": "right", "land": 124.0},
	{"to": 128.0, "jump": 124.9, "slams": true},
	{"to": 141.0, "jump": 137.8},
	{"to": 156.0, "jump": 144.8, "hook": [157.0, 0.0, 4.7], "tap": true, "up": true},
	{"to": 183.0, "jump": 158.2, "hook": [170.0, -2.0, 11.8], "off_at": 175.0},
]
var _stone
var _g
var _p
var _hub
var _began := false
var _fail := false
var _log := OS.get_environment("QA_LOG") != ""


func _check(label: String, ok: bool, info := "") -> void:
	print("HOOKCOURSE %s %s %s" % ["PASS" if ok else "FAIL", label, info])
	_fail = _fail or not ok


func _process(_d: float) -> bool:
	_g = root.get_node_or_null("Game")
	if _g != null and not _began:
		_began = true
		_run()
	return false


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _look(to: Vector3) -> void:
	var d: Vector3 = to - _p.camera.global_position
	_p.head.rotation.y = atan2(-d.x, -d.z)
	_p.camera.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _free() -> void:
	for a in ["forward", "back", "jump", "block", "left", "right"]:
		Input.action_release(a)


func _run() -> void:
	await _ticks(3)
	_stone = load("res://scripts/World/Ruin/ruin_hub.gd")
	_g.player_class = "grappler"
	_g.go_hub()
	await _ticks(60)
	_p = get_first_node_in_group("Player")
	_hub = get_first_node_in_group("Hub")
	_check("the Grappler's course stands in the gallery", _stone.hooked and _hub.slams.size() == 3 and _hub.swings.is_empty())
	print("  hook range %.1f, cooldown %.1f, reel %.1f" % [_g.stats.hook_range, _g.stats.hook_cd, _g.stats.hook_reel])
	var from := float(OS.get_environment("QA_FROM")) if OS.has_environment("QA_FROM") else 2.0
	var y := 0.0
	for i: Array in _stone.HOOK_ISLES:
		if from >= i[0] and from <= i[1]:
			y = i[4]
	_p.global_position = _stone.at(from, 0.0, y + FEET + 0.05)
	_p.velocity = Vector3.ZERO
	await _ticks(10)
	var i := 0
	while i < STEPS.size() and STEPS[i].to < from:
		i += 1
	var state := "run"
	var t := 0
	var done := false
	var clocked := 0.0
	var fell := ""
	var was := from
	var held := 0
	var first := i
	for f in 60 * 80:
		await physics_frame
		t += 1
		var w: Vector2 = _stone.where(_p.global_position)
		if _hub.time >= 0.0:
			clocked = _hub.time
		if w.x < was - 100.0:
			done = true
			break
		if w.x < was - 20.0:
			fell = "after s %.1f, step %d %s" % [was, i, state]
			break
		was = w.x
		if _log and f % 6 == 0:
			print("  %d %s s %.1f off %.1f feet %.2f v %.1f hook '%s' x%d floor %s" % [i, state, w.x, w.y, _p.global_position.y - FEET, _p.velocity.length(), _p._hook_state, _p.hook_charges, _p.is_on_floor()])
		if i >= STEPS.size():
			_look(_stone.at(w.x + 5.0, 0.0, 1.5))
			Input.action_press("forward")
			continue
		var s: Dictionary = STEPS[i]
		match state:
			"run":
				var ready: bool = _p.hook_charges > 0 or not s.has("hook")
				if s.has("slams"):
					for k in 50:
						var ds := k * 0.25 + 1.0
						for early: float in [-0.05, 0.1, 0.25]:
							for ram in _hub.slams:
								ready = ready and not ram.hits(_stone.at(w.x + ds, 0.0, 1.5), ds / 6.1 + early)
				var there: bool = w.x >= float(s.jump) - 0.1
				if s.jump == 0.0 and not _p.is_on_floor():
					state = "air"
					t = 0
					continue
				_look(_stone.at(minf(w.x + 3.0, maxf(float(s.jump), w.x + 0.6)), 0.0, _p.camera.global_position.y))
				if there and not ready:
					Input.action_release("forward")
					continue
				Input.action_press("forward")
				if there and _p.is_on_floor():
					Input.action_press("jump")
					state = "air"
					t = 0
			"air":
				if t == 12:
					Input.action_release("jump")
				if s.has("hook"):
					var h: Array = s.hook
					_look(_stone.at(h[0], h[1], h[2]))
					if t >= 8 and _p.hook_charges > 0 and _p._hook_state == "":
						if s.has("key"):
							Input.action_press(s.key)
						Input.action_press("block")
						state = "rope"
						t = 0
						held = 0
				else:
					_look(_stone.at(w.x + 3.0, 0.0, _p.camera.global_position.y))
					if t > 12 and _p.is_on_floor():
						state = "run"
						i += 1
			"rope":
				var h: Array = s.hook
				if s.has("tap"):
					if t == 4:
						Input.action_release("block")
					if t > 6 and _p._hook_state == "":       # at the wall: up and over it
						var dir: Vector3 = _stone.way(w.x)
						_look(_stone.at(w.x + 4.0, 0.0, _p.camera.global_position.y))
						if _p._mantle_t <= 0.0 and not _p.is_on_floor():
							if t % 4 == 0 and not _p._ledge(Vector2(dir.x, dir.z).normalized()).is_empty():
								Input.action_press("jump")
							else:
								Input.action_release("jump")
						if _p.is_on_floor():
							Input.action_release("jump")
							state = "run"
							i += 1
				else:
					if _p._hook_state == "swing":
						held += 1
					_look(_stone.at(w.x + 5.0, 0.0, _p.camera.global_position.y))
					if held > 0 and (w.x >= float(s.off_at) or _p._hook_state != "swing") or t > 240:
						_free()
						Input.action_press("forward")
						state = "off"
						t = 0
			"off":
				_look(_stone.at(w.x + 4.0, 0.0, _p.camera.global_position.y))
				var over: bool = w.x + Vector2(_p.velocity.x, _p.velocity.z).length() * 0.35 > float(s.get("land", 999.0)) - 1.0
				(Input.action_press if over else Input.action_release).call("back")
				(Input.action_release if over else Input.action_press).call("forward")
				var next: Dictionary = STEPS[i + 1] if i + 1 < STEPS.size() else {}
				if _p.is_on_floor() and t > 2:
					Input.action_release("back")
					state = "run"
					i += 1
				elif next.get("jump", 1.0) == 0.0:
					state = "air"
					t = 7
					i += 1
	_free()
	_check("a bot runs it from start to finish without a fall", done, fell if fell != "" else "at step %d, %.1f s" % [i, clocked])
	if first == 0:
		_check("its time is kept, apart from the old course's", done and _g.course_best() > 10.0 and _g._course_key() == "course_hook", "%.2f s" % _g.course_best())
	_p.global_position = _stone.at(20.0, 0.0, -2.0)       # falling, on a rope
	_p._hook_point = _stone.at(26.0, 0.0, 12.0)
	_p._hook_state = "swing"
	_p.global_position.y = -6.0
	await _ticks(20)
	_check("a fall on the rope lets go of it and puts you back at the start", _p._hook_state == "" and _hub.time < 0.0 and _stone.where(_p.global_position).x < 5.0 and _p.hook_charges == int(_g.stats.hook_charges))
	print("HOOKCOURSE ", "FAILED" if _fail else "OK")
	quit(1 if _fail else 0)

