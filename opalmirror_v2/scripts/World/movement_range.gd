extends RefCounted
class_name MovementRange
## Sandbox: a huge lit practice arena (240 x 240 m), far from the test hub.
##   North half  - wide open floor for air strafing / long jumps.
##   South-west  - pillar forest of mixed heights (slalom, hops, mantles).
##   South       - platform chain with widening gaps, and a staircase of ledges.
##   South-east  - paired tall walls for wall slides / wall jumps.

const SIZE := 240.0
const WALL_H := 30.0

static func build(parent: Node3D, o: Vector3) -> Vector3:
	var root := Node3D.new()
	root.name = "MovementRange"
	parent.add_child(root)
	# the dungeon textures shimmer badly across distances this big (no mipmaps), so the range
	# uses its own mipmapped 2 m grid: calm at a distance, and the lines show your speed
	var floor_mat := _grid_mat(Color(0.32, 0.29, 0.26), Color(0.55, 0.5, 0.42))
	var block_mat := _grid_mat(Color(0.42, 0.33, 0.24), Color(0.75, 0.6, 0.4))
	var b := func(c: Vector3, s: Vector3): _block(root, o + c, s, block_mat)
	# floor and boundary walls
	_block(root, o + Vector3(0, -1, 0), Vector3(SIZE, 1, SIZE), floor_mat)
	for side in [-1, 1]:
		_block(root, o + Vector3(side * SIZE * 0.5, 0, 0), Vector3(2, WALL_H, SIZE), floor_mat)
		_block(root, o + Vector3(0, 0, side * SIZE * 0.5), Vector3(SIZE, WALL_H, 2), floor_mat)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# pillar forest (south-west)
	for ix in 7:
		for iz in 6:
			var h := rng.randf_range(1.0, 12.0)
			var w := rng.randf_range(1.5, 3.5)
			b.call(Vector3(-100 + ix * 10 + rng.randf_range(-2, 2), 0, 20 + iz * 14), Vector3(w, h, w))
	# platform chain with widening gaps (south)
	var x := -20.0
	for k in 9:
		b.call(Vector3(x, 0, 50), Vector3(4, 3.0 + k * 0.4, 4))
		x += 4.0 + 3.0 + k * 1.0
	# ledge staircase (mantle / jump height practice)
	for k in 10:
		b.call(Vector3(-20 + k * 5, 0, 85), Vector3(5, 1.0 + k * 1.2, 8))
	# wall-jump corridors (south-east): pairs of tall walls at different spacings
	for k in 4:
		var gap := 2.5 + k * 1.2
		var cx := 60.0 + k * 14.0
		b.call(Vector3(cx - gap * 0.5 - 0.5, 0, 75), Vector3(1, 22, 30))
		b.call(Vector3(cx + gap * 0.5 + 0.5, 0, 75), Vector3(1, 22, 30))
	# a few long low walls to hop and a big ramp-like step pyramid in the open field
	for k in 5:
		b.call(Vector3(-80 + k * 40, 0, -40), Vector3(12, 1.0, 1))
	for k in 6:
		var s := 30.0 - k * 5.0
		b.call(Vector3(40, k * 1.5, -80), Vector3(s, 1.5, s))
	# lights: a grid of big soft lights high up, no shadows
	for lx in range(-100, 101, 40):
		for lz in range(-100, 101, 40):
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.92, 0.8)
			l.light_energy = 2.2
			l.omni_range = 48.0
			l.omni_attenuation = 0.7
			root.add_child(l)
			l.global_position = o + Vector3(lx, 16, lz)
	return o + Vector3(0, 1.2, -60)      # spawn in the open field


## Plain colour with grid lines every 2 m (world-aligned), mipmapped so it doesn't shimmer.
static func _grid_mat(base: Color, line: Color) -> StandardMaterial3D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(base)
	for i in 32:
		for t in 2:
			img.set_pixel(i, t, line)
			img.set_pixel(t, i, line)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.5, 0.5, 0.5)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 1.0
	return m


## A TallRoom block with every mesh (including its dark stone top lip) in the range material.
static func _block(root: Node3D, c: Vector3, size: Vector3, mat: Material) -> void:
	var body := TallRoom.block(root, c, size, mat)
	for ch in body.get_children():
		if ch is MeshInstance3D:
			(ch as MeshInstance3D).material_override = mat
