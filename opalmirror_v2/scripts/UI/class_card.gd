extends PanelContainer
## What a class is, beside its weapon stand in the hub: how it plays, its passive and what it starts with.
## No class_name on purpose: Hub preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const WIDE := 176.0

var _name: Label
var _desc: Label
var _passive: Label
var _kit: Label
var _tw: Tween


func _ready() -> void:
	add_theme_stylebox_override("panel", MenuArt.box(7))
	mouse_filter = MOUSE_FILTER_IGNORE
	grow_horizontal = GROW_DIRECTION_BEGIN
	grow_vertical = GROW_DIRECTION_END
	set_anchors_preset(PRESET_TOP_RIGHT)
	offset_left = -14.0
	offset_right = -14.0
	offset_top = 100.0               # (under the map)
	offset_bottom = 100.0
	visible = false
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 3)
	add_child(rows)
	_name = _line(rows, Game.FONT_HEAD, MenuArt.C_GOLD)
	_desc = _line(rows, Game.FONT_SMALL, MenuArt.C_TEXT)
	_passive = _line(rows, Game.FONT_SMALL, MenuArt.C_GOLD.lerp(MenuArt.C_TEXT, 0.4))
	_kit = _line(rows, Game.FONT_SMALL, MenuArt.C_DIM)


func _line(rows: Control, size_: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDE
	l.mouse_filter = MOUSE_FILTER_IGNORE
	rows.add_child(l)
	return l


## "" puts it away.
func show_class(id: String) -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween()
	if id == "":
		_tw.tween_property(self, "modulate:a", 0.0, 0.15)
		_tw.tween_callback(hide)
		return
	var c: Dictionary = ItemDB.CLASSES[id]
	_name.text = c.name
	_desc.text = c.desc
	_passive.text = c.passive
	var kit := ItemDB.starting_kit(id)
	_kit.text = "Starts with " + ", ".join(kit.values().filter(func(it): return it != null).map(func(it): return ItemDB.item_name(it)))
	if not visible:
		modulate.a = 0.0
	show()
	offset_left = offset_right
	offset_bottom = offset_top
	_tw.tween_property(self, "modulate:a", 1.0, 0.15)
