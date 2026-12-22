class_name UiTheme
## The game's own look for the controls that don't style themselves: square, 1 px borders,
## the same dark plum and teal as the hand-styled panels. Merged into the default theme at startup
## (Game._ready), so any control without its own override falls back to this instead of
## Godot's built-in theme, whose boxes, switches, slider handles and scrollbars are rounded
## (Noah, Dec 21 2026: everything square). Fonts stay on the project theme.

const C_BG := Color(0.14, 0.12, 0.2)
const C_BORDER := Color(0.3, 0.28, 0.4)
const C_HOVER_BG := Color(0.2, 0.3, 0.36)
const C_ACCENT := Color(0.55, 0.9, 0.95)
const C_ON := Color(0.25, 0.5, 0.56)
const C_KNOB_OFF := Color(0.45, 0.42, 0.55)
const C_KNOB_ON := Color(0.85, 0.95, 1.0)
const C_TRACK := Color(0.1, 0.09, 0.15)
const C_GRAB := Color(0.4, 0.38, 0.52)


static func build() -> Theme:
	var t := Theme.new()
	# buttons: every state, so none falls through to a rounded default
	var normal := box(C_BG, C_BORDER, 4)
	var hover := box(C_HOVER_BG, C_ACCENT, 4)
	var pressed := box(C_ON, C_ACCENT, 4)
	var disabled := box(Color(0.1, 0.09, 0.13), Color(0.22, 0.2, 0.28), 4)
	var focus := box(Color(0, 0, 0, 0), C_ACCENT, 0)
	for type in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, focus)
	# switches: a square pixel track and knob instead of Godot's round toggle
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(st, "CheckButton", empty)
	t.set_stylebox("focus", "CheckButton", focus)
	var on := switch_tex(true, false)
	var off := switch_tex(false, false)
	var on_d := switch_tex(true, true)
	var off_d := switch_tex(false, true)
	for suffix in ["", "_mirrored"]:
		t.set_icon("checked" + suffix, "CheckButton", on)
		t.set_icon("unchecked" + suffix, "CheckButton", off)
		t.set_icon("checked_disabled" + suffix, "CheckButton", on_d)
		t.set_icon("unchecked_disabled" + suffix, "CheckButton", off_d)
	# slider handles: a small square bar
	for type in ["HSlider", "VSlider"]:
		t.set_icon("grabber", type, grabber_tex(C_KNOB_ON))
		t.set_icon("grabber_highlight", type, grabber_tex(C_ACCENT))
		t.set_icon("grabber_disabled", type, grabber_tex(C_KNOB_OFF))
		t.set_stylebox("slider", type, box(C_BG, C_BORDER, 2))
		t.set_stylebox("grabber_area", type, box(C_ON, C_BORDER, 2))
		t.set_stylebox("grabber_area_highlight", type, box(C_ON, C_ACCENT, 2))
	# scrollbars: the same thin square bar as scrolling tooltips (ScrollText)
	for type in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = C_TRACK
		var grab := StyleBoxFlat.new()
		grab.bg_color = C_GRAB
		var grab_hi := StyleBoxFlat.new()
		grab_hi.bg_color = C_ACCENT
		t.set_stylebox("scroll", type, track)
		t.set_stylebox("scroll_focus", type, track)
		t.set_stylebox("grabber", type, grab)
		t.set_stylebox("grabber_highlight", type, grab_hi)
		t.set_stylebox("grabber_pressed", type, grab_hi)
		for icon in ["increment", "increment_highlight", "increment_pressed", "decrement", "decrement_highlight", "decrement_pressed"]:
			t.set_icon(icon, type, ImageTexture.new())
	t.set_constant("scrollbar_h_separation", "ScrollContainer", 2)
	t.set_constant("scrollbar_v_separation", "ScrollContainer", 2)
	return t


## A flat square box with a 1 px border (a clear border colour draws none).
static func box(bg: Color, border: Color, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1 if border.a > 0.0 else 0)
	s.set_content_margin_all(margin)
	s.anti_aliasing = false
	return s


## An 18x10 switch: track with a square knob at the left (off) or right (on).
static func switch_tex(on: bool, dim: bool) -> ImageTexture:
	var w := 18
	var h := 10
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(C_ACCENT if on else C_BORDER)
	img.fill_rect(Rect2i(1, 1, w - 2, h - 2), C_ON if on else C_BG)
	img.fill_rect(Rect2i(w - 9 if on else 1, 1, 8, h - 2), C_KNOB_ON if on else C_KNOB_OFF)
	if dim:
		for y in h:
			for x in w:
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(c.r, c.g, c.b, c.a * 0.45))
	return ImageTexture.create_from_image(img)


## A 4x10 slider handle with a dark edge.
static func grabber_tex(col: Color) -> ImageTexture:
	var img := Image.create(4, 10, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.05, 0.04, 0.08))
	img.fill_rect(Rect2i(1, 1, 2, 8), col)
	return ImageTexture.create_from_image(img)
