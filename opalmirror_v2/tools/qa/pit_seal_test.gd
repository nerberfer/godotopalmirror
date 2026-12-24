extends SceneTree
## The mirror and chest appear in the room of the last kill, and a boss floor's pit is sealed until
## every other enemy is dead (Dungeon._mirror_spot, _check_pit, PitGate; RuinGraph.boss_exit).
##   godot --headless --path . -s tools/qa/pit_seal_test.gd [-- graphs=300 floor=6 seeds=1,2,3]
## graphs=N: N boss floors' layouts: every room but the pit reachable from the start without the pit.
## floor/seeds: real floors: no mirror before the clear; gates shut, then open for the last non-boss
## kill; the mirror in the last kill's room, clear of you, within a walk, with the chest beside it.
var _f := 0
var _fails := 0
var _floor := 6
var _seeds: Array = [11, 12, 13]
var _graphs := 0
var _kind := ""
var _walk_only := false
var _k := -1
var _ran := 0
var _t := 0
var _walk: RID
var _from: Vector3
var _last_at := Vector3.ZERO
var _last_room := -1


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("  FAIL  " + what)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("graphs="):
			_graphs = int(a.trim_prefix("graphs="))
		elif a == "walk":
			_walk_only = true
		elif a.begins_with("floor="):
			_floor = int(a.trim_prefix("floor="))
		elif a.begins_with("kind="):              # every floor gets this room (kind=island: the rest is past an abyss)
			_kind = a.trim_prefix("kind=")
		elif a.begins_with("seeds="):
			_seeds = Array(a.trim_prefix("seeds=").split(",", false)).map(func(s): return int(s))
	var doors := {}
	for sd in _graphs:
		var g := RuinGraph.new()
		g.boss_exit = true
		g.walkable = true
		g.generate(6 + sd % 4, 5000 + sd)
		_check(g.verify() == "", "layout %d: %s" % [5000 + sd, g.verify()])
		var seen := {g.start: true}                  # (walked here on its own, not with the generator's check)
		for i in g.spaces.size():
			for l in g.links:
				if l.a != g.exit and l.b != g.exit and (seen.has(l.a) or seen.has(l.b)):
					seen[l.a] = true
					seen[l.b] = true
		_check(seen.size() == g.spaces.size() - 1, "layout %d: %d of %d rooms without the pit" % [5000 + sd, seen.size(), g.spaces.size() - 1])
		var pits := g.spaces.filter(func(s): return s.kind == "pit").size()
		_check(pits == 1 and g.spaces[g.exit].kind == "pit", "layout %d: %d pits" % [5000 + sd, pits])
		var n: int = g.spaces[g.exit].doors.size()
		doors[n] = doors.get(n, 0) + 1
	if _graphs > 0:
		print("LAYOUTS %d checked; pits by number of doorways: %s" % [_graphs, doors])


func _alive() -> Array:
	return get_nodes_in_group("Enemy").filter(func(e): return not e.is_dead)


func _kill(e) -> void:
	e._born_t = INF                                   # (copies far from you idle, and keep it)
	e.health_component._invuln = 0.0
	e.health_component.damage(Attack.new(1.0e9, null, 0.0))


func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null or _f < 3:
		return false
	_t += 1
	if _k < 0 or _t > 400:
		_k += 1
		_t = 0
		if _k >= _seeds.size():
			_check(_ran == _seeds.size(), "only %d of %d floors ran" % [_ran, _seeds.size()])
			print("PIT SEAL " + ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
			quit(1 if _fails else 0)
			return true
		game.set_meta("ruin_seed", _seeds[_k])
		game.dev_floor = _floor
		game.ruin_force_kind = _kind
		game.start_run_as("guardian")
		game.god = true
		return false
	var dg = get_first_node_in_group("Dungeon")
	var p: Node3D = get_first_node_in_group("Player")
	var hud = get_first_node_in_group("HUD")
	if _t == 100 and dg._boss_enemy:                  # (a new navigation map takes a few frames to come up)
		var from: Array = [_from]                  # where you can get to: once at an island or a crossing, a dash or its platforms take you to all its doorways
		var isles: Array = dg.ruin.spaces.filter(func(s): return s.kind in ["island", "crossing"])
		for again in isles.size():
			for s: Dictionary in isles.duplicate():
				var ledges: Array = s.doors.map(func(d): return d.pos - d.normal * 1.5)
				if ledges.any(func(at): return _walks(from, at)):
					from.append_array(ledges)
					isles.erase(s)
		for i in dg.ruin.spaces.size():
			var sp: Dictionary = dg.ruin.spaces[i]
			if i == dg.ruin.exit or i == dg.ruin.start:
				continue
			var ok := false
			for d in sp.doors:                     # into the room past at least one doorway, gates shut
				ok = ok or _walks(from, d.pos - d.normal * 1.5)
			_check(ok, "seed %d: no walk to room %d (%s)" % [_seeds[_k], i, sp.kind])
		var hole: Vector3 = dg.ruin.spaces[dg.ruin.exit].center
		var into := NavigationServer3D.map_get_path(_walk, _from, hole, true)
		_check(into.is_empty() or into[into.size() - 1].distance_to(hole) > 2.0, "seed %d: a way into the sealed pit" % _seeds[_k])
	if _t == 102 and _walk_only:
		_ran += 1
		_t = 1000
		return false
	if _t == 90:
		paused = false                                # (a dev run opens on the level-up screen)
		if hud._skill_panel.visible:
			hud._close_skills()
		_check(dg._portal == null, "seed %d: a mirror stands before the clear" % _seeds[_k])
		var boss = dg._boss_enemy
		if boss:
			for g in dg._pit_gates:
				_check(not g._shape.disabled and g.up == 0.0, "seed %d: a gate isn't shut" % _seeds[_k])
			_check(dg._pit_gates.size() == dg.ruin.spaces[dg.ruin.exit].doors.size(), "seed %d: a doorway without a gate" % _seeds[_k])
			_check(hud._floor_bar.pit == "sealed" and hud._floor_bar.left == _alive().size() - 1, "seed %d: bar %s %d" % [_seeds[_k], hud._floor_bar.pit, hud._floor_bar.left])
			_walk = _walk_map(dg)
			_from = p.global_position
		var rest := _alive().filter(func(e): return e != boss)
		for e in rest.slice(0, rest.size() - 1):
			_kill(e)
	if _t in [140, 165, 190, 215]:
		var boss = dg._boss_enemy
		for e in _alive():                             # (Splitting copies)
			if e != boss and _alive().filter(func(x): return not x.is_dead).size() > (2 if boss else 1):
				_kill(e)
	if _t == 240:
		var boss = dg._boss_enemy
		_check(dg._portal == null and (boss == null or dg._pit_sealed), "seed %d: opened with an enemy left" % _seeds[_k])
		for e in _alive():
			if e != boss:
				_last(dg, p, e)
	if _t == 260 and dg._boss_enemy:
		_check(not dg._pit_sealed and hud._floor_bar.pit == "open", "seed %d: the pit didn't open" % _seeds[_k])
		_check(dg._portal == null, "seed %d: the mirror came before the boss died" % _seeds[_k])
	if _t == 360 and dg._boss_enemy:
		for g in dg._pit_gates:
			_check(g._shape.disabled, "seed %d: a gate still blocks" % _seeds[_k])
		dg.player.global_position = dg.ruin.spaces[dg.ruin.exit].center + Vector3(8, 1.1, 0)
	if _t == 370 and dg._boss_enemy:
		_last(dg, p, dg._boss_enemy)
	if _t == 395:
		_ran += 1
		_check(dg._portal != null and dg._portal.waits_for_chest, "seed %d: no mirror after the clear (left: %s)" % [_seeds[_k],
			_alive().map(func(e): return "%s %.0f hp, traits %s, at %s" % [e.display_name, e.health_component.health, e.elite_traits, e.global_position])])
		if dg._portal:
			var m: Vector3 = dg._portal.global_position
			var ri: int = dg._nearest_room(Vector2(m.x, m.z))
			_check(ri == _last_room, "seed %d: mirror in room %d, last kill in %d" % [_seeds[_k], ri, _last_room])
			var chest := Vector3.INF
			for c in get_nodes_in_group("Chest"):
				if c.tier != "" and c.global_position.distance_to(m) < chest.distance_to(m):
					chest = c.global_position
			_check(chest.distance_to(m) < 6.0, "seed %d: chest %.1f m from the mirror" % [_seeds[_k], chest.distance_to(m)])
			var path := NavigationServer3D.map_get_path(dg.get_world_3d().navigation_map, p.global_position, m, true)
			var walk := not path.is_empty() and path[path.size() - 1].distance_to(m) < 1.2
			_check(walk, "seed %d: no walk from you to the mirror" % _seeds[_k])
			print("floor %d seed %d: last kill in room %d (%s), mirror %.1f m from it, %.1f m from you, chest %.1f m beside it" % [_floor,
				_seeds[_k], _last_room, dg.ruin.spaces[_last_room].kind, m.distance_to(_last_at), m.distance_to(p.global_position), chest.distance_to(m)])
	return false


func _walks(from: Array, goal: Vector3) -> bool:
	for a: Vector3 in from:
		var path := NavigationServer3D.map_get_path(_walk, a, goal, true)
		if not path.is_empty() and path[path.size() - 1].distance_to(goal) < 1.2:
			return true
	return false


## A map of where you (not an enemy) can walk: slimmer than the game's own, with steps you'd take in stride.
func _walk_map(dg) -> RID:
	var nm: NavigationMesh = dg.nav_region.navigation_mesh.duplicate()
	nm.agent_radius = 0.25
	nm.agent_max_climb = 0.5
	var geo := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, geo, dg.nav_region)
	NavigationServer3D.bake_from_source_geometry_data(nm, geo)
	var map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_use_async_iterations(map, false)
	NavigationServer3D.map_set_cell_size(map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(map, nm.cell_height)
	NavigationServer3D.map_set_active(map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	return map


## Kill e as the last one, from 3 m away.
func _last(dg, p: Node3D, e) -> void:
	_last_at = e.global_position
	_last_room = dg._nearest_room(Vector2(_last_at.x, _last_at.z))
	var c: Vector3 = dg.ruin.spaces[_last_room].center
	var to := Vector3(c.x - _last_at.x, 0, c.z - _last_at.z)
	var g: Vector3 = dg.ground_hit(_last_at.x, _last_at.z, _last_at.y + 1.0, 12.0)
	var s: Vector3 = dg.ground_hit(_last_at.x + to.normalized().x * minf(3.0, to.length()), _last_at.z + to.normalized().z * minf(3.0, to.length()), _last_at.y + 1.0, 12.0)
	if s == Vector3.INF or absf(s.y - g.y) > 0.5:
		s = g
	p.global_position = s + Vector3.UP * 1.1
	e.elite_traits = []                               # (a Splitting one wouldn't be the last)
	_kill(e)
