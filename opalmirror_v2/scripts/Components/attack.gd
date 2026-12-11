extends RefCounted
class_name Attack
## A single hit. Passed to HealthComponent.damage().
## (Was a Node before, which leaked a node every time one was created.)

var damage: float = 25.0
var attacker: Node3D = null
var knockback: float = 0.0
var crit: bool = false
## Direction the blade was moving (melee). Adds a sideways shove to the knockback. Zero = straight away.
var push_dir: Vector3 = Vector3.ZERO
## Combo step landed on the beat: its timing multiplier (shown on the damage number). 0 = not timed.
var beat: float = 0.0

func _init(p_damage: float = 25.0, p_attacker: Node3D = null, p_knockback: float = 0.0) -> void:
	damage = p_damage
	attacker = p_attacker
	knockback = p_knockback
