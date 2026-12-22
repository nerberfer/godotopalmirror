extends Control
## The pause menu, in the title screen's style over the drained, darkened game (Drayton, Dec 22 2026).
## No class_name on purpose: the HUD preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const MenuList := preload("res://scripts/UI/menu_list.gd")
const LOOK := {"saturation": 0.45, "tint": Color(0.85, 0.77, 0.72), "left": 0.88, "left_reach": 0.62}
const FADE := 0.12

var list: MenuList
var _back: ColorRect
var _where: Label
var _tw: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_back = MenuArt.backdrop(LOOK)
	add_child(_back)
	var title := MenuArt.title("Paused", 34)
	title.position = Vector2(34, 20)
	_back.add_child(title)
	_where = MenuArt.label("", 9, MenuArt.C_TEXT.darkened(0.08))
	_where.position = Vector2(38, 70)
	_back.add_child(_where)
	list = MenuList.new()
	list.position = Vector2(30, 128)
	_back.add_child(list)


## Fades in over the game; `back` (from Settings) shows it at once, on the row you left.
func open(back: bool = false) -> void:
	visible = true
	if back:
		return
	var s := int(Game.run_time)
	_where.text = "Sandbox" if Game.sandbox else "Floor %d  ·  %s  ·  %d:%02d" % [Game.floor_num,
			LevelTheme.THEMES[LevelTheme.for_floor(Game.floor_num)].name, s / 60, s % 60]
	list.start()
	if _tw:
		_tw.kill()
	modulate.a = 0.0
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 1.0, FADE)
