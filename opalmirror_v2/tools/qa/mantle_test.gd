extends SceneTree
## The mantle (Player, LedgeClimb), on blocks of its own above the sandbox, played with real input. Exits 1 on a failure.
##   up_*      a jump, and jump pressed again at the ledge, put you on top of a block that high, without a wall jump
##   tap_*     the same as a quick double tap: the second press comes before the ledge is in reach
##   hold_*    one jump, held: it mantles too, and onto a ledge the jump clears by itself (hold_0.8) it doesn't
##   let_*     jump let go and not pressed again: you never mantle (nor in fall: walking off); hang: walking off, jump held
##   mash_*    the same with jump hammered all the way: never a kick when the ledge will be in reach
##   thin_*    the top is a plank 0.25 m deep; plate_*: a plate hanging in the air
##   wall_*    too tall: kicking off it, or round and round a pillar, never gets you up
##   low_*     no room to stand on top: you stay down
##   catch     walking off the far side of a gap: jump at the far edge as you fall catches it
##   slide_*   slide held: you come over the lip sliding, faster than a run; _jump: and jump out of it at that speed
##   chimney   two walls facing each other: kicks to and fro still climb
## Usage: godot --headless --fixed-fps 60 --path . -s tools/qa/mantle_test.gd   (QA_ONLY=thin: names that begin so)
const O := Vector3(2600, 30, 2600)
var CASES := [
	["up_1.4", 1.4], ["up_2.2", 2.2], ["up_3.0", 3.0], ["tap_2.6", 2.6], ["tap_3.0", 3.0],
	["hold_1.4", 1.4], ["hold_2.6", 2.6], ["hold_3.0", 3.0], ["hold_0.8", 0.8], ["let_1.4", 1.4], ["let_2.6", 2.6], ["fall", 0.0], ["hang", 0.0], ["mash_1.4", 1.4], ["mash_2.2", 2.2], ["mash_3.0", 3.0],
	["thin_2.6", 2.6], ["plate_2.6", 2.6], ["wall_3.8", 3.8], ["wall_pillar", 3.8], ["wall_plank", 3.8], ["low_2.0", 2.0], ["catch", 0.0],
	["slide_2.4", 2.4], ["slide_1.4", 1.4], ["slide_jump", 2.4], ["chimney", 6.0],
]
var _f := 0
var _p: Node                     # (untyped: a script named here compiles before the autoloads exist)
var _c: Array = []
var _t := 0
var _bodies: Array = []
var _kicks := 0
var _was := 0
var _peak := 0.0
var _out := 0.0
var _slid := false
var _jumped := 0
var _first := 0                  # _t of the jump off the ground
var _air := 0.0
var _mantled := false
var _bad := 0


func _physics_process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		root.get_node("Game").start_sandbox()
	if _f < 60:
		return false
	if _p == null:
		_p = get_first_node_in_group("Player")
	if _c.is_empty():
		if CASES.is_empty():
			print("MANTLE %s" % ("all good" if _bad == 0 else "%d FAILED" % _bad))
			quit(1 if _bad else 0)
			return true
		_c = CASES.pop_front()
		if not String(_c[0]).begins_with(OS.get_environment("QA_ONLY")):
			_c = []
			return false
		_set_up()
		return false
	_t += 1
	_play()
	return false


func _box(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	b.add_child(cs)
	_p.get_parent().add_child(b)
	b.global_position = O + at
	_bodies.append(b)


func _set_up() -> void:
	_let_go()
	for b in _bodies:
		b.free()
	_bodies.clear()
	var n: String = _c[0]
	var h: float = _c[1]
	if not n in ["catch", "fall", "hang"]:
		_box(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	if n.begins_with("thin") or n == "wall_plank":
		_box(Vector3(0, h * 0.5, -4.125), Vector3(3, h, 0.25))
	elif n.begins_with("plate"):
		_box(Vector3(0, h - 0.2, -5.0), Vector3(3, 0.4, 2))
	elif n == "wall_pillar":
		_box(Vector3(0, h * 0.5, -4.5), Vector3(1, h, 1))
	elif n in ["catch", "fall", "hang"]:
		_box(Vector3(0, -0.5, 3), Vector3(6, 1, 6))
		_box(Vector3(0, -0.5, -7), Vector3(6, 1, 6))      # 4 m on
	elif n == "chimney":
		_box(Vector3(0, h, -2.4), Vector3(8, 2 * h, 1))
		_box(Vector3(0, h, 1.4), Vector3(8, 2 * h, 1))
	else:
		_box(Vector3(0, h * 0.5, -9), Vector3(10, h, 10))
	if n.begins_with("low"):
		_box(Vector3(0, h + 1.8, -9), Vector3(10, 0.6, 10))
	_p.global_position = O + Vector3(0, 1.05, -0.9 if n == "chimney" else (2.0 if n in ["catch", "fall", "hang"] else -0.5))
	_p.velocity = Vector3.ZERO
	_p.stamina = _p._stamina_max()
	_p.head.rotation.y = 0.0
	_t = 0
	_kicks = 0
	_was = 0
	_peak = 0.0
	_out = 0.0
	_slid = false
	_jumped = 0
	_air = 0.0
	_mantled = false


func _play() -> void:
	var n: String = _c[0]
	var h: float = _c[1]
	if _t < 20:
		return
	var feet: float = _p.global_position.y - 1.0 - O.y
	_peak = maxf(_peak, feet)
	if _p._walljumps > _was:
		_kicks += 1
	_was = _p._walljumps
	var hold := 999 if n.begins_with("hold") else (4 if n.begins_with("tap") else 10)
	if n.begins_with("mash") or n.begins_with("wall") or n == "chimney" or _jumped != 1 or _t - _first >= hold:
		Input.action_release("jump")
	var near: bool = _p.global_position.z - O.z < -3.2           # against the block's face (z = -4)
	var going: bool = _p._mantle_t > 0.0
	if going:
		_mantled = true
	if n == "chimney":
		var away := _kicks % 2 == 1
		_hold("forward", not away)
		_hold("back", away)
		var on_wall: bool = _p._wall_normal() != Vector3.ZERO and not _p.is_on_floor()
		if _t == 26 or (on_wall and _p.velocity.y < 1.5 and _t > 30 and _t % 3 == 0):
			Input.action_press("jump")
	else:
		_hold("forward", not (n.begins_with("thin") and _mantled and not going))      # (or you walk off the far side)
		if n == "wall_pillar":                                 # always at it, working round it
			var to: Vector3 = O + Vector3(0, 0, -4.5) - _p.global_position
			_p.head.rotation.y = atan2(-to.x, -to.z)
			_hold("right", _kicks > 0)
		if n in ["catch", "fall", "hang"]:
			if n == "catch" and _p.global_position.z - O.z < -2.2 and feet < -0.2 and _jumped == 0:
				Input.action_press("jump")
				_jumped = 1
			elif n == "hang" and not _p.is_on_floor() and feet < -0.1:
				Input.action_press("jump")
		elif near and (_t % 8 == 0 if (n.begins_with("mash") or n.begins_with("wall")) else (_p.is_on_floor() and _jumped == 0 and feet < 0.2)):
			Input.action_press("jump")
			_jumped += 1
			_first = _t
		elif _jumped == 1 and _t - _first == hold + 4 and not n.begins_with("let"):         # ... and again, at the ledge
			Input.action_press("jump")
			_jumped = 2
	if n.begins_with("slide"):
		_hold("slide", near)
		if _mantled and not going:
			_air += 1.0
			if _air <= 2.0:
				_out = maxf(_out, Vector2(_p.velocity.x, _p.velocity.z).length())
				_slid = _slid or _p._sliding
			if n == "slide_jump" and _air == 4.0:
				Input.action_press("jump")
			if _air == 14.0:
				var v := Vector2(_p.velocity.x, _p.velocity.z).length()
				var run: float = _p.run_speed_for(root.get_node("Game").stats)
				var ok: bool = _slid and _out > run * 1.2 and (n != "slide_jump" or (feet > h + 0.3 and v > run * 1.15))
				_done(ok, "out at %.1f m/s, sliding %s, %.1f m/s and %.1f m up 0.2 s later (run %.1f)" % [_out, _slid, v, feet - h, run])
				return
	var top: bool = _p.is_on_floor() and feet > h - 0.1 and _mantled
	if n.begins_with("mash"):
		top = _mantled and not going and feet > h - 0.1        # (the next jump goes off at once)
	if n.begins_with("up") or n.begins_with("tap") or (n.begins_with("hold") and n != "hold_0.8") or n.begins_with("mash") or n.begins_with("thin") or n.begins_with("plate"):
		if top or _t > 200:
			_done(top and _kicks == 0, "up in %.2f s, %d kicks" % [(_t - 20) / 60.0, _kicks])
	elif n == "catch" or n == "hang":
		if top or feet < -8.0 or _t > 300:
			_done(top, "feet reached %.1f" % feet)
	elif n == "hold_0.8":
		if _t > 160:
			_done(not _mantled and feet > h - 0.1, "mantled: %s, feet at %.1f of %.1f m" % [_mantled, feet, h])
	elif n.begins_with("let") or n == "fall":
		if _t > 160:
			_done(not _mantled, "mantled on its own: %s" % _mantled)
	elif n == "chimney":
		if _t > 150:
			_done(_kicks >= 2 and _peak > 2.2, "%d kicks, %.1f m up" % [_kicks, _peak])
	elif n.begins_with("low"):
		if _t > 240:
			_done(not _mantled and feet < 0.5, "mantled: %s, feet at %.1f of %.1f m" % [_mantled, feet, h])
	elif _t > 420:
		_done(_peak < h - 0.3, "%d kicks, feet at most %.1f of %.1f m" % [_kicks, _peak, h])


func _done(ok: bool, what: String) -> void:
	print("%s %-12s %s" % ["ok  " if ok else "FAIL", _c[0], what])
	_bad += 0 if ok else 1
	_c = []


func _hold(a: String, on: bool) -> void:
	if on:
		Input.action_press(a)
	else:
		Input.action_release(a)


func _let_go() -> void:
	for a in ["forward", "back", "left", "right", "jump", "slide"]:
		Input.action_release(a)
