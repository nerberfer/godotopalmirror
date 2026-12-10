extends Node3D
class_name Merchant
## A travelling merchant who sets up on some floors (every 2-3 floors). Walk up to
## them and press Interact (E) to trade coins for parts, potions and services. Their stock is rolled once,
## so what you buy stays sold; press E again to reopen.

const SPRITE := preload("res://assets/sprites/merchant.png")
const TALK_RANGE := 3.2       # was 1.8: too close (KAN-8)

var offers: Array = []
var _area: Area3D
var _inside := false


func _ready() -> void:
	offers = Game.roll_shop()
	var spr := Sprite3D.new()
	spr.texture = SPRITE
	spr.pixel_size = 0.05       # 48 px tall: about 2.4 m, a head taller than you
	spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	spr.shaded = false
	spr.position = Vector3(0, 1.2, 0)
	add_child(spr)
	var tag := Label3D.new()
	tag.text = "MERCHANT"
	tag.font = Game.world_font
	tag.font_size = 32
	tag.pixel_size = 0.01
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color(1.0, 0.85, 0.4)
	tag.outline_size = 6
	tag.position = Vector3(0, 2.75, 0)
	tag.no_depth_test = false
	add_child(tag)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.4)
	light.light_energy = 1.6
	light.omni_range = 5.0
	light.position = Vector3(0.6, 1.6, 0.3)       # the lantern on the staff
	add_child(light)
	_area = Area3D.new()
	_area.collision_layer = 0
	_area.collision_mask = 2
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = TALK_RANGE
	cs.shape = sh
	_area.add_child(cs)
	_area.position = Vector3(0, 0.9, 0)
	add_child(_area)
	_area.body_entered.connect(_on_enter)
	_area.body_exited.connect(_on_exit)


func _on_enter(body: Node3D) -> void:
	if body is Player:
		_inside = true
		get_tree().call_group("HUD", "set_prompt", "%s  Trade" % Game.key_name("interact"))

func _on_exit(body: Node3D) -> void:
	if body is Player:
		_inside = false
		get_tree().call_group("HUD", "set_prompt", "")

## Press Interact (E) next to them to open their wares.
func _process(_delta: float) -> void:
	if _inside and not get_tree().paused and Input.is_action_just_pressed("interact"):
		get_tree().call_group("HUD", "show_shop", offers, Callable())
