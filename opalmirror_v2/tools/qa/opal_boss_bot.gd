extends SceneTree
## A bot fights the Opalbuster boss on the island (sandbox) with real inputs: it answers each blow and beam with its own move,
## stays off the live floor with a jump and kicks between two crystals, keeps a crystal between itself and his charge and dashes
## out late, and gets off a ring before it breaks away. Prints what happens and when.
## BOT_DIVE=1: it comes down on his back off a crystal instead. BOT_BACK=1: it only ever backs away from his blows.
## BOT_MISS=0.2: it fluffs that share of its dodges. BOT_TIME: s before it gives up (default 200). BOT_SEED. BOT_HP.
## BOT_HOLD=1: with BOT_STAGE, the boss stays alive. BOT_KEEP=1: the player's health is refilled. BOT_STAGE=1|2: starts at that stage's health. BOT_BROKE=1: stamina is always 0
## while the floor is live (is it beatable for free?). BOT_AIR=1: only the floor attack's own numbers. BOT_NODASH=1.
## BOT_SHOTS=dir: a picture every BOT_EVERY frames (default 20; needs xvfb). BOT_FROM: s before the first.
## BOT_GEAR=guardian|grappler|arcanist: with an average run's gear and levels, and him as strong as on floor 6 (F1's "With average gear").
## BOT_ONLY=Duel,Ring: only these attacks, in this order. BOT_SIDE=9: filmed from this many m to the side of the two of you.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/opal_boss_bot.gd
const Setup := preload("res://tools/qa/bot_setup.gd")     # BOT_SLOP
var _late := -0.03
var _f := 0
var _t := 0.0
var _game = null
var _p = null
var _e = null
var _boss = null
var _held := {}
var _say := ""
var _hp := 0.0
var _ehp := 0.0
var _took := {}
var _dealt := {}
var _best := 0
var _done := {}
var _side := 1.0
var _miss := 0.0
var _limit := 200.0
var _end := -1.0
var _pressed := false
var _step := -1
var _air_from := -1.0
var _stuns := 0
var _dives := 0
var _shot_n := 0
var _kicks := 0
var _wall = null
var _cam: Camera3D = null


var _path = null
var _fired := {}
var _time := 0                   # frames, and how many of them: something about to land, he is near, you swing
var _threat := 0
var _near := 0
var _swing := 0
var _shots := 0
var _stood := 0                   # pillars standing, summed over every frame
var _thrown := 0
var _charges := 0
var _broken := 0
var _known := {}
var _was := ""
var _spent := {}                  # s in each state
var _blows := 0                   # aimed at you: blows of a string, runs of a charge, beams, floors
var _aimed := ""


func _env(n: String, def: float) -> float:
	return float(OS.get_environment(n)) if OS.get_environment(n) != "" else def


func _press(a: String, t: float) -> void:
	if not _held.has(a):
		Input.action_press(a)
	_held[a] = t


func _log(s: String) -> void:
	print("%6.2f  %s" % [_t, s])


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		seed(int(_env("BOT_SEED", 7)))
		_miss = _env("BOT_MISS", 0.0)
		_limit = _env("BOT_TIME", 200.0)
		_game.set_meta("ruin_seed", int(_env("BOT_SEED", 7)))
		for i in load("res://scripts/World/level_theme.gd").THEMES.size():
			if load("res://scripts/World/level_theme.gd").THEMES[i].id == "amethyst":
				_game.sandbox_theme = i
		_game.start_sandbox()
		return false
	if _f == 20:
		if OS.get_environment("BOT_GEAR") != "":
			_game.player_class = OS.get_environment("BOT_GEAR")
			Setup.begin(_game, "opalbuster_boss", int(_env("BOT_SEED", 7)))
		else:
			get_first_node_in_group("Dungeon").sandbox_boss_pit("opalbuster_boss")
		return false
	if _f < 80:
		return false
	if _f == 80:
		_p = get_first_node_in_group("Player")
		_game.god = false
		Setup.arrive(_p)
		for n in get_nodes_in_group("Enemy"):
			if n.boss:
				_e = n
			else:
				n.queue_free()
		_boss = _e.get_node("Boss")
		var hc = _e.health_component
		if _env("BOT_HP", 0.0) > 0.0:
			hc.MaxHealth = _env("BOT_HP", 0.0)
			hc.health = hc.MaxHealth
		if _env("BOT_STAGE", 0.0) > 0.0:
			hc.health = hc.MaxHealth * (1.0 - _env("BOT_STAGE", 0.0) / 3.0) - 1.0
			_boss.stage = int(_env("BOT_STAGE", 0.0)) - 1
		if OS.get_environment("BOT_ONLY") != "":
			var only: Array = Array(OS.get_environment("BOT_ONLY").split(","))
			_boss.stage = int(_env("BOT_STAGE", 0.0))
			_boss.reset_marks()
			_e.sequences = [only]
			_e._seq.clear()
		_hp = _p.health_component.health
		_ehp = hc.health
		_log("boss health %.0f, player health %.0f" % [_ehp, _hp])
	_t += delta
	if _env("BOT_STAGE", 0.0) > 0.0 and OS.get_environment("BOT_HOLD") != "":
		_e.health_component.health = maxf(_e.health_component.health, _e.health_component.MaxHealth * 0.2)
	for a in _held.keys():
		_held[a] -= delta
		if _held[a] <= 0.0:
			Input.action_release(a)
			_held.erase(a)
	if _env("BOT_SIDE", 0.0) > 0.0:
		_film()
	if OS.get_environment("BOT_SHOTS") != "":                # (drawn only when a picture is due: much faster)
		RenderingServer.render_loop_enabled = _t > _env("BOT_FROM", 0.0) and _f % int(_env("BOT_EVERY", 20)) >= int(_env("BOT_EVERY", 20)) - 2
	if OS.get_environment("BOT_SHOTS") != "" and _t > _env("BOT_FROM", 0.0) and _f % int(_env("BOT_EVERY", 20)) == 0:
		var img := root.get_texture().get_image()
		img.save_jpg("%s/%04d.jpg" % [OS.get_environment("BOT_SHOTS"), _shot_n], 0.85)
		_shot_n += 1
	if _end >= 0.0:
		_end += delta
		return _stop() if _end > 3.0 else false
	if not is_instance_valid(_e) or _e.is_dead:
		_log("dead")
		_end = 0.0
		return false
	if _t > _limit or _p.health_component.health <= 0.0:
		_log("out of time" if _t > _limit else "the player died")
		return _stop()
	_watch(delta)
	_play()
	return false


func _film() -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_p.get_parent().add_child(_cam)
		_cam.make_current()
	var a: Vector3 = _boss.middle + Vector3.UP * 1.8
	if is_instance_valid(_e):
		a = (_e.global_position + _p.global_position) * 0.5 + Vector3.UP * 1.2
	var out: Vector3 = (_p.global_position - _e.global_position).slide(Vector3.UP).normalized().cross(Vector3.UP) if is_instance_valid(_e) else Vector3.RIGHT
	var at: Vector3 = a + out * _env("BOT_SIDE", 9.0) + Vector3.UP * 3.0
	_cam.global_position = at if _cam.global_position == Vector3.ZERO else _cam.global_position.lerp(at, 0.06)
	_cam.look_at(a)


func _stop() -> bool:
	print("PILLARS  %.1f standing on average, %d grown, %d charges, %d smashed" % [float(_stood) / maxi(_time, 1), _thrown, _charges, _broken])
	print("SHARE  dodging %d%%, he is within 5 m %d%%, swinging %d%%, %d pillar shots" % [100 * _threat / maxi(_time, 1), 100 * _near / maxi(_time, 1), 100 * _swing / maxi(_time, 1), _shots])
	var pc := []
	for k: String in _spent:
		pc.append("%s %d%%" % [k, 100 * _spent[k] / maxf(_t, 0.1)])
	print("PACE  %.1f attacks at you a minute (%d and %d beams); time: %s" % [60.0 * (_blows + _shots) / maxf(_t, 0.1), _blows, _shots, ", ".join(pc)])
	print("BOT  %.1f s, stuns %d, dives %d, hits taken %s, best streak %d, damage by state %s" % [_t, _stuns, _dives, str(_took), _best, str(_dealt)])
	quit(0)
	return true


func _state() -> String:
	return String(_e.state_machine.current_state.name)


func _watch(_delta: float) -> void:
	var st := _state()
	var h: float = _p.health_component.health
	if h < _hp - 0.5:
		_took[st] = int(_took.get(st, 0)) + 1
		_log("   HIT %s for %.0f (%s) feet %.2f wall kicks %d stamina %.1f" % [_what(), _hp - h, st, _p.global_position.y - 1.0 - _boss.middle.y, _p._walljumps, _p.stamina])
	if OS.get_environment("BOT_KEEP") != "":
		_p.health_component.health = _p.health_component.MaxHealth
		h = _p.health_component.health
	_hp = h
	var eh: float = _e.health_component.health
	if eh < _ehp:
		_dealt[st] = snappedf(_dealt.get(st, 0.0) + _ehp - eh, 0.1)
	var beams: Array = _boss.beams() if _boss.has_method("beams") else []
	var soon: float = _e.strike_in
	for n in get_nodes_in_group("EnemyShot"):
		if n.has_method("eta"):
			soon = minf(soon, n.eta(_p))
	_time += 1
	var up: Array = _boss.pillars()
	_stood += up.size()
	for w in up:
		if not _known.has(w.get_instance_id()):
			_known[w.get_instance_id()] = true
			_thrown += 1
	_broken = _thrown - up.size()
	_charges += int(st == "Charge" and _was != "Charge")
	_spent[st] = snappedf(_spent.get(st, 0.0) + _delta, 0.001)
	var now = _e.state_machine.current_state
	var aim := ""
	match st:
		"Duel": aim = "d%d" % now._i
		"Charge": aim = "c%d" % now._runs if int(now._phase) < 2 else _aimed
		"Floor": aim = "f"
	if aim != "" and aim != _aimed:
		_blows += 1
	_aimed = aim
	_was = st
	_threat += int(soon < 1.2 or st == "Floor")
	_near += int(_e.distance_to_player() < 5.0)
	_swing += int(_p.melee.phase != "")
	if _log_beams(beams):
		_shots += 1
	_ehp = eh
	_best = maxi(_best, int(_p.melee.streak))
	if st == "Charge" and int(_e.state_machine.current_state._phase) == 2 and _say != "down":
		_say = "down"
		_stuns += 1
		_log("STUNNED  boss at %.0f" % eh)
	elif st == "Charge" and _say != "down" and _f % 30 == 0 and OS.get_environment("BOT_CHARGE") != "":
		var o := ""
		for w in _boss.pillars():
			o += " [%.1f,%.1f]" % [w.global_position.x - _boss.middle.x, w.global_position.z - _boss.middle.z]
		var c: Vector3 = _e.global_position - _boss.middle
		var q: Vector3 = _p.global_position - _boss.middle
		_log("   charge %d boss %.1f,%.1f me %.1f,%.1f %s" % [_e.state_machine.current_state._phase, c.x, c.z, q.x, q.z, o])
	elif st == "Floor" and int(_e.state_machine.current_state.phase) == 3 and _say != "dived":
		_say = "dived"
		_dives += 1
		_log("DIVED  boss at %.0f" % eh)
	elif st != _say and not (st == "Floor" and _say == "dived") and not (st == "Charge" and _say == "down"):
		_say = st
		_done.clear()
		_wall = null
		_log("%s  boss at %.0f stage %d walls %d marks %s dist %.1f streak %d" % [st, eh, _boss.stage, _boss.pillars().size(), str(_e.boss_marks), _e.distance_to_player(), _p.melee.streak])
	if _p.is_on_floor():
		if _air_from >= 0.0 and _t - _air_from > 1.0:
			_log("   %.2f s in the air, %d kicks" % [_t - _air_from, _kicks])
		_air_from = -1.0
		_kicks = 0
	else:
		if _air_from < 0.0:
			_air_from = _t
		_kicks = maxi(_kicks, _p._walljumps)


func _log_beams(beams: Array) -> bool:
	for b in beams:
		if b._fired >= 0.0 and not _fired.has(b.get_instance_id()):
			_fired[b.get_instance_id()] = true
			return true
	return false


func _fluff() -> bool:
	return randf() < _miss


func _look(at: Vector3, rate: float = 0.25) -> void:
	var to: Vector3 = at - _p.camera.global_position
	if Vector2(to.x, to.z).length() > 0.5:
		var head = _p.get_node("Head")
		head.global_rotation.y = lerp_angle(head.global_rotation.y, atan2(-to.x, -to.z), rate)
		_p.camera.rotation.x = lerpf(_p.camera.rotation.x, clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.7, 0.5), rate)


## Hold the keys that take you toward a world direction.
func _go(way: Vector3) -> void:
	way.y = 0.0
	if way.length() < 0.05:
		return
	var l: Vector3 = _p.get_node("Head").global_transform.basis.inverse() * way.normalized()
	if absf(l.x) > 0.35:
		_press("right" if l.x > 0.0 else "left", 0.03)
	if absf(l.z) > 0.35:
		_press("back" if l.z > 0.0 else "forward", 0.03)


func _once(key: String) -> bool:
	if _done.has(key):
		return false
	_done[key] = true
	return not _fluff()


func _dash_out(way: Vector3) -> void:
	if _p.stamina >= 1.0 and OS.get_environment("BOT_NODASH") == "":
		_held.erase("left"); _held.erase("right"); _held.erase("forward"); _held.erase("back")
		for a in ["left", "right", "forward", "back"]:
			Input.action_release(a)
		_go(way)
		_press("sprint", 0.1)


func _play() -> void:
	var st = _e.state_machine.current_state
	var me: Vector3 = _p.global_position
	var to: Vector3 = _e.global_position - me
	to.y = 0.0
	var side := to.normalized().cross(Vector3.UP)
	var hit := true
	for b in _boss.beams():
		if b._fired >= 0.0 and is_instance_valid(b.beam):
			var due: float = b.beam.eta(_p)
			_answer(["slide", "dash", "jump"][b.kind], due, "p%d" % b.get_instance_id(), b.beam.dir().cross(Vector3.UP) * signf(b.beam.speed))
			hit = hit and due > 0.6
	match String(st.name):
		"Floor":
			_floor(st)
			return
		"Charge":
			if int(st._phase) != 2:
				_charge(st)
				return
		"Break":
			if (me - _boss.middle).slide(Vector3.UP).length() > 7.5:
				_go(_around(_boss.middle))
				return
		"Duel":
			if st._i < st.plan.size():
				if OS.get_environment("BOT_BACK") != "":
					if int(st._part) < 2:
						_go(-to)
						_look(_e.global_position + Vector3.UP * 2.0)
						return
				else:
					var k: String = st.plan[st._i]
					for w in get_nodes_in_group("OpalWave"):
						if not w._met:
							_answer("jump", w.eta(_p), "w%d" % w.get_instance_id(), side)
							hit = false
					if k != "plough":
						_answer({"slam": "dash", "lunge": "slide"}[k], _e.strike_in, "c%d" % st._i, side * _side if k == "slam" else to)
					hit = hit and _e.strike_in > 0.6 and int(st._part) != 3 and (int(st._part) != 0 or k == "slam")
	_fight(to, hit)


func _answer(move: String, due: float, key: String, way: Vector3) -> void:
	if due > 90.0 or _done.has(key):
		return
	if move == "slide" and due < 0.6:
		_go(way if way.length() > 0.1 else Vector3.RIGHT)
	if due < {"slide": 0.17, "jump": 0.24, "dash": 0.2}[move]:
		if not _once(key):
			return
		_side = -_side
		if move == "dash":
			_dash_out(way)
		else:
			_press(move, 0.4 if move == "slide" else 0.25)


## Stand by a pillar that has another facing it, jump just before the floor goes live, kick, kick again off the other if it needs to.
func _floor(st) -> void:
	var me: Vector3 = _p.global_position
	if _wall == null or not is_instance_valid(_wall):
		var best := 99.0
		for w in _boss.pillars():
			var d: float = w.global_position.distance_to(me) + (0.0 if _has_pair(w) else 6.0)
			if d < best:
				best = d
				_wall = w
		if _wall == null:
			return
	if OS.get_environment("BOT_BROKE") != "" and _t > 0.0:
		_p.stamina = 0.0
	var pairs = _partner(_wall)
	var n: Vector3 = (pairs.global_position - _wall.global_position if pairs else me - _wall.global_position).slide(Vector3.UP).normalized()
	var spot: Vector3 = _wall.global_position + n * (_wall.FLAT + 0.6)
	var near: Vector3 = spot - me
	near.y = 0.0
	if _p.is_on_floor():
		if near.length() > 0.8:
			near = _around(spot)
		if near.length() > 0.12:
			_go(near)
		_look(_wall.global_position + n * 6.0 + Vector3.UP * 1.5, 0.3)
		if _e.strike_in < 0.13 and not _done.has("j"):
			_done["j"] = true
			if not _fluff():
				_press("jump", 0.4)
		return
	# in the air: the first kick on the way down, back off the same pillar; the next as we fall by the other one
	var feet: float = me.y - 1.0 - _boss.middle.y
	var left: float = st.LIVE - st._t if int(st.phase) == 1 else 0.0
	# a dash into the pillar first: it holds us up, and the kick after it hands it back (BOT_CHAIN=1: without it, just the chain)
	if _p._walljumps == 0 and _p.velocity.y < -1.0 and feet < 0.9 and OS.get_environment("BOT_CHAIN") == "" and _once("d0"):
		_dash_out(-n)
		return
	if _p.velocity.y < -2.4 and feet < 0.75 + 0.25 * _p._walljumps and left > 0.0:
		if _p._wall_normal() != Vector3.ZERO and not _held.has("jump"):
			_press("jump", 0.05)
		elif _p._walljumps > 1 and left > 0.12 and feet < 0.7 and _p.stamina >= 1.0 and _once("d"):
			_dash_out(n)
	if OS.get_environment("BOT_DIVE") != "" and _p._walljumps > 0 and int(st.phase) < 2:
		var over: Vector3 = _e.global_position - me
		over.y = 0.0
		_look(_e.global_position + Vector3.UP * 2.4, 0.5)
		_go(over)
		if over.length() > 4.0 and _once("dd"):
			_dash_out(over)
		if over.length() < 4.6 and _p.melee.phase == "" and _once("ds"):
			_p.melee.press()
		return
	if _p._walljumps % 2 == 0:
		_go(-n)
	elif pairs != null:
		_go(n)


## The way there, round the pillars and the pit's stone.
func _around(to: Vector3) -> Vector3:
	if _path == null:
		_path = load("res://scripts/Enemies/opal_path.gd").new()
		_path.setup(_p.get_world_3d(), _boss.middle, 0.42)
	var w: Vector4 = _path.way(_p.global_position, to, _boss.pillars())
	return Vector3(w.x, 0, w.z)


func _partner(w):
	for o in _boss.pillars():
		if o != w:
			if (o.global_position - w.global_position).length() < 7.0 and w.faces(o) and o.faces(w):
				return o
	return null


func _has_pair(w) -> bool:
	return _partner(w) != null


## A pillar between us, and out of the line late.
func _charge(st) -> void:
	var me: Vector3 = _p.global_position
	_look(_e.global_position + Vector3.UP * 1.5)
	if int(st._phase) == 0:
		var best := 99.0
		var goal := Vector3.INF
		for w in _boss.pillars():
			var away: Vector3 = (w.global_position - _e.global_position).slide(Vector3.UP).normalized()
			var s: Vector3 = w.global_position + away * 3.0
			if (s - _boss.middle).slide(Vector3.UP).length() > _boss.room() - 0.6:
				continue
			if s.distance_to(me) < best:
				best = s.distance_to(me)
				goal = s
		if goal != Vector3.INF and best > 0.4:
			_go(_around(goal))
		_done.clear()
		return
	if int(st._phase) == 1 and _e.strike_in < 0.4 and not _done.has("run"):
		_done["run"] = true
		if not _fluff():
			_side = -_side
			_dash_out(st._dir.cross(Vector3.UP) * _side)


func _fight(to: Vector3, hit: bool) -> void:
	var m = _p.melee
	_look(_e.global_position + Vector3.UP * 2.1)
	var edge: float = to.length() - _e.body_radius
	if edge > 1.7 and hit:
		_go(_around(_e.global_position))
	elif edge < 0.9:
		_go(-to)
	if m.phase == "wind" and (int(m.step_i) != _step or m._t < 0.02):
		_step = int(m.step_i)
		_pressed = false
		_late = Setup.late()
	if edge > 2.4 or not hit:
		return
	if m.counter_ready():
		if not _held.has("slide") and _p.is_on_floor():
			m.press()
	elif m.phase == "" and not m.armed:
		m.press()
	elif m.phase in ["active", "follow", "hold"] and m._contact_known and not _pressed and m.beat_in() <= _late:
		_pressed = true
		m.press()


## Which part of the attack is on.
func _what() -> String:
	var st = _e.state_machine.current_state
	for b in _boss.beams():
		if b._fired >= 0.0 and b._fired < b.SWEEP:
			return "beam kind %d, pillar %.1f m away, %.2f s in" % [b.kind, b.global_position.distance_to(_p.global_position), b._fired]
	if String(st.name) == "Duel" and st._i < st.plan.size():
		return st.plan[st._i]
	return ""
