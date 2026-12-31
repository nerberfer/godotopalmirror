extends SceneTree
## Where enemies start on seeded floors (Dungeon._enemy_spot): no walker on a great hall's walkways, nobody near
## a chasm's edge, walkers on the arrival side of a broken bridge, everyone clear of walls for their size, every
## walker able to walk to a doorway of its room (not sealed under a raised end), and no room overfull. In a biome's
## own rooms (RuinGraph.BIOME_ROOMS) every doorway can be walked to from the middle of the fight.
## Env: QA_FLOORS="1,2,3,4,5,6"  QA_SEEDS=4  QA_FROM=0  QA_KIND=island (one of that room on every floor). Exits 1 on any problem.
var _f := 0
var _queue: Array = []
var _cur: Array = []
var _inst: Node = null
var _d: Node = null
var _wait := 0
var _bad := 0
var _seen := 0
var _stands := 0              # stone stands (RuinRigging), and those with somebody up on them
var _up := 0
var _mixed := 0               # fights of somebody rooted with others standing there too, and those with one within 7 m of it
var _round := 0


func _process(_dt: float) -> bool:
	_f += 1
	if _f < 3:
		return false
	if _f == 3:
		var floors := (OS.get_environment("QA_FLOORS") if OS.get_environment("QA_FLOORS") != "" else "1,2,3,4,5,6").split(",")
		var seeds := int(OS.get_environment("QA_SEEDS")) if OS.get_environment("QA_SEEDS") != "" else 4
		for s in seeds:
			for fl in floors:
				_queue.append([int(fl), 5000 + int(OS.get_environment("QA_FROM")) + s])
	if _wait > 0:
		_wait -= 1
		return false
	if _d != null:
		_check()
		_inst.queue_free()
		_d = null
		_wait = 2
		return false
	if _queue.is_empty():
		print("SPAWN %s: %d enemies checked, %d problems" % ["PASS" if _bad == 0 and _seen > 0 else "FAIL", _seen, _bad])
		print("SPAWN %d of %d stone stands have somebody on them" % [_up, _stands])
		print("SPAWN rooted ones with others there too: %d fights, %d with one within 7 m" % [_mixed, _round])
		quit(0 if _bad == 0 and _seen > 0 else 1)
		return true
	_cur = _queue.pop_front()
	seed(_cur[1])
	var game = root.get_node("Game")
	game.sandbox = false
	game.new_run()
	game.floor_num = _cur[0]
	game.dev_run = true
	game.god = true
	game.ruin_force_kind = OS.get_environment("QA_KIND")
	game.set_meta("ruin_seed", _cur[1])
	_inst = load("res://scenes/game_root.tscn").instantiate()
	_d = _inst.get_node("WorldView/WorldViewport/Dungeon")
	root.add_child(_inst)
	current_scene = _inst
	_wait = 25
	return false


func _problem(e: Node, room: int, what: String) -> void:
	_bad += 1
	print("SPAWN FAIL floor %d seed %d room %d (%s) %s: %s" % [_cur[0], _cur[1], room, _d.ruin.spaces[room].kind, e.scene_file_path.get_file(), what])


func _check() -> void:
	var map: RID = _d.nav_region.get_navigation_map()
	NavigationServer3D.map_force_update(map)
	var load_of := {}
	var last: Node = null
	for tops: Array in _d.ruin_builder.roosts.values():
		_stands += tops.size()
	for e in get_nodes_in_group("Enemy"):
		if e.boss:
			continue
		_seen += 1
		last = e
		var room: int = _d._ruin_room_at(e.global_position)
		var sp: Dictionary = _d.ruin.spaces[room]
		load_of[room] = int(load_of.get(room, 0)) + 1
		var p: Vector3 = e.floor_point()
		var u: float = (p - Vector3(sp.center)).dot(Vector3.RIGHT.rotated(Vector3.UP, -float(sp.angle)))
		if e.scene_file_path.get_file().get_basename() in ["sand_sentry", "vine_lasher"] \
				and _d.ruin_builder.roosts.get("s%d" % room, []).any(func(t: Vector3) -> bool: return t.distance_to(p) < 0.6):
			_up += 1
			continue                                     # (up on a stone stand: rigging_test.gd)
		if _d._under_deck(p):
			_problem(e, room, "sealed under a raised end")
		if sp.kind == "chasm" and absf(u) < float(sp.gap) * 0.5 + 1.5:
			_problem(e, room, "at the chasm's edge")
		if e.flying:
			continue
		if sp.kind == "great" and p.y > sp.center.y + 1.0 and u < float(sp.length) * 0.5 - float(sp.tier_depth):
			_problem(e, room, "a walker on a walkway")
		if sp.kind == "chasm" and sp.broken and u * _d._arrival_side(room, Vector3.RIGHT.rotated(Vector3.UP, -float(sp.angle)), {}) < 0.0:
			_problem(e, room, "across a broken bridge")
		if sp.kind == "pit" or _d.ruin_builder.stair_gaps.has("s%d" % room):
			continue                                     # (climbed or jumped out of by design)
		var out: bool = sp.kind in ["island", "crossing"]      # (an abyss: its enemies stay on their own floor)
		for d in sp.doors:
			var to: Vector3 = Vector3(d.pos) - Vector3(d.normal) * 2.0
			var path := NavigationServer3D.map_get_path(map, p, to, true)
			out = out or (path.size() > 0 and path[-1].distance_to(to) < 1.5)
		if not out:
			_problem(e, room, "no way to walk to a doorway")
	for r in _d.ruin.spaces.size():
		var sp: Dictionary = _d.ruin.spaces[r]
		if not (RuinGraph.BIOME_ROOMS.get(_d.ruin.biome, []) + RuinGraph.HOOK_ROOMS).has(sp.kind):
			continue
		var from := Vector3(sp.center) + Vector3.RIGHT.rotated(Vector3.UP, -float(sp.angle) + PI * 0.25) * 5.5
		if sp.kind == "island":                          # every ledge a dash away (at most 0.7 of a 12.8 m dash jump)
			for ledge: PackedVector2Array in sp.floors.slice(1):
				var gap := INF
				for a in Geometry2D.offset_polygon(ledge, 0.01)[0]:
					for q in sp.floors[0].size():
						gap = minf(gap, a.distance_to(Geometry2D.get_closest_point_to_segment(a, sp.floors[0][q - 1], sp.floors[0][q])))
				if gap > 9.0:
					_bad += 1
					print("SPAWN FAIL floor %d seed %d room %d (island): a ledge %.1f m from it" % [_cur[0], _cur[1], r, gap])
			continue
		if sp.kind == "crossing":                        # every floor of it a running jump from a hanging platform
			for shore: PackedVector2Array in sp.floors:
				var gap := INF
				for top: Vector3 in sp.platforms:
					for q in shore.size():
						var at := Vector2(top.x, top.z)
						gap = minf(gap, at.distance_to(Geometry2D.get_closest_point_to_segment(at, shore[q - 1], shore[q])) - 1.55)
				if gap > 3.9:
					_bad += 1
					print("SPAWN FAIL floor %d seed %d room %d (crossing): a floor %.1f m from any platform" % [_cur[0], _cur[1], r, gap])
			continue
		if sp.kind == "colonnade":                       # (from a shore, over the bridge)
			from = Vector3(sp.center) + Vector3.RIGHT.rotated(Vector3.UP, -float(sp.angle)) * 13.0
		if sp.kind == "dune_bowl":                       # (its middle is a hole)
			from = Vector3(sp.center) + Vector3.RIGHT * 5.0
		for d in sp.doors:
			var to: Vector3 = Vector3(d.pos) - Vector3(d.normal) * 2.0
			var path := NavigationServer3D.map_get_path(map, from, to, true)
			if path.is_empty() or path[-1].distance_to(to) > 1.5:
				_bad += 1
				print("SPAWN FAIL floor %d seed %d room %d (%s): no way to walk to the doorway at %s" % [_cur[0], _cur[1], r, sp.kind, d.pos])
	for r in load_of:
		var here: Array = get_nodes_in_group("Enemy").filter(func(e) -> bool: return Geometry2D.is_point_in_polygon(Vector2(e.global_position.x, e.global_position.z), _d.ruin.spaces[r].poly) and not e.boss)
		var rooted: Array = here.filter(func(e) -> bool: return e.rooted())
		var others: Array = here.filter(func(e) -> bool: return not e.rooted())
		if rooted.is_empty() or others.is_empty():
			continue
		_mixed += 1
		_round += int(others.any(func(o) -> bool: return rooted.any(func(q) -> bool: return q.global_position.distance_to(o.global_position) < 7.0)))
	var most: int = maxi(_d.ROOM_MOST_MIN, ceili(float(_d._par_enemies) / (_d.ruin.spaces.size() - (2 if _d._boss != "" else 1) - (1 if _d.trap_room >= 0 else 0)) * _d.ROOM_MOST_K))
	for r in load_of:
		if load_of[r] > most:
			_problem(last, r, "%d enemies in one room (most %d)" % [load_of[r], most])
