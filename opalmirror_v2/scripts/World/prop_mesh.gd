extends RefCounted
class_name PropMesh
## Low-poly 3D props, built in code (no imported models).
## Stone props use the current floor theme's own wall/floor pixel texture, mapped
## in world space at the same texel density as the walls, so they read as part of
## the dungeon instead of stickers in front of it. Faceted (flat-shaded) on purpose.

const CRYSTAL_COLORS := [Color(0.72, 0.45, 1.0), Color(0.35, 0.85, 1.0), Color(0.4, 1.0, 0.55), Color(1.0, 0.55, 0.2)]
const CAP_COLORS := [Color(0.25, 0.95, 0.85), Color(1.0, 0.45, 0.85)]
const TORCH_SCENE := preload("res://scenes/world/torch.tscn")

static var stone: StandardMaterial3D
static var stone_dark: StandardMaterial3D
static var floor_stone: StandardMaterial3D
static var ceiling: StandardMaterial3D
static var iron: StandardMaterial3D
static var wax: StandardMaterial3D
static var stem: StandardMaterial3D
static var ember: StandardMaterial3D
static var flame_dot: StandardMaterial3D
static var _crystal := {}
static var _cap := {}
static var _theme: Dictionary = {}


## Call once per floor, before building props.
static func set_theme(t: Dictionary) -> void:
	_theme = t
	var wall_tex := _region(t.atlas, Rect2i(0, 0, 64, 64))
	var floor_tex := _region(t.atlas, Rect2i(64, 0, 64, 64))
	stone = _tri(wall_tex, t.stone)
	stone_dark = _tri(wall_tex, Color(t.stone) * Color(0.72, 0.72, 0.72))
	floor_stone = _tri(floor_tex, t.stone)
	ceiling = _tri(wall_tex, Color(t.stone) * Color(0.38, 0.38, 0.38))
	if iron == null:
		iron = _plain(Color(0.16, 0.15, 0.17), 0.6, 0.5)
		wax = _plain(Color(0.9, 0.85, 0.72), 0.0, 0.8)
		stem = _plain(Color(0.78, 0.74, 0.64), 0.0, 0.9)
		ember = _plain(Color(0.3, 0.08, 0.02), 0.0, 1.0)
		ember.emission_enabled = true
		ember.emission = Color(1.0, 0.4, 0.1)
		ember.emission_energy_multiplier = 1.5
		flame_dot = _plain(Color(1.0, 0.85, 0.5), 0.0, 1.0)
		flame_dot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


static func _region(path: String, r: Rect2i) -> Texture2D:
	var img := (load(path) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	return ImageTexture.create_from_image(img.get_region(r))


static func _tri(tex: Texture2D, tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / 1.5          # one texture repeat per 1.5 m, same as the walls
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _plain(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func crystal_mat(i: int) -> StandardMaterial3D:
	if not _crystal.has(i):
		var c: Color = CRYSTAL_COLORS[i % 4]
		var m := _plain(c * Color(0.55, 0.55, 0.55), 0.2, 0.15)
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.55
		m.rim_enabled = true
		m.rim = 0.6
		_crystal[i] = m
	return _crystal[i]


static func cap_mat(i: int) -> StandardMaterial3D:
	if not _cap.has(i):
		var c: Color = CAP_COLORS[i % 2]
		var m := _plain(c * Color(0.5, 0.5, 0.5), 0.0, 0.6)
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.7
		_cap[i] = m
	return _cap[i]


# ---------------- geometry ----------------

## Faceted spike / prism: `sides`-gon from radius r0 (bottom) to r1 (height h),
## optionally capped with a point `tip` above. Flat normals, outward-facing.
static func spike(sides: int, r0: float, r1: float, h: float, tip: float, jitter: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	var off := randf() * TAU
	for i in sides:
		var a := off + TAU * i / sides
		var j := 1.0 + randf_range(-jitter, jitter)
		bot.append(Vector3(cos(a) * r0 * j, 0.0, sin(a) * r0 * j))
		top.append(Vector3(cos(a) * r1 * j, h, sin(a) * r1 * j))
	var mid := Vector3(0, h * 0.5, 0)
	var apex := Vector3(randf_range(-0.04, 0.04), h + tip, randf_range(-0.04, 0.04))
	for i in sides:
		var n := (i + 1) % sides
		_face(st, bot[i], top[i], top[n], mid)
		_face(st, bot[i], top[n], bot[n], mid)
		_face(st, top[i], apex if tip > 0.0 else Vector3(0, h, 0), top[n], mid)
	return st.commit()


static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, centre: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.dot((a + b + c) / 3.0 - centre) < 0.0:
		n = -n
	# wind it clockwise seen from outside (Godot's front face): materials draw both sides
	# and flip the normal on back faces, so a face wound the wrong way gets lit from inside
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)


static func _mi(mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	return m


static func _box(size: Vector3, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var m := _mi(b, mat, pos)
	m.rotation = rot
	return m


# ---------------- props ----------------

static func build(kind: String, variant: int, root: Node3D) -> void:
	match kind:
		"crystals": _crystals(root, variant)
		"wall_crystals": _wall_crystals(root, variant)
		"stalagmite": _stalagmites(root)
		"pillar": _pillar(root, variant)
		"rubble": _rubble(root, randi_range(3, 6), 0.55)
		"mushrooms": _mushrooms(root, variant)
		"brazier": _brazier(root)
		"candles": _candles(root)
		"sarcophagus": _sarcophagus(root)


static func _crystals(root: Node3D, color: int) -> void:
	var n := randi_range(3, 5)
	for i in n:
		var h := randf_range(0.5, 1.3) * (1.4 if i == 0 else 1.0)
		var r := h * randf_range(0.14, 0.2)
		var m := _mi(spike(6, r, r, h, r * 1.7, 0.06), crystal_mat(color))
		var a := TAU * i / n + randf_range(-0.3, 0.3)
		var lean := 0.0 if i == 0 else randf_range(0.25, 0.6)
		m.position = Vector3(cos(a), 0, sin(a)) * (0.0 if i == 0 else randf_range(0.18, 0.32))
		m.rotation = Vector3(sin(a) * lean, randf() * TAU, -cos(a) * lean)
		root.add_child(m)
	for i in 3:
		var a := randf() * TAU
		root.add_child(_box(Vector3(0.22, 0.12, 0.18), floor_stone, Vector3(cos(a) * 0.4, 0.05, sin(a) * 0.4), Vector3(0, a, randf() * 0.3)))


## Crystals growing out of a wall (the root's +Z points out of the wall).
static func _wall_crystals(root: Node3D, color: int) -> void:
	for i in randi_range(2, 4):
		var h := randf_range(0.3, 0.7)
		var r := h * 0.18
		var m := _mi(spike(6, r, r, h, r * 1.7, 0.06), crystal_mat(color))
		m.position = Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.2), 0.0)
		m.rotation = Vector3(deg_to_rad(randf_range(55, 80)), 0.0, randf_range(-0.6, 0.6))
		root.add_child(m)


static func _stalagmites(root: Node3D) -> void:
	var n := randi_range(1, 3)
	for i in n:
		var h := randf_range(1.2, 2.3) * (1.0 if i == 0 else 0.55)
		var r := h * randf_range(0.18, 0.24)
		var m := _mi(spike(7, r, r * 0.35, h * 0.8, h * 0.2, 0.18), stone_dark)
		if i > 0:
			var a := randf() * TAU
			m.position = Vector3(cos(a), 0, sin(a)) * 0.38
		root.add_child(m)


## Floor-to-ceiling height for the next intact column (set by LevelDresser per room).
static var pillar_height := 3.75

## variant 0 = intact column to the ceiling, 1 = broken stump with fallen blocks.
static func _pillar(root: Node3D, variant: int) -> void:
	root.add_child(_box(Vector3(0.95, 0.22, 0.95), stone_dark, Vector3(0, 0.11, 0)))
	if variant == 0:
		var shaft := maxf(pillar_height - 0.52, 1.0)
		root.add_child(_mi(spike(8, 0.36, 0.36, shaft, 0.0, 0.0), stone, Vector3(0, 0.22, 0)))
		root.add_child(_box(Vector3(0.95, 0.3, 0.95), stone_dark, Vector3(0, 0.22 + shaft + 0.15, 0)))
	else:
		var h := randf_range(0.9, 1.8)
		root.add_child(_mi(spike(8, 0.36, 0.34, h, randf_range(0.0, 0.25), 0.08), stone, Vector3(0, 0.22, 0)))
		_rubble(root, randi_range(2, 4), 0.75)


static func _rubble(root: Node3D, n: int, spread: float) -> void:
	for i in n:
		var a := randf() * TAU
		var d := randf_range(0.15, spread)
		var sz := Vector3(randf_range(0.2, 0.42), randf_range(0.12, 0.24), randf_range(0.16, 0.3))
		root.add_child(_box(sz, stone, Vector3(cos(a) * d, sz.y * 0.45, sin(a) * d),
			Vector3(randf_range(-0.25, 0.25), randf() * TAU, randf_range(-0.25, 0.25))))


static func _mushrooms(root: Node3D, color: int) -> void:
	for i in randi_range(2, 4):
		var h := randf_range(0.18, 0.55) * (1.3 if i == 0 else 1.0)
		var a := randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * (0.0 if i == 0 else randf_range(0.15, 0.35))
		root.add_child(_mi(spike(5, 0.05, 0.04, h, 0.0, 0.1), stem, p))
		var cap := SphereMesh.new()
		cap.radius = h * randf_range(0.45, 0.6)
		cap.height = cap.radius * 0.9
		cap.is_hemisphere = true
		cap.radial_segments = 8
		cap.rings = 2
		root.add_child(_mi(cap, cap_mat(color), p + Vector3(0, h - 0.02, 0)))


static func _brazier(root: Node3D) -> void:
	root.add_child(_mi(spike(8, 0.24, 0.17, 0.78, 0.0, 0.0), stone_dark))
	root.add_child(_mi(spike(8, 0.18, 0.38, 0.22, 0.0, 0.0), iron, Vector3(0, 0.78, 0)))
	var coals := CylinderMesh.new()
	coals.top_radius = 0.33
	coals.bottom_radius = 0.33
	coals.height = 0.03
	coals.radial_segments = 8
	root.add_child(_mi(coals, ember, Vector3(0, 0.98, 0)))
	var fire = TORCH_SCENE.instantiate()
	fire.position = Vector3(0, 1.3, 0)
	fire.scale = Vector3.ONE * 1.5
	root.add_child(fire)
	(fire.get_node("OmniLight3D") as OmniLight3D).light_color = _theme.get("torch", Color(1, 0.6, 0.3))
	(fire.get_node("Sprite3D") as Sprite3D).modulate = _theme.get("flame", Color.WHITE)


static func _candles(root: Node3D) -> void:
	for i in randi_range(3, 5):
		var h := randf_range(0.12, 0.32)
		var a := randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * randf_range(0.0, 0.22)
		root.add_child(_mi(spike(6, 0.035, 0.035, h, 0.0, 0.0), wax, p))
		var f := SphereMesh.new()
		f.radius = 0.025
		f.height = 0.07
		f.radial_segments = 4
		f.rings = 2
		root.add_child(_mi(f, flame_dot, p + Vector3(0, h + 0.04, 0)))


## Stone coffin, long axis along local Z (about 2 m). Lid sometimes pushed aside.
static func _sarcophagus(root: Node3D) -> void:
	root.add_child(_box(Vector3(0.85, 0.7, 1.9), stone, Vector3(0, 0.35, 0)))
	root.add_child(_box(Vector3(0.95, 0.08, 2.0), stone_dark, Vector3(0, 0.04, 0)))
	var ajar := randf() < 0.35
	var lid := _box(Vector3(0.95, 0.16, 2.0), stone_dark,
		Vector3(0.25 if ajar else 0.0, 0.78, 0.15 if ajar else 0.0), Vector3(0, 0.18 if ajar else 0.0, 0))
	root.add_child(lid)
