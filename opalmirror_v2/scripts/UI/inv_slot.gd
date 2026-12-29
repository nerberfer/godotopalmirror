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
var _pips: Control        # theme pips over the icon (ItemDB.item_themes)
var _pressed_here := false
var _tier := -1           # border style: -1 empty/plain, 0 Rusted, 1 Common .. 5 Legendary
var _highlight := false
var _shine := 0.0         # Legendary: where the shimmer is along the frame (0..1)

const SHINE_SPEED := 0.35     # laps of the frame per second
const SHINE_LEN := 5.0        # pixels lit around the shimmer


## Forged frame borders, more ornate with rarity:
## Rusted crumbling; Common plain; Uncommon + corner brackets; Rare + inner line;
## Epic + corner rivets; Legendary + edge gems and a slow shimmer.
func _draw() -> void:
	if _tier < 0 or item == null:
		return
	var c: Color = ItemDB.rarity_color(item)
	var w := int(size.x)
	var h := int(size.y)
	if _tier == 0:
		_draw_worn(c, w, h)
	elif item.has("curse"):
		_draw_cursed(c, w, h)
	else:
		_frame(0, 0, w - 1, h - 1, c if _tier > 1 else c.darkened(0.1))
		if _tier >= 2:
			_brackets(c.lightened(0.3), w, h, 4)
		if _tier >= 3:
			_frame(2, 2, w - 3, h - 3, c.darkened(0.45))
		if _tier >= 4:
			for p in [Vector2(1, 1), Vector2(w - 3, 1), Vector2(1, h - 3), Vector2(w - 3, h - 3)]:
				_stud(p, c.lightened(0.2))
		if _tier >= 5:
			var mx := int(w / 2.0)
			var my := int(h / 2.0)
			for m in [mx - 1, mx]:
				_px(Vector2(m, 1), c.lightened(0.4))
				_px(Vector2(m, h - 2), c.lightened(0.4))
			for m in [my - 1, my]:
				_px(Vector2(1, m), c.lightened(0.4))
				_px(Vector2(w - 2, m), c.lightened(0.4))
			_gem(Vector2(mx, 1), Color.WHITE)
			_gem(Vector2(mx, h - 2), Color.WHITE)
			_draw_shine(c, w, h)
	if _highlight:
		_frame(0, 0, w - 1, h - 1, Color.WHITE)
		_frame(1, 1, w - 2, h - 2, Color(1, 1, 1, 0.6))


func _ready() -> void:
	set_process(_tier == 5)      # only Legendary frames animate


func _process(delta: float) -> void:
	_shine = fmod(_shine + delta * SHINE_SPEED, 1.0)
	queue_redraw()


## Cursed: a heavy frame that has split, the cracks running in from it.
func _draw_cursed(c: Color, w: int, h: int) -> void:
	_frame(0, 0, w - 1, h - 1, c)
	_frame(1, 1, w - 2, h - 2, c.darkened(0.45))
	var gap := Color(0.05, 0.02, 0.04)
	for crack: Array in [[Vector2(int(w * 0.3), 0), [Vector2(0, 1), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(0, 1), Vector2(1, 1)]],
			[Vector2(w - 1, int(h * 0.36)), [Vector2(-1, 0), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1), Vector2(-1, 1)]],
			[Vector2(int(w * 0.62), h - 1), [Vector2(0, -1), Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(0, -1)]],
			[Vector2(0, int(h * 0.68)), [Vector2(1, 0), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1)]]]:
		var at: Vector2 = crack[0]
		_px(at, gap)
		for i in crack[1].size():
			at += crack[1][i]
			_px(at, gap if i < 1 else c.lightened(0.25).lerp(c.darkened(0.3), i / float(crack[1].size())))


## A bright patch running around the outer frame.
func _draw_shine(c: Color, w: int, h: int) -> void:
	var per := float(2 * (w - 1) + 2 * (h - 1))
	var at := _shine * per
	for i in range(int(per)):
		var d := absf(float(i) - at)
		d = minf(d, per - d)
		if d > SHINE_LEN:
			continue
		var k := 1.0 - d / SHINE_LEN
		_px(_perimeter(i, w, h), c.lightened(0.85).lerp(c, 1.0 - k) * Color(1, 1, 1, 0.6 + 0.4 * k))


## The i-th pixel walking clockwise around the frame from the top-left.
func _perimeter(i: int, w: int, h: int) -> Vector2:
	if i < w - 1:
		return Vector2(i, 0)
	i -= w - 1
	if i < h - 1:
		return Vector2(w - 1, i)
	i -= h - 1
	if i < w - 1:
		return Vector2(w - 1 - i, h - 1)
	i -= w - 1
	return Vector2(0, h - 1 - i)


func _px(at: Vector2, col: Color) -> void:
	draw_rect(Rect2(at, Vector2.ONE), col)


func _frame(x0: int, y0: int, x1: int, y1: int, col: Color) -> void:
	draw_rect(Rect2(x0, y0, x1 - x0 + 1, 1), col)
	draw_rect(Rect2(x0, y1, x1 - x0 + 1, 1), col)
	draw_rect(Rect2(x0, y0, 1, y1 - y0 + 1), col)
	draw_rect(Rect2(x1, y0, 1, y1 - y0 + 1), col)


## L-shaped brackets, n long and 2 thick, on all four corners.
func _brackets(col: Color, w: int, h: int, n: int) -> void:
	draw_rect(Rect2(0, 0, n, 2), col)
	draw_rect(Rect2(0, 0, 2, n), col)
	draw_rect(Rect2(w - n, 0, n, 2), col)
	draw_rect(Rect2(w - 2, 0, 2, n), col)
	draw_rect(Rect2(0, h - 2, n, 2), col)
	draw_rect(Rect2(0, h - n, 2, n), col)
	draw_rect(Rect2(w - n, h - 2, n, 2), col)
	draw_rect(Rect2(w - 2, h - n, 2, n), col)


## A 2x2 rivet, lit from the top-left.
func _stud(at: Vector2, col: Color) -> void:
	_px(at, col.lightened(0.5))
	_px(at + Vector2(1, 0), col)
	_px(at + Vector2(0, 1), col)
	_px(at + Vector2(1, 1), col.darkened(0.4))


## A tiny diamond gem with a bright centre.
func _gem(at: Vector2, col: Color) -> void:
	for o in [Vector2(0, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(0, 1)]:
		_px(at + o, col.darkened(0.3))
	_px(at, col)


## Rusted: a border that's falling apart (gaps, nicks bitten inward, chipped
## corners, uneven shading). Seeded by the item so it doesn't flicker.
func _draw_worn(base: Color, w: int, h: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(item.kind) + str(item.type) + slot_name + str(index))
	var corner := []
	for k in 4:
		corner.append(rng.randi_range(1, 3))      # chip off each corner
	for i in range(w):
		_worn_px(rng, base, Vector2(i, 0), Vector2(0, 1), i < corner[0] or i >= w - corner[1])
		_worn_px(rng, base, Vector2(i, h - 1), Vector2(0, -1), i < corner[2] or i >= w - corner[3])
	for j in range(1, h - 1):
		_worn_px(rng, base, Vector2(0, j), Vector2(1, 0), j < corner[0] or j >= h - corner[2])
		_worn_px(rng, base, Vector2(w - 1, j), Vector2(-1, 0), j < corner[1] or j >= h - corner[3])


func _worn_px(rng: RandomNumberGenerator, base: Color, at: Vector2, inward: Vector2, chipped: bool) -> void:
	if chipped or rng.randf() < 0.14:
		return                                       # a gap in the rim
	var c: Color = base.darkened(rng.randf_range(0.0, 0.35)) if rng.randf() < 0.7 else base.lightened(0.15)
	var depth: int = 2 if rng.randf() < 0.22 else 1      # some edges bitten deeper
	for d in depth:
		draw_rect(Rect2(at + inward * d, Vector2.ONE), c)


func _init() -> void:
	custom_minimum_size = Vector2(28, 28)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_icon = TextureRect.new()
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_pips = Control.new()
	_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pips.draw.connect(_draw_pips)
	add_child(_pips)
	mouse_entered.connect(func(): hovered.emit(self))


func set_item(it, highlight: bool = false) -> void:
	item = it
	_icon.texture = load(ItemDB.icon_path(it)) if it != null else null
	_icon.modulate = ItemDB.RUST_TINT if it != null and it.get("rusted", false) else Color.WHITE
	var sb := StyleBoxFlat.new()
	if it == null:
		sb.bg_color = Color(0.1, 0.09, 0.14)
		sb.border_color = Color(1, 1, 1) if highlight else Color(0.28, 0.26, 0.36)
		sb.set_border_width_all(2 if highlight else 1)
		_tier = -1
	else:
		# the frame itself is drawn in _draw (more ornate with rarity)
		var c := ItemDB.rarity_color(it)
		sb.bg_color = Color(0.08, 0.075, 0.08) if it.get("rusted", false) else c.darkened(0.8)
		sb.set_border_width_all(0)
		_tier = 0 if it.get("rusted", false) else int(it.rarity) + 1
	_highlight = highlight and it != null
	add_theme_stylebox_override("panel", sb)
	set_process(_tier == 5)
	queue_redraw()
	_pips.queue_redraw()


## One small square per theme along the bottom of the icon, right to left, each in a dark ring:
## a build reads at a glance across the bag (Drayton, Dec 15 2026). A source is a full pip, a boost
## a hollow one, a legendary property (payoff) a full one with a bright centre.
func _draw_pips() -> void:
	if item == null:
		return
	var t := ItemDB.item_themes(item)
	var order := ItemDB.sorted_themes(t)
	var x := int(_pips.size.x) - 8
	var y := int(_pips.size.y) - 8
	for th in order:
		var c := ItemDB.theme_color(th)
		_pips.draw_rect(Rect2(x, y, 5, 5), Color(0.05, 0.04, 0.06))
		_pips.draw_rect(Rect2(x + 1, y + 1, 3, 3), c)
		if t[th] == "boost":
			_pips.draw_rect(Rect2(x + 2, y + 2, 1, 1), Color(0.05, 0.04, 0.06))
		elif t[th] == "payoff":                      # a legendary property: a bright centre
			_pips.draw_rect(Rect2(x + 2, y + 2, 1, 1), Color(1.0, 0.95, 0.8))
		x -= 4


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
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.position = Vector2(-10, -10)
	var holder := Control.new()
	holder.add_child(preview)
	set_drag_preview(holder)
	return {"inv_slot": self}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("inv_slot") and data["inv_slot"] != self


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	dropped.emit(data["inv_slot"], self)
