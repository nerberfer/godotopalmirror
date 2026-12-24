extends SceneTree
## The Opalbuster's Wrecker charge (AbCharge) in real rooms: on seeded amethyst floors it charges you from 5-11 m away, from
## random spots, with and without something standing between you. Half the time you stand still, half the time you are gone
## just before it arrives (a dodge), so it has the room's walls ahead of it.
##   never stunned (there are no crystals), hardly ever runs into anything head on, and it still gets to you if you stand still
## Env: QA_SEEDS=2 QA_FLOOR=5 QA_TRIES=40 (each seed), QA_VERBOSE=1. Exits 1 on a problem.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/charge_rooms_test.gd
var _started := false
var _n := {"open": 0, "open_hit": 0, "blocked": 0, "blocked_hit": 0, "dodged": 0, "stunned": 0, "crashed": 0, "skids": 0}


func _env(k: String, other: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else other


func _process(_dt: float) -> bool:
	if not _started and root.get_node_or_null("Game"):
		_started = true
		_main()
	return false


func _frames(n: int) -> void:
	for k in n:
		await physics_frame


func _main() -> void:
	await _frames(3)
	for s in int(_env("QA_SEEDS", "2")):
		await _floor(7100 + s)
	var runs: int = _n.open + _n.blocked + _n.dodged
	var ok: bool = runs > 0 and _n.stunned == 0 and _n.crashed <= runs * 0.05 and _n.open_hit >= _n.open * 0.85 and _n.blocked_hit >= _n.blocked * 0.6
	print("CHARGE %s %s" % ["PASS" if ok else "FAIL", _n])
	quit(0 if ok else 1)


func _floor(s: int) -> void:
	seed(s)
	var game = root.get_node("Game")
	game.sandbox = false
	game.new_run()
	game.floor_num = int(_env("QA_FLOOR", "5"))
	game.dev_run = true
	game.set_meta("ruin_seed", s)
	await process_frame                                  # (a floor built during a physics frame never gets its navmesh)
	var inst: Node = load("res://scenes/game_root.tscn").instantiate()
	root.add_child(inst)
	current_scene = inst
	await _frames(25)
	paused = false
	var p = get_first_node_in_group("Player")
	p.set_physics_process(false)
	p.health_component.MaxHealth = 1.0e7
	p.health_component.health = 1.0e7
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()
	var e = load("res://scenes/enemies/opalbuster.tscn").instantiate()
	inst.get_node("WorldView/WorldViewport/Dungeon").entities.add_child(e)
	e.global_position = p.global_position + Vector3(2, -0.9, 0)      # (on the floor: the void takes what falls)
	await _frames(5)
	var map: RID = e.nav.get_navigation_map()
	for k in 600:                                        # (the navmesh is baked in the background)
		if NavigationServer3D.map_get_random_point(map, 1, true) != Vector3.ZERO:
			break
		await _frames(1)
	var c = e.state_machine.get_node("Charge")
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var tries := 0
	for i in 20000:
		if tries >= int(_env("QA_TRIES", "40")):
			break
		var a := NavigationServer3D.map_get_random_point(map, 1, true)
		var b := a + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(5.0, 11.0)
		var on := NavigationServer3D.map_get_closest_point(map, b)
		if on.distance_to(b) > 0.4 or absf(on.y - a.y) > 0.6:
			continue
		b = on
		var path := NavigationServer3D.map_get_path(map, a, b, true)
		var long := 0.0
		for k in range(1, path.size()):
			long += path[k].distance_to(path[k - 1])
		if path.size() < 2 or path[-1].distance_to(b) > 0.5 or long > a.distance_to(b) * 1.5:
			continue
		var q := PhysicsRayQueryParameters3D.create(a + Vector3.UP * 1.1, b + Vector3.UP * 1.1, 1)
		var blocked := not space.intersect_ray(q).is_empty()
		if not blocked and tries % 2 == 0:
			continue                                     # (as many with something between you as without)
		tries += 1
		await _charge(e, c, p, a, b, blocked, tries % 4 >= 2)
	inst.queue_free()
	await _frames(3)


func _charge(e, c, p, a: Vector3, b: Vector3, blocked: bool, dodge: bool) -> void:
	e.state_machine.transition_to("EnemyChase")
	e.attack_timer = 99.0
	e.global_position = a + Vector3.UP * 0.05
	e.velocity = Vector3.ZERO
	p.global_position = b + Vector3.UP * 1.0
	p.health_component.clear_invuln()
	await _frames(2)
	e.state_machine.transition_to("Charge")
	c._t = 0.3                                           # (no need to sit through its wind-up)
	var hp: float = p.health_component.health
	var crashed := false
	var stunned := false
	var skid := false
	var gone := false
	var was := 0.0
	var track := []
	for k in 330:
		await physics_frame
		if e.state_machine.current_state != c:
			break
		if c._phase == c.Phase.RUN:
			if k % 6 == 0:
				track.append(Vector2(e.global_position.x, e.global_position.z).snappedf(0.1))
			if was > 7.0 and c._ran > 0.1 and e.wall_hit_normal().dot(c._dir) < -0.7:
				crashed = true
				track.append(e.wall_hit_normal())
				track.append([c._rounding, c._locked, c._hit, c._dir])
			was = e.get_real_velocity().slide(Vector3.UP).length()
			if dodge and not gone and e.strike_in < 0.12:
				gone = true
				p.global_position += c._dir.cross(Vector3.UP) * (2.6 if randf() < 0.5 else -2.6)
		elif c._phase == c.Phase.STUNNED:
			stunned = true
			break
		elif c._phase == c.Phase.SKID:
			skid = true
	var hit: bool = p.health_component.health < hp
	if dodge:
		_n.dodged += 1
	else:
		_n["blocked" if blocked else "open"] += 1
		if hit:
			_n["blocked_hit" if blocked else "open_hit"] += 1
	_n.stunned += int(stunned)
	_n.crashed += int(crashed)
	_n.skids += int(skid)
	if _env("QA_VERBOSE", "") != "" and (crashed or stunned or not dodge and not hit):
		print("  %s%s from %s to %s: crashed %s stunned %s hit %s, %s" % ["dodged, " if dodge else "", "blocked" if blocked else "open", a.snappedf(0.1), b.snappedf(0.1), crashed, stunned, hit, track])
