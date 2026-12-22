extends Node
class_name Gamepad
## Controller support (Game.pad, a child of the Game autoload).
##
## Playing: every action also has a controller button (BINDS, added at startup and kept
## out of the rebindable keyboard binds), and the right stick looks (Player._pad_look).
## Menus (whenever the mouse is free): the left stick and the D-pad select: they jump the
## mouse cursor to the nearest button, slider, slot or hover chip that way and outline it
## (left/right nudge a selected slider; a control with sub-targets, like SkillTreeView,
## offers them through `pad_targets()`). The buttons act as the mouse, so every
## mouse-driven screen works without its own controller code: A left click (on an
## inventory item: pick it up, then A on another slot to put it there; B puts it back),
## X right click, B back (the "quit" action), L3 held =
## Shift (item details; LB/RB step the inventory tabs), LT/RT the wheel, and the right stick moves a free cursor for
## anything selection can't reach. The synthetic events carry device CURSOR_DEVICE.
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
	"reforge": [JOY_BUTTON_RIGHT_STICK],  # (LB / RB step the inventory's tabs)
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
const STICK_SHOW := 1.5               # s the cursor stays visible after the right stick moves it
var _stick_t := 0.0
var _sel_ctrl: Control = null        # what the D-pad selected (outlined), or null
var _sel_rect := Rect2()              # its rect (or sub-target) on screen, in UI pixels
var _ring: Control                    # draws the selection outline
var _was_cursor := false              # the mouse was free last frame
const DPAD := {JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN,
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT}
const C_SELECT := Color(0.55, 0.9, 0.95)
const NAV_ON := 0.55                  # left stick tilt that selects the next control
const NAV_OFF := 0.3                  # back under this, the next tilt selects at once
const NAV_FIRST := 0.38               # held: the first repeat
const NAV_REPEAT := 0.13              # then one step every this
var _nav_dir := Vector2.ZERO
var _nav_t := 0.0
var _carry: InvSlot = null            # the inventory slot whose item A picked up
var _a_eaten := false                 # this A press picked up or put down (no mouse click)
var _b_eaten := false                 # this B press put a carried item back (no "quit")
const C_NO_FIT := Color(1.0, 0.45, 0.4)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_strip_ui_actions()
	get_tree().root.window_input.connect(_on_window_input)
	Input.joy_connection_changed.connect(_on_joy_changed)
	_detect_layout()
	print("Gamepad: ", status_text())
	var layer := CanvasLayer.new()
	layer.layer = 120                    # above every menu
	add_child(layer)
	_ring = Control.new()
	_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	layer.add_child(_ring)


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
		_deselect()


## In menus the D-pad selects (see _dpad), so its buttons mustn't also open the map or the
## skill tree or switch spells (HUD reads those in _unhandled_input, after this).
func _input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and event is InputEventJoypadButton \
			and DPAD.has((event as InputEventJoypadButton).button_index):
		get_viewport().set_input_as_handled()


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
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_cursor_on = false
		_was_cursor = false
		_release_all()
		_deselect()
		return
	_track_selection()
	# The cursor stays hidden while the controller drives a menu; the right stick's free
	# cursor shows it for a moment, and real mouse motion (active = false) brings it back.
	_stick_t = maxf(_stick_t - delta, 0.0)
	var hide := active and not pads.is_empty() and _stick_t <= 0.0
	if hide and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	elif not hide and Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pads.is_empty():
		return
	if not _was_cursor:
		_was_cursor = true
		if active:
			_select_near.call_deferred()      # a menu just opened: start on its nearest control
	var d: int = pads[0]
	var win := get_tree().root
	# left stick: selects like the D-pad, repeating while held
	var nav := Vector2(Input.get_joy_axis(d, JOY_AXIS_LEFT_X), Input.get_joy_axis(d, JOY_AXIS_LEFT_Y))
	if nav.length() > NAV_ON:
		var dir := Vector2(signf(nav.x), 0.0) if absf(nav.x) > absf(nav.y) else Vector2(0.0, signf(nav.y))
		if dir != _nav_dir:
			_nav_dir = dir
			_nav_t = NAV_FIRST
			_dpad(dir)
		else:
			_nav_t -= delta
			if _nav_t <= 0.0:
				_nav_t = NAV_REPEAT
				_dpad(dir)
	elif nav.length() < NAV_OFF:
		_nav_dir = Vector2.ZERO
	# right stick: a free mouse cursor, for anything selection can't reach
	var stick := Vector2(Input.get_joy_axis(d, JOY_AXIS_RIGHT_X), Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y))
	var m := stick.length()
	if m > STICK_DEAD:
		_stick_t = STICK_SHOW
		_deselect()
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
	for b in DPAD:
		_button(d, b, _on_dpad.bind(DPAD[b]))
	_button(d, JOY_BUTTON_A, _on_a)
	_button(d, JOY_BUTTON_X, func(on): _click(MOUSE_BUTTON_RIGHT, on))
	_button(d, JOY_BUTTON_B, _on_b)
	_button(d, JOY_BUTTON_LEFT_STICK, func(on): _key(KEY_SHIFT, on))
	# triggers: the mouse wheel where the cursor is (LT up, RT down)
	var wheel := Input.get_joy_axis(d, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(d, JOY_AXIS_TRIGGER_LEFT)
	if absf(wheel) > 0.3:
		_scroll += signf(wheel) * SCROLL_RATE * delta * (absf(wheel) - 0.3) / 0.7 + signf(wheel) * 0.02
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


## Buttons still held when the menu closes are let go, so nothing stays pressed.
func _release_all() -> void:
	if _prev.get(JOY_BUTTON_A, false) and not _a_eaten:
		_click(MOUSE_BUTTON_LEFT, false)
	if _prev.get(JOY_BUTTON_LEFT_STICK, false):
		_key(KEY_SHIFT, false)
	_prev.clear()
	_a_eaten = false
	_b_eaten = false
	_carry = null


## A: on an inventory slot, pick its item up, then A on another slot puts it there (A on
## the same slot puts it back). Elsewhere a left click. (Drayton, Dec 20 2026: holding A
## and moving the selection to drag was janky.)
func _on_a(on: bool) -> void:
	if not on:
		if _a_eaten:
			_a_eaten = false
		else:
			_click(MOUSE_BUTTON_LEFT, false)
		return
	var slot := _sel_ctrl as InvSlot
	if _carry != null:
		_a_eaten = true
		if slot != null and slot != _carry and is_instance_valid(_carry) and _carry.item != null \
				and slot._can_drop_data(Vector2.ZERO, {"inv_slot": _carry}):
			slot.dropped.emit(_carry, slot)
		_carry = null
		_ring.queue_redraw()
		return
	if slot != null and slot.item != null and slot.area != "salvage":
		_a_eaten = true
		_carry = slot
		_ring.queue_redraw()
		return
	_click(MOUSE_BUTTON_LEFT, true)


## B: puts a carried item back; otherwise back out of the menu.
func _on_b(on: bool) -> void:
	if on and _carry != null:
		_carry = null
		_b_eaten = true
		_ring.queue_redraw()
		return
	if not on and _b_eaten:
		_b_eaten = false
		return
	_action("quit", on)


## Clicks go where the cursor is: the real mouse may have moved it since.
func _place_cursor() -> void:
	if not _cursor_on:
		var win := get_tree().root
		_cursor = win.get_final_transform() * win.get_mouse_position()


func _mask() -> int:
	var m := 0
	if _prev.get(JOY_BUTTON_A, false) and not _a_eaten:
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


# ---------------- D-pad selection ----------------

## Every control the cursor could usefully go to: [Control, Rect2 in UI pixels].
## A full-screen control that blocks the mouse (a menu's dimmed backdrop) hides everything
## drawn under it, so only the menu it belongs to counts: the top one with anything in it.
func _targets() -> Array:
	var overlays := _overlays()
	overlays.sort_custom(func(a, b): return _drawn_after(a, b))
	for o: Control in overlays:
		# the overlay's own contents and what is drawn over it (a backdrop is often a
		# sibling just before its panel), never the screen it covers (the class picker sat
		# on the title screen's buttons, which were offered too)
		var out: Array = []
		for ch in o.get_children():
			_collect(ch, out)
		var p := o.get_parent()
		for i in range(o.get_index() + 1, p.get_child_count()):
			_collect(p.get_child(i), out)
		if not out.is_empty():
			return out
	var all: Array = []
	_collect(get_tree().root, all)
	return all


func _overlays() -> Array:
	var vp := get_tree().root.get_visible_rect()
	var found: Array = []
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if (n is CanvasItem and not (n as CanvasItem).visible) or n is SubViewport:
			continue
		for c in n.get_children():
			stack.append(c)
		if not (n is Control) or n == _ring:
			continue
		var ctl := n as Control
		if ctl.mouse_filter != Control.MOUSE_FILTER_STOP or not ctl.is_visible_in_tree():
			continue
		var r := _screen_rect(ctl)
		if r.size.x >= vp.size.x * 0.9 and r.size.y >= vp.size.y * 0.9:
			found.append(ctl)
	return found


func _layer_of(c: CanvasItem) -> int:
	var l := c.get_canvas_layer_node()
	return l.layer if l else 0


func _drawn_after(a: Control, b: Control) -> bool:
	var la := _layer_of(a)
	var lb := _layer_of(b)
	if la != lb:
		return la > lb
	return a.is_greater_than(b)


## Sub-targets: a control's `pad_targets()` method, or a "pad_targets" meta holding a
## Callable (for plain controls such as the inventory's RichTextLabel sheet).
func _has_subs(c: Control) -> bool:
	return c.has_method("pad_targets") or c.has_meta("pad_targets")

func _subs(c: Control) -> Array:
	return c.pad_targets() if c.has_method("pad_targets") else (c.get_meta("pad_targets") as Callable).call()


func _collect(n: Node, out: Array) -> void:
	if n is CanvasItem and not (n as CanvasItem).visible:
		return
	if n is CanvasLayer and not (n as CanvasLayer).visible:
		return
	if n == _ring or n is SubViewport:      # (the 3D world's own viewport)
		return
	if n is Control:
		var c := n as Control
		if _has_subs(c):
			var xf := c.get_global_transform_with_canvas()
			for r: Rect2 in _subs(c):
				out.append([c, xf * r])
			return
		var inner: Array = []
		for ch in n.get_children():
			_collect(ch, inner)
		# A backdrop or a panel that only holds other targets is empty space, not a target.
		var vp := get_tree().root.get_visible_rect()
		var r := _screen_rect(c)
		var huge := r.size.x >= vp.size.x * 0.6 and r.size.y >= vp.size.y * 0.6
		var plain := not (c is BaseButton or c is Range)
		if _selectable(c) and not huge and not (plain and not inner.is_empty()):
			out.append([c, r])
		out.append_array(inner)
		return
	for ch in n.get_children():
		_collect(ch, out)


func _selectable(c: Control) -> bool:
	if c.mouse_filter == Control.MOUSE_FILTER_IGNORE or c.size.x < 3.0 or c.size.y < 3.0:
		return false
	if c is ScrollBar or c is LineEdit or c is TextEdit:
		return false
	if c is BaseButton:
		return not (c as BaseButton).disabled
	if c is Range:
		return true
	if c.get_script() and (c.has_method("_gui_input") or c.has_method("_get_drag_data")):
		return true
	return c.tooltip_text != "" or c.get_signal_connection_list("mouse_entered").size() > 0 \
		or c.get_signal_connection_list("gui_input").size() > 0


func _screen_rect(c: Control) -> Rect2:
	var xf := c.get_global_transform_with_canvas()
	return Rect2(xf.origin, c.size * xf.get_scale())


## The cursor's spot in UI pixels.
func _here() -> Vector2:
	if _sel_ctrl:
		return _sel_rect.get_center()
	var win := get_tree().root
	return win.get_final_transform().affine_inverse() * _cursor if _cursor_on else win.get_mouse_position()


func _on_dpad(on: bool, dir: Vector2) -> void:
	if on:
		_dpad(dir)


func _dpad(dir: Vector2) -> void:
	_set_active(true)
	if _sel_ctrl is Range and dir.y == 0.0 and not (_sel_ctrl is ScrollBar):
		var r := _sel_ctrl as Range                 # left/right nudge a selected slider
		r.value += dir.x * maxf(r.step, (r.max_value - r.min_value) * 0.05)
		return
	var here := _here()
	var vp := get_tree().root.get_visible_rect()
	var best = null
	var best_score := INF
	for t in _targets():
		var rect: Rect2 = t[1]
		if not vp.intersects(rect):
			continue
		var d: Vector2 = rect.get_center() - here
		var along := d.dot(dir)
		if along < 2.0:
			continue
		var side := absf(d.dot(Vector2(-dir.y, dir.x)))
		if side > along * 2.5:                         # well off to the side: not "that way"
			continue
		var score := along + side * 2.0
		if score < best_score:
			best_score = score
			best = t
	if best == null and _sel_ctrl and _sel_ctrl.has_meta("pad_next"):
		var next: Control = _sel_ctrl.get_meta("pad_next").get(dir)      # {direction: where to go when nothing is that way}
		if next:
			select_control(next)
	elif best == null and _sel_ctrl == null:
		_select_near()
	elif best != null:
		_select(best[0], best[1])


## Start on the control nearest the cursor (a menu just opened, or nothing selected yet).
func _select_near() -> void:
	var here := _here()
	var best = null
	var best_d := INF
	for t in _targets():
		var d: float = (t[1] as Rect2).get_center().distance_to(here)
		if d < best_d:
			best_d = d
			best = t
	if best != null:
		_select(best[0], best[1])


## A menu moves the selection itself (the chest screen: from an option to its Take button).
func select_control(c: Control) -> void:
	if active and c.is_visible_in_tree():
		_select(c, _screen_rect(c))


func _select(c: Control, rect: Rect2) -> void:
	_sel_ctrl = c
	_sel_rect = rect
	var win := get_tree().root
	_place_cursor()
	var old := _cursor
	_cursor = win.get_final_transform() * rect.get_center()
	_cursor_on = true
	Input.warp_mouse(_cursor)
	var mm := InputEventMouseMotion.new()            # hover: tooltips and highlights follow
	mm.device = CURSOR_DEVICE
	mm.position = _cursor
	mm.global_position = _cursor
	# Godot starts a drag from the motion's relative distance, so a jump with A held
	# must carry it, or selecting another slot never picks the item up.
	mm.relative = _cursor - old
	mm.button_mask = _mask()
	Input.parse_input_event(mm)
	var p := c.get_parent()
	while p:                                          # scroll it into view
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(c)
			break
		p = p.get_parent()
	_ring.queue_redraw()


func _deselect() -> void:
	if _sel_ctrl != null:
		_sel_ctrl = null
		_ring.queue_redraw()


## The selection follows its control (scrolling, layout) and drops when it goes away.
func _track_selection() -> void:
	if _carry != null and (not is_instance_valid(_carry) or not _carry.is_visible_in_tree() or _carry.item == null):
		_carry = null
		_ring.queue_redraw()
	if _sel_ctrl == null:
		return
	if not is_instance_valid(_sel_ctrl) or not _sel_ctrl.is_visible_in_tree():
		_sel_ctrl = null
		_ring.queue_redraw()
		return
	if not _has_subs(_sel_ctrl):
		var r := _screen_rect(_sel_ctrl)
		if r != _sel_rect:
			_sel_rect = r
			_ring.queue_redraw()


func _draw_ring() -> void:
	# Only inventory slots get the outline (Drayton, Dec 18 2026): other controls show
	# the selection through their own hover state.
	var t := Time.get_ticks_msec() * 0.001
	if _carry != null and is_instance_valid(_carry):
		# the slot it was lifted from: dimmed, with a faint outline
		var src := _screen_rect(_carry)
		_ring.draw_rect(src, Color(0.02, 0.02, 0.04, 0.6))
		_ring.draw_rect(src.grow(-1.0), Color(C_SELECT, 0.35), false, 1.0)
		_ring.queue_redraw()
	if _sel_ctrl == null or not (_sel_ctrl is InvSlot):
		return
	var col := C_SELECT
	if _carry != null and is_instance_valid(_carry) and _sel_ctrl != _carry:
		var to := _sel_ctrl as InvSlot
		if to.area == "equip" and _carry.item != null and not ItemDB.slot_accepts(to.slot_name, _carry.item):
			col = C_NO_FIT
	var r := _sel_rect.grow(1.0)
	var pulse := 0.75 + 0.25 * sin(t * 8.0)
	_ring.draw_rect(_sel_rect, Color(col, 0.1 * pulse))
	_ring.draw_rect(r, Color(col, pulse), false, 1.0)
	if _carry != null and is_instance_valid(_carry) and _carry._icon.texture != null:
		# the held item floats over the selected slot, lifted and bobbing, with a shadow
		var tex: Texture2D = _carry._icon.texture
		var c := _sel_rect.get_center()
		var lift := 6.0 + roundf(sin(t * 5.0))
		var at := (c - tex.get_size() * 0.5 + Vector2(2.0, -lift)).round()
		_ring.draw_rect(Rect2((c - Vector2(8, 3)).round() + Vector2(0, 7), Vector2(16, 5)), Color(0, 0, 0, 0.35))
		_ring.draw_texture(tex, at, _carry._icon.modulate)
	_ring.queue_redraw()
