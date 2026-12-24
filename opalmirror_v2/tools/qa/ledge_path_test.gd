extends SceneTree
## Chasm wall ledge calibration: how high each combination of moves carries you, metre by
## metre, leaving a wall ledge along the wall (nothing below). The bot starts at the back of
## a kit ledge (ledge_stone) and runs along the wall, holding into it once airborne.
##   run       run, jump at the edge (no dash, no wall)
##   dash      ground dash, jump during it, air dash once falling
##   kick      run, jump, kick off the wall near the top of the jump
##   dashkick  dash jump, kick off the wall near the top (it hands the air dash back), air
##             dash once falling
##   kickdash  run, jump, kick off the wall near the top, air dash once falling
## Each line is the envelope: the highest your feet are (m above the ledge) as you pass each
## metre past its edge. A ledge there is reachable if its top is within Player.MANTLE_REACH
## (2.1 m) above that. Used to size the chasm ledges' gaps (RuinBuilder._chasm_ledges).
## Usage: godot --headless --path . -s tools/qa/ledge_path_test.gd
var _f := 0
var _p: Node = null
var _trials: Array = []
var _cur: Array = []
var _bodies: Array = []
var _t := 0.0
var _phase := "boot"
var _air := 0.0
var _took := false
var _kicked := 0
var _dashes := 0
var _hold: Dictionary = {}
const O := Vector3(2600, 20, 2600)
const W := 2.8
const LEAN := 0.0            # radians the bot heads into the wall (it holds left: the wall is on its left)
const KIT := "res://assets/models/kit/"

var _env: Dictionary = {}

func _initialize() -> void:
	for m in ["run", "dash", "kick", "dashkick", "kickdash"]:
		_trials.append([m, 100.0, 0.0])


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
				_p = get_first_node_in_group("Player")
				_phase = "start"
		"start":
			_release()
			for b in _bodies:
				b.queue_free()
			_bodies.clear()
			if _trials.is_empty():
				quit(0)
				return true
			_cur = _trials.pop_front()
			_build(_cur[1], _cur[2])
			_p.global_position = O + Vector3(-W * 0.5 + 0.55, 1.2, 0.6)
			_p.velocity = Vector3.ZERO
			_p.stamina = _p._stamina_max()
			(_p.get_node("Head") as Node3D).rotation.y = -PI * 0.5 + LEAN
			_t = 0.0
			_air = 0.0
			_took = false
			_kicked = 0
			_dashes = 0
			_env.clear()
			_phase = "settle"
		"settle":
			_t += delta
			_p.stamina = _p._stamina_max()
			if _t > 0.35:
				_t = 0.0
				_phase = "go"
		"go":
			_t += delta
			_tick_holds()
			var x: float = _p.global_position.x - O.x
			Input.action_press("forward")
			if _took:
				Input.action_press("left")
			var mode: String = _cur[0]
			var dash_first := mode == "dash" or mode == "dashkick"
			if not _took:
				if dash_first and _t > 0.12 and _dashes == 0:
					_tap("sprint")
					_dashes = 1
				if (dash_first and _dashes == 1 and _t > 0.19) or (not dash_first and x > W * 0.5 - 0.35):
					_tap("jump")
					_took = true
			else:
				_air += delta
				var on_wall: bool = _p._wall_normal() != Vector3.ZERO and not _p.is_on_floor()
				match mode:
					"dash":
						if _dashes == 1 and _p.velocity.y < 0.0:
							_tap("sprint")
							_dashes = 2
					"kick", "kickdash", "dashkick":
						if _kicked == 0 and on_wall and _p.velocity.y < 1.0 and _air > 0.1:
							_tap("jump")
							_kicked = 1
						elif mode != "kick" and _kicked == 1 and _p.velocity.y < 0.3 and _dashes < (2 if mode == "dashkick" else 1) + 0 and _hold.is_empty():
							_tap("sprint")
							_dashes += 1
				var y: float = _p.global_position.y - O.y - 1.0          # feet, above the ledge top
				var k := int(floor(x - W * 0.5))
				if k >= 0:
					_env[k] = maxf(float(_env.get(k, -99.0)), y)
				if y < -5.0 or _air > 4.0 or (_p.is_on_floor() and _air > 0.3):
					var row := []
					for i in 22:
						row.append(("%5.1f" % _env[i]) if _env.has(i) and _env[i] > -4.5 else "    .")
					print("ENV %-9s kicks %d dashes %d | %s" % [mode, _kicked, _dashes, " ".join(row)])
					_env.clear()
					_phase = "start"
	return false


func _tap(a: String) -> void:
	Input.action_press(a)
	_hold[a] = 2


func _tick_holds() -> void:
	for a in _hold.keys():
		_hold[a] -= 1
		if _hold[a] <= 0:
			Input.action_release(a)
			_hold.erase(a)


## the wall (its face the plane z = O.z, running along x), ledge A at O, ledge B gap m on
## along it and rise m higher; the kit ledges carry their own boxes
func _build(gap: float, rise: float) -> void:
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(60, 30, 0.6)
	cs.shape = bs
	wall.add_child(cs)
	root.add_child(wall)
	wall.global_position = O + Vector3(15, 0, -0.3)
	_bodies.append(wall)
	for at in [Vector3.ZERO, Vector3(W + gap, rise, 0)]:
		var n: Node = (load(KIT + "ledge_stone.glb") as PackedScene).instantiate()
		var b := StaticBody3D.new()
		for e: Node in n.find_children("col_box*", "Node3D", true, false):
			var xf := Transform3D()
			var a: Node = e
			while a != n:
				xf = (a as Node3D).transform * xf
				a = a.get_parent()
			var c := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = xf.basis.get_scale()
			c.shape = box
			c.transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
			b.add_child(c)
		n.free()
		root.add_child(b)
		b.global_position = O + at
		_bodies.append(b)


func _release() -> void:
	_hold.clear()
	for a in ["forward", "back", "left", "right", "jump", "sprint", "slide"]:
		Input.action_release(a)
