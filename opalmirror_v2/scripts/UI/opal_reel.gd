extends Control
## An opal chest being opened (Drayton, Dec 30 2026: "some sort of CSGO style spinning going on with the part sillouettes and rarities"):
## the shapes of what is left in it run past a marker, slower and slower, and the one that stops there is yours. It was rolled and
## saved before the reel turns. The strip holds everything the chest does (Chests.strip), nothing is placed to look like a near
## miss, and the same shapes stand in a row under it, the one at the marker lit. A click or key
## lands it at once. No class_name on purpose: the pool's screen preloads it.

signal done(again: bool)

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const Chests := preload("res://scripts/Important/opal_chests.gd")
const Part := preload("res://scripts/UI/opal_part.gd")
const CARD := Vector2(64, 74)
const STEP := 68.0
const WIN := 30                  # the card that wins
const CARDS := 36
const TIME := 5.0
const REST := 0.28               # s it takes to settle on the middle of the card
const WIDE := 400.0
const SMALL := 20.0              # a part's shape in the row under the belt
const C_OPAL := Color(0.62, 0.9, 1.0)

var won := ""
var spinning := false
var again_btn: Button
var done_btn: Button
var strip: Array = []            # the part on each card
var _t := 0.0
var _off := 0.0                  # where on the winning card it stops, from its middle
var _last := -1                  # the card under the marker
var _flash := 0.0
var _kick := 0.0                 # the marker, nudged by each card
var _window: Control
var _belt: Control
var _inside: Control             # all the chest holds, under the belt
var _frame: Control              # the marker and the edges, over the cards
var _burst: Control
var _prize: Control
var _title: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	set_process(false)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.016, 0.03, 0.8)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title = MenuArt.title("", Game.FONT_TITLE)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_title, Vector2(-WIDE * 0.5, -86), Vector2(WIDE, 26))
	_window = Control.new()
	_window.clip_contents = true
	_place(_window, Vector2(-WIDE * 0.5, -CARD.y * 0.5), Vector2(WIDE, CARD.y))
	_frame = Control.new()
	_place(_frame, Vector2(-WIDE * 0.5, -CARD.y * 0.5), Vector2(WIDE, CARD.y))
	_frame.draw.connect(_draw_frame)
	_inside = Control.new()
	_place(_inside, Vector2(-WIDE * 0.5, CARD.y * 0.5 + 17.0), Vector2(WIDE, SMALL))
	_burst = Control.new()
	_place(_burst, Vector2(0, -34), Vector2.ZERO)
	_burst.draw.connect(_draw_burst)


func _place(c: Control, at: Vector2, wide: Vector2) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	c.set_anchors_preset(Control.PRESET_CENTER)
	c.offset_left = at.x
	c.offset_top = at.y
	c.offset_right = at.x + wide.x
	c.offset_bottom = at.y + wide.y


## `id` came out of `slot`'s chest, which held `from`; `next`: what another roll costs (0: none left), `can`: you have that.
func spin(slot: String, id: String, from: Array, next: int, can: bool) -> void:
	won = id
	visible = true
	_t = 0.0
	_last = -1
	_flash = 0.0
	_off = randf_range(-0.42, 0.42) * CARD.x
	_title.text = Chests.SLOTS[slot][0]
	for c: Control in [_belt, _prize]:
		if c:
			c.queue_free()
	_prize = null
	_window.modulate.a = 1.0
	_frame.modulate.a = 1.0
	_title.modulate.a = 1.0
	_inside.modulate.a = 1.0
	_belt = Control.new()
	_belt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(_belt)
	strip = Chests.strip(from, won, WIN, CARDS)
	for i in CARDS:
		_belt.add_child(_card(strip[i], i))
	_fill_inside(from)
	_build_prize(next, can)
	spinning = true
	Sfx.play("opal_chest_open")
	set_process(true)
	if from.size() == 1:                             # (nothing to wonder about)
		_land()
	else:
		_process(0.0)


## The row under the belt: each part in the chest once, rarest first.
func _fill_inside(from: Array) -> void:
	for n in _inside.get_children():
		_inside.remove_child(n)
		n.queue_free()
	var all := from.duplicate()
	all.sort_custom(func(a, b): return Part.rarity(a) > Part.rarity(b) if Part.rarity(a) != Part.rarity(b) else a < b)
	var step := SMALL + 3.0
	for i in all.size():
		var art := Part.new(all[i], SMALL)
		art.name = all[i]
		art.position = Vector2(roundf((WIDE - all.size() * step + 3.0) * 0.5 + i * step), 0)
		art.modulate.a = 0.55
		_inside.add_child(art)


## The marker went from one card to the next.
func _light(was: int, now: int) -> void:
	for k: Array in [[was, 0.55], [now, 1.0]]:
		if k[0] >= 0 and k[0] < strip.size():
			_inside.get_node(NodePath(strip[k[0]])).modulate.a = k[1]


func _card(id: String, i: int) -> Control:
	var c := Part.color_of(id)
	var p := Panel.new()
	p.position = Vector2(i * STEP, 0)
	p.size = CARD
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = c.darkened(0.84)
	sb.border_color = c.darkened(0.45)
	sb.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", sb)
	var shine := TextureRect.new()                   # its rarity, rising from the bottom edge
	shine.texture = MenuArt._fade(Color(c, 0.0), Color(c, 0.42), true)
	shine.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shine.position = Vector2(1, CARD.y * 0.4)
	shine.size = Vector2(CARD.x - 2.0, CARD.y * 0.6 - 4.0)
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(shine)
	var foot := ColorRect.new()
	foot.color = c
	foot.position = Vector2(1, CARD.y - 4.0)
	foot.size = Vector2(CARD.x - 2.0, 3)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(foot)
	var art := Part.new(id, 50.0)
	art.position = Vector2((CARD.x - 50.0) * 0.5, 9)
	p.add_child(art)
	return p


## How far the belt has run at `t`: fast, then slower and slower to `_off` from the winner's middle, then onto it.
func _run_at(t: float) -> float:
	var goal := WIN * STEP + CARD.x * 0.5
	var from := 2.0 * STEP + CARD.x * 0.5
	if t < TIME:
		return lerpf(from, goal + _off, 1.0 - pow(1.0 - t / TIME, 3.0))
	return goal + _off * (1.0 - smoothstep(0.0, REST, t - TIME))


func _process(delta: float) -> void:
	_kick = maxf(_kick - delta * 9.0, 0.0)
	_frame.queue_redraw()
	if spinning:
		_t += delta
		var x := _run_at(_t)
		_belt.position.x = WIDE * 0.5 - x
		var at := floori(x / STEP)
		if at != _last:
			if _last >= 0:
				Sfx.play("opal_reel_tick", 0.0, 1.0)
				_kick = 1.0
			_light(_last, at)
			_last = at
		if _t >= TIME + REST:
			_land()
		return
	_flash = minf(_flash + delta / 1.1, 1.0)
	var art: Part = _prize.get_meta("art")
	art.shown = smoothstep(0.02, 0.28, _flash)
	art.glow = 0.7 * (1.0 - smoothstep(0.05, 0.4, _flash))
	art.scale = Vector2.ONE * (1.0 + 0.3 * (1.0 - smoothstep(0.0, 0.25, _flash)))
	_prize.modulate.a = smoothstep(0.02, 0.09, _flash)
	_window.modulate.a = 1.0 - smoothstep(0.0, 0.07, _flash)
	_frame.modulate.a = _window.modulate.a
	_title.modulate.a = _window.modulate.a
	_inside.modulate.a = _window.modulate.a
	_burst.queue_redraw()
	if _flash >= 1.0:
		set_process(false)


func _land() -> void:
	spinning = false
	_belt.position.x = WIDE * 0.5 - WIN * STEP - CARD.x * 0.5
	_prize.visible = true
	Sfx.play("opal_reveal_%d" % Part.rarity(won))
	Game.pad.select_control.call_deferred(done_btn)


func _build_prize(next: int, can: bool) -> void:
	var c := Part.color_of(won)
	_prize = Control.new()
	_place(_prize, Vector2(-120, -86), Vector2(240, 180))
	_prize.visible = false
	_prize.modulate.a = 0.0
	var art := Part.new(won, 92.0)
	art.position = Vector2(74, 6)
	art.pivot_offset = Vector2.ONE * 46.0
	_prize.add_child(art)
	_prize.set_meta("art", art)
	var y := 98.0
	for row: Array in [[ItemDB.RARITIES[Part.rarity(won)].name, Game.FONT_SMALL, c, 11.0], [Part.PartFX.row(won)[0], Game.FONT_TITLE, c.lerp(Color.WHITE, 0.25), 25.0],
			[Part.PartFX.row(won)[1], Game.FONT_BODY, MenuArt.C_TEXT, 0.0]]:
		var l := MenuArt.label(row[0], row[1], row[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_constant_override("line_spacing", -2)
		l.position = Vector2(0, y)
		l.size = Vector2(240, 10)
		_prize.add_child(l)
		y += row[3] if row[3] > 0.0 else l.get_minimum_size().y + 3.0
	var sure := MenuArt.label("You will find it early in your next run.", Game.FONT_SMALL, C_OPAL)
	sure.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sure.position = Vector2(0, y)
	sure.size.x = 240
	_prize.add_child(sure)
	done_btn = MenuArt.text_button("Done", Game.FONT_HEAD, MenuArt.C_TEXT)
	again_btn = MenuArt.text_button("Open another: %s" % ("free" if next < 0 else "%d opal" % next), Game.FONT_HEAD, C_OPAL)
	again_btn.visible = can and next != 0
	var x := 120.0 - (done_btn.get_minimum_size().x + (again_btn.get_minimum_size().x + 22.0 if again_btn.visible else 0.0)) * 0.5
	for b: Button in [done_btn, again_btn]:
		_prize.add_child(b)
		b.position = Vector2(roundf(x), y + 15.0)
		b.pressed.connect(_leave.bind(b == again_btn))
		x += b.get_minimum_size().x + 22.0


func _leave(again: bool) -> void:
	if spinning or _flash < 0.25:                    # (not by the click that landed it)
		return
	visible = false
	set_process(false)
	done.emit(again)


## Land it now; once it has, back to the pool.
func skip() -> void:
	if spinning:
		_land()
	else:
		_leave(false)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and spinning:
		skip()


func _draw_frame() -> void:
	var h := CARD.y
	var ink := Color(0.02, 0.016, 0.03)
	for side in 2:                                   # the belt fades out at both ends
		var a := 0.0 if side == 0 else WIDE
		var b := 90.0 if side == 0 else WIDE - 90.0
		_frame.draw_polygon(PackedVector2Array([Vector2(a, 0), Vector2(b, 0), Vector2(b, h), Vector2(a, h)]),
				PackedColorArray([ink, Color(ink, 0.0), Color(ink, 0.0), ink]))
	var x := WIDE * 0.5
	_frame.draw_rect(Rect2(x - 1.5, -6, 3, h + 12), Color(ink, 0.8))
	_frame.draw_rect(Rect2(x - 0.5, -5, 1, h + 10), MenuArt.C_MARK)
	var lean := -3.0 * _kick
	for s in [-1.0, 1.0]:
		var y := -4.0 if s < 0.0 else h + 4.0
		_frame.draw_colored_polygon(PackedVector2Array([Vector2(x - 6 + lean, y + s * 7), Vector2(x + 6 + lean, y + s * 7), Vector2(x, y - s * 2)]), MenuArt.C_MARK)


## Light out from the middle, more of it the rarer the part.
func _draw_burst() -> void:
	if won == "" or spinning or _flash <= 0.0:
		return
	var r := Part.rarity(won)
	var c := Part.color_of(won)
	var out := 1.0 - pow(1.0 - _flash, 3.0)
	var hold := 0.22 + 0.05 * r                      # it stays lit behind the part
	for k in 5:
		_burst.draw_circle(Vector2.ZERO, (26.0 + 9.0 * k) * (0.6 + 0.4 * out), Color(c, hold * 0.2), true, -1.0, true)
	for i in 6 + r * 6:
		var a := TAU * (i + 0.5 * (i % 2) * 0.6) / (6 + r * 6)
		var d := Vector2.from_angle(a)
		var far := (60.0 + 22.0 * r) * out * (1.0 if i % 2 == 0 else 0.72)
		var fade := 1.0 - _flash
		_burst.draw_line(d * far * 0.55, d * far, Color(c.lerp(Color.WHITE, 0.4), fade), 1.5 if r < 3 else 2.0, true)
	for k in maxi(r - 1, 1):
		_burst.draw_arc(Vector2.ZERO, (50.0 + 34.0 * k + 40.0) * out, 0.0, TAU, 64, Color(c, (1.0 - _flash) * 0.7), 1.5, true)
