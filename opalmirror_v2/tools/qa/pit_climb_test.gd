extends SceneTree
## Climbs a GENERATED fighting pit (RuinBuilder._pit) with the bot, on its own collision:
## slide under the portcullis and drop in (holding slide on landing), then floor -> pier ->
## platform 1 -> (kick, air dash) platform 2 -> (dash jump) the landing -> out of the doorway,
## for every way out of every pit on the floor.
##   godot --headless --path . -s tools/qa/pit_climb_test.gd [-- seed=N biome=grotto]
## (pit_test.gd is the hand-placed grey-box the generator's numbers came from.)
var _f := 0
var _p: Node = null
var _phase := "boot"
var _leg := 0
var _t := 0.0
var _act := {}
var _air := 0.0
var _hold := {}
var _hp0 := 0.0
var LEGS: Array = []
var _fails := 0
const FEET := 1.15

func _legs(dg: Node) -> Array:
	var b = dg.ruin_builder
	var L := []
	for sp in b.g.spaces:
		if sp.kind != "pit":
			continue
		var c: Vector3 = sp.center
		var floor_y: float = c.y
		var route_doors := []
		for rt in b.pit_routes:
			route_doors.append(rt[0])
		for d in sp.doors:
			if route_doors.has(d):
				continue
			var nrm: Vector3 = d.normal
			L.append(["in: slide under the portcullis, drop in", d.pos + nrm * 3.2, d.pos - nrm * 3.0, "slide",   # (hallways leave a doorway straight out: the first few metres are level)
				func(p: Vector3) -> bool: return Vector2(p.x - d.pos.x, p.z - d.pos.z).length() < 2.2,
				func(p: Vector3, on: bool) -> bool: return on and absf(p.y - floor_y) < 0.3])
		for rt in b.pit_routes:
			if not sp.doors.has(rt[0]):
				continue
			var d: Dictionary = rt[0]
			var tops: Array = rt[1]
			var pier: Vector3 = rt[2]
			var pier_top: float = rt[3]
			var land: Vector3 = tops[0][0]
			var p2: Vector3 = tops[1][0]
			var p1: Vector3 = tops[2][0]
			var to_pier := Vector3(pier.x - c.x, 0, pier.z - c.z).normalized()
			L.append(["out: floor -> pier (%.1f m; floor %.2f, pier top %.2f)" % [pier_top - floor_y, floor_y, pier_top], pier - to_pier * 3.0, pier, "mantle",
				func(p: Vector3) -> bool: return Vector2(p.x - pier.x, p.z - pier.z).length() < 1.9,
				func(p: Vector3, on: bool) -> bool: return on and absf(p.y - pier_top) < 0.3])
			L.append(["out: pier -> platform 1 (%.1f m)" % (float(tops[2][1]) - pier_top), Vector3(pier.x, pier_top, pier.z) - (Vector3(p1.x, 0, p1.z) - Vector3(pier.x, 0, pier.z)).normalized() * 0.4, p1, "mantle",
				func(p: Vector3) -> bool: return Vector2(p.x - p1.x, p.z - p1.z).length() < 2.6,
				func(p: Vector3, on: bool) -> bool: return on and absf(p.y - float(tops[2][1])) < 0.3])
			# jump at the wall partway round, kick off it, turn to platform 2, air dash
			var mid := p1.lerp(p2, 0.4)
			var outw := Vector3(mid.x - c.x, 0, mid.z - c.z).normalized()
			var aim := Vector3(c.x, 0, c.z) + outw * (float(sp.r) + 1.0)
			var t12 := Vector3(p2.x - p1.x, 0, p2.z - p1.z).normalized()
			L.append(["out: platform 1 -> platform 2 (kick, air dash, %.1f m up)" % (float(tops[1][1]) - float(tops[2][1])), p1 - t12 * 1.0, aim, "kickdash",
				func(p: Vector3) -> bool: return Vector3(p.x - p1.x, 0, p.z - p1.z).dot(t12) > 1.0,
				func(p: Vector3, on: bool) -> bool: return on and absf(p.y - float(tops[1][1])) < 0.3,
				p2, float(tops[1][1])])
			var t2l := Vector3(land.x - p2.x, 0, land.z - p2.z).normalized()
			L.append(["out: platform 2 -> landing (dash jump, %.1f m up)" % (float(tops[0][1]) - float(tops[1][1])), p2 - t2l * 1.0, land, "dashjump",
				func(p: Vector3) -> bool: return Vector3(p.x - p2.x, 0, p.z - p2.z).dot(t2l) > 0.4,
				func(p: Vector3, on: bool) -> bool: return on and absf(p.y - float(tops[0][1])) < 0.3,
				land])
			var nrm: Vector3 = d.normal
			L.append(["out: landing -> through the doorway", land, d.pos + nrm * 4.0, "walk",
				func(p: Vector3) -> bool: return false,
				func(p: Vector3, on: bool) -> bool: return on and Vector3(p.x - d.pos.x, 0, p.z - d.pos.z).dot(nrm) > 1.5])
	return L


func _yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


func _physics_process(delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	match _phase:
		"boot":
			if _f == 2:
				game.ruin_force_kind = "pit"
				for a in OS.get_cmdline_user_args():
					if a.begins_with("seed="):
						game.set_meta("ruin_seed", int(a.trim_prefix("seed=")))
					if a.begins_with("biome="):
						for i in LevelTheme.THEMES.size():
							if LevelTheme.THEMES[i].id == a.trim_prefix("biome="):
								game.sandbox_theme = i
			if _f == 3:
				game.start_sandbox()
			if _f == 60:
				_p = get_first_node_in_group("Player")
				var dg := get_first_node_in_group("Dungeon")
				for e in get_nodes_in_group("Enemy"):                # (a movement test: no one to fight)
					e.queue_free()
				LEGS = _legs(dg)
				print("PITCLIMB %d legs" % LEGS.size())
				if LEGS.is_empty():
					quit(1)
					return true
				_start_leg()
		"wait":
			_t += delta
			if _t > 0.25:
				_t = 0.0
				Input.action_press("forward")
				_phase = "leg"
		"report":
			_t += delta
			if _t > 0.3:
				var L: Array = LEGS[_leg]
				var lost: float = (_hp0 - float(_p.health_component.health)) / float(_p.health_component.MaxHealth) * 100.0
				print("PITCLIMB %-58s %s (%.1f s, lost %.0f%% health, stamina %.1f%s)" % [L[0], _act.result, float(_act.time), lost, float(_p.stamina), _act.get("why", "")])
				if _act.result != "OK  ":
					_fails += 1
				_next()
		"leg":
			_t += delta
			_ticks()
			var p: Vector3 = _p.global_position - Vector3.UP * FEET          # (feet)
			var h: float = p.y
			var L: Array = LEGS[_leg]
			var on: bool = _p.is_on_floor()
			if not on:
				_air += delta
			var trig: bool = (L[4] as Callable).call(p)
			if OS.get_environment("PITC_DEBUG") != "" and _leg == int(OS.get_environment("PITC_DEBUG")) and _f % 4 == 0:
				print("  t %.2f p %s on %s v %.1f vy %.1f slide %s hp %.0f" % [_t, str(p.snapped(Vector3.ONE * 0.01)), str(on), Vector2(_p.velocity.x, _p.velocity.z).length(), _p.velocity.y, str(Input.is_action_pressed("slide")), float(_p.health_component.health)])
			match String(L[3]):
				"slide":
					if trig:
						Input.action_press("slide")                  # (and held through the landing)
				"mantle":
					var stalled: bool = _t > 0.35 and Vector2(_p.velocity.x, _p.velocity.z).length() < 0.5
					if not _act.has("jump") and on and (trig or stalled):
						_tap("jump")
						_act.jump = true
					elif _act.has("jump") and not on and not _hold.has("jump") and not _p._ledge(_ahead()).is_empty():
						_tap("jump")                                # (again at the ledge: a mantle takes a press)
				"kickdash":
					if _air > 0.0 and not _act.has("kick"):
						Input.action_press("left")                   # (the wall is on your left, going round)
					else:
						Input.action_release("left")
					var stalled_k: bool = _t > 0.35 and Vector2(_p.velocity.x, _p.velocity.z).length() < 0.5
					if not _act.has("jump") and on and (trig or stalled_k):
						_tap("jump")
						_act.jump = true
					elif _act.has("jump") and not _act.has("kick") and not on and not _hold.has("jump") and _p.velocity.y < 1.5 and _p._wall_normal() != Vector3.ZERO:
						_tap("jump")
						_act.kick = true
					elif _act.has("kick") and not _act.has("dash") and _p.velocity.y < 1.0 and not _hold.has("jump"):
						_tap("sprint")
						_act.dash = true
					var p2: Vector3 = L[6]
					if _act.has("kick") and Vector2(p.x - p2.x, p.z - p2.z).length() > 1.0:
						(_p.get_node("Head") as Node3D).rotation.y = _yaw_to(p, p2)      # turn to platform 2, and stay on it: rough rock throws you off at any angle
					if _act.has("dash") and not _hold.has("sprint") and Vector2(p.x - p2.x, p.z - p2.z).length() < 2.0 and h > float(L[7]) + 0.1:
						Input.action_release("forward")             # over the platform (not below its edge, where you mantle): brake
						Input.action_press("back")
				"dashjump":
					var ex: Vector3 = L[6]
					if not _act.has("dash") and trig:
						_tap("sprint")
						_act.dash = _t
					elif _act.has("dash") and not _act.has("jump") and _t > float(_act.dash) + 0.06:
						_tap("jump")
						_act.jump = true
					elif _act.has("jump") and not on and Vector2(p.x - ex.x, p.z - ex.z).length() < 4.5:
						Input.action_release("forward")             # over the landing: brake
						Input.action_press("back")
			if (L[5] as Callable).call(p, on) and (_air > 0.15 or String(L[3]) == "walk"):
				_act.result = "OK  "
				_act.time = _t
				_t = 0.0
				_phase = "report"
			elif _t > 8.0 or (String(L[3]) in ["kickdash", "dashjump", "mantle"] and on and _air > 0.15):
				_act.result = "FAIL"
				_act.time = _t
				_act.why = ", ended at %s feet %.2f, did %s" % [str(Vector3(snappedf(p.x, 0.1), 0, snappedf(p.z, 0.1))), h, str(_act.keys())]
				_t = 0.0
				_phase = "report"
	return false


func _next() -> void:
	_leg += 1
	if _leg >= LEGS.size():
		print("PITCLIMB done: %d of %d legs failed" % [_fails, LEGS.size()])
		quit(0 if _fails == 0 else 1)
		return
	_start_leg()


func _start_leg() -> void:
	for a in ["forward", "back", "left", "right", "jump", "sprint", "slide"]:
		Input.action_release(a)
	_hold.clear()
	_act = {}
	_air = 0.0
	_t = 0.0
	var L: Array = LEGS[_leg]
	var s: Vector3 = L[1]
	_p.global_position = s + Vector3.UP * (FEET + 0.05)
	_p.velocity = Vector3.ZERO
	(_p.get_node("Head") as Node3D).rotation.y = _yaw_to(s, L[2])
	_p.stamina = _p._stamina_max()
	_p.health_component.health = _p.health_component.MaxHealth
	_hp0 = float(_p.health_component.health)
	_phase = "wait"


## Which way the player is looking, flat (Player._ledge takes it).
func _ahead() -> Vector2:
	var f: Vector3 = -(_p.get_node("Head") as Node3D).global_transform.basis.z
	return Vector2(f.x, f.z).normalized()


func _tap(a: String) -> void:
	Input.action_press(a)
	_hold[a] = 16 if a == "jump" else 2          # (letting go of jump early cuts the jump short; a kick is a fresh press)


func _ticks() -> void:
	for a in _hold.keys():
		_hold[a] -= 1
		if _hold[a] <= 0:
			Input.action_release(a)
			_hold.erase(a)



