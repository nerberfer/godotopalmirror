class_name ScrollText
## Helpers for fixed-size RichTextLabels whose text can be longer than the box:
## a thin pixel scrollbar (only shown when needed) and mouse-wheel scrolling
## that works from anywhere in the menu, so you can keep hovering an item.

const WHEEL_STEP := 18.0   # pixels per wheel notch (~1.5 lines)


static func setup(r: RichTextLabel) -> void:
	r.scroll_active = true
	r.scroll_following = false
	r.clip_contents = true
	style_bar(r.get_v_scroll_bar())


## The thin pixel scrollbar on its own (for a ScrollContainer).
static func style_bar(bar: ScrollBar) -> void:
	bar.custom_minimum_size.x = 3
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.08, 0.06, 0.05, 0.8)
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(0.48, 0.34, 0.2)
	var grab_hi := StyleBoxFlat.new()
	grab_hi.bg_color = Color(0.94, 0.77, 0.43)
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("scroll_focus", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab_hi)
	bar.add_theme_stylebox_override("grabber_pressed", grab_hi)


## Replace the text and jump back to the top.
static func set_text(r: RichTextLabel, text: String) -> void:
	r.text = text
	r.scroll_to_line(0)
	r.get_v_scroll_bar().value = 0.0


## Scroll `r` if `event` is a wheel notch. Returns true if it was handled.
static func wheel(r: RichTextLabel, event: InputEvent) -> bool:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return false
	var dir := 0.0
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		dir = -1.0
	elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		dir = 1.0
	else:
		return false
	var bar := r.get_v_scroll_bar()
	bar.value = clampf(bar.value + dir * WHEEL_STEP * maxf(mb.factor, 1.0), 0.0, bar.max_value)
	return true
