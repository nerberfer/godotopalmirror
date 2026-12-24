extends CanvasLayer
## What the practice arena's two menus share (lesson_screen.gd, practice_screen.gd): the page, its title and way out, and the class
## and weapon you take in. No class_name on purpose: the HUD preloads them.

const Art := preload("res://scripts/UI/hud_art.gd")
const MenuArt := preload("res://scripts/UI/menu_art.gd")
const SIZE := Vector2(452, 252)
const LOOK := {"saturation": 0.3, "tint": Color(0.62, 0.56, 0.54), "left": 0.97, "left_reach": 1.6}
const LINE := 16.0

var cls := ""
var head := ""
var cls_btn: Button
var head_btn: Button
var root: Control


func build(title_text: String) -> void:
	layer = 14
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var back := MenuArt.backdrop(LOOK)
	add_child(back)
	root = Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(root)
	root.set_anchors_preset(Control.PRESET_CENTER)
	root.offset_left = -SIZE.x * 0.5
	root.offset_top = -SIZE.y * 0.5
	root.offset_right = SIZE.x * 0.5
	root.offset_bottom = SIZE.y * 0.5
	var title := MenuArt.title(title_text, Game.FONT_TITLE)
	title.position = Vector2(0, -6)
	root.add_child(title)
	var out := MenuArt.text_button("Back", Game.FONT_BODY, MenuArt.C_DIM)
	root.add_child(out)
	out.position = Vector2(SIZE.x - 34, -2)
	out.pressed.connect(close)


## What you take in: the class you are and the weapon you last practiced with.
func take_yours() -> void:
	cls = Game.player_class
	head = Game.practice.head


func words(text: String, at: Vector2, size: int, color: Color = MenuArt.C_TEXT, wide: float = 0.0) -> Label:
	var l := MenuArt.label(text, size, color)
	if wide > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = wide
		l.add_theme_constant_override("line_spacing", -2)
	root.add_child(l)
	l.position = at
	l.size.x = wide
	return l


## Class and Weapon, one under the other.
func kit_rows(at: Vector2) -> void:
	cls_btn = cycle("Class", at, func(by: int):
		var ids: Array = ItemDB.CLASSES.keys()
		set_class(ids[posmod(ids.find(cls) + by, ids.size())]))
	head_btn = cycle("Weapon", at + Vector2(0, LINE), func(by: int):
		var ids: Array = ItemDB.HEADS.keys()
		head = ids[posmod(ids.find(head) + by, ids.size())])


func set_class(id: String) -> void:
	cls = id
	head = ItemDB.CLASSES[cls].kit.head


func choice(text: String, at: Vector2) -> HBoxContainer:
	words(text, at, Game.FONT_BODY, MenuArt.C_DIM)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	root.add_child(row)
	row.position = at + Vector2(62, 0)
	return row


## A value you step through: a click takes the next one, the arrows either way.
func cycle(text: String, at: Vector2, turn: Callable) -> Button:
	var row := choice(text, at)
	var step := func(by: int) -> void:
		turn.call(by)
		show_all()
	var back := MenuArt.text_button("<", Game.FONT_BODY, MenuArt.C_TEXT)
	back.pressed.connect(step.bind(-1))
	var b := MenuArt.text_button("", Game.FONT_BODY, MenuArt.C_TEXT)
	b.custom_minimum_size.x = 62
	b.pressed.connect(step.bind(1))
	var on := MenuArt.text_button(">", Game.FONT_BODY, MenuArt.C_TEXT)
	on.pressed.connect(step.bind(1))
	for c: Control in [back, b, on]:
		c.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
		row.add_child(c)
	return b


## Each page's own.
func show_all() -> void:
	pass


func close() -> void:
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_action_pressed("quit"):
		close()
	get_viewport().set_input_as_handled()              # nothing under it hears the keys
