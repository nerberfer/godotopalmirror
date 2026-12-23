extends Area3D
## Generic enemy projectile: straight bolts, lobbed crystals (gravity), homing seekers
## (homing > 0) and exploding orbs (explode_radius > 0). Collision mask: world + player.

@export var frames: int = 1
@export var fps: float = 10.0
## Seekers can be knocked out of the air by the player's swing.
@export var strikeable: bool = false

## The burst it leaves where it ends.
@export var burst_color := Color(1.0, 0.75, 0.9)

var velocity := Vector3.ZERO
var damage := 8.0
var shooter: Node3D = null
var fall_accel := 0.0  # (named so it doesn't clash with Area3D.gravity)
var homing := 0.0
var explode_radius := 0.0
var _life := 4.0
var _t := 0.0
var _done := false
var _reflected := false        # sent back by the player's Mirror emblem: now it hurts enemies
var _reflector: Node3D = null
var knock := 4.0               # knockback on the player (vault turrets push harder)
## Moves that dodge it (Enemy.strike_player): dashing or sliding through a bolt or crystal avoids
## it and primes a counter; it flies on past. Exploding orbs: dash only.
var dodged_by: Array = ["dash", "slide"]
## A well-timed dodge that gets out of its way counts too: when it passes within EVADE_SHOT of you
## (closest approach), a listed move just before primes the counter (EnemyAbility.evade's rule).
const EVADE_SHOT := 2.0
## The Sentries' eyeball: contact always hurts, a dash or slide out of its lane counters.
@export var check_lane := false
## With check_lane: rad/s it turns after you (a little ahead of your walk) until LOCK_TIME before it reaches you. It holds
## its line while a dash or slide you just made can still count, so a late sidestep works and an early one is followed.
@export var turn := 0.0
const LOCK_TIME := 0.12            # (as SandWave's: you can't walk clear in it)
const LEAD := 0.5                  # share of your walk to its arrival that it aims ahead of you
var eye := ""                      # which of the Unblinking Sentry's eyes let it go ("Eye1"), as SandArc's
var _seen := Vector3.INF           # where you were last frame, and how fast you're going (smoothed)
var _walk := Vector3.ZERO
var _gone_by := false              # it is past you: no turning back
var _closest := 99.0
var _evaded := false
var _from_enemy := false
var source_name := ""              # read by HealthComponent.describe_attacker
## It hit the level (not you): where, and how it was flying.
signal landed(at: Vector3, vel: Vector3)
## How it met the player, once: "hit", "dodge" (a counter earned), "block" (a perfect block) or "mirror".
signal judged(result: String)

@onready var sprite: BillboardSprite = $Sprite

func launch(vel: Vector3, dmg: float, from: Node3D, grav: float = 0.0, home: float = 0.0,
		explode: float = 0.0, life: float = 4.0) -> void:
	velocity = vel
	damage = dmg
	shooter = from
	_from_enemy = from is Enemy        # read once: the shooter may die (and be freed) mid-flight
	if _from_enemy:
		source_name = (from as Enemy).display_name   # the death screen still names it after it dies
	fall_accel = grav
	homing = home
	explode_radius = explode
	_life = life
	if explode > 0.0:
		dodged_by = ["dash"]

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	add_to_group("EnemyShot")


## Seconds until it reaches `p` at its current speed (99 if it's heading away or spent).
## MeleeCombo._threat_soon reads it, so a dodge move mid-string doesn't end the combo early.
func eta(p: Node3D) -> float:
	if _done or _reflected:
		return 99.0
	var to := p.global_position - global_position
	var closing := velocity.dot(to.normalized())
	if closing <= 0.5:
		return 99.0
	return to.length() / closing
	if strikeable:
		add_to_group("Strikeable")

func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	_life -= delta
	RuinFog.stir(global_position, velocity, 0.5, 8.0)      # (cuts a lane through the ground fog)
	if frames > 1:
		sprite.frame = int(_t * fps) % frames
	velocity.y -= fall_accel * delta
	if homing > 0.0 and not _reflected:
		var p := get_tree().get_first_node_in_group("Player") as Player
		if p and p.alive:
			var want := (p.global_position + Vector3.UP * 0.4 - global_position).normalized()
			var spd := velocity.length()
			velocity = velocity.normalized().slerp(want, clampf(homing * delta, 0.0, 1.0)) * spd
			if explode_radius > 0.0 and global_position.distance_to(p.global_position) < explode_radius * 0.55:
				if not p.try_reflect(self):
					_explode()
				return
	if turn > 0.0 and not _reflected and not _gone_by:
		_steer(delta)
	global_position += velocity * delta
	if not _evaded and not _reflected and _from_enemy:
		var pl := get_tree().get_first_node_in_group("Player") as Player
		if pl and pl.alive and check_lane:
			_check_lane_exit(pl, delta)
		elif pl and pl.alive:
			var dd := global_position.distance_to(pl.global_position)
			if dd > _closest + 0.05 and _closest < EVADE_SHOT:
				_evaded = true                   # it's past you: a dodge just before counts
				if pl.melee.try_dodge(dodged_by):
					judged.emit("dodge")
			_closest = minf(_closest, dd)
	if _life <= 0.0:
		if explode_radius > 0.0:
			_explode()
		else:
			_vanish()

func _steer(delta: float) -> void:
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null or not p.alive:
		return
	var pos := p.global_position
	if _seen != Vector3.INF:
		var v := (pos - _seen) / delta
		_walk = _walk.lerp(Vector3(v.x, 0.0, v.z), clampf(delta * 12.0, 0.0, 1.0))
	_seen = pos
	var speed := velocity.length()
	var dir := velocity / speed
	var to := pos - global_position
	var along := to.dot(dir)
	if along <= 0.0:
		_gone_by = true
		return
	if along / speed <= LOCK_TIME or p.melee.can_evade():
		return
	to += _walk.limit_length(7.0) * (to.length() / speed) * LEAD
	var off := dir.angle_to(to)
	if off > 0.001:
		velocity = dir.slerp(to.normalized(), minf(turn * delta / off, 1.0)) * speed


## Test the old position when the shot crosses it. Moving along the lane is not an exit.
func _check_lane_exit(p: Player, delta: float) -> void:
	if not p.melee.can_evade():
		return
	var dir := velocity.normalized()
	var start := p.melee.move_origin
	var passed := (global_position - start).dot(dir)
	if passed < 0.0 or passed > velocity.length() * delta:
		return
	var radius := (get_node("CollisionShape3D").shape as SphereShape3D).radius
	radius += (p.get_node("CollisionShape3D").shape as CapsuleShape3D).radius
	var side := dir.cross(Vector3.UP).normalized()
	if (global_position - dir * passed).distance_to(start) <= radius and absf((p.global_position - global_position).dot(side)) > radius:
		_evaded = p.melee.try_evade()
		if _evaded:
			judged.emit("dodge")

func _on_body_entered(body: Node3D) -> void:
	if _done:
		return
	if _reflected:
		if body is Player:
			return
		if explode_radius > 0.0:
			_explode()
			return
		if body is Enemy:
			(body as Enemy).take_hit(Attack.new(damage, _reflector, 4.0))
		elif body.has_method("reflected_hit"):
			body.call("reflected_hit")       # a vault turret hit by its own bolt
		_vanish()
		return
	if body is Enemy:
		return
	if body is Player and (body as Player).try_reflect(self):
		judged.emit("mirror")
		return
	if explode_radius > 0.0:
		_explode()
		return
	if body is Player:
		_evaded = true
		if not Enemy.strike_player(body as Player, damage, self, knock, dodged_by):
			judged.emit("dodge")
			return                     # dodged through: it flies on past
		judged.emit("block" if (body as Player).melee.just_blocked() else "hit")
	else:
		landed.emit(global_position, velocity)   # hit the level (the Opalbuster's crystal grows a pillar there)
	_vanish()


## Mirror emblem: fly back at whoever fired it (or straight back), now hitting enemies.
func reflect(by: Node3D, dmg_mult: float) -> void:
	_reflected = true
	_reflector = by
	damage *= dmg_mult
	homing = 0.0
	fall_accel *= 0.3
	_life = 3.0
	var speed := maxf(velocity.length(), 10.0) * 1.25
	var dir := -velocity.normalized()
	if shooter and is_instance_valid(shooter):
		dir = ((shooter.global_position + Vector3.UP * 0.8) - global_position).normalized()
	velocity = dir * speed
	collision_mask = 1 | 4          # world + enemies
	global_position += dir * 0.4
	sprite.modulate = Color(0.6, 1.0, 1.0)
	FX.burst(get_parent(), global_position, Color(0.6, 0.95, 1.0), 12, 3.0)

## Called by the player's swing for strikeable projectiles.
func struck() -> void:
	if _done:
		return
	_done = true
	FX.burst(get_parent(), global_position, Color(0.85, 0.7, 1.0), 14, 3.0)
	queue_free()

func _explode() -> void:
	if _done:
		return
	_done = true
	if _reflected:
		for node in get_tree().get_nodes_in_group("Enemy"):
			var e := node as Enemy
			if e and not e.is_dead and global_position.distance_to(e.global_position) < explode_radius:
				e.take_hit(Attack.new(damage, _reflector, 7.0))
	else:
		var p := get_tree().get_first_node_in_group("Player") as Player
		if p and p.alive and global_position.distance_to(p.global_position) < explode_radius:
			Enemy.strike_player(p, damage, self, 7.0, dodged_by)
	FX.burst(get_parent(), global_position, Color(0.8, 0.45, 1.0), 30, 5.0, 0.22)
	var light := OmniLight3D.new()
	light.light_color = Color(0.8, 0.5, 1.0)
	light.light_energy = 3.0
	light.omni_range = explode_radius * 3.0
	get_parent().add_child(light)
	light.global_position = global_position
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.35)
	tw.tween_callback(light.queue_free)
	queue_free()

func _vanish() -> void:
	_done = true
	FX.burst(get_parent(), global_position, burst_color, 8, 2.0, 0.12)
	queue_free()
