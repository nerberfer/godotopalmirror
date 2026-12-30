extends SceneTree
## The weapon in your hand wears your gear's statuses (WeaponLooks): nothing at the start of a run, stronger with
## every 1 on the inventory's number for a status, the two strongest only, skill tree nodes don't count,
## F1's looks stay out of a normal run, every weapon takes every look, and rebuilding the weapon leaves nothing behind.
## godot --headless --path . --fixed-fps 60 -s tools/qa/weapon_looks_test.gd
var DB
var Looks                        # (loaded once the game is up: it names Game)
var _f := 0
var _bad := 0
var game
var p


func _ok(c: bool, what: String) -> void:
	print("LOOK %s %s" % ["PASS" if c else "FAIL", what])
	_bad += int(not c)


## Puts bonuses of each status on the head: {"chill": 3} reads "Chill 3" in the inventory.
func _gear(want: Dictionary) -> void:
	var out: Array = []
	for st: String in want:
		var ids: Array = DB.AFFIX_THEMES.keys().filter(func(id): return DB.AFFIX_THEMES[id][0] == st and DB.gem_of(id) == "")
		for i in int(want[st]):
			out.append({"id": ids[i % ids.size()], "v": 1.0})
	game.equipped.head.affixes = out


func _learn(ids: Array) -> void:
	for id: String in ids:
		game.skills[id] = true


## What the off-hand applies shows on it, not on the weapon (Drayton, Dec 23 2026).
func _hands() -> void:
	game.dev_run = false
	game.dev_looks = {}
	_gear({})
	var gem := func(type: String, bonus: Array = []) -> Dictionary: return {"kind": "gem", "type": type, "rarity": 1, "ilvl": 1, "affixes": bonus}
	game.equipped.gem = gem.call("ruby")
	game.equipped.sgem = gem.call("sapphire")
	_ok(Looks.wanted() == {"burn": 0.2} and Looks.wanted(true) == {"chill": 0.2}, "each gem on the hand that holds it %s %s" % [Looks.wanted(), Looks.wanted(true)])
	game.equipped.sgem = gem.call("sapphire", [{"id": "c_ignite", "v": 40.0}, {"id": "g_topaz"}])
	_ok(Looks.wanted() == {"burn": 0.4} and Looks.wanted(true) == {"chill": 0.2, "charge": 0.2}, "a trigger on the off-hand's gem is on your strikes, an added effect is the off-hand's")
	game.equipped.haft.affixes = [{"id": "chill_time", "v": 1.0}, {"id": "burn_time", "v": 1.0}, {"id": "poison_pct", "v": 20.0}]
	_ok(Looks.wanted() == {"burn": 0.6, "poison": 0.2} and Looks.wanted(true) == {"chill": 0.4, "charge": 0.2}, "what strengthens a status counts for the hand that applies it, or the weapon")
	game.equipped.gem = gem.call("sapphire")
	_ok(Looks.wanted().get("chill") == 0.4 and Looks.wanted(true).get("chill") == 0.4, "applied by both, it shows on both")
	game.equipped.haft.affixes = []
	game.equipped.sgem = gem.call("malachite", [{"id": "g_ruby"}])
	var had: Dictionary = game.perks
	game.perks = {"toxic_flare": true}
	_ok(not Looks.wanted().has("burn") and Looks.wanted(true) == {"poison": 0.4, "burn": 0.4} or Looks.wanted(true) == {"burn": 0.4, "poison": 0.4}, "a Fusion only the off-hand feeds shows there")
	game.equipped.gem = gem.call("ruby")
	_ok(Looks.wanted() == {"burn": 0.4, "poison": 0.4}, "one the weapon feeds shows on the weapon")
	game.equipped.sgem = null
	_ok(Looks.wanted() == {"burn": 0.2}, "a learned Fusion doesn't show while you can only apply one of its two")
	game.equipped.haft.affixes = [{"id": "poison_pct", "v": 20.0}]
	_ok(Looks.fusion_of(Looks.wanted()) == "", "what only strengthens the other doesn't count")
	game.equipped.haft.affixes = [{"id": "c_beat_poison", "v": 1.0}]
	_ok(Looks.fusion_of(Looks.wanted()) == "toxic_flare", "an infusion that applies it does")
	game.equipped.haft.affixes = []
	game.perks = {"toxic_flare": true, "venom_edge": true}
	_ok(Looks.wanted() == {"burn": 0.4, "poison": 0.4}, "so does a skill that applies it")
	game.perks = had
	game.equipped.gem = null
	game.equipped.sgem = null
	game.dev_run = true
	for cls: String in ["guardian", "arcanist", "grappler"]:
		game.player_class = cls
		var kit: Dictionary = DB.starting_kit(cls)
		for slot: String in DB.SLOT_DEFS:
			if not slot in ["head", "haft"]:
				game.equipped[slot] = kit.get(slot)
		game.dev_off_looks = {}
		game.recalc()
		var off: Node = p.viewmodel._off
		var root: Node = {"guardian": off._shield_parts, "arcanist": off._staff_model, "grappler": off._arm}[cls]
		var worn := func(on: Node) -> int: return on.find_children("*", "", true, false).filter(func(n): return n.has_meta("status_look") and not n.is_queued_for_deletion()).size()
		_ok(worn.call(root) == 0, cls + "'s off-hand is bare without one")
		for st: String in game.tree.STATUS:
			game.dev_off_looks = {st: 5}
			for i in 3:
				game.recalc()
				root = {"guardian": off._shield_parts, "arcanist": off._staff_model, "grappler": off._arm}[cls]
			var n: int = worn.call(root)
			_ok(n > 0 and n < 60 and p.viewmodel._w3d.looks.look.is_empty(), "%s's off-hand takes %s, once, the weapon doesn't (%d)" % [cls, st, n])
		if cls == "grappler":
			var fly: Node = (off.hook_model()[0] as Node).duplicate()
			Looks.strip(fly)
			_ok(fly.get_children().filter(func(c): return c.has_meta("status_look")).is_empty(), "the hook in flight doesn't carry them")
			fly.free()
	game.dev_off_looks = {}
	game.recalc()


func _count() -> int:
	return p.viewmodel._w3d._model.find_children("*", "GeometryInstance3D", true, false).size()


func _process(_d: float) -> bool:
	_f += 1
	game = root.get_node_or_null("Game")
	if game: game.tree_rules = true
	if _f == 3:
		game.start_run_as("guardian")
	if _f != 80:
		return false
	DB = load("res://scripts/Items/item_db.gd")
	Looks = load("res://scripts/Player/weapon_looks.gd")
	p = get_first_node_in_group("Player")
	game.god = true
	load("res://scripts/Player/hand_motion.gd").on = false       # parts change in one frame, without being put away first
	var bare := _count()
	var tree: Object = game.tree
	game.dev_looks = {"burn": 7}
	_ok(Looks.wanted().is_empty(), "nothing at the start of a run, F1's looks aside")
	game.dev_looks = {}
	_learn(tree.clusters["guardian"])
	for st: String in tree.STATUS:
		_learn(tree.clusters[st])
	_ok(Looks.wanted().is_empty(), "skill tree nodes don't count")
	var was := 0.0
	for i in range(1, 6):
		_gear({"chill": i})
		var k: float = Looks.wanted().get("chill", 0.0)
		_ok(k > was and DB.kit_status(game.kit()).chill.size() == i, "chill %d in the inventory is stronger (%.2f)" % [i, k])
		was = k
	_ok(was == 1.0, "5 is full strength")
	_gear({"chill": 6, "blood": 2, "poison": 2})
	_ok(Looks.wanted() == {"chill": 1.0, "poison": 0.4}, "the two strongest, the first in the inventory's list on a tie")
	_gear({"chill": 5, "blood": 2, "burn": 3})
	_ok(Looks.wanted().keys() == ["chill", "burn"], "a status that overtakes another takes its place")
	game.recalc()
	_ok(_count() > bare, "gear shows on the weapon")
	_ok(p.viewmodel._w3d.looks.look.keys() == ["chill", "burn"], "the weapon wears them")
	var n := _count()
	for i in 5:
		game.recalc()
	_ok(_count() == n and p.viewmodel._w3d.pivot.get_children().filter(func(c): return not c.is_queued_for_deletion()).size() == 1,
			"a rebuilt weapon leaves nothing behind")
	game.skills = {}
	_gear({})
	game.dev_run = true
	for head: String in ["hatchet", "pick", "maul", "spear", "sickle"]:
		game.equipped.head.type = head
		for st: String in tree.STATUS:
			game.dev_looks = {st: 7}
			game.recalc()
			_ok(_count() > bare, "%s takes %s" % [head, st])
	_hands()
	game.dev_looks = {"burn": 4, "poison": 4}
	game.recalc()
	var l: Node3D = p.viewmodel._w3d.looks
	for i in 10:
		l._process(0.05)
	var fire: ShaderMaterial = l._moving[-1][2][-1]
	var at: Vector3 = fire.get_shader_parameter("flow")
	_ok(at.length() > 1.0, "the fire climbs (%.1f)" % at.length())
	l._was -= Vector3.RIGHT
	l._process(0.05)
	var blown: Vector3 = l._moving[-1][0].global_basis * (fire.get_shader_parameter("lean") / l._moving[-1][1])
	_ok(blown.x < -0.5 and blown.length() <= l.BLOWN_MOST + 0.01, "a swing blows it back (%s)" % blown)
	game.recalc()
	l = p.viewmodel._w3d.looks
	l._process(0.01)
	_ok((l._moving[-1][2][-1].get_shader_parameter("flow") as Vector3).length() >= at.length(), "a rebuilt weapon's fire carries on")
	game.dev_looks = {}
	game.recalc()
	_ok(p.viewmodel._w3d.looks.get_child_count() == 0 and p.viewmodel._w3d.looks.look.is_empty(), "off again")
	print("weapon looks: ", "all passed" if _bad == 0 else "%d FAILED" % _bad)
	quit(_bad)
	return false
