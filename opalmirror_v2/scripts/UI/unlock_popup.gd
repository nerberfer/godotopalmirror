extends CanvasLayer
## Says what a save has just opened, and when you will use it (Drayton, Dec 29 2026: "we need some sort of popup to inform the player of
## its unlock and when they will see it in the next run"): the skill tree, or a class; and after the first run, that the opal pool comes next. One after another when there are more.
## No class_name on purpose: the HUD preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const Medal := preload("res://scripts/UI/opal_medal.gd")
const WIDE := 262.0

signal done(see: bool)           # all said; `see`: the last one's other button was pressed

var showing := ""                # "tree", "pool" or a class
var on_btn: Button
var see_btn: Button
var _left: Array = []
var _medal: Medal
var _title: Label
var _says: Label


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
	col.add_theme_constant_override("separation", 7)
	panel.add_child(col)
	_medal = Medal.new()
	_medal.radius = 26.0
	_medal.mine = true
	_medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_medal.custom_minimum_size = Vector2(WIDE, 58)
	col.add_child(_medal)
	_title = MenuArt.title("", Game.FONT_TITLE)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	_says = MenuArt.label("", Game.FONT_BODY)
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_says.custom_minimum_size.x = WIDE
	_says.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_says)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	col.add_child(row)
	see_btn = MenuArt.text_button("See the Tree", Game.FONT_HEAD, MenuArt.C_GOLD)
	see_btn.pressed.connect(_next.bind(true))
	on_btn = MenuArt.text_button("Continue", Game.FONT_HEAD, MenuArt.C_TEXT)
	on_btn.pressed.connect(_next.bind(false))
	for b in [see_btn, on_btn]:
		row.add_child(b)


## `what`: classes, "tree", then "pool" (they lead on from here, so they come last).
func open(what: Array) -> void:
	_left = what.duplicate()
	visible = true
	_show()


func _show() -> void:
	showing = _left.pop_front()
	var tree := showing == "tree"
	var mine: String = ItemDB.CLASSES[Game.player_class].name
	on_btn.text = "Continue"
	if showing == "pool":
		_title.text = "The Opal Pool"
		_says.text = "You have %d opal. Spend it here on unlocks that last for every run after this.\n\nThe skill tree comes first." % int(Game.progress.get("opal", 0))
		on_btn.text = "To the Pool"
	elif tree:
		_title.text = "Skill Tree Unlocked"
		if Game.hub:
			_says.text = "Your %s skills are open. In your next run, every level gives points to spend on them at the mirror between floors." % mine
			if _left.is_empty():
				_says.text += "\n\nThe opal pool now sells more of the tree, and more goes on sale there as you play."
		elif Game.level_screen:
			_says.text = "Your %s skills are open. Every level gives points to spend on them here, at the mirror between floors." % mine
		else:
			_says.text = "Your %s skills are open. Every level this run gives points to spend on them at the mirror between floors." % mine
	else:
		var c: Dictionary = ItemDB.CLASSES[showing]
		_title.text = "%s Unlocked" % c.name
		_says.text = "%s\n\nPick it at the mirror for your next run. The %s and %s now drop for every class." % [c.desc,
				ItemDB.HEADS[c.kit.head].name, ItemDB.HAFTS[c.kit.haft].name]
	_medal.picture = "res://assets/weapons/icons/gem_opal.png" if showing == "pool" else showing
	_medal.color = Medal.C_OPAL if showing == "pool" else Color("ffc94d") if tree else Color("e6e9f2")
	_medal.flash()
	see_btn.visible = tree and _left.is_empty() and not Game.level_screen     # (there it comes next anyway)
	Sfx.play("skill_unlock")
	Game.pad.select_control.call_deferred(see_btn if see_btn.visible else on_btn)


func _next(see: bool) -> void:
	if not _left.is_empty():
		_show()
		return
	visible = false
	done.emit(see)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_action_pressed("quit"):
		_next(false)
	get_viewport().set_input_as_handled()              # nothing under it hears the keys
