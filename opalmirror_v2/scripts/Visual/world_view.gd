extends SubViewportContainer
## Holds the 3D world's viewport. The HUD is laid out at 480x270 (scaled up to the window);
## the world renders RENDER_SCALE times finer than that (2 = 960x540) and is drawn back
## down to the same on-screen size, so the HUD layout is unaffected.
##
## Anything in the world viewport that works in screen pixels (the on-screen weapon in
## viewmodel.gd) scales itself by the same factor, so its poses stay in 480x270 units.

const RENDER_SCALE := 2


func _ready() -> void:
	stretch = true
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var logical := get_viewport().get_visible_rect().size     # HUD-space size (480x270, wider with aspect expand)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	# grow from the top-left corner: Godot 4.5+ otherwise grows the box out from its centre
	# when it's resized, which pushed the world into the top-left quarter of the screen
	grow_horizontal = Control.GROW_DIRECTION_END
	grow_vertical = Control.GROW_DIRECTION_END
	scale = Vector2.ONE / RENDER_SCALE
	size = logical * RENDER_SCALE
	position = Vector2.ZERO
