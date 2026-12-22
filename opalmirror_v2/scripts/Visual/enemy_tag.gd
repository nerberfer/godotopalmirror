class_name EnemyTag
extends ReadableLabel
## A row of words over an enemy's head, each in its own colour: an elite's trait names, or its statuses' stack counts
## ("Poison 4"). No icons (Drayton, Dec 21 2026: "i don't love the symbols"). `set_parts`: [[text, colour], ...].

var _parts: Array = []


func set_parts(p: Array) -> void:
	if p == _parts:
		return
	_parts = p
	if _label:
		_fill()


func _make() -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	return box


func _ready() -> void:
	super()
	if _label:
		_fill()


func _fill() -> void:
	for c in _label.get_children():
		_label.remove_child(c)
		c.queue_free()
	for part in _parts:
		var l := Label.new()
		_style(l)
		l.text = part[0]
		l.add_theme_color_override("font_color", part[1])
		_label.add_child(l)
	_label.reset_size()


func _process(delta: float) -> void:
	if _parts.is_empty():
		if _label:
			_label.visible = false
		return
	super(delta)
