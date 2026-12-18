extends Node
class_name Gamepad
## Controller support (Game.pad, a child of the Game autoload).
##
## Playing: every action also has a controller button (BINDS, added at startup and kept
## out of the rebindable keyboard binds), and the right stick looks (Player._pad_look).
## Menus (whenever the mouse is free): the left stick drives the mouse cursor and the
## buttons act as the mouse, so every mouse-driven screen (inventory drag and drop, skill
## tree, shop, settings sliders) works without its own controller code:
## A left click (hold to drag), X right click, B back (the "quit" action), LT held = Shift
## (item details), right stick scrolls. The synthetic events carry device CURSOR_DEVICE.
##
## `active` is true while the controller was the last thing used, so hints name its
## buttons (Game.key_name) and rumble plays.

const CURSOR_DEVICE := 7171          # device id on the mouse events made here
const STICK_DEAD := 0.18
const CURSOR_SPEED := 0.95           # window heights a second at full tilt
const SCROLL_RATE := 14.0            # wheel notches a second at full tilt

## action -> controller inputs: [JoyButton] or ["axis", JoyAxis, direction]
const BINDS := {
	"forward": [["axis", JOY_AXIS_LEFT_Y, -1.0]],
	"back": [["axis", JOY_AXIS_LEFT_Y, 1.0]],
	"left": [["axis", JOY_AXIS_LEFT_X, -1.0]],
	"right": [["axis", JOY_AXIS_LEFT_X, 1.0]],
	"look_left": [["axis", JOY_AXIS_RIGHT_X, -1.0]],
	"look_right": [["axis", JOY_AXIS_RIGHT_X, 1.0]],
	"look_up": [["axis", JOY_AXIS_RIGHT_Y, -1.0]],
	"look_down": [["axis", JOY_AXIS_RIGHT_Y, 1.0]],
	"attack": [["axis", JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	"block": [["axis", JOY_AXIS_TRIGGER_LEFT, 1.0]],
	"jump": [JOY_BUTTON_A],
	"slide": [JOY_BUTTON_B, JOY_BUTTON_RIGHT_STICK],
	"sprint": [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_STICK],
	"spell_next": [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_DPAD_RIGHT],
	"spell_prev": [JOY_BUTTON_DPAD_LEFT],
	"drink": [JOY_BUTTON_Y],
	"interact": [JOY_BUTTON_X],
	"inventory": [JOY_BUTTON_BACK],
	"map": [JOY_BUTTON_DPAD_UP],
	"skills": [JOY_BUTTON_DPAD_DOWN],
	"quit": [JOY_BUTTON_START],
	"restart": [JOY_BUTTON_Y],
	"salvage": [JOY_BUTTON_Y],          # in the inventory (paused, so it never drinks)
	"reforge": [JOY_BUTTON_RIGHT_SHOULDER],
}
const LOOK_DEAD := 0.12

const XBOX_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu", JOY_BUTTON_GUIDE: "Guide",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}
const PS_NAMES := {
	JOY_BUTTON_A: "Cross", JOY_BUTTON_B: "Circle", JOY_BUTTON_X: "Square", JOY_BUTTON_Y: "Triangle",
	JOY_BUTTON_BACK: "Share", JOY_BUTTON_START: "Options", JOY_BUTTON_GUIDE: "PS",
	JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1",
}

static var playstation := false      # name buttons the PlayStation way

var active := false                  # the controller was the last device used
var _prev: Dictionary = {}           # cursor-mode button -> held last frame
var _cursor := Vector2.ZERO          # menu cursor, window pixels
var _cursor_on := false              # the cursor is being driven from the stick
var _scroll := 0.0                   # wheel notches owed
var _look_hold := 0.0                # seconds the right stick has been at full tilt


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_strip_ui_actions()
	get_tree().root.window_input.connect(_on_window_input)
	Input.joy_connection_changed.connect(_on_joy_changed)
	_detect_layout()
	print("Gamepad: ", status_text())


## "Controller: <name>" or "No controller found" (Settings shows it; also printed to the log).
static func status_text() -> String:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return "No controller found"
	var names: Array = []
	for d in pads:
		names.append(Input.get_joy_name(d))
	return "Controller: " + ", ".join(names)


func _on_joy_changed(device: int, connected: bool) -> void:
	_detect_layout()
	var text := ("Controller connected: %s" % Input.get_joy_name(device)) if connected else "Controller disconnected"
	print("Gamepad: ", text)
	get_tree().call_group("HUD", "show_pickup", text)


## Controller events for every action in BINDS (missing actions are created).
static func add_bindings() -> void:
	for action in BINDS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, LOOK_DEAD if action.begins_with("look_") else 0.2)
		for b in BINDS[action]:
			var ev: InputEvent
			if b is Array:
				var m := InputEventJoypadMotion.new()
				m.axis = b[1]
				m.axis_value = b[2]
				ev = m
			else:
				var jb := InputEventJoypadButton.new()
				jb.button_index = b
				ev = jb
			ev.device = -1                  # any controller
			if not InputMap.action_has_event(action, ev):
				InputMap.action_add_event(action, ev)


## The controller button for `action` ("RT", "A"...), or "" if it has none.
static func button_name(action: String) -> String:
	if not BINDS.has(action):
		return ""
	var b = BINDS[action][0]
	if b is Array:
		match int(b[1]):
			JOY_AXIS_TRIGGER_RIGHT: return "R2" if playstation else "RT"
			JOY_AXIS_TRIGGER_LEFT: return "L2" if playstation else "LT"
			JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y: return "Left stick"
			_: return "Right stick"
	if playstation and PS_NAMES.has(b):
		return PS_NAMES[b]
	return XBOX_NAMES.get(b, "Button %d" % b)


## Godot's own ui_* actions also listen to the controller (A = ui_accept, the D-pad moves
## focus). Here the controller drives the mouse cursor instead, so a focused button would
## fire twice: take the controller off them.
func _strip_ui_actions() -> void:
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_"):
			continue
		for ev in InputMap.action_get_events(action):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				InputMap.action_erase_event(action, ev)


func _detect_layout() -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
	var n := Input.get_joy_name(pads[0]).to_lower()
	playstation = n.contains("ps") or n.contains("dualsense") or n.contains("dualshock") \
		or n.contains("playstation") or n.contains("sony")


## Which device was used last (keyboard and mouse, or the controller).
func _on_window_input(event: InputEvent) -> void:
	if event.device == CURSOR_DEVICE:
		return
	if event is InputEventJoypadButton and event.pressed:
		_set_active(true)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		_set_active(true)
	elif event is InputEventKey or (event is InputEventMouseButton and event.pressed):
		_set_active(false)
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 3.0:
		_set_active(false)        # (a cursor warp's echo has ~no relative motion)
		_cursor_on = false


func _set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	Game.keybinds_changed.emit()     # hints that name buttons refresh


func rumble(weak: float, strong: float, time: float) -> void:
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), time)


## Right stick look speed in radians a second (Game.settings.pad_sensitivity, 0.5 = 200 deg/s).
static func look_rate() -> float:
	return deg_to_rad(82.0 * exp(1.8 * float(Game.settings.get("pad_sensitivity", 0.5))))


## How far to turn this frame (x yaw, y pitch, radians, before invert), from the right
## stick: a squared response for fine aim, and a turn boost after a moment at full tilt
## so a quick 180 doesn't take a second.
func look_step(delta: float) -> Vector2:
	var v := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	var m := v.length()
	if m < 0.001:
		_look_hold = 0.0
		return Vector2.ZERO
	_look_hold = _look_hold + delta if m > 0.93 else 0.0
	var boost := 1.0 + 0.7 * clampf((_look_hold - 0.18) / 0.3, 0.0, 1.0)
	var c := v / m * m * m
	var rate := look_rate()
	return Vector2(c.x * rate * boost, c.y * rate * 0.72) * delta


# ---------------- menu cursor ----------------

func _process(delta: float) -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty() or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_cursor_on = false
		_release_all()
		return
	var d: int = pads[0]
	var win := get_tree().root
	var stick := Vector2(Input.get_joy_axis(d, JOY_AXIS_LEFT_X), Input.get_joy_axis(d, JOY_AXIS_LEFT_Y))
	var m := stick.length()
	if m > STICK_DEAD:
		if not _cursor_on:
			_cursor_on = true
			_cursor = win.get_final_transform() * win.get_mouse_position()
		var k := (m - STICK_DEAD) / (1.0 - STICK_DEAD)
		var speed := CURSOR_SPEED * float(win.size.y) * (0.15 + 0.85 * k * k)
		var size := Vector2(win.size)
		var to := (_cursor + stick / m * speed * delta).clamp(Vector2.ZERO, size - Vector2.ONE)
		var rel := to - _cursor
		_cursor = to
		Input.warp_mouse(_cursor)
		var mm := InputEventMouseMotion.new()
		mm.device = CURSOR_DEVICE
		mm.position = _cursor
		mm.global_position = _cursor
		mm.relative = rel
		mm.button_mask = _mask()
		Input.parse_input_event(mm)
	_button(d, JOY_BUTTON_A, func(on): _click(MOUSE_BUTTON_LEFT, on))
	_button(d, JOY_BUTTON_X, func(on): _click(MOUSE_BUTTON_RIGHT, on))
	_button(d, JOY_BUTTON_B, func(on): _action("quit", on))
	_trigger(d, JOY_AXIS_TRIGGER_LEFT, func(on): _key(KEY_SHIFT, on))
	# right stick: the mouse wheel, where the cursor is
	var ry := Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y)
	if absf(ry) > 0.3:
		_scroll += signf(ry) * SCROLL_RATE * delta * (absf(ry) - 0.3) / 0.7 + signf(ry) * 0.02
		while absf(_scroll) >= 1.0:
			var down := _scroll > 0.0
			_scroll -= signf(_scroll)
			for p in [true, false]:
				_click(MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP, p)
	else:
		_scroll = 0.0


func _button(d: int, b: JoyButton, fn: Callable) -> void:
	var on := Input.is_joy_button_pressed(d, b)
	if on != _prev.get(b, false):
		_prev[b] = on
		if on:
			_set_active(true)
		_place_cursor()
		fn.call(on)


func _trigger(d: int, axis: JoyAxis, fn: Callable) -> void:
	var key := 100 + axis
	var was: bool = _prev.get(key, false)
	var v := Input.get_joy_axis(d, axis)
	var on := v > (0.3 if was else 0.5)
	if on != was:
		_prev[key] = on
		fn.call(on)


## Buttons still held when the menu closes are let go, so nothing stays pressed.
func _release_all() -> void:
	if _prev.get(JOY_BUTTON_A, false):
		_click(MOUSE_BUTTON_LEFT, false)
	if _prev.get(100 + JOY_AXIS_TRIGGER_LEFT, false):
		_key(KEY_SHIFT, false)
	_prev.clear()


## Clicks go where the cursor is: the real mouse may have moved it since.
func _place_cursor() -> void:
	if not _cursor_on:
		var win := get_tree().root
		_cursor = win.get_final_transform() * win.get_mouse_position()


func _mask() -> int:
	var m := 0
	if _prev.get(JOY_BUTTON_A, false):
		m |= MOUSE_BUTTON_MASK_LEFT
	if _prev.get(JOY_BUTTON_X, false):
		m |= MOUSE_BUTTON_MASK_RIGHT
	return m


func _click(button: MouseButton, on: bool) -> void:
	var mb := InputEventMouseButton.new()
	mb.device = CURSOR_DEVICE
	mb.button_index = button
	mb.pressed = on
	mb.position = _cursor
	mb.global_position = _cursor
	mb.button_mask = _mask()
	if button == MOUSE_BUTTON_WHEEL_UP or button == MOUSE_BUTTON_WHEEL_DOWN:
		mb.factor = 1.0
	Input.parse_input_event(mb)


func _action(action: String, on: bool) -> void:
	var a := InputEventAction.new()
	a.action = action
	a.pressed = on
	a.device = CURSOR_DEVICE
	Input.parse_input_event(a)


func _key(code: Key, on: bool) -> void:
	var k := InputEventKey.new()
	k.device = CURSOR_DEVICE
	k.keycode = code
	k.physical_keycode = code
	k.pressed = on
	Input.parse_input_event(k)
