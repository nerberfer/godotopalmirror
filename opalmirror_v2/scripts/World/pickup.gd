extends Area3D
## Floating pickup: "shard" (XP), "coin" (money for merchants) or "potion" (heals).
## Coins and potions are 3D models, the shard is a sprite.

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
var _bounces := 0
var _lift := 0.0               # m a coin still has to rise from the floor to where it hovers

const WareModel := preload("res://scripts/World/ware_model.gd")
const CoinModel := preload("res://scripts/World/coin_model.gd")
const SPIN := 1.1              # rad/s
const COIN_SPIN := 2.6
const COIN_LEAN := 0.16        # rad: a coin leans a little as it turns
const COIN_REST := 0.15        # m above the floor where a dropped coin bounces, then it lifts to HOVER
const COIN_BOUNCES := 2
const HOVER := 0.35
const C_COIN := Color(1.0, 0.82, 0.4)
## A pile of coins: each clink waits its turn (up to CLINK_LATE behind), a hair higher the longer the run of them goes on.
const CLINK_GAP := 0.06        # s
const CLINK_LATE := 0.4
const CLINK_RUN := 0.6         # s without a coin ends the run
const CLINK_STEP := 0.022
const CLINK_TOP := 12

static var _clink_at := 0.0    # when the last clink plays (s)
static var _clinks := 0
static var _drop_at := 0.0     # ...and a dropped coin's last knock

@onready var sprite: Node3D = get_node_or_null("Sprite3D")

func _ready() -> void:
	if kind == "shard" and not Game.tree_rules:            # what lies about for XP is coins without levels
		kind = "coin"
		frames = 1
		sprite.free()
		sprite = null
	body_entered.connect(_on_body_entered)
	_t = randf() * TAU
	if sprite is Sprite3D:                             # (it bobs: with a shadow, every light on it would draw all of its own again each frame)
		(sprite as Sprite3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind == "potion":
		sprite = WareModel.loose("potion", "")
		add_child(sprite)
	elif kind == "coin":
		sprite = CoinModel.build()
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
	elif kind == "coin" and not _collected:
		sprite.rotation = Vector3(_t * 9.0 if _falling else lerp_angle(sprite.rotation.x, 0.0, minf(delta * 8.0, 1.0)), _t * COIN_SPIN, COIN_LEAN)
	if _falling:
		_vel.y -= 9.8 * delta
		var next := global_position + _vel * delta
		var rest := COIN_REST if kind == "coin" else HOVER
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3, next + Vector3.DOWN * rest, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and _vel.y < 0.0:
			global_position = hit.position + Vector3.UP * rest
			if kind == "coin":
				_knock(-_vel.y)
				_bounces += 1
			if kind == "coin" and _bounces <= COIN_BOUNCES:
				_vel = Vector3(_vel.x * 0.6, -_vel.y * 0.45, _vel.z * 0.6)
			else:
				_falling = false
				_lift = HOVER - rest
		else:
			global_position = next
	else:
		if _lift > 0.0:
			var up := minf(_lift, delta * 0.7)
			_lift -= up
			global_position.y += up
		if not _collected:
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
		_clink()
	else:
		Game.add_xp(Game.SHARD_XP)
		Sfx.play("shard")
	_collected = true
	set_deferred("monitoring", false)
	var tw := create_tween()
	if kind == "coin":
		_pocket(tw)
	elif kind == "potion":
		tw.tween_property(sprite, "scale", Vector3.ONE * 1.25, 0.06)
		tw.tween_property(sprite, "scale", Vector3.ONE * 0.01, 0.1)
	else:
		tw.tween_property(sprite, "scale", Vector3.ONE * 1.6, 0.1)
		tw.parallel().tween_property(sprite, "modulate:a", 0.0, 0.15)
	tw.tween_callback(queue_free)


## The coin drops out of view into your purse, leaving a few sparks.
func _pocket(tw: Tween) -> void:
	set_physics_process(false)
	FX.burst(get_parent(), global_position, C_COIN, 5, 1.8, 0.1, -5.0, 0.35)
	var cam := get_viewport().get_camera_3d()
	var from := sprite.global_position
	tw.tween_method(func(k: float) -> void:
		var to := cam.global_transform * Vector3(-0.12, -0.55, -0.45) if is_instance_valid(cam) else from
		sprite.global_position = from.lerp(to, k * k)
		sprite.rotation.y += 0.5
		sprite.scale = Vector3.ONE * lerpf(1.0, 0.35, k), 0.0, 1.0, 0.16)


func _clink() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_clinks = mini(_clinks + 1, CLINK_TOP) if now - _clink_at < CLINK_RUN else 0
	var at := maxf(now, _clink_at + CLINK_GAP)
	if at - now > CLINK_LATE:
		return                        # (a big pile: enough are ringing already)
	_clink_at = at
	var pitch := 1.0 + _clinks * CLINK_STEP
	if at - now < 0.01:
		Sfx.play("coin", 0.0, pitch)
	else:
		Sfx.play_later("coin", at - now, 0.0, pitch)


## A dropped coin hitting the floor at `speed` m/s.
func _knock(speed: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _drop_at < CLINK_GAP or speed < 0.6:
		return
	_drop_at = now
	Sfx.play_at("coin_drop", global_position, linear_to_db(clampf(speed / 4.0, 0.25, 1.0)))
