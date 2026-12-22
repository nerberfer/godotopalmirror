extends Control
## A column of menu rows as on the title screen: the row under the mouse, the controller or the keyboard focus steps
## right, turns torch gold and gets the amber bar and a diamond. No class_name on purpose: the menus preload it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const PITCH := 19.0
const ROW := Vector2(150, 18)

var rows: Array[Dictionary] = []      # {button, label, bar, mark, gold}
var hot := -1


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func add(text: String, on_press: Callable) -> Button:
	var i := rows.size()
	var b := MenuArt.flat_button(ROW)
	b.position = Vector2(0, i * PITCH)
	add_child(b)
	var bar := MenuArt.bar(Vector2(110, 15))
	bar.position = Vector2(-6, -3)
	b.add_child(bar)
	var l := MenuArt.label(text, 13)
	var gold := MenuArt.letter_mat(l)
	b.add_child(l)
	var mark := MenuArt.label("◆", 6, MenuArt.C_MARK)
	b.add_child(mark)
	b.mouse_entered.connect(set_hot.bind(i))
	b.focus_entered.connect(set_hot.bind(i))
	b.pressed.connect(on_press)
	rows.append({"button": b, "label": l, "bar": bar, "mark": mark, "gold": gold})
	set_hot(maxi(hot, 0))
	return b


func set_hot(i: int) -> void:
	hot = i
	for k in rows.size():
		var it := rows[k]
		var on := k == i
		(it.bar as Control).visible = on
		(it.mark as Control).visible = on
		var l := it.label as Label
		l.position = Vector2(10.0 if on else 4.0, -3)
		var mark := it.mark as Control
		var lh := l.get_minimum_size()
		mark.position = Vector2(l.position.x + lh.x + 4, l.position.y + (lh.y - mark.get_minimum_size().y) * 0.5)
		l.material = it.gold if on else null
		l.add_theme_color_override("font_color", Color.WHITE if on else MenuArt.C_TEXT.darkened(0.12))


## Back to the first row (a menu opening): the controller starts there too.
func start() -> void:
	set_hot(0)
	Game.pad.select_control.call_deferred(rows[0].button)


## Show or hide a row; the ones after it close up.
func show_row(i: int, on: bool) -> void:
	(rows[i].button as Control).visible = on
	var y := 0.0
	for it in rows:
		var b := it.button as Control
		b.position.y = y
		if b.visible:
			y += PITCH
