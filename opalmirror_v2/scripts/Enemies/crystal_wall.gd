class_name CrystalWall
extends StaticBody3D
## A tall slab of the glowing wall amethyst, thrown up by the Opalbuster boss (AbWallThrow). It is everything in that fight
## (Drayton, Dec 22 2026: "jump, dash, and a couple of wall jumps on crystal walls that he throws", and the stun is "getting
## him to charge into his own crystal walls"):
##   - a face to kick off while the floor is live (AbLiveFloor); two of them stand facing each other GAP apart
##   - what stops his charge (AbWallCharge smashes it)
##   - a bell: left standing, it rings and throws a beam at you (AbWallRing)
## Solid on the level's layer, too tall to climb. The flat faces look along its own +Z and -Z. It stands until it is broken.

const WIDTH := 3.4
const HEIGHT := 4.3              # two wall kicks and a mantle reach about 3.8 m
const THICK := 0.7
const GAP := 3.8                 # between the faces of a pair: one kick crosses it
const RISE := 0.22
const MAX_WALLS := 4
const COLOR := Color(0.72, 0.45, 1.0)
const STONE := Color(0.5, 0.42, 0.5)

var maker: Node = null
var ring := 0.0                  # how brightly it rings (AbWallRing)
var ring_color := COLOR
var ring_y := 1.2                # ... and the height its beam will leave at
var _t := 0.0
var _gone := false
var _art: Node3D
var _mat: StandardMaterial3D
var _band: MeshInstance3D
var _band_mat: StandardMaterial3D


static func all_of(by: Node) -> Array[CrystalWall]:
	var out: Array[CrystalWall] = []
	for n in by.get_tree().get_nodes_in_group("CrystalWall"):
		if n is CrystalWall and n.maker == by and not n._gone:
			out.append(n)
	return out


static func plant(parent: Node, at: Vector3, yaw: float, by: Node) -> CrystalWall:
	var mine := all_of(by)
	while mine.size() >= MAX_WALLS:
		(mine.pop_front() as CrystalWall).shatter(Vector3.ZERO)
	var c := CrystalWall.new()
	c.maker = by
	parent.add_child(c)
	c.global_position = at
	c.rotation.y = yaw
	c._sprout()
	return c


func normal() -> Vector3:
	return global_basis.z


## Where `at` is in the wall's own frame: x along it, z out of its face.
func flat_local(at: Vector3) -> Vector2:
	var d := at - global_position
	return Vector2(d.dot(global_basis.x), d.dot(global_basis.z))


func _ready() -> void:
	add_to_group("CrystalWall")
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WIDTH, HEIGHT, THICK)
	shape.shape = box
	shape.position.y = HEIGHT * 0.5
	add_child(shape)
	_art = Node3D.new()
	add_child(_art)
	_mat = PropMesh.crystal_mat(0).duplicate()
	# a row of tall prisms grown into one slab, its top broken; a few points leaning out at its foot and ends
	var n := 6
	for i in n:
		var x := lerpf(-WIDTH * 0.5 + 0.28, WIDTH * 0.5 - 0.28, float(i) / (n - 1))
		var tall := HEIGHT * randf_range(0.8, 0.98)
		_prism(Vector3(x, 0, randf_range(-0.03, 0.03)), 0.4, tall, Vector3(0, 0, randf_range(-0.025, 0.025)))
	for i in 8:
		var h := randf_range(0.45, 1.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := randf_range(-0.5, 0.5) * WIDTH
		_prism(Vector3(x, 0, side * THICK * 0.42), h * 0.17, h, Vector3(side * randf_range(0.25, 0.5), 0, randf_range(-0.3, 0.3)))
	_band = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(WIDTH * 0.98, 0.14, THICK + 0.12)
	_band_mat = StandardMaterial3D.new()
	_band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_band_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_band_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.material = _band_mat
	_band.mesh = bm
	_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_band.visible = false
	add_child(_band)
	var light := OmniLight3D.new()
	light.light_color = Color(0.75, 0.45, 1.0)
	light.light_energy = 0.9
	light.omni_range = 5.0
	light.position.y = HEIGHT * 0.5
	_art.add_child(light)
	_art.position.y = -HEIGHT


func _prism(at: Vector3, r: float, h: float, lean: Vector3) -> void:
	var m := MeshInstance3D.new()
	m.mesh = PropMesh.spike(6, r, r * 0.86, h - r * 1.1, r * 1.1, 0.07)
	m.material_override = _mat
	m.position = at
	m.rotation = lean
	_art.add_child(m)


func _sprout() -> void:
	for x: float in [-1.2, 0.0, 1.2]:
		var at := global_position + global_basis.x * x
		FX.debris(get_parent(), at + Vector3.UP * 0.2, STONE, 8, 3.5, 0.16, -10.0, 0.5)
		FX.debris(get_parent(), at + Vector3.UP * 0.5, COLOR, 6, 3.0, 0.11, -10.0, 0.45)
	FX.dust_ring(get_parent(), global_position, 1.3)
	Sfx.play_at("opal_pillar", global_position + Vector3.UP, 2.0, 0.8)


func _process(delta: float) -> void:
	if _gone:
		return
	_t += delta
	_art.position.y = -HEIGHT * pow(1.0 - clampf(_t / RISE, 0.0, 1.0), 3.0)
	_mat.emission = COLOR.lerp(ring_color, clampf(ring, 0.0, 1.0) * 0.7)
	_mat.emission_energy_multiplier = 0.55 + 1.1 * ring
	_art.position.x = sin(_t * 90.0) * 0.012 * ring
	_band.visible = ring > 0.02
	_band.position.y = ring_y
	_band_mat.albedo_color = Color(ring_color, clampf(ring, 0.0, 1.0))


## Smashed by the charge (`dir`: the way he runs, the pieces fly on with him), or broken up quietly (ZERO).
func shatter(dir: Vector3) -> void:
	if _gone:
		return
	_gone = true
	collision_layer = 0
	remove_from_group("CrystalWall")
	var hard := dir != Vector3.ZERO
	for x: float in [-1.1, 0.0, 1.1]:
		for y: float in [0.8, 2.2, 3.5]:
			var at := global_position + global_basis.x * x + Vector3.UP * y + dir * 0.5
			FX.debris(get_parent(), at, COLOR, 9 if hard else 4, 7.0 if hard else 2.5, 0.2, -10.0, 0.8)
		if hard:
			FX.burst(get_parent(), global_position + global_basis.x * x + Vector3.UP * 1.6, COLOR, 10, 6.0, 0.14)
			FX.puffs(get_parent(), global_position + global_basis.x * x + Vector3.UP * 0.4, STONE, 5, 2.0)
	Sfx.play_at("opal_crash" if hard else "opal_pillar", global_position + Vector3.UP * 1.5, 1.0 if hard else -5.0, 0.9)
	queue_free()
