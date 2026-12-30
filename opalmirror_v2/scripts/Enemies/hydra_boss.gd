extends Node
class_name HydraBoss
## THE THORN HYDRA, a Grotto boss (Dec 22 2026): the Vine Lasher grown three heads. Drayton asked for floor 4 bosses that are
## "mechanically more difficult than those on floor 2 but also still possible to no-hit for a very seasoned player" and
## "teach more complicated mechanics", and picked this one ("i like this idea, go for it"). It teaches reading several
## threats at once, and choosing which one to be rid of.
##
##   HEADS    0 the Plough sweeps the floor (jump), 1 the Crest sweeps at head height (slide), 2 the Fang lunges (dash). They strike
##            in phrases (AbHydra): in turn at first, then overlapping, and the first two together as a wall you dash through.
##   STUCK    a head that misses you ploughs into the floor and stays there till the phrase is over and a moment longer.
##            Till then the head and the neck right behind it are Exposed, lit red. Hits on a head, or on the neck right behind a stuck one, count
##            in full on the boss AND wear that head down (its mark under the bar): full, it is cut off where you struck, and its attack is gone for REGROW s, or until all three have been.
##   BLOOM    all three cut: the bulb falls open, Exposed (AbBloom). Then they grow back, and the phrases get longer.
##   HEDGE    under HEDGE_AT health a hedge of thorns rises round the open heart. The Fang, missing you, is left pulled tight over it,
##            and the others hold off: jump onto its neck and it snaps back and throws you over at the heart. Cutting all three still works.
## The shut bulb can't be hurt (Drayton, Dec 22 2026, after playing it: "the body should be invulnerable ... so that the player has
## to attack the heads"); every hit on a head, stuck or not, does its full damage.
##
## A child node of the enemy, named "Boss". It owns the heads between their attacks; AbHydra drives them in one.

enum Mode { IDLE, BUSY, STUCK, FREE, CUT, GROW }

const LOW := 0
const HIGH := 1
const FANG := 2
const HEAD_HP := 0.1             # of the boss's health, each
const REGROW := 24.0             # s a cut head stays off while another still stands
const GROW_TIME := 1.3
const HEDGE_AT := 0.28
const RIDE_REACH := 1.5          # m from the taut neck that counts as jumping onto it...
const RIDE_ASIDE := 1.25         # ...and to its side
const REGROW_HEDGED := 8.0       # s for the Fang once the hedge is up: it is the way over
const RIDE_TIME := 1.2           # s in the air
const SAP := Color(0.78, 0.32, 0.3)
const SOIL := Color(0.36, 0.28, 0.2)
const OPAL := Color(0.62, 0.9, 1.0)
const MARKS := Color(0.95, 0.42, 0.4)
const NECK_FROM := 10            # the first point of a stuck neck a blow can meet: only the length behind the head, which is what glows
const OPEN_FROM := 0.5           # petals this far apart let a blow through to the heart
const BULB_TOP := 1.25           # m up the bulb a blow on it lands
const PARTS := preload("res://assets/models/enemies/hydra_parts.glb")

var enemy: Enemy
var necks: HydraNecks = null
var stage := 0                   # times it has bloomed: longer phrases (AbHydra), at most 2
var mode: Array[int] = [0, 0, 0]
var mode_t: Array[float] = [0.0, 0.0, 0.0]
var hurt_by: Array[float] = [0.0, 0.0, 0.0]       # damage each head has taken
var hedge: HydraHedge = null
var want_hedge := false          # low enough: it rises after this phrase
var riding := 0.0                # s left of the flight over the hedge
var rode := false                # the bloom under way was reached by riding
var _vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _stuck_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _stuck_aim: Array[Vector3] = [Vector3.DOWN, Vector3.DOWN, Vector3.DOWN]
var _jolt: Array[float] = [0.0, 0.0, 0.0]
var _gold: Array[LimbGold] = [null, null, null]
var _blue: LimbGold = null       # the opal line along the vine you can ride
var _cut_at: Array[int] = [HydraNecks.N, HydraNecks.N, HydraNecks.N]      # the neck point your last blow met (N: the head)
var _part_at: Array[int] = []    # ...and which point of its neck
var _part_head: Array[int] = []  # which head each of enemy.parts is (-1 the bulb)
var _t := 0.0
var _petal_to := 0.0
var _beat := 0.0
var glow: Array[float] = [0.0, 0.0, 0.0]          # how brightly each maw lights up (AbHydra: as it winds up)
var _lights: Array[OmniLight3D] = []
var _model_yaw: Node3D = null
var _sap: HydraSap = null
var _hum: AudioStreamPlayer3D = null


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.boss_mark_color = MARKS
	enemy.boss_marks.assign([0.0, 0.0, 0.0])
	enemy.hurt.connect(_on_hurt)
	enemy.blocked.connect(_on_blocked)
	enemy.killed.connect(func(_e): _on_killed())
	_setup.call_deferred()


func _setup() -> void:
	if enemy.model == null:
		return
	for sk in enemy.model.find_children("*", "Skeleton3D", true, false):
		necks = HydraNecks.new()
		necks.floor_y = enemy.floor_point().y
		sk.add_child(necks)
		_model_yaw = (enemy.model as EnemyModel).get("_model")
		break
	for m in enemy.model.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).skin != null:
			(m as MeshInstance3D).custom_aabb = AABB(Vector3(-18, -3, -18), Vector3(36, 14, 36))     # its necks reach right across the pit
			for h in 3:
				if _gold[h] == null and necks:
					var bones := ["N%dU" % h, "N%dL" % h]
					for k in range(NECK_FROM, HydraNecks.N):
						bones.append("N%d_%d" % [h, k])
					_gold[h] = LimbGold.make(m, necks.get_skeleton(), bones)
			if _blue == null and necks:
				_blue = LimbGold.make(m, necks.get_skeleton(), range(1, NECK_FROM).map(func(k): return "N%d_%d" % [FANG, k]), OPAL)
	for h in 3:
		var l := OmniLight3D.new()                   # the pit is dark: a maw winding up lights its own head and the floor under it
		l.light_color = [Color(1.0, 0.62, 0.35), Color(0.55, 0.95, 0.8), Color(1.0, 0.36, 0.42)][h]
		l.omni_range = 4.2
		l.light_energy = 0.0
		enemy.add_child(l)
		_lights.append(l)
		var p := idle_pose(h)
		necks.at[h] = p[0]
		necks.aim[h] = p[1]


# ---------------------------------------------------------------- where things are

func floor_y() -> float:
	return enemy.floor_point().y


## The way the plant faces (flat).
func facing() -> Vector3:
	if _model_yaw and is_instance_valid(_model_yaw):
		var f := _model_yaw.global_basis.z
		f.y = 0.0
		if f.length() > 0.01:
			return f.normalized()
	return enemy.direction_to_player() if enemy.player else Vector3.BACK


func chest() -> Vector3:
	var p := enemy.player
	var body := p.get_node_or_null("CollisionShape3D") as Node3D
	return body.global_position if body else p.global_position


func alive(h: int) -> bool:
	return mode[h] != Mode.CUT and mode[h] != Mode.GROW


func heads_left() -> int:
	var n := 0
	for h in 3:
		n += int(alive(h))
	return n


## Where a head hangs when it has nothing to do: [place, aim, jaw].
func idle_pose(h: int) -> Array:
	var f := facing()
	var r := Vector3.UP.cross(f)                 # the model's +X
	var c := enemy.floor_point()
	var s := sin(_t * (1.1 + 0.17 * h) + h * 2.1)
	var s2 := sin(_t * (0.7 + 0.13 * h) + h * 1.3)
	var at: Vector3
	match h:
		LOW: at = c + r * (2.1 + 0.25 * s2) + f * (1.7 + 0.2 * s) + Vector3.UP * (0.95 + 0.14 * s)
		HIGH: at = c - r * (1.9 + 0.2 * s) + f * (1.2 + 0.2 * s2) + Vector3.UP * (3.05 + 0.18 * s)
		_: at = c + r * 0.3 * s + f * (0.75 + 0.3 * s2) + Vector3.UP * (3.3 + 0.16 * s2)
	if _petal_to > 0.9 and alive(h):             # the heart is bare: they shrink back behind it, out of your way
		at = c - f * (1.5 + 0.2 * s) + r * ([2.7, -2.7, 0.0][h] + 0.3 * s2) + Vector3.UP * ([2.0, 2.6, 3.9][h] + 0.2 * s)
	if not alive(h):                             # a stump droops, twitching
		at = c + (at - c) * Vector3(0.95, 0.42, 0.95) + Vector3.UP * (0.5 + 0.1 * sin(_t * 5.0 + h))
	var to := (chest() - at).normalized() if enemy.player_alive() else f
	if to.dot(f) < 0.2:
		to = (to + f).normalized()
	var snap := 0.5 + 0.5 * sin(_t * 1.7 + h * 2.4)
	return [at, to, 0.05 + 0.2 * snap * snap * snap]


## Ease a head toward a place; `stiff` is how fast (rad/s of a spring, critically damped).
func seek(h: int, at: Vector3, aim: Vector3, jaw: float, stiff: float, delta: float) -> void:
	if necks == null:
		return
	var d := minf(delta, 0.05)
	_vel[h] += ((at - necks.at[h]) * stiff * stiff - _vel[h] * 2.0 * stiff) * d
	necks.at[h] += _vel[h] * d
	var a := necks.aim[h].lerp(aim, 1.0 - exp(-stiff * 1.1 * d))
	necks.aim[h] = a.normalized() if a.length() > 0.05 else aim
	necks.jaw[h] = lerpf(necks.jaw[h], jaw, 1.0 - exp(-stiff * 1.6 * d))


## Put a head exactly there (a strike under way).
func place(h: int, at: Vector3, aim: Vector3, jaw: float, delta: float) -> void:
	if necks == null:
		return
	if delta > 0.0001:
		_vel[h] = ((at - necks.at[h]) / delta).limit_length(20.0)
	necks.at[h] = at
	necks.aim[h] = aim.normalized()
	necks.jaw[h] = jaw


# ---------------------------------------------------------------- the heads' states

func set_mode(h: int, m: int) -> void:
	mode[h] = m
	mode_t[h] = 0.0


## It missed you and is in the floor to the jaws.
func stick(h: int, at: Vector3, aim: Vector3) -> void:
	set_mode(h, Mode.STUCK)
	at = _clear(at)
	_stuck_at[h] = Vector3(at.x, floor_y() + 0.42, at.z)
	var flat := Vector3(aim.x, 0.0, aim.z).normalized()
	_stuck_aim[h] = (flat + Vector3.DOWN * 0.95).normalized()
	_jolt[h] = 1.0
	var spot := Vector3(at.x, floor_y() + 0.1, at.z) + flat * 0.5
	FX.debris(enemy.get_parent(), spot, SOIL, 18, 4.0, 0.16, -10.0, 0.6)
	FX.puffs(enemy.get_parent(), spot, Color(SOIL, 0.8), 8, 1.8, 0.3)
	Sfx.play_at("hydra_stick", spot, 0.0, [0.85, 1.08, 1.0][h])
	if enemy.player_alive():
		enemy.player.add_shake(0.14)


## The nearest open floor to a spot: not inside one of the pit's broken pillars, where you couldn't get at it.
func _clear(at: Vector3) -> Vector3:
	var space := enemy.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.8
	q.shape = ball
	q.collision_mask = 1
	if hedge:
		q.exclude = [hedge.get_rid()]
	var c := enemy.floor_point()
	for off: float in [0.0, 0.7, 1.4, 2.1]:
		for a in (8 if off > 0.0 else 1):
			var spot := at + Vector3(off, 0.0, 0.0).rotated(Vector3.UP, a * TAU / 8.0)
			spot.y = floor_y() + 0.95
			if Vector2(spot.x - c.x, spot.z - c.z).length() < 2.6:
				continue
			q.transform = Transform3D(Basis.IDENTITY, spot)
			if space.intersect_shape(q, 1).is_empty():
				return spot
	return at


## Tears itself out of the floor and goes back to hanging over the bulb.
func pull_free(h: int) -> void:
	if mode[h] == Mode.STUCK:
		FX.debris(enemy.get_parent(), necks.at[h], SOIL, 12, 4.0, 0.15, -10.0, 0.6)
		Sfx.play_at("vine_lash", necks.at[h], -2.0, 0.85 + 0.1 * h)
		_vel[h] = Vector3.UP * 9.0
	if alive(h):
		set_mode(h, Mode.FREE)


func stuck_heads() -> Array:
	return [0, 1, 2].filter(func(h): return mode[h] == Mode.STUCK)


## Off it comes.
func cut(h: int) -> void:
	if not alive(h) or enemy.is_dead:
		return
	var at := necks.at[h]
	var aim := necks.aim[h]
	set_mode(h, Mode.CUT)
	hurt_by[h] = _head_hp()
	necks.head[h] = 0.0
	necks.taut[h] = 0.0
	if _gold[h]:
		_gold[h].drop()
	var limb := necks.points(h).slice(_cut_at[h]) if _cut_at[h] < HydraNecks.N - 1 else PackedVector3Array()
	_drop_head(h, at, aim, limb)
	if limb.size() > 1:
		at = limb[0]                             # it comes apart where you struck it, and the stump is that much shorter
		necks.at[h] = at
		necks.aim[h] = (limb[1] - limb[0]).normalized()
	FX.burst(enemy.get_parent(), at, SAP, 34, 6.5, 0.2, -9.0, 0.8)
	FX.debris(enemy.get_parent(), at, Color(0.33, 0.42, 0.18), 14, 4.5, 0.15, -10.0, 0.8)
	Sfx.play_at("hydra_cut", at, 3.0, [0.9, 1.1, 1.0][h])
	var home := enemy.center()
	_vel[h] = (home - at).normalized() * 9.0 + Vector3.UP * 7.0        # the stump whips back
	if enemy.model:
		(enemy.model as EnemyModel).press(4.0)
	if enemy.player_alive():
		enemy.player.add_shake(0.3)
	if heads_left() == 0:
		bloom(false)


func _drop_head(h: int, at: Vector3, aim: Vector3, limb: PackedVector3Array) -> void:
	var src := PARTS.instantiate()
	Outline.apply(src)
	var part := src.find_child("Loose%d" % h, true, false) as MeshInstance3D
	enemy.get_parent().add_child(src)
	src.global_transform = Transform3D(Basis.looking_at(-aim, Vector3.UP) if absf(aim.y) < 0.98 else Basis.IDENTITY, at)
	var away: Vector3 = (at - enemy.player.camera.global_position) * Vector3(1, 0, 1) if enemy.player else aim
	var bit := FallingPiece.spawn(enemy.get_parent(), part, null, -1, away.normalized() * 2.4 + Vector3.UP * 5.0 if limb.size() < 2 else Vector3.UP * 1.5, floor_y())
	if bit:
		bit.lay(Vector3.UP)
		enemy.get_tree().create_timer(7.0).timeout.connect(func():
			if is_instance_valid(bit):
				bit.crumble())
	if limb.size() > 1 and part:
		var own := {}
		for i in part.mesh.get_surface_count():
			var mat := part.mesh.surface_get_material(i)
			own[mat.resource_name] = mat
		HydraLimb.spawn(enemy.get_parent(), limb, own["neck%d" % h], own.get("thorn", own.get("red_thorn")), own["flesh"], floor_y())
	src.queue_free()


func regrow(h: int) -> void:
	if mode[h] != Mode.CUT:
		return
	set_mode(h, Mode.GROW)
	hurt_by[h] = 0.0
	Sfx.play_at("hydra_grow", necks.at[h], -1.0, [0.9, 1.1, 1.0][h])


func _regrow_time(h: int) -> float:
	return REGROW_HEDGED if h == FANG and hedge else REGROW


const HitFlinch := preload("res://scripts/Visual/hit_flinch.gd")
const KNOCK := 17.0                # m/s a blow gives a head that hangs free


func _head_hp() -> float:
	return enemy.health_component.MaxHealth * HEAD_HP


func _on_hurt(attack: Attack) -> void:
	if attack.status_tick or enemy.is_dead or enemy.parts.is_empty():
		return
	var at := enemy.part_struck()
	var i := enemy.parts.find(at)
	if i < 0 or i >= _part_head.size():
		return
	var h: int = _part_head[i]
	if h < 0 or not alive(h):
		return
	_jolt[h] = 1.0
	_cut_at[h] = _part_at[i]
	if HitFlinch.on and mode[h] in [Mode.IDLE, Mode.FREE] and attack.attacker is Node3D:
		# knocked aside the way your swing went, and swung back by its own neck (a striking or stuck head keeps its line)
		var away := enemy.global_position - (attack.attacker as Node3D).global_position
		away.y = 0.0
		_vel[h] += (attack.push_dir.normalized() + away.normalized() * 0.6).limit_length(1.0) * KNOCK
	hurt_by[h] += attack.damage
	if h == FANG and way_open():             # it won't come off while it is the way over the hedge
		hurt_by[h] = minf(hurt_by[h], _head_hp() * 0.99)
	if hurt_by[h] >= _head_hp():
		cut.call_deferred(h)


## A blow on the shut bulb: it glances off the rind.
func _on_blocked(at: Vector3) -> void:
	var to: Vector3 = (enemy.player.camera.global_position - at).normalized() * 0.5 if enemy.player else Vector3.ZERO
	FX.debris(enemy.get_parent(), at + to, Color(0.24, 0.27, 0.13), 6, 2.6, 0.1, -9.0, 0.5)
	Sfx.play_at("hit_stone", at, -2.0, 0.62)


## Open the bulb: every head off, or you came over the hedge.
func bloom(by_ride: bool) -> void:
	rode = by_ride
	if enemy.is_dead:
		return
	enemy.state_machine.transition_to("Bloom")


## 0 shut .. 1 open.
func open_petals(to: float) -> void:
	_petal_to = to


# ---------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	if enemy == null or enemy.is_dead or necks == null:
		return
	_t += delta
	var fast := enemy.health_component.health < enemy.health_component.MaxHealth * HEDGE_AT
	if fast and hedge == null and not want_hedge:
		want_hedge = true
	for h in 3:
		mode_t[h] += delta
		_jolt[h] = move_toward(_jolt[h], 0.0, delta * 3.0)
		_head(h, delta)
		if mode[h] != Mode.BUSY:
			glow[h] = 0.0
		if _gold[h]:
			_gold[h].on = mode[h] == Mode.STUCK
		_lights[h].light_energy = lerpf(_lights[h].light_energy, 0.45 * necks.head[h] + 3.4 * glow[h], 1.0 - exp(-9.0 * delta))
		_lights[h].global_position = necks.at[h] + necks.aim[h] * 1.1 + Vector3.UP * 0.25
	necks.petals = move_toward(necks.petals, maxf(_petal_to, 0.55 if hedge else 0.0), delta * (1.5 if _petal_to > necks.petals else 2.2))
	_beat += delta * (2.6 if necks.petals > 0.5 else 1.3)
	var b := fmod(_beat, 1.0)
	necks.heart = 1.0 + 0.09 * exp(-b * 9.0) + 0.06 * exp(-absf(b - 0.24) * 14.0)
	for h in 3:
		var u := clampf(hurt_by[h] / _head_hp(), 0.0, 1.0)
		if mode[h] == Mode.CUT:
			u = 1.0 - 0.9 * clampf(mode_t[h] / _regrow_time(h), 0.0, 1.0)
		enemy.boss_marks[h] = u
	_make_parts()
	_vine_to_ride(delta)


func _head(h: int, delta: float) -> void:
	match mode[h]:
		Mode.IDLE, Mode.FREE:
			var p := idle_pose(h)
			seek(h, p[0], p[1], p[2], 4.5 if mode[h] == Mode.IDLE else 6.0, delta)
			necks.taut[h] = move_toward(necks.taut[h], 0.0, delta * 5.0)
			necks.low[h] = move_toward(necks.low[h], 0.0, delta * 3.0)
			necks.roll[h] = lerpf(necks.roll[h], 0.1 * sin(_t * 1.3 + h), minf(delta * 4.0, 1.0))
			if mode[h] == Mode.FREE and mode_t[h] > 0.6:
				set_mode(h, Mode.IDLE)
		Mode.STUCK:
			# straining to get out: hauls back on itself in fits, and shudders under your blows
			var fit := maxf(sin(mode_t[h] * 5.2 + h), 0.0)
			fit *= fit
			var side := Vector3.UP.cross(_stuck_aim[h]).normalized()
			var shake := side * sin(_t * 41.0 + h) * (0.05 * fit + 0.16 * _jolt[h]) + Vector3.UP * (0.07 * fit)
			necks.at[h] = necks.at[h].lerp(_stuck_at[h], 1.0 - exp(-22.0 * delta))
			necks.at[h] += shake * minf(delta * 30.0, 1.0)
			necks.aim[h] = necks.aim[h].slerp(_stuck_aim[h], 1.0 - exp(-20.0 * delta)).normalized()
			necks.jaw[h] = lerpf(necks.jaw[h], 0.28 + 0.1 * fit, minf(delta * 12.0, 1.0))
			_vel[h] = Vector3.ZERO
			var pull := 1.0 if h == FANG and hedge != null else 0.0
			necks.taut[h] = move_toward(necks.taut[h], pull, delta * 4.0)
		Mode.CUT:
			var p := idle_pose(h)
			seek(h, p[0], (p[1] as Vector3) + Vector3.UP * 0.6, 0.0, 3.6, delta)
			necks.low[h] = move_toward(necks.low[h], 0.0, delta * 3.0)
			if randf() < delta * 3.0:
				FX.burst(enemy.get_parent(), necks.at[h], SAP, 3, 1.2, 0.1, -9.0, 0.5)
			if mode_t[h] >= _regrow_time(h) and enemy.state_machine.current_state is EnemyChase:
				regrow(h)
		Mode.GROW:
			var u := clampf(mode_t[h] / GROW_TIME, 0.0, 1.0)
			# a bud that swells, overshoots and splits into jaws
			necks.head[h] = 1.0 + (u - 1.0) * (u - 1.0) * (2.2 * (u - 1.0) + 1.2) if u > 0.0 else 0.0
			var p := idle_pose(h)
			seek(h, p[0], p[1], 0.9 * sin(PI * clampf((u - 0.6) / 0.4, 0.0, 1.0)), 4.0, delta)
			if u >= 1.0:
				necks.head[h] = 1.0
				set_mode(h, Mode.IDLE)


## What your blows can meet: the heads, the last of a stuck one's neck, and the bulb, which
## nothing gets through while it is shut (`shut_parts`). Behind its hedge it is out of reach.
func _make_parts() -> void:
	var out := PackedVector3Array()
	var open := {}
	var shut := {}
	_part_head.clear()
	_part_at.clear()
	for h in 3:
		if not alive(h):
			continue
		out.append(necks.at[h] + necks.aim[h] * 0.45)
		_part_head.append(h)
		_part_at.append(HydraNecks.N)
		if mode[h] == Mode.STUCK:
			open[out.size() - 1] = true
			var pts := necks.points(h)
			for k in range(NECK_FROM, pts.size() - 1):
				open[out.size()] = true
				out.append(pts[k])
				_part_head.append(h)
				_part_at.append(k)
	if hedge == null or not hedge.shut_out(enemy.player):
		var to := enemy.direction_to_player() if enemy.player else Vector3.BACK
		out.append(enemy.floor_point() + to * 0.75 + Vector3.UP * BULB_TOP)
		_part_head.append(-1)
		_part_at.append(-1)
		if necks.petals < OPEN_FROM or hedge and not enemy.exposed():
			shut[out.size() - 1] = true
	enemy.shut_parts = shut
	enemy.parts = out
	enemy.open_parts = open


# ---------------------------------------------------------------- the hedge and the way over it

func raise_hedge() -> void:
	want_hedge = false
	if hedge:
		return
	hedge = HydraHedge.new()
	enemy.get_parent().add_child(hedge)
	hedge.setup(enemy.floor_point())


func way_open() -> bool:
	return hedge != null and mode[FANG] == Mode.STUCK and riding <= 0.0


## The Fang stuck beyond the hedge with its neck pulled tight: opal sap runs up it toward the heart, it hums, and a jump
## that comes down on it goes with it. No text: the light runs the way you would go.
func _vine_to_ride(delta: float) -> void:
	if riding > 0.0:
		riding -= delta
		if enemy.player_alive():
			enemy.player.melee.keep_counter()
	var ready := way_open() and necks.taut[FANG] > 0.6
	if _blue:
		_blue.on = ready
	if ready and _sap == null:
		_sap = HydraSap.new()
		enemy.get_parent().add_child(_sap)
		_hum = AudioStreamPlayer3D.new()
		_hum.stream = preload("res://audio/sfx/enemy/hydra_hum.wav")
		_hum.bus = &"SFX"
		_hum.volume_db = -3.0
		enemy.get_parent().add_child(_hum)
		_hum.global_position = necks.at[FANG]
		_hum.play()
	elif not ready and _sap != null:
		_sap.fade()
		_sap = null
		if is_instance_valid(_hum):
			_hum.queue_free()
	if not ready:
		return
	var pts := necks.points(FANG)
	_sap.run(pts)
	var p := enemy.player
	if not enemy.player_alive() or p.is_on_floor() or hedge.inside(p.global_position):
		return
	var feet := p.global_position - Vector3.UP * Player.FEET
	for k in range(4, pts.size() - 1):
		var near := Geometry3D.get_closest_point_to_segment(feet + Vector3.UP * 0.4, pts[k], pts[k + 1])
		if near.distance_to(feet + Vector3.UP * 0.4) <= RIDE_REACH and Vector2(near.x - feet.x, near.z - feet.z).length() < RIDE_ASIDE:
			ride()
			return


## It snaps back, and you with it: over the hedge, at the heart, with a strike primed.
func ride() -> void:
	var p := enemy.player
	var c := enemy.floor_point()
	var from := p.global_position - c
	var flat := Vector3(from.x, 0.0, from.z)
	var to := flat.normalized() * 2.15
	var v := (to - flat) / RIDE_TIME
	var up := (9.8 * RIDE_TIME * RIDE_TIME * 0.5 - (from.y - Player.FEET - 0.5)) / RIDE_TIME
	riding = RIDE_TIME + 0.6
	hedge.bow()
	p.velocity.y = 0.0
	p.blow_away(v, RIDE_TIME, up)
	p.melee.carry_counter()
	Sfx.play_at("hydra_snap", p.global_position, 3.0)
	FX.burst(enemy.get_parent(), p.global_position - Vector3.UP * 0.7, OPAL, 26, 5.0, 0.16, -3.0, 0.6)
	_vel[FANG] = Vector3.UP * 14.0 - facing() * 6.0
	bloom(true)


## Throws you back out from the bulb as it shuts (no damage).
func push_out() -> void:
	var p := enemy.player
	if not enemy.player_alive():
		return
	var d := enemy.distance_to_player()
	if d > 5.5:
		return
	var away := -(enemy.global_position - p.global_position) * Vector3(1, 0, 1)
	away = away.normalized() if away.length() > 0.05 else facing()
	p.blow_away(away * 9.5, 0.55, 5.0)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 2.6, SOIL)
	p.add_shake(0.35)


func _on_killed() -> void:
	if necks:
		necks.die()
	enemy.parts = PackedVector3Array()
	enemy.open_parts = {}
	enemy.shut_parts = {}
	for g in _gold + [_blue]:
		if g:
			g.queue_free()
	if hedge and is_instance_valid(hedge):
		hedge.wither()
	if _sap and is_instance_valid(_sap):
		_sap.fade()
	if is_instance_valid(_hum):
		_hum.queue_free()


func _exit_tree() -> void:
	for n in [hedge, _sap, _hum]:
		if n != null and is_instance_valid(n) and not (n is HydraHedge and enemy.is_dead):
			n.queue_free()
