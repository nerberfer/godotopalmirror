extends "res://mock/weir.gd"
# what a hole in the mine's roof looks up into: a stope, hollowed out along a seam, propped with timbers, a bucket on its chain, crystal left in the walls
func hollow(u: float, v: float) -> Vector3:
	var a := TAU * u; var y := lerpf(-14.0, 66.0, v); var w := 12.0 + 4.0 * sin(v * 9.0) * v
	var p := Vector3(cos(a) * w * 1.35, y, -9.0 - v * 13.0 + sin(a) * w)
	return p + Vector3(cos(a), 0, sin(a)) * (ns.get_noise_3dv(p * 1.3) * 5.0 + ns.get_noise_3dv(p * 4.0) * 2.0)
func build():
	name_ = "mine_up"; rng.seed = 11
	air(Color(0.42, 0.34, 0.62), 0.10, 0.005, Color(0.72, 0.66, 0.9), Color(0.3, 0.2, 0.5), 0.02, Vector3(0.018, 0.01, 0.032))
	far_fog(Color(0.075, 0.042, 0.135), 0.016); env.background_color = Color(0.075, 0.042, 0.135)
	stone("rock", "ruin/rock_Rock030", Color(1.0, 0.86, 1.12) * 1.15, {"sat": 0.35, "crust": 0.0})
	stone("far", "ruin/rock_Rock030", Color(1.0, 0.86, 1.15) * 2.0, {"sat": 0.25, "rep": 14.0, "crust": 0.0})
	stone("wood", "props/wood", Color(0.62, 0.5, 0.42), {"rep": 1.0, "sat": 0.7})
	stone("iron", "ruin/wall_Slab", Color(0.16, 0.14, 0.17), {"rough": 0.5, "sat": 0.2})
	stone("cut", "ruin/wall_Ashlar", Color(0.75, 0.66, 0.85), {"sat": 0.3})
	shade("crystal", "crystal"); shade("deepcrystal", "crystal", {"glow": 1.7})
	glow_mat("lamp", Color(1.0, 0.55, 0.2), 6.0); glow_mat("dot", Color(1.0, 0.5, 0.18), 5.0)
	sheet("far", 70, 74, hollow, null, null, Vector3(0, 20, -12))
	# platforms, propped wall to wall, each half gone, ladders between
	for k in 6:
		var y := 5.0 + k * 7.5; var z := -8.0 - k * 1.7; var turn := Basis(Vector3.UP, 0.25 * (k % 3) - 0.2)
		for s in [-1, 1]: beam("wood", Vector3(0, y, z) + turn * Vector3(-17, rng.randf_range(-0.4, 0.4), s * 2.4), Vector3(0, y, z) + turn * Vector3(17, rng.randf_range(-0.4, 0.4), s * 2.4), 0.6)
		for i in 26:
			if (k % 2 == 0 and i > 13) or (k % 2 == 1 and i < 12) or rng.randf() < 0.14: continue
			box("wood", Vector3(0, y + 0.4, z) + turn * Vector3(-13.0 + i, rng.randf_range(-0.05, 0.05), 0), Vector3(0.86, 0.16, rng.randf_range(5.4, 6.8)), turn * Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)), Color.WHITE * rng.randf_range(0.7, 1.15))
		for s in [-1, 1]: beam("wood", Vector3(0, y - 0.2, z) + turn * Vector3(s * 5.0, 0, -2.4), Vector3(0, y - 5.0, z - 1.0) + turn * Vector3(s * 12.0, 0, -2.4), 0.42)
		var lx := 4.0 if k % 2 == 0 else -4.0
		for s in [-0.4, 0.4]: beam("wood", Vector3(lx + s, y - 7.0, z + 2.8), Vector3(lx + s, y + 1.4, z + 1.6), 0.12)
		for i in 14: box("wood", Vector3(lx, lerpf(y - 6.8, y + 1.2, i / 13.0), lerpf(z + 2.8, z + 1.6, i / 13.0)), Vector3(0.8, 0.08, 0.08))
		var lp := Vector3(0, y + 1.9, z) + turn * Vector3(-7.0 if k % 2 == 0 else 7.0, 0, 2.2); beam("wood", lp - Vector3.UP * 1.8, lp + Vector3.UP * 0.5, 0.16); box("dot", lp, Vector3(0.3, 0.46, 0.3)); omni(lp + Vector3(0, 0.2, 0.6), Color(1.0, 0.55, 0.25), 3.0, 9.0, false, 0.4)
	chain(Vector3(-1.0, 50, -13.0), Vector3(-1.0, 9.0, -8.5), 0.6, 0.1); tube("wood", [Vector3(-1.0, 7.0, -8.5), Vector3(-1.0, 8.8, -8.5)], [0.75, 0.95], 9, Color.WHITE, false)
	for q in [[Vector3(-14, 2, -14), Vector3(1.0, 0.7, 0.1), 27.0, 1.5], [Vector3(15, 14, -20), Vector3(-1.0, 0.5, 0.2), 24.0, 1.4], [Vector3(-15, 26, -22), Vector3(1.0, 0.45, -0.1), 30.0, 1.7], [Vector3(16, 36, -24), Vector3(-1, 0.3, 0.1), 26.0, 1.5]]: crystal("deepcrystal", q[0], q[1], q[2], q[3], 0.8)
	for i in 34:
		var a := rng.randf() * TAU; var v := rng.randf_range(0.05, 0.9); var p := hollow(a / TAU, v); var inn := (Vector3(0, p.y, -9.0 - v * 13.0) - p).normalized()
		cluster("deepcrystal", p - inn * 0.4, inn + Vector3.UP * rng.randf_range(-0.3, 0.8), rng.randf_range(2.5, 6.0), 7, 0.8, 0.8)
	halo(Vector3(0, 58, -24), 30.0, Color(0.16, 0.11, 0.3))
	spot(Vector3(3, 70, -26), Vector3(0, 0, -9), Color(0.74, 0.66, 1.0), 60.0, 110.0, 24.0, 0.6, true, 0.3)
	for q in [[Vector3(-8, 12, -14), 5.0], [Vector3(9, 26, -18), 6.0], [Vector3(-8, 38, -22), 6.0]]: omni(q[0], Color(0.62, 0.3, 1.0), q[1] * 2.5, 26.0, false, 0.3, 1.0)
	views = [[Vector3(0, -1.0, -3.0), Vector3(0, 9, -13), 100.0]]
func ring(o: Vector3, r: float, n: int) -> Array:
	return range(n + 1).map(func(i): return o + Vector3(0, sin(i * TAU / n) * r, cos(i * TAU / n) * r))
