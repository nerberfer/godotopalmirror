extends Node3D
## What the merchant was asked for on the floor before (Drayton, Dec 29 2026: "after ordering, the first room on the next floor could have
## a package from the merchant with your item"), in the start room. Interact opens it: the item goes into your bag, or lies there if that is full.
## The model comes from tools/models/package_rig.py. No class_name on purpose: Dungeon preloads it.

const MODEL := preload("res://assets/models/props/package.glb")
const WareModel := preload("res://scripts/World/ware_model.gd")
const PART_DROP := preload("res://scenes/pickups/part_drop.tscn")
const REACH := 2.0
const GLOW := Color(0.62, 0.9, 1.0)

var item: Dictionary = {}
var opened := false
var _inside := false
var _model: Node3D
var _tag: ReadableLabel
var _light: OmniLight3D


func _ready() -> void:
	add_to_group("Package")
	_model = MODEL.instantiate()
	add_child(_model)
	Outline.apply(_model)
	_tag = ReadableLabel.new()
	_tag.font_size = 12
	_tag.color = Color(1.0, 0.85, 0.4)
	_tag.show_within = 18.0
	_tag.full_size_at = 5.0
	_tag.position.y = 0.95
	add_child(_tag)
	_light = OmniLight3D.new()
	_light.light_color = GLOW
	_light.light_energy = 0.9
	_light.omni_range = 3.5
	_light.position = Vector3(0, 0.7, 0.7)
	add_child(_light)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var near := SphereShape3D.new()
	near.radius = REACH
	area.add_child(_shape(near, 0.9))
	add_child(area)
	area.body_entered.connect(_on_body.bind(true))
	area.body_exited.connect(_on_body.bind(false))
	var body := StaticBody3D.new()                       # solid to you only, as chests and the merchant are
	body.collision_layer = 64
	body.collision_mask = 0
	var box := BoxShape3D.new()
	box.size = Vector3(0.82, 0.4, 0.62)
	body.add_child(_shape(box, 0.2))
	add_child(body)
	_name_it()


func _shape(shape: Shape3D, y: float) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = y
	return cs


func _on_body(b: Node3D, inside: bool) -> void:
	if b is Player:
		_inside = inside
		_name_it()


func _name_it() -> void:
	_tag.text = "%s  Open" % Game.key_name("interact") if _inside else "Your Order"


func _process(_delta: float) -> void:
	if _inside and not opened and Game.interacted():
		open()


func open() -> void:
	opened = true
	_tag.visible = false
	var col := ItemDB.rarity_color(item)
	Sfx.play_at("chest_open", global_position)
	FX.debris(get_parent(), global_position + Vector3.UP * 0.35, Color("6a4a86"), 12, 2.2)
	FX.burst(get_parent(), global_position + Vector3.UP * 0.4, col, 18, 3.0)
	_light.light_color = col
	var shown := WareModel.loose(item.kind, item.type, int(item.get("rarity", 0)), 0.3, item.get("part", ""))      # it rises out of the wrapping, then it is with you
	shown.position.y = 0.3
	add_child(shown)
	if Game.add_to_bag(item):
		Sfx.play("part")
		get_tree().call_group("HUD", "show_pickup", "+ " + ItemDB.item_name(item), col)
	else:
		var d = PART_DROP.instantiate()
		d.item = item
		get_parent().add_child(d)
		d.global_position = global_position + global_transform.basis.z * 1.0
	(_model.find_child("Cord", true, false) as Node3D).visible = false
	var tw := create_tween()
	tw.tween_property(_model, "scale", Vector3(1.25, 0.08, 1.25), 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(shown, "position:y", 0.95, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(shown, "rotation:y", TAU, 1.1)
	tw.tween_property(shown, "scale", Vector3.ONE * 0.01, 0.25)
	tw.parallel().tween_property(_light, "light_energy", 0.0, 0.5)
	tw.tween_callback(queue_free)
