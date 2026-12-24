class_name HubStation
extends Node3D
## One thing you use in the hub: a name over it that turns into what Interact does while you stand by it.

signal used
signal near(on: bool)

var title := ""
var prompt := ""                 # "" = nothing to press, only its name
var tag_y := 2.0
var reach := 2.2
var ahead := 0.0                 # how far in front of it you use it from
var inside := false
var tag: ReadableLabel


func _ready() -> void:
	tag = ReadableLabel.new()
	tag.font_size = 12
	tag.color = Color(1.0, 0.85, 0.4)
	tag.show_within = 16.0
	tag.full_size_at = 5.0
	tag.position.y = tag_y
	add_child(tag)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var cs := CollisionShape3D.new()
	var round_ := CylinderShape3D.new()
	round_.radius = reach
	round_.height = 3.0
	cs.shape = round_
	area.add_child(cs)
	area.position = Vector3(0, 1.5, ahead)
	add_child(area)
	area.body_entered.connect(_on_body.bind(true))
	area.body_exited.connect(_on_body.bind(false))
	refresh()


func refresh() -> void:
	tag.text = "%s  %s" % [Game.key_name("interact"), prompt] if inside and prompt != "" else title


func _on_body(body: Node3D, on: bool) -> void:
	if body is Player:
		inside = on
		refresh()
		near.emit(on)


func _process(_delta: float) -> void:
	if inside and prompt != "" and not get_tree().paused and Input.is_action_just_pressed("interact"):
		used.emit()
