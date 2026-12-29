extends CanvasLayer
## The opal mirror's question before a run: which class (Drayton, Dec 24 2026: "have the player select on starting the run again",
## in place of the hub's three stands). A card each; picking one puts its kit in your hands at once, so going back
## leaves you holding it. A class this save hasn't opened (Unlocks.class_open) shows how to instead. No class_name on purpose: the HUD preloads it.

const Unlocks := preload("res://scripts/Important/unlocks.gd")
const MenuArt := preload("res://scripts/UI/menu_art.gd")
const LOOK := {"saturation": 0.4, "tint": Color(0.66, 0.66, 0.78), "left": 0.6, "left_reach": 1.0}
const CARD := Vector2(142, 180)
const GAP := 8.0
const SIGN := 30.0

var cards := {}                  # class -> its Button


func _ready() -> void:
	layer = 14
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var back := MenuArt.backdrop(LOOK)
	add_child(back)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(root)
	root.set_anchors_preset(Control.PRESET_CENTER)
	var wide := CARD.x * 3.0 + GAP * 2.0
	root.offset_left = -wide * 0.5
	root.offset_right = wide * 0.5
	root.offset_top = -127
	root.offset_bottom = 127
	var title := MenuArt.title("Choose Your Class", Game.FONT_TITLE)
	title.position = Vector2(0, -4)
	root.add_child(title)
	var out := MenuArt.text_button("Back", Game.FONT_BODY, MenuArt.C_DIM)
	root.add_child(out)
	out.position = Vector2(wide - 34, 2)
	out.pressed.connect(close)
	var k := 0
	for id: String in ItemDB.CLASSES:
		_card(root, id, k)
		k += 1


func _card(root: Control, id: String, k: int) -> void:
	var c: Dictionary = ItemDB.CLASSES[id]
	var b := MenuArt.flat_button(CARD)
	b.focus_mode = Control.FOCUS_NONE
	root.add_child(b)
	b.position = Vector2(k * (CARD.x + GAP), 34)
	var face := Panel.new()
	face.size = CARD
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(face)
	b.set_meta("face", face)
	var tex := AtlasTexture.new()
	tex.atlas = load(HubSeals.SIGNS)
	tex.region = Rect2(k * SIGN, 0, SIGN, SIGN)
	var sign_ := TextureRect.new()
	sign_.texture = tex
	sign_.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sign_.position = Vector2(7, 7)
	sign_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(sign_)
	var name_ := MenuArt.label(c.name, Game.FONT_HEAD, MenuArt.C_GOLD)
	name_.position = Vector2(43, 12)
	b.add_child(name_)
	b.set_meta("head", [sign_, name_])
	var lock := MenuArt.label("", Game.FONT_BODY, MenuArt.C_TEXT)
	lock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lock.position = Vector2(8, 42)
	lock.size.x = CARD.x - 16
	b.add_child(lock)
	b.set_meta("lock", lock)
	var kit_box := Control.new()                         # what an open one shows
	kit_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(kit_box)
	b.set_meta("kit", kit_box)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 3)
	rows.position = Vector2(8, 42)
	kit_box.add_child(rows)
	var kit := ItemDB.starting_kit(id)
	for t: Array in [[c.desc, MenuArt.C_TEXT], [c.passive, MenuArt.C_GOLD.lerp(MenuArt.C_TEXT, 0.4)]]:
		var l := MenuArt.label(t[0], Game.FONT_SMALL, t[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = CARD.x - 16
		rows.add_child(l)
	var x := 8.0
	for it in kit.values():                              # what it starts with
		if it == null:
			continue
		var pic := TextureRect.new()
		pic.texture = load(ItemDB.icon_path(it))
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.position = Vector2(x, CARD.y - 28)
		pic.size = Vector2(22, 22)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		kit_box.add_child(pic)
		x += 26.0
	b.pressed.connect(pick.bind(id))
	b.mouse_entered.connect(func(): _dress(id, true))
	b.mouse_exited.connect(func(): _dress(id, false))
	cards[id] = b


func open() -> void:
	visible = true
	var ours := Game.open_classes()
	for id: String in cards:
		var b: Button = cards[id]
		b.disabled = id not in ours
		(b.get_meta("lock") as Control).visible = b.disabled
		if b.disabled:
			(b.get_meta("lock") as Label).text = _how(id)
		(b.get_meta("kit") as Control).visible = not b.disabled
		for c: Control in b.get_meta("head"):
			c.modulate = Color(0.4, 0.4, 0.45) if b.disabled else Color.WHITE
		_dress(id, false)
	Game.pad.select_control.call_deferred(cards[Game.player_class])


## What a locked one still takes.
func _how(id: String) -> String:
	if Unlocks.ready(Game.progress, id):
		return "%d opal at the opal pool" % Unlocks.GATES[id].price
	if not Unlocks.shown(Game.progress, id):           # one step at a time
		return "Locked"
	var left := Unlocks.missions(Game.progress, id).filter(func(m): return m.have < m.want)
	return "\n".join(["Locked"] + left.map(func(m): return m.text + ("" if m.want == 1 else "  %d/%d" % [m.have, m.want])))


func close() -> void:
	visible = false


## Clicking a card starts the run as that class (Drayton, Dec 24 2026: no separate "Begin Run").
func pick(id: String) -> void:
	if id not in Game.open_classes():
		return
	get_tree().call_group("Hub", "take", id)
	close()
	Game.start_run_as(id)


func _dress(id: String, hot: bool) -> void:
	hot = hot and not cards[id].disabled
	var sb := MenuArt.box(0)                          # only the card under the mouse lights up (Drayton, Dec 24 2026)
	sb.border_color = MenuArt.C_MARK if hot else MenuArt.C_DIM.darkened(0.55)
	if hot:
		sb.bg_color = Color(0.17, 0.11, 0.05, 0.92)
	(cards[id].get_meta("face") as Panel).add_theme_stylebox_override("panel", sb)
	(cards[id] as Control).modulate = Color.WHITE if hot else Color(0.72, 0.72, 0.76)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_action_pressed("quit"):
		close()
	get_viewport().set_input_as_handled()              # nothing under it hears the keys
