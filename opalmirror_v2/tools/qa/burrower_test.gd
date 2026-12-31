extends SceneTree
## Exercise real Burrower states away from random room geometry.
var _frame := 0
var _failed := false
var p = null
var e = null
var m = null
var hp := 0.0

func check(label: String, ok: bool) -> void:
	print("BURROWER ", "PASS " if ok else "FAIL ", label)
	_failed = _failed or not ok

func _reset() -> void:
	p.global_position = Vector3(0, 101, -2)
	p.velocity = Vector3.ZERO
	p._set_low(false)
	p._dash_ago = 99.0
	p.health_component.clear_invuln()
	hp = p.health_component.health
	m.cancel()
	m._last_move = ""
	m._counter_kind = ""
	e.global_position = Vector3(0, 100, 0)
	e._hold_t = 0.0
	e._hold_cd = 0.0
	e.attack_timer = 0.0

func _move(kind: String) -> void:
	if kind == "dash":
		p._dash_ago = 0.05
		p.health_component.grant_dash_invuln(0.15)
	if kind == "slide":
		p._set_low(true)
	if kind != "":
		m.movement(kind)

func _bite(label: String, kind: String, end: Vector3, hit: bool, counter: String, outside := false) -> void:
	_reset()
	e.state_machine.transition_to("Bite")
	var bite = e.get_node("StateMachine/Bite")
	bite.process(0.86)
	if outside:
		p.global_position.x = 3.0
	_move(kind)
	p.global_position = e.global_position + Vector3.UP + end
	bite.process(0.35)
	check(label, (p.health_component.health < hp) == hit and m._counter_kind == counter)
	bite.process(0.5)

func _test_bite() -> void:
	_reset()
	e.state_machine.transition_to("Bite")
	check("1.2 s cue", is_equal_approx(e.winding, 1.2))
	var held := []
	for i in 6:
		held.append(e.beat_hold(1.0, 1.0))
	check("poise 1, the bite keeps winding up", held == [true, false, false, false, false, false] and e.state_machine.current_state.name == "Bite")
	_bite("stand", "", Vector3.FORWARD * 2.0, true, "")
	_bite("dash into jaws", "dash", Vector3.FORWARD, true, "")
	_bite("dash through jaws", "dash", Vector3.BACK, true, "")
	_bite("dash aside", "dash", Vector3(2.0, 0, -1.0), false, "dash")
	_bite("small backstep still hit", "", Vector3.FORWARD * 3.25, true, "")
	_bite("dash back", "dash", Vector3.FORWARD * 4.2, false, "dash")
	_bite("slide underneath", "slide", Vector3.FORWARD, false, "slide")
	_bite("slide out", "slide", Vector3.FORWARD * 4.2, false, "slide")
	_bite("already safe", "dash", Vector3(4, 0, -2), false, "", true)
	_bite("walk away", "", Vector3.FORWARD * 4.2, false, "")

func _test_burrow() -> void:
	var burrow = e.get_node("StateMachine/Burrow")
	var body = e.get_node("CollisionShape3D")
	var original = body.shape
	var sink: float = burrow.windup
	_reset()
	e.state_machine.transition_to("Burrow")
	check("sink cue and ETA", is_equal_approx(e.winding, sink) and is_equal_approx(e.strike_in, sink + 2.0 / burrow.TUNNEL_SPEED + burrow.RUMBLE))
	burrow.process(sink + 0.01)
	check("tunnelling", burrow._phase == 1 and e.collision_layer == 0 and e.unstoppable and not e.beat_hold(1.0, 1.0))
	burrow.process(burrow.TUNNEL + 0.01)
	check("rumble", burrow._phase == 2)
	e.state_machine.transition_to("EnemyChase")
	check("interrupt restores body", e.collision_layer == 4 and e.collision_mask == 7 and not e.unstoppable)
	for mode in ["hit", "jump", "dash", "slide", "inside", "safe"]:
		_reset()
		p.global_position.z = -1.2
		e.state_machine.transition_to("Burrow")
		burrow.process(sink + 0.01)
		burrow.process(burrow.TUNNEL + 0.01)
		var rumble_at: Vector3 = e.global_position
		burrow.process(burrow.RUMBLE - 0.22)
		check("locked " + mode, is_equal_approx(e.strike_in, 0.22) and burrow._phase == 2)
		if mode == "safe":
			p.global_position.z = -2.5
		if mode in ["inside", "dash", "safe"]:
			_move("dash")
		elif mode in ["slide", "jump"]:
			_move(mode)
		if mode == "jump":
			p.global_position.y += 0.65
		if mode in ["dash", "safe"]:
			p.global_position.z = -3.0
		burrow.process(0.23)
		check("stays where the rumble began " + mode, e.global_position.distance_to(rumble_at) < 0.01)
		var hit: bool = mode in ["hit", "jump", "slide"]           # only a dash answers it
		var counter: String = "dash" if mode in ["dash", "inside"] else ""
		check("eruption " + mode, (p.health_component.health < hp) == hit and (p.velocity.y >= 6.0) == hit and m._counter_kind == counter)
		check("open, not Exposed " + mode, not e.exposed() and e.beat_hold(1.0, 1.0))
		burrow.process(2.15)
		check("held low " + mode, e.state_machine.current_state == burrow and body.shape.height < 1.7)
		burrow.process(0.06)
		check("recovered " + mode, e.state_machine.current_state != burrow and body.shape == original and is_equal_approx(e.body_height, 2.6) and not e.exposed())


## Runs one Sand Wave at the player standing 7 m off, stepping the wave by hand. `act` is called each step with
## the wave's eta and returns nothing; it moves the player as the case needs. Returns [hit, counter kind].
func _wave_run(act: Callable) -> Array:
	_reset()
	p.global_position = Vector3(0, 101, -7)
	var ab = e.get_node("StateMachine/SandWave")
	e.state_machine.transition_to("SandWave")
	ab.process(1.25)
	var w = ab._wave
	if w == null:
		return [false, "no wave"]
	var dt := 1.0 / 60.0
	for i in 150:
		if not is_instance_valid(w) or w._sink >= 0.0:
			break
		if m._last_move != "":
			m._last_move_ago += dt
		act.call(w.eta(p), dt)
		w._physics_process(dt)
	var out := [p.health_component.health < hp, m._counter_kind]
	ab.finish()
	if is_instance_valid(w):
		w.queue_free()
	return out


func _test_sand_wave() -> void:
	var ab = e.get_node("StateMachine/SandWave")
	_reset()
	p.global_position = Vector3(0, 101, -7)
	e.state_machine.transition_to("SandWave")
	check("wave: 1.2 s cue", is_equal_approx(e.winding, 1.2))
	ab.process(0.05)
	check("wave: strike_in counts the travel", e.strike_in > 1.2 + 4.0 / 9.0)
	e.beat_hold(1.0, 1.0)
	check("wave: a hold doesn't cut the wind-up", e.state_machine.current_state == ab and e.strike_in < 50.0)
	e.stagger(1.0, true)
	check("wave: an interrupting stagger cuts it, no wave", e.state_machine.current_state != ab and ab._wave == null)
	e._hard_stun = 0.0
	e._stun = 0.0
	e._stun_resist = 0.0
	e._hold_t = 0.0
	ab._cd = 0.0
	var r := _wave_run(func(_eta, _dt): pass)
	check("wave: standing is hit", r[0] and r[1] == "")
	var state := {"done": false}
	r = _wave_run(func(eta, _dt):
		if not state.done and eta < 0.3:
			state.done = true
			_move("jump")
			p.global_position.y += 0.7)
	check("wave: jump over it counters", not r[0] and r[1] == "jump")
	r = _wave_run(func(_eta, dt): p.global_position.x += 6.2 * dt)
	check("wave: walking sideways can't clear it", r[0])
	state = {"dir": 1.0}
	r = _wave_run(func(eta, dt):
		if eta < 0.13:
			state.dir = -1.0
		p.global_position.x += 6.2 * dt * state.dir)
	check("wave: turning back at the last moment can't clear it", r[0])
	state = {"t": -1.0}
	r = _wave_run(func(eta, dt):
		if state.t < 0.0 and eta < 0.3:
			state.t = 0.0
			_move("dash")
		if state.t >= 0.0 and state.t < 0.24:
			state.t += dt
			p.global_position.x += 10.0 * dt)
	check("wave: late dash out of the lane counters", not r[0] and r[1] == "dash")
	state = {"t": -1.0}
	r = _wave_run(func(eta, dt):
		if state.t < 0.0 and eta < 0.75:
			state.t = 0.0
			_move("dash")
		if state.t >= 0.0 and state.t < 0.24:
			state.t += dt
			p.global_position.x += 10.0 * dt)
	check("wave: an early dash is followed", r[0])
	state = {"t": -1.0}
	r = _wave_run(func(eta, dt):
		if state.t < 0.0 and eta < 0.25:
			state.t = 0.0
			_move("dash")
		if state.t >= 0.0 and state.t < 0.24:
			state.t += dt
			p.global_position.z += 10.0 * dt)
	check("wave: dashing through it hurts", r[0] and r[1] == "")
	# a wall across its path stops it
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 3, 0.4)
	col.shape = box
	wall.add_child(col)
	root.add_child(wall)
	wall.global_position = Vector3(0, 101.5, -4.0)
	_wall_pending = wall


var _wall_pending: Node3D = null

## Needs a physics frame after the wall is added, so it runs from _physics_process.
func _test_wave_wall() -> void:
	var r := _wave_run(func(_eta, _dt): pass)
	check("wave: a wall stops it", not r[0])
	_wall_pending.queue_free()
	_wall_pending = null
	var chase = e.get_node("StateMachine/EnemyChase")
	var ab = e.get_node("StateMachine/SandWave")
	_reset()
	chase._last_attack = "Bite"
	chase._follow_up = false
	e.state_machine.transition_to("EnemyChase")
	chase.process(0.1)
	check("retreat after one", e.state_machine.current_state == chase and chase._retreat > 0.0)
	_reset()
	chase._follow_up = true
	chase._retreat = 0.0
	ab._cd = 0.0
	chase.process(0.1)
	check("sometimes follow with the wave", e.state_machine.current_state == ab and not chase._follow_up)
	ab.finish()
	check("retreat after follow-up", e.state_machine.current_state == chase and chase._retreat > 0.0)
	chase._last_attack = ""
	chase._retreat = 0.0


func _test_exposure_damage() -> void:
	var source := Image.create_empty(8, 4, false, Image.FORMAT_RGBA8)
	source.fill_rect(Rect2i(1, 0, 6, 3), Color.WHITE)
	var mask: Image = e.sprite._outline_image(source, 2, 1)
	check("outline stays on each frame edge", mask.get_pixel(0, 0).a == 0.0
			and mask.get_pixel(2, 1).a == 0.0 and mask.get_pixel(3, 1).a == 1.0
			and mask.get_pixel(4, 1).a == 1.0)
	_reset()
	var before: float = e.health_component.health
	e.take_hit(load("res://scripts/Components/attack.gd").new(20.0, p, 0.0))
	var baseline: float = before - e.health_component.health
	e.health_component.clear_invuln()
	e.sprite.layers = 1                # (the 3D model hides the sprite, and a hidden one gets no line)
	e.expose_weak(2.2)
	var outline: StandardMaterial3D = e.sprite.material_overlay
	var material: StandardMaterial3D = e.sprite.material_override
	var frame: int = e.sprite.frame
	e.sprite.frame = (frame + 1) % e.sprite.hframes
	check("exposed outline follows animation", outline.albedo_color == e.EXPOSURE_COLOR and outline.uv1_offset == material.uv1_offset and not outline.no_depth_test)
	var model = e.get_node_or_null("Model")
	if model:
		e.looks._process(0.1)
		check("3D model shows the red light", e.looks.exposed_shown() == 1.0)
	e._tick_weak(2.05)
	check("outline fades with exposure still active", outline.albedo_color.a > 0.0 and outline.albedo_color.a < 1.0)
	if model:
		e.looks._process(0.3)
		check("3D light fades too", is_equal_approx(e.looks.exposed_shown(), outline.albedo_color.a))
	before = e.health_component.health
	e.take_hit(load("res://scripts/Components/attack.gd").new(20.0, p, 0.0))
	check("exposure boosts damage without hit location", baseline > 0.0 and absf(before - e.health_component.health - baseline * 1.3) < 0.01)
	e.close_weak()
	check("outline cleared", e.sprite.material_overlay == null)
	if model:
		e.looks._process(0.4)
		check("3D light cleared", e.looks.exposed_shown() == 0.0)
	e.health_component.clear_invuln()
	before = e.health_component.health
	e.take_hit(load("res://scripts/Components/attack.gd").new(20.0, p, 0.0))
	check("damage returns to normal after exposure", absf(before - e.health_component.health - baseline) < 0.01)


func _physics_process(_delta: float) -> bool:
	_frame += 1
	var game = root.get_node_or_null("Game")
	if _frame == 3:
		game.player_class = "guardian"
		game.enemy_holds = true                 # (its hold checks are about the rules before Dec 28 2026; fight_pace_test has today's)
		game.start_sandbox()
	if _frame == 50:
		p = get_first_node_in_group("Player")
		m = p.melee
		game.god = false
		p.health_component.MaxHealth = 10000.0
		p.health_component.health = 10000.0
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("burrower", [])
		# A clear floor over the dungeon: the wave rides it, and the burrow gets a full-speed approach.
		var ground := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(160, 1, 160)
		col.shape = box
		ground.add_child(col)
		root.add_child(ground)
		ground.global_position = Vector3(0, 99.5, 0)
	if _frame == 55:
		e = get_first_node_in_group("Enemy")
		_test_bite()
		_test_burrow()
		_test_sand_wave()
	if _frame == 57:
		_test_wave_wall()
		_test_exposure_damage()
		_live_next()
	elif _frame > 57:
		_live_step(_delta)
	return false


## Real burrows at a player moving with real inputs, from 10 m off, the furthest it starts from: [name, keys held, move, s before it erupts that the
## move is made, hit, counter]. Drayton, Dec 23 2026: walking on must not clear it, a dash must.
const LIVE := [
	["standing", [], "", 0.0, true, ""],
	["running away", ["forward"], "", 0.0, true, ""],
	["running away 40% faster", ["forward"], "", 0.0, true, ""],
	["running sideways", ["right"], "", 0.0, true, ""],
	["running at it", ["back"], "", 0.0, true, ""],
	["turning at the last moment", ["right"], "turn", 0.2, true, ""],
	["sliding away late", ["forward"], "slide", 0.25, true, ""],
	["jumping", ["forward"], "jump", 0.3, true, ""],
	["dashing away in time", ["forward"], "dash", 0.25, false, "dash"],
	["dashing sideways in time", ["right"], "dash", 0.15, false, "dash"],
	["dashing just after the cue starts", ["forward"], "dash", 0.34, false, "dash"],
	["dashing the moment the cue starts", ["forward"], "dash", 0.6, false, ""],
	["dashing and stopping", [], "dash", 0.55, false, ""],
	["dashing before the cue", ["forward"], "dash", 1.0, true, ""],
	["dashing long before", ["forward"], "dash", 1.3, true, ""],
	["dashing with no stamina left", ["forward"], "dash", 0.25, true, ""],
]
var _live := -1
var _live_t := 0.0
var _top := 0.0
var _live_done := false
var _under_t := 0.0
var _land_t := -1.0                 # s since the standing player was hit, until they land

func _live_next() -> void:
	for a in ["forward", "back", "left", "right", "sprint", "slide", "jump"]:
		Input.action_release(a)
	_live += 1
	if _live >= LIVE.size():
		quit(1 if _failed else 0)
		return
	_live_t = 0.0
	_live_done = false
	_under_t = 0.0
	if e.state_machine.current_state.name != "EnemyChase":
		e.state_machine.transition_to("EnemyChase")
	_reset()
	p.head.rotation = Vector3.ZERO
	# (the standing one starts nearer, so the next doesn't start where the enemy's body still was that frame)
	p.global_position = Vector3(0, 101, -9 if LIVE[_live][0] == "standing" else -10)
	root.get_node("Game").stats.move_speed = 1.4 if "faster" in LIVE[_live][0] else 1.0
	p.stamina = p._stamina_max()
	e.velocity = Vector3.ZERO
	e.state_machine.transition_to("Burrow")
	e.beat_hold(1.5, 0.0)                        # a hold from a hit as it sinks doesn't slow it underground
	for a in LIVE[_live][1]:
		Input.action_press(a)

func _live_step(delta: float) -> void:
	var c: Array = LIVE[_live]
	var burrow = e.get_node("StateMachine/Burrow")
	_live_t += delta
	if burrow._phase == 1:
		_under_t += delta
	if burrow._phase in [1, 2] and not _live_done and c[2] != "" and e.strike_in <= c[3] + 0.001:
		_live_done = true
		if "no stamina" in c[0]:
			p.stamina = 0.0                          # (it came back while the enemy tunnelled)
		if c[2] == "turn":
			Input.action_release("right")
			Input.action_press("left")
		else:
			Input.action_press("sprint" if c[2] == "dash" else c[2])
	_top = maxf(_top, p.global_position.y)
	if burrow._phase == 3 and _land_t >= 0.0:
		_land_t += delta
		if _land_t > 0.3 and p.is_on_floor() or _land_t > 4.0:
			check("live: thrown clear of it, not onto its head", absf(p.global_position.y - 101.0) < 0.2 and _top < 106.0 and e.distance_to_player() > 1.0)
			_land_t = -1.0
			_live_next()
	elif burrow._phase == 3:
		var hit: bool = p.health_component.health < hp
		print("LIVE %s: %.2f m off, %.2f s under, counter '%s'" % [c[0], e.distance_to_player(), _under_t, m._counter_kind])
		check("live: " + c[0], hit == c[4] and m._counter_kind == c[5])
		if c[0] == "standing":
			check("tunnel at readable speed", _under_t >= 0.9)
			_land_t = 0.0
		else:
			_live_next()
	elif _live_t > 8.0:
		check("live eruption timed out: " + c[0], false)
		_live_next()
