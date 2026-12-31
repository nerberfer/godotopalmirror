extends Node3D
class_name TestRooms
## Sandbox: a biome's own rooms (Sandstone's: RuinSandstone; the Grotto's: RuinGrotto) in a row, joined by hallways, exactly as
## a floor builds them but all at once and always the same, to play and test. Far from the floor, with their own navigation.
## F1 > World jumps to each one and puts a fight in it.

const ROOMS := [
	{"kind": "dune_bowl", "name": "Dune bowl",
		"fight": [Vector3(0, 0, -5), Vector3(4.5, 0, 2.5), Vector3(-4.5, 0, -2), Vector3(-4, 0, 1.5), Vector3(-2.5, 0, -4)]},
	{"kind": "fallen_arches", "name": "Fallen arches"},
	{"kind": "island", "name": "The island"},
	{"kind": "crossing", "name": "The crossing",
		"fight": [Vector3(-5.5, 0, -15), Vector3(6, 0, 15), Vector3(4, 0, -13.8), Vector3(6, 0, -14.5), Vector3(8, 0, -13.6)]},
	# (every biome has these, built round the grappling hook: RuinHookRooms, RuinRigging)
	{"kind": "giant", "name": "Huge pillar",
		"fight": [Vector3(0, 0, -7), Vector3(6, 0, 3), Vector3(-6, 0, -2), Vector3(-6, 0, 1), Vector3(-7, 0, -0.5)]},
	{"kind": "colonnade", "name": "Colonnade",
		"fight": [Vector3(0, 0, -13.5), Vector3(5, 0, -14.5), Vector3(1, 0, -17), Vector3(2.5, 0, -17), Vector3(-1, 0, -17)]},
	{"kind": "rotunda", "name": "Round room"},
]
const FIGHT := ["sentry", "burrower", "scarab", "scarab", "scarab"]
const SPOTS := [Vector3(0, 0, -4), Vector3(3.5, 0, 2), Vector3(-4, 0, -2), Vector3(-3, 0, 1), Vector3(-1.5, 0, -1.5)]
const HALL := 10.0               # between two rooms
## The Grotto's, still in plain stone and on no floor yet (Drayton, Dec 24 2026). Spots: y over the doorways' floor.
const GROTTO := [
	{"kind": "swing", "name": "Swinging stones",
		"fight": [Vector3(4, 0, -13.5), Vector3(-3, 0, -9.5), Vector3(3, 0, 10), Vector3(-4, 0, -11)]},
	{"kind": "root_slide", "name": "Root slide",
		"fight": [Vector3(1, 0, -13.5), Vector3(1.5, 0, -2.5), Vector3(-3, 0, 1), Vector3(-3, 0, -5)]},
	{"kind": "stones", "name": "Stepping stones",
		"fight": [Vector3(0.5, 0, -12), Vector3(-2, 0, -7), Vector3(2, 0, 7), Vector3(-1.5, 0, 9)]},
]
const GROTTO_FIGHT := ["lasher", "toad", "toad", "puffer"]
const SETS := {"sandstone": ROOMS, "grotto": GROTTO}
const FIGHTS := {"sandstone": FIGHT, "grotto": GROTTO_FIGHT}

var biome := "sandstone"
var rooms: Array = ROOMS
var room := -1                   # the one the player is in
var graph := RuinGraph.new()
var _nav := NavigationRegion3D.new()


func build(seed_value: int = 11) -> void:
	name = "TestRooms"
	rooms = SETS[biome]
	add_child(_nav)
	graph.rng.seed = seed_value
	var z := global_position.z
	for i in rooms.size():
		var s := graph._make_space(rooms[i].kind)
		s.angle = -PI / 2.0                       # (its long way, or a wall, north)
		if i > 0:
			z -= float(graph.spaces[-1].radius) + HALL + float(s.radius)
			if biome == "grotto":
				z -= 4.0                                # (room for the stair up to the root slide)
		s.center = Vector3(global_position.x, global_position.y - float(s.get("door_up", 0.0)), z)
		s.poly = graph.outline(s)
		graph.spaces.append(s)
		graph.cluster.append(i)
	for i in rooms.size() - 1:
		graph._link(i, i + 1)
	var b := RuinBuilder.new()
	b.g = graph
	b.solid = _nav
	b.roof = Node3D.new()
	b.props = Node3D.new()
	add_child(b.roof)
	add_child(b.props)
	for th: Dictionary in LevelTheme.THEMES:
		if th.id == biome:
			b.theme = th
	b.ruin_base = 2
	for holder: Node3D in [b.solid, b.roof, b.props]:
		holder.top_level = true                   # (the builder works in the world's own coordinates)
		holder.global_transform = Transform3D.IDENTITY
	b.build()
	_bake()
	await get_tree().physics_frame                # (torches look for the stone they hang on)
	await get_tree().physics_frame
	b.place_torches(get_world_3d().direct_space_state)
	if biome == "grotto":
		RuinGrowth.hang(b, graph, get_world_3d().direct_space_state)


## The middle of room i, at doorway height.
func middle(i: int) -> Vector3:
	return Vector3(graph.spaces[i].center) + Vector3.UP * floor_down(i)


## How far room i's fight floor is below its doorways.
func floor_down(i: int) -> float:
	return float(graph.spaces[i].get("door_up", 0.0))


## Where you stand on arriving in room i: just inside its south wall, facing the middle.
func entrance(i: int) -> Vector3:
	var hit: Vector2 = graph._hit(graph.spaces[i], Vector2(0, 1))[0]
	var up := RuinGrotto.HIGH if rooms[i].kind == "root_slide" else 0.0
	return Vector3(hit.x, middle(i).y + up + 1.1, hit.y - 1.5)


## The biome's fight on the open middle of the room the player is in: [enemy kind, spot] each.
func fight_spots() -> Array:
	var out: Array = []
	if room >= 0:
		var spots: Array = rooms[room].get("fight", SPOTS)
		var who: Array = FIGHTS[biome]
		for k in who.size():
			out.append([who[k], Vector3(graph.spaces[room].center) + Vector3(spots[k]) + Vector3.UP * 0.1])
	return out


func _physics_process(_delta: float) -> void:
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	if p == null or absf(p.global_position.y - global_position.y) > 20.0:
		room = -1
		return
	var at := Vector2(p.global_position.x, p.global_position.z)
	for i in graph.spaces.size():
		if i != room and Geometry2D.is_point_in_polygon(at, graph.spaces[i].poly):
			room = i
	if at.distance_to(Vector2(global_position.x, global_position.z)) > 500.0:
		room = -1


## The same walker as the floors' navigation (Dungeon._ready_ruin).
func _bake() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.25
	nm.region_min_size = 14
	_nav.navigation_mesh = nm
	_nav.bake_navigation_mesh(false)
