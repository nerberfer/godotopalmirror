extends "res://scripts/UI/practice_page.gd"
## The practice arena's lessons (Challenge), and which of them this save has finished: what each is for, step by step with a small moving
## picture of what the crosshair shows (reticle_icon.gd) and the goal. Drayton, Dec 24 2026: it "will effectively
## be a player combat tutorial". No class_name on purpose: the HUD preloads it.

const Icon := preload("res://scripts/UI/reticle_icon.gd")
const COL := 150.0
const ROW := 14.0
const X := 172.0                 # the picked one's own side
const STEP := 38.0
const TOP := 64.0

var lesson := ""
var lessons := {}                # challenge -> its Button
var start_btn: Button
var _name: Label
var _why: Label
var _icons: Array[Control] = []
var _steps: Array[Label] = []
var _nums: Array[Label] = []
var _goal: Label
var _far: Label                  # how far you are with all of them


func _ready() -> void:
	build("Combat Lessons")
	var y := 17.0
	var group := ""
	for c: Dictionary in Challenge.LIST:
		if c.group != group:
			group = c.group
			words(group, Vector2(0, y), Game.FONT_HEAD, MenuArt.C_GOLD)
			y += 17.0
		_row(c, Vector2(0, y))
		y += ROW
		if c == Challenge.LIST[-1] or Challenge.LIST[Challenge.LIST.find(c) + 1].group != group:
			y += 4.0
	_name = words("", Vector2(X, 16), Game.FONT_HEAD, MenuArt.C_MARK)
	_why = words("", Vector2(X, 32), Game.FONT_BODY, MenuArt.C_TEXT, SIZE.x - X)
	for i in 3:
		var at := Vector2(X, TOP + i * STEP)
		var icon := Icon.new()
		root.add_child(icon)
		icon.position = at
		_icons.append(icon)
		_nums.append(words(str(i + 1), at + Vector2(13, 6), Game.FONT_HEAD, MenuArt.C_GOLD))
		_steps.append(words("", at + Vector2(42, 0), Game.FONT_BODY, MenuArt.C_TEXT, SIZE.x - X - 42.0))
		_steps[i].custom_minimum_size.y = 34.0
		_steps[i].vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var low := TOP + STEP * 3.0 + 1.0
	_goal = words("", Vector2(X, low), Game.FONT_BODY)
	_far = words("", Vector2(X, 0), Game.FONT_SMALL, MenuArt.C_DIM)
	kit_rows(Vector2(X, low + 24.0))
	start_btn = MenuArt.text_button("Start", Game.FONT_TITLE, MenuArt.C_GOLD)
	root.add_child(start_btn)
	start_btn.position = Vector2(SIZE.x - 48, low + 30.0)
	start_btn.pressed.connect(func(): Game.practice_challenge(lesson, cls, head))


## A lesson: a gem (hollow until finished), then its name; one of a class says which.
func _row(c: Dictionary, at: Vector2) -> void:
	var b := MenuArt.flat_button(Vector2(COL, ROW))
	b.focus_mode = Control.FOCUS_NONE
	root.add_child(b)
	b.position = at
	var bar := MenuArt.bar(Vector2(COL - 8, ROW - 1))
	bar.position = Vector2(-4, 0)
	b.add_child(bar)
	var seal := Control.new()
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.position = Vector2(8, 7)
	seal.draw.connect(func():
		var got := Challenge.finished(c.id)
		Art.gem(seal, Vector2.ZERO, 5, Art.TIER.gold if got else MenuArt.C_DIM.darkened(0.3), got))
	b.add_child(seal)
	var l := MenuArt.label(c.name, Game.FONT_BODY)
	l.position = Vector2(20, -2)
	b.add_child(l)
	if c.has("cls"):
		var who := MenuArt.label(ItemDB.CLASSES[c.cls].name, Game.FONT_SMALL, MenuArt.C_DIM)
		who.position = Vector2(110, 0)
		b.add_child(who)
	b.pressed.connect(take.bind(c.id))
	b.mouse_entered.connect(func(): l.add_theme_color_override("font_color", MenuArt.C_MARK))
	b.mouse_exited.connect(show_all)
	b.set_meta("bar", bar)
	b.set_meta("label", l)
	b.set_meta("seal", seal)
	lessons[c.id] = b


## With `id` picked, else the one you last took, else the first unfinished one.
func open(id: String = "") -> void:
	visible = true
	take_yours()
	if id == "":
		id = Game.get_meta("practice_last", {}).get("challenge", "")
	take(id if id != "" else Challenge.next(""))
	Game.pad.select_control.call_deferred(lessons[lesson])


func take(id: String) -> void:
	lesson = id
	var c := Challenge.of(id)
	if c.has("cls") and c.cls != cls:
		set_class(c.cls)
	show_all()


func show_all() -> void:
	var c := Challenge.of(lesson)
	for id: String in lessons:
		var on := id == lesson
		(lessons[id].get_meta("bar") as Control).visible = on
		(lessons[id].get_meta("label") as Label).add_theme_color_override("font_color", MenuArt.C_MARK if on else MenuArt.C_TEXT)
		(lessons[id].get_meta("seal") as Control).queue_redraw()
	_name.text = c.name
	_why.text = Challenge.say(c.why)
	for i in 3:
		var there: bool = i < c.steps.size()
		_steps[i].visible = there
		_icons[i].visible = there and c.steps[i][0] != ""
		_nums[i].visible = there and not _icons[i].visible      # (a step without a picture: its number)
		if there:
			_icons[i].kind = c.steps[i][0]
			_steps[i].text = Challenge.say(c.steps[i][1])
	_goal.text = "Goal: " + String(c.goal)
	var left := Challenge.left()
	_far.text = "%d of %d finished. Enemies will fight you after the last" % [Challenge.all() - left, Challenge.all()] if left > 0 else ""
	cls_btn.text = ItemDB.CLASSES[cls].name
	head_btn.text = ItemDB.HEADS[head].name
	for b: Button in cls_btn.get_parent().get_children():
		b.disabled = c.has("cls")
		b.modulate.a = 0.6 if c.has("cls") else 1.0
