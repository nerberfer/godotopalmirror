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
var _dev_floor := 5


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


## In the hub, bottom left: "Developer run: floor < 5 >" starts a run on any floor with a typical build (best-run
## records off); below 1, on a test floor (Game.start_test).
func add_dev_row() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	_back.add_child(row)
	row.grow_horizontal = GROW_DIRECTION_END
	row.grow_vertical = GROW_DIRECTION_BEGIN
	row.set_anchors_preset(PRESET_BOTTOM_LEFT)
	row.offset_left = 34
	row.offset_right = 34
	row.offset_top = -12
	row.offset_bottom = -12
	var num := MenuArt.label(str(_dev_floor), 8, MenuArt.C_TEXT)
	num.custom_minimum_size.x = 20
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var step := func(d: int) -> void:
		_dev_floor = clampi(_dev_floor + d, 0, LevelTheme.ROUTE_FLOORS)
		num.text = str(_dev_floor) if _dev_floor > 0 else "test"
	var go := MenuArt.text_button("Developer run:  floor", Game.FONT_SMALL, MenuArt.C_DIM)
	go.pressed.connect(func():
		if _dev_floor == 0:
			Game.start_test()
			return
		Game.dev_floor = _dev_floor
		Game.dev_start = true
		Game.start_run())
	var less := MenuArt.text_button("<", Game.FONT_SMALL, MenuArt.C_DIM)
	less.pressed.connect(step.bind(-1))
	var more := MenuArt.text_button(">", Game.FONT_SMALL, MenuArt.C_DIM)
	more.pressed.connect(step.bind(1))
	for c: Control in [go, less, num, more]:
		row.add_child(c)


## Fades in over the game; `back` (from Settings) shows it at once, on the row you left.
func open(back: bool = false) -> void:
	visible = true
	if back:
		return
	var s := int(Game.run_time)
	_where.text = "Save %d%s" % [Game.slot, "  ·  testing, everything unlocked" if Game.Unlocks.test_save(Game.slot) else ""] if Game.hub else "Combat practice" if not Game.practice.is_empty() else "Test floor" if Game.sandbox else "Floor %d  ·  %s  ·  %d:%02d" % [Game.floor_num,
			LevelTheme.THEMES[LevelTheme.for_floor(Game.floor_num)].name, s / 60, s % 60]
	list.start()
	if _tw:
		_tw.kill()
	modulate.a = 0.0
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 1.0, FADE)
