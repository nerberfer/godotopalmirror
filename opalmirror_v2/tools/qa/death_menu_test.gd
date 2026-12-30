extends SceneTree
## Keys pressed as you die (Drayton, Dec 29 2026: R in the moment before the end screen opened the skill tree over it).
## Usage: godot --headless --path . -s tools/qa/death_menu_test.gd
##   dying:   between the killing blow and the end screen no menu opens, nothing pauses and interact does nothing
##   end:     the end screen comes up alone, the menu keys leave it alone, and R restarts the run
## Prints one PASS/FAIL line per check.
const KEYS := ["skills", "inventory", "map", "quit"]
var _g
var _fail := false
var _started := false


func _check(name: String, ok: bool, info: String = "") -> void:
	print("DEATHMENU %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_fail = _fail or not ok


func _process(_d: float) -> bool:
	_g = root.get_node_or_null("Game")
	if _g: _g.tree_rules = true
	if _g != null and not _started:
		_started = true
		_run()
	return false


func _wait(n: int) -> void:
	for i in n:
		await process_frame


## A real key press, through the whole input chain.
func _tap(action: String) -> void:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			for down in [true, false]:
				var key := ev.duplicate() as InputEventKey
				key.pressed = down
				Input.parse_input_event(key)
				await _wait(2)
			return
	_check("%s has a key" % action, false)


func _up(hud) -> String:
	var out := []
	for n in ["_skill_panel", "_inventory", "_pause_panel", "_death_panel"]:
		if hud.get(n).visible:
			out.append(n)
	if hud._minimap.big:
		out.append("map")
	return ",".join(out)


func _run() -> void:
	await _wait(3)
	_g.start_run_as("guardian")
	await _wait(40)
	var hud = get_first_node_in_group("HUD")
	var p = get_first_node_in_group("Player")
	await _tap("skills")
	_check("alive, R opens the skill tree", _up(hud) == "_skill_panel", _up(hud))
	await _tap("skills")
	_check("...and closes it", _up(hud) == "" and not paused, _up(hud))

	p.health_component._invuln = 0.0
	p.health_component.damage(Attack.new(1.0e6, null, 0.0))
	_check("the blow kills", not p.alive)
	for k: String in KEYS:
		await _tap(k)
		_check("dying, %s opens nothing" % k, _up(hud) == "" and not paused and not hud._menu_open, _up(hud))
	Input.action_press("interact")
	_check("dying, interact does nothing", Input.is_action_just_pressed("interact") and not _g.interacted())
	Input.action_release("interact")

	await create_timer(1.6).timeout
	_check("the end screen comes up alone", _up(hud) == "_death_panel" and paused, _up(hud))
	for k: String in ["inventory", "map", "quit"]:
		await _tap(k)
		_check("%s leaves the end screen alone" % k, _up(hud) == "_death_panel" and paused, _up(hud))
	var old: int = p.get_instance_id()
	await _tap("restart")
	await _wait(40)
	p = get_first_node_in_group("Player")
	_check("R on the end screen restarts the run", p != null and p.get_instance_id() != old and p.alive and not paused)
	quit(1 if _fail else 0)
