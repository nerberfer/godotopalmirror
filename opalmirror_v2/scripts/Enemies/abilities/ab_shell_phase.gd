extends EnemyAbility
class_name AbShellPhase
## GEODEBACK BOSS - the shell phase (Drayton, Dec 20 2026: "after certain moves, the turtle should go into its
## shell and become still and invulnerable. the player should then have to break all of it's shell pieces to start
## a high multiplier combo. after each shell piece breaks it could shell spin an send a shockwave to jump over for a
## dodge counter to extend the combo. once the shell is broken the turtle shell could pop up and flip upside down
## revealing an exposed turtle and encouraging the player to unleash a lot of damage. this should be the only way to
## substantially damage the turtle").
## Never picked: the Shell Roll (AbShellSpin.then_state) hands over to it as it stops rolling.
##   STILL   shut in its shell, not turning; the plates breakable (PlateShell SHELL), a bare side takes a little
##           (PlateShell.HEART_CHIP). Up to shell_time, the last SHAKE_TIME trembling; then it bursts out and goes on,
##           its broken plates still broken and their stones on the floor. Its next Shell Roll takes some of them
##           back (PlateShell.collect_step; Drayton, Dec 21 2026: a failed cycle "doesn't reset but it does lose
##           some progress"). Only a flip brings the whole shell back.
##   SPIN    a plate broke: it winds up one of three rings (a bag, so all three come before any repeats; Drayton,
##           Dec 20 2026: "more varied attacks in that stage, but they should be more telegraphed so it is easier to
##           maintain the long combo"), each telling its move for the whole wind-up and released so it reaches you
##           a whole number of your beats (RING_BEATS, more for a fast weapon) after the breaking hit (MeleeCombo's beat): a swing on the beat between, then
##           the dodge, which counters and carries the string on. Jump, duck and dash: all three moves, so a string
##           through a shell can come Full Circle.
##             LOW   spins in place, the very ring it will send lying on the floor round it, swelling and brightening
##                   (Drayton, Dec 21 2026: "the jump windup should show the ring on the ground"), a grinding cue
##                   bending down; the ring runs out along the floor (Shockwave): jump it.
##             HIGH  trembles, its heart flaring, shards gathering at head height round it, a crystal hum bending up;
##                   a halo of shards (ShellBurst HIGH): slide or crouch under it.
##             WALL  bears down three times, a thump each, and each drives a wall of crystal spikes higher out of the
##                   floor round it (WALL_STAGES), light hanging between them, till it stands taller than you; it
##                   draws in, trembling, and shoots outward (ShellBurst WALL), too tall to jump: dash through it.
##           It stops with an intact plate toward you.
##   FLIP    the last plate broke: it pops up, turns over and lands on its back.
##   FLIPPED legs in the air, belly up: Exposed and open to every hit (PlateShell OPEN) for flip_time.
##   RIGHT   it rolls back over; the plates grow back and a ring goes out as it lands.

const SHOCKWAVE := preload("res://scripts/World/shockwave.gd")

## How long it stays shut before bursting out by itself (STILL only; spins don't count).
## Drayton, Dec 21 2026: less, so "the player doesn't have quite as much time" (was 25).
@export var shell_time := 15.0
## The burst window on its back.
@export var flip_time := 6.0
@export var ring_speed := 9.0
@export var ring_range := 11.0
## Ring damage, x attack_damage.
@export var ring_mult := 0.9

const SHAKE_TIME := 3.0
const RING_BEATS := 2             # the ring reaches you this many of your beats after the breaking hit, or a whole
const WIND_MIN := 1.2             # beat more while its wind-up (break to release) would be shorter than this
const WIND_MAX := 2.4             # (WIND_STD); never longer than this
const CUE_LEN := 2.4              # the wind-up cues' length: each plays its last _ring_at seconds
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
var _kind := 0                    # Ring.LOW / HIGH / WALL
var _bag: Array[int] = []
const TELL_FLOOR := 0.08          # the LOW ring's lift off the floor, as the Shockwave's
const WALL_STAGES := [[0.0, 0.3], [0.3, 0.65], [0.6, 1.0]]   # of the wind-up, how far up the wall is driven then
const WALL_DRAW := 0.22           # the last this many seconds the wall draws in before it shoots out
const WALL_IN := 0.25             # by this many metres
const TELL_OUT := 0.35            # the wind-up's marker and particles sit this far outside body_radius (clear of the shell's spikes and crystals)
var _tell: MeshInstance3D = null  # the wind-up's marker (LOW: the ring on the floor, HIGH: a band at head height)
var _wall: ShellBurst = null      # WALL: the wall standing round it till it is let go
var _stage := 0
var _tell_mat: StandardMaterial3D
var _fx_t := 0.0

enum Ring { LOW, HIGH, WALL }
const CUES := {Ring.LOW: preload("res://audio/sfx/enemy/geo_ring_low.wav"),
		Ring.HIGH: preload("res://audio/sfx/enemy/geo_ring_high.wav"),
		Ring.WALL: preload("res://audio/sfx/enemy/geo_ring_wall.wav")}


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
	# wind up the next ring of the bag, released so it reaches you RING_BEATS of your beats after this hit
	phase = Phase.SPIN
	ps.mode = PlateShell.Mode.ARMOUR
	if _bag.is_empty():
		_bag = [Ring.LOW, Ring.HIGH, Ring.WALL]
		_bag.shuffle()
	_kind = _bag.pop_back()
	var beat := 0.9
	var dist := 3.0
	if enemy.player_alive():
		beat = enemy.player.melee._beat_len()
		dist = enemy.distance_to_player()
	var travel := maxf(dist - enemy.body_radius, 0.0) / ring_speed
	var beats := RING_BEATS                           # on your beat grid: swing on the beats between, dodge on the last
	while beats * beat - travel < WIND_MIN and beats < 6:
		beats += 1
	_ring_at = clampf(beats * beat - travel, WIND_MIN, WIND_MAX)
	_t = 0.0
	_fx_t = 0.0
	enemy.strike_in = _ring_at + travel
	enemy.telegraph(_ring_at)
	enemy.play_anim({Ring.LOW: "spin", Ring.HIGH: "shell_shake", Ring.WALL: "shell"}[_kind], 1.0, true)
	play_cue(CUES[_kind], -1.0 if _kind == Ring.WALL else -4.0, CUE_LEN - _ring_at)   # (A-weighted: wall 4 dB quieter)
	_make_tell()


## The wind-up shows the attack itself, held round the shell: LOW the ring lying on the floor (what you jump), HIGH a
## glowing band at head height (what you duck), WALL the crystal wall rising (what you dash through).
func _make_tell() -> void:
	_free_tell()
	if _kind == Ring.WALL:
		_stage = 0
		_wall = ShellBurst.new()
		_wall.setup(enemy.floor_point(), ShellBurst.Kind.WALL, ring_speed, ring_range, enemy.attack_damage * ring_mult, enemy)
		enemy.get_parent().add_child(_wall)
		_wall.hold(enemy.body_radius + TELL_OUT, 0.0)
		return
	_tell_mat = StandardMaterial3D.new()
	_tell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tell_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD          # (added light: it reads over the glowing heart too)
	var c := PlateShell.HEART.lerp(Color.WHITE, 0.35)
	if _kind == Ring.LOW:
		c = Color(0.85, 0.7, 1.0)                                 # the Shockwave's own colour
		_tell_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_tell_mat.albedo_color = Color(c.r, c.g, c.b, 0.0)
	var tor := TorusMesh.new()
	tor.rings = 40
	tor.ring_segments = 6
	tor.material = _tell_mat
	_tell = MeshInstance3D.new()
	_tell.mesh = tor
	_tell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	enemy.get_parent().add_child(_tell)
	_tell.global_position = enemy.floor_point() + Vector3.UP * (ShellBurst.HIGH_Y if _kind == Ring.HIGH else TELL_FLOOR)
	_step_tell(0.0)


func _step_tell(u: float) -> void:
	if _wall and is_instance_valid(_wall):
		_step_wall(u)
		return
	if _tell == null or not is_instance_valid(_tell):
		return
	var tor := _tell.mesh as TorusMesh
	var r0 := enemy.body_radius + TELL_OUT
	_tell.global_position = enemy.floor_point() + Vector3.UP * (ShellBurst.HIGH_Y if _kind == Ring.HIGH else TELL_FLOOR)
	if _kind == Ring.HIGH:
		# a thin band, brightening and flickering faster toward the release
		tor.inner_radius = r0 - 0.14
		tor.outer_radius = r0 + 0.14
		_tell.scale = Vector3(1, 0.4, 1)
		_tell_mat.albedo_color.a = (0.45 + 0.55 * u) * (0.75 + 0.25 * sin(_t * (8.0 + 30.0 * u)))
	else:
		# the ring lying there, swelling to the size it runs out at and brightening, beating faster toward the release
		var w := lerpf(0.14, SHOCKWAVE.THICKNESS, u)
		tor.inner_radius = r0 - w
		tor.outer_radius = r0 + w
		_tell.scale = Vector3(1, 0.35, 1)
		_tell_mat.albedo_color.a = (0.5 + 0.4 * u) * (0.8 + 0.2 * sin(_t * (6.0 + 18.0 * u)))


## The wall's wind-up: each stage the shell bears down and drives it higher; then it draws in and trembles.
func _step_wall(u: float) -> void:
	var lvl := enemy.get_parent()
	var r0 := enemy.body_radius + TELL_OUT
	if _stage < WALL_STAGES.size() and u >= float(WALL_STAGES[_stage][0]):
		_stage += 1
		if enemy.model and is_instance_valid(enemy.model):
			enemy.model.press(2.0 + 0.8 * _stage)
		var base := enemy.floor_point()
		for k in 10:
			var a := TAU * (k + randf() * 0.6) / 10.0
			FX.debris(lvl, base + Vector3(cos(a), 0.03, sin(a)) * r0, PlateShell.STONE, 3, 2.0 + 0.6 * _stage, 0.14)
		Sfx.play_at("golem_stomp", base + Vector3.UP * 0.5, -7.0 + 2.0 * _stage, 0.75 + 0.12 * _stage)
		Sfx.play_at("hit_crystal", base + Vector3.UP, -8.0 + 2.0 * _stage, 0.5 + 0.12 * _stage)
		if enemy.player_alive() and enemy.distance_to_player() < 16.0:
			enemy.player.add_shake(0.08 + 0.06 * _stage)
	var want: float = WALL_STAGES[_stage - 1][1]
	var up := lerpf(_wall.rise, want, 1.0 - exp(-16.0 * get_process_delta_time()))
	var pull := smoothstep(0.0, 1.0, clampf(1.0 - (_ring_at - _t) / WALL_DRAW, 0.0, 1.0))
	_wall.global_position = enemy.floor_point() + Vector3.UP * 0.05
	if pull > 0.0:
		_wall.global_position += Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * 0.03
	_wall.hold(r0 - WALL_IN * pull, up)


func _free_tell() -> void:
	if _wall and is_instance_valid(_wall):
		_wall.queue_free()
	_wall = null
	if _tell and is_instance_valid(_tell):
		_tell.queue_free()
	_tell = null


## The wind-up's particles, every FX_GAP: LOW grit thrown off its feet, HIGH magenta streaks gathering at head
## height, WALL sparks off the crystals.
func _tell_fx(u: float) -> void:
	var lvl := enemy.get_parent()
	var base := enemy.floor_point()
	var a := randf() * TAU
	var out := Vector3(cos(a), 0.0, sin(a))
	var r := enemy.body_radius + TELL_OUT
	match _kind:
		Ring.LOW:
			FX.debris(lvl, base + out * r + Vector3.UP * 0.1, PlateShell.STONE, 3, 1.5 + 1.5 * u, 0.1)   # (no dust over the ring)
		Ring.HIGH:
			FX.burst(lvl, base + out * r + Vector3.UP * ShellBurst.HIGH_Y, PlateShell.HEART, 3, 1.2 + u, 0.12)
		Ring.WALL:
			FX.burst(lvl, base + out * r + Vector3.UP * randf_range(0.2, 2.2) * maxf(u, 0.2), PlateShell.HEART, 2, 1.5, 0.1)


func _send_ring() -> void:
	var wall := _wall
	_wall = null                       # (let go below, not freed with the marker)
	_free_tell()
	if phase == Phase.SPIN and _kind != Ring.LOW:
		_send_burst(wall)
		return
	var origin := enemy.floor_point()
	var wave := SHOCKWAVE.new()
	enemy.get_parent().add_child(wave)
	wave.setup(origin, ring_speed, ring_range, enemy.attack_damage * ring_mult, enemy)
	wave.speed = ring_speed
	wave.set("_r", enemy.body_radius * 0.8)
	if phase == Phase.SPIN:
		wave.show_from = enemy.body_radius + TELL_OUT      # it starts where the wind-up showed it
	_ring = wave
	FX.dust_ring(enemy.get_parent(), origin, enemy.body_radius + 0.4)
	Sfx.play_at("golem_stomp", origin + Vector3.UP * 0.5, 0.0, 1.1)
	if enemy.player_alive() and enemy.distance_to_player() < 16.0:
		enemy.player.add_shake(0.35)


## HIGH or WALL: a ShellBurst (the wall is the one that has been standing there).
func _send_burst(wall: ShellBurst) -> void:
	var origin := enemy.floor_point()
	var burst := wall
	if burst and is_instance_valid(burst):
		burst.release(enemy.body_radius * 0.8)
	else:
		burst = ShellBurst.new()
		burst.setup(origin, ShellBurst.Kind.HIGH if _kind == Ring.HIGH else ShellBurst.Kind.WALL, ring_speed, ring_range,
			enemy.attack_damage * ring_mult, enemy)
		enemy.get_parent().add_child(burst)
		burst.set("_r", enemy.body_radius * 0.8)
	_ring = burst
	if _kind == Ring.HIGH:
		FX.burst(enemy.get_parent(), origin + Vector3.UP * ShellBurst.HIGH_Y, PlateShell.HEART, 20, 6.0, 0.2)
		Sfx.play_at("hit_crystal", origin + Vector3.UP * 1.5, 3.0, 0.7)
		Sfx.play_at("whoosh_heavy", origin + Vector3.UP * 1.5, 0.0, 1.3)
	else:
		FX.debris(enemy.get_parent(), origin + Vector3.UP * 0.2, PlateShell.STONE, 16, 4.0, 0.25)
		Sfx.play_at("crumble_block", origin + Vector3.UP * 0.5, 3.0, 0.8)
		Sfx.play_at("hit_crystal", origin + Vector3.UP * 0.5, 0.0, 0.6)
	if enemy.player_alive() and enemy.distance_to_player() < 16.0:
		enemy.player.add_shake(0.3)


func _flip() -> void:
	phase = Phase.FLIP
	_t = 0.0
	_landed = false
	enemy.strike_in = 99.0
	_shell().mode = PlateShell.Mode.ARMOUR            # (in the air: nothing lands until it is down)
	_shell().face_front()                              # it lands head toward you, belly tipped your way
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
	_shell().recall(RIGHT_LAND - FallingPiece.LIFT - FallingPiece.FLY)      # its stones fly home as it turns over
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
			if _ring == null and _t < _ring_at:
				var u := clampf(_t / _ring_at, 0.0, 1.0)
				_step_tell(u)
				_fx_t -= delta
				if _fx_t <= 0.0:
					_fx_t = 0.12 - 0.07 * u
					_tell_fx(u)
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


## It bursts out of its shell by itself and a ring goes out; the plates you broke stay broken (only a flip regrows
## them), so the next shell phase picks up where you left it.
func _burst() -> void:
	phase = Phase.BURST
	_t = 0.0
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
	_free_tell()
	if _shell():
		_shell().mode = PlateShell.Mode.ARMOUR
		_shell().face_front()              # (it used to walk off side-on, still turned to its last whole plate)
	enemy.close_weak()
