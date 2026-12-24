extends SceneTree
## What the Fusions look like: every one of the 15 has a look on the weapon (WeaponLooks.FUSED or a uniform of its own),
## the pair of a learned Fusion comes before a stronger third status, F1's stay out of a normal run, the ones that last
## show on an enemy while both statuses are on it (EnemyLooks._fused), and what they throw into the world frees itself.
## godot --headless --path . --fixed-fps 60 -s tools/qa/fusion_looks_test.gd
var _f := 0
var _bad := 0
var _was := 0
var _toads: Array = []
var game
var p


func _ok(c: bool, what: String) -> void:
	print("FUSION %s %s" % ["PASS" if c else "FAIL", what])
	_bad += int(not c)


func _nodes() -> int:
	return (p.get_parent().get_children() + _toads[0].get_parent().get_children()).filter(func(n): return not n is AudioStreamPlayer3D).size()       # (Sfx keeps those)


func _process(_d: float) -> bool:
	_f += 1
	game = root.get_node_or_null("Game")
	if _f == 3:
		game.player_class = "grappler"
		game.start_sandbox()
		game.god = true
	if _f == 80:
		p = get_first_node_in_group("Player")
		_weapon()
		_spawn()
	if _f == 100:
		_enemy()
	if _f == 104:
		_was = _nodes()
		_moments()
	if _f == 104 + 90:                     # (or their ticks go on putting up numbers)
		for e in _toads:
			e.status.poison_t = 0.01
			e.status.chill_t = 0.01
			e.status.siphon_t = 0.01
			e.status.burn_t = 0.01
	if _f == 104 + 240:
		_ok(_nodes() <= _was, "everything they throw frees itself (%d left)" % (_nodes() - _was))
		print("FUSION %s" % ("ALL PASS" if _bad == 0 else "%d FAILED" % _bad))
		quit(_bad)
	return false


func _weapon() -> void:
	var Looks: Script = load("res://scripts/Player/weapon_looks.gd")
	var T: Script = game.tree.get_script()
	var code := FileAccess.get_file_as_string("res://shaders/weapon/weapon_looks.gdshader")
	for key: String in T.FUSIONS:
		var id: String = T.perk_id(T.FUSIONS[key][0])
		var two := Array(key.split("+"))
		game.dev_looks = {two[0]: 3, two[1]: 2}
		game.dev_perks = {}
		game.recalc()
		var before: String = p.viewmodel._w3d.looks.fused
		game.dev_perks = {id: true}
		game.recalc()
		_ok(before == "" and p.viewmodel._w3d.looks.fused == id and (Looks.FUSED.has(id) or "uniform float %s " % id in code),
				"%s blends %s and %s, once learned" % [id, two[0], two[1]])
	game.dev_looks = {"burn": 7, "charge": 2, "poison": 5, "chill": 1}
	game.dev_perks = {"superconductor": true}
	_ok(Looks.wanted().size() == 2 and Looks.wanted().has_all(["charge", "chill"]), "a Fusion's pair comes before stronger statuses %s" % Looks.wanted())
	game.dev_perks = {"superconductor": true, "toxic_flare": true}
	_ok(Looks.wanted().keys() == ["burn", "poison"], "of two Fusions, the one with more on your gear")
	game.dev_looks = {}
	game.sandbox = false
	_ok(game.dev_run or Looks.wanted().is_empty(), "F1's Fusions stay out of a normal run")
	game.sandbox = true
	game.dev_perks = {}
	_ok(Looks.wanted().is_empty(), "nothing shows without one")
	var had: Dictionary = game.perks
	game.perks = {"toxic_flare": true}
	_ok(Looks.wanted().is_empty(), "a Fusion learned without a way to apply its statuses doesn't show %s" % Looks.wanted())
	game.perks = {"toxic_flare": true, "kindling": true}
	_ok(Looks.wanted().is_empty(), "nor with only one of them")
	game.perks = {"toxic_flare": true, "kindling": true, "venom_edge": true}
	_ok(Looks.wanted() == {"burn": 0.4, "poison": 0.4}, "with both it does, quietly at first %s" % Looks.wanted())
	game.perks = had
	game.recalc()


func _spawn() -> void:
	var dun = get_first_node_in_group("Dungeon")
	for x in [-1.5, 1.5]:
		var e = dun.ENEMY_SCENES["toad"].instantiate()
		dun.entities.add_child(e)
		dun.register_enemy(e, false)
		e.global_position = p.global_position + p._look_flat() * 4.0 + p._look_flat().cross(Vector3.UP) * x
		e.make_dummy()
		_toads.append(e)


func _enemy() -> void:
	var e = _toads[0]
	var st = e.status
	var code := FileAccess.get_file_as_string("res://shaders/enemy/looks.gdshader")
	var on := {"steam_burst": ["burn", "chill"], "toxic_flare": ["burn", "poison"], "melting_point": ["burn"], "boiling_blood": ["burn", "siphon"],
			"numbing_venom": ["poison", "chill"], "leech": ["poison", "siphon"], "superconductor": ["shock", "chill"],
			"faultline": ["frozen"], "open_vein": ["siphon", "exposed"]}
	for id: String in on:
		st.burn_t = 3.0 if "burn" in on[id] else 0.0
		st._burn_age = 4.0
		st.poison_stacks = 5 if "poison" in on[id] else 0
		st.poison_t = 3.0
		st.chill_t = 3.0 if "chill" in on[id] else 0.0
		st.charge_t = 3.0 if "shock" in on[id] else 0.0
		st.siphon_t = 3.0 if "siphon" in on[id] else 0.0
		st.freeze_t = 1.0 if "frozen" in on[id] else 0.0
		e._weak_t = 0.0
		if "exposed" in on[id]:
			e.expose(1.0, true)
		game.dev_perks = {}
		var without: bool = e.looks._status_wants(st).has(id)
		game.dev_perks = {id: true}
		var with: bool = e.looks._status_wants(st).has(id)
		st.burn_t = 0.0
		st.poison_stacks = 0
		st.charge_t = 0.0
		st.siphon_t = 0.0
		st.freeze_t = 0.0
		_ok(with and not without and not e.looks._status_wants(st).has(id) and (id == "steam_burst" or "uniform float %s " % id in code),       # (that one is only particles)
				id + " shows on the enemy while it works, and ends with it")
	st.chill_t = 0.0
	e._weak_t = 0.0
	game.dev_perks = {}


## The real triggers.
func _moments() -> void:
	var a = _toads[0]
	var b = _toads[1]
	game.dev_perks = {"firestorm": true, "superconductor": true, "galvanic": true, "blood_circuit": true}
	a.apply_burn(5.0, 1.0)
	b.apply_chill(0.3, 1.0)
	b.apply_poison(2, 0.1)
	var n := _nodes()
	a.status.get_script().arc(a, b, 1.0, p, {})
	_ok(_nodes() > n + 8 and b.status.burning(), "an arc with four Fusions at once shows and burns (%d things)" % (_nodes() - n))
	game.dev_perks = {"lightning_rod": true, "weak_point": true, "leech": true, "open_vein": true, "winter_heart": true, "faultline": true}
	n = _nodes()
	b.status.charge_t = 0.0
	var could: bool = b.expose(0.5)
	_ok(could and _nodes() > n + 6 and b.status.charged(), "Lightning Rod and Weak Point strike as it is exposed (%s, %s, %d things)" % [could, b.status.charged(), _nodes() - n])
	a.apply_poison(3, 0.1)
	a.status.add_siphon(0.1, 0.6)
	for i in 5:
		a.apply_chill(0.3, 1.0)
	_ok(p.legend.blood > 0.0, "Winter Heart fills the shield")
	p.legend.blood = 0.0
