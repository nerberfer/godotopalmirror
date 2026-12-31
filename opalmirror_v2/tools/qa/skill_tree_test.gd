extends SceneTree
## The run's skill tree (Drayton, Dec 21 2026): scripts/Important/skill_tree.gd, player_skills.gd and everything that asks Game.perk.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/skill_tree_test.gd      (QA_PART=tree|screen|status|strike|class|fight: one part only)
##   tree:    roads are the same every run, clusters reroll and swap places, every node can be reached, a full
##            movement branch and two full status branches cost no more than level 10's points, learning takes the
##            whole path and only when it's affordable, every stat changes the player's stats, and every perk that
##            can roll is asked for somewhere in the code
##   status:  what burns, poison, chill, shock, siphon and Exposed skills do
##   strike:  what the movement and Combo skills do to combo steps
##   screen:  the mouse on the map: hovering shows the path, a click learns it, a drag pans and learns nothing
##   fight:   a bot chains timed hits and moves on three dummies with every skill on, as each class
##   class:   Guardian, Grappler and Arcanist skills
## Prints one PASS/FAIL line per check.
const Tree3 := preload("res://scripts/Important/skill_tree.gd")
var _f := 0
var _started := false
var _failed := false
var _row := 0
var game
var p
var m
var ES                           # (loaded once the game is up: naming their classes here would compile them before Game is)
var Atk


func _check(name: String, ok: bool, info: String = "") -> void:
	print("TREE %s %s %s" % ["PASS" if ok else "FAIL", name, info if not ok else ""])
	_failed = _failed or not ok


func _physics_process(_delta: float) -> bool:
	_f += 1
	game = root.get_node_or_null("Game")
	if game: game.tree_rules = true
	if game != null and not _started and _f >= 3:
		_started = true
		_run()
	return false


func _run() -> void:
	game.kill_blows = false                          # (finishers, as before: killing blows have kill_blows_test.gd)
	Atk = load("res://scripts/Components/attack.gd")
	ES = load("res://scripts/Enemies/enemy_status.gd")
	var part := OS.get_environment("QA_PART")
	await _load("guardian")
	if part in ["", "tree"]:
		_layout()
		_learning()
		_stats()
		_perks_used()
	if part in ["", "screen"]:
		await _screen()
		_inventory()
	if part in ["", "status"]:
		await _status()
	if part in ["", "strike"]:
		await _strikes()
	if part in ["", "class"]:
		await _guardian()
		await _load("grappler")
		await _grappler()
		await _load("arcanist")
		await _arcanist()
	if part in ["", "fight"]:
		for cls in ["guardian", "grappler", "arcanist"]:
			await _load(cls, false)
			await _fight(cls)
	quit(1 if _failed else 0)


func _load(cls: String, open: bool = true) -> void:
	var old = get_first_node_in_group("Player")
	game.player_class = cls
	game.start_sandbox()
	for i in 200:
		await physics_frame
		p = get_first_node_in_group("Player")
		if i > 40 and p != null and p != old:
			break
	m = p.melee
	game.god = true
	game.stats.crit = 0.0
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()
	if open:
		_open_floor()
		await _frames(20)
	await _frames(2)


## Stands you on a wide bare floor above the sandbox: its room is new every time, and a wall or rubble in the way of a
## strike or a dash failed checks at random.
func _open_floor() -> void:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1600, 2, 1600)
	shape.shape = box
	slab.add_child(shape)
	p.get_parent().add_child(slab)
	slab.global_position = Vector3(0, 199, 0)
	p.global_position = Vector3(0, 201, 0)
	p.velocity = Vector3.ZERO


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## Only these perks are on; the rest of the tree gives nothing.
func _perks(ids: Array) -> void:
	game.perks = {}
	for id in ids:
		game.perks[id] = true


## A frozen (hand-ticked) enemy with lots of health, `at` metres right, up and ahead of the player.
func _enemy(at: Vector3, hp: float = 100000.0) -> Object:
	var e = load("res://scenes/enemies/dune_burrower.tscn").instantiate()
	p.get_parent().add_child(e)
	e.health_component.set_max(hp, hp)
	var fwd: Vector3 = p._look_flat()
	e.global_position = p.global_position + fwd * at.z + fwd.cross(Vector3.UP) * at.x + Vector3.UP * (at.y - 0.95)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	return e


## Somewhere no other test's enemy is.
func _far() -> Vector3:
	_row += 1
	return Vector3(0, 0, -25.0 - 14.0 * _row)


func _clear() -> void:
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()


func _hp(e) -> float:
	return e.health_component.health


func _tick(e, time: float) -> void:
	var t := 0.0
	while t < time - 0.0001:
		e.status.tick(1.0 / 60.0)
		t += 1.0 / 60.0


func _kill(e) -> void:
	e.health_component.clear_invuln()
	e.health_component.health = 1.0
	p.deal_melee_hit(e, 5.0, 0.0, Vector3.ZERO, Vector3.INF)


func _hit(e) -> float:
	e.health_component.clear_invuln()
	var h := _hp(e)
	p.deal_melee_hit(e, 1.0, 0.0, Vector3.ZERO, Vector3.INF)
	return h - _hp(e)


# ---------------- tree ----------------

func _layout() -> void:
	var a = Tree3.new(1, "guardian")
	var roads := true
	var spots := {}
	var skills := {}
	var unreached: Array = []
	for s in 40:
		var t = Tree3.new(s, "guardian")
		for id in t.nodes:
			var n: Dictionary = t.nodes[id]
			if not a.nodes.has(id) or a.nodes[id].pos.distance_to(n.pos) > 0.01:
				roads = false
			elif n.region in ["basic", "combo"] and (a.nodes[id].fx != n.fx or a.nodes[id].name != n.name):
				roads = false
			if n.kind != "start" and t.path_to(id, {}).is_empty():
				unreached.append(id)
			if n.rolled:
				skills[n.name] = true
		spots[[t.sockets, t.move_spots]] = true
	_check("roads and the Combo hub are the same every run", roads)
	_check("every node can be reached", unreached.is_empty(), str(unreached.slice(0, 5)))
	_check("statuses and movements swap places", spots.size() > 30, str(spots.size()))
	_check("many different skills come up", skills.size() > 70, str(skills.size()))
	var c = Tree3.new(9, "guardian")
	var d = Tree3.new(9, "guardian")
	_check("the same seed gives the same tree", str(c.nodes) == str(d.nodes))
	_check("about 250 nodes", a.nodes.size() > 230 and a.nodes.size() < 270, str(a.nodes.size()))
	_specials()
	var points := 0
	for lv in range(2, 11):
		points += game.points_at(lv)
	for cls in ["guardian", "grappler", "arcanist"]:
		var t = Tree3.new(3, cls)
		var worst := 0
		for mv in t.MOVES:
			for i in 6:
				for j in range(i + 1, 6):
					worst = maxi(worst, _cost(t, t.clusters[mv] + t.clusters[t.sockets[i]] + t.clusters[t.sockets[j]]))
		_check("%s: a movement branch and two statuses fit in level 10's points" % cls, worst <= points, "%d of %d" % [worst, points])
		worst = 0
		for f in t.fusions:
			var two: Array = t.nodes[f].pair
			worst = maxi(worst, _cost(t, t.clusters[two[0]] + t.clusters[two[1]] + [f]))
		_check("%s: any Fusion and both its statuses, filled, for 40 points" % cls, worst <= 40, str(worst))


## The three Fusions, the Wildcards, and skills that would spoil each other.
func _specials() -> void:
	var bad: Array = []
	var wilds := {}
	var fused := {}
	var small := true
	for s in 200:
		for cls in ["guardian", "grappler", "arcanist"]:
			var t = Tree3.new(s, cls)
			if t.fusions.size() != 3 or t.wilds.size() != 3:
				bad.append("%d %s: %d Fusions, %d Wildcards" % [s, cls, t.fusions.size(), t.wilds.size()])
			for i in 3:
				var n: Dictionary = t.nodes[t.fusions[i]]
				var beside: Array = [t.sockets[2 * i], t.sockets[2 * i + 1]]
				if not (beside.has(n.pair[0]) and beside.has(n.pair[1])) or t.near[t.fusions[i]].size() != 2:
					bad.append("%d %s: %s isn't between %s" % [s, cls, n.name, beside])
				fused[n.name] = true
			var names: Array = t.wilds.values().map(func(id): return t.nodes[id].name)
			for w in names:
				wilds[w] = true
				if names.count(w) > 1:
					bad.append("%d %s: %s twice" % [s, cls, w])
			var burn: Array = t.clusters.burn.map(func(id): return t.nodes[id].name)
			if burn.has("Conflagration") and burn.has("Spreading Flame"):
				bad.append("%d %s: Conflagration with Spreading Flame" % [s, cls])
	_check("three Fusions between neighbouring statuses, three different Wildcards, no spoilt pairs", bad.is_empty(), str(bad.slice(0, 4)))
	_check("all 15 Fusions and all 10 Wildcards come up", fused.size() == 15 and wilds.size() == 10, "%d, %d" % [fused.size(), wilds.size()])
	for g in [Tree3.STATUS, Tree3.CLASSES, Tree3.MOVES]:
		for k in g:
			small = small and g[k].notables.size() >= 5 and g[k]["keys"].size() >= 5
	_check("at least 5 notables and 5 keystones everywhere", small)


func _cost(t, want: Array) -> int:
	var have := {}
	while true:
		var best: Array = []
		for id in want:
			if not have.has(id):
				var path: Array = t.path_to(id, have)
				if best.is_empty() or path.size() < best.size():
					best = path
		if best.is_empty():
			return have.size()
		for id in best:
			have[id] = true
	return 0


func _learning() -> void:
	game.new_tree(5)
	var t = game.tree
	var key: String = t.clusters["guardian"][-1]
	var path: Array = game.skill_path(key)
	game.skill_points = 0
	_check("no points, nothing learned", game.take_skill(key) == "No points left" and game.skills.is_empty(), str(game.skills))
	game.skill_points = path.size() - 1
	_check("a path too far is learned as far as the points go", game.take_skill(key) == "" and game.skills.keys() == path.slice(0, -1)
			and game.skill_points == 0, str(game.skills))
	_undoing(path)
	game.skill_points = path.size() + 2
	_check("one click learns the whole path", game.take_skill(key) == "" and game.skills.size() == path.size() and game.skill_points == 2)
	_check("its perk is on", t.nodes[key].perk == "" or game.perk(t.nodes[key].perk))
	_check("it can't be learned twice", game.take_skill(key) == "Already learned")
	_check("another class's start can't be learned", game.take_skill(t.starts.arcanist) != "")
	var next: String = t.clusters["guardian"][0]
	_check("learned nodes aren't paid for again", game.skill_path(next).is_empty())
	_through_a_start()
	game.new_tree(3)
	var road := {"max_health": 0.0}
	for id in game.tree.nodes:
		if game.tree.nodes[id].kind == "small" and game.tree.nodes[id].region == "basic":
			for k in game.tree.nodes[id].fx:
				road[k] = float(road.get(k, 0.0)) + game.tree.nodes[id].fx[k]
	var one: Dictionary = game.tree.stat_sums(game.tree.nodes.keys())
	var twice: Dictionary = game.tree.stat_sums(game.tree.nodes.keys(), 2.0)
	_check("Well Traveled doubles the road nodes only", road.keys().all(func(k): return is_equal_approx(float(twice.get(k, 0.0)) - float(one.get(k, 0.0)), road[k])))
	_perks(["prodigy"])
	var had: int = game.skill_points
	game._level_once()
	_check("Prodigy: 2 more points a level", game.skill_points - had == game.points_at(game.level) + 2)
	game.new_tree(6)
	_check("a new tree forgets the old one", game.skills.is_empty() and game.perks.is_empty() and game.boons.tree.is_empty())


## Another class's start is a free way through (Drayton, Dec 29 2026).
func _through_a_start() -> void:
	game.new_tree(5)
	var t = game.tree
	var other: String = t.starts.arcanist
	var far: String = t.clusters["arcanist"][-1]
	var path: Array = game.skill_path(far)
	var at := -1
	for i in range(1, path.size()):
		if t.start_between(path[i - 1], path[i]) == other:
			at = i
	_check("the way to another class's skills goes through its start, unpaid", at > 0 and not other in path, "%d nodes" % path.size())
	game.skill_points = at
	game.take_skill(path[at - 1])
	_check("...and on from it, one point a node", game.skill_points == 0 and t.open(path[at], game.skills) and game.skill_path(path[at]) == [path[at]])
	game.lock_skills()
	game.skill_points = path.size() - at
	game.take_skill(far)
	_check("...to the end", game.has_skill(far) and game.skill_points == 0 and not game.has_skill(other))
	var sym: Dictionary = load("res://scripts/Important/run_log.gd").symbol_of(t, game.skills)
	_check("...and the run's symbol stays in one piece", sym.nodes.size() == path.size() + 2 and sym.links.size() >= path.size() + 1)
	_check("undoing the far side gives back only that", game.skill_undo(far).size() == path.size() - at)
	game.undo_skill(far)
	_check("...and leaves the rest", game.skills.size() == at and game.skill_points == path.size() - at)
	game.new_tree(5)


## Nothing is final until the screen closes. Starts with all but the last of `path` learned by one click, ends with none.
func _undoing(path: Array) -> void:
	var max_health: float = game.stats.max_health
	_check("undoing the end of a path undoes the path", game.undo_skill(path[-2]).size() == path.size() - 1 and game.skills.is_empty()
			and game.perks.is_empty() and game.fresh_skills.is_empty() and game.skill_points == path.size() - 1)
	_check("undoing takes its stats back", game.boons.tree.is_empty() and game.stats.max_health <= max_health)
	game.take_skill(path[-2])
	game.skill_points = 9
	var side := ""                                   # a branch off the path, before its end
	var stem := -1
	for k in path.size() - 2:
		for n in game.tree.near[path[k]]:
			var from: Array = game.tree.near[n].filter(func(m): return m in path or m == game.tree.start_id())
			if side == "" and not n in path and game.tree.nodes[n].kind != "start" and from == [path[k]]:
				side = n
				stem = k
	game.take_skill(side)
	_check("undoing a path keeps what another node needs", side != "" and game.skill_undo(path[-2]).size() == path.size() - 2 - stem
			and not path[stem] in game.skill_undo(path[-2]), "%s off %d of %d" % [side, stem, path.size()])
	_check("undoing a node takes what hung from it", side in game.skill_undo(path[stem]) and path[-2] in game.skill_undo(path[stem]))
	game.undo_skill(side)
	game.undo_skill(path[-2])
	_check("all undone", game.skills.is_empty(), str(game.skills))
	game.skill_points = 9
	game.take_skill(path[1])
	game.undo_skill(path[1])
	game.take_skill(path[0])
	game.lock_skills()
	game.take_skill(path[1])
	_check("what was learned at an earlier mirror stays", game.undo_skill(path[0]).is_empty() and game.undo_skill(path[1]) == [path[1]]
			and game.skills.keys() == [path[0]])
	game.new_tree(5)


func _stats() -> void:
	var items = load("res://scripts/Items/item_db.gd")
	var none: Dictionary = items.compute_stats(game.equipped, _boons({}))
	var bad: Array = []
	for k in Tree3.STATS:
		if k in ["hook_cd_pct", "reel_pct", "hook_range", "hook_charges", "spell_pct", "spell_cd_pct", "socket_pct"]:
			continue                                 # (_grappler and _arcanist: they need the off-hand)
		var with: Dictionary = items.compute_stats(game.equipped, _boons({k: 0.5}))
		if str(with) == str(none):
			bad.append(k)
	_check("every stat a node gives changes the player's stats", bad.is_empty(), str(bad))
	var two: Dictionary = items.compute_stats(game.equipped, _boons({"damage": 0.1, "max_health": 12.0, "speed": 0.1}))
	_check("damage, health and speed go in as the nodes say", is_equal_approx(two.damage, none.damage * 1.1)
			and is_equal_approx(two.max_health, none.max_health + 12.0) and is_equal_approx(two.attack_speed, none.attack_speed * 1.1))
	# the stats nothing else in the game has: does something read them?
	var code := _code()
	for k in ["dash_surge", "slide_surge", "slide_time", "bash_pct", "shock_time", "poison_time", "siphon_time"]:
		_check("%s is read" % k, code.contains("\"%s\"" % k) or k.ends_with("_surge") and code.contains("_ctx + \"_surge\""))


## The inventory: each skill with an effect of its own on the Skills tab, every plain bonus on Stats or Moves.
func _inventory() -> void:
	game.new_tree(8)
	var inv = get_first_node_in_group("HUD")._inventory
	inv.open()
	_check("the Skills tab says so when it's empty", inv._skills_bb().contains("None yet"))
	var on: Array = []
	var plain: Array = []
	for id: String in game.tree.nodes:
		var n: Dictionary = game.tree.nodes[id]
		if n.kind == "start":
			continue
		game.skills[id] = true
		if n.perk != "":
			game.perks[n.perk] = true
			on.append(n)
		elif n.kind != "small":
			plain.append(n)
	game._tree_changed()
	var skills: String = inv._skills_bb()
	_check("the Skills tab has every skill with its text", on.all(func(n): return skills.contains("]%s[" % n.name) and skills.contains(n.desc)))
	_check("and no plain bonus", not plain.is_empty() and plain.all(func(n): return not skills.contains("]%s[" % n.name)))
	var stats: String = inv._stats_bb()
	var effects: String = inv._effects_bb()
	var combo: String = inv._combo_bb()
	var sums: Dictionary = game.tree.stat_sums(game.skills.keys(), game.road_mult())
	var lost: Array = sums.keys().filter(func(k): return not k in inv.SHOWN_STATS and not (effects if inv.STATUS_STATS.has(k) else combo if k in inv.COMBO_STATS else stats).contains(Tree3.stat_text(k, sums[k])))
	_check("every plain bonus is on the Stats tab, a status's on Effects, a strike's on Combo", lost.is_empty(), str(lost))
	_check("those aren't on Stats too", sums.keys().all(func(k): return not (inv.STATUS_STATS.has(k) or k in inv.COMBO_STATS) or not stats.contains(Tree3.stat_text(k, sums[k]))))
	_check("the Effects tab names every status skill and Fusion", on.all(func(n): return effects.contains("]%s[" % n.name) == (n.kind == "fusion" or Tree3.STATUS.has(n.region))))
	var known: Array = []
	for st in Tree3.STATUS:
		known += (Tree3.STATUS[st].notables + Tree3.STATUS[st]["keys"]).map(func(w): return Tree3.perk_id(w[0]))
	_check("the skills marked as applying a status exist", inv.APPLYING.all(func(q): return q in known))
	game.new_tree(8)
	game.dev_perks = {"full_strength": true}
	_check("a skill switched on in F1 shows too", inv._skills_bb().contains("Full Strength"))
	game.dev_perks = {}
	game._tree_changed()
	inv.close()


func _boons(tree: Dictionary) -> Dictionary:
	var b: Dictionary = game.boons.duplicate()
	b.tree = tree
	return b


func _code() -> String:
	var all := ""
	for dir in ["Player", "Enemies", "Important", "World"]:
		for f in DirAccess.get_files_at("res://scripts/" + dir):
			if f.ends_with(".gd") and f != "skill_tree.gd":
				all += FileAccess.get_file_as_string("res://scripts/%s/%s" % [dir, f])
	return all


func _perks_used() -> void:
	var code := _code()
	var all: Array = Tree3.COMBO_NOTABLES.duplicate()
	for group in [Tree3.STATUS, Tree3.CLASSES, Tree3.MOVES]:
		for k in group:
			all += group[k].notables + group[k]["keys"]
	all += Tree3.WILDCARDS + Tree3.FUSIONS.values()
	var missing: Array = []
	for w in all:
		if w[1] != "" and not code.contains("perk(\"%s\")" % w[0].to_lower().replace(" ", "_").replace("'", "")):
			missing.append(w[0])
	_check("every perk is asked for in the code", missing.is_empty(), str(missing))


# ---------------- the screen ----------------

func _mouse(at: Vector2, button: int = 0, down: bool = false) -> void:
	var e: InputEventMouse = InputEventMouseButton.new() if button != 0 else InputEventMouseMotion.new()
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	if e is InputEventMouseButton:
		e.button_index = button
		e.pressed = down
	root.push_input(e)


## The window never covers the path: every notable and keystone and some small nodes, as each class, at each zoom, from the
## first view (where they're in it) and with the node in the middle.
func _window_clear(view) -> void:
	var covered := 0
	var tried := 0
	var worst := ""
	var step: int = view._step
	var from: Vector2 = view.centre
	for cls in ["guardian", "grappler", "arcanist"]:
		game.player_class = cls
		game.new_tree(8)
		for z in view.ZOOMS.size():
			view._step = z
			view._apply_zoom()
			for id in game.tree.nodes:
				var n: Dictionary = game.tree.nodes[id]
				if n.kind == "start" or n.kind == "small" and id.hash() % 6 != 0:
					continue
				for c in [game.tree.nodes[game.tree.start_id()].pos.move_toward(game.tree.CENTRE, 20.0), n.pos]:
					view.centre = c
					view._clamp()
					if not Rect2(Vector2.ZERO, view.size).has_point(view.to_px(n.pos)):
						continue
					view._set_hover(id, true)
					tried += 1
					var box := Rect2(view._pop.global_position - view.global_position, view._pop.size)
					var hit: int = view._path_marks().filter(func(q): return box.has_point(q)).size()
					if hit > 0:
						covered += 1
						worst = "%s %s zoom %d: %d marks" % [cls, n.name, z, hit]
	_check("the window never covers the path", covered == 0, "%d of %d, last %s" % [covered, tried, worst])
	print("TREE   (%d hovers tried)" % tried)
	game.player_class = "guardian"
	game.new_tree(8)
	view._step = step
	view._apply_zoom()
	view.centre = from


func _screen() -> void:
	game.new_tree(8)
	game.skill_points = 10
	var hud = get_first_node_in_group("HUD")
	hud.show_skills()
	await process_frame
	await process_frame
	var view = hud._skill_panel.view
	var key: String = game.tree.clusters["guardian"][-1]
	var path: Array = game.skill_path(key)
	var at: Vector2 = view.get_global_transform_with_canvas() * view.to_px(game.tree.nodes[key].pos)
	_mouse(at)
	_check("hovering shows the path and its window", view._hover == key and view._path == path and view._pop.visible
			and view._pop_cost.text == "Costs %d points" % path.size() and view._pop_have.text == "You have 10", "%s %s" % [view._hover, view._pop_cost.text])
	_window_clear(view)
	view._set_hover(key)
	var was: Vector2 = view.centre
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	_mouse(at + Vector2(20, 0))
	_mouse(at + Vector2(40, 0))
	_mouse(at + Vector2(40, 0), MOUSE_BUTTON_LEFT, false)
	_check("a drag pans and learns nothing", view.centre.distance_to(was) > 20.0 and game.skills.is_empty(), str(view.centre - was))
	view.centre = was
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	_mouse(at, MOUSE_BUTTON_LEFT, false)
	_check("a click learns the path", game.skills.size() == path.size() and game.skill_points == 10 - path.size(), str(game.skills.size()))
	_check("the first node lights at once, the rest wait", view.waiting() == path.size() - 1 and view._on(path[0]) and view.lighting(key))
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	_mouse(at, MOUSE_BUTTON_LEFT, false)
	_check("a second click while it's still lighting undoes nothing", game.skills.size() == path.size())
	var heard: Array = []
	var hear := func(s): heard.append(s)
	root.get_node("Sfx").played.connect(hear)
	var most := 0
	for i in 300:
		var before: int = view.waiting()
		if before == 0:
			break
		await process_frame
		most = maxi(most, before - view.waiting())
	_check("then one at a time, each with its sound", view.waiting() == 0 and most == 1 and heard.size() == path.size() - 1
			and heard[-1] == "skill_key", "%d at most, %s" % [most, heard])
	_check("the points and totals follow", hud._skill_panel._points.text.begins_with(str(10 - path.size())) and hud._skill_panel._totals.text.contains("+"))
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	_mouse(at, MOUSE_BUTTON_LEFT, false)
	_check("clicking it again undoes it", game.skills.is_empty() and game.skill_points == 10 and heard[-1] == "skill_undo"
			and view._path == path, str(game.skills))
	game.skill_points = 2
	hud._skill_panel.refresh()
	_check("too far: lit and priced as far as the points go", view._reach == 2 and view._pop_after.text.contains("the first 2"), view._pop_after.text)
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	_mouse(at, MOUSE_BUTTON_LEFT, false)
	_check("...and a click learns that much", game.skills.keys() == path.slice(0, 2) and game.skill_points == 0)
	root.get_node("Sfx").played.disconnect(hear)
	var z: float = view.zoom
	_mouse(at, MOUSE_BUTTON_WHEEL_UP, true)
	_check("the wheel zooms", view.zoom > z)
	hud._close_skills()
	_check("closing starts the game again", not paused and not hud._skill_panel.visible)
	game.new_tree(8)
	game.recalc()
	game.stats.crit = 0.0


# ---------------- a fight with everything on ----------------

func _fight(cls: String) -> void:
	for group in [Tree3.STATUS, Tree3.CLASSES, Tree3.MOVES]:
		for k in group:
			for w in group[k].notables + group[k]["keys"]:
				game.perks[w[0].to_lower().replace(" ", "_").replace("'", "")] = true
	for w in Tree3.COMBO_NOTABLES + Tree3.WILDCARDS + Tree3.FUSIONS.values():
		game.perks[w[0].to_lower().replace(" ", "_").replace("'", "")] = true
	game.force_equip("head", "hatchet", 0)
	var home: Vector3 = p.global_position
	for i in 3:
		get_first_node_in_group("Dungeon").sandbox_spawn("dummy", [])
	await _frames(3)
	var foes: Array = get_nodes_in_group("Enemy")
	var dealt := 0.0
	var hp := {}
	var miles := 0
	var streak := 0
	var pressed := false
	var last := -1
	var click := -1
	var held := ""
	var moves := ["sprint", "jump", "slide"]
	var move := 0
	for f in 900:
		await physics_frame
		if held != "":
			Input.action_release(held)
			held = ""
		if p.global_position.distance_to(home) > 5.0:
			p.global_position = home
		var fwd: Vector3 = p._look_flat()
		for i in foes.size():
			var e = foes[i]
			if not is_instance_valid(e) or e.is_dead:
				continue
			dealt += maxf(float(hp.get(i, _hp(e))) - _hp(e), 0.0)
			hp[i] = _hp(e)
			if m.phase != "active":
				e.global_position = p.global_position + fwd * (1.7 if i == 0 else 2.6) + fwd.cross(Vector3.UP) * [0.0, 1.2, -1.2][i % 3] + Vector3.DOWN * 0.9
		streak = maxi(streak, m.streak)
		miles = maxi(miles, m._milestones)
		if click > 0:
			click -= 1
			if click == 0:
				m.press()
				click = -1
		if m.phase == "" and not m.armed and click < 0:
			m.press()
		elif m.phase in ["active", "follow", "hold"] and m._contact_known and not pressed and m.beat_in() <= 0.0:
			pressed = true
			if int(m.step_i) % 2 == 1 or m._is_last():
				held = moves[move % 3]
				move += 1
				Input.action_press("forward")
				Input.action_press(held)
				click = 6
			else:
				m.press()
		if m.phase == "wind" and (int(m.step_i) != last or m._t < 0.02):
			last = int(m.step_i)
			pressed = false
	Input.action_release("forward")
	_check("%s: a fight with every skill on" % cls, dealt > 100.0 and streak >= 4, "dealt %.0f, streak %d, milestones %d" % [dealt, streak, miles])
	print("TREE   (%s dealt %.0f in 15 s, best streak %d, milestones %d)" % [cls, dealt, streak, miles])
	_perks([])


# ---------------- statuses ----------------

func _status() -> void:
	game.stats.crit = 0.0                             # (the tree part works the stats out again, crits included)
	_perks([])
	# burn
	var a = _enemy(_far())
	var at: Vector3 = Vector3(0, 0, -25.0 - 14.0 * _row)
	var b = _enemy(at + Vector3(3, 0, 0))
	_perks(["spreading_flame"])
	a.apply_burn(30.0, 3.0)
	_kill(a)
	_check("Spreading Flame passes the burn on", b.status.burning() and is_equal_approx(b.status.burn_dps, 10.0), str(b.status.burn_dps))
	_perks(["kindling"])
	var e = _enemy(_far())
	var d := _hit(e)
	_check("Kindling burns for 20% of the first hit", is_equal_approx(e.status.burn_dps * 3.0, d * 0.2), "%.2f of %.2f" % [e.status.burn_dps * 3.0, d])
	e.status.burn_t = 0.0
	_hit(e)
	_check("Kindling only burns once an enemy", not e.status.burning())
	_perks(["smoulder"])
	e = _enemy(_far())
	e.apply_burn(30.0, 3.0)
	var h := _hp(e)
	_tick(e, 6.1)
	var smoulder: float = h - _hp(e)
	_perks([])
	e = _enemy(_far())
	e.apply_burn(30.0, 3.0)
	h = _hp(e)
	_tick(e, 6.1)
	_check("Smoulder: burns last twice as long", absf(smoulder / (h - _hp(e)) - 2.0) < 0.2, "%.1f vs %.1f" % [smoulder, h - _hp(e)])
	_perks(["pyre"])
	e = _enemy(_far())
	for i in 5:
		e.apply_burn(30.0, 3.0)
	_check("Pyre: three burns at once, not five", is_equal_approx(e.status.burn_dps, 30.0), str(e.status.burn_dps))
	_tick(e, 3.2)
	_check("Pyre's burns end", not e.status.burning())
	_perks(["searing_crescendo", "sanguine_crescendo"])
	e = _enemy(Vector3(0, 0, 2))
	p.skill_fx.on_milestone(m)
	_check("Searing and Sanguine Crescendo burn and siphon what's near", e.status.burning() and e.status.siphoned())
	_perks(["hearthside"])
	_check("Hearthside: stamina 20% faster near a fire", is_equal_approx(p.skill_fx.stamina_mult(), 1.2))
	e.status.burn_t = 0.0
	_check("Hearthside: not without one", is_equal_approx(p.skill_fx.stamina_mult(), 1.0))
	# poison
	_perks(["contagion"])
	a = _enemy(_far())
	b = _enemy(Vector3(3, 0, -25.0 - 14.0 * _row))
	a.apply_poison(4, 1.0)
	_kill(a)
	_check("Contagion passes half the stacks", b.status.poison_stacks == 2 and b.status.poisoned(), str(b.status.poison_stacks))
	_perks(["plague_heart"])
	a = _enemy(_far())
	b = _enemy(Vector3(2, 0, -25.0 - 14.0 * _row))
	a.apply_poison(a.status.cap(), 1.0)
	_check("Plague Heart bursts at full stacks", b.status.poison_stacks == 3, str(b.status.poison_stacks))
	b.status.poison_t = 0.0
	b.status.poison_stacks = 0
	a.apply_poison(1, 1.0)
	_check("Plague Heart waits before the next burst", not b.status.poisoned())
	_perks([])
	e = _enemy(_far())
	d = _hit(e)
	e.apply_poison(4, 1.0)
	_perks(["toxic_tempo"])
	var with_poison := _hit(e) / d
	_check("Toxic Tempo: +2% a stack", is_equal_approx(with_poison, 1.08), str(with_poison))
	e = _enemy(_far())
	e.apply_poison(e.status.cap(), 1.0)
	_perks([])
	h = _hp(e)
	_tick(e, 3.95)
	d = h - _hp(e)
	e = _enemy(_far())
	e.apply_poison(e.status.cap(), 1.0)
	_perks(["festering"])
	h = _hp(e)
	_tick(e, 3.95)
	_check("Festering ticks faster at full stacks", h - _hp(e) > d * 1.1, "%.1f vs %.1f" % [h - _hp(e), d])
	# chill
	_perks(["permafrost"])
	e = _enemy(_far())
	var n := 0
	while not e.status.frozen() and n < 10:
		e.apply_chill(0.3, 3.0)
		n += 1
	_check("Permafrost: two chills fewer, 0.4 s longer", n == ES.CHILL_FREEZE_AT - 2
			and is_equal_approx(e.status.freeze_t, ES.FREEZE_TIME + 0.4), "%d chills, %.1f s" % [n, e.status.freeze_t])
	_perks(["avalanche"])
	a = _enemy(_far())
	b = _enemy(Vector3(3, 0, -25.0 - 14.0 * _row))
	a.apply_chill(0.3, 3.0)
	_kill(a)
	_check("Avalanche chills the others", b.status.chilled())
	_clear()
	_perks(["rime_step"])
	e = _enemy(Vector3(0, 0, 1.2))
	e.apply_chill(0.3, 3.0)
	n = e.status.chill_build
	p._dash_t = 0.1
	p.skill_fx.tick(0.01)
	p.skill_fx.tick(0.01)
	p._dash_t = 0.0
	_check("Rime Step chills once a dash", e.status.chill_build == n + 1, str(e.status.chill_build))
	# shock
	_perks(["capacitor"])
	a = _enemy(_far())
	b = _enemy(Vector3(3, 0, -25.0 - 14.0 * _row))
	a.apply_charge()
	d = _hit(a)
	_check("Capacitor stores 10% of a hit", is_equal_approx(a.status.stored, d * 0.1), str(a.status.stored))
	h = _hp(b)
	_kill(a)
	_check("Capacitor lets it go when the enemy dies", _hp(b) < h)
	for c in [[[], false], [["spark_gap"], true]]:
		_perks(c[0])
		a = _enemy(_far())
		b = _enemy(Vector3(2, 0, -25.0 - 14.0 * _row))
		e = _enemy(Vector3(4, 0, -25.0 - 14.0 * _row))
		b.apply_charge()
		h = _hp(e)
		ES.arc(a, b, 5.0, p, {a: 1})
		_check("an arc %s an unshocked enemy" % ("with Spark Gap jumps to" if c[1] else "leaves out"), (_hp(e) < h) == c[1])
	# exposed, siphon
	_perks(["cruel_angle"])
	e = _enemy(_far())
	e.expose(5.0)
	game.stats.crit = 0.9
	n = 0
	for i in 60:
		e.health_component.clear_invuln()
		n += int(p.deal_melee_hit(e, 0.01, 0.0, Vector3.ZERO, Vector3.INF).crit)
	game.stats.crit = 0.0
	_check("Cruel Angle: +10% crit chance on exposed enemies", n == 60, "%d of 60" % n)
	_perks([])
	e = _enemy(_far())
	d = _hit(e)
	e.apply_siphon(1.0)
	_perks(["hemorrhage"])
	_check("Hemorrhage: +10%", is_equal_approx(_hit(e) / d, 1.1))
	p.legend.blood = 5.0
	_check("Hemorrhage: +30% with the blood shield up", is_equal_approx(_hit(e) / d, 1.3))
	p.legend.blood = 0.0
	_perks([])
	e = _enemy(_far())
	e.apply_siphon(10.0)
	h = _hp(e)
	_tick(e, 2.95)
	d = h - _hp(e)
	_perks(["bloodletting"])
	e = _enemy(_far())
	e.apply_siphon(10.0)
	h = _hp(e)
	_tick(e, 2.95)
	_check("Bloodletting ticks faster", h - _hp(e) > d * 1.1, "%.1f vs %.1f" % [h - _hp(e), d])
	_perks([])
	p.legend.blood = 20.0
	p.legend._blood_idle = 99.0
	p.legend.tick(0.1)
	d = 20.0 - p.legend.blood
	_perks(["clotting"])
	p.legend.blood = 20.0
	p.legend.tick(0.1)
	_check("Clotting: the blood shield fades half as fast", is_equal_approx(20.0 - p.legend.blood, d * 0.5))
	p.legend.blood = 0.0
	_perks(["unmasked"])
	e = _enemy(_far())
	m._end_now()
	m._ctx = ""
	m._start_step()
	m._counted = true
	m.combo = 4
	e._expose_cd = 3.0
	_check("Unmasked: not below 5 combo", not e.expose(0.5))
	m.combo = 5
	_check("Unmasked: no cooldown from 5 combo", e.expose(0.5))
	m._end_now()
	_clear()
	await _frames(1)
	await _status_new()
	await _fusions()


## The dot damage `e` takes over `time` s.
func _over(e, time: float) -> float:
	var h := _hp(e)
	_tick(e, time)
	return h - _hp(e)


func _pair(gap: float = 3.0) -> Array:
	var at := _far()
	return [_enemy(at), _enemy(at + Vector3(gap, 0, 0))]


## The skills added on Dec 21 2026.
func _status_new() -> void:
	var e = _enemy(_far())
	e.apply_burn(30.0, 3.0)
	var d := _over(e, 1.0)
	_perks(["white_heat"])
	m._ctx = ""
	m._start_step()
	m._counted = true
	m.combo = 5
	e = _enemy(_far())
	e.apply_burn(30.0, 3.0)
	var hot := _over(e, 1.0)
	m.combo = 4
	e = _enemy(_far())
	e.apply_burn(30.0, 3.0)
	_check("White Heat: double from streak 5, not before", is_equal_approx(hot, d * 2.0) and is_equal_approx(_over(e, 1.0), d), "%.1f, %.1f" % [hot, d])
	m._end_now()
	_perks(["conflagration"])
	var two := _pair(2.0)
	two[0].apply_burn(30.0, 3.0)
	_tick(two[0], 1.1)
	_check("Conflagration spreads after a second, ending with the first", two[1].status.burning()
			and absf(two[1].status.burn_t - two[0].status.burn_t) < 0.15, "%.2f / %.2f" % [two[1].status.burn_t, two[0].status.burn_t])
	_perks(["bottomless"])
	e = _enemy(_far())
	e.apply_poison(30, 1.0)
	_check("Bottomless: 30 stacks", e.status.poison_stacks == 30, str(e.status.poison_stacks))
	_perks([])
	e = _enemy(_far())
	e.apply_poison(4, 1.0)
	var h := _hp(e)
	e.status.rupture()
	_check("Rupture: everything the poison had left, and it stays", is_equal_approx(h - _hp(e), 24.0) and e.status.poison_stacks == 4, str(h - _hp(e)))
	_perks(["patient_killer"])
	game.stats.crit = 1.0
	e = _enemy(_far())
	e.apply_poison(4, 1.0)
	d = _over(e, 0.9)
	_check("Patient Killer: poison ticks crit", is_equal_approx(d, 4.0 * float(game.stats.crit_mult)), str(d))
	game.stats.crit = 0.0
	# chill
	_perks(["shatter"])
	two = _pair(3.0)
	two[0].health_component.set_max(200.0, 200.0)
	two[0].status.freeze_t = 1.0
	h = _hp(two[1])
	_kill(two[0])
	_check("Shatter: 20% of its max health", is_equal_approx(h - _hp(two[1]), 40.0), str(h - _hp(two[1])))
	_perks([])
	e = _enemy(_far())
	d = _hit(e)
	_perks(["absolute_zero"])
	for i in 5:
		e.apply_chill(0.3, 3.0)
	_check("Absolute Zero: a 2 s freeze", is_equal_approx(e.status.freeze_t, 2.0), str(e.status.freeze_t))
	_check("Absolute Zero: the hit doubles and breaks it", is_equal_approx(_hit(e), d * 2.0) and not e.status.frozen())
	_perks(["cold_blooded"])
	e = _enemy(_far())
	e.apply_chill(0.3, 3.0)
	_check("Cold Blooded: deal 20% more, take 20% less", is_equal_approx(_hit(e), d * 1.2)
			and is_equal_approx(p.skill_fx.taken_mult(Atk.new(10.0, e)), 0.8))
	# shock
	_perks(["overcharge"])
	var line: Array = []
	var at := _far()
	for i in 9:
		line.append(_enemy(at + Vector3(2.0 * i, 0, 0)))
		line[i].apply_charge()
	h = _hp(line[8])
	ES.arc(null, line[0], 10.0, p, {})
	_check("Overcharge: a ninth jump, 20% more each", absf(h - _hp(line[8]) - 10.0 * pow(1.2, 8)) < 0.5, str(h - _hp(line[8])))
	_perks(["live_current"])
	e = _enemy(Vector3(0, 0, 1.0))
	p.skill_fx.on_dash()
	p.skill_fx.on_beat_move("dash")
	p.skill_fx._pass_by()
	_check("Live Current shocks what the dash passes", e.status.charged() and p.skill_fx.arc_mult() == 1.5)
	p.skill_fx._live_t = 0.0
	_clear()
	await _frames(1)
	_perks(["closed_circuit"])
	e = _enemy(_far())
	h = _hp(e)
	ES.arc(null, e, 10.0, p, {})
	_check("Closed Circuit: again for 60%", is_equal_approx(h - _hp(e), 16.0), str(h - _hp(e)))
	# exposed
	_perks([])
	e = _enemy(_far())
	d = _hit(e)
	_perks(["kill_window"])
	e.expose(3.0)
	var early := _hit(e) / d
	e._tick_weak(1.1)
	_check("Kill Window: double for a second, then the usual", is_equal_approx(early, 2.0) and is_equal_approx(_hit(e) / d, 1.3), str(early))
	_perks(["killer_instinct"])
	e = _enemy(_far())
	m._ctx = ""
	m._start_step()
	var ks: Array = [p.skill_fx.crit_mult(e), p.skill_fx.crit_mult(e), p.skill_fx.crit_mult(e)]
	_check("Killer Instinct: 15% more a crit", is_equal_approx(ks[0], 1.0) and is_equal_approx(ks[2], 1.3), str(ks))
	_perks(["marked_prey"])
	m._step_grade = 2
	m._step_hit = true
	e.expose(0.5)
	for i in 300:
		e._tick_weak(1.0 / 60.0)
	_check("Marked Prey: still exposed 5 s later", e.exposed())
	var o = _enemy(_far())
	o.expose(0.5)
	for i in 60:
		e._tick_weak(1.0 / 60.0)
	_check("Marked Prey: until another is", not e.exposed() and p.skill_fx.marked == o)
	m._end_now()
	# siphon
	_perks(["blood_pact"])
	_check("Blood Pact: a shield as big as your health", is_equal_approx(p.legend.blood_cap(), float(game.stats.max_health) * (1.0 + float(game.stats.get("blood_cap", 0.0)))))
	_perks(["blood_frenzy"])
	e = _enemy(_far())
	e.apply_siphon(1.0)
	_kill(e)
	_check("Blood Frenzy: +40%", is_equal_approx(p.skill_fx.weapon_mult(), 1.4))
	p.skill_fx._frenzy_t = 0.0
	_perks(["bursting_heart"])
	_clear()
	e = _enemy(Vector3(0, 0, 3.0))
	await _frames(1)
	h = _hp(e)
	p.legend.blood = 5.0
	p.legend.soak(20.0)
	_check("Bursting Heart: 3 times what the shield could hold", is_equal_approx(h - _hp(e), p.legend.blood_cap() * 3.0), str(h - _hp(e)))
	# Wildcards
	_perks([])
	d = _hit(e)
	_perks(["collector"])
	e.apply_poison(1, 0.1)
	e.apply_charge()
	_check("Collector: 10% a status", is_equal_approx(_hit(e) / d, 1.2))
	_perks(["trophy_hunter"])
	game.trophies = 4
	_check("Trophy Hunter: 3% an elite", is_equal_approx(_hit(e) / d, 1.12))
	game.trophies = 0
	_perks(["full_strength"])
	p.health_component.health = p.health_component.MaxHealth
	var full := _hit(e) / d
	p.health_component.health -= 5.0
	_check("Full Strength: +25% at full health only", is_equal_approx(full, 1.25) and is_equal_approx(_hit(e) / d, 1.0), str(full))
	p.health_component.health = p.health_component.MaxHealth
	_perks(["overkill"])
	two = _pair(3.0)
	h = _hp(two[1])
	two[0].health_component.health = 1.0
	p.deal_melee_hit(two[0], 5.0, 0.0, Vector3.ZERO, Vector3.INF)
	_check("Overkill: the rest hits the next one", is_equal_approx(h - _hp(two[1]), d * 5.0 - 1.0), "%.1f of %.1f" % [h - _hp(two[1]), d * 5.0])
	var seven: Array = []
	_perks(["lucky_seven"])
	p.skill_fx._timed = 0
	for i in 14:
		seven.append(p.skill_fx.lucky_step(true))
	_check("Lucky Seven: the 7th and the 14th", seven.count(true) == 2 and seven[6] and seven[13])
	_perks([])
	_clear()
	await _frames(1)


## All 15, one at a time.
func _fusions() -> void:
	var e = _enemy(_far())
	e.apply_poison(4, 1.0)
	var d := _over(e, 1.9)
	_perks(["toxic_flare"])
	e = _enemy(_far())
	e.apply_poison(4, 1.0)
	e.apply_burn(0.0003, 3.0)
	var got := _over(e, 1.9)
	_check("Toxic Flare: three times as fast", absf(got / d - 3.0) < 0.35, "%.1f vs %.1f" % [got, d])
	_perks(["steam_burst"])
	var two := _pair(3.0)
	two[0].apply_burn(300.0, 3.0)
	var h := [_hp(two[0]), _hp(two[1])]
	for i in 5:
		two[0].apply_chill(0.3, 3.0)
	_check("Steam Burst: all the burn, to both, and the fire is out", is_equal_approx(h[0] - _hp(two[0]), 300.0) and is_equal_approx(h[1] - _hp(two[1]), 300.0)
			and not two[0].status.burning(), "%.0f, %.0f" % [h[0] - _hp(two[0]), h[1] - _hp(two[1])])
	_perks(["firestorm"])
	two = _pair(3.0)
	two[0].apply_burn(30.0, 3.0)
	ES.arc(two[0], two[1], 1.0, p, {})
	_check("Firestorm: the full burn", is_equal_approx(two[1].status.burn_dps, 10.0) and is_equal_approx(two[1].status.burn_t, 3.0))
	_perks(["melting_point"])
	e = _enemy(_far())
	e.apply_burn(50.0, 5.0)
	_tick(e, 2.8)
	var before: bool = e.exposed()
	_tick(e, 0.4)
	_check("Melting Point: exposed after 3 s of fire", not before and e.exposed())
	_perks([])
	e = _enemy(_far())
	e.apply_burn(30.0, 3.0)
	d = _over(e, 1.0)
	_perks(["boiling_blood"])
	e = _enemy(_far())
	e.apply_burn(30.0, 3.0)
	e.apply_siphon(0.0001)
	p.legend.blood = 0.0
	got = _over(e, 1.0)
	_check("Boiling Blood: 50% more, and it fills the shield", absf(got / d - 1.5) < 0.01 and absf(p.legend.blood - got * 0.5) < 0.1, "%.1f vs %.1f, %.1f" % [got, d, p.legend.blood])
	p.legend.blood = 0.0
	_perks(["numbing_venom"])
	e = _enemy(_far())
	e.apply_poison(1, 1.0)
	e.apply_chill(0.3, 10.0)
	_tick(e, 8.0)
	_check("Numbing Venom: 2 stacks a chill, and it never runs out", e.status.poison_stacks == 3, str(e.status.poison_stacks))
	_perks(["galvanic"])
	e = _enemy(_far())
	e.apply_poison(1, 1.0)
	ES.arc(null, e, 1.0, p, {})
	_check("Galvanic: 3 stacks an arc", e.status.poison_stacks == 4)
	_perks(["weak_point"])
	e = _enemy(_far())
	e.apply_poison(4, 1.0)
	h[0] = _hp(e)
	e.expose(1.0)
	_check("Weak Point: 3 s of poison at once, and it stays", absf(h[0] - _hp(e) - 12.0 * 1.3) < 0.1 and e.status.poison_stacks == 4, str(h[0] - _hp(e)))
	_perks(["leech"])
	e = _enemy(_far())
	e.apply_poison(5, 0.0)
	e.apply_siphon(1.0)
	_check("Leech: twice as fast at 5 stacks", is_equal_approx(e.status.siphon_rate(), 2.0))
	_perks(["superconductor"])
	e = _enemy(_far())
	e.apply_chill(0.3, 5.0)
	h[0] = _hp(e)
	ES.arc(null, e, 10.0, p, {})
	d = h[0] - _hp(e)
	e.status.freeze_t = 1.0
	h[0] = _hp(e)
	ES.arc(null, e, 10.0, p, {})
	_check("Superconductor: crits, double on frozen", is_equal_approx(d, 10.0 * float(game.stats.crit_mult)) and is_equal_approx(h[0] - _hp(e), d * 2.0), "%.1f" % d)
	_perks(["faultline"])
	e = _enemy(_far())
	for i in 5:
		e.apply_chill(0.3, 5.0)
	_check("Faultline: frozen is exposed, crits 50% more", e.exposed() and is_equal_approx(p.skill_fx.crit_mult(e), 1.5))
	_perks(["winter_heart"])
	e = _enemy(_far())
	p.legend.blood = 1.0
	_hit(e)
	var chilled: bool = e.status.chilled()
	for i in 5:
		e.apply_chill(0.3, 5.0)
	_check("Winter Heart: hits chill, a freeze fills the shield", chilled and is_equal_approx(p.legend.blood, p.legend.blood_cap()))
	p.legend.blood = 0.0
	_perks(["lightning_rod"])
	e = _enemy(_far())
	e.expose(2.0)
	h[0] = _hp(e)
	ES.arc(null, e, 10.0, p, {})
	_check("Lightning Rod: exposing shocks, arcs double", e.status.charged() and is_equal_approx(h[0] - _hp(e), 26.0), str(h[0] - _hp(e)))
	_perks(["blood_circuit"])
	e = _enemy(_far())
	ES.arc(null, e, 10.0, p, {})
	_check("Blood Circuit: half the arc into the shield", is_equal_approx(p.legend.blood, 5.0), str(p.legend.blood))
	p.legend.blood = 0.0
	_perks(["open_vein"])
	e = _enemy(_far())
	e.apply_siphon(1.0)
	e.expose(2.0)
	_check("Open Vein: three times as fast while exposed", is_equal_approx(e.status.siphon_rate(), 3.0))
	# without their Fusions, two statuses do nothing to each other
	_perks([])
	two = _pair(3.0)
	for i in 5:
		two[0].apply_burn(30.0, 3.0)
		two[0].apply_poison(1, 1.0)
		two[0].apply_chill(0.3, 3.0)
	_check("no Fusion, no reaction", two[0].status.burning() and two[0].status.poison_stacks == 5 and two[0].status.poison_rate() == 1.0
			and _hp(two[0]) == 100000.0 and _hp(two[1]) == 100000.0)
	_clear()
	await _frames(1)


# ---------------- strikes ----------------

## One combo step of kind `ctx` that hits everything in front of you. Returns what the first enemy lost.
func _strike(e, ctx: String, timed: bool = true, finisher: bool = false) -> float:
	m._end_now()
	m.streak = 0
	m._quality = 0.0
	m._clear_count()
	m._ctx = ctx
	m._perfect_next = timed
	m._sloppy = false
	m._start_step()
	m._finisher = finisher
	p._surge_t = 0.0
	for n in get_nodes_in_group("Enemy"):
		n.health_component.clear_invuln()
	var h := _hp(e)
	m._hit_enemies(Vector2(-70, 0), Vector2(70, 0), 3.5)
	return h - _hp(e)


func _strikes() -> void:
	game.force_equip("head", "hatchet", 0)           # (the War Pick crits on exposed enemies by itself)
	game.stats.crit = 0.0
	p.camera.rotation.x = 0.0
	var e = _enemy(Vector3(0, 0, 2.0))
	await _frames(1)
	_perks([])
	var base := _strike(e, "dash")
	_check("(a test strike lands)", base > 0.0)
	_perks(["blade_rush"])
	_strike(e, "dash", false)
	var with: int = m.streak
	_perks([])
	_strike(e, "dash", false)
	_check("Blade Rush: one more link", with == m.streak + 1, "%d vs %d" % [with, m.streak])
	game.flawless_timing = false                       # (spacing alone: this strike has no click to time)
	_perks(["blade_rush"])                             # (and the kill glow counts it: asked before the click and during the swing)
	m._prime("dash", 1)
	m.streak = 4
	var said: float = m.next_blow(e)
	m._fire_armed()
	_check("...which the kill glow knows", said > 0.0 and is_equal_approx(said, m.next_blow(e)), "%.2f, %.2f" % [said, m.next_blow(e)])
	m.cancel()
	_perks([])
	# the weapon bonus "Flawless hits +1 combo count"
	for d in [1.6, 1.8, 2.0, 2.2, 2.4, 2.6]:
		e.global_position = p.global_position + p._look_flat() * d + Vector3.DOWN * 0.95
		await _frames(1)
		_strike(e, "")
		if m._step_grade == 2:
			break
	_check("(a Flawless test strike)", m._step_grade == 2)
	var plain_count: int = m.combo
	game.stats.combo = {"c_flawless": 1.0}
	_strike(e, "")
	game.stats.combo = {}
	_check("a Flawless hit counts double with the weapon bonus", m._step_grade == 2 and plain_count > 0 and m.combo == plain_count + 1, "%d vs %d" % [m.combo, plain_count])
	game.flawless_timing = true
	e.global_position = p.global_position + p._look_flat() * 2.0 + Vector3.DOWN * 0.95
	await _frames(1)
	_perks(["live_wire"])
	_strike(e, "dash")
	_check("Live Wire shocks", e.status.charged())
	_perks(["venom_edge"])
	_strike(e, "")
	_check("Venom Edge: a stack from a timed hit", e.status.poison_stacks == 1, str(e.status.poison_stacks))
	_perks(["red_tide"])
	_strike(e, "slide")
	_check("Red Tide siphons", e.status.siphoned())
	_perks(["undertow"])
	e._yank_t = 0.0
	_strike(e, "slide")
	_check("Undertow pulls", e._yank_t > 0.0)
	_clear()
	# finishers
	e = _enemy(Vector3(0, 0, 2.0))
	await _frames(1)
	_perks([])
	base = _strike(e, "", true, true)
	_perks(["curtain_call"])
	_strike(e, "", true, true)
	_check("Curtain Call: +10% for each finisher before", is_equal_approx(p.skill_fx.step_mult(m), 1.0 + 0.1 * m._finishers) and m._finishers > 0, str(m._finishers))
	e.status.burn_t = 5.0
	_perks(["flashpoint"])
	_check("Flashpoint: +20% to burning", is_equal_approx(_strike(e, "", true, true) / base, 1.2))
	e.status.burn_t = 0.0
	e.status.freeze_t = 1.0
	_perks([])
	base = _strike(e, "", true, true)
	_perks(["brittle_bones"])
	_check("Brittle Bones: +30% to frozen", is_equal_approx(_strike(e, "", true, true) / base, 1.3))
	e.status.freeze_t = 0.0
	e.expose(20.0)
	_perks([])
	base = _strike(e, "", true, true)
	_perks(["executioner"])
	_check("Executioner always crits, for 50% more", is_equal_approx(_strike(e, "", true, true) / base, game.stats.crit_mult * 1.5), str(_strike(e, "", true, true) / base))
	_perks(["pressure"])
	p.stamina = 0.5
	_strike(e, "", true, true)
	_check("Pressure: 1 stamina back", is_equal_approx(p.stamina, 1.5), str(p.stamina))
	m._step_grade = 2
	m._finisher = false
	_perks(["read_the_gap"])
	var gap_near = _enemy(Vector3(3, 0, 2.0))
	var gap_far = _enemy(Vector3(5, 0, 2.0))
	await _frames(1)
	p.skill_fx.on_step(m, [e], 10.0, false)
	_check("Read the Gap: nothing from one that isn't exposed", not gap_near.exposed())
	p.skill_fx.on_step(m, [e], 10.0, true)
	_check("...from an exposed one, the nearest other is", gap_near.exposed() and not gap_far.exposed())
	for g in [gap_near, gap_far]:
		g.remove_from_group("Enemy")
		g.queue_free()
	_perks(["frostbite"])
	e.apply_chill(0.3, 3.0)
	m._step_counter = true
	m._step_counter_kind = "dash"
	_check("Frostbite: +10% from dodge counters", is_equal_approx(p.skill_fx.target_mult(m, e), 1.1))
	var o = _enemy(_far())
	_perks(["seam_finder"])
	p.skill_fx.on_step_hit(m, o)
	_check("Seam Finder exposes", o.exposed())
	m._step_counter = false
	_clear()
	# extra targets
	e = _enemy(Vector3(0, 0, 2.0))
	var behind = _enemy(Vector3(0, 0, 4.7))
	var beside = _enemy(Vector3(2.4, 0, 2.0))
	await _frames(1)
	m._ctx = "dash"
	m._perfect = true
	var hb := _hp(behind)
	_perks(["piercing_dash"])
	p.skill_fx.on_step(m, [e], 10.0, false)
	_check("Piercing Dash hits the one behind", is_equal_approx(hb - _hp(behind), 10.0), str(hb - _hp(behind)))
	_perks(["afterimage"])
	var h := _hp(e)
	p.skill_fx.on_step(m, [e], 10.0, false)
	_check("Afterimage isn't at once", _hp(e) == h)
	await _frames(24)
	_check("Afterimage hits again at 40%", is_equal_approx(h - _hp(e), 4.0), str(h - _hp(e)))
	m._ctx = "air"
	beside.global_position = e.global_position + Vector3(2.4, 0, 0)      # (you can nudge them apart while the Afterimage plays)
	h = _hp(beside)
	_perks(["wind_shear"])
	p.skill_fx.on_step(m, [e], 10.0, false)
	_check("Wind Shear: 50% beside the target", is_equal_approx(h - _hp(beside), 5.0), str(h - _hp(beside)))
	# ...and by a real jump strike, on one out of the blade's reach behind the target, but not on one farther off
	var off = _enemy(Vector3(0, 0, 5.2))
	beside.global_position = p.global_position + p._look_flat() * -9.0
	p.velocity = Vector3.ZERO
	for put in [[e, 2.0], [behind, 4.4], [off, 5.2]]:
		put[0].global_position = p.global_position + p._look_flat() * put[1] + Vector3.DOWN * 0.95      # (struck this frame: the next one moves any that stand in a wall)
	h = _hp(behind)
	var h_off := _hp(off)
	var cut := _strike(e, "air")
	_check("...from a real jump strike too", cut > 0.0 and is_equal_approx((h - _hp(behind)) / cut, 0.5), "%.1f of %.1f" % [h - _hp(behind), cut])
	_check("...within 2 m only", _hp(off) == h_off, str(h_off - _hp(off)))
	off.remove_from_group("Enemy")
	off.queue_free()
	behind.global_position = p.global_position + p._look_flat() * 4.7 + Vector3.DOWN * 0.95
	await _frames(1)
	m._ctx = "air"
	m._perfect = true
	m._finisher = true
	h = _hp(behind)
	_perks(["skyfall"])
	p.skill_fx.on_step(m, [e], 10.0, false)
	_check("Skyfall: 60% within 4 m", is_equal_approx(h - _hp(behind), 6.0), str(h - _hp(behind)))
	m._finisher = false
	m._ctx = "slide"
	var side = _enemy(Vector3(1.6, 0, 1.2))
	await _frames(1)
	var ahead: Vector3 = p._look_flat()
	side.global_position = p.global_position + ahead * 1.2 + ahead.cross(Vector3.UP) * 1.6 + Vector3.DOWN * 0.95
	h = _hp(side)
	_perks(["sweeping_slide"])
	p.skill_fx.on_step(m, [e], 10.0, false)
	_check("Sweeping Slide hits in 120 degrees", is_equal_approx(h - _hp(side), 10.0), str(h - _hp(side)))
	m._ctx = ""
	m._step_grade = 2
	side.apply_charge()
	h = _hp(side)
	_perks(["storm_herald"])
	p.skill_fx.on_step(m, [e], 10.0, false)
	_check("Storm Herald arcs to shocked enemies", h - _hp(side) > 3.9, str(h - _hp(side)))
	_perks([])
	_clear()
	# milestones
	e = _enemy(Vector3(0, 0, 2.0))
	await _frames(1)
	for c in [[[], 5], [["full_voice"], 4]]:
		_perks(c[0])
		m._clear_count()
		m._add_count(c[1] - 1)
		var before: int = m._milestones
		m._add_count(2)
		_check("a milestone at %d combo" % c[1], before == 0 and m._milestones == 1, "%d then %d" % [before, m._milestones])
	_perks(["long_stride"])
	p.stamina = 0.5
	m._clear_count()
	m._add_count(5)
	_check("Long Stride: 1 stamina a milestone", is_equal_approx(p.stamina, 1.5), "%.2f" % p.stamina)
	_perks([])
	m.phase = "active"
	m._counted = true
	m._quality = 0.0
	m.streak = 24
	m.combo = 25
	var plain: float = m._climb()
	_perks(["standing_ovation"])
	root.get_node("Game").combo_timer = false        # (without the timer's slower climb)
	_perks([])
	plain = m._climb()
	_perks(["standing_ovation"])
	_check("Standing Ovation: 5 past 20 combo count twice", is_equal_approx(m._climb() - plain, m.STREAK_STEP * 5.0), "%.2f, %.2f" % [plain, m._climb()])
	m.combo = 20
	_check("...and nothing before", is_equal_approx(m._climb(), plain))
	root.get_node("Game").combo_timer = true
	m.streak = 90
	_check("...and with the timer it can reach x5", is_equal_approx(m._climb(), 5.0), "%.2f" % m._climb())
	m.streak = 24
	m._end_now()
	m._clear_count()
	# Riptide: the plain step after a slide strike
	_perks(["riptide"])
	_strike(e, "slide")
	_check("Riptide is ready after a slide strike", p.skill_fx.riptide)
	m._t = 0.0
	m.phase = "follow"
	m._ctx = ""
	m._next_ctx = ""
	p._dash_ago = 99.0
	m._chain_next()
	_check("Riptide makes the next step a dash strike", m._ctx == "dash", m._ctx)
	_check("Riptide is used up", not p.skill_fx.riptide)
	m._end_now()
	# moves
	_perks([])
	var dodge: float = m._dodge_time()
	m._last_move = "slide"
	_perks(["low_profile"])
	_check("Low Profile: 0.1 s longer after a slide", is_equal_approx(m._dodge_time(), dodge + 0.1))
	_perks([])
	p.velocity.y = 0.0
	p.combo_pogo()
	var v: float = p.velocity.y
	_perks(["high_pogo"])
	p.velocity.y = 0.0
	p.combo_pogo()
	_check("High Pogo bounces 30% higher", is_equal_approx(p.velocity.y * p.velocity.y / (v * v), 1.3))
	p.velocity = Vector3.ZERO
	await _frames(100)
	p.global_position.y += 3.0
	p.velocity.y = -2.0
	p.combo_hold()
	h = p.global_position.y
	await _frames(12)
	_check("Hang Time holds you up", absf(p.global_position.y - h) < 0.1, "%.2f" % (p.global_position.y - h))
	await _frames(60)
	_check("Hang Time lets go", p.global_position.y < h - 1.0, "%.2f" % (p.global_position.y - h))
	_perks(["air_jump", "double_dash"])
	_check("Air Jump and Double Dash", p._max_air_jumps(game.stats) == (2 if game.stats.double_jump else 1) and p._max_dashes() == 2)
	_perks(["momentum_edge"])
	p.velocity = Vector3(30, 0, 0)
	_check("Momentum Edge: +40% at speed", is_equal_approx(p._momentum_mult(), 1.4), str(p._momentum_mult()))
	p.velocity = Vector3.ZERO
	_perks(["ash_walker"])
	p._sliding = true
	p.skill_fx._was_sliding = false
	p.skill_fx.tick(0.01)
	_check("Ash Walker lays fire while you slide", p.legend._trails.size() == 1 and p.legend._trails[0].kind == "fire")
	p._sliding = false
	_perks(["slipstream"])
	p.health_component.health = p.health_component.MaxHealth - 20.0
	var hurt: float = p.health_component.health
	p.stamina = 0.0
	p._dash_paid = 1.0
	p._dodged = false
	p.dash_dodged()
	_check("Slipstream heals on a dash dodge", p.health_component.health > hurt + 4.9, "%.1f" % (p.health_component.health - hurt))
	_check("Slipstream: half a bar on top of the dash", is_equal_approx(p.stamina, 1.5), str(p.stamina))
	_perks([])
	m._end_now()
	_clear()
	await _frames(1)
	await _moves_new()


## The movement skills added on Dec 21 2026, and the combo Wildcards.
func _moves_new() -> void:
	var e = _enemy(Vector3(0, 0, 2.0))
	await _frames(1)
	var fx = p.skill_fx
	_perks([])
	var base := _strike(e, "dash")
	_perks(["running_start"])
	m.step_i = -1
	_check("Running Start: a dash strike opening a string", is_equal_approx(_strike(e, "dash") / base, 1.4) or m.step_i != 0, "step %d" % m.step_i)
	_perks(["blade_rush"])
	_strike(e, "dash")
	fx._rushes = [m._string_serial, 2]
	_check("Blade Rush: 20% more each", is_equal_approx(fx.step_mult(m), 1.4), str(fx.step_mult(m)))
	_perks(["razors_edge"])
	m._step_counter = true
	m._step_counter_kind = "dash"
	_check("Razor's Edge: dodge counters double", is_equal_approx(fx.step_mult(m), 2.0))
	m._step_counter = false
	_perks(["variety_show"])
	m._specials = {"dash": true, "air": true, "down": true}
	_check("Variety Show: 12% for each kind", is_equal_approx(fx.step_mult(m), 1.24), str(fx.step_mult(m)))
	m._ctx = "slide"
	_perks(["opening_act"])
	e.health_component.health = e.health_component.MaxHealth
	var fresh: float = fx.target_mult(m, e)
	e.health_component.health -= 10.0
	_check("Opening Act: double at full health only", is_equal_approx(fresh, 2.0) and is_equal_approx(fx.target_mult(m, e), 1.0))
	_perks(["low_blow"])
	e.health_component.health = e.health_component.MaxHealth * 0.3
	_check("Low Blow: 30% under a third", is_equal_approx(fx.target_mult(m, e), 1.3))
	e.health_component.health = e.health_component.MaxHealth
	_perks(["grit"])
	p._sliding = true
	_check("Grit: 30% less while sliding", is_equal_approx(fx.taken_mult(Atk.new(10.0, e)), 0.7))
	p._sliding = false
	var steps := 0
	_perks(["steady_hands"])
	m._clear_count()
	m._add_count(20)
	m.streak = 20
	m._quality = 10.0
	m._streak_add = 0
	m._counted = true
	await _frames(2)
	var hud = get_first_node_in_group("HUD")
	var climbed: float = m._climb()
	m.hurt()
	steps += int(m.running())
	_check("Steady Hands: a hit halves the combo, its multiplier and its timer", m.combo == 10 and m.streak == 10 \
			and is_equal_approx(m._quality, 5.0) and m._climb() < climbed and m._climb() > 1.0 and m.time_left <= m.timer_full(),
			"%d combo, x%.2f -> x%.2f, %.1f s" % [m.combo, climbed, m._climb(), m.time_left])
	await _frames(2)
	_check("...it isn't shown as lost, and the panel has the new count", m.alive and hud._style_panel._lost <= 0.0 and hud._str_hits == 10)
	m.hurt()
	steps += int(m.running())
	_check("...only once a combo", steps == 1 and m.combo == 0, str(steps))
	m._end_now()
	_perks(["ghost_step"])
	p.health_component.clear_invuln()
	fx.on_dodge("dash")
	_check("Ghost Step: untouchable after a dodge", p.health_component._invuln > 0.4)
	p.health_component.clear_invuln()
	_perks(["blitz"])
	_clear()
	await _frames(1)
	e = _enemy(Vector3(0, 0, 1.0))
	var h := _hp(e)
	fx.on_dash()
	fx.on_beat_move("dash")
	fx._pass_by()
	fx._pass_by()
	_check("Blitz: 60% once a dash", is_equal_approx(h - _hp(e), float(game.stats.damage) * 0.6), str(h - _hp(e)))
	fx.on_dash()
	_perks(["earthshaker"])
	h = _hp(e)
	fx.on_land()
	var idle := _hp(e) == h
	fx.on_jump()
	fx.on_land()
	_check("Earthshaker: half a hit when a jump lands", idle and is_equal_approx(h - _hp(e), float(game.stats.damage) * 0.5), str(h - _hp(e)))
	_perks(["light_landing", "never_land"])
	p.stamina = 0.5
	fx._air_strike_ago = 0.3
	fx.on_land()
	_check("Light Landing: half a bar", is_equal_approx(p.stamina, 1.0), str(p.stamina))
	m._ctx = "air"
	m._perfect = true
	fx.on_step(m, [e], 1.0, false)
	_check("Never Land: all your stamina", is_equal_approx(p.stamina, p._stamina_max()))
	m._end_now()
	# real falls and dashes
	_clear()
	await _frames(20)
	var home: Vector3 = p.global_position
	_perks(["stomp"])
	e = _enemy(Vector3(0, 0, 0))
	e.global_position = p.global_position + Vector3.DOWN * 0.95
	h = _hp(e)
	p.global_position = home + Vector3.UP * 4.0
	p.velocity = Vector3.ZERO
	var up := 0.0
	for i in 60:
		await physics_frame
		up = maxf(up, p.velocity.y)
	_check("Stomp: hits what you land on and bounces you", is_equal_approx(h - _hp(e), float(game.stats.damage) * 0.6) and up > 3.0, "%.1f, up %.1f" % [h - _hp(e), up])
	_clear()
	_perks(["sky_dancer"])
	p.global_position = home + Vector3.UP * 4.0
	p.velocity = Vector3.ZERO
	var down := 0.0
	for i in 30:
		await physics_frame
		down = minf(down, p.velocity.y)
	_check("Sky Dancer: a slow fall", down > -4.4 and down < -2.0, str(down))
	fx._air_hits = 9
	_check("Sky Dancer: up to 60% in the air", is_equal_approx(fx.step_mult(m), 1.6), str(fx.step_mult(m)))
	await _frames(120)
	var far: Array = []
	for ids in [[], ["phantom"]]:
		_perks(ids)
		p.global_position = home
		p.velocity = Vector3.ZERO
		p.stamina = p._stamina_max()
		e = _enemy(Vector3(0, 0, 2.0))
		e.process_mode = Node.PROCESS_MODE_INHERIT
		e.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		e.process_mode = Node.PROCESS_MODE_DISABLED
		await _frames(30)
		Input.action_press("forward")
		Input.action_press("sprint")
		await physics_frame
		await physics_frame
		Input.action_release("sprint")
		for i in 40:
			if p._dash_t <= 0.0:
				break
			await physics_frame
		Input.action_release("forward")
		far.append(Vector2(p.global_position.x - home.x, p.global_position.z - home.z).length())
		_clear()
		await _frames(10)
	_check("Phantom: through an enemy, and far", far[1] > 4.0 and far[1] > far[0] * 1.7, str(far))
	_check("Phantom: enemies are solid again afterwards", p.collision_mask & 4 == 4)
	p.global_position = home
	_perks([])
	await _frames(5)


# ---------------- classes ----------------

func _guardian() -> void:
	var e = _enemy(Vector3(0, 0, 2.0))
	_perks(["second_wind", "glacier_heart"])
	p.stamina = 0.5
	e.apply_chill(0.3, 3.0)
	p._on_blocked(e, 5.0, true, false)
	_check("Second Wind: 1 stamina from a perfect block", is_equal_approx(p.stamina, 1.5), str(p.stamina))
	_check("Glacier Heart freezes a chilled attacker", e.status.frozen())
	_perks(["bastion"])
	p.blocking = true
	p._block_t = 5.0
	p._bastion_t = 0.0
	_check("(a held shield isn't perfect)", not p._block_perfect())
	for i in 61:
		p._bastion(1.0 / 60.0)
	_check("Bastion: perfect after 1 s", p._block_perfect())
	p._on_blocked(null, 1.0, true, false)
	_check("Bastion is used up by a block", not p._block_perfect())
	p.blocking = false
	_perks(["aegis_strike"])
	m._finisher = true
	m.phase = "follow"
	_check("Aegis Strike: the shield is up in a finisher's follow-through", p._guard_up())
	m.phase = "wind"
	_check("Aegis Strike: not in its wind-up", not p._guard_up())
	m._end_now()
	p.skill_fx.aegis = true
	m._ctx = ""
	m._start_step()
	m._finisher = true
	_check("Aegis Strike: a hit blocked that way doubles the next finisher", is_equal_approx(p.skill_fx.step_mult(m), 2.0))
	p.skill_fx.aegis = false
	m._end_now()
	_perks(["retribution"])
	var h := _hp(e)
	p._on_blocked(e, 7.0, true, false)
	_check("Retribution: 5 times what it stopped", is_equal_approx(h - _hp(e), 35.0), str(h - _hp(e)))
	var items = load("res://scripts/Items/item_db.gd")
	_check("Iron Colossus: twice the guard", is_equal_approx(items.compute_stats(game.equipped, _boons({"guard_pct": 1.0})).guard_max,
			items.compute_stats(game.equipped, _boons({})).guard_max * 2.0))
	_perks(["unbroken_line"])
	m._ctx = ""
	m._counter_pending = true
	m._counter_kind = "block"
	m._start_step()
	_check("Unbroken Line: a block counter adds 3 combo", m._links == 3, str(m._links))
	m._end_now()
	_perks(["backstep"])
	p.dashed_back = true
	m._ctx = "dash"
	_check("Backstep: +25% out of a back dash", is_equal_approx(p.skill_fx.step_mult(m), 1.25))
	m._ctx = ""
	var shoves: Array = []
	for ids in [[], ["shoulder_check"]]:
		_perks(ids)
		p._bash_cd = 0.0
		p.guard = 100.0
		e._knock = Vector3.ZERO
		e.health_component.clear_invuln()
		p._bash()
		shoves.append(e._knock.length())
	_check("Shoulder Check shoves harder", shoves[1] > shoves[0] * 1.5, str(shoves))
	_perks(["last_stand"])
	game.god = false
	p._second_wind = true
	_check("Last Stand saves you once", p._on_lethal() and not p._on_lethal())
	game.god = true
	_perks(["rampart"])
	var shot := _Shot.new()
	shot.shooter = e
	p.get_parent().add_child(shot)
	shot.global_position = p.global_position + p._look_flat() * 1.5
	p.blocking = true
	p._block_t = 5.0
	p.guard = 100.0
	_check("Rampart sends a blocked shot back at half damage", p.try_reflect(shot) and is_equal_approx(shot.sent, 0.5), str(shot.sent))
	_perks([])
	_check("(without it the shot isn't sent back)", not p.try_reflect(shot) or game.stats.emblem == "reflect")
	p.blocking = false
	shot.queue_free()
	_clear()
	await _frames(1)


class _Shot extends Node3D:
	var shooter = null
	var damage := 4.0
	var sent := 0.0
	func reflect(_by, mult: float) -> void:
		sent = mult


func _grappler() -> void:
	var items = load("res://scripts/Items/item_db.gd")
	var none: Dictionary = items.compute_stats(game.equipped, _boons({}))
	var bad: Array = []
	for k in ["hook_cd_pct", "reel_pct", "hook_range", "hook_charges"]:
		if str(items.compute_stats(game.equipped, _boons({k: 1.0}))) == str(none):
			bad.append(k)
	_check("every grapple stat goes in", bad.is_empty(), str(bad))
	var e = _enemy(Vector3(0, 0, 6.0))
	var o = _enemy(Vector3(2.2, 0, 6.0))
	await _frames(1)
	_perks(["catch_breath", "chain_gang"])
	p.stamina = 0.5
	p._on_hook_enemy(e)
	_check("Catch Breath: half a stamina", is_equal_approx(p.stamina, 1.0), str(p.stamina))
	_check("Chain Gang drags the ones beside it", o._yank_t > 0.0 and o._yank_by == e)
	_perks(["meat_hook"])
	var d := _hit(e)
	p._on_hook_enemy(e)
	_check("Meat Hook: 40% more", is_equal_approx(_hit(e) / d, 1.4))
	_perks(["chain_reaction"])
	m._ctx = "grapple"
	p.hook_charges = 0
	var dead = _enemy(_far(), 1.0)
	_kill(dead)
	p.skill_fx.on_step(m, [dead], 1.0, false)
	_check("Chain Reaction: every charge back", p.hook_charges == int(game.stats.hook_charges))
	m._end_now()
	_perks(["wrecking_ball"])
	var hit = _enemy(Vector3(0.6, 0, 4.0))
	var h := _hp(hit)
	p.skill_fx.wreck(e, 0.5)
	e.global_position = hit.global_position + p._look_flat() * 0.3
	p.skill_fx._wreck_tick(0.01)
	p.skill_fx._wreck_tick(0.01)
	_check("Wrecking Ball: a normal hit to what it crashes into, once", is_equal_approx(h - _hp(hit), float(game.stats.damage)), str(h - _hp(hit)))
	p.skill_fx._wreck = {}
	_perks(["free_zip"])
	p._hook_miss = false
	p._hook_ring = false
	p._hook_enemy = null
	p._hook_point = p.global_position + Vector3(0, 0, -8)
	var r: float = p._hook_reload
	p._hook_land()
	_check("Free Zip: half a charge back", is_equal_approx(p._hook_reload - r, float(game.stats.hook_cd) * 0.5), str(p._hook_reload - r))
	p.release_grapple_for_strike()
	var speeds: Array = []
	for ids in [[], ["slingshot"]]:
		_perks(ids)
		p._hook_ring = false
		p._end_zip(Vector3(1, 0, 0), true, false)
		speeds.append(Vector2(p.velocity.x, p.velocity.z).length())
	_check("Slingshot: 30% further off a jump", is_equal_approx(speeds[1] / speeds[0], 1.3), str(speeds))
	_perks(["swing_weight", "anchor_point"])
	m._end_now()
	p.velocity = Vector3(10, 0, 0)
	m._ctx = "grapple"
	m._start_step()
	_check("Swing Weight: +2% a m/s, on top of the speed every grapple strike counts", is_equal_approx(p.skill_fx.step_mult(m), 1.2 * (1.0 + PlayerSkills.SPEED_DMG * (10.0 - Player.RUN_SPEED))), str(p.skill_fx.step_mult(m)))
	_check("Anchor Point: a grapple strike adds 1 more", m._links == (3 if m._earned() else 2), str(m._links))
	m._end_now()
	p.velocity = Vector3.ZERO
	_perks([])
	_clear()
	await _frames(1)


func _bolts() -> Array:
	return p.get_parent().get_children().filter(func(c): return c.get("spell_string") != null and not c.is_queued_for_deletion())


func _arcanist() -> void:
	var items = load("res://scripts/Items/item_db.gd")
	var none: Dictionary = items.compute_stats(game.equipped, _boons({}))
	var bad: Array = []
	for k in ["spell_pct", "spell_cd_pct", "socket_pct"]:
		if str(items.compute_stats(game.equipped, _boons({k: 1.0}))) == str(none):
			bad.append(k)
	_check("every staff stat goes in", bad.is_empty(), str(bad))
	_perks([])
	var e = _enemy(_far())
	var d := _hit(e)
	_perks(["spellblade"])
	_check("Spellblade: 100% instead of 80%", is_equal_approx(_hit(e) / d, 1.25), str(_hit(e) / d))
	p.skill_fx.on_cast()
	_check("Spellblade: +30% after a spell", is_equal_approx(p.skill_fx.weapon_mult(), 1.3))
	p.skill_fx._blade_t = 0.0
	_perks(["open_channel", "grand_finale", "arcane_weave"])
	m._ctx = ""
	m._start_step()
	m._finisher = true
	m._step_grade = 2
	var were := _bolts().size()
	p.skill_fx.on_step(m, [], 0.0, false)
	_check("Open Channel, Grand Finale, Arcane Weave", p.skill_fx.free_spell and p.skill_fx.finale and _bolts().size() == were + 1)
	p.skill_fx.free_spell = false
	p.skill_fx.finale = false
	for b in _bolts():
		b.queue_free()
	m._end_now()
	_perks(["overflow"])
	p.spell_charges = 0
	p.on_kill()
	_check("Overflow: a charge a kill more", p.spell_charges == mini(1 + int(game.boons.kill_charge), int(game.stats.spell_charges)), str(p.spell_charges))
	_perks(["ward_strike"])
	m._end_now()
	p.ward_hp = 50.0
	p.ward_max = 50.0
	p.ward_t = 5.0
	p._block_check(Atk.new(5.0, e))
	_check("Ward Strike primes a counter", m.armed and m._counter_kind == "ward" and m._counter_pending)
	m._disarm()
	m._end_now()
	p.ward_hp = 0.0
	_perks(["blink_edge"])
	_clear()
	e = _enemy(Vector3(0, 0, 3.0))
	var far = _enemy(Vector3(5, 0, 3.0))
	var h := _hp(e)
	p.skill_fx.blink_cut(p.global_position, p.global_position + p._look_flat() * 6.0, 10.0, 0, 1.0)
	_check("Blink Edge cuts what you pass and nothing else", h - _hp(e) > 5.0 and _hp(far) == h, str(h - _hp(e)))
	_perks(["resonant_staff"])
	var s: int = m.streak
	m._spell_opened_string = true
	p.melee.spell_link()
	_check("Resonant Staff: a spell is a link", m.streak == s + 1)
	m._end_now()
	# bolts
	_clear()
	await _frames(2)
	var one = _enemy(Vector3(0, 0, 4.0), 1.0)
	one.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	_enemy(Vector3(3.5, 0, 7.0))
	_enemy(Vector3(-3.5, 0, 7.0))
	_perks(["echo_bolt"])
	var spells = load("res://scripts/Player/spells.gd")
	var before := _bolts().size()
	_check("(Arcane Bolt casts)", spells.cast(p, "arcane", 1.0) and _bolts().size() == before + 1)
	var most := 0
	for i in 40:
		await physics_frame
		if one == null or not is_instance_valid(one) or one.is_dead:
			most = maxi(most, _bolts().size())
	_check("Echo Bolt: the bolt that kills goes on as two", most == 2, str(most))
	# Twin Cast, through the cast button
	_clear()
	await _frames(60)
	for c in [[[], 1], [["twin_cast"], 2]]:
		_perks(c[0])
		m.cancel()
		m.movement("dash")
		p.spell_charges = 2
		var had: Array = _bolts()
		Input.action_press("block")
		var cast := {}
		for i in 20:
			await physics_frame
			for b in _bolts():
				if not b in had:
					cast[b.get_instance_id()] = b.damage
		Input.action_release("block")
		_check("a cast off a dash fires %d and costs one charge" % c[1], cast.size() == c[1] and p.spell_charges == 1, "%s, %d" % [cast, p.spell_charges])
		await _frames(60)
	_perks([])
	_clear()
	await _frames(1)
