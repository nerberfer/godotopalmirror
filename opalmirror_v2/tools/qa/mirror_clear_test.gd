extends SceneTree
## The mirror appears only once every enemy on the floor is dead, and wakes only once the clear chest is opened: kill
## all but one, check there is none yet, kill the last, check it stands there asleep (the floor bar says "cleared") and
## can't be used, open the chest and back out, check it is awake.
var _f := 0
var _ok := true
var _spare := true        # one enemy left alive on purpose
var _t := 0.0

func _fail(msg: String) -> void:
	_ok = false
	printerr("FAIL: ", msg)

func _alive() -> Array:
	return get_nodes_in_group("Enemy").filter(func(e): return not e.is_dead)

func _kill(e) -> void:
	e.health_component._invuln = 0.0      # (new copies are safe for a moment, which stands still for enemies idling far off)
	e.health_component.damage(Attack.new(1.0e9, null, 0.0))

func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.start_run_as("guardian")
		game.god = true
	var dg = get_first_node_in_group("Dungeon")
	if _f == 150:
		var alive := _alive()
		print("enemies alive: ", alive.size())
		if alive.size() < 2:
			_fail("too few enemies to test")
	if _f < 150:
		return false
	# kill all but one, a second later the last. Keep at it: a Splitting elite leaves copies.
	_t += _d
	var hud = get_first_node_in_group("HUD")
	var left := _alive()
	if _spare:
		for e in left.slice(1):
			_kill(e)
		if left.size() > 1:
			_t = 0.0
		elif _t > 1.0:
			if dg._portal != null:
				_fail("a mirror appeared before the floor was cleared")
			print("before last kill: mirror=", dg._portal, " bar left=", hud._floor_bar.left, " cleared=", hud._floor_bar.cleared)
			_spare = false
			_t = 0.0
		return false
	for e in left:
		_kill(e)
	if not left.is_empty():
		_t = 0.0
	if _t > 1.0:
		var bar = hud._floor_bar
		print("after last kill: mirror=", dg._portal, " cleared=", dg._cleared, " alive=", dg._enemies_alive, " bar cleared=", bar.cleared)
		if dg._portal == null or dg._portal.awake or not dg._cleared or not bar.cleared or bar.awake:
			_fail("no sleeping mirror on full clear")
		dg._on_exit_entered()
		if dg._leaving:
			_fail("the sleeping mirror let you through")
		var chest = get_nodes_in_group("Chest").filter(func(c): return c.tier != "")[0]
		if chest.last:
			_fail("floor 1's chest is the last floor's")
		hud.show_chest(chest)
		hud._chest_screen.close()
		if not dg._portal.awake or not bar.awake:
			_fail("opening the chest didn't wake the mirror")
		print("PASS" if _ok else "FAILED")
		quit(0 if _ok else 1)
		return true
	return false
