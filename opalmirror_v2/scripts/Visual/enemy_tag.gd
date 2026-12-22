class_name EnemyTag
extends ReadableLabel
## Small icons with words or numbers over an enemy's head, each in its own colour: an elite's trait names and a
## status's stack count (Drayton, Dec 21 2026). `set_parts`: [[icon id or "", text, colour], ...].

## 9 x 9 pixels: # outline, o body, h light.
const ICONS := {
	"poison": ["....#....", "...#o#...", "...#o#...", "..#ooo#..", ".#oohoo#.", ".#ohooo#.", ".#ooooo#.", "..#ooo#..", "...###..."],
	"chill": ["...#h#...", ".h##o##h.", ".#o#o#o#.", "..#ooo#..", "hooohoooh", "..#ooo#..", ".#o#o#o#.", ".h##o##h.", "...#h#..."],
	"burn": ["....#....", "...#o#...", "..#oo#.#.", ".#ooo##o#", "#oohooho#", "#ohhhooo#", "#ohhhhoo#", ".#ohhoo#.", "..#####.."],
	"swift": [".##.##...", "#ho#ho#..", ".#ho#ho#.", "..#ho#ho#", "...#ho#ho", "..#ho#ho#", ".#ho#ho#.", "#ho#ho#..", ".##.##..."],
	"bulwark": ["#########", "#hhhoooo#", "#hoooooo#", "#hoooooo#", "#hoooooo#", ".#hoooo#.", "..#hoo#..", "...#o#...", "....#...."],
	"volatile": ["#...#...#", ".#h.#.h#.", "..#ooo#..", "..ohhho..", "##ohhho##", "..ohhho..", "..#ooo#..", ".#h.#.h#.", "#...#...#"],
	"splitting": [".###.###.", "#hoo#oho#", "#ho#.#oo#", "#o#..#oo#", "#oo#..#o#", "#oo#.#oo#", "#o#..#oo#", "#oo#.#oo#", ".###.###."],
	"vampiric": [".........", "#########", "#hoooooh#", "#o#o#o#o#", "#o#.#.#o#", "#o#...#o#", "#h#...#h#", ".#.....#.", "........."],
	"frenzied": ["..#..#...", ".#h##h#.#", ".#o##o##h", ".#o##o##o", ".#o##o##o", ".#o##o##o", ".#h##h##h", "..#..#..#", "........."],
	"shielded": ["....#....", "...#h#...", "..#h#o#..", ".#h##oo#.", "#hhh#ooo#", ".#h#ooo#.", "..#h#o#..", "...#o#...", "....#...."],
}
const EDGE := Color(0.05, 0.04, 0.05)
static var _tex := {}

var _parts: Array = []


static func icon(id: String, col: Color) -> Texture2D:
	var key := id + col.to_html()
	if not _tex.has(key):
		var img := Image.create(9, 9, false, Image.FORMAT_RGBA8)
		for y in 9:
			for x in 9:
				match ICONS[id][y][x]:
					"#": img.set_pixel(x, y, EDGE)
					"o": img.set_pixel(x, y, col.darkened(0.22))
					"h": img.set_pixel(x, y, col.lightened(0.35))
		_tex[key] = ImageTexture.create_from_image(img)
	return _tex[key]


func set_parts(p: Array) -> void:
	if p == _parts:
		return
	_parts = p
	if _label:
		_fill()


func _make() -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	return box


func _ready() -> void:
	super()
	if _label:
		_fill()


func _fill() -> void:
	for c in _label.get_children():
		_label.remove_child(c)
		c.queue_free()
	for i in _parts.size():
		if i > 0 and _parts[i][0] != "":
			var gap := Control.new()
			gap.custom_minimum_size.x = 3
			_label.add_child(gap)
		if _parts[i][0] != "":
			var t := TextureRect.new()
			t.texture = icon(_parts[i][0], _parts[i][2])
			t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_label.add_child(t)
		var l := Label.new()
		_style(l)
		l.text = _parts[i][1]
		l.add_theme_color_override("font_color", _parts[i][2])
		_label.add_child(l)
	_label.reset_size()


func _process(delta: float) -> void:
	if _parts.is_empty():
		if _label:
			_label.visible = false
		return
	super(delta)
