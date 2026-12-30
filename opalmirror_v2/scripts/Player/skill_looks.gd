extends Node
## What the skill tree's skills look like while they are ready or running, on your hands, weapon, shield and staff
## (Drayton, Dec 23 2026: "visual indicators for all of the skill tree effects that would make sense", so runs look
## different from each other). PlayerSkills.showing() says what is on; this draws it in the weapon's own 3D world
## (Weapon3D) and puts nothing there while nothing is on. The weapon's status looks are WeaponLooks'. notes/weapons.md.
## The viewmodel makes one. No class_name on purpose (preload it).

const WORN := preload("res://shaders/skills/worn.gdshader")
const GHOST := preload("res://shaders/skills/ghost_blade.gdshader")
const RUSH := preload("res://shaders/skills/rush.gdshader")
const Looks := preload("res://scripts/Player/weapon_looks.gd")
enum { ARM, HEAD, HAFT, SHIELD, STAFF }
const ON := {                      # which skills each part can wear (worn.gdshader's uniforms)
	ARM: ["current", "frenzy", "grit", "hearth"],
	HEAD: ["edge", "riptide", "polish", "spellblade"],
	HAFT: ["riptide", "polish", "spellblade"],
	SHIELD: ["aegis", "bastion", "iron"],
	STAFF: ["charge"],
}
const EASE_IN := 9.0
const EASE_OUT := 4.0
const STUDS := 7                   # Lucky Seven
const TEETH := 12                  # Trophy Hunter: at most this many hang there
const GHOST_FADE := Color(1.5, 2.6, 3.0, 0.40)     # Ghost Step: your hands and weapon
const REMEMBER := 0.8              # s of the weapon's way kept for its ghosts
const RUSH_LAG := 0.05             # Blade Rush: how far each ghost trails the one before (s)
const C_OPAL := Vector3(0.55, 0.90, 1.0)
const C_GOLD := Color(1.0, 0.84, 0.4)
const C_BONE := Color(0.86, 0.80, 0.66)

static var force := {}             # QA: shown whatever the player's skills say

var view: Viewmodel
var now := {}                      # skill -> strength showing (0..1)
var _want := {}
var _mats := {}                    # part -> its material
var _worn := {}                    # part -> is it on the meshes
var _model: Node3D                 # the weapon these were put on
var _lit := {}
var _studs: Array = []
var _teeth: Array = []
var _hang := Vector3.DOWN          # the way they swing
var _hang_v := Vector3.ZERO
var _winds: Array = []             # Sky Dancer
var _past: Array = []              # [time, the weapon's transform, the pivot's]
var _t := 0.0
var _echoes: Array = []            # Afterimage: [when it starts, how far behind it follows, how long it shows]
var _ghosts: Array = []            # [the copy, its material]
var _rush: ColorRect


func _ready() -> void:
	for part in ON:
		_mats[part] = ShaderMaterial.new()
		_mats[part].shader = WORN
		_mats[part].render_priority = 40          # over the statuses' coat (WeaponLooks)
		_mats[part].set_shader_parameter("part", part)
		_worn[part] = []
	var pink := EnemyStatus.C_SIPHON
	_mats[ARM].set_shader_parameter("siphon_color", Vector3(pink.r, pink.g, pink.b))
	_rush = ColorRect.new()
	_rush.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rush.visible = false
	var m := ShaderMaterial.new()
	m.shader = RUSH
	_rush.material = m
	view.add_child(_rush)
	view.move_child(_rush, 0)


## After the viewmodel has posed everything.
func step(delta: float, player: Player) -> void:
	_t += delta
	_want = player.skill_fx.showing() if player != null and player.skill_fx != null else {}
	_want.merge(force, true)
	for id: String in _want:
		now[id] = now.get(id, 0.0)
	for id: String in now.keys():
		var to: float = _want.get(id, 0.0)
		now[id] = move_toward(now[id], to, delta * (EASE_IN if to > now[id] else EASE_OUT))
		if now[id] <= 0.0 and to <= 0.0:
			now.erase(id)
	var w := view._w3d
	if w._model == null:
		return
	if w._model != _model:                     # built again (new gear, a combo over)
		_model = w._model
		_ghosts.clear()
		_studs.clear()
		_teeth.clear()
		_winds.clear()
	_wear(player)
	_studs_step(player)
	_teeth_step(delta)
	_winds_step()
	_ghost_step(player)
	_rush_step()
	if w.looks:
		w.looks.set_white(now.get("white", 0.0))
	if view._off:
		if is_instance_valid(view._off.looks):
			view._off.looks.set_white(now.get("white", 0.0))
		view._off.staff_charge = now.get("charge", 0.0)


## The whole view model's tint: half gone while nothing can hurt you.
func fade() -> Color:
	return Color.WHITE.lerp(GHOST_FADE, now.get("ghost", 0.0))


# ---------------- worn on the parts ----------------

func _wear(player: Player) -> void:
	for part: int in ON:
		var mat: ShaderMaterial = _mats[part]
		var on := false
		for id: String in ON[part]:
			var k: float = now.get(id, 0.0)
			on = on or k > 0.0
			if k != _lit.get([part, id], 0.0):
				_lit[[part, id]] = k
				mat.set_shader_parameter(id, k)
		var meshes: Array = _meshes(part) if on else []
		for mi in _worn[part]:
			if is_instance_valid(mi) and not mi in meshes:
				mi.material_overlay = null
		for mi: MeshInstance3D in meshes:
			mi.material_overlay = mat
		_worn[part] = meshes
	if now.has("spellblade") and player:
		var c: Color = player.skill_fx.blade_color
		for part in [HEAD, HAFT]:
			_mats[part].set_shader_parameter("spell_color", Vector3(c.r, c.g, c.b))
	if now.has("charge"):
		var c := view._spell_c
		_mats[STAFF].set_shader_parameter("spell_color", Vector3(c.r, c.g, c.b))
	if now.has("edge"):
		_edge()


func _meshes(part: int) -> Array:
	var from: Array = []
	var off := view._off
	match part:
		HEAD:
			return _parts(view._w3d._head)
		HAFT:
			return _parts(_model).filter(func(m): return not view._w3d._head.is_ancestor_of(m))
		ARM:
			if off:
				from = [off._hand_r, off._arm_root]
				for held in [off._shield_parts, off._staff_model]:
					if held:
						from += held.get_children().filter(func(n): return n.find_child("Fist", true, false) != null)
		SHIELD:
			if off and off._shield_parts:
				from = off._shield_parts.get_children().filter(func(n): return n.find_child("Fist", true, false) == null)
		STAFF:
			if off and off._staff_model:
				from = off._staff_model.get_children().filter(func(n): return n.find_child("Fist", true, false) == null)
	var out: Array = []
	for n: Node in from:
		if n == null or not is_instance_valid(n):
			continue
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			if mi.name != Outline.NODE_NAME and mi.mesh is ArrayMesh and not mi.has_meta("status_look") and not String(mi.name).begins_with("Hook") and not (part == SHIELD and mi.name == "Fittings"):
				out.append(mi)
	return out


func _parts(n: Node) -> Array:
	return n.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.has_meta("weapon_part")) if n else []


## Killer Instinct lights the cutting edge, found as WeaponLooks does (each part of the head has its own space: the
## biggest one is the blade's).
func _edge() -> void:
	var w := view._w3d
	var best: MeshInstance3D = null
	for mi: MeshInstance3D in _parts(w._head):
		if best == null or mi.mesh.get_aabb().size.length() > best.mesh.get_aabb().size.length():
			best = mi
	if best == null or w._blade_a == null or w._blade_b == null:
		return
	var size: Vector3 = w._head.scale
	var inv := best.global_transform.affine_inverse()
	var a := inv * w._blade_a.global_position * size
	var b := inv * w._blade_b.global_position * size
	_mats[HEAD].set_shader_parameter("size", size)
	_mats[HEAD].set_shader_parameter("edge_all", Game.equipped.get("head", {}).get("type", "") in Looks.ALL_OVER)
	_mats[HEAD].set_shader_parameter("edge_a", a)
	_mats[HEAD].set_shader_parameter("edge_b", b)
	_mats[HEAD].set_shader_parameter("edge_out", Looks._edge_out(Looks._skin(best.mesh, Vector4.ZERO), size, a, b))


# ---------------- on the haft: Lucky Seven's studs, Trophy Hunter's teeth ----------------

func _studs_step(player: Player) -> void:
	if not _want.has("studs"):
		for s in _studs:
			s.queue_free()
		_studs.clear()
		return
	if _studs.is_empty():
		var grip: float = -_model.position.y       # the head is at 0, the grip this far down
		for i in STUDS:
			for side in [1.0, -1.0]:
				var s := MeshInstance3D.new()
				var m := SphereMesh.new()
				m.radius = 0.0065
				m.height = 0.013
				m.radial_segments = 8
				m.rings = 4
				var mat := StandardMaterial3D.new()
				mat.emission_enabled = true
				mat.metallic = 0.3
				m.material = mat
				s.mesh = m
				s.position = Vector3(0.0, grip * lerpf(0.76, 0.16, float(i) / (STUDS - 1)), 0.015 * side)
				_model.add_child(s)
				_studs.append(s)
	var lit := int(_want.studs)
	for i in _studs.size():
		var on := i / 2 < lit
		var mat: StandardMaterial3D = _studs[i].mesh.material
		mat.albedo_color = C_GOLD if on else Color(0.20, 0.17, 0.13)
		mat.emission = C_GOLD
		var beat := 1.0 + 0.8 * sin(_t * 12.0) if lit >= STUDS - 1 else 1.0      # the next one is the seventh
		mat.emission_energy_multiplier = 1.1 * beat if on else 0.0


## A tooth on a cord under the head for each elite killed. They swing as you move.
func _teeth_step(delta: float) -> void:
	var n := mini(int(_want.get("trophies", 0)), TEETH)
	while _teeth.size() > n:
		(_teeth.pop_back() as Node).queue_free()
	if n == 0:
		return
	while _teeth.size() < n:
		_teeth.append(_tooth(_teeth.size()))
	var up := view._w3d.pivot.global_basis.orthonormalized()
	var at := up * Vector3.DOWN
	# a damped spring toward straight down, dragged along by the haft
	_hang_v += ((Vector3.DOWN - _hang) * 90.0 - _hang_v * 7.0) * minf(delta, 0.03)
	_hang_v += (at - _hang_from) * 6.0
	_hang_from = at
	_hang = (_hang + _hang_v * minf(delta, 0.03)).normalized()
	for i in _teeth.size():
		var t: Node3D = _teeth[i]
		var out := (t.global_position - _model.global_position)
		out = (out - up.y * out.dot(up.y)).normalized()
		var dir := (_hang + out * 0.28).normalized()
		var s := t.global_basis.get_scale()
		t.global_basis = Basis(Quaternion(Vector3.DOWN, dir)).scaled(s)


var _hang_from := Vector3.DOWN
func _tooth(i: int) -> Node3D:
	var t := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = i + 3
	var ang := TAU * i / 5.0 + 0.6
	t.position = Vector3(sin(ang) * 0.020, -0.012 - 0.024 * (i / 5), cos(ang) * 0.020)
	var cord := MeshInstance3D.new()
	var line := CylinderMesh.new()
	line.top_radius = 0.0015
	line.bottom_radius = 0.0015
	line.height = 0.026
	line.radial_segments = 4
	line.material = _flat(Color(0.24, 0.13, 0.08))
	cord.mesh = line
	cord.position.y = -0.013
	t.add_child(cord)
	var fang := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = rng.randf_range(0.0085, 0.0115)
	cone.bottom_radius = 0.0
	cone.height = rng.randf_range(0.044, 0.064)
	cone.radial_segments = 6
	cone.material = _flat(C_BONE.darkened(rng.randf_range(0.0, 0.25)))
	fang.mesh = cone
	fang.position.y = -0.026 - cone.height * 0.5
	fang.rotation.z = rng.randf_range(-0.25, 0.25)
	t.add_child(fang)
	_model.add_child(t)
	Outline.apply(t, ["*"])
	return t


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.7
	return m


# ---------------- Sky Dancer: a ribbon of wind round the weapon for each hit in the air ----------------

func _winds_step() -> void:
	var k: float = now.get("air", 0.0)
	var n := int(_want.get("winds", 0)) if k > 0.0 else 0
	while _winds.size() < n:
		_winds.append(_wind(_winds.size()))
	for i in _winds.size():
		var w: MeshInstance3D = _winds[i]
		w.visible = k > 0.0 and i < maxi(n, _winds_was)
		w.rotation.y = _t * (7.0 + i * 1.6) * (1.0 if i % 2 == 0 else -1.0)
		(w.material_override as StandardMaterial3D).albedo_color.a = 0.85 * k
	if n > 0:
		_winds_was = n


var _winds_was := 0
func _wind(i: int) -> MeshInstance3D:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.060 + 0.014 * i
	var steps := 22
	for j in steps:
		var q: Array = []
		for u: float in [float(j) / steps, float(j + 1) / steps]:
			var a := u * TAU * 0.8
			var h := 0.013 * sin(u * PI)
			var c := Color(0.80, 0.97, 1.0, pow(sin(u * PI), 0.7))
			for up in [-h, h]:
				q.append([Vector3(cos(a) * r, up + 0.03 * u, sin(a) * r), c])
		for v in [q[0], q[1], q[3], q[0], q[3], q[2]]:
			im.surface_set_color(v[1])
			im.surface_add_vertex(v[0])
	im.surface_end()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	var w := MeshInstance3D.new()
	w.mesh = im
	w.material_override = m
	w.position.y = -_model.position.y * (0.55 - 0.22 * i)
	_model.add_child(w)
	return w


# ---------------- ghosts of the weapon: Afterimage, Blade Rush ----------------

## Afterimage: the strike you just landed is struck once more by a ghost, its hit `after` s from now.
func echo(after: float) -> void:
	_echoes.append([_t + after * 0.4, after, after + 0.12])


func _ghost_step(player: Player) -> void:
	if not Game.perk("afterimage") and not Game.perk("blade_rush") and force.is_empty():
		return
	var piv := view._w3d.pivot
	_past.append([_t, piv.transform])
	while _past.size() > 2 and _t - float(_past[0][0]) > REMEMBER:
		_past.pop_front()
	var want: Array = []                       # [how far behind, how strong]
	for e in _echoes.duplicate():
		if _t > e[0] + e[2]:
			_echoes.erase(e)
		elif _t >= e[0]:
			var u: float = (_t - e[0]) / e[2]
			want.append([e[1], 0.75 * sin(u * PI) + 0.1])
	var trails := int(_want.get("rushes", 0)) if view._trail_on else 0
	for i in trails:
		want.append([RUSH_LAG * (i + 1), 0.85 * (1.0 - 0.18 * i)])
	while _ghosts.size() < want.size():
		_ghosts.append(_ghost())
	for i in _ghosts.size():
		var g: Node3D = _ghosts[i][0]
		g.visible = i < want.size()
		if g.visible:
			g.transform = _past_at(_t - float(want[i][0]))
			(_ghosts[i][1] as ShaderMaterial).set_shader_parameter("alpha", want[i][1])


func _past_at(t: float) -> Transform3D:
	for i in range(_past.size() - 1, 0, -1):
		if _past[i - 1][0] <= t:
			var k := clampf((t - _past[i - 1][0]) / maxf(_past[i][0] - _past[i - 1][0], 0.0001), 0.0, 1.0)
			return (_past[i - 1][1] as Transform3D).interpolate_with(_past[i][1], k)
	return _past[0][1]


func _ghost() -> Array:
	var piv := view._w3d.pivot
	var g := Node3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = GHOST
	mat.render_priority = -1
	mat.set_shader_parameter("color", C_OPAL)
	piv.get_parent().add_child(g)
	_model.tree_exiting.connect(g.queue_free)          # the weapon was built again
	var inv := piv.global_transform.affine_inverse()
	for mi: MeshInstance3D in _parts(_model):
		var c := MeshInstance3D.new()
		c.mesh = mi.mesh
		c.material_override = mat
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.transform = inv * mi.global_transform
		g.add_child(c)
	return [g, mat]


# ---------------- the screen: Phantom, Momentum Edge, Swing Weight ----------------

func _rush_step() -> void:
	var smear: float = now.get("smear", 0.0)
	var lines: float = now.get("lines", 0.0)
	_rush.visible = smear > 0.01 or lines > 0.01
	if not _rush.visible:
		return
	_rush.size = view._w3d_rect.size
	var m := _rush.material as ShaderMaterial
	m.set_shader_parameter("smear", smear)
	m.set_shader_parameter("lines", lines)
	m.set_shader_parameter("aspect", _rush.size.x / maxf(_rush.size.y, 1.0))
