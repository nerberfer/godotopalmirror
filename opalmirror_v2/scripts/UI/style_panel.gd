extends Control
class_name StylePanel
## The style panel (right side, under the minimap), from Drayton's mockup A, reordered (Dec 2026:
## the score is the headline, the rank a reminder): the last string's score (total damage) big,
## its stats, then your skill rank (the opal chests you've earned) as a small pale-gold word with
## one diamond per rank (filled up to yours, yours outlined in white), then "opal chest"
## with one opal diamond per string this floor's chest needs (filled as you land them) and a
## short line naming the string it wants. Right-aligned, in the UI font.

const C_GOLD := Color(1.0, 0.9, 0.62)
const C_DIM := Color(0.62, 0.6, 0.56)
const C_EMPTY := Color(0.42, 0.4, 0.36)
const C_OPAL := Color(0.62, 0.9, 1.0)
const C_OPAL_EMPTY := Color(0.3, 0.48, 0.47)
const PIP := 3.0                  # diamond half-size, px
const PIP_GAP := 9.0              # px between diamond centres
const SEP := "  ·  "

var rank := 0
var hits := 0
var moves := 0
var mult := 1.0
var flawless := 0                 # Flawless hits in the last string
var encores := 0                  # Encore loops in the last string (shown from the first)
var score := 0.0                  # the last string's total damage (its score)...
var _shown := 0.0                 # ...as drawn: it counts up to it
const C_SCORE := Color(1.0, 0.97, 0.9)
const C_ENCORE := Color(1.0, 0.7, 0.86)
var goal := ""                    # the string the opal chest wants ("" hides the opal block)
var strings := 0                  # opal strings landed this floor...
var need := 1                     # ...of this many
## Encore mode (every strike learned): the chest wants ONE string reaching Encore x need, so
## `strings` is the floor's best Encore so far. Diamonds there read as "do it N times"
## (Drayton), so it shows "best xN" and a single diamond instead.
var best_mode := false
var flash := 0.0                  # 0..1: the rank word flashes opal (an opal string landed)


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
	# Drayton: the string's score is the headline; the style rank is just a reminder
	# the string's score (its total damage, counting up), big at the top
	var sc_c := C_SCORE.lerp(C_GOLD, flash) if score > 0.0 else C_EMPTY
	_text(font, "%d" % roundi(_shown), r, 17.0, big, sc_c)
	# its moves and multiplier, then its length and Flawless hits
	var stats := "%d move%s%s×%.2f" % [moves, "" if moves == 1 else "s", SEP, mult]
	_text(font, stats, r, 28.0, small, C_DIM)
	var fl := "%d flawless" % flawless
	var fl_left := _text(font, fl, r, 39.0, small, C_GOLD if flawless > 0 else C_DIM)
	_text(font, "Combo x%d" % hits + SEP, fl_left, 39.0, small, Color(0.93, 0.9, 0.84))
	# the style rank, small: its word, then one diamond per rank ending at the right edge
	var n: int = Game.STYLE_RANKS.size()
	for i in n:
		var cx := r - PIP - (n - 1 - i) * PIP_GAP
		_pip(Vector2(cx, 47.0), i <= rank, C_GOLD, C_EMPTY, i == rank)
	var name_c := C_GOLD.lerp(C_OPAL, flash) if rank > 0 else C_DIM
	_text(font, Game.STYLE_RANKS[rank], r - n * PIP_GAP - 2.0, 50.0, Game.font_px(10), name_c)
	var y := 0.0                                     # how far the opal block moves down
	if encores > 0:                                  # the string has looped: its Encore count, big, in its colour
		_text(font, "Encore x%d" % encores, r, 60.0, Game.font_px(12), C_ENCORE)
		y = 11.0
	if goal == "":
		return
	# opal chest on one line: the string it wants, then "opal chest" and one diamond per string
	# needed (one line, not two, so the Encore line still clears the string list below)
	var px := r - PIP
	if best_mode:
		_pip(Vector2(px, 58.0 + y), strings >= need, C_OPAL, C_OPAL_EMPTY, false)
		var l2 := _text(font, "opal chest", px - PIP - 5.0, 61.0 + y, small, C_OPAL)
		l2 = _text(font, "best x%d" % strings + SEP, l2, 61.0 + y, small, C_OPAL if strings > 0 else C_DIM)
		_text(font, goal + SEP, l2, 61.0 + y, small, C_DIM)
		return
	for i in range(need - 1, -1, -1):
		_pip(Vector2(px - (need - 1 - i) * PIP_GAP, 58.0 + y), i < strings, C_OPAL, C_OPAL_EMPTY, false)
	var left := px - (need - 1) * PIP_GAP - PIP - 5.0
	left = _text(font, "opal chest", left, 61.0 + y, small, C_OPAL)
	_text(font, goal + SEP, left, 61.0 + y, small, C_DIM)


## A diamond: filled, or just its outline; `ring` adds a white outline (your rank).
func _pip(c: Vector2, filled: bool, on: Color, off: Color, ring: bool) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -PIP), c + Vector2(PIP, 0), c + Vector2(0, PIP), c + Vector2(-PIP, 0)])
	if filled:
		draw_colored_polygon(pts, on)
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, Color.WHITE if ring else (on if filled else off), 1.0)


## Draws text ending at x (right-aligned) with the HUD's 1 px shadow; returns its left edge.
func _text(font: Font, s: String, right: float, base: float, fs: int, c: Color) -> float:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2(right - w + 1.0, base + 1.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2(right - w, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
	return right - w
