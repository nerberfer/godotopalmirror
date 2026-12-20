extends EnemyAbility
class_name AbShellPhase
## GEODEBACK BOSS - the shell phase (Drayton, Dec 20 2026: "after certain moves, the turtle should go into its
## shell and become still and invulnerable. the player should then have to break all of it's shell pieces to start
## a high multiplier combo. after each shell piece breaks it could shell spin an send a shockwave to jump over for a
## dodge counter to extend the combo. once the shell is broken the turtle shell could pop up and flip upside down
## revealing an exposed turtle and encouraging the player to unleash a lot of damage. this should be the only way to
## substantially damage the turtle").
## Never picked: the Shell Roll (AbShellSpin.then_state) hands over to it as it stops rolling.
##   STILL   shut in its shell, not turning; the body invulnerable, the plates breakable (PlateShell SHELL). Up to
##           shell_time, the last SHAKE_TIME trembling; then it bursts out (plates grow back, a ring) and goes on.
##   SPIN    a plate broke: it spins in place (the plates clink, PlateShell ARMOUR) and sends a ring along the floor,
##           released so it reaches you about one beat after the breaking hit (MeleeCombo's beat): jump it for a
##           dodge counter, which carries the string on. It stops with an intact plate toward you.
##   FLIP    the last plate broke: it pops up, turns over and lands on its back.
##   FLIPPED legs in the air, belly up: Exposed and open to every hit (PlateShell OPEN) for flip_time.
##   RIGHT   it rolls back over; the plates grow back and a ring goes out as it lands.

const SHOCKWAVE := preload("res://scripts/World/shockwave.gd")

## How long it stays shut before bursting out by itself (STILL only; spins don't count).
@export var shell_time := 25.0
## The burst window on its back.
@export var flip_time := 6.0
@export var ring_speed := 9.0
@export var ring_range := 11.0
## Ring damage, x attack_damage.
@export var ring_mult := 0.9

const SHAKE_TIME := 3.0
const SPIN_MIN := 0.35            # s from the break to the ring at the least...
const SPIN_MAX := 1.1             # ...and at the most
const SPIN_AFTER := 0.3           # s it keeps spinning after the ring leaves
const FLIP_LAND := 0.78           # the flip clip lands on its back here (geodeback_rig.flip)
const FLIP_LEN := 1.3
const RIGHT_LAND := 0.98          # the right clip lands on its feet here
const RIGHT_LEN := 1.3
const BURST_LEN := 0.6            # bursting out at the end of shell_time (the emerge clip)

enum Phase { STILL, SPIN, FLIP, FLIPPED, RIGHT, BURST }
var phase := Phase.STILL
var _t := 0.0
var _shut := 0.0                  # STILL time used so far
var _ring_at := 0.0               # SPIN: when the ring leaves
var _ring: Node3D = null
var _landed := false
var _death_clip := ""


func _init() -> void:
	dodged_by = ["jump"]
	committed = true


## Never picked by pick_ability: only the Shell Roll hands over to it.
func usable(_dist: float, _sees: bool) -> bool:
	return false


func _shell() -> PlateShell:
	return enemy.plate_shell


func enter():
	enemy.stop()
	_shut = 0.0
	_ring = null
	var ps := _shell()
	if ps and not ps.plate_broken.is_connected(_on_break):
		ps.plate_broken.connect(_on_break)
	if ps:
		if ps.broken_count() > 0:
			ps.regrow()
		ps.mode = PlateShell.Mode.SHELL
		ps.face_plate(maxi(ps.nearest_intact(), 0))
	_lock_facing()
	_still()


func _still() -> void:
	phase = Phase.STILL
	enemy.play_anim("shell", 1.0, true)
	if _shell():
		_shell().mode = PlateShell.Mode.SHELL


## Hold still: the model keeps facing the way it faces now.
func _lock_facing() -> void:
	var d := enemy.direction_to_player() if enemy.player_alive() else enemy.global_basis.z
	d.y = 0.0
	enemy.face_lock = d.normalized() if d.length() > 0.01 else Vector3.FORWARD


func _on_break(_i: int) -> void:
	if enemy.state_machine.current_state != self or phase != Phase.STILL:
		return
	var ps := _shell()
	if ps and ps.broken_count() >= ps.plates:
		_flip()
		return
	# spin, and send the ring so it reaches you about one beat after this hit
	phase = Phase.SPIN
	ps.mode = PlateShell.Mode.ARMOUR
	enemy.play_anim("spin", 1.0, true)
	var beat := 0.9
	var dist := 3.0
	if enemy.player_alive():
		beat = enemy.player.melee._beat_len()
		dist = enemy.distance_to_player()
	var travel := maxf(dist - enemy.body_radius, 0.0) / ring_speed
	_ring_at = clampf(beat - travel, SPIN_MIN, SPIN_MAX)
	_t = 0.0
	enemy.strike_in = _ring_at + travel
	enemy.telegraph(_ring_at)
	Sfx.play_at("whoosh_heavy", enemy.global_position + Vector3.UP * 0.6, 0.0, 0.6)


func _send_ring() -> void:
	var origin := enemy.floor_point()
	var wave := SHOCKWAVE.new()
	enemy.get_parent().add_child(wave)
	wave.setup(origin, ring_speed, ring_range, enemy.attack_damage * ring_mult, enemy)
	wave.speed = ring_speed
	wave.set("_r", enemy.body_radius * 0.8)
	_ring = wave
	FX.dust_ring(enemy.get_parent(), origin, enemy.body_radius + 0.4)
	Sfx.play_at("golem_stomp", origin + Vector3.UP * 0.5, 0.0, 1.1)
	if enemy.player_alive() and enemy.distance_to_player() < 16.0:
		enemy.player.add_shake(0.35)


func _flip() -> void:
	phase = Phase.FLIP
	_t = 0.0
	_landed = false
	enemy.strike_in = 99.0
	_shell().mode = PlateShell.Mode.ARMOUR            # (in the air: nothing lands until it is down)
	_shell().face_plate(0)                             # it lands head toward you, belly tipped your way
	_lock_facing()
	enemy.play_anim("flip", 1.0, true)
	var at := enemy.center()
	FX.burst(enemy.get_parent(), at, PlateShell.HEART, 24, 5.0, 0.25)
	Sfx.play_at("crumble_block", at, 5.0, 0.7)


func _right() -> void:
	phase = Phase.RIGHT
	_t = 0.0
	_landed = false
	_shell().mode = PlateShell.Mode.ARMOUR
	enemy.play_anim("right", 1.0, true)
	enemy.close_weak()


func process(delta: float):
	_t += delta
	if _ring and is_instance_valid(_ring) and enemy.player_alive():
		enemy.strike_in = _ring.time_to_contact(enemy.player)    # (a combo waits for the ring: _threat_soon)
	elif phase != Phase.SPIN:
		enemy.strike_in = 99.0
	match phase:
		Phase.STILL:
			_shut += delta
			if _shut >= shell_time:
				_burst()
			elif _shut >= shell_time - SHAKE_TIME and enemy._anim != "shell_shake":
				enemy.play_anim("shell_shake", 1.0, true)
		Phase.SPIN:
			if _ring == null and _t >= _ring_at:
				_send_ring()
				var ps := _shell()
				ps.face_plate(maxi(ps.nearest_intact(), 0))   # it comes to rest with a whole plate toward you
				_lock_facing()
			if _t >= _ring_at + SPIN_AFTER:
				_still()
		Phase.FLIP:
			if not _landed and _t >= FLIP_LAND:
				_landed = true
				_land(1.0)
				_shell().mode = PlateShell.Mode.OPEN
				enemy.expose(flip_time + FLIP_LEN - FLIP_LAND, true)
				var m = enemy.model
				if m:
					_death_clip = String(m.get("death_clip"))
					m.set("death_clip", "die_flipped")     # dying on its back, not standing up first
			if _t >= FLIP_LEN:
				phase = Phase.FLIPPED
				_t = 0.0
				enemy.play_anim("flipped", 1.0, true)
		Phase.FLIPPED:
			if _t >= flip_time:
				_right()
		Phase.RIGHT:
			if not _landed and _t >= RIGHT_LAND:
				_landed = true
				_land(0.8)
				_shell().regrow()
				_send_ring()
				_restore_death()
			if _t >= RIGHT_LEN:
				finish()
		Phase.BURST:
			if _t >= BURST_LEN:
				finish()


## It bursts out of its shell by itself: the plates grow back and a ring goes out.
func _burst() -> void:
	phase = Phase.BURST
	_t = 0.0
	_shell().regrow()
	_shell().mode = PlateShell.Mode.ARMOUR
	enemy.play_anim("emerge", 1.0, true)
	_send_ring()


func _land(k: float) -> void:
	var at := enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), at, 2.4 * k)
	FX.puffs(enemy.get_parent(), at + Vector3.UP * 0.3, Color(0.6, 0.55, 0.64), 10, 2.0, 0.4)
	Sfx.play_at("golem_stomp", at + Vector3.UP * 0.5, 2.0, 0.8)
	if enemy.player_alive() and enemy.distance_to_player() < 16.0:
		enemy.player.add_shake(0.6 * k)


func _restore_death() -> void:
	var m = enemy.model
	if m and _death_clip != "":
		m.set("death_clip", _death_clip)
	_death_clip = ""


func physics_process(_delta: float):
	enemy.stop()


func exit():
	super.exit()
	_restore_death()
	if _shell():
		_shell().mode = PlateShell.Mode.ARMOUR
		if _shell().broken_count() > 0:
			_shell().regrow()
	enemy.close_weak()
