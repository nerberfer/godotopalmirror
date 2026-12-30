extends Area3D
## Floating pickup: "shard" (XP), "coin" (money for merchants) or "potion" (heals; a 3D model, the others are sprites).

@export_enum("shard", "coin", "potion") var kind: String = "shard"
@export var heal_amount: float = 30.0
@export var magnet_range: float = 3.0
const POTION_MAGNET_MULT := 1.8
@export var frames: int = 1
@export var fps: float = 6.0

## Dropped pickups pop up and fall to the floor; placed ones just hover.
var pop := true

var _t := 0.0
var _vel := Vector3.ZERO
var _falling := false
var _collected := false

const WareModel := preload("res://scripts/World/ware_model.gd")
const SPIN := 1.1              # rad/s

@onready var sprite: Node3D = get_node_or_null("Sprite3D")

func _ready() -> void:
	if kind == "shard" and not Game.tree_rules:            # what lies about for XP is coins without levels
		kind = "coin"
		(sprite as Sprite3D).texture = preload("res://assets/sprites/coin.png")
	body_entered.connect(_on_body_entered)
	_t = randf() * TAU
	if sprite is Sprite3D:                             # (it bobs: with a shadow, every light on it would draw all of its own again each frame)
		(sprite as Sprite3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind == "potion":
		sprite = WareModel.loose("potion", "")
		add_child(sprite)
	if pop:
		_falling = true
		_vel = Vector3(randf_range(-1, 1), 2.5, randf_range(-1, 1))

func _physics_process(delta: float) -> void:
	_t += delta
	if frames > 1:
		(sprite as Sprite3D).frame = int(_t * fps) % frames
	if kind == "potion":
		sprite.rotation.y = _t * SPIN
	if _falling:
		_vel.y -= 9.8 * delta
		var next := global_position + _vel * delta
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3, next + Vector3.DOWN * 0.35, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and _vel.y < 0.0:
			global_position = hit.position + Vector3.UP * 0.35
			_falling = false
		else:
			global_position = next
	else:
		sprite.position.y = sin(_t * 3.0) * 0.06
	# shards and coins drift toward a nearby player
	# healing doses too (KAN-13), from farther and faster, but only while the flask has room
	var pulls := kind == "shard" or kind == "coin" or (kind == "potion" and Game.potions < Game.max_potions())
	if pulls:
		var p := get_tree().get_first_node_in_group("Player") as Node3D
		if p:
			var rng := magnet_range * (POTION_MAGNET_MULT if kind == "potion" else 1.0)
			var d := p.global_position - global_position
			if d.length() < rng:
				global_position += d.normalized() * delta * (rng + 3.0 - d.length()) * (1.5 if kind == "potion" else 1.0)

func _on_body_entered(body: Node3D) -> void:
	if _collected or not (body is Player):
		return
	if kind == "potion":
		if not Game.add_potion():
			return   # flask full: leave it for later
		Sfx.play("potion_refill")
		get_tree().call_group("HUD", "show_pickup", "+ Healing dose", Color(1.0, 0.5, 0.5))
	elif kind == "coin":
		Game.add_coins(1)
		Sfx.play("coin")
	else:
		Game.add_xp(Game.SHARD_XP)
		Sfx.play("shard")
	_collected = true
	set_deferred("monitoring", false)
	var tw := create_tween()
	if kind == "potion":
		tw.tween_property(sprite, "scale", Vector3.ONE * 1.25, 0.06)
		tw.tween_property(sprite, "scale", Vector3.ONE * 0.01, 0.1)
	else:
		tw.tween_property(sprite, "scale", Vector3.ONE * 1.6, 0.1)
		tw.parallel().tween_property(sprite, "modulate:a", 0.0, 0.15)
	tw.tween_callback(queue_free)
