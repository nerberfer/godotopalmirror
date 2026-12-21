extends SceneTree
## The run's skill tree (Drayton, Dec 21 2026): scripts/Important/skill_tree.gd, player_skills.gd and everything that asks Game.perk.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/skill_tree_test.gd      (QA_PART=tree|screen|status|strike|class|fight: one part only)
##   tree:    roads are the same every run, clusters reroll and swap places, every node can be reached, a full
##            movement branch and two full status branches cost no more than level 10's points, learning takes the
##            whole path and only when it's affordable, every stat changes the player's stats, and every perk that
##            can roll is asked for somewhere in the code
##   status:  what burns, poison, chill, shock, siphon and Exposed skills do
##   strike:  what the movement and Encore skills do to combo steps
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
	if game != null and not _started and _f >= 3:
		_started = true
		_run()
	return false


func _run() -> void:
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
			await _load(cls)
			await _fight(cls)
	quit(1 if _failed else 0)


func _load(cls: String) -> void:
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
	await _frames(2)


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
			elif n.region in ["basic", "encore"] and (a.nodes[id].fx != n.fx or a.nodes[id].name != n.name):
				roads = false
			if n.kind != "start" and t.path_to(id, {}).is_empty():
				unreached.append(id)
			if n.rolled:
				skills[n.name] = true
		spots[[t.sockets, t.move_spots]] = true
	_check("roads and the Encore hub are the same every run", roads)
	_check("every node can be reached", unreached.is_empty(), str(unreached.slice(0, 5)))
	_check("statuses and movements swap places", spots.size() > 30, str(spots.size()))
	_check("many different skills come up", skills.size() > 70, str(skills.size()))
	var c = Tree3.new(9, "guardian")
	var d = Tree3.new(9, "guardian")
	_check("the same seed gives the same tree", str(c.nodes) == str(d.nodes))
	_check("about 200 nodes", a.nodes.size() > 180 and a.nodes.size() < 220, str(a.nodes.size()))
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
	game.skill_points = path.size() - 1
	_check("a path you can't afford isn't learned", game.take_skill(key) == "1 point short" and game.skills.is_empty(), str(game.skills))
	game.skill_points = path.size() + 2
	_check("one click learns the whole path", game.take_skill(key) == "" and game.skills.size() == path.size() and game.skill_points == 2)
	_check("its perk is on", t.nodes[key].perk == "" or game.perk(t.nodes[key].perk))
	_check("it can't be learned twice", game.take_skill(key) == "Already learned")
	_check("another class's start can't be learned", game.take_skill(t.starts.arcanist) != "")
	var next: String = t.clusters["guardian"][0]
	_check("learned nodes aren't paid for again", game.skill_path(next).is_empty())
	game.new_tree(6)
	_check("a new tree forgets the old one", game.skills.is_empty() and game.perks.is_empty() and game.boons.tree.is_empty())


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
	var all: Array = Tree3.ENCORE_NOTABLES.duplicate()
	for group in [Tree3.STATUS, Tree3.CLASSES, Tree3.MOVES]:
		for k in group:
			all += group[k].notables + group[k]["keys"]
	var missing: Array = []
	for w in all:
		if w[1] != "" and not code.contains("perk(\"%s\")" % w[0].to_lower().replace(" ", "_")):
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
	_check("the points and totals follow", hud._skill_panel._points.text.begins_with(str(10 - path.size())) and hud._skill_panel._totals.text.contains("+"))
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
				game.perks[w[0].to_lower().replace(" ", "_")] = true
	for w in Tree3.ENCORE_NOTABLES:
		game.perks[w[0].to_lower().replace(" ", "_")] = true
	game.force_equip("head", "hatchet", 0)
	var home: Vector3 = p.global_position
	for i in 3:
		get_first_node_in_group("Dungeon").sandbox_spawn("dummy", [])
	await _frames(3)
	var foes: Array = get_nodes_in_group("Enemy")
	var dealt := 0.0
	var hp := {}
	var encores := 0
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
		encores = maxi(encores, m._encores)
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
	_check("%s: a fight with every skill on" % cls, dealt > 100.0 and streak >= 4, "dealt %.0f, streak %d, encores %d" % [dealt, streak, encores])
	print("TREE   (%s dealt %.0f in 15 s, best streak %d, encores %d)" % [cls, dealt, streak, encores])
	_perks([])


# ---------------- statuses ----------------

func _status() -> void:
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
	_check("Smoulder: twice as long, 30% slower (1.4x in all)", absf(smoulder / (h - _hp(e)) - 1.4) < 0.2, "%.1f vs %.1f" % [smoulder, h - _hp(e)])
	_perks(["pyre"])
	e = _enemy(_far())
	for i in 5:
		e.apply_burn(30.0, 3.0)
	_check("Pyre: three burns at once, not five", is_equal_approx(e.status.burn_dps, 30.0), str(e.status.burn_dps))
	_tick(e, 3.2)
	_check("Pyre's burns end", not e.status.burning())
	_perks(["searing_encore", "sanguine_encore"])
	e = _enemy(Vector3(0, 0, 2))
	p.skill_fx.on_encore(m)
	_check("Searing and Sanguine Encore burn and siphon what's near", e.status.burning() and e.status.siphoned())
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
	_check("Toxic Tempo: +2% a stack", is_equal_approx(_hit(e) / d, 1.08), str(_hit(e) / d))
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
	_check("Permafrost: one chill fewer, 0.4 s longer", n == ES.CHILL_FREEZE_AT - 1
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
	e._expose_cd = 3.0
	var first: bool = e.expose(0.5)
	_check("Unmasked: exposing ignores the cooldown", first)
	var o = _enemy(_far())
	o._expose_cd = 3.0
	_check("Unmasked: only once a string", not o.expose(0.5))
	m._end_now()
	_clear()
	await _frames(1)


# ---------------- strikes ----------------

## One combo step of kind `ctx` that hits everything in front of you. Returns what the first enemy lost.
func _strike(e, ctx: String, timed: bool = true, finisher: bool = false) -> float:
	m._end_now()
	m.streak = 0
	m._quality = 0.0
	m._encores = 0
	m._ctx = ctx
	m._perfect_next = timed
	m._sloppy = false
	m._start_step()
	m._finisher = finisher
	m._string_clean = finisher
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
	_check("Curtain Call: +15%", is_equal_approx(_strike(e, "", true, true) / base, 1.15))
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
	_check("Executioner always crits", is_equal_approx(_strike(e, "", true, true) / base, game.stats.crit_mult), str(_strike(e, "", true, true) / base))
	_perks(["pressure"])
	p.stamina = 0.5
	_strike(e, "", true, true)
	_check("Pressure: 1 stamina back", is_equal_approx(p.stamina, 1.5), str(p.stamina))
	m._step_grade = 2
	m._finisher = false
	_perks(["read_the_gap"])
	_check("Read the Gap: +25% to exposed", is_equal_approx(p.skill_fx.target_mult(m, e), 1.25))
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
	var beside = _enemy(Vector3(1.9, 1.6, 3.4))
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
	h = _hp(beside)
	_perks(["wind_shear"])
	p.skill_fx.on_step(m, [e], 10.0, false)
	_check("Wind Shear: 50% beside the target", is_equal_approx(h - _hp(beside), 5.0), str(h - _hp(beside)))
	m._finisher = true
	h = _hp(behind)
	_perks(["skyfall"])
	p.skill_fx.on_step(m, [e], 10.0, false)
	_check("Skyfall: 60% within 4 m", is_equal_approx(h - _hp(behind), 6.0), str(h - _hp(behind)))
	m._finisher = false
	m._ctx = "slide"
	var side = _enemy(Vector3(1.6, 0, 1.2))
	await _frames(1)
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
	# Encore
	e = _enemy(Vector3(0, 0, 2.0))
	await _frames(1)
	for c in [[[], 2], [["full_voice"], 3]]:
		_perks(c[0])
		_loop_with({"dash": true, "jump": true, "slide": true})
		_check("Full Circle adds %d" % c[1], m._encores == c[1], str(m._encores))
	_perks(["encore_stride"])
	p.stamina = 0.5
	_loop_with({"dash": true})
	_check("Encore Stride: 1 stamina a loop", is_equal_approx(p.stamina, 1.5) and m._encores == 1, "%.2f" % p.stamina)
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
	p.stamina = 0.0
	p._dodge_t = 0.2
	p._dodged = false
	p._on_dodge(Atk.new(5.0, e))
	_check("Slipstream gives the dash back", p.stamina > 0.5, str(p.stamina))
	_perks([])
	m._end_now()
	_clear()
	await _frames(1)


## Start the step after a finisher (an Encore loop), with these moves used in the pass before it.
func _loop_with(moves: Dictionary) -> void:
	m._end_now()
	m._ctx = ""
	m._start_step()
	m._encores = 0
	m._pass_moves = moves
	m.step_i = m._chain().size()
	m._perfect_next = true
	m._start_step()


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
	_perks(["unbroken_line"])
	m._ctx = ""
	m._counter_pending = true
	m._counter_kind = "block"
	m._start_step()
	_check("Unbroken Line: a block counter counts as a move", m._pass_moves.has("block"))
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
		p._end_zip(Vector3(1, 0, 0), true)
		speeds.append(Vector2(p.velocity.x, p.velocity.z).length())
	_check("Slingshot: 30% further off a jump", is_equal_approx(speeds[1] / speeds[0], 1.3), str(speeds))
	_perks(["swing_weight", "anchor_point"])
	m._end_now()
	p.velocity = Vector3(10, 0, 0)
	m._ctx = "grapple"
	m._start_step()
	_check("Swing Weight: +2% a m/s", is_equal_approx(p.skill_fx.step_mult(m), 1.2), str(p.skill_fx.step_mult(m)))
	_check("Anchor Point: a grapple strike is a dash and a jump", m._pass_moves.has("dash") and m._pass_moves.has("jump"))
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
