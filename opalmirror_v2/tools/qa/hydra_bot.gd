extends RefCounted
## Plays the Thorn Hydra with real key presses (hydra_boss_bot.gd, hydra_boss_test.gd, hydra_boss_shot.gd): answers each blow as it is due,
## and between them hacks at the nearest stuck head on the beat, or the open heart; in the last phase it jumps onto the taut neck.
## `miss`: the share of blows it answers with nothing. `ride`: it uses the neck. `idle`: only dodges.
var p = null
var e = null
var boss = null
var miss := 0.0
var ride := true
var vine := false              # hacks at the neck behind a stuck head, not at the head
var idle := false
var keep := -1                 # only hack at this head (or -1)
var _held := {}
var _seen := {}                # blow -> answered
var _pressed := false
var _step := -1
var _side := 1.0
var log_to: Callable = Callable()


func _init(player, enemy) -> void:
	p = player
	e = enemy
	boss = e.get_node("Boss")


func press(a: String, t: float) -> void:
	if not _held.has(a):
		Input.action_press(a)
	_held[a] = t


func let_go() -> void:
	for a in _held:
		Input.action_release(a)
	_held.clear()


func tick(delta: float) -> void:
	for a in _held.keys():
		_held[a] -= delta
		if _held[a] <= 0.0:
			Input.action_release(a)
			_held.erase(a)
	if not is_instance_valid(e) or e.is_dead or boss.necks == null:
		return
	var st = e.state_machine.current_state
	var b = st.next_blow() if st is AbHydra else null
	var due: float = b.eta if b else 99.0
	var look: Vector3 = e.global_position + Vector3.UP * 1.3
	var goal := -1
	var want := Vector3.INF
	if st is AbHydra:
		var best := INF
		for h in boss.stuck_heads():
			if keep >= 0 and h != keep:
				continue
			var d: float = boss.necks.at[h].distance_to(p.global_position)
			if d < best:
				best = d
				goal = h
		if boss.hedge and ride and 2 in boss.stuck_heads() and st._open_t >= 0.0:
			goal = 2
		if goal >= 0:
			look = boss.necks.at[goal] + boss.necks.aim[goal] * 0.45
			if vine:
				look = boss.necks.points(goal)[11]
			want = look
	if st is AbBloom and st._phase == 0:
		want = e.global_position + Vector3.UP * 1.25
		look = want
	if b and (due < 0.75 or goal < 0):
		look = boss.necks.at[b.heads[0]].lerp(e.global_position + Vector3.UP * 1.5, 0.5)
	_face(look)
	if b and b.state >= 1:
		_answer(b, due)
	if boss.riding > 0.4 or p._mantle_t > 0.0:
		return
	var busy: bool = due < 0.5
	if b == null or due > 0.7:
		_move(want, goal)
	if not idle:
		_hit(want if want != Vector3.INF else look, busy)


func _answer(b, due: float) -> void:
	if _seen.has(b):
		return
	var move: String = AbHydra.DODGE[b.kind]
	if move == "slide" and due < 0.5 and due > 0.2:
		press("right" if _side > 0.0 else "left", 0.08)                # (a slide needs a run-up)
	if due > {"slide": 0.16, "jump": 0.3, "dash": 0.13}[move]:
		return
	_seen[b] = true
	_side = -_side
	if randf() < miss:
		if log_to.is_valid():
			log_to.call("   (lets %s through)" % b.kind)
		return
	match move:
		"slide": press("slide", 0.35)
		"jump": press("jump", 0.3)
		"dash":
			press("right" if _side > 0.0 else "left", 0.12)
			press("sprint", 0.08)


func _face(look: Vector3) -> void:
	var to: Vector3 = look - p.camera.global_position
	if Vector2(to.x, to.z).length() < 0.4:
		return
	var head = p.get_node("Head")
	head.global_rotation.y = lerp_angle(head.global_rotation.y, atan2(-to.x, -to.z), 0.25)
	p.camera.rotation.x = lerpf(p.camera.rotation.x, clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.9, 0.6), 0.25)


func _go(at: Vector3) -> void:
	var way: Vector3 = p.get_node("Head").global_transform.basis.inverse() * (at - p.global_position)
	if absf(way.x) > 0.25:
		press("right" if way.x > 0.0 else "left", 0.03)
	if absf(way.z) > 0.25:
		press("back" if way.z > 0.0 else "forward", 0.03)


func _move(want: Vector3, goal: int) -> void:
	if want == Vector3.INF:
		var d: float = e.distance_to_player()                            # wait at a middling distance
		if d > 8.0:
			_go(e.global_position)
		elif d < 5.0:
			_go(p.global_position + (p.global_position - e.global_position))
		return
	if goal == 2 and boss.hedge and ride and boss.necks.taut[2] > 0.6:
		# onto the neck: stand beside it a little up from the jaws, and jump
		var pts = boss.necks.points(2)
		var spot: Vector3 = pts[10].lerp(pts[11], 0.5)
		var flat := Vector2(spot.x - p.global_position.x, spot.z - p.global_position.z)
		_go(Vector3(spot.x, p.global_position.y, spot.z))
		if flat.length() < 1.7 and p.is_on_floor():
			press("jump", 0.3)
		return
	var gap := Vector2(want.x - p.global_position.x, want.z - p.global_position.z).length() - 0.5
	if gap > 1.6:
		_go(want)
	elif gap < 0.7:
		_go(p.global_position * 2.0 - want)


func _hit(at: Vector3, busy: bool) -> void:
	var m = p.melee
	var gap := Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length() - 0.5
	if m.phase == "wind" and (int(m.step_i) != _step or m._t < 0.02):
		_step = int(m.step_i)
		_pressed = false
	if gap > 2.2 or busy or absf(at.y - p.global_position.y) > 1.6:
		return
	if m.counter_ready():
		if not _held.has("slide") and p.is_on_floor():
			m.press()
	elif m.phase == "" and not m.armed:
		m.press()
	elif m.phase in ["active", "follow", "hold"] and m._contact_known and not _pressed and m.beat_in() <= -0.03:
		_pressed = true
		m.press()
