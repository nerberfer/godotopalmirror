extends Node
class_name SentryEyes
## THE UNBLINKING SENTRY - its eyes, what the whole fight turns on (Drayton, Dec 22 2026: the sandstone bosses are
## "variants of existing enemies in the level that encourage long sequences of dodging attacks, combo buildups, unique
## mechanics, and skill expression"). A child of the boss, next to its StateMachine.
##   An eye's height is the move that dodges it: the top eye stares at head height (slide), the middle two fire
##   straight at you (dash), the bottom one rakes the floor (jump).
##   One loop (Drayton, Dec 22 2026: "maybe attacking it is what closes a random eye, and the attacks knock players back
##   when hit forcing them to dodge each one successfully before hitting the boss"; and the gust that throws you to the wall):
##     dodge your way in, any hit from close up (NEAR) shuts one open eye at random, it blows you back to the wall
##     (AbEyeGust), and you do it again. Whatever it hits you with on the way throws you back (HIT_BACK).
##   One eye a gust, so every eye costs a way in. The wind blows until that hit (Drayton, Dec 22 2026). A shut eye still
##   attacks, its lids forced open for the shot (Drayton, same day), so the mix never thins out.
##   While it can see, its hide turns most of a blow aside (HIDE). With all four shut it is blind (AbBlinded): it slumps
##   open, Exposed, and takes everything.
## Each time it wakes it is a stage angrier (the abilities read `stage`).

enum State { OPEN, SHUT }
enum Kind { HIGH, MID, LOW }
## Eye0 (top) to Eye3 (bottom). Its fifth eye, on the back, only watches.
const KIND := [Kind.HIGH, Kind.MID, Kind.MID, Kind.LOW]
const HIDE := 0.25                # the share of a hit that gets through while it can see
const FIRST := [["Volley", "Gust"]]
const SEQUENCES := [["Volley", "Gust"], ["Sweep", "Gust"]]
const LAST_STAGE := 2
const NEAR := 5.5                 # m: a hit from further off (a spell) hurts it but shuts no eye
const ARRIVE := 4.6               # m: this close it holds its fire for a breath (AbEyeGust)
const CLOSE := 6.0                # m: no eye lets go of a shot at you from nearer (Drayton, Dec 23 2026: up close they landed almost
                                  # at once; then, at 7 m: "let you get slightly closer before it stops attacks")
const LEE := 0.3                  # share of the wind left right at its foot, so you can stand and swing
const LEE_FROM := Vector2(3.0, 6.0)   # m: all of that .. none of it
const FORCED := -0.3              # how far a shut eye's lids are flung open for its shot (as _shut)
const HIT_BACK := 19.0            # m/s its hits throw you away from it at...
const HIT_TIME := 0.4             # ... for this long
const LID_U := 34.0               # degrees that shut the upper and lower lid (sentry_rig.py `lids`)
const LID_L := -14.0
const STARE_U := -13.0            # ... and fling them wide
const STARE_L := 11.0
const JOINTS := ["J2", "J3", "J4"]
const BLOOD := Color(1.0, 0.25, 0.18)
const WIND_LOOP := preload("res://audio/sfx/enemy/sentry_wind.wav")
const GLINT := preload("res://scripts/Enemies/abilities/ab_laser.gd")

var enemy: Enemy
var state: Array[int] = [0, 0, 0, 0]
var stage := 0
var can_shut := true              # one eye a gust
var gusts := 0
var wind := 0.0                   # m/s blowing outward from it now (AbEyeGust starts it; the hit that shuts an eye stops it)
## Set by the abilities, per eye: 0 as the clip has it .. 1 blazing.
var flare: Array[float] = [0.0, 0.0, 0.0, 0.0]
## Every open eye held wide (the call, the sweep).
var staring := false
## Extra turn of the storeys J2, J3, J4 against the foot (radians): the sweep wrings the tower round.
var twist := Vector3.ZERO
var shots: Array = []             # its arcs and bolts in the air
var _shut: Array[float] = [0.0, 0.0, 0.0, 0.0]   # lids now: 1 closed .. -1 staring
var _lidded: Array[bool] = [false, false, false, false]
var _air: CPUParticles3D = null
var _wind_player: AudioStreamPlayer3D = null
var _t := 0.0
var _glints: Array[Sprite3D] = []
var _lights: Array[OmniLight3D] = []
var _parts := {}
var _bones: Skeleton3D
var _mats: Array = []             # each eyeball's materials


func _ready() -> void:
	enemy = get_parent() as Enemy
	process_priority = 20             # after the clips and EnemyModel have posed it
	enemy.ready.connect(_setup, CONNECT_ONE_SHOT)


func _setup() -> void:
	enemy.hurt.connect(_on_hurt)
	enemy.health_component.died.connect(_on_died)
	enemy.hide_mult = HIDE
	enemy.boss_mark_eyes = true
	enemy.boss_mark_color = Color(0.95, 0.22, 0.16)
	_set_stage(0)
	_show_marks()
	_bones = enemy.model.find_children("*", "Skeleton3D", true, false).front() if enemy.model else null
	for i in 4:
		var eye := _part("Eye%d" % i) as MeshInstance3D
		var own: Array = []
		if eye:
			for s in eye.mesh.get_surface_count():
				own.append(eye.get_active_material(s))
		_mats.append(own)
		var g := Sprite3D.new()
		g.texture = GLINT._glint()
		g.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		g.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visible = false
		enemy.add_child(g)
		_glints.append(g)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.32, 0.22)
		l.omni_range = 2.6
		l.visible = false
		enemy.add_child(l)
		_lights.append(l)


func _part(nm: String) -> Node3D:
	if not _parts.has(nm):
		_parts[nm] = (enemy.model as EnemyModel).part(nm) if enemy.model else null
	return _parts[nm]


func point(i: int) -> Vector3:
	var p := _part("Eye%d" % i)
	return p.global_position if p else enemy.center()


func is_open(i: int) -> bool:
	return state[i] != State.SHUT


func open_eyes() -> Array[int]:
	var out: Array[int] = []
	for i in 4:
		if state[i] != State.SHUT:
			out.append(i)
	return out


## It sweeps only once it has been blind (Drayton, Dec 22 2026: "later in the fight. maybe only after the first stun").
func sweeps() -> bool:
	return stage > 0


## The player is in close.
func arrived() -> bool:
	return enemy.distance_to_player() < ARRIVE


## Too near for it to shoot at.
func close() -> bool:
	return enemy.distance_to_player() < CLOSE


func blind() -> bool:
	return not state.has(State.OPEN)


## When the next of its shots in the air reaches you (for Enemy.strike_in).
func next_shot() -> float:
	var soon := 99.0
	for s in shots:
		if is_instance_valid(s) and enemy.player_alive():
			soon = minf(soon, s.eta(enemy.player))
	return soon


## One of its attacks met you (SandArc, Projectile and EyeBeam `judged`): a hit throws you back.
func on_judged(result: String) -> void:
	if result == "hit" and not enemy.is_dead and enemy.player_alive():
		enemy.player.blow_away(_away() * HIT_BACK, HIT_TIME, 3.0)


## From it to the player, along the floor.
func _away() -> Vector3:
	var d := enemy.direction_to_player()
	d.y = 0.0
	return d.normalized()


## Any hit of the player's from close up: a swing (timed or not), a spell, a bash. Not a status ticking.
func _on_hurt(attack: Attack) -> void:
	if not attack.status_tick and attack.attacker is Player and enemy.distance_to_player() < NEAR:
		shut_one()


func shut_one() -> void:
	if not can_shut or enemy.is_dead or blind():
		return
	can_shut = false
	calm()
	var i: int = open_eyes().pick_random()
	state[i] = State.SHUT
	flare[i] = 0.0
	var n := state.count(State.SHUT)
	var at := point(i) + enemy.direction_to_player() * 0.35
	FX.burst(enemy.get_parent(), at, BLOOD, 18, 3.5, 0.14)
	FX.debris(enemy.get_parent(), at, Color(0.45, 0.3, 0.32), 10, 2.5, 0.12)
	Sfx.play_at("eye_shut", enemy.center(), 2.0, 1.08 - 0.06 * n)       # deeper the closer it is to blind
	if enemy.model:
		(enemy.model as EnemyModel).press(3.0)
	_show_marks()
	snuff()
	enemy.state_machine.transition_to("Blinded" if blind() else "Gust")


## Whatever it still had in the air goes out with its sight.
func snuff() -> void:
	for s in shots:
		if is_instance_valid(s):
			(s as Node).queue_free()
	shots.clear()


## Awake again: every eye open, a stage angrier.
func reopen() -> void:
	state.fill(State.OPEN)
	can_shut = false                  # (not until it has blown you away: AbBlinded goes straight on to a gust)
	_set_stage(mini(stage + 1, LAST_STAGE))
	_show_marks()


func _set_stage(s: int) -> void:
	stage = s
	enemy.sequences = SEQUENCES if sweeps() else FIRST
	enemy._seq = []


func track(shot: Node) -> void:
	shots = shots.filter(func(s) -> bool: return is_instance_valid(s))
	shots.append(shot)


func _show_marks() -> void:
	var m: Array[float] = []
	for i in 4:
		m.append(1.0 if state[i] == State.SHUT else 0.0)
	enemy.boss_marks = m


func _on_died() -> void:
	snuff()
	calm()
	set_process(false)
	for i in _glints.size():
		_glints[i].hide()
		_lights[i].hide()


func _process(delta: float) -> void:
	if enemy.is_dead or _mats.is_empty():
		return
	_t += delta
	for i in 4:
		_pose_lids(i, delta)
		_light(i)
	if _bones and twist != Vector3.ZERO:
		var was := 0.0                    # (each storey stands on the one before, so it turns by the difference)
		for j in 3:
			var b := _bones.find_bone(JOINTS[j])
			if b >= 0:
				_bones.set_bone_pose_rotation(b, Quaternion(Vector3.UP, twist[j] - was) * _bones.get_bone_pose_rotation(b))
			was = twist[j]


## The clips move the lids; a shut or staring eye overrides them.
func _pose_lids(i: int, delta: float) -> void:
	var want := 0.0
	var ours := true
	match state[i]:
		State.SHUT:
			want = lerpf(1.0, FORCED, clampf(flare[i], 0.0, 1.0))      # (wide by the time it fires)
		_:
			want = -1.0
			ours = staring
	var u := _part("LidU%d" % i)
	var l := _part("LidL%d" % i)
	if u == null or l == null:
		return
	if not ours:
		if not _lidded[i]:
			return
		want = 0.0
	_lidded[i] = true
	_shut[i] = lerpf(_shut[i], want, 1.0 - exp(-delta * 18.0))
	if not ours and absf(_shut[i]) < 0.04:
		_lidded[i] = false                       # back to the clip
		_shut[i] = 0.0
		return
	var k := _shut[i]
	u.rotation = Vector3(deg_to_rad(LID_U * k if k > 0.0 else -STARE_U * k), 0, 0)
	l.rotation = Vector3(deg_to_rad(LID_L * k if k > 0.0 else -STARE_L * k), 0, 0)


func _light(i: int) -> void:
	var f := clampf(flare[i], 0.0, 1.0)
	for m in _mats[i]:
		if m is StandardMaterial3D:
			(m as StandardMaterial3D).emission_energy_multiplier = lerpf(0.15, 4.5, f) if state[i] == State.SHUT else 1.0 + 3.5 * f
	var on := f > 0.02
	_glints[i].visible = on
	_lights[i].visible = on
	if not on:
		return
	var at := point(i)
	var eye := _part("Eye%d" % i)
	var out := (eye.global_basis.z if eye else enemy.direction_to_player()).normalized()
	var flutter := 1.0 + 0.12 * f * sin(_t * 55.0 + i)
	_glints[i].global_position = at + out * 0.5
	_glints[i].pixel_size = lerpf(0.2, 2.2, f * f) * flutter / GLINT.GLINT_W
	_glints[i].modulate = Color(1, 1, 1, lerpf(0.3, 1.0, f))
	_lights[i].global_position = at + out * 0.6
	_lights[i].light_energy = 1.4 * f * flutter


# ---------------- the wind ----------------

## A wind out from it, `speed` m/s against you, until `calm`.
func blow(speed: float) -> void:
	calm()
	wind = speed
	_air = AbEyeGust.spray(enemy, 1.4, 110, 17.0, FX.STREAK, 0.16, 0.85)
	_air.emitting = true
	_wind_player = AudioStreamPlayer3D.new()
	_wind_player.stream = WIND_LOOP
	_wind_player.bus = &"SFX"
	_wind_player.max_distance = 60.0
	_wind_player.unit_size = 14.0
	_wind_player.volume_db = -6.0
	enemy.add_child(_wind_player)
	_wind_player.finished.connect(_wind_player.play)
	_wind_player.play()


func calm() -> void:
	wind = 0.0
	if is_instance_valid(enemy.player):
		enemy.player.headwind = Vector3.ZERO
	if is_instance_valid(_air):
		_air.emitting = false
		if _air.is_inside_tree():                # (not when the whole floor goes with it)
			_air.get_tree().create_timer(1.5).timeout.connect(_air.queue_free)
	_air = null
	if is_instance_valid(_wind_player):
		_wind_player.queue_free()
	_wind_player = null


func _physics_process(_delta: float) -> void:
	if wind <= 0.0:
		return
	if not enemy.player_alive():
		calm()
		return
	enemy.player.headwind = _away() * wind * lerpf(LEE, 1.0, smoothstep(LEE_FROM.x, LEE_FROM.y, enemy.distance_to_player()))


func _exit_tree() -> void:
	if wind > 0.0:
		calm()
