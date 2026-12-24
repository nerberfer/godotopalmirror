extends "res://mock/weir.gd"
# what the broken walls of the mine look out on: the great shaft the city dug its crystal from
const C := Vector3(0, 0, -84)      # its middle
const R2 := 58.0
func shaft(u: float, v: float) -> Vector3:
	var a := TAU * u; var y := lerpf(-135.0, 96.0, v)
	var spiral := y + a / TAU * 12.0; var step := fposmod(spiral, 12.0) / 12.0
	var r := R2 + (floorf(spiral / 12.0)) * 1.6 + smoothstep(0.0, 0.12, step) * 0.0 + (5.0 if step < 0.0 else 0.0)
	r *= mix_(1.0, 0.04, smoothstep(0.70, 1.0, v))
	var p := C + Vector3(sin(a) * r, y - 26.0 * smoothstep(0.8, 1.0, v), cos(a) * r)
	return p + Vector3(sin(a), 0, cos(a)) * (ns.get_noise_3dv(p * 0.42) * 13.0 + ns.get_noise_3dv(p * 1.5) * 4.0)
func build():
	name_ = "mine_out"; rng.seed = 7
	air(Color(0.42, 0.34, 0.62), 0.10, 0.004, Color(0.72, 0.66, 0.9), Color(0.3, 0.2, 0.5), 0.02, Vector3(0.018, 0.01, 0.032))
	far_fog(Color(0.085, 0.042, 0.15), 0.0095); env.background_color = Color(0.085, 0.03, 0.12)
	stone("rock", "ruin/rock_Rock030", Color(1.0, 0.86, 1.12) * 1.15, {"sat": 0.35, "crust": 0.0})
	stone("far", "ruin/rock_Rock030", Color(1.0, 0.86, 1.15) * 2.0, {"sat": 0.25, "rep": 14.0, "crust": 0.0})
	stone("wood", "props/wood", Color(0.62, 0.5, 0.42), {"rep": 1.0, "sat": 0.7})
	stone("iron", "ruin/wall_Slab", Color(0.16, 0.14, 0.17), {"rough": 0.5, "sat": 0.2})
	stone("cut", "ruin/wall_Ashlar", Color(0.75, 0.66, 0.85), {"sat": 0.3})
	shade("crystal", "crystal"); shade("deepcrystal", "crystal", {"glow": 1.7})
	glow_mat("lamp", Color(1.0, 0.55, 0.2), 6.0); glow_mat("dot", Color(1.0, 0.5, 0.18), 5.0)
	# the great shaft
	sheet("far", 150, 120, shaft, func(u, v, p): return p.z < -28.0, null, C)
	# the way down, cut round it: a ledge with lamps, props under it
	for t in 330:
		var a := t * 0.071; var y := 38.0 - t * 0.36
		var r := R2 - 2.4 + ns.get_noise_2d(a * 9.0, 0.0) * 2.0; var at := C + Vector3(sin(a) * r, y, cos(a) * r)
		if at.z > -34.0: continue
		if ns.get_noise_2d(t * 3.0, 90.0) > 0.24: continue                       # (fallen away)
		var b := Basis(Vector3.UP, a)
		box("far", at + Vector3.DOWN * 0.7, Vector3(4.6, 1.3, 7.5), b, Color.WHITE * 1.2, 0.4)
		if t % 2 == 0:
			var inn := C + Vector3(sin(a) * (r - 3.4), y, cos(a) * (r - 3.4))
			beam("wood", inn, inn + Vector3.DOWN * 5.0 + b.z * 4.0, 0.5); beam("wood", inn + Vector3.DOWN * 0.3 - b.x * 2.2, inn + Vector3.DOWN * 0.3 + b.x * 2.2, 0.45)
			if t % 4 == 0 : beam("wood", inn, inn + Vector3.UP * 1.6, 0.25)
		if t % 4 == 0: box("dot", at + Vector3.UP * 1.9 - b.z * 2.0, Vector3(0.6, 0.85, 0.6))
		if t % 12 == 0: omni(at + Vector3.UP * 2.6 - b.z * 3.0, Color(1.0, 0.55, 0.25), 9.0, 17.0, false, 0.3)
	# workings: black mouths with timber frames, some lit
	for i in 40:
		var a := rng.randf_range(1.75, 4.55); var y := rng.randf_range(-40, 34); var at := C + Vector3(sin(a) * (R2 - 3.0), y, cos(a) * (R2 - 3.0)); var b := Basis(Vector3.UP, a)
		box("iron", at + b.z * 1.5, Vector3(4.0, 5.0, 3.4), b, Color(0.05, 0.05, 0.05))
		for s in [-1, 1]: box("wood", at + b.x * 2.2 * s, Vector3(0.6, 5.4, 0.6), b, Color.WHITE * 1.3)
		box("wood", at + Vector3.UP * 2.7, Vector3(5.6, 0.7, 0.7), b, Color.WHITE * 1.3)
		if i % 2 == 0: box("dot", at + Vector3.UP * 1.0 - b.z * 0.4, Vector3(0.8, 1.1, 0.8))
	# scaffold towers up the far wall
	for q in [[2.62, -26.0, 60.0], [3.55, -44.0, 58.0], [2.1, -10.0, 34.0]]:
		var a: float = q[0]; var b := Basis(Vector3.UP, a); var o := C + b.z * (R2 - 9.0) + Vector3.UP * float(q[1])
		var n := int(float(q[2]) / 5.0)
		for i in n:
			for s in [[-3, -2.5], [3, -2.5], [-3, 2.5], [3, 2.5]]: beam("wood", o + b * Vector3(s[0], i * 5.0, s[1]), o + b * Vector3(s[0], i * 5.0 + 5.0, s[1]), 0.42)
			box("wood", o + b * Vector3(0, i * 5.0, 0), Vector3(7.4, 0.3, 6.0), b)
			beam("wood", o + b * Vector3(-3, i * 5.0, -2.5), o + b * Vector3(3, i * 5.0 + 5.0, -2.5), 0.3)
			if i % 3 == 1: box("dot", o + b * Vector3(2.0, i * 5.0 + 2.2, -2.7), Vector3(0.45, 0.7, 0.45))
	# the hoist: a wheel on a gantry over the shaft, its cages hanging
	var h := Vector3(9.0, 19.0, -58.0)
	for s in [-1.4, 1.4]:
		tube("wood", ring(h + Vector3(s, 0, 0), 7.0, 28), range(29).map(func(_i): return 0.34), 5, Color.WHITE, false)
		for i in 8: beam("wood", h + Vector3(s, 0, 0), h + Vector3(s, sin(i * PI / 4) * 7.0, cos(i * PI / 4) * 7.0), 0.32)
	beam("wood", h - Vector3(4, 0, 0), h + Vector3(4, 0, 0), 0.8)
	for s in [-3.4, 3.4]:
		beam("wood", h + Vector3(s, 0, 0), h + Vector3(s * 1.5, -34, 11), 0.9); beam("wood", h + Vector3(s, 0, 0), h + Vector3(s * 1.5, -34, -11), 0.9); beam("wood", h + Vector3(s * 1.2, -13, 4.4), h + Vector3(s * 1.2, -13, -4.4), 0.6)
	for q in [[-7.0, 30.0], [7.0, 14.0]]:
		var a := h + Vector3(0, 0, q[0]); chain(a, a + Vector3.DOWN * float(q[1]), 1.1, 0.16)
		var o: Vector3 = a + Vector3.DOWN * (float(q[1]) + 1.8)
		for s in [[-1, -1], [1, -1], [1, 1], [-1, 1]]: box("iron", o + Vector3(s[0] * 1.2, 0, s[1] * 1.2), Vector3(0.2, 3.6, 0.2))
		for y in [-1.8, 1.8]: box("wood", o + Vector3.UP * y, Vector3(2.7, 0.3, 2.7))
		box("dot", o, Vector3(0.5, 0.8, 0.5)); omni(o, Color(1.0, 0.55, 0.25), 7.0, 18.0, false, 0.5)
	# crystal: what they were after. Blades out of the deep and out of the walls
	for q in [[Vector3(-31, -120, -104), Vector3(0.22, 1, 0.1), 141.0, 6.6], [Vector3(-39, -118, -101), Vector3(0.1, 1, 0.2), 116.0, 4.9], [Vector3(22, -122, -120), Vector3(-0.2, 1, 0.05), 148.0, 7.4], [Vector3(46, -114, -112), Vector3(-0.36, 1, 0.1), 118.0, 5.4],
			[Vector3(-20, -118, -78), Vector3(0.35, 1, 0.1), 99.0, 4.2], [Vector3(-52, 6, -112), Vector3(1, 0.3, 0.35), 46.0, 3.8], [Vector3(-48, -6, -118), Vector3(1, 0.7, 0.3), 34.0, 3.0], [Vector3(52, 30, -108), Vector3(-1, -0.35, 0.3), 44.0, 3.6], [Vector3(50, 22, -116), Vector3(-1, 0.2, 0.3), 30.0, 2.4]]:
		crystal("deepcrystal", q[0], q[1], q[2], q[3], 1.0)
	for i in 46:
		var a := rng.randf_range(1.7, 4.6); var y := rng.randf_range(-60, 44); var b := Basis(Vector3.UP, a)
		cluster("deepcrystal", C + b.z * (R2 - 1.0) + Vector3.UP * y, -b.z + Vector3.UP * rng.randf_range(-0.2, 0.9), rng.randf_range(6, 15), 6, 0.8, 0.7)
	# light: it comes up out of the deep
	halo(Vector3(-4, -30, -100), 70.0, Color(0.42, 0.13, 0.52)); halo(Vector3(4, 10, -128), 70.0, Color(0.05, 0.035, 0.11))
	spot(Vector3(0, 60, -70), Vector3(-6, -20, -110), Color(0.66, 0.6, 1.0), 26.0, 190.0, 44.0, 0.0, true, 0.4)
	for q in [[Vector3(-10, -52, -88), Color(0.95, 0.3, 0.75), 60.0, 80.0], [Vector3(16, -34, -100), Color(0.6, 0.32, 1.0), 44.0, 80.0], [Vector3(-26, 4, -100), Color(0.5, 0.32, 0.95), 22.0, 60.0], [Vector3(26, 24, -96), Color(0.5, 0.36, 0.95), 18.0, 56.0]]: omni(q[0], q[1], q[2], q[3], false, 0.4, 1.0)
	omni(Vector3(0, 34, -92), Color(0.46, 0.36, 0.9), 40.0, 90.0, false, 0.4, 0.9)
	views = [[Vector3(0, 3.0, -29), Vector3(0, 3.0, -60), 100.0]]
func ring(o: Vector3, r: float, n: int) -> Array:
	return range(n + 1).map(func(i): return o + Vector3(0, sin(i * TAU / n) * r, cos(i * TAU / n) * r))

func mix_(a: float, b: float, t: float) -> float: return lerpf(a, b, t)
