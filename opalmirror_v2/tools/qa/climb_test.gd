extends SceneTree
## Wall-jump calibration: how high a jump and two wall kicks lift your feet, climbing
## between two facing walls (a chimney, gap GAP) or into a room corner. A ledge you can reach
## is at most this height plus Player.MANTLE_REACH. Used to size climb platforms
## (RuinBuilder's climbs).
##   chimney_2.4 / chimney_2.8 / chimney_3.2   walls facing each other, that far apart
##   corner                                    two walls meeting at a right angle
##   ..._late                                  kicks wait for the top of the rise (rising under
##                                             0.8 m/s, still against the wall): good timing
## The bot runs at the first wall, jumps, kicks off it as soon as it touches, then kicks off
## the second as soon as it touches that (jump pressed on the frame of contact).
## Usage: godot --headless --path . -s tools/qa/climb_test.gd
var _f := 0
var _d: Node = null
var _p: Node = null
var _scen := ["chimney_2.4", "chimney_2.8", "chimney_3.2", "corner",
		"chimney_2.4_late", "chimney_2.8_late", "chimney_3.2_late", "corner_late"]
var _cur := ""
var _t := 0.0
var _phase := "boot"
var _walls: Array = []
var _kicks := 0
var _peak := 0.0
var _floor := 0.0
var _jumped := false
var _hold := 0
var _touch_was := false
var _kick_h: Array = []
const O := Vector3(3200, 0, 3200)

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
				_phase = "start"
		"start":
			_release_all()
			for w in _walls:
				w.queue_free()
			_walls.clear()
			if _scen.is_empty():
				quit(0)
				return true
			_cur = _scen.pop_front()
			_build(_cur)          # (also stands the player in the chimney)
			if _cur == "corner":
				_p.global_position = O + Vector3(-0.2, 1.2, 1.6)
			_p.velocity = Vector3.ZERO
			_p.stamina = _p._stamina_max()
			var yaw := 0.35 if _cur == "corner" else 0.0
			(_p.get_node("Head") as Node3D).rotation.y = yaw
			_t = 0.0
			_kicks = 0
			_jumped = false
			_hold = 0
			_kick_h.clear()
			_touch_was = false
			_phase = "settle"
		"settle":
			_t += delta
			if _t > 0.4:
				_t = 0.0
				_floor = _p.global_position.y
				_peak = _floor
				_phase = "climb"
		"climb":
			_t += delta
			Input.action_press("forward")
			if _hold > 0:
				_hold -= 1
				if _hold == 0:
					Input.action_release("jump")
			if not _jumped and _t > 0.15:
				Input.action_press("jump")
				_hold = 2
				_jumped = true
			var feet: float = _p.global_position.y
			_peak = maxf(_peak, feet)
			var touch: bool = _p.is_on_wall() and not _p.is_on_floor()
			var late := _cur.ends_with("_late")
			var ready: bool = (touch and not _touch_was) if not late else (touch and _p.velocity.y < 0.8)
			if _jumped and ready and _kicks < 2 and _hold == 0:
				Input.action_press("jump")
				_hold = 2
				_kicks += 1
				_kick_h.append("%.2f" % (feet - _floor))
				# after a kick, face the other wall (the kick throws you toward it)
				var head := _p.get_node("Head") as Node3D
				if _cur == "corner":
					head.rotation.y = PI * 0.5 if _kicks == 1 else 0.0
				else:
					head.rotation.y += PI
			_touch_was = touch
			if _t > 3.0 or (_jumped and _t > 0.5 and _p.is_on_floor()):
				print("CLIMB %-12s feet apex +%.2f m (ledge reachable up to +%.2f m)   kicks %d at %s m" % [
					_cur, _peak - _floor, _peak - _floor + _p.MANTLE_REACH, _kicks, ", ".join(_kick_h)])
				_phase = "start"
	return false


## The walls for a scenario, around O: the first wall 2 m in front (-z) of the start.
func _build(name: String) -> void:
	var specs := []
	if name.begins_with("chimney"):
		var gap := float(name.get_slice("_", 1))
		# (name "chimney_2.8" or "chimney_2.8_late") inner faces at z = 0.2 and z = 0.2 + gap
		specs.append([Vector3(6, 10, 0.4), O + Vector3(0, 5, 0.0)])
		specs.append([Vector3(6, 10, 0.4), O + Vector3(0, 5, gap + 0.4)])
	elif name.begins_with("corner"):
		specs.append([Vector3(6, 10, 0.4), O + Vector3(0, 5, 0.0)])
		specs.append([Vector3(0.4, 10, 6), O + Vector3(-1.6, 5, 3.0)])
	for s in specs:
		var b := StaticBody3D.new()
		b.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = s[0]
		cs.shape = bs
		b.add_child(cs)
		root.add_child(b)
		b.global_position = s[1]
		_walls.append(b)
	# a floor under it all
	var fl := StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(12, 0.4, 12)
	fcs.shape = fb
	fl.add_child(fcs)
	root.add_child(fl)
	fl.global_position = O + Vector3(0, -0.2, 2)
	_walls.append(fl)
	if name.begins_with("chimney"):
		var gap := float(name.get_slice("_", 1))
		_p.global_position = O + Vector3(0, 1.2, 0.2 + gap - 0.6)     # (back against the far wall: a run-up)


func _release_all() -> void:
	for a in ["forward", "back", "left", "right", "jump", "sprint", "slide"]:
		Input.action_release(a)

