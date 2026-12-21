extends StaticBody3D
class_name PitGate
## A portcullis across one of the boss pit's doorways (RuinBuilder.pit_gates). It is down until every
## other enemy on the floor is dead (Dungeon._check_pit), then grinds up into the lintel, leaving its
## spikes showing. Walk up to it while it's shut and it says how many are left.

const W := RuinGraph.DOOR_W
const H := 4.0                # the doorway's height (RuinBuilder.DOOR_H)
const BAR := 0.12
const BARS := 8
const STRAPS := [0.7, 1.7, 2.7, 3.7]
const UP := 3.6               # how far it rises
const RISE_TIME := 2.4
const CLEAR := 2.5            # risen this far, you can walk under it (you stand 2.3 m)

var left := Callable()        # how many enemies still hold it shut
var up := 0.0:                # how far it has risen (m)
	set(v):
		up = v
		_pose()
var _bars: Array[MeshInstance3D] = []
var _spikes: Array[MeshInstance3D] = []
var _straps: Array[MeshInstance3D] = []
var _shape: CollisionShape3D
var _opening := false
var _near := false


## at: the middle of the doorway's sill; out: the way out of the pit.
func setup(at: Vector3, out: Vector3, open_now: bool) -> void:
	collision_layer = 1
	collision_mask = 0
	var t := out.cross(Vector3.UP).normalized()
	global_transform = Transform3D(Basis(t, Vector3.UP, t.cross(Vector3.UP)), at)
	var bar := BoxMesh.new()
	bar.size = Vector3(BAR, 1.0, BAR)
	var spike := CylinderMesh.new()
	spike.top_radius = BAR * 0.95
	spike.bottom_radius = 0.0
	spike.height = 0.22
	spike.radial_segments = 4
	spike.rings = 0
	var strap := BoxMesh.new()
	strap.size = Vector3(W, 0.17, 0.08)
	for k in BARS:
		var x := -W * 0.5 + W * (k + 0.5) / BARS
		_bars.append(_part(bar, Vector3(x, 0, 0)))
		_spikes.append(_part(spike, Vector3(x, 0, 0)))
	for y in STRAPS:
		_straps.append(_part(strap, Vector3(0, y, -BAR * 0.8)))
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(W + 0.2, H + 0.4, 0.3)
	_shape.shape = box
	_shape.position = Vector3.UP * (H + 0.4) * 0.5
	add_child(_shape)
	if open_now:
		_opening = true
		_shape.disabled = true
		up = UP
		return
	_pose()
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var cs := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 3.0
	cs.shape = ball
	cs.position = Vector3.UP
	area.add_child(cs)
	add_child(area)
	area.body_entered.connect(_on_near.bind(true))
	area.body_exited.connect(_on_near.bind(false))


func _part(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = PropMesh.iron
	mi.position = at
	add_child(mi)
	return mi


## The bars shorten from below and the straps vanish as they reach the lintel, so nothing pokes
## out of the wall above.
func _pose() -> void:
	var foot := up + 0.2
	if up >= CLEAR and not _shape.disabled:
		_shape.set_deferred("disabled", true)
	for mi in _bars:
		mi.scale.y = maxf(H - foot, 0.01)
		mi.position.y = (H + foot) * 0.5
	for mi in _spikes:
		mi.position.y = foot - 0.11
	for k in _straps.size():
		_straps[k].position.y = STRAPS[k] + up
		_straps[k].visible = _straps[k].position.y < H - 0.05


func open() -> void:
	if _opening:
		return
	_opening = true
	if _near:
		get_tree().call_group("HUD", "set_prompt", "")
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(self, "up", 0.25, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)      # it jerks free...
	tw.tween_property(self, "up", UP, RISE_TIME - 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)   # ... and grinds up


func _on_near(body: Node3D, inside: bool) -> void:
	if not (body is Player) or _opening:
		return
	_near = inside
	var n: int = left.call() if left.is_valid() else 0
	get_tree().call_group("HUD", "set_prompt", ("The pit is sealed: slay %d more" % n) if inside else "")
