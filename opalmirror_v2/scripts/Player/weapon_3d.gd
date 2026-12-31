extends SubViewport
class_name Weapon3D
## The first-person weapon as a real 3D model. It lives in its own little world with
## its own camera and lights, rendered into a transparent layer under the HUD, so it
## can never clip into walls (same promise as the old sprite).
##
## Viewmodel still works out every pose in 2D screen terms (idle, bob, combos, flask,
## meteor...). pose() follows that and adds depth: the weapon leans back into the
## scene, and swings tip the head away from you as they strike.
##
## Models are modular, built by tools/weapon_models/gear: a head (origin where it meets the haft, markers blade_a /
## blade_b, a gem_<shape>_<n> node for each gem) and a haft (origin at the head, running down). Any head fits any haft.
## Each has three looks by its rarity (Drayton, Dec 30 2026, "All three, by rarity"): notes/weapons.md.

const PartModel := preload("res://scripts/Visual/part_model.gd")
const DIR := "res://assets/models/weapons/"
const HEADS := ["hatchet", "pick", "maul", "spear", "sickle"]
## Which shafts a head sits on (hafts_<pool>.glb), and how far down each the hand is.
const POOL := {"hatchet": "short", "pick": "short", "maul": "maul", "spear": "spear", "sickle": "sickle"}
const GRIP := {"short": 0.36, "maul": 0.225, "spear": 0.36, "sickle": 0.062}
## The fist this far over the pivot (pivot units): the sickle's swings are posed with its hand there (swings.py).
const HAND_Y := {"sickle": 0.2}
const LONG := 1.25                 # the Long Shaft's length against the others (and its grip)


## Per head: extra turn about the haft (deg), on top of BASE_TURN. The war pick's spike pointed
## straight across the screen; turned, it points more forward into the scene.
const HEAD_TURN := {"pick": -80.0}
const TOP_SPIKE := {"pick": Vector3(0, 0.18, 0)}   # the spike on top of the head (head model space)
const Looks := preload("res://scripts/Player/weapon_looks.gd")
var looks: Looks             # the statuses you've learned skills in, on the weapon
enum { STRIKE_EDGE, STRIKE_BACK, STRIKE_TOP }
var head_turn := 0.0

const FOV := 34.0
const DEPTH := 1.35         # metres from the camera to the grip (far + narrow lens = little distortion)
const SIZE := 0.9           # overall model scale
const BASE_TILT := 18.0     # the top of the weapon leans away from you (deg)
const BASE_TURN := 200.0    # turn about the haft: 180 = blade toward the screen centre, a bit more shows its face
const SWING_TILT := 0.6     # extra lean per degree of swing: chops travel through depth
const TILT_RANGE := Vector2(-12.0, 58.0)   # never lean so far it points straight at or away from you

var cam: Camera3D
var pivot: Node3D           # sits on the grip
var _model: Node3D
var _blade_a: Node3D
var _head: Node3D
var _head_type := ""
var _blade_b: Node3D


static func supports(head_type: String) -> bool:
	return head_type in HEADS


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	size = Vector2i(960, 540)


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.55, 0.48)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()          # warm, from above-left, like a held torch
	key.light_color = Color(1.0, 0.82, 0.62)
	key.light_energy = 1.25
	key.rotation_degrees = Vector3(-38, -35, 0)
	add_child(key)
	var rim := DirectionalLight3D.new()          # cool edge from behind-right, keeps the silhouette readable
	rim.light_color = Color(0.55, 0.65, 1.0)
	rim.light_energy = 0.6
	rim.rotation_degrees = Vector3(-15, 150, 0)
	add_child(rim)
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 0.05
	cam.far = 10.0
	add_child(cam)
	cam.current = true
	pivot = Node3D.new()
	add_child(pivot)


## Builds the model for the equipped parts (head must be supported).
func assemble(head: Dictionary, haft: Dictionary, gem, pommel = null) -> void:
	if _model:
		_model.queue_free()
	_model = Node3D.new()
	pivot.add_child(_model)
	var pool: String = POOL.get(head.type, "short")
	var haft_node := haft_model(pool, haft.type, ItemDB.look_of(haft), haft.get("part", ""))
	_model.add_child(haft_node)
	_prep(haft_node, haft)
	if pommel != null:
		var pommel_node := pommel_model(pommel, haft_node)
		_model.add_child(pommel_node)
		_prep(pommel_node, pommel)
	var head_node := head_model(head.type, ItemDB.look_of(head), head.get("part", ""))
	_model.add_child(head_node)       # head origin = the haft's top = model origin
	_head = head_node
	_head_type = head.type
	head_turn = float(HEAD_TURN.get(head.type, 0.0))
	_prep(head_node, head)
	_blade_a = head_node.find_child("blade_a", true, false)
	_blade_b = head_node.find_child("blade_b", true, false)
	_model.position.y = GRIP[pool] * (LONG if haft.type == "long" else 1.0) + float(HAND_Y.get(head.type, 0.0))      # the grip sits in the fist
	set_gems(head_node, gem.type if gem != null else "")
	looks = Looks.new()
	_model.add_child(looks)
	looks.dress(head_node, head.type, haft_node, _blade_a, _blade_b, Looks.wanted())


static func head_model(type: String, look: String, part := "") -> Node3D:
	if PartModel.has(part):
		return PartModel.make(part)
	return _scene("head_%s_%s" % [type, look]).instantiate() as Node3D


static func haft_model(pool: String, type: String, look: String, part := "") -> Node3D:
	if PartModel.has(part):
		return PartModel.make(part, pool)
	return piece("hafts_" + pool, "%s_%s" % [type, look])


const PommelModel := preload("res://scripts/World/pommel_model.gd")
const PLAIN_POMMEL := 0.62           # the plain ones are modelled larger than a shaft is thick ...
const PLAIN_TOP := 0.085             # ... with their collar's rim this far above their origin
const POMMEL_OVER := 0.01            # how much of the shaft's end goes into the collar

## The pommel, sitting on the end of this shaft (its own end cap goes in or stays as a ferrule above it).
static func pommel_model(item: Dictionary, haft_node: Node3D) -> Node3D:
	var out := Node3D.new()
	var named := PartModel.make(item.get("part", ""))
	if named != null:
		out.add_child(named)
	else:
		var plain := PommelModel.build(item.type)
		plain.scale = Vector3.ONE * PLAIN_POMMEL
		plain.position.y = -PLAIN_TOP * PLAIN_POMMEL
		out.add_child(plain)
	var end := 0.0
	for mi: MeshInstance3D in _parts(haft_node):
		var x := mi.transform
		var p := mi.get_parent()
		while p != haft_node:
			x = (p as Node3D).transform * x
			p = p.get_parent()
		end = minf(end, (x * mi.mesh.get_aabb()).position.y)
	out.position.y = end + POMMEL_OVER
	return out


## Puts the gem in each of a head's sockets, in the setting its look is made with; "" for empty settings.
static func set_gems(head: Node3D, gem: String) -> void:
	for sock: Node3D in head.find_children("gem_*", "Node3D", true, false):
		for c in sock.get_children():
			sock.remove_child(c)
			c.queue_free()
		var name_ := "%s_%s" % [sock.name.get_slice("_", 1), gem if gem != "" else "empty"]
		var g := piece("gems", name_)
		if g != null:
			sock.add_child(g)
			for mi: MeshInstance3D in _parts(g):
				_filter(mi)            # (no outline: it would swallow a gem this small)


static var _scenes := {}

static func _scene(n: String) -> PackedScene:
	return stocked(DIR + n + ".glb")

## A model of tools/weapon_models/gear, with the materials it shares with the others on it.
static func stocked(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
		_stock(_scenes[path])
	return _scenes[path]


static var _stuff := {}              # material name -> the metal, wood or leather many parts share

## The models only name their common materials ("fine_iron"): put the shared ones of materials.glb on them, and give
## every painted map its mipmaps. Changes the loaded meshes, so once per file.
static func _stock(scene: PackedScene) -> void:
	var s := scene.instantiate()
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if mat.albedo_texture == null:
				if _stuff.is_empty():
					var stock := (load(DIR + "materials.glb") as PackedScene).instantiate()
					for m: MeshInstance3D in stock.find_children("*", "MeshInstance3D", true, false):
						_stuff[m.mesh.surface_get_material(0).resource_name] = _soften(m.mesh.surface_get_material(0))
					stock.free()
				if _stuff.has(mat.resource_name):
					mi.mesh.surface_set_material(i, _stuff[mat.resource_name])
			else:
				_soften(mat)
	s.free()


static func _soften(mat: StandardMaterial3D) -> StandardMaterial3D:
	for slot in [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_NORMAL, BaseMaterial3D.TEXTURE_METALLIC, BaseMaterial3D.TEXTURE_ROUGHNESS]:
		mat.set_texture(slot, EnemyModel._mipped(mat.get_texture(slot)))
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


static var _pieces := {}             # file -> {node name: its mesh}

## One node of a file that holds many.
static func piece(file: String, n: String) -> Node3D:
	if not _pieces.has(file):
		var s := _scene(file).instantiate()
		_pieces[file] = {}
		for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
			_pieces[file][String(mi.name)] = mi.mesh
		s.free()
	if not _pieces[file].has(n):
		return null
	var out := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = _pieces[file][n]
	out.add_child(mi)
	return out


## A Flawless hit: opal runs over the head and fades in FLASH s.
const FLAWLESS := preload("res://shaders/weapon/flawless.gdshader")
const FLASH := 0.45
var _flash: ShaderMaterial
var _flash_tw: Tween
func flash(k: float) -> void:
	if _head == null or not is_inside_tree():
		return
	if _flash == null:
		_flash = ShaderMaterial.new()
		_flash.shader = FLAWLESS
		_flash.render_priority = 1
	var worn: Array[Material] = []
	for mi: MeshInstance3D in _parts(_head):
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			worn.append(mat)
			mat.next_pass = _flash
	if _flash_tw:
		_flash_tw.kill()
	_flash_tw = create_tween()
	_flash_tw.tween_method(func(v: float): _flash.set_shader_parameter("k", v), k, 0.0, FLASH).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	_flash_tw.tween_callback(func():
		for m in worn:
			m.next_pass = null)


static func _parts(n: Node) -> Array:
	return n.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.name != Outline.NODE_NAME)


## Its materials become its own; rusted items look it.
static func _prep(n: Node, item: Dictionary) -> void:
	for mi: MeshInstance3D in _parts(n):
		_filter(mi, ItemDB.RUST_TINT if item.get("rusted", false) else Color.WHITE)
		mi.set_meta("weapon_part", true)      # (WeaponLooks: not the outline or a gem)
	Outline.apply(n, ["*"])           # held gear gets the game's one outline too


## Finely painted (_soften): filtered, unlike the game's pixel art.
static func _filter(mi: MeshInstance3D, tint := Color.WHITE) -> void:
	for i in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(i).resource_name.begins_with("fx_"):      # (its own shader: PartModel)
			continue
		var own := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if own == null:                                       # (a plain pommel: the flasks' painted shader)
			continue
		var mat := own.duplicate() as StandardMaterial3D
		mat.albedo_color *= tint
		mi.set_surface_override_material(i, mat)


## screen_px: where the grip is, in this viewport's pixels. roll: screen-plane
## rotation (rad, counter-clockwise). facing: 1 = as rested, -1 = turned round
## (through 0 it shows the blade edge-on, the wrist turning). swing_deg: how far the
## swing has carried the weapon from rest (negative = through the strike).
## x3 (3D swing paths): x = lean (deg) used with weight `mix` over the automatic one,
## y = extra twist about the haft (deg), z = depth (x DEPTH: the grip stays on the same screen
## spot, but the model comes closer or goes further, so perspective sizes it).
func pose(screen_px: Vector2, roll: float, sc: float, facing: float, swing_deg: float,
		x3: Vector3 = Vector3(0.0, 0.0, 1.0), mix: float = 0.0) -> void:
	if not cam:
		return
	pivot.position = cam.project_position(screen_px, DEPTH * clampf(x3.z, 0.4, 2.5))
	var turn := deg_to_rad(BASE_TURN + head_turn + x3.y) + acos(clampf(facing, -1.0, 1.0))
	var auto := clampf(BASE_TILT - swing_deg * SWING_TILT, TILT_RANGE.x, TILT_RANGE.y)
	var tilt := deg_to_rad(lerpf(auto, clampf(x3.x, -70.0, 85.0), mix))
	pivot.basis = (Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, -tilt) * Basis(Vector3.UP, turn)).scaled(Vector3.ONE * sc * SIZE)


## Where the weapon strikes, in the pivot's own frame (metres along its unscaled axes): the middle
## of the edge, or the front spike's tip on the pick. Authored 3D swings hit where this point goes.
## point: STRIKE_BACK = the back of the head (the pick's back spike, for a backhand), STRIKE_TOP = the
## spike on top of the head (the pick's, for a stab).
func strike_local(point: int = STRIKE_EDGE) -> Vector3:
	if not (_blade_a and _blade_b and pivot):
		return Vector3(0, 0.4, 0)
	var inv := pivot.global_transform.affine_inverse()
	var s := pivot.basis.get_scale().x
	if point == STRIKE_TOP and _head and TOP_SPIKE.has(_head_type):
		return inv * (_head.global_transform * (TOP_SPIKE[_head_type] as Vector3)) * s
	var a := inv * _blade_a.global_position * s
	var b := inv * _blade_b.global_position * s
	if head_turn != 0.0:
		return a if point == STRIKE_BACK else b
	return (a + b) * 0.5


## The cutting edge's two ends on screen (this viewport's pixels), for the swing trail.
func blade_screen() -> Array:
	if not (_blade_a and _blade_b and cam):
		return []
	return [cam.unproject_position(_blade_a.global_position), cam.unproject_position(_blade_b.global_position)]
