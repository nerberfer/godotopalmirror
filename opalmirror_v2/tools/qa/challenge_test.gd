extends SceneTree
## The practice challenges (scripts/World/challenge.gd), each taken by a bot that swings on the beat and moves on it.
##   goal:   every one can be finished, and the save keeps it; with the last one you need, the enemies open
##   the coach: names the input each lesson wants, lit up while it counts; against the Sentry, the way out of each attack
##   after:          the menu opens on the next one; trying again is the same one; ordinary fights still work
## The dodge and block ones are told of their counters rather than fought (counter_test covers those); the crowd and the exam
## have their enemies felled for them.
## Usage: godot --headless --fixed-fps 60 --path . -s tools/qa/challenge_test.gd      CHALLENGE_WEAPON=maul: with that one
##        CHALLENGE_PART=1, 2 or 3: only the first or second half of the bot's, or the rest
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
	var h := {"timed": true, "move": "", "finisher": false, "grade": 1, "counter": "", "count": 1, "combo": 1}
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
			elif not end or id in ["encore", "circle"]:              # (past the finisher too: the swings start over)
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
	_g.go_hub()
	await _ticks(20)
	_g.go_practice()
	await _ticks(12)
	var hud = get_first_node_in_group("HUD")
	var s = hud._lesson_screen
	_place().lessons.used.emit()
	_check("the lessons' station lists them all, the first picked", s.visible and not hud._practice_screen.visible and s.lessons.size() == 12 and s.lesson == "beat")
	var whole := true
	for c: Dictionary in load("res://scripts/World/challenge.gd").LIST:
		s.take(c.id)
		whole = whole and not "{" in s._why.text + s._steps[0].text + s._steps[1].text + s._steps[2].text
	_check("every key is named", whole)
	s.take("hook")
	_check("a class's own is taken as that class", s.cls == "grappler" and s.head == load("res://scripts/Items/item_db.gd").CLASSES.grappler.kit.head and s.cls_btn.disabled)
	s.close()
	_check("and closes", not paused)

	# [challenge, what it does on a finisher, on every beat]
	var part := OS.get_environment("CHALLENGE_PART")
	var bot := [["beat", [], false], ["finish", [], false], ["encore", [], false], ["range", ["jump"], false], ["moves", ["dash", "jump", "slide"], true],
			["circle", [], false], ["hook", ["grapple"], true], ["cast", [], false]]
	for c: Array in bot if part == "" else bot.slice(0, 4) if part == "1" else bot.slice(4) if part == "2" else []:
		var ch = await _play(c[0], c[1], c[2])
		_check("%s: finished" % c[0], is_instance_valid(ch) and ch.done and _g.progress.challenges.get(c[0]) == 1,
				"%d of %d, %s" % [ch.count, ch.def.n, _g.equipped.head.type])
		var want: Array = {"beat": ["ring meets"], "finish": ["ring meets"], "encore": ["ring meets"], "moves": ["dash", "jump", "slide", "ring runs out"],
				"circle": ["ring meets"], "cast": ["Cast now", "ring runs out"], "hook": ["Grapple as"], "range": ["ring meets"]}[c[0]]
		_check("%s: the coach says when" % c[0], want.all(_said), str(_lit.keys()))
		if c[0] == "beat":
			await _ticks(200)
			hud = get_first_node_in_group("HUD")
			var pl = _place()
			_check("then the next one, with no menu and on the same dummy", not hud._lesson_screen.visible and not paused and pl.challenge != null \
					and pl.challenge.def.id == "finish" and pl.challenge.count == 0 and pl.foes.size() == 1 and is_instance_valid(pl.foes[0]) and _g.practice.challenge == "finish")
	if part in ["", "3"]:
		await _rest()
	_g.go_hub()
	await _ticks(12)
	_g.close_slot()
	for f in DirAccess.get_files_at(DIR + "/save_1"):
		DirAccess.remove_absolute(DIR + "/save_1/" + f)
	DirAccess.remove_absolute(DIR + "/save_1")
	DirAccess.remove_absolute(DIR)
	print("CHALLENGE ", "FAILED" if _fail else "OK")
	quit(1 if _fail else 0)


## Every mission in a row without leaving: the panel is up the whole time, and each has its own enemies.
func _in_a_row() -> void:
	_g.progress.challenges = {}
	_g.player_class = "guardian"
	_g.go_practice()
	await _ticks(12)
	var hud = get_first_node_in_group("HUD")
	var place = _place()
	var went: Array = []
	var bad: Array = []
	for i in 10:
		var ch = place.challenge
		if ch == null:
			break
		went.append(ch.def.id)
		var there := get_nodes_in_group("Enemy").filter(func(e): return not e.is_dead)
		if there.size() != ch.def.foes.size() or not there.all(func(e): return e in place.foes and Vector2(e.global_position.x, e.global_position.z).length() < 14.0):
			bad.append("%s: %d enemies" % [ch.def.id, there.size()])
		if not ch._panel.is_visible_in_tree() or paused:
			bad.append("%s: no panel" % ch.def.id)
		while not ch.done:
			ch._add(true)
		if i < 9:
			await _ticks(160)
	_check("they follow each other to the last", went == ["beat", "finish", "moves", "dodge", "encore", "block", "range", "circle", "crowd", "exam"] and place == _place(), str(went))
	_check("each with its own enemies, the panel up", bad.is_empty(), str(bad))
	await _ticks(160)
	_check("then the enemies open and the panel is gone", place.challenge == null and hud._practice_screen.visible)
	paused = false
	_g.go_practice()
	await _ticks(12)
	_check("with all finished the arena is empty", _place().challenge == null and _place().foes.is_empty())


func _rest() -> void:
	await _in_a_row()
	_g.progress.challenges = {}
	_g.progress.get_or_add("challenges", {}).erase("beat")
	var ch
	_g.practice_challenge("beat")
	await _ticks(12)
	_g.restart_run()
	await _ticks(12)
	_check("trying again is the same one", _place().challenge != null and _place().challenge.def.id == "beat" and _place().challenge.count == 0)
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
		ch = _place().challenge
		var p = get_first_node_in_group("Player")
		for i in 3:
			ch._player.melee.landed.emit(_hit({"counter": "slide" if id == "dodge" else "block"}))
			if id == "dodge" and i == 0:
				p.health_component.damage(Attack.new(20.0, null, 0.0))
				await _ticks(1)
		_check("%s: finished, and hits heal" % id, ch.done and p.health_component.health == p.health_component.MaxHealth and _place().foes[0].health_component.health > 1.0e5)
	var C: Script = load("res://scripts/World/challenge.gd")
	_g.progress.challenges = {"block": 1, "exam": 0, "crowd": 0}
	for c: Dictionary in C.LIST:
		if not c.has("cls") and not c.id in ["crowd", "exam"]:
			_g.progress.challenges[c.id] = 1
	_g.progress.challenges.erase("crowd")
	_g.progress.challenges.erase("exam")
	_check("two left, another class's own not among them", C.left() == 2 and C.all() == 10 and C.next("block") == "crowd")
	for id: String in ["crowd", "exam"]:
		_g.practice_challenge(id)
		await _ticks(12)
		ch = _place().challenge
		var four: Array = _place().foes.duplicate()
		_g.god = true
		for i in 60:
			for e in four:
				if is_instance_valid(e) and not e.is_dead:
					e.health_component.damage(Attack.new(1.0e9, null, 0.0))
			await _ticks(3)
			if ch.done:
				break
		_check("%s: four there, felled" % id, four.size() == 4 and ch.done and ch.opened == (id == "exam"), "count %d" % ch.count)
	await _ticks(200)
	_check("the last one opens the enemies", get_first_node_in_group("HUD")._practice_screen.visible and not get_first_node_in_group("HUD")._practice_screen.fight_btn.text == "Lessons")
	paused = false
	_check("the save keeps them, and no kills", SaveSlots.read(1).get("challenges", {}).size() == 10 and SaveSlots.read(1).get("killed", []).is_empty(), str(SaveSlots.read(1).get("challenges")))
	_g.practice_fight("dummy")
	await _ticks(12)
	_check("an ordinary fight has none", _place().challenge == null and _place().foes.size() == 1)
