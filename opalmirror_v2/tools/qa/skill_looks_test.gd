extends SceneTree
## What the skill tree's skills look like (SkillLooks, SkillMoments): nothing shows without the skill, each one shows
## while it is on and leaves nothing behind when it ends, every effect in the world frees itself, and F1 > Skills only
## works in the sandbox and dev runs and only lists skills the tree has.
## godot --headless --path . --fixed-fps 60 -s tools/qa/skill_looks_test.gd
const ENDS := 330                # frames until the longest effect (Meat Hook, 4 s) is over
var _f := 0
var _bad := 0
var _was := 0
var _toads: Array = []
var game
var p


func _ok(c: bool, what: String) -> void:
	print("SKILL %s %s" % ["PASS" if c else "FAIL", what])
	_bad += int(not c)


## Meshes wearing a skill, and the bits hung on the weapon.
func _worn() -> int:
	var n := 0
	for mi: MeshInstance3D in p.viewmodel.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_overlay as ShaderMaterial
		n += int(m != null and m.shader == p.viewmodel.skills.WORN)
	return n


func _nodes() -> int:
	return p.get_parent().get_child_count() + _toads.reduce(func(sum, e): return sum + e.get_child_count(), 0)


## Holds `ids` for long enough to ease in, then says how many meshes wear them.
func _hold(show: Dictionary) -> int:
	p.viewmodel.skills.force = show
	for i in 60:
		p.viewmodel.skills.step(1.0 / 60.0, p)
	return _worn()


func _process(_d: float) -> bool:
	_f += 1
	game = root.get_node_or_null("Game")
	if game: game.tree_rules = true
	if _f == 3:
		game.player_class = "grappler"
		game.start_sandbox()
		game.god = true
	if _f == 80:
		p = get_first_node_in_group("Player")
		_states()
		_perks()
		_spawn()
	if _f == 100:
		game.dev_perks = {"phantom": true}               # dashing through an enemy blurs it, and only for the dash
		p._phantom = true
		p._dash_t = 0.1
		p._dash_dir = Vector3.FORWARD
		var home: Vector3 = p.global_position
		p.global_position = _toads[0].global_position + Vector3.UP * 0.5
		var built: int = _toads[0].looks._meshes.size()
		p.skill_fx._phase()
		p.global_position = home
		var blur: Array = _toads[0].looks._blur
		_ok(_toads[0].looks._meshes.size() == built, "Phantom builds no meshes mid-dash, whatever pose the enemy is in (each rebuild froze the game)")
		_ok(blur.all(func(b): return b[2].size() == blur[0][2].size()), "and never copies its own copies")
		p._dash_t = 0.0
		p._phantom = false
		game.dev_perks = {}
		_ok(_toads[0].looks._blur_k > 0.0 and _toads[1].looks._blur_k <= 0.0, "Phantom blurs the enemy you pass through, not the one beside it")
		_was = _nodes()
		_moments()
		_ok(_nodes() > _was + 10, "the moments show (%d things)" % (_nodes() - _was))
	if _f == 100 + ENDS:
		_ok(_nodes() == _was, "and all free themselves (%d left)" % (_nodes() - _was))
		_ok(_toads[0].looks._blur_k <= 0.0 and not _toads[0].looks._blur[0][2][0].visible, "Phantom's blur is over after the dash")
		_toads[0].status.stored = 0.0
		print("SKILL %s" % ("ALL PASS" if _bad == 0 else "%d FAILED" % _bad))
		quit(_bad)
	return false


func _states() -> void:
	var fx = p.skill_fx
	_ok(fx.showing().is_empty(), "nothing shows without skills %s" % fx.showing())
	_ok(_worn() == 0, "and nothing is worn")
	for id in ["current", "frenzy", "grit", "hearth", "edge", "riptide", "polish", "spellblade"]:
		_ok(_hold({id: 1.0}) > 0, id + " is worn")
		_ok(_hold({}) == 0, id + " comes off again")
	for id in ["studs", "trophies", "ghost", "winds", "smear", "lines", "white"]:
		_hold({id: 3.0 if id in ["studs", "trophies", "winds"] else 1.0, "air": 1.0})
		_hold({})
		_ok(p.viewmodel.skills.now.is_empty(), id + " is over when the skill is")
	_ok(p.viewmodel.skills.fade() == Color.WHITE, "your hands are solid again after Ghost Step")
	# the real thing, from the state each skill keeps
	game.dev_perks = {"full_strength": true, "lucky_seven": true, "trophy_hunter": true, "iron_colossus": true}
	game.trophies = 3
	var on: Dictionary = fx.showing()
	_ok(on.has("polish") and on.has("studs") and on.get("trophies") == 3 and on.has("iron"), "full health, timed hits, trophies and Iron Colossus show %s" % on)
	p.health_component.health -= 20.0
	_ok(not fx.showing().has("polish"), "Full Strength's polish goes with the first wound")
	p.health_component.health += 20.0
	game.trophies = 0
	game.dev_perks = {}
	fx._live_t = 1.0
	fx._ghost_t = 1.0
	fx.riptide = true
	_ok(fx.showing().size() == 3 and fx.showing().has_all(["current", "ghost", "riptide"]), "Live Wire, Ghost Step and Riptide show")
	fx._live_t = 0.0
	fx._ghost_t = 0.0
	fx.riptide = false
	_ok(fx.showing().is_empty(), "and stop")


func _perks() -> void:
	game.dev_perks = {"earthshaker": true}
	_ok(game.perk("earthshaker"), "F1 switches a skill on in the sandbox")
	game.sandbox = false
	_ok(game.dev_run or not game.perk("earthshaker"), "but not in a normal run")
	game.sandbox = true
	game.dev_perks = {}
	# every skill in F1's list is one some script asks for, under the name F1 switches on
	var code := ""
	for dir in ["Player", "Important", "Enemies", "UI", "Visual", "World"]:
		for f in DirAccess.get_files_at("res://scripts/" + dir):
			if f.ends_with(".gd"):
				code += FileAccess.get_file_as_string("res://scripts/%s/%s" % [dir, f])
	var T: Script = game.tree.get_script()
	var all: Array = T.COMBO_NOTABLES + [T.COMBO_KEY] + T.FUSIONS.values()
	for group in [T.STATUS, T.MOVES, T.CLASSES]:
		for k in group:
			all += group[k].notables + group[k].keys
	all = all.filter(func(s): return s[1] != "")            # the rest are plain bonuses, left off the list
	var lost := all.map(func(s): return T.perk_id(s[0])).filter(func(id): return not "\"%s\"" % id in code)
	_ok(lost.is_empty(), "all %d skills in F1's list do something %s" % [all.size(), lost])


func _spawn() -> void:
	var dun = get_first_node_in_group("Dungeon")
	for x in [-1.5, 1.5]:
		var e = dun.ENEMY_SCENES["toad"].instantiate()
		dun.entities.add_child(e)
		dun.register_enemy(e, false)
		e.global_position = p.global_position + p._look_flat() * 4.0 + p._look_flat().cross(Vector3.UP) * x
		e.make_dummy()
		_toads.append(e)


func _moments() -> void:
	var M: Script = p.skill_fx.Moments
	var par: Node3D = p.get_parent()
	var a = _toads[0]
	var b = _toads[1]
	var feet: Vector3 = p.global_position + Vector3.DOWN * 0.8
	M.crack(par, feet, 3.0)
	for kind in [M.FIRE, M.ICE, M.BLOOD]:
		M.ring(par, feet, 4.0, kind)
	M.sweep(par, feet, p._look_flat(), 2.8, 60.0)
	M.crawl(par, a.floor_point(), b.floor_point())
	M.glob(par, a.center(), b.center())
	M.drag(par, a.floor_point(), feet)
	M.execute(par, a.center(), 1.5)
	M.burst_cut(par, a.center(), M.ICE)
	M.shockwave(par, p.global_position, a.center())
	M.stick(a, p.viewmodel.hook_model(), p.global_position, 4.0)
	_ok(a.has_node("StuckHook"), "Meat Hook leaves the hook in the enemy")
	M.chain(par, a, b, 0.7)
	M.bolt(par, a.center(), b.center(), Color.WHITE, 2.0)
