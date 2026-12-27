extends CanvasLayer
## The hub's mirror asks once more when this save has never tried combat practice or begun a run (Drayton, Dec 24 2026: "trying the
## mirror before the combat practice should lead to an 'are you sure' style popup", and you can still do a run without it).
## No class_name on purpose: the HUD preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const WIDE := 268.0

signal closed                    # backed out
signal anyway

var practice_btn: Button
var anyway_btn: Button


func _ready() -> void:
	layer = 14
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuArt.box(14))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	dim.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	var title := MenuArt.title("Begin without practice?", Game.FONT_TITLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var says := MenuArt.label("You haven't tried combat practice yet. Fights here are about timing, and a short guided one teaches you how they work.", Game.FONT_BODY)
	says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	says.custom_minimum_size.x = WIDE
	says.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(says)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	col.add_child(row)
	practice_btn = MenuArt.text_button("Combat Practice", Game.FONT_HEAD, MenuArt.C_GOLD)
	practice_btn.pressed.connect(Game.go_practice)
	anyway_btn = MenuArt.text_button("Begin Anyway", Game.FONT_HEAD, MenuArt.C_TEXT)
	anyway_btn.pressed.connect(func():
		visible = false
		anyway.emit())
	for b in [practice_btn, anyway_btn]:
		row.add_child(b)


## Is there anything to ask this save?
static func due() -> bool:
	return not Game.progress.get("practiced", false) and int(Game.progress.get("runs", 0)) == 0


func open() -> void:
	visible = true
	Game.pad.select_control.call_deferred(practice_btn)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_action_pressed("quit"):
		visible = false
		closed.emit()
	get_viewport().set_input_as_handled()              # nothing under it hears the keys
