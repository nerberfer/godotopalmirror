extends EnemyAbility
class_name AbShoot
## Sentry bolt and CRYSTAL WISP attacks. One script, three configurations in the wisp scene:
##   Bolt     - single quick bolt
##   PrismFan - a spread of bolts (count 5, spread 50)
##   Seeker   - slow homing orb that explodes near you (homing > 0, explode_radius > 0).
##              You can swat seekers out of the air with your hatchet.

@export var projectile: PackedScene
@export var anim: String = "charge_bolt"
@export var count: int = 1
@export var spread_deg: float = 0.0
## Offset from player origin. Sentry aims through the low capsule too.
@export var aim_offset := 0.5
@export var speed: float = 7.0
@export var homing: float = 0.0
@export var explode_radius: float = 0.0
@export var lifetime: float = 4.0
## Wind-up sound (the Sand Sentry's bolt: sentry_bolt_charge, as long as its wind-up).
@export var cue: AudioStream

var _t := 0.0
var _fired := false

func enter():
	_t = windup
	_fired = false
	enemy.stop()
	enemy.play_attack_anim(anim, windup)          # its release lands as the shot leaves
	enemy.telegraph(windup)
	play_cue(cue)

func process(delta: float):
	_t -= delta
	if not _fired and _t <= 0.0:
		_fired = true
		enemy.lunge(0.2)
		_fire()
	if _fired and _t <= -0.35:
		finish()

func physics_process(_delta: float):
	enemy.stop()

func _fire() -> void:
	if not enemy.player_alive() or projectile == null:
		return
	var from := enemy.center() + enemy.direction_to_player() * 0.5
	var aim: Vector3 = (enemy.player.global_position + Vector3.UP * aim_offset - from).normalized()
	for i in count:
		var a := 0.0
		if count > 1:
			a = deg_to_rad(-spread_deg * 0.5 + spread_deg * float(i) / float(count - 1))
		var dir := aim.rotated(Vector3.UP, a)
		var b = projectile.instantiate()
		enemy.get_parent().add_child(b)
		b.global_position = from
		if not dodged_by.is_empty():
			b.dodged_by = dodged_by.duplicate()
		b.launch(dir * speed, enemy.attack_damage * damage_mult, enemy, 0.0, homing, explode_radius, lifetime)
