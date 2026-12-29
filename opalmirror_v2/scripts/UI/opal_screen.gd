extends CanvasLayer
## The hub's opal pool: what opal unlocks for this save (Unlocks). The branches of the skill tree down the left, and cursed items;
## the picked one's keystones beside them, those it starts with included, or how to open a branch this save hasn't yet. The first click on one asks, the second pays.
## No class_name on purpose: the HUD preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const Unlocks := preload("res://scripts/Important/unlocks.gd")
const SkillTree := preload("res://scripts/Important/skill_tree.gd")
const LOOK := {"saturation": 0.35, "tint": Color(0.5, 0.66, 0.74), "left": 0.7, "left_reach": 1.0, "right": 0.85, "right_reach": 0.7}
const SIZE := Vector2(444, 252)
const LEFT_W := 122.0
const RIGHT_X := 134.0
const ROW_H := 16.0
const CARD_H := 34.0
const C_OPAL := Color(0.62, 0.9, 1.0)
const STATUS_SAYS := {
	"burn": ["Burning enemies take damage over time.", "Ruby"],
	"poison": ["Poison stacks up and deals damage over time.", "Malachite"],
	"chill": ["Chilled enemies are slower. Enough chills freeze them.", "Sapphire"],
	"charge": ["Hits arc between shocked enemies.", "Topaz"],
	"crit": ["Exposed enemies take more damage.", "Amethyst"],
	"blood": ["Siphon drains enemies and fills your blood shield.", "Emerald"]}
const CURSED_SAYS := "From floor 2, items can turn up cursed: a big boon for a price, and it stays on until the next floor."

var branches := {}               # branch -> its Button on the left
var cards := {}                  # id -> its Button on the right (what the picked branch still sells)
var picked := ""
var _have: Label
var _note: Label
var _list: VBoxContainer
var _asking := ""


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
	root.offset_left = -SIZE.x * 0.5
	root.offset_right = SIZE.x * 0.5
	root.offset_top = -SIZE.y * 0.5
	root.offset_bottom = SIZE.y * 0.5
	var title := MenuArt.title("Opal Pool", Game.FONT_TITLE)
	title.position = Vector2(0, -6)
	root.add_child(title)
	_have = MenuArt.label("", Game.FONT_HEAD, C_OPAL)
	_have.position = Vector2(RIGHT_X + 8, 0)
	root.add_child(_have)
	var out := MenuArt.text_button("Back", Game.FONT_BODY, MenuArt.C_DIM)
	root.add_child(out)
	out.position = Vector2(SIZE.x - 34, 0)
	out.pressed.connect(close)
	var y := 25.0
	for branch: String in Unlocks.KEYS.keys() + [Unlocks.CURSED]:
		if branch == Unlocks.CURSED:
			y += 4.0
		var b := _branch_row(branch)
		root.add_child(b)
		b.position = Vector2(0, y)
		branches[branch] = b
		y += ROW_H
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	_list.position = Vector2(RIGHT_X, 25)
	root.add_child(_list)
	_note = MenuArt.label("", Game.FONT_SMALL, MenuArt.C_DIM)
	_note.position = Vector2(0, SIZE.y - 12)
	root.add_child(_note)


func _branch_row(branch: String) -> Button:
	var b := MenuArt.flat_button(Vector2(LEFT_W, ROW_H))
	b.focus_mode = Control.FOCUS_NONE
	var bar := MenuArt.bar(Vector2(LEFT_W, ROW_H - 1))
	b.add_child(bar)
	b.set_meta("bar", bar)
	var name_ := MenuArt.label(_title(branch), Game.FONT_SMALL, _color(branch))
	name_.position = Vector2(7, -1)
	b.add_child(name_)
	var n := MenuArt.label("", Game.FONT_SMALL, MenuArt.C_DIM)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	n.position = Vector2(LEFT_W - 42, -1)
	n.size.x = 36
	b.add_child(n)
	b.set_meta("count", n)
	b.pressed.connect(show_branch.bind(branch))
	return b


static func _data(branch: String) -> Dictionary:
	for from: Dictionary in [SkillTree.STATUS, SkillTree.CLASSES, SkillTree.MOVES]:
		if from.has(branch):
			return from[branch]
	return {}


static func _title(branch: String) -> String:
	if branch == Unlocks.CURSED:
		return "Cursed items"
	return _data(branch).get("name", SkillTree.REGION_NAMES.get(branch, ""))


static func _color(branch: String) -> Color:
	if branch == Unlocks.CURSED:
		return MenuArt.C_NO
	return SkillTree.COLORS["class" if SkillTree.CLASSES.has(branch) else ("move" if SkillTree.MOVES.has(branch) else branch)]


func open() -> void:
	visible = true
	show_branch(picked if picked != "" else Unlocks.KEYS.keys()[0])
	Game.pad.select_control.call_deferred(branches[picked])


func close() -> void:
	visible = false


func _open_branch(branch: String) -> bool:
	return branch == Unlocks.CURSED or Game.all_open() or Unlocks.branch_open(Game.progress, branch)


func _owned(id: String) -> bool:
	return Game.all_open() or Unlocks.has(Game.progress, id)


func show_branch(branch: String) -> void:
	picked = branch
	_asking = ""
	_fill()


func _fill() -> void:
	var all := Game.all_open()
	var have := int(Game.progress.get("opal", 0))
	_have.text = "Everything is unlocked on this save" if all else "%d opal" % have
	_note.text = "" if all else "Clear floors to earn opal. Deeper floors give much more, and you keep it when you die."
	for branch: String in branches:
		var ids: Array = [branch] if branch == Unlocks.CURSED else Unlocks.KEYS[branch].slice(Unlocks.FREE).map(func(k): return SkillTree.perk_id(k))
		var got := ids.filter(_owned).size()
		var free := 0 if branch == Unlocks.CURSED else Unlocks.FREE
		var n := branches[branch].get_meta("count") as Label
		n.text = "%d/%d" % [got + free, ids.size() + free]
		n.add_theme_color_override("font_color", C_OPAL if got == ids.size() else MenuArt.C_DIM)
		if not _open_branch(branch):
			n.text = "Locked"
		(branches[branch].get_meta("bar") as Control).visible = branch == picked
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	cards.clear()
	if picked == Unlocks.CURSED:
		_card("Cursed Items", CURSED_SAYS, picked, Unlocks.CURSED_PRICE)
		return
	if not _open_branch(picked):
		if SkillTree.STATUS.has(picked):
			_card(_title(picked), "%s Adds its skills, the %s gem and its bonuses on items." % STATUS_SAYS[picked], picked, Unlocks.price(Game.progress, picked))
		else:
			_card(_title(picked), Unlocks.class_how(picked), "", 0)
		return
	for i in Unlocks.KEYS[picked].size():
		var key: String = Unlocks.KEYS[picked][i]
		var says := ""
		for w: Array in _data(picked)["keys"]:
			if w[0] == key:
				says = w[1] + (" (%s only)" % String(w[3]).capitalize() if w.size() > 3 and SkillTree.CLASSES.has(w[3]) else "")
		_card(key, says, SkillTree.perk_id(key), 0 if i < Unlocks.FREE else Unlocks.PRICES[i - Unlocks.FREE])


## `price` 0: there from the start.
func _card(title: String, says: String, id: String, price: int) -> void:
	var wide := SIZE.x - RIGHT_X
	var mine := id != "" and (price == 0 or _owned(id))
	var can := int(Game.progress.get("opal", 0)) >= price
	var asking := _asking == id
	var b := MenuArt.flat_button(Vector2(wide, CARD_H))
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("id", id)
	var face := Panel.new()
	face.size = Vector2(wide, CARD_H)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(face)
	var dress := func(hot: bool) -> void:
		var sb := MenuArt.box(0)
		sb.border_color = C_OPAL if asking else (MenuArt.C_MARK if hot and not mine and can and id != "" else MenuArt.C_DIM.darkened(0.6))
		face.add_theme_stylebox_override("panel", sb)
	dress.call(false)
	b.mouse_entered.connect(dress.bind(true))
	b.mouse_exited.connect(dress.bind(false))
	var name_ := MenuArt.label(title, Game.FONT_SMALL, _color(picked) if mine else MenuArt.C_TEXT)
	name_.position = Vector2(7, 0)
	b.add_child(name_)
	var cost := MenuArt.label("Locked" if id == "" else "Unlocked" if mine else ("Unlock for %d?" % price if asking else "%d opal" % price), Game.FONT_SMALL,
			MenuArt.C_DIM if mine or id == "" else (C_OPAL if can else MenuArt.C_NO.darkened(0.15)))
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cost.position = Vector2(wide - 107, 0)
	cost.size.x = 100
	b.add_child(cost)
	var text := MenuArt.label(says, 8, MenuArt.C_TEXT if mine else MenuArt.C_DIM)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_constant_override("line_spacing", -2)
	text.position = Vector2(7, 12)
	text.size = Vector2(wide - 14, CARD_H - 13)
	b.add_child(text)
	_list.add_child(b)
	if not mine and id != "":
		cards[id] = b
		b.pressed.connect(_click.bind(id, can))


func _click(id: String, can: bool) -> void:
	if not can:
		Sfx.play("ui_click")
		return
	if _asking != id:
		_asking = id
		Sfx.play("ui_click")
	else:
		_asking = ""
		if Game.buy_unlock(id):
			Sfx.play("skill_unlock")
	_fill()
	for c in _list.get_children():                       # (the rows are new: a controller stays on the one it was on)
		if c.get_meta("id") == id:
			Game.pad.select_control.call_deferred(c)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_action_pressed("quit"):
		if _asking != "":
			_asking = ""
			_fill()
		else:
			close()
	get_viewport().set_input_as_handled()              # nothing under it hears the keys
