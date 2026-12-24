extends RefCounted
## Plays the Unblinking Sentry's fight with real key presses (sentry_boss_test.gd, sentry_boss_shot.gd): walks at it,
## answers each attack with the move its eye's height asks for, and swings once it is close. `wrong`: the wrong moves.
## Untyped: a -s script naming the game's classes compiles them before the autoloads exist.
var p = null
var e = null
var eyes = null
var wrong := false
var walk := true
var swing := true
var dodges := {"slide": 0, "dash": 0, "jump": 0}
var _done := {}
var _t := 0
var _slide_t := 0
var _jump_t := 0
var _click := 0
var _stuck := 0
var _side := 0
var _aside := 0                 # frames left dashing out of an eyeball's way
var _best := 99.0


func _init(player, boss) -> void:
	p = player
	e = boss
	eyes = boss.get_node("Eyes")


func is_beam(s) -> bool:
	return String(s.get_script().resource_path).ends_with("eye_beam.gd")


func move_for(s) -> String:
	if is_beam(s):
		return ["slide", "dash", "jump"][s.kind]
	if "height" in s:
		return "jump" if s.height < 0.8 else "slide"
	return "dash"


func _press(a: String, on: bool) -> void:
	if on != Input.is_action_pressed(a):
		if on:
			Input.action_press(a)
		else:
			Input.action_release(a)


func let_go() -> void:
	for a in ["forward", "left", "right", "slide", "jump", "sprint", "attack"]:
		_press(a, false)


func look() -> void:
	var to: Vector3 = e.global_position + Vector3.UP * 1.9 - p.camera.global_position
	(p.get_node("Head") as Node3D).global_rotation.y = atan2(-to.x, -to.z)
	p.camera.rotation.x = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.6, 0.45)


## Once per physics frame.
func tick() -> void:
	_t += 1
	look()
	var d: float = e.distance_to_player()
	var fwd: bool = walk and d > 2.3
	_press("sprint", false)
	_slide_t -= 1
	_jump_t -= 1
	_side -= 1
	_aside -= 1
	var ring = e.state_machine.get_node("Blinded")._wave
	if is_instance_valid(ring) and ring.time_to_contact(p) < 0.25 and _jump_t < -10:
		_jump_t = 14
	for s in eyes.shots:
		if not is_instance_valid(s) or (is_beam(s) and not s.live):
			continue
		var move := move_for(s)
		var soon: float = s.eta(p)
		if soon > (0.27 if move == "jump" else 0.24 if move == "slide" or is_beam(s) else 0.3) or _t - int(_done.get(s.get_instance_id(), -99)) < 30:
			continue
		_done[s.get_instance_id()] = _t
		if wrong:
			move = {"slide": "jump", "dash": "jump", "jump": "slide"}[move]
		dodges[move] += 1
		match move:
			"slide":
				_slide_t = 26
				fwd = true
			"jump":
				_jump_t = 14
			"dash":
				_press("sprint", true)
				fwd = true
				if not is_beam(s) and not wrong:
					_aside = 6                    # an eyeball: in past its side, not through it
	if _slide_t > 0:
		fwd = true
	_press("slide", _slide_t > 0)
	_press("jump", _jump_t > 0)
	# round a pillar
	if d < _best - 0.1 or not fwd or p.is_blown() or _side > 0:
		_best = 99.0 if _side > 0 else d
		_stuck = 0
	else:
		_stuck += 1
	if _stuck > 45:
		_side = 40
	_press("right", _side > 0 or _aside > 0)
	_press("forward", fwd)
	_click -= 1
	_press("attack", false)
	if swing and d < 2.9 and _click <= 0 and p.melee.phase in ["", "hold", "follow"]:
		_click = 10
		_press("attack", true)
