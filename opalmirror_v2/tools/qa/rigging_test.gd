extends SceneTree
## A floor's stone stands (RuinRigging), as a class with no hook (the Guardian): the enemy on top starts and stays there, reaches
## you on the ground with something, and you can get up to it with a run, a jump and a pull-up (off the bridge, over its rail, for a
## chasm's pier). Every hanging fire bowl also catches the hook. Exits 1 if anything fails.
## QA_FLOOR (default 1), QA_SEED (default 4), QA_KIND (default great): that floor has a pier and a block.
## godot --headless --path . --fixed-fps 60 -s tools/qa/rigging_test.gd
const FIGHT := 14.0
const CLIMB := 9.0
var _f := 0
var _p: Node = null
var _d: Node = null
var _todo: Array = []
var _top := Vector3.ZERO
var _kind := ""
var _room := {}
var _who: Node = null
var _phase := "boot"
var _t := 0.0
var _hurt := 0.0
var _hits := 0
var _acts := {}
var _bad := 0
var _best := -99.0
var _air := 0
var _pier := false           # over the drop, and
var _from := 0.0             # how far off the bridge's middle


func _env(k: String, other: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else other


func _ok(yes: bool, what: String) -> void:
	print("RIGGING %s %s" % ["ok  " if yes else "FAIL", what])
	if not yes:
		_bad += 1


func _physics_process(delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if _phase == "boot":
		if _f == 3:
			game.dev_floor = int(_env("QA_FLOOR", "1"))
			game.set_meta("ruin_seed", int(_env("QA_SEED", "4")))
			game.ruin_force_kind = _env("QA_KIND", "great")
			game.start_run_as("guardian")
		if _f == 90:
			_p = get_first_node_in_group("Player")
			_d = get_first_node_in_group("Dungeon")
			var space: PhysicsDirectSpaceState3D = _p.get_world_3d().direct_space_state
			var held := 0
			var bowls := get_nodes_in_group("SwingBowl")
			for b: Node3D in bowls:
				var q := PhysicsRayQueryParameters3D.create(b.global_position + Vector3(0.9, -3.0, 0.3), b.global_position, 1 | 32)
				var hit := space.intersect_ray(q)
				if hit and hit.collider == b:
					held += 1
				else:
					print("  missed: %s at %s, met %s" % [_d.ruin.spaces.filter(func(s): return Geometry2D.is_point_in_polygon(Vector2(b.global_position.x, b.global_position.z), s.poly)).map(func(s): return [s.kind, b.global_position - s.center]), b.global_position, hit.get("position")])
			_ok(held > 0 and held >= bowls.size() - 2, "%d of %d fire bowls catch a hook from below" % [held, bowls.size()])
			for grp: String in _d.ruin_builder.roosts:
				for top: Vector3 in _d.ruin_builder.roosts[grp]:
					_todo.append([top, _d.ruin.spaces[int(grp.substr(1))]])
			_ok(not _todo.is_empty(), "%d stone stands" % _todo.size())
			_phase = "next"
		return false
	_t += delta
	match _phase:
		"next":
			if _todo.is_empty():
				print("RIGGING %s" % ("PASS" if _bad == 0 else "%d FAILED" % _bad))
				quit(1 if _bad else 0)
				return true
			var job: Array = _todo.pop_front()
			_top = job[0]
			var s: Dictionary = job[1]
			_kind = s.kind
			_room = s
			_who = null
			for e in get_nodes_in_group("Enemy"):
				if Vector2(e.global_position.x - _top.x, e.global_position.z - _top.z).length() < 1.6 and e.global_position.y > _top.y - 1.0:
					_who = e
				else:
					e.process_mode = Node.PROCESS_MODE_DISABLED
			if _who == null:                             # (nobody was dealt to it: put one there)
				_who = load("res://scenes/enemies/%s.tscn" % ("sand_sentry" if _d.ruin.biome == "sandstone" else "vine_lasher")).instantiate()
				_d.add_child(_who)
				_who.global_position = _top + Vector3.UP * (_who.global_position.y - _who.floor_point().y)
			_place(s)
			_t = 0.0
			_hits = 0
			_acts.clear()
			_hurt = _p.health_component.health
			_phase = "fight"
			_who.process_mode = Node.PROCESS_MODE_INHERIT
		"fight":
			_p.velocity = Vector3.ZERO
			if _p.health_component.health < _hurt:
				_hits += 1
			_p.health_component.health = _p.health_component.MaxHealth
			_hurt = _p.health_component.health
			_acts[String(_who.state_machine.current_state.name)] = true
			if _t > FIGHT:
				_ok(_who.global_position.y > _top.y - 0.2, "%s stays up on its stand in the %s" % [_who.display_name, _kind])
				_ok(_hits > 0, "%s reaches you from up there: %d hits in %d s (%s)" % [_who.display_name, _hits, FIGHT, ", ".join(_acts.keys())])
				_who.queue_free()
				_place(_room)                           # (it may have knocked you off the bridge)
				_phase = "climb"
				_t = 0.0
				_best = -99.0
				game.god = true
		"climb":
			var to: Vector3 = _top - _p.global_position
			to.y = 0.0
			_p.head.global_rotation.y = atan2(-to.x, -to.z)
			var up: float = _p.global_position.y - 1.0 - _top.y
			_best = maxf(_best, up)
			if to.length() < 1.7 and _p.is_on_floor() and up > -0.2:
				_release()
				_ok(true, "a hookless class gets up on the %s's stand (%.1f s)" % [_kind, _t])
				_phase = "next"
				return false
			Input.action_press("forward")
			# off the ground close by it (0.9 m short of a bridge's rail), and once more in the air to pull yourself up
			_air = 0 if _p.is_on_floor() else _air + 1
			var go: bool = to.length() < (_from + 0.1 if _pier else 3.6)
			if (_p.is_on_floor() and go) or (_air > 18 and _air % 6 == 0):
				Input.action_press("jump")
			elif _air % 6 == 3 and _air > 18 or _air == 16:
				Input.action_release("jump")
			if OS.get_environment("QA_TRACE") != "" and int(_t * 60.0) % 6 == 0:
				print("TRACE %.2f off %.2f up %.2f floor %s air %d" % [_t, to.length(), up, _p.is_on_floor(), _air])
			if _t > CLIMB:
				_release()
				_ok(false, "a hookless class gets up on the %s's stand (feet got to %.2f m of its top, %.1f m off)" % [_kind, _best, to.length()])
				_phase = "next"
	return false


func _release() -> void:
	Input.action_release("forward")
	Input.action_release("jump")


## On the ground 6 m from the stand, or in the middle of the bridge beside a pier.
func _place(s: Dictionary) -> void:
	var c: Vector3 = s.center
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -float(s.angle))
	_pier = false
	var at: Vector3 = _top + (c - _top).slide(Vector3.UP).normalized() * 6.0
	if s.kind == "chasm" and absf((_top - c).dot(ax)) < float(s.gap) * 0.5:
		at = c + ax * (_top - c).dot(ax)
		_pier = true
		_from = (_top - at).slide(Vector3.UP).length()
		at -= (_top - at).slide(Vector3.UP).normalized() * 0.6          # (a run-up)
	at.y = c.y + 1.15
	_p.global_position = at
	_p.velocity = Vector3.ZERO
