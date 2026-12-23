class_name OpalPillar
extends StaticBody3D
## A great six-sided crystal the Opalbuster boss tears up out of the floor with his fists (OpalBoss.grow). It is everything in that fight (Drayton, Dec 22
## 2026: "jump, dash, and a couple of wall jumps on crystal walls that he throws", then of the walls "i'd prefer if they were big
## crystal pillars instead"):
##   - six faces to kick off while the floor is live (AbLiveFloor); two of them stand GAP apart, face to face
##   - what stops his charge (AbPillarCharge smashes it)
##   - a gun, when he claps: it fires a beam at you, once (PillarBeam)
## It takes KICKS kicks and then breaks: it cracks open and glows after the first. So each climb costs you crystals he could have
## run into.
## Looks (Drayton, Dec 22 2026: "can we do a visual pass on the pillars and their attacks too?"): dark amethyst you can see into,
## his own crystal's (shaders/enemy/opal_pillar.gdshader), in floor he has broken open. A shot is light climbing inside it to the
## height it will leave at while shards circle in to that height. It breaks into the pieces it is made of (OpalBreak).
## Solid on the level's layer, too tall to climb. A face looks along its own +Z. It stands until it is broken.

const MODEL := preload("res://assets/models/fx/opal_pillar.glb")       # tools/models/opal_pillar.py
const SHADER := preload("res://shaders/enemy/opal_pillar.gdshader")
const RADIUS := 1.25             # to a corner
const FLAT := 1.0825             # to a face
const HEIGHT := 5.6
const GAP := 3.8                 # between the faces of a pair: one kick crosses it
const APART := GAP + 2.0 * FLAT  # ... and between their middles
const SETTLE := 0.3              # s it rocks after it lands
const SLABS := 9                 # of the floor, heaved up round its foot
const SHARDS := 9                # circling in to where a shot will leave
const WIDE := 2.3                # m from its middle they start
const MAX_EACH := 2               # (Drayton, Dec 23 2026: "too many crystals". With four, most of the island was crystal)
const KICKS := 2
const GROW := 0.2                 # s it takes to shoot up
const COLOR := Color(0.72, 0.45, 1.0)
const STONE := Color(0.5, 0.42, 0.5)
const BAND := {SentryEyes.Kind.HIGH: 0.17, SentryEyes.Kind.MID: DashVeil.TALL * 0.5, SentryEyes.Kind.LOW: 0.36}      # m each way that light up

var maker: Node = null
var ring := 0.0                  # how far its beam has charged (PillarBeam)
var ring_kind := 0               # ... and at which height it will leave (EyeBeam.Y)
var ring_color := COLOR
var _t := 0.0
var _gone := false
var _kicks := 0
var _worn := 0.0                 # how broken it looks
var _art: Node3D
var _mat: ShaderMaterial
var _slabs: Array = []           # [node, transform it ends at]
var _shards: MultiMesh           # closing on it: they touch it = it fires
var _cracks: ShaderMaterial      # in the floor round it
var _light: OmniLight3D


static func all_of(by: Node) -> Array[OpalPillar]:
	var out: Array[OpalPillar] = []
	for n in by.get_tree().get_nodes_in_group("OpalPillar"):
		if n is OpalPillar and n.maker == by and not n._gone:
			out.append(n)
	return out


## One of its six faces looks at `o`: a kick off it takes you there.
func faces(o: OpalPillar) -> bool:
	var to := o.global_position - global_position
	return absf(wrapf(atan2(to.x, to.z) - rotation.y, -PI / 6.0, PI / 6.0)) < 0.2


static func plant(parent: Node, at: Vector3, yaw: float, by: Node) -> OpalPillar:
	var mine := all_of(by)
	while mine.size() >= MAX_EACH:
		(mine.pop_front() as OpalPillar).shatter(Vector3.ZERO)
	var c := OpalPillar.new()
	c.maker = by
	parent.add_child(c)
	c.global_position = at
	c.rotation.y = yaw
	c._sprout()
	return c


func _ready() -> void:
	add_to_group("OpalPillar")
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for i in 6:
		var a := (i + 0.5) * TAU / 6.0
		for y: float in [0.0, HEIGHT]:
			points.append(Vector3(sin(a) * RADIUS, y, cos(a) * RADIUS))
	hull.points = points
	shape.shape = hull
	add_child(shape)
	_art = Node3D.new()
	add_child(_art)
	_mat = crystal()
	var body := whole(_mat)
	body.rotation.y = randi() % 6 * TAU / 6.0
	_art.add_child(body)
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.light_energy = 0.9
	_light.omni_range = 5.5
	_light.light_specular = 0.0
	_light.position.y = 1.2
	add_child(_light)
	_break_floor()
	_shards = MultiMesh.new()
	_shards.transform_format = MultiMesh.TRANSFORM_3D
	_shards.mesh = GeodeRing.meshes_of(GeodeRing.PIECES)["Shard"]
	_shards.instance_count = SHARDS
	_shards.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _shards
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 5, 6))
	add_child(mi)


## Slabs of the pit's floor pushed over round its foot (low, or they hide the low shot's light), and the cracks between them.
func _break_floor() -> void:
	var meshes := GeodeRing.meshes_of(GeodeRing.PIECES)
	for i in SLABS:
		var a := (i + randf_range(-0.25, 0.25)) / SLABS * TAU
		var out := Vector3(sin(a), 0, cos(a))
		var m := MeshInstance3D.new()
		m.mesh = meshes[["SlabA", "SlabB", "SlabC"][i % 3]]
		var size := randf_range(0.4, 0.7)
		var b := Basis(Vector3.UP.cross(out), randf_range(0.95, 1.3)) * Basis(Vector3.UP, a + randf_range(-0.4, 0.4))
		add_child(m)
		_slabs.append([m, Transform3D(b.scaled_local(Vector3.ONE * size), out * (RADIUS * 0.9) + Vector3.DOWN * 0.06)])
	_cracks = floor_cracks(self, 3.0)


## A patch of glowing cracks on the floor under `parent`, `radius` m wide each way.
static func floor_cracks(parent: Node3D, radius: float) -> ShaderMaterial:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.0 * radius
	var mat := GeodeRing._shader(GeodeRing.CRACKS)
	mat.set_shader_parameter("power", 0.0)
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.position.y = 0.04
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mat


static func crystal() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	return m


## This mesh in that crystal, its outline kept.
static func dressed(mesh: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.set_surface_override_material(0, mat)
	return mi


## A whole one, standing on its origin.
static func whole(mat: ShaderMaterial) -> MeshInstance3D:
	return dressed(GeodeRing.meshes_of(MODEL)["PillarA" if randf() < 0.5 else "PillarB"], mat)


static var _chunks: Array = []

## What it breaks into: [mesh, where it stood].
static func chunks() -> Array:
	if _chunks.is_empty():
		var meshes := GeodeRing.meshes_of(MODEL)
		var inst := MODEL.instantiate()
		for n in inst.find_children("Chunk*", "MeshInstance3D", true, false):
			_chunks.append([meshes[String(n.name)], (n as Node3D).position - Vector3(0, 0, 4.5)])
		inst.free()
	return _chunks


## You kicked off it (Player's wall jump).
func kicked(at: Vector3) -> void:
	_kicks += 1
	FX.debris(get_parent(), at, COLOR, 10, 3.5, 0.13, -10.0, 0.6)
	FX.burst(get_parent(), at, PillarBeam.PINK, 8, 4.0, 0.11)
	if _kicks < KICKS:
		Sfx.play_at("opal_pillar", at, -4.0, 1.5)
		return
	shatter.call_deferred((global_position - at).slide(Vector3.UP).normalized() * 0.5)


## It has just come up.
func _sprout() -> void:
	for i in 5:
		var a := i * TAU / 5.0
		var at := global_position + Vector3(cos(a), 0, sin(a)) * (RADIUS + 0.2)
		FX.debris(get_parent(), at + Vector3.UP * 0.2, STONE, 9, 4.5, 0.17, -10.0, 0.6)
		FX.burst(get_parent(), at + Vector3.UP * 0.3, PillarBeam.PINK, 5, 5.0, 0.12)
	FX.dust_ring(get_parent(), global_position, 2.2)
	FX.puffs(get_parent(), global_position + Vector3.UP * 0.4, STONE, 10, 3.0, 0.4)
	Sfx.play_at("opal_pillar", global_position + Vector3.UP, 2.0, 0.7)


func _process(delta: float) -> void:
	if _gone:
		return
	_t += delta
	var down := clampf(_t / SETTLE, 0.0, 1.0)
	var tall := 1.0 - pow(1.0 - clampf(_t / GROW, 0.0, 1.0), 3.0)              # it shoots up out of the floor, a little too far
	_art.position.y = -HEIGHT * (1.0 - tall) + 0.25 * sin(down * PI) * (1.0 - down)
	_art.rotation.x = 0.035 * sin(down * 16.0) * (1.0 - down)
	_art.position.x = sin(_t * 90.0) * 0.014 * ring
	if down < 1.0 or _slabs:
		var up := 1.0 - pow(1.0 - clampf(_t / 0.12, 0.0, 1.0), 2.0)
		for s: Array in _slabs:
			var to: Transform3D = s[1]
			(s[0] as Node3D).transform = Transform3D(to.basis, to.origin + Vector3.DOWN * 0.7 * (1.0 - up))
		if down >= 1.0:
			_slabs = []
	var fresh := maxf(1.0 - _t / 1.3, 0.0)                                     # still hot from below
	_worn = move_toward(_worn, float(_kicks) / KICKS, delta * 5.0)
	var ache := _worn * (0.75 + 0.25 * sin(_t * 9.0))
	_mat.set_shader_parameter("heat", maxf(fresh * fresh * 0.8, ache * 0.9))
	_mat.set_shader_parameter("worn", _worn)
	_mat.set_shader_parameter("charge", ring)
	_mat.set_shader_parameter("band", _shot_y())
	_mat.set_shader_parameter("tall", float(BAND[ring_kind]))
	_cracks.set_shader_parameter("r", 1.3 + 1.3 * maxf(minf(_t / 0.3, 1.0) * float(fresh > 0.0), ring))
	_cracks.set_shader_parameter("power", clampf(maxf(maxf(fresh, ring * 0.9), ache), 0.0, 1.0))
	_light.light_energy = 0.9 + 4.0 * maxf(maxf(ring * ring, fresh * fresh), ache * 0.4)
	_light.light_color = COLOR.lerp(ring_color, maxf(ring, fresh))
	_light.position.y = lerpf(1.2, _shot_y(), minf(ring * 2.0, 1.0))
	_circle()


func _shot_y() -> float:
	return DashVeil.TALL * 0.5 if ring_kind == SentryEyes.Kind.MID else float(EyeBeam.Y[ring_kind])


## The shards: out of the floor, up to the height of the shot and in, whirling faster as they close. Floor to over your head for
## the curtain.
func _circle() -> void:
	if ring < 0.03 or ring >= 1.0:                             # (they have gone in)
		_shards.visible_instance_count = 0
		return
	var curtain := ring_kind == SentryEyes.Kind.MID
	var wide := lerpf(WIDE, FLAT + 0.12, ring * ring)
	var rise := smoothstep(0.0, 0.35, ring)
	_shards.visible_instance_count = SHARDS
	var y := lerpf(0.1, _shot_y(), rise)
	var size := Vector3.ONE * lerpf(0.5, 0.95, rise)
	if curtain:                                                # upright, as tall as what it throws
		size = Vector3(lerpf(0.5, 3.4, rise), 0.8, 0.8)
	for i in SHARDS:
		var a := i * TAU / SHARDS + 2.2 * ring + 4.0 * ring * ring
		var out := Vector3(sin(a), 0, cos(a))
		var side := Vector3.UP.cross(out)
		var b := Basis(Vector3.UP, side, Vector3.UP.cross(side)) if curtain else Basis(-out, Vector3.UP, (-out).cross(Vector3.UP))      # its long side is x
		_shards.set_instance_transform(i, Transform3D(b.scaled_local(size), out * wide + Vector3.UP * y))


## Smashed by the charge (`dir`: the way he runs, the pieces fly on with him), or broken up quietly (ZERO).
func shatter(dir: Vector3) -> void:
	if _gone:
		return
	_gone = true
	collision_layer = 0
	remove_from_group("OpalPillar")
	var hard := dir != Vector3.ZERO
	OpalBreak.of(self, dir)
	for y: float in [0.6, 1.8, 3.0, 4.2]:
		var at := global_position + Vector3.UP * y + dir * 0.5
		FX.debris(get_parent(), at, COLOR, 14 if hard else 6, 7.0 if hard else 2.5, 0.16, -10.0, 0.8)
		if hard:
			FX.burst(get_parent(), at, PillarBeam.PINK, 12, 8.0, 0.14)
	FX.puffs(get_parent(), global_position + Vector3.UP * 0.4, STONE, 14 if hard else 6, 2.4, 0.35)
	Sfx.play_at("opal_crash" if hard else "opal_pillar", global_position + Vector3.UP * 1.5, 1.0 if hard else -5.0, 0.9)
	queue_free()
