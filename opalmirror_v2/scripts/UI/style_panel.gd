extends Control
class_name StylePanel
## The style panel (right side, under the minimap), from Drayton's mockup A: the last string's
## score (total damage) big, its stats, its Encore count once it loops, then the opal chest line:
## "No damage · opal chest" with one opal diamond, filled while you haven't lost any health this
## floor and dark once you have (Drayton, Dec 13 2026: the skill rank is gone, every run has the
## whole combo system). Right-aligned, in the UI font.

const C_GOLD := Color(1.0, 0.9, 0.62)
const C_DIM := Color(0.62, 0.6, 0.56)
const C_EMPTY := Color(0.42, 0.4, 0.36)
const C_OPAL := Color(0.62, 0.9, 1.0)
const C_OPAL_EMPTY := Color(0.3, 0.48, 0.47)
const PIP := 3.0                  # diamond half-size, px
const SEP := "  ·  "

var hits := 0
var moves := 0
var mult := 1.0
var flawless := 0                 # Flawless hits in the last string
var encores := 0                  # Encore loops in the last string (shown from the first)
var score := 0.0                  # the last string's total damage (its score)...
var _shown := 0.0                 # ...as drawn: it counts up to it
const C_SCORE := Color(1.0, 0.97, 0.9)
const C_ENCORE := Color(1.0, 0.7, 0.86)
var show_opal := true             # the opal chest line (hidden in the sandbox)
var opal := true                  # no health lost this floor yet


func _process(delta: float) -> void:
	var was := _shown
	if score < _shown:
		_shown = score                               # a new string: start again from 0
	else:
		_shown = move_toward(_shown, score, maxf(score - _shown, 30.0) * delta * 8.0)
	if roundi(was) != roundi(_shown):
		queue_redraw()


func _draw() -> void:
	var font: Font = Game.ui_font
	var big := Game.font_px(20)
	var small := Game.font_px(8)
	var r := size.x
	# the string's score (its total damage, counting up), big at the top
	_text(font, "%d" % roundi(_shown), r, 17.0, big, C_SCORE if score > 0.0 else C_EMPTY)
	# its moves and multiplier, then its length and Flawless hits
	var stats := "%d move%s%s×%.2f" % [moves, "" if moves == 1 else "s", SEP, mult]
	_text(font, stats, r, 28.0, small, C_DIM)
	var fl := "%d flawless" % flawless
	var fl_left := _text(font, fl, r, 39.0, small, C_GOLD if flawless > 0 else C_DIM)
	_text(font, "Combo x%d" % hits + SEP, fl_left, 39.0, small, Color(0.93, 0.9, 0.84))
	var y := 0.0                                     # how far the opal line moves down
	if encores > 0:                                  # the string has looped: its Encore count, big, in its colour
		_text(font, "Encore x%d" % encores, r, 51.0, Game.font_px(12), C_ENCORE)
		y = 11.0
	if not show_opal:
		return
	# one line: "No damage · opal chest" and one diamond, dark once you've lost health
	var px := r - PIP
	_pip(Vector2(px, 47.0 + y), opal, C_OPAL, C_OPAL_EMPTY)
	var left := _text(font, "opal chest", px - PIP - 5.0, 50.0 + y, small, C_OPAL if opal else C_DIM)
	_text(font, ("No damage" if opal else "Hit taken") + SEP, left, 50.0 + y, small, C_DIM)


## A diamond: filled, or just its outline.
func _pip(c: Vector2, filled: bool, on: Color, off: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -PIP), c + Vector2(PIP, 0), c + Vector2(0, PIP), c + Vector2(-PIP, 0)])
	if filled:
		draw_colored_polygon(pts, on)
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, on if filled else off, 1.0)


## Draws text ending at x (right-aligned) with the HUD's 1 px shadow; returns its left edge.
func _text(font: Font, s: String, right: float, base: float, fs: int, c: Color) -> float:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2(right - w + 1.0, base + 1.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2(right - w, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
	return right - w
