extends Control
## The merchant's wares (Drayton, Dec 22 2026): the list on the left, the picked ware's text on the right, and the
## merchant in view between them. Hovering a row (mouse, controller or keyboard) picks it; a click buys it.
## No class_name on purpose: the HUD preloads it.

signal left

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const MenuList := preload("res://scripts/UI/menu_list.gd")
const ICON_COIN := preload("res://assets/ui/coin_icon.png")
const ICON_POTION := preload("res://assets/sprites/potion.png")
const LOOK := {"saturation": 0.85, "tint": Color(0.92, 0.86, 0.8), "left": 0.92, "left_reach": 0.58, "right": 0.85, "right_reach": 0.5}
const FADE := 0.15
const ROW := Vector2(182, 28)
const PITCH := 30.0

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
	_wares = Control.new()
	_wares.mouse_filter = MOUSE_FILTER_IGNORE
	_wares.position = Vector2(16, 58)
	_back.add_child(_wares)
	_note = MenuArt.label("", 9)
	_note.position = Vector2(22, 211)
	_back.add_child(_note)
	_leave = MenuList.new()
	_leave.position = Vector2(16, 236)
	_back.add_child(_leave)
	var b := _leave.add("Leave", func(): left.emit())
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


## The wheel scrolls the text from anywhere, so you can keep the item you're reading about picked.
func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and ScrollText.wheel(info, event):
		get_viewport().set_input_as_handled()


func _fill() -> void:
	for c in _wares.get_children():
		_wares.remove_child(c)
		c.queue_free()
	rows.clear()
	_coins.text = "%d coin%s" % [Game.coins, "" if Game.coins == 1 else "s"]
	for i in _offers.size():
		_row(i, _offers[i])


func _row(i: int, offer: Dictionary) -> void:
	var b := MenuArt.flat_button(ROW)
	b.position = Vector2(0, i * PITCH)
	var bar := MenuArt.bar(Vector2(ROW.x, ROW.y))
	b.add_child(bar)
	var slot := InvSlot.new()                           # the bag's own frame: rarity border and theme pips
	slot.mouse_filter = MOUSE_FILTER_IGNORE
	slot.position = Vector2(5, 0)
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
			kind = "One dose for your flask"
		"reforge":
			slot.set_item(null)
			var head = Game.equipped.get("head")
			slot._icon.texture = load(ItemDB.icon_path(head)) if head != null else null
			name_ = "Reforge"
			kind = "New bonuses for your weapon"
	var poor: bool = Game.coins < offer.price
	var n := MenuArt.label(name_, 10, col)
	n.position = Vector2(38, -1)
	n.size = Vector2(112, 14)
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_child(n)
	var k := MenuArt.label(kind, 8, MenuArt.C_DIM)
	k.position = Vector2(38, 12)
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
	match rows[i].offer.type:
		"part": ScrollText.set_text(info, ItemDB.tooltip_bb(rows[i].offer.item, Game.equipped, Game.boons, true))
		"potion": ScrollText.set_text(info, "+1 dose for your flask (%s raises it, click drinks).\nFlask: %d / %d" % [
				Game.key_name("drink"), Game.potions, Game.max_potions()])
		"reforge": ScrollText.set_text(info, "Rerolls the random bonuses on your equipped head, shaft and gem.")


func _buy(i: int) -> void:
	var offer: Dictionary = rows[i].offer
	var err := Game.buy(offer)
	_note.add_theme_color_override("font_color", MenuArt.C_NO if err != "" else MenuArt.C_GOLD)
	if err != "":
		_note.text = err
		return
	match offer.type:
		"part":
			_offers.erase(offer)
			_note.text = "Bought! It's in your bag (%s)." % Game.key_name("inventory")
		"potion": _note.text = "Flask: %d / %d" % [Game.potions, Game.max_potions()]
		"reforge": _note.text = "Reforged: new bonuses."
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
