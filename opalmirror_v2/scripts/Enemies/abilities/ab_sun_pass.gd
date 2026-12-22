extends EnemyAbility
class_name AbSunPass
## SCARAB SUNROLLER - Fly-bys (Dec 22 2026; Drayton: bosses that "encourage long sequences of dodging attacks, combo
## buildups, unique mechanics, and skill expression"). The Swarmer's dive grown into a run of passes: PASSES of them in a row (more as
## its health falls), each one of three attacks with its own shape, marker (SunTell), sound and move:
##   RAM    rears high, horns flung wide, a lane lit along the floor: comes straight through where you stand. Dash or
##          slide out of the lane. Touching it always hurts, as the Swarmer's dive does.
##   SHEAR  spreads out flat, hooked legs hanging in a row, a level blade of light at head height: slide (or crouch) under it. It is
##          wide, slides over after you, and is too tall to jump.
##   SLAM   balls up over a ring lit on the floor, hauls itself up and drops: jump the ring it throws out.
## Every run has all three, none twice running, and never ends on the slam. The first wind-up is WIND_STD, the rest `quick`.
## A counter primed by one dodge waits for the whole run (MeleeCombo.keep_counter), so clean dodges chain, a link each, into one
## counter; three different moves count toward Full Circle. The last pass ploughs in low and it hangs there dazed for
## skid_time: that is where the counter lands.

## Passes in a run: above two thirds of its health, above one third, below.
@export var passes: Array[int] = [3, 4, 5]
@export var quick := 0.9
@export var ram_speed := 15.0
@export var shear_speed := 13.0
## How close the ram has to come to touch you (flat, middle to middle).
@export var ram_reach := 1.5
## Half the high pass's width.
@export var shear_reach := 2.6
@export var ring_speed := 9.0
@export var ring_range := 10.0
@export var skid_time := 2.4
## Its height over the floor while it hangs dazed: in reach of any swing.
@export var skid_height := 0.3

enum Pass { RAM, SHEAR, SLAM }
enum Phase { WIND, GO, TURN, LAND, RISE, SKID, UP }

const WAVE := preload("res://scripts/World/shockwave.gd")
const CUES := {Pass.RAM: preload("res://audio/sfx/enemy/sunroller_ram.wav"),
		Pass.SHEAR: preload("res://audio/sfx/enemy/sunroller_shear.wav"),
		Pass.SLAM: preload("res://audio/sfx/enemy/sunroller_slam.wav")}
const CLIPS := {Pass.RAM: "ram_windup", Pass.SHEAR: "shear_windup", Pass.SLAM: "slam_windup"}
const CUE_LEN := 1.2              # the cues' length: a shorter wind-up plays the end of its cue
const LOCK := 0.15                # s before it leaves that its aim stops following you
const RUN_UP := 8.0               # m it wants between you before a pass
const PAST := 7.0                 # m it flies on past you, room allowing...
const PAST_LAST := 3.2            # ...and on the last pass, so you can reach it
const SHEAR_Y := 1.6              # the high pass's lower edge over the floor (the Toad tongue's and Vine whip's line)
const SLAM_FROM := 3.4            # hover height the slam drops from
const SLAM_AWAY := Vector2(3.6, 5.5)      # it comes down this far from you
const SLAM_FALL := 0.3            # s from the top to the floor
const TURN := Vector2(0.3, 1.1)    # s it takes, at least and at most, to come round to where the next pass starts
const LAND_TIME := 0.5
const RISE_TIME := 0.55
const CRASH := 0.6                # the crash clip
const GIRTH := 1.05               # radius of the way it needs, clear of walls and broken pillars
const FIRST := 1.2                # m next to where a way starts that only a line has to be clear (you may be against a wall)
const STEER := 4.5                # m/s the high pass slides over after you till it is nearly there
const GOLD := Color(1.0, 0.72, 0.28)
const SAND := Color(0.95, 0.71, 0.38)

var phase := Phase.WIND
var run: Array = []               # the passes still to come
var kind := Pass.RAM
var cleared := 0                  # passes you got a counter for, this run (tests)
var _t := 0.0
var _wind := 0.0
var _dir := Vector3.FORWARD
var _from := Vector3.ZERO
var _to_player := 0.0             # m from the start of the pass to where you stood
var _length := 0.0
var _gone := 0.0
var _judged := false
var _hover := 0.0
var _floor := 0.0
var _speed := 0.0
var _tell: SunTell = null
var _ring: Node3D = null
var _dazed := false
var _skid_v := Vector3.ZERO
var _grit := 0.0
var _mask := 0
var _spot := Vector3.ZERO         # TURN: where the next pass starts
var _first := true


func _init() -> void:
	dodged_by = []
	committed = true
	needs_sight = false
	max_range = 40.0


func enter():
	if not enemy.killed.is_connected(_on_killed):
		enemy.killed.connect(_on_killed)
	_hover = enemy.hover_height
	cleared = 0
	_first = true
	_mask = enemy.collision_mask
	run = plan(passes[_stage()])
	enemy.add_collision_exception_with(enemy.player)     # it flies through where you are, never shoves you along
	_turn()


## 0, 1, 2 as its health falls.
func _stage() -> int:
	var hp := enemy.health_component
	return clampi(int((1.0 - hp.health / hp.MaxHealth) * 3.0), 0, 2)


## n passes: all three kinds, no kind twice running, never ending on the slam (it has to come down within reach).
static func plan(n: int) -> Array:
	var out: Array = [Pass.RAM, Pass.SHEAR]
	out.shuffle()
	out.insert(randi() % 2, Pass.SLAM)
	while out.size() < n:
		var fits: Array = [Pass.RAM, Pass.SHEAR, Pass.SLAM]
		fits.erase(out[0])
		out.push_front(fits.pick_random())
	return out


## Coming round to where the next pass starts, with a clear way at you.
func _turn() -> void:
	phase = Phase.TURN
	_t = 0.0
	enemy.hover_height = _hover
	enemy.face_lock = Vector3.ZERO
	enemy.play_anim("fly", 1.2)
	if enemy.player_alive():
		_spot = start_spot(enemy, (SLAM_AWAY.x + SLAM_AWAY.y) * 0.5 if run[0] == Pass.SLAM else RUN_UP)


## The nearest place `away` m from you with nothing solid between (16 tried round you).
static func start_spot(e: Enemy, away: float) -> Vector3:
	var p := e.player.global_position
	p.y = e.floor_point().y
	var best := e.global_position
	var best_cost := INF
	for i in 16:
		var d := Vector3.BACK.rotated(Vector3.UP, TAU * i / 16.0)
		var free := clear_way(e, p, d, away + 0.6) - 0.6
		var at := p + d * maxf(free, 0.0)
		var cost := Vector2(at.x - e.global_position.x, at.z - e.global_position.z).length() + maxf(away - free, 0.0) * 6.0
		if cost < best_cost:
			best_cost = cost
			best = at
	return best


## How far something as thick as its body can go from `from` (on the floor) along `dir`, up to `want` m.
static func clear_way(e: Enemy, from: Vector3, dir: Vector3, want: float) -> float:
	var space := e.get_world_3d().direct_space_state
	var up := from + Vector3.UP * (GIRTH + 0.45)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(up, up + dir * FIRST, 1))
	if not hit.is_empty():
		return maxf(up.distance_to(hit.position) - GIRTH, 0.0)
	var ball := SphereShape3D.new()
	ball.radius = GIRTH
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = up + dir * FIRST
	q.motion = dir * maxf(want - FIRST, 0.01)
	q.collision_mask = 1
	var share: float = space.cast_motion(q)[0]
	return want if share >= 1.0 else FIRST + maxf(want - FIRST, 0.0) * share - 0.15


func _next() -> void:
	phase = Phase.WIND
	kind = run.pop_front()
	_wind = windup if _first else quick
	_first = false
	_t = 0.0
	_grit = 0.0
	enemy.kinematic = false
	enemy.flying = true
	enemy.face_lock = Vector3.ZERO
	enemy.reset_hover_base()
	enemy.hover_height = {Pass.RAM: _hover, Pass.SHEAR: SHEAR_Y + 0.35, Pass.SLAM: SLAM_FROM}[kind]
	enemy.play_attack_anim(CLIPS[kind], _wind)
	enemy.telegraph(_wind)
	play_cue(CUES[kind], -3.0, maxf(CUE_LEN - _wind, 0.0))
	_free_tell()
	_tell = SunTell.make(enemy.get_parent(), {Pass.RAM: SunTell.Kind.LANE, Pass.SHEAR: SunTell.Kind.BLADE, Pass.SLAM: SunTell.Kind.RING}[kind])
	_aim()
	_show_tell(0.0)


## Where the pass goes from here: straight through you, on past you as far as there is room.
func _aim() -> void:
	_floor = enemy.floor_point().y
	_from = Vector3(enemy.global_position.x, _floor, enemy.global_position.z)
	if enemy.player_alive():
		_dir = enemy.direction_to_player()
		_to_player = enemy.distance_to_player()
	var past := PAST_LAST if run.is_empty() else PAST
	_length = clampf(clear_way(enemy, _from, _dir, _to_player + past), 1.0, _to_player + past)


func _show_tell(u: float) -> void:
	if _tell == null:
		return
	_tell.heat(u)
	match kind:
		Pass.RAM:
			_tell.lane(_from, _dir, _length + 1.0, ram_reach * 2.0)
		Pass.SHEAR:
			_tell.blade(Vector3(enemy.global_position.x, maxf(enemy.global_position.y, _floor + SHEAR_Y) + 0.16, enemy.global_position.z) + _dir * 0.9,
					_dir, shear_reach * 2.0, 0.75)
		Pass.SLAM:
			_tell.ring(_from, 1.3 + 0.1 * sin(_t * (8.0 + 14.0 * u)))


func process(delta: float):
	_t += delta
	if phase != Phase.SKID and phase != Phase.UP and enemy.player_alive():
		enemy.player.melee.keep_counter()              # the dodges so far wait for the rest of the run
	match phase:
		Phase.WIND:
			if not enemy.player_alive():
				finish()
				return
			if _t < _wind - LOCK:
				_aim()
			elif enemy.face_lock == Vector3.ZERO:
				enemy.face_lock = _dir
			enemy.strike_in = _wind - _t + (SLAM_FALL + maxf(_to_player - 1.0, 0.0) / ring_speed if kind == Pass.SLAM
					else maxf(_to_player - _reach(), 0.0) / _pass_speed())
			var u := _t / _wind
			_show_tell(u)
			_grit -= delta
			if _grit <= 0.0:
				_grit = 0.1
				_wind_fx(u)
			if _t >= _wind:
				_go()
		Phase.GO:
			if kind == Pass.SLAM:
				enemy.strike_in = maxf(SLAM_FALL - _t, 0.0) + maxf(_to_player - 1.0, 0.0) / ring_speed
			else:
				enemy.strike_in = 99.0 if _judged else maxf(_ahead() - _reach(), 0.0) / _speed
		Phase.TURN:
			if _t >= TURN.y or (_t >= TURN.x and _flat(_spot - enemy.global_position).length() < 1.2):
				_next()
		Phase.LAND:
			enemy.strike_in = _ring.time_to_contact(enemy.player) if is_instance_valid(_ring) and enemy.player_alive() else 99.0
			if _t >= LAND_TIME:
				phase = Phase.RISE
				_t = 0.0
				enemy.flying = true
				enemy.reset_hover_base()
				enemy.hover_height = _hover
				enemy.play_anim("rise", 1.0, true)
				Sfx.play_at("whoosh_heavy", enemy.center(), -4.0, 0.7)
		Phase.RISE:
			enemy.strike_in = _ring.time_to_contact(enemy.player) if is_instance_valid(_ring) and enemy.player_alive() else 99.0
			if _t >= RISE_TIME:
				_turn()
		Phase.SKID:
			if not _dazed and _t >= CRASH:
				_dazed = true
				enemy.play_anim("stunned", 1.0, true)
			if _t >= skid_time:
				phase = Phase.UP
				_t = 0.0
				enemy.hover_height = _hover
				enemy.play_anim("rise", 1.0, true)
		Phase.UP:
			if _t >= RISE_TIME:
				finish()


func physics_process(delta: float):
	match phase:
		Phase.WIND:
			_hold_distance()
		Phase.GO:
			if kind == Pass.SLAM:
				_drop()
			else:
				_fly(delta)
		Phase.TURN:
			var way := _flat(_spot - enemy.global_position)
			enemy.move(way, minf(way.length() * 4.0, 10.0))
		Phase.SKID:
			_skid_v = _skid_v.move_toward(Vector3.ZERO, 9.0 * delta)
			enemy.move(_skid_v, _skid_v.length())
		_:
			enemy.stop()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## Winding up, it makes the room a pass needs, or comes within a jump of you for the slam.
func _hold_distance() -> void:
	var d := enemy.distance_to_player()
	var to := enemy.direction_to_player()
	if _t >= _wind - LOCK:
		enemy.stop()
	elif kind == Pass.SLAM:
		if d > SLAM_AWAY.y:
			enemy.move(to, minf((d - SLAM_AWAY.y) * 4.0, 11.0))
		elif d < SLAM_AWAY.x:
			enemy.move(-to, minf((SLAM_AWAY.x - d) * 4.0, 7.0))
		else:
			enemy.stop()
	elif d < RUN_UP:
		enemy.move(-to, minf((RUN_UP - d) * 3.0, 6.0))
	else:
		enemy.stop()


func _pass_speed() -> float:
	return shear_speed if kind == Pass.SHEAR else ram_speed


func _reach() -> float:
	return 0.7 if kind == Pass.SHEAR else ram_reach


func _wind_fx(u: float) -> void:
	var lvl := enemy.get_parent()
	match kind:
		Pass.RAM:
			FX.burst(lvl, enemy.center() + Vector3(randf_range(-1, 1), randf_range(-0.3, 0.8), randf_range(-1, 1)), GOLD, 2, 1.0 + 2.0 * u, 0.1)
		Pass.SHEAR:
			var side := _dir.cross(Vector3.UP)
			FX.debris(lvl, enemy.global_position + side * randf_range(-1, 1) * shear_reach * minf(u * 2.0, 1.0) + _dir * 0.9, SAND, 2, 0.6, 0.07)
		Pass.SLAM:
			var a := randf() * TAU
			FX.puffs(lvl, _from + Vector3(cos(a), 0.05, sin(a)) * 1.3, SAND, 2, 0.9, 0.16)


# ---------------------------------------------------------------- going

func _go() -> void:
	phase = Phase.GO
	_t = 0.0
	_gone = 0.0
	_judged = false
	enemy.winding = 0.0
	enemy.face_lock = _dir
	enemy.kinematic = true
	enemy.unstoppable = true
	enemy.collision_mask = 0                           # (its way was measured: _aim)
	_from.y = enemy.global_position.y
	_speed = _pass_speed()
	stop_cue()
	if kind == Pass.SLAM:
		enemy.play_anim("slam", 1.0, true)
		Sfx.play_at("whoosh_heavy", enemy.center(), 2.0, 0.6)
		return
	_free_tell_soon()
	enemy.play_anim("dive" if kind == Pass.RAM else "shear", 1.0, true)
	Sfx.play_at("sunroller_pass", enemy.center(), 0.0, 1.0 if kind == Pass.RAM else 1.25)


## How far ahead of its middle you are along the pass.
func _ahead() -> float:
	return (enemy.player.global_position - enemy.global_position).dot(_dir)


## Down to its height by the time it reaches you, along it past you, and up again (the last pass stays low).
func _fly(delta: float) -> void:
	_gone += _speed * delta
	var low := _floor + (SHEAR_Y if kind == Pass.SHEAR else 0.12)
	var there := maxf(_to_player * 0.62, 0.5)
	var y := lerpf(_from.y, low, smoothstep(0.0, there, _gone))
	if not run.is_empty():
		y = lerpf(y, _floor + _hover, smoothstep(_to_player + 1.5, _to_player + PAST, _gone))
	enemy.velocity = _dir * _speed + Vector3.UP * clampf((y - enemy.global_position.y) / delta, -20.0, 20.0)
	if kind == Pass.SHEAR and not _judged and enemy.player_alive() and _ahead() > 2.0:
		# it slides over after you: running to the side isn't a way out
		var side := _dir.cross(Vector3.UP)
		enemy.velocity += side * clampf((enemy.player.global_position - enemy.global_position).dot(side) * 6.0, -STEER, STEER)
	RuinFog.stir(enemy.center(), _dir * _speed, 1.4, 8.0)
	_grit -= delta
	if _grit <= 0.0:
		_grit = 0.05
		if kind == Pass.RAM:
			FX.puffs(enemy.get_parent(), Vector3(enemy.global_position.x, _floor + 0.1, enemy.global_position.z), SAND, 2, 1.2, 0.2)
		else:
			FX.debris(enemy.get_parent(), enemy.global_position + _dir.cross(Vector3.UP) * randf_range(-1, 1) * shear_reach, SAND, 2, 0.8, 0.08)
	if not _judged and enemy.player_alive():
		if kind == Pass.RAM:
			_judge_ram()
		else:
			_judge_shear()
	if _gone >= _length:
		_over()


## Contact always hurts; out of the lane by a dash or slide just before it gets there is a counter (AbDive._left_path).
func _judge_ram() -> void:
	var p := enemy.player
	var off := p.global_position - enemy.global_position
	off.y = 0.0
	if off.length() < ram_reach and p.global_position.y - 1.0 < enemy.global_position.y + enemy.body_height:
		_judged = true
		enemy.hit_player(damage_mult, 7.0)
		return
	var melee := p.melee
	if not melee.can_evade():
		return
	var was := melee.move_origin - enemy.global_position
	was.y = 0.0
	var along := was.dot(_dir)
	if along > ram_reach or along < -ram_reach or absf(was.dot(_dir.cross(Vector3.UP))) > ram_reach:
		return                                         # not there yet, or you weren't in its way
	if absf(off.dot(_dir.cross(Vector3.UP))) <= ram_reach and off.dot(_dir) > -ram_reach:
		return                                         # still in the lane
	if melee.try_evade():
		_judged = true
		_clean()


## The legs go by at SHEAR_Y (ShellBurst's halo rule): under them just now is a counter, standing is a cut.
func _judge_shear() -> void:
	if _ahead() > 0.5:
		return
	_judged = true
	var p := enemy.player
	var off := p.global_position - enemy.global_position
	if absf(off.dot(_dir.cross(Vector3.UP))) > shear_reach or off.dot(_dir) < -2.0:
		return
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var half := (body.shape as CapsuleShape3D).height * 0.5
	if body.global_position.y + half < _floor + SHEAR_Y - 0.05:
		if p.melee.try_dodge(["slide"]):
			_clean()
	else:
		enemy.hit_player(damage_mult * 0.9, 6.0)


func _clean() -> void:
	cleared += 1


func _drop() -> void:
	enemy.velocity = Vector3.DOWN * (SLAM_FROM / SLAM_FALL)
	if enemy.global_position.y <= _floor + 0.25 or _t > SLAM_FALL * 2.0:
		enemy.global_position.y = _floor + 0.02
		_slammed()


func _slammed() -> void:
	phase = Phase.LAND
	_t = 0.0
	_free_tell()
	enemy.kinematic = false
	enemy.unstoppable = false
	enemy.collision_mask = _mask
	enemy.velocity = Vector3.ZERO
	enemy.flying = false                               # on its feet until it takes off again
	enemy.play_anim("land", 1.0, true)
	var lvl := enemy.get_parent()
	var at := enemy.floor_point()
	var wave := WAVE.new()
	lvl.add_child(wave)
	wave.setup(at, ring_speed, ring_range, enemy.attack_damage * damage_mult, enemy)
	wave.set_color(GOLD)
	wave.use_shards(preload("res://assets/models/fx/sentry_shard.glb"), Color(1.0, 0.58, 0.16))
	for mmi in wave._shard_sets:
		_sandstone(mmi)
	_ring = wave
	FX.dust_ring(lvl, at, 1.6, SAND)
	FX.debris(lvl, at + Vector3.UP * 0.2, SAND, 18, 4.0, 0.16)
	Sfx.play_at("sunroller_thud", at + Vector3.UP * 0.5)
	_shake(0.4)


## The Sentry's red shards, cut from sandstone here.
static var _stone_mesh: Mesh
static func _sandstone(mmi: MultiMeshInstance3D) -> void:
	if _stone_mesh == null:
		_stone_mesh = mmi.multimesh.mesh.duplicate()
		for i in _stone_mesh.get_surface_count():
			var m := _stone_mesh.surface_get_material(i) as StandardMaterial3D
			if m == null or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				continue                               # (its outline)
			var s := StandardMaterial3D.new()
			s.albedo_color = Color(0.72, 0.5, 0.27)
			s.roughness = 1.0
			_stone_mesh.surface_set_material(i, s)
	mmi.multimesh.mesh = _stone_mesh


func _over() -> void:
	enemy.kinematic = false
	enemy.unstoppable = false
	enemy.collision_mask = _mask
	enemy.velocity = Vector3.ZERO
	enemy.reset_hover_base()
	enemy.strike_in = 99.0
	_t = 0.0
	if not run.is_empty():
		_turn()
		return
	phase = Phase.SKID
	_dazed = false
	enemy.hover_height = skid_height
	_skid_v = _dir * 3.0
	enemy.play_anim("crash", 1.0, true)
	Sfx.play_at("scarab_crash", enemy.center(), 3.0, 0.62)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 1.6, SAND)
	FX.debris(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.2, SAND, 14, 3.0, 0.14)
	_shake(0.3)


func _shake(k: float) -> void:
	if enemy.player_alive() and enemy.distance_to_player() < 14.0:
		enemy.player.add_shake(k)


func _free_tell() -> void:
	if _tell and is_instance_valid(_tell):
		_tell.queue_free()
	_tell = null


## The lane stays lit while the ram runs along it; the blade is the beetle's own now.
func _free_tell_soon() -> void:
	if _tell == null:
		return
	var t := _tell
	_tell = null
	if kind == Pass.SHEAR:
		t.reparent(enemy, true)
	var life := (_to_player - (1.4 if kind == Pass.SHEAR else -1.0)) / _speed      # (the blade goes out before it fills your view)
	t.get_tree().create_timer(maxf(life, 0.05)).timeout.connect(func() -> void:
		if is_instance_valid(t):
			t.queue_free())


func _on_killed(_e: Enemy) -> void:
	_free_tell()


func exit():
	super()
	_free_tell()
	enemy.kinematic = false
	enemy.flying = true
	enemy.hover_height = _hover
	enemy.collision_mask = _mask
	if enemy.player and is_instance_valid(enemy.player):
		enemy.remove_collision_exception_with(enemy.player)
