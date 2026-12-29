extends CanvasLayer
## The opal pool: what opal unlocks for this save (Unlocks), in the hub and from the end of a run. It opens on what there is to unlock,
## each saying what it adds to (Drayton, Dec 29 2026: "we need a first menu that has options"); a page then shows its things as round
## stones (OpalMedal), and the picked one on the right, with the button that pays. A page never buys on the first click. It starts with
## the skill tree alone and grows (Drayton, same day: "a bit overwhelming ... i wouldn't be sure where to start"): a page behind a gate
## shows only the gate's stone and its missions until that is bought.
## No class_name on purpose: the HUD preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const Unlocks := preload("res://scripts/Important/unlocks.gd")
const SkillTree := preload("res://scripts/Important/skill_tree.gd")
const Medal := preload("res://scripts/UI/opal_medal.gd")
const LOOK := {"saturation": 0.35, "tint": Color(0.5, 0.66, 0.74), "left": 0.7, "left_reach": 1.0, "right": 0.85, "right_reach": 0.7}
const SIZE := Vector2(444, 252)
const SIDE_X := 270.0
const TOP := 34.0
const C_OPAL := Medal.C_OPAL
const C_CURSED := Color(0.95, 0.3, 0.42)
const C_PART := Color("e0c48a")
const DOORS := {
	"tree": ["Skill Tree", "New sections and keystones for your skill tree", "tree", Color("ffc94d")],
	"class": ["Classes", "New classes, and more parts for their off-hands", "guardian", Color("e6e9f2")],
	"weapons": ["Weapons", "More heads and shafts among your drops", "res://assets/weapons/icons/head_maul.png", C_PART],
	"gear": ["Gear", "More armor, boots and flasks among your drops", "res://assets/weapons/icons/boots_runner.png", C_PART],
	"cursed": ["Cursed Items", "A new kind of drop: a big boon at a price", "curse", C_CURSED]}
const DOOR_GATE := {"tree": "skills", "weapons": "weapons", "gear": "gear", "cursed": Unlocks.CURSED}
const DOORS_AHEAD := 2                                   # locked doors shown, the next ones
## What a gate's stone says and shows.
const GATE_SAYS := {"skills": "Every level gives points to spend on skills, at the mirror between floors.", "moves": "Skills for dashes, jumps and slides.",
	"statuses": "Burn, Poison and four more: skills for your tree, gems and bonuses for your drops.",
	"weapons": "More weapon heads and shafts among your drops.", "gear": "More armor, boots and flasks among your drops.",
	"guardian_gear": "More shields, rims and emblems among your drops.", "grappler_gear": "More hooks, chains and gloves among your drops.",
	"arcanist_gear": "More staffs and scrolls among your drops."}
const GATE_PICTURE := {"skills": "tree", "moves": "dash", "statuses": "burn", "weapons": "head:hatchet", "gear": "armor:gambeson",
	"guardian_gear": "face:hide", "grappler_gear": "hook:harpoon", "arcanist_gear": "staff:crystal"}
const KIND_ROWS := {"head": "Heads", "haft": "Shafts", "armor": "Armor", "boots": "Boots", "flask": "Flasks", "face": "Shields", "rim": "Rims",
	"emblem": "Emblems", "hook": "Hooks", "chain": "Chains", "glove": "Gloves", "staff": "Staffs", "scroll": "Scrolls"}
const SECTION_SAYS := {
	"dash": "Skills for dashes and dash strikes.", "jump": "Skills for jumps and air strikes.", "slide": "Skills for slides and slide strikes.",
	"combo": "Skills for long combos and their milestones.", "wild": "3 Wildcards a run, each a rule of its own for any build.",
	"burn": "Burning enemies take damage over time.", "poison": "Poison stacks up and deals damage over time.",
	"chill": "Chilled enemies are slower. Enough chills freeze them.", "charge": "Hits arc between shocked enemies.",
	"crit": "Exposed enemies take more damage.", "blood": "Siphon drains enemies and fills your blood shield."}
const CURSED_SAYS := "From floor 2, items can turn up cursed: a big boon for a price, and it stays on until the next floor."

var page := ""                   # "" the first menu, else one of DOORS
var cls := "guardian"            # the class whose gear is shown
var doors := {}                  # page -> its Button on the first menu
var medals := {}                 # id -> its OpalMedal on this page
var keys := {}                   # keystone id -> its row's Button beside the picked section
var tabs := {}                   # class -> its Button
var picked := ""                 # the medal shown on the right
var key := ""                    # the keystone picked in it
var buy_btn: Button              # pays for what is picked (null when there is nothing to pay for)
var _title: Label
var _says: Label
var _have: Label
var _note: Label
var _back_btn: Button
var _body: Control               # the medals, or the first menu
var _side: Control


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
	_title = MenuArt.title("Opal Pool", Game.FONT_TITLE)
	_title.position = Vector2(0, -6)
	root.add_child(_title)
	_says = MenuArt.label("", Game.FONT_SMALL, MenuArt.C_DIM)
	_says.position = Vector2(1, 17)
	root.add_child(_says)
	_have = MenuArt.label("", Game.FONT_HEAD, C_OPAL)
	_have.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_have.position = Vector2(SIZE.x - 250, 0)
	_have.size.x = 206
	root.add_child(_have)
	_back_btn = MenuArt.text_button("Back", Game.FONT_BODY, MenuArt.C_DIM)
	root.add_child(_back_btn)
	_back_btn.position = Vector2(SIZE.x - 34, 0)
	_back_btn.pressed.connect(back_out)
	_body = Control.new()
	_side = Control.new()
	for c: Control in [_body, _side]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(c)
	_side.position = Vector2(SIDE_X, TOP)
	_note = MenuArt.label("", Game.FONT_SMALL, MenuArt.C_DIM)
	_note.position = Vector2(0, SIZE.y - 12)
	root.add_child(_note)


func open() -> void:
	visible = true
	cls = Game.player_class
	show_page("")


func close() -> void:
	visible = false


## The doors there are: the skill tree alone until it is bought, then what is open or on sale and the next few that aren't.
func _doors() -> Array:
	if Game.all_open():
		return DOORS.keys()
	if not _owned("skills"):
		return ["tree"]
	var ahead := 0
	var out: Array = []
	for d: String in DOORS:
		var gate: String = DOOR_GATE.get(d, "")
		if gate != "" and not _owned(gate) and not Unlocks.ready(Game.progress, gate):
			ahead += 1
			if ahead > DOORS_AHEAD:
				continue
		out.append(d)
	return out


## The gate this page still waits behind, "" once it is yours.
func _gate() -> String:
	var gate: String = DOOR_GATE.get(page, "")
	if page == "class":
		gate = cls if not _owned(cls) else Unlocks.PAGE_GATE[cls]
	return "" if gate == "" or _owned(gate) else gate


## A page leads back to the first menu, that one to the hub.
func back_out() -> void:
	if page == "" and Game.pool_due():
		Sfx.play("ui_click")
		return
	if page == "":
		close()
		return
	var from := page
	show_page("")
	Game.pad.select_control.call_deferred(doors[from])


func show_page(to: String) -> void:
	page = to
	picked = ""
	key = ""
	_fill()
	if page == "":
		Game.pad.select_control.call_deferred(doors.tree)
	elif not medals.is_empty():
		pick(medals.keys().filter(func(id): return not medals[id].mine and not medals[id].dear).slice(0, 1).reduce(func(_a, b): return b, medals.keys()[0]))
		Game.pad.select_control.call_deferred(medals[picked])


# ---------------- what things are ----------------

func _owned(id: String) -> bool:
	if Game.all_open() or Unlocks.has(Game.progress, id):
		return true
	if SkillTree.CLASSES.has(id):
		return Unlocks.class_open(Game.progress, id)
	if Unlocks.GATES.has(id):
		return false
	if id.contains(":"):
		return ItemDB.type_open(id.get_slice(":", 0), id.get_slice(":", 1))
	return Unlocks.KEYS.values().any(func(k): return SkillTree.perk_id(k[0]) == id)


func _price(id: String) -> int:
	return 0 if Game.all_open() else Unlocks.price(Game.progress, id)


func _opal() -> int:
	return int(Game.progress.get("opal", 0))


static func _keys_of(branch: String) -> Array:
	return Unlocks.KEYS.get(branch, []).map(func(k): return SkillTree.perk_id(k))


## Everything a page sells.
func _wares(of: String) -> Array:
	match of:
		"tree":
			var out: Array = SkillTree.SECTIONS.duplicate()
			for branch: String in Unlocks.KEYS:
				if Unlocks.branch_open(Game.progress, branch) or Game.all_open():
					out += _keys_of(branch).slice(Unlocks.FREE)
			return out
		"cursed": return [Unlocks.CURSED]
		"class": return SkillTree.CLASSES.keys() + Unlocks.parts("guardian") + Unlocks.parts("grappler") + Unlocks.parts("arcanist")
	return Unlocks.parts(of)


static func name_of(id: String) -> String:
	if Unlocks.GATES.has(id):
		return Unlocks.gate_name(id)
	if id.contains(":"):
		return ItemDB.table_for(id.get_slice(":", 0))[id.get_slice(":", 1)].name
	for from: Dictionary in [SkillTree.CLASSES, SkillTree.MOVES]:
		if from.has(id):
			return from[id].name
	return SkillTree.REGION_NAMES.get(id, "")


static func color_of(id: String) -> Color:
	if id == Unlocks.CURSED:
		return C_CURSED
	if GATE_PICTURE.has(id):
		return DOORS.tree[3] if id == "skills" else color_of(GATE_PICTURE[id])
	if id.contains(":"):
		return C_PART
	return SkillTree.COLORS["class" if SkillTree.CLASSES.has(id) else ("move" if SkillTree.MOVES.has(id) else id)]


static func _picture_of(id: String) -> String:
	if id == Unlocks.CURSED:
		return "curse"
	if GATE_PICTURE.has(id):
		return _picture_of(GATE_PICTURE[id]) if id != "skills" else "tree"
	if id.contains(":"):
		return "res://assets/weapons/icons/%s.png" % id.replace(":", "_")
	for gem: String in ItemDB.GEM_THEMES:
		if ItemDB.GEM_THEMES[gem][0] == id:
			return "res://assets/weapons/icons/gem_%s.png" % gem
	return id


## A keystone as the tree has it: [name, text, needs].
static func _key_row(branch: String, id: String) -> Array:
	for from: Dictionary in [SkillTree.STATUS, SkillTree.CLASSES, SkillTree.MOVES]:
		for w: Array in from.get(branch, {}).get("keys", []):
			if SkillTree.perk_id(w[0]) == id:
				return w
	return []


## [what it is, how to get it or what comes with it]
func _about(id: String) -> Array:
	if id == Unlocks.CURSED:
		return [CURSED_SAYS, ""]
	if GATE_SAYS.has(id):
		var first: String = Unlocks.GATES[id].get("gives", "")
		return [GATE_SAYS[id], "Comes with your %s skills." % ItemDB.CLASSES[Game.player_class].name if id == "skills" else "Comes with %s. The rest go on sale here." % name_of(first)]
	if SkillTree.CLASSES.has(id):
		var c: Dictionary = ItemDB.CLASSES[id]
		return ["Its skills are in your tree when you play it.", ""] if _owned(id) else [c.desc,
				"Adds the class, and the %s and %s to every class's drops." % [ItemDB.HEADS[c.kit.head].name, ItemDB.HAFTS[c.kit.haft].name]]
	if SECTION_SAYS.has(id):
		var gem: Array = ItemDB.GEM_THEMES.keys().filter(func(g): return ItemDB.GEM_THEMES[g][0] == id)
		return [SECTION_SAYS[id], "Adds a section to your tree%s." % ("" if gem.is_empty() else ", and the %s and %s bonuses to drops" % [ItemDB.GEMS[gem[0]].name, name_of(id)])]
	var kind := id.get_slice(":", 0)
	var type := id.get_slice(":", 1)
	var row: Dictionary = ItemDB.table_for(kind)[type]
	var says: String = row.desc
	if kind == "boots":
		says += " %s: %s." % [ItemDB.PERKS[row.perk].name, ItemDB.perk_desc(row.perk, 0)]
	if _owned(id):
		return [says, _mastery_text(id) if kind == "head" and not Game.all_open() else "Among your drops."]
	if kind == "scroll" and ItemDB.SCROLL_THEMES.has(type):
		return [says, "Comes with %s, in the Skill Tree." % name_of(ItemDB.SCROLL_THEMES[type][0])]
	for c: String in ItemDB.CLASSES:
		if ItemDB.CLASSES[c].kit.get(kind, "") == type:
			return [says, "Adds it to your drops. The %s also brings it." % ItemDB.CLASSES[c].name]
	return [says, "Adds it to your drops."]


## How near the merchant is to taking orders for it.
func _mastery_text(id: String) -> String:
	if Unlocks.mastered(Game.progress, id):
		return "Mastered: the merchant takes orders for it."
	var m := Unlocks.mastery(Game.progress, id)
	return ("To order it from the merchant, defeat enemies with it: %d/%d" if id.contains(":") else "To order its gem from the merchant, give it to enemies: %d/%d") % [m.x, m.y]


# ---------------- drawing it up ----------------

func _earn_text() -> String:
	return "" if Game.all_open() else "Clear floors to earn opal. Deeper floors give much more, and you keep it when you die."


func _clear(c: Control) -> void:
	for n in c.get_children():
		c.remove_child(n)
		n.queue_free()


func _fill() -> void:
	var all := Game.all_open()
	_have.text = "Everything is unlocked on this save" if all else "%d opal" % _opal()
	_note.text = _earn_text() if not Game.pool_due() else "Unlock the skill tree for your next run."
	_note.add_theme_color_override("font_color", C_OPAL if Game.pool_due() else MenuArt.C_DIM)
	_back_btn.visible = page != "" or not Game.pool_due()
	_title.text = "Opal Pool" if page == "" else DOORS[page][0]
	_says.text = "Unlocks for every run after this" if page == "" else DOORS[page][1] + "."
	_back_btn.text = "Close" if page == "" else "Back"
	_clear(_body)
	_clear(_side)
	doors.clear()
	medals.clear()
	tabs.clear()
	keys.clear()
	buy_btn = null
	match page:
		"": _fill_doors()
		"tree" when _gate() == "":
			var y := TOP
			for row: Array in _tree_rows():
				_row(row[0], row[1], y, true)
				y += 66.0
		"cursed": _row("", [Unlocks.CURSED], TOP + 40.0, true, 34.0)
		"tree", "weapons", "gear" when _gate() != "": _row("", [_gate()], TOP + 40.0, true, 34.0)
		"class":
			var x := 0.0
			for c: String in ItemDB.CLASSES:
				var b := MenuArt.text_button(ItemDB.CLASSES[c].name, Game.FONT_HEAD, MenuArt.C_GOLD if c == cls else MenuArt.C_DIM)
				b.position = Vector2(x, TOP - 2.0)
				_body.add_child(b)
				b.pressed.connect(func():
					cls = c
					show_page("class"))
				tabs[c] = b
				x += b.get_minimum_size().x + 16.0
			if _gate() != "":
				_row("", [_gate()], TOP + 40.0, true, 34.0)
			else:
				_part_rows(Unlocks.PAGES[cls], TOP + 22.0)
		_: _part_rows(Unlocks.PAGES[page], TOP)


## Movement and the statuses are one stone each until bought.
func _tree_rows() -> Array:
	return [["Movement", SkillTree.MOVES.keys() if _owned("moves") else ["moves"]], ["Statuses", SkillTree.STATUS.keys() if _owned("statuses") else ["statuses"]],
			["Combo, Wildcards and class skills", ["combo", "wild"] + SkillTree.CLASSES.keys().filter(_owned)]]


func _part_rows(kinds: Array, y: float) -> void:
	for kind: String in kinds:
		_row(KIND_ROWS[kind], ItemDB.table_for(kind).keys().map(func(t): return "%s:%s" % [kind, t]), y, false)
		y += 58.0


func _row(head: String, ids: Array, y: float, named: bool, radius: float = 14.0) -> void:
	var l := MenuArt.label(head, Game.FONT_SMALL, MenuArt.C_DIM)
	l.position = Vector2(1, y)
	_body.add_child(l)
	for i in ids.size():
		var m := Medal.new()
		m.id = ids[i]
		m.radius = radius
		m.color = color_of(ids[i])
		m.picture = _picture_of(ids[i])
		m.title = name_of(ids[i]) if named else ""
		m.custom_minimum_size = Vector2(43 if radius < 20.0 else 90, radius * 2.0 + (28.0 if named else 17.0))
		m.size = m.custom_minimum_size
		m.position = Vector2(i * 43.0 if radius < 20.0 else 85.0, y + 11.0)
		_body.add_child(m)
		medals[ids[i]] = m
		m.pressed.connect(func():
			Sfx.play("ui_click")
			pick(ids[i]))
		_dress(m)


func _dress(m: Medal) -> void:
	var cost := _price(m.id)
	m.mine = _owned(m.id)
	m.dear = not m.mine and (cost <= 0 or cost > _opal())
	m.under = "" if m.mine else ("%d opal" % cost if cost > 0 else "Locked")
	if not m.mine and m.id.begins_with("scroll:") and ItemDB.SCROLL_THEMES.has(m.id.get_slice(":", 1)):
		m.under = "With " + name_of(ItemDB.SCROLL_THEMES[m.id.get_slice(":", 1)][0])
	m.under_color = MenuArt.C_DIM.darkened(0.25) if m.dear else C_OPAL
	var ks := _keys_of(m.id)
	m.pips = Vector2i(ks.filter(_owned).size(), ks.size()) if m.mine and page == "tree" else Vector2i.ZERO
	m.queue_redraw()


func _fill_doors() -> void:
	var wide := 84.0
	var i := 0
	var some := _doors()
	for id: String in some:
		var gate: String = DOOR_GATE.get(id, "")
		var locked: bool = gate != "" and not _owned(gate)
		var b := MenuArt.flat_button(Vector2(wide, 172))
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(roundf((SIZE.x - some.size() * (wide + 6.0) + 6.0) * 0.5) + i * (wide + 6.0), 42)
		_body.add_child(b)
		var face := Panel.new()
		face.size = b.size
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(face)
		var dress := func(hot: bool) -> void:
			var sb := MenuArt.box(0)
			sb.border_color = MenuArt.C_MARK if hot else MenuArt.C_DIM.darkened(0.55)
			sb.bg_color = Color(0.1, 0.085, 0.12, 0.92) if hot else Color(0.055, 0.045, 0.07, 0.88)
			face.add_theme_stylebox_override("panel", sb)
		dress.call(false)
		b.mouse_entered.connect(dress.bind(true))
		b.mouse_exited.connect(dress.bind(false))
		var m := Medal.new()
		m.radius = 26.0
		m.color = DOORS[id][3]
		m.picture = cls if id == "class" else DOORS[id][2]
		m.mine = not locked
		m.dear = locked and _price(gate) == 0
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.size = Vector2(wide, 60)
		m.position = Vector2(0, 8)
		b.add_child(m)
		_wrap(b, DOORS[id][0], Game.FONT_HEAD, MenuArt.C_DIM if m.dear else DOORS[id][3], Vector2(3, 68), wide - 6.0, true)
		_wrap(b, "Points to spend on skills, every level" if gate == "skills" and locked else DOORS[id][1], Game.FONT_SMALL, MenuArt.C_DIM, Vector2(5, 86), wide - 10.0, true)
		b.pressed.connect(func():
			Sfx.play("ui_click")
			show_page(id))
		doors[id] = b
		i += 1
		if locked:
			if m.dear:
				var need: Dictionary = Unlocks.missions(Game.progress, gate)[0]
				_wrap(b, need.text, Game.FONT_SMALL, MenuArt.C_TEXT, Vector2(5, 122), wide - 10.0, true)
				if need.want > 1:
					_wrap(b, "%d / %d" % [need.have, need.want], Game.FONT_SMALL, C_OPAL, Vector2(3, 155), wide - 6.0, true)
			else:
				_wrap(b, "%d opal" % _price(gate), Game.FONT_HEAD, C_OPAL if _price(gate) <= _opal() else MenuArt.C_DIM, Vector2(3, 150), wide - 6.0, true)
			continue
		var wares := _wares(id)
		var prices: Array = wares.map(_price).filter(func(p): return p > 0)
		var left := prices.filter(func(p): return p <= _opal()).size()
		_wrap(b, "%d / %d" % [wares.filter(_owned).size(), wares.size()], Game.FONT_SMALL, MenuArt.C_TEXT, Vector2(3, 143), wide - 6.0, true)
		_wrap(b, "" if prices.is_empty() else "From %d opal" % prices.min(), Game.FONT_SMALL, C_OPAL if left > 0 else MenuArt.C_DIM.darkened(0.25), Vector2(3, 155), wide - 6.0, true)


func _wrap(to: Control, text: String, px: int, c: Color, at: Vector2, wide: float, middle: bool = false) -> Label:
	var l := MenuArt.label(text, px, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing", -2)
	l.position = at
	l.size = Vector2(wide, 10)
	if middle:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	to.add_child(l)
	return l


# ---------------- the picked one ----------------

func pick(id: String) -> void:
	picked = id
	key = ""
	_fill_side()


func pick_key(id: String) -> void:
	key = id
	_fill_side()


func _fill_side() -> void:
	for id: String in medals:
		medals[id].chosen = id == picked
	_clear(_side)
	keys.clear()
	buy_btn = null
	var wide := SIZE.x - SIDE_X
	var tall := SIZE.y - TOP - 16.0
	var face := Panel.new()
	face.size = Vector2(wide, tall)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := MenuArt.box(0)
	sb.border_color = color_of(picked).darkened(0.45)
	face.add_theme_stylebox_override("panel", sb)
	_side.add_child(face)
	var in_ := wide - 14.0
	var about := _about(picked)
	var y := 3.0
	_wrap(_side, name_of(picked), Game.FONT_HEAD, color_of(picked).lerp(Color.WHITE, 0.15), Vector2(7, y), in_)
	y += 16.0
	for i in 2:
		if about[i] != "" and not (i == 1 and _owned(picked) and SECTION_SAYS.has(picked)):
			var l := _wrap(_side, about[i], Game.FONT_SMALL, MenuArt.C_TEXT if i == 0 else MenuArt.C_DIM, Vector2(7, y), in_)
			y += l.get_minimum_size().y + 2.0
	if not Game.all_open() and SkillTree.STATUS.has(picked) and _owned(picked):
		y += _wrap(_side, _mastery_text(picked), Game.FONT_SMALL, MenuArt.C_DIM, Vector2(7, y), in_).get_minimum_size().y + 2.0
	if Unlocks.GATES.has(picked) and not _owned(picked) and _price(picked) == 0:      # what it still takes
		y += 5.0
		_wrap(_side, "To put it on sale:", Game.FONT_SMALL, MenuArt.C_DIM, Vector2(7, y), in_)
		y += 13.0
		for n: Dictionary in Unlocks.missions(Game.progress, picked):
			var done: bool = n.have >= n.want
			var l := _wrap(_side, n.text, Game.FONT_SMALL, C_OPAL if done else MenuArt.C_TEXT, Vector2(7, y), in_ - 34.0)
			_wrap(_side, "Done" if done else "%d/%d" % [n.have, n.want], Game.FONT_SMALL, C_OPAL if done else MenuArt.C_DIM, Vector2(in_ - 29.0, y), 36.0).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			y += l.get_minimum_size().y + 2.0
	elif page != "tree":                                # what it looks like, in the room that is left
		var art := TextureRect.new()
		art.texture = load(_art_of(picked))
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.size = Vector2.ONE * 80.0
		art.position = Vector2(roundf((wide - 80.0) * 0.5), roundf((y + tall - 26.0 - 80.0) * 0.5))
		art.modulate = C_CURSED.lerp(Color.WHITE, 0.3) if picked == Unlocks.CURSED else Color.WHITE
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_side.add_child(art)
	var ks := _keys_of(picked) if page == "tree" and _owned(picked) else []
	if not ks.is_empty():
		y += 3.0
		_wrap(_side, "Keystones, weakest first: 1 of yours a run", Game.FONT_SMALL, MenuArt.C_DIM, Vector2(7, y), in_)
		y += 12.0
		for id: String in ks:
			_key_line(id, y, wide)
			y += 13.0 if ks.size() < 6 else 11.0
		if key != "":
			_wrap(_side, _key_row(picked, key)[1], Game.FONT_SMALL, MenuArt.C_TEXT, Vector2(7, y + 2.0), in_)
	var target := key if key != "" else picked
	var cost := _price(target)
	if cost <= 0:
		return
	var can := cost <= _opal()
	var text := "Unlock · %d opal" % cost if can else "%d opal · you have %d" % [cost, _opal()]
	buy_btn = MenuArt.flat_button(Vector2(in_, 18))
	buy_btn.focus_mode = Control.FOCUS_NONE
	buy_btn.position = Vector2(7, tall - 24.0)
	var plate := Panel.new()
	plate.size = buy_btn.size
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_btn.add_child(plate)
	var dress := func(hot: bool) -> void:
		var box := MenuArt.box(0)
		box.bg_color = Color("16303a") if can and not hot else (Color("245263") if can else Color("17131f"))
		box.border_color = C_OPAL if can else MenuArt.C_DIM.darkened(0.6)
		plate.add_theme_stylebox_override("panel", box)
	dress.call(false)
	buy_btn.mouse_entered.connect(dress.bind(true))
	buy_btn.mouse_exited.connect(dress.bind(false))
	_wrap(buy_btn, text, Game.FONT_BODY, Color.WHITE if can else MenuArt.C_DIM, Vector2(0, 1), in_, true)
	buy_btn.pressed.connect(_buy.bind(target))
	_side.add_child(buy_btn)


## The big picture in the room that is left on the right.
static func _art_of(id: String) -> String:
	var pic := _picture_of(id)
	if pic.begins_with("res://"):
		return pic
	return "res://assets/weapons/icons/%s.png" % {"grappler": "hook_claw", "arcanist": "staff_ash", "guardian": "face_oak"}.get(id, "head_sickle")


func _key_line(id: String, y: float, wide: float) -> void:
	var mine := _owned(id)
	var open := _owned(picked)
	var b := MenuArt.flat_button(Vector2(wide - 2.0, 13))
	b.focus_mode = Control.FOCUS_NONE
	b.position = Vector2(1, y)
	var bar := MenuArt.bar(Vector2(wide - 2.0, 13))
	bar.visible = key == id
	b.add_child(bar)
	b.mouse_entered.connect(func(): bar.visible = true)
	b.mouse_exited.connect(func(): bar.visible = key == id)
	var cost := _price(id)
	_wrap(b, _key_row(picked, id)[0], Game.FONT_SMALL, color_of(picked) if mine and open else MenuArt.C_TEXT if cost > 0 else MenuArt.C_DIM, Vector2(6, -1), wide - 60.0)
	var says := "" if not open else "Yours" if mine else "%d opal" % cost if cost > 0 else "Locked"
	_wrap(b, says, Game.FONT_SMALL, MenuArt.C_DIM if mine else (C_OPAL if cost > 0 and cost <= _opal() else MenuArt.C_DIM.darkened(0.25)),
			Vector2(wide - 58.0, -1), 50.0).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.pressed.connect(func():
		Sfx.play("ui_click")
		pick_key(id)
		Game.pad.select_control.call_deferred(keys[id]))
	_side.add_child(b)
	keys[id] = b


func _buy(id: String) -> void:
	if _price(id) > _opal() or not Game.buy_unlock(id):
		Sfx.play("ui_click")
		return
	Sfx.play("skill_unlock")
	if Unlocks.GATES.has(id):                         # there is more on the page now
		_fill()
		var got: String = Unlocks.GATES[id].get("gives", id)
		pick(got if medals.has(got) else id if medals.has(id) else medals.keys()[0])
		medals[picked].flash()
		Game.pad.select_control.call_deferred(medals[picked])
		return
	_have.text = "%d opal" % _opal()
	_note.text = _earn_text()
	_note.add_theme_color_override("font_color", MenuArt.C_DIM)
	for m: Medal in medals.values():
		_dress(m)
	medals[picked].flash()
	_fill_side()
	Game.pad.select_control.call_deferred(medals[picked])


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_action_pressed("quit"):
		back_out()
	get_viewport().set_input_as_handled()              # nothing under it hears the keys
