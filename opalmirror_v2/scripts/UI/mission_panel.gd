extends Control
## The mission you are on in the practice arena, down the left side for as long as it lasts (Drayton, Dec 26 2026: "rather than a big
## screen popping up between challenges can we have it be more like a mission panel on the left?"; he picked the current mission with its
## steps over a list of them all and a small tracker). Challenge owns it and tells it how far you are. No class_name on purpose.

const Art := preload("res://scripts/UI/hud_art.gd")
const MenuArt := preload("res://scripts/UI/menu_art.gd")
const Icon := preload("res://scripts/UI/reticle_icon.gd")
const X := 8.0
const TOP := 68.0                # under the health glass
const WIDE := 140.0              # the goal's room
const WORDS := 92.0              # a step's (the line under the crosshair starts right of it: Challenge.CUE_WIDE)
const ICON := 0.75
const STEP := 34.0
const PIP := 10.0
const MOST_PIPS := 12            # more than this is a bar
const SHADE := 160.0
const FEATHER := 10.0
const C_DONE := Color(0.62, 0.83, 0.5)
const MOVES := ["dash", "jump", "slide"]

var def: Dictionary
var count := 0
var moves := {}                  # what you have struck from, in Movement Strikes
var done := false
var _name: Label
var _goal: Label
var _pips := Vector2.ZERO        # where the progress stands
var _low := 0.0                  # the panel's end


func setup(c: Dictionary, number: int, of: int, next_name: String) -> void:
	def = c
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_words("Mission %d of %d" % [number, of], Vector2(X, TOP), Game.FONT_SMALL, MenuArt.C_DIM)
	_name = Art.heading(Game.FONT_TITLE)
	add_child(_name)
	Art.set_heading(_name, c.name, X, TOP + 25.0)
	if _name.size.x > WIDE + 8.0:                      # (a long one a size down, on the same line)
		_name.add_theme_font_size_override("font_size", Game.FONT_HEAD)
		Art.set_heading(_name, c.name, X, TOP + 25.0)
	_goal = _words(c.goal, Vector2(X, TOP + 28.0), Game.FONT_BODY, MenuArt.C_MARK, WIDE)
	var wide := _goal.get_theme_font("font").get_string_size(c.goal, HORIZONTAL_ALIGNMENT_LEFT, -1, _goal.get_theme_font_size("font_size")).x
	var y := _goal.position.y + _goal.get_minimum_size().y
	if c.id != "moves" and c.n <= MOST_PIPS and wide + 12.0 + c.n * PIP <= WIDE:
		_pips = Vector2(X + wide + 12.0, y - 6.5)
	else:
		_pips = Vector2(X + 3.0, y + 5.0)
		y += 11.0
	y += 5.0
	for i in c.steps.size():
		_step(i, c.steps[i], y)
		y += STEP
	if next_name != "":
		_words("Next: " + next_name, Vector2(X, y - 3.0), Game.FONT_SMALL, MenuArt.C_DIM)
		y += 11.0
	_low = y


## Fades in as the last one goes.
func arrive() -> void:
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.3)


func tell(n: int, struck: Dictionary, over: bool) -> void:
	count = n
	moves = struck
	if over and not done:
		_goal.add_theme_color_override("font_color", C_DONE)
	done = over
	queue_redraw()


func _step(i: int, step: Array, y: float) -> void:
	var side := Icon.SIZE * ICON
	if step[0] != "":
		var icon := Icon.new()
		add_child(icon)
		icon.position = Vector2(X, y)
		icon.scale = Vector2.ONE * ICON
		icon.kind = step[0]
	else:                                              # (one without a picture: its number)
		var l := _words(str(i + 1), Vector2(X, y), Game.FONT_HEAD, MenuArt.C_GOLD, side)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_middle(l, side)
	_middle(_words(Challenge.say(step[2]), Vector2(X + side + 6.0, y), Game.FONT_SMALL, MenuArt.C_TEXT, WORDS), side)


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


## Centres a label on a row `high` tall.
func _middle(l: Label, high: float) -> void:
	l.position.y += (high - l.get_minimum_size().y) * 0.5


func _draw() -> void:
	_shade(TOP + 2.0, _low)
	if def.id == "moves":
		var x := _pips.x
		for k: String in MOVES:
			Art.gem(self, Vector2(x, _pips.y), 6, _color(), moves.has(k))
			Art.text(self, k.capitalize(), x + 6.0, _pips.y + 3.5, Game.FONT_SMALL, MenuArt.C_TEXT if moves.has(k) else MenuArt.C_DIM)
			x += 42.0
	elif def.n <= MOST_PIPS:
		for i in def.n:
			Art.gem(self, _pips + Vector2(i * PIP, 0), 6, _color() if i < count else MenuArt.C_DIM, i < count)
	else:
		var r := Rect2(_pips.x - 3.0, _pips.y - 2.0, 96, 4)
		draw_rect(r.grow(0.5), Color(0.04, 0.02, 0.03, 0.85))
		draw_rect(Rect2(r.position, Vector2(r.size.x * count / float(def.n), r.size.y)), _color())
		Art.text(self, "%d / %d" % [count, def.n], r.end.x + 6.0, _pips.y + 3.5, Game.FONT_SMALL, MenuArt.C_TEXT)
	if done:
		var at := Vector2(X + _name.size.x + 9.0, TOP + 18.0)
		for part in [[Vector2.ONE, Color(0, 0, 0, 0.9)], [Vector2.ZERO, C_DONE]]:
			draw_polyline(PackedVector2Array([at + part[0] + Vector2(-4, 0), at + part[0] + Vector2(-0.5, 3.5), at + part[0] + Vector2(6, -5)]), part[1], 2.0)


func _color() -> Color:
	return C_DONE if done else MenuArt.C_GOLD


## Soft dark behind it, gone toward the middle of the screen.
func _shade(from: float, to: float) -> void:
	for row: Array in [[from - FEATHER, from, 0.0, 0.78], [from, to, 0.78, 0.78], [to, to + FEATHER, 0.78, 0.0]]:
		for col: Array in [[0.0, SHADE * 0.62, 1.0, 0.85], [SHADE * 0.62, SHADE, 0.85, 0.0]]:
			draw_polygon(PackedVector2Array([Vector2(col[0], row[0]), Vector2(col[1], row[0]), Vector2(col[1], row[1]), Vector2(col[0], row[1])]),
				PackedColorArray([Color(Art.C_SHADE, col[2] * row[2]), Color(Art.C_SHADE, col[3] * row[2]), Color(Art.C_SHADE, col[3] * row[3]), Color(Art.C_SHADE, col[2] * row[3])]))
