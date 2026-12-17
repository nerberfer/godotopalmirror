extends SceneTree
## Movement test: how much height scripted wall jumps can gain in the sandbox movement range.
##   same_wall: facing one tall wall, jump into it and keep pressing jump (the "climb a wall" exploit)
##   corridor:  between two walls 3.7 m apart, jumping and switching sides each time (intended use)
## Prints max height gained, wall jumps made and stamina left for each.
var _f := 0
var _d: Node = null
var _p: Node = null
var _scen := ["same_wall", "corridor"]
var _cur := ""
var _t := 0.0
var _y0 := 0.0
var _ymax := 0.0
var _side := 1
var _next_jump := 0.0
var _phase := "boot"
const O := Vector3(3000, 0, 3000)
const DUR := 6.0

func _physics_process(delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	match _phase:
		"boot":
			if _f == 3:
				game.start_sandbox()
			if _f == 40:
				_d = get_first_node_in_group("Dungeon")
				_p = get_first_node_in_group("Player")
				_d.sandbox_movement_range()
				_phase = "start"
		"start":
			if _scen.is_empty():
				quit(0)
				return true
			_cur = _scen.pop_front()
			_release_all()
			_p.velocity = Vector3.ZERO
			if _p.has_method("_stamina_max"):
				_p.stamina = _p._stamina_max()
			var head := _p.get_node("Head") as Node3D
			if _cur == "same_wall":
				_p.global_position = O + Vector3(118.4, 1.2, 0)     # inner face of the east boundary wall is x=119
				head.rotation.y = -PI / 2                         # look +x, at the wall
			else:
				_p.global_position = O + Vector3(74, 1.2, 62)       # corridor walls at x = 74 -/+ 1.85
				head.rotation.y = PI                              # look +z, along the corridor
			if OS.get_environment("QA_PERKS") != "":
				# geared up: Wall runner boots (5 wall jumps) + double jump
				game.stats.wall_jumps = 5
				game.stats.double_jump = true
			_t = 0.0
			_next_jump = 0.05
			_side = 1
			_y0 = _p.global_position.y
			_ymax = _y0
			_phase = "run"
		"run":
			_t += delta
			_ymax = maxf(_ymax, _p.global_position.y)
			Input.action_release("jump")
			if _cur == "same_wall":
				Input.action_press("forward")
			else:
				Input.action_press("forward")
				Input.action_press("left" if _side > 0 else "right")
				Input.action_release("right" if _side > 0 else "left")
			# jump off the ground once, then only when touching a wall and no longer rising fast
			var touching: bool = _p._wall_normal() != Vector3.ZERO and not _p.is_on_floor()
			# also use the air jump near the top of each kick, like a player climbing would
			var air_jump: bool = not touching and not _p.is_on_floor() and _p.velocity.y < 0.5 and int(_p._air_jumps) > 0
			if _t >= _next_jump and (_t < 0.2 or (touching and _p.velocity.y < 1.5) or air_jump):
				Input.action_press("jump")
				_next_jump = _t + 0.12
				if _t > 0.2 and touching:
					_side = -_side
			if _t >= DUR:
				print("WALLJUMP %-10s height gained %.1f m   wall jumps %d   stamina left %.1f" % [_cur, _ymax - _y0, int(_p._walljumps), float(_p.get("stamina") if _p.get("stamina") != null else -1.0)])
				_release_all()
				_phase = "start"
	return false

func _release_all() -> void:
	for a in ["forward", "back", "left", "right", "jump", "sprint"]:
		Input.action_release(a)
