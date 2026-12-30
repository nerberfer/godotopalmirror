extends Node3D
## The flask in your hand while it's raised (Q): the equipped flask's model (WareModel), held by its neck in the class's
## right hand, in Weapon3D's own lit world. A swig tips it back over you.
## No class_name on purpose: the viewmodel preloads it.

const WareModel := preload("res://scripts/World/ware_model.gd")
const FlaskModel := preload("res://scripts/World/flask_model.gd")
const HAND := "res://assets/models/hands/hand_%s_r.glb"
const DEPTH := 1.05                 # metres from the camera while it's held ...
const DEPTH_SWIG := 0.72            # ... and at your mouth
const HELD := Vector3(-8, 24, 7)    # degrees
const SWIG := Vector3(78, 10, 26)
const NECK := 0.085                 # how far below the flask's top the fist closes
const SLOSH := 45.0                 # how hard a move throws the liquid, and a turn of your head
const SLOSH_TURN := 9.0
const HAND_TURN := 200.0            # the fist turned on the neck: the forearm runs back down to the bottom-right corner

var w3d: Weapon3D
var _look := ""
var _cork: Node3D
var _cls := ""
var _flask: Node3D
var _full := 0.0                    # how full it looks, 0..1
var _lean := Vector2.ZERO           # the liquid's surface, swinging back level after a move
var _lean_v := Vector2.ZERO
var _was := Vector3.INF
var _was_yaw := 0.0


## The flask for what's equipped now (null: none), with `left` of its doses in it, 0..1.
func build(item, left: float) -> void:
	var empty := left <= 0.0
	_full = left
	if _flask:
		FlaskModel.fill(_flask, left)
	var look := "" if item == null else "%s %s %s" % [item.type, empty, item.get("rusted", false)]
	if look == _look and _cls == Game.player_class:
		return
	_look = look
	_cls = Game.player_class
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_flask = null
	if item == null:
		return
	var f := WareModel.raw("flask", item.type)
	if empty:
		WareModel.drain(f)
	if item.get("rusted", false):
		WareModel.tint(f, ItemDB.RUST_TINT)
	add_child(f)
	_flask = f
	FlaskModel.fill(f, _full)
	_cork = f.find_child("SolidCork", true, false)
	var hand := Weapon3D.stocked(HAND % _cls).instantiate() as Node3D
	Outline.apply(hand, ["*"])
	for mat in WareModel.mats(hand):
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	hand.basis = Basis(Vector3.UP, deg_to_rad(HAND_TURN))
	hand.position.y = -NECK
	add_child(hand)


## px: where it sits on screen, in the view's pixels. sw: 0..1 through a swig.
func pose(px: Vector2, sw: float) -> void:
	if not w3d.cam:
		return
	if _cork:
		_cork.visible = sw < 0.08 and _full > 0.0  # (pulled as you raise it)
	var q := Quaternion.from_euler(HELD * (PI / 180.0)).slerp(Quaternion.from_euler(SWIG * (PI / 180.0)), sw)
	var b := Basis(q)
	# (it turns about its middle, 14 cm below its top)
	transform = Transform3D(b, w3d.cam.project_position(px, lerpf(DEPTH, DEPTH_SWIG, sw)) - b * Vector3(0, -0.14, 0))
	_slosh(get_process_delta_time())


## The surface tips away from where the flask is pushed and swings back.
func _slosh(dt: float) -> void:
	if not _flask or dt <= 0.0:
		return
	var at := global_transform * Vector3(0, -0.2, 0)
	var move := (at - _was) / dt if _was.is_finite() and dt < 0.1 else Vector3.ZERO
	_was = at
	var turn := 0.0
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	if p:
		var yaw: float = p.get_node("Head").global_rotation.y
		turn = clampf(angle_difference(_was_yaw, yaw) / dt, -6.0, 6.0)
		_was_yaw = yaw
	_lean_v += (Vector2(move.x + move.y * 0.4, move.z).limit_length(2.0) * -SLOSH + Vector2(turn * SLOSH_TURN, 0) - _lean * 130.0 - _lean_v * 5.0) * minf(dt, 0.033)
	_lean = (_lean + _lean_v * minf(dt, 0.033)).limit_length(0.5)
	FlaskModel.set_all(_flask, "slosh", Vector3(_lean.x, 0, _lean.y))
