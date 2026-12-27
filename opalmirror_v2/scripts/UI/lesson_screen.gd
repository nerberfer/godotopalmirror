extends "res://scripts/UI/practice_page.gd"
## The practice arena's lessons stand: begins the guided fight (Challenge) as the class and with the weapon you pick, from any skill you
## have already shown. One fight and no list of lessons (Drayton, Dec 26 2026, picked "One guided fight"). No class_name on purpose: the
## HUD preloads it.

const Icon := preload("res://scripts/UI/reticle_icon.gd")
const ROWS := 62.0
const LOW := 128.0
const WORDS := 250.0

var lesson := ""
var from_btn: Button
var start_btn: Button
var _icon: Icon
var _goal: Label
var _how: Label


func _ready() -> void:
	build("Combat Lessons")
	words("One fight that teaches you a skill at a time.", Vector2(0, 24), Game.FONT_BODY)
	from_btn = cycle("Start from", Vector2(0, ROWS), func(by: int):
		var open_to := reached()
		lesson = open_to[posmod(open_to.find(lesson) + by, open_to.size())])
	from_btn.custom_minimum_size.x = 104
	kit_rows(Vector2(0, ROWS + LINE))
	for b: Button in [cls_btn, head_btn]:
		b.custom_minimum_size.x = 104
	_icon = Icon.new()
	root.add_child(_icon)
	_icon.position = Vector2(0, LOW)
	_goal = words("", Vector2(Icon.SIZE + 8.0, LOW - 2.0), Game.FONT_BODY, MenuArt.C_MARK)
	_how = words("", Vector2(Icon.SIZE + 8.0, LOW + 12.0), Game.FONT_BODY, MenuArt.C_TEXT, WORDS)
	start_btn = MenuArt.text_button("Start", Game.FONT_TITLE, MenuArt.C_GOLD)
	root.add_child(start_btn)
	start_btn.position = Vector2(-4, LOW + 52.0)
	start_btn.pressed.connect(func(): Game.practice_challenge(lesson, cls, head))


## The skills you may begin from: all once the fight is won, else up to the first you haven't shown.
func reached() -> Array:
	var out: Array = []
	for c: Dictionary in Challenge.mine(cls):
		out.append(c.id)
		if not Challenge.finished(c.id) and not Challenge.finished("exam"):
			break
	return out


func set_class(id: String) -> void:
	super(id)
	if lesson not in reached():
		lesson = Challenge.resume(cls)


## On the skill you are on, else where the fight goes on.
func open(id: String = "") -> void:
	visible = true
	take_yours()
	lesson = id if id != "" else String(Game.practice.get("challenge", ""))
	if lesson not in reached():
		lesson = Challenge.resume(cls)
	show_all()
	Game.pad.select_control.call_deferred(start_btn)


func show_all() -> void:
	var c := Challenge.of(lesson)
	from_btn.text = c.name
	cls_btn.text = ItemDB.CLASSES[cls].name
	head_btn.text = ItemDB.HEADS[head].name
	_icon.kind = c.pic
	_goal.text = c.goal
	_how.text = Challenge.say(c.how)
