extends Control
class_name StylePanel
## The style panel (right side, under the minimap): the last string's score (total damage) big in gold, its length
## and multiplier, its Flawless hits, and its Encore count once it loops. Nothing until a string has landed a hit
## (Drayton, Dec 23 2026: no row of zeros while exploring). The opal chest shows on the floor bar's time line.

const Art := preload("res://scripts/UI/hud_art.gd")
const C_ENCORE := Color(1.0, 0.7, 0.86)

var hits := 0
var mult := 1.0
var flawless := 0                 # Flawless hits in the last string
var encores := 0                  # Encore loops in the last string (shown from the first)
var score := 0.0                  # the last string's total damage (its score)...
var _shown := 0.0                 # ...as drawn: it counts up to it
var _score: Label


func _ready() -> void:
	_score = Art.heading(Game.FONT_DISPLAY)
	add_child(_score)


func _process(delta: float) -> void:
	if score < _shown:
		_shown = score                               # a new string: start again from 0
	else:
		_shown = move_toward(_shown, score, maxf(score - _shown, 30.0) * delta * 8.0)
	visible = hits > 0 or score > 0.0


func _draw() -> void:
	var r := size.x
	Art.shade(self, Rect2(r - 116, -6, 122, 64 if encores > 0 else 52), 0.0, 0.55)
	Art.set_heading(_score, str(roundi(_shown)), r, 17.0, 1.0)
	var x := Art.text(self, "×%.2f" % mult, r, 28.0, Game.FONT_BODY, Art.C_TEXT, 1.0)
	Art.text(self, "Combo x%d" % hits, x - 7.0, 28.0, Game.FONT_BODY, Art.C_DIM, 1.0)
	var y := 39.0
	if flawless > 0:
		Art.text(self, "%d flawless" % flawless, r, y, Game.FONT_SMALL, Art.C_GOLD, 1.0)
		y += 12.0
	if encores > 0:                                  # the string has looped: its Encore count, big, in its colour
		Art.text(self, "Encore x%d" % encores, r, y + 1.0, Game.FONT_HEAD, C_ENCORE, 1.0)
