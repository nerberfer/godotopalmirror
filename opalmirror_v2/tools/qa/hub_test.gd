extends SceneTree
## The hub: the round hall and its movement course (scripts/World/hub.gd).
##   hall:     you arrive on its floor with the dummy, three stands, nine figures; it counts as no run and no floor
##   classes:  Interact at a stand puts that class's kit in your hands, and the save remembers it
##   book:     opens the past runs over a paused game, and closing them resumes it
##   course:   a bot runs it from the right-hand door to the left one with a class's bare kit: the clock runs from line to
##             line, the best is kept per class; a fall costs only time, back to the last safe isle
##   round:    the up-and-over jumps in the hall (pier, three hanging platforms)
##   ways out: the mirror begins a run as your class, leaving it and winning lead back, the cracked mirror is the sandbox
## Usage: godot --headless --path . -s tools/qa/hub_test.gd      HUB_CLASS=arcanist: the course with another class
##   HUB_DEBUG=1 prints the bot's way.
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
var DIR := "user://saves_hub_test_%d" % OS.get_process_id()
const FEET := 1.15
## The course: at `s`, do this.
const MOVES := [[7.6, "jump"], [15.2, "jump"], [21.8, "jump"], [28.2, "jump"], [36.3, "slide"], [43.3, "jump"], [51.6, "wait"],
	[68.8, "dashjump"], [82.3, "jump"], [91.0, "kick"], [99.4, "slide"], [106.8, "jump"]]
## ... and the way there, s and off.
const WAY := [[14.6, 1.8], [21.2, -1.8], [27.6, 1.7], [35.0, 0.0], [44.0, 0.0], [50.9, 0.0], [54.0, 0.0], [57.0, 0.0], [60.0, 0.0], [63.0, 0.0], [67.5, 0.0],
	[81.3, 0.0], [89.0, 0.3], [92.6, 1.3], [98.6, -1.2], [101.0, 0.0], [104.0, 0.0], [107.0, 0.0], [112.0, 0.0], [117.0, 0.0], [121.0, 0.0]]
var _g
var _p
var _hub
var _fail := false
var _started := false
var _hold := {}


func _check(name: String, ok: bool, info: String = "") -> void:
	print("HUB %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_fail = _fail or not ok


func _process(_d: float) -> bool:
	_g = root.get_node_or_null("Game")
	if _g != null and not _started:
		_started = true
		_run()
	return false


func _physics_process(_d: float) -> bool:
	for a: String in _hold.keys():
		_hold[a] -= 1
		if _hold[a] <= 0:
			Input.action_release(a)
			_hold.erase(a)
	return false


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _tap(a: String, n: int) -> void:
	Input.action_press(a)
	_hold[a] = n


func _let_go() -> void:
	_hold.clear()
	for a in ["forward", "back", "jump", "sprint", "slide", "interact"]:
		Input.action_release(a)


func _find() -> void:
	await _ticks(40)
	_p = get_first_node_in_group("Player")
	_hub = get_first_node_in_group("Hub")


func _stand(at: Vector3, look: Vector3) -> void:
	_p.global_position = at + Vector3.UP * (FEET + 0.03)
	_p.velocity = Vector3.ZERO
	_look(look)
	await _ticks(6)


func _look(to: Vector3) -> void:
	var d: Vector3 = to - _p.global_position
	_p.get_node("Head").rotation.y = atan2(-d.x, -d.z)


func _interact() -> void:
	await process_frame
	Input.action_press("interact")
	await process_frame
	await process_frame
	Input.action_release("interact")
	await process_frame


func _run() -> void:
	await _ticks(3)
	DirAccess.remove_absolute(DIR + "/save_1/progress.json")
	SaveSlots.dir = DIR
	_g.open_slot(1)
	_g.player_class = "guardian"
	_g.go_hub()
	await _find()
	_check("you arrive in the hall", _g.hub and _hub != null and _p.is_on_floor() and absf(_p.global_position.y - FEET) < 0.2 and not _g.run_live, str(_p.global_position))
	_check("the dummy stands in the middle", _hub.dummy.global_position.length() < 0.3, str(_hub.dummy.global_position))
	_check("with the dummy, the stands and the figures", _hub.dummy.dummy and _hub.stands.size() == 3 and _hub.figures.size() == 9)

	var st = _hub.stands["grappler"]
	await _stand(st.global_position + st.global_transform.basis.z * 1.5, st.global_position)
	_check("its stand says what it does", st.inside and st.tag.text.ends_with("Take up the Grappler") and _hub._card.visible, st.tag.text)
	await _interact()
	_check("and puts the class in your hands", _g.player_class == "grappler" and _g.equipped.hook != null and _g.equipped.face == null and _g.hub
			and SaveSlots.read(1).get("class") == "grappler" and _p.viewmodel._off != null)
	_check("full health for it", is_equal_approx(_p.health_component.health, float(_g.stats.max_health)), "%s / %s" % [_p.health_component.health, _g.stats.max_health])

	await _stand(_hub.book.global_position + _hub.book.global_transform.basis.z * 1.4, _hub.book.global_position)
	await _interact()
	_check("the book opens past runs", _hub.hud._run_log.visible and paused)
	_hub.hud._run_log.close()
	await _ticks(2)
	_check("closing it goes back", not paused and not _hub.hud._menu_open)
	_hub.hud._open_pause()
	var words: Array = _hub.hud._pause_panel.list.rows.map(func(r): return r.label.text)
	_check("the pause menu fits the hub", words == ["Resume", "Settings", "Change Save", "Quit"], str(words))
	_hub.hud._close_pause()

	var cls := OS.get_environment("HUB_CLASS") if OS.has_environment("HUB_CLASS") else "guardian"
	_hub.take(cls)
	await _course(cls)
	await _hall_round()

	await _stand(RuinHub.MIRROR + Vector3(0, 0, 1.5), RuinHub.MIRROR)
	await _interact()
	await _find()
	_check("the mirror begins a run as your class", _g.run_live and not _g.hub and _g.player_class == cls and _g.floor_num == 1 and _hub == null)
	_g.island = true
	_g.next_floor()
	await process_frame
	var end = get_first_node_in_group("HUD")._death_panel
	_check("winning offers the hub first", end.visible and end.list.rows[0].label.text == "Return to the Hub")
	end.list.rows[0].button.pressed.emit()
	await _find()
	_check("and it leads there", _g.hub and _hub != null and not paused and SaveSlots.read(1).wins.get(cls, 0) == 1)
	var at := RuinHub.cracked()
	await _stand(at * 0.93, at)
	await _interact()
	await _ticks(30)
	_check("the cracked mirror is the sandbox", _g.sandbox and not _g.hub)
	_g.close_slot()
	for f in DirAccess.get_files_at(DIR + "/save_1"):
		DirAccess.remove_absolute(DIR + "/save_1/" + f)
	DirAccess.remove_absolute(DIR + "/save_1")
	DirAccess.remove_absolute(DIR)
	print("HUB ", "FAILED" if _fail else "OK")
	quit(1 if _fail else 0)


func _course(cls: String) -> void:
	# a fall first: back on the last safe isle, unhurt
	var safe: Vector3 = RuinHub.SAFE[1]
	await _stand(RuinHub.at(safe.x, safe.y, safe.z), RuinHub.at(40.0))
	await _ticks(10)
	var hp: float = _p.health_component.health
	_p.global_position = RuinHub.at(50.5, 0.0, 1.5 + FEET)
	await _ticks(40)
	_p.global_position = RuinHub.at(47.0, 0.0, -3.0)
	await _ticks(140)
	_check("a fall puts you back on the last safe isle, unhurt", _p.global_position.distance_to(RuinHub.at(safe.x, safe.y, safe.z + FEET)) < 1.5 and _p.health_component.health == hp, str(_p.global_position))
	_check("the low stone can't be walked under", not _p.test_move(Transform3D(Basis(), RuinHub.at(36.6, 0.0, 1.6 + FEET)), Vector3.ZERO)
			and _p.test_move(Transform3D(Basis(), RuinHub.at(37.0, 0.0, 1.6 + FEET)), RuinHub.at(41.0) - RuinHub.at(37.0)))

	await _stand(RuinHub.round_at(RuinHub.DOORS[0], 13.0), RuinHub.round_at(RuinHub.DOORS[0], 20.0))
	_p.stamina = _p._stamina_max()
	_check("no clock in the hall", _hub.time < 0.0)
	Input.action_press("forward")
	var next := 0
	var act := ""
	var act_t := 0
	var started := false
	var kept := 0.0
	var falls := 0
	var was := 0.0
	var kicked := 0
	var debug := OS.has_environment("HUB_DEBUG")
	for i in 60 * 60:
		await physics_frame
		var w: Vector2 = RuinHub.where(_p.global_position)
		var feet: float = _p.global_position.y - FEET
		if debug and i % 10 == 0:
			print("  s %.1f off %.1f feet %.2f v %.1f vy %.1f floor %s st %.1f %s" % [w.x, w.y, feet, Vector2(_p.velocity.x, _p.velocity.z).length(), _p.velocity.y, _p.is_on_floor(), _p.stamina, act], " yaw %.2f back %s fwd %s" % [_p.get_node("Head").rotation.y, Input.is_action_pressed("back"), Input.is_action_pressed("forward")])
		if act != "wait" and w.x > 70.0 and w.x < 96.0:       # (carrying a dash: pull back)
			var fast: bool = Vector2(_p.velocity.x, _p.velocity.z).length() > 7.5 and w.x > 79.5 and not _p.is_on_floor()
			(Input.action_press if fast else Input.action_release).call("back")
			(Input.action_release if fast else Input.action_press).call("forward")
		if _hub.time >= 0.0:
			started = true
			kept = _hub.time
		if w.x < was - 1.0 and w.y > -6.0:          # (put back: take the last moves again)
			falls += 1
			while next > 0 and float(MOVES[next - 1][0]) > w.x:
				next -= 1
			act = ""
			Input.action_press("forward")
			print("  fell after s %.1f" % was)
		was = w.x
		# where to: into the gallery, round it, and out at the far door
		if w.y < -4.5 and w.x < 20.0:
			_look(RuinHub.at(0.5, -3.0))
		elif w.x < RuinHub.END - 5.0:
			for m: Array in WAY:
				if m[0] > w.x + 0.5:
					_look(RuinHub.at(m[0], m[1]))
					break
		else:
			var line := RuinHub.round_at(RuinHub.DOORS[1], 1.0)
			_look(RuinHub.round_at(RuinHub.DOORS[1], 8.0) if (_p.global_position - line * _p.global_position.dot(line)).slide(Vector3.UP).length() < 0.8 else RuinHub.at(RuinHub.END, -1.5))
		if act == "" and next < MOVES.size() and w.y > -6.5 and w.x >= float(MOVES[next][0]) and _p.is_on_floor():
			act = MOVES[next][1]
			act_t = 0
			next += 1
			match act:
				"jump", "kick": _tap("jump", 16)
				"dashjump": _tap("sprint", 2)
				"slide": _tap("slide", 45)
			kicked = 0
		elif act == "wait":                          # for the first swinging stone to be well out to one side as you pass
			var first = _hub.swings[0]
			var due: float = (float(RuinHub.SWING[0]) - w.x) / 6.2 + (0.06 if _p.velocity.length() < 1.0 else 0.0)
			if absf(first.off(due)) > 3.2:
				Input.action_press("forward")
				act = ""
			elif w.x > 52.2:
				Input.action_release("forward")
		elif act != "":
			act_t += 1
			if act == "dashjump" and act_t == 4:
				_tap("jump", 16)
			if act == "kick" and kicked == 0 and act_t > 16:
				kicked = 1 if w.y > 1.25 and w.x > 93.0 else 0
				if kicked == 1:
					_tap("jump", 12)
			if act == "kick" and kicked == 0:
				_look(RuinHub.at(w.x + 4.0, 3.0))
			if act_t > 12 and (_p.is_on_floor() or act == "slide"):
				act = ""
		_mantle()
		if w.y < -17.0 and w.x > 100.0:
			break
		if falls > 4:
			break
	_let_go()
	var out: Vector3 = _p.global_position
	_check("the bot runs the course into the hall by the other door", RuinHub.where(out).y < -16.5 and RuinHub.where(out).x > 100.0 and falls == 0, "at %s, %d falls" % [out.snapped(Vector3.ONE * 0.1), falls])
	_check("the clock ran and the best is kept for the class", started and _hub.time < 0.0 and _g.course_best() > 5.0
			and is_equal_approx(float(SaveSlots.read(1).course_2.get(cls, 0.0)), _g.course_best()), "%s, %.1f s last seen" % [_hub.clock(_g.course_best()), kept])
	_check("a slower time doesn't replace it", not _g.course_done(_g.course_best() + 1.0) and _g.course_done(_g.course_best() - 0.5))


## In the air at a ledge: press jump again, as a player has to.
func _mantle() -> void:
	var f: Vector3 = -(_p.get_node("Head") as Node3D).global_transform.basis.z
	if not _p.is_on_floor() and _p._mantle_t <= 0.0 and _p.velocity.y < 1.0 and Input.is_action_pressed("forward") \
			and not _hold.has("jump") and not _p._ledge(Vector2(f.x, f.z).normalized()).is_empty():
		_tap("jump", 2)


func _hall_round() -> void:
	var stops: Array = [Vector3(RuinHub.PIER.x, 0, RuinHub.PIER.z) + Vector3(2.6, 0, 1.2), RuinHub.PIER]
	stops.append_array(RuinHub.HUNG)
	var got := 0
	for i in stops.size() - 1:
		var from: Vector3 = stops[i]
		var to: Vector3 = stops[i + 1]
		var dir := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
		await _stand(from - dir * (0.9 if i > 0 else 0.0), to)
		await _ticks(20)
		Input.action_press("forward")
		var ok := false
		for k in 150:
			await physics_frame
			var gone: float = (_p.global_position - from).dot(dir)
			if _p.is_on_floor() and k > 2 and (gone > 1.05 if i > 0 else gone > 0.6) and not _hold.has("jump") and k < 60:
				_tap("jump", 16)
			_mantle()
			if _p.is_on_floor() and Vector2(_p.global_position.x - to.x, _p.global_position.z - to.z).length() < 1.9 and absf(_p.global_position.y - FEET - to.y) < 0.35:
				ok = true
				break
		_let_go()
		got += int(ok)
		if not ok:
			print("  no jump from %s to %s, at %s" % [from, to, _p.global_position])
	_check("every jump of the round over the fight can be made", got == stops.size() - 1, "%d of %d" % [got, stops.size() - 1])
