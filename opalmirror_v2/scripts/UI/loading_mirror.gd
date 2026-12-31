extends SubViewportContainer
## The game's own opal mirror (exit_portal.tscn) alone in the dark, lit from above, for the loading screen and the title screen (Drayton,
## Dec 31 2026, picked "Mirror in the dark" from the mockups in /mnt/project-files/loading/workshop/). `fill`, 0 to 1: how far the light
## has come from the middle of its glass to the rim. Drawn at the world's pixel size.
## No class_name on purpose: its users preload it.

const PIXELS := 2                # as WorldView.RENDER_SCALE
const TALL := 3.3                # m of the picture's height; the mirror with its steps is 3
const MIDDLE := 1.5              # m up the mirror the picture's middle is
const FAR := 8.0
const TURN := 0.22

var fill := 0.0: set = _set_fill
var _mirror: Node3D


## `height`: in the HUD's units (the screen is 270).
func _init(height: float) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	grow_horizontal = Control.GROW_DIRECTION_END
	grow_vertical = Control.GROW_DIRECTION_END
	stretch = true
	scale = Vector2.ONE / PIXELS
	size = Vector2(roundf(height * 0.8), height) * PIXELS
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.6, 0.8)
	env.environment.ambient_light_energy = 0.12
	view.add_child(env)
	var cam := Camera3D.new()
	cam.fov = rad_to_deg(2.0 * atan(TALL * 0.5 / FAR))
	cam.position = Vector3(0.0, MIDDLE, FAR)
	view.add_child(cam)
	_mirror = (load("res://scenes/world/exit_portal.tscn") as PackedScene).instantiate()
	_mirror.rotation.y = TURN
	_mirror.set_process(false)       # (it neither wakes by itself nor lets anyone through)
	view.add_child(_mirror)
	var above := SpotLight3D.new()
	above.light_color = Color(1.0, 0.78, 0.5)
	above.light_energy = 5.0
	above.spot_range = 12.0
	above.transform = Transform3D(Basis(), Vector3(-2.2, 4.0, 3.2)).looking_at(Vector3(0.0, 1.3, 0.0))
	view.add_child(above)


func _ready() -> void:
	_mirror.set_process(false)       # (a node with _process starts it as it enters the tree)
	_set_fill(fill)


func _set_fill(k: float) -> void:
	fill = k
	if is_node_ready():
		_mirror._show_glow(k)
		_mirror.light.light_energy = lerpf(_mirror.LIGHT_ASLEEP, _mirror.LIGHT_AWAKE, k)


## Where its left upper corner goes for its middle to be at `at`.
func centred(at: Vector2) -> Vector2:
	return at - size * scale * 0.5
