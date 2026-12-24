extends MeshInstance3D
class_name HydraLimb
## The length of vine between where you cut one of the Thorn Hydra's necks and its head: it drops, writhes a little, lies
## there, and withers away (HydraBoss.cut).

const SIDES := 10
const R0 := 0.17
const LIES := 6.0                # s before it withers
const WITHER := 0.9

var _pts := PackedVector3Array()
var _vy := PackedFloat32Array()
var _floor := 0.0
var _t := 0.0
var _im := ImmediateMesh.new()
var _bark: Material
var _thorn: Material
var _flesh: Material


## `pts`: the neck from the cut to the head, world. `bark`, `thorn`, `flesh`: the neck's own materials.
static func spawn(parent: Node, pts: PackedVector3Array, bark: Material, thorn: Material, flesh: Material, floor_y: float) -> void:
	if pts.size() < 2:
		return
	var l := HydraLimb.new()
	l._pts = pts.duplicate()
	l._vy.resize(pts.size())
	for i in pts.size():
		l._vy[i] = 2.6 * (1.0 - float(i) / (pts.size() - 1))        # the cut end jumps
	l._floor = floor_y
	l._bark = bark.duplicate()
	l._bark.next_pass = Outline._mat(Color.BLACK)
	l._thorn = thorn
	l._flesh = flesh
	l.mesh = l._im
	l.custom_aabb = AABB(Vector3(-20, -4, -20), Vector3(40, 12, 40))
	parent.add_child(l)
	l.global_transform = Transform3D(Basis.IDENTITY, pts[0])
	l._build()


func _process(delta: float) -> void:
	_t += delta
	var moving := _t < 2.2 or _t > LIES
	for i in _pts.size():
		_vy[i] -= 14.0 * delta
		_pts[i].y += _vy[i] * delta
		if _pts[i].y < _floor + 0.13:
			_pts[i].y = _floor + 0.13
			_vy[i] = -_vy[i] * 0.2 if _vy[i] < -2.0 else 0.0
	if _t < 2.0:                                          # nerves: a wave runs down it, dying out
		for i in range(1, _pts.size() - 1):
			var side := (_pts[i + 1] - _pts[i - 1]).cross(Vector3.UP).normalized()
			_pts[i] += side * cos(_t * 17.0 - i * 1.4) * 1.5 * delta * (1.0 - _t / 2.0)
	if moving:
		_build()
	if _t >= LIES + WITHER:
		queue_free()


func _build() -> void:
	var thin := 1.0 - clampf((_t - LIES) / WITHER, 0.0, 1.0)
	var o := _pts[0]
	global_position = o
	var n := _pts.size()
	var rings := (n - 1) * 3
	var at := PackedVector3Array()
	for i in rings + 1:
		var f := float(i) / 3.0
		var k := mini(int(f), n - 2)
		at.append(_pts[k].cubic_interpolate(_pts[k + 1], _pts[maxi(k - 1, 0)], _pts[mini(k + 2, n - 1)], f - k))
	var frames: Array = []
	var up := Vector3.UP
	for i in rings + 1:
		var d := (at[mini(i + 1, rings)] - at[maxi(i - 1, 0)])
		d = d.normalized() if d.length() > 0.001 else Vector3.FORWARD
		var x := up.cross(d)
		x = x.normalized() if x.length() > 0.05 else Vector3.RIGHT
		up = d.cross(x)
		var r := (R0 + 0.014 * sin(i * 2.3) + (0.05 if i == 0 else 0.0)) * thin
		frames.append([x, up, d, r])
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _bark)
	for i in rings:
		for s in SIDES:
			for q: Array in [[i, s], [i + 1, s + 1], [i, s + 1], [i, s], [i + 1, s], [i + 1, s + 1]]:
				_rim(at, frames, q[0], q[1], o)
	_im.surface_end()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _flesh)
	for s in SIDES:                                       # the cut end, wet and bulging (the other one is in the head)
		_im.surface_set_normal(-frames[0][2])
		_im.surface_set_uv(Vector2(0.5, 0.5))
		_im.surface_add_vertex(at[0] - frames[0][2] * 0.09 * thin - o)
		_rim(at, frames, 0, s, o)
		_rim(at, frames, 0, s + 1, o)
	_im.surface_end()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _thorn)
	for i in range(1, rings):
		var f: Array = frames[i]
		var a := i * 2.4
		var out: Vector3 = f[0] * cos(a) + f[1] * sin(a)
		var side: Vector3 = f[2].cross(out)
		var foot: Vector3 = at[i] + out * f[3] * 0.8 - o
		var tip: Vector3 = foot + (out * 0.2 - f[2] * 0.09) * thin
		var w := 0.045 * thin
		var c := [foot + side * w, foot + f[2] * w, foot - side * w, foot - f[2] * w]
		for s in 4:
			_im.surface_set_normal(((c[s] + c[(s + 1) % 4]) * 0.5 - foot).normalized())
			_im.surface_set_uv(Vector2(0.375, 0.1))
			_im.surface_add_vertex(c[(s + 1) % 4])
			_im.surface_set_uv(Vector2(0.375, 0.1))
			_im.surface_add_vertex(c[s])
			_im.surface_set_uv(Vector2(0.875, 0.9))
			_im.surface_add_vertex(tip)
	_im.surface_end()


func _rim(at: PackedVector3Array, frames: Array, i: int, s: int, o: Vector3) -> void:
	var f: Array = frames[i]
	var a := s * TAU / SIDES
	var out: Vector3 = f[0] * cos(a) + f[1] * sin(a)
	_im.surface_set_normal(out)
	_im.surface_set_uv(Vector2(float(s) / SIDES, i * 0.12))
	_im.surface_add_vertex(at[i] + out * f[3] - o)
