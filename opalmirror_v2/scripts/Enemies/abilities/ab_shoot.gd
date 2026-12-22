extends EnemyAbility
class_name AbShoot
## The Sand Sentry's curtain (`curtain`) and plain shots. As shots it has three configurations:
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

## The part of the 3D model it leaves from (the Sand Sentry's top eye); empty: the enemy's middle.
@export var from_part := ""
## Sound as it fires.
@export var fire_sound := ""

## The Sand Sentry's: not a shot but a curtain to dash through (VeilArc), this many degrees to each side.
@export var curtain := 0.0
const CURTAIN := preload("res://scripts/World/veil_arc.gd")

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
	if not enemy.player_alive() or (projectile == null and curtain <= 0.0):
		return
	var from := enemy.center() + enemy.direction_to_player() * 0.5
	if from_part != "" and enemy.model:
		from = enemy.model.part_point(from_part, enemy.center()) + enemy.direction_to_player() * 0.25
	if fire_sound != "":
		Sfx.play_at(fire_sound, from)
	if curtain > 0.0:
		var arc := CURTAIN.new()
		arc.half_angle = deg_to_rad(curtain)
		arc.speed = speed
		arc.reach = max_range
		arc.eye = from_part
		enemy.get_parent().add_child(arc)
		arc.launch(enemy, damage_mult, dodged_by)
		DashVeil.spare_dash(enemy.player)
		return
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
