extends CanvasLayer
## The loading screen (Drayton, Dec 31 2026: "Ideally we make it instant but if we can't it should have a more proper loading screen
## or symbol"): black, with the opal mirror filling as the place is built. Game.loading; Game.to_game_scene covers with it, the
## Dungeon takes it off once the place stands.
## It keeps moving because the place is built in slices: whatever builds calls `await Game.loading.breathe()` now and then, which
## lets a frame through once this one has used up its time. The title screen builds its hall the same way, `behind` the menu.
## Under it the tree is paused, so nothing on a half-built floor falls, attacks or runs a clock.
## Tests (-s scripts) build everything at once, with no screen, unless they set `forced`.
## No class_name on purpose: Game preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const COVERED := 30000           # us of building a frame while it covers the screen
const BEHIND := 10000            # ...and while the title screen is in use
const FADE := 0.3                # s it takes to go
const STUCK := 25000000          # us without a step before it gives up (a script error stopped the building): better half a floor than black
const SETTLE := 45               # frames at most it waits for the new place to draw smoothly
const SYMBOL := Vector2(33, 47)
const SYMBOL_SHADER := """
shader_type canvas_item;
uniform vec2 px = vec2(33.0, 47.0);
uniform float fill = 0.0;
uniform float t = 0.0;
void fragment() {
	vec2 p = floor(UV * px * 2.0) - px + 0.5;           // half pixels from the middle
	vec2 rad = px - 1.0;
	float d = length(p / rad);
	if (d > 1.0) { discard; }
	float lit = dot(normalize(p + 0.001), vec2(-0.6, -0.8));
	vec3 c;
	if (d > 0.95 || d > 0.78 && d < 0.82) { c = vec3(0.055, 0.031, 0.031); }
	else if (d > 0.78) {                                    // the bronze frame
		c = mix(vec3(0.627, 0.439, 0.227), lit > 0.0 ? vec3(0.925, 0.769, 0.471) : vec3(0.306, 0.196, 0.118), abs(lit));
	} else {
		float up = 0.5 - p.y / (rad.y * 1.56);              // 0 at the glass's foot, 1 at its head
		float top = fill * 1.06 - 0.03 + 0.012 * sin(p.x * 0.35 + t * 2.4);
		c = vec3(0.07, 0.06, 0.1);
		if (up < top) {
			float w = sin(p.x * 0.11 + t * 0.9) + sin(p.y * 0.09 - t * 0.7) + sin((p.x + p.y) * 0.07 + t * 0.5);
			vec3 opal = 0.5 + 0.5 * cos(w * 1.5 + vec3(3.4, 1.4, 0.2));
			c = mix(vec3(0.2, 0.42, 0.55), opal, 0.55) * (0.75 + 0.25 * up);
			c = floor(c * 14.0) / 14.0;
			if (top - up < 0.035 && fill < 0.99) { c = vec3(0.8, 0.95, 1.0); }
		}
	}
	COLOR = vec4(c, COLOR.a);
}
"""

signal finished                  # the place stands and the game runs again

var up := false                  # it covers the screen
var behind := false              # the title screen's hall is being built
var forced := false              # (tests: as in the real game)
var _aim := 0.0                  # how much is done, 0 to 1
var _shown := 0.0
var _t := 0.0
var _mark := 0                   # when this frame's building began
var _all: Control
var _symbol: ShaderMaterial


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
	var s := symbol()
	_symbol = s.material
	s.set_anchors_preset(Control.PRESET_CENTER)
	s.position = -SYMBOL * 0.5 + Vector2(0, -8)
	_all.add_child(s)
	var l := MenuArt.label("Loading", 13)
	l.material = MenuArt.letter_mat(l)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 100.0
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.position = Vector2(-50, 24)
	_all.add_child(l)


## The mirror on its own (the title screen shows one too); `fill` and `t` are its shader's.
static func symbol() -> ColorRect:
	var r := ColorRect.new()
	r.size = SYMBOL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SYMBOL_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	r.material = m
	return r


## Are places built in slices? Not in tests.
func sliced() -> bool:
	return forced or not Game._testing


## Over the screen from the next frame drawn; returns once it has been.
func cover() -> void:
	up = true
	_aim = 0.0
	_shown = 0.0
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
	_t += minf(delta, 0.05)
	_shown = move_toward(_shown, _aim, minf(delta, 0.05) * maxf(0.4, (_aim - _shown) * 8.0))
	_symbol.set_shader_parameter("fill", _shown)
	_symbol.set_shader_parameter("t", _t)
	if up and _aim < 1.0 and Time.get_ticks_usec() - _mark > STUCK:
		push_warning("The place under the loading screen never finished building")
		uncover()


## Nothing you press reaches the place before you see it.
func _input(_event: InputEvent) -> void:
	if up:
		get_viewport().set_input_as_handled()
