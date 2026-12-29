extends Control
## The merchant's wares (Drayton, Dec 22 2026): the list on the left, the picked ware's text on the right, and the
## merchant in view between them. Hovering a row (mouse, controller or keyboard) picks it; a click buys it.
## An order (Drayton, Dec 29 2026) opens the list of what you have mastered; it waits in the next floor's first room (Package).
## Reforge opens a list of its own in the same place: what you wear, then its bonuses, then three to take one from (or none).
## No class_name on purpose: the HUD preloads it.

signal left

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const MenuList := preload("res://scripts/UI/menu_list.gd")
const ICON_COIN := preload("res://assets/ui/coin_icon.png")
const ICON_REFORGE := preload("res://assets/ui/reforge_icon.png")
const ICON_ORDER := preload("res://assets/ui/order_icon.png")
const ICON_POTION := preload("res://assets/sprites/potion.png")
const LOOK := {"saturation": 0.85, "tint": Color(0.92, 0.86, 0.8), "left": 0.92, "left_reach": 0.58, "right": 0.85, "right_reach": 0.5}
const FADE := 0.15
const ROW := Vector2(182, 28)
const PITCH := 30.0
const LIST := Vector2(190, 150)

var rows: Array[Dictionary] = []      # {button, bar, offer}
var info: RichTextLabel
var _offers: Array = []
var _hot := -1
var _back: ColorRect
var _coins: Label
var _wares: Control
var _note: Label
var _leave: MenuList
var _tw: Tween
var _scroll: ScrollContainer          # the rows, when there are more than fit
var step := "wares"                   # "wares", "order" for an order, then for a reforge "item", "line" and "pick"
var _deal: Dictionary = {}            # the reforge offer, and once chosen {item, line, picks}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_back = MenuArt.backdrop(LOOK)
	add_child(_back)
	var title := MenuArt.title("Mirror Merchant", 21)
	title.position = Vector2(20, 6)
	_back.add_child(title)
	var coin := _icon(ICON_COIN, Vector2(24, 37), Vector2(9, 9))
	_back.add_child(coin)
	_coins = MenuArt.label("", 10, MenuArt.C_GOLD)
	_coins.position = Vector2(37, 35)
	_back.add_child(_coins)
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(16, 58)
	_scroll.size = LIST
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	ScrollText.style_bar(_scroll.get_v_scroll_bar())
	_back.add_child(_scroll)
	_wares = Control.new()
	_wares.mouse_filter = MOUSE_FILTER_IGNORE
	_scroll.add_child(_wares)
	_note = MenuArt.label("", 9)
	_note.position = Vector2(22, 208)
	_note.size = Vector2(178, 24)
	_note.clip_text = true
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_constant_override("line_spacing", -2)
	_back.add_child(_note)
	_leave = MenuList.new()
	_leave.position = Vector2(16, 236)
	_back.add_child(_leave)
	var b := _leave.add("Leave", back)
	_leave.set_hot(-1)                                  # (lit only while it's picked)
	b.mouse_entered.connect(_pick.bind(-1))
	b.focus_entered.connect(_pick.bind(-1))

	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", MenuArt.box(7))
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.offset_left = -190.0
	box.offset_right = -14.0
	box.offset_top = 20.0
	box.anchor_bottom = 1.0
	box.offset_bottom = -20.0
	_back.add_child(box)
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	ScrollText.setup(info)                              # long descriptions scroll with the mouse wheel
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("normal_font_size", Game.font_px(9))
	info.add_theme_font_size_override("bold_font_size", Game.font_px(9))
	info.add_theme_color_override("default_color", MenuArt.C_TEXT)
	info.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(info)


## `offers` stays with the merchant, so bought items stay gone.
func open(offers: Array) -> void:
	_offers = offers
	step = "wares"
	_deal = {}
	_note.text = ""
	visible = true
	_fill()
	_pick(0 if not rows.is_empty() else -1)
	if not rows.is_empty():
		Game.pad.select_control.call_deferred(rows[0].button)
	if _tw:
		_tw.kill()
	modulate.a = 0.0
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 1.0, FADE)


## The wheel scrolls the text from anywhere (but over a list too long to fit), so you can keep the item you're reading about picked.
func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and not (_wares.custom_minimum_size.y > LIST.y and _scroll.get_global_rect().has_point(get_global_mouse_position())) and ScrollText.wheel(info, event):
		get_viewport().set_input_as_handled()


func _fill() -> void:
	for c in _wares.get_children():
		_wares.remove_child(c)
		c.queue_free()
	rows.clear()
	_coins.text = "%d coin%s" % [Game.coins, "" if Game.coins == 1 else "s"]
	_leave.rows[0].label.text = _way_out()
	_leave.set_hot(_leave.hot)                          # (its diamond follows the text)
	_list()
	_wares.custom_minimum_size = Vector2(ROW.x, rows.back().button.position.y + rows.back().button.size.y if not rows.is_empty() else 0.0)
	_scroll.scroll_vertical = 0


## What the bottom row says.
func _way_out() -> String:
	return {"wares": "Leave", "pick": "Keep the old one"}.get(step, "Back")


func _list() -> void:
	match step:
		"wares":
			for i in _offers.size():
				_row(i, _offers[i])
		"order":
			for id: String in Game.orders():
				var it := _sample(id)
				_choice(_order_name(id), MenuArt.C_TEXT, it, str(_deal.offer.price), 16.0, _order.bind(id))
		"item":
			for it in _worn():
				_choice(ItemDB.item_name(it[1]), ItemDB.rarity_color(it[1]), it[1], ItemDB.SLOT_LABELS[it[0]] if it[0] in ["gem", "sgem"] else "", 16.0, _go.bind("line", {"item": it[1]}))
		"line":
			for l in ItemDB.reforge_lines(_deal.item):
				var old = _line(l)
				_choice(ItemDB.reforge_text(old), ItemDB.reforge_color(old), _deal.item, str(_deal.offer.price), 32.0, _roll.bind(l))
		"pick":
			for p in _deal.picks:
				var after: Dictionary = _deal.item.duplicate(true)
				ItemDB.reforge_apply(after, _deal.line, p)
				_choice(ItemDB.reforge_text(p), ItemDB.reforge_color(p), after, "", 32.0, _take.bind(p))


# ---------------- an order ----------------

static func _order_name(id: String) -> String:
	return ItemDB.table_for(id.get_slice(":", 0))[id.get_slice(":", 1)].name


## What its text is read from: a plain one.
static func _sample(id: String) -> Dictionary:
	return {"kind": id.get_slice(":", 0), "type": id.get_slice(":", 1), "rarity": 1, "affixes": [], "ilvl": Game.floor_num + 1}


func _order(id: String) -> void:
	var err := Game.order_item(id, _deal.offer.price)
	if err != "":
		_say(err, true)
		return
	_offers.erase(_deal.offer)
	_go("wares")
	_say("%s ordered. It waits where the next floor starts." % _order_name(id))


# ---------------- the reforge ----------------

## [slot, item] for all you wear that has a bonus to replace.
func _worn() -> Array:
	var out: Array = []
	for slot in ItemDB.SLOT_DEFS:
		if not ItemDB.reforge_lines(Game.equipped.get(slot)).is_empty():
			out.append([slot, Game.equipped[slot]])
	return out


func _line(l: int):
	return _deal.item.prop if l == ItemDB.PROP_LINE else _deal.item.affixes[l]


const ASK := {"wares": "", "order": "Order what?", "item": "Reforge which item?", "line": "Replace which bonus?", "pick": ""}

func _ask() -> String:
	return ASK[step]


func _go(to: String, more: Dictionary = {}) -> void:
	step = to
	_deal.merge(more, true)
	_say(_ask())
	_fill()
	_pick(0 if not rows.is_empty() else -1)
	if not rows.is_empty():
		Game.pad.select_control.call_deferred(rows[0].button)


func _say(text: String, bad: bool = false) -> void:
	_note.add_theme_color_override("font_color", MenuArt.C_NO if bad else MenuArt.C_GOLD)
	_note.text = text


func _roll(l: int) -> void:
	if Game.coins < _deal.offer.price:
		_say("Not enough coins", true)
		return
	_go("pick", {"line": l, "picks": Game.reforge_roll(_deal.offer, _deal.item, l)})
	_say("Instead of: " + ItemDB.reforge_text(_line(l)))


func _take(p) -> void:
	Game.reforge_take(_deal.item, _deal.line, p)
	_go("wares")
	_say("Reforged: %s." % ItemDB.item_name(_deal.item))


## Leave, Back or Keep the old one; Esc too.
func back() -> void:
	match step:
		"wares": left.emit()
		"line": _go("item")
		_: _go("wares")


## A row of the reforge: a line or two of text, and what's on the right (a price, a socket).
func _choice(text: String, col: Color, item: Dictionary, right: String, h: float, press: Callable) -> void:
	var i := rows.size()
	var b := MenuArt.flat_button(Vector2(ROW.x, h - 1.0))
	b.position = Vector2(0, i * h)
	var bar := MenuArt.bar(Vector2(ROW.x, h - 1.0))
	b.add_child(bar)
	var priced := right.is_valid_int()
	var l := MenuArt.label(text, 9, col)
	l.position = Vector2(6, -1)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if h > 20.0 else TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.max_lines_visible = 2 if h > 20.0 else 1
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_constant_override("line_spacing", -2)
	b.add_child(l)
	l.set_size.call_deferred(Vector2(ROW.x - (46.0 if right != "" else 10.0), h))        # (sooner, it is as wide as one line)
	if right != "":
		var r := MenuArt.label(right, 10 if priced else 8, (MenuArt.C_NO if Game.coins < int(right) else MenuArt.C_GOLD) if priced else MenuArt.C_DIM)
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		r.position = Vector2(ROW.x - (76.0 if priced else 66.0), -1)
		r.size = Vector2(60, h)
		b.add_child(r)
		if priced:
			b.add_child(_icon(ICON_COIN, Vector2(ROW.x - 13.0, h * 0.5 - 5.0), Vector2(9, 9)))
	b.mouse_entered.connect(_pick.bind(i))
	b.focus_entered.connect(_pick.bind(i))
	b.pressed.connect(press)
	_wares.add_child(b)
	rows.append({"button": b, "bar": bar, "item": item})
	bar.visible = i == _hot


func _row(i: int, offer: Dictionary) -> void:
	var pitch := minf(PITCH, LIST.y / _offers.size())      # (all of them in view)
	var tall := minf(ROW.y, pitch)
	var b := MenuArt.flat_button(Vector2(ROW.x, tall))
	b.position = Vector2(0, i * pitch)
	var bar := MenuArt.bar(Vector2(ROW.x, tall))
	b.add_child(bar)
	var slot := InvSlot.new()                           # the bag's own frame: rarity border and theme pips
	slot.mouse_filter = MOUSE_FILTER_IGNORE
	slot.position = Vector2(5, 0)
	slot.scale = Vector2.ONE * tall / ROW.y
	b.add_child(slot)
	var name_ := ""
	var kind := ""
	var col := MenuArt.C_TEXT
	match offer.type:
		"part":
			slot.set_item(offer.item)
			name_ = ItemDB.item_name(offer.item)
			kind = ItemDB.KIND_NAMES.get(offer.item.kind, "")
			col = ItemDB.rarity_color(offer.item)
		"potion":
			slot.set_item(null)
			slot._icon.texture = ICON_POTION
			name_ = "Healing Draught"
			kind = "+1 flask dose"
		"reforge":
			slot.set_item(null)
			slot._icon.texture = ICON_REFORGE
			name_ = "Reforge"
			kind = "Replace one bonus"
		"order":
			slot.set_item(null)
			slot._icon.texture = ICON_ORDER
			name_ = "Order"
			kind = "For the next floor" if not Game.orders().is_empty() else "Nothing mastered yet"
	var poor: bool = Game.coins < offer.price
	var n := MenuArt.label(name_, 10, col)
	n.position = Vector2(38, -1 if tall > 26.0 else -2)
	n.size = Vector2(112, 14)
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_child(n)
	var k := MenuArt.label(kind, 8, MenuArt.C_DIM)
	k.position = Vector2(38, 12 if tall > 26.0 else 10)
	b.add_child(k)
	var price := MenuArt.label(str(offer.price), 10, MenuArt.C_NO if poor else MenuArt.C_GOLD)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price.position = Vector2(134, 5)
	price.size = Vector2(32, 14)
	b.add_child(price)
	b.add_child(_icon(ICON_COIN, Vector2(169, 7), Vector2(9, 9)))
	if poor:                                            # still readable, and a click says why not
		slot.modulate = Color(0.6, 0.6, 0.6)
		n.modulate = Color(0.75, 0.75, 0.75)
	b.mouse_entered.connect(_pick.bind(i))
	b.focus_entered.connect(_pick.bind(i))
	b.pressed.connect(_buy.bind(i))
	_wares.add_child(b)
	rows.append({"button": b, "bar": bar, "offer": offer})
	bar.visible = i == _hot


## Light row `i` and show its text (-1: the Leave row; the text stays).
func _pick(i: int) -> void:
	_hot = i
	for k in rows.size():
		(rows[k].bar as Control).visible = k == i
	_leave.set_hot(0 if i < 0 else -1)
	if i < 0:
		return
	if rows[i].has("item"):
		ScrollText.set_text(info, ItemDB.tooltip_bb(rows[i].item, Game.equipped, Game.boons, step == "pick"))
		return
	match rows[i].offer.type:
		"part": ScrollText.set_text(info, ItemDB.tooltip_bb(rows[i].offer.item, Game.equipped, Game.boons, true))
		"potion": ScrollText.set_text(info, "+1 flask dose (%s raises it, click drinks).\nFlask: %d / %d" % [
				Game.key_name("drink"), Game.potions, Game.max_potions()])
		"order": ScrollText.set_text(info, "Pay now, and a package waits where the next floor starts. Uncommon or better.\n\nHe finds what you have mastered:\n%s" % _mastery())
		"reforge": ScrollText.set_text(info, "Replaces one bonus on an item you wear.\n\nPick the bonus, pay, then take one of 3 others or keep the old one.\n\nThe price goes up each time.")


## The closest to mastered, or how to begin.
func _mastery() -> String:
	var mine: Array = Game.orders()
	if not mine.is_empty():
		return ", ".join(mine.map(_order_name)) + "."
	var says: Array = []
	for st: String in Game.open_statuses():
		says.append([Game.Unlocks.mastery(Game.progress, st), "Give enemies %s" % Game.SkillTree.REGION_NAMES[st]])
	for h: String in ItemDB.HEADS:
		if Game.part_open("head", h):
			says.append([Game.Unlocks.mastery(Game.progress, "head:" + h), "Defeat enemies with the %s" % ItemDB.HEADS[h].name])
	says.sort_custom(func(a, b): return float(a[0].x) / a[0].y > float(b[0].x) / b[0].y)
	return "\n".join(says.slice(0, 5).map(func(s): return "%s  %d/%d" % [s[1], s[0].x, s[0].y]))


func _buy(i: int) -> void:
	var offer: Dictionary = rows[i].offer
	if offer.type == "order":
		if Game.orders().is_empty():
			_say("Master a status or a weapon head first", true)
		elif Game.coins < offer.price:
			_say("Not enough coins", true)
		else:
			_deal = {"offer": offer}
			_go("order")
		return
	if offer.type == "reforge":
		if Game.coins < offer.price:
			_say("Not enough coins", true)
		elif _worn().is_empty():
			_say("Nothing you wear has a bonus to replace", true)
		else:
			_deal = {"offer": offer}
			_go("item")
		return
	var err := Game.buy(offer)
	_say(err, err != "")
	if err != "":
		return
	match offer.type:
		"part":
			_offers.erase(offer)
			_note.text = "Bought! It's in your bag (%s)." % Game.key_name("inventory")
		"potion": _note.text = "Flask: %d / %d" % [Game.potions, Game.max_potions()]
	_fill()
	_pick(mini(i, rows.size() - 1))
	if not rows.is_empty():
		Game.pad.select_control.call_deferred(rows[_hot].button)


static func _icon(tex: Texture2D, at: Vector2, size_: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = at
	t.size = size_
	return t
