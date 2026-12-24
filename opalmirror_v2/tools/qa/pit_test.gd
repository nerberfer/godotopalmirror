extends SceneTree
## Fighting pit grey-box (2026-12-15, Noah's layout). A hallway ends at a wide doorway whose
## portcullis is stuck PORT_GAP up: slide under it (a slide shrinks you to 1.3 m) and you drop
## PIT (8 m) into a round pit R across. Broken columns of different heights dot the floor;
## a chain of them climbs to the first of a few wooden platforms jutting from the wall, which
## lead round the wall to a single doorway on the far side, back up at the hallway's level.
##   floor -> column A (1.8 m up) -> column B (1.6 up) -> platform 1 (1.6 up): jump and mantle
##   platform 1 -> platform 2: 7.0 m round the wall and 2 m up: jump, kick off the wall, air dash
##   platform 2 -> the exit landing: 6.8 m and 0.6 m up: a dash jump
## (gaps are kept out of 5.5-6.5 m, which looks like a running jump but falls just short)
## The bot runs each leg and reports.
##   godot --headless --path . -s tools/qa/pit_test.gd
##   PIT_SHOT=1 xvfb-run -a godot --path . --resolution 1600x900 -s tools/qa/pit_test.gd
##     (pictures instead: /tmp/pit_<view>.png)
const O := Vector3(3800, 0, 3800)
const PIT := -8.0
const R := 16.0              # the pit wall's inner radius
const TOP := 8.0             # the wall's top
const SEGS := 40
const PORT_GAP := 1.5        # under the portcullis: a slide fits (1.3 m), standing doesn't (2.3)
const ENTRY := 0.0           # doorway angles (degrees round the pit)
const EXIT := 189.0
const DOOR_H := 4.0
const EXIT_Y := -0.4         # the exit doorway's floor: a little under the hallway's (a dash jump from
                             # platform 2 tops out about 1 m up; aim under that, not at it)
# [angle, radius from the centre, size, top]
const COLUMNS := [
	[80.0, 9.0, 2.0, PIT + 1.8],          # A: the climb
	[95.0, 12.0, 2.0, PIT + 3.4],         # B
	[200.0, 6.0, 2.4, PIT + 1.2],         # the rest: cover, some climbable
	[300.0, 8.0, 2.0, PIT + 3.0],
	[30.0, 6.0, 2.2, PIT + 0.9],
	[250.0, 10.0, 2.0, PIT + 2.2],
	[150.0, 7.0, 2.4, PIT + 1.6],
	[340.0, 11.0, 2.0, PIT + 4.2],
]
# wooden platforms on the wall: [angle, width along the wall, depth out from it, top]
const PLATFORMS := [
	[100.0, 3.5, 2.5, PIT + 5.0],         # platform 1
	[144.0, 4.5, 2.5, PIT + 7.0],         # platform 2: wide, it's what the kick and dash aim at; 2 m up,
	                                      # under the kick and dash's 2.2 m (an air dash just under an
	                                      # edge snags on it: too low to mantle, too high to clear)
	[EXIT, 4.5, 2.5, EXIT_Y],             # the exit landing
]
var _f := 0
var _p: Node = null
var _phase := "boot"
var _leg := 0
var _t := 0.0
var _act := {}
var _air := 0.0
var _feet0 := 0.0
var _hold := {}
var _hp0 := 0.0
var LEGS: Array = []


static func at(angle: float, r: float) -> Vector3:
	var a := deg_to_rad(angle)
	return Vector3(cos(a) * r, 0, sin(a) * r)


func _legs() -> Array:
	var L := []
	var col := func(i: int) -> Vector3: return at(COLUMNS[i][0], COLUMNS[i][1])
	var plat := func(i: int) -> Vector3: return at(PLATFORMS[i][0], R - PLATFORMS[i][2] * 0.5)
	# [name, start feet (rel O), face toward (rel O), kind, trigger, done, arg]
	L.append(["hallway -> slide under the portcullis -> drop in", Vector3(R + 10.0, 0, 0), Vector3(0, 0, 0), "slide",
		func(p: Vector3) -> bool: return p.x < R + 4.0,
		func(p: Vector3, h: float, on: bool) -> bool: return on and absf(h - PIT) < 0.2])
	var a: Vector3 = col.call(0)
	L.append(["floor -> column A (1.8 m)", a * 0.55 + Vector3(0, PIT, 0), a, "mantle",
		func(p: Vector3) -> bool: return Vector2(p.x - a.x, p.z - a.z).length() < 2.2,
		func(p: Vector3, h: float, on: bool) -> bool: return on and absf(h - float(COLUMNS[0][3])) < 0.2])
	var b: Vector3 = col.call(1)
	L.append(["column A -> column B (1.6 m)", a + (a - b).normalized() * 0.6 + Vector3(0, COLUMNS[0][3], 0), b, "mantle",
		func(p: Vector3) -> bool: return Vector2(p.x - b.x, p.z - b.z).length() < 2.6,
		func(p: Vector3, h: float, on: bool) -> bool: return on and absf(h - float(COLUMNS[1][3])) < 0.2])
	var p1: Vector3 = plat.call(0)
	L.append(["column B -> platform 1 (1.6 m)", b + (b - p1).normalized() * 0.6 + Vector3(0, COLUMNS[1][3], 0), p1, "mantle",
		func(p: Vector3) -> bool: return Vector2(p.x - p1.x, p.z - p1.z).length() < 2.8,
		func(p: Vector3, h: float, on: bool) -> bool: return on and absf(h - float(PLATFORMS[0][3])) < 0.2])
	var p2: Vector3 = plat.call(1)
	var t12: Vector3 = (p2 - p1).normalized()
	# (the wall curves away from a straight line between them: run and jump at the wall partway
	# round, kick off it, then turn to platform 2 and air dash)
	L.append(["platform 1 -> platform 2 (7.0 m, 2.0 up: kick, air dash)", p1 - t12 * 1.2 + Vector3(0, PLATFORMS[0][3], 0), at(120.0, R + 0.5), "kickdash",
		func(p: Vector3) -> bool: return (p - p1).dot(t12) > 1.1,
		func(p: Vector3, h: float, on: bool) -> bool: return on and absf(h - float(PLATFORMS[1][3])) < 0.2,
		p2])
	var ex: Vector3 = plat.call(2)
	var t2e: Vector3 = (ex - p2).normalized()
	L.append(["platform 2 -> exit landing (6.8 m, 0.6 up: dash jump)", p2 - t2e * 1.2 + Vector3(0, PLATFORMS[1][3], 0), ex, "dashjump",
		func(p: Vector3) -> bool: return (p - p2).dot(t2e) > -0.3,
		func(p: Vector3, h: float, on: bool) -> bool: return on and absf(h - EXIT_Y) < 0.2 and Vector2(p.x - ex.x, p.z - ex.z).length() < 2.6,
		ex])
	L.append(["exit landing -> through the exit doorway", ex + Vector3(0, EXIT_Y, 0), at(EXIT, R + 4.0), "walk",
		func(p: Vector3) -> bool: return false,
		func(p: Vector3, h: float, on: bool) -> bool: return on and Vector2(p.x, p.z).length() > R + 2.0])
	return L


func _geometry(st: SurfaceTool, wood: SurfaceTool, iron: SurfaceTool, bodies: Array) -> void:
	var add := func(r: Array) -> void:
		bodies.append(r)
	# the pit floor
	add.call(RuinBlocks.slab(st, O, Vector3(2 * R + 2, 1.0, 2 * R + 2), PIT))
	# the round wall, PIT to TOP, with the two doorways cut through it at the hallway's level
	var seg_len := TAU * (R + 0.5) / SEGS + 0.12
	for k in SEGS:
		var ang := 360.0 * k / SEGS
		var c := at(ang, R + 0.5)
		var yaw := -(deg_to_rad(ang) + PI * 0.5)
		var d_entry := absf(wrapf(ang - ENTRY, -180.0, 180.0))
		var d_exit := absf(wrapf(ang - EXIT, -180.0, 180.0))
		if d_entry < 10.0 or d_exit < 5.0:
			var sill := 0.0 if d_entry < 10.0 else EXIT_Y
			add.call(RuinBlocks.slab(st, O + c, Vector3(seg_len, sill - PIT + 0.5, 1.0), sill, yaw))             # below the sill
			add.call(RuinBlocks.slab(st, O + c, Vector3(seg_len, TOP - DOOR_H - sill, 1.0), TOP, yaw))          # over the lintel
		else:
			add.call(RuinBlocks.slab(st, O + c, Vector3(seg_len, TOP - PIT + 0.5, 1.0), TOP, yaw))
	# the hallway up to the entry, and a stub beyond the exit
	for spec in [[ENTRY, 12.0, 7.4, 0.0], [EXIT, 6.0, 3.6, EXIT_Y]]:
		var ang: float = spec[0]
		var L: float = spec[1]
		var w: float = spec[2]
		var y0: float = spec[3]
		var dir := at(ang, 1.0)
		var mid := dir * (R + 0.5 + L * 0.5)
		var yaw := -deg_to_rad(ang)                       # (local x along the hallway)
		add.call(RuinBlocks.slab(st, O + mid, Vector3(L + 1.0, 1.0, w), y0, yaw))                           # floor
		add.call(RuinBlocks.slab(st, O + mid, Vector3(L + 1.0, 0.6, w + 1.2), y0 + DOOR_H + 0.6, yaw))       # ceiling
		for s in [-1.0, 1.0]:
			var side: Vector3 = Vector3(-dir.z, 0, dir.x) * float(s) * (w * 0.5 + 0.3)
			add.call(RuinBlocks.slab(st, O + mid + side, Vector3(L + 1.0, DOOR_H, 0.6), y0 + DOOR_H, yaw))    # walls
		add.call(RuinBlocks.slab(st, O + dir * (R + 1.2 + L), Vector3(0.6, DOOR_H, w), y0 + DOOR_H, yaw))     # (the far end: closed, for now)
	# the portcullis, stuck PORT_GAP up, in the entry doorway
	var pc := at(ENTRY, R + 0.5)
	add.call(RuinBlocks.slab(iron, O + pc, Vector3(0.2, DOOR_H - PORT_GAP, 7.4), DOOR_H, -deg_to_rad(ENTRY)))
	# the columns
	for c: Array in COLUMNS:
		add.call(RuinBlocks.slab(st, O + at(c[0], c[1]), Vector3(c[2], float(c[3]) - PIT + 0.5, c[2]), c[3], deg_to_rad(c[0])))
	# the wooden platforms: deck on beams into the wall
	for p: Array in PLATFORMS:
		var ang: float = p[0]
		var c := at(ang, R - float(p[2]) * 0.5)
		var yaw := -(deg_to_rad(ang) + PI * 0.5)
		add.call(RuinBlocks.slab(wood, O + c, Vector3(p[1], 0.3, float(p[2]) + 0.6), p[3], yaw))
		for s in [-1.0, 1.0]:
			var off: Vector3 = at(ang + 90.0, 1.0) * float(s) * (float(p[1]) * 0.5 - 0.3)
			add.call(RuinBlocks.slab(wood, O + c + off, Vector3(0.3, 0.3, float(p[2]) + 0.6), float(p[3]) - 0.3, yaw))


func _build() -> void:
	var st := SurfaceTool.new()
	var wood := SurfaceTool.new()
	var iron := SurfaceTool.new()
	for s in [st, wood, iron]:
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bodies := []
	_geometry(st, wood, iron, bodies)
	var node := Node3D.new()
	for pair in [[st, "res://assets/textures/ruin/wall_Bricks076A.png", Color(1, 1, 1), 4.0], [wood, "res://assets/textures/props/wood.png", Color(0.95, 0.85, 0.7), 1.0],
			[iron, "", Color(0.2, 0.2, 0.22), 1.0]]:
		var mi := MeshInstance3D.new()
		mi.mesh = (pair[0] as SurfaceTool).commit()
		var m := StandardMaterial3D.new()
		if pair[1] != "":
			m.albedo_texture = load(pair[1])
		m.albedo_color = pair[2]
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / float(pair[3])
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.95
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		node.add_child(mi)
	var sb := StaticBody3D.new()
	for b: Array in bodies:
		var cs := CollisionShape3D.new()
		cs.shape = b[0]
		cs.transform = b[1]
		sb.add_child(cs)
	node.add_child(sb)
	root.add_child(node)


func _yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


func _physics_process(delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	match _phase:
		"boot":
			if _f == 3 and OS.get_environment("PIT_SHOT") != "":
				_build()
				_phase = "shots"
				_shots()
				return false
			if _f == 3:
				game.start_sandbox()
			if _f == 40:
				_p = get_first_node_in_group("Player")
				_build()
				LEGS = _legs()
				_p.global_position = O + Vector3(R + 10.0, 1.4, 0)
				_p.velocity = Vector3.ZERO
				_phase = "settle"
		"settle":
			_t += delta
			if _t > 0.5:
				_feet0 = _p.global_position.y - O.y
				_start_leg()
		"wait":
			_t += delta
			if _t > 0.25:
				_t = 0.0
				Input.action_press("forward")
				_phase = "leg"
		"report":
			_t += delta
			if _t > 0.3:
				var L: Array = LEGS[_leg]
				var lost: float = (_hp0 - float(_p.health_component.health)) / float(_p.health_component.MaxHealth) * 100.0
				print("PIT %-58s %s (%.1f s, lost %.0f%% health, stamina %.1f%s)" % [L[0], _act.result, float(_act.time), lost, float(_p.stamina), _act.get("why", "")])
				_next()
		"leg":
			_t += delta
			_ticks()
			var p: Vector3 = _p.global_position - O
			var h: float = p.y - _feet0
			var L: Array = LEGS[_leg]
			var on: bool = _p.is_on_floor()
			if not on:
				_air += delta
			var trig: bool = (L[4] as Callable).call(p)
			match String(L[3]):
				"slide":
					if trig and h > -0.5:
						Input.action_press("slide")
				"mantle":
					var stalled: bool = _t > 0.35 and Vector2(_p.velocity.x, _p.velocity.z).length() < 0.5
					if not _act.has("jump") and on and (trig or stalled):
						_tap("jump")
						_act.jump = true
					elif _act.has("jump") and not on and not _hold.has("jump") and not _p._ledge(_ahead()).is_empty():
						_tap("jump")                                # (again at the ledge: a mantle takes a press)
				"kickdash":
					if _air > 0.0 and not _act.has("kick"):
						Input.action_press("left")                   # (the wall is on your left, going round)
					else:
						Input.action_release("left")
					if not _act.has("jump") and on and trig:
						_tap("jump")
						_act.jump = true
					elif _act.has("jump") and not _act.has("kick") and not on and not _hold.has("jump") and _p.velocity.y < 1.5 and _p._wall_normal() != Vector3.ZERO:
						_tap("jump")
						_act.kick = true
						(_p.get_node("Head") as Node3D).rotation.y = _yaw_to(p, L[6])      # turn to platform 2
					elif _act.has("kick") and not _act.has("dash") and _p.velocity.y < 1.0 and not _hold.has("jump"):
						_tap("sprint")
						_act.dash = true
					var p2: Vector3 = L[6]
					if _act.has("dash") and not _hold.has("sprint") and Vector2(p.x - p2.x, p.z - p2.z).length() < 2.0 and h > float(PLATFORMS[1][3]) + 0.1:
						Input.action_release("forward")             # over the platform (not below its edge, where you mantle): brake
						Input.action_press("back")
				"dashjump":
					var ex: Vector3 = L[6]
					if not _act.has("dash") and trig:
						_tap("sprint")
						_act.dash = _t
					elif _act.has("dash") and not _act.has("jump") and _t > float(_act.dash) + 0.06:
						_tap("jump")
						_act.jump = true
					elif _act.has("jump") and not on and Vector2(p.x - ex.x, p.z - ex.z).length() < 4.5:
						Input.action_release("forward")             # over the landing: brake
						Input.action_press("back")
			if OS.get_environment("PIT_DEBUG") != "" and _leg == int(OS.get_environment("PIT_DEBUG")) and _f % 3 == 0:
				var ang := rad_to_deg(atan2(p.z, p.x))
				print("  t %.2f ang %.0f r %.2f h %.2f on %s v %.1f vy %.1f %s" % [_t, ang, Vector2(p.x, p.z).length(), h, str(on), Vector2(_p.velocity.x, _p.velocity.z).length(), _p.velocity.y, str(_act.keys())])
			if (L[5] as Callable).call(p, h, on) and (_air > 0.15 or String(L[3]) == "walk"):
				_act.result = "OK  "
				_act.time = _t
				_t = 0.0
				_phase = "report"
			elif _t > 8.0 or h < PIT - 2.0 or (String(L[3]) in ["kickdash", "dashjump"] and on and _air > 0.15):
				_act.result = "FAIL"
				_act.time = _t
				_act.why = ", ended at %s feet %.2f, did %s" % [str(Vector3(snappedf(p.x, 0.1), 0, snappedf(p.z, 0.1))), h, str(_act.keys())]
				_t = 0.0
				_phase = "report"
	return false


func _next() -> void:
	_leg += 1
	if _leg >= LEGS.size():
		quit(0)
		return
	_start_leg()


func _start_leg() -> void:
	for a in ["forward", "back", "left", "right", "jump", "sprint", "slide"]:
		Input.action_release(a)
	_hold.clear()
	_act = {}
	_air = 0.0
	_t = 0.0
	var L: Array = LEGS[_leg]
	var s: Vector3 = L[1]
	_p.global_position = O + Vector3(s.x, s.y + _feet0, s.z)
	_p.velocity = Vector3.ZERO
	(_p.get_node("Head") as Node3D).rotation.y = _yaw_to(s, L[2])
	_p.stamina = _p._stamina_max()
	_p.health_component.health = _p.health_component.MaxHealth
	_hp0 = float(_p.health_component.health)
	_phase = "wait"


## Which way the player is looking, flat (Player._ledge takes it).
func _ahead() -> Vector2:
	var f: Vector3 = -(_p.get_node("Head") as Node3D).global_transform.basis.z
	return Vector2(f.x, f.z).normalized()


func _tap(a: String) -> void:
	Input.action_press(a)
	_hold[a] = 16 if a == "jump" else 2          # (letting go of jump early cuts the jump short; a kick is a fresh press)


func _ticks() -> void:
	for a in _hold.keys():
		_hold[a] -= 1
		if _hold[a] <= 0:
			Input.action_release(a)
			_hold.erase(a)


func _shots() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.03, 0.03, 0.035)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.3, 0.28, 0.28)
	root.add_child(env)
	var lights := [at(ENTRY + 14.0, R - 0.6) + Vector3(0, 2.5, 0), at(ENTRY - 14.0, R - 0.6) + Vector3(0, 2.5, 0), at(EXIT + 10.0, R - 0.6) + Vector3(0, 2.5, 0),
		at(EXIT - 10.0, R - 0.6) + Vector3(0, 2.5, 0), Vector3(0, PIT + 4.0, 0), at(100.0, R - 1.0) + Vector3(0, PIT + 7.5, 0), at(144.0, R - 1.0) + Vector3(0, PIT + 9.5, 0),
		at(ENTRY, R + 8.0) + Vector3(0, 3.0, 0)]
	for q: Vector3 in lights:
		var o := OmniLight3D.new()
		o.position = O + q
		o.light_color = Color(1.0, 0.66, 0.38)
		o.omni_range = 14.0
		o.light_energy = 1.6
		o.shadow_enabled = true
		root.add_child(o)
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 300
	root.add_child(cam)
	cam.make_current()
	var views := {"over": [Vector3(0, 30, 0.01), Vector3(0, PIT, 0)], "door": [Vector3(R + 9.0, 1.7, 0.4), Vector3(0, -2.0, 0)],
		"drop": [at(ENTRY, R - 0.3) + Vector3(0, 1.0, 0), Vector3(-6, PIT + 1.0, 6)], "floor": [at(20.0, 4.0) + Vector3(0, PIT + 1.7, 0), at(110.0, R) + Vector3(0, PIT + 3.5, 0)],
		"climb": [at(100.0, R - 1.2) + Vector3(0, PIT + 6.7, 0), at(175.0, R) + Vector3(0, 0, 0)]}
	for v in views:
		cam.look_at_from_position(O + views[v][0], O + views[v][1], Vector3.FORWARD if v == "over" else Vector3.UP)
		for i in 6:
			await process_frame
		get_root().get_texture().get_image().save_png("/tmp/pit_%s.png" % v)
	quit()
