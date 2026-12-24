class_name Practice
extends Node3D
## Combat practice (Drayton, Dec 24 2026: the dummy "should be interactable and take the player to a combat practice area. the area can
## have a menu that allows you to fight any enemy you've killed before"). A round arena (RuinArena) with a stone tablet that opens
## the menu (practice_screen.gd) and a mirror back to the hub. The floor 6 bosses are fought on their own
## island, where a mirror back here comes up once they are down. Each fight starts the scene over (Game.practice_fight), so
## nothing is left of the last one. It is a kind of sandbox: no records, loot or kills are kept.

const PORTAL := preload("res://scenes/world/exit_portal.tscn")
const WARM := Color(1.0, 0.72, 0.42)
const ICE := Color(0.55, 0.85, 1.0)
const LOOK := 1.5                # s before they notice you
const APART := 2.6               # m between enemies that start side by side
const LASTING := 1.0e6
const MANY := 5                  # at most this many of an ordinary enemy at once

const DUMMY := "dummy"           # to hit, always there to pick

var hud
var dungeon
var foes: Array[Enemy] = []
var board: HubStation
var time := -1.0                 # s this fight has lasted, below 0 while there is none
var won := false
var _hurt := false
var challenge: Challenge         # the one you are taking, else null


## Everything there is to fight: [environment, its enemies, its bosses], in the order of a run.
static func roster() -> Array:
	var dungeon_: Script = load("res://scripts/World/dungeon.gd")
	var out: Array = []
	for env: String in LevelTheme.ROUTE:
		if LevelTheme.BOSSES.has(env):
			out.append([env, dungeon_.ENV_ENEMIES[env], LevelTheme.BOSSES[env]])
	return out


static func scene_of(foe: String) -> PackedScene:
	if foe == DUMMY:
		return scene_of("sentry")
	var dungeon_: Script = load("res://scripts/World/dungeon.gd")
	return dungeon_.BOSS_SCENES[foe] if dungeon_.BOSS_SCENES.has(foe) else dungeon_.ENEMY_SCENES[foe]


static func name_of(foe: String) -> String:
	if foe == DUMMY:
		return "Training Dummy"
	var state := scene_of(foe).get_state()
	for k in state.get_node_property_count(0):
		if state.get_node_property_name(0, k) == "display_name":
			return state.get_node_property_value(0, k)
	return foe.capitalize()


## Always one of it: a boss, the dummy.
static func lone(foe: String) -> bool:
	return foe == DUMMY or foe.ends_with("_boss")


## The floor it is first met on; a boss's own floor.
static func floor_of(foe: String) -> int:
	for e in LevelTheme.ROUTE.size():
		if foe in LevelTheme.BOSSES.get(LevelTheme.ROUTE[e], []):
			return (e + 1) * LevelTheme.FLOORS_PER_ENV
	for r: Array in roster():
		if foe in r[1]:
			return LevelTheme.ROUTE.find(r[0]) * LevelTheme.FLOORS_PER_ENV + 1
	return 1


## This save has killed it. Saves from before kills were kept: every enemy of an environment whose floors you have all cleared.
static func known(foe: String) -> bool:
	if foe == DUMMY:
		return true
	for by: Dictionary in Game.progress.get("bosses", {}).values():
		if int(by.get(foe, 0)) > 0:
			return true
	if foe in Game.progress.get("killed", []):
		return true
	return not foe.ends_with("_boss") and Game.best_floor >= floor_of(foe) + LevelTheme.FLOORS_PER_ENV


func _ready() -> void:
	add_to_group("Practice")


## The arena's own things (not on the island).
func furnish(builder: RuinBuilder) -> void:
	board = HubStation.new()
	board.title = "Combat Practice"
	board.prompt = "Choose a fight"
	board.tag_y = 2.6
	board.reach = 2.2
	board.ahead = 0.9
	add_child(board)
	board.position = RuinArena.BOARD
	board.used.connect(func(): hud.show_practice())
	board.add_child(_tablet(builder))
	_lamp(RuinArena.BOARD + Vector3(0, 3.0, 1.8), WARM, 1.8, 6.0)
	_way_out(RuinArena.MIRROR, "Return to the hub", Game.go_hub)
	_lamp(RuinArena.MIRROR * 0.86 + Vector3.UP * 3.2, ICE, 1.5, 7.0)
	_lamp(Vector3.UP * 7.0, Color(0.72, 0.82, 0.95), 1.6, 16.0)


func _way_out(at: Vector3, says: String, go: Callable) -> Node3D:
	var m := PORTAL.instantiate()
	m.says = says
	add_child(m)
	m.position = at
	m.rotation.y = RuinHub.inward(at)
	m.stand_awake()
	m.entered.connect(go)
	return m


## A slab of stone leaning on the plinth, three rows of signs cut into it.
func _tablet(builder: RuinBuilder) -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(0, 1.0, 0)
	n.rotation.x = -0.22
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	RuinBlocks.block(st, Transform3D(Basis(), Vector3(0, 0.5, 0)), Vector3(1.3, 1.0, 0.16))
	var slab := MeshInstance3D.new()
	slab.mesh = st.commit()
	slab.material_override = builder._mat("block", builder.g.spaces[0].wall_tex)
	n.add_child(slab)
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = Color(0.95, 0.68, 0.3)
	for row in 3:
		for k in 6:                                    # (an enemy's sign is small, a boss's larger)
			var mi := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2.ONE * (0.09 if k < 3 else 0.14)
			mi.mesh = q
			mi.material_override = gold
			mi.position = Vector3(-0.46 + k * 0.16 + (0.06 if k > 2 else 0.0), 0.78 - row * 0.27, 0.085)
			mi.rotation.z = PI * 0.25
			n.add_child(mi)
	return n


## Whoever you picked, in front of you.
func begin() -> void:
	var foe := String(Game.practice.foe)
	time = 0.0
	var p := get_tree().get_first_node_in_group("Player") as Player
	p.damaged.connect(func(_a = null): _hurt = true)
	var id := String(Game.practice.get("challenge", ""))
	if id != "":
		challenge = Challenge.new()
		hud.add_child(challenge)                       # (this node is drawn at the world's size)
		challenge.start(id, p)
		challenge.over.connect(_challenge_over)
		_stand(challenge.def.foes)
		hud.show_message(challenge.def.name)
		return
	hud.show_message(name_of(foe) + ("" if Game.practice.many < 2 else "  x%d" % Game.practice.many) + ("\n" + RunBuild.text() if Game.practice.typical else ""))
	if Game.island:
		dungeon.sandbox_boss_pit(foe)
		foes = [dungeon._boss_enemy]
	else:
		var all: Array = []
		all.resize(Game.practice.many)
		all.fill(foe)
		_stand(all)


func _stand(all: Array) -> void:
	var many := all.size()
	for i in many:
		var foe: String = all[i]
		var e: Enemy = scene_of(foe).instantiate()
		dungeon.entities.add_child(e)
		var row := i / 3                           # (three abreast, the others behind them)
		var wide := mini(many - row * 3, 3)
		var at := RuinArena.FOES + Vector3((i % 3 - (wide - 1) * 0.5) * APART, 0, -row * APART)
		e.global_position = Vector3.ZERO + Vector3(0, 0.05, 0) if foe in dungeon.CENTERED_BOSSES else at
		if foe == DUMMY:
			e.make_dummy()
		dungeon.register_enemy(e, false)
		(e.get_node("StateMachine/EnemyWander") as EnemyWander)._look_timer = LOOK
		e.chase_distance = 40.0                    # (it is here to fight you, wherever you stand)
		foes.append(e)
		if challenge:
			if challenge.def.get("lesson", false) and foe != DUMMY:
				e.health_component.set_max(LASTING, LASTING)      # (you learn on it for as long as you like)
			e.killed.connect(func(_e = null): challenge.fell())


## To the menu, with the next one picked, unless you are in one already.
func _challenge_over() -> void:
	if is_inside_tree() and not hud._menu_open:
		hud.show_practice(Challenge.next(challenge.def.id))


func _process(delta: float) -> void:
	if time < 0.0 or won or Game.practice.foe == DUMMY or challenge:
		return
	time += delta
	if foes.any(func(e): return is_instance_valid(e) and not e.is_dead) or get_tree().get_nodes_in_group("Enemy").any(func(e): return e is Enemy and not e.is_dead):
		return
	won = true
	hud.show_message("Won in %s%s" % [Hub.clock(time), "" if _hurt else "\nUnhurt"])
	Sfx.play("mirror_awaken")
	if Game.island:
		await get_tree().create_timer(2.5).timeout
		_way_out(Vector3(0, 0, 0), "Return to the arena", Game.practice_leave).arrive()


func _lamp(at: Vector3, c: Color, e: float, r: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = e
	l.omni_range = r
	add_child(l)
	l.position = at
