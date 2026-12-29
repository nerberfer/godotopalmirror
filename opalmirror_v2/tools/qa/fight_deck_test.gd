extends SceneTree
## The dealt fights (scripts/World/fight_deck.gd; notes/enemy-design.md, "Pairings"): plays seeded runs of a biome's
## two floors one after another, checks what each room really holds, and prints how stale they are. Then the time left between a jump
## and a slide from two enemies, and a second wave.
##   per floor  enemies, elites, share of fights with one kind of enemy, share that are one enemy or one scarab pack
##   per run    repeats of a mix, repeats of a fight (mix and start), fights shared with the run before
## Fails when a fight comes twice in a run, a card loses an enemy, floor 1 opens on a mix, or a wave doesn't come.
## Env: QA_RUNS=4  QA_FROM=0  QA_BIOMES=grotto,amethyst (all). Exits 1 on any problem.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/fight_deck_test.gd
const Deck := preload("res://scripts/World/fight_deck.gd")
var _f := 0
var _bad := 0
var _game: Node
var _inst: Node
var _d: Node


func _process(_dt: float) -> bool:
	_f += 1
	if _f == 3:
		_run()
	return false


func _problem(what: String) -> void:
	_bad += 1
	print("DECK FAIL ", what)


func _env(k: String, other: int) -> int:
	return int(OS.get_environment(k)) if OS.get_environment(k) != "" else other


func _run() -> void:
	_game = root.get_node("Game")
	_game.progress = {}
	var biomes := OS.get_environment("QA_BIOMES").split(",") if OS.get_environment("QA_BIOMES") != "" else PackedStringArray(Deck.FLOORS.keys())
	var runs := _env("QA_RUNS", 4)
	for biome in biomes:
		var stats := {}
		var n := {"fights": 0, "mix": 0, "again": 0, "compared": 0, "shared": 0}
		var last := []
		for r in runs:
			_game.new_run()
			var mixes := {}
			var ids := {}
			for fl in Deck.FLOORS[biome]:
				await _open(fl, 9000 + _env("QA_FROM", 0) + r)
				_count(stats.get_or_add(fl, _blank()), fl)
				if r == 0 and fl == Deck.FLOORS[biome][1]:
					await _wave(biome)
				await _close()
			for id: String in _game.fights_run:
				n.fights += 1
				if ids.has(id):
					n.again += 1
					_problem("%s run %d deals %s twice" % [biome, r, id])
				ids[id] = true
				var mix := id.get_slice("/", 0)
				n.mix += 1 if mixes.has(mix) else 0
				mixes[mix] = true
				if r > 0:
					n.compared += 1
					n.shared += 1 if id in last else 0
			last = _game.fights_run.duplicate()
		for fl in stats:
			var s: Dictionary = stats[fl]
			print("DECK floor %d: %.1f fights, %.1f enemies, %.2f elites, one kind %d%%, one enemy or pack %d%%, starts %s" % [fl, s.fights / float(s.floors), s.enemies / float(s.floors), s.elites / float(s.floors), roundi(100.0 * s.one_kind / s.fights), roundi(100.0 * s.lone / s.fights), s.starts])
		print("DECK %s: %.1f fights a run, same mix again %d%%, same fight again %d%%, shared with the run before %d%%" % [biome, n.fights / float(runs), roundi(100.0 * n.mix / n.fights), roundi(100.0 * n.again / n.fights), roundi(100.0 * n.shared / maxf(n.compared, 1))])
	_gaps()
	print("DECK %s: %d problems" % ["PASS" if _bad == 0 else "FAIL", _bad])
	quit(0 if _bad == 0 else 1)


func _blank() -> Dictionary:
	return {"floors": 0, "fights": 0, "enemies": 0, "elites": 0, "one_kind": 0, "lone": 0, "starts": {}}


func _open(fl: int, seed_v: int) -> void:
	seed(seed_v * 10 + fl)
	_game.sandbox = false
	_game.dev_run = false
	_game.floor_num = fl
	_game.god = true
	_game.set_meta("ruin_seed", seed_v)
	_inst = load("res://scenes/game_root.tscn").instantiate()
	_d = _inst.get_node("WorldView/WorldViewport/Dungeon")
	root.add_child(_inst)
	current_scene = _inst
	for k in 4:
		await physics_frame
	paused = false


func _close() -> void:
	_inst.queue_free()
	for k in 3:
		await physics_frame


## What stands (or lies) in each room.
func _count(s: Dictionary, fl: int) -> void:
	var by := {}
	for e in get_nodes_in_group("Enemy"):
		if e == _d._boss_enemy:
			continue
		by.get_or_add(_d._ruin_room_at(e.global_position), []).append(_d.kind_of(e))
		s.elites += 0 if e.elite_traits.is_empty() else 1
	for n in get_nodes_in_group("Surprise"):
		if n.kind in ["buried", "wave"]:
			for row in n.enemies:
				by.get_or_add(n.room, []).append(row[0])
				s.elites += 1 if row.size() > 2 else 0
	s.floors += 1
	var ids: Array = _game.fights_run.slice(-by.size())
	if ids.size() != by.size():
		_problem("floor %d seed %d: %d cards, enemies in %d rooms" % [fl, _game.floor_seed, ids.size(), by.size()])
	var due := 0
	for id: String in ids:
		s.starts[id.get_slice("/", 1)] = int(s.starts.get(id.get_slice("/", 1), 0)) + 1
	var depth: Dictionary = _d._room_depths()
	for r in by:
		var kinds := {}
		for k in by[r]:
			kinds[k] = true
		var n: int = by[r].size()
		s.fights += 1
		s.enemies += n
		due += n
		s.one_kind += 1 if kinds.size() == 1 else 0
		s.lone += 1 if n == 1 or (kinds.size() == 1 and kinds.has("scarab")) else 0
		if fl == 1 and kinds.size() > 1 and by.keys().any(func(o) -> bool: return int(depth.get(o, 1)) > int(depth.get(r, 1)) and by[o].size() == 1 and _d.ruin.spaces[o].purpose != "passage"):
			_problem("floor 1 seed %d: a mix comes before a lone enemy" % _game.floor_seed)
	if due != _d._others_alive():
		_problem("floor %d seed %d: the bar counts %d enemies, the rooms hold %d" % [fl, _game.floor_seed, _d._others_alive(), due])


## A second wave: nothing at full health, out once the first are half dead, and the count holds.
func _wave(biome: String) -> void:
	var ri := -1
	for i in _d.ruin.spaces.size():
		if String(_d.ruin.spaces[i].kind) in _d.SURPRISE_ROOMS and i != _d.ruin.exit:
			ri = i
	if ri < 0:
		return
	var mix: Dictionary = {"sandstone": ["sentry_scarabs"], "grotto": ["lasher_toads"], "amethyst": ["geodeback_wisps"]}[biome].map(func(id) -> Dictionary: return Deck.MIXES[biome].filter(func(m) -> bool: return m.id == id)[0])[0]
	var card := {"id": "", "mix": mix.id, "start": "wave", "groups": mix.groups}
	var second: int = mix.groups[-1][1]
	var here := get_nodes_in_group("Enemy")
	var n: int = _d._set_fight(ri, card, _d._room_depths())
	var first: Array = get_nodes_in_group("Enemy").filter(func(e) -> bool: return e not in here)
	var s: Node = get_nodes_in_group("Surprise").filter(func(x) -> bool: return x.kind == "wave" and x.room == ri)[-1]
	var alive: int = _d._enemies_alive
	if n != second + 1 or first.size() != 1:
		_problem("the wave's fight holds %d, %d of them standing" % [n, first.size()])
		return
	for k in 60:
		await physics_frame
	if s.sprung:
		_problem("the wave came at once")
	first[0].health_component.health *= 0.4
	for k in 150:
		await physics_frame
	var out: Array = get_nodes_in_group("Enemy").filter(func(e) -> bool: return e not in here and e not in first)
	if out.size() != second or _d._enemies_alive != alive:
		_problem("the wave: %d came, the bar counts %d, not %d" % [out.size(), _d._enemies_alive, alive])


## Enemy._apart, the time between a jump and a slide.
func _gaps() -> void:
	var e = load("res://scenes/enemies/sand_sentry.tscn").instantiate()
	for row: Array in [["slide", 1.6, "jump", 0.7, false], ["slide", 1.8, "jump", 0.7, true], ["jump", 1.2, "slide", 0.5, false], ["jump", 1.4, "slide", 0.5, true],
			["jump", 1.2, "slide", 2.0, false], ["jump", 1.2, "slide", 2.3, true], ["jump", 1.2, "jump", 1.3, true], ["jump", 1.2, "", 1.2, true]]:
		if e._apart(row[0], row[1], row[2], row[3]) != row[4]:
			_problem("a %s at %.1f s against a %s at %.1f s: should be %s" % [row[0], row[1], row[2] if row[2] != "" else "dash", row[3], "let go" if row[4] else "held back"])
	e.free()
