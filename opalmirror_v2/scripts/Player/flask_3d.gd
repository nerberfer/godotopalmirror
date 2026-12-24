extends Node3D
## The flask in your hand while it's raised (Q): the equipped flask's model (WareModel), held by its neck in the class's
## right hand, in Weapon3D's own lit world. A swig tips it back over you.
## No class_name on purpose: the viewmodel preloads it.

const WareModel := preload("res://scripts/World/ware_model.gd")
const HAND := "res://assets/models/hands/hand_%s_r.glb"
const DEPTH := 1.05                 # metres from the camera while it's held ...
const DEPTH_SWIG := 0.72            # ... and at your mouth
const HELD := Vector3(-8, 24, 7)    # degrees
const SWIG := Vector3(78, 10, 26)
const NECK := 0.085                 # how far below the flask's top the fist closes
const HAND_TURN := 200.0            # the fist turned on the neck: the forearm runs back down to the bottom-right corner

var w3d: Weapon3D
var _look := ""
var _cork: Node3D
var _cls := ""


## The flask for what's equipped now (null: none).
func build(item, empty: bool) -> void:
	var look := "" if item == null else "%s %s %s" % [item.type, empty, item.get("rusted", false)]
	if look == _look and _cls == Game.player_class:
		return
	_look = look
	_cls = Game.player_class
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if item == null:
		return
	var f := WareModel.raw("flask", item.type)
	if empty:
		WareModel.drain(f)
	if item.get("rusted", false):
		WareModel.tint(f, ItemDB.RUST_TINT)
	add_child(f)
	_cork = f.find_child("*_cork", true, false)
	var hand := (load(HAND % _cls) as PackedScene).instantiate() as Node3D
	Outline.apply(hand)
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
		_cork.visible = sw < 0.08                  # (pulled as you raise it)
	var q := Quaternion.from_euler(HELD * (PI / 180.0)).slerp(Quaternion.from_euler(SWIG * (PI / 180.0)), sw)
	var b := Basis(q)
	# (it turns about its middle, 14 cm below its top)
	transform = Transform3D(b, w3d.cam.project_position(px, lerpf(DEPTH, DEPTH_SWIG, sw)) - b * Vector3(0, -0.14, 0))
