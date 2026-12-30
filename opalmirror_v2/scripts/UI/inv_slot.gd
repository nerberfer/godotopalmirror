extends PanelContainer
class_name InvSlot
## One inventory square. Supports click, right-click, hover and drag-and-drop.
## area: "bag" (index = bag slot), "equip" (slot_name = head/haft/gem) or "salvage".

signal clicked(slot: InvSlot)
signal right_clicked(slot: InvSlot)
signal hovered(slot: InvSlot)
signal dropped(from_slot: InvSlot, to_slot: InvSlot)

var area := "bag"
var index := -1
var slot_name := ""
var item = null

var _icon: TextureRect
var _pips: Control        # status symbols over the picture (ItemDB.item_themes)
var _pressed_here := false
var _tier := -1           # -1 empty, 0 Rusted, 1 Common .. 5 Legendary
var _highlight := false
var _hot := false         # the mouse is on it
var _shine := 0.0         # Legendary: how far the glint is along its line (0..1)

const SHINE_SPEED := 0.28     # sweeps along a Legendary's edge per second
const BAR := 1.4              # the rarity's line along the bottom, in UI pixels
const HAIR := 0.4
const C_EMPTY := Color(0.5, 0.36, 0.2, 0.42)
const C_CHOSEN := Color(1.0, 0.82, 0.47)
const PIP := 7.0

static var _glow: GradientTexture2D


## Drayton, Dec 30 2026 (the "torchlit gold" mockup): a dark niche lit from below in the item's rarity, a line of that colour
## along its foot, and the item's picture in it. Rarer: Rare gets corner marks, Epic taller ones, Legendary a whole fine frame
## and a glint running along its line. Rusted: a broken line. Cursed: cracks. All thin lines and light, no drawn pixels.
func _draw() -> void:
	var w := size.x
	var h := size.y
	if item == null:
		draw_rect(Rect2(0, 0, w, h), Color(0.035, 0.026, 0.022, 0.6))
		_line_frame(C_EMPTY if not _highlight else C_CHOSEN, HAIR if not _highlight else 1.0)
		return
	var c := ItemDB.rarity_color(item)
	var top := Color(0.125, 0.092, 0.076, 0.94)
	var low := Color(0.06, 0.043, 0.038, 0.94)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]), PackedColorArray([top, top, low, low]))
	if _glow == null:
		_glow = _make_glow()
	draw_texture_rect(_glow, Rect2(0, 0, w, h), false, Color(c, [0.16, 0.24, 0.42, 0.5, 0.6, 0.68][_tier]))
	draw_rect(Rect2(0, 0, w, HAIR), Color(1, 0.9, 0.75, 0.14))
	match _tier:
		0: _broken_bar(c)
		3: _corners(c, 5.0)
		4: _corners(c, h * 0.5)
		5: _line_frame(Color(c, 0.85), HAIR * 1.3)
	if _tier > 0:
		draw_rect(Rect2(0, h - BAR, w, BAR), c)
	if _tier == 5:
		var at := w * (_shine * 1.6 - 0.3)
		for i in 9:
			var x := at + (i - 4) * 0.8
			if x >= 0.0 and x < w - 0.8:
				draw_rect(Rect2(x, h - BAR, 0.8, BAR), Color(1, 1, 0.92, 1.0 - absf(i - 4) / 4.5))
	if item.has("curse"):
		_cracks(c)
	if _highlight:
		_line_frame(C_CHOSEN, 1.0)
	elif _hot:
		_line_frame(Color(C_CHOSEN, 0.9), 0.7)


static func _make_glow() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.5, Color(1, 1, 1, 0.36))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 1.05)
	t.fill_to = Vector2(0.5, 0.1)
	t.width = 128
	t.height = 128
	return t


func _ready() -> void:
	set_process(_tier == 5)      # only a Legendary's glint moves


func _process(delta: float) -> void:
	_shine = fmod(_shine + delta * SHINE_SPEED, 1.0)
	queue_redraw()


func _line_frame(c: Color, t: float) -> void:
	draw_rect(Rect2(0, 0, size.x, t), c)
	draw_rect(Rect2(0, size.y - t, size.x, t), c)
	draw_rect(Rect2(0, t, t, size.y - t * 2.0), c)
	draw_rect(Rect2(size.x - t, t, t, size.y - t * 2.0), c)


## Fine lines climbing from the rarity's line, `n` high.
func _corners(c: Color, n: float) -> void:
	for x: float in [0.0, size.x - HAIR * 1.3]:
		draw_rect(Rect2(x, size.y - n, HAIR * 1.3, n), Color(c, 0.85))


## Rusted: the line has rotted into pieces (seeded by the item, so it holds still).
func _broken_bar(c: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(item.kind) + str(item.type) + slot_name + str(index))
	var x := rng.randf_range(0.0, 1.5)
	while x < size.x:
		var n := minf(rng.randf_range(1.5, 6.0), size.x - x)
		var t := BAR * rng.randf_range(0.45, 1.0)
		draw_rect(Rect2(x, size.y - t, n, t), c.darkened(rng.randf_range(0.0, 0.35)))
		x += n + rng.randf_range(0.5, 2.0)


## Cursed: cracks run in from the edges.
func _cracks(c: Color) -> void:
	var s := size / 28.0
	_line_frame(Color(c, 0.8), HAIR * 1.3)
	for crack: Array in [[[8, 0], [9, 3], [7.5, 5.5], [9, 9]], [[28, 10], [24.5, 11], [23, 9], [19.5, 10.5]], [[17, 28], [16, 24], [18, 21.5]], [[0, 19], [3.5, 18], [5, 20], [8, 19]]]:
		var pts := PackedVector2Array()
		for p: Array in crack:
			pts.append(Vector2(p[0], p[1]) * s)
		draw_polyline(pts, Color(0.02, 0.0, 0.01), 1.1)
		draw_polyline(pts, c.lightened(0.15), 0.45)


func _init() -> void:
	custom_minimum_size = Vector2(28, 28)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var room := StyleBoxEmpty.new()
	room.set_content_margin_all(2)
	room.content_margin_bottom = 2.5
	add_theme_stylebox_override("panel", room)
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_pips = Control.new()
	_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pips.draw.connect(_draw_pips)
	add_child(_pips)
	mouse_entered.connect(func():
		_hot = true
		queue_redraw()
		hovered.emit(self))
	mouse_exited.connect(func():
		_hot = false
		queue_redraw())


func set_item(it, highlight: bool = false) -> void:
	item = it
	_icon.texture = ItemDB.icon(it) if it != null else null
	_icon.modulate = ItemDB.RUST_TINT if it != null and it.get("rusted", false) else Color.WHITE
	_tier = -1 if it == null else (0 if it.get("rusted", false) else int(it.rarity) + 1)
	_highlight = highlight
	set_process(_tier == 5)
	queue_redraw()
	_pips.queue_redraw()


## Each status the item feeds, as its symbol in the bottom corner, right to left: a build reads at a glance across the bag
## (Drayton, Dec 15 2026). Filled: it applies the status; an outline: it boosts it; with a gold gem over it: a legendary
## property of that status.
func _draw_pips() -> void:
	if item == null:
		return
	var t := ItemDB.item_themes(item)
	var x := _pips.size.x - PIP + 0.5
	var y := _pips.size.y - PIP
	for th in ItemDB.sorted_themes(t):
		var tex: Texture2D = ItemDB.picture(ItemDB.status_icon(th, t[th] == "boost"))
		var r := Rect2(x, y, PIP, PIP)
		for o: Vector2 in [Vector2(-0.6, 0), Vector2(0.6, 0), Vector2(0, -0.6), Vector2(0, 0.6)]:
			_pips.draw_texture_rect(tex, Rect2(r.position + o, r.size), false, Color(0.04, 0.02, 0.02, 0.85))
		_pips.draw_texture_rect(tex, r, false, ItemDB.theme_color(th))
		if t[th] == "payoff":
			_pips.draw_texture_rect(ItemDB.picture(ItemDB.cat_icon("pip")), Rect2(x + PIP * 0.5 - 1.3, y - 2.0, 2.6, 2.6), false, C_CHOSEN)
		x -= PIP - 0.3


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressed_here = true
			elif _pressed_here:
				_pressed_here = false
				clicked.emit(self)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			right_clicked.emit(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		_pressed_here = false     # a drag is not a click


func _get_drag_data(_at_position: Vector2) -> Variant:
	if item == null or area == "salvage":
		return null
	var preview := TextureRect.new()
	preview.texture = _icon.texture
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.size = Vector2(26, 26)
	preview.position = Vector2(-13, -13)
	var holder := Control.new()
	holder.add_child(preview)
	set_drag_preview(holder)
	return {"inv_slot": self}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("inv_slot") and data["inv_slot"] != self


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	dropped.emit(data["inv_slot"], self)
