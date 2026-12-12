extends State
class_name EnemyAbility
## Base class for attacks. Put one node per attack under the enemy's StateMachine.
## EnemyChase / EnemyKite call Enemy.pick_ability(), which chooses randomly
## (by weight) among abilities that are off cooldown and in range.

@export var min_range: float = 0.0
@export var max_range: float = 2.0
@export var cooldown: float = 3.0
@export var weight: float = 1.0
@export var needs_sight: bool = true
## Damage = enemy.attack_damage * damage_mult
@export var damage_mult: float = 1.0
## Telegraph time before the attack lands.
@export var windup: float = 0.6
## Movement that gets you out of this attack: "dash", "jump", "slide". Doing one of these just
## before it lands (MeleeCombo.DODGE_TIME) avoids the hit and primes a counter. Any other move
## doesn't help, and a dash's invulnerability doesn't cover attacks that don't list "dash".
## Each ability sets its own in _init(); a scene can override it.
@export var dodged_by: Array[String] = []
## A combo breaker: landing it ends the player's string (from floor Enemy.BREAKER_FLOOR). Give it its
## own tell and a wind-up of at least WIND_HEAVY.
@export var breaker: bool = false
## State to return to afterwards.
@export var return_state: String = "EnemyChase"

var _cd := 0.0

func _process(delta: float) -> void:
	if _cd > 0.0:
		_cd -= delta

func usable(dist: float, sees: bool) -> bool:
	return _cd <= 0.0 and dist >= min_range and dist <= max_range and (sees or not needs_sight)

## Call when the attack is over.
func finish() -> void:
	_cd = cooldown
	enemy.attack_timer = enemy.attack_gap
	enemy.unstoppable = false
	enemy.damage_taken_mult = 1.0
	enemy.calm()
	emit_signal("Transitioned", self, return_state)

func exit():
	enemy.strike_in = 99.0                   # nothing incoming any more (see Enemy.strike_in)
	enemy.winding = 0.0
	# safety: if something interrupts us, never leave the enemy stuck in a special mode
	enemy.unstoppable = false
	enemy.damage_taken_mult = 1.0
