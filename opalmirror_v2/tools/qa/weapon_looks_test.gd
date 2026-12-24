extends SceneTree
## The weapon in your hand wears the statuses you learned skills in (WeaponLooks): nothing at the start of a run, stronger
## with every node of a status, the two strongest only (the earlier learned on a tie), road and class nodes don't count,
## F1's looks stay out of a normal run, every weapon takes every look, and rebuilding the weapon leaves nothing behind.
## godot --headless --path . --fixed-fps 60 -s tools/qa/weapon_looks_test.gd
var Looks                        # (loaded once the game is up: it names Game)
var _f := 0
var _bad := 0
var game
var p


func _ok(c: bool, what: String) -> void:
	print("LOOK %s %s" % ["PASS" if c else "FAIL", what])
	_bad += int(not c)


func _learn(ids: Array) -> void:
	for id: String in ids:
		game.skills[id] = true


func _count() -> int:
	return p.viewmodel._w3d._model.find_children("*", "GeometryInstance3D", true, false).size()


func _process(_d: float) -> bool:
	_f += 1
	game = root.get_node_or_null("Game")
	if _f == 3:
		game.start_run_as("guardian")
	if _f != 80:
		return false
	Looks = load("res://scripts/Player/weapon_looks.gd")
	p = get_first_node_in_group("Player")
	game.god = true
	var bare := _count()
	var tree: Object = game.tree
	game.dev_looks = {"burn": 7}
	_ok(Looks.wanted().is_empty(), "nothing at the start of a run, F1's looks aside")
	game.dev_looks = {}
	for st: String in tree.STATUS:
		_ok(tree.clusters[st].size() == 7, st + ": 7 nodes")
	_learn(tree.clusters["guardian"])
	_learn(tree.nodes.keys().filter(func(id): return tree.nodes[id].region == "basic"))
	_ok(Looks.wanted().is_empty(), "road and class nodes don't count")
	var was := 0.0
	for id: String in tree.clusters["chill"]:
		_learn([id])
		var k: float = Looks.wanted().get("chill", 0.0)
		_ok(k > was, "chill is stronger with each node (%.2f)" % k)
		was = k
	_ok(was == 1.0, "a whole cluster is full strength")
	_learn(tree.clusters["blood"].slice(0, 2))
	_learn(tree.clusters["burn"].slice(0, 2))
	_ok(Looks.wanted().keys() == ["chill", "blood"], "the two strongest, the earlier one on a tie")
	_learn(tree.clusters["burn"].slice(2, 3))
	_ok(Looks.wanted().keys() == ["chill", "burn"], "a status that overtakes another takes its place")
	game.recalc()
	_ok(_count() > bare, "learning shows on the weapon")
	_ok(p.viewmodel._w3d.looks.look.keys() == ["chill", "burn"], "the weapon wears them")
	var n := _count()
	for i in 5:
		game.recalc()
	_ok(_count() == n and p.viewmodel._w3d.pivot.get_children().filter(func(c): return not c.is_queued_for_deletion()).size() == 1,
			"a rebuilt weapon leaves nothing behind")
	game.skills = {}
	game.dev_run = true
	for head: String in ["hatchet", "pick", "maul", "spear", "sickle"]:
		game.equipped.head.type = head
		for st: String in tree.STATUS:
			game.dev_looks = {st: 7}
			game.recalc()
			_ok(_count() > bare, "%s takes %s" % [head, st])
	game.dev_looks = {}
	game.recalc()
	_ok(p.viewmodel._w3d.looks.get_child_count() == 0 and p.viewmodel._w3d.looks.look.is_empty(), "off again")
	print("weapon looks: ", "all passed" if _bad == 0 else "%d FAILED" % _bad)
	quit(_bad)
	return false
