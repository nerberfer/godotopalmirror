extends CanvasLayer
## The opal pool: what opal unlocks for this save (Unlocks), in the hub and from the end of a run. It opens on what there is to unlock,
## each saying what it adds to (Drayton, Dec 29 2026: "we need a first menu that has options"); a page then shows its things as round
## stones (OpalMedal), and the picked one on the right, with the button that pays. A page never buys on the first click. It starts with
## the skill tree alone and grows (Drayton, same day: "a bit overwhelming ... i wouldn't be sure where to start"): a page behind a gate
## is a card with a button of its own until that is bought. Few words (Drayton, same day: "this is for a brand new player. they need to be
## introduced slowly, but too much text will be overwhelming"): one line a thing, said once, and nothing named before it is of use.
## While the skill tree is off (Game.tree_rules) its first menu is the chests instead (OpalShelf, and OpalReel as one is opened), and only
## the classes and cursed items keep a page (Drayton, Dec 30 2026).
## No class_name on purpose: the HUD preloads it.

const Shelf := preload("res://scripts/UI/opal_shelf.gd")
const Reel := preload("res://scripts/UI/opal_reel.gd")
const MenuArt := preload("res://scripts/UI/menu_art.gd")
const Unlocks := preload("res://scripts/Important/unlocks.gd")
const SkillTree := preload("res://scripts/Important/skill_tree.gd")
const Popup_ := preload("res://scripts/UI/unlock_popup.gd")
const Medal := preload("res://scripts/UI/opal_medal.gd")
const LOOK := {"saturation": 0.35, "tint": Color(0.5, 0.66, 0.74), "left": 0.7, "left_reach": 1.0, "right": 0.85, "right_reach": 0.7}
const SIZE := Vector2(444, 252)
const SIDE_X := 270.0
const TOP := 34.0
const C_OPAL := Medal.C_OPAL
const C_CURSED := Color(0.95, 0.3, 0.42)
const C_PART := Color("e0c48a")
const DOORS := {
	"tree": ["Skill Tree", "New skills to learn", "tree", Color("ffc94d")],
	"class": ["Classes", "New ways to fight", "guardian", Color("e6e9f2")],
	"weapons": ["Weapons", "New weapons to find", "res://assets/ui/items/head_maul_steel.png", C_PART],
	"gear": ["Gear", "New armor, boots and flasks to find", "res://assets/ui/items/boots_runner.png", C_PART],
	"cursed": ["Cursed Items", "Great power, at a price", "curse", C_CURSED]}
const DOOR_GATE := {"tree": "skills", "weapons": "weapons", "gear": "gear", "cursed": Unlocks.CURSED}
const DOORS_AHEAD := 1                                   # locked doors shown: the next one
const KEYS_FROM := 3                                     # runs before keystones are named, unless you have learned one
const PAGE_SAYS := {"tree": "", "weapons": "What you unlock can turn up in your runs.", "gear": "What you unlock can turn up in your runs.", "class": "", "cursed": ""}
## What a gate's stone says and shows.
const GATE_SAYS := {"skills": "Learn a new skill as you level up.", "moves": "Better dashes, jumps and slides.",
	"statuses": "Burn, freeze or poison your enemies.",
	"weapons": "New weapons to find.", "gear": "New armor, boots and flasks to find.",
	"guardian_gear": "New shield parts to find.", "grappler_gear": "New grapple parts to find.",
	"arcanist_gear": "New staffs and spells to find."}
const GATE_PICTURE := {"skills": "tree", "moves": "dash", "statuses": "burn", "weapons": "head:hatchet", "gear": "armor:gambeson",
	"guardian_gear": "face:hide", "grappler_gear": "hook:harpoon", "arcanist_gear": "staff:crystal"}
const KIND_ROWS := {"head": "Heads", "haft": "Shafts", "armor": "Armor", "boots": "Boots", "flask": "Flasks", "face": "Shields", "rim": "Rims",
	"emblem": "Emblems", "hook": "Hooks", "chain": "Chains", "glove": "Gloves", "staff": "Staffs", "scroll": "Scrolls"}
const SECTION_SAYS := {
	"dash": "Dash skills.", "jump": "Jump skills.", "slide": "Slide skills.",
	"combo": "Rewards for long combos.", "wild": "Rare skills that bend the rules.",
	"burn": "Set enemies on fire.", "poison": "Poison that builds with every hit.",
	"chill": "Slow enemies, then freeze them.", "charge": "Lightning jumps between enemies.",
	"crit": "Weak spots that take more damage.", "blood": "Drain enemies to shield yourself."}
const CURSED_SAYS := "Strong items with a drawback. Once worn, they stay on until the next floor."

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
var shelf: Shelf                 # the chests
var reel: Reel                   # one being opened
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
	shelf = Shelf.new()
	root.add_child(shelf)
	shelf.go.connect(show_page)
	shelf.roll.connect(_roll)
	reel = Reel.new()
	back.add_child(reel)
	reel.done.connect(_rolled)
	reel.visibility_changed.connect(func(): root.visible = not reel.visible)


## Opens a chest: what comes out is yours before the reel turns.
func _roll(slot: String) -> void:
	if reel.visible or not shelf.can(slot):
		return
	var from := shelf.left(slot)
	var id: String = Unlocks.Chests.roll(from) if Game.all_open() else Game.open_opal_chest(slot)
	if id == "":
		return
	reel.spin(slot, id, from, -1 if Game.all_open() else shelf.price(slot), shelf.can(slot))


func _rolled(again: bool) -> void:
	_fill()
	if again:
		_roll(shelf.picked)
	else:
		Game.pad.select_control.call_deferred(shelf.tiles[shelf.picked])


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
		if d == "class" and not _class_met():
			continue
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
	if reel.visible:
		reel.skip()
		return
	if page == "" and Game.pool_due():
		Sfx.play("ui_click")
		return
	if page == "":
		close()
		return
	var from := page
	show_page("")
	Game.pad.select_control.call_deferred(doors[from] if doors.has(from) else shelf.pages[from])


func show_page(to: String) -> void:
	page = to
	picked = ""
	key = ""
	_fill()
	if shelf.visible:
		Game.pad.select_control.call_deferred(shelf.tiles[shelf.picked])
	elif not doors.is_empty():
		Game.pad.select_control.call_deferred(doors.values()[0])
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
		return not id in Unlocks.gates()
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
		return ItemDB.PICTURE % id.replace(":", "_")
	for gem: String in ItemDB.GEM_THEMES:
		if ItemDB.GEM_THEMES[gem][0] == id:
			return ItemDB.PICTURE % ("gem_" + gem)
	return id


## A keystone as the tree has it: [name, text, needs].
static func _key_row(branch: String, id: String) -> Array:
	for from: Dictionary in [SkillTree.STATUS, SkillTree.CLASSES, SkillTree.MOVES]:
		for w: Array in from.get(branch, {}).get("keys", []):
			if SkillTree.perk_id(w[0]) == id:
				return w
	return []


## [what it is, what comes with it]: a line each.
func _about(id: String) -> Array:
	if id == Unlocks.CURSED:
		return [CURSED_SAYS, ""]
	if GATE_SAYS.has(id):
		return [GATE_SAYS[id], _first_of(id)]
	if SkillTree.CLASSES.has(id):
		return [Popup_.CLASS_SAYS[id], ""] if page == "class" else ["Your %s skills." % name_of(id), ""]
	if SECTION_SAYS.has(id):
		var gem: Array = ItemDB.GEM_THEMES.keys().filter(func(g): return ItemDB.GEM_THEMES[g][0] == id)
		return [SECTION_SAYS[id], _mastery_text(id) if _owned(id) else "New skills%s." % ("" if gem.is_empty() else ", and %s gems to find" % ItemDB.GEMS[gem[0]].name)]
	var kind := id.get_slice(":", 0)
	var type := id.get_slice(":", 1)
	var row: Dictionary = ItemDB.table_for(kind)[type]
	var says: String = row.desc if kind != "boots" else ItemDB.perk_desc(row.perk, 0) + "."
	if _owned(id):
		var well := _mastery_text(id) if kind == "head" else ""
		return [says, well if well != "" else "Unlocked."]
	if kind == "scroll" and ItemDB.SCROLL_THEMES.has(type):
		return [says, "Comes with %s, in the Skill Tree." % name_of(ItemDB.SCROLL_THEMES[type][0])]
	return [says, ""]


## The first thing a gate brings.
static func _first_of(gate: String) -> String:
	var first: String = Unlocks.GATES[gate].get("gives", "")
	return "" if first == "" else "Starts with %s." % (name_of(first) if not first.contains(":") else "the " + name_of(first))


## How near the merchant is to taking orders for it: said once you are well on the way.
func _mastery_text(id: String) -> String:
	if Game.all_open() or not (SkillTree.STATUS.has(id) or id.begins_with("head:")):
		return ""
	var m := Unlocks.mastery(Game.progress, id)
	if m.x >= m.y:
		return "Mastered. The merchant takes orders."
	return "Mastery: %d/%d enemies" % [m.x, m.y] if m.x * 4 >= m.y else ""


## The classes wait until the skill tree has grown a little, or until one of them is in reach.
func _class_met() -> bool:
	if Game.all_open() or _owned("moves") and _owned("statuses"):
		return true
	for c: String in SkillTree.CLASSES:
		if _owned(Unlocks.PAGE_GATE[c]) or Unlocks.ready(Game.progress, Unlocks.PAGE_GATE[c]):
			return true
	return false


## Keystones are named once you have met one, or after a few runs.
func _keys_met() -> bool:
	return Game.all_open() or Unlocks._count(Game.progress, "keys") > 0 or int(Game.progress.get("runs", 0)) >= KEYS_FROM \
			or Unlocks.sold_keys().any(func(k): return Unlocks.has(Game.progress, k))


## The rest of the tree's page, once it is within reach.
func _more_met(id: String) -> bool:
	if _owned(id) or Unlocks.ready(Game.progress, id):
		return true
	return _owned("moves") and _owned("statuses") if id == "combo" else Unlocks._count(Game.progress, "keys") > 0


# ---------------- drawing it up ----------------

func _earn_text() -> String:
	if page != "" or Game.all_open():
		return ""
	for d: Button in doors.values():                     # (said when there is nothing to spend it on)
		if d.has_meta("pays"):
			return ""
	return "Clear floors to earn opal."


func _clear(c: Control) -> void:
	for n in c.get_children():
		c.remove_child(n)
		n.queue_free()


func _fill() -> void:
	var all := Game.all_open()
	_have.text = "Everything is unlocked on this save" if all else "%d opal" % _opal()
	_back_btn.visible = page != "" or not Game.pool_due()
	_title.text = "Opal Pool" if page == "" else DOORS[page][0]
	_says.text = "What you unlock here is yours for good." if page == "" else PAGE_SAYS[page]
	_back_btn.text = "Close" if page == "" else "Back"
	_clear(_body)
	_clear(_side)
	doors.clear()
	medals.clear()
	tabs.clear()
	keys.clear()
	buy_btn = null
	shelf.visible = page == "" and not Game.tree_rules
	if shelf.visible:
		shelf.fill()
		_says.text = "Open a chest for a new part to find in your runs."
		_note.text = ""
		return
	match page:
		"": _fill_doors()
		"tree" when not _owned("moves") and not _owned("statuses"):
			_cards(["moves", "statuses"].map(func(g): return [g, name_of(g), GATE_SAYS[g], color_of(g), _picture_of(g), g]))
		"tree":
			var y := TOP
			for row: Array in _tree_rows():
				_row(row[0], row[1], y, true)
				y += 69.0 if not row[1].is_empty() else 0.0
		"cursed": _row("", [Unlocks.CURSED], TOP + 40.0, true, 34.0)
		"class":
			var x := 0.0
			for c: String in ItemDB.CLASSES:
				if not _owned(c) and not Unlocks.shown(Game.progress, c):      # (the Arcanist after the Grappler)
					continue
				var b := MenuArt.text_button(ItemDB.CLASSES[c].name, Game.FONT_HEAD, MenuArt.C_GOLD if c == cls else MenuArt.C_DIM)
				b.position = Vector2(x, TOP - 2.0)
				_body.add_child(b)
				b.pressed.connect(func():
					cls = c
					show_page("class"))
				tabs[c] = b
				x += b.get_minimum_size().x + 16.0
			if _gate() != "" or not Game.tree_rules:     # (its parts are in its chest)
				_row("", [_gate() if _gate() != "" else cls], TOP + 40.0, true, 34.0)
			else:
				_part_rows(Unlocks.PAGES[cls], TOP + 22.0)
		_: _part_rows(Unlocks.PAGES[page], TOP)
	_note.text = _earn_text()


## Movement and the statuses are one stone each until bought.
func _tree_rows() -> Array:
	return [["Movement", SkillTree.MOVES.keys() if _owned("moves") else ["moves"]], ["Statuses", SkillTree.STATUS.keys() if _owned("statuses") else ["statuses"]],
			["More", ["combo", "wild"].filter(_more_met) + (SkillTree.CLASSES.keys().filter(_owned) if _keys_met() else [])]]


func _part_rows(kinds: Array, y: float) -> void:
	for kind: String in kinds:
		_row(KIND_ROWS[kind], ItemDB.table_for(kind).keys().map(func(t): return "%s:%s" % [kind, t]), y, false)
		y += 58.0


func _row(head: String, ids: Array, y: float, named: bool, radius: float = 14.0) -> void:
	if ids.is_empty():
		return
	var l := MenuArt.label("" if ids.size() == 1 and name_of(ids[0]) == head else head, Game.FONT_SMALL, MenuArt.C_DIM)      # (not twice)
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
	m.pips = Vector2i(ks.filter(_owned).size(), ks.size()) if m.mine and page == "tree" and _keys_met() else Vector2i.ZERO
	m.queue_redraw()


func _fill_doors() -> void:
	_cards(_doors().map(func(id):
		var gate: String = DOOR_GATE.get(id, "")
		var first := gate == "skills" and not _owned(gate)
		return [id, DOORS[id][0], GATE_SAYS.skills if first else DOORS[id][1], DOORS[id][3], cls if id == "class" else DOORS[id][2], gate]))


## Cards side by side in the middle, each [id, name, its line, color, picture, gate]: a door to its page; or, until its gate is bought,
## a price and a button that pays; or what puts it on sale, and how far that is.
func _cards(rows: Array) -> void:
	var gap := 8.0
	var wide := minf(104.0, (SIZE.x + gap) / rows.size() - gap)
	for i in rows.size():
		var id: String = rows[i][0]
		var gate: String = rows[i][5]
		var closed: bool = gate != "" and not _owned(gate)
		var cost := _price(gate) if closed else 0
		var b := MenuArt.flat_button(Vector2(wide, 158))
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(roundf((SIZE.x - rows.size() * (wide + gap) + gap) * 0.5) + i * (wide + gap), 46)
		_body.add_child(b)
		var face := Panel.new()
		face.size = b.size
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(face)
		var dress := func(hot: bool) -> void:
			var sb := MenuArt.box(0)
			sb.border_color = MenuArt.C_MARK if hot else MenuArt.C_DIM.darkened(0.55)
			sb.bg_color = Color(0.13, 0.088, 0.055, 0.95) if hot else Color(0.06, 0.043, 0.037, 0.92)
			face.add_theme_stylebox_override("panel", sb)
		dress.call(false)
		var m := Medal.new()
		m.radius = 26.0
		m.color = rows[i][3]
		m.picture = rows[i][4]
		m.mine = not closed
		m.dear = closed and cost == 0
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.size = Vector2(wide, 60)
		m.position = Vector2(0, 10)
		b.add_child(m)
		_wrap(b, rows[i][1], Game.FONT_HEAD, MenuArt.C_DIM if m.dear else rows[i][3], Vector2(3, 71), wide - 6.0, true)
		if closed and cost == 0:
			b.disabled = true
			var need: Dictionary = Unlocks.missions(Game.progress, gate)[0]
			_wrap(b, need.text, Game.FONT_BODY, MenuArt.C_TEXT, Vector2(6, 90), wide - 12.0, true)
			if need.want > 1:
				_bar(b, Vector2(12, 134), wide - 24.0, float(need.have) / need.want)
				_wrap(b, "%d / %d" % [need.have, need.want], Game.FONT_SMALL, MenuArt.C_DIM, Vector2(3, 138), wide - 6.0, true)
			doors[id] = b
			continue
		_wrap(b, rows[i][2], Game.FONT_BODY, MenuArt.C_TEXT, Vector2(6, 90), wide - 12.0, true)
		if closed:
			b.disabled = true
			var pay := _pay_button(gate, wide - 14.0)
			pay.position = Vector2(7, 134)
			b.add_child(pay)
			doors[id] = pay
			continue
		b.mouse_entered.connect(dress.bind(true))
		b.mouse_exited.connect(dress.bind(false))
		var on_sale: Array = _wares(id).map(_price).filter(func(p): return p > 0 and p <= _opal())
		if not on_sale.is_empty():
			_wrap(b, "From %d opal" % on_sale.min(), Game.FONT_SMALL, C_OPAL, Vector2(3, 139), wide - 6.0, true)
			b.set_meta("pays", true)
		if id == "cursed" and not Game.all_open():
			b.disabled = true                             # (nothing more in there)
		b.pressed.connect(func():
			Sfx.play("ui_click")
			show_page(id))
		doors[id] = b


func _bar(to: Control, at: Vector2, wide: float, part: float) -> void:
	for k in 2:
		var c := ColorRect.new()
		c.color = Color("33251a") if k == 0 else C_OPAL
		c.position = at
		c.size = Vector2(wide if k == 0 else roundf(wide * part), 3)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		to.add_child(c)


## Pays for `id`; it says what is short when you can't.
func _pay_button(id: String, wide: float) -> Button:
	var cost := _price(id)
	var can := cost <= _opal()
	var b := MenuArt.flat_button(Vector2(wide, 18))
	b.focus_mode = Control.FOCUS_NONE
	var plate := Panel.new()
	plate.size = b.size
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(plate)
	var dress := func(hot: bool) -> void:
		var box := MenuArt.box(0)
		box.bg_color = Color("16303a") if can and not hot else (Color("245263") if can else Color("17100c"))
		box.border_color = C_OPAL if can else MenuArt.C_DIM.darkened(0.6)
		plate.add_theme_stylebox_override("panel", box)
	dress.call(false)
	b.mouse_entered.connect(dress.bind(true))
	b.mouse_exited.connect(dress.bind(false))
	_wrap(b, "Unlock: %d opal" % cost if can else "%d / %d opal" % [_opal(), cost], Game.FONT_BODY, Color.WHITE if can else MenuArt.C_DIM, Vector2(0, 1), wide, true)
	b.pressed.connect(_buy.bind(id))
	if can:
		b.set_meta("pays", true)
	return b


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
	var open := page == "tree" and _owned(id) and _keys_met() and not Game.all_open()      # (straight to what it sells next)
	key = Unlocks.next_key(Game.progress, id) if open and Unlocks.KEYS.has(id) else ""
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
		if about[i] != "":
			var l := _wrap(_side, about[i], Game.FONT_BODY if i == 0 else Game.FONT_SMALL, MenuArt.C_TEXT if i == 0 else MenuArt.C_DIM, Vector2(7, y), in_)
			y += l.get_minimum_size().y + 2.0
	if Unlocks.GATES.has(picked) and not _owned(picked) and _price(picked) == 0:      # what it still takes
		y += 5.0
		for n: Dictionary in Unlocks.missions(Game.progress, picked):
			var done: bool = n.have >= n.want
			var l := _wrap(_side, n.text, Game.FONT_SMALL, C_OPAL if done else MenuArt.C_TEXT, Vector2(7, y), in_ - 34.0)
			_wrap(_side, "Done" if done else "%d/%d" % [n.have, n.want], Game.FONT_SMALL, C_OPAL if done else MenuArt.C_DIM, Vector2(in_ - 29.0, y), 36.0).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			y += l.get_minimum_size().y + 2.0
	elif page != "tree":                                # what it looks like, in the room that is left
		var art := TextureRect.new()
		art.texture = ItemDB.picture(_art_of(picked))
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.size = Vector2.ONE * 80.0
		art.position = Vector2(roundf((wide - 80.0) * 0.5), roundf((y + tall - 26.0 - 80.0) * 0.5))
		art.modulate = C_CURSED.lerp(Color.WHITE, 0.3) if picked == Unlocks.CURSED else Color.WHITE
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_side.add_child(art)
	var ks := _keys_of(picked) if page == "tree" and _owned(picked) and _keys_met() else []
	if not ks.is_empty():
		var next := "" if Game.all_open() else Unlocks.next_key(Game.progress, picked)
		var after := ks.size()
		ks = ks.filter(func(k): return _owned(k) or k == next)      # the one on sale; the stronger ones after it wait
		after -= ks.size()
		y += 5.0
		_wrap(_side, "Keystones: big skills, 1 each run", Game.FONT_SMALL, MenuArt.C_DIM, Vector2(7, y), in_)
		y += 12.0
		for id: String in ks:
			_key_line(id, y, wide)
			y += 13.0 if ks.size() < 6 else 11.0
		if after > 0:
			_wrap(_side, "%d stronger to come" % after, Game.FONT_SMALL, MenuArt.C_DIM.darkened(0.25), Vector2(7, y - 1.0), in_)
			y += 13.0
		if key != "":
			_wrap(_side, _key_row(picked, key)[1], Game.FONT_SMALL, MenuArt.C_TEXT, Vector2(7, y + 2.0), in_)
	var target := key if key != "" else picked
	var cost := _price(target)
	if cost <= 0:
		return
	buy_btn = _pay_button(target, in_)
	buy_btn.position = Vector2(7, tall - 24.0)
	_side.add_child(buy_btn)


## The big picture in the room that is left on the right.
static func _art_of(id: String) -> String:
	var pic := _picture_of(id)
	if pic.begins_with("res://"):
		return pic
	return ItemDB.PICTURE % {"grappler": "hook_claw_steel", "arcanist": "staff_ash_steel", "guardian": "face_oak_steel"}.get(id, "head_sickle_steel")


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
	var says := "" if not open else "Yours" if mine else "%d opal" % cost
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
	if Unlocks.GATES.has(id):                         # there is more on the page now, or behind the door
		var to: String = {"weapons": "weapons", "gear": "gear"}.get(id, page)
		if to != page:
			show_page(to)
		_fill()
		if medals.is_empty():
			Game.pad.select_control.call_deferred(doors.values()[0])
			return
		var got: String = Unlocks.GATES[id].get("gives", id)
		pick(got if medals.has(got) else id if medals.has(id) else medals.keys()[0])
		medals[picked].flash()
		Game.pad.select_control.call_deferred(medals[picked])
		return
	_have.text = "%d opal" % _opal()
	_note.text = _earn_text()
	for m: Medal in medals.values():
		_dress(m)
	medals[picked].flash()
	_fill_side()
	Game.pad.select_control.call_deferred(medals[picked])


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if reel.spinning and event.is_pressed() and not event.is_echo():
		reel.skip()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("quit"):
		back_out()
	get_viewport().set_input_as_handled()              # nothing under it hears the keys
