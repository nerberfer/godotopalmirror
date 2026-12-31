class_name HubDecor
extends Node3D
## What makes the hub's hall lived in (Drayton, Dec 23 2026: it "feels pretty big, empty, and undecorated"). Nothing here is
## used and nothing gets in the way of a fight: a picture laid in the floor, daylight from the hole in the dome, banners,
## bookshelves and rugs by what they belong to, candles, a pool, pots and ferns against the walls.

const BLOOD := Color(0.42, 0.07, 0.06)
const DEEP := Color(0.07, 0.22, 0.27)
const MOSS := Color(0.16, 0.24, 0.10)
const PLUM := Color(0.24, 0.10, 0.31)
const THREAD := Color(0.82, 0.58, 0.22)
const CLOTH := preload("res://shaders/world/hub_cloth.gdshader")
## class -> [its banner's dye, its sign]
const CLASS_BANNER := {"guardian": [BLOOD, 1], "grappler": [MOSS, 2], "arcanist": [PLUM, 3]}
## Plants: [piece, deg round, m out]; pots the same, their shape.
const FERNS := [["fern_broad_large", 344, 13.9], ["fern_lacy_clump", 352, 14.3], ["fern_lady_clump", 14, 14.0], ["fern_plume_large", 19, 13.6],
	["fern_sword_clump", 1, 14.5], ["fern_plume_clump", 53, 14.0], ["fern_broad_clump", 74, 14.0], ["fern_lacy_large", 67, 14.2],
	["fern_lady_clump", 200, 14.0], ["fern_broad_clump", 266, 14.2], ["fern_sword_clump", 94, 14.6], ["fern_lady_sprig", 6, 11.2], ["fern_lady_sprig", 57, 12.0],
	["fern_plume_large", 112, 14.0], ["fern_broad_large", 127, 14.1], ["fern_lacy_clump", 86, 14.2]]
const POTS := [["pot_jar_a", 250, 14.0], ["pot_urn_b", 252.5, 14.3], ["pot_bowl_a", 251, 13.4], ["pot_jar_b", 77, 13.9], ["pot_flask_a", 79.5, 13.6],
	["pot_urn_a", 270, 14.2], ["pot_jar_b", 273.5, 14.1], ["pot_flask_b", 271.5, 13.6], ["pot_bowl_b", 274.5, 13.4], ["pot_jar_a", 222, 14.0], ["pot_bowl_a", 219.5, 13.7],
	["pot_urn_b", 45, 14.2], ["pot_flask_a", 47.5, 14.1], ["pot_jar_a", 194, 14.2], ["pot_flask_b", 196.5, 14.0], ["pot_bowl_b", 324, 13.9],
	["pot_urn_b", 358, 13.9], ["pot_jar_a", 1, 14.1], ["pot_bowl_a", 3.5, 13.5],
	["pot_urn_a", 97, 14.1], ["pot_jar_a", 99.5, 13.9], ["pot_flask_b", 98, 13.4]]

var builder: RuinBuilder
var _rng := RandomNumberGenerator.new()
var _wax: StandardMaterial3D
var _rise: MeshInstance3D        # the light over the pool
var _risen := false
var _fire: StandardMaterial3D


func _ready() -> void:
	_rng.seed = 7
	_floor_picture()
	_daylight()
	_banners()
	_library()
	_armoury(RuinHub.round_at(240.0, 1.0), _wall())
	_pool()
	_growing()
	_lamp(RuinHub.round_at(105.0, 11.8) + Vector3.UP * 3.0, Color(1.0, 0.72, 0.42), 1.6, 7.0)      # (the free wall)
	for c: Array in [[78, 11.6, 9, 0.4], [100.5, 11.8, 8, 0.4], [291.5, 12.2, 6, 0.0], [308, 12.4, 5, 0.0], [141, 12.0, 4, 0.0], [159.5, 12.1, 4, 0.0],
			[184, 11.9, 4, 0.0], [123, 13.9, 4, 0.0], [229, 13.6, 5, 0.0], [352, 11.5, 6, 0.0]]:
		_candles(RuinHub.round_at(c[0], c[1]), c[2])


func _mesh(mesh: Mesh, mat: Material, xf: Transform3D, on: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	on.add_child(mi)
	mi.transform = xf
	return mi


func _shaded(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m


func _floor_picture() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE * 17.0
	_mesh(quad, _shaded("res://shaders/world/hub_mosaic.gdshader"), Transform3D(Basis(), Vector3(0, 0.012, 0)))


func _daylight() -> void:
	var top := RuinHub.dome_y(RuinHub.EYE)
	var sky := StandardMaterial3D.new()
	sky.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sky.albedo_color = Color(0.72, 0.88, 0.96)
	sky.cull_mode = BaseMaterial3D.CULL_DISABLED
	sky.disable_fog = true
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * RuinHub.EYE * 2.2
	_mesh(disc, sky, Transform3D(Basis(), Vector3(0, top + 1.15, 0)))
	var cone := CylinderMesh.new()
	cone.top_radius = RuinHub.EYE * 0.95
	cone.bottom_radius = 3.3
	cone.height = top
	cone.radial_segments = 32
	cone.cap_top = false
	cone.cap_bottom = false
	var beam := _mesh(cone, _shaded("res://shaders/world/hub_shaft.gdshader"), Transform3D(Basis(), Vector3(0, top * 0.5, 0)))
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := SpotLight3D.new()
	l.light_color = Color(0.72, 0.88, 1.0)
	l.light_energy = 3.5
	l.spot_range = top + 4.0
	l.spot_angle = 17.0
	l.spot_angle_attenuation = 0.6
	l.spot_attenuation = 0.5
	add_child(l)
	l.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, top + 0.8, 0))
	var motes := CPUParticles3D.new()                  # dust in it
	FX.shape(motes, FX.PUFF, 0.035)
	motes.amount = 18
	motes.lifetime = 9.0
	motes.preprocess = 9.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(1.6, 2.6, 1.6)
	motes.gravity = Vector3(0, -0.03, 0)
	motes.direction = Vector3(1, 0, 0)
	motes.spread = 180.0
	motes.initial_velocity_min = 0.02
	motes.initial_velocity_max = 0.1
	motes.color = Color(0.85, 0.93, 1.0, 0.4)
	add_child(motes)
	motes.position.y = 8.0                           # (over the fight)


## A cloth `size` m with its top edge's middle at `at`, facing `out` (up for a rug, its bottom then toward `down`).
func _cloth(at: Vector3, out: Vector3, size: Vector2, dye: Color, mark: int, down := Vector3.DOWN) -> void:
	var quad := PlaneMesh.new()
	quad.orientation = PlaneMesh.FACE_Z
	quad.size = size
	quad.subdivide_depth = 8
	quad.subdivide_width = 2
	quad.center_offset = Vector3(0, -size.y * 0.5, 0)
	var m := ShaderMaterial.new()
	m.shader = CLOTH
	m.set_shader_parameter("dye", dye)
	m.set_shader_parameter("thread", THREAD)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("sign", mark)
	m.set_shader_parameter("sway", 0.05 if down == Vector3.DOWN else 0.0)
	m.set_shader_parameter("seed", _rng.randf())
	var up := -down.normalized()
	_mesh(quad, m, Transform3D(Basis(up.cross(out).normalized(), up, out), at))
	if down == Vector3.DOWN:                            # the rod it hangs from
		var rod := CylinderMesh.new()
		rod.top_radius = 0.035
		rod.bottom_radius = 0.035
		rod.height = size.x + 0.24
		rod.radial_segments = 6
		_mesh(rod, builder._iron_kit_mat(), Transform3D(Basis(Vector3.UP, up.cross(out).normalized(), out), at + out * 0.01))


func _banners() -> void:
	# the opal's, over every other column of the arcade
	for k in range(1, 12, 2):
		var o := RuinHub.round_at(k * 30.0 + 15.0, 1.0)
		_cloth(o * (RuinHub.RING - 0.56) + Vector3.UP * 6.15, -o, Vector2(1.0, 2.7), BLOOD if k % 4 == 1 else DEEP, 0)
	# each class's own on the far wall, behind the mirror
	var i := 0
	for id: String in ItemDB.CLASSES:
		var o := RuinHub.round_at([105.0, 120.0, 135.0][i], 1.0)
		var c: Array = CLASS_BANNER.get(id, [BLOOD, 0])
		_cloth(o * (_wall() - 0.14) + Vector3.UP * 4.9, -o, Vector2(1.7, 3.1), c[0], c[1])
		i += 1
	# long plain ones behind the bosses
	for deg: float in [150.0, 165.0, 180.0]:
		var o := RuinHub.round_at(deg, 1.0)
		_cloth(o * (_wall() - 0.14) + Vector3.UP * 5.4, -o, Vector2(1.5, 3.0), DEEP, 0)
	for deg: float in [75.0, 210.0, 225.0, 255.0]:
		var o := RuinHub.round_at(deg, 1.0)
		_cloth(o * (_wall() - 0.14) + Vector3.UP * 5.4, -o, Vector2(1.5, 3.4), BLOOD, 0)
	# a rug where you read
	var b := RuinHub.book().normalized()
	_cloth(b * 8.2 + Vector3.UP * 0.07, Vector3.UP, Vector2(2.4, 3.4), BLOOD, 0, b)


## How far out the wall stands in the middle of one of its faces.
func _wall() -> float:
	return RuinHub.R * cos(PI / RuinHub.SIDES)


## Tall shelves of old books either side of the one you read, and one behind it.
func _library() -> void:
	var wood := SurfaceTool.new()
	var books := SurfaceTool.new()
	for st: SurfaceTool in [wood, books]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var backs := [Color(0.38, 0.10, 0.08), Color(0.12, 0.24, 0.26), Color(0.30, 0.20, 0.10), Color(0.20, 0.14, 0.30), Color(0.17, 0.24, 0.12), Color(0.48, 0.36, 0.20), Color(0.13, 0.12, 0.15)]
	for deg: float in [285.0, 300.0, 315.0]:
		var o := RuinHub.round_at(deg, 1.0)
		var on := Transform3D(Basis(Vector3.UP.cross(-o).normalized(), Vector3.UP, -o), o * (_wall() - 0.36))
		const W := 2.7
		const H := 3.3
		for sd: float in [-1.0, 1.0]:
			_plank(wood, on, Vector3(sd * W * 0.5, H * 0.5, 0), Vector3(0.12, H, 0.5))
		_plank(wood, on, Vector3(0, H * 0.5, -0.22), Vector3(W, H, 0.06))
		_plank(wood, on, Vector3(0, H + 0.05, 0.02), Vector3(W + 0.3, 0.14, 0.62))
		for row in 6:
			var y := 0.1 + row * 0.54
			_plank(wood, on, Vector3(0, y, 0), Vector3(W, 0.07, 0.46))
			if row == 5:
				break                                    # (the top board)
			var x := -W * 0.5 + 0.12
			while x < W * 0.5 - 0.2:
				if _rng.randf() < 0.1:                   # a gap, or a few lying flat
					if _rng.randf() < 0.6 and x < W * 0.5 - 0.6:
						for k in _rng.randi_range(2, 4):
							_book(books, on * Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.2, 0.2)), Vector3(x + 0.2, y + 0.075 + k * 0.075, 0.04)), Vector3(0.36, 0.07, 0.27), backs)
						x += 0.44
					else:
						x += 0.2
					continue
				var thick := _rng.randf_range(0.055, 0.12)
				var tall := _rng.randf_range(0.28, 0.42)
				var lean := _rng.randf_range(-0.12, 0.12) if _rng.randf() < 0.2 else 0.0
				_book(books, on * Transform3D(Basis(Vector3.BACK, lean), Vector3(x + thick * 0.5, y + 0.035 + tall * 0.5, _rng.randf_range(0.0, 0.06))), Vector3(thick - 0.008, tall, 0.28), backs)
				x += thick + absf(lean) * 0.25
	var pile := RuinHub.round_at(295.0, 12.9)
	for k in 5:                                          # and a pile on the floor
		_book(books, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), pile + Vector3.UP * (0.05 + k * 0.085)), Vector3(0.42, 0.08, 0.3), backs)
	_mesh(wood.commit(), builder._mat("wood", "wood"), Transform3D())
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.95
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(books.commit(), paint, Transform3D())


## Old arms leaning in a rack, across from the mirror. Not yours: nothing here can be taken.
func _armoury(o: Vector3, wall: float) -> void:
	var on := Transform3D(Basis(Vector3.UP.cross(-o).normalized(), Vector3.UP, -o), o * (wall - 0.5))
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	# narrow enough to clear the pillars either side, the top bar under the shortest heads (Drayton, Dec 24 2026)
	for sd: float in [-1.0, 1.0]:
		_plank(wood, on, Vector3(sd * 1.25, 0.6, 0), Vector3(0.14, 1.2, 0.14))
		_plank(wood, on, Vector3(sd * 1.25, 0.07, 0.25), Vector3(0.18, 0.14, 0.9))
	for y: float in [0.4, 1.05]:
		_plank(wood, on, Vector3(0, y, 0), Vector3(2.6, 0.12, 0.12))
	_plank(wood, on, Vector3(0, 0.08, 0.42), Vector3(2.6, 0.1, 0.3))
	_mesh(wood.commit(), builder._mat("wood", "wood"), Transform3D())
	var arms := [["hatchet", "iron", 1], ["maul", "wood", 1], ["spear", "long", 1], ["sickle", "bone", 0], ["pick", "iron", 0]]   # one of each (Drayton, Dec 24 2026: no second spear)
	for k in arms.size():
		var w := Hub.WareModel.weapon({"type": arms[k][0], "rarity": arms[k][2]}, {"type": arms[k][1], "rarity": arms[k][2]})
		var box := AABB()
		for mi: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = Hub.WareModel._within(w, mi) * mi.mesh.get_aabb()
			box = b if box.size == Vector3.ZERO else box.merge(b)
		var k2 := clampf(1.9 / box.size.y, 1.0, 1.9) if arms[k][0] != "spear" else clampf(2.4 / box.size.y, 1.0, 1.9)
		add_child(w)
		# the hatchet's and pick's heads face out along the rack, not edge-on (Drayton, Dec 24 2026)
		var turn := 0.0 if arms[k][0] in ["hatchet", "pick"] else PI * 0.5
		w.transform = on * Transform3D(Basis(Vector3.RIGHT, -0.14) * Basis(Vector3.UP, turn + _rng.randf_range(-0.25, 0.25)) * Basis.from_scale(Vector3.ONE * k2),
				Vector3(-1.0 + k * 2.0 / (arms.size() - 1), 0.12 + box.size.y * k2 * 0.5, 0.24))
	_lamp(on * Vector3(0, 2.4, 1.6), Color(1.0, 0.7, 0.4), 1.1, 4.5)


func _plank(st: SurfaceTool, on: Transform3D, at: Vector3, size: Vector3) -> void:
	RuinBlocks.block(st, on * Transform3D(Basis(), at), size)


## One closed book: a coloured back with two gold bands (the spine is its +Z side).
func _book(st: SurfaceTool, on: Transform3D, size: Vector3, backs: Array) -> void:
	var c: Color = backs[_rng.randi() % backs.size()]
	c = c.lightened(_rng.randf_range(0.0, 0.14))
	_box(st, on, Vector3.ZERO, size, c)
	if _rng.randf() < 0.55 and size.y > size.x:
		for y: float in [-0.3, 0.3]:
			_box(st, on, Vector3(0, y * size.y, size.z * 0.5), Vector3(size.x * 1.02, 0.018, 0.012), THREAD)


func _box(st: SurfaceTool, on: Transform3D, at: Vector3, size: Vector3, c: Color) -> void:
	for axis in 3:
		for sd: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sd
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = size[(axis + 1) % 3] * 0.5
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = size[(axis + 2) % 3] * 0.5
			var mid := at + n * size[axis] * 0.5
			st.set_color(c)
			var q := [mid - u - v, mid + u - v, mid + u + v, mid - u + v]
			for k: int in ([0, 2, 1, 0, 3, 2] if sd > 0.0 else [0, 1, 2, 0, 2, 3]):
				st.set_color(c)
				st.set_normal((on.basis * n).normalized())
				st.add_vertex(on * (q[k] as Vector3))


## The opal pool, round the mirror's steps (RuinHub.POOL): a low rim you step over, water to wade in, a stone way across, opal
## growing out of it.
func _pool() -> void:
	const RIM := 0.2
	const N := 40
	var r := RuinHub.POOL.y
	var body := StaticBody3D.new()
	add_child(body)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stones := []
	for k in N:
		var o := Vector3.BACK.rotated(Vector3.UP, TAU * (k + 0.5) / N)
		if o.z > 0.0 and absf(o.x) * r < RuinHub.POOL_WAY + 0.25:
			continue
		stones.append(RuinBlocks.block(st, Transform3D(Basis(o.cross(Vector3.UP), Vector3.UP, -o), o * r + Vector3.UP * RIM * 0.5), Vector3(TAU * r / N + 0.02, RIM, 0.42)))
	for k in 3:
		for sd: float in [-0.5, 0.5]:
			stones.append(RuinBlocks.block(st, Transform3D(Basis(), Vector3(sd * RuinHub.POOL_WAY, RIM * 0.5 - 0.02, RuinHub.POOL.x + 0.15 + k * 0.6)),
					Vector3(RuinHub.POOL_WAY - 0.02, RIM, 0.58)))
	_mesh(st.commit(), builder._mat("block", "Bricks095"), Transform3D())
	for s: Array in stones:
		_solid(body, s[0], s[1])
	# the water: a flat ring from under the steps to under the rim
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	st.set_tangent(Plane(1, 0, 0, 1))
	for k in N:
		var a := Vector2.from_angle(TAU * k / N)
		var b := Vector2.from_angle(TAU * (k + 1) / N)
		for v: Vector2 in [a * (RuinHub.POOL.x - 0.2), a * r, b * r, a * (RuinHub.POOL.x - 0.2), b * r, b * (RuinHub.POOL.x - 0.2)]:
			st.set_uv(Vector2(0.5, 0.5) + v / 3.0)
			st.add_vertex(Vector3(v.x, 0, v.y))
	_mesh(st.commit(), _shaded("res://shaders/world/hub_pool.gdshader"), Transform3D(Basis(), Vector3.UP * 0.12)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for deg: float in [28.0, 152.0, 208.0, 332.0]:
		var at := RuinHub.round_at(deg, 3.4)
		var out := at.normalized()
		var side := out.cross(Vector3.UP)
		_opal(at, 0.85, 0.13, out * 0.12, 0)
		_opal(at + side * 0.2, 0.5, 0.1, side * 0.55 + out * 0.2, 1)
		_opal(at - side * 0.17 + out * 0.08, 0.36, 0.08, side * -0.6, 0)
		var trunk := CylinderShape3D.new()
		trunk.radius = 0.24
		trunk.height = 0.9
		_solid(body, trunk, Transform3D(Basis(), at + Vector3.UP * 0.45))
	for deg: float in [-25.0, 90.0, 205.0]:
		_lamp(RuinHub.round_at(deg, 3.4) + Vector3.UP * 0.8, Color(0.4, 0.85, 0.9), 1.3, 4.0)
	var rise := CylinderMesh.new()
	rise.top_radius = 3.3
	rise.bottom_radius = 3.5
	rise.height = 2.0
	rise.radial_segments = 40
	rise.rings = 1
	rise.cap_top = false
	rise.cap_bottom = false
	_rise = _mesh(rise, _shaded("res://shaders/world/hub_pool_light.gdshader"), Transform3D(Basis(), Vector3.UP * (0.12 + 1.0)))
	(_rise.material_override as ShaderMaterial).set_shader_parameter("way", RuinHub.POOL_WAY + 0.1)
	_rise.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rise.visible = false


func _solid(body: StaticBody3D, shape: Shape3D, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	cs.transform = xf


## One crystal, leaning `lean`.
func _opal(at: Vector3, h: float, r: float, lean: Vector3, color: int) -> void:
	var up := (Vector3.UP + lean).normalized()
	var x := up.cross(Vector3.FORWARD).normalized()
	_mesh(PropMesh.spike(6, r * 0.9, r, h, r * 1.8, 0.08), PropMesh.crystal_mat(color), Transform3D(Basis(x, up, x.cross(up)), at))


## There is opal for a chest: light stands over the water.
func pool_light(on: bool, at_once := false) -> void:
	if on == _risen:
		return
	_risen = on
	_rise.visible = true
	var m := _rise.material_override as ShaderMaterial
	if at_once:
		m.set_shader_parameter("power", 1.0 if on else 0.0)
		_rise.visible = on
		return
	var tw := create_tween()
	tw.tween_method(func(k: float): m.set_shader_parameter("power", k), 0.0 if on else 1.0, 1.0 if on else 0.0, 0.8)
	tw.tween_callback(func(): _rise.visible = _risen)


## A few candles melted to the floor, one light between them.
func _candles(at: Vector3, n: int) -> void:
	if _wax == null:
		_wax = StandardMaterial3D.new()
		_wax.albedo_color = Color(0.80, 0.70, 0.52)
		_wax.roughness = 0.8
		_fire = StandardMaterial3D.new()
		_fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fire.albedo_color = Color(1.0, 0.80, 0.36)
	var put: Array[Vector2] = []
	for k in n * 4:
		if put.size() >= n:
			break
		var p := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, 0.1 + n * 0.045)
		if put.any(func(q: Vector2): return q.distance_to(p) < 0.13):
			continue
		put.append(p)
		var tall := _rng.randf_range(0.1, 0.42)
		var wax := CylinderMesh.new()
		wax.top_radius = 0.045
		wax.bottom_radius = 0.06
		wax.height = tall
		wax.radial_segments = 7
		wax.rings = 1
		var foot := at + Vector3(p.x, 0, p.y)
		_mesh(wax, _wax, Transform3D(Basis(), foot + Vector3.UP * tall * 0.5))
		var flame := SphereMesh.new()
		flame.radius = 0.03
		flame.height = 0.13
		flame.radial_segments = 6
		flame.rings = 4
		_mesh(flame, _fire, Transform3D(Basis(), foot + Vector3.UP * (tall + 0.07))).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lamp(at + Vector3.UP * 0.8, Color(1.0, 0.68, 0.34), 0.5 + n * 0.06, 3.6)


func _lamp(at: Vector3, c: Color, e: float, r: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = e
	l.omni_range = r
	add_child(l)
	l.position = at


## Pots you can break and ferns, put where they are and nowhere by chance.
func _growing() -> void:
	var props := RuinProps.new()
	props.b = builder
	for f: Array in FERNS:
		var big := RuinProps.FERN_SPRIG_SCALE if String(f[0]).ends_with("sprig") else 1.0
		props.placed.append({"piece": f[0], "group": "s0", "xf": Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * big), RuinHub.round_at(f[1], f[2]))})
	for p: Array in POTS:
		var at := RuinHub.round_at(p[1], p[2])
		var box := props._mesh(p[0]).get_aabb()
		props.placed.append({"piece": p[0], "shape": p[0], "pot": true, "loot": false, "group": "s0", "r": maxf(box.size.x, box.size.z) * 0.5,
				"inward": -at.normalized(), "xf": Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at + Vector3.UP * 0.002)})
	props.build()
