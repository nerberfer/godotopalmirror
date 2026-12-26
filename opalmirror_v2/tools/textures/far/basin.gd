extends "res://mock/weir.gd"
# what the broken walls of the waterworks look out on: the flooded undercity the conduits drained into. A drowned hall of aqueducts gone wild, no sky
func rag_arcade(x0: float, y0: float, z: float, bays: int, bay: float, tiers: int, gone: Dictionary, thick: float):      # an aqueduct in rough stone, hung with growth
	for t in tiers:
		var hi := bay * (1.15 if t == 0 else 0.95); var y := y0
		for tt in t: y += bay * (1.15 if tt == 0 else 0.95) + 0.5
		for b in bays + 1:
			if gone.has(b) and t >= gone[b]: continue
			var x := x0 + b * bay; var n := int(hi / 1.9) + 1
			for k in n: rough("far", Vector3(x + rng.randf_range(-0.15, 0.15), y + (k + 0.5) * hi / n, z + rng.randf_range(-0.2, 0.2)), Vector3(bay * 0.27, hi / n + 0.1, thick), Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)), 0.18, 0.2)
			if b == bays or gone.has(b + 1) and t >= gone[b + 1]: continue
			var r := bay * 0.37; var c := Vector3(x + bay * 0.5, y + hi - r - 0.7, z)
			for k in 9:
				var a := PI * (k + 0.5) / 9.0; rough("far", c + Vector3(cos(a), sin(a), 0) * (r + 0.6), Vector3(1.5, r * 0.42, thick * 0.97), Basis(Vector3.BACK, a), 0.2, 0.16)
			for k in 5: rough("far", Vector3(x + (k + 0.5) * bay / 5.0, y + hi + 0.35, z), Vector3(bay / 5.0 + 0.1, 1.25, thick * 1.12), Basis(Vector3.UP, rng.randf_range(-0.04, 0.04)), 0.2, 0.2)
			for k in 7:
				var p := Vector3(x + rng.randf() * bay, y + hi - 0.2, z + thick * 0.62); big_strand(p, rng.randf_range(1.5, 6.5))
			for k in 6: plant("small_clump", Vector3(x + rng.randf() * bay, y + hi + 0.9, z + thick * rng.randf_range(0.0, 0.55)), rng.randf_range(2.0, 4.5))
func big_strand(at: Vector3, length: float):
	var key := "leaf|small_strand|%d" % (rng.randi() % 6)
	if not made.has(key): made[key] = _small_strand()
	batch.get_or_add(key, []).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(4.0, length, 4.0)), at))
func build():
	name_ = "basin"; rng.seed = 5
	air(Color(0.26, 0.46, 0.4), 0.2, 0.012, Color(0.72, 0.9, 0.82), Color(0.14, 0.3, 0.24), 0.02, Vector3(0.008, 0.021, 0.018))
	far_fog(Color(0.045, 0.115, 0.088), 0.0095)
	env.ssr_enabled = true; env.ssr_max_steps = 128; env.ssr_fade_in = 0.05; env.ssr_fade_out = 2.0; env.ssr_depth_tolerance = 0.8
	wild("block", "ruin/wall_Slab", {"tint": Vector3(0.55, 0.64, 0.56), "moss": 0.42, "moss_wall": 0.1, "wet": 0.9})
	wild("rock", "ruin/rock_Rock030", {"tint": Vector3(1.15, 1.4, 1.25), "moss": 0.62, "moss_wall": 0.2, "wet": 0.9})
	wild("step", "ruin/rock_Rock030", {"tint": Vector3(1.0, 1.2, 1.1), "moss": 0.36, "moss_wall": 0.05, "wet": 1.0})
	wild("bank", "ruin/floor_Ground102", {"tint": Vector3(0.45, 0.42, 0.32), "moss": 0.62, "moss_wall": 0.4, "wet": 0.5})
	wild("far", "ruin/wall_Slab", {"tint": Vector3(0.75, 0.9, 0.8), "moss": 0.6, "moss_wall": 0.25, "rep": 7.0, "wet": 0.7})
	stone("root", "ruin/rock_Rock030", Color(0.8, 0.52, 0.34), {"rep": 0.8, "rough": 0.6}); stone("iron", "ruin/wall_Slab", Color(0.24, 0.17, 0.11), {"rough": 0.5})
	var lm := ShaderMaterial.new(); lm.shader = load("res://mock/leaf.gdshader"); rough_mat["leaf"] = lm
	glow_mat("lamp", Color(1.0, 0.52, 0.2), 7.0); glow_mat("dot", Color(1.0, 0.55, 0.22), 4.0); shade("fall", "fall", {}, false); shade("water", "water", {"wave": 0.03, "body": Vector3(0.004, 0.013, 0.01)})
	# where you stand: a room whose end wall has fallen into the water
	if not BAKE: near()
	# the water, black, a few metres down; broken things standing in it
	plane(ms["water"].mat, Vector3(0, -3.6, -130), Vector2(500, 332))
	for q in [[-9.0, -15.0, 3.0], [-5.5, -19.0, 1.8], [8.5, -17.0, 2.6], [3.6, -24.0, 1.7], [-14.0, -24.0, 4.0], [15.0, -28.0, 4.5], [-2.0, -34.0, 2.2]]:
		var s: float = q[2]; rough("rock", Vector3(q[0], -3.7 + s * 0.16, q[1]), Vector3(s * 1.7, s * 0.9, s * 1.3), Basis(Vector3.UP, rng.randf() * TAU), 0.7, 0.35)
		for k in 7: plant("reed", Vector3(q[0] + rng.randf_range(-0.8, 0.8) * s, -3.6, q[1] + 0.7 * s), rng.randf_range(1.0, 1.7))
		for k in 4: plant("small_clump", Vector3(q[0] + rng.randf_range(-0.5, 0.5) * s, -3.6 + s * 0.5, q[1] + rng.randf_range(-0.2, 0.4) * s), rng.randf_range(0.9, 1.7))
	# sunken stair of slabs going down into it, and on, far out, coming up again
	for i in 9: rough("step", Vector3(0.4 + 0.3 * sin(i * 0.8), -0.6 - i * 0.42, -5.9 - i * 1.05), Vector3(3.3, 0.55, 1.25), Basis(Vector3.UP, rng.randf_range(-0.12, 0.12)), 0.3, 0.1)
	# the aqueducts
	if BAKE:
		env.background_color = Color(0.03, 0.08, 0.06); rag_arcade(-64.5, -5.0, -44, 11, 12.0, 3, {0: 2, 1: 2, 4: 2, 5: 1, 6: 1, 7: 2, 10: 2, 11: 1}, 4.4); rag_arcade(-112, -5.0, -92, 14, 16.0, 4, {6: 3, 7: 2, 8: 2, 9: 3}, 5.5)
		for q in [[-30.0, 62.0, -70.0, 6.0, 17.0], [44.0, 60.0, -72.0, 32.0, 14.0], [-62.0, 60.0, -80.0, -40.0, 14.0]]: spot(Vector3(q[0], q[1], q[2]), Vector3(q[3], -4, -52), Color(0.6, 0.95, 0.76), 34.0, 120.0, q[4], 1.0, true, 0.3)
		for q in [[-24.0, -30.0, 9.0], [22.0, -30.0, 9.0], [0.0, -26.0, 6.0]]: spot(Vector3(q[0], 30, q[1] + 14), Vector3(q[0] * 1.3, 4, -46), Color(0.45, 0.8, 0.64), q[2], 90.0, 44.0, 0.0, false)
		for q in [[-38.5, 10.1, 4.0], [32.0, 10.1, 5.0], [-17.0, 22.6, 2.6]]: fall("fall", Vector3(q[0], q[1], -41.4), Vector3.RIGHT, q[2], q[1] + 3.6, Color(0.16, 0.29, 0.23), 2.2); halo(Vector3(q[0], -3.0, -39.0), 6.0, Color(0.05, 0.105, 0.083))
		for i in 26: var x := rng.randf_range(-60, 60); big_strand(Vector3(x, rng.randf_range(20, 38), rng.randf_range(-40, -28)), rng.randf_range(6, 18))
	else: rag_arcade(-46, -5.0, -44, 8, 10.5, 2, {4: 1, 5: 1, 6: 2}, 4.0); rag_arcade(-78, -5.0, -84, 11, 14.0, 3, {7: 2, 8: 1}, 5.0)
	# great conduits in the far walls, pouring
	for q in [[-24.0, 9.0, -64.0, 5.0], [27.0, 13.0, -74.0, 6.0]]:
		var r: float = q[3]
		for i in 15: var a := TAU * i / 15.0; rough("far", Vector3(q[0] + cos(a) * r * 1.15, q[1] + sin(a) * r * 1.15, q[2]), Vector3(r * 0.42, r * 0.5, 4.0), Basis(Vector3.BACK, a), 0.25, 0.3)
	fall("fall", Vector3(-24, 6.4, -61.8), Vector3.RIGHT, 5.0, 10.0, Color(0.12, 0.215, 0.17), 2.6); fall("fall", Vector3(27, 9.6, -71.8), Vector3.RIGHT, 6.0, 13.2, Color(0.11, 0.2, 0.16), 2.6)
	fall("fall", Vector3(5.5, 8.0, -41.6), Vector3.RIGHT, 3.2, 11.6, Color(0.15, 0.27, 0.215), 2.0); fall("fall", Vector3(7.4, 8.0, -41.4), Vector3.RIGHT, 1.0, 11.6, Color(0.18, 0.31, 0.25), 2.0)
	for q in [[5.8, -39.5, 5.0], [-24.0, -59.0, 6.5], [27.0, -69.0, 7.5]]: halo(Vector3(q[0], -3.0, q[1]), q[2], Color(0.045, 0.095, 0.075))
	# rock closing over it all: this is a cave under a city
	stone("rockfar", "ruin/rock_Rock030", Color(0.8, 0.98, 0.9) * 1.3, {"sat": 0.3, "rep": 12.0, "moss": 0.45, "moss_c": Vector3(0.3, 0.4, 0.2)})
	sheet("rockfar", 56, 26, func(u: float, v: float) -> Vector3: var a := lerpf(-1.5, 1.5, u); var r := 122.0 - 52.0 * v * v * v; var p := Vector3(sin(a) * r, -9 + v * 100.0, -8 - cos(a) * r); return p + Vector3(sin(a), 0, -cos(a)) * (ns.get_noise_3dv(p * 0.3) * 24.0 + ns.get_noise_3dv(p * 1.1) * 9.0), null, null, Vector3(0, 8, -50))
	for i in 9: var x := rng.randf_range(-40, 40); box("dot", Vector3(x, [7.9, 19.6][i % 2], [-41.6, -80.6][i % 2]), Vector3(0.22, 0.4, 0.22))
	for i in 40: big_strand(Vector3(rng.randf_range(-34, 34), rng.randf_range(24, 34), rng.randf_range(-62, -40)), rng.randf_range(6, 16))
	for i in 16: var x := rng.randf_range(-30, 30); root("root", Vector3(x, 34, rng.randf_range(-60, -42)), func(_p): return [Vector3.DOWN, Vector3.BACK * 0.1], rng.randi_range(40, 80), rng.randf_range(0.12, 0.35), 0.5, Color(0.7, 0.7, 0.6))
	flush()
	# light comes down one shaft in the middle distance, behind the near aqueduct
	spot(Vector3(-12, 52, -66), Vector3(2, -4, -56), Color(0.6, 0.95, 0.76), 26.0, 95.0, 17.0, 1.2, true, 0.3)
	spot(Vector3(6, 40, -100), Vector3(0, -3, -30), Color(0.6, 0.95, 0.8), 20.0, 130.0, 32.0, 0.0, true, 0.3)
	spot(Vector3(4, 22, -24), Vector3(0.2, 0, -3.0), Color(0.62, 0.95, 0.84), 7.0, 40.0, 16.0, 0.2)
	spot(Vector3(-20, 26, -16), Vector3(0, 4, -46), Color(0.45, 0.75, 0.6), 7.0, 80.0, 40.0, 0.0, false)
	halo(Vector3(-3, 6, -66), 34.0, Color(0.05, 0.125, 0.095)); halo(Vector3(-7, 30, -70), 26.0, Color(0.03, 0.08, 0.06))
	views = [[Vector3(-0.6, 1.9, -0.9), Vector3(-1.6, 1.2, -30), 70.0]]
func near():
	var _u = 0; var g = load("res://scripts/World/Ruin/ruin_look.gd").ground("cobble"); plane(g, Vector3(0, 0, 0), Vector2(16, 9.4))
	for i in 15: rough("step", Vector3(-8.0 + i * 1.15, -0.45 + rng.randf_range(-0.1, 0.06), -4.7 + ns.get_noise_1d(i * 9.0) * 1.6), Vector3(1.4, 1.2, 1.5), Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)), 0.35, 0.12)
	for s in [-1, 1]:
		var y := 0.0
		while y < 11.0:
			var h := rng.randf_range(0.95, 1.4); var deep := 1.0 - 0.35 * smoothstep(3.0, 9.0, y)
			for z in [-0.6, -2.7]: rough("block", Vector3(s * (5.9 + rng.randf_range(-0.1, 0.1)) - s * 0.9 * smoothstep(5.0, 11.0, y), y + h * 0.5, z - deep + rng.randf_range(-0.15, 0.15)), Vector3(2.3, h, 2.1), Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)), 0.18, 0.1)
			y += h * 0.98
		for i in 10: root("root", Vector3(s * (4.75 + rng.randf_range(0.0, 0.1)), rng.randf_range(4.0, 8.0), rng.randf_range(-3.6, 0.2)), func(_p): return [Vector3.DOWN, Vector3(-s, 0, 0)], rng.randi_range(14, 28), rng.randf_range(0.03, 0.075), 0.55, Color(1.0, 0.85, 0.75))
		for i in 14: plant("small_clump", Vector3(s * 4.75, rng.randf_range(1.0, 8.5), rng.randf_range(-3.8, 0.0)), rng.randf_range(0.5, 0.9), Basis(Vector3.BACK, s * 1.3))
	for i in 11:                          # what's left of the arch over the gap
		if i in [6, 7]: continue
		var a := PI * (i + 0.5) / 11.0; rough("block", Vector3(cos(a) * 5.4, 7.0 + sin(a) * 3.0, -2.6), Vector3(1.6, 1.9, 2.4), Basis(Vector3.BACK, a), 0.2, 0.12)
	for i in 30: var a := rng.randf_range(0.25, PI - 0.25); strand(Vector3(cos(a) * 4.7, 6.7 + sin(a) * 2.4, -2.6 + rng.randf_range(-1.1, 1.1)), rng.randf_range(0.8, 2.0) + 1.6 * pow(rng.randf(), 3.0)); plant("small_clump", Vector3(cos(a) * 4.8, 6.8 + sin(a) * 2.45, -1.5 + rng.randf_range(-0.6, 0.3)), rng.randf_range(0.5, 0.9), Basis(Vector3.RIGHT, 1.7))
	for i in 20: var a := rng.randf_range(0.3, PI - 0.3); var c := clampf(a + rng.randf_range(-0.9, 0.9), 0.2, PI - 0.2); loop(Vector3(cos(a) * 4.7, 6.8 + sin(a) * 2.4, -2.0), Vector3(cos(c) * 4.7, 6.8 + sin(c) * 2.4, -1.8), rng.randf_range(0.2, 0.6) + absf(a - c) * 0.6, 0.014 + 0.05 * pow(rng.randf(), 2.0))
	for i in 120:
		var x := rng.randf_range(-6, 6); var z := rng.randf_range(-4.4, 2.0)
		if absf(x) < 2.3 + 0.6 * sin(z) and z > -3.6 or ns.get_noise_2d(x * 7.0, z * 7.0) < 0.0: continue
		plant("reed" if rng.randf() < 0.5 else "grass", Vector3(x, -0.02, z), rng.randf_range(0.4, 0.95))
	for i in 14: plant("reed", Vector3(rng.randf_range(-5, 5), -0.05, -4.6 + rng.randf_range(-0.5, 0.3)), rng.randf_range(0.6, 1.1))
