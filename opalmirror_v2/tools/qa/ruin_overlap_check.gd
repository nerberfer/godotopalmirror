## Builds many floors (no rendering, no physics) and reports fallen stone that overlaps
## anything it shouldn't: structure (piers, stairs, walls' kit pieces, the dais...) or
## stone from a different fall. Stones of one fall may touch each other, and a heap may
## lean on the wall or stump it was built against.
##   godot --headless --path . -s tools/qa/ruin_overlap_check.gd [-- floors=60 ruin=3]   (QA_LOOK=new, QA_BIOME=amethyst: another look or biome)
extends SceneTree

const SHRINK := 0.06        # (bevels, and stones meant to rest on each other: a touch isn't an overlap)

func _init() -> void:
	var floors := 60
	var ruin := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("floors="): floors = int(a.trim_prefix("floors="))
		if a.begins_with("ruin="): ruin = int(a.trim_prefix("ruin="))
	var biome := OS.get_environment("QA_BIOME")
	if biome == "":
		biome = "sandstone"                   # (its rooms have the most fallen stone)
	var total := 0
	var worst := []
	var n_debris := 0
	for f in floors:
		var gph := RuinGraph.new()
		gph.biome = biome
		gph.generate(6 + f % 4, 7000 + f)
		var b := RuinBuilder.new()
		b.g = gph
		b.solid = Node3D.new()
		b.roof = Node3D.new()
		b.props = Node3D.new()
		b.theme = LevelTheme.THEMES.filter(func(t: Dictionary) -> bool: return t.id == biome)[0]
		PropMesh.set_theme(b.theme)
		b.ruin_base = ruin
		b.heights = OS.get_environment("QA_LOOK") == "new"
		b.build()
		var deb := {}
		for d in b.debris_log:
			deb[str(d[1])] = true
		var boxes := []                       # [aabb, piece, cluster or -1, leans]
		for d in b.debris_log:
			boxes.append([_aabb(b, d[0], d[1]), d[0], d[2], d[3]])
		n_debris += b.debris_log.size()
		var structure := []
		for key: String in b._inst:
			var piece := key.get_slice("|", 1)
			for xf: Transform3D in b._inst[key]:
				if deb.has(str(xf)):
					continue
				structure.append([_aabb(b, piece, xf), piece])
		var hits := 0
		for i in boxes.size():
			var a: Array = boxes[i][0]
			if not boxes[i][3]:
				for st in structure:
					if _hit(a, st[0]):
						hits += 1
						if worst.size() < 12:
							worst.append("floor %d: %s over %s at %s" % [f, boxes[i][1], st[1], str((a[0] as Vector3).snapped(Vector3.ONE * 0.1))])
			for j in range(i + 1, boxes.size()):
				if boxes[i][2] == boxes[j][2]:
					continue
				var o: Array = boxes[j][0]
				if _hit(a, o):
					hits += 1
					if worst.size() < 12:
						worst.append("floor %d: %s over %s (another fall) at %s" % [f, boxes[i][1], boxes[j][1], str((a[0] as Vector3).snapped(Vector3.ONE * 0.1))])
		total += hits
		for n in [b.solid, b.roof, b.props]:
			n.free()
	print("OVERLAP %d floors at ruin %d: %d fallen stones, %d overlaps" % [floors, ruin, n_debris, total])
	for w in worst:
		print("  ", w)
	quit()


## A piece's own box, turned with it: [centre, axes (unit), half sizes], shrunk a touch.
func _aabb(b: RuinBuilder, piece: String, xf: Transform3D) -> Array:
	var a: AABB = b._mesh(piece).get_aabb()
	var c: Vector3 = xf * a.get_center()
	var axes := []
	var half := []
	for k in 3:
		var col: Vector3 = xf.basis[k]
		var ln := col.length()
		axes.append(col / ln)
		half.append(maxf(a.size[k] * 0.5 * ln - SHRINK, 0.0))
	return [c, axes, half]


## Do two turned boxes overlap (separating axis test)?
func _hit(p: Array, q: Array) -> bool:
	var tests: Array = p[1] + q[1]
	for i in 3:
		for j in 3:
			var cx: Vector3 = (p[1][i] as Vector3).cross(q[1][j])
			if cx.length() > 1e-4:
				tests.append(cx.normalized())
	var d: Vector3 = q[0] - p[0]
	for ax: Vector3 in tests:
		var rp := 0.0
		var rq := 0.0
		for k in 3:
			rp += p[2][k] * absf(ax.dot(p[1][k]))
			rq += q[2][k] * absf(ax.dot(q[1][k]))
		if absf(d.dot(ax)) > rp + rq:
			return false
	return true
