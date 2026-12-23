extends Node3D
## A workbench (Drayton, Dec 23 2026): one near the exit of every floor from the second, before the boss on boss floors.
## Interact moves a status from an old item to a better one (scripts/UI/workbench_screen.gd). It works once; the finished
## item shows on it for a moment. The model's front is +Z; its empty nodes Old and New are where the two items lie.
## No class_name on purpose: its users preload it.

const MODEL := preload("res://assets/models/props/workbench.glb")
const WareModel := preload("res://scripts/World/ware_model.gd")
const SIZE := Vector3(1.9, 1.0, 0.8)     # what you bump into
const REACH := 2.0
const TAG_Y := 1.75
const GLOW := Color(0.62, 0.9, 1.0)

var used := false
var _inside := false
var _tag: ReadableLabel
var _light: OmniLight3D
var _model: Node3D


func _ready() -> void:
	add_to_group("Workbench")
	_model = MODEL.instantiate()
	add_child(_model)
	Outline.apply(_model)
	_tag = ReadableLabel.new()
	_tag.text = "Workbench"
	_tag.font_size = 12
	_tag.color = Color(1.0, 0.85, 0.4)
	_tag.show_within = 14.0
	_tag.full_size_at = 5.0
	_tag.position.y = TAG_Y
	add_child(_tag)
	_light = OmniLight3D.new()
	_light.light_color = GLOW
	_light.light_energy = 0.9
	_light.omni_range = 4.0
	_light.position = Vector3(0, 1.5, 0.5)
	add_child(_light)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	area.position.y = 0.9
	area.add_child(_shape(Vector3(SIZE.x + 1.2, 1.8, REACH * 2.0)))
	add_child(area)
	area.body_entered.connect(_on_body.bind(true))
	area.body_exited.connect(_on_body.bind(false))
	var body := StaticBody3D.new()                       # solid to you only, as chests and the merchant are
	body.collision_layer = 64
	body.collision_mask = 0
	body.position.y = SIZE.y * 0.5
	body.add_child(_shape(SIZE))
	add_child(body)


func _shape(size: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = size
	return cs


func _on_body(body: Node3D, inside: bool) -> void:
	if body is Player:
		_inside = inside
		_name_it()


func _name_it() -> void:
	_tag.visible = not used
	_tag.text = "%s  Move a status" % Game.key_name("interact") if _inside else "Workbench"


func _process(_delta: float) -> void:
	if _inside and not used and not get_tree().paused and Input.is_action_just_pressed("interact"):
		get_tree().call_group("HUD", "show_workbench", _made)


## The status has moved: a flash of its colour, and what you made lies on the bench.
func _made(old: Dictionary, item: Dictionary) -> void:
	used = true
	_name_it()
	var themes := ItemDB.item_roles(old).keys()
	var col: Color = ItemDB.theme_color(themes[0]) if not themes.is_empty() else GLOW
	var spot := _model.find_child("New", true, false) as Node3D
	Sfx.play_at("workbench_make", spot.global_position)
	FX.burst(get_parent(), spot.global_position + Vector3.UP * 0.1, col, 22, 2.6)
	var ware := WareModel.loose(item.kind, item.type)
	ware.scale = Vector3.ONE * 0.7
	spot.add_child(ware)
	var tw := create_tween()                             # (then it is with you)
	tw.tween_property(ware, "scale", Vector3.ONE * 0.01, 0.25).set_delay(1.1)
	tw.tween_callback(ware.queue_free)
	_light.light_color = col
	_light.light_energy = 4.0
	create_tween().tween_property(_light, "light_energy", 0.35, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
