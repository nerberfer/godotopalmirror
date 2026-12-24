extends RefCounted
## What the in-game HUD is drawn with (Drayton, Dec 23 2026): the menus' torch gold (menu_art.gd), bronze-edged bars
## and small gems at the world's pixel size (half a UI pixel), over soft shade instead of boxes.
## No class_name on purpose: the HUD's parts preload it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const C_TEXT := Color8(237, 230, 214)
const C_DIM := Color8(176, 166, 158)
const C_GOLD := Color8(240, 196, 110)
const C_OPAL := Color(0.62, 0.9, 1.0)
const C_INK := Color8(14, 8, 8)
const C_SHADE := Color(0.03, 0.015, 0.02)
const TIER := {"opal": C_OPAL, "gold": C_GOLD, "silver": Color(0.82, 0.88, 1.0), "bronze": Color(0.85, 0.58, 0.38)}
## Fills, top to bottom.
const BLOOD := [Color8(226, 66, 56), Color8(178, 28, 36), Color8(98, 12, 26)]
const EXPOSED := [Color8(255, 244, 190), Color8(255, 200, 84), Color8(196, 124, 40)]      # gold: the light red once here was lost on BLOOD
const STEEL := [Color8(150, 160, 176), Color8(92, 102, 120), Color8(44, 50, 66)]        # what a boss keeps your blows off with
const BRONZE := [Color8(236, 196, 120), Color8(160, 112, 58), Color8(78, 50, 30)]

static var _gems := {}


## Text with the HUD's shadow; `align` 0 starts at x, 0.5 is centred on it, 1 ends at it. Returns its left edge.
static func text(on: Control, s: String, x: float, base: float, fs: int, c: Color, align := 0.0) -> float:
	var font: Font = Game.ui_font
	var at := Vector2(x - width(s, fs) * align, base)
	on.draw_string(font, at + Vector2(0.75, 0.75), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9 * c.a))
	on.draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
	return at.x


static func width(s: String, fs: int) -> float:
	return Game.ui_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## A label in the title screen's gradient gold, `fs` in Game.FONT_* pixels.
static func heading(fs: int) -> Label:
	var l: Label = MenuArt.title("", fs)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


## Puts a heading's baseline at `base`, aligned on x like text().
static func set_heading(l: Label, s: String, x: float, base: float, align := 0.0) -> void:
	var fs := l.get_theme_font_size("font_size")
	l.text = s
	l.size = l.get_minimum_size()
	l.position = Vector2(x - width(s, fs) * align, base - Game.ui_font.get_ascent(fs))


## Soft dark behind text: `left` and `right` are its strength at each side, feathered at the top and bottom
## unless that edge is the screen's.
static func shade(on: Control, r: Rect2, left: float, right: float, open_top := false) -> void:
	var ys := [0.0, 0.35, 0.65, 1.0]
	var ks := [1.0 if open_top else 0.0, 1.0, 1.0, 0.0]
	for i in 3:
		var y0: float = r.position.y + r.size.y * ys[i]
		var y1: float = r.position.y + r.size.y * ys[i + 1]
		on.draw_polygon(PackedVector2Array([Vector2(r.position.x, y0), Vector2(r.end.x, y0), Vector2(r.end.x, y1), Vector2(r.position.x, y1)]),
			PackedColorArray([Color(C_SHADE, left * ks[i]), Color(C_SHADE, right * ks[i]), Color(C_SHADE, right * ks[i + 1]), Color(C_SHADE, left * ks[i + 1])]))


## A cut gem, `r` in half pixels from its middle to a corner; not `full`: only its setting.
static func gem(on: Control, c: Vector2, r: int, col: Color, full := true, alpha := 1.0) -> void:
	var key := [r, col, full]
	if not _gems.has(key):
		var img := Image.create(r * 2 + 1, r * 2 + 1, false, Image.FORMAT_RGBA8)
		for y in r * 2 + 1:
			for x in r * 2 + 1:
				var d := absi(x - r) + absi(y - r)
				if d > r:
					continue
				var p := C_INK
				if d < r and full:
					p = col.lightened(0.45) if x + y < r * 2 - 1 else (col if x <= r else col.darkened(0.35))
				elif d == r - 1:
					p = col.darkened(0.3)
				img.set_pixel(x, y, p)
		_gems[key] = ImageTexture.create_from_image(img)
	var tex: ImageTexture = _gems[key]
	on.draw_texture_rect(tex, Rect2(c - tex.get_size() * 0.25, tex.get_size() * 0.5), false, Color(1, 1, 1, alpha))


## Half of a small shield, from its middle out: how wide it is on each row (half pixels).
const SHIELD := [9, 9, 9, 9, 9, 9, 9, 8, 8, 7, 7, 6, 5, 4, 3, 2, 1]

## A small steel shield with a bronze edge, centred on `c`.
static func shield(on: Control, c: Vector2, alpha := 1.0) -> void:
	var top := c.y - SHIELD.size() * 0.25
	for i in SHIELD.size():
		var h: float = SHIELD[i] * 0.5
		var y := top + i * 0.5
		on.draw_rect(Rect2(c.x - h, y, h * 2.0, 0.5), Color(C_INK, alpha))
		if i == 0 or h <= 0.5:
			continue
		var rim: Color = BRONZE[0].lerp(BRONZE[2], i / float(SHIELD.size()))
		on.draw_rect(Rect2(c.x - h + 0.5, y, h * 2.0 - 1.0, 0.5), Color(rim, alpha))
		if i == 1 or h <= 1.0 or i >= SHIELD.size() - 3:
			continue
		on.draw_rect(Rect2(c.x - h + 1.0, y, h - 1.0, 0.5), Color(STEEL[0], alpha))        # lit from the left
		on.draw_rect(Rect2(c.x, y, h - 1.0, 0.5), Color(STEEL[1], alpha))


## A bronze-edged bar with pointed ends: `k` of it filled, then `trail` more in pale (health just lost).
static func bar(on: Control, r: Rect2, k: float, trail: float, ramp: Array) -> void:
	var rows := int(r.size.y * 2.0)
	var mid := (rows - 1) * 0.5
	for i in rows:
		var inset := absf(i - mid) * 0.5
		var y := r.position.y + i * 0.5
		var x := r.position.x + inset
		var w := r.size.x - inset * 2.0
		on.draw_rect(Rect2(x, y, w, 0.5), C_INK)
		if i == 0 or i == rows - 1:
			continue
		var rim: Color = BRONZE[0].lerp(BRONZE[1], 0.35) if i < mid else BRONZE[2].lerp(BRONZE[1], 0.5)
		on.draw_rect(Rect2(x + 0.5, y, w - 1.0, 0.5), rim)
		if i == 1 or i == rows - 2:
			continue
		on.draw_rect(Rect2(x + 1.0, y, w - 2.0, 0.5), Color8(18, 11, 14))
		var v := (i - 2.0) / maxf(rows - 5.0, 1.0)
		var c: Color = ramp[0].lerp(ramp[1], v * 2.0) if v < 0.5 else ramp[1].lerp(ramp[2], v * 2.0 - 1.0)
		var x0 := x + 1.0
		var x1 := r.position.x + 1.0 + (r.size.x - 2.0) * clampf(k, 0.0, 1.0)
		var x2 := r.position.x + 1.0 + (r.size.x - 2.0) * clampf(k + trail, 0.0, 1.0)
		var end := x + w - 1.0
		if x2 > x1:
			on.draw_rect(Rect2(maxf(x1, x0), y, maxf(minf(x2, end) - maxf(x1, x0), 0.0), 0.5), Color8(240, 214, 180))
		if x1 > x0:
			on.draw_rect(Rect2(x0, y, minf(x1, end) - x0, 0.5), c)
