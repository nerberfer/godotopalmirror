extends SceneTree
## Movement calibration: how far each move carries you on flat ground, in the sandbox
## movement range's open field. Distance is measured from take-off to where you come back
## down through take-off height (so it's the reach for a same-height gap). Used to size
## vault gaps (JumpPuzzle).
##   run_jump        run, jump
##   dash_jump       run, ground dash, jump during the dash
##   dash_jump_air   ... + air dash at the top of the jump
##   slide_jump      run, slide, jump out of the slide
##   crouch_jump     crouch-walk, jump (what you get if you don't slide through a duct)
## Usage: godot --headless --path . -s tools/qa/reach_test.gd
var _f := 0
var _d: Node = null
var _p: Node = null
var _scen := ["run_jump", "dash_jump", "dash_jump_air", "slide_jump", "crouch_jump"]
var _cur := ""
var _t := 0.0
var _phase := "boot"
var _x := 0.0
var _take: Vector3 = Vector3.INF
var _air_t := 0.0
var _peak := 0.0
var _done_air := false
var _v0 := 0.0
const O := Vector3(3000, 0, 3000)
const RUN := 1.0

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
			_x += 6.0
			_p.global_position = O + Vector3(-30.0 + _x, 1.2, -50)
			_p.velocity = Vector3.ZERO
			_p.stamina = _p._stamina_max()
			(_p.get_node("Head") as Node3D).rotation.y = 0.0     # look -z
			_t = 0.0
			_take = Vector3.INF
			_done_air = false
			_phase = "settle"
		"settle":
			_t += delta
			if _t > 0.3:
				_t = 0.0
				_phase = "run"
		"run":
			_t += delta
			Input.action_press("forward")
			if _cur == "crouch_jump":
				Input.action_press("slide")
			var go := _t >= RUN
			match _cur:
				"run_jump", "crouch_jump":
					if go:
						if _cur == "crouch_jump":
							Input.action_release("slide")
						Input.action_press("jump")
				"dash_jump", "dash_jump_air":
					if go and _t < RUN + 0.05:
						Input.action_press("sprint")
					elif _t >= RUN + 0.06:
						Input.action_release("sprint")
						Input.action_press("jump")
				"slide_jump":
					if go and _t < RUN + 0.15:
						Input.action_press("slide")
					elif _t >= RUN + 0.15:
						Input.action_press("jump")
			if _take == Vector3.INF and _p.velocity.y > 2.0 and _t > 0.5:      # the actual jump
				_take = _p.global_position
				_peak = _take.y
				_v0 = Vector2(_p.velocity.x, _p.velocity.z).length()
				_air_t = 0.0
				Input.action_release("sprint")
				Input.action_release("slide")
			if _take != Vector3.INF:
				_air_t += delta
				_peak = maxf(_peak, _p.global_position.y)
				if _cur == "dash_jump_air" and not _done_air and _p.velocity.y < 0.3:
					Input.action_press("sprint")
					_done_air = true
				elif _done_air:
					Input.action_release("sprint")
				if _p.global_position.y <= _take.y and _air_t > 0.1:
					var d := Vector2(_p.global_position.x - _take.x, _p.global_position.z - _take.z).length()
					print("REACH %-14s %.2f m   take-off %.1f m/s   apex +%.2f m   airtime %.2f s   stamina left %.1f" % [_cur, d, _v0, _peak - _take.y, _air_t, float(_p.stamina)])
					_phase = "start"
			if _t > 6.0:
				print("REACH %-14s (never left the ground)" % _cur)
				_phase = "start"
	return false

func _release_all() -> void:
	for a in ["forward", "back", "left", "right", "jump", "sprint", "slide"]:
		Input.action_release(a)
