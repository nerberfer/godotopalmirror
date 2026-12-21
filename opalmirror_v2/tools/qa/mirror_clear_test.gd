extends SceneTree
## The mirror appears only once every enemy on the floor is dead: kill all but one, check there
## is none yet, kill the last, check it stands there awake (and the floor bar says "cleared").
var _f := 0
var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	printerr("FAIL: ", msg)

func _alive() -> Array:
	return get_nodes_in_group("Enemy").filter(func(e): return not e.is_dead)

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
	# (keep at it: a Splitting elite leaves copies, which can't be hit for their first moment)
	if _f >= 150 and _f < 250:
		var alive := _alive()
		for e in alive.slice(0, alive.size() - 1):
			e.health_component.damage(Attack.new(1.0e9, null, 0.0))
	if _f == 250:
		if dg._portal != null:
			_fail("a mirror appeared before the floor was cleared")
		var bar = get_first_node_in_group("HUD")._floor_bar
		print("before last kill: mirror=", dg._portal, " bar left=", bar.left, " cleared=", bar.cleared)
	if _f >= 250 and _f < 350:
		for e in _alive():
			e.health_component.damage(Attack.new(1.0e9, null, 0.0))
	if _f == 350:
		var bar = get_first_node_in_group("HUD")._floor_bar
		print("after last kill: mirror=", dg._portal, " cleared=", dg._cleared, " alive=", dg._enemies_alive, " bar cleared=", bar.cleared)
		if dg._portal == null or not dg._portal.awake or not dg._cleared or not bar.cleared:
			_fail("no awake mirror on full clear")
		print("PASS" if _ok else "FAILED")
		quit(0 if _ok else 1)
		return true
	return false
