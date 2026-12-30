extends CanvasLayer
class_name HoverTip
## Floating detail popup that follows the mouse.
## show_for(control, bbcode) - shows while the mouse stays over `control`,
## hides itself as soon as the mouse leaves it (no exit wiring needed).

const WIDTH := 150.0
const OFFSET := Vector2(10, 10)
const PICTURE := 38.0            # an item's picture beside its text
const C_EDGE := Color(0.78, 0.51, 0.2)

var _panel: PanelContainer
var _text: RichTextLabel
var _owner: Control
var _style: StyleBoxFlat
var _pic: TextureRect
var _left := -1.0                # where it stands across the screen, when it mustn't cover something (-1: beside the mouse)


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.075, 0.052, 0.044, 0.97)
	_style.border_color = C_EDGE
	_style.border_width_top = 1
	_style.set_content_margin_all(5)
	_style.shadow_color = Color(0, 0, 0, 0.6)
	_style.shadow_size = 5
	_panel.add_theme_stylebox_override("panel", _style)
	add_child(_panel)
	_panel.draw.connect(func(): _panel.draw_rect(Rect2(Vector2.ONE * 0.2, _panel.size - Vector2.ONE * 0.4), Color(C_EDGE, 0.35), false, 0.4))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(row)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(WIDTH, 0)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_size_override("normal_font_size", Game.FONT_SMALL)
	_text.add_theme_font_size_override("bold_font_size", Game.FONT_SMALL)
	_text.add_theme_color_override("default_color", Color(0.93, 0.9, 0.84))
	row.add_child(_text)
	_pic = TextureRect.new()
	_pic.custom_minimum_size = Vector2.ONE * PICTURE
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_pic)
	_panel.visible = false


func show_for(owner_control: Control, bbcode: String, accent: Color = C_EDGE, picture: Texture2D = null, left := -1.0) -> void:
	_owner = owner_control
	_left = left
	_text.text = bbcode
	_pic.texture = picture
	_pic.visible = picture != null
	_style.border_color = accent
	_panel.visible = true
	_panel.reset_size()
	_place()


func visible_for(c: Control) -> bool:
	return _panel.visible and _owner == c


func hide_tip() -> void:
	_owner = null
	_panel.visible = false


func _process(_delta: float) -> void:
	if not _panel.visible:
		return
	if _owner == null or not is_instance_valid(_owner) or not _owner.is_visible_in_tree() \
			or not _owner.get_global_rect().has_point(_owner.get_global_mouse_position()) \
			or _owner.get_viewport().gui_is_dragging():
		hide_tip()
		return
	_panel.reset_size()
	_place()


## Bottom-right of the cursor, flipped to stay on screen.
func _place() -> void:
	var screen := get_viewport().get_visible_rect().size
	var mouse := get_viewport().get_mouse_position()
	var sz := _panel.size
	var pos := mouse + OFFSET
	if pos.x + sz.x > screen.x - 2:
		pos.x = mouse.x - OFFSET.x - sz.x
	if _left >= 0.0:
		pos.x = _left
	if pos.y + sz.y > screen.y - 2:
		pos.y = mouse.y - OFFSET.y - sz.y
	_panel.position = Vector2(clampf(pos.x, 2, maxf(2, screen.x - sz.x - 2)), clampf(pos.y, 2, maxf(2, screen.y - sz.y - 2)))
