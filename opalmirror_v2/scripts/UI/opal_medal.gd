extends Button
## One thing the opal pool sells: a round stone with its picture (OpalScreen). Lit in its colour once it is yours; its price under it
## until then. No class_name on purpose: the pool's screen preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const C_OPAL := Color(0.62, 0.9, 1.0)
const STONE := Color("261c18")
const INK := Color("0e0908")
## Pictures that are symbols (ItemDB.SYMBOL), by name; the ones in COLORED keep their own colours.
const SYMBOLS := {"dash": "dash", "jump": "jump", "slide": "slide", "combo": "links", "wild": "wild", "tree": "tree", "curse": "curse",
	"opal": "opal", "guardian": "guardian", "grappler": "grappler", "arcanist": "arcanist"}
const COLORED := ["opal", "guardian", "grappler", "arcanist"]

var id := ""
var radius := 14.0
var color := Color.WHITE
var picture := ""                # a SYMBOLS name, or a picture's path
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
			draw_colored_polygon(d, color if i < pips.x else Color("4a3a2c"))


func _line(font: Font, y: float, text: String, c: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.FONT_SMALL).x
	var p := Vector2(roundf((size.x - w) * 0.5), y)
	draw_string(font, p + Vector2.ONE, text, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.FONT_SMALL, Color(0, 0, 0, 0.9))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.FONT_SMALL, c)


func _picture(at: Vector2, tint: Color) -> void:
	var symbol: String = SYMBOLS.get(picture, "")
	var wide := radius * (1.06 if symbol != "" else 1.5)
	_tex = ItemDB.picture(ItemDB.SYMBOL % symbol if symbol != "" else picture)
	if symbol != "" and not symbol in COLORED:
		tint = color.lerp(Color.WHITE, 0.22) * tint
	draw_texture_rect(_tex, Rect2(at - Vector2.ONE * wide * 0.5, Vector2.ONE * wide), false, tint)
