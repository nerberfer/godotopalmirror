extends Control
## The pool's first menu while opal buys rolls (Unlocks.Chests): the chests in rows on the left, the picked one on the right with the
## shapes of all it holds, the odds and the button that pays; under them the classes and cursed items, which have pages of their own.
## OpalScreen owns it. No class_name on purpose.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const Chests := preload("res://scripts/Important/opal_chests.gd")
const Part := preload("res://scripts/UI/opal_part.gd")
const Medal := preload("res://scripts/UI/opal_medal.gd")
const C_OPAL := Medal.C_OPAL
const TILE := Vector2(82, 54)
const GAP := 5.0
const TOP := 34.0
const SIDE := Rect2(270, 34, 174, 204)
const ICON := {"head": "head_sickle_steel", "boots": "boots_runner", "gem": "gem_ruby", "haft": "haft_wood_steel", "pommel": "pommel_iron", "armor": "armor_leather",
	"face": "face_oak_steel", "chain": "chain_iron", "staff": "staff_ash_steel"}
const SMALL := 25.0              # a part's shape on the right

signal go(page: String)
signal roll(slot: String)

var picked := "head"
var tiles := {}                  # slot -> its Button
var pages := {}                  # page -> its Button
var parts := {}                  # part id -> its shape on the right
var buy_btn: Button
var _side: Control
var _about: Array[Label] = []    # what is pointed at: name, text
var _odds: Control


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func slots() -> Array:
	var all := Game.all_open()
	return Chests.SLOTS.keys() if all else Chests.shown(Game.progress, Game.open_classes())


## What is still to win; on a save with everything open, all of it (a roll there is a test, and free).
func left(slot: String) -> Array:
	return Chests.all_of(slot) if Game.all_open() else Chests.left(Game.progress, slot)


func price(slot: String) -> int:
	return 0 if Game.all_open() else Chests.price(Game.progress, slot)


static func opal() -> int:
	return int(Game.progress.get("opal", 0))


func can(slot: String) -> bool:
	return not left(slot).is_empty() and (Game.all_open() or price(slot) <= opal())


func fill() -> void:
	for n in get_children():
		remove_child(n)
		n.queue_free()
	tiles.clear()
	pages.clear()
	var all := slots()
	if not picked in all:
		picked = all[0]
	for i in all.size():
		_tile(all[i], Vector2((i % 3) * (TILE.x + GAP), TOP + (i / 3) * (TILE.y + GAP)))
	var y := TOP + ceilf(all.size() / 3.0) * (TILE.y + GAP) + 2.0
	if all.size() <= Chests.FIRST:
		var l := MenuArt.label("Open %d to raise more chests." % (Chests.FIRST - Chests.opened(Game.progress)), Game.FONT_SMALL, MenuArt.C_DIM)
		l.position = Vector2(1, y)
		add_child(l)
		y += 20.0
	var x := 0.0
	for p: Array in [["class", "Classes"], ["cursed", "Cursed Items"]]:
		var b := Button.new()
		b.text = p[1]
		b.add_theme_font_size_override("font_size", Game.FONT_BODY)
		MenuArt.dress(b, false, 2)
		b.position = Vector2(x, y)
		b.custom_minimum_size.x = 124.0
		add_child(b)
		x += 129.0
		b.pressed.connect(func():
			Sfx.play("ui_click")
			go.emit(p[0]))
		pages[p[0]] = b
	_side = Control.new()
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side.position = SIDE.position
	add_child(_side)
	_fill_side()


func _tile(slot: String, at: Vector2) -> void:
	var b := MenuArt.flat_button(TILE)
	b.focus_mode = Control.FOCUS_NONE
	b.position = at
	add_child(b)
	tiles[slot] = b
	var face := Panel.new()
	face.size = TILE
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(face)
	var empty := left(slot).is_empty()
	var art := TextureRect.new()
	art.texture = ItemDB.picture(ItemDB.PICTURE % ICON[slot])
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size = Vector2.ONE * 28.0
	art.position = Vector2(4, 14)
	art.modulate = Color(0.5, 0.5, 0.55) if empty else Color.WHITE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(art)
	_say(b, Chests.SLOTS[slot][0], Game.FONT_BODY, MenuArt.C_DIM if empty else MenuArt.C_TEXT, Vector2(5, 0), TILE.x - 6.0)
	var cost := price(slot)
	var free := Game.all_open()
	_say(b, "Empty" if empty else "Test" if free else "%d opal" % cost, Game.FONT_SMALL, C_OPAL if can(slot) else MenuArt.C_DIM, Vector2(37, 20), TILE.x - 38.0)
	var pips := Control.new()                        # a mark for each part it ever held, lit once it is yours
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pips)
	var of := _sorted(slot)
	pips.draw.connect(func():
		for i in of.size():
			var c := Part.color_of(of[i])
			var r := Rect2(5.0 + i * 4.3, TILE.y - 8.0, 3, 4)
			pips.draw_rect(r, c if _mine(of[i]) else c.darkened(0.7)))
	b.set_meta("face", face)
	b.mouse_entered.connect(_dress.bind(slot, true))
	b.mouse_exited.connect(_dress.bind(slot, false))
	b.pressed.connect(func():
		Sfx.play("ui_click")
		pick(slot))
	_dress(slot, false)


func _dress(slot: String, hot: bool) -> void:
	var sb := MenuArt.box(0)
	var on := slot == picked
	sb.border_color = C_OPAL if on else MenuArt.C_MARK if hot else MenuArt.C_DIM.darkened(0.55)
	sb.bg_color = Color(0.07, 0.12, 0.15, 0.95) if on else Color(0.13, 0.088, 0.055, 0.95) if hot else Color(0.06, 0.043, 0.037, 0.92)
	(tiles[slot].get_meta("face") as Panel).add_theme_stylebox_override("panel", sb)


func _mine(id: String) -> bool:
	return not Game.all_open() and Chests.open(Game.progress, id)


## A chest's parts, the rarest first.
static func _sorted(slot: String) -> Array:
	var out: Array = []
	for r in [4, 3, 2, 1]:
		out += Chests.all_of(slot).filter(func(id): return Part.rarity(id) == r)
	return out


func pick(slot: String) -> void:
	picked = slot
	for s: String in tiles:
		_dress(s, false)
	_fill_side()
	Game.pad.select_control.call_deferred(tiles[slot])


func _fill_side() -> void:
	for n in _side.get_children():
		_side.remove_child(n)
		n.queue_free()
	parts.clear()
	_about.clear()
	buy_btn = null
	var in_ := SIDE.size.x - 14.0
	var face := Panel.new()
	face.size = SIDE.size
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := MenuArt.box(0)
	sb.border_color = C_OPAL.darkened(0.5)
	face.add_theme_stylebox_override("panel", sb)
	_side.add_child(face)
	_say(_side, Chests.SLOTS[picked][0], Game.FONT_HEAD, C_OPAL.lerp(Color.WHITE, 0.3), Vector2(7, 3), in_)
	var all := _sorted(picked)
	for i in all.size():
		var id: String = all[i]
		var hold := Control.new()
		hold.size = Vector2.ONE * SMALL
		hold.position = Vector2(8.0 + (i % 6) * (SMALL + 1.5), 22.0 + (i / 6) * (SMALL + 2.0))
		_side.add_child(hold)
		var p := Part.new(id, SMALL)
		p.shown = 1.0 if _mine(id) else 0.0
		hold.add_child(p)
		parts[id] = p
		hold.mouse_entered.connect(_point.bind(id))
		hold.mouse_exited.connect(_point.bind(""))
	var y := 27.0 + ceilf(all.size() / 6.0) * (SMALL + 2.0)
	_about = [_say(_side, "", Game.FONT_BODY, MenuArt.C_TEXT, Vector2(7, y), in_), _say(_side, "", Game.FONT_SMALL, MenuArt.C_TEXT, Vector2(7, y + 14.0), in_)]
	_odds = Control.new()
	_odds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side.add_child(_odds)
	var rest := left(picked)
	if rest.is_empty():
		_say(_odds, "You have everything in here.", Game.FONT_BODY, MenuArt.C_DIM, Vector2(7, y), in_)
		return
	_say(_odds, "What you may get", Game.FONT_SMALL, MenuArt.C_DIM, Vector2(7, y), in_)
	var of := Chests.odds(rest)
	for r: int in of:
		y += 13.0
		_say(_odds, ItemDB.RARITIES[r].name, Game.FONT_BODY, ItemDB.RARITIES[r].color, Vector2(7, y), in_)
		_say(_odds, "%d%%" % maxi(roundi(of[r] * 100.0), 1), Game.FONT_BODY, MenuArt.C_TEXT, Vector2(7, y), in_).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	buy_btn = _pay()


## Points at a part: what it is once it is yours.
func _point(id: String) -> void:
	_odds.visible = id == ""
	var mine := id != "" and _mine(id)
	_about[0].text = "" if id == "" else Part.PartFX.row(id)[0] if mine else ItemDB.RARITIES[Part.rarity(id)].name
	_about[1].text = "" if id == "" else Part.PartFX.row(id)[1] if mine else "Not found yet"
	if id != "":
		_about[0].add_theme_color_override("font_color", Part.color_of(id))


func _pay() -> Button:
	var free := Game.all_open()
	var cost := price(picked)
	var yes := can(picked)
	var b := Button.new()
	b.text = "Test spin: free" if free else "Open: %d opal" % cost if yes else "%d / %d opal" % [opal(), cost]
	b.add_theme_font_size_override("font_size", Game.FONT_BODY)
	MenuArt.dress(b, yes, 3)
	b.disabled = not yes
	b.custom_minimum_size = Vector2(SIDE.size.x - 14.0, 20)
	b.position = Vector2(7, SIDE.size.y - 27.0)
	_side.add_child(b)
	b.pressed.connect(func(): roll.emit(picked))
	return b


func _say(to: Control, text: String, px: int, c: Color, at: Vector2, wide: float) -> Label:
	var l := MenuArt.label(text, px, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing", -2)
	l.position = at
	l.size = Vector2(wide, 10)
	to.add_child(l)
	return l
