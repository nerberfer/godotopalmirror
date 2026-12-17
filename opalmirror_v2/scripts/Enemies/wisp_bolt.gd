extends Area3D
## Slow glowing projectile. Hits the player (layer 2) or breaks on walls (layer 1).

var velocity := Vector3.ZERO
var damage := 8.0
var shooter: Node3D = null
var _life := 4.0

@onready var sprite: Sprite3D = $Sprite3D

func setup(vel: Vector3, dmg: float, from: Node3D) -> void:
	velocity = vel
	damage = dmg
	shooter = from

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	global_position += velocity * delta
	_life -= delta
	RuinFog.stir(global_position, velocity, 0.5, 8.0)      # (cuts a lane through the ground fog)
	sprite.frame = int(Time.get_ticks_msec() / 90) % 2
	if _life <= 0.0:
		queue_free()

func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		(body as Player).health_component.damage(Attack.new(damage, self, 3.0))
	elif body is Enemy:
		return   # pass through other enemies
	queue_free()
