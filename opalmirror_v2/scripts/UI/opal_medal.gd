extends Button
## One thing the opal pool sells: a round stone with its picture (OpalScreen). Lit in its colour once it is yours; its price under it
## until then. No class_name on purpose: the pool's screen preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const C_OPAL := Color(0.62, 0.9, 1.0)
const STONE := Color("211c2c")
const INK := Color("0d0a14")
const SIGNS := preload("res://assets/textures/hub/class_signs.png")
## Pictures for what has no icon of its own, a letter a pixel.
const GLYPHS := {
	"dash": ["...............", "...............", "......##...##..", ".......##...##.", ".###....##...##", ".........##...#", "..###....##...#", ".........##...#", ".###....##...##", ".......##...##.", "......##...##..", "...............", "..............."],
	"jump": [".......#.......", "......###......", ".....#####.....", "....###.###....", "...##..#..##...", "......###......", ".....#####.....", "....###.###....", "...##.....##...", "...............", "..###########..", "...............", "..............."],
	"slide": ["...............", "...##..........", "...###.........", "....##..#......", "....###.##.....", ".....#####.....", "......####.....", ".......#####...", "........#####..", "...........###.", "...............", ".##.#########..", "..............."],
	"combo": ["...............", "...........###.", "..........##.##", "..........#...#", "......###.##.##", ".....##.####...", ".....#...#.....", "..#####.##.....", ".##.#####......", ".#...#.........", ".##.##.........", "..###..........", "..............."],
	"wild": [".......#.......", ".......#.......", "...#..###..#...", "....#.###.#....", ".....#####.....", "..###########..", "###############", "..###########..", ".....#####.....", "....#.###.#....", "...#..###..#...", ".......#.......", ".......#......."],
	"tree": ["......###......", "......###......", "......###......", ".......#.......", "..#....#....#..", ".###...#...###.", "..#....#....#..", "...#...#...#...", "....#..#..#....", ".....#.#.#.....", "......###......", "......###......", "......###......"],
	"curse": ["....#######....", "...#########...", "..###########..", "..##..###..##..", "..#....#....#..", "..##..###..##..", "..#####.#####..", "...####.####...", "....#######....", "....#.#.#.#....", "....#.#.#.#....", "...............", "..............."],
}

var id := ""
var radius := 14.0
var color := Color.WHITE
var picture := ""                # a GLYPHS name, a class, or an icon's path
var title := ""                  # under it ("" for none)
var under := ""                  # the line below that: a price, or what it comes with
var under_color := C_OPAL
var mine := false
var dear := false                # it can't be bought now
var pips := Vector2i.ZERO        # keystones it has, of how many
var chosen := false:
	set(v):
		chosen = v
		queue_redraw()
var _hot := false
var _flash := 0.0
var _tex: Texture2D              # (kept: a texture let go of before the frame is drawn comes out white)


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	for s in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(s, StyleBoxEmpty.new())
	mouse_entered.connect(func():
		_hot = true
		queue_redraw())
	mouse_exited.connect(func():
		_hot = false
		queue_redraw())
	set_process(false)


## Just bought: it lights up.
func flash() -> void:
	_flash = 1.0
	set_process(true)


func _process(delta: float) -> void:
	_flash = maxf(_flash - delta * 1.6, 0.0)
	set_process(_flash > 0.0)
	queue_redraw()


func _draw() -> void:
	var at := Vector2(size.x * 0.5, radius + 3.0)
	var ring := color if mine else color.lerp(STONE, 0.7)
	if chosen or _hot:
		draw_circle(at, radius + 2.5, Color(C_OPAL if chosen else MenuArt.C_MARK, 0.95 if chosen else 0.6), true, -1.0, true)
	draw_circle(at, radius + 1.0, INK, true, -1.0, true)
	draw_circle(at, radius, ring, true, -1.0, true)
	draw_circle(at, radius - 1.5, INK, true, -1.0, true)
	draw_circle(at, radius - 2.5, STONE.lerp(color, 0.2) if mine else STONE, true, -1.0, true)
	_picture(at, Color.WHITE if mine else (Color(0.46, 0.44, 0.5) if dear else Color(0.76, 0.74, 0.8)))
	if _flash > 0.0:
		draw_circle(at, radius * (1.0 + 0.9 * (1.0 - _flash)), Color(C_OPAL, _flash * 0.7), false, 2.0, true)
		draw_circle(at, radius, Color(1, 1, 1, _flash * 0.5), true, -1.0, true)
	var font := get_theme_font("font", "Label")
	var y := at.y + radius + 11.0
	if title != "":
		_line(font, y, title, color if mine else MenuArt.C_DIM)
		y += 10.0
	if under != "":
		_line(font, y, under, under_color)
	elif pips.y > 0:
		var x := at.x - (pips.y - 1) * 2.5
		for i in pips.y:
			var p := Vector2(x + i * 5.0, y - 4.0)
			var d := PackedVector2Array([p + Vector2(0, -2.2), p + Vector2(2.2, 0), p + Vector2(0, 2.2), p + Vector2(-2.2, 0)])
			draw_colored_polygon(d, color if i < pips.x else Color("453d58"))


func _line(font: Font, y: float, text: String, c: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.FONT_SMALL).x
	var p := Vector2(roundf((size.x - w) * 0.5), y)
	draw_string(font, p + Vector2.ONE, text, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.FONT_SMALL, Color(0, 0, 0, 0.9))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.FONT_SMALL, c)


func _picture(at: Vector2, tint: Color) -> void:
	var big := 2.0 if radius > 22.0 else 1.0
	if GLYPHS.has(picture):
		var rows: Array = GLYPHS[picture]
		var from := (at - Vector2(7.5, 6.5) * big).round()
		var c := (color.lerp(Color.WHITE, 0.25) if mine else color.lerp(Color.WHITE, 0.2)) * tint
		for pass_ in 2:
			for j in rows.size():
				for i in String(rows[j]).length():
					if rows[j][i] == "#":
						var r := Rect2(from + Vector2(i, j) * big, Vector2.ONE * big)
						draw_rect(r.grow(1.0) if pass_ == 0 else r, INK if pass_ == 0 else c)
		return
	if ItemDB.CLASSES.has(picture):
		var s := 21.0 * big
		draw_texture_rect_region(SIGNS, Rect2((at - Vector2.ONE * s * 0.5).round(), Vector2.ONE * s), Rect2(30.0 * ItemDB.CLASSES.keys().find(picture), 0, 30, 30), tint)
		return
	_tex = load(picture)
	var wide := _tex.get_size() * big
	draw_texture_rect(_tex, Rect2((at - wide * 0.5).round(), wide), false, tint)
