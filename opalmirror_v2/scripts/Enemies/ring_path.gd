extends Node3D
class_name RingPath
## The Unbroken Wisp's three rings hung in the air as the way up to it (AbWispClimb; Drayton, Dec 28 2026: "ride its rings into the sky").
## Each asks for the move that dodges it when it is thrown at you, and here that move throws you on to the next:
##   HIGH   first, round you and going where you go, so there is nothing to walk up to: slide and you shoot along the floor to the low one
##   LOW    flat on the floor: jump off it and it flings you up to the upright one
##   GATE   upright in the air: dash through it and you fly at the wisp, and hang there long enough to strike
## Only the next one is lit, and a line of glints runs from it along the way it will throw you. Miss the upright one and the low one lights
## again as you land. Everything here is OPAL, the colour of the cracks in a curtain you can dash through: it is for you, unlike what is pink.

enum { LOW, HIGH, GATE }
const ORDER := [HIGH, LOW, GATE]
const SIZE := 1.9                 # m, their radius here
const LINE := {LOW: 0.35, HIGH: 1.95}
const GATE_UP := 4.6              # m, the middle of the upright one
const NEAR := {LOW: 2.2, GATE: 3.0}     # m from the middle that the move counts
const SKIM := 11.0                # m/s from the high one to the low one
const RISE_TIME := 0.9            # s from the low one to the upright one
const LAST_TIME := 0.5            # s from there to the wisp
const HANG := 1.1                 # s you hang beside it
const PLACE := 0.8                # s they take from the body to their places
const DIM := Color(0.5, 0.45, 0.72)
const FADE := 0.3
const DOT := 0.45                 # m between two glints

signal took(i: int)

var gone := false
var held := false                 # (as RingShot: it never waits)
var at := {}                      # each ring's middle
var target := Vector3.ZERO        # where the last throw leaves you
var hang := HANG                  # s you hang where the last throw leaves you
var next := 0                     # which of ORDER is lit
var tries := 0                    # times the low one lit again
var _from := {}
var _turned := {}
var _looks := {}
var _paint := {}
var _low := true                  # you were down already: that slide was for something else
var _way := {}                    # the way through each, flat
var _age := 0.0
var _fade := -1.0
var _spin := 0.0
var _dots: MeshInstance3D


## `spots`: the four flat points of the way (high, low, upright, wisp) on the floor; `up`: where you should end beside the wisp.
func lay(boss: WispBoss, spots: Array, up: Vector3) -> void:
	target = up
	for i: int in ORDER:
		_from[i] = boss.ring_at(i)
		_turned[i] = boss.ring_basis(i)
		var look := boss.ring_copy(i)
		add_child(look)
		_looks[i] = look
		var mats: Array[StandardMaterial3D] = []
		for mi: MeshInstance3D in look.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var m := mi.get_active_material(s) as StandardMaterial3D
				if m != null and m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
					m.emission_enabled = true
					m.emission_texture = null
					m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD      # (multiplied by no picture it would be black)
					mats.append(m)
		_paint[i] = mats
	at[HIGH] = spots[0] + Vector3.UP * LINE[HIGH]
	at[LOW] = spots[1] + Vector3.UP * LINE[LOW]
	at[GATE] = spots[2] + Vector3.UP * GATE_UP
	_way[HIGH] = _flat(spots[1] - spots[0])
	_way[LOW] = _flat(spots[2] - spots[1])
	_way[GATE] = _flat(spots[3] - spots[2])
	_dots = MeshInstance3D.new()
	_dots.mesh = ImmediateMesh.new()
	_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_dots.material_override = mat
	add_child(_dots)
	_light()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


func lit() -> int:
	return ORDER[next] if next < ORDER.size() else -1


func ready_now() -> bool:
	return _age >= PLACE and _fade < 0.0


func fade() -> void:
	if _fade < 0.0:
		_fade = 0.0


func _light() -> void:
	for i: int in ORDER:
		var on := i == lit()
		for m: StandardMaterial3D in _paint[i]:
			m.albedo_color = Color.WHITE.lerp(DashVeil.OPAL, 0.6) if on else DIM
			m.emission = DashVeil.OPAL if on else DIM
			m.emission_energy_multiplier = 0.75 if on else 0.1


func _physics_process(delta: float) -> void:
	_age += delta
	if _fade >= 0.0:
		_fade += delta
		if _fade >= FADE:
			gone = true
			queue_free()
		return
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null or not p.alive:
		return
	if next == 0:
		at[HIGH] = Vector3(p.global_position.x, at[HIGH].y, p.global_position.z)
	if not ready_now():
		return
	if p.is_on_floor() and next > 1 and not p.is_blown() and p._dash_ago > 0.1:
		next = 1                                    # back on the floor: up again from the low one
		tries += 1
		Sfx.play_at("ring_start", at[LOW])
		_light()
	var i := lit()
	if i >= 0 and _does(p, i):
		_throw(p, i)


## You are at ring i and make its move.
func _does(p: Player, i: int) -> bool:
	var to: Vector3 = at[i] - p.global_position
	var feet: float = p.global_position.y - Player.FEET - (at[LOW].y - LINE[LOW])
	match i:
		HIGH:
			var fresh := p._low and not _low
			_low = p._low
			return feet < 0.4 and fresh
		LOW:
			return Vector2(to.x, to.z).length() < NEAR[LOW] and feet < 1.5 and not p.is_on_floor() \
					and p.melee._last_move == "jump" and p.melee.move_ago() < 0.5
		_:
			return to.length() < NEAR[GATE] and p._dash_ago < 0.3
	return false


func _throw(p: Player, i: int) -> void:
	match i:
		HIGH:
			var along: Vector3 = at[LOW] - p.global_position
			along.y = 0.0
			p.fling(p.global_position + along, maxf(along.length() / SKIM, 0.12), 0.0, true)
		LOW:
			p.fling(at[GATE], RISE_TIME, 0.35)
		GATE:
			p.fling(target, LAST_TIME, hang)
			p.dash_dodged()                             # (its stamina comes back, as from any dash that dodges)
	Sfx.play_at("ring_stop", p.global_position, 1.0, [1.12, 0.9, 1.35][i])
	FX.burst(get_parent(), at[i], DashVeil.OPAL, 30, 6.0, 0.13, -2.0, 0.6)
	p.add_shake(0.2)
	next += 1
	took.emit(i)
	_light()


func _process(delta: float) -> void:
	_spin += delta
	var k := smoothstep(0.0, PLACE, _age)
	var out := 1.0 - clampf(_fade / FADE, 0.0, 1.0) if _fade >= 0.0 else 1.0
	for i: int in ORDER:
		var look: Node3D = _looks[i]
		var on := i == lit()
		var b := Basis(Vector3.UP, _spin * (2.6 if on else 0.7))
		if i == GATE:
			var way: Vector3 = _way[GATE]
			b = Basis(way.cross(Vector3.UP), way, Vector3.UP).orthonormalized() * b
		var was: Basis = _turned[i]
		var size: float = lerpf(was.get_scale().x, SIZE / RingShot.MODEL_R[i], k) * maxf(out, 0.01)
		var q := was.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), k)
		look.global_transform = Transform3D(Basis(q).scaled(Vector3.ONE * size * (1.0 + (0.05 * sin(_spin * 7.0) if on else 0.0))),
				(_from[i] as Vector3).lerp(at[i], k) + Vector3.UP * sin(k * PI) * 1.5)
	_draw_dots(k * out)


## The ways between them, the lit ring's bright and running, the later ones faint.
func _draw_dots(on: float) -> void:
	var im := _dots.mesh as ImmediateMesh
	im.clear_surfaces()
	if on < 0.05 or next >= ORDER.size():
		return
	_dots.global_transform = Transform3D.IDENTITY
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in range(next, ORDER.size()):
		var a: Vector3 = at[ORDER[n]]
		var b: Vector3 = at[ORDER[n + 1]] if n + 1 < ORDER.size() else target
		var time: float = [0.0, RISE_TIME, LAST_TIME][n]
		var steps := maxi(int(a.distance_to(b) / DOT), 2)
		for s in range(1, steps):
			var u := float(s) / steps
			var pt := a.lerp(b, u)
			if n == 0:
				pt.y = a.y - LINE[HIGH] + 0.25
			else:
				pt.y += 4.9 * time * time * u * (1.0 - u)         # the arc you will fly
			var run := 0.5 + 0.5 * cos((u * 2.0 - _spin * 1.8) * TAU)
			var c := DashVeil.OPAL
			c.a = on * (0.35 + 0.65 * run if n == next else 0.16)
			_dot(im, pt, (0.05 + 0.05 * run) if n == next else 0.045, c)
	im.surface_end()


## A little diamond, seen from any side.
func _dot(im: ImmediateMesh, c: Vector3, r: float, col: Color) -> void:
	for side: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var pts := [c + Vector3.UP * r * 1.5, c + side * r, c - Vector3.UP * r * 1.5, c - side * r]
		for i: int in [0, 1, 2, 0, 2, 3]:
			im.surface_set_color(col)
			im.surface_add_vertex(pts[i])
