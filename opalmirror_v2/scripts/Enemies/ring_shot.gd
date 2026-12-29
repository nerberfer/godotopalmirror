extends Node3D
class_name RingShot
## One of the Unbroken Wisp's rings on its way at you (AbWispRing). What it asks for is told by where it is, like every attack's:
##   LOW    lies flat at knee height, a skirt of light down to the floor: jump it
##   HIGH   lies flat at head height, light standing on it: slide under it
##   GATE   stands upright, filled with a curtain (DashVeil): dash through it
## Thrown it steers at you a little; `wide` the same ring swells out from its place on the body, all round the wisp (GATE drops flat and
## opens into a round curtain). Either way it reaches you FLIGHT s after it left,
## near or far (it flies as fast as that takes, up to FASTEST), so the time you have to answer is always the same.
## Past you it fades, and forms again round the wisp: nothing ever comes back at you from behind.

enum Kind { LOW, HIGH, GATE }
const FLIGHT := 0.75
const FASTEST := 14.0
const AFTER := 11.0               # m/s once it is past you
const LINE := [0.45, 1.6, 1.38]   # its height over the floor
const RADIUS := 1.4               # thrown
const MODEL_R := [0.58, 0.5, 0.74]     # the rings as they are on the body (wisp_boss_rig.py)
const RUN_ON := 3.5               # m past you
const REACH := 26.0               # m thrown at most...
const WIDEST := 10.0              # ...and opened out
const TURN := 2.6                 # rad/s
const LOCK_TIME := 0.15           # s before it reaches you that it stops steering
const CATCH := 9.0
const CATCH_UP := 25.0            # m/s2
const BODY_R := 0.35
const CLEAR := 0.1
const JUMP_WINDOW := 0.8          # a jump this long before it passes still counts (like the Sand Wave)
const LAND_WAIT := 1.0            # s at most the high one waits for you to land: you can't slide in the air, and air strikes hold you up
const LAND_TIME := 0.5            # ...and how long you have from then
const EARLY := 0.45               # s before it reaches you that a dash or slide may have been made
const FORM := 0.22                # s from its place on the body to its line
const FADE := 0.3
const COL := Color(1.0, 0.55, 0.86)
const DARK := Color(0.36, 0.08, 0.32)
const SEGS := 48
const SPIN := 8.0                 # m/s round, wide
const TUBE_IN := 0.3
const TUBE_OUT := 4.5             # wide: how far its tube can draw in and swell out, in the model's own metres
const REST := 1.85                # wide: it first draws in to its own size on the body (the wind-up spread it out past you), then swells
const GATE_TALL := 3.4            # above the thrown ring's top, so the curtain's frayed edge is outside it

var kind := Kind.LOW
var wide := false
var damage := 0.0
var source_name := ""
var shooter: Node3D
var floor_y := 0.0
var from := Vector3.ZERO
var look: Node3D                  # a copy of the ring
var body := Basis.IDENTITY        # wide: how it was turned on the body, and how big
var off := Vector3.ZERO           # wide: how far from the middle the clip had carried it
var twin := false                 # the second of two sent together (AbWispRing)
var drop := FORM                  # s it takes down (or up) to its line
var gone := false                 # it is done: the wisp's own ring can form again
var _dir := Vector3.FORWARD
var _speed := 6.0
var held := false                 # it waits for you to land
var _held := 0.0
var _age := 0.0
var _run := 0.0
var _r := 0.35                    # wide: how far out it is
var _past := false
var _after := 0.0
var _fade := -1.0
var _torn := -1.0
var _torn_at := 0.0
var _light_mat: StandardMaterial3D
var _sheet: MeshInstance3D
var _veil: ShaderMaterial
var _tube: Array[MeshInstance3D] = []
var _shards := []                 # [mesh, which way it points out]
var _spin := 0.0
var _from_r := 0.35
static var _opened := {}          # a ring's mesh -> the one that can open out
var _lamp: OmniLight3D
var _hum: AudioStreamPlayer3D


func _ready() -> void:
	var p := _you()
	_dir = p.global_position - from if p else Vector3.FORWARD
	_dir.y = 0.0
	_dir = _dir.normalized() if _dir.length() > 0.1 else Vector3.FORWARD
	global_position = from
	add_to_group("EnemyShot")
	if look:
		add_child(look)
		if wide:
			_from_r = MODEL_R[kind] * body.get_scale().x
			_r = _from_r
			_spin = body.get_euler().y
			_take_apart()
	_light_mat = StandardMaterial3D.new()
	_light_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_light_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_light_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_light_mat.vertex_color_use_as_albedo = true
	_light_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sheet = MeshInstance3D.new()
	_sheet.mesh = ImmediateMesh.new()
	_sheet.top_level = true
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sheet)
	if kind == Kind.GATE:
		_veil = DashVeil.make(DARK, COL, DashVeil.TALL if wide else GATE_TALL)
	_lamp = OmniLight3D.new()
	_lamp.light_color = COL
	_lamp.light_energy = 1.2
	_lamp.omni_range = 4.0
	add_child(_lamp)
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = preload("res://audio/sfx/enemy/ring_fly.wav")
	_hum.bus = &"SFX"
	_hum.pitch_scale = [0.8, 1.2, 1.0][kind]
	_hum.max_distance = 30.0
	add_child(_hum)
	_hum.play()
	_draw_it()


## The ring's meshes, for one that opens out: scaled up, its tube and shards would grow as thick as the wisp. So the tube gets a blend
## shape that moves it out and keeps it as thin (_opening; a blend stops at 0 and 1, so those are its smallest and its widest), and each shard is carried out whole.
func _take_apart() -> void:
	for c in look.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		if mi.position.length() > 0.1:
			_shards.append([mi, mi.position.normalized()])
			continue
		for t: MeshInstance3D in [mi] + mi.find_children("*", "MeshInstance3D", true, false):
			if t.mesh is ArrayMesh and (t.mesh as ArrayMesh).surface_get_format(0) & (0xFFF << Mesh.ARRAY_FORMAT_CUSTOM_BASE):
				t.visible = false        # its outline, a hull whose own normals sit in a custom array: it can't open out this way
				continue
			var mats := []
			for s in t.mesh.get_surface_count():
				mats.append(t.get_active_material(s))
			t.mesh = _opening(t.mesh)
			for s in mats.size():
				if t.material_override == null:
					t.set_surface_override_material(s, mats[s])
			_tube.append(t)


static func _opening(mesh: Mesh) -> ArrayMesh:
	if _opened.has(mesh):
		return _opened[mesh]
	var out := ArrayMesh.new()
	out.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	out.add_blend_shape("out")
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var at: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var base := at.duplicate()
		for i in at.size():
			var way := Vector3(at[i].x, 0.0, at[i].z).normalized()
			base[i] -= way * TUBE_IN
			at[i] += way * TUBE_OUT
		arr[Mesh.ARRAY_VERTEX] = base
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = at
		shape[Mesh.ARRAY_NORMAL] = arr[Mesh.ARRAY_NORMAL]
		shape[Mesh.ARRAY_TANGENT] = arr[Mesh.ARRAY_TANGENT]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [shape])
	out.custom_aabb = AABB(Vector3(-WIDEST, -1.0, -WIDEST), Vector3(WIDEST * 2.0, 2.0, WIDEST * 2.0))
	_opened[mesh] = out
	return out


## The ring itself, swelling out from its place on the body: it levels off as it leaves (the upright one drops flat on the floor).
func _open_look(on: float) -> void:
	var k := smoothstep(0.0, FORM, _age)
	var size := lerpf(body.get_scale().x, RADIUS / MODEL_R[Kind.LOW], k) * (lerpf(0.66, 1.0, on) if _fade >= 0.0 else 1.0)
	var flat := Quaternion(Vector3.UP, _spin)
	look.transform = Transform3D(Basis(body.get_rotation_quaternion().slerp(flat, k)).scaled(Vector3.ONE * size),
			off * (1.0 - k) + Vector3.UP * (0.07 * k if kind == Kind.GATE else 0.0))
	var r := _r / size
	for t in _tube:
		t.transparency = 1.0 - on if _fade >= 0.0 else 0.0
		t.set_blend_shape_value(0, (r - MODEL_R[kind] + TUBE_IN) / (TUBE_IN + TUBE_OUT))
	for s: Array in _shards:
		(s[0] as MeshInstance3D).transparency = 1.0 - on if _fade >= 0.0 else 0.0
		(s[0] as Node3D).position = (s[1] as Vector3) * r


func _you() -> Player:
	return get_tree().get_first_node_in_group("Player") as Player


## It goes out where it is, harmless.
func fade() -> void:
	if _fade < 0.0:
		_fade = 0.0
		remove_from_group("EnemyShot")


## Metres from its nearest edge to you, along its way.
func _gap(p: Player) -> float:
	var rel := p.global_position - global_position
	rel.y = 0.0
	if wide:
		return rel.length() - _r
	return rel.dot(_dir) - (0.0 if kind == Kind.GATE else RADIUS)


func _off_line(at: Vector3) -> float:
	return absf((at - global_position).dot(_dir.cross(Vector3.UP)))


func _physics_process(delta: float) -> void:
	var p := _you()
	var was := held
	held = kind == Kind.HIGH and _fade < 0.0 and not _past and p != null and p.alive and _held < LAND_WAIT and _age >= FORM \
			and (held or FLIGHT - _age > 0.3) and not p.is_on_floor()
	if held:
		_held += delta
		_speed = 0.0
		return
	if was:
		_age = minf(_age, FLIGHT - LAND_TIME)
	_age += delta
	if _fade >= 0.0:
		_fade += delta
		if _fade >= FADE:
			gone = true
			queue_free()
			return
	elif wide and _age < FORM:
		_speed = 0.0
		_r = lerpf(_from_r, MODEL_R[kind] * REST, smoothstep(0.0, FORM, _age))
	elif not _past and p != null and p.alive:
		var gap := _gap(p)
		var left := FLIGHT - _age
		if left > 0.02:
			_speed = clampf(gap / left, 0.0, FASTEST)
		elif _speed < CATCH:                       # (you moved off as it came: it doesn't crawl after you)
			_speed += CATCH_UP * delta
		if gap < 0.1 and left > 0.0 and not _meets(p, left):
			_speed = 0.0                           # you came at it before its time (a dash through the last one): it waits for you
			if wide:
				_r = maxf(_r + gap - 0.1, 0.2)
			else:
				global_position -= _dir * (0.1 - gap)
			gap = 0.1
		if not wide:
			_steer(p, gap, delta)
		if gap - _speed * delta <= 0.0:
			_past = true
			_reach(p)
			if kind == Kind.GATE:                  # off you at once: at the pace it met you it hung in your face
				_speed = maxf(_speed, AFTER)
				if _torn < 0.0:
					_fade = maxf(_fade, 0.0)
	else:
		_speed = move_toward(_speed, AFTER, 30.0 * delta)
		_after += _speed * delta
	var step := _speed * delta
	_run += step
	if wide:
		_r += step
	else:
		global_position += _dir * step
	global_position.y = lerpf(from.y, floor_y + _line(), smoothstep(0.0, drop, _age))
	if _fade < 0.0 and (_after > RUN_ON or _run > (WIDEST if wide else REACH)):
		fade()
	if _torn >= 0.0:
		_torn += delta


func _line() -> float:
	return 0.0 if wide and kind == Kind.GATE else LINE[kind]


func _steer(p: Player, gap: float, delta: float) -> void:
	if gap / maxf(_speed, 1.0) <= LOCK_TIME or p.melee.can_evade():
		return                                    # (it holds its line while a dash or slide you just made can still count)
	var to := p.global_position - global_position
	var turn := clampf(wrapf(atan2(to.x, to.z) - atan2(_dir.x, _dir.z), -PI, PI), -TURN * delta, TURN * delta)
	_dir = _dir.rotated(Vector3.UP, turn).normalized()


## You came at it before its time: does it count now, or wait for you? The upright one never waits for a dash, however early, nor long for
## anything else: held in front of you as you ran on, the curtain stuck to your face (Drayton, Dec 29 2026).
func _meets(p: Player, left: float) -> bool:
	if kind == Kind.GATE:
		return left < 0.25 or p.melee._last_move == "dash" and p.melee.can_evade()
	return left < 0.3 and _moving(p)


## You are in the middle of a move that could be your answer to it.
func _moving(p: Player) -> bool:
	if kind == Kind.LOW:                          # (off the floor isn't enough: over it, or it would come early and catch your feet)
		return p.global_position.y - 1.0 - floor_y > 0.3
	return p.melee.can_evade()


## It is at you.
func _reach(p: Player) -> void:
	var feet := p.global_position.y - 1.0 - floor_y
	if feet < -1.2 or feet > 3.2:
		return
	if not wide and _off_line(p.global_position) > RADIUS + (0.1 if kind == Kind.GATE else BODY_R):
		if p.melee.can_evade() and _off_line(p.melee.move_origin) < RADIUS + BODY_R:
			p.melee.try_evade()                    # you got out of its way just now
		return
	match kind:
		Kind.LOW:
			if feet < LINE[Kind.LOW] + CLEAR and not (p.velocity.y > 1.0 and feet > 0.2):      # (on your way up counts)
				Enemy.strike_player(p, damage, self, 6.0, [])
			else:
				p.melee.try_dodge(["jump"], JUMP_WINDOW)
		Kind.HIGH:
			var body := p.get_node("CollisionShape3D") as CollisionShape3D
			var half := (body.shape as CapsuleShape3D).height * 0.5
			if body.global_position.y + half < floor_y + LINE[Kind.HIGH] - 0.05:
				p.melee.try_dodge(["slide"], EARLY)
			else:
				Enemy.strike_player(p, damage, self, 6.0, ["slide"], EARLY)
		Kind.GATE:
			if not Enemy.strike_player(p, damage, self, 7.0, ["dash"], EARLY):
				_torn = 0.0
				_torn_at = _along(p.global_position)
				DashVeil.broke(p)


## Where on the curtain a point is, in metres along it.
func _along(at: Vector3) -> float:
	var rel := at - global_position
	if wide:
		return fposmod(atan2(rel.x, rel.z), TAU) * _r
	return rel.dot(_dir.cross(Vector3.UP))


## Seconds until it reaches you (99 if it won't): MeleeCombo waits on it before ending a string.
func eta(p: Node3D) -> float:
	if _past or _fade >= 0.0 or p == null:
		return 99.0
	if not wide and _off_line(p.global_position) > RADIUS + BODY_R + 1.0:
		return 99.0
	var gap := maxf(_gap(p as Player), 0.0)
	var left := maxf(FLIGHT - _age, 0.0)
	if left > 0.0 or _speed >= CATCH:
		return maxf(gap / FASTEST, left) if left > 0.0 else gap / _speed
	return (sqrt(_speed * _speed + 2.0 * CATCH_UP * gap) - _speed) / CATCH_UP


func _process(delta: float) -> void:
	_spin += delta * SPIN / maxf(_r, 1.0)
	_draw_it()


func _draw_it() -> void:
	var on := smoothstep(0.0, FORM, _age) * (1.0 - clampf(_fade / FADE, 0.0, 1.0) if _fade >= 0.0 else 1.0)
	_lamp.light_energy = 1.2 * on
	_hum.volume_db = linear_to_db(maxf(on, 0.01)) - 5.0
	if look and wide:
		_open_look(on)
	elif look:
		var r: float = lerpf(MODEL_R[kind] * 1.8, RADIUS, smoothstep(0.0, FORM, _age)) / MODEL_R[kind]
		var b := Basis(Vector3.UP, _age * 9.0)
		if kind == Kind.GATE:
			b = Basis(_dir.cross(Vector3.UP), _dir, Vector3.UP).orthonormalized() * Basis(Vector3.UP, _age * 7.0)
		look.transform = Transform3D(b.scaled(Vector3.ONE * maxf(r * (on if _fade >= 0.0 else 1.0), 0.01)), Vector3.ZERO)
	var im := _sheet.mesh as ImmediateMesh
	im.clear_surfaces()
	_sheet.global_transform = Transform3D(Basis.IDENTITY, global_position)
	if on < 0.02:
		return
	if kind == Kind.GATE:
		_draw_gate(im, on)
	else:
		_draw_skirt(im, on)


## The light under the low ring or on the high one: there is no going that way.
func _draw_skirt(im: ImmediateMesh, on: float) -> void:
	var r := _r if wide else RADIUS
	var tall := -(LINE[Kind.LOW] - 0.02) if kind == Kind.LOW else 0.9
	var a := Color(COL.r, COL.g, COL.b, 0.4 * on)
	var b := Color(COL.r, COL.g, COL.b, (0.22 if kind == Kind.LOW else 0.0) * on)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _light_mat)
	for i in SEGS:
		var p0 := Vector3(sin(TAU * i / SEGS), 0.0, cos(TAU * i / SEGS)) * r
		var p1 := Vector3(sin(TAU * (i + 1) / SEGS), 0.0, cos(TAU * (i + 1) / SEGS)) * r
		var up := Vector3.UP * tall
		for v: Array in [[p0, a], [p1, a], [p0 + up, b], [p0 + up, b], [p1, a], [p1 + up, b]]:
			im.surface_set_color(v[1])
			im.surface_add_vertex(v[0])
	im.surface_end()


func _draw_gate(im: ImmediateMesh, on: float) -> void:
	var p := _you()
	if _torn >= 0.0:
		DashVeil.tear(_veil, _torn_at, _torn)
	elif p:
		var soon := eta(p)
		DashVeil.follow(_veil, _along(p.global_position), soon)
	_veil.set_shader_parameter("solid", on)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _veil)
	if wide:
		for i in SEGS:
			var a0 := TAU * i / SEGS
			var a1 := TAU * (i + 1) / SEGS
			DashVeil.piece(im, Vector3(sin(a0), 0.0, cos(a0)) * _r, Vector3(sin(a1), 0.0, cos(a1)) * _r, a0 * _r, a1 * _r)
	else:
		var side := _dir.cross(Vector3.UP)
		var n := 24
		for i in n:                                # the ring's own round shape, column by column
			var x0 := lerpf(-RADIUS, RADIUS, float(i) / n)
			var x1 := lerpf(-RADIUS, RADIUS, float(i + 1) / n)
			var h0 := sqrt(maxf(RADIUS * RADIUS - x0 * x0, 0.0))
			var h1 := sqrt(maxf(RADIUS * RADIUS - x1 * x1, 0.0))
			for v: Array in [[x0, -h0], [x1, -h1], [x0, h0], [x0, h0], [x1, -h1], [x1, h1]]:
				im.surface_set_uv(Vector2(v[0], (v[1] + LINE[Kind.GATE]) / GATE_TALL))
				im.surface_add_vertex(side * v[0] + Vector3.UP * v[1])
	im.surface_end()
