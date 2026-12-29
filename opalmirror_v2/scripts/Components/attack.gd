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
## Combo step landed on the beat: the string's running multiplier (shown on the damage number). 0 = not timed.
var beat: float = 0.0
## That step's one-hit bonus on top (finisher, dodge counter), shown apart as "+N%". 1 = none.
var beat_bonus: float = 1.0
## A melee hit that leaves a slash mark (HitSlash): the enemy skips its white hit flash.
var slashed: bool = false
## A status's damage tick: no white hit flash (it said "hit", twice a second; the status shows on the body, EnemyLooks).
var status_tick: bool = false
## The ground or an abyss, not a hit: it doesn't cost the opal chest (Player.on_damage).
var fall: bool = false
## A raised shield took it without breaking: the rest that comes through doesn't end the combo (Player.on_damage).
var blocked: bool = false
## Set by a Geodeback shell plate that took the hit (PlateShell.absorb): how hard it was (0 = it didn't).
var stone: float = 0.0

func _init(p_damage: float = 25.0, p_attacker: Node3D = null, p_knockback: float = 0.0) -> void:
	damage = p_damage
	attacker = p_attacker
	knockback = p_knockback
