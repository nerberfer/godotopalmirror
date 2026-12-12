extends Control
class_name ComboList
## The current string under the style rank: one line per landed step, newest at the bottom,
## right-aligned, with a dot per step and a line joining the dots down the list. Specials are
## opal, the finisher pale gold. Fades out a while after the string's last hit.

const ROW := 11.0                 # px between rows
const DOT_X := 3.0                # dot centre, from the right edge
const HOLD := 2.5                 # s the list stays up after the last hit...
const FADE := 0.8                 # ...then fades over this long
const C_PLAIN := Color(0.93, 0.9, 0.84)
const C_SPECIAL := Color(0.62, 0.9, 1.0)
const C_FINISH := Color(1.0, 0.92, 0.68)
const C_LINE := Color(0.62, 0.6, 0.56, 0.7)

var _rows: Array = []             # [text, color]
var _age := 0.0


func clear_rows() -> void:
	_rows.clear()
	queue_redraw()


func add_row(text: String, special: bool, finisher: bool) -> void:
	_rows.append([text, C_FINISH if finisher else (C_SPECIAL if special else C_PLAIN)])
	_age = 0.0
	modulate.a = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	if _rows.is_empty():
		return
	_age += delta
	if _age > HOLD:
		modulate.a = clampf(1.0 - (_age - HOLD) / FADE, 0.0, 1.0)
		if modulate.a <= 0.0:
			clear_rows()


func _draw() -> void:
	var font: Font = Game.ui_font
	var fs := Game.font_px(8)
	var x := size.x - DOT_X
	for i in _rows.size():
		var y := 6.0 + i * ROW
		if i > 0:
			draw_line(Vector2(x, y - ROW + 2.0), Vector2(x, y - 2.0), C_LINE, 1.0)
		var c: Color = _rows[i][1]
		draw_rect(Rect2(x - 1.0, y - 1.0, 2.0, 2.0), c)
		var text: String = _rows[i][0]
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := y + fs * 0.35
		draw_string(font, Vector2(x - 5.0 - w + 1.0, base + 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(x - 5.0 - w, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
