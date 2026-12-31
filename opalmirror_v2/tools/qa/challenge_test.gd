extends SceneTree
## The practice arena's guided fight (scripts/World/challenge.gd), its skills taken by a bot that swings on the beat and moves on it.
##   part 1: rhythm and the movement strikes, in a combo and each by itself with real input; the grapple's and the staff's; the coach names each input
##   part 2: the three dummies, with each weapon and really dashing, jumping or sliding between them; walking never does it
##   part 3: the whole fight in a row for each class, the coach against the Sentry, the lessons stand, saves from the older lessons
## Counters are told to it rather than fought (counter_test covers those) and the final fight has its enemies felled for it.
## Usage: godot --headless --fixed-fps 60 --path . -s tools/qa/challenge_test.gd      CHALLENGE_PART=1, 2 or 3: only that part
##        CHALLENGE_WEAPON=maul: part 1 with that one, part 2 with only that one
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
var DIR := "user://saves_challenge_test_%d" % OS.get_process_id()
var _g
var _fail := false
var _started := false
var _lit := {}                   # what the coach said was the moment for, while the bot played


func _check(name: String, ok: bool, info: String = "") -> void:
	print("CHALLENGE %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_fail = _fail or not ok


func _process(_d: float) -> bool:
	_g = root.get_node_or_null("Game")
	if _g != null and not _started:
		_started = true
		_run()
	return false


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _place():
	return get_first_node_in_group("Practice")


func _hit(over: Dictionary) -> Dictionary:
	var h := {"timed": true, "move": "", "finisher": false, "grade": 1, "counter": "", "count": 1, "combo": 1, "foes": []}
	h.merge(over, true)
	return h


## Plays challenge `id` for at most `most` s of game time. `moves`: what it does on a finisher (one after the other), or on every
## beat (`each`). Returns the challenge.
func _play(id: String, moves: Array, each := false, off := 0.0, most := 60.0):
	_g.practice_challenge(id, "", OS.get_environment("CHALLENGE_WEAPON"))
	await _ticks(12)
	var ch = _place().challenge
	var p = get_first_node_in_group("Player")
	var m = p.melee
	var foe = _place().foes[0]
	var head := p.get_node("Head") as Node3D
	head.rotation.y = 0.0                              # facing the dummy
	p.camera.rotation.x = 0.0
	var stand: float = float(_g.stats.reach) * (0.95 if _g.equipped.head.type == "spear" else 0.72) + 0.55      # (in its sweet range)
	var click := -1
	var last := -1
	var k := 0
	_lit = {}
	for t in int(most * 60.0):
		await physics_frame
		if not is_instance_valid(ch) or ch.done:
			break
		_note_cue(ch)
		p.global_position = Vector3(foe.global_position.x, p.global_position.y, foe.global_position.z + stand)
		p.velocity = Vector3(0, p.velocity.y, 0)
		p.stamina = 3.0
		p.spell_charges = 3
		if click > 0:
			click -= 1
			if click == 0:
				m.press()
			continue
		if m.phase == "" and not m.armed:
			if id == "cast" and m._spell_time > 0.0:
				continue
			m.press()
			last = -1
			continue
		var now: int = m._string_serial * 1000 + m._string_hits * 20 + m.step_i
		if m.phase in ["active", "follow", "hold"] and m._contact_known and m.beat_in() <= off and now != last:
			last = now
			var end: bool = m._is_last()
			if id == "cast":
				load("res://scripts/Player/spells.gd").cast(p, "arcane", 1.0)
				click = 6
			elif moves.size() > 0 and (each or end):
				m.movement(moves[k % moves.size()])
				k += 1
				click = 6
			elif not end or id in ["beat", "flawless"]:                 # (past the finisher too: the swings start over)
				m.press()
	return ch


func _note_cue(ch) -> void:
	var c: Array = ch._coach()
	if c[1]:
		_lit[ch.say(c[0])] = true


func _said(word: String) -> bool:
	return _lit.keys().any(func(l: String): return word in l)


func _run() -> void:
	await _ticks(3)
	SaveSlots.dir = DIR
	_g.open_slot(1)
	_g.player_class = "guardian"
	var part := OS.get_environment("CHALLENGE_PART")
	if part in ["", "1"]:
		await _skills()
	if part in ["", "2"]:
		await _between()
	if part in ["", "3"]:
		await _whole()
	_g.go_hub()
	await _ticks(12)
	_g.close_slot()
	for f in DirAccess.get_files_at(DIR + "/save_1"):
		DirAccess.remove_absolute(DIR + "/save_1/" + f)
	DirAccess.remove_absolute(DIR + "/save_1")
	DirAccess.remove_absolute(DIR)
	print("CHALLENGE ", "FAILED" if _fail else "OK")
	quit(1 if _fail else 0)


func _skills() -> void:
	# [skill, what the bot does on every beat ([] = clicks), what the coach must light up for]
	for c: Array in [["beat", [], ["ring meets"]], ["dash", ["dash"], ["ring runs out"]], ["jump", ["jump"], ["ring runs out"]], ["slide", ["slide"], ["ring runs out"]],
			["flawless", [], ["ring meets"]], ["mix", ["dash", "jump", "slide"], ["dash (", "jump (", "slide (", "ring runs out"]], ["hook", ["grapple"], ["Grapple as"]], ["cast", [], ["Cast now", "ring runs out"]]]:
		var ch = await _play(c[0], c[1], true)
		_check("%s: finished" % c[0], is_instance_valid(ch) and ch.done and _g.progress.challenges.get(c[0]) == 1, "%d of %d, %s" % [ch.count, ch.def.n, _g.equipped.head.type])
		_check("%s: the coach says when" % c[0], c[2].all(_said), str(_lit.keys()))
	await _swing()
	_g.player_class = "guardian"
	var ch = await _play("dash", ["jump"], true, 0.0, 12.0)
	_check("another way of striking doesn't count", not ch.done and ch.count == 0)
	ch = await _play("mix", ["jump"], true, 0.0, 12.0)
	_check("the combo needs all three", not ch.done and ch.count == 1)
	_g.practice_challenge("mix")
	await _ticks(12)
	ch = _place().challenge
	ch._player.melee.landed.emit(_hit({"move": "dash", "timed": false}))
	_check("...and each in a combo, not by itself", ch.count == 0)
	for by: String in ["dash", "jump", "slide"]:
		var got: Array = await _alone(by)
		_check("a %s strike counts with no hit before it, first try" % by, got[0] and got[1] == 2, "%d strikes, %.1f s" % [got[1], got[2]])


## The swing with real input, doing what the line under the crosshair says.
func _swing() -> void:
	_g.practice_challenge("swing", "grappler")
	await _ticks(20)
	var ch = _place().challenge
	var p = get_first_node_in_group("Player")
	var foe = _place().foes[0]
	var said := {}
	for t in 60 * 25:
		await physics_frame
		if ch.done:
			break
		var way: Vector3 = foe.global_position - p.global_position
		p.get_node("Head").rotation.y = atan2(-way.x, -way.z)
		var says: String = ch._coach()[0]
		said[says] = true
		p.camera.rotation.x = move_toward(p.camera.rotation.x, 0.9 if "look up" in says or says == "Hold {block}" else -0.3, 0.1)
		for a in ["forward", "back"]:
			Input.action_release(a)
		if "Step back" in says:
			Input.action_press("back")
		elif p.swinging():
			Input.action_press("forward")
		if says == "Hold {block}" or "Hold on" in says or p._hook_state in ["fly", "taut"]:
			Input.action_press("block")
		else:
			Input.action_release("block")
		if says == "{attack}" and t % 2 == 0:
			Input.action_press("attack")
		else:
			Input.action_release("attack")
	for a in ["forward", "back", "block", "attack"]:
		Input.action_release(a)
	_check("swing: finished by doing what the coach says", ch.done, str(said.keys()))


## The movement strike `by` by itself with real input: away from the dummy with no combo going, then what the line under the crosshair says a
## quarter of a second after it lights up. [done, strikes that took, after how long]
func _alone(by: String) -> Array:
	_g.practice_challenge(by, "guardian", OS.get_environment("CHALLENGE_WEAPON"))
	await _ticks(20)
	var ch = _place().challenge
	var p = get_first_node_in_group("Player")
	var m = p.melee
	var foe = _place().foes[0]
	var eye := p.get_node("Head") as Node3D
	var key: String = {"dash": "sprint", "jump": "jump", "slide": "slide"}[by]
	var swings := 0
	var lit := 0
	var back := false
	for t in 60 * 25:
		await physics_frame
		if ch.done:
			_stop()
			return [true, swings, t / 60.0]
		var way: Vector3 = foe.global_position - p.global_position
		var far: float = Vector2(way.x, way.z).length() - foe.body_radius
		eye.rotation.y = atan2(-way.x, -way.z)
		var says: Array = ch._coach()
		p.camera.rotation.x = -0.6 if "Look down" in says[0] else 0.0 if not m.armed and m.phase == "" else p.camera.rotation.x
		lit = lit + 1 if says[1] else 0
		if m.armed:
			back = true
			if lit > 15:
				m.press()
				swings += 1
				lit = 0
			continue
		if m.phase != "" or m.alive:                   # (until the combo is over)
			_stop()
			lit = 0
			continue
		if back and far < 4.0:
			Input.action_release("forward")
			Input.action_press("back")
			continue
		back = false
		Input.action_release("back")
		Input.action_press("forward")
		if lit > 15:
			lit = 0
			Input.action_press(key)
			await _ticks(3)
			Input.action_release(key)
	_stop()
	return [false, swings, 25.0]


func _stop() -> void:
	Input.action_release("forward")
	Input.action_release("back")


## The three dummies with real input, as someone new would: three hits on the first, on to the next on the beat with `by` ("" walks), then a
## click a quarter of a second after the line under the crosshair lights up. [done, how many, after how long, how often it lost the combo]
func _cross(head: String, by: String, most := 30.0) -> Array:
	_g.practice_challenge("chain", "guardian", head)
	await _ticks(20)
	var ch = _place().challenge
	var p = get_first_node_in_group("Player")
	var m = p.melee
	var foes: Array = _place().foes
	var eye := p.get_node("Head") as Node3D
	var best := 0
	var last := -1
	var hits := 0
	var lit := 0
	var lost := 0
	var was := 0
	var t := 0
	Input.action_press("forward")
	while t < int(most * 60.0) and not ch.done:
		await physics_frame
		t += 1
		best = maxi(best, ch.count)
		lost += 1 if ch.count < was else 0
		was = ch.count
		p.stamina = 3.0
		var to = null
		for f in foes:
			if not ch._hit.has(f) and (to == null or p.global_position.distance_to(f.global_position) < p.global_position.distance_to(to.global_position)):
				to = f
		if to == null:
			continue
		if hits < 3 and ch._hit.size() == 1:
			to = foes[0]
		var way: Vector3 = to.global_position - p.global_position
		var far: float = Vector2(way.x, way.z).length() - to.body_radius
		var landing: bool = m.phase in ["wind", "active"]
		if not landing or ch._hit.is_empty() or m._contact_known == false:
			eye.rotation.y = atan2(-way.x, -way.z)
		p.camera.rotation.x = 0.0
		var close: bool = far < float(_g.stats.reach) * 0.7
		if close and not m.armed:
			Input.action_release("forward")
		else:
			Input.action_press("forward")
		if m.armed:
			lit = lit + 1 if ch._coach()[1] else 0
			if far < 1.3:
				Input.action_release("forward")
			if lit > 15:
				m.press()
			continue
		lit = 0
		if m.phase == "":
			if close:
				m.press()
				last = -1
			continue
		var now: int = m._string_serial * 1000 + m._string_hits * 20 + m.step_i
		if m.phase in ["active", "follow", "hold"] and m._contact_known and m.beat_in() <= 0.0 and now != last and m.combo > 0:
			last = now
			hits += 1
			if by == "" or hits < 3:
				m.press()
				continue
			eye.rotation.y = atan2(-way.x, -way.z)
			Input.action_press("forward")
			var key: String = {"dash": "sprint", "jump": "jump", "slide": "slide"}[by]
			Input.action_press(key)
			await _ticks(2)
			t += 2
			Input.action_release(key)
	Input.action_release("forward")
	return [ch.done, maxi(best, ch.count), t / 60.0, lost]


func _between() -> void:
	_g.practice_challenge("chain", "guardian")
	await _ticks(20)
	var ch = _place().challenge
	var foes: Array = _place().foes
	ch._player.melee.landed.emit(_hit({"foes": [foes[0]]}))
	ch._player.melee._last_move_ago = 99.0
	ch._since = 1.0
	ch._player.melee.landed.emit(_hit({"count": 2, "foes": [foes[1]]}))
	_check("one you walked to doesn't count, and the coach says why", ch.count == 1 and "Don't walk" in ch._coach()[0], ch._coach()[0])
	ch._player.melee._last_move_ago = 0.5
	ch._player.melee.landed.emit(_hit({"count": 3, "foes": [foes[1]]}))
	_check("one you dashed to does, whichever strike hits it", ch.count == 2)
	ch._player.melee.swept.emit([foes[2]])
	_check("not two for one dash", ch.count == 2)
	var only := OS.get_environment("CHALLENGE_WEAPON")
	for head: String in load("res://scripts/Items/item_db.gd").HEADS:
		if only != "" and head != only:
			continue
		for by: String in ["dash", "jump", "slide"]:
			var got: Array = await _cross(head, by)
			_check("%s: a %s gets from one dummy to the next" % [head, by], got[0] and got[3] == 0, "%d of 3 after %.1f s, combo lost %d times" % [got[1], got[2], got[3]])
		var walked: Array = await _cross(head, "", 15.0)
		_check("%s: walking doesn't" % head, not walked[0] and walked[1] <= 1, "%d of 3" % walked[1])


## The fight from the first skill to the last without leaving: the panel is up the whole time, and the opponent stays the same one.
func _in_a_row(cls: String, line: Array) -> void:
	_g.progress.challenges = {}
	_g.player_class = cls
	_g.go_practice()
	await _ticks(12)
	var hud = get_first_node_in_group("HUD")
	var place = _place()
	var it = place.foes[0]
	var went: Array = []
	var bad: Array = []
	for i in line.size():
		var ch = place.challenge
		if ch == null:
			break
		went.append(ch.def.id)
		var there := get_nodes_in_group("Enemy").filter(func(e): return not e.is_dead)
		if there.size() != ch.def.foes.size() or place.foes[0] != it or not there.all(func(e): return e in place.foes and Vector2(e.global_position.x, e.global_position.z).length() < 14.0):
			bad.append("%s: %d enemies" % [ch.def.id, there.size()])
		if it.dummy != (ch.def.foes[0] == "dummy") or (it.health_component.MaxHealth > 1.0e4) != ch.def.get("lesson", false):
			bad.append("%s: dummy %s, health %d" % [ch.def.id, it.dummy, it.health_component.MaxHealth])
		if not ch._panel.is_visible_in_tree() or paused:
			bad.append("%s: no panel" % ch.def.id)
		if i == line.size() - 1:
			_g.god = true
			for k in 60:
				for e in place.foes:
					if is_instance_valid(e) and not e.is_dead:
						e.health_component.damage(Attack.new(1.0e9, null, 0.0))
				await _ticks(3)
				if ch.done:
					break
			_g.god = false
			_check("%s: the final fight is won, and only it opens the enemies" % cls, ch.done and ch.opened)
		else:
			while not ch.done:
				ch._add(true)
			if ch.opened:
				bad.append("%s opened them" % ch.def.id)
			await _ticks(100)
	_check("%s: one skill after the other" % cls, went == line and place == _place(), str(went))
	_check("%s: the same opponent, the panel up" % cls, bad.is_empty(), str(bad))
	await _ticks(100)
	_check("%s: then the enemies are open and the panel is gone" % cls, place.challenge == null and hud._practice_screen.visible and hud._practice_screen.fight_btn.text != "Lessons")
	paused = false


func _whole() -> void:
	var C: Script = load("res://scripts/World/challenge.gd")
	await _in_a_row("guardian", ["beat", "dash", "jump", "slide", "mix", "chain", "flawless", "dodge", "block", "exam"])
	_check("the save keeps them, and no kills", SaveSlots.read(1).get("challenges", {}).size() == 10 and SaveSlots.read(1).get("killed", []).is_empty(), str(SaveSlots.read(1).get("challenges")))
	await _in_a_row("grappler", ["beat", "dash", "jump", "slide", "hook", "swing", "mix", "chain", "flawless", "dodge", "exam"])
	await _in_a_row("arcanist", ["beat", "dash", "jump", "slide", "mix", "cast", "chain", "flawless", "dodge", "exam"])
	_g.go_practice()
	await _ticks(12)
	_check("once it is won the arena is empty", _place().challenge == null and _place().foes.is_empty())
	_g.practice_fight("dummy")
	await _ticks(12)
	_check("an ordinary fight has none", _place().challenge == null and _place().foes.size() == 1)

	_g.player_class = "guardian"
	_g.progress.challenges = {"exam": 1}
	_check("whoever won the older final test is done", C.left() == 0)
	_g.progress.challenges = {"beat": 1, "moves": 1}
	_check("the older lessons count for theirs", C.left() == 6 and C.all() == 10 and C.resume() == "mix")
	_g.progress.challenges = {"beat": 1, "dash": 1, "jump": 1, "slide": 1, "chain": 1}
	_check("whoever did the three dummies already needn't go back", C.resume() == "flawless")
	_g.progress.challenges = {"beat": 1, "moves": 1, "mix": 1}
	_g.go_practice()
	await _ticks(12)
	_check("coming back goes on where you were, with all three there", _place().challenge.def.id == "chain" and _place().foes.size() == 3)
	_g.restart_run()
	await _ticks(12)
	_check("so does trying again", _place().challenge != null and _place().challenge.def.id == "chain" and _place().challenge.count == 0)

	_place().lessons.used.emit()
	var s = get_first_node_in_group("HUD")._lesson_screen
	_check("the stand is on the skill you are on, and goes no further", s.visible and s.lesson == "chain" and s.reached() == ["beat", "dash", "jump", "slide", "mix", "chain"])
	var whole := true
	for c: Dictionary in C.LIST:
		s.lesson = c.id
		s.show_all()
		whole = whole and not "{" in s._how.text
	_check("every key is named", whole)
	s.set_class("grappler")
	_check("another class goes on at its own", s.lesson == "hook" and s.head == load("res://scripts/Items/item_db.gd").CLASSES.grappler.kit.head, s.lesson)
	s.close()
	_check("and closes", not paused)

	_g.practice_challenge("dodge")
	await _ticks(12)
	var pl = get_first_node_in_group("Player")
	_lit = {}
	for i in 60 * 40:
		await physics_frame
		pl.health_component.health = pl.health_component.MaxHealth
		_note_cue(_place().challenge)
		if _said("Jump") and _said("Slide") and _said("Dash"):
			break
		if i % 60 == 0:
			pl.global_position = _place().foes[0].global_position + Vector3(0, 0.1, [2.5, 6.0][(i / 480) % 2])
	_check("the coach names the way out of each attack", _said("Jump") and _said("Slide") and _said("Dash"), str(_lit.keys()))
	for id: String in ["dodge", "block"]:
		_g.practice_challenge(id)
		await _ticks(12)
		var ch = _place().challenge
		var p = get_first_node_in_group("Player")
		for i in 2:
			ch._player.melee.landed.emit(_hit({"counter": "slide" if id == "dodge" else "block"}))
			if id == "dodge" and i == 0:
				p.health_component.damage(Attack.new(20.0, null, 0.0))
				await _ticks(1)
		_check("%s: finished, and hits heal" % id, ch.done and p.health_component.health == p.health_component.MaxHealth and _place().foes[0].health_component.health > 1.0e5)
