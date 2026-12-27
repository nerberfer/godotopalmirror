class_name Challenge
extends CanvasLayer
## A lesson in the practice arena (Drayton, Dec 24 2026: "combat challenges that slowly teach the full system", and it "will
## effectively be a player combat tutorial"). LIST holds them in the order they build on each other. Each has one goal, and once met it is
## finished for good (Game.challenge_done). With all of them finished you may fight the enemies here (left()). mission_panel.gd shows it on the left;
## a line under the crosshair says what to press next and lights up at the moment it counts (_coach).
## Practice puts the enemies there and reports a won fight; the combo reports what lands (MeleeCombo.landed, cast).

const Art := preload("res://scripts/UI/hud_art.gd")
const MenuArt := preload("res://scripts/UI/menu_art.gd")
const MissionPanel := preload("res://scripts/UI/mission_panel.gd")

## why: what it is for. (Ids are saved: "encore" and "circle" taught those once.) steps: [picture (reticle_icon.gd), what you do, the same in a few words for the panel]; {attack}, {dash}... are the keys (say()).
## foes: who is there. cls: only for that class. n: how much of the goal. lesson: you and they can't die.
## Words for someone who has never played: "movement ability", never "move" (Drayton: "the word 'move' would make a new player just walk").
const LIST := [
	{"id": "beat", "group": "Basics", "name": "Rhythm", "why": "Keep swinging in time and every hit lands harder than the last.",
		"steps": [["close", "Swing with {attack}. A ring closes in on your crosshair.", "{attack} to swing"], ["close", "As the ring meets the circle, {attack} again. Keep going.", "Again as the ring meets the circle"],
			["miss", "Red means too early or too late, and your combo starts over.", "Red: too early or too late"]],
		"goal": "Land 12 hits in time", "n": 12, "foes": ["dummy"], "lesson": true},
	{"id": "finish", "group": "Basics", "name": "Finisher", "why": "The last swing of your weapon's combo is its finisher, and its hardest hit.",
		"steps": [["close", "Keep the rhythm: {attack} each time the ring meets the circle.", "{attack} as the ring meets the circle"], ["double", "A double ring means your next swing is the finisher.", "Double ring: the finisher is next"],
			["close", "Keep the rhythm after it: your swings start over and your combo keeps growing.", "Keep the rhythm after it"]],
		"goal": "Land 3 finishers", "n": 3, "foes": ["dummy"], "lesson": true},
	{"id": "moves", "group": "Basics", "name": "Movement Strikes", "why": "Strike out of a movement ability (dash, jump or slide) to close in. It hits lighter, unless it dodged an attack.",
		"steps": [["close", "Swing first, and watch the ring close.", "{attack} to swing"], ["move", "As it meets the circle, don't click: dash ({dash}), jump ({jump}) or slide ({slide}).", "As the ring closes, dash, jump or slide"],
			["armed", "The ring turns blue and runs down. {attack} before it is gone.", "Blue ring: {attack} before it is gone"]],
		"goal": "Strike once from a dash, a jump and a slide", "n": 3, "foes": ["dummy"], "lesson": true},
	{"id": "dodge", "group": "Basics", "name": "Dodge and Counter", "why": "Evade an attack with a movement ability at the last moment, then strike back. It hits harder, adds 2 to your combo and returns your stamina.",
		"steps": [["foe", "Stay near the Sentry until it attacks. Walking away doesn't count.", "Stay near the Sentry"],
			["strike", "Just before you are hit: jump the ring on the floor ({jump}), slide under the arc ({slide}), dash aside from the eye ({dash}).", "Dash, jump or slide just before it hits"],
			["armed", "Your dodge turns the ring blue. {attack} to counter.", "Blue ring: {attack} to counter"]],
		"goal": "Land 3 counters after a dodge", "n": 3, "foes": ["sentry"], "lesson": true},
	{"id": "encore", "group": "Basics", "name": "Keep It Going", "why": "A finisher doesn't end your combo. Stay in time and your swings start over while the combo keeps growing.",
		"steps": [["double", "Keep the rhythm up to your finisher.", "Keep the rhythm up to your finisher"], ["close", "As the ring meets the circle after the finisher, {attack} again.", "Swing in time after it too"],
			["milestone", "Every 5 combo is a milestone. Some skills and items use it.", "Every 5 combo is a milestone"]],
		"goal": "Reach 10 combo", "n": 10, "foes": ["dummy"], "lesson": true},
	{"id": "block", "group": "Your class", "name": "Perfect Block", "why": "Raise your shield just before a hit lands to take no damage and strike back.",
		"steps": [["foe", "Face the Sentry and wait for it to attack.", "Face the Sentry"], ["strike", "Hold {block} just before it hits you. Holding it early is only a normal block.", "{block} just before it hits"],
			["armed", "The ring turns blue. {attack} to counter.", "Blue ring: {attack} to counter"]],
		"goal": "Land 3 counters after a perfect block", "n": 3, "foes": ["sentry"], "lesson": true, "cls": "guardian"},
	{"id": "hook", "group": "Your class", "name": "Grapple Strike", "why": "Your grapple is a movement ability too: it pulls you to an enemy, ready to strike.",
		"steps": [["", "Stand back, aim at the dummy and press {block}.", "Stand back, aim at the dummy, {block}"], ["armed", "The ring turns blue as you arrive. {attack} to strike.", "Blue ring: {attack} to strike"],
			["move", "It works in a combo too: swing, and as the ring meets the circle grapple instead of clicking.", "In a combo: {block} as the ring closes"]],
		"goal": "Land 3 grapple strikes", "n": 3, "foes": ["dummy"], "lesson": true, "cls": "grappler"},
	{"id": "cast", "group": "Your class", "name": "Spells in a Combo", "why": "A spell cast between two swings hits harder the longer your combo is, and doesn't end it.",
		"steps": [["close", "Swing at the dummy with {attack}.", "{attack} to swing"], ["spell", "While that swing lands, cast with {block}. The ring turns violet and runs down.", "{block} while it lands"],
			["spell", "{attack} before it is gone and the combo goes on. Then cast again.", "Violet ring: {attack} before it is gone"]],
		"goal": "Cast 5 spells between swings", "n": 5, "foes": ["dummy"], "lesson": true, "cls": "arcanist"},
	{"id": "range", "group": "Mastery", "name": "Distance", "why": "A Flawless hit comes from the right distance. It lands heavy and raises your combo's damage faster.",
		"steps": [["", "Stand so only the far half of your weapon's reach hits.", "Hit with the far half of your weapon"], ["flawless", "A gold diamond means Flawless. Too close only glances.", "Gold diamond: Flawless"]],
		"goal": "Land 5 Flawless hits", "n": 5, "foes": ["dummy"], "lesson": true},
	{"id": "circle", "group": "Mastery", "name": "Long Combo", "why": "Your damage climbs with every hit of a combo, so a long one is worth keeping.",
		"steps": [["close", "Watch each ring. Clicking early is the usual mistake.", "Don't click before the ring meets the circle"], ["move", "A dash, jump or slide as the ring closes keeps it going too.", "A dash, jump or slide keeps it going"],
			["refill", "Need more time? While the ring is blue, use a different one to refill it. Never the same one twice in a row.", "Blue ring: a different one refills it"]],
		"goal": "Reach 20 combo", "n": 20, "foes": ["dummy"], "lesson": true},
	{"id": "crowd", "group": "Mastery", "name": "Crowd", "why": "Your combo goes on as long as each swing hits someone. It doesn't have to be the same enemy.",
		"steps": [["foe", "When light glows around an enemy, your next hit will kill it.", "A glowing enemy dies to your next hit"],
			["close", "Finish one, then turn to the next before the ring closes.", "Turn to the next before the ring closes"], ["move", "Out of reach? Dash or slide in as the ring closes, then {attack}.", "Out of reach: dash or slide in"]],
		"goal": "Defeat all 4", "n": 4, "foes": ["scarab", "burrower", "scarab", "scarab"]},
	{"id": "exam", "group": "Mastery", "name": "Final Test", "why": "The first floor's enemies, together. No help this time.",
		"steps": [["close", "Swing in rhythm while nothing threatens you.", "Swing in rhythm while it is safe"], ["strike", "Dodge at the last moment, then counter.", "Dodge at the last moment, then counter"]],
		"goal": "Defeat them all", "n": 4, "foes": ["scarab", "sentry", "scarab", "burrower"]},
]
const KEYS := {"dash": "sprint", "jump": "jump", "slide": "slide", "attack": "attack", "block": "block"}
const DODGE_CUE := 0.35          # s before a hit that a dodge or a perfect block starts to count
const WARN := 1.6                # s before a hit the coach names the answer
const STAY := 2.4                # s from the end of one to the next
const CUE_WIDE := 200.0          # a longer line under the crosshair is two, clear of the panel

signal over

var def: Dictionary
var count := 0
var done := false
var opened := false              # it was the last one you needed to fight the enemies
var _moves := {}
var _player: Player
var _panel: MissionPanel
var _cue: Label
var _said := ""                   # what it says now
var _cue_box: StyleBoxFlat
var _lit := 0.0                  # s the cue stays lit


static func of(id: String) -> Dictionary:
	for c: Dictionary in LIST:
		if c.id == id:
			return c
	return {}


static func finished(id: String) -> bool:
	return int(Game.progress.get("challenges", {}).get(id, 0)) > 0


## How many this save still has to finish before the arena's enemies will fight it: all but the class ones, and one class's own.
static func left() -> int:
	var own := LIST.filter(func(c): return c.has("cls"))
	return LIST.filter(func(c): return not c.has("cls") and not finished(c.id)).size() + (0 if own.any(func(c): return finished(c.id)) else 1)


## What left() counts down from.
static func all() -> int:
	return LIST.filter(func(c): return not c.has("cls")).size() + 1


## `text` with the keys it names.
static func say(text: String) -> String:
	for k: String in KEYS:
		var key := Game.key_name(KEYS[k])
		text = text.replace("{%s}" % k, key)
	return text


## The next unfinished one after `id` ("" = from the top), else the first there is, else simply the one after it. Another class's
## own is passed over.
static func next(id: String) -> String:
	var mine := LIST.filter(func(c): return c.get("cls", Game.player_class) == Game.player_class or c.id == id)
	var at := -1
	for i in mine.size():
		if mine[i].id == id:
			at = i
	for i in mine.size():
		var c: Dictionary = mine[posmod(at + 1 + i, mine.size())]
		if not finished(c.id):
			return c.id
	return mine[clampi(at + 1, 0, mine.size() - 1)].id


## The mission the arena goes on to by itself after `id` ("" = from the top): the next one left() still counts, "" with none left.
static func upcoming(id: String) -> String:
	if left() == 0:
		return ""
	var own_done := LIST.any(func(c): return c.has("cls") and finished(c.id))
	var at := LIST.find_custom(func(c): return c.id == id)
	for i in LIST.size():
		var c: Dictionary = LIST[posmod(at + 1 + i, LIST.size())]
		if not finished(c.id) and c.id != id and (not c.has("cls") or c.cls == Game.player_class and not own_done):
			return c.id
	return ""


## The first unfinished one on the dummy that any class can take, "" with none left: hitting it then counts for something.
static func on_dummy() -> String:
	for c: Dictionary in LIST:
		if left() > 0 and not finished(c.id) and not c.has("cls") and c.foes == [Practice.DUMMY]:
			return c.id
	return ""


## Its place among the ones for its class (or yours), from 1.
static func number(id: String) -> int:
	var who: String = of(id).get("cls", Game.player_class)
	return LIST.filter(func(c): return c.get("cls", who) == who).find_custom(func(c): return c.id == id) + 1


func start(id: String, player: Player) -> void:
	def = of(id)
	_player = player
	layer = 11                                         # (over the HUD; out of sight while a menu is up)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	var m: MeleeCombo = player.melee
	m.landed.connect(_on_landed)
	m.cast.connect(_on_cast)
	player.damaged.connect(_on_hurt)
	_show()


func _build() -> void:
	var then := upcoming(def.id)
	_panel = MissionPanel.new()
	add_child(_panel)
	_panel.setup(def, number(def.id), all(), of(then).name if then != "" else "")
	_panel.arrive()
	_cue = MenuArt.label("", Game.FONT_HEAD)
	_cue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cue.set_anchors_preset(Control.PRESET_CENTER)
	_cue.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cue.grow_vertical = Control.GROW_DIRECTION_END
	_cue.offset_top = 46                               # (under the timing hint)
	_cue_box = StyleBoxFlat.new()
	_cue_box.set_content_margin_all(2)
	_cue_box.content_margin_left = 8
	_cue_box.content_margin_right = 8
	_cue_box.set_border_width_all(1)
	_cue.add_theme_stylebox_override("normal", _cue_box)
	add_child(_cue)


func _show() -> void:
	_panel.tell(count, _moves, done)


func _process(delta: float) -> void:
	visible = not get_parent()._menu_open
	if visible and not get_tree().paused:
		_show_cue(delta)


# ---------------------------------------------------------------- the coach

const LIT := 0.22                # s a cue stays lit after its moment

func _show_cue(delta: float) -> void:
	var c: Array = _coach() if def.get("lesson", false) and not done and _player.alive else ["", false]
	_lit = maxf(_lit - delta, 0.0)
	if c[1]:
		_lit = LIT
	elif _lit > 0.0:
		return                                         # (long enough to be seen)
	if _said != say(c[0]):
		_said = say(c[0])
		_say_cue(_said)
	_cue.visible = c[0] != ""
	_cue.add_theme_color_override("font_color", MenuArt.C_MARK if c[1] else MenuArt.C_TEXT.darkened(0.25))
	_cue_box.bg_color = Color(0.36, 0.2, 0.03, 0.88) if c[1] else Color(0.03, 0.02, 0.04, 0.6)
	_cue_box.border_color = MenuArt.C_MARK if c[1] else Color(0, 0, 0, 0)


func _say_cue(text: String) -> void:
	var font := _cue.get_theme_font("font")
	var fs := _cue.get_theme_font_size("font_size")
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > CUE_WIDE - 16.0:      # (its box's margins)
		var cut := text.find(" ", text.length() / 2)           # (by hand: an autowrapped label keeps the height of a narrower one)
		text = text.left(cut) + "\n" + text.substr(cut + 1)
	_cue.text = text
	_cue.reset_size()                                  # (it only grows by itself)


## What to press next, and whether this is the moment.
func _coach() -> Array:
	var m := _player.melee
	var ring := m.ring_state()
	var mode := String(ring.mode)
	if mode == "armed" and def.id == "circle":
		return ["{attack}, or refill the ring with a different movement ability", true]
	if mode == "armed":
		return ["{attack} before the ring runs out" if def.id != "dodge" and def.id != "block" else "{attack} to counter", true]
	if def.id in ["dodge", "block"]:
		return _coach_dodge()
	if m.phase in ["", "glance"]:
		match def.id:
			"hook":
				return ["Aim at the dummy, then {block}" if _apart() > 4.0 else "Step back, then {block} to grapple", false]
			"range":
				return ["Step up until only the end of your weapon reaches, then {attack}", false]
		return ["{attack} to swing" if _apart() < 3.2 else "Walk up to the dummy", false]
	var last := m._is_last()
	var move_now := m._move_on_beat() and not m._buffered
	match def.id:
		"moves":
			return _moves_cue(["dash", "jump", "slide"].filter(func(k): return not _moves.has(k)), move_now)
		"finish":
			if last:
				return ["Finisher! {attack} as the ring meets the circle", mode == "glow"]
		"cast":
			return ["Cast now: {block}", m._can_chain()]
		"range":
			var f := m._reach_frac(_foe(), _player.camera.global_position)
			var sweet: Array = m._moveset().get("sweet", MeleeCombo.SWEET)
			if f < sweet[0] or f > sweet[1]:
				return ["Too close: step back" if f < sweet[0] else "Too far: step closer", false]
		"hook":
			return ["Grapple as the ring meets the circle: {block}", move_now]
	if last and not m._can_chain():
		return ["Wait for the swing to end, then start again", false]
	return ["{attack} as the ring meets the circle", mode == "glow"]


func _moves_cue(still: Array, now: bool) -> Array:
	return ["As the ring closes: " + " or ".join(still.map(func(k): return "%s ({%s})" % [k, k])), now]


## The Sentry's next hit, and what gets you out of it.
func _coach_dodge() -> Array:
	var e := _foe()
	var left := e.strike_in
	var by: Array = []
	if left < 50.0:
		var state = e.state_machine.current_state
		by = state.dodged_by if state is EnemyAbility else []
	for n in get_tree().get_nodes_in_group("EnemyShot"):
		if n.has_method("eta") and float(n.eta(_player)) < left:
			left = float(n.eta(_player))
			by = n.get("dodged_by") if n.get("dodged_by") != null else []
	if left > WARN or left < 0.0:
		return ["Wait for its attack" if _apart() < 9.0 else "Get closer to the Sentry", false]
	if def.id == "block":
		return ["Block just before it hits: {block}", left <= DODGE_CUE]
	var how := "Dash aside ({dash}) just before it hits"
	if "jump" in by:
		how = "Jump the ring ({jump}) just before it reaches you"
	elif by == ["slide"]:
		how = "Slide under it ({slide}) just before it reaches you"
	return [how, left <= DODGE_CUE]


func _foe() -> Enemy:
	return get_tree().get_first_node_in_group("Enemy") as Enemy


## How far you stand from its body.
func _apart() -> float:
	var e := _foe()
	return _player.global_position.distance_to(e.global_position) - e.body_radius if e else 0.0


## What a strike that hit something was (MeleeCombo.landed).
func _on_landed(hit: Dictionary) -> void:
	match def.id:
		"beat":
			_add(hit.timed)
		"finish":
			_add(hit.finisher)
		"moves":
			if hit.timed and hit.move in ["dash", "jump", "slide"]:
				var fresh := not _moves.has(hit.move)
				_moves[hit.move] = true
				_add(fresh)
		"encore", "circle":
			count = mini(int(hit.count), def.n) - 1    # (it starts over with the combo)
			_add(true)
		"range":
			_add(hit.grade == 2)
		"dodge":
			_add(hit.counter in ["dash", "jump", "slide"])
		"block":
			_add(hit.counter == "block")
		"hook":
			_add(hit.move == "grapple")


func _on_cast(combo: int) -> void:
	_add(def.id == "cast" and combo != 0)


## One of them fell (Practice).
func fell() -> void:
	_add(not def.get("lesson", false))


## A hit in a lesson heals at once.
func _on_hurt(_amount: float = 0.0) -> void:
	if not done and def.get("lesson", false) and _player.alive:
		_player.health_component.health = _player.health_component.MaxHealth
		_player.get_tree().call_group("HUD", "set_health", _player.health_component.health, _player.health_component.MaxHealth)


func _add(counts: bool) -> void:
	if done or not counts:
		return
	count += 1
	Sfx.play("combo_on_beat", -4.0, 1.2)
	if count >= def.n:
		_finish()
	_show()


func _finish() -> void:
	done = true
	var before := left()
	Game.challenge_done(def.id)
	opened = before > 0 and left() == 0
	get_tree().call_group("HUD", "show_message", "All missions finished\nEnemies will fight you now" if opened else "Mission finished")
	Sfx.play("mirror_awaken")
	await get_tree().create_timer(STAY, false).timeout
	over.emit()
