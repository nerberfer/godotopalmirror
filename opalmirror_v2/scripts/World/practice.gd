class_name Practice
extends Node3D
## Combat practice (Drayton, Dec 24 2026: the dummy "should be interactable and take the player to a combat practice area. the area can
## have a menu that allows you to fight any enemy you've killed before"). A pit (RuinArena) with two stations, the lessons
## (a guided fight: Challenge, mission_panel.gd, and lesson_screen.gd to begin it) and the enemies (practice_screen.gd), and a mirror back to the hub. The floor 6 bosses are fought on their own
## island, where a mirror back here comes up once they are down. Each fight starts the scene over (Game.practice_fight), so
## nothing is left of the last one. It is a kind of sandbox: no records, loot or kills are kept.

const PORTAL := preload("res://scenes/world/exit_portal.tscn")
const WARM := Color(1.0, 0.72, 0.42)
const ICE := Color(0.55, 0.85, 1.0)
const LOOK := 1.5                # s before they notice you
const APART := 2.6               # m between enemies that start side by side
const LASTING := 1.0e6
const CHAIN := 4.5               # m between the dummies you have to dash, jump or slide between...
const CHAIN_TURN := 35.0         # ...and how far to either side the two stand, deg
const ROOM := 11.0               # no enemy of the guided fight stands further out than this
const MANY := 5                  # at most this many of an ordinary enemy at once

## Each ordinary enemy's model and the pose it stands in, for the figure on the enemies' plinth.
const MODELS := {
	"scarab": ["res://assets/models/enemies/sand_scarab.glb", "fly"],
	"sentry": ["res://assets/models/enemies/sand_sentry.glb", "idle"],
	"burrower": ["res://assets/models/enemies/dune_burrower.glb", "idle"],
	"toad": ["res://assets/models/enemies/toad_leaper.glb", "idle"],
	"lasher": ["res://assets/models/enemies/vine_lasher.glb", "idle"],
	"puffer": ["res://assets/models/enemies/spore_puffer.glb", "float"],
	"wisp": ["res://assets/models/enemies/crystal_wisp.glb", "float"],
	"geodeback": ["res://assets/models/enemies/geodeback.glb", "idle"],
	"opalbuster": ["res://assets/models/enemies/opalbuster.glb", "idle"],
}
const DUMMY := "dummy"           # to hit, always there to pick

var hud
var dungeon
var foes: Array[Enemy] = []
var board: HubStation             # the enemies
var lessons: HubStation
var time := -1.0                 # s this fight has lasted, below 0 while there is none
var won := false
var _hurt := false
var challenge: Challenge         # the guided fight's skill you are on, else null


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


## The arena's own things (not on the island): the lessons on the left, the enemies on the right, the way back between them
## (Drayton, Dec 24 2026: "the challenges should be in a separate station from the enemy menu").
func furnish(builder: RuinBuilder) -> void:
	var decor := ArenaDecor.new()
	decor.builder = builder
	add_child(decor)
	lessons = _stand_here(RuinArena.lessons(), "Combat Lessons", "Learn to fight", builder)
	lessons.used.connect(func(): hud.show_lessons())
	lessons.add_child(ReticleSign.new())
	board = _stand_here(RuinArena.enemies(), "Enemies", "Choose a fight", builder)
	board.used.connect(func(): hud.show_practice())
	_statue(board)
	_way_out(RuinArena.MIRROR, "Return to the hub", Game.go_hub)
	_lamp(RuinArena.MIRROR * 0.84 + Vector3.UP * 3.2, ICE, 1.5, 7.0)
	_lamp(Vector3.UP * 8.0, Color(1.0, 0.8, 0.58), 1.7, 17.0)
	for k in 6:                                        # firelight up in the gallery
		_lamp(RuinHub.round_at(30.0 + k * 60.0, 17.4) + Vector3.UP * 6.4, WARM, 1.6, 7.5)


## A plinth on its low step, facing in.
func _stand_here(at: Vector3, title: String, prompt: String, builder: RuinBuilder) -> HubStation:
	var st := HubStation.new()
	st.title = title
	st.prompt = prompt
	st.tag_y = 3.3
	st.reach = 2.3
	st.ahead = 0.9
	add_child(st)
	st.position = at + Vector3.UP * 0.15
	st.rotation.y = RuinHub.inward(at)
	st.tag.show_within = 30.0
	st.tag.full_size_at = 8.0
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in [[Vector3(1.5, 0.22, 1.5), 0.11], [Vector3(1.05, 0.62, 1.05), 0.53], [Vector3(1.32, 0.18, 1.32), 0.93]]:
		RuinBlocks.block(stone, Transform3D(Basis(), Vector3.UP * float(part[1])), part[0])
	var mi := MeshInstance3D.new()
	mi.mesh = stone.commit()
	mi.material_override = builder._mat("block", builder.g.spaces[0].wall_tex)
	st.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.3, 1.02, 1.3)
	cs.shape = box
	cs.position.y = 0.51
	body.add_child(cs)
	st.add_child(body)
	_lamp(at * 0.8 + Vector3.UP * 3.4, WARM, 2.4, 7.0)
	return st


## An enemy this save has met in stone's place: the one you last fought here, else the scarab, still and small on its plinth.
func _statue(on: Node3D) -> void:
	var foe := String(Game.get_meta("practice_last", {}).get("foe", ""))
	if foe in ["", DUMMY] or foe.ends_with("_boss"):
		foe = "scarab"
	var n := (load(MODELS[foe][0]) as PackedScene).instantiate() as Node3D
	on.add_child(n)
	n.visible = false
	var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap and ap.has_animation(MODELS[foe][1]):
		ap.play(MODELS[foe][1])
		ap.seek(0.3, true)
		ap.pause()
	Outline.apply(n)
	for i in 2:                                        # (what hangs from its bones follows them a frame later)
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var box := Hub.posed_box(n, foe == "burrower")
	var k := minf(1.35 / maxf(box.size.y, 0.1), 1.7 / maxf(box.size.x, 0.1))
	n.scale = Vector3.ONE * k
	n.position = Vector3(-box.get_center().x * k, 1.02 - box.position.y * k, -box.get_center().z * k)
	n.visible = true


func _way_out(at: Vector3, says: String, go: Callable) -> Node3D:
	var m := PORTAL.instantiate()
	m.says = says
	add_child(m)
	m.position = at
	m.rotation.y = RuinHub.inward(at)
	m.stand_awake()
	m.entered.connect(go)
	return m


## Whoever you picked, in front of you.
func begin() -> void:
	var foe := String(Game.practice.foe)
	time = 0.0
	var p := get_tree().get_first_node_in_group("Player") as Player
	p.damaged.connect(func(_a = null): _hurt = true)
	var id := String(Game.practice.get("challenge", ""))
	if id != "":
		_take(id, p)
		_line_up(p)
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


func _take(id: String, p: Player) -> void:
	challenge = Challenge.new()
	hud.add_child(challenge)                           # (this node is drawn at the world's size)
	challenge.start(id, p)
	challenge.over.connect(_challenge_over)
	if challenge.def.has("says"):
		hud.show_message(challenge.def.says)


func _stand(all: Array) -> void:
	var many := all.size()
	for i in many:
		var row := i / 3                           # (three abreast, the others behind them)
		var wide := mini(many - row * 3, 3)
		var at := RuinArena.FOES + Vector3((i % 3 - (wide - 1) * 0.5) * APART, 0, -row * APART)
		_add(all[i], Vector3(0, 0.05, 0) if all[i] in dungeon.CENTERED_BOSSES else at)


func _add(foe: String, at: Vector3) -> Enemy:
	var e: Enemy = scene_of(foe).instantiate()
	dungeon.entities.add_child(e)
	e.global_position = at
	e.set_meta("whole", e.health_component.MaxHealth)
	if foe == DUMMY:
		e.make_dummy()
	dungeon.register_enemy(e, false)
	(e.get_node("StateMachine/EnemyWander") as EnemyWander)._look_timer = LOOK
	e.chase_distance = 40.0                        # (it is here to fight you, wherever you stand)
	foes.append(e)
	if challenge:
		e.killed.connect(func(_e = null):
			if challenge:
				challenge.fell())
	return e


## Who the guided fight has there now: its opponent stays the same one throughout, a dummy that wakes, and the others come and go
## around it.
func _line_up(p: Player) -> void:
	var want: Array = challenge.def.foes
	foes = foes.filter(func(e): return is_instance_valid(e) and not e.is_dead)
	while foes.size() > 1:
		var gone: Enemy = foes.pop_back()
		_dust(gone.global_position)
		gone.remove_from_group("Enemy")
		gone.queue_free()
	var first := foes.is_empty()
	var it: Enemy = _add(want[0], RuinArena.FOES) if first else foes[0]
	if want[0] != DUMMY:
		if it.dummy:
			_wake(it)
		var whole: float = LASTING if challenge.def.get("lesson", false) else float(it.get_meta("whole"))      # (you learn on it for as long as you like)
		it.health_component.set_max(whole, whole)
	if want.size() == 1:
		return
	var home := Vector3(it.global_position.x, 0, it.global_position.z)
	var on := home - Vector3(p.global_position.x, 0, p.global_position.z)      # behind it, as you see it
	on = on.normalized() if on.length() > 0.5 else Vector3.FORWARD
	var gap := CHAIN if want[1] == DUMMY else APART
	if (home + on * gap).length() > ROOM:              # (no room there)
		on = -home.normalized()
	var turn := CHAIN_TURN if want[1] == DUMMY else 30.0
	for i in want.size() - 1:
		var at := home + on.rotated(Vector3.UP, deg_to_rad(turn - 2.0 * turn * i)) * gap + Vector3.UP * RuinArena.FOES.y
		_add(want[i + 1], at)
		if not first:
			_dust(at)


func _wake(e: Enemy) -> void:
	e.dummy = false
	e.state_machine.process_mode = Node.PROCESS_MODE_INHERIT
	e.attack_timer = maxf(e.attack_timer, LOOK)
	Sfx.play_at("sentry_hurt", e.center(), 2.0)
	FX.debris(dungeon, e.center(), Color(0.78, 0.67, 0.5), 20, 2.0)
	_dust(e.global_position)


func _dust(at: Vector3) -> void:
	FX.puffs(dungeon, at + Vector3.UP * 0.6, Color(0.7, 0.6, 0.46), 14, 1.8)


## On with the guided fight where you stand, with nothing in between (Drayton, Dec 26 2026: no big screen). Won for the first time,
## the enemies open; won again, the arena is yours.
func _challenge_over() -> void:
	var p := get_tree().get_first_node_in_group("Player") as Player if is_inside_tree() else null
	if p == null or not p.alive:                       # (trying again takes up the same skill)
		return
	var last := challenge
	var id := Challenge.after(last.def.id)
	last.queue_free()
	challenge = null
	if id == "":
		time = -1.0
		if last.opened:
			hud.show_practice()
		return
	Game.practice_goes_on(id)
	p.health_component.heal(p.health_component.MaxHealth)
	_take(id, p)
	_line_up(p)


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
