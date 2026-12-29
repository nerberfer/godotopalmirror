extends Control
## The title screen's three save files (Drayton, Dec 24 2026): each row names the save and what it holds; the one under
## the mouse, controller or keyboard focus turns torch gold as in MenuList and shows Delete, which asks first in the row.
## No class_name on purpose: the title screen preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
const Unlocks := preload("res://scripts/Important/unlocks.gd")
const ROW := Vector2(214, 33)
const PITCH := 36.0

signal picked(i: int)

var rows: Array[Dictionary] = []      # {row, button, bar, name, gold, info, wins, del, yes, no, empty}
var hot := -1
var _asking := -1                     # the row asking whether to delete


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for i in SaveSlots.COUNT:
		_add_row(i)


func _add_row(i: int) -> void:
	var row := Control.new()
	row.position = Vector2(0, i * PITCH)
	row.size = ROW
	row.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(row)
	var b := MenuArt.flat_button(ROW)
	b.focus_mode = FOCUS_NONE
	row.add_child(b)
	var bar := MenuArt.bar(ROW - Vector2(0, 2))
	b.add_child(bar)
	var name_l := MenuArt.label("Save %d%s" % [i + 1, "  (testing)" if Unlocks.test_save(i + 1) else ""], 13)
	name_l.position = Vector2(8, 0)
	b.add_child(name_l)
	var gold := MenuArt.letter_mat(name_l)
	var info := MenuArt.label("", 9, MenuArt.C_DIM)
	info.position = Vector2(9, 16)
	b.add_child(info)
	var del := _small("Delete")
	del.position = Vector2(142, 2)
	row.add_child(del)
	var yes := _small("Yes")
	yes.position = Vector2(92, 16)
	row.add_child(yes)
	var no := _small("No")
	no.position = Vector2(122, 16)
	row.add_child(no)
	for c: Control in [b, del, yes, no]:
		c.mouse_entered.connect(set_hot.bind(i))
	b.pressed.connect(func():
		if _asking == i:                          # the row itself never answers the question
			return
		picked.emit(i + 1))
	del.pressed.connect(_ask.bind(i))
	no.pressed.connect(_ask.bind(-1))
	yes.pressed.connect(func():
		SaveSlots.erase(i + 1)
		_ask(-1))
	rows.append({"row": row, "button": b, "bar": bar, "name": name_l, "gold": gold, "info": info, "del": del,
			"yes": yes, "no": no, "empty": true, "text": ""})


## Read the saves again and light the one played last.
func refresh(last: int) -> void:
	for i in rows.size():
		var d := SaveSlots.read(i + 1)
		rows[i].empty = d.is_empty()
		rows[i].text = describe(d)
	_asking = -1
	set_hot(last - 1)


## "Floor 6  ·  12 runs  ·  2 wins  ·  4 h 12 min"
static func describe(d: Dictionary) -> String:
	if d.is_empty():
		return "New game"
	var out: Array[String] = []
	var deepest := int(d.get("best_floor", 0))
	out.append("Floor %d" % deepest if deepest > 0 else "No runs yet")
	var runs := int(d.get("runs", 0))
	if runs > 0:
		out.append("%d run%s" % [runs, "" if runs == 1 else "s"])
	var won := SaveSlots.wins(d)
	if won > 0:
		out.append("%d win%s" % [won, "" if won == 1 else "s"])
	var mins := int(float(d.get("time", 0.0)) / 60.0)
	if mins >= 60:
		out.append("%d h %d min" % [mins / 60, mins % 60])
	elif mins > 0:
		out.append("%d min" % mins)
	return "  ·  ".join(out)


func set_hot(i: int) -> void:
	hot = i
	if _asking != -1 and _asking != i:
		_asking = -1
	_draw_rows()


func _ask(i: int) -> void:
	_asking = i
	if i == -1:
		for k in rows.size():
			var d := SaveSlots.read(k + 1)
			rows[k].empty = d.is_empty()
			rows[k].text = describe(d)
	_draw_rows()
	if i >= 0:
		Game.pad.select_control.call_deferred(rows[i].no)
	elif hot >= 0:
		Game.pad.select_control.call_deferred(rows[hot].button)


func asking() -> bool:
	return _asking >= 0


func cancel() -> void:
	_ask(-1)


func _draw_rows() -> void:
	for k in rows.size():
		var it := rows[k]
		var on := k == hot
		var ask := k == _asking
		(it.bar as Control).visible = on
		var l := it.name as Label
		l.material = it.gold if on else null
		l.add_theme_color_override("font_color", Color.WHITE if on else MenuArt.C_TEXT.darkened(0.12))
		var info := it.info as Label
		info.text = "Delete this save?" if ask else String(it.text)
		info.add_theme_color_override("font_color", MenuArt.C_NO if ask else (MenuArt.C_TEXT if on else MenuArt.C_DIM))
		(it.del as Control).visible = on and not ask and not it.empty
		(it.yes as Control).visible = ask
		(it.no as Control).visible = ask


static func _small(text: String) -> Button:
	var b := MenuArt.flat_button(Vector2.ZERO)
	b.text = text
	b.focus_mode = FOCUS_NONE
	b.add_theme_font_size_override("font_size", Game.FONT_SMALL)
	b.add_theme_color_override("font_color", MenuArt.C_DIM)
	b.add_theme_color_override("font_hover_color", MenuArt.C_MARK)
	b.add_theme_color_override("font_pressed_color", MenuArt.C_MARK)
	for s in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxEmpty.new()
		sb.content_margin_left = 3
		sb.content_margin_right = 3
		b.add_theme_stylebox_override(s, sb)
	return b
