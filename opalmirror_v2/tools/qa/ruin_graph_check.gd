extends SceneTree
## Generates many floors with RuinGraph (no rendering) and reports layout problems:
## rooms overlapping, hallways cutting through other rooms or crossing each other, doorways
## crowded together, stairs squeezed steeper than the standard step, an exit not at the edge.
##   godot --headless --path . -s tools/qa/ruin_graph_check.gd [-- biome=sandstone] [-- force=island]
## biome= gives the floors that theme's own rooms (RuinGraph.BIOME_ROOMS); force= puts that kind on every floor.

const N := 300

func _init() -> void:
	var counts := {}
	var examples := {}
	var biome := ""
	var force := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("biome="): biome = a.trim_prefix("biome=")
		if a.begins_with("force="): force = a.trim_prefix("force=")
	var kinds := {}
	var note := func(kind: String, seed_v: int, detail: String) -> void:
		counts[kind] = counts.get(kind, 0) + 1
		if not examples.has(kind):
			examples[kind] = "seed %d: %s" % [seed_v, detail]
	for sd in N:
		var g := RuinGraph.new()
		g.biome = biome
		g.force_kind = force
		g.generate(6 + sd % 4, 1000 + sd)
		var n := g.spaces.size()
		for sp in g.spaces:
			kinds[sp.kind] = kinds.get(sp.kind, 0) + 1
		counts["(hallways with no clear route)"] = counts.get("(hallways with no clear route)", 0) + g.clipped_links
		counts["(hallways dropped)"] = counts.get("(hallways dropped)", 0) + g.pruned_links
		examples["(hallways with no clear route)"] = ""
		examples["(hallways dropped)"] = ""
		counts["(rooms nudged)"] = counts.get("(rooms nudged)", 0) + g.nudged_rooms
		examples["(rooms nudged)"] = ""
		var why := g.verify()
		if why != "":
			note.call("floor failed verification", 1000 + sd, why)
		var deg := {}
		for l in g.links:
			deg[l.a] = deg.get(l.a, 0) + 1
			deg[l.b] = deg.get(l.b, 0) + 1
		for i in n:
			if deg.get(i, 0) < 2:
				note.call("room with one way in", 1000 + sd, "room %d (%s)" % [i, g.spaces[i].kind])
		# rooms overlapping
		for i in n:
			for j in range(i + 1, n):
				var inter := Geometry2D.intersect_polygons(g.spaces[i].poly, g.spaces[j].poly)
				if not inter.is_empty():
					note.call("rooms overlap", 1000 + sd, "%d %s / %d %s" % [i, g.spaces[i].kind, j, g.spaces[j].kind])
		# hallways through other rooms, and crossing other hallways
		for li in g.links.size():
			var l: Dictionary = g.links[li]
			var path: PackedVector3Array = l.path
			if g._through_room(l) >= 0:
				note.call("hallway clips a room", 1000 + sd, "link %d-%d into %d" % [l.a, l.b, g._through_room(l)])
			if l.get("join", false):
				counts["(thick doorways)"] = counts.get("(thick doorways)", 0) + 1
				examples.get_or_add("(thick doorways)", "seed %d" % (1000 + sd))
				var gap := Vector3(l.da.pos).distance_to(l.db.pos)
				if absf(gap - RuinGraph.JOIN) > 0.05 or absf(l.da.pos.y - l.db.pos.y) > 0.01 or Vector3(l.da.normal).dot(l.db.normal) > -0.98:
					note.call("thick doorway misaligned", 1000 + sd, "link %d-%d gap %.2f m" % [l.a, l.b, gap])
			# each end of the hallway sits on one of its room's doorways, square to the wall
			for e in 2:
				var at: Vector3 = path[0] if e == 0 else path[path.size() - 1]
				var sp: Dictionary = g.spaces[l.a if e == 0 else l.b]
				var on_door := false
				for d in sp.doors:
					if Vector3(d.pos).distance_to(at) < 0.05:
						on_door = true
				if not on_door:
					note.call("hallway end off its doorway", 1000 + sd, "link %d-%d end %d (%s)" % [l.a, l.b, e, sp.kind])
			for k in range(2, path.size() - 2):
				var q := Vector2(path[k].x, path[k].z)
				for i in n:
					if i == l.a or i == l.b:
						continue
					if Geometry2D.is_point_in_polygon(q, g.spaces[i].poly):
						var why2 := "clear-line link"
						for ex in g.extra:
							if (ex[0] == l.a and ex[1] == l.b) or (ex[0] == l.b and ex[1] == l.a):
								why2 = ex[2]
						note.call("hallway through a room (%s)" % why2, 1000 + sd, "link %d-%d through %d (%s)" % [l.a, l.b, i, g.spaces[i].kind])
			for lj in range(li + 1, g.links.size()):
				var m: Dictionary = g.links[lj]
				var crossed := false
				for a in range(1, path.size()):
					for b in range(1, m.path.size()):
						var x = Geometry2D.segment_intersects_segment(Vector2(path[a - 1].x, path[a - 1].z), Vector2(path[a].x, path[a].z),
							Vector2(m.path[b - 1].x, m.path[b - 1].z), Vector2(m.path[b].x, m.path[b].z))
						if x != null and absf(path[a].y - m.path[b].y) < 6.0:
							crossed = true
				if crossed:
					var shared: bool = l.a == m.a or l.a == m.b or l.b == m.a or l.b == m.b
					note.call("hallways cross (share a room)" if shared else "hallways cross (open)", 1000 + sd, "%d-%d and %d-%d" % [l.a, l.b, m.a, m.b])
			for f in l.get("flights", []):
				if float(f.run) < RuinGraph.STEP_RUN - 0.01:
					note.call("stair squeezed steeper", 1000 + sd, "run %.2f m per step" % f.run)
		# doorways crowded on one room
		for i in n:
			var ds: Array = g.spaces[i].doors
			for a in ds.size():
				for b in range(a + 1, ds.size()):
					var dd := Vector3(ds[a].pos).distance_to(ds[b].pos)
					if dd < 0.5:
						note.call("doorways on top of each other", 1000 + sd, "room %d (%s)" % [i, g.spaces[i].kind])
					elif dd < RuinGraph.DOOR_W + 1.0:
						note.call("doorways crowded", 1000 + sd, "room %d (%s) %.1f m apart" % [i, g.spaces[i].kind, dd])
		# the exit should be one of the two rooms furthest from the floor's middle
		var mid := Vector3.ZERO
		for sp in g.spaces:
			mid += sp.center
		mid /= n
		var dists := []
		for i in n:
			dists.append([Vector2(g.spaces[i].center.x - mid.x, g.spaces[i].center.z - mid.z).length(), i])
		dists.sort_custom(func(x, y): return x[0] > y[0])
		if dists[0][1] != g.exit and dists[1][1] != g.exit:
			note.call("exit not at the edge", 1000 + sd, "exit %d is #%d furthest" % [g.exit, dists.map(func(e): return e[1]).find(g.exit) + 1])
		if g.exit == g.start:
			note.call("start is the exit", 1000 + sd, "")
		var grand: bool = g.spaces[g.exit].kind in ["great", "chasm"]
		if not grand:
			note.call("exit not a grand room", 1000 + sd, g.spaces[g.exit].kind)
	print("CHECKED %d floors%s; rooms %s" % [N, " (%s)" % biome if biome != "" else "", kinds])
	for k in counts:
		print("  %-26s %4d   e.g. %s" % [k, counts[k], examples[k]])
	if counts.is_empty():
		print("  no problems found")
	quit()
