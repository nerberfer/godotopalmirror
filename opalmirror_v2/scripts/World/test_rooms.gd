extends Node3D
class_name TestRooms
## Sandbox: Sandstone's own rooms (RuinSandstone) in a row, joined by hallways, exactly as a floor builds them but
## all at once and always the same, to play and test. Far from the floor, with their own navigation. F1 > World
## jumps to each one and puts a fight in it.

const ROOMS := [
	{"kind": "dune_bowl", "name": "Dune bowl", "idea": "Slide down any side into the fight"},
	{"kind": "fallen_arches", "name": "Fallen arches", "idea": "Slide under a fallen arch to get to the middle"},
	{"kind": "island", "name": "The island", "idea": "Dash the moat to get to the fight, and again to leave"},
	{"kind": "obelisk", "name": "The obelisk", "idea": "Run past the stone, jump at it and kick off onto a block",
		"fight": [Vector3(0, 0, -7.5), Vector3(8, 0, 0), Vector3(-8, 0, 0), Vector3(-9.5, 0, 1.5), Vector3(-9.5, 0, -1.5)]},
	{"kind": "crossing", "name": "The crossing", "idea": "Dash over the middle, slide down, come back under the bridge",
		"fight": [Vector3(0, 0, 0), Vector3(8, 0, 1), Vector3(-8, 0, -2), Vector3(-9, 0, 1), Vector3(-7, 0, 3)]},
]
const FIGHT := ["sentry", "burrower", "scarab", "scarab", "scarab"]
const SPOTS := [Vector3(0, 0, -4), Vector3(3.5, 0, 2), Vector3(-4, 0, -2), Vector3(-3, 0, 1), Vector3(-1.5, 0, -1.5)]
const HALL := 10.0               # between two rooms

var room := -1                   # the one the player is in
var graph := RuinGraph.new()
var _nav := NavigationRegion3D.new()


func build(seed_value: int = 11) -> void:
	name = "TestRooms"
	add_child(_nav)
	graph.rng.seed = seed_value
	var z := global_position.z
	for i in ROOMS.size():
		var s := graph._make_space(ROOMS[i].kind)
		s.angle = -PI / 2.0 if s.kind != "obelisk" else -PI / 4.0   # (its long way, or a wall, north; the stone's faces cornerwise)
		if i > 0:
			z -= float(graph.spaces[-1].radius) + HALL + float(s.radius)
		s.center = Vector3(global_position.x, global_position.y - float(s.get("door_up", 0.0)), z)
		s.poly = graph.outline(s)
		graph.spaces.append(s)
		graph.cluster.append(i)
	for i in ROOMS.size() - 1:
		graph._link(i, i + 1)
	var b := RuinBuilder.new()
	b.g = graph
	b.solid = _nav
	b.roof = Node3D.new()
	b.props = Node3D.new()
	add_child(b.roof)
	add_child(b.props)
	b.theme = LevelTheme.THEMES[0]
	b.ruin_base = 2
	for holder: Node3D in [b.solid, b.roof, b.props]:
		holder.top_level = true                   # (the builder works in the world's own coordinates)
		holder.global_transform = Transform3D.IDENTITY
	b.build()
	_bake()
	await get_tree().physics_frame                # (torches look for the stone they hang on)
	await get_tree().physics_frame
	b.place_torches(get_world_3d().direct_space_state)


## The middle of room i, at doorway height.
func middle(i: int) -> Vector3:
	return Vector3(graph.spaces[i].center) + Vector3.UP * floor_down(i)


## How far room i's fight floor is below its doorways.
func floor_down(i: int) -> float:
	return float(graph.spaces[i].get("door_up", 0.0))


## Where you stand on arriving in room i: just inside its south wall, facing the middle.
func entrance(i: int) -> Vector3:
	var hit: Vector2 = graph._hit(graph.spaces[i], Vector2(0, 1))[0]
	return Vector3(hit.x, middle(i).y + 1.1, hit.y - 1.5)


## A Sandstone fight on the open middle of the room the player is in: [enemy kind, spot] each.
func fight_spots() -> Array:
	var out: Array = []
	if room >= 0:
		var spots: Array = ROOMS[room].get("fight", SPOTS)
		for k in FIGHT.size():
			out.append([FIGHT[k], Vector3(graph.spaces[room].center) + Vector3(spots[k]) + Vector3.UP * 0.1])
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
			get_tree().call_group("HUD", "show_message", "%s\n%s" % [ROOMS[i].name, ROOMS[i].idea])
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
