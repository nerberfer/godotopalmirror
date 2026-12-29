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
## Models are modular, built by tools/weapon_models: a head (origin where it meets the
## haft, markers gem_socket / blade_a / blade_b) and a haft (origin at its head_socket,
## marker grip). Any head fits any haft.

const DIR := "res://assets/models/weapons/"
const HEADS := {"hatchet": "head_hatchet.glb", "pick": "head_pick.glb", "maul": "head_maul.glb",
	"spear": "head_spear.glb", "sickle": "head_sickle.glb"}
## Shaft pools: heads in a pool share the same look of shaft (and its length).
## Short: hatchet + war pick. Long: maul + spear. The sickle has its own (a short grip).
const POOL := {"hatchet": "short", "pick": "short", "maul": "long", "spear": "long", "sickle": "sickle"}
## Each pool's stand-in shaft. A haft type gets its own look once haft_<pool>_<type>.glb
## exists; until then the stand-in is tinted (bone, iron, crystal) or stretched (long).
const POOL_HAFT := {"short": "haft_wood.glb", "long": "haft_long.glb", "sickle": "haft_sickle.glb"}
const HAFT_TINT := {"bone": Color(1.45, 1.38, 1.2), "iron": Color(0.62, 0.64, 0.7), "crystal": Color(0.7, 1.05, 1.3)}
const HAFT_STRETCH := {"long": 1.25}
## Per pool: length of its shaft model. The long pool (mace, spear) read as two-handed
## (Drayton, Dec 24 2026), so it is cut down to a one-handed length.
const POOL_LEN := {"long": 0.8}
## Per head: a further cut to its shaft's length (the mace a touch shorter than the spear).
const HEAD_LEN := {"maul": 0.625}   # x POOL_LEN 0.8 = half its model's length


## How long a head's shaft is drawn, before the haft type's own stretch.
static func shaft_len(head_type: String) -> float:
	return POOL_LEN.get(POOL.get(head_type, "short"), 1.0) * HEAD_LEN.get(head_type, 1.0)
## Per head: scale of the head model (x: blade width, y: length, z: thickness). The sickle's
## crescent read as a thin wire, so it is widened and thickened here (the model is unchanged).
const HEAD_SCALE := {"sickle": Vector3(1.45, 1.0, 2.4)}
## Per head: extra turn about the haft (deg), on top of BASE_TURN. The war pick's spike pointed
## straight across the screen; turned, it points more forward into the scene.
const HEAD_TURN := {"pick": -80.0}
const TOP_SPIKE := {"pick": Vector3(0, 0.178, 0)}   # the spike on top of the head (head model space)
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
	return HEADS.has(head_type)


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
func assemble(head: Dictionary, haft: Dictionary, gem) -> void:
	if _model:
		_model.queue_free()
	_model = Node3D.new()
	pivot.add_child(_model)
	var htype: String = haft.type
	var pool: String = POOL.get(head.type, "short")
	var own := DIR + "haft_%s_%s.glb" % [pool, htype]
	var has_own := ResourceLoader.exists(own)
	var haft_node: Node3D = (load(own if has_own else DIR + POOL_HAFT[pool]) as PackedScene).instantiate()
	_model.add_child(haft_node)
	var stretch: float = (1.0 if has_own else HAFT_STRETCH.get(htype, 1.0)) * shaft_len(head.type)
	haft_node.scale = Vector3(1, stretch, 1)
	_prep(haft_node, Color.WHITE if has_own else HAFT_TINT.get(htype, Color.WHITE), haft)
	var head_node: Node3D = (load(DIR + HEADS[head.type]) as PackedScene).instantiate()
	_model.add_child(head_node)       # head origin = haft's head_socket = model origin
	_head = head_node
	_head_type = head.type
	head_node.scale = HEAD_SCALE.get(head.type, Vector3.ONE)
	head_turn = float(HEAD_TURN.get(head.type, 0.0))
	_prep(head_node, Color.WHITE, head)
	if head.type == "sickle":
		_sickle_collar(head_node.scale)
	_blade_a = head_node.find_child("blade_a*", true, false)   # (the sickle's are blade_a_001)
	_blade_b = head_node.find_child("blade_b*", true, false)
	var grip: Node3D = haft_node.find_child("grip", true, false)
	var gp := Vector3(0, -0.36, 0) if grip == null else grip.position * stretch
	_model.position = -gp             # the grip sits on the pivot
	if gem != null:
		var sock: Node3D = head_node.find_child("gem_socket", true, false)
		if sock:
			for side in [1.0, -1.0]:  # set into both faces of the eye
				var g := MeshInstance3D.new()
				var m := SphereMesh.new()
				m.radius = 0.011
				m.height = 0.016
				m.radial_segments = 6
				m.rings = 2
				var mat := StandardMaterial3D.new()
				var c: Color = ItemDB.GEMS[gem.type].color
				mat.albedo_color = c
				mat.emission_enabled = true
				mat.emission = c
				mat.emission_energy_multiplier = 0.6
				m.material = mat
				g.mesh = m
				g.position = Vector3(sock.position.x, sock.position.y, sock.position.z * side)
				g.scale = Vector3.ONE / head_node.scale     # keep the gem round
				head_node.add_child(g)
	looks = Looks.new()
	_model.add_child(looks)
	looks.dress(head_node, head.type, haft_node, _blade_a, _blade_b, Looks.wanted())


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
	for mi: MeshInstance3D in _head.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("weapon_part") and mi.material_override:
			worn.append(mi.material_override)
			mi.material_override.next_pass = _flash
	if _flash_tw:
		_flash_tw.kill()
	_flash_tw = create_tween()
	_flash_tw.tween_method(func(v: float): _flash.set_shader_parameter("k", v), k, 0.0, FLASH).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	_flash_tw.tween_callback(func():
		for m in worn:
			m.next_pass = null)


## The sickle blade's mesh starts ~2.7 cm above the haft, off to one side of it: an iron
## collar round the top of the grip and a flat tang up to the blade close the gap.
func _sickle_collar(head_scale: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.29, 0.28)
	mat.metallic = 0.6
	mat.roughness = 0.55
	var collar := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0125
	cyl.bottom_radius = 0.0135
	cyl.height = 0.026
	cyl.radial_segments = 8
	cyl.rings = 1
	cyl.material = mat
	collar.mesh = cyl
	collar.position = Vector3(0, 0.004, 0)
	_model.add_child(collar)
	var tang := MeshInstance3D.new()
	var box := BoxMesh.new()
	var x0 := -0.0216 * head_scale.x            # the blade root's spine side ...
	var x1 := 0.002                             # ... to its edge side (on the haft's axis)
	box.size = Vector3(x1 - x0, 0.036, 0.004 * head_scale.z)
	box.material = mat
	tang.mesh = box
	tang.position = Vector3((x0 + x1) * 0.5, 0.016, 0)
	_model.add_child(tang)


## Crisp texels, optional tint, rusted items look it.
func _prep(n: Node, tint: Color, item: Dictionary) -> void:
	if item.get("rusted", false):
		tint *= ItemDB.RUST_TINT
	Outline.apply(n, ["*"])           # held gear gets the game's one outline too
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var src := mi.mesh.surface_get_material(0)      # each part is one surface
		if src is StandardMaterial3D:
			var mat := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mat.albedo_color = mat.albedo_color * tint
			mi.material_override = mat
			mi.set_meta("weapon_part", true)      # (WeaponLooks: not the outline or a gem)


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
