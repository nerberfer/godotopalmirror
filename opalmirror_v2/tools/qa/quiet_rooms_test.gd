extends SceneTree
## Quiet rooms, surprises and crystal trails on seeded floors (notes/world-movement.md, "Quiet rooms"):
##   floors  at most one room with no enemies or chest, never next to the start; crystals only in trails
##   play    on floors that have one: you walk into a buried pack's room and it bursts out round you; a dozing Sentry
##           leaves you alone until you come near, or are lingering, or strike it, then attacks; a second wave comes once the first is half dead; a trapped chest springs its ambush once
##           you've taken something. The floor's count stays right and nothing attacks sooner than it should.
## Env: QA_FLOORS="1,2,3,4"  QA_SEEDS=6  QA_FROM=0  QA_PLAY=0 (floors only). Exits 1 on any problem.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/quiet_rooms_test.gd
var _f := 0
var _queue: Array = []
var _cur: Array = []
var _inst: Node = null
var _d: Node = null
var _bad := 0
var _n := {"rooms": 0, "quiet": 0, "enemies": 0, "crystals": 0, "trails": 0, "buried": 0, "wave": 0, "dozing": 0, "chest": 0, "floors": 0}
var _busy := false


func _process(_dt: float) -> bool:
	_f += 1
	if _f < 3 or _busy:
		return false
	if _f == 3:
		var env := func(k: String, other: String) -> String: return OS.get_environment(k) if OS.get_environment(k) != "" else other
		for s in int(env.call("QA_SEEDS", "6")):
			for fl in String(env.call("QA_FLOORS", "1,2,3,4")).split(","):
				_queue.append([int(fl), 7000 + int(env.call("QA_FROM", "0")) + s])
	if _queue.is_empty():
		print("QUIET %s: %d problems, %s" % ["PASS" if _bad == 0 else "FAIL", _bad, _n])
		quit(0 if _bad == 0 else 1)
		return true
	_cur = _queue.pop_front()
	_busy = true
	_floor()
	return false


func _problem(what: String) -> void:
	_bad += 1
	print("QUIET FAIL floor %d seed %d: %s" % [_cur[0], _cur[1], what])


func _frames(n: int) -> void:
	for k in n:
		await physics_frame


func _floor() -> void:
	seed(_cur[1])
	var game = root.get_node("Game")
	game.sandbox = false
	game.new_run()
	game.floor_num = _cur[0]
	game.dev_run = true
	game.god = true
	game.set_meta("ruin_seed", _cur[1])
	_inst = load("res://scenes/game_root.tscn").instantiate()
	_d = _inst.get_node("WorldView/WorldViewport/Dungeon")
	root.add_child(_inst)
	current_scene = _inst
	await _frames(25)
	paused = false
	_count()
	if OS.get_environment("QA_PLAY") != "0":
		for s in get_nodes_in_group("Surprise"):
			await _play(s)
	_inst.queue_free()
	await _frames(3)
	_busy = false


func _count() -> void:
	_n.floors += 1
	var full := {}
	var crystals := {}
	for n in _d.entities.get_children():
		if not n is Node3D or n.is_queued_for_deletion():
			continue
		var r: int = _d._ruin_room_at(n.global_position)
		var file: String = n.get_script().resource_path.get_file() if n.get_script() else ""
		if n.is_in_group("Enemy"):
			_n.enemies += 1
			full[r] = true
		elif n.is_in_group("Surprise"):
			_n[n.kind] += 1
			if n.kind in ["buried", "wave"]:
				_n.enemies += n.enemies.size()
				full[n.room] = true
			if n.kind == "chest" and n.enemies.size() < 2 or n.kind != "dozing" and n.enemies.is_empty():
				_problem("only %d enemies to burst out (%s, %s)" % [n.enemies.size(), n.kind, _d.ruin.spaces[n.room].kind])
		elif file == "chest.gd":                           # (the limit holds without a merchant or workbench)
			full[r] = true
		elif file == "pickup.gd" and n.kind == "shard":
			crystals[r] = int(crystals.get(r, 0)) + 1
			_n.crystals += 1
	_n.trails += crystals.size()
	if crystals.is_empty():
		_problem("no crystals at all")
	for r in crystals:
		if crystals[r] < 5:
			_problem("%d loose crystals in room %d (%s)" % [crystals[r], r, _d.ruin.spaces[r].kind])
	var depth: Dictionary = _d._room_depths()
	var quiet := 0
	for i in _d.ruin.spaces.size():
		if i == _d.ruin.start or (_d._boss != "" and i == _d.ruin.exit):
			continue
		_n.rooms += 1
		if full.has(i):
			continue
		quiet += 1
		if int(depth.get(i, 9)) <= 1:
			_problem("the room next to the start is empty (%d, %s)" % [i, _d.ruin.spaces[i].kind])
	_n.quiet += quiet
	if quiet > 1:
		_problem("%d quiet rooms" % quiet)


func _stand(at: Vector3) -> void:
	var p = _d.player
	p.velocity = Vector3.ZERO
	p.global_position = at + Vector3.UP * 1.05


func _play(s: Node) -> void:
	var was: int = _d._enemies_alive
	var here := get_nodes_in_group("Enemy")
	var at := Vector3.INF
	for tries in 60:
		at = _d._floor_in(s.room)
		if at != Vector3.INF and s._inside(at, 5.0):
			break
	if s.kind == "dozing":
		var e = s.sleeper
		if not e.asleep:
			if get_nodes_in_group("Surprise").filter(func(o) -> bool: return o.kind == "dozing" and o.room == s.room).size() < 2:      # (two in one room: you woke this one with the other)
				_problem("the Sentry isn't dozing")
			return
		await _frames(60)
		if not e.asleep or e.strike_in < 50.0:
			_problem("it woke with nobody there")
		if _n.dozing % 2 == 0:                             # struck in its sleep
			var a = load("res://scripts/Components/attack.gd").new() if ResourceLoader.exists("res://scripts/Components/attack.gd") else ClassDB.instantiate("RefCounted")
			if "damage" in a:
				a.damage = 5.0
				e.take_hit(a)
				if e.asleep:
					_problem("a blow didn't wake it")
		for k in 16:                                       # somewhere it can see you from
			var by: Vector3 = _d.ground_hit(e.global_position.x + cos(k * TAU / 16) * 4.5, e.global_position.z + sin(k * TAU / 16) * 4.5, e.global_position.y + 1.5, 3.0)
			if by != Vector3.INF and _d._open_floor(by, e.global_position.y, 0.6):
				_stand(by)
				await _frames(2)
				if e.can_see_player():
					break
		var t := 0
		var first := -1
		while t < 420:
			await physics_frame
			t += 1
			if first < 0 and e.strike_in < 50.0:
				first = t
				break
		if e.asleep:
			_problem("it slept on beside you (room %d %s, you are in %d, %.1f m off, sees you %s)" % [s.room, _d.ruin.spaces[s.room].kind, _d._ruin_room_at(_d.player.global_position), e.distance_to_player(), e.can_see_player()])
		elif first < 0 or first < 60:
			_problem("its first attack started after %.1f s" % (first / 60.0))
		return
	if s.kind == "chest":
		_stand(s.chest.global_position + s.chest.global_basis.z * 1.4)
		await _frames(30)
		if s.sprung:
			_problem("the ambush came before the chest was opened")
		s.chest.open_lid()
		s.chest.take(s.chest.options.size() - 2)           # (the XP)
	else:
		_stand(at)
		if s.kind == "wave":                               # the first of them half dead
			await _frames(30)
			if s.sprung:
				_problem("the second wave came at once")
			for e in s.others:
				e.health_component.health *= 0.4
	var due: int = s.enemies.size()
	var t := 0
	while t < 200 and (not s.sprung or get_nodes_in_group("Enemy").size() < here.size() + due):
		await physics_frame
		t += 1
	var fresh: Array = get_nodes_in_group("Enemy").filter(func(e): return e not in here)
	if fresh.size() != due:
		_problem("%d of %d burst out (%s)" % [fresh.size(), due, s.kind])
		return
	if t < 60:
		_problem("no warning: they were out after %.1f s" % (t / 60.0))
	if _d._enemies_alive != was + (due if s.kind == "chest" else 0):
		_problem("the floor counts %d enemies, not %d (%s)" % [_d._enemies_alive, was + (due if s.kind == "chest" else 0), s.kind])
	for e in fresh:
		var far := Vector2(e.global_position.x - _d.player.global_position.x, e.global_position.z - _d.player.global_position.z).length()
		if far < 2.0:
			_problem("one came up %.1f m from you (%s)" % [far, _d.ruin.spaces[s.room].kind])
	var struck := -1
	for k in 600:
		await physics_frame
		if fresh.any(func(e): return is_instance_valid(e) and e.strike_in < 50.0):
			struck = k
			break
	if struck < 0:
		for e in fresh:
			print("  %s %s at %s, you %s, sees %s, room %d of %d" % [e.state_machine.current_state.name, e.name, e.global_position, _d.player.global_position, e.can_see_player(), _d._ruin_room_at(e.global_position), s.room])
	if struck < 60:
		_problem("their first attack started after %.1f s (%s, %s)" % [struck / 60.0, s.kind, _d.ruin.spaces[s.room].kind])
	var paid: bool = false
	var halves: int = 2 * fresh.filter(func(e) -> bool: return "splitting" in e.elite_traits).size()      # (two copies each)
	for e in fresh:
		if is_instance_valid(e) and not e.is_dead:
			e.on_death()
	await _frames(5)
	if _d._enemies_alive != was - (due if s.kind != "chest" else 0) + halves:
		_problem("%d left once they're dead, not %d" % [_d._enemies_alive, was - (due if s.kind != "chest" else 0)])
