extends StaticBody3D
class_name HydraHedge
## The ring of brambles round the Thorn Hydra's heart in its last phase (HydraBoss): a wall you can see over the top of and
## between the canes of, but not walk or strike through. It bows flat while the heart is open and stands up again once
## you are outside it. No damage: it is only in the way.

const R := 3.3
const N := 15
const TALL := 2.7                # the collider: over any jump, short of a mantle
const SOIL := Color(0.36, 0.28, 0.2)

var _canes: Array[Node3D] = []
var _shape: Array[CollisionShape3D] = []
var _up := 0.0
var _to := 1.0
var _t := 0.0
var _gone := false


func setup(at: Vector3) -> void:
	collision_layer = 1
	collision_mask = 0
	global_position = at
	var src := HydraBoss.PARTS.instantiate()
	Outline.apply(src)
	for i in N:
		var a := i * TAU / N
		var out := Vector3(sin(a), 0.0, cos(a))
		var part := src.find_child("Briar%d" % (i % 3), true, false).duplicate() as MeshInstance3D
		add_child(part)
		part.position = out * (R + 0.12 * (i % 2))
		part.rotation.y = a + (PI if i % 4 == 1 else 0.0)
		part.scale = Vector3(0.95, 0.001, 0.95)
		_canes.append(part)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TAU * R / N + 0.15, TALL, 0.55)
		cs.shape = box
		cs.position = out * R + Vector3.UP * TALL * 0.5
		cs.rotation.y = a
		cs.disabled = true
		add_child(cs)
		_shape.append(cs)
	src.free()
	Sfx.play_at("hydra_hedge", at, 2.0)


func inside(p: Vector3) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() < R + 0.2


## Standing, with you on the far side of it.
func shut_out(p: Node3D) -> bool:
	return _to > 0.5 and p != null and not inside(p.global_position)


## Lies down out of your way.
func bow() -> void:
	_to = 0.22


func stand() -> void:
	_to = 1.0


func wither() -> void:
	_to = 0.0
	_gone = true


func _process(delta: float) -> void:
	_t += delta
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	var clear := p == null or Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length() > R + 1.0
	var to := _to
	if _to > 0.5 and _up < 0.5 and not clear:
		to = minf(_up, 0.22)                             # never up through you
	var was := _up
	_up = move_toward(_up, to, delta * (2.4 if to > _up else 1.8))
	for i in _canes.size():
		var u := clampf(_up * 1.35 - 0.35 * float((i * 7) % N) / N, 0.0, 1.0)
		var over := u + 0.12 * sin(u * PI) if to > 0.5 else u
		_canes[i].scale = Vector3(0.95, maxf(over * 1.12, 0.001), 0.95)
		_canes[i].rotation.z = 0.02 * sin(_t * 1.6 + i * 1.9)
		if to > was and randf() < delta * 4.0:
			FX.debris(get_parent(), _canes[i].global_position + Vector3.UP * 0.2, SOIL, 5, 3.5, 0.15, -10.0, 0.5)
	for cs in _shape:
		cs.disabled = _up < 0.6
	if _gone and _up <= 0.001:
		queue_free()
