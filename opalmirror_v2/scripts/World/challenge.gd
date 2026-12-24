class_name Challenge
extends CanvasLayer
## A lesson or test in the practice arena (Drayton, Dec 24 2026: "combat challenges that slowly teach the full system"). LIST holds
## them in the order they build on each other. Each has a goal, which earns its medal, and a harder one for gold, kept in the save
## (Game.challenge_done). Practice puts the enemies there and reports a won fight; the combo reports what lands
## (MeleeCombo.landed, missed, blocked, cast).

const Art := preload("res://scripts/UI/hud_art.gd")
const MenuArt := preload("res://scripts/UI/menu_art.gd")

## foes: who is there. cls: only for that class. n: how much of the goal. until: gold goes on after the goal is met, until you get
## it or leave; the others are settled with the goal: "miss", "hurt" (either loses it) or a time in s. lesson: you and they can't die.
const LIST := [
	{"id": "beat", "name": "Rhythm", "hint": "Click as your swing lands", "goal": "Land 12 hits on the beat", "n": 12,
		"gold": "No misses", "clean": "miss", "foes": ["dummy"], "lesson": true},
	{"id": "finish", "name": "Finisher", "hint": "Keep the beat to your combo's last hit", "goal": "Land 3 finishers", "n": 3,
		"gold": "Within 20 s", "clean": 20.0, "foes": ["dummy"], "lesson": true},
	{"id": "moves", "name": "Move Strikes", "hint": "Move as your swing lands, then click", "goal": "Land a dash, jump and slide strike", "n": 3,
		"gold": "All in one combo", "until": true, "foes": ["dummy"], "lesson": true},
	{"id": "encore", "name": "Encore", "hint": "Move on a finisher to loop your combo", "goal": "Reach Encore x1", "n": 1,
		"gold": "Encore x4", "until": true, "foes": ["dummy"], "lesson": true},
	{"id": "range", "name": "Distance", "hint": "Strike from neither too near nor too far", "goal": "Land 5 Flawless hits", "n": 5,
		"gold": "5 in a row", "until": true, "foes": ["dummy"], "lesson": true},
	{"id": "dodge", "name": "Dodge", "hint": "Slide under its arc, jump its ring, then click", "goal": "Land 3 dodge counters", "n": 3,
		"gold": "Unhurt", "clean": "hurt", "foes": ["sentry"], "lesson": true},
	{"id": "block", "name": "Perfect Block", "hint": "Block just before it hits, then click", "goal": "Land 3 block counters", "n": 3,
		"gold": "Unhurt", "clean": "hurt", "foes": ["sentry"], "lesson": true, "cls": "guardian"},
	{"id": "hook", "name": "Grapple Strike", "hint": "Hook it, then click as you arrive", "goal": "Land 3 grapple strikes", "n": 3,
		"gold": "One on the beat", "until": true, "foes": ["dummy"], "lesson": true, "cls": "grappler"},
	{"id": "cast", "name": "Spell Weaving", "hint": "Cast as your swing lands, then click", "goal": "Cast 5 spells mid-combo", "n": 5,
		"gold": "3 in one combo", "until": true, "foes": ["dummy"], "lesson": true, "cls": "arcanist"},
	{"id": "circle", "name": "Full Circle", "hint": "Dash, jump and slide before you loop", "goal": "Land a Full Circle", "n": 1,
		"gold": "2 in one combo", "until": true, "foes": ["dummy"], "lesson": true},
	{"id": "crowd", "name": "Crowd", "hint": "Turn to the next one without losing your combo", "goal": "Defeat all 4", "n": 4,
		"gold": "3 in one combo", "foes": ["scarab", "burrower", "scarab", "scarab"]},
	{"id": "exam", "name": "Final Test", "hint": "Everything you have learned", "goal": "Defeat them all", "n": 4,
		"gold": "Unhurt", "clean": "hurt", "foes": ["scarab", "sentry", "scarab", "burrower"]},
]
const PASS := 1
const GOLD := 2
const STAY := 2.4                # s from the end of one to the menu, with the next picked

signal over

var def: Dictionary
var count := 0
var medal := 0                   # earned this time
var lost := false                # gold is out of reach this time...
var reached := false             # ...or what it asks for is done, the goal itself perhaps not yet
var done := false
var time := -1.0                 # s since your first hit
var _serial := -1                # the combo the last hit belonged to...
var _run := 0                    # ...and how much of what gold asks for it holds
var _moves := {}
var _run_moves := {}
var _player: Player
var _goal: Label
var _gold: Label


static func of(id: String) -> Dictionary:
	for c: Dictionary in LIST:
		if c.id == id:
			return c
	return {}


## The medal this save holds for it: 0, PASS or GOLD.
static func medal_of(id: String) -> int:
	return int(Game.progress.get("challenges", {}).get(id, 0))


## The first one without a medal after `id` ("" = from the top), else simply the one after it.
static func next(id: String) -> String:
	var at := -1
	for i in LIST.size():
		if LIST[i].id == id:
			at = i
	for i in range(at + 1, LIST.size()):
		if medal_of(LIST[i].id) == 0:
			return LIST[i].id
	return LIST[clampi(at + 1, 0, LIST.size() - 1)].id


func start(id: String, player: Player) -> void:
	def = of(id)
	_player = player
	layer = 11                                         # (over the HUD; out of sight while a menu is up)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	var m: MeleeCombo = player.melee
	m.landed.connect(_on_landed)
	m.missed.connect(_on_missed)
	m.cast.connect(_on_cast)
	player.damaged.connect(_on_hurt)
	_show()


func _build() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -1)
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_END
	box.offset_top = 19
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_goal = MenuArt.label("", Game.FONT_BODY)
	_gold = MenuArt.label("", Game.FONT_BODY)
	var hint := MenuArt.label(def.hint, Game.FONT_BODY, MenuArt.C_DIM)
	for l: Label in [_goal, _gold, hint]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)


func _show() -> void:
	var left := "  %d / %d" % [count, def.n] if def.n > 1 else ""
	_goal.text = String(def.goal) + left
	if def.id == "moves" and not _moves.is_empty() and count < def.n:
		_goal.text = "Still to land: " + " and ".join(["dash", "jump", "slide"].filter(func(k): return not _moves.has(k)))
	_goal.add_theme_color_override("font_color", MenuArt.C_MARK if medal > 0 else MenuArt.C_TEXT)
	var more := ""
	if def.get("clean") is float:
		more = "  %d s" % ceili(maxf(def.clean - maxf(time, 0.0), 0.0))
	elif _run > 0 and _gold_n() > 1 and not reached:
		more = "  %d / %d" % [mini(_run, _gold_n()), _gold_n()]
	_gold.text = "Gold: " + String(def.gold) + more
	_gold.add_theme_color_override("font_color", Art.C_GOLD if not lost else MenuArt.C_DIM.darkened(0.35))


## How much of what gold asks for has to be in one combo (or in a row).
func _gold_n() -> int:
	return {"moves": 3, "encore": 4, "range": 5, "cast": 3, "circle": 2, "crowd": 3, "hook": 1}.get(def.id, 0)


func _process(delta: float) -> void:
	visible = not get_parent()._menu_open
	if done or time < 0.0 or get_tree().paused:
		return
	time += delta
	if def.get("clean") is float:
		lost = lost or time > def.clean
		_show()


## What a strike that hit something was (MeleeCombo.landed).
func _on_landed(hit: Dictionary) -> void:
	if done:
		return
	time = maxf(time, 0.0)
	_in(hit.combo)
	match def.id:
		"beat":
			_add(hit.timed)
		"finish":
			_add(hit.finisher)
		"moves":
			if hit.timed and hit.move in ["dash", "jump", "slide"]:
				_run_moves[hit.move] = true
				_run = _run_moves.size()
				var fresh := not _moves.has(hit.move)
				_moves[hit.move] = true
				_add(fresh)
		"encore":
			_run = hit.encores
			_add(count == 0 and hit.encores > 0)
		"range":
			_run = _run + 1 if hit.grade == 2 else 0
			_add(hit.grade == 2)
		"dodge":
			_add(hit.counter in ["dash", "jump", "slide"])
		"block":
			_add(hit.counter == "block")
		"hook":
			if hit.move == "grapple":
				_run = maxi(_run, 1 if hit.timed else 0)
				_add(true)
		"circle":
			if hit.circle:
				_run += 1
				_add(true)
	_check()


func _on_cast(combo: int) -> void:
	if done or def.id != "cast" or combo == 0:
		return
	_in(combo)
	_run += 1
	_add(true)
	_check()


## One of them fell (Practice).
func fell() -> void:
	if done or def.get("lesson", false):
		return
	_in(_player.melee._string_serial)
	_run += 1
	_add(true)
	_check()


## A new combo: what gold wants starts over.
func _in(combo: int) -> void:
	if combo == _serial:
		return
	_serial = combo
	_run_moves.clear()
	if not def.id in ["hook", "range"]:      # (a row of Flawless hits may run on into the next combo)
		_run = 0


func _on_missed() -> void:
	if not done and def.get("clean") is String and def.clean == "miss" and time >= 0.0:
		_lose()


func _on_hurt(_amount: float = 0.0) -> void:
	if done:
		return
	if def.get("clean") is String and def.clean == "hurt":
		_lose()
	if def.get("lesson", false) and _player.alive:
		_player.health_component.health = _player.health_component.MaxHealth
		_player.get_tree().call_group("HUD", "set_health", _player.health_component.health, _player.health_component.MaxHealth)


func _lose() -> void:
	lost = true
	_show()


func _add(counts: bool) -> void:
	if counts and count < def.n:
		count += 1
		Sfx.play("combo_on_beat", -4.0, 1.2)


func _check() -> void:
	reached = reached or _gold_n() > 0 and _run >= _gold_n()
	if count >= def.n:
		var won := GOLD if reached or def.has("clean") and not lost else PASS
		if won > medal:
			medal = won
			_award(won == GOLD or not def.get("until", false))
	_show()


func _award(ends: bool) -> void:
	Game.challenge_done(def.id, medal)
	get_tree().call_group("HUD", "show_message", "Gold!" if medal == GOLD else "Passed")
	Sfx.play("mirror_awaken")
	if not ends:
		return
	done = true
	await get_tree().create_timer(STAY, false).timeout
	over.emit()
