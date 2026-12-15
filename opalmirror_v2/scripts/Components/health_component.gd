extends Node
class_name HealthComponent
## Reusable health. Parent may implement on_damage(attack) and on_death().

signal health_changed(current: float, maximum: float)
signal died

@export var MaxHealth: float = 100.0
## Seconds of invulnerability after taking a hit (0 = none).
@export var invuln_time: float = 0.0

var health: float = 0.0
var dead: bool = false
## Ignore all damage (sandbox god mode).
var god: bool = false
## Incoming damage is multiplied by this (the player's armour).
var damage_mult: float = 1.0
## Optional: called with each incoming attack before it lands (the player's shield).
## Return the (possibly reduced) attack, or null if it was blocked completely.
var block_hook: Callable
## Optional: called with an attack that was ignored because of invulnerability (Close Call).
var dodge_hook: Callable
## Optional: called when a hit would kill; return true to survive it at 1 health (Second Wind).
var death_hook: Callable
var _invuln: float = 0.0
## The player's dash i-frames, kept apart from _invuln so an attack that a dash can't avoid
## ignores only these and never wipes post-hit, Blink, fall or Last Stand protection.
var _dash_invuln: float = 0.0

func _ready() -> void:
	# Set here (not at declaration) so a MaxHealth edited in the Inspector is respected.
	health = MaxHealth

func _process(delta: float) -> void:
	if _invuln > 0.0:
		_invuln -= delta
	if _dash_invuln > 0.0:
		_dash_invuln -= delta

## Brief invulnerability from outside (Blink, fall recovery, Last Stand).
func grant_invuln(seconds: float) -> void:
	_invuln = maxf(_invuln, seconds)

## The dash's i-frames: only attacks that a dash dodges respect them (see damage's ignore_dash).
func grant_dash_invuln(seconds: float) -> void:
	_dash_invuln = maxf(_dash_invuln, seconds)

func is_invulnerable() -> bool:
	return _invuln > 0.0 or _dash_invuln > 0.0

## Drop every kind of invulnerability (tests, forced damage).
func clear_invuln() -> void:
	_invuln = 0.0
	_dash_invuln = 0.0

func set_max(new_max: float, new_health: float = -1.0) -> void:
	MaxHealth = new_max
	health = clampf(new_health if new_health >= 0.0 else health, 0.0, MaxHealth)
	health_changed.emit(health, MaxHealth)

## Who landed the most recent hit, as a name for the death screen (KAN-26).
var last_hit_by := ""

static func describe_attacker(a: Node) -> String:
	if a == null or not is_instance_valid(a):
		return "a fall"
	for key in ["display_name", "source_name"]:
		var v = a.get(key)
		if v is String and v != "":
			return v
	# projectiles, shockwaves and the like: name whoever fired them, if they remember
	for key in ["shooter", "owner_enemy", "source", "attacker"]:
		var o = a.get(key)
		if is_instance_valid(o) and o is Node and o != a:   # validity first: `is` on a freed shooter halts
			var n = o.get("display_name")
			if n is String and n != "":
				return n
	return "something in the dark"


## ignore_dash: the attack goes through dash i-frames (but not any other invulnerability).
func damage(attack: Attack, ignore_dash: bool = false) -> void:
	if dead or god:
		return
	if _invuln > 0.0 or (_dash_invuln > 0.0 and not ignore_dash):
		if dodge_hook.is_valid():
			dodge_hook.call(attack)
		return
	if block_hook.is_valid():
		attack = block_hook.call(attack)
		if attack == null:
			return
	last_hit_by = describe_attacker(attack.attacker)
	health = maxf(health - attack.damage * damage_mult, 0.0)
	_invuln = invuln_time
	if health <= 0.0 and death_hook.is_valid() and death_hook.call():
		health = 1.0
	health_changed.emit(health, MaxHealth)

	var parent := get_parent()
	if parent.has_method("on_damage"):
		parent.on_damage(attack)

	if health <= 0.0:
		dead = true
		died.emit()
		if parent.has_method("on_death"):
			parent.on_death()

## Healing is multiplied by this (the player's healing amplifier).
var heal_mult: float = 1.0
## Optional: called with healing past full health (the Blood Ward legendary).
var overflow_hook: Callable

func heal(amount: float) -> void:
	if dead or amount <= 0.0:
		return
	amount *= heal_mult
	var over := health + amount - MaxHealth
	health = minf(health + amount, MaxHealth)
	health_changed.emit(health, MaxHealth)
	if over > 0.0 and overflow_hook.is_valid():
		overflow_hook.call(over)
