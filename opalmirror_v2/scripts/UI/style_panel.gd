extends Control
class_name StylePanel
## The style rank panel (right side, under the minimap), laid out like the chosen mockup:
## the rank in big pale gold, a bar that runs down until the rank slips, a stats line for
## the current string (hits, special moves, damage multiplier), and the whole ladder of rank
## names with yours lit (ranks past your unlocks dimmer). Below: the max-string goal and the
## opal chest count. Everything right-aligned, drawn in the UI font.

const C_GOLD := Color(1.0, 0.9, 0.62)
const C_DIM := Color(0.62, 0.6, 0.56)
const C_LOCKED := Color(0.4, 0.38, 0.36)
const C_OPAL := Color(0.62, 0.9, 1.0)
const C_BACK := Color(0.12, 0.11, 0.1, 0.85)
const BAR_W := 120.0
const SEP := "  ·  "

var rank := 0
var cap := 1
var timer := 0.0                  # 0..1: the bar
var hits := 0
var moves := 0
var mult := 1.0
var goal := ""
var opal := ""                    # "" in the sandbox
var flash := 0.0                  # 0..1: the rank name flashes opal (a max string)


func _draw() -> void:
	var font: Font = Game.ui_font
	var big := Game.font_px(20)
	var small := Game.font_px(8)
	var r := size.x
	var name_c := C_GOLD.lerp(C_OPAL, flash) if rank > 0 else C_DIM
	_text(font, Game.STYLE_RANKS[rank], r, 17.0, big, name_c)
	draw_rect(Rect2(r - BAR_W, 22.0, BAR_W, 3.0), C_BACK)
	if timer > 0.0:
		var w := roundf(BAR_W * timer)
		draw_rect(Rect2(r - w, 22.0, w, 3.0), C_GOLD)
	var stats := "%d hit%s%s%d move%s%s×%.2f" % [hits, "" if hits == 1 else "s", SEP, moves, "" if moves == 1 else "s", SEP, mult]
	_text(font, stats, r, 34.0, small, C_DIM)
	# the ladder, right to left so it right-aligns
	var x := r
	var names: Array = Game.STYLE_RANKS
	for i in range(names.size() - 1, -1, -1):
		var c := C_GOLD if i == rank else (C_DIM if i <= cap else C_LOCKED)
		x = _text(font, names[i], x, 44.0, small, c)
		if i > 0:
			x = _text(font, SEP, x, 44.0, small, C_LOCKED)
	_text(font, goal, r, 56.0, small, C_DIM)
	if opal != "":
		_text(font, opal, r, 65.0, small, C_OPAL)


## Draws text ending at x (right-aligned) with the HUD's 1 px shadow; returns its left edge.
func _text(font: Font, s: String, right: float, base: float, fs: int, c: Color) -> float:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2(right - w + 1.0, base + 1.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2(right - w, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
	return right - w
