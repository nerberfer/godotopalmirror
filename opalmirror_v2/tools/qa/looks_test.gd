extends SceneTree
## Elite and status looks (EnemyLooks, EnemyTag), every enemy kind: a status tick doesn't flash the body white and a hit
## does; the glass shell cracks per blow and goes on the last; counters show the stacks from two up; every look comes off
## the body as it dies, and an elite brings no light of its own; an Exposed one is lit red.
## godot --headless --path . --fixed-fps 60 -s tools/qa/looks_test.gd
var _f := 0
var _bad := 0
var _es := {}
var lights := {}
var _dun


func _ok(c: bool, what: String) -> void:
	if not c:
		_bad += 1
		print("FAIL  ", what)


func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if _f == 3:
		game.start_sandbox()
		game.god = true
	if _f == 60:
		_dun = get_first_node_in_group("Dungeon")
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		var i := 0
		for k in _dun.ENEMY_SCENES:
			var e = _dun.ENEMY_SCENES[k].instantiate()
			_dun.entities.add_child(e)
			_dun.register_enemy(e, false)
			e.global_position = get_first_node_in_group("Player").global_position + Vector3(-8 + 2 * i, 0.3 + e.hover_height, -5)
			lights[k] = e.find_children("*", "OmniLight3D", false, false).size()
			e.make_elite(["shielded", "swift"])
			e.make_dummy()
			_es[k] = e
			i += 1
	if _f == 62:
		for k in _es:
			var e = _es[k]
			_ok(e.looks != null, k + ": has looks")
			_ok(e.find_children("*", "OmniLight3D", false, false).size() == lights[k], k + ": no light from being an elite")
			for want in [3, 2, 1, 0]:
				e.take_hit(load("res://scripts/Components/attack.gd").new(5.0, null, 0.0))
				_ok(e.shield_hits == want, "%s: %d blows left, has %d" % [k, want, e.shield_hits])
			e.status.poison_stacks = 4
			e.status.poison_t = 9.0
			e.status.chill_build = 1
			e.status.chill_t = 9.0
			e.status.burn_dps = 0.01
			e.status.burn_t = 9.0
			e.expose(9.0, true)
	if _f == 70:
		for k in _es:
			var e = _es[k]
			var tag = e.looks._tag
			_ok(tag != null and tag._parts.size() == 1 and tag._parts[0][0] == "Poison 4", k + ": counts 4 poison and not 1 chill")
			_ok(not e.looks.find_all().is_empty(), k + ": looks on its body")
			_ok(e.looks.exposed_shown() > 0.9, k + ": lit red while Exposed")
			for n in e.looks._glass_nodes:
				_ok(not n.visible, k + ": shell gone")
			var f0 = e.sprite.get("_flash_t")
			e.status._dot(1.0, Color.WHITE)
			_ok(e.sprite.get("_flash_t") == f0, k + ": no flash on a tick")
			e.health_component.damage(load("res://scripts/Components/attack.gd").new(1.0, null, 0.0))
			_ok(e.sprite.get("_flash_t") != f0, k + ": flash on a hit")
			e.dummy = false
			e.health_component.damage(load("res://scripts/Components/attack.gd").new(1.0e9, null, 0.0))
			_ok(e.is_dead, k + ": dies")
			_ok(e.looks.find_all().is_empty(), k + ": looks off as it dies")
	if _f == 120:
		print("looks_test: ", "PASS" if _bad == 0 else "%d FAILED" % _bad)
		quit(1 if _bad else 0)
	return false
