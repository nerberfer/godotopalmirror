extends SceneTree
## The hub: the round hall and its movement course (scripts/World/hub.gd).
##   hall:     you arrive on its floor with the dummy, three stands, nine figures; it counts as no run and no floor
##   classes:  Interact at a stand puts that class's kit in your hands, and the save remembers it
##   book:     opens the past runs over a paused game, and closing them resumes it
##   course:   a bot runs it from the right-hand door to the left one with a class's bare kit: the clock runs from line to
##             line, the best is kept per class; a fall costs nothing but time
##   round:    the up-and-over jumps in the hall (pier, three hanging platforms)
##   ways out: the mirror begins a run as your class, leaving it and winning lead back, the cracked mirror is the sandbox
## Usage: godot --headless --path . -s tools/qa/hub_test.gd      HUB_CLASS=arcanist: the course with another class
##   HUB_DEBUG=1 prints the bot's way.
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
var DIR := "user://saves_hub_test_%d" % OS.get_process_id()
const FEET := 1.15
## The course: at `s`, do this.
const MOVES := [[7.6, "jump"], [16.3, "jump"], [24.9, "jump"], [31.0, "slide"], [40.9, "jump"], [50.2, "jump"],
	[56.7, "dashjump"], [69.6, "dashjump"], [82.6, "slide"], [89.3, "jump"]]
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
	# a fall first: back on the last isle, unhurt
	await _stand(RuinHub.at(14.5, 1.0, 0.6), RuinHub.at(20.0))
	await _ticks(30)
	var hp: float = _p.health_component.health
	_p.global_position = RuinHub.at(19.0, 0.0, -3.0)
	await _ticks(140)
	_check("a fall puts you back unhurt", _p.global_position.distance_to(RuinHub.at(14.5, 1.0, 0.6 + FEET)) < 1.5 and _p.health_component.health == hp, str(_p.global_position))

	await _stand(Vector3(20.0, 0, 0), Vector3(30, 0, 0))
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
	var debug := OS.has_environment("HUB_DEBUG")
	for i in 60 * 45:
		await physics_frame
		var w: Vector2 = RuinHub.where(_p.global_position)
		var feet: float = _p.global_position.y - FEET
		if debug and i % 15 == 0:
			print("  s %.1f off %.1f feet %.2f v %.1f vy %.1f floor %s %s" % [w.x, w.y, feet, Vector2(_p.velocity.x, _p.velocity.z).length(), _p.velocity.y, _p.is_on_floor(), act])
		if _hub.time >= 0.0:
			started = true
			kept = _hub.time
		if w.x < was - 1.0 and w.y > -6.0:          # (put back: take the last move again)
			falls += 1
			while next > 0 and float(MOVES[next - 1][0]) > w.x:
				next -= 1
			print("  fell short after s %.1f (%s)" % [was, act])
		was = w.x
		# where to: into the gallery, round it, and out at the far door
		if w.y < -4.5 and w.x < 20.0:
			_look(RuinHub.at(0.5, -3.0))
		elif w.x < RuinHub.END - 4.0:
			var ahead := w.x + 3.5
			var off := 0.0
			for isle: Array in RuinHub.ISLES:
				if ahead > float(isle[0]) - 3.0 and ahead < float(isle[1]):
					off = isle[2]
					break
			_look(RuinHub.at(ahead, off))
		else:
			_look(Vector3(-20, 0, 0) if absf(_p.global_position.z) < 1.0 else RuinHub.at(RuinHub.END, -1.0))
		if act == "" and next < MOVES.size() and w.y > -6.5 and w.x >= float(MOVES[next][0]) and _p.is_on_floor():
			act = MOVES[next][1]
			act_t = 0
			next += 1
			match act:
				"jump": _tap("jump", 16)
				"dashjump": _tap("sprint", 2)
				"slide": _tap("slide", 45)
		elif act != "":
			act_t += 1
			if act == "dashjump" and act_t == 4:
				_tap("jump", 16)
			if act_t > 12 and (_p.is_on_floor() or act == "slide"):
				act = ""
		if w.y < -9.0 and w.x > 100.0:
			break
		if falls > 6:
			break
	_let_go()
	var out: Vector3 = _p.global_position
	_check("the bot runs the course into the hall by the other door", out.x < -20.0 and falls == 0, "at %s, %d falls" % [out.snapped(Vector3.ONE * 0.1), falls])
	_check("the clock ran and the best is kept for the class", started and _hub.time < 0.0 and _g.course_best() > 5.0
			and is_equal_approx(float(SaveSlots.read(1).course.get(cls, 0.0)), _g.course_best()), "%s, %.1f s last seen" % [_hub.clock(_g.course_best()), kept])
	_check("a slower time doesn't replace it", not _g.course_done(_g.course_best() + 1.0) and _g.course_done(_g.course_best() - 0.5))


func _hall_round() -> void:
	var stops: Array = [Vector3(RuinHub.PIER.x, 0, RuinHub.PIER.z) + Vector3(3.2, 0, 1.5), RuinHub.PIER]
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
			if _p.is_on_floor() and Vector2(_p.global_position.x - to.x, _p.global_position.z - to.z).length() < 1.9 and absf(_p.global_position.y - FEET - to.y) < 0.35:
				ok = true
				break
		_let_go()
		got += int(ok)
		if not ok:
			print("  no jump from %s to %s, at %s" % [from, to, _p.global_position])
	_check("every jump of the round over the fight can be made", got == stops.size() - 1, "%d of %d" % [got, stops.size() - 1])
