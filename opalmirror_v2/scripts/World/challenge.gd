class_name Challenge
extends CanvasLayer
## One skill of the practice arena's guided fight, the player's combat tutorial (Drayton, Dec 26 2026, picked "One guided fight": the
## twelve lessons were "redundant" and "might overwhelm the player", and never forced movement into a combo). LIST is that fight in order:
## a still dummy (each movement strike by itself, then in a combo), more of them too far apart to walk between, then it wakes, then a real one. Practice changes who stands there and goes
## on to the next; mission_panel.gd shows the one you are on, and a line under the crosshair says what to press next and lights up at the
## moment it counts (_coach). Each is finished for good (Game.challenge_done); the last one opens the arena's enemies (left()).
## The combo reports what lands (MeleeCombo.landed, cast).

const Art := preload("res://scripts/UI/hud_art.gd")
const MenuArt := preload("res://scripts/UI/menu_art.gd")
const MissionPanel := preload("res://scripts/UI/mission_panel.gd")

## goal, n: how much of it. pic: reticle_icon.gd. how: what you do; {attack}, {dash}... are the keys (say()). says: called out as it begins.
## foes: who is there, the opponent first. cls: only for that class. lesson: you and they can't die. (Ids are saved.)
## Words for someone who has never played: name dash, jump and slide, never "move" (Drayton: "the word 'move' would make a new player just walk").
const LIST := [
	{"id": "beat", "name": "Rhythm", "goal": "Hit 5 times in a row, in time", "n": 5, "pic": "close",
		"how": "{attack} each time the ring meets the circle", "foes": ["dummy"], "lesson": true},
	{"id": "dash", "name": "Dash Strike", "goal": "Strike twice out of a dash", "n": 2, "pic": "armed",
		"how": "Dash ({dash}) at the dummy. Then {attack}", "foes": ["dummy"], "lesson": true},
	{"id": "jump", "name": "Jump Strike", "goal": "Strike twice out of a jump", "n": 2, "pic": "armed",
		"how": "Jump ({jump}) next to the dummy. Then {attack}", "foes": ["dummy"], "lesson": true},
	{"id": "slide", "name": "Slide Strike", "goal": "Strike twice out of a slide", "n": 2, "pic": "armed",
		"how": "Run at the dummy and slide ({slide}). Then {attack}", "foes": ["dummy"], "lesson": true},
	{"id": "hook", "name": "Grapple Strike", "goal": "Strike twice out of a grapple", "n": 2, "pic": "armed",
		"how": "Tap {block} at the dummy to fly to it, then {attack}: that gives the hook back. Hold it to pull an enemy to you, best while brackets show round the crosshair", "foes": ["dummy"], "lesson": true, "cls": "grappler"},
	{"id": "swing", "name": "Swing Strike", "goal": "Strike once out of a swing", "n": 1, "pic": "armed",
		"how": "Hold {block} on the roof (a bow over the crosshair) to swing under it, on a wall or pillar to swing round it. Let go toward the dummy, then {attack}. Faster hits harder", "foes": ["dummy"], "lesson": true, "cls": "grappler"},
	{"id": "mix", "name": "Strikes in a Combo", "goal": "Land a dash, jump and slide strike in a combo", "n": 3, "pic": "move",
		"how": "Hit it. As the ring closes, dash, jump or slide. Then {attack}", "foes": ["dummy"], "lesson": true},
	{"id": "cast", "name": "Spells in a Combo", "goal": "Cast 3 spells between swings", "n": 3, "pic": "spell",
		"how": "{block} while a swing lands. Then {attack} to go on", "says": "Move first to cast a scroll", "foes": ["dummy"], "lesson": true, "cls": "arcanist"},
	{"id": "chain", "name": "Keep It Alive", "goal": "Hit all 3 dummies in one combo", "n": 3, "pic": "move",
		"how": "Dash, jump or slide to the next dummy before the score on the right drains", "says": "Hit all 3 dummies", "foes": ["dummy", "dummy", "dummy"], "lesson": true},
	{"id": "flawless", "name": "Flawless", "goal": "Land 3 Flawless hits", "n": 3, "pic": "flawless",
		"how": "Don't stand too close. {attack} just as the ring meets the circle", "says": "Each makes the combo last longer", "foes": ["dummy"], "lesson": true},
	{"id": "dodge", "name": "Dodge and Counter", "goal": "Land 2 counters", "n": 2, "pic": "strike",
		"how": "Dash, jump or slide just before it hits you. Then {attack}", "says": "It wakes", "foes": ["sentry"], "lesson": true},
	{"id": "block", "name": "Perfect Block", "goal": "Land 2 counters from a block", "n": 2, "pic": "strike",
		"how": "{block} just before it hits you. Then {attack}", "foes": ["sentry"], "lesson": true, "cls": "guardian"},
	{"id": "exam", "name": "Final Fight", "goal": "Defeat them all", "n": 3, "pic": "foe",
		"how": "Swing in time and dodge: getting hit ends your combo", "says": "Now for real", "foes": ["sentry", "scarab", "scarab"]},
]
## Older saves: this one counted for these ("moves" until Dec 26 2026; "mix" came a day later).
const OLD := {"mix": "chain", "dash": "moves", "jump": "moves", "slide": "moves"}
const FLAWS := {"": "Flawless! Again", "early": "A little early: {attack} as they meet", "late": "A little late: {attack} as they meet",
	"near": "Too close: take a step back", "far": "Too far: take a step in"}
const KEYS := {"dash": "sprint", "jump": "jump", "slide": "slide", "attack": "attack", "block": "block"}
const DODGE_CUE := 0.35          # s before a hit that a dodge or a perfect block starts to count
const FAR := 3.2                 # m from an enemy's body: out of your reach
const NEAR := 0.9                # m past your reach that a strike out of a dash, jump or slide still gets to
const WARN := 1.6                # s before a hit the coach names the answer
const RUN_UP := 1.6              # m from its body: too close to get up to a slide
const FROM := {"dash": 6.0, "jump": 2.5, "slide": 6.5}      # m from its body a strike out of one still gets to
const SWING_FROM := 5.0          # m from its body you let go of a swing
const STAY := 1.4                # s from the end of one to the next
const CUE_WIDE := 200.0          # a longer line under the crosshair is two, clear of the panel

signal over

var def: Dictionary
var count := 0
var done := false
var opened := false              # it was the last one you needed to fight the enemies
var _kinds := {}                 # the strikes "mix" has had
var _hit := {}                   # the ones this combo has reached, for "chain"
var _hit_in := -1                # which combo
var _since := 0.0                # s since the last of them
var _flaw := "rest"                # what kept the last hit from being Flawless, for "flawless"
var _walked := 0.0               # s the coach still says why one didn't count
var _alive := false              # the combo was, a moment ago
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
	var had: Dictionary = Game.progress.get("challenges", {})
	return int(had.get(id, 0)) > 0 or int(had.get(OLD.get(id, id), 0)) > 0


## The fight as your class (or `who`) has it.
static func mine(who: String = "") -> Array:
	var cls := who if who != "" else Game.player_class
	return LIST.filter(func(c): return c.get("cls", cls) == cls)


## How many skills you still have to show before the arena's enemies will fight you: none once the final fight is won.
static func left() -> int:
	return 0 if finished("exam") else mine().filter(func(c): return not finished(c.id)).size()


static func all() -> int:
	return mine().size()


## `text` with the keys it names.
static func say(text: String) -> String:
	for k: String in KEYS:
		var key := Game.key_name(KEYS[k])
		text = text.replace("{%s}" % k, key)
	return text


## Where the fight goes on for class `who`: its first unfinished skill, or from the top.
static func resume(who: String = "") -> String:
	for c: Dictionary in mine(who):
		if not finished(c.id):
			return c.id if not finished("exam") else LIST[0].id
	return LIST[0].id


## What follows `id`, "" after the last.
static func after(id: String) -> String:
	var all_mine := mine()
	var at := all_mine.find_custom(func(c): return c.id == id)
	return all_mine[at + 1].id if at + 1 < all_mine.size() else ""


func start(id: String, player: Player) -> void:
	def = of(id)
	_player = player
	layer = 11                                         # (over the HUD; out of sight while a menu is up)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	var m: MeleeCombo = player.melee
	m.landed.connect(_on_landed)
	m.cast.connect(_on_cast)
	m.swept.connect(_sweep)
	player.damaged.connect(_on_hurt)
	_show()


func _build() -> void:
	_panel = MissionPanel.new()
	add_child(_panel)
	var line := mine().map(func(c): return c.id)
	_panel.setup(def, line.find(def.id), line.size())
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
	_panel.tell(count, done)


func _process(delta: float) -> void:
	visible = not get_parent()._menu_open
	if visible and not get_tree().paused:
		_since += delta
		_walked = maxf(_walked - delta, 0.0)
		var alive: bool = _player.melee.alive
		if _alive and not alive and not done and def.id in ["beat", "chain"]:
			_hit.clear()                               # (one combo or nothing: gone as the crosshair's circle shatters)
			count = 0
			_show()
		_alive = alive
		_show_cue(delta)


# ---------------------------------------------------------------- the coach

const WALKED := 3.0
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
	if mode == "armed" and def.id in ["dash", "jump", "slide", "mix", "chain"] and _to_next() > float(Game.stats.reach) + NEAR:
		return ["Get close to the next dummy first" if def.id == "chain" else "Get closer first", false]      # (a strike that falls short loses the combo)
	if def.id == "swing":
		return _coach_swing()
	if mode == "armed" and def.id == "jump" and _over_it():
		return ["Look down at the dummy", false]
	if mode == "armed":
		return ["{attack} to counter" if def.id in ["dodge", "block"] else "{attack} before the ring runs out", true]
	if def.id in ["dodge", "block"]:
		return _coach_dodge()
	if _walked > 0.0:
		return ["Don't walk to it: dash ({dash}), jump ({jump}) or slide ({slide})", false]
	var now := m._move_on_beat() and not m._buffered
	if FROM.has(def.id):
		return _coach_alone(now)
	if m.phase in ["", "glance"]:
		if def.id == "chain" and m.running() and not _hit.is_empty():
			return ["Dash ({dash}), jump ({jump}) or slide ({slide}) to the next dummy", true]
		if def.id == "hook":
			return ["Aim at the dummy, then tap {block}" if _apart() > 4.0 else "Step back, then {block} to grapple", false]
		return ["{attack} to swing" if _apart() < FAR else "Walk up to the dummy", false]
	if m._is_last() and not m._can_chain():
		return ["Wait for the swing to end, then start again", false]
	match def.id:
		"mix":
			var want := ["dash", "jump", "slide"].filter(func(k): return not _kinds.has(k)).map(func(k): return "%s ({%s})" % [k, k])
			return ["As the ring closes: " + " or ".join([", ".join(want.slice(0, -1)), want[-1]] if want.size() > 1 else want), now]
		"chain":
			return ["Dash ({dash}), jump ({jump}) or slide ({slide}) to the next dummy", now]
		"flawless":
			return [FLAWS.get(_flaw, "{attack} as the ring meets the circle"), mode == "glow"]
		"cast":
			return ["Cast now: {block}", m._can_chain()]
		"hook":
			return ["Grapple as the ring meets the circle: {block}", now]
	return ["Finisher! {attack} as the ring meets the circle" if m._is_last() and not Game.kill_blows else "{attack} as the ring meets the circle", mode == "glow"]


## Away from the dummy, up, hold, over to it, let go, strike.
func _coach_swing() -> Array:
	var p := _player
	var close := _apart() < SWING_FROM
	if p.swinging():
		return ["Let go of {block}, then {attack}" if close else "Hold on, and push toward the dummy", close]
	if p.grapple_strike_ready() and not p.is_on_floor():
		return ["{attack}" if close else "Swing again: hold {block}", close]
	if p.melee.phase != "":
		return ["", false]
	if p.is_on_floor() and _apart() < SWING_FROM:
		return ["Step back from the dummy", false]
	return ["Hold {block}" if p.swing_aim else "Face the dummy and look up", p.swing_aim]


## A dash, jump or slide by itself: no strike has to come before it (Drayton, Dec 27 2026), so it counts whenever you stand still or run.
func _coach_alone(on_beat: bool) -> Array:
	var free: bool = _player.melee.phase == "" or on_beat
	if _apart() > float(FROM[def.id]):
		return ["Get closer to the dummy", false]
	match def.id:
		"dash":
			return ["Dash at it: {dash}", free]
		"jump":
			return ["Jump: {jump}", free]
	if _apart() < RUN_UP and _player.melee.phase == "":
		return ["Step back for a run-up", false]
	var fast := Vector2(_player.velocity.x, _player.velocity.z).length() > Player.RUN_SPEED * float(Game.stats.move_speed) * 0.6
	return ["Run at it and slide: {slide}", on_beat or free and fast]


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


## The nearest of them.
func _foe() -> Enemy:
	var best: Enemy = null
	for e in get_tree().get_nodes_in_group("Enemy"):
		if e is Enemy and not e.is_dead and (best == null or _player.global_position.distance_to(e.global_position) < _player.global_position.distance_to(best.global_position)):
			best = e
	return best


## How far the nearest one this combo hasn't reached is.
func _to_next() -> float:
	var best := INF
	for e in get_tree().get_nodes_in_group("Enemy"):
		if e is Enemy and not _hit.has(e):
			best = minf(best, Vector2(e.global_position.x - _player.global_position.x, e.global_position.z - _player.global_position.z).length() - e.body_radius)
	return best


## You look out over its head (up in a jump beside it): a narrow strike misses it there.
func _over_it() -> bool:
	var e := _foe()
	if e == null:
		return false
	var eye: Vector3 = _player.camera.global_position
	var ahead := Vector2(e.global_position.x - eye.x, e.global_position.z - eye.z).length()
	return eye.y + tan(_player.camera.rotation.x) * ahead > e.global_position.y + e.body_height


## How far you stand from its body.
func _apart() -> float:
	var e := _foe()
	return _player.global_position.distance_to(e.global_position) - e.body_radius if e else 0.0


## What a strike that hit something was (MeleeCombo.landed).
func _on_landed(hit: Dictionary) -> void:
	match def.id:
		"beat":
			if not done:
				count = count if hit.timed else 0          # (in a row and in time: the combo itself outlives a slip)
			_add(true)
		"dash", "jump", "slide":
			_add(hit.move == def.id)                   # (by itself or in a combo)
		"flawless":
			_flaw = hit.flaw
			_add(hit.grade == 2)
		"mix":
			if hit.timed and hit.move in ["dash", "jump", "slide"] and not _kinds.has(hit.move):
				_kinds[hit.move] = true
				_add(true)
		"hook":
			_add(hit.move == "grapple")
		"swing":
			_add(hit.move == "grapple" and _player.swing_strike)
		"chain":
			_reached(hit)
		"dodge":
			_add(hit.counter in ["dash", "jump", "slide"])
		"block":
			_add(hit.counter == "block")


## The first one starts it. Each of the others counts if you have dashed, jumped, slid or grappled since the one before, whichever
## strike of the combo then hits it; one you only walked to doesn't, and the line under the crosshair says why.
func _reached(hit: Dictionary) -> void:
	if done:
		return
	if hit.combo != _hit_in or int(hit.count) <= 1:
		_hit.clear()
	_hit_in = hit.combo
	_sweep(hit.foes)
	if not done:
		count = _hit.size()
		_show()


## Whoever a strike of this combo hits, also after its first contact (MeleeCombo.swept).
func _sweep(who: Array) -> void:
	if def.id != "chain" or done:
		return
	for e in who:
		if _hit.has(e) or done:
			continue
		if not _hit.is_empty() and _player.melee.move_ago() > _since:
			_walked = WALKED
			continue
		_hit[e] = true
		_since = 0.0
		_walked = 0.0
		count = _hit.size() - 1
		_add(true)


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
	if opened:
		get_tree().call_group("HUD", "show_message", "Enemies will fight you now")
	Sfx.play("mirror_awaken")
	await get_tree().create_timer(STAY, false).timeout
	over.emit()
