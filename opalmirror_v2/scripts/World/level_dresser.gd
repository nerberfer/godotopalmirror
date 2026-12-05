extends RefCounted
class_name LevelDresser
## Fills a generated floor with torches, props, wall hangings and surface detail.
##
## Every room gets a role (storeroom, crystal garden, ossuary, fungal cave, ruins,
## shrine, plain) picked with the floor theme's weights. Each role is a small,
## deliberate arrangement rather than a scatter: stock lined up along a wall,
## a ring of braziers, columns in a row with their rubble, coffins with candles.
## Walkways (corridor paths and the space around each room's centre) are never
## blocked, so every room stays reachable.
##
## Torches: evenly spaced along each straight wall run (one per ~5 cells, centred
## in the run), and in pairs every ~8 cells down long corridors.
##
## In the sandbox each test room can have its own theme (room_themes).

const TORCH_SCENE := preload("res://scenes/world/torch.tscn")

var gen: DungeonGenerator
var theme: Dictionary              # floor theme (arena / corridors / normal floors)
var room_themes: Dictionary = {}   # room index -> theme Dictionary (sandbox only)
var tall_rooms: Dictionary = {}    # room index -> ceiling height: high-ceiling rooms
var ramp_cells: Dictionary = {}    # split-level ramps: no decals (the floor slopes there)
var void_cells: Dictionary = {}    # bottomless pits: no decals (they'd show through the fog)
var layout_rooms: Dictionary = {}  # rooms with a RoomLayout archetype: no extra columns (they have their own)
var vault_room := -1
var room_base: Dictionary = {}     # room index -> its floor height (rooms sit at different heights)
var shaft_rooms: Dictionary = {}   # Vertical Shafts: lit like the vault (rows of torches up the walls)
var _cur_room := -1               # the jump-puzzle vault (dressed lightly; JumpPuzzle builds the rest)
var rng: RandomNumberGenerator
var parent: Node3D
var solid_parent: Node3D           # under the NavigationRegion, so the navmesh routes around it
var to_world: Callable             # Vector2i cell -> Vector3 (cell centre on the floor)
var s := 1.5                       # cell size in metres

var roles: Array[String] = []
var _t: Dictionary = {}            # theme of whatever is being dressed right now
var _taken := {}                   # cells with a floor prop
var _wall_used := {}               # wall slots (cell*4+dir) holding a torch or hanging


func dress(sandbox: bool) -> void:
	roles.clear()
	for i in gen.rooms.size():
		var role := LevelTheme.pick_role(theme, rng)
		if sandbox:
			role = "arena" if i == 0 else String(DungeonGenerator.SANDBOX_ROOMS[i - 1][0])
		elif i == gen.start_room:
			role = "start"
		elif i == gen.exit_room:
			role = "exit"
		if i == vault_room:
			role = "vault"
		roles.append(role)

	# corridors in the floor theme
	_use(theme)
	_corridor_torches()
	_decals(gen.corridor_cells)
	# rooms, each in its own theme (only differs in the sandbox)
	for i in gen.rooms.size():
		_cur_room = i
		_use(room_themes.get(i, theme))
		_room_torches(i)
		if gen.shapes[i] == "great":
			_great_lights(i)
		_decals(gen.room_cells[i])
		if roles[i] == "arena":
			_platforms(i)      # terraces: sandbox hub only (for testing enemy traversal)
		if roles[i] == "arena":
			_sandbox_props()
		else:
			if roles[i] != "vault":
				_dress_room(i)
				if not layout_rooms.has(i):
					_columns(i)
			else:
				# a few breakables at the foot of the climb
				_cluster(_slots(i)[0], ["barrel", "crate", "urn"], rng.randi_range(2, 3))
			if sandbox:
				_sign(i)
		_wall_hangings(i)


func _use(t: Dictionary) -> void:
	_t = t
	PropMesh.set_theme(t)
	Prop.variant = String(t.id)


## Floating name over a sandbox test room.
func _sign(i: int) -> void:
	var l := ReadableLabel.new()
	var t: Dictionary = room_themes.get(i, theme)
	l.text = "%s\n%s" % [String(t.name).to_upper(), roles[i].replace("_", " ")]
	l.font_size = 12
	l.show_within = 30.0
	l.full_size_at = 7.0
	l.color = Color(1.0, 0.85, 0.4)
	parent.add_child(l)
	# hanging in the mouth of the hallway that leads to this room
	var door: Vector2i = gen.sandbox_doors.get(i, gen.centers[i])
	l.global_position = to_world.call(door) + Vector3(0.75, 2.4, 0.75)


# ---------------- torches ----------------

func _room_torches(i: int) -> void:
	for run in gen.wall_runs(gen.room_cells[i]):
		var cells: Array = run[1]
		var n := cells.size()
		if n < 3:
			continue
		var great := gen.shapes[i] == "great"
		var count := maxi(1, roundi(n / (3.5 if great else 5.0)))
		if i == vault_room or shaft_rooms.has(i):
			# the vault shaft: staggered rows of torches all the way up, so every ledge is lit
			var h: float = tall_rooms[i]
			var row := 0
			var y := 1.9
			while y < h - 1.2:
				for k in count:
					var idx := int((k + (0.25 if row % 2 == 0 else 0.75)) * n / count)
					var c: Vector2i = cells[mini(idx, n - 1)]
					_torch(c, run[0], y)
				y += 3.4
				row += 1
			continue
		for k in count:
			# tall rooms: torches sit up high, above the terraces
			# rooms are all tall now: torches sit a bit higher (above the terraces in the hub)
			_torch(cells[int((k + 0.5) * n / count)], run[0], 3.6 if roles[i] == "arena" else 2.6)
			# great rooms: a second, higher row between them (lights the upper tiers)
			if great and float(tall_rooms.get(i, 0.0)) > 7.0:
				var c2: Vector2i = cells[mini(int((k + 1.0) * n / count), n - 1)]
				if not _wall_used.has(_slot(c2, run[0])):
					_torch(c2, run[0], minf(float(tall_rooms[i]) - 1.4, 6.8))


## Great rooms are too big for wall torches to light the middle: lanterns hang from
## the ceiling on a loose grid, each a warm light you can see from across the room.
const LANTERN_SPACING := 6
func _great_lights(i: int) -> void:
	var h := float(tall_rooms.get(i, 6.0))
	var own: Dictionary = gen.room_cells[i]
	var off := Vector2i(rng.randi_range(0, LANTERN_SPACING - 1), rng.randi_range(0, LANTERN_SPACING - 1))
	for c: Vector2i in own:
		if posmod(c.x + off.x, LANTERN_SPACING) != 0 or posmod(c.y + off.y, LANTERN_SPACING) != 0:
			continue
		if not gen.walls_of(c).is_empty():
			continue
		_lantern(to_world.call(c) + Vector3(s * 0.5, 0.0, s * 0.5), h, float(room_base.get(i, 0.0)))


func _lantern(base: Vector3, room_h: float, floor_y: float = 0.0) -> void:
	var hang := minf(2.2, room_h * 0.3)           # chain length below the ceiling
	var y := floor_y + room_h - hang               # the room's floor is at floor_y, its ceiling room_h above
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = Vector3(base.x, y, base.z)
	var chain := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.05, hang, 0.05)
	chain.mesh = cm
	chain.material_override = PropMesh.iron
	chain.position = Vector3.UP * (hang * 0.5)
	root.add_child(chain)
	var cage := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.32, 0.42, 0.32)
	cage.mesh = bm
	var glow := StandardMaterial3D.new()
	glow.albedo_color = _t.flame
	glow.emission_enabled = true
	glow.emission = _t.torch
	glow.emission_energy_multiplier = 2.5
	cage.material_override = glow
	root.add_child(cage)
	var light := OmniLight3D.new()
	light.light_color = _t.torch
	light.light_energy = 1.8
	light.omni_range = 11.0
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.position = Vector3.DOWN * 0.4
	root.add_child(light)


func _corridor_torches() -> void:
	for run in gen.wall_runs(gen.corridor_cells):
		var cells: Array = run[1]
		var n := cells.size()
		if n < 7:
			continue
		var count := n / 8
		for k in count:
			_torch(cells[int((k + 0.5) * n / count)], run[0])


func _torch(c: Vector2i, d: Vector2i, y: float = 1.9) -> void:
	_wall_used[_slot(c, d)] = true
	var t = TORCH_SCENE.instantiate()
	parent.add_child(t)
	t.global_position = to_world.call(c) + Vector3(d.x, 0, d.y) * (0.5 * s - 0.22) + Vector3.UP * y
	(t.get_node("OmniLight3D") as OmniLight3D).light_color = _t.torch
	(t.get_node("Sprite3D") as Sprite3D).modulate = _t.flame


func _slot(c: Vector2i, d: Vector2i) -> int:
	return ((c.y * DungeonGenerator.GRID_W + c.x) * 4) + DungeonGenerator.DIRS4.find(d)


# ---------------- floor props ----------------

## Free cells in a room: [edge cells (touching a wall), open cells], shuffled.
func _slots(i: int) -> Array:
	var edge: Array[Vector2i] = []
	var open: Array[Vector2i] = []
	for c in gen.room_cells[i]:
		if gen.reserved.has(c) or _taken.has(c) or gen.blocked.has(c):
			continue
		if gen.walls_of(c).is_empty():
			open.append(c)
		else:
			edge.append(c)
	edge.shuffle()
	open.shuffle()
	return [edge, open]


func _dress_room(i: int) -> void:
	var sl := _slots(i)
	var edge: Array[Vector2i] = sl[0]
	var open: Array[Vector2i] = sl[1]
	var area := edge.size() + open.size()
	var crystal: int = _t.crystal
	match roles[i]:
		"storeroom":
			# one or two walls of stock, in runs
			var runs := 1 + (1 if area > 40 else 0) + (1 if area > 70 else 0)
			for k in runs:
				_cluster(edge, ["barrel", "barrel", "crate", "crate", "urn"], rng.randi_range(3, 5))
		"crystal_garden":
			# a few big clusters against the walls, one centrepiece, stalagmites
			for k in 2 + area / 25:
				_put_on(edge, "crystals", crystal, k < 3)
			_put_on(open, "crystals", crystal, true)
			for k in rng.randi_range(1, 2):
				_put_on(edge, "stalagmite", 0, false)
			_cluster(edge, ["urn", "urn", "crate"], rng.randi_range(2, 3))
		"ossuary":
			# coffins laid out in the open, candles at their heads, urns by the walls
			for k in mini(1 + area / 30, 3):
				var c := _sarcophagus(open)
				if c != Vector2i(-999, -999):
					_near(c, "candles", 0, k == 0)
			for k in rng.randi_range(1, 3):
				_put_on(edge, "urn", 0, false)
			_cluster(edge, ["crate", "urn", "barrel"], rng.randi_range(2, 3))
		"fungal":
			# glowing patches hugging the walls, a stalagmite or two
			for k in 3 + area / 16:
				_put_on(edge if k % 3 != 2 else open, "mushrooms", rng.randi_range(0, 1), k % 2 == 0)
			for k in rng.randi_range(1, 2):
				_put_on(edge, "stalagmite", 0, false)
			_cluster(edge, ["barrel", "urn", "crate"], rng.randi_range(2, 3))
		"ruins":
			# a broken colonnade: columns in a line across the open floor, rubble at their feet
			if not layout_rooms.has(i):
				_colonnade(open)
			for k in rng.randi_range(1, 2):
				_put_on(edge, "rubble", 0, false)
			_cluster(edge, ["crate", "urn", "urn", "barrel"], rng.randi_range(2, 4))
		"shrine":
			_braziers(i)
			for k in rng.randi_range(1, 2):
				_put_on(edge, "candles", 0, true)
			for k in rng.randi_range(1, 3):
				_put_on(edge, "urn", 0, false)
		"exit":
			_braziers(i)
			_cluster(edge, ["urn", "crate"], 2)
		"start":
			_cluster(edge, ["barrel", "crate"], 2)
		_:   # plain: a few breakables and one small touch
			_cluster(edge, ["barrel", "crate", "urn"], rng.randi_range(2, 3))
			match rng.randi_range(0, 2):
				0: _cluster(edge, ["barrel", "crate", "urn"], rng.randi_range(1, 2))
				1: _put_on(edge, "rubble", 0, false)
				2: _put_on(edge, "stalagmite", 0, false)


## Four braziers around the room's centre (where a shrine or the mirror stands).
func _braziers(i: int) -> void:
	var c: Vector2i = gen.centers[i]
	for off in [Vector2i(-1, -1), Vector2i(2, -1), Vector2i(-1, 2), Vector2i(2, 2)]:
		var cell: Vector2i = c + off
		if gen.cells.has(cell) and not gen.paths.has(cell) and not _taken.has(cell) and gen.walls_of(cell).is_empty():
			_put("brazier", 0, cell, Vector2i.ZERO, true, false)


## Emptier rooms get free-standing columns on a grid (great cover, and enemies
## have to path around them). The more open floor is left, the likelier.
func _columns(i: int) -> void:
	if roles[i] in ["start", "exit", "shrine", "vault", "arena"]:
		return
	var open: Array[Vector2i] = _slots(i)[1]
	var chance := clampf((open.size() - 16) / 40.0, 0.15, 0.85) + (0.2 if roles[i] == "plain" else 0.0)
	if rng.randf() > chance:
		return
	var b: Rect2i = gen.rooms[i]
	var sp := 3 if open.size() < 60 else rng.randi_range(3, 4)
	var ox := rng.randi_range(0, sp - 1)
	var oz := rng.randi_range(0, sp - 1)
	var spots: Array[Vector2i] = []
	for c in open:
		if (c.x - b.position.x - ox) % sp == 0 and (c.y - b.position.y - oz) % sp == 0:
			spots.append(c)
	if spots.size() < 2:
		return
	spots.shuffle()
	for k in mini(spots.size(), 9):
		_put("pillar", 0 if rng.randf() < 0.85 else 1, spots[k], Vector2i.ZERO, true, false)


## Columns every other cell along one row or column of open floor.
func _colonnade(open: Array[Vector2i]) -> void:
	if open.is_empty():
		return
	var start: Vector2i = open[0]
	var dir := Vector2i(1, 0) if rng.randf() < 0.5 else Vector2i(0, 1)
	var placed := 0
	for k in range(-8, 9, 2):
		var c := start + dir * k
		if open.has(c) and not _taken.has(c) and placed < 4:
			_put("pillar", 0 if rng.randf() < 0.45 else 1, c, Vector2i.ZERO, true, false)
			placed += 1


## A run of n breakables along one wall, side by side.
func _cluster(edge: Array[Vector2i], kinds: Array, n: int) -> void:
	var start := _pop_free(edge)
	if start == Vector2i(-999, -999):
		return
	var w0: Vector2i = gen.walls_of(start)[0]
	var along := Vector2i(w0.y, w0.x)
	var c := start
	for k in n:
		if k > 0:
			c = start + along * ((k + 1) / 2) * (1 if k % 2 == 1 else -1)
			if not gen.cells.has(c) or gen.corridor_cells.has(c) or gen.reserved.has(c) or _taken.has(c) or gen.blocked.has(c) \
					or not gen.walls_of(c).has(w0):
				continue
		_put(kinds[rng.randi_range(0, kinds.size() - 1)], 0, c, w0, true, false)


## Coffin across two free open cells. Returns its first cell (or the sentinel).
func _sarcophagus(open: Array[Vector2i]) -> Vector2i:
	for c in open:
		if _taken.has(c):
			continue
		for d in [Vector2i(0, 1), Vector2i(1, 0)]:
			var c2: Vector2i = c + d
			if open.has(c2) and not _taken.has(c2):
				_taken[c] = true
				_taken[c2] = true
				gen.blocked[c] = true
				gen.blocked[c2] = true
				var p := Prop.make("sarcophagus", 0, _t.stone, false)
				(solid_parent if solid_parent else parent).add_child(p)
				p.global_position = (to_world.call(c) + to_world.call(c2)) * 0.5
				p.rotation.y = 0.0 if d.y == 1 else PI / 2.0
				return c
	return Vector2i(-999, -999)


## Small decor on a free cell next to `c`.
func _near(c: Vector2i, kind: String, frame: int, light: bool) -> void:
	for d in DungeonGenerator.DIRS4:
		var n: Vector2i = c + d * 2 if kind == "candles" else c + d
		if gen.cells.has(n) and not gen.reserved.has(n) and not _taken.has(n):
			_put(kind, frame, n, Vector2i.ZERO, false, light)
			return


func _put_on(cells: Array, kind: String, frame: int, light: bool) -> void:
	var c := _pop_free(cells)
	if c == Vector2i(-999, -999):
		return
	var w := gen.walls_of(c)
	_put(kind, frame, c, w[0] if not w.is_empty() else Vector2i.ZERO, Prop.radius_of(kind) > 0.0, light)


func _pop_free(cells: Array) -> Vector2i:
	while not cells.is_empty():
		var c: Vector2i = cells.pop_back()
		if not _taken.has(c) and not gen.reserved.has(c):
			return c
	return Vector2i(-999, -999)


func _put(kind: String, frame: int, c: Vector2i, wall: Vector2i, solid: bool, light: bool) -> void:
	_taken[c] = true
	if solid:
		gen.blocked[c] = true
	if kind == "pillar":
		# intact columns run floor to ceiling (rooms vary in height, floors in level)
		var pos0: Vector3 = to_world.call(c)
		PropMesh.pillar_height = float(tall_rooms.get(_cur_room, 3.75)) - pos0.y
	var p := Prop.make(kind, frame, _t.stone, light)
	(solid_parent if solid and solid_parent else parent).add_child(p)
	var pos: Vector3 = to_world.call(c)
	if wall != Vector2i.ZERO:
		var r := maxf(Prop.radius_of(kind), 0.3)
		pos += Vector3(wall.x, 0, wall.y) * maxf(0.0, 0.5 * s - r - 0.08)
		pos += Vector3(wall.y, 0, wall.x) * rng.randf_range(-0.12, 0.12)
	else:
		pos += Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.15, 0.15))
	p.global_position = pos
	if kind != "brazier":
		p.rotation.y = rng.randf() * TAU


# ---------------- platforms (tall rooms only) ----------------

const SHARD_SCENE := preload("res://scenes/pickups/shard.tscn")
const POTION_SCENE := preload("res://scenes/pickups/potion.tscn")
const TERRACE_H := 2.0     # needs the 1 m step (or a wall jump) to reach
const STEP_H := 1.0        # a normal jump clears this
const DAIS_H := 1.0

## A raised terrace along the longest free stretch of wall, with a step up to it
## and a little reward on top; plus a low dais or two out in the open.
## Enemies can't walk up: the golem leaps, the turtle spins up, the wisp blinks.
func _platforms(i: int) -> void:
	var own: Dictionary = gen.room_cells[i]
	# --- terrace: longest run of free wall cells ---
	var best: Array = []
	var best_d := Vector2i.ZERO
	for run in gen.wall_runs(own):
		var seg: Array = []
		for c in run[1]:
			if gen.reserved.has(c) or _taken.has(c):
				if seg.size() > best.size():
					best = seg.duplicate()
					best_d = run[0]
				seg.clear()
			else:
				seg.append(c)
		if seg.size() > best.size():
			best = seg.duplicate()
			best_d = run[0]
	if best.size() >= 3:
		var seg: Array = best.slice(0, mini(best.size(), 6))
		var a: Vector3 = to_world.call(seg[0])
		var b: Vector3 = to_world.call(seg[seg.size() - 1])
		var along := Vector3(absf(float(best_d.y)), 0, absf(float(best_d.x)))   # axis the run follows
		var size := Vector3(s, TERRACE_H, s) + along * (seg.size() - 1) * s
		TallRoom.block(solid_parent if solid_parent else parent, (a + b) * 0.5, size)
		for c in seg:
			_taken[c] = true
			gen.blocked[c] = true
		# step up at one end (one cell out from the wall)
		for end in [seg[0], seg[seg.size() - 1]]:
			var step: Vector2i = end - best_d
			if own.has(step) and not gen.reserved.has(step) and not _taken.has(step):
				TallRoom.block(solid_parent if solid_parent else parent, to_world.call(step), Vector3(s, STEP_H, s))
				_taken[step] = true
				gen.blocked[step] = true
				break
		# reward up top
		var top: Vector3 = (a + b) * 0.5 + Vector3.UP * (TERRACE_H + 0.5)
		for k in rng.randi_range(3, 5):
			var sh = SHARD_SCENE.instantiate()
			sh.pop = false
			parent.add_child(sh)
			sh.global_position = top + along * rng.randf_range(-1.0, 1.0) * (seg.size() - 1) * s * 0.5
		if rng.randf() < 0.15:
			var pot = POTION_SCENE.instantiate()
			pot.pop = false
			parent.add_child(pot)
			pot.global_position = top
	# --- low daises: 2x2 blocks of free open floor ---
	var open := {}
	for c in own:
		if not gen.reserved.has(c) and not _taken.has(c) and gen.walls_of(c).is_empty():
			open[c] = true
	var placed := 0
	var keys: Array = open.keys()
	keys.shuffle()
	for c in keys:
		if placed >= 2:
			break
		var quad := [c, c + Vector2i(1, 0), c + Vector2i(0, 1), c + Vector2i(1, 1)]
		var ok := true
		for q in quad:
			if not open.has(q) or _taken.has(q):
				ok = false
		if not ok:
			continue
		TallRoom.block(solid_parent if solid_parent else parent, to_world.call(c) + Vector3(s * 0.5, 0, s * 0.5), Vector3(s * 2.0, DAIS_H, s * 2.0))
		for q in quad:
			_taken[q] = true
			gen.blocked[q] = true
		placed += 1


# ---------------- wall hangings ----------------

## A few hangings per room, from the theme's short list (banners, vines or
## crystals growing out of the wall), never crowding a torch.
func _wall_hangings(i: int) -> void:
	var kinds: Array = _t.wall_decor
	if kinds.is_empty():
		return
	var spots: Array = []
	for run in gen.wall_runs(gen.room_cells[i]):
		var d: Vector2i = run[0]
		for c in run[1]:
			spots.append([c, d])
	spots.shuffle()
	var want := mini(spots.size(), roundi(spots.size() / 7.0))
	if roles[i] in ["shrine", "exit", "start"] and kinds.has("banner"):
		want += 1
	var placed := 0
	for spot in spots:
		if placed >= want:
			break
		var c: Vector2i = spot[0]
		var d: Vector2i = spot[1]
		var side := Vector2i(d.y, d.x)
		if not gen.cells.has(c + side) or not gen.cells.has(c - side):
			continue        # a corner: the rounded cove there would swallow it
		var along := Vector2i(d.y, d.x)
		if tall_rooms.has(i) and gen.blocked.has(c):
			continue   # wall behind a terrace
		if _wall_used.has(_slot(c, d)) or _wall_used.has(_slot(c + along, d)) or _wall_used.has(_slot(c - along, d)):
			continue
		_wall_used[_slot(c, d)] = true
		var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
		var frame := 0
		var y := 1.0
		match kind:
			"banner":
				frame = _t.banner
				y = 2.95 - Prop.height_of(kind) * 0.5 - 0.1
			"vines":
				frame = rng.randi_range(0, 1)
				y = 2.95 - Prop.height_of(kind) * 0.5
			"wall_crystals":
				frame = _t.crystal
				y = rng.randf_range(0.5, 1.8)
		var p := Prop.make(kind, frame, Color.WHITE, kind == "wall_crystals" and placed % 2 == 0)
		parent.add_child(p)
		p.global_position = to_world.call(c) + Vector3(d.x, 0, d.y) * (0.5 * s - 0.03) + Vector3.UP * y
		p.rotation.y = atan2(-float(d.x), -float(d.y))   # +Z faces out of the wall
		placed += 1


# ---------------- decals (flat detail painted on walls and floors) ----------------

const WALL_DECAL_FRAMES := 8
const FLOOR_DECAL_FRAMES := 4
## Frames that darken (multiply) the surface under them instead of covering it.
const WALL_MULTIPLY := [0, 1, 2, 3]
const FLOOR_MULTIPLY := [0, 1]
const DECAL_PX := 0.03 * 1.6
static var _decal_mats := {}
static var _decal_quad: QuadMesh

## wall: 0-1 cracks, 2 water streaks, 3 grime  (multiply, every theme)
##       4 moss from the floor, 5 hanging moss, 6 glowing lichen, 7 roots (theme-specific)
## floor: 0 crack, 1 grime (multiply), 2 moss, 3 puddle
func _decals(cells: Dictionary) -> void:
	if _decal_quad == null:
		_decal_quad = QuadMesh.new()
		_decal_quad.size = Vector2(32, 32) * DECAL_PX
	var wall_pool: Array = _t.wall_decals
	var floor_pool: Array = _t.floor_decals
	for c in cells:
		if ramp_cells.has(c) or void_cells.has(c):
			continue
		for d in gen.walls_of(c):
			if rng.randf() > 0.22:
				continue
			var f: int = wall_pool[rng.randi_range(0, wall_pool.size() - 1)]
			var sc := rng.randf_range(0.9, 1.25)
			var half := 16 * DECAL_PX * sc
			var y: float
			match f:
				4: y = half - 0.05                      # grows up from the floor
				5, 7: y = 2.95 - half                   # hangs from the top
				_: y = rng.randf_range(0.5, 2.95 - half)
			var mi := _decal("wall_decals", f, WALL_DECAL_FRAMES, WALL_MULTIPLY.has(f))
			parent.add_child(mi)
			var along := Vector3(d.y, 0, d.x)
			mi.global_position = to_world.call(c) + Vector3(d.x, 0, d.y) * (0.5 * s - 0.012) \
					+ along * rng.randf_range(-0.25, 0.25) + Vector3.UP * y
			mi.rotation.y = atan2(-float(d.x), -float(d.y))
			mi.scale = Vector3(sc * (1.0 if rng.randf() < 0.5 else -1.0), sc, 1.0)
		if rng.randf() < 0.08 and not floor_pool.is_empty():
			var f: int = floor_pool[rng.randi_range(0, floor_pool.size() - 1)]
			var mi := _decal("floor_decals", f, FLOOR_DECAL_FRAMES, FLOOR_MULTIPLY.has(f))
			parent.add_child(mi)
			mi.global_position = to_world.call(c) + Vector3(rng.randf_range(-0.3, 0.3), 0.012 + rng.randf() * 0.004, rng.randf_range(-0.3, 0.3))
			mi.rotation = Vector3(-PI / 2.0, rng.randi_range(0, 3) * PI / 2.0, 0.0)
			var sc := rng.randf_range(0.9, 1.3)
			mi.scale = Vector3(sc, sc, 1.0)


func _decal(sheet: String, frame: int, frames: int, multiply: bool) -> MeshInstance3D:
	var key := "%s_%d" % [sheet, frame]
	if not _decal_mats.has(key):
		var path := "res://assets/props/" + sheet
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(path + ".png")
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.95
		if multiply:
			# greyscale: white leaves the wall alone, darker darkens it - takes on any theme's colour
			m.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			# fog would pull a distant decal toward the (near-black) fog colour, and
			# multiplying by that turns it into a dark blot - so multiply decals skip fog
			m.disable_fog = true
		else:
			m.emission_enabled = true
			m.emission = Color.BLACK
			m.emission_texture = load(path + "_e.png")
			m.emission_energy_multiplier = 1.6
		m.uv1_scale = Vector3(1.0 / frames, 1, 1)
		m.uv1_offset = Vector3(float(frame) / frames, 0, 0)
		_decal_mats[key] = m
	var mi := MeshInstance3D.new()
	mi.mesh = _decal_quad
	mi.material_override = _decal_mats[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ---------------- sandbox ----------------

## Breakables to smash along the arena walls.
func _sandbox_props() -> void:
	var sl := _slots(0)
	var edge: Array[Vector2i] = sl[0]
	for kind in ["barrel", "crate", "urn", "barrel", "crate", "urn"]:
		_put_on(edge, kind, 0, false)
