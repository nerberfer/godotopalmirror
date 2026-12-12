extends Control
class_name ComboList
## The last combo string, in the bottom-right corner: one line per landed step, newest at the
## bottom (the list is pinned to the bottom edge), right-aligned, with a dot per step and a
## line joining the dots. Specials are opal, the finisher pale gold. It stays up until the next
## string starts, dimming a little once the string is over.

const ROW := 10.0                 # px between rows
const MAX_ROWS := 8               # the longest string before Encore (a four-step chain, every step a
                                  # special: four moves, four attacks); past that (Encore) the newest
                                  # links show under a faded "+N earlier", clear of the panel above
const DOT_X := 3.0                # dot centre, from the right edge
const HOLD := 2.5                 # s after the last hit before the list dims...
const DIM := 0.6                  # ...to this
const C_PLAIN := Color(0.93, 0.9, 0.84)
const C_SPECIAL := Color(0.62, 0.9, 1.0)
const C_FINISH := Color(1.0, 0.92, 0.68)
const C_MOVE := Color(0.46, 0.7, 0.78)     # the movement that set up a special (Dash, Jump, Slide)
const C_ENCORE := Color(1.0, 0.7, 0.86)   # Encore links: their own colour, with the count
const C_LINE := Color(0.62, 0.6, 0.56, 0.7)

var _rows: Array = []             # [text, color]
var _age := 0.0


func clear_rows() -> void:
	_rows.clear()
	queue_redraw()


func add_row(text: String, special: bool, finisher: bool, move := false, encore := false) -> void:
	var c := C_ENCORE if encore else (C_MOVE if move else (C_FINISH if finisher else (C_SPECIAL if special else C_PLAIN)))
	_rows.append([text, c, move or encore])
	_age = 0.0
	modulate.a = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	if _rows.is_empty():
		return
	_age += delta
	if _age > HOLD:
		modulate.a = move_toward(modulate.a, DIM, delta)


func _draw() -> void:
	var font: Font = Game.ui_font
	var fs := Game.font_px(8)
	var x := size.x - DOT_X
	var shown: Array = _rows
	var hidden := 0
	if _rows.size() > MAX_ROWS:
		hidden = _rows.size() - (MAX_ROWS - 1)
		shown = [["+%d earlier" % hidden, C_LINE, true]] + _rows.slice(hidden)
	var n := shown.size()
	for i in n:
		var y := size.y - 6.0 - (n - 1 - i) * ROW        # pinned to the bottom
		if i > 0:
			draw_line(Vector2(x, y - ROW + 2.0), Vector2(x, y - 2.0), C_LINE, 1.0)
		var c: Color = shown[i][1]
		if shown[i][2]:
			draw_rect(Rect2(x - 1.0, y - 1.0, 2.0, 2.0), c, false, 1.0)   # a move: hollow dot
		else:
			draw_rect(Rect2(x - 1.0, y - 1.0, 2.0, 2.0), c)
		var text: String = shown[i][0]
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := y + fs * 0.35
		draw_string(font, Vector2(x - 5.0 - w + 1.0, base + 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(x - 5.0 - w, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
