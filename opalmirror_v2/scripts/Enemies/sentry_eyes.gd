extends Node
class_name SentryEyes
## THE UNBLINKING SENTRY - its eyes, what the whole fight turns on (Drayton, Dec 22 2026: the sandstone bosses are
## "variants of existing enemies in the level that encourage long sequences of dodging attacks, combo buildups, unique
## mechanics, and skill expression"). A child of the boss, next to its StateMachine.
##   An eye's height is the move that dodges it: the top eye stares at head height (slide), the middle two fire
##   straight at you (dash), the bottom one rakes the floor (jump).
##   OPEN     it attacks (AbEyeVolley, AbEyeSweep), and its hide turns most of a blow aside (HIDE).
##   MARKED   you dodged it: it strains, half shut. Dodge on and more eyes are marked; the next counter that lands
##            (or a spell, a bash, its own stare mirrored back) shuts every marked eye at once.
##   SHUT     it attacks no more, so the volleys and the sweep thin out.
##   Getting hit loses the marks and lets one shut eye open again (once an attack): progress slips, it never resets.
##   With all four shut it is blind (AbBlinded): it slumps open, Exposed, and takes everything.
## Each time it wakes it is a stage angrier (SEQUENCES here; the abilities read `stage`).

enum State { OPEN, MARKED, SHUT }
enum Kind { HIGH, MID, LOW }
## Eye0 (top) to Eye3 (bottom). Its fifth eye, on the back, only watches.
const KIND := [Kind.HIGH, Kind.MID, Kind.MID, Kind.LOW]
const HIDE := 0.25                # the share of a hit that gets through while it can see
const SEQUENCES := [
	[["Volley", "Volley", "Sweep"]],
	[["Volley", "Sweep", "Volley"], ["Sweep", "Volley", "Volley"]],
	[["Sweep", "Volley"], ["Volley", "Sweep", "Volley"]],
]
const LID_U := 34.0               # degrees that shut the upper and lower lid (sentry_rig.py `lids`)
const LID_L := -14.0
const STARE_U := -13.0            # ... and fling them wide
const STARE_L := 11.0
const JOINTS := ["J2", "J3", "J4"]
const BLOOD := Color(1.0, 0.25, 0.18)
const GLINT := preload("res://scripts/Enemies/abilities/ab_laser.gd")

var enemy: Enemy
var state: Array[int] = [0, 0, 0, 0]
var stage := 0
var shut_at_once := 0             # eyes the blow that blinded it shut together
## Set by the abilities, per eye: 0 as the clip has it .. 1 blazing.
var flare: Array[float] = [0.0, 0.0, 0.0, 0.0]
## Every open eye held wide (the call, the sweep).
var staring := false
## Extra turn of the storeys J2, J3, J4 against the foot (radians): the sweep wrings the tower round.
var twist := Vector3.ZERO
var shots: Array = []             # its arcs and bolts in the air
var _shut: Array[float] = [0.0, 0.0, 0.0, 0.0]   # lids now: 1 closed .. -1 staring
var _lidded: Array[bool] = [false, false, false, false]
var _slipped := false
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
	enemy.countered.connect(_on_countered)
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


func marked() -> int:
	return state.count(State.MARKED)


func blind() -> bool:
	return state.count(State.SHUT) == 4


## A new attack can make you slip once more. Marks stay until you spend them or get hit: cash in two now, or dodge on
## and shut all four with one blow.
func begin_attack() -> void:
	_slipped = false


## When the next of its shots in the air reaches you (for Enemy.strike_in).
func next_shot() -> float:
	var soon := 99.0
	for s in shots:
		if is_instance_valid(s) and enemy.player_alive():
			soon = minf(soon, s.eta(enemy.player))
	return soon


## Eye i's attack met you (SandArc, Projectile and EyeBeam `judged`).
func on_judged(result: String, i: int) -> void:
	if enemy.is_dead or blind():
		return
	match result:
		"dodge", "block", "mirror":
			if state[i] == State.OPEN:
				state[i] = State.MARKED
				Sfx.play_at("eye_strain", point(i), -2.0 + marked(), 0.9 + 0.12 * marked())
				FX.burst(enemy.get_parent(), point(i) + enemy.direction_to_player() * 0.3, BLOOD, 8, 2.2, 0.1)
		"hit":
			for k in 4:
				if state[k] == State.MARKED:
					state[k] = State.OPEN
			if not _slipped and state.has(State.SHUT):
				_slipped = true
				var closed: Array = range(4).filter(func(k: int) -> bool: return state[k] == State.SHUT)
				var k: int = closed.pick_random()
				state[k] = State.OPEN
				Sfx.play_at("eye_open", point(k))
	_show_marks()


func _on_countered() -> void:
	shut_marked()


## Spells, bashes, the grapple's slam and its own mirrored stare do it too: not every counter is a swing.
func _on_hurt(attack: Attack) -> void:
	if not attack.slashed and not attack.status_tick and attack.attacker is Player:
		shut_marked()


func shut_marked() -> void:
	var n := marked()
	if n == 0 or enemy.is_dead:
		return
	for i in 4:
		if state[i] == State.MARKED:
			state[i] = State.SHUT
			flare[i] = 0.0
			var at := point(i) + enemy.direction_to_player() * 0.35
			FX.burst(enemy.get_parent(), at, BLOOD, 16, 3.5, 0.14)
			FX.debris(enemy.get_parent(), at, Color(0.45, 0.3, 0.32), 8, 2.5, 0.12)
	Sfx.play_at("eye_shut", enemy.center(), 1.0 + n, 1.08 - 0.06 * n)
	if enemy.model:
		(enemy.model as EnemyModel).press(1.5 + n)
	if enemy.player_alive():
		enemy.player.add_shake(0.12 + 0.08 * n)
	_show_marks()
	if blind():
		shut_at_once = n
		snuff()
		enemy.state_machine.transition_to("Blinded")


## Whatever it still had in the air goes out with its sight.
func snuff() -> void:
	for s in shots:
		if is_instance_valid(s):
			(s as Node).queue_free()
	shots.clear()


## Awake again: every eye open, a stage angrier.
func reopen() -> void:
	state.fill(State.OPEN)
	_set_stage(mini(stage + 1, SEQUENCES.size() - 1))
	_show_marks()


func _set_stage(s: int) -> void:
	stage = s
	enemy.sequences = SEQUENCES[s]
	enemy._seq = []


func track(shot: Node) -> void:
	shots = shots.filter(func(s) -> bool: return is_instance_valid(s))
	shots.append(shot)


func _show_marks() -> void:
	var m: Array[float] = []
	for i in 4:
		m.append([0.0, 0.5, 1.0][state[i]])
	enemy.boss_marks = m


func _on_died() -> void:
	snuff()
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


## The clips move the lids; a shut, straining or staring eye overrides them.
func _pose_lids(i: int, delta: float) -> void:
	var want := 0.0
	var ours := true
	match state[i]:
		State.SHUT:
			want = 1.0
		State.MARKED:
			want = 0.55 + 0.2 * sin(_t * 23.0 + i) * absf(sin(_t * 5.0 + i * 2.0))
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
			(m as StandardMaterial3D).emission_energy_multiplier = 0.15 if state[i] == State.SHUT else 1.0 + 3.5 * f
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
