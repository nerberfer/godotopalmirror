class_name OpalPillar
extends StaticBody3D
## A great six-sided crystal, thrown up by the Opalbuster boss (AbPillarThrow). It is everything in that fight (Drayton, Dec 22
## 2026: "jump, dash, and a couple of wall jumps on crystal walls that he throws", then of the walls "i'd prefer if they were big
## crystal pillars instead"):
##   - six faces to kick off while the floor is live (AbLiveFloor); two of them stand GAP apart, face to face
##   - what stops his charge (AbPillarCharge smashes it)
##   - a gun: left standing, it fires a beam at you again and again (PillarBeam)
## Solid on the level's layer, too tall to climb. A face looks along its own +Z. It stands until it is broken.

const MODEL := preload("res://assets/models/fx/opal_pillar.glb")       # tools/models/opal_pillar.py
const RADIUS := 1.25             # to a corner
const FLAT := 1.0825             # to a face
const HEIGHT := 5.6
const GAP := 3.8                 # between the faces of a pair: one kick crosses it
const APART := GAP + 2.0 * FLAT  # ... and between their middles
const RISE := 0.22
const MAX_EACH := 5
const COLOR := Color(0.72, 0.45, 1.0)
const STONE := Color(0.5, 0.42, 0.5)

var maker: Node = null
var ring := 0.0                  # how far its beam has charged (PillarBeam)
var ring_kind := 0               # ... and at which height it will leave (EyeBeam.Y)
var ring_color := COLOR
var _t := 0.0
var _gone := false
var _art: Node3D
var _mats: Array[StandardMaterial3D] = []
var _glow: Array[float] = []
var _band: MeshInstance3D        # lit on the crystal where the beam will leave
var _closing: MeshInstance3D     # a hoop at the same height that closes on it: shut = it fires
var _band_mat: StandardMaterial3D
var _light: OmniLight3D


static func all_of(by: Node) -> Array[OpalPillar]:
	var out: Array[OpalPillar] = []
	for n in by.get_tree().get_nodes_in_group("OpalPillar"):
		if n is OpalPillar and n.maker == by and not n._gone:
			out.append(n)
	return out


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
	var crystal := (GeodeRing.meshes_of(MODEL).values().pick_random() as Mesh)
	var mi := MeshInstance3D.new()
	mi.mesh = crystal
	mi.rotation.y = randi() % 6 * TAU / 6.0
	for i in crystal.get_surface_count():            # its own copy of the crystal, to brighten as it charges
		var m := crystal.surface_get_material(i) as StandardMaterial3D
		if m and m.emission_enabled:
			var own := m.duplicate() as StandardMaterial3D
			mi.set_surface_override_material(i, own)
			_mats.append(own)
			_glow.append(own.emission_energy_multiplier)
	_art.add_child(mi)
	_band_mat = StandardMaterial3D.new()
	_band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_band_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_band_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_band_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_band = _hoop()
	_closing = _hoop()
	_light = OmniLight3D.new()
	_light.light_color = Color(0.75, 0.45, 1.0)
	_light.light_energy = 0.9
	_light.omni_range = 5.5
	_light.light_specular = 0.0
	_light.position.y = HEIGHT * 0.5
	_art.add_child(_light)
	_art.position.y = -HEIGHT


## A hexagon round it, 1 m tall before scaling, open at both ends.
func _hoop() -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = RADIUS + 0.06
	c.bottom_radius = RADIUS + 0.06
	c.height = 1.0
	c.radial_segments = 6
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	c.material = _band_mat
	var m := MeshInstance3D.new()
	m.mesh = c
	m.rotation.y = TAU / 12.0
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	add_child(m)
	return m


func _sprout() -> void:
	for i in 3:
		var a := i * TAU / 3.0
		var at := global_position + Vector3(cos(a), 0, sin(a)) * RADIUS
		FX.debris(get_parent(), at + Vector3.UP * 0.2, STONE, 8, 3.5, 0.16, -10.0, 0.5)
		FX.debris(get_parent(), at + Vector3.UP * 0.5, COLOR, 6, 3.0, 0.11, -10.0, 0.45)
	FX.dust_ring(get_parent(), global_position, 1.5)
	Sfx.play_at("opal_pillar", global_position + Vector3.UP, 2.0, 0.7)


func _process(delta: float) -> void:
	if _gone:
		return
	_t += delta
	_art.position.y = -HEIGHT * pow(1.0 - clampf(_t / RISE, 0.0, 1.0), 3.0)
	for i in _mats.size():
		_mats[i].emission_energy_multiplier = _glow[i] * (1.0 + (1.6 if ring_kind == SentryEyes.Kind.MID else 0.5) * ring)
	_art.position.x = sin(_t * 90.0) * 0.014 * ring
	_light.light_energy = 0.9 + 4.0 * ring * ring
	_light.light_color = Color(0.75, 0.45, 1.0).lerp(ring_color, ring)
	_band.visible = ring > 0.02
	_closing.visible = _band.visible
	if _band.visible:
		var curtain := ring_kind == SentryEyes.Kind.MID            # floor to over your head, like the curtain it throws
		var y := DashVeil.TALL * 0.5 if curtain else float(EyeBeam.Y[ring_kind])
		_band.position.y = y
		var out := 1.3 if ring_kind == SentryEyes.Kind.LOW else 1.0      # (round the small crystals at its foot)
		_band.scale = Vector3(out, DashVeil.TALL if curtain else 0.34, out)
		_closing.position.y = y
		var wide := lerpf(2.1, out, clampf(ring, 0.0, 1.0))
		_closing.scale = Vector3(wide, DashVeil.TALL if curtain else 0.16, wide)
		if curtain:
			_band_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_band_mat.albedo_color = Color(ring_color * (0.18 + 0.3 * ring), 1.0)
		else:                                                      # a solid white-hot band: nothing else on it is that bright
			_band_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			_band_mat.albedo_color = Color(ring_color.lerp(Color(1.0, 0.95, 1.0), 0.3 + 0.7 * ring), 0.55 + 0.45 * ring)


## Smashed by the charge (`dir`: the way he runs, the pieces fly on with him), or broken up quietly (ZERO).
func shatter(dir: Vector3) -> void:
	if _gone:
		return
	_gone = true
	collision_layer = 0
	remove_from_group("OpalPillar")
	var hard := dir != Vector3.ZERO
	for y: float in [0.6, 1.8, 3.0, 4.2, 5.2]:
		var at := global_position + Vector3.UP * y + dir * 0.5
		FX.debris(get_parent(), at, COLOR, 16 if hard else 7, 7.0 if hard else 2.5, 0.22, -10.0, 0.8)
		if hard and y < 4.0:
			FX.burst(get_parent(), at, COLOR, 10, 6.0, 0.14)
	if hard:
		FX.puffs(get_parent(), global_position + Vector3.UP * 0.4, STONE, 14, 2.4)
	Sfx.play_at("opal_crash" if hard else "opal_pillar", global_position + Vector3.UP * 1.5, 1.0 if hard else -5.0, 0.9)
	queue_free()
