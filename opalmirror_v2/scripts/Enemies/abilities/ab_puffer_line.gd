extends AbPuffer
class_name AbPufferLine
## SPOREMOTHER - Pod line. She breathes out a canopy of pods strung together at head height, from her over you and on past you,
## then it goes off row by row, toward you: slide under it as it comes. It swings round after you until LOCK s before it
## reaches you, and is wider than you can run out of in that time; it hangs too high and too deep to jump. Crouching is safe
## but leaves nothing on you.

const CUE := preload("res://audio/sfx/enemy/mother_line.wav")
const FIRST := [1.15, 1.0, 0.95]  # s of wind-up, by stage
const AGAIN := 0.75                # ...and of the next canopy's
const CUE_LEN := 1.35
const SPEED := 9.0                # m/s it goes off at
const Y := 1.78                   # m over the floor its pods hang at
const LOW := 1.45                 # it hurts from here up (a slide and a crouch are under it)
const ROW := 0.95                 # m between rows
const SIDES := [-1.25, 0.0, 1.25]
const HALF := 1.75                # m either side that it catches you
const SLIDE_OUT := 1.6            # ...and a slide that carried you this far out from under it still counts
const START := 1.4                # m from her that it begins
const PAST := 2.4                 # m it goes on past you
const LOCK := 0.25
const ROOM := 3.5                 # m she wants between you before it goes off

enum Phase { WIND, GO }
var phase := Phase.WIND
var to_go := 1
var _wind: float = FIRST[0]
var _dir := Vector3.FORWARD
var _len := 8.0
var _floor := 0.0
var _yours := 0.0                 # the floor under you: the pit has steps, and the canopy climbs with them
var _from := Vector3.ZERO
var _judged := false
var _root: Node3D
var _pods: Array[MeshInstance3D] = []
var _threads: Array[MeshInstance3D] = []
var _gone := -1                   # rows gone off


func _init() -> void:
	super()
	dodged_by = ["slide"]
	windup = FIRST[0]


func enter():
	var b := boss()
	to_go = PufferBoss.LINES[mini(b.stage, 2)] if b.opening else PufferBoss.LINES_LATER
	_wind = FIRST[mini(b.stage, 2)]
	_open()


func _open() -> void:
	phase = Phase.WIND
	_t = 0.0
	_judged = false
	_gone = -1
	to_go -= 1
	enemy.stop()
	enemy.play_attack_anim("line", _wind)
	enemy.telegraph(_wind)
	play_cue(CUE, -2.0, maxf(CUE_LEN - _wind, 0.0))
	_aim()
	_build()
	_place(0.0)


func _aim() -> void:
	_floor = enemy.floor_point().y
	_yours = _floor
	if enemy.player_alive():
		var p := enemy.player.global_position
		var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 6.0, 1)
		var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			_yours = hit.position.y
	_from = Vector3(enemy.global_position.x, _floor, enemy.global_position.z)
	if enemy.player_alive() and to_you().length() > 0.3:
		_dir = to_you().normalized()


func _reach_at() -> float:
	return to_you().dot(_dir) if enemy.player_alive() else 4.0


func step(_delta: float) -> void:
	match phase:
		Phase.WIND:
			enemy.strike_in = _wind - _t + maxf(_reach_at() - START, 0.0) / SPEED
			_aim()
			_place(_t / _wind)
			if _t >= _wind:
				phase = Phase.GO
				_t = 0.0
				enemy.winding = 0.0
				Sfx.play_at("whoosh_heavy", enemy.center(), -2.0, 1.2)
				if to_go == 0:
					boss().call_web(maxf(_reach_at() - START, 0.0) / SPEED)
		Phase.GO:
			var front := START + _t * SPEED
			var eta := (_reach_at() - front) / SPEED
			enemy.strike_in = maxf(eta, 0.0) if not _judged else 99.0
			if not _judged and eta > LOCK:
				_aim()
			_place(1.0)
			_go_off(front)
			if not _judged and eta <= 0.0:
				_judge()
			if front > _len + 0.5:
				_clear()
				if to_go > 0:
					_wind = AGAIN
					_open()
				else:
					done()


func _judge() -> void:
	_judged = true
	if not enemy.player_alive():
		return
	var p := enemy.player
	var off := to_you()
	var aside := absf(off.dot(_dir.cross(Vector3.UP)))
	if aside > HALF + SLIDE_OUT or off.dot(_dir) > _len + 0.4:
		return
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var top := body.global_position.y + (body.shape as CapsuleShape3D).height * 0.5
	if top < _yours + LOW:
		if p.melee.try_dodge(["slide"], 0.6):
			boss().dodged(p.global_position + Vector3.UP * 0.6 + _dir * 0.5, 1)
	elif aside <= HALF:
		enemy.hit_player(damage_mult, 5.0)


# ---------------------------------------------------------------- the canopy

func _build() -> void:
	_clear()
	_len = clampf(_reach_at() + PAST, 6.0, 15.0)
	_len = maxf(PufferBoss.head_way(enemy, Vector3(_from.x, maxf(_floor, _yours), _from.z), _dir, _len), 3.0)
	_root = Node3D.new()
	enemy.get_parent().add_child(_root)
	var rows := int((_len - START) / ROW) + 1
	var thread := BoxMesh.new()
	thread.size = Vector3(0.014, 0.014, 1.0)
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = SporeWeb.COLOR.darkened(0.35)
	thread.material = tm
	for r in rows:
		for s in SIDES:
			var pod := MeshInstance3D.new()
			pod.mesh = FlyingSpore.mesh_of()
			pod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_root.add_child(pod)
			_pods.append(pod)
		for q in 5:                                       # two across the row, three back to the last one
			var th := MeshInstance3D.new()
			th.mesh = thread
			th.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_root.add_child(th)
			_threads.append(th)


## The rows roll out of her mouth one after another and settle at head height; then they swell, those about to go off most.
func _place(u: float) -> void:
	if not is_instance_valid(_root):
		return
	var rows := _pods.size() / 3
	var side := _dir.cross(Vector3.UP)
	var mouth: Vector3 = enemy.model.bone_point("Mouth", enemy.center()) if enemy.model else enemy.center()
	var front := START + _t * SPEED if phase == Phase.GO else -99.0
	var eyes: Vector3 = enemy.player.camera.global_position if enemy.player_alive() else mouth
	for r in rows:
		var out := smoothstep(0.0, 1.0, clampf((u - 0.12 - 0.5 * float(r) / rows) / 0.3, 0.0, 1.0))
		for k in 3:
			var i := r * 3 + k
			var home := _from + _dir * (START + ROW * r) + side * float(SIDES[k])
			home.y = lerpf(_floor, _yours, clampf((START + ROW * r) / maxf(_reach_at() - 0.8, 1.0), 0.0, 1.0)) + Y + 0.07 * sin(Time.get_ticks_msec() * 0.004 + r * 0.9 + k * 2.0) - (0.1 if k == 1 else 0.0)
			var pod := _pods[i]
			pod.visible = out > 0.01 and r > _gone
			pod.global_position = mouth.lerp(home, out)
			var near := 1.0 - clampf((START + ROW * r - front) / 2.5, 0.0, 1.0) if phase == Phase.GO else 0.0
			# (small right by your eyes: you must see what comes next past it)
			var eye := clampf(eyes.distance_to(pod.global_position) / 2.2, 0.35, 1.0)
			pod.scale = Vector3.ONE * (0.4 + 1.0 * out + 0.4 * u + 1.1 * near) * eye
		for q in 5:
			var th := _threads[r * 5 + q]
			var a: MeshInstance3D = _pods[r * 3 + (q if q < 2 else q - 2)]
			var b: MeshInstance3D = _pods[r * 3 + q + 1] if q < 2 else (_pods[(r - 1) * 3 + q - 2] if r > 0 else null)
			th.visible = b != null and a.visible and b.visible and out > 0.5
			if th.visible:
				var d := b.global_position - a.global_position
				if d.length() > 0.05:
					th.global_transform = Transform3D(Basis.looking_at(d.normalized()).scaled_local(Vector3(1, 1, d.length())), (a.global_position + b.global_position) * 0.5)


func _go_off(front: float) -> void:
	var rows := _pods.size() / 3
	while _gone + 1 < rows and START + ROW * (_gone + 1) <= front:
		_gone += 1
		for k in 3:
			var at := _pods[_gone * 3 + k].global_position
			FX.puffs(enemy.get_parent(), at, SporeWeb.COLOR, 5, 1.7, 0.3, 0.0, 0.32)
			FX.burst(enemy.get_parent(), at, Color(0.85, 1.0, 0.55), 3, 3.5, 0.08, -2.0, 0.25)
		Sfx.play_at("pod_pop", _pods[_gone * 3 + 1].global_position, 0.0, 0.85 + 0.05 * _gone)


func _clear() -> void:
	if is_instance_valid(_root):
		_root.queue_free()
	_root = null
	_pods.clear()
	_threads.clear()


func exit():
	super()
	_clear()


## With you right under her it would go off over you the moment it started, faster than a slide gets clear: she draws back first.
func physics_process(_delta: float) -> void:
	var gap := to_you() if enemy.player_alive() else Vector3.ZERO
	if phase == Phase.WIND and _t < _wind - 0.15 and gap.length() > 0.1 and gap.length() < ROOM:
		enemy.move(-gap, minf((ROOM - gap.length()) * 4.0, 4.5))
	else:
		enemy.stop()
