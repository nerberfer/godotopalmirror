extends Node3D
class_name TongueCoils
## The Gulping Mossback's tongue wound round you while it has you in its jaws (AbGulp), seen across the bottom of your view: a coil for
## every hit it still takes, and each hit snaps one. Drayton, Dec 23 2026: "it does feel weird to not be able to move. how can we show
## the player visually that they are stuck and need more hits". A child of the camera, so it is there wherever you look.
const RADIUS := 0.5              # m from your eyes to the loop
const LOW := -0.19               # m below them that the top one runs...
const APART := 0.078             # ...and each one under it
const THICK := 0.034             # half its height
const TILTS := [[2.5, 3.0], [-2.0, -20.0], [1.5, 35.0]]     # degrees each hangs askew (roll, yaw)
const EDGE := 0.005              # its outline
const SEG := 48
const SIDES := 8
const WRAP := 0.14               # s it takes to close round you
const SNAP := 0.35               # s a snapped one takes to fly off

static var _mesh: ArrayMesh
static var _hull: ArrayMesh

var left := 0
var _coils: Array[Node3D] = []
var _up := 0.0                   # how far the ones left still are below their new place, in coils
var _t := 0.0
var _pull := 0.0                 # 1 just as you strain at it, easing off
var _side := 0.0                 # and to which side
var _tight := 0.0                # 0..1: the jaws closing


func _init(n: int) -> void:
	left = n
	if _mesh == null:
		_mesh = _band(0.0)
		_hull = _band(EDGE)
	for i in n:
		var c := Node3D.new()
		for m: ArrayMesh in [_mesh, _hull]:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.add_child(mi)
		add_child(c)
		_coils.append(c)
	_place()


func _process(delta: float) -> void:
	_t += delta
	_pull = move_toward(_pull, 0.0, delta * 3.5)
	_up = move_toward(_up, 0.0, delta * 5.0)
	_place()


func _place() -> void:
	var wrap := 1.0 - pow(1.0 - clampf(_t / WRAP, 0.0, 1.0), 3.0)
	for i in left:
		var tilt: Array = TILTS[(TILTS.size() - left + i) % TILTS.size()]      # (each keeps its own as those over it go)
		var beat := sin(_t * 7.0 - i * 0.9)
		var c := _coils[i]
		c.position = Vector3(_side * 0.05 * _pull, LOW - APART * (i + _up) + 0.035 * _tight + 0.004 * beat - 0.25 * (1.0 - wrap), 0.0)
		c.rotation_degrees = Vector3(0.0, tilt[1], tilt[0] - _side * 5.0 * _pull)
		c.scale = Vector3.ONE * (lerpf(1.6, 1.0, wrap) - 0.05 * _tight - 0.012 * beat + 0.06 * _pull)


## How near the jaws are to shutting, 0..1: it squeezes.
func squeeze(k: float) -> void:
	_tight = clampf(k, 0.0, 1.0)


## You pull at it: `side` -1 left .. 1 right.
func strain(side: float) -> void:
	_pull = 1.0
	_side = side


## Only `n` hold on: the rest snap off, the top one first.
func keep(n: int) -> void:
	while left > maxi(n, 0):
		var c: Node3D = _coils.pop_front()
		left -= 1
		_up += 1.0
		var dir := 1.0 if left % 2 == 0 else -1.0
		var tw := c.create_tween().set_parallel()
		tw.tween_property(c, "position", c.position + Vector3(0.35 * dir, -0.45, -0.1), SNAP).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(c, "rotation_degrees:z", c.rotation_degrees.z - 50.0 * dir, SNAP)
		tw.tween_property(c, "scale", c.scale * 1.7, SNAP).set_ease(Tween.EASE_OUT)
		tw.chain().tween_callback(c.queue_free)


## Lets go of you altogether.
func let_go() -> void:
	keep(0)
	get_tree().create_timer(SNAP + 0.05).timeout.connect(queue_free)


## A closed loop of tongue: broad and flat, a groove along it, a little uneven.
static func _band(grow: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEG:
		for k in SIDES:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var a: float = TAU * ((i + q[0]) % SEG) / SEG
				var b: float = TAU * ((k + q[1]) % SIDES) / SIDES
				var out := Vector3(sin(a), 0.0, -cos(a))
				var fat := 1.0 + 0.1 * sin(a * 5.0) + 0.05 * sin(a * 11.0 + 1.0)
				var n := (out * cos(b) + Vector3.UP * sin(b) * 0.6).normalized()
				var col := ToadTongue.COL.lerp(ToadTongue.TIP, 0.5 + 0.5 * sin(b))
				if absf(sin(b)) < 0.1:
					col = col.lerp(ToadTongue.GROOVE, 0.45)
				elif sin(b) < -0.5:
					col = col.darkened(0.3)
				st.set_normal(n)
				st.set_color(col)
				st.add_vertex(out * (RADIUS + 0.012 * sin(a * 3.0) + cos(b) * (0.016 * fat + grow)) + Vector3.UP * (sin(b) * (THICK * fat + grow) + 0.008 * sin(a * 4.0)))
	var mat := StandardMaterial3D.new()
	if grow > 0.0:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.05, 0.02, 0.03)
		mat.cull_mode = BaseMaterial3D.CULL_FRONT
	else:
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.35
		mat.emission_enabled = true
		mat.emission = Color(0.4, 0.13, 0.17)            # (as ToadTongue's)
		mat.cull_mode = BaseMaterial3D.CULL_BACK
	st.set_material(mat)
	return st.commit()
