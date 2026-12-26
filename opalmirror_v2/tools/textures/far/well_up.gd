extends "res://mock/basin.gd"
# what a hole in the waterworks' roof looks up into: a round cistern the conduits emptied into, ring over ring of arches, water still coming down it, roots from the city above
func wall_at(a: float, y: float) -> Vector3: return Vector3(cos(a) * 15.0, y, -13.0 + sin(a) * 15.0)
func build():
	name_ = "well_up"; rng.seed = 8
	air(Color(0.26, 0.46, 0.4), 0.16, 0.006, Color(0.72, 0.9, 0.82), Color(0.14, 0.3, 0.24), 0.02, Vector3(0.008, 0.021, 0.018))
	far_fog(Color(0.045, 0.115, 0.088), 0.014); env.background_color = Color(0.045, 0.115, 0.088)
	wild("far", "ruin/wall_Slab", {"tint": Vector3(0.75, 0.9, 0.8), "moss": 0.6, "moss_wall": 0.25, "rep": 7.0, "wet": 0.7})
	stone("root", "ruin/rock_Rock030", Color(0.8, 0.62, 0.44), {"rep": 0.8, "rough": 0.6}); stone("iron", "ruin/wall_Slab", Color(0.24, 0.17, 0.11), {"rough": 0.5})
	var lm := ShaderMaterial.new(); lm.shader = load("res://mock/leaf.gdshader"); rough_mat["leaf"] = lm
	glow_mat("dot", Color(1.0, 0.55, 0.22), 4.0); shade("fall", "fall", {}, false)
	stone("back", "ruin/wall_Ashlar", Color(0.55, 0.68, 0.6), {"sat": 0.3, "rep": 6.0, "moss": 0.45, "moss_c": Vector3(0.3, 0.4, 0.2)})
	sheet("back", 40, 30, func(u: float, v: float) -> Vector3: var p := wall_at(u * TAU, lerpf(-12.0, 78.0, v)); return p + Vector3(cos(u * TAU), 0, sin(u * TAU)) * 3.4, null, null, Vector3(0, 20, -13))
	var n := 14
	for t in 9:                                      # ring over ring: piers, round heads, a ledge
		var y := -10.0 + t * 8.6
		for k in n:
			var a := TAU * (k + 0.5 * (t % 2)) / n; var b := Basis(Vector3.UP, -a + PI * 0.5); var gone := rng.randf() < 0.12
			for i in 3: rough("far", wall_at(a, y + 0.9 + i * 1.75) + b.z * 0.4, Vector3(1.7, 1.8, 2.4), b, 0.18, 0.18)
			if gone: continue
			var c := wall_at(a + TAU * 0.5 / n, y + 4.7) + Basis(Vector3.UP, -(a + PI / n) + PI * 0.5).z * 0.6; var b2 := Basis(Vector3.UP, -(a + PI / n) + PI * 0.5)
			for i in 7: var q := PI * (i + 0.5) / 7.0; rough("far", c + b2 * Vector3(cos(q) * 2.75, sin(q) * 2.5, 0), Vector3(1.3, 1.35, 2.0), b2 * Basis(Vector3.BACK, q), 0.2, 0.15)
			for i in 3: rough("far", wall_at(a + TAU * (i + 0.5) / (n * 3.0), y + 8.0) + b2.z * -0.5, Vector3(2.4, 0.9, 3.0), Basis(Vector3.UP, -(a + TAU * (i + 0.5) / (n * 3.0)) + PI * 0.5), 0.2, 0.14)
			for i in 3: big_strand(wall_at(a + rng.randf() * TAU / n, y + 7.7) * Vector3(0.88, 1, 1) + Vector3(0, 0, 0), rng.randf_range(1.5, 6.0))
			for i in 2: plant("small_clump", wall_at(a + rng.randf() * TAU / n, y + 8.4) + b2.z * -1.4, rng.randf_range(2.0, 4.0))
	for q in [[4.2, 14.0, 2.6, 60.0], [5.4, 31.0, 3.4, 60.0], [3.3, 48.0, 2.4, 60.0], [4.75, 57.0, 1.6, 70.0]]:      # broken conduits, pouring
		var a: float = q[0]; var p := wall_at(a, q[1]); var inn := Vector3(-cos(a), 0, -sin(a)); var side := inn.cross(Vector3.UP); var bb := Basis(side, Vector3.UP, -inn)
		for i in 13: var e := TAU * i / 13.0; rough("far", p + inn * 1.6 + bb * Vector3(cos(e) * 3.0, sin(e) * 3.0, 0), Vector3(1.2, 1.5, 3.4), bb * Basis(Vector3.BACK, e), 0.25, 0.18)
		fall("fall", p + inn * 3.6 + Vector3.DOWN * 2.2, side, q[2], q[3], Color(0.17, 0.31, 0.25) * 1.2, 2.0); fall("fall", p + inn * 3.9 + Vector3.DOWN * 2.2 + side * 0.6, side, float(q[2]) * 0.4, q[3], Color(0.2, 0.36, 0.29), 1.6)
	for k in 3:                                      # iron walkways across it, one hanging
		var y: float = [9.0, 26.0, 43.0][k]; var a: float = [0.5, 2.3, 1.1][k]; var p := wall_at(a, y); var e := wall_at(a + PI * 0.9, y + [0.0, -3.0, 1.0][k])
		for s in [-1, 1]: beam("iron", p + Vector3(0, 0, s * 0.9), e + Vector3(0, 0, s * 0.9), 0.36); beam("iron", p + Vector3(0, 1.4, s * 0.9), e + Vector3(0, 1.4, s * 0.9), 0.14)
		for i in 24: if rng.randf() > 0.12: box("iron", p.lerp(e, (i + 0.5) / 24.0), Vector3(0.7, 0.1, 1.9), Basis(Vector3.UP, atan2(-(e - p).z, (e - p).x)))
		var lp := p.lerp(e, 0.3) + Vector3.UP * 1.7; box("dot", lp, Vector3(0.3, 0.46, 0.3)); omni(lp, Color(1.0, 0.55, 0.25), 3.0, 9.0, false, 0.4)
	for i in 14: var a := rng.randf() * TAU; var r := rng.randf_range(4.0, 12.0); root("root", Vector3(cos(a) * r, 74, -13 + sin(a) * r), func(_p): return [Vector3.DOWN, Vector3.BACK * 0.1], rng.randi_range(60, 150), rng.randf_range(0.14, 0.4), 0.45, Color(0.7, 0.7, 0.6))
	flush()
	halo(Vector3(0, 74, -13), 34.0, Color(0.06, 0.16, 0.115))
	spot(Vector3(4, 84, -16), Vector3(-1, 0, -12), Color(0.6, 0.95, 0.78), 60.0, 120.0, 20.0, 0.6, true, 0.3)
	for q in [[Vector3(-6, 14, -12), 4.0], [Vector3(6, 32, -16), 5.0], [Vector3(-4, 50, -14), 6.0]]: omni(q[0], Color(0.4, 0.85, 0.65), q[1] * 2.0, 26.0, false, 0.25, 1.0)
	views = [[Vector3(0, -1.0, -3.0), Vector3(0, 9, -13), 100.0]]
