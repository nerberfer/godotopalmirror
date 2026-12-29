extends SceneTree
## The wind that leads to the nearest enemies (GuideWind): on seeded floors, from every room, its way starts at you and ends at the
## nearest enemies; it blows between fights while you hold a combo, not in one or without, and never toward a sealed boss.
## Env: QA_FLOORS="1,2,3,5"  QA_SEED=7100
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/guide_wind_test.gd
var _bad := 0


func _initialize() -> void:
	_run()


func _check(what: String, ok: bool, more := "") -> void:
	print("WIND %s %s  %s" % ["PASS" if ok else "FAIL", what, more])
	if not ok:
		_bad += 1


func _frames(n: int) -> void:
	for k in n:
		await physics_frame


func _run() -> void:
	await _frames(3)
	var game = root.get_node("Game")
	var floors := OS.get_environment("QA_FLOORS") if OS.get_environment("QA_FLOORS") != "" else "1,2,3,5"
	var sd := int(OS.get_environment("QA_SEED")) if OS.get_environment("QA_SEED") != "" else 7100
	for fl in floors.split(","):
		seed(sd)
		game.set_meta("ruin_seed", sd)
		game.dev_floor = int(fl)
		game.start_run_as("guardian")
		game.god = true
		await _frames(60)
		var d = get_first_node_in_group("Dungeon")
		var p = d.player
		var w = null
		for c in d.get_children():
			if c.has_method("find") and "way" in c:
				w = c
		var asked := 0
		var none := 0
		var by_halls := 0
		var wrong := ""
		var ms := 0.0
		for i in d.ruin.spaces.size():
			if d._pit_sealed and i == d.ruin.exit:
				continue
			var from: Vector3 = d.ruin.spaces[i].doors[0].pos - d.ruin.spaces[i].doors[0].normal * 1.5 + Vector3.UP
			var t := Time.get_ticks_usec()
			w.find(from)
			ms = maxf(ms, (Time.get_ticks_usec() - t) / 1000.0)
			asked += 1
			if w.target == null:
				none += 1
				continue
			if w.way[0].distance_to(from) > 3.0 or Vector2(w.way[w.way.size() - 1].x - w.target.global_position.x, w.way[w.way.size() - 1].z - w.target.global_position.z).length() > 3.1:
				wrong += "room %d; " % i
			if w.target == d._boss_enemy and d._pit_sealed:
				wrong += "room %d leads to the sealed boss; " % i
			var least := INF                             # (nobody nearer by the floor itself, whatever order the halls gave)
			for e in get_nodes_in_group("Enemy"):
				if e.is_dead or e.asleep or d._pit_sealed and e == d._boss_enemy:
					continue
				var path := NavigationServer3D.map_get_path(d.get_world_3d().navigation_map, from, e.global_position, true)
				if path.size() > 1 and path[path.size() - 1].distance_to(e.global_position) < 3.0:
					least = minf(least, w._length(path))
			if w._length(w.way) > least + 1.0:
				wrong += "room %d: %.0f m, but one is %.0f m away; " % [i, w._length(w.way), least]
			if w.way[w.way.size() - 1] == w.target.global_position:
				by_halls += 1
		_check("floor %s: from each room a way to enemies" % fl, wrong == "" and none < asked, "%d rooms, %d with some close by, %d over a gap, at most %.1f ms. %s" % [asked, none, by_halls, ms, wrong])
		if fl != floors.split(",")[0]:
			continue
		var stay: Vector3 = p.global_position
		await _frames(150)
		_check("no combo, no wind", w._gusts.is_empty() and w._count == 0 and not w._air.playing)
		var m = p.melee
		m.combo = 5
		m._running = true
		m.time_left = 9999.0
		await _frames(60)
		_check("with a combo it blows while nobody is after you", w._gusts.size() > 0 and w.target != null, "%d gusts" % w._gusts.size())
		_check("...and you hear it", w._air.playing and w._air.volume_db > -20.0, "%.1f dB" % w._air.volume_db)
		var e = w.target
		_check("...the way it says is walkable to them", w._length(w.way) >= stay.distance_to(e.global_position) - 1.5, "%.1f m" % w._length(w.way))
		e.global_position = p.global_position + Vector3(3, 0, 0)
		e.set("provoked", true)
		await _frames(200)
		_check("...and is still and silent in a fight", w._gusts.is_empty() and not w._air.playing, "%d" % w._gusts.size())
		e.queue_free()
		var took := 0
		while w._gusts.is_empty() and took < 120:
			await physics_frame
			took += 1
		_check("the last one dead, it blows at once", took <= 15, "%.2f s" % (took / 60.0))
		# how often: standing still, and going its way
		for c in [["standing still", 0.0, 1.5, 2.0], ["going its way", 5.0, 2.8, 3.3]]:
			w._count = 5
			w._quiet = 0.0
			var n: int = w._count
			var t := 0
			while w._count == n and t < 400:
				p.velocity = w._dir() * float(c[1]) if w.way.size() > 1 else Vector3.ZERO
				p.global_position = stay
				w._heading = w._dir() if w.way.size() > 1 else w._heading
				await physics_frame
				t += 1
			_check("%s: the next gust" % c[0], t / 60.0 >= c[2] - 0.05 and t / 60.0 <= c[3], "%.2f s" % (t / 60.0))
		m.lose_combo()
		await _frames(150)
		_check("the combo lost, it dies down", w._gusts.is_empty() and not w._air.playing)
		m.combo = 5
		m._running = true
		m.time_left = 9999.0
		game.guide_wind = false
		await _frames(150)
		_check("...and when switched off", w._gusts.is_empty())
		game.guide_wind = true
	print("WIND done: %d problems" % _bad)
	quit(0 if _bad == 0 else 1)
