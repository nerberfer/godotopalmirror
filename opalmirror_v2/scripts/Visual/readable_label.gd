extends Node3D
class_name ReadableLabel
## In-world text (damage numbers, elite nameplates, sandbox signs) that stays crisp.
##
## The 3D world renders at low resolution, so text drawn *in* it turns to mush. Instead
## this node lives in the world for position only and draws a Label on a
## full-resolution overlay in the HUD (group "WorldTextLayer"), pinned to where
## it sits on screen. Glyphs are always drawn at one crisp size; the label is then
## scaled smoothly with distance (like 3D text: smaller when further away), capped
## up close, and only shown within `show_within` metres. Hidden behind walls
## (unless `occlude` is false).

var text := "":
	set(v):
		text = v
		if _label is Label:
			(_label as Label).text = v
			_label.reset_size()
var color := Color.WHITE
var alpha := 1.0                 # tween-able fade
var pop := 1.0                   # tween-able size multiplier (crit punch)
var font_size := 9               # size in old pixel-font terms (Game.font_px converts it)
var show_within := 12.0          # metres
var full_size_at := 4.0          # distance (m) at which it's drawn at font_size; smaller beyond
var max_scale := 1.25            # cap when very close
var occlude := true

var _label: Control


func _ready() -> void:
	var layer := get_tree().get_first_node_in_group("WorldTextLayer") as Control
	if layer == null:
		return
	_label = _make()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.visible = false
	layer.add_child(_label)
	_label.reset_size()


## The control it draws: one label (EnemyTag makes a row of icons and labels).
func _make() -> Control:
	var l := Label.new()
	l.text = text
	_style(l)
	return l


func _style(l: Label) -> void:
	l.add_theme_font_override("font", Game.ui_font)
	l.add_theme_font_size_override("font_size", Game.font_px(font_size))
	l.add_theme_constant_override("outline_size", 2)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.03, 1.0))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _exit_tree() -> void:
	if _label and is_instance_valid(_label):
		_label.queue_free()
	_label = null


func _process(_delta: float) -> void:
	if _label == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_visible_in_tree() or cam.is_position_behind(global_position):
		_label.visible = false
		return
	var d := cam.global_position.distance_to(global_position)
	# fade in over the outer quarter of the range
	var a := alpha * clampf((show_within - d) / (show_within * 0.25), 0.0, 1.0)
	if a <= 0.01:
		_label.visible = false
		return
	if occlude:
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, global_position, 1)
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			_label.visible = false
			return
	var sub_size := Vector2(get_viewport().get_visible_rect().size)
	var layer_size := (_label.get_parent() as Control).get_viewport_rect().size
	var screen := cam.unproject_position(global_position) / sub_size * layer_size
	var k := minf(max_scale, full_size_at / maxf(d, 0.1)) * pop
	_label.pivot_offset = _label.size * 0.5
	_label.scale = Vector2.ONE * k
	_label.position = (screen - _label.size * 0.5).round()
	_label.modulate = Color(color, a)
	_label.visible = true
