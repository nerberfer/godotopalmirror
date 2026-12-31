extends CanvasLayer
## The loading screen (Drayton, Dec 31 2026: "Ideally we make it instant but if we can't it should have a more proper loading screen
## or symbol"): the opal mirror in the dark (LoadingMirror), its glass lighting up as the place is built, and where you are going under it. Game.loading; Game.to_game_scene covers with it, the
## Dungeon takes it off once the place stands.
## It keeps moving because the place is built in slices: whatever builds calls `await Game.loading.breathe()` now and then, which
## lets a frame through once this one has used up its time. The title screen builds its hall the same way, `behind` the menu.
## Under it the tree is paused, so nothing on a half-built floor falls, attacks or runs a clock.
## Tests (-s scripts) build everything at once, with no screen, unless they set `forced`.
## No class_name on purpose: Game preloads it.

const LoadingMirror := preload("res://scripts/UI/loading_mirror.gd")
const MenuArt := preload("res://scripts/UI/menu_art.gd")
const COVERED := 30000           # us of building a frame while it covers the screen
const BEHIND := 10000            # ...and while the title screen is in use
const FADE := 0.3                # s it takes to go
const STUCK := 25000000          # us without a step before it gives up (a script error stopped the building): better half a floor than black
const SETTLE := 45               # frames at most it waits for the new place to draw smoothly
const TALL := 178.0              # the mirror's picture

signal finished                  # the place stands and the game runs again

var up := false                  # it covers the screen
var behind := false              # the title screen's hall is being built
var forced := false              # (tests: as in the real game)
var _aim := 0.0                  # how much is done, 0 to 1
var _shown := 0.0
var _mark := 0                   # when this frame's building began
var _all: Control
var _mirror: LoadingMirror       # (made for the first load: its models are read by then)
var _where: Label                # "Floor 3"
var _what: Label                 # "Mossy Grotto"


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	layer = 100                  # (over every menu, under the Claude console)
	visible = false
	set_process(false)
	_all = Control.new()
	_all.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_all)
	var dark := ColorRect.new()
	dark.color = Color.BLACK
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_all.add_child(dark)
	_where = _line(MenuArt.title("", Game.FONT_TITLE), 77.0)
	_what = _line(MenuArt.label("", Game.FONT_BODY), 103.0)


func _line(l: Label, y: float) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH      # (as wide as its words, so the gold runs over them)
	l.position.y = y
	_all.add_child(l)
	return l


## Where Game is sending you.
func _say() -> void:
	var where := "Floor %d" % Game.floor_num
	var what: String = LevelTheme.THEMES[Game.sandbox_theme if Game.sandbox else LevelTheme.for_floor(Game.floor_num)].name
	if Game.hub:
		where = "The hub"
		what = ""
	elif Game.island:
		where = "Beyond the mirror"
		what = ""
	elif not Game.practice.is_empty():
		where = "Combat practice"
		what = ""
	elif Game.sandbox:
		where = "Test floor"
	_where.text = where
	_what.text = what


## Does it already say this? (The HUD needn't again as you arrive.)
func says(text: String) -> bool:
	return up and text.to_lower() == (_where.text + ("\n" + _what.text if _what.text != "" else "")).to_lower()


## Are places built in slices? Not in tests.
func sliced() -> bool:
	return forced or not Game._testing


## Over the screen from the next frame drawn; returns once it has been.
func cover() -> void:
	up = true
	_aim = 0.0
	_shown = 0.0
	if _mirror == null:
		_mirror = LoadingMirror.new(TALL)
		_mirror.set_anchors_preset(Control.PRESET_CENTER)
		_mirror.position = _mirror.centred(Vector2(0, -28))
		_all.add_child(_mirror)
	_mirror.fill = 0.0
	_say.call_deferred()                             # (whoever calls may still set a thing or two about the place)
	_all.modulate.a = 1.0
	visible = true
	set_process(true)
	get_tree().paused = true
	PhysicsServer3D.set_active(true)                 # (a paused tree stops it, and the builders cast rays at what they built)
	for i in 2:
		await get_tree().process_frame
	_mark = Time.get_ticks_usec()


## Building calls this between its steps, `done` being how far along the whole is (0 to 1; leave it out if you can't tell).
func breathe(done := -1.0) -> void:
	_aim = maxf(_aim, done)
	if not (up or behind) or Time.get_ticks_usec() - _mark < (COVERED if up else BEHIND):
		return
	await get_tree().process_frame
	_mark = Time.get_ticks_usec()


## The title screen starts building its hall, or is done with it.
func set_behind(on: bool) -> void:
	behind = on
	_aim = 0.0
	_mark = Time.get_ticks_usec()


func progress() -> float:
	return _aim


## The place stands: once it draws smoothly (what is new on screen compiles its shaders in the first frames) the game runs and this fades.
func uncover() -> void:
	if not up:
		return
	_aim = 1.0
	var smooth := 0
	for i in SETTLE:
		var from := Time.get_ticks_usec()
		await get_tree().process_frame
		smooth = smooth + 1 if Time.get_ticks_usec() - from < 40000 else 0
		if smooth >= 4 and _shown > 0.98:
			break
	up = false
	get_tree().paused = false
	finished.emit()
	for i in 2:
		await get_tree().process_frame
	if up:                                           # (off again already)
		return
	var tw := create_tween()
	tw.tween_property(_all, "modulate:a", 0.0, FADE)
	await tw.finished
	if not up:
		visible = false
		set_process(false)


func _process(delta: float) -> void:
	_shown = move_toward(_shown, _aim, minf(delta, 0.05) * maxf(0.4, (_aim - _shown) * 8.0))
	_mirror.fill = _shown
	if up and _aim < 1.0 and Time.get_ticks_usec() - _mark > STUCK:
		push_warning("The place under the loading screen never finished building")
		uncover()


## Nothing you press reaches the place before you see it.
func _input(_event: InputEvent) -> void:
	if up:
		get_viewport().set_input_as_handled()
