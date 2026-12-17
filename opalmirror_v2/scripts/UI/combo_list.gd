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
const C_COUNTER := Color(0.66, 1.0, 0.78) # a counter: the dodge or perfect block that set it up, and the attack
const C_LINE := Color(0.62, 0.6, 0.56, 0.7)

var _rows: Array = []             # [text, color]
var _age := 0.0


func clear_rows() -> void:
	_rows.clear()
	queue_redraw()


## grade (attacks only): 0 Glance (dimmed), 1 Solid (as is), 2 Flawless (bright, bigger, with
## a gold mark), so a run of clean hits stands out in the string.
func add_row(text: String, special: bool, finisher: bool, move := false, encore := false, grade := 1, counter := false) -> void:
	var c := C_ENCORE if encore else (C_MOVE if move else (C_FINISH if finisher else (C_SPECIAL if special else C_PLAIN)))
	if counter and not finisher:
		c = C_COUNTER
	if grade == 0:
		c = c.darkened(0.45)
	elif grade == 2:
		c = c.lightened(0.35)
	_rows.append([text, c, move or encore, grade])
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
		var flawless: bool = shown[i].size() > 3 and int(shown[i][3]) == 2
		var rfs := Game.font_px(10) if flawless else fs
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, rfs).x
		var base := y + rfs * 0.35
		draw_string(font, Vector2(x - 5.0 - w + 1.0, base + 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, rfs, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(x - 5.0 - w, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, rfs, c)
		if flawless:                                  # a gold diamond beside the dot
			var d := Vector2(x - 5.0 - w - 4.0, y)
			draw_colored_polygon(PackedVector2Array([d + Vector2(0, -2), d + Vector2(2, 0), d + Vector2(0, 2), d + Vector2(-2, 0)]), C_FINISH)
