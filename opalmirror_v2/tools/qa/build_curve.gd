extends SceneTree
## Not a pass/fail test: how strong builds get floor by floor, to size the enemy curve (Game.enemy_health_mult and
## enemy_damage_mult; notes/enemy-design.md "Floor curve").
## A run's loot and levels up to each floor are rolled with the game's own odds, two ways:
##   plain:  wears whatever has the best numbers, spends points on its class, movement and the roads
##   strong: hunts two neighbouring statuses in loot and on the tree, with their keystones and Fusion
## Then a bot chains timed hits and moves on three dummies, and a line gives the middle roll's damage a second on the one in
## front and on all three (with the middle half of the rolls), and the health a hit has to get through (max health over the share that gets past the armor).
## The bot never misses a beat, so compare floors and builds with each other; the numbers themselves are a ceiling.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/build_curve.gd
## QA_FLOORS=1,3,6 QA_BUILD=plain|strong QA_CLASS=guardian QA_ROLLS=8 (runs a floor) QA_TIME=12 (s a fight)
const LEVELS_A_FLOOR := 1.8      # (level 10 on floor 6)

var _started := false
var _f := 0
var game
var p
var m
var DB


func _physics_process(_delta: float) -> bool:
	_f += 1
	game = root.get_node_or_null("Game")
	if game != null and not _started and _f >= 3:
		_started = true
		_run()
	return false


func _env(key: String, or_else: String) -> String:
	return OS.get_environment(key) if OS.has_environment(key) else or_else


func _run() -> void:
	DB = load("res://scripts/Items/item_db.gd")
	var cls := _env("QA_CLASS", "guardian")
	for fl in _env("QA_FLOORS", "1,2,3,4,5,6,8,10,12").split(","):
		for build in _env("QA_BUILD", "plain,strong").split(","):
			var one: Array = []
			var all: Array = []
			var tough: Array = []
			var what := ""
			for i in int(_env("QA_ROLLS", "8")):
				seed(hash([fl, i, cls]))             # (both builds see the same drops)
				await _load(cls)
				game.new_tree(randi())
				what = _build(int(fl), build == "strong")
				tough.append(float(game.stats.max_health) / _through())
				var r: Array = await _fight(float(_env("QA_TIME", "12")))
				one.append(r[0])
				all.append(r[1])
			print("CURVE %-9s floor %2s %-6s  one %5.0f  all %5.0f (%.0f to %.0f)  tough %4.0f  level %2d  last: %s" % [cls, fl, build,
					_at(one, 0.5), _at(all, 0.5), _at(all, 0.25), _at(all, 0.75), _at(tough, 0.5), game.level, what])
	quit()


## How far up the sorted list: 0.5 is the middle one.
func _at(a: Array, share: float) -> float:
	a.sort()
	return a[int((a.size() - 1) * share)]


## The share of a plain hit your gear lets through.
func _through() -> float:
	return (1.0 - float(game.stats.damage_reduction)) * float(game.stats.get("dmg_taken", 1.0))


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
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()
	await physics_frame


# ---------------- a run's loot and levels ----------------

## Everything picked up and learned on the floors before `fl`. Returns what the build is after.
func _build(fl: int, strong: bool) -> String:
	var t = game.tree
	var want: Array = []
	var fusion := ""
	if strong:
		fusion = t.fusions[randi() % 3]
		want = t.nodes[fusion].pair
	else:
		randi()
	for f in range(1, fl):
		game.floor_num = f
		var count := mini(3 + f * 2, 22)
		for i in count:
			var elite: bool = randf() < game.elite_chance()
			if elite or randf() < 0.12:
				_take([DB.roll_part(f, 0.6 if elite else 0.0)], want)
		_take([DB.roll_part(f, 0.6), DB.roll_part(f, 0.6)], want)            # the floor's chest, then a silver clear chest
		_take(range(3).map(func(_i): return _at_least(f, 1)), want)
	game.floor_num = fl
	game.skill_points = 0
	for i in int(round((fl - 1) * LEVELS_A_FLOOR)):
		game.xp = game.xp_need()
		game._level_once()
	var plan: Array = [[t.wilds[game.player_class]]]
	var cls: Array = t.clusters[game.player_class]
	var moves: Array = t.MOVES.keys().map(func(k): return t.clusters[k])
	moves.sort_custom(func(a, b): return t.path_to(a[-1], {}).size() < t.path_to(b[-1], {}).size())
	if strong:
		plan += [[t.clusters[want[0]][-1]], [t.clusters[want[1]][-1]], [fusion], t.clusters[want[0]], t.clusters[want[1]], moves[0], cls, moves[1]]
	else:
		plan += [cls, moves[0], moves[1]]
	plan += [t.clusters.encore, moves[2], t.nodes.keys().filter(func(id): return t.nodes[id].region == "basic" and t.nodes[id].kind == "notable")]
	for group: Array in plan:
		_learn(group)
	game.floor_num = 1
	game.recalc()
	return "%s, %d skills%s" % [DB.item_name(game.equipped["head"]), game.skills.size(), ": " + t.nodes[fusion].name if strong else ""]


func _at_least(f: int, rarity: int) -> Dictionary:
	for i in 40:
		var it: Dictionary = DB.roll_part(f, 1.0)
		if it.rarity >= rarity:
			return it
	return DB.roll_part(f, 1.0)


## Wear the best of these if it beats what's on.
func _take(items: Array, want: Array) -> void:
	var best: Dictionary = {}
	var best_by := 0.0
	for it: Dictionary in items:
		var slot: String = game.slot_for(it)
		if slot == "":
			continue
		var kit: Dictionary = game.equipped.duplicate()
		var was := _score(kit, want)
		kit[slot] = it
		var by := _score(kit, want) - was
		if by > best_by:
			best_by = by
			best = it
	if not best.is_empty():
		game.equipped[game.slot_for(best)] = best
		game.recalc()


func _score(kit: Dictionary, want: Array) -> float:
	var st: Dictionary = DB.compute_stats(kit, game.boons)
	var s: float = float(st.damage) * float(st.attack_speed) * (1.0 + float(st.crit) * (float(st.crit_mult) - 1.0)) + float(st.max_health) * 0.1 + float(st.armor) * 0.3
	for slot in kit:
		if kit[slot] != null:
			s += float(kit[slot].rarity) * 1.5
	for th in want:
		var fed := false
		for slot in kit:
			var r: Dictionary = DB.item_roles(kit[slot]).get(th, {})
			fed = fed or r.has("source")
			s += 2.0 * int(r.has("source")) + 2.0 * int(r.has("boost")) + 5.0 * int(r.has("payoff"))
		s += 8.0 if fed else 0.0
	return s


## The cheapest way into `ids`, for as long as the points last.
func _learn(ids: Array) -> void:
	while true:
		var best: Array = []
		for id in ids:
			var path: Array = game.skill_path(id)
			if not path.is_empty() and (best.is_empty() or path.size() < best.size()):
				best = path
		if best.is_empty():
			return
		for id in best:
			if game.take_skill(id) != "":
				return


# ---------------- the fight ----------------

func _fight(time: float) -> Array:
	var home: Vector3 = p.global_position
	for i in 3:
		get_first_node_in_group("Dungeon").sandbox_spawn("dummy", [])
	for i in 3:
		await physics_frame
	var foes: Array = get_nodes_in_group("Enemy")
	for e in foes:
		e.health_component.set_max(10000000.0, 10000000.0)
	var hp: Array = foes.map(func(e): return e.health_component.health)
	var dealt := [0.0, 0.0, 0.0]
	var pressed := false
	var last := -1
	var click := -1
	var held := ""
	var moves := ["sprint", "jump", "slide"]
	var move := 0
	for f in int(time * 60.0):
		await physics_frame
		if held != "":
			Input.action_release(held)
			held = ""
		if p.global_position.distance_to(home) > 5.0:
			p.global_position = home
		var fwd: Vector3 = p._look_flat()
		for i in foes.size():
			var e = foes[i]
			dealt[i] += maxf(hp[i] - e.health_component.health, 0.0)
			hp[i] = e.health_component.health
			if m.phase != "active":
				e.global_position = p.global_position + fwd * (1.7 if i == 0 else 2.6) + fwd.cross(Vector3.UP) * [0.0, 1.2, -1.2][i] + Vector3.DOWN * 0.9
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
	if held != "":
		Input.action_release(held)
	return [dealt[0] / time, (dealt[0] + dealt[1] + dealt[2]) / time]
