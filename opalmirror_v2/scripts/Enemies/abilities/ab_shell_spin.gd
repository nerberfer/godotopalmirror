extends EnemyAbility
class_name AbShellSpin
## GEODEBACK - Shell Spin. Pulls into its shell and rolls at you, steering toward
## you and ricocheting off walls. Hitting the shell barely hurts it; dodge until it
## stops, then punish.
## The boss's roll (then_state) also takes back some of the stones knocked off its shell as it passes them
## (PlateShell.collect_step).

@export var spin_speed: float = 8.0
@export var spin_time: float = 2.8
@export var turn_rate: float = 1.4       # radians/sec it can steer toward you
@export var hit_cooldown: float = 0.7
## The Geodeback boss: when it stops rolling it stays in its shell and this state takes over (AbShellPhase).
@export var then_state: String = ""

enum Phase { WITHDRAW, SPIN, EMERGE }
var _phase := Phase.WITHDRAW
var _t := 0.0
var _dir := Vector3.ZERO
var _hit_cd := 0.0


func _init() -> void:
	dodged_by = ["jump"]

func enter():
	_phase = Phase.WITHDRAW
	_t = windup
	enemy.stop()
	enemy.play_attack_anim("withdraw", windup, 2)
	enemy.telegraph(windup)
	if then_state != "":
		Sfx.play_at("whoosh_heavy", enemy.global_position + Vector3.UP * 0.6, 0.0, 0.5)   # (the boss's wind-up cue)

## Tipped over as it rolls.
func hook_open() -> bool:
	return _phase == Phase.SPIN

func process(delta: float):
	_t -= delta
	_hit_cd -= delta
	match _phase:
		Phase.WITHDRAW:
			if _t <= 0.0:
				_phase = Phase.SPIN
				_t = spin_time
				_dir = enemy.direction_to_player()
				enemy.unstoppable = true
				enemy.damage_taken_mult = 0.25
				enemy.play_anim("spin", 1.0, true)
				if enemy.plate_shell and enemy.plate_shell.rubble:
					enemy.plate_shell.collect_start()
		Phase.SPIN:
			if enemy.plate_shell and enemy.plate_shell.rubble:
				enemy.plate_shell.collect_step(1.0 - _t / spin_time)
			if enemy.player_alive():
				enemy.strike_in = maxf(enemy.distance_to_player() - enemy.body_radius - 0.9, 0.0) / spin_speed
			if _hit_cd <= 0.0 and enemy.player_alive() and enemy.distance_to_player() < enemy.body_radius + 0.9:
				_hit_cd = hit_cooldown
				enemy.hit_player(damage_mult, 11.0)
				enemy.player.add_shake(0.6)
			if _t <= 0.0 and then_state != "":
				enemy.unstoppable = false
				enemy.damage_taken_mult = 1.0
				_cd = cooldown
				emit_signal("Transitioned", self, then_state)
				return
			if _t <= 0.0:
				_phase = Phase.EMERGE
				_t = 0.6
				enemy.unstoppable = false
				enemy.damage_taken_mult = 1.3    # dizzy for a moment: punish window
				enemy.play_anim("emerge", 1.0, true)
				enemy.calm(0.2)
		Phase.EMERGE:
			if _t <= 0.0:
				finish()

func physics_process(delta: float):
	if _phase != Phase.SPIN:
		enemy.stop()
		return
	# steer toward the player a little each frame
	if enemy.player_alive():
		var want := enemy.direction_to_player()
		var ang := _dir.signed_angle_to(want, Vector3.UP)
		_dir = _dir.rotated(Vector3.UP, clampf(ang, -turn_rate * delta, turn_rate * delta))
	_smash()
	# ricochet
	var n := enemy.wall_hit_normal()
	if n != Vector3.ZERO and _dir.dot(n) < 0.0:
		n.y = 0.0
		_dir = _dir.bounce(n.normalized()).normalized()
		FX.debris(enemy.get_parent(), enemy.global_position + Vector3.UP * 0.6 - n * enemy.body_radius, PlateShell.STONE, 10, 3.0)
	enemy.move(_dir, spin_speed)


## Columns out in the fight and the Opalbuster's crystals don't turn it: it rolls them down (Drayton, Dec 31 2026, from a list of enemy
## ideas for the hook). What it breaks is stone you could have swung round, and nobody is hurt by it.
func _smash() -> void:
	for node: Node3D in get_tree().get_nodes_in_group("FightColumn") + get_tree().get_nodes_in_group("CrystalPillar"):
		var to := node.global_position - enemy.global_position
		if absf(to.y) > 2.5:
			continue
		to.y = 0.0
		var r: float = node.radius if node.is_in_group("FightColumn") else CrystalPillar.RADIUS
		if to.length() > enemy.body_radius + r + 0.35 or to.dot(_dir) < 0.0:
			continue
		if node is CrystalPillar:
			node.shatter()
		else:
			node.smash(_dir)
		if enemy.player_alive() and enemy.distance_to_player() < 14.0:
			enemy.player.add_shake(0.4)
