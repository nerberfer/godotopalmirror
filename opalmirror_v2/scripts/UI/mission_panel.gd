extends Control
## The skill you are on in the practice arena's guided fight, down the left side for as long as it lasts (Drayton, Dec 26 2026: "rather
## than a big screen popping up between challenges can we have it be more like a mission panel on the left?"). Only this one, in a few
## words (same day: the older lessons "might overwhelm the player"). Challenge owns it and tells it how far you are. No class_name on purpose.

const Art := preload("res://scripts/UI/hud_art.gd")
const MenuArt := preload("res://scripts/UI/menu_art.gd")
const Icon := preload("res://scripts/UI/reticle_icon.gd")
const X := 8.0
const TOP := 72.0                # under the health glass
const WIDE := 140.0              # the goal's room
const WORDS := 86.0              # the text's (the line under the crosshair starts right of it: Challenge.CUE_WIDE)
const PIP := 12.0
const SHADE := 160.0
const FEATHER := 10.0
const C_DONE := Color(0.62, 0.83, 0.5)

var def: Dictionary
var count := 0
var done := false
var _at := 0                     # which of the fight's skills
var _of := 0
var _name: Label
var _goal: Label
var _pips := 0.0                 # the progress's height
var _low := 0.0                  # the panel's end


func setup(c: Dictionary, at: int, of: int) -> void:
	def = c
	_at = at
	_of = of
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_name = Art.heading(Game.FONT_TITLE)
	add_child(_name)
	Art.set_heading(_name, c.name, X, TOP + 25.0)
	_goal = _words(c.goal, Vector2(X, TOP + 28.0), Game.FONT_BODY, MenuArt.C_MARK, WIDE)
	_pips = _goal.position.y + _goal.get_minimum_size().y + 5.0
	var y := _pips + 11.0
	var icon := Icon.new()
	add_child(icon)
	icon.position = Vector2(X, y)
	icon.kind = c.pic
	var how := _words(Challenge.say(c.how), Vector2(X + Icon.SIZE + 7.0, y - 3.0), Game.FONT_BODY, MenuArt.C_TEXT, WORDS)
	_low = y + maxf(how.get_minimum_size().y, Icon.SIZE)


## Fades in as the last one goes.
func arrive() -> void:
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.3)


func tell(n: int, over: bool) -> void:
	count = n
	if over and not done:
		_goal.add_theme_color_override("font_color", C_DONE)
	done = over
	queue_redraw()


func _words(text: String, at: Vector2, size_px: int, color: Color, wide := 0.0) -> Label:
	var l := MenuArt.label(text, size_px, color)
	add_child(l)
	if wide > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_constant_override("line_spacing", -3)
		l.custom_minimum_size.x = wide
		l.size = Vector2(wide, 0)
	l.position = at
	return l


func _draw() -> void:
	_shade(TOP + 2.0, _low)
	for i in _of:                                      # how far into the fight you are
		Art.gem(self, Vector2(X + 2.0 + i * 8.0, TOP + 2.0), 4, C_DONE if i < _at or done and i == _at else MenuArt.C_GOLD if i == _at else MenuArt.C_DIM, i <= _at)
	for i in def.n:
		Art.gem(self, Vector2(X + 4.0 + i * PIP, _pips), 7, (C_DONE if done else MenuArt.C_GOLD) if i < count else MenuArt.C_DIM, i < count)
	if done:
		var at := Vector2(X + _name.size.x + 9.0, TOP + 18.0)
		for part in [[Vector2.ONE, Color(0, 0, 0, 0.9)], [Vector2.ZERO, C_DONE]]:
			draw_polyline(PackedVector2Array([at + part[0] + Vector2(-4, 0), at + part[0] + Vector2(-0.5, 3.5), at + part[0] + Vector2(6, -5)]), part[1], 2.0)


## Soft dark behind it, gone toward the middle of the screen.
func _shade(from: float, to: float) -> void:
	for row: Array in [[from - FEATHER, from, 0.0, 0.78], [from, to, 0.78, 0.78], [to, to + FEATHER, 0.78, 0.0]]:
		for col: Array in [[0.0, SHADE * 0.62, 1.0, 0.85], [SHADE * 0.62, SHADE, 0.85, 0.0]]:
			draw_polygon(PackedVector2Array([Vector2(col[0], row[0]), Vector2(col[1], row[0]), Vector2(col[1], row[1]), Vector2(col[0], row[1])]),
				PackedColorArray([Color(Art.C_SHADE, col[2] * row[2]), Color(Art.C_SHADE, col[3] * row[2]), Color(Art.C_SHADE, col[3] * row[3]), Color(Art.C_SHADE, col[2] * row[3])]))
