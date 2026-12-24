extends Area3D
## The Opal Mirror: the exit to the next floor. It appears in the room where the floor's last
## enemy died (`Dungeon._full_clear`, `arrive`), asleep until you open the clear chest beside it
## (Drayton, Dec 22 2026). On the old grid floors it stands in the exit room from the start;
## trying it while it sleeps says what it is waiting for. Get close (within ~2 m) and press Interact (E):
## emits `entered` then.
##
## An oval of opal in a stone rim (tools/models/mirror_rig.py). It rises out of the floor, dark; when it wakes the
## opal lights up from the middle out. The chest's screen pauses the game as it wakes the mirror, so that plays
## once you are back.

signal entered

const GLASS := preload("res://shaders/world/opal_glass.gdshader")
const TINT := Color(0.6, 0.9, 1.0)
const DUST := Color(0.62, 0.55, 0.52)
const MIDDLE := Vector3(0.0, 1.62, 0.0)
const DEPTH := 3.0             # how far below the floor it starts
const RISE_TIME := 1.1
const WAKE_TIME := 1.0         # the light's way from the middle of the glass to the rim
const LIGHT_ASLEEP := 0.35
const LIGHT_AWAKE := 1.7
const FLASH := 2.5             # extra light as it reaches the rim
const SOLID_LAYER := 64        # solid to you only, like the chests: enemies, shots and hooks ignore it

var awake := false
var says := "Step through the mirror"
var cracked := false             # the hub's way to the sandbox: broken glass, violet
var waits_for_chest := false     # the floor is cleared: only the chest is left to open
var _t := 0.0
var _inside := false
var _rise := RISE_TIME           # seconds since it appeared
var _wake := -1.0                # seconds since it began to wake; -1 = not yet
var _flash := 0.0
var _glow := -1.0                # 0 asleep .. 1 awake, as last shown
var _glass: ShaderMaterial
var _lit: Array = []             # [material, colour, emission energy] of the opals in the rim and the crystals

@onready var model: Node3D = $Model
@onready var light: OmniLight3D = $OmniLight3D
@onready var solid: StaticBody3D = $Solid


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_dress()
	if cracked:
		_glass.set_shader_parameter("cracks", 1.0)
		light.light_color = Color(0.78, 0.55, 1.0)
	_show_glow(0.0)


## Outline, the opal's shader, and materials of its own for everything that lights up.
func _dress() -> void:
	Outline.apply(model)
	for c in model.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.name == Outline.NODE_NAME:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m == null:
				continue
			if m.resource_name == "glass":
				_glass = ShaderMaterial.new()
				_glass.shader = GLASS
				mi.set_surface_override_material(s, _glass)
			elif m.emission_enabled:
				var own := m.duplicate() as BaseMaterial3D
				_lit.append([own, m.albedo_color, m.emission_energy_multiplier])
				mi.set_surface_override_material(s, own)


func set_awake(v: bool) -> void:
	if v == awake:
		return
	awake = v
	_wake = -1.0
	if _inside:
		_show_prompt()


## Awake from the start, without the show.
func stand_awake() -> void:
	awake = true
	_wake = WAKE_TIME


## Appear, still asleep: it rises out of the floor, facing you.
func arrive() -> void:
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	if p:
		var to := p.global_position - global_position
		if Vector2(to.x, to.z).length() > 0.3:
			rotation.y = atan2(to.x, to.z)
	FX.puffs(get_parent(), global_position + Vector3.UP * 0.2, DUST, 18, 2.5)
	FX.debris(get_parent(), global_position + Vector3.UP * 0.2, DUST, 16, 3.5)
	_rise = 0.0
	model.position.y = -DEPTH


func _process(delta: float) -> void:
	_t += delta
	if _rise < RISE_TIME:
		_rise = minf(_rise + delta, RISE_TIME)
		var k := 1.0 - _rise / RISE_TIME
		model.position.y = -DEPTH * k * k * k
	_flash = move_toward(_flash, 0.0, delta * 2.0)
	if awake and _wake < WAKE_TIME:
		if _wake < 0.0:
			_wake = 0.0
			Sfx.play("mirror_awaken")
			Sfx.stinger("mirror")
		_wake += delta
		if _wake >= WAKE_TIME:
			_flash = 1.0
			FX.burst(get_parent(), global_position + MIDDLE, TINT, 40, 5.0, 0.2)
	_show_glow(clampf(_wake / WAKE_TIME, 0.0, 1.0) if awake else 0.0)
	light.light_energy = lerpf(LIGHT_ASLEEP, LIGHT_AWAKE + sin(_t * 2.5) * 0.2, _glow) + _flash * _flash * FLASH
	if solid.collision_layer == 0:         # solid once you're clear of it, so it never appears round you
		var p := get_tree().get_first_node_in_group("Player") as Node3D
		if p == null or Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length() > 1.5:
			solid.collision_layer = SOLID_LAYER
	# Last: stepping through takes this floor, and the mirror with it, out of the tree on the spot.
	if _inside and not get_tree().paused and Input.is_action_just_pressed("interact"):
		Sfx.play("mirror_enter" if awake else "mirror_slumber")
		entered.emit()


func _show_glow(k: float) -> void:
	if k == _glow:
		return
	_glow = k
	_glass.set_shader_parameter("awake", k)
	var r := smoothstep(0.6, 1.0, k)       # the rim lights last
	for e in _lit:
		e[0].albedo_color = (e[1] as Color) * Color(0.55, 0.55, 0.62).lerp(Color.WHITE, r)
		e[0].emission_energy_multiplier = e[2] * lerpf(0.15, 1.0, r)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		_inside = true
		_show_prompt()


func _on_body_exited(body: Node3D) -> void:
	if body is Player:
		_inside = false
		get_tree().call_group("HUD", "set_prompt", "")


func _show_prompt() -> void:
	var k := Game.key_name("interact")
	get_tree().call_group("HUD", "set_prompt", ("%s  %s" % [k, says]) if awake else (
			("Open the chest to wake the mirror") if waits_for_chest else ("%s  The mirror slumbers" % k)))
