class_name Challenge
extends CanvasLayer
## A lesson in the practice arena (Drayton, Dec 24 2026: "combat challenges that slowly teach the full system", and it "will
## effectively be a player combat tutorial"). LIST holds them in the order they build on each other. Each has a goal, which earns
## its medal, and a harder one for gold, kept in the save (Game.challenge_done). lesson_screen.gd explains it first; while you
## take it, a line under the crosshair says what to press next and lights up at the moment it counts (_coach).
## Practice puts the enemies there and reports a won fight; the combo reports what lands (MeleeCombo.landed, missed, cast).

const Art := preload("res://scripts/UI/hud_art.gd")
const MenuArt := preload("res://scripts/UI/menu_art.gd")

## why: what it is for. steps: [picture (reticle_icon.gd), what you do]; {attack}, {dash}... are the keys (say()).
## foes: who is there. cls: only for that class. n: how much of the goal. until: gold goes on after the goal is met, until you get
## it or leave; the others are settled with the goal: "miss", "hurt" (either loses it) or a time in s. lesson: you and they can't die.
## Words for someone who has never played: "movement ability", never "move" (Drayton: "the word 'move' would make a new player just walk").
const LIST := [
	{"id": "beat", "group": "Basics", "name": "Rhythm", "why": "Keep swinging in time and every hit lands harder than the last.",
		"steps": [["close", "Swing with {attack}. A ring closes in on your crosshair."], ["close", "As the ring meets the circle, {attack} again. Keep going."],
			["miss", "Red means too early or too late, and your combo starts over."]],
		"goal": "Land 12 hits on the beat", "n": 12, "gold": "No mistimed clicks", "clean": "miss", "foes": ["dummy"], "lesson": true},
	{"id": "finish", "group": "Basics", "name": "Finisher", "why": "The last swing of your weapon's combo is its finisher, and its hardest hit.",
		"steps": [["close", "Keep the rhythm: {attack} each time the ring meets the circle."], ["double", "A double ring means your next swing is the finisher."],
			["", "The combo ends with it. Swing again to start a new one."]],
		"goal": "Land 3 finishers", "n": 3, "gold": "Within 20 s", "clean": 20.0, "foes": ["dummy"], "lesson": true},
	{"id": "moves", "group": "Basics", "name": "Movement Strikes", "why": "Dash, jump and slide are your movement abilities. Each turns your next swing into a special strike.",
		"steps": [["close", "Swing first, and watch the ring close."], ["move", "As it meets the circle, don't click: dash ({dash}), jump ({jump}) or slide ({slide})."],
			["armed", "The ring turns blue and runs down. {attack} before it is gone."]],
		"goal": "Strike once from a dash, a jump and a slide", "n": 3, "gold": "All three in one combo", "until": true, "foes": ["dummy"], "lesson": true},
	{"id": "dodge", "group": "Basics", "name": "Dodge and Counter", "why": "Evade an attack with a movement ability at the last moment, then strike back. It hits harder and returns your stamina.",
		"steps": [["foe", "Stay near the Sentry until it attacks. Walking away doesn't count."],
			["strike", "Just before you are hit: jump the ring on the floor ({jump}), slide under the arc ({slide}), dash aside from the eye ({dash})."],
			["armed", "Your dodge turns the ring blue. {attack} to counter."]],
		"goal": "Land 3 counters after a dodge", "n": 3, "gold": "Never get hit", "clean": "hurt", "foes": ["sentry"], "lesson": true},
	{"id": "encore", "group": "Basics", "name": "Encore", "why": "A finisher ends your combo. Use a movement ability as it lands, and your swings start over while the combo keeps growing.",
		"steps": [["double", "Keep the rhythm up to your finisher."], ["encore", "The ring turns pink as the finisher lands: dash ({dash}), jump ({jump}) or slide ({slide}) now. Don't click yet."],
			["armed", "Blue ring: {attack}. You are back at your first swing, with everything the combo had built up."]],
		"goal": "Loop a combo past its finisher", "n": 1, "gold": "Loop one combo 4 times", "until": true, "foes": ["dummy"], "lesson": true},
	{"id": "block", "group": "Your class", "name": "Perfect Block", "why": "Raise your shield just before a hit lands to take no damage and strike back.",
		"steps": [["foe", "Face the Sentry and wait for it to attack."], ["strike", "Hold {block} just before it hits you. Holding it early is only a normal block."],
			["armed", "The ring turns blue. {attack} to counter."]],
		"goal": "Land 3 counters after a perfect block", "n": 3, "gold": "Never get hit", "clean": "hurt", "foes": ["sentry"], "lesson": true, "cls": "guardian"},
	{"id": "hook", "group": "Your class", "name": "Grapple Strike", "why": "Your grapple is a movement ability too: it pulls you to an enemy, ready to strike.",
		"steps": [["", "Stand back, aim at the dummy and press {block}."], ["armed", "The ring turns blue as you arrive. {attack} to strike."],
			["move", "For gold: swing, and as the ring meets the circle grapple instead of clicking. The combo goes on."]],
		"goal": "Land 3 grapple strikes", "n": 3, "gold": "Grapple in the middle of a combo", "until": true, "foes": ["dummy"], "lesson": true, "cls": "grappler"},
	{"id": "cast", "group": "Your class", "name": "Spells in a Combo", "why": "A spell cast between two swings hits harder the longer your combo is, and doesn't end it.",
		"steps": [["close", "Swing at the dummy with {attack}."], ["spell", "While that swing lands, cast with {block}. The ring turns violet and runs down."],
			["spell", "{attack} before it is gone and the combo goes on. Then cast again."]],
		"goal": "Cast 5 spells between swings", "n": 5, "gold": "3 spells in one combo", "until": true, "foes": ["dummy"], "lesson": true, "cls": "arcanist"},
	{"id": "range", "group": "Mastery", "name": "Distance", "why": "A Flawless hit comes from the right distance. It lands heavy and raises your combo's damage faster.",
		"steps": [["", "Stand so only the far half of your weapon's reach hits."], ["flawless", "A gold diamond means Flawless. Too close only glances."]],
		"goal": "Land 5 Flawless hits", "n": 5, "gold": "5 in a row", "until": true, "foes": ["dummy"], "lesson": true},
	{"id": "circle", "group": "Mastery", "name": "Full Circle", "why": "Use a dash, a jump and a slide before you loop your combo and the loop counts twice.",
		"steps": [["armed", "Open with one of them, then {attack}."], ["move", "Use the other two as your next swings land, with {attack} after each."],
			["encore", "Finisher, pink ring: use any of the three to loop."]],
		"goal": "Land a Full Circle", "n": 1, "gold": "2 in one combo", "until": true, "foes": ["dummy"], "lesson": true},
	{"id": "crowd", "group": "Mastery", "name": "Crowd", "why": "Your combo goes on as long as each swing hits someone. It doesn't have to be the same enemy.",
		"steps": [["close", "Finish one, then turn to the next before the ring closes."], ["move", "Out of reach? Dash or slide in as the ring closes, then {attack}."]],
		"goal": "Defeat all 4", "n": 4, "gold": "3 in one combo", "foes": ["scarab", "burrower", "scarab", "scarab"]},
	{"id": "exam", "group": "Mastery", "name": "Final Test", "why": "The first floor's enemies, together. No help this time.",
		"steps": [["close", "Swing in rhythm while nothing threatens you."], ["strike", "Dodge at the last moment, then counter."]],
		"goal": "Defeat them all", "n": 4, "gold": "Never get hit", "clean": "hurt", "foes": ["scarab", "sentry", "scarab", "burrower"]},
]
const KEYS := {"dash": "sprint", "jump": "jump", "slide": "slide", "attack": "attack", "block": "block"}
const DODGE_CUE := 0.35          # s before a hit that a dodge or a perfect block starts to count
const WARN := 1.6                # s before a hit the coach names the answer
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
var _cue: Label
var _cue_box: StyleBoxFlat
var _lit := 0.0                  # s the cue stays lit


static func of(id: String) -> Dictionary:
	for c: Dictionary in LIST:
		if c.id == id:
			return c
	return {}


## The medal this save holds for it: 0, PASS or GOLD.
static func medal_of(id: String) -> int:
	return int(Game.progress.get("challenges", {}).get(id, 0))


## `text` with the keys it names.
static func say(text: String) -> String:
	for k: String in KEYS:
		var key := Game.key_name(KEYS[k])
		text = text.replace("{%s}" % k, key)
	return text


## The first one without a medal after `id` ("" = from the top), else simply the one after it. Another class's own is passed over.
static func next(id: String) -> String:
	var mine := LIST.filter(func(c): return c.get("cls", Game.player_class) == Game.player_class or c.id == id)
	var at := -1
	for i in mine.size():
		if mine[i].id == id:
			at = i
	for i in range(at + 1, mine.size()):
		if medal_of(mine[i].id) == 0:
			return mine[i].id
	return mine[clampi(at + 1, 0, mine.size() - 1)].id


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
	for l: Label in [_goal, _gold]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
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
	var left := "  %d / %d" % [count, def.n] if def.n > 1 else ""
	_goal.text = String(def.goal) + left
	if def.id == "moves" and not _moves.is_empty() and count < def.n:
		_goal.text = "Still to strike from: " + " and ".join(["dash", "jump", "slide"].filter(func(k): return not _moves.has(k)))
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
	if visible and not get_tree().paused:
		_show_cue(delta)
	if done or time < 0.0 or get_tree().paused:
		return
	time += delta
	if def.get("clean") is float:
		lost = lost or time > def.clean
		_show()


# ---------------------------------------------------------------- the coach

const LIT := 0.22                # s a cue stays lit after its moment

func _show_cue(delta: float) -> void:
	var c: Array = _coach() if def.get("lesson", false) and not done and _player.alive else ["", false]
	_lit = maxf(_lit - delta, 0.0)
	if c[1]:
		_lit = LIT
	elif _lit > 0.0:
		return                                         # (long enough to be seen)
	if _cue.text != say(c[0]):
		_cue.text = say(c[0])
		_cue.reset_size()                              # (it only grows by itself)
	_cue.visible = c[0] != ""
	_cue.add_theme_color_override("font_color", MenuArt.C_MARK if c[1] else MenuArt.C_TEXT.darkened(0.25))
	_cue_box.bg_color = Color(0.36, 0.2, 0.03, 0.88) if c[1] else Color(0.03, 0.02, 0.04, 0.6)
	_cue_box.border_color = MenuArt.C_MARK if c[1] else Color(0, 0, 0, 0)


## What to press next, and whether this is the moment.
func _coach() -> Array:
	var m := _player.melee
	var ring := m.ring_state()
	var mode := String(ring.mode)
	if mode == "armed":
		return ["{attack} before the ring runs out" if def.id != "dodge" and def.id != "block" else "{attack} to counter", true]
	if def.id in ["dodge", "block"]:
		return _coach_dodge()
	if m.phase in ["", "glance"]:
		match def.id:
			"hook":
				return ["Aim at the dummy, then {block}" if _apart() > 4.0 else "Step back, then {block} to grapple", false]
			"circle":
				return ["Open with a dash ({dash}), jump ({jump}) or slide ({slide})", false]
			"range":
				return ["Step up until only the end of your weapon reaches, then {attack}", false]
		return ["{attack} to swing" if _apart() < 3.2 else "Walk up to the dummy", false]
	var last := m._is_last()
	var move_now := m._move_on_beat() and not m._buffered
	match def.id:
		"moves":
			return _moves_cue(["dash", "jump", "slide"].filter(func(k): return not _moves.has(k)), move_now)
		"circle":
			var still: Array = ["dash", "jump", "slide"].filter(func(k): return not m._pass_moves.has(k))
			if last and still.is_empty():
				return ["Pink ring: any movement ability to loop", move_now]
			return _moves_cue(still, move_now) if not still.is_empty() else ["{attack} as the ring meets the circle", mode == "glow"]
		"encore":
			if last:
				return ["Pink ring: dash ({dash}), jump ({jump}) or slide ({slide})", move_now]
		"finish":
			if last:
				return ["Finisher!", false]
		"cast":
			return ["Cast now: {block}", m._can_chain()]
		"range":
			var f := m._reach_frac(_foe(), _player.camera.global_position)
			var sweet: Array = m._moveset().get("sweet", MeleeCombo.SWEET)
			if f < sweet[0] or f > sweet[1]:
				return ["Too close: step back" if f < sweet[0] else "Too far: step closer", false]
		"hook":
			if count >= def.n or m.streak > 0:
				return ["Grapple as the ring meets the circle: {block}", move_now]
	if last and not m._click_chains():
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
