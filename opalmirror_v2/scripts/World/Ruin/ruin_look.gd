class_name RuinLook
extends RefCounted
## The new look of the Sandstone and Grotto floors (Noah's pictures, Drayton Dec 24 2026): everything but the stone overhead, which
## is RuinHeights. Pale light falling through the holes in the vaults, haze, golden sand or cobbles and grass, a dithered finish.
## On when Game.settings.new_look is (F1: Look); the old look builds as it always did.

const BIOMES := ["sandstone", "grotto", "amethyst"]

const AIR := {
	"sandstone": {
		"ambient": Color(0.55, 0.5, 0.45), "ambient_energy": 0.022,
		"haze": 0.013, "haze_colour": Color(0.78, 0.78, 0.74), "glow": Color(0.68, 0.68, 0.6), "glow_energy": 0.006,
		"day": Color(0.8, 0.82, 0.78), "day_energy": 7.0, "shaft": 2.0, "thin": 1.0,
		"bounce": Color(1.0, 0.72, 0.44), "shadow": Vector3(0.035, 0.022, 0.014),
	},
	"grotto": {
		"ambient": Color(0.34, 0.46, 0.42), "ambient_energy": 0.65,
		"haze": 0.0115, "haze_colour": Color(0.74, 0.9, 0.82), "glow": Color(0.16, 0.28, 0.24), "glow_energy": 0.02,
		"day": Color(0.7, 0.95, 0.84), "day_energy": 14.0, "shaft": 1.6, "thin": 1.4,
		"bounce": Color(0.45, 0.85, 0.62), "shadow": Vector3(0.008, 0.021, 0.018),
	},
	"amethyst": {                # (the mine: pale violet falling in from the workings above, the crystal's own glow, small warm lanterns)
		"ambient": Color(0.44, 0.38, 0.6), "ambient_energy": 0.12,
		"haze": 0.012, "haze_colour": Color(0.72, 0.66, 0.9), "glow": Color(0.3, 0.2, 0.5), "glow_energy": 0.02,
		"day": Color(0.84, 0.78, 1.0), "day_energy": 14.0, "shaft": 2.0, "thin": 1.0,
		"bounce": Color(0.74, 0.42, 1.0), "shadow": Vector3(0.018, 0.01, 0.032),
	},
}
# down through a buried city (Drayton, Dec 24 2026): floor -> [how much daylight still gets down, the share of rooms with whole roofs]
const DEPTH := {1: Vector2(0.75, 0.15), 2: Vector2(0.6, 0.3), 3: Vector2(0.5, 0.35), 4: Vector2(0.4, 0.5), 5: Vector2(0.75, 0.3), 6: Vector2(0.65, 0.4)}
const FIRST := {"sandstone": 1, "grotto": 3, "amethyst": 5}          # each biome's first floor
const FLAME := Color(1.0, 0.6, 0.29)
# the light in the great halls beyond the windows
const FAR := {"sandstone": Vector3(0.6, 0.64, 0.56), "grotto": Vector3(0.26, 0.6, 0.45), "amethyst": Vector3(0.62, 0.36, 1.0), "fire": Vector3(0.92, 0.27, 0.07)}

# sand against the walls. Where DUNES says how high (m), it is real ground you walk over; elsewhere it only looks and stays low
# (a cave's rock leans, and you could walk up a dune in behind it and out)
const DUNES := {"nave": 0.95, "great": 1.35, "chasm": 1.1, "rotunda": 0.85, "chamber": 0.6}
const DUNE_REACH := 4.6
const DRIFT_CELL := 0.3
const DRIFT_REACH := 2.8         # metres from a wall it can run out to
const DRIFT_MAX := 0.75          # its height at the wall, at most

const GRASS_PER_M2 := 5.0

static var _stream: ShaderMaterial = null


## A floor's DEPTH (a sandbox floor counts as its biome's first).
static func depth(biome: String, floor_num: int) -> Vector2:
	var first: int = FIRST[biome]
	return DEPTH[clampi(floor_num, first, first + 1)]


## The floor's material: "paving" (small worn stones), "slabs" (big cracked flags), "dust" (the same under the mine's crushed crystal) or "cobble" (the Grotto's river stones).
static func ground(what: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/world/ruin_ground.gdshader")
	m.set_shader_parameter("paving", load("res://assets/textures/ruin/ground_%s.png" % ("Slabs" if what == "dust" else what.capitalize())))
	m.set_shader_parameter("sand", load("res://assets/textures/ruin/floor_Ground103.png"))
	m.set_shader_parameter("noise", load("res://assets/textures/geode/split.png"))
	if what == "dust":
		m.set_shader_parameter("deep", 0.09)
		m.set_shader_parameter("buried", 0.42)
		m.set_shader_parameter("sand_dark", Vector3(0.13, 0.095, 0.17))
		m.set_shader_parameter("sand_pale", Vector3(0.27, 0.2, 0.36))
		m.set_shader_parameter("stone_dark", Vector3(0.075, 0.062, 0.095))
		m.set_shader_parameter("stone_pale", Vector3(0.22, 0.19, 0.27))
	elif what == "slabs":
		m.set_shader_parameter("deep", 0.09)
	elif what == "cobble":
		m.set_shader_parameter("green", true)
		m.set_shader_parameter("moss", load("res://assets/textures/growth/moss.png"))
		m.set_shader_parameter("buried", 0.42)
		m.set_shader_parameter("deep", 0.075)
		m.set_shader_parameter("stone_dark", Vector3(0.05, 0.066, 0.058))
		m.set_shader_parameter("stone_pale", Vector3(0.17, 0.205, 0.175))
	return m


## Everything that waits for the finished floor: air, lights, what lies on the ground.
static func dress(d: Node3D, b: RuinBuilder, g: RuinGraph, we: WorldEnvironment, floor_num: int) -> void:
	var biome := b._biome()
	var air: Dictionary = AIR[biome].duplicate()
	air.day_energy *= b.daylight
	air.shaft *= sqrt(b.daylight)
	_air(we, air)
	for h in b.sky_holes:
		_daylight(d, b, h, air)
		if biome == "sandstone":
			_sand_stream(b, h, d.get_world_3d().direct_space_state)
	var thin: float = 0.013 / air.haze                       # (firelight in the Grotto's thicker haze is a ball of glare)
	var open := {}
	for h in b.sky_holes:
		var i := int(String(h.group).substr(1))
		open[h.group] = 0.1 if String(g.spaces[i].kind) in ["great", "nave"] else 0.26      # (a round room has few low fires: its middle would be black)
	for grp: String in b.details:
		for f in b.details[grp]:
			var l: OmniLight3D = f.get_node_or_null("OmniLight3D")
			if l == null:
				continue
			l.light_color = FLAME
			var bowl := l.omni_range > 16.0
			l.light_volumetric_fog_energy = (0.5 if bowl else 1.0) * thin
			f.base_energy *= float(open.get(grp, 0.26)) if bowl else 1.8
			if b.works:                                          # (small lights in a big wet dark: it is the water's green that lights it)
				l.light_color = Color(1.0, 0.7, 0.43)
				f.base_energy *= 0.8 if bowl else 0.55
				l.light_volumetric_fog_energy *= 0.6
	for q in b.hearths:
		_hearth(b, q[0], q[3], thin)
	for w in b.windows:
		_window_light(d, b, w, thin)
	_foe_light(d.get_node("Player") as Node3D, air)
	var view := d.get_viewport().get_parent() as SubViewportContainer
	if view:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/world/dither.gdshader")
		m.set_shader_parameter("shadow", air.shadow)
		view.material = m
	var space := d.get_world_3d().direct_space_state
	for i in g.spaces.size():
		if g.spaces[i].poly.size() < 3:
			continue
		if biome == "sandstone":
			_drifts(b, g.spaces[i], "s%d" % i, space)
		if not (b.mine or b.works):
			RuinIrons.grates(b, g.spaces[i], "s%d" % i, space, floor_num)
	if b.mine:
		RuinMine.shine(b)
		RuinMine.furnish(b, g, space)
	elif b.works:
		RuinWorks.furnish(b, g, space)
	else:
		RuinIrons.blood(b, floor_num)


static func _air(we: WorldEnvironment, air: Dictionary) -> void:
	if we == null:
		return
	var env := we.environment.duplicate() as Environment       # (the scene's own stays as it is for the next floor)
	env.ambient_light_color = air.ambient
	env.ambient_light_energy = air.ambient_energy
	env.fog_enabled = false
	env.glow_intensity = 0.8
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = air.haze
	env.volumetric_fog_albedo = air.haze_colour
	env.volumetric_fog_emission = air.glow
	env.volumetric_fog_emission_energy = air.glow_energy
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_ambient_inject = 0.5
	we.environment = env


## The glow at the head of a grand stair, round the chest: firelight hanging in the haze, seen from the far end of the hall.
static func _hearth(b: RuinBuilder, at: Vector3, grp: String, thin: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.47, 0.18)
	l.light_energy = 2.4
	l.light_specular = 0.1
	l.light_volumetric_fog_energy = (2.0 if b.mine or b.works else 7.0) * thin
	l.omni_range = 13.0
	l.omni_attenuation = 1.1
	l.distance_fade_enabled = true
	l.distance_fade_begin = 48.0
	l.distance_fade_length = 8.0
	l.shadow_enabled = true                                    # (or it glows through the wall into the room behind)
	l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	l.distance_fade_shadow = 40.0
	b.props.add_child(l)
	l.global_position = at + Vector3.UP * 2.8
	b.details.get_or_add(grp, []).append(l)


## The rooms are dark on purpose; what you fight in them mustn't be. A light over the player's shoulder that only enemies catch.
static func _foe_light(pl: Node3D, air: Dictionary) -> void:
	var l := OmniLight3D.new()
	l.light_cull_mask = EnemyModel.FOE_LAYER
	l.light_color = Color(1.0, 0.9, 0.76).lerp(air.day, 0.4)
	l.light_energy = 0.55
	l.light_specular = 0.2
	l.light_volumetric_fog_energy = 0.0
	l.omni_range = 26.0
	l.omni_attenuation = 0.7
	pl.add_child(l)
	l.position = Vector3(0.0, 2.6, 0.6)


## What comes in through a great window: its bars' shadows across the floor and light hanging in front of it.
static func _window_light(d: Node3D, b: RuinBuilder, w: Dictionary, thin: float) -> void:
	var l := SpotLight3D.new()
	var tone: Vector3 = FAR["fire" if w.fire else b._biome()]
	l.light_color = Color(tone.x, tone.y, tone.z) / maxf(tone.x, maxf(tone.y, tone.z))
	var grand := maxf(float(w.half) - 2.7, 0.0)              # (a round room has three small ones: together they lit it like a street)
	l.light_energy = 0.3 + grand * 0.32 * (2.2 if b.mine else (4.0 if b.works else 1.0))
	l.light_specular = 0.6
	l.light_volumetric_fog_energy = (0.9 if grand > 0.0 else 0.6) * thin * (0.4 if b.mine or b.works else 1.0)
	l.spot_angle = 58.0
	l.spot_range = (16.0 + float(w.tall) * 1.1) * (1.7 if b.works else 1.0)
	l.spot_attenuation = 0.8
	l.spot_angle_attenuation = 0.8
	l.shadow_enabled = grand > 0.0
	l.distance_fade_enabled = true
	l.distance_fade_begin = 48.0
	l.distance_fade_shadow = 34.0
	l.distance_fade_length = 10.0
	d.add_child(l)
	l.global_position = Vector3(w.at) - Vector3(w.out) * 0.8
	l.look_at(l.global_position - Vector3(w.out) * 10.0 + Vector3.DOWN * 7.0, Vector3.UP)
	b.details.get_or_add(String(w.group), []).append(l)


## Daylight through one hole: a shaft from outside with real shadows, and what the lit floor throws back up at the vault.
static func _daylight(d: Node3D, b: RuinBuilder, h: Dictionary, air: Dictionary) -> void:
	var day := SpotLight3D.new()
	day.light_color = air.day
	var big := clampf(float(h.size) / 14.0, 1.0, 1.7)          # (a great hall's hole is higher and has more to light)
	var high := maxf((float(h.at.y) - float(h.to.y)) / 13.0, 1.0)
	day.light_energy = air.day_energy * big * pow(high, 0.6)
	day.light_volumetric_fog_energy = air.shaft / pow(big, air.thin)      # (or the haze hides the far side of a big room)
	day.spot_angle = 22.0
	day.spot_range = 32.0 * big * high
	day.spot_attenuation = 0.6
	day.spot_angle_attenuation = 0.6
	day.shadow_enabled = true
	d.add_child(day)
	day.global_position = Vector3(h.at) + (Vector3(h.out) * 2.6 + Vector3.UP * 8.5) * high
	day.look_at(h.to, Vector3(h.out).cross(Vector3.UP))
	var up := SpotLight3D.new()
	up.light_color = air.bounce
	up.light_energy = 0.45 * big
	up.light_specular = 0.0
	up.light_volumetric_fog_energy = 0.0
	up.spot_angle = 80.0
	up.spot_range = 20.0 * big * high
	up.spot_attenuation = 1.1
	up.spot_angle_attenuation = 0.5
	d.add_child(up)
	up.global_position = Vector3(h.to) + Vector3(h.out) * 0.5 + Vector3.DOWN
	up.look_at(up.global_position + Vector3.UP, h.out)
	for l: SpotLight3D in [day, up]:
		l.distance_fade_enabled = true
		l.distance_fade_begin = 48.0
		l.distance_fade_shadow = 48.0
		l.distance_fade_length = 10.0
		b.details.get_or_add(String(h.group), []).append(l)


## Sand running down out of a hole from the floors above, in a thin thread, onto a pile of its own. (Above the hole ruin_sky draws it on up.)
static func _sand_stream(b: RuinBuilder, h: Dictionary, space: PhysicsDirectSpaceState3D) -> void:
	var from: Vector3 = Vector3(h.at) - Vector3(h.out) * 0.5 + Vector3(h.out).cross(Vector3.UP) * float(h.drip)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.DOWN * 0.8, from + Vector3.DOWN * 60.0, 1))
	var lands: bool = not hit.is_empty() and hit.normal.y > 0.7
	var ends: float = from.y - ((hit.position as Vector3).y if not hit.is_empty() else from.y - 60.0)
	if lands:
		ends -= _pile(b, hit.position, String(h.group), space) * 0.8
	_thread(b, from, -3.0, ends, 0.24, String(h.group))


## A thread of falling sand from `from`, drawn from `top` to `ends` m under it (the shader's metres), `half` m wide each side.
static func _thread(b: RuinBuilder, from: Vector3, top: float, ends: float, half: float, grp: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [[-1, top], [1, top], [1, ends], [-1, top], [1, ends], [-1, ends]]:
		st.set_uv(Vector2(v[0], v[1]))
		st.add_vertex(Vector3(v[0] * half, -v[1], 0.0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if _stream == null:
		_stream = ShaderMaterial.new()
		_stream.shader = preload("res://shaders/world/sand_stream.gdshader")
	mi.material_override = _stream
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 0.5
	b.solid.add_child(mi)
	mi.global_position = from
	b.details.get_or_add(grp, []).append(mi)


const PILE := Vector2(1.5, 0.62)       # a pile under falling sand: how far it spreads, how high

## The sand that has fallen: a small heap over whatever lies there. Returns its height.
static func _pile(b: RuinBuilder, at: Vector3, grp: String, space: PhysicsDirectSpaceState3D) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([b.g.rng.seed, grp, "pile"])
	var rays := []
	for k in 14:
		rays.append(rng.randf_range(0.72, 1.2))
	var edge := []                                   # how far out along each spoke the sand may go: no further than a drop's edge
	var spill := -1                                  # the spoke nearest an edge, where it runs on over it
	for k in 14:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 14)
		var far: float = PILE.x * float(rays[k])
		var e := 1.0
		var d := 0.15
		while d <= far:
			var p := at + dir * d
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.9, p + Vector3.DOWN * 1.2, 1))
			if hit.is_empty() or (hit.position as Vector3).y < at.y - 0.3:
				e = maxf(d - 0.15, 0.25) / far
				break
			d += 0.15
		edge.append(e)
		if e < 1.0 and (spill < 0 or e < float(edge[spill])):
			spill = k
	if spill >= 0:                                   # (it has a source above, so it keeps falling into the pit)
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * spill / 14)
		var from := at + dir * (PILE.x * float(rays[spill]) * float(edge[spill]) + 0.12) + Vector3.UP * 0.05
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.DOWN * 0.3, from + Vector3.DOWN * 40.0, 1))
		_thread(b, from, 0.0, from.y - (hit.position as Vector3).y if not hit.is_empty() else 40.0, 0.16, grp)
	var near := PILE.x
	for k in 14:
		near = minf(near, PILE.x * float(rays[k]) * float(edge[k]))
	var tall := PILE.y * clampf(near / 1.1, 0.4, 1.0)    # (lower near an edge: a full heap cut short stood up like a wall)
	var rows := [[at + Vector3.UP * tall]]
	for r: float in [0.12, 0.3, 0.5, 0.72, 0.9, 1.0]:
		var row := []
		for k in 14:
			var p := at + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 14) * PILE.x * r * float(rays[k]) * float(edge[k])
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.9, p + Vector3.DOWN * 1.2, 1))
			var y: float = (hit.position as Vector3).y if not hit.is_empty() else at.y - 0.6
			var lip := 0.04 if r == 1.0 and float(edge[k]) < 1.0 else -0.05     # (at an edge it rolls over, not stops)
			row.append(Vector3(p.x, maxf(lerpf(at.y, y, minf(r * 1.4, 1.0)) + tall * pow(1.0 - r, 1.5), minf(y, at.y + tall)) + (lip if r == 1.0 else 0.0), p.z))
		rows.append(row)
	var drape := []                                  # over an edge it hangs down the side a little; elsewhere it ends at the rim
	for k in 14:
		var rim: Vector3 = rows[6][k]
		if float(edge[k]) < 1.0:
			drape.append(rim + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 14) * 0.1 + Vector3.DOWN * 0.3)
		else:
			drape.append(rim + Vector3.DOWN * 0.03)
	rows.append(drape)
	var tris := PackedVector3Array()
	var deep := PackedFloat32Array()
	var add := func(i: int, k: int) -> void:
		tris.append(rows[i][k % rows[i].size()])
		deep.append(0.5 if i < 5 else (0.16 if i == 5 else 0.0))
	for k in 14:
		add.call(0, 0); add.call(1, k); add.call(1, k + 1)
		for i in range(1, rows.size() - 1):
			add.call(i, k); add.call(i + 1, k); add.call(i + 1, k + 1)
			add.call(i, k); add.call(i + 1, k + 1); add.call(i, k + 1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var s: Dictionary = b.g.spaces[int(grp.substr(1))]
	for i in tris.size():
		st.set_color(Color(deep[i], deep[i], deep[i]))
		st.set_uv(Vector2(tris[i].x - s.center.x, tris[i].z - s.center.z))
		st.add_vertex(tris[i])
	st.index()
	st.generate_normals()
	_heap(b, st.commit(), grp, tris, b._flow_mat(s.floor_tex) if String(s.kind) == "dune_bowl" else b._mat("floor", "", grp))      # (the bowl's own sliding sand)
	return tall


## Sand you can walk on: what shows, and `walk`, the triangles you stand on.
static func _heap(b: RuinBuilder, mesh: Mesh, grp: String, walk: PackedVector3Array, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.set_instance_shader_parameter("heap", 1.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.solid.add_child(mi)
	b.details.get_or_add(grp, []).append(mi)
	if walk.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(walk)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	var body := StaticBody3D.new()
	body.collision_mask = 0
	body.add_child(cs)
	b.solid.add_child(body)


## The nearest point of the room's walls to p.
static func _on_wall(poly: PackedVector2Array, p: Vector2) -> Vector2:
	var best := Vector2.INF
	var a := poly[poly.size() - 1]
	for e in poly:
		var q := Geometry2D.get_closest_point_to_segment(p, a, e)
		if p.distance_squared_to(q) < p.distance_squared_to(best):
			best = q
		a = e
	return best


## How far p is from them.
static func _from_wall(poly: PackedVector2Array, p: Vector2) -> float:
	return p.distance_to(_on_wall(poly, p))


## The room's own floor at p: NAN over a drop or water, INF where something stands on it (a stair, a block).
static func _ground(space: PhysicsDirectSpaceState3D, p: Vector2, y: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 1.6, p.y), Vector3(p.x, y - 0.4, p.y), 1)
	q.hit_from_inside = true
	var hit := space.intersect_ray(q)
	if hit.is_empty() or hit.position.y < y - 0.12:
		return NAN
	return hit.position.y if hit.normal.y > 0.9 and hit.position.y < y + 0.12 else INF


## Sand blown up against the walls, round the piers and the feet of the stairs.
static func _drifts(b: RuinBuilder, s: Dictionary, grp: String, space: PhysicsDirectSpaceState3D) -> void:
	var poly: PackedVector2Array = s.poly
	var y: float = s.center.y
	var tall: float = DUNES.get(String(s.kind), 0.0)
	var reach := DUNE_REACH if tall > 0.0 else DRIFT_REACH
	var most := tall if tall > 0.0 else DRIFT_MAX
	var ns := FastNoiseLite.new()
	ns.seed = b.g.rng.seed % 1000
	ns.frequency = 0.09
	var lo := poly[0]
	var hi := poly[0]
	for q in poly:
		lo = lo.min(q)
		hi = hi.max(q)
	var clear := []                                  # [where, the sand is gone within, back to its height by]
	for dr in s.doors:
		clear.append([Vector2(dr.pos.x, dr.pos.z), 1.9, 5.2 if tall > 0.0 else 3.6, 0.0])
	if b.chest_spots.has(grp):
		clear.append([Vector2(b.chest_spots[grp].x, b.chest_spots[grp].z), 1.4, 3.4, 0.0])
	var along := Vector2.RIGHT.rotated(float(s.get("angle", 0.0)))
	var gap: float = float(s.gap) * 0.5 + 0.4 if String(s.kind) == "chasm" else -1.0      # (none on its bridge, or in the air along its walls)
	var mid_c := Vector2(s.center.x, s.center.z)
	var posts := []                                  # [where, radius, how far out, how high]
	for fb in b.fog_blockers:
		if Rect2(lo, hi - lo).has_point(fb[0]) and absf((Vector2(fb[0]) - mid_c).dot(along)) > gap:
			posts.append([fb[0], float(fb[1]), 2.0 if tall > 0.0 else 1.2, most * 0.62])
	for k in range(0, b.post_fires.size() - 1, 2):   # (a stair's two end posts: heaps outside them, the way up left clear)
		if b.post_fires[k][1] == grp and tall > 0.0:
			var ends := [Vector2(b.post_fires[k][0].x, b.post_fires[k][0].z), Vector2(b.post_fires[k + 1][0].x, b.post_fires[k + 1][0].z)]
			var mid: Vector2 = (ends[0] + ends[1]) * 0.5
			clear.append([mid, 1.8, 3.4, 0.0])
			for e: Vector2 in ends:
				posts.append([e + (e - mid).normalized() * 1.5, 0.4, 3.0, most * 0.95])
	var fires := []                                  # (they stand in it, not under it)
	for f in b.floor_fires:
		if f[3] == grp:
			fires.append(Vector2(f[0].x, f[0].z))
	var nx := int((hi.x - lo.x) / DRIFT_CELL) + 2
	var nz := int((hi.y - lo.y) / DRIFT_CELL) + 2
	var hs := PackedFloat32Array()                   # each corner's height over the floor; -1 nothing here
	hs.resize(nx * nz)
	hs.fill(-1.0)
	var outer := {}                                  # corners behind the walls -> where the wall is
	for i in nx:
		for j in nz:
			var p := lo + Vector2(i, j) * DRIFT_CELL
			var e := _from_wall(poly, p)
			if e > reach and posts.is_empty() or absf((p - mid_c).dot(along)) < gap:
				continue
			var inside := Geometry2D.is_point_in_polygon(p, poly)
			if not inside:
				if e > DRIFT_CELL * 1.5:
					continue
				outer[i * nz + j] = _on_wall(poly, p)
			var n := clampf(ns.get_noise_2d(p.x, p.y) * 0.75 + 0.5, 0.0, 1.0)
			var h := pow(clampf(1.0 - (e if inside else 0.0) / (1.1 + (reach - 1.1) * n), 0.0, 1.0), 1.6) * (0.15 + (most - 0.15) * n * (n if tall > 0.0 else 1.0))
			for q in posts:
				var r: float = p.distance_to(q[0]) - float(q[1])
				h = maxf(h, pow(clampf(1.0 - r / float(q[2]), 0.0, 1.0), 1.5) * (0.1 + float(q[3]) * n))
			for q: Vector2 in fires:
				h = minf(h, 0.3 + maxf(p.distance_to(q) - 0.5, 0.0) * 0.5)
			for q in clear:
				h *= smoothstep(float(q[1]), float(q[2]), p.distance_to(q[0]))
			if inside and is_nan(_ground(space, p, y)):
				hs[i * nz + j] = -2.0                    # (over a drop: no sand reaches out over it)
			elif h > 0.0:
				hs[i * nz + j] = h
	for i in nx:                                     # (sand runs down to nothing before a drop's edge, so no lip hangs over it)
		for j in nz:
			if hs[i * nz + j] != -2.0:
				continue
			for di in range(-3, 4):
				for dj in range(-3, 4):
					var a := i + di
					var c := j + dj
					if a < 0 or c < 0 or a >= nx or c >= nz or hs[a * nz + c] <= 0.0:
						continue
					var ring := maxi(absi(di), absi(dj))
					hs[a * nz + c] *= 0.0 if ring == 1 else (0.45 if ring == 2 else 0.8)
	var at := PackedVector3Array()
	var norm := PackedVector3Array()
	var deep := PackedColorArray()                   # (the shader frays the edge where it runs out)
	var idx := PackedInt32Array()
	var ids := {}
	var corner := func(i: int, j: int) -> int:
		var k := i * nz + j
		if not ids.has(k):
			ids[k] = at.size()
			var h := maxf(hs[k], 0.0)
			var gx := maxf(hs[maxi(i - 1, 0) * nz + j], 0.0) - maxf(hs[mini(i + 1, nx - 1) * nz + j], 0.0)
			var gz := maxf(hs[i * nz + maxi(j - 1, 0)], 0.0) - maxf(hs[i * nz + mini(j + 1, nz - 1)], 0.0)
			var p := lo + Vector2(i, j) * DRIFT_CELL
			if outer.has(k):                          # (up to the wall and no further: you could stand on what stuck out behind it)
				p = outer[k]
			at.append(Vector3(p.x, y + h - (0.03 if hs[k] <= 0.0 else -0.005), p.y))   # (its edge slips under the floor)
			norm.append(Vector3(gx, 2.0 * DRIFT_CELL, gz).normalized())
			deep.append(Color(h, h, h))
		return ids[k]
	for i in nx - 1:
		for j in nz - 1:
			var up := 0
			var drop := false
			for k in [i * nz + j, (i + 1) * nz + j, (i + 1) * nz + j + 1, i * nz + j + 1]:
				up += 1 if hs[k] > 0.0 else 0
				drop = drop or hs[k] == -2.0
			if up == 0 or drop:
				continue
			var q := [corner.call(i, j), corner.call(i + 1, j), corner.call(i + 1, j + 1), corner.call(i, j + 1)]
			idx.append_array(PackedInt32Array([q[0], q[1], q[2], q[0], q[2], q[3]]))
	if idx.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = at
	arr[Mesh.ARRAY_NORMAL] = norm
	arr[Mesh.ARRAY_COLOR] = deep
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var walk := PackedVector3Array()                 # what you stand on: the same, but for the skirt hidden under the floor
	for k in range(0, idx.size() if tall > 0.0 else 0, 3):
		if maxf(at[idx[k]].y, maxf(at[idx[k + 1]].y, at[idx[k + 2]].y)) > y + 0.02:
			for m in 3:
				walk.append(at[idx[k + m]])
	_heap(b, mesh, grp, walk, b._mat("floor", "", grp))


static var _tuft: ArrayMesh = null
static var _blades: StandardMaterial3D = null

## Grass over the Grotto's floors: in patches, thicker and taller toward the walls, short in the open so what you fight and pick up shows.
static func _grass(b: RuinBuilder, s: Dictionary, grp: String, space: PhysicsDirectSpaceState3D) -> void:
	var poly: PackedVector2Array = s.poly
	var y: float = s.center.y
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([b.g.rng.seed, grp, "grass"])
	var ns := FastNoiseLite.new()
	ns.seed = b.g.rng.seed % 1000
	ns.frequency = 0.16
	var lo := poly[0]
	var hi := poly[0]
	for q in poly:
		lo = lo.min(q)
		hi = hi.max(q)
	var xs: Array[Transform3D] = []
	for _k in int((hi.x - lo.x) * (hi.y - lo.y) * GRASS_PER_M2):
		var p := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
		var patch := ns.get_noise_2d(p.x, p.y)
		if patch < -0.48 or not Geometry2D.is_point_in_polygon(p, poly):
			continue
		var near := clampf(1.0 - _from_wall(poly, p) / 3.5, 0.0, 1.0)
		if patch + near * 0.7 < 0.22:
			continue
		var gy := _ground(space, p, y)
		if not is_finite(gy):
			continue
		xs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.65, 0.95 + 0.95 * near)), Vector3(p.x, gy, p.y)))
	if xs.is_empty():
		return
	if _tuft == null:
		_make_tuft()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tuft
	mm.instance_count = xs.size()
	for k in xs.size():
		mm.set_instance_transform(k, xs[k])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _blades
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.solid.add_child(mi)
	b.details.get_or_add(grp, []).append(mi)


static func _make_tuft() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 9:
		var a := k * 2.4
		var tall := 0.22 + 0.05 * (k % 5)
		var foot := Vector3(cos(a), 0, sin(a)) * 0.1
		var side := Vector3(-sin(a), 0, cos(a)) * 0.022
		var tip := foot * 2.6 + Vector3.UP * tall
		var mid := foot * 1.5 + Vector3.UP * tall * 0.6
		for v in [[foot - side, 0.3], [foot + side, 0.3], [mid + side, 0.8], [foot - side, 0.3], [mid + side, 0.8], [mid - side, 0.8],
				[mid - side, 0.8], [mid + side, 0.8], [tip, 1.2]]:                            # (dark at the root, light at the tip)
			st.set_normal(Vector3.UP)
			st.set_color(Color(0.1, 0.17, 0.06) * float(v[1]))
			st.add_vertex(v[0])
	_tuft = st.commit()
	_blades = StandardMaterial3D.new()
	_blades.vertex_color_use_as_albedo = true
	_blades.cull_mode = BaseMaterial3D.CULL_DISABLED
