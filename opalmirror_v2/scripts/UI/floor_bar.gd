extends Control
class_name FloorBar
## The framed strip at the top of the screen: floor | enemies left before the mirror appears | clear time and the
## chest you're on track for ("gold chest 1:30" until par, then "silver chest 2:15"...),
## with a thin par track underneath (gold zone up to par, silver to SILVER x par,
## bronze after). Drawn in whole pixels to match the pixel font.

const C_FRAME_BG := Color(0.06, 0.05, 0.09, 0.9)
const C_FRAME := Color(0.3, 0.27, 0.39)
const C_TEXT := Color(0.93, 0.9, 0.84)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_ACCENT := Color(0.55, 0.9, 0.95)
const TIER := {"opal": Color(0.62, 0.9, 1.0), "gold": Color(1.0, 0.85, 0.4), "silver": Color(0.82, 0.88, 1.0), "bronze": Color(0.85, 0.58, 0.38)}
const PAD := 5
const GAP := 6
const H := 15            # frame height
const TRACK_Y := 17      # par track (3 px) below the frame
const TRACK_SPAN := 2.0  # the track shows 0 .. 2x par

const MIRROR := ["..#..", ".###.", "##.##", "#...#", "##.##", ".###.", "..#.."]
const CLOCK := [".###.", "#.#.#", "#.#.#", "#.###", "#...#", ".###."]

var floor_text := "F1"
var left := 0              # enemies still alive: the mirror appears when none are left
var cleared := false       # the floor is cleared
var awake := false         # ... and its chest opened, so the mirror is awake
var pit := ""              # a boss floor's pit: "sealed" (left counts the enemies outside it), "open", "shut" (the boss fight), or ""
var sandbox := false
var island := false        # beyond the last mirror: only the boss, no clock
var t := 0.0
var par := 0.0
var silver := 1.5
var tier := ""             # set once cleared: the time is final
var stopped := false       # a boss floor's clock has stopped: only the boss is left
var bonus := 0.0           # seconds added to both deadlines (the vault)
var beside: Control        # the health numbers on its left: a long bar moves over for them
var _flash_until := 0      # msec: show "+0:30" until then
var _tx: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _ready() -> void:
	_tx["mirror"] = _grid_tex(MIRROR)
	_tx["clock"] = _grid_tex(CLOCK)
	var par_node := get_parent() as Control
	if par_node:
		par_node.resized.connect(refresh)     # stay centred when the window changes


func _grid_tex(rows: Array) -> ImageTexture:
	var w: int = String(rows[0]).length()
	var img := Image.create(w, rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row: String = rows[y]
		for x in w:
			if row[x] == "#":
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)


static func clock_text(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


## The tier this time earns (or the final one once cleared).
func current_tier() -> String:
	if tier != "":
		return tier
	if t <= gold_deadline():
		return "gold"
	return "silver" if t <= silver_deadline() else "bronze"


func gold_deadline() -> float:
	return par + bonus

func silver_deadline() -> float:
	return par * silver + bonus

## The vault's bonus: show "+0:30" beside the goal for a moment.
func flash_bonus(secs: float) -> void:
	bonus = secs
	_flash_until = Time.get_ticks_msec() + 2500
	refresh()


## Segments: [icon key or "", text, colour, extra text, extra colour]. Separators go between.
func _segments() -> Array:
	if sandbox:
		return [["", "Sandbox", C_ACCENT, "", C_DIM], ["", "F1 test menu", C_DIM, "", C_DIM], ["", "Tab inventory", C_DIM, "", C_DIM]]
	if island:
		return [["", "Beyond the mirror", C_ACCENT, "", C_DIM],
				["mirror", "awake" if awake else ("open the chest" if cleared else "boss left"), C_TEXT, "", C_DIM]]
	var segs: Array = [["", floor_text, C_TEXT, "", C_DIM]]
	if cleared or tier != "":
		segs.append(["mirror", "awake" if awake else "open the chest", C_ACCENT, "cleared", C_DIM])
	elif pit == "open" or pit == "shut":
		segs.append(["mirror", "boss left", C_TEXT, "pit open" if pit == "open" else "", C_ACCENT])
	else:
		segs.append(["mirror", "%d left" % left, C_TEXT, "pit sealed" if pit == "sealed" else "", C_DIM])
	var tc: Color = TIER[current_tier()]
	if tier != "":
		segs.append(["clock", clock_text(t), tc, tier.capitalize(), tc])
	else:
		# the chest you're still on track for, and until when
		var cur := current_tier()
		var opal := not sandbox and Game.opal_on()
		var goal := "%s%s chest" % ["opal " if opal else "", cur]
		if opal:
			tc = TIER["opal"]
		if stopped:
			pass                                   # (no deadline left to beat)
		elif cur == "gold":
			goal += " " + clock_text(gold_deadline())
		elif cur == "silver":
			goal += " " + clock_text(silver_deadline())
		if Time.get_ticks_msec() < _flash_until:
			goal += "  +" + clock_text(bonus)
		segs.append(["clock", clock_text(t), tc, goal, tc.darkened(0.25)])
	return segs


func refresh() -> void:
	var font := get_theme_font("font", "Label")
	var fs := Game.FONT_BODY
	var w := PAD * 2
	var segs := _segments()
	for i in segs.size():
		w += _seg_width(font, fs, segs[i])
		if i < segs.size() - 1:
			w += GAP * 2 + 1
	var want := Vector2(w, TRACK_Y + 3 if not (sandbox or island) else H)
	custom_minimum_size = want
	size = want
	var x := (get_parent_area_size().x - want.x) * 0.5
	if beside:                                 # centred, but never over the health numbers
		x = maxf(x, beside.get_global_rect().end.x - (get_parent() as Control).global_position.x + GAP)
	position = Vector2(floorf(x), 4)
	queue_redraw()


func _seg_width(font: Font, fs: int, seg: Array) -> int:
	var w := 0
	if String(seg[0]) != "":
		w += 8
	w += int(font.get_string_size(String(seg[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	if String(seg[3]) != "":
		w += 5 + int(font.get_string_size(String(seg[3]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	return w


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var fs := Game.FONT_BODY
	var w := int(custom_minimum_size.x)
	draw_rect(Rect2(0, 0, w, H), C_FRAME_BG)
	draw_rect(Rect2(0.5, 0.5, w - 1, H - 1), C_FRAME, false, 1.0)
	var x := PAD
	var base_y := floori((H + fs * 0.7) * 0.5)
	var segs := _segments()
	for i in segs.size():
		var seg: Array = segs[i]
		if String(seg[0]) != "":
			var tex: ImageTexture = _tx[seg[0]]
			draw_texture(tex, Vector2(x, floori((H - tex.get_height()) * 0.5)), seg[2])
			x += 8
		x = _txt(font, fs, x, base_y, String(seg[1]), seg[2])
		if String(seg[3]) != "":
			x = _txt(font, fs, x + 5, base_y, String(seg[3]), seg[4])
		if i < segs.size() - 1:
			x += GAP
			draw_rect(Rect2(x, 3, 1, H - 6), C_FRAME)
			x += GAP + 1
	if sandbox or island:
		return
	# par track: gold to par, silver to SILVER x par, bronze after; the marker is now
	var span := maxf(par * TRACK_SPAN + bonus, 0.1)
	var gx := int(w * gold_deadline() / span)
	var sx := int(w * silver_deadline() / span)
	draw_rect(Rect2(0, TRACK_Y, gx, 3), Color(TIER.gold).darkened(0.6))
	draw_rect(Rect2(gx, TRACK_Y, sx - gx, 3), Color(TIER.silver).darkened(0.6))
	draw_rect(Rect2(sx, TRACK_Y, w - sx, 3), Color(TIER.bronze).darkened(0.6))
	var nx := int(clampf(t / span, 0.0, 1.0) * (w - 1))
	draw_rect(Rect2(0, TRACK_Y, nx, 3), TIER[current_tier()])
	draw_rect(Rect2(nx, TRACK_Y - 2, 1, 7), C_TEXT)


func _txt(font: Font, fs: int, x: int, y: int, s: String, col: Color) -> int:
	draw_string(font, Vector2(x + 1, y + 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return x + int(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
