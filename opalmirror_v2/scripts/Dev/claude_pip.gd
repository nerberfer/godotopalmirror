extends Control
## The in-game Claude console's indicator while its panel is closed: a small framed segment
## joined to the right end of the floor bar, drawn like it. A hollow gem and the seconds
## while Claude works (amber after a long silence), a filled gem and "F2" once the reply is in
## (red if it ended in an error). It stays until the console opens. Hidden when idle.

const C_FRAME_BG := Color(0.06, 0.05, 0.09, 0.9)
const C_FRAME := Color(0.3, 0.27, 0.39)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_WORK := Color(0.55, 0.9, 0.95)
const C_QUIET := Color(1.0, 0.72, 0.35)
const C_DONE := Color(0.55, 0.95, 0.6)
const C_ERROR := Color(1.0, 0.5, 0.45)
const H := 15          # FloorBar.H
const PAD := 5
const GEM := ["...#...", "..#.#..", ".#...#.", "#.....#", ".#...#.", "..#.#..", "...#..."]

var state := ""        # "", "work", "quiet", "done", "error"
var secs := 0
var _hollow: ImageTexture
var _filled: ImageTexture
var _bar: Control = null
var _look := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false


func _ready() -> void:
	_hollow = _gem_tex(false)
	_filled = _gem_tex(true)


func _gem_tex(fill: bool) -> ImageTexture:
	var img := Image.create(7, 7, false, Image.FORMAT_RGBA8)
	for y in 7:
		var row: String = GEM[y]
		var first := row.find("#")
		var last := row.rfind("#")
		for x in 7:
			if row[x] == "#" or (fill and x > first and x < last):
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)


func set_state(s: String, seconds := 0) -> void:
	if s == state and seconds == secs:
		return
	state = s
	secs = seconds
	visible = s != ""
	queue_redraw()


func _process(_delta: float) -> void:
	if not visible:
		return
	# follow the floor bar (it re-centres as its text changes); look it up again now and then
	_look -= 1
	if not is_instance_valid(_bar) or _look <= 0:
		_look = 30
		var found := get_tree().root.find_children("*", "FloorBar", true, false)
		_bar = found[0] as Control if not found.is_empty() else null
	var w := _width()
	if is_instance_valid(_bar) and _bar.is_visible_in_tree():
		position = Vector2(_bar.global_position.x + _bar.size.x + 2, _bar.global_position.y)
	else:
		position = Vector2(floorf((get_viewport_rect().size.x - w) * 0.5), 4)
	size = Vector2(w, H)


func _text() -> String:
	return "%ds" % secs if state == "work" or state == "quiet" else "F2"


func _color() -> Color:
	return {"work": C_WORK, "quiet": C_QUIET, "done": C_DONE, "error": C_ERROR}.get(state, C_DIM)


func _width() -> int:
	var font := get_theme_font("font", "Label")
	return PAD * 2 + 7 + 4 + int(font.get_string_size(_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, Game.font_px(10)).x)


func _draw() -> void:
	if state == "":
		return
	var font := get_theme_font("font", "Label")
	var fs := Game.font_px(10)
	var w := _width()
	var col := _color()
	draw_rect(Rect2(0, 0, w, H), C_FRAME_BG)
	draw_rect(Rect2(0.5, 0.5, w - 1, H - 1), C_FRAME, false, 1.0)
	var working := state == "work" or state == "quiet"
	draw_texture(_hollow if working else _filled, Vector2(PAD, 4), col)
	var y := floori((H + fs * 0.7) * 0.5)
	var x := PAD + 7 + 4
	var tcol := C_DIM if state == "work" else col
	draw_string(font, Vector2(x + 1, y + 1), _text(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2(x, y), _text(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tcol)
