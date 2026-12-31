extends RefCounted
class_name RuinBuilder
## Layers 3 + 4 of the new generator: shapes every space of a RuinGraph and builds it.
## Floors, walls, vaults and hallways are generated meshes; the architecture placed on them
## (piers, columns and their breaks, arcade arches, doorways, alcoves, vault bosses, fallen
## drums) comes from the gothic kit (assets/models/kit, built by tools/kit). Repeated kit
## pieces are drawn with one MultiMesh per piece and stone, so a floor stays cheap.
##
## Stone: every room picks a wall stone and a floor from the shared texture set
## (assets/textures/ruin). The Grotto's is older masonry under moss and creepers (GREEN), the Amethyst
## Caverns' is dark plum and split open to crystal (GEODE).
## All stone is mapped in world space (one repeat per 4 m), so nothing needs UVs and
## stretched pieces (pillar shafts) never smear.

const TORCH_SCENE := preload("res://scenes/world/torch.tscn")
const FLAME_TEX := preload("res://assets/sprites/flame.png")   # the torch's flame without its wooden handle (for iron sconces and braziers)
const KIT := "res://assets/models/kit/"
const TEX := "res://assets/textures/ruin/"
const DOOR_H := 4.0
const HALL_SPRING := 4.0
const ARCH_CUTS := 24          # wall points across a doorway, so its edge follows the arch
const MOUTH_KEEP := 1.6          # a hallway keeps its full width this far from each doorway
const REPEAT_M := 4.0
const ARCH_H := 2.43        # the kit's arcade arch, springing line to crown (outer edge)
const TORCH_H := 2.3        # torches sit this high on whatever they're fixed to
const TORCH_REACH := 10.0   # vaults higher than this (crown above the floor) get hanging braziers

## wall stones: [texture, weight]. Bricks076A is the main built wall; 100 is older rougher
## masonry; 095 is weathered and ruinous; 083 is pale and formal.
const WALLS := [["Bricks076A", 5.0], ["Bricks100", 2.0], ["Bricks095", 2.0], ["Bricks083", 1.0]]
const FLOORS := {
	"built": [["Ground103", 4.0], ["Ground102", 2.0], ["Ground107", 2.0], ["Ground104", 1.0], ["Ground065", 1.0]],
	"cave": [["Rock062", 4.0], ["Ground110", 2.0], ["Ground081", 2.0], ["Ground103", 1.0]],
}
## The Grotto's stone (Drayton, Dec 24 2026, picked "Overgrown green ruin" from mockups): the rougher walls only, and
## shaders/world/overgrown.gdshader over all of it.
const GREEN_WALLS := [["Bricks100", 3.0], ["Bricks095", 1.0]]
const GREEN_FLOORS := {"built": [["Ground081", 3.0], ["Ground103", 1.0]], "cave": [["Ground081", 3.0], ["Ground103", 1.0]]}
const GROWTH := "res://assets/textures/growth/"
## The Amethyst Caverns' stone (Drayton, Dec 24 2026, picked "Split-open geode" from mockups), under shaders/world/geode.gdshader.
const GEODE_WALLS := [["Bricks100", 3.0], ["Bricks095", 1.0]]
const GEODE_FLOORS := {"built": [["Ground103", 3.0], ["Ground102", 1.0]], "cave": [["Ground103", 3.0], ["Ground102", 1.0]]}
const GEODE := "res://assets/textures/geode/"

var g: RuinGraph
## How ruined the floor is: 1 worn, 2 ruined, 3 collapsed (set by the dungeon from the
## floor's depth). Each room sits at the floor's level or one step either side.
var ruin_base := 1
var room_ruin: Array = []       # room index -> its level (1..3)
var _ruin := 1                  # the level of the room or hallway being built
var _wear := RandomNumberGenerator.new()   # its own stream, so the layout never shifts with it
const RUIN_NAMES := ["", "worn", "ruined", "collapsed"]
## kit pieces with worn variants, and how many of each stage (<piece>_worn / _ruined /
## _collapsed when there's one, else _worn_a, _worn_b, ...); then how often each stage turns
## up at each level: [intact, worn, ruined, collapsed]
const WEARS := {"balustrade": 1, "arch_arcade": 1, "drum_fallen": 2, "pier_capital": 2}
const WEAR_MIX := [[], [0.45, 0.45, 0.1, 0.0], [0.1, 0.3, 0.45, 0.15], [0.0, 0.15, 0.4, 0.45]]
var _force_stage := -1           # (set just before a _kit call: that piece's stage of wear)
var _stage_cap := 3              # (likewise: the most worn it may be; a capital carrying an arch stays whole enough to)
## the chance a terrace has a route up its wall: a heap of fallen stone under a gap where
## the balustrade fell, by level; and how many loose mounds of it lie about a room
const ROUTE_CHANCE := [0.0, 0.0, 0.4, 0.6]
## loose stone sinks into the floor: [chance, how]: so low you walk over it (top at most a
## step), half sunk, or lying on the floor
const SINK := [[0.45, "walk"], [0.3, "half"], [0.25, "lie"]]
const OCC := 0.25                 # the floor plan's cell (m)
const HEAP_CHANCE := 0.2        # a fallen pier's stones heaped into a way up onto its stump (else strewn low)
const STONES := ["rubble_block_a", "rubble_block_b", "rubble_block_c"]
const STONE_H := {"rubble_block_a": 0.45, "rubble_block_b": 0.5, "rubble_block_c": 0.4, "rubble_slab": 0.3}
var rubble_routes: Array = []    # [foot (floor, at the wall's face), out (away from the wall), height, group, wall texture]
## Each room's floor plan: what's been put where, so nothing is put on top of it. Cells of
## OCC metres, per build group; _keep marks floor that must stay clear of fallen stone (a
## nave's ends, where its mezzanine or dais may go).
var _occ := {}                   # group -> {Vector2i: true}
var _keep := {}                  # group -> [[centre, along, half length, half width]]
## Every piece of fallen stone: [piece, transform, cluster, leans] (one cluster per thing that
## fell; leans: a heap built against a wall or stump, which it touches by design). For the
## overlap check (tools/qa/ruin_overlap_check.gd).
var debris_log: Array = []
var _cluster := 0
var _later: Array = []           # fallen stone for the current room, put down once all its structure is in
var _poly := PackedVector2Array()   # the current room's outline (fallen stone keeps off its walls)
## Where a room's chest goes, by the room's own rules (group -> point on the surface it
## stands on): on a dais, in the middle of its top; in a room with a stair up to a terrace or
## mezzanine deep enough, on the terrace in front of the stair's top, at least CHEST_CLEAR from it.
var chest_spots := {}
const CHEST_CLEAR := 5.0
const CHEST_HALF := 0.5          # (half the chest's depth: the clear space is to its near side)
var fog_blockers: Array = []     # [Vector2 xz, radius]: piers and columns the ground fog flows round
var collapse_spots: Array = []   # [pier foot, into the nave, stump height]: fallen piers (for tests)
var rubble_spots: Array = []     # where heaps and mounds went (heaps first), for tests
var caved_spots: Array = []      # [xz, hole radius, floor y]: under a caved-in ceiling (props grow there)
var review_spots: Array = []     # [what, camera, look at]: one view of each new collapse (the ruinreview test)
var stair_gaps := {}             # group -> [centre v of each broken terrace flight] (the climb test skips them: they need a jump)
## the share of a room's wall torches that have burnt out, by level (at least half stay lit)
const DARK_SHARE := [0.0, 0.15, 0.3, 0.45]
var solid: Node3D        # under the navigation region: walls, floors, piers
var roof: Node3D         # outside it: ceilings (so their tops never bake as floor)
var props: Node3D        # torches and braziers
var columns: Array = []      # whole columns out in a fight, each on its own: {group, at, top, shapes} (RuinRigging.column)
var roosts := {}         # group -> tops of stone stands an enemy that can't walk may start on (RuinRigging)
var theme: Dictionary
var rng := RandomNumberGenerator.new()
var heights := false     # Noah's look: the upper half of the rooms comes from RuinHeights
var mine := false        # ... and the whole room from RuinMine (the Amethyst floors)
var mine_noise: FastNoiseLite = null
var works := false       # ... or its stones, conduits and water from RuinWorks (the Grotto floors)
var laid := {}           # (the waterworks) its stones: RuinWorks.put
var planned = null       # (while RuinMine.plan asks where the great windows go: what RuinHeights.window is told)
var look_rng := RandomNumberGenerator.new()   # (its own, so a floor keeps its layout in either look)
var daylight := 1.0      # how much light still comes down the holes in the roofs, and how many rooms have none (RuinLook.DEPTH)
var shut := 0.0
var windows: Array = []          # {at, out, fire, group, tall}: the great windows onto halls beyond (RuinHeights.window)
var sky_holes: Array = []        # {at, out, half, group, to, size}: where daylight falls in through a roof, and at what (RuinHeights)
var hung: Array = []             # points something hangs from the current room's roof over

var _st := {}             # "kind|texture" -> SurfaceTool (kinds: floor, wall, dark, ceil, rock)
var _ramp := SurfaceTool.new()        # collision only
var _mats := {}
var _meshes := {}         # kit piece -> Mesh
var _faces := {}          # kit piece -> PackedVector3Array (for collision)
var _boxes := {}          # kit piece -> Array of [BoxShape3D, local Transform3D] (pieces that carry col_box nodes)
var _hulls := {}          # kit piece -> Array[ConvexPolygonShape3D]: rocks, one hull per stone (see _stone_hulls)
var _inst := {}           # "piece|texture" -> Array[Transform3D]
var _bodies: Array = []   # [shape, Transform3D]
var _room := {"wall": "Bricks076A", "floor": "Ground103"}
var _zones: Array = []    # the current room's doorway clear zones: [door xz, inward xz, across xz]
const CLEAR_DEPTH := 4.0  # how far into a room a doorway's way in stays clear
const CLEAR_HALF := 2.4   # half its width (a 3.2 m door plus room either side)
const ROCK_BAND := 1.0    # caverns: flat rock hugging each door frame's outline
const ROCK_EASE := 2.0    # ...then easing into full roughness over this distance
const ROCK_STRAIGHT := 4.4  # caverns: the outline runs straight this far either side of a doorway


func build() -> void:
	rng.seed = g.rng.seed + 17
	_wear.seed = g.rng.seed + 31
	look_rng.seed = g.rng.seed + 47
	ruin_base = clampi(ruin_base, 1, 3)
	mine = heights and _biome() == "amethyst"
	works = heights and _biome() == "grotto"
	room_ruin.clear()
	for si in g.spaces.size():
		var r := _wear.randf()
		room_ruin.append(clampi(ruin_base + (-1 if r < 0.25 else (1 if r > 0.75 else 0)), 1, 3))
	_ramp.begin(Mesh.PRIMITIVE_TRIANGLES)
	# floors: rooms joined wall to wall, and rooms linked on the same level, share one floor
	# stone (picked for the group's first room), so walking between them never jumps from
	# one ground to another; walls still vary room to room
	var root := range(g.spaces.size())
	var top := func(f: Callable, x: int) -> int:
		while root[x] != x:
			x = root[x]
		return x
	for l in g.links:
		if absf(float(g.spaces[l.a].center.y) - float(g.spaces[l.b].center.y)) < 0.01:
			var ra: int = top.call(top, l.a)
			var rb: int = top.call(top, l.b)
			if ra != rb:
				root[maxi(ra, rb)] = mini(ra, rb)
	var group_floor := {}
	for si in g.spaces.size():
		var r: int = top.call(top, si)
		if not group_floor.has(r):
			group_floor[r] = _pick((GREEN_FLOORS if _biome() == "grotto" else (GEODE_FLOORS if _biome() == "amethyst" else FLOORS))["cave" if g.spaces[r].kind == "cavern" else "built"])
	for si in g.spaces.size():
		var s: Dictionary = g.spaces[si]
		_group = "s%d" % si
		group_rooms[_group] = [si]
		_ruin = room_ruin[si]
		_poly = s.poly
		var cave: bool = s.kind == "cavern"
		s.wall_tex = "Ashlar" if heights and not cave else _pick(GREEN_WALLS if _biome() == "grotto" else (GEODE_WALLS if _biome() == "amethyst" else WALLS)) if not cave else "Bricks095"
		if mine:
			s.wall_tex = "Rock030"
		s.floor_tex = group_floor[top.call(top, si)]
		_use(s)
		if heights:
			s.height = maxf(s.height, float(RuinHeights.TALL.get(String(s.kind), 0.0)))
			if String(s.kind) in RuinHeights.LOFTY:
				s["lofty"] = true
		match String(s.kind):
			"nave": _nave(s)
			"great": _great(s)
			"chasm": _chasm(s)
			"rotunda": _rotunda(s)
			"pit": _pit(s, si)
			"cavern": _cavern(s)
			"dune_bowl", "fallen_arches", "island", "crossing": RuinSandstone.build(self, s)
			"swing", "root_slide", "stones": RuinGrotto.build(self, s)
			"giant", "colonnade": RuinHookRooms.build(self, s)
			"hub_hall", "hub_course": RuinHub.build(self, s)
			"practice": RuinArena.build(self, s)
			_: _chamber(s)
		if String(theme.get("id", "")) == "sandstone":
			RuinSandstone.hang_shared(self, s)
			RuinSandstone.lone_arch(self, s)     # (a fallen arch to slide under, in the shared rooms too)
		_doorways(s)
		if String(theme.get("id", "")) == "sandstone":
			RuinSandstone.carve_signs(self, s)
		for f: Callable in _later:          # (now everything standing has claimed its floor)
			f.call()
		_later.clear()
		RuinRigging.room(self, s)
		hung.clear()
		_poly = PackedVector2Array()
		await Game.loading.breathe(0.08 + 0.27 * si / g.spaces.size())
	for li in g.links.size():
		var l: Dictionary = g.links[li]
		_group = "l%d" % li
		group_rooms[_group] = [l.a, l.b]
		_ruin = maxi(room_ruin[l.a], room_ruin[l.b])
		_use(g.spaces[l.a])
		_hall(l)
	_hang_braziers()
	for b in braziers:
		_group = b[2]
		_brazier(b[0], b[1], b.size() > 3)
	_commit()
	RuinRigging.stand_up(self)


func _pick(table: Array) -> String:
	var total := 0.0
	for e in table:
		total += float(e[1])
	var r := rng.randf() * total
	for e in table:
		r -= float(e[1])
		if r <= 0.0:
			return String(e[0])
	return String(table[0][0])


func _use(s: Dictionary) -> void:
	_room = {"wall": s.wall_tex, "floor": s.floor_tex}
	_zones.clear()
	for d in s.doors:
		var n := Vector2(d.normal.x, d.normal.z)
		_zones.append([Vector2(d.pos.x, d.pos.z), -n, Vector2(-n.y, n.x)])


## Is the floor at p (with r of room round it) clear of every doorway's way in?
func _clear(p: Vector3, r: float) -> bool:
	var q := Vector2(p.x, p.z)
	for z in _zones:
		var d: Vector2 = q - z[0]
		var along: float = d.dot(z[1])
		var across: float = absf(d.dot(z[2]))
		if along > -1.0 and along < CLEAR_DEPTH + r and across < CLEAR_HALF + r:
			return false
	return true


func _s(kind: String) -> SurfaceTool:
	var tex: String = _room.floor if kind in ["floor", "flow"] else ("Rock030" if kind in ["rock", "crag"] else ("wood" if kind in ["wood", "beam", "prop", "timber"] else ("Slab" if kind in ["slab", "block", "mass"] and heights and not mine else _room.wall)))
	var key := _group + "|" + kind + "|" + tex
	if not _st.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if mine and tex == "Rock030":
			st.set_color(Color(0.8, 0.8, 0.8))       # (RuinMine.facets)
			st.set_uv(Vector2.ZERO)
		if works:
			st.set_color(Color.WHITE)
			if kind in ["slab", "block", "mass"]:
				st.set_meta("works", RuinWorks.hand(self))       # (drawn as rough stones: RuinWorks.put)
		if kind == "ceil":
			st.set_meta("smooth", [])                # vaults and domes shade smoothly, not in strips
		_st[key] = st
	return _st[key]


func _biome() -> String:
	return String(theme.get("id", ""))


## `grp`: whose surface it is (moss and crystal are placed by their height over that room's own floor).
func _mat(kind: String, tex: String, grp := "") -> Material:
	if heights and kind == "floor":
		var what := "cobble" if _biome() == "grotto" else ("dust" if mine else ("slabs" if grp.begins_with("l") or (grp.begins_with("s") and String(g.spaces[int(grp.substr(1))].kind) in ["nave", "chamber"]) else "paving"))
		if not _mats.has(what):
			_mats[what] = RuinLook.ground(what)
			_mats[what].set_meta("occludes", true)
		return _mats[what]
	if kind in ["prop", "timber"]:
		return RuinMine.wood_mat()
	if works and kind not in ["wood", "beam"]:
		return RuinWorks.mat(kind, tex)
	if kind.begins_with("gem"):
		return RuinMine.gem_mat()
	if kind not in ["wood", "beam"] and tex != "MONOLITH":
		if _biome() == "grotto":
			return _green_mat(kind, tex, grp)
		if _biome() == "amethyst":
			return _geode_mat(kind, tex, grp)
	var key := kind + "|" + tex
	if _mats.has(key):
		return _mats[key]
	var file := TEX + "rock_Rock030.png" if tex == "MONOLITH" else TEX + ("floor_" if kind == "floor" else ("rock_" if kind == "rock" or tex.begins_with("Rock") else "wall_")) + tex + ".png"
	if kind in ["wood", "beam"]:
		file = "res://assets/textures/props/wood.png"            # (timber built in code: RuinBlocks)
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(file)
	var shade := {"floor": 0.95, "wall": 1.0, "rock": 1.3, "dark": 0.82, "ceil": 0.85, "kit": 1.0, "rib": 0.9, "slab": 1.15, "block": 1.1}   # Rock030 is the darkest stone: lift it
	var v: float = shade.get(kind, 1.0) if not tex.begins_with("Rock") else 1.3
	m.albedo_color = Color(v, v, v)
	if tex == "MONOLITH":                                  # the hanging platforms: the dark cave rock, dressed and pale with sand
		m.albedo_color = Color(1.85, 1.65, 1.42)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / REPEAT_M
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC   # stays sharp at a glancing angle
	m.roughness = 0.95
	var nfile := file.replace(".png", "_n.png")             # the stone's depth (joints, bevels)
	if ResourceLoader.exists(nfile):
		m.normal_enabled = true
		m.normal_texture = load(nfile)
		m.normal_scale = 0.6                                   # gentle: torchlight skims these walls
	if kind in ["kit", "block", "slab", "wood", "beam"]:
		m.vertex_color_use_as_albedo = true                  # the kit's baked crevice shading; RuinBlocks' top/side/underside shading
	if kind in ["wood", "beam"]:
		m.uv1_scale = Vector3.ONE                            # (the wood texture is a metre a repeat)
		if mine:
			m.albedo_color = RuinMine.wood_mat().albedo_color
	if kind in ["wall", "rock", "floor"]:
		m.set_meta("occludes", true)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


## A copy of one of _mat's stones for something that moves: mapped on the piece, so the stone goes with it.
static func carried(mat: Material) -> Material:
	var m := mat.duplicate()
	if m is ShaderMaterial:
		m.set_shader_parameter("carried", true)
		m.set_shader_parameter("tint", Vector3(1.15, 1.1, 0.95))      # (pale: what swings at you has to stand out)
		m.set_shader_parameter("floor_y", -1000.0)
	else:
		(m as StandardMaterial3D).uv1_world_triplanar = false
	return m


## The floor height of room or hallway `grp`; NAN for a sloping hallway, which has no one floor.
func _floor_of(grp: String) -> float:
	var lo := INF
	var hi := -INF
	for si: int in group_rooms.get(grp, []):
		var y := float(g.spaces[si].center.y)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return lo if hi - lo < 0.5 and lo < INF else NAN


## The Amethyst Caverns' stone: `tex` in dark plum, its walls and vaults split open to crystal over head height.
func _geode_mat(kind: String, tex: String, grp: String) -> ShaderMaterial:
	var foot := _floor_of(grp)
	var key := "geode|%s|%s|%s" % [kind, tex, "" if is_nan(foot) else "%.1f" % foot]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/world/geode.gdshader")
	var stone := "rock_Rock030" if kind == "rock" or tex.begins_with("Rock") else ("floor_" if kind == "floor" else "wall_") + tex
	m.set_shader_parameter("stone", load(TEX + stone + ".png"))
	m.set_shader_parameter("stone_n", load(TEX + stone + "_n.png"))
	m.set_shader_parameter("crust", load(GEODE + "crust.png"))
	m.set_shader_parameter("split", load(GEODE + "split.png"))
	m.set_shader_parameter("shaded", kind in ["kit", "block", "slab"])
	m.set_shader_parameter("tint", Vector3(0.62, 0.52, 0.68) if kind == "floor" else (Vector3(1.15, 0.96, 1.28) if stone == "rock_Rock030" else Vector3(0.72, 0.6, 0.8)))
	m.set_shader_parameter("floor_y", 1000.0 if is_nan(foot) else foot)          # (a sloping hallway: whole all the way up)
	m.set_shader_parameter("open", 0.5 if kind in ["wall", "rock", "ceil", "dark"] else 0.0)
	if mine:                                                 # (bare rock: its crystal is RuinMine's own)
		m.set_shader_parameter("tint", Vector3(1.7, 1.42, 1.9))
		m.set_shader_parameter("shaded", true)
		m.set_shader_parameter("sat", 0.35)
		m.set_shader_parameter("open", 0.0)
	if kind in ["wall", "rock", "floor"]:
		m.set_meta("occludes", true)
	_mats[key] = m
	return m


## The Grotto's stone: `tex` under moss and creepers, thickest on what faces up and at the foot of the walls.
func _green_mat(kind: String, tex: String, grp: String) -> ShaderMaterial:
	var foot := _floor_of(grp)
	var key := "green|%s|%s|%s" % [kind, tex, "" if is_nan(foot) else "%.1f" % foot]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/world/overgrown.gdshader")
	var stone := "wall_Bricks095" if kind == "rock" or tex.begins_with("Rock") else ("floor_" if kind == "floor" else "wall_") + tex
	m.set_shader_parameter("stone", load(TEX + stone + ".png"))
	m.set_shader_parameter("stone_n", load(TEX + stone + "_n.png"))
	for t in ["moss", "patches", "creeper"]:
		m.set_shader_parameter(t, load(GROWTH + t + ".png"))
	var made := kind in ["kit", "block", "slab"]
	m.set_shader_parameter("shaded", made)
	m.set_shader_parameter("sat", 0.55)
	m.set_shader_parameter("tint", Vector3(0.5, 0.5, 0.36) if kind == "floor" else Vector3(0.52, 0.6, 0.48))
	m.set_shader_parameter("moss_up", 0.8 if kind == "floor" else 0.3)     # (a pit's coping stays mostly bare, so its edge reads)
	m.set_shader_parameter("moss_foot", 0.25 if made else 0.85)
	m.set_shader_parameter("moss_wall", 0.05 if made else 0.24)
	m.set_shader_parameter("floor_y", -1000.0 if is_nan(foot) else foot)
	m.set_shader_parameter("creep", 0.55 if kind in ["wall", "rock"] else 0.0)
	if heights:
		m.set_shader_parameter("tint", Vector3(0.42, 0.47, 0.45))
	if kind in ["wall", "rock", "floor"]:
		m.set_meta("occludes", true)
	_mats[key] = m
	return m


## Emit a smooth surface's triangles with each corner's normal the average of the faces
## that share it (faces meeting at a sharp angle, over 50 degrees, keep their own).
static func _emit_smooth(st: SurfaceTool) -> void:
	var tris: Array = st.get_meta("smooth")
	# a ceiling is seen (and lit) from below: every face must face down into the room, or
	# torchlight stops dead at the springing line
	for t in tris:
		if t[3].y > 0.0:
			var tmp: Vector3 = t[1]
			t[1] = t[2]
			t[2] = tmp
			t[3] = -t[3]
	if OS.get_environment("RUIN_NORMALS") != "":
		var up := 0
		for t in tris:
			if t[3].y > 0.0:
				up += 1
		print("NORMALS ceil faces=", tris.size(), " facing up=", up)
	var sums := {}
	for t in tris:
		for v: Vector3 in [t[0], t[1], t[2]]:
			var key := Vector3i((v * 100.0).round())
			sums[key] = (sums.get(key, []) as Array) + [t[3]]
	for t in tris:
		var fn: Vector3 = t[3]
		for v: Vector3 in [t[0], t[1], t[2]]:
			var acc := Vector3.ZERO
			for nn: Vector3 in sums[Vector3i((v * 100.0).round())]:
				if nn.dot(fn) > 0.64:
					acc += nn
			st.set_normal(acc.normalized() if acc.length_squared() > 1e-8 else fn)
			st.add_vertex(v)


var _wood_mat: StandardMaterial3D = null
var _iron_mat: StandardMaterial3D = null

## timber kit pieces (ledge_timber): grey weathered wood, mapped on the piece itself so the
## grain runs along its planks whichever way it's turned
func _wood_kit_mat() -> StandardMaterial3D:
	if _wood_mat == null:
		_wood_mat = StandardMaterial3D.new()
		_wood_mat.albedo_texture = load("res://assets/textures/props/wood.png")
		_wood_mat.uv1_triplanar = true
		_wood_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
		_wood_mat.roughness = 0.95
		_wood_mat.vertex_color_use_as_albedo = true
		_wood_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _wood_mat


## The dune bowl's sliding sand (_s("flow"), UV = metres from its middle): the floor `tex`, in motion.
func _flow_mat(tex: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/world/flowing_sand.gdshader")
	m.set_shader_parameter("ground", load(TEX + "floor_" + tex + ".png"))
	m.set_shader_parameter("ground_n", load(TEX + "floor_" + tex + "_n.png"))
	m.set_shader_parameter("repeat_m", REPEAT_M)
	m.set_shader_parameter("pull", SandPull.PULL)
	m.set_shader_parameter("hole", SandPull.HOLE)
	m.set_shader_parameter("lip", SandPull.LIP)
	m.set_shader_parameter("full", SandPull.FULL)
	m.set_shader_parameter("ease", SandPull.EASE)
	m.set_meta("occludes", true)
	return m


## That sand falling into the hole in the middle (RuinSandstone._sand_fall), all gone `deep` m down.
func _fall_mat(deep: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/world/falling_sand.gdshader")
	m.set_shader_parameter("ground", load(TEX + "floor_" + String(_room.floor) + ".png"))
	m.set_shader_parameter("repeat_m", REPEAT_M)
	m.set_shader_parameter("speed", SandPull.PULL * SandPull.LIP)
	m.set_shader_parameter("deep", deep)
	return m


func _iron_kit_mat() -> StandardMaterial3D:
	if _iron_mat == null:
		_iron_mat = (PropMesh.iron as StandardMaterial3D).duplicate()
		_iron_mat.vertex_color_use_as_albedo = true            # the pieces' baked crevice shading
		_iron_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _iron_mat


func _commit() -> void:
	# each room's / hallway's surfaces in meshes of their own (so they cull separately)
	var low := {}
	var high := {}
	for key: String in _st:
		var grp := key.get_slice("|", 0)
		var kind := key.get_slice("|", 1)
		var tex := key.get_slice("|", 2)
		if _st[key].has_meta("smooth"):
			_emit_smooth(_st[key])
		if kind == "pane":                      # a hole in a roof: closed, and hooks glance off it (Player._fire_hook)
			CorridorBuilder._commit(roof, [[_st[key], null, true]]).add_to_group("NoHook")
			continue
		# (RuinHeights: what you see up there is slab, mass and crag, what you bump into is hull)
		var mat := _flow_mat(tex) if kind == "flow" else (null if kind == "hull" else _mat({"mass": "block", "crag": "rock", "rock_look": "rock"}.get(kind, kind), tex, grp))
		((high if kind in ["ceil", "rib", "slab", "beam", "mass", "crag", "hull", "timber", "gem"] else low).get_or_add(grp, []) as Array).append([_st[key], mat,
				kind not in ["slab", "mass", "crag", "rock_look", "prop", "gem_look"]])
	for grp: String in low:
		var holder := Node3D.new()
		holder.name = grp
		solid.add_child(holder)
		var body := CorridorBuilder._commit(holder, low[grp])
		# its walls, rock and floors block the view: what's wholly behind them isn't drawn
		var occ_v := PackedVector3Array()
		for mi in body.get_children():
			if mi is MeshInstance3D:
				var m := (mi as MeshInstance3D).material_override
				if m != null and m.has_meta("occludes"):
					occ_v.append_array((mi as MeshInstance3D).mesh.get_faces())
		if not occ_v.is_empty():
			var idx := PackedInt32Array()
			idx.resize(occ_v.size())
			for i in occ_v.size():
				idx[i] = i
			var occ := ArrayOccluder3D.new()
			occ.set_arrays(occ_v, idx)
			var oi := OccluderInstance3D.new()
			oi.occluder = occ
			holder.add_child(oi)
	for grp: String in high:
		var holder := Node3D.new()
		holder.name = grp
		roof.add_child(holder)
		var body := CorridorBuilder._commit(holder, high[grp])
		if heights:                             # (or the daylight over a roof came through its joints as rows of bright specks)
			for mi in body.get_children():
				if mi is MeshInstance3D:
					(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	CorridorBuilder._commit(solid, [[_ramp, null, true]])
	# kit pieces: one MultiMesh per room / hallway, piece and stone
	RuinWorks.commit(self)
	for key: String in _inst:
		var grp := key.get_slice("|", 0)
		var piece := key.get_slice("|", 1)
		var tex := key.get_slice("|", 2)
		var xs: Array = _inst[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh(piece)
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var own: Material = null if tex == "IRON" else (RuinMine.stuff(piece) if mine else (RuinWorks.stuff_of(piece) if works else null))
		mmi.material_override = own if own != null else (_iron_kit_mat() if tex == "IRON" else (_wood_kit_mat() if piece.begins_with("ledge_timber") else _mat("kit", tex, grp)))
		if piece == "brazier_chain":            # (thin, and a third of all a light has to draw for its shadows)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		solid.add_child(mmi)
		details.get_or_add(grp, []).append(mmi)
	if not _bodies.is_empty():
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		solid.add_child(body)
		for b in _bodies:
			var cs := CollisionShape3D.new()
			cs.shape = b[0]
			cs.transform = b[1]
			if b.size() > 2:
				cs.name = String(b[2])            # (which kit piece: helps when tracking collision)
			body.add_child(cs, true)


# ---------------- kit pieces ----------------

func _mesh(piece: String) -> Mesh:
	if not _meshes.has(piece):
		var n: Node = (load(KIT + piece + ".glb") as PackedScene).instantiate()
		var mi := n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		_meshes[piece] = mi.mesh
		_faces[piece] = mi.mesh.get_faces()
		# worn pieces carry their own simple collision: one box per stone, as empty nodes
		# named col_box_<n> whose scale is the box's size (see tools/kit/glb_boxes.py)
		var bx := []
		for e: Node in n.find_children("col_box*", "Node3D", true, false):
			var xf := Transform3D()
			var at: Node = e
			while at != n:
				xf = (at as Node3D).transform * xf
				at = at.get_parent()
			var box := BoxShape3D.new()
			box.size = xf.basis.get_scale()
			bx.append([box, Transform3D(xf.basis.orthonormalized(), xf.origin)])
		if not bx.is_empty():
			_boxes[piece] = bx
		if piece.begins_with("boulder_") or piece.begins_with("rock_cluster_"):
			_hulls[piece] = _stone_hulls(_faces[piece])
		n.free()
		if mine:
			RuinMine.swap(self, piece)
		elif works and RuinWorks.kit(self, piece) != null:
			_meshes[piece] = RuinWorks.kit(self, piece)
	return _meshes[piece]


## Rocks collide as one convex hull per stone: each stone is a box cut down by flat planes
## (convex, but for its shallow carved cracks, which the hull bridges), so its hull is the
## stone itself; boxes kept inside a tapered stone left you sinking in up to 80 cm. The
## stones are told apart by which triangles share corners.
static func _stone_hulls(faces: PackedVector3Array) -> Array:
	var key := func(v: Vector3) -> Vector3i:
		return Vector3i((v * 10000.0).round())
	var id := {}                               # welded corner -> index
	var par := PackedInt32Array()
	var find := func(f: Callable, x: int) -> int:
		while par[x] != x:
			par[x] = par[par[x]]
			x = par[x]
		return x
	var tri_v := []
	for i in faces.size():
		var k: Vector3i = key.call(faces[i])
		if not id.has(k):
			id[k] = par.size()
			par.append(par.size())
		tri_v.append(id[k])
	for t in range(0, tri_v.size(), 3):
		var a: int = find.call(find, tri_v[t])
		for j in [1, 2]:
			var b: int = find.call(find, tri_v[t + j])
			if a != b:
				par[b] = a
	var stones := {}                           # root -> {welded index: point}
	for i in faces.size():
		var r: int = find.call(find, tri_v[i])
		(stones.get_or_add(r, {}) as Dictionary)[tri_v[i]] = faces[i]
	var out := []
	for r in stones:
		var pts := PackedVector3Array((stones[r] as Dictionary).values())
		if pts.size() < 4:
			continue
		var sh := ConvexPolygonShape3D.new()
		sh.points = pts                        # (Godot builds the hull round them)
		out.append(sh)
	return out


## Place a kit piece. collide: "mesh" (the piece's own collision boxes, written down in
## tools/kit/boxes and stored in its glb; its exact mesh if it has none), "none", or
## [Shape3D, local Transform3D].
func _kit(piece: String, xf: Transform3D, collide = "mesh") -> Array:
	if WEARS.has(piece):
		var stage := mini(_wear_stage() if _force_stage < 0 else _force_stage, _stage_cap)
		_force_stage = -1
		_stage_cap = 3
		if stage > 0:
			var n_var: int = WEARS[piece]
			piece += "_" + RUIN_NAMES[stage] + ("" if n_var == 1 else "_" + "abcdefgh"[_wear.randi() % n_var])
			if _wear.randf() < 0.5:                 # seen from the other side (the pieces are symmetric front to back)
				xf.basis = xf.basis * Basis(Vector3.UP, PI)
	if mine and piece in RuinMine.SKIPPED or works and piece in RuinWorks.SKIPPED:
		return [piece, xf]
	_mesh(piece)
	_inst.get_or_add(_group + "|" + piece + "|" + String(_room.wall), []).append(xf)
	if collide is String and collide == "mesh" and _hulls.has(piece):
		var sc := xf.basis.get_scale()
		for h: ConvexPolygonShape3D in _hulls[piece]:
			var sh := h
			if not sc.is_equal_approx(Vector3.ONE):   # (a scaled rock: scale the points, not the shape)
				sh = ConvexPolygonShape3D.new()
				var pts := PackedVector3Array()
				for q in h.points:
					pts.append(q * sc)
				sh.points = pts
			_bodies.append([sh, Transform3D(xf.basis.orthonormalized(), xf.origin), piece])
	elif collide is String and collide == "mesh" and _boxes.has(piece):
		for b in _boxes[piece]:
			var bx: Transform3D = xf * b[1]
			var sc := bx.basis.get_scale().abs()
			# a mirrored piece (one side of a chasm): the same box, turned instead of mirrored
			var ob := bx.basis.orthonormalized()
			if ob.determinant() < 0.0:
				ob.x = -ob.x
			if not sc.is_equal_approx(Vector3.ONE):
				# a stretched piece: stretch the box itself (a scaled collision shape misbehaves)
				var big := BoxShape3D.new()
				big.size = (b[0] as BoxShape3D).size * sc
				_bodies.append([big, Transform3D(ob, bx.origin), piece])
			else:
				_bodies.append([b[0], Transform3D(ob, bx.origin), piece])
	elif collide is String and collide == "mesh":
		var sh := ConcavePolygonShape3D.new()
		sh.set_faces(_faces[piece])
		sh.backface_collision = true
		_bodies.append([sh, xf, piece])
	elif collide is Array:
		_bodies.append([collide[0], xf * collide[1]])
	return [piece, xf]          # (what went down: the variant, and its turn)


## Which stage of wear the next piece is at, for the current room's level.
func _wear_stage() -> int:
	var mix: Array = WEAR_MIX[_ruin]
	var r := _wear.randf()
	for k in mix.size():
		r -= float(mix[k])
		if r <= 0.0:
			return k
	return mix.size() - 1


static func _upright(at: Vector3, yaw: float = 0.0, sy: float = 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1, sy, 1)), at)


## A whole pillar from the kit, any height: base, stretched shaft, then a capital or a
## break. kind "pier" (clustered) or "column". top = the height of the capital's top.
func _pillar(kind: String, at: Vector3, top: float, broken: bool = false, yaw: float = 0.0) -> void:
	if heights and kind == "pier":
		_claim(at, 1.1)
		fog_blockers.append([Vector2(at.x, at.z), 0.8])
		if not mine:
			RuinHeights.pier(self, at, top, broken, yaw)
		elif broken:
			RuinMine.prop(self, at, top, 0.6, true, yaw)
		elif g.spaces[int(_group.substr(1))].kind == "nave":
			return                                 # (RuinMine.nave stands it, up to its gallery)
		else:
			RuinMine.crib(self, at, top, false)
		var box := BoxShape3D.new()
		box.size = Vector3(RuinHeights.PIER, top, RuinHeights.PIER)
		_bodies.append([box, Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * top * 0.5)])
		return
	var r := 0.62 if kind == "pier" else 0.42
	var shaft_top := top - 0.58
	if broken:
		shaft_top = maxf(top - 1.2, 0.8)
	if mine:
		RuinMine.prop(self, at, shaft_top + (0.5 if broken else 0.58), 0.52, broken, yaw)
	elif works:
		RuinWorks.pier(self, at, shaft_top + (0.7 if broken else 0.58), broken, yaw, 0.92)
	else:
		_kit(kind + "_base", _upright(at, yaw), "none")
	var shaft_h := shaft_top - 0.56
	if mine or works:
		pass
	elif shaft_h > 0.05:
		var mesh_h := maxf(_mesh(kind + "_shaft").get_aabb().end.y, 0.01)   # (column_shaft is 0.98 m, not 1: stretch by its real height or it stops short of the capital)
		_kit(kind + "_shaft", _upright(at + Vector3.UP * 0.56, yaw, shaft_h / mesh_h), "none")
	if mine or works:
		pass
	elif broken:
		_kit(kind + "_broken_" + ["a", "b", "c"][rng.randi() % 3], _upright(at + Vector3.UP * shaft_top, rng.randf() * TAU), "none")
	else:
		_stage_cap = 1                         # it carries an arch or a bridge: chipped at most
		_kit(kind + "_capital", _upright(at + Vector3.UP * shaft_top, yaw), "none")
	var h := shaft_top + (1.1 if broken else 0.58)
	_claim(at, maxf(r + 0.25, _foot(kind + "_base") * 0.8))
	fog_blockers.append([Vector2(at.x, at.z), r])
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = h
	_bodies.append([cyl, Transform3D(Basis(), at + Vector3.UP * h * 0.5)])


func _cells(p: Vector3, r: float) -> Array:
	var out := []
	r += OCC * 0.5                 # (whole cells: round outward)
	var n := ceili(r / OCC)
	var c := Vector2i(floori(p.x / OCC), floori(p.z / OCC))
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			if Vector2(i, j).length() * OCC <= r:
				out.append(c + Vector2i(i, j))
	return out


func _occupied(p: Vector3, r: float) -> bool:
	var m: Dictionary = _occ.get(_group, {})
	for k in _cells(p, r):
		if m.has(k):
			return true
	return false


func _claim(p: Vector3, r: float) -> void:
	var m: Dictionary = _occ.get_or_add(_group, {})
	for k in _cells(p, r):
		m[k] = true


## Is the floor at p (r round it) free for fallen stone: clear of doorways, stairs and
## terrace edges, of anything already put there, and of floor kept for something else?
func _spot(p: Vector3, r: float) -> bool:
	if not _clear(p, r) or _occupied(p, r):
		return false
	if not _poly.is_empty():
		var q := Vector2(p.x, p.z)
		if not Geometry2D.is_point_in_polygon(q, _poly):
			return false
		for k in _poly.size():
			var a: Vector2 = _poly[k]
			var b: Vector2 = _poly[(k + 1) % _poly.size()]
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) < r + 0.45:
				return false                    # (off the walls, and out of their alcoves)
	for ns in nospawn:
		if Vector2(p.x, p.z).distance_to(ns[0]) < float(ns[1]) + r:
			return false
	for k in _keep.get(_group, []):
		var d: Vector3 = p - k[0]
		if absf(d.dot(k[1])) < float(k[2]) + r and absf(d.dot(k[1].cross(Vector3.UP))) < float(k[3]) + r:
			return false
	return true


## Put down a piece of fallen stone (logged for the overlap check).
func _debris(piece: String, xf: Transform3D, leans: bool = false, collide = "mesh") -> void:
	var put := _kit(piece, xf, collide)
	debris_log.append([put[0], put[1], _cluster, leans])


## How much floor a piece covers, turned any way: half its footprint's diagonal.
func _foot(piece: String) -> float:
	var a := _mesh(piece).get_aabb()
	return Vector2(a.size.x, a.size.z).length() * 0.5


## How far a loose stone sinks into the floor (see SINK).
func _sink(piece: String, tilt: float = 0.0) -> float:
	var hgt: float = STONE_H.get(piece, 0.45)
	var r := _wear.randf()
	for e in SINK:
		r -= float(e[0])
		if r <= 0.0:
			match String(e[1]):
				"walk": return maxf(hgt - 0.22 + _foot(piece) * sin(absf(tilt)), 0.04)   # its highest corner no higher than a step
				"half": return hgt * 0.4
			break
	return 0.05


## A pier that has come down: a broken stump, and what fell round it. into points into
## the nave (the way it fell); along runs down the arcade.
func _collapsed_pier(p: Vector3, into: Vector3, along: Vector3, yaw: float) -> void:
	var top := _wear.randf_range(2.2, 3.2)
	_pillar("pier", p, top, true, yaw)
	var h := maxf(top - 1.2, 0.8) + 1.1                  # (the stump's height, as _pillar breaks it)
	_later.append(_collapse_debris.bind(p, into, along, h))


## What fell from a collapsed pier (put down once the room's structure is in).
func _collapse_debris(p: Vector3, into: Vector3, along: Vector3, h: float) -> void:
	_cluster += 1
	var put := func(piece: String, xf: Transform3D, _grp: String, _tex: String) -> void:
		_debris(piece, xf, true)
	# room for a heap: the strip of floor it would climb along
	var strip := true
	for o: float in [1.2, 2.2, 3.2]:
		if not _spot(p + into * o, 0.8):
			strip = false
	if strip and _wear.randf() < HEAP_CHANCE:
		# the arch stones heaped against the stump on the nave side, climbing to its top
		_rubble_heap(put, p + into * 0.62, into, h, _group, String(_room.wall))
		for o: float in [1.2, 2.2, 3.2, 4.2]:
			_claim(p + into * o, 1.0)
		nospawn.append([Vector2(p.x, p.z) + Vector2(into.x, into.z) * 2.0, 2.2])
		collapse_spots.append([p, into, h])
	else:
		# or they lie spread low across the floor where they fell
		_cluster += 1
		for i in _wear.randi_range(4, 6):
			var q := p + into * _wear.randf_range(1.2, 3.4) + along * _wear.randf_range(-1.6, 1.6)
			var pc: String = ["rubble_block_a", "rubble_block_b", "rubble_block_c", "rubble_slab"][_wear.randi() % 4]
			if not _spot(q, _foot(pc)):
				continue
			var tl := _wear.randf_range(-0.2, 0.2)
			var lie := Basis(Vector3.UP, _wear.randf() * TAU) * Basis(Vector3.RIGHT, tl)
			_debris(pc, Transform3D(lie, q + Vector3.DOWN * _sink(pc, tl)))
			_claim(q, _foot(pc))
	# the drums of its shaft rolled out into the aisle, and a voussoir or two further off
	_fallen(p - into * 1.6 + along * _wear.randf_range(-0.8, 0.8))
	_cluster += 1
	for k in _wear.randi_range(1, 3):
		var q := p + into * _wear.randf_range(3.5, 6.0) + along * _wear.randf_range(-2.5, 2.5)
		var pc: String = ["rubble_block_c", "rubble_slab", "rubble_block_a"][_wear.randi() % 3]
		if not _spot(q, _foot(pc)):
			continue
		var tl := _wear.randf_range(-0.15, 0.15)
		var lie := Basis(Vector3.UP, _wear.randf() * TAU) * Basis(Vector3.RIGHT, tl)
		_debris(pc, Transform3D(lie, q + Vector3.DOWN * _sink(pc, tl)))
		_claim(q, _foot(pc))


## Fallen drums lying where a column toppled (sink: how far they've settled into the floor).
func _fallen(at: Vector3, sink: float = 0.0) -> void:
	if not _poly.is_empty():
		_later.append(_fallen_now.bind(at, sink))
	else:
		_fallen_now(at, sink)


func _fallen_now(at: Vector3, sink: float = 0.0) -> void:
	var yaw := rng.randf() * TAU
	var dir := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	_cluster += 1
	for k in rng.randi_range(2, 3):
		var p := at + dir * (k * 1.05) + dir.cross(Vector3.UP) * rng.randf_range(-0.25, 0.25)
		if not _spot(p, 0.6):
			continue
		# the drum lies along the kit's Y (Godot's -Z): turn it to lie along dir
		_debris("drum_fallen", Transform3D(Basis(Vector3.UP, yaw + PI * 0.5 + rng.randf_range(-0.2, 0.2)), p + Vector3.DOWN * sink))
		_claim(p, 0.6)


## A column's drums lying in a line the way it fell (dir), each settled a little into the
## floor: every spot is checked before any is claimed, so the line stays together. Worn at
## most (a ruined drum reads as a block end on).
func _drum_line(at: Vector3, dir: Vector3, n: int, sink: float) -> void:
	var yaw := atan2(-dir.z, dir.x)
	var spots := []
	for k in n:
		var p := at + dir * (k * 1.06 + _wear.randf_range(0.0, 0.12)) + dir.cross(Vector3.UP) * _wear.randf_range(-0.12, 0.12)
		if not _spot(p, 0.5):
			break                                   # (the line stops at whatever's in the way)
		spots.append(p)
	_cluster += 1
	for p: Vector3 in spots:
		_stage_cap = 1
		_debris("drum_fallen", Transform3D(Basis(Vector3.UP, yaw + PI * 0.5 + _wear.randf_range(-0.1, 0.1)), p + Vector3.DOWN * _wear.randf_range(0.0, sink)))
	for p: Vector3 in spots:
		_claim(p, 0.5)


# ---------------- primitives ----------------

## One triangle. Godot's front face is wound clockwise as seen from its normal's side; our
## materials draw both sides and flip the normal on back faces, so normal and winding must
## agree or the face is lit as if it pointed the other way (dark, unlit walls). The normal
## is (b - a) x (c - a), so the vertices go in as a, c, b.
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	if st.has_meta("smooth"):                     # curved ceilings: normals averaged at commit
		(st.get_meta("smooth") as Array).append([a, c, b, n])
		return
	for v in [a, c, b]:
		st.set_normal(n)
		st.add_vertex(v)

static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	tri(st, a, b, c)
	tri(st, a, c, d)

## A quad facing away from `core` (whatever order its corners come in).
static func quad_out(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, core: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.dot((a + b + c + d) * 0.25 - core) < 0.0:
		quad(st, a, d, c, b)
	else:
		quad(st, a, b, c, d)


## A triangle facing toward `toward`.
static func tri_toward(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, toward: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.dot(toward - (a + b + c) / 3.0) < 0.0:
		tri(st, a, c, b)
	else:
		tri(st, a, b, c)


static func prism(st: SurfaceTool, a: Vector3, b: Vector3, r: float, sides: int = 8) -> void:
	var axis := (b - a).normalized()
	var ref := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u := axis.cross(ref).normalized()
	var w := axis.cross(u)
	var ra := []
	var rb := []
	for k in sides:
		var t := TAU * k / sides
		var o := (u * cos(t) + w * sin(t)) * r
		ra.append(a + o)
		rb.append(b + o)
	for k in sides:
		var j := (k + 1) % sides
		quad(st, ra[k], ra[j], rb[j], rb[k])
		tri(st, a, ra[j], ra[k])
		tri(st, b, rb[k], rb[j])

## A point on a pointed (gothic) arch of span w: u 0..1 runs left foot -> apex -> right foot.
static func arch_pt(u: float, w: float, k: float = 0.62) -> Vector2:
	var R := w * k
	var xc := -w * 0.5 + R
	var ta := acos(clampf(-xc / R, -1.0, 1.0))
	var left := u <= 0.5
	var t := lerpf(PI, ta, (u if left else 1.0 - u) * 2.0)
	var p := Vector2(xc + R * cos(t), R * sin(t))
	if not left:
		p.x = -p.x
	return p

## An arch-shaped band from foot a to foot b (vault ribs across any span).
static func arch_band(st: SurfaceTool, a: Vector3, b: Vector3, depth: float, thick: float, k: float = 0.62, n: int = 10) -> void:
	var w := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	var along := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var across := along.cross(Vector3.UP) * depth * 0.5
	var mid := (a + b) * 0.5
	var prev_i := []
	for i in n + 1:
		var p := arch_pt(float(i) / n, w, k)
		var c := mid + along * p.x + Vector3.UP * p.y
		var outward := Vector3.UP * thick
		if i > 0 and i < n:
			outward = (along * p.x / maxf(absf(p.x) + p.y, 0.01) + Vector3.UP).normalized() * thick
		var inner := [c - across, c + across]
		var outer := [c - across + outward, c + across + outward]
		if i > 0:
			var core: Vector3 = (prev_i[0] + prev_i[1] + prev_i[2] + prev_i[3] + inner[0] + inner[1] + outer[0] + outer[1]) / 8.0
			quad_out(st, prev_i[0], prev_i[1], inner[1], inner[0], core)
			quad_out(st, prev_i[2], outer[0], outer[1], prev_i[3], core)
			quad_out(st, prev_i[0], inner[0], outer[0], prev_i[2], core)
			quad_out(st, prev_i[1], prev_i[3], outer[1], inner[1], core)
		prev_i = [inner[0], inner[1], outer[0], outer[1]]


# ---------------- shared pieces ----------------

func _floor_poly(poly: PackedVector2Array, y: float) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in range(0, idx.size(), 3):
		var a := poly[idx[k]]
		var b := poly[idx[k + 1]]
		var c := poly[idx[k + 2]]
		tri(_s("floor"), Vector3(a.x, y, a.y), Vector3(c.x, y, c.y), Vector3(b.x, y, b.y))


## Walls along an outline in bands: bands = [[height, inset], ...] from the floor up; inset
## leans the wall inward (caverns), jitter roughens it. Doorways leave the lowest band open.
func _walls(s: Dictionary, bands: Array, jitter: float = 0.0, seg: float = 1.0, kind: String = "wall") -> Array:
	if mine:
		RuinMine.walls(self, s, float(bands[-1][0]))
		return []
	var poly: PackedVector2Array = s.poly
	var y0: float = s.center.y
	var c := Vector2(s.center.x, s.center.z)
	var pts := []
	for k in poly.size():
		var a := poly[k]
		var b := poly[(k + 1) % poly.size()]
		var len := a.distance_to(b)
		var t := (b - a) / maxf(len, 0.001)
		var cuts := []
		var n := maxi(int(ceil(len / seg)), 1)
		for m in n:
			cuts.append(len * m / n)
		var holes := []                            # [centre on the outline, half width]
		for d in s.doors:
			holes.append([Vector2(d.pos.x, d.pos.z), RuinGraph.DOOR_W * 0.5])
		for ins in s.get("insets", []):
			holes.append([ins[0], ins[1]])
		for hl in holes:                           # exact edges: each opening matches what fills it
			var o: Vector2 = hl[0]
			if absf((o - a).dot(Vector2(-t.y, t.x))) < 0.3:
				var al := (o - a).dot(t)
				for e in [al - hl[1], al + hl[1]]:
					if e > 0.05 and e < len - 0.05:
						cuts.append(e)
				# points across the opening so the wall's edge follows the arch: with only a few,
				# the straight runs between them sagged below the frame's soffit and the wall
				# showed as a band inside the arch (Noah, Dec 15 2026)
				for q in range(1, ARCH_CUTS):
					var e: float = al - hl[1] + 2.0 * hl[1] * q / ARCH_CUTS
					if e > 0.05 and e < len - 0.05:
						cuts.append(e)
		cuts.sort()
		var last := -1.0
		for e: float in cuts:
			if e - last > 0.04:
				pts.append(a + t * e)
				last = e
	var cols := []
	for p: Vector2 in pts:
		var inward := (c - p).normalized()
		var col := []
		for bi in bands.size():
			var h: float = bands[bi][0]
			var inset: float = bands[bi][1]
			var q: Vector2 = p + inward * (inset + (rng.randf_range(-jitter, jitter) if jitter > 0.0 else 0.0))
			col.append(Vector3(q.x, y0 + h, q.y))
		cols.append(col)
	var np := pts.size()
	var st := _s(kind)
	for k in np:
		var j := (k + 1) % np
		var mid: Vector2 = (pts[k] + pts[j]) * 0.5
		var hole := _hole_at(s, mid)
		for bi in range(bands.size() - 1):
			if hole.is_empty():
				quad(st, cols[k][bi], cols[j][bi], cols[j][bi + 1], cols[k][bi + 1])
				continue
			# an opening: the wall comes down to what fills it (the door frame's arch, or the
			# top of an alcove panel), so no gap is left round the frame
			var bot: float = y0 + hole.get("bot", 0.0)
			var b_lo: float = cols[k][bi].y
			var b_hi: float = cols[k][bi + 1].y
			if bot > b_lo + 0.001:                 # wall below an opening that starts higher up
				var top_cut := minf(bot, b_hi)
				quad(st, cols[k][bi], cols[j][bi], Vector3(cols[j][bi].x, top_cut, cols[j][bi].z), Vector3(cols[k][bi].x, top_cut, cols[k][bi].z))
			var lo_k := maxf(b_lo, bot + _hole_top(hole, pts[k]))
			var lo_j := maxf(b_lo, bot + _hole_top(hole, pts[j]))
			var hi_k: float = cols[k][bi + 1].y
			var hi_j: float = cols[j][bi + 1].y
			if lo_k >= hi_k - 0.001 and lo_j >= hi_j - 0.001:
				continue
			var bk := Vector3(cols[k][bi].x, minf(lo_k, hi_k), cols[k][bi].z)
			var bj := Vector3(cols[j][bi].x, minf(lo_j, hi_j), cols[j][bi].z)
			quad(st, bk, bj, cols[j][bi + 1], cols[k][bi + 1])
	if works and kind == "wall" and jitter == 0.0:
		RuinWorks.walls(self, s, float(bands[-1][0]))
	return cols


## The opening (doorway or alcove) a wall point is in: {} if none, else {kind, o, t, top}.
func _hole_at(s: Dictionary, p: Vector2) -> Dictionary:
	for d in s.doors:
		var o := Vector2(d.pos.x, d.pos.z)
		var n := Vector2(d.normal.x, d.normal.z)
		var t := Vector2(-n.y, n.x)
		if absf((p - o).dot(t)) < RuinGraph.DOOR_W * 0.5 and absf((p - o).dot(n)) < 0.5:
			return {"kind": "door", "o": o, "t": t, "bot": d.pos.y - s.center.y}
	for ins in s.get("insets", []):
		var o: Vector2 = ins[0]
		var t: Vector2 = ins[2]
		if absf((p - o).dot(t)) < ins[1] and absf((p - o).dot(Vector2(-t.y, t.x))) < 0.5:
			return {"kind": "inset", "o": o, "t": t, "top": ins[3]}
	return {}


## How high an opening reaches at wall point p (above the room's floor).
func _hole_top(hole: Dictionary, p: Vector2) -> float:
	var u := absf((p - hole.o).dot(hole.t))
	if hole.kind == "inset":
		return hole.top
	# up inside the frame's arch, so it's hidden there. (It stopped 6 cm below the soffit: the
	# wall hung under the arch as a fin, and the soffit read as wall: Noah, Dec 15 2026.)
	return door_arch_y(u) + 0.08


## The kit doorway's opening: height of its pointed arch's underside at distance u from the
## door's centre line (matches kit_build.py's doorway: span 3.3, k 0.62, springing 2.56 m).
static func door_arch_y(u: float) -> float:
	var w := 3.3
	var rr := w * 0.62
	var xc := -w * 0.5 + rr
	var rise := 1.6 / (w * 0.62 * 0.98)
	var x := -minf(absf(u), w * 0.5)
	var z := sqrt(maxf(rr * rr - (x - xc) * (x - xc), 0.0)) * rise
	return 2.56 + z


func _door_dist(s: Dictionary, p: Vector2) -> float:
	var best := INF
	for d in s.doors:
		best = minf(best, Vector2(d.pos.x, d.pos.z).distance_to(p))
	return best


func _near_door(s: Dictionary, p: Vector2, r: float) -> bool:
	for d in s.doors:
		if Vector2(d.pos.x, d.pos.z).distance_to(p) < r:
			return true
	return false


## The kit's moulded pointed doorway in every doorway (jambs half in the room, half in the hall).
func _doorways(s: Dictionary) -> void:
	for d in s.doors:
		var n: Vector3 = d.normal
		var t := n.cross(Vector3.UP).normalized()
		_kit("doorway", Transform3D(Basis(t, Vector3.UP, t.cross(Vector3.UP)), d.pos))


## A torch fixed to a surface: `on` is a point on the surface (at floor level), `out` points
## away from it into the room. Torches are only recorded here; place_torches() puts them in
## once the level's collision exists, by casting a ray at the surface from the room side and
## fixing the torch (and its iron bracket) where the ray actually meets stone, so rough rock,
## pier shafts and alcoves can never swallow a torch or leave one floating.
var torches: Array = []      # [on, out, h]
var arch_slides: Array = []   # [middle, way through, group] of every fallen arch (ShardTrail)
var lone_arches: Array = []   # middles of the fallen arches put in shared rooms (tests)
var nospawn: Array = []      # [centre xz, radius]: keep spawns off these (stairs, terrace edges)
# The level is built in groups, one per room ("s<i>") and per hallway ("l<i>"), each with its
# own meshes and kit batches, so Godot can cull what's out of view and a light only touches
# the meshes near it. group_rooms: group -> the room indices it belongs to (a hallway: both
# ends); details: group -> nodes that make up its fine detail (kit pieces, torches, braziers),
# hidden when the player is far away (RuinBuilder only records them; the dungeon toggles).
var _group := ""
var group_rooms: Dictionary = {}
var details: Dictionary = {}
var braziers: Array = []     # [apex (on the vault), drop (m)]: hung once the vault is built
var _hang_pending := []
var _sconces: Dictionary = {}   # group -> wall torches' iron sconces
var _stands := {}                # (new look) group -> its fire stands
var _shackles := {}              # (new look) group -> shackles, where a torch has burnt out
var floor_fires: Array = []      # (new look) [foot of the stand, point on the stone behind, out of it, group]
var post_fires: Array = []       # (new look) [top of a stair's end post, group]
var lamps := {}                  # (the mine and the waterworks) group -> its lanterns and their arms: [place, is an arm]
var gem_lights: Array = []       # (the mine) [where a giant crystal shines, its thickness, group]
var hearths: Array = []          # (new look) [chest spot at the head of a grand stair, a fire either side of it, group]

## Fallen stone, put in once the level's collision exists (so it lands on real floor):
## heaps under the terrace edges marked in rubble_routes, stepped so they climb to the top,
## and loose mounds lying about the more ruined rooms, low enough to vault and fight round.
## Each stone collides as its own box.
func place_rubble(space: PhysicsDirectSpaceState3D) -> void:
	var xs := {}                  # "group|piece|texture" -> Array[Transform3D]
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	solid.add_child(body)
	var put := func(piece: String, xf: Transform3D, grp: String, tex: String) -> void:
		_mesh(piece)
		xs.get_or_add(grp + "|" + piece + "|" + tex, []).append(xf)
		debris_log.append([piece, xf, _cluster, true])
		for b in _boxes.get(piece, []):
			var cs := CollisionShape3D.new()
			cs.shape = b[0]
			cs.transform = xf * b[1]
			body.add_child(cs)
	for r in rubble_routes:
		_cluster += 1
		_rubble_heap(put, r[0], r[1], float(r[2]), String(r[3]), String(r[4]))
		rubble_spots.append(r[0])
	for key: String in xs:
		var grp := key.get_slice("|", 0)
		var arr: Array = xs[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh(key.get_slice("|", 1))
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat("kit", key.get_slice("|", 2))
		solid.add_child(mmi)
		details.get_or_add(grp, []).append(mmi)


## A heap of fallen stone against a wall, climbing in steps (each a slab on stacked blocks)
## to within a jump of its top: foot is on the floor at the wall's face, out points away.
func _rubble_heap(put: Callable, foot: Vector3, out: Vector3, h: float, grp: String, tex: String) -> void:
	var across := out.cross(Vector3.UP)
	var face := Basis(across, Vector3.UP, -out)          # the stones' long side along the wall
	var n_steps := maxi(1, ceili((h - 1.0) / 0.8))
	var step := (h - 0.65) / n_steps                      # the last step leaves 0.65 m: one jump to the top
	for i in n_steps:
		var top := h - 0.65 - step * i                    # nearest the wall: highest
		var c := foot + out * (0.75 + i * 1.0)
		var yaw := _wear.randf_range(-0.12, 0.12)
		var b := face * Basis(Vector3.UP, yaw)
		put.call("rubble_slab", Transform3D(b, c + Vector3.UP * (top - 0.3)), grp, tex)
		# blocks stacked under it, two side by side, down to the floor
		for sd: float in [-0.38, 0.38]:
			var y := top - 0.3 + 0.04
			while y > 0.02:
				var pc: String = STONES[_wear.randi() % 2]           # (the shorter blocks: a and b)
				y -= float(STONE_H[pc])
				var bb := face * Basis(Vector3.UP, _wear.randf_range(-0.25, 0.25) + (PI * 0.5 if _wear.randf() < 0.3 else 0.0))
				put.call(pc, Transform3D(bb, c + across * sd + out * _wear.randf_range(-0.08, 0.08) + Vector3.UP * maxf(y, -0.15)), grp, tex)
				y += 0.03
	# and stones that rolled further out
	for k in 3:
		var pc: String = STONES[_wear.randi() % STONES.size()]
		var p := foot + out * (0.75 + n_steps * 1.0 + _wear.randf_range(0.2, 1.4)) + across * _wear.randf_range(-1.6, 1.6)
		var tl := _wear.randf_range(-0.2, 0.2)
		var lean := Basis(Vector3.UP, _wear.randf() * TAU) * Basis(Vector3.RIGHT, tl)
		put.call(pc, Transform3D(lean, p + Vector3.DOWN * _sink(pc, tl)), grp, tex)


## A loose mound of fallen stone on a room's floor: a ring of blocks leaning together, and
## (in the more ruined rooms) one more lying across their tops. About knee to waist high.
func _rubble_mound(put: Callable, at: Vector3, level: int, grp: String, tex: String) -> void:
	var n := 3 + _wear.randi() % 2 + (1 if level >= 3 else 0)
	var sunk := _sink("rubble_block_a", 0.22)     # (the whole mound sinks together; its blocks lean)
	at += Vector3.DOWN * maxf(sunk - 0.05, 0.0)
	var a0 := _wear.randf() * TAU
	for i in n:
		var a := a0 + TAU * i / n + _wear.randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), 0.0, sin(a))
		var pc: String = STONES[_wear.randi() % STONES.size()]
		var tang := d.cross(Vector3.UP)
		var b := Basis(tang, _wear.randf_range(0.05, 0.22)) * Basis(Vector3.UP, a + _wear.randf_range(-0.6, 0.6))
		put.call(pc, Transform3D(b, at + d * _wear.randf_range(0.45, 0.75) + Vector3.DOWN * 0.05), grp, tex)
	if sunk < 0.2 and (level >= 2 or _wear.randf() < 0.5):          # (a sunken mound has nothing lying across it)
		var pc: String = ["rubble_slab", "rubble_block_c", "rubble_block_a"][_wear.randi() % 3]
		var b := Basis(Vector3.UP, _wear.randf() * TAU) * Basis(Vector3.RIGHT, _wear.randf_range(-0.08, 0.08))
		put.call(pc, Transform3D(b, at + Vector3.UP * 0.36), grp, tex)


## The ruin level of a build group ("s<i>" a room, "l<i>" a hallway).
func _group_ruin(grp: String) -> int:
	var rs: Array = group_rooms.get(grp, [])
	var lvl := ruin_base
	if not rs.is_empty():
		lvl = 0
		for r in rs:
			lvl = maxi(lvl, int(room_ruin[r]) if r < room_ruin.size() else ruin_base)
	return lvl


func _torch(on: Vector3, out: Vector3, h: float = TORCH_H) -> void:
	out.y = 0.0
	torches.append([on, out.normalized(), h, _group])


func place_torches(space: PhysicsDirectSpaceState3D) -> void:
	_place_torches(space)
	_place_runes(space)


## Signs to carve into the stone (Sandstone): [point on the surface, out of it, the sign's own up, size (m), node in
## runes.glb, group, wall stone].
var runes: Array = []
var runes_cut: Array = []        # where they ended up (tests, pictures): [point, out, size]

func rune(on: Vector3, out: Vector3, up: Vector3, size: float, sign_name: String) -> void:
	runes.append([on, out, up, size, sign_name, _group, String(_room.wall)])


## Lay each sign where rays find flat, bare stone under all of it; anywhere else (a torch, a column, an alcove, a
## stone that has fallen out) it is left off, as if it had worn away.
func _place_runes(space: PhysicsDirectSpaceState3D) -> void:
	if runes.is_empty():
		return
	var shapes := {}
	var lib: Node = (load(KIT + "runes.glb") as PackedScene).instantiate()
	for mi: MeshInstance3D in lib.find_children("*", "MeshInstance3D", true, false):
		shapes[String(mi.name)] = mi.mesh
	lib.free()
	var tools := {}
	for r in runes:
		var out: Vector3 = r[1]
		var up: Vector3 = r[2]
		var size: float = r[3]
		var side := up.cross(out).normalized()
		var hits: Array = []
		for k: Vector2 in [Vector2.ZERO, Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var at: Vector3 = r[0] + (side * k.x + up * k.y) * size * 0.48
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + out * 0.5, at - out * 0.5, 1))
			if hit.is_empty() or (hit.normal as Vector3).dot(out) < 0.96:
				break
			hits.append(hit)
		if hits.size() < 5:
			continue
		var n: Vector3 = hits[0].normal
		var mid: Vector3 = hits[0].position
		if hits.any(func(h): return absf((Vector3(h.position) - mid).dot(n)) > 0.015):
			continue
		if _sconces.get(r[5], []).any(func(x): return x.origin.distance_to(mid) < 0.45 + size * 0.5):
			continue
		var y := (up - n * up.dot(n)).normalized()
		var key := "%s|%s" % [r[5], r[6]]
		if not tools.has(key):
			tools[key] = SurfaceTool.new()
		(tools[key] as SurfaceTool).append_from(shapes[r[4]], 0, Transform3D(Basis(y.cross(n), y, n).scaled_local(Vector3.ONE * size), mid + n * 0.008))
		runes_cut.append([mid, n, size])
	for key: String in tools:
		var mi := MeshInstance3D.new()
		mi.mesh = (tools[key] as SurfaceTool).commit()
		mi.material_override = _mat("kit", key.get_slice("|", 1))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		solid.add_child(mi)
		details.get_or_add(key.get_slice("|", 0), []).append(mi)


func _place_torches(space: PhysicsDirectSpaceState3D) -> void:
	var placed: Array[Vector3] = []
	var lit := []                 # [at, out, surf, group]
	for t in torches:
		var on: Vector3 = t[0]
		var out: Vector3 = t[1]
		var h: float = t[2]
		var aim := on + Vector3.UP * h
		var surf := aim
		var q := PhysicsRayQueryParameters3D.create(aim + out * 2.5, aim - out * 1.5, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			surf = hit.position
			var n: Vector3 = hit.normal
			n.y = 0.0
			if n.length() > 0.3:
				out = n.normalized()
		var at := surf + out * 0.2                # the flame sits in the sconce's cage, 0.2 m off the wall
		var crowded := false
		for p in placed:
			if p.distance_to(at) < 1.6:
				crowded = true
		if crowded:
			continue
		placed.append(at)
		lit.append([at, out, surf, String(t[3]), h])
	# the more ruined the room, the more of its torches have burnt out (an empty sconce
	# stays on the wall); at least half of them, and never the last one, still burn
	var by_grp := {}
	for k in lit.size():
		by_grp.get_or_add(String(lit[k][3]), []).append(k)
	var dark := {}
	for grp: String in by_grp:
		var ks: Array = by_grp[grp]
		var lvl := _group_ruin(grp)
		var n := mini(roundi(ks.size() * DARK_SHARE[lvl]), ks.size() / 2)
		for i in n:
			var j := i + _wear.randi() % (ks.size() - i)
			var tmp = ks[i]; ks[i] = ks[j]; ks[j] = tmp
			dark[ks[i]] = true
	for k in lit.size():
		var at: Vector3 = lit[k][0]
		var out: Vector3 = lit[k][1]
		var surf: Vector3 = lit[k][2]
		var grp := String(lit[k][3])
		if dark.has(k):
			var side0 := Vector3.UP.cross(out).normalized()
			(_shackles if heights else _sconces).get_or_add(grp, []).append(Transform3D(Basis(side0, Vector3.UP, out), surf))
			continue
		var tch := _flame(at, grp)
		if mine or works:
			RuinMine.light_up(self, tch, surf, out, grp)
			continue
		if heights and _stand(tch, surf, out, float(lit[k][4]), grp):
			continue
		# the iron sconce: plate on the wall, shaft, and the spiked cage the flame sits in
		var side := Vector3.UP.cross(out).normalized()
		_sconces.get_or_add(grp, []).append(Transform3D(Basis(side, Vector3.UP, out), surf))
	if mine or works:                         # (on the floor by the chest, and on a stair's end posts)
		for q in hearths:
			for p: Vector3 in [q[1], q[2]]:
				RuinMine.light_up(self, _flame(p, q[3]), p, Vector3.ZERO, q[3])
		for f in post_fires:
			RuinMine.light_up(self, _flame(f[0], f[1]), f[0], Vector3.ZERO, f[1])
		RuinMine.hang_lamps(self)
	for q in ([] if mine or works else hearths):
		for p: Vector3 in [q[1], q[2]]:
			_low_fire(_flame(p, q[3]), p + Vector3.UP * RuinIrons.STAND_H)
			_stands.get_or_add(q[3], []).append(Transform3D(Basis(Vector3.UP, look_rng.randf() * TAU), p))
	for f in ([] if mine or works else post_fires):
		_low_fire(_flame(f[0], f[1]), Vector3(f[0]) + Vector3.UP * RuinIrons.CUP_H)
		RuinIrons.put(self, RuinIrons.stand(false), [Transform3D(Basis(), f[0])], f[1])
	for grp: String in _stands:
		RuinIrons.put(self, RuinIrons.stand(true), _stands[grp], grp)
	for grp: String in _shackles:
		RuinIrons.put(self, RuinIrons.shackles(), _shackles[grp], grp)
	for grp: String in _sconces:
		RuinIrons.put(self, _mesh("torch_sconce"), _sconces[grp], grp)


func _flame(at: Vector3, grp: String) -> Node3D:
	var tch: Node3D = TORCH_SCENE.instantiate()
	props.add_child(tch)
	tch.global_position = at
	details.get_or_add(grp, []).append(tch)
	# these rooms are tall: the light carries up the walls and into the vault and fades out
	# gradually (a short range ends in a hard line partway up the wall)
	var lt := tch.get_node("OmniLight3D") as OmniLight3D
	lt.omni_range = 12.0
	lt.omni_attenuation = 1.9
	lt.distance_fade_enabled = true            # switched off beyond 30 m from the player
	lt.distance_fade_begin = 24.0
	lt.distance_fade_length = 6.0
	(tch.get_node("OmniLight3D") as OmniLight3D).light_color = theme.torch
	var fs := tch.get_node("Sprite3D") as Sprite3D
	fs.modulate = theme.flame
	fs.texture = FLAME_TEX
	fs.position.y = 0.1                       # sitting on the cage's coals
	fs.visibility_range_end = 34.0            # the flame goes with its light
	return tch


## The new look's torches stand on the floor on an iron stand, a step out from what they were to hang on, so they light the sand and
## the foot of the stone and leave the rest dark. False where there is no floor for one: it hangs on the wall as before.
func _stand(tch: Node3D, surf: Vector3, out: Vector3, h: float, grp: String) -> bool:
	var top := surf + out * 0.75
	var hit := solid.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * (h + 0.4), 1))
	if hit.is_empty() or hit.normal.y < 0.9:
		return false
	_stands.get_or_add(grp, []).append(Transform3D(Basis(Vector3.UP, look_rng.randf() * TAU), hit.position))
	floor_fires.append([hit.position, surf, out, grp])
	var was := _group
	_group = grp
	_claim(hit.position, 0.4)                 # (no fallen stone on it)
	_group = was
	_low_fire(tch, hit.position + Vector3.UP * RuinIrons.STAND_H)
	return true


func _low_fire(tch: Node3D, rim: Vector3) -> void:
	tch.global_position = rim + Vector3.UP * 0.1
	var lt := tch.get_node("OmniLight3D") as OmniLight3D
	lt.position.y = 0.35
	lt.omni_range = 10.0
	lt.omni_attenuation = 2.0


## Tall vaults are out of the torches' reach: hang one or two iron braziers from the crown
## (under intact vault, between the ribs) to light the ceiling and apex. Recorded here; the
## vault's caved bays are known once _barrel_vault has picked them, so this runs after.
func _vault_hang(c: Vector3, ax: Vector3, L: float, W: float, spring: float, bay: float) -> void:
	_hang_pending.append([c, ax, L, W, spring, bay, _group])


func _hang_braziers() -> void:
	for hp in _hang_pending:
		var c: Vector3 = hp[0]
		var ax: Vector3 = hp[1]
		var L: float = hp[2]
		var W: float = hp[3]
		var spring: float = hp[4]
		var crown := arch_pt(0.5, W, 0.62).y
		var apex_h := spring + crown
		if apex_h < TORCH_REACH:
			continue                                   # the torches light this vault already
		var sections := int(ceil(L / hp[5]))
		var sec := L / sections
		var want := [0.0] if L < 26.0 else [-L * 0.25, L * 0.25]
		for u0: float in want:
			var best := INF
			var bu := 0.0
			for b in sections:
				if _hang_broken_for(c).has(b):
					continue
				var u := -L * 0.5 + (b + 0.5) * sec
				if absf(u - u0) < absf(best - u0):
					best = u
					bu = u
			if best == INF:
				continue
			var hung := [c + ax * bu + Vector3.UP * apex_h, clampf(apex_h * 0.28, 3.0, 5.5), hp[6]]
			if hp.size() > 7:
				hung.append(true)                      # big (a great hall)
			braziers.append(hung)


var _broken_by_vault := {}

func _hang_broken_for(c: Vector3) -> Dictionary:
	return _broken_by_vault.get(Vector3i(c.round()), {})


## A hanging brazier: the anchor at the vault's crown, whole metres of chain, the bowl, and
## its fire (the torch's flame and light, made big: it lights the vault from below the apex).
func _brazier(apex: Vector3, drop: float, big: bool = false) -> void:
	_kit_iron("brazier_anchor", Transform3D(Basis(), apex))
	var y := apex.y - 0.42
	var n := int(ceil(drop))
	for k in n:
		_kit_iron("brazier_chain", Transform3D(Basis(Vector3.UP, 0.0), Vector3(apex.x, y, apex.z)))
		y -= 1.0
	_kit_iron("brazier_bowl", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(apex.x, y, apex.z)))
	RuinRigging.grip(self, Vector3(apex.x, y - 0.9, apex.z))
	var fire = TORCH_SCENE.instantiate()
	props.add_child(fire)
	fire.global_position = Vector3(apex.x, y - 1.05, apex.z)
	details.get_or_add(_group, []).append(fire)
	var lt := fire.get_node("OmniLight3D") as OmniLight3D
	lt.distance_fade_enabled = true             # off beyond 30 m (a little later: it lights a vault)
	lt.distance_fade_begin = 28.0
	lt.distance_fade_length = 6.0
	lt.light_color = theme.torch
	lt.omni_range = 26.0 if big else 18.0       # (big: a room 34 m across, lit mostly by this one)
	lt.omni_attenuation = 1.05                      # reaches across the vault, fading gently
	fire.set("base_energy", 5.0 if big else 2.8)
	fire.position.y += 0.6                          # above the rim, so the light washes up into the vault
	var sp := fire.get_node("Sprite3D") as Sprite3D
	sp.modulate = theme.flame
	sp.texture = FLAME_TEX
	sp.scale = Vector3.ONE * 3.0
	sp.position.y = -0.36                           # on the bowl's coals (the light sits higher)
	sp.visibility_range_end = 40.0


func _kit_iron(piece: String, xf: Transform3D) -> void:
	_kit_of(piece, xf, "IRON")


## A kit piece in a material of its own (a stone's name, or IRON), without wear or collision.
func _kit_of(piece: String, xf: Transform3D, tex: String) -> void:
	_mesh(piece)
	_inst.get_or_add(_group + "|" + piece + "|" + tex, []).append(xf)


## A vault bay that has partly fallen in: a ragged hole round the crown, the rest of the bay
## still standing, and the broken edge of the stone shell shown with its real thickness
## (so it reads as a collapse, not as a strip of missing ceiling).
func _caved_bay(c: Vector3, ax: Vector3, ac: Vector3, x0: float, x1: float, W: float, spring: float, rise_k: float, n_arc: int) -> void:
	const SUB := 6
	const SHELL := 0.45
	var arc_len := 0.0                             # the vault's length round its curve
	for ai in n_arc:
		arc_len += arch_pt(float(ai) / n_arc, W, rise_k).distance_to(arch_pt(float(ai + 1) / n_arc, W, rise_k))
	var hu := rng.randf_range(0.3, 0.42)           # hole size along the bay (fraction) ...
	var ht := clampf(hu * (x1 - x0) / arc_len * rng.randf_range(1.1, 1.6), 0.08, 0.3)   # ... and round the arch: a ragged, roughly round hole
	var cu := rng.randf_range(-0.1, 0.1)
	var hole := {}
	for si in SUB:
		for ai in n_arc:
			var u := (si + 0.5) / SUB - 0.5 - cu
			var t := (ai + 0.5) / n_arc - 0.5
			if pow(u / hu, 2) + pow(t / ht, 2) < 1.0 + rng.randf_range(-0.35, 0.35):
				hole[Vector2i(si, ai)] = true
	var corner := func(si: int, ai: int) -> Vector3:
		var p := arch_pt(float(ai) / n_arc, W, rise_k)
		return c + ax * lerpf(x0, x1, float(si) / SUB) + ac * p.x + Vector3.UP * (spring + p.y)
	var outward := func(ai: int) -> Vector3:            # away from the room, through the shell
		var p := arch_pt(clampf(float(ai) / n_arc, 0.0, 1.0), W, rise_k)
		var q := arch_pt(clampf(float(ai) / n_arc + 0.001, 0.0, 1.0), W, rise_k)
		var tg := (ac * (q.x - p.x) + Vector3.UP * (q.y - p.y)).normalized()
		var o := tg.cross(ax).normalized()
		return o if o.y > -0.01 else -o
	for si in SUB:
		for ai in n_arc:
			if hole.has(Vector2i(si, ai)):
				continue
			var a: Vector3 = corner.call(si, ai)
			var b2: Vector3 = corner.call(si, ai + 1)
			var c2: Vector3 = corner.call(si + 1, ai + 1)
			var d2: Vector3 = corner.call(si + 1, ai)
			quad(_s("ceil"), a, b2, c2, d2)
			var core := (a + b2 + c2 + d2) * 0.25
			# the broken edge, wherever this cell borders the hole
			for e in [[Vector2i(si - 1, ai), a, b2, ai, ai + 1], [Vector2i(si + 1, ai), d2, c2, ai, ai + 1],
					[Vector2i(si, ai - 1), a, d2, ai, ai], [Vector2i(si, ai + 1), b2, c2, ai + 1, ai + 1]]:
				if hole.has(e[0]):
					var e0: Vector3 = e[1]
					var e1: Vector3 = e[2]
					var o0: Vector3 = outward.call(e[3]) * SHELL
					var o1: Vector3 = outward.call(e[4]) * SHELL
					quad_out(_s("rib"), e0, e1, e1 + o1, e0 + o0, core)



## Is this room's roof whole (the new look)? Never the first room's, or a pit's: one fire bowl leaves a boss in the dark.
func sealed() -> bool:
	var i := int(_group.substr(1))
	return i != g.start and g.spaces[i].kind != "pit" and hash([_group, g.rng.seed, "sealed"]) % 1000 < int(shut * 1000.0)


## What shows through a hole in a vault: the floors of the ruin over it, drawn by the way you look.
func sky_mat() -> ShaderMaterial:
	if mine or works:
		return RuinMine.sky_mat(self) if mine else RuinWorks.sky_mat(self)
	if not _mats.has("sky"):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/world/ruin_sky.gdshader")
		m.set_shader_parameter("tone", Vector3(0.6, 0.64, 0.52) if _biome() != "grotto" else Vector3(0.42, 0.72, 0.56))
		m.set_shader_parameter("day", daylight)
		m.set_shader_parameter("stone", load("res://assets/textures/ruin/wall_Ashlar.png"))
		m.set_shader_parameter("noise", load("res://assets/textures/geode/split.png"))
		_mats["sky"] = m
	return _mats["sky"]


## A great window's material (RuinHeights.window): cold light falling into the hall beyond, or fire at its far end.
func far_mat(fire: bool) -> ShaderMaterial:
	var key := "far_fire" if fire else "far"
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/world/far_hall.gdshader")
		m.set_shader_parameter("stone", load("res://assets/textures/ruin/wall_Ashlar.png"))
		m.set_shader_parameter("haze", RuinLook.FAR["fire" if fire else _biome()])
		m.set_shader_parameter("fire", 1.0 if fire else 0.0)
		_mats[key] = m
	return _mats[key]


var _void_bands := []        # [centre, across, half width]: chasm drops (no rubble falls there)


func _broken_ceiling(top: Vector3, floor_y: float, r: float) -> void:
	# beyond the hole: darkness (the old look has no sky or daylight anywhere; the new one's holes are RuinHeights); the broken edge
	# of the vault catches the brazier and torch light, so the hole still reads
	var sky := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(r * 7.0, r * 7.0)
	pm.flip_faces = true                         # seen from below
	sky.mesh = pm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.012, 0.011, 0.016)
	sm.disable_fog = true
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sky.material_override = sm
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roof.add_child(sky)
	sky.global_position = top + Vector3.UP * 4.0
	# what fell: a couple of toppled drums and a capital lying on its side (not over a chasm:
	# it would hang in the void, or block the bridge)
	var at := Vector3(top.x, floor_y, top.z)
	for z in _void_bands:
		if absf((at - z[0]).dot(z[1])) < z[2] + r + 1.5:
			return
	caved_spots.append([Vector2(at.x, at.z), r, floor_y])
	_later.append(_ceiling_debris.bind(at, r))


## What fell through a caved-in vault (put down once the room's structure is in).
func _ceiling_debris(at: Vector3, r: float) -> void:
	_fallen_now(at + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * r * 0.5)
	if rng.randf() < 0.6:
		var yaw := rng.randf() * TAU
		var spot := at + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * maxf(r * 0.6, 1.0)
		if _spot(spot, 0.9):
			_cluster += 1
			_debris("pier_capital", Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5), spot + Vector3.UP * 0.7))
			_claim(spot, 0.9)
	# and in the more ruined rooms, a mound of the vault's own stones under the hole
	if _ruin >= 2:
		for tries in 4:
			var mp := at + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * r * 0.4
			if _spot(mp, 1.5):
				_cluster += 1
				var put := func(piece: String, xf: Transform3D, _grp: String, _tex: String) -> void:
					_debris(piece, xf)
				_rubble_mound(put, mp, _ruin, _group, String(_room.wall))
				_claim(mp, 1.5)
				break


# ---------------- spaces ----------------

func _nave(s: Dictionary) -> void:
	if not s.doors.any(func(d): return d.get("upper", false)):
		s.mezz = 0                 # (no doorway at the top: a stair should lead somewhere, so a dais instead)
	var y: float = s.center.y
	var c: Vector3 = s.center
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -s.angle)       # along the nave
	var ac := ax.cross(Vector3.UP)                               # across
	var L: float = s.length
	var W: float = s.width
	var spring: float = s.height * 0.62 + (0.7 if heights else 0.0)       # where the vault starts
	_floor_poly(s.poly, y)
	# shallow alcoves in the outer walls, in bays without a doorway: set into the wall (the
	# wall is cut away behind each panel, its face flush with the wall)
	var bay0: float = s.bay
	var nb0 := int(floor((L - 2.0) / bay0))
	var alcoves := []
	s.insets = []
	if spring >= 6.0:
		for side: float in [-1.0, 1.0]:
			for k in nb0:
				if rng.randf() > 0.35:
					continue
				var p := c + ax * (-nb0 * bay0 * 0.5 + (k + 0.5) * bay0) + ac * side * (W * 0.5)
				if _near_door(s, Vector2(p.x, p.z), RuinGraph.DOOR_W + 2.2):
					continue
				if int(s.get("mezz", 0)) != 0 and (p - c).dot(ax * float(s.mezz)) > L * 0.5 - RuinGraph.NAVE_MEZZ_D - 2.2:
					continue                                   # (the mezzanine would cut across it)
				alcoves.append([p, -ac * side, rng.randf() < 0.6])
				if not (mine or works):
					s.insets.append([Vector2(p.x, p.z), 2.1, Vector2(ax.x, ax.z), 6.0])
	_walls(s, [[0.0, 0.0], [DOOR_H, 0.0], [RuinGraph.TIER_H + DOOR_H, 0.0], [spring, 0.0]])     # (the middle band: doorways on a mezzanine)
	for al in alcoves:
		var p: Vector3 = al[0]
		var inward: Vector3 = al[1]
		var b := Basis(Vector3.UP.cross(inward), Vector3.UP, inward)
		_kit("wall_alcove" if al[2] else "wall_alcove_triple", Transform3D(b, p - inward * 0.3))
		if al[2]:
			_torch(p - inward * 0.3, inward, 1.1)          # a light set in the niche, above its sill
	# two arcades of clustered piers carrying the kit's moulded arches (one bay = 4.2 m,
	# the arch's own span, so nothing is stretched)
	var bay: float = s.bay
	var nb := int(floor((L - 2.0) / bay))
	var pier_top := RuinHeights.pier_top(spring) if heights else spring - ARCH_H       # the arch above reaches the springing
	var off: float = W * 0.5 - s.aisle
	var arch_basis := Basis(ax, Vector3.UP, ax.cross(Vector3.UP))
	for e: float in [-1.0, 1.0]:                                # (a mezzanine and its stair, or the dais)
		_keep.get_or_add(_group, []).append([c + ax * e * (L * 0.5 - 6.0), ax, 6.0, W * 0.5])
	# collapses: the more ruined the room, the more bays where a pier has come down and taken
	# its arches with it; mostly on both arcades at once (the vault fell across the nave),
	# sometimes on one. What fell lies heaped against the stump (a way up onto it) and
	# strewn across the floor; the arches either side of the gap are the worse for it.
	var fallen_at := {}            # Vector2i(side, k) -> true
	var n_fall: int = [0, 1 if _wear.randf() < 0.3 else 0, _wear.randi_range(1, 2), _wear.randi_range(2, 3)][_ruin]
	var mid_k := []                # piers well clear of the ends (a mezzanine and its stair may be built there)
	for k in range(1, nb):
		if absf(-nb * bay * 0.5 + k * bay) <= L * 0.5 - 12.0 and (not heights or RuinHeights.has_pier(k, nb)):
			mid_k.append(k)
	for i in n_fall:
		if mid_k.is_empty():
			break
		var k: int = mid_k[_wear.randi() % mid_k.size()]
		var both := _wear.randf() < 0.6
		var one := -1 if _wear.randf() < 0.5 else 1
		for sd: int in [-1, 1]:
			if both or sd == one:
				fallen_at[Vector2i(sd, k)] = true
	var standing := {}             # Vector2i(side, k) -> does its pier still stand (nothing where a doorway kept it away)
	for side: float in [-1.0, 1.0]:
		var row := []
		for k in nb + 1:
			var p := c + ax * (-nb * bay * 0.5 + k * bay) + ac * side * off
			if heights and not RuinHeights.has_pier(k, nb):
				# (one stands in for a neighbour that a doorway keeps away)
				var near := [k - 1, k + 1].any(func(j: int) -> bool: return not _clear(p + ax * (j - k) * bay, -0.3))
				if not near:
					row.append([p, true])
					continue
			if not _clear(p, 0.7 if not heights else -0.3):
				row.append([p, true])          # no pier here: the arches either side go too
				continue
			if fallen_at.has(Vector2i(int(side), k)):
				_collapsed_pier(p, -ac * side, ax, -float(s.angle))
				row.append([p, true, true])
				continue
			var broken := rng.randf() < 0.12
			_pillar("pier", p, pier_top, broken, -float(s.angle))   # square capitals line up with the arches
			if broken:
				_fallen(p + ac * side * -1.6)
			elif k % 2 == 1 and k < nb and pier_top > TORCH_H + 0.6:   # not the end piers: the end wall has its own pair
				_torch(p - ac * side * 0.62, -ac * side)       # matching pairs: the same piers on both arcades
			row.append([p, broken])
		if heights:
			for k in row.size():
				if not row[k][1] or row[k].size() > 2:
					standing[Vector2i(int(side), k)] = not row[k][1]
			continue
		for k in row.size() - 1:
			if not (row[k][1] or row[k + 1][1]):
				var mid: Vector3 = (row[k][0] + row[k + 1][0]) * 0.5
				# next to a fallen pier, an arch is badly broken itself
				if (k >= 1 and row[k - 1].size() > 2) or (k + 2 < row.size() and row[k + 2].size() > 2):
					_force_stage = 2 + _wear.randi() % 2
				_kit("arch_arcade", Transform3D(arch_basis, mid + Vector3.UP * pier_top))
	if heights:
		RuinHeights.nave_window(self, s, spring)
		if mine:
			RuinMine.nave(self, s, spring, standing)
		else:
			RuinHeights.nave(self, s, spring, standing)
	else:
		_barrel_vault(c, ax, ac, L, W, spring, bay, y)
	# a mezzanine one level up across one end (half the naves, chosen with the floor plan:
	# doorways at the top of its stair, RuinGraph._nave_door), or else the kit's dais (the old
	# altar step): something to climb, mantle and fight round
	if int(s.get("mezz", 0)) != 0:
		_terrace(c, ax * float(s.mezz), L * 0.5 - RuinGraph.NAVE_MEZZ_D, L * 0.5, W, RuinGraph.TIER_H, [[0.0, 3.6]])
		return
	for e: float in [1.0, -1.0]:
		var dais_c := c + ax * e * (L * 0.5 - 2.0)
		if not _clear(dais_c, 2.2) or _occupied(dais_c, 2.0):
			continue
		_claim(dais_c, 2.2)
		var to_mid := -ax * e
		_kit("dais", Transform3D(Basis(Vector3.UP.cross(to_mid), Vector3.UP, to_mid), dais_c))   # front step faces down the nave
		chest_spots[_group] = dais_c + Vector3.UP * 0.8          # (the middle of its top)
		for sd: float in [-1.0, 1.0]:                       # a pair on the end wall, flanking the dais
			_torch(c + ax * e * L * 0.5 + ac * sd * 2.4, to_mid)
		break


## A pointed barrel vault over a long room (c at the floor centre, spring above it): one
## section per bay, ribs at the bay lines with a carved boss at each rib's crown, gables
## over the end walls; a bay or two has caved in.
func _barrel_vault(c: Vector3, ax: Vector3, ac: Vector3, L: float, W: float, spring: float, bay: float, y: float) -> void:
	_vault_hang(c, ax, L, W, spring, bay)
	var n_arc := 18
	var sections := int(ceil(L / bay))
	var broken_bays := {}
	for k in rng.randi_range(1, 2):
		broken_bays[rng.randi_range(1, sections - 2)] = true
	var rise_k := 0.62
	var crown := arch_pt(0.5, W, rise_k).y
	_broken_by_vault[Vector3i(c.round())] = broken_bays
	for b in sections:
		var x0 := -L * 0.5 + b * (L / sections)
		var x1 := -L * 0.5 + (b + 1) * (L / sections)
		if broken_bays.has(b):
			var mid := c + ax * (x0 + x1) * 0.5
			_broken_ceiling(mid + Vector3.UP * (spring + crown), y, minf(W * 0.28, 3.2))
			_caved_bay(c, ax, ac, x0, x1, W, spring, rise_k, n_arc)
		var st := _s("pane" if broken_bays.has(b) else "ceil")       # (over a hole: nothing you see, and no way out)
		for i in n_arc:
			var p0 := arch_pt(float(i) / n_arc, W, rise_k)
			var p1 := arch_pt(float(i + 1) / n_arc, W, rise_k)
			var a0 := c + ac * p0.x + Vector3.UP * (spring + p0.y)
			var a1 := c + ac * p1.x + Vector3.UP * (spring + p1.y)
			quad(st, a0 + ax * x0, a1 + ax * x0, a1 + ax * x1, a0 + ax * x1)
	for b in sections + 1:
		var x := -L * 0.5 + b * (L / sections)
		var foot_l := c + ax * x - ac * W * 0.5 + Vector3.UP * spring
		var foot_r := c + ax * x + ac * W * 0.5 + Vector3.UP * spring
		arch_band(_s("rib"), foot_l, foot_r, 0.45, -0.32, rise_k, n_arc)
		if b > 0 and b < sections:
			_kit("vault_boss", Transform3D(Basis(), c + ax * x + Vector3.UP * (spring + crown - 0.05)), "none")
	for e: float in [-1.0, 1.0]:                                 # gable ends above the end walls
		var base := c + ax * e * L * 0.5 + Vector3.UP * spring
		for i in n_arc:
			var p0 := arch_pt(float(i) / n_arc, W, rise_k)
			var p1 := arch_pt(float(i + 1) / n_arc, W, rise_k)
			tri_toward(_s("wall"), base, base + ac * p0.x + Vector3.UP * p0.y, base + ac * p1.x + Vector3.UP * p1.y, c + Vector3.UP * spring)


# ---------------- great hall ----------------

## A split-level great hall: a lower floor, a terrace one level (3 m) up across the far end
## faced by the kit's terrace wall and edged with balustrades, reached by a grand stair (one
## wide flight, or a pair); great compound piers carrying great arches down both sides on
## whichever level they stand; tall lancet windows glowing with cold daylight in the outer
## walls; the same vault as a nave.
func _great(s: Dictionary) -> void:
	var y: float = s.center.y
	var c: Vector3 = s.center
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -s.angle)
	var ac := ax.cross(Vector3.UP)
	var L: float = s.length
	var W: float = s.width
	var hl := L * 0.5
	var hw := W * 0.5
	var th: float = s.tier_h
	var split: float = hl - float(s.tier_depth)
	var spring: float = s.height * 0.62
	var bay: float = s.bay
	var nb := int(floor((L - 2.0) / bay))
	var off: float = hw - float(s.aisle)
	var at := func(u: float, v: float, h: float = 0.0) -> Vector3:
		return c + ax * u + ac * v + Vector3.UP * h
	var floor_at := func(u: float) -> float:
		return th if u > split else 0.0
	# the lower floor (the terrace builds its own top)
	var lo_poly := PackedVector2Array()
	for q in [[-hl, -hw], [split, -hw], [split, hw], [-hl, hw]]:
		var w: Vector3 = at.call(q[0], q[1])
		lo_poly.append(Vector2(w.x, w.z))
	if Geometry2D.is_polygon_clockwise(lo_poly):
		lo_poly.reverse()
	_floor_poly(lo_poly, y)
	_walls(s, [[0.0, 0.0], [DOOR_H, 0.0], [th + DOOR_H, 0.0], [spring, 0.0]])
	# side galleries at the terrace's height, running back from it along each side wall that
	# has no doorway on the lower floor (a doorway's arch would cut through the gallery)
	var gal_sides := []
	for side: float in [-1.0, 1.0]:
		var blocked := false
		for d in s.doors:
			if not d.get("upper", false) and Vector3(d.normal).dot(ac * side) > 0.9:
				blocked = true
		if not blocked:
			gal_sides.append(side)
	var flights := []                      # [centre v, width]
	if String(s.stairs) == "twin":
		flights = [[-off + 3.6, 3.6], [off - 3.6, 3.6]]
	else:
		flights = [[0.0, 6.0]]
	_terrace(c, ax, split, hl, W, th, flights, gal_sides, true, s)
	for side: float in gal_sides:
		# (as ruined as the hall) a deck has fallen from the middle of a gallery: a running
		# jump across the gap to the rest of it
		var n_g := int(floor(absf(-hl + 1.0 - split) / 4.2))
		var gone := -1
		if n_g >= 3 and _wear.randf() < [0.0, 0.0, 0.35, 0.6][_ruin]:
			gone = _wear.randi_range(1, n_g - 2)
		_gallery(c, ax, side, hw, split, -hl + 1.0, th, gone)
	# great piers down both sides, standing on whichever level they're on, carrying great
	# arches whose crowns reach the vault's springing
	var pier_top := spring - 4.91 - 1.3                 # (the great arch rises 4.91 m off a 1.3 m capital)
	var arch_basis := Basis(ax, Vector3.UP, ax.cross(Vector3.UP))
	# collapses: the more ruined the hall, the likelier a great pier has come down, taking the
	# great arches either side with it: a broken stump on its base, its drums lying in a line
	# across the hall the way it fell. Only on the lower floor, well clear of the terrace.
	var fallen_at := {}
	var n_fall: int = [0, 1 if _wear.randf() < 0.25 else 0, 1 if _wear.randf() < 0.75 else 0, _wear.randi_range(1, 2)][_ruin]
	var cand := []
	for side: float in [-1.0, 1.0]:
		for k in range(1, nb):
			var u := -nb * bay * 0.5 + k * bay
			if u < split - 4.0 and u > -hl + 3.0:
				cand.append(Vector2i(int(side), k))
	for i in n_fall:
		if cand.is_empty():
			break
		fallen_at[cand.pop_at(_wear.randi() % cand.size())] = true
	for side: float in [-1.0, 1.0]:
		var row := []
		for k in nb + 1:
			var u := -nb * bay * 0.5 + k * bay
			var fl: float = th if u > split + 0.5 else 0.0          # a pier on the terrace's edge rises from the lower floor
			var p: Vector3 = at.call(u, side * off, fl)
			if not _clear(p, 1.4):
				row.append([p, true])
				continue
			if fallen_at.has(Vector2i(int(side), k)):
				_fallen_great_pier(p, -ac * side, ax)
				row.append([p, true])
				continue
			_great_pier(p, y + pier_top)
			if k > 0 and k < nb:                    # every inner pier (only every other one left the hall far too dark)
				_torch(p - ac * side * 1.25, -ac * side)
			row.append([p, false])
		for k in row.size() - 1:
			if not (row[k][1] or row[k + 1][1]):
				var mid: Vector3 = (row[k][0] + row[k + 1][0]) * 0.5
				_kit("great_arch", Transform3D(arch_basis, Vector3(mid.x, y + pier_top + 1.3, mid.z)), "none")
	# tall lancet windows in the outer walls, between the piers, where there's no doorway
	for side: float in [-1.0, 1.0]:
		for k in nb:
			var u := -nb * bay * 0.5 + (k + 0.5) * bay
			var fl: float = floor_at.call(u)
			var wp: Vector3 = at.call(u, side * hw, fl + 3.2)
			if _near_door(s, Vector2(wp.x, wp.z), RuinGraph.DOOR_W + 2.4) or wp.y + 7.4 > y + spring:
				continue
			var inward := -ac * side
			_kit("window_tall", Transform3D(Basis(Vector3.UP.cross(inward), Vector3.UP, inward), wp + inward * 0.05), "none")
	if heights:
		var ribs_at := []
		for k in range(1, nb):
			ribs_at.append(-nb * bay * 0.5 + k * bay)
		RuinHeights.hall(self, s, spring, ribs_at, [])
		RuinHeights.hall_windows(self, s, spring)
		return
	_barrel_vault(c, ax, ac, L, W, spring, bay * 0.5, y)
	_hang_pending[-1].append(true)             # its vault braziers burn big: the hall's middle was black


## A raised level across one end of a long room: `fa` points toward the raised end, the
## terrace runs from `split` to `far` along it (distances from c), `th` up. Its face is the
## kit's retaining wall; balustrades line its edge, open where each stair arrives and where
## a side gallery joins (gal_sides: -1 / 1). flights: [[centre across, width], ...].
func _terrace(c: Vector3, fa: Vector3, split: float, far: float, W: float, th: float, flights: Array, gal_sides: Array = [], breaks: bool = false, hall: Dictionary = {}) -> void:
	var fv := fa.cross(Vector3.UP)
	var hw := W * 0.5
	var at := func(u: float, v: float, h: float = 0.0) -> Vector3:
		return c + fa * u + fv * v + Vector3.UP * h
	var n_tw := int(ceil(W / 4.2))
	var steps := int(round(th / RuinGraph.STEP_RISE))
	var run := steps * RuinGraph.STEP_RUN
	# (a great hall's terrace, as ruined as the hall) a stretch of its edge has broken away:
	# one length of the retaining wall gone, the terrace's floor bitten back behind it, its
	# stone lying below. Never near a stair, a gallery or a doorway.
	var notch := -1
	var nv := 0.0
	var back := []                                        # [u, v] along the bite's back edge
	if breaks and _wear.randf() < [0.0, 0.0, 0.35, 0.6][_ruin]:
		var ok := []
		for k in n_tw:
			var v := -n_tw * 4.2 * 0.5 + (k + 0.5) * 4.2
			if absf(v) + 2.1 > hw - 3.0:
				continue
			var near := false
			for f in flights:
				if absf(v - float(f[0])) < float(f[1]) * 0.5 + 2.1 + 1.5:
					near = true
			if near or not _clear(at.call(split + 1.0, v, th), 2.4) or not _clear(at.call(split - 2.0, v), 2.4):
				continue
			ok.append(k)
		if not ok.is_empty():
			notch = ok[_wear.randi() % ok.size()]
			nv = -n_tw * 4.2 * 0.5 + (notch + 0.5) * 4.2
			hall["bite"] = nv
			for i in 5:
				back.append([split + _wear.randf_range(1.1, 2.0), nv + 2.1 - i * 1.05])
	var poly := PackedVector2Array()
	var outline := [[split, -hw], [far, -hw], [far, hw], [split, hw]]
	if notch >= 0:
		outline.append([split, nv + 2.1])
		outline.append_array(back)
		outline.append([split, nv - 2.1])
	for q in outline:
		var w: Vector3 = at.call(q[0], q[1])
		poly.append(Vector2(w.x, w.z))
	if Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	_floor_poly(poly, c.y + th)
	if notch >= 0:
		# the lower floor runs on into the bite, and its broken faces drop to it
		var deep := 2.3
		var lo := PackedVector2Array()
		for q in [[split, nv - 2.1], [split + deep, nv - 2.1], [split + deep, nv + 2.1], [split, nv + 2.1]]:
			var w: Vector3 = at.call(q[0], q[1])
			lo.append(Vector2(w.x, w.z))
		if Geometry2D.is_polygon_clockwise(lo):
			lo.reverse()
		_floor_poly(lo, c.y)
		var edge := [[split, nv + 2.1]] + back + [[split, nv - 2.1]]
		var core: Vector3 = at.call(split + 4.0, nv, th * 0.5)
		for i in edge.size() - 1:
			var a: Vector3 = at.call(edge[i][0], edge[i][1])
			var b: Vector3 = at.call(edge[i + 1][0], edge[i + 1][1])
			quad_out(_s("wall"), a, b, b + Vector3.UP * th, a + Vector3.UP * th, core)
		_later.append(_notch_debris.bind(at.call(split - 1.9, nv), -fa, fv))
		review_spots.append(["terrace_bite", at.call(split - 9.0, nv + 3.0, 4.0), at.call(split + 0.5, nv, 1.5)])
	# no fallen stone on the terrace or against its wall (only a route's heap goes there)
	_keep.get_or_add(_group, []).append([at.call((split + far) * 0.5 - 0.15, 0.0), fa, (far - split) * 0.5 + 0.15, hw])
	var face := -fa
	var tb := Basis(Vector3.UP.cross(face).normalized(), Vector3.UP, face)
	for k in n_tw:
		if k != notch:
			# (a little low: its top was level with the terrace floor and the two flickered)
			_kit("terrace_wall", Transform3D(tb, at.call(split, -n_tw * 4.2 * 0.5 + (k + 0.5) * 4.2, -0.03)))
	# the chest: up the stair nearest the middle, then CHEST_CLEAR on across the terrace
	if not flights.is_empty():
		var fc: Array = flights[0]
		for f in flights:
			if absf(float(f[0])) < absf(float(fc[0])):
				fc = f
		var u := split + CHEST_CLEAR + CHEST_HALF
		if u <= far - 0.8:                      # (a shallow mezzanine has no room for it: no rule there)
			chest_spots[_group] = at.call(u, float(fc[0]), th)
			if heights:
				hearths.append([at.call(u, float(fc[0]), th), at.call(u, float(fc[0]) - 2.2, th), at.call(u, float(fc[0]) + 2.2, th), _group])
	for f in flights:
		# (a great hall's stair, as ruined as the hall) a few steps gone from the middle of a
		# flight: a short jump up from the stone below the gap to the stone above it, and low
		# enough at both faces to mantle out if you drop in
		var gap := Vector2i(-1, -1)
		if breaks and steps >= 11 and _wear.randf() < [0.0, 0.1, 0.35, 0.6][_ruin]:
			var k1 := _wear.randi_range(6, mini(8, steps - 3))
			gap = Vector2i(k1 - _wear.randi_range(3, 4), k1)
			stair_gaps.get_or_add(_group, []).append(float(f[0]))
			var gm: Vector3 = at.call(split - run + (gap.x + gap.y) * 0.5 * RuinGraph.STEP_RUN, f[0])
			review_spots.append(["broken_stair", gm + fv * (float(f[1]) * 0.5 + 5.0) - fa * 3.0 + Vector3.UP * 3.0, gm + Vector3.UP * 1.0])
		_straight_flight(at.call(split - run, f[0]), fa, fv, f[1], steps, true, gap)
		var mid: Vector3 = at.call(split - run * 0.5, f[0])
		nospawn.append([Vector2(mid.x, mid.z), maxf(run, f[1]) * 0.6])
		_keep.get_or_add(_group, []).append([mid, fa, run * 0.5 + 0.6, float(f[1]) * 0.5 + 0.4])    # (no fallen stone on the stair)
		for sd: float in ([] if heights else [-1.0, 1.0]):         # torches flanking the stair foot (the new look's stand on its posts)
			_torch(at.call(split, f[0] + sd * (f[1] * 0.5 + 0.9)), -fa, 2.0)
	var n_bal := int(floor(W / 2.0))
	var gaps := []
	var far_ok := []          # slots well clear of the stairs and galleries: where a heap may climb
	for k in n_bal:
		var v := -n_bal * 2.0 * 0.5 + (k + 0.5) * 2.0
		var gap := false
		var near := false
		for f in flights:
			if absf(v - f[0]) < f[1] * 0.5 + 0.9:
				gap = true
			if absf(v - f[0]) < f[1] * 0.5 + 3.5:
				near = true
		for sd: float in gal_sides:
			if v * sd > hw - 2.6:
				gap = true
			if v * sd > hw - 5.0:
				near = true
		if absf(v) > hw - 2.5:
			near = true
		if notch >= 0 and absf(v - nv) < 5.5:
			near = true
		gaps.append(gap)
		if not gap and not near:
			far_ok.append(k)
	# now and then the balustrade has fallen from the terrace's edge and lies heaped at the
	# foot of the wall: a way up without the stair
	var route := -1
	var free_ok := []
	for k in far_ok:
		var v_k: float = -n_bal * 2.0 * 0.5 + (k + 0.5) * 2.0
		var ok := true
		for o: float in [1.5, 2.5, 3.5]:
			if not _spot(at.call(split - o, v_k), 0.8):
				ok = false
		if ok:
			free_ok.append(k)
	if not free_ok.is_empty() and _wear.randf() < ROUTE_CHANCE[_ruin]:
		route = free_ok[_wear.randi() % free_ok.size()]
		var v_r := -n_bal * 2.0 * 0.5 + (route + 0.5) * 2.0
		rubble_routes.append([at.call(split, v_r), -fa, th, _group, String(_room.wall)])
		for o: float in [1.2, 2.2, 3.2, 4.2]:
			_claim(at.call(split - o, v_r), 1.0)
	for k in n_bal:
		var v := -n_bal * 2.0 * 0.5 + (k + 0.5) * 2.0
		if k == route or gaps[k]:
			continue
		if notch >= 0 and absf(v - nv) < 3.0:
			continue                                   # (gone with the edge)
		if breaks and k in far_ok and _wear.randf() < [0.0, 0.05, 0.15, 0.3][_ruin]:
			_later.append(_fallen_balustrade.bind(at.call(split - _wear.randf_range(0.9, 1.6), v), fv))
			continue                                   # fallen from the edge: a real drop here
		if (route >= 0 and absi(k - route) == 1) or (notch >= 0 and absf(v - nv) < 5.0):
			_force_stage = 3                       # what's left either side of the fall
		var rail := Transform3D(Basis(fv, Vector3.UP, -fa), at.call(split + 0.35, v, th))
		if not hall.is_empty() and _hang_gate(hall, rail):
			continue
		_kit("balustrade", rail)
	nospawn.append([Vector2(at.call(split + 0.6, 0).x, at.call(split + 0.6, 0).z), 0.0])


## What fell when a stretch of a terrace's edge broke away: a mound of its stone in front of
## the bite, blocks strewn about, a length of balustrade lying broken.
func _notch_debris(foot: Vector3, out: Vector3, across: Vector3) -> void:
	_cluster += 1
	var put := func(piece: String, xf: Transform3D, _grp: String, _tex: String) -> void:
		_debris(piece, xf)
	for tries in 4:
		var mp := foot + across * _wear.randf_range(-1.2, 1.2) + out * _wear.randf_range(0.2, 1.0)
		if _spot(mp, 1.5):
			_rubble_mound(put, mp, _ruin, _group, String(_room.wall))
			_claim(mp, 1.5)
			break
	_cluster += 1
	for i in 5:
		var q := foot + across * _wear.randf_range(-2.8, 2.8) + out * _wear.randf_range(-0.6, 2.4)
		var pc: String = ["rubble_block_a", "rubble_block_b", "rubble_block_c", "rubble_slab"][_wear.randi() % 4]
		if not _spot(q, _foot(pc)):
			continue
		var tl := _wear.randf_range(-0.2, 0.2)
		_debris(pc, Transform3D(Basis(Vector3.UP, _wear.randf() * TAU) * Basis(Vector3.RIGHT, tl), q + Vector3.DOWN * _sink(pc, tl)))
		_claim(q, _foot(pc))
	_fallen_balustrade(foot + across * _wear.randf_range(-2.0, 2.0) + out * _wear.randf_range(0.8, 2.0), across)


## A length of balustrade fallen from an edge, lying on its face on the floor.
func _fallen_balustrade(at: Vector3, along: Vector3) -> void:
	if not _spot(at, 1.1):
		return
	_cluster += 1
	var lay := Basis(Vector3.UP, atan2(-along.z, along.x) + _wear.randf_range(-0.4, 0.4)) * Basis(Vector3.RIGHT, PI * 0.5)
	_force_stage = 3
	_debris("balustrade", Transform3D(lay, at + Vector3.UP * (0.18 - _wear.randf_range(0.02, 0.1))))
	_claim(at, 1.1)


## A gallery along a side wall at height th, from u0 back to u1 (along fa from c): the kit's
## gallery decks on stepped brackets, a balustrade along the open edge and across the end.
func _gallery(c: Vector3, fa: Vector3, side: float, hw: float, u0: float, u1: float, th: float, gone: int = -1) -> void:
	var fv := fa.cross(Vector3.UP)
	var inward := -fv * side
	var b := Basis(Vector3.UP.cross(inward).normalized(), Vector3.UP, inward)
	var dirn := signf(u1 - u0)
	var n := int(floor(absf(u1 - u0) / 4.2))
	var u := u0
	for k in n:
		var um := u0 + dirn * (k + 0.5) * 4.2
		var top := c + fa * um + fv * side * hw + Vector3.UP * th
		if k == gone:
			_later.append(_gallery_debris.bind(c + fa * um + fv * side * hw + inward * 2.0, fa))
			review_spots.append(["gallery_gap", c + fa * (um - 7.0) + fv * side * hw + inward * 8.0 + Vector3.UP * 2.0, top + inward * 1.0])
			u = u0 + dirn * (k + 1) * 4.2
			continue
		_kit("gallery_deck", Transform3D(b, top + inward * 1.2))
		_kit("gallery_bracket", Transform3D(b, top + Vector3.DOWN * 0.35), "none")
		for e: float in [-1.05, 1.05]:
			_kit("balustrade", Transform3D(Basis(fa, Vector3.UP, fa.cross(Vector3.UP)), top + inward * 2.25 + fa * e))
		u = u0 + dirn * (k + 1) * 4.2
	var end := c + fa * u + fv * side * hw + Vector3.UP * th
	_kit("balustrade", Transform3D(Basis(fv, Vector3.UP, -fa), end + inward * 1.2 - fa * dirn * 0.2))
	if n > 0:
		_torch(c + fa * (u0 + u) * 0.5 + fv * side * hw, inward, th + TORCH_H)   # a light along the gallery


## A length of railing where you'd jump to a hanging platform: left out, and put back if none gets hung
## (RuinSandstone.hang_shared).
func _hang_gate(s: Dictionary, rail: Transform3D) -> bool:
	if String(theme.get("id", "")) != "sandstone" or not RuinSandstone.hang_gate(self, s, rail.origin):
		return false
	s.get_or_add("hang_rail", []).append(rail)
	return true


## What came down with a gallery's deck: the deck broken in two below it, and stones.
func _gallery_debris(at: Vector3, along: Vector3) -> void:
	_cluster += 1
	for i in 4:
		var q := at + along * _wear.randf_range(-1.8, 1.8) + along.cross(Vector3.UP) * _wear.randf_range(-0.6, 0.6)
		var pc: String = ["rubble_slab", "rubble_slab", "rubble_block_a", "rubble_block_c"][i]
		if not _spot(q, _foot(pc)):
			continue
		var tl := _wear.randf_range(-0.25, 0.25)
		_debris(pc, Transform3D(Basis(Vector3.UP, _wear.randf() * TAU) * Basis(Vector3.RIGHT, tl), q + Vector3.DOWN * _sink(pc, tl)))
		_claim(q, _foot(pc))


# ---------------- chasm bridge hall ----------------

## A grand hall split across its middle by a chasm dropping into the void: a bridge of two
## spans on a pier rising from the deep (sometimes one span has fallen), galleries on
## brackets along both side walls (the way round), balustrades along every edge, a vault
## overhead.
func _chasm(s: Dictionary) -> void:
	var y: float = s.center.y
	var c: Vector3 = s.center
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -s.angle)
	var ac := ax.cross(Vector3.UP)
	var L: float = s.length
	var W: float = s.width
	var hl := L * 0.5
	var hw := W * 0.5
	var gh: float = float(s.gap) * 0.5
	var spring: float = s.height * 0.62
	var D := 28.0                                            # how far the chasm's sides go down
	var at := func(u: float, v: float, h: float = 0.0) -> Vector3:
		return c + ax * u + ac * v + Vector3.UP * h
	for half: float in [-1.0, 1.0]:                          # the two floors either side
		var poly := PackedVector2Array()
		for q in [[half * gh, -hw], [half * hl, -hw], [half * hl, hw], [half * gh, hw]]:
			var w: Vector3 = at.call(q[0], q[1])
			poly.append(Vector2(w.x, w.z))
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		_floor_poly(poly, y)
	_walls(s, [[0.0, 0.0], [DOOR_H, 0.0], [spring, 0.0]])
	# the chasm's sides, falling away into the dark
	if mine:
		for half: float in [-1.0, 1.0]:
			RuinMine.cliff(self, at.call(half * gh, -hw), at.call(half * gh, hw), at.call(half * gh, hw, -D), at.call(half * gh, -hw, -D), -ax * half)
			RuinMine.cliff(self, at.call(-gh, half * hw), at.call(gh, half * hw), at.call(gh, half * hw, -D), at.call(-gh, half * hw, -D), -ac * half)
		RuinMine.blades(self, c, ax, ac, gh, hw)
	for half: float in ([] if mine else [-1.0, 1.0]):
		quad_out(_s("wall"), at.call(half * gh, -hw), at.call(half * gh, hw), at.call(half * gh, hw, -D), at.call(half * gh, -hw, -D), at.call(half * (gh + 5.0), 0, -D * 0.5))
	for sd: float in ([] if mine else [-1.0, 1.0]):
		quad_out(_s("wall"), at.call(-gh, sd * hw), at.call(gh, sd * hw), at.call(gh, sd * hw, -D), at.call(-gh, sd * hw, -D), at.call(0, sd * (hw + 5.0), -D * 0.5))
	# the bridge: 4 m spans from lip to lip, each joint on a pier from the deep. The spans
	# meeting either side are always whole; in a broken bridge some middle spans have
	# crumbled away (a single gap is a running jump, pier to pier; two side by side leave
	# a lone pier top to hop onto, or an air dash across). Never three in a row.
	var bb := Basis(ax, Vector3.UP, ax.cross(Vector3.UP))
	var n_sp := int(round(float(s.gap) / 4.0))
	var pitch: float = float(s.gap) / n_sp
	var gone := []
	gone.resize(n_sp)
	gone.fill(false)
	if bool(s.broken):
		for k in range(1, n_sp - 1):
			gone[k] = rng.randf() < 0.4
		var any := false
		for k in range(1, n_sp - 1):
			any = any or gone[k]
		if not any:
			gone[rng.randi_range(1, n_sp - 2)] = true
		for k in range(3, n_sp - 1):
			if gone[k] and gone[k - 1] and gone[k - 2]:
				gone[k - 1] = false
	s.bridge_gone = gone                                         # (tests walk it)
	var sx := (pitch + 0.08) / 6.0                              # the kit span is 6 m: fit the pitch (a hair over, no seam)
	for k in n_sp:
		if gone[k]:
			continue
		var mid: Vector3 = at.call(-gh + (k + 0.5) * pitch, 0)
		_kit("bridge_span", Transform3D(bb.scaled_local(Vector3(sx, 1, 1)), mid), "none")
		var deck := BoxShape3D.new()                             # (boxes: a stretched mesh collider is unreliable)
		deck.size = Vector3(pitch + 0.08, 0.5, 3.2)
		_bodies.append([deck, Transform3D(bb, mid + Vector3.DOWN * 0.25)])
		for sd: float in [-1.0, 1.0]:
			var par := BoxShape3D.new()
			par.size = Vector3(pitch + 0.08, 0.89, 0.4)
			_bodies.append([par, Transform3D(bb, mid + bb.z * sd * 1.4 + Vector3.UP * 0.445)])
		nospawn.append([Vector2(mid.x, mid.z), pitch * 0.6 + 1.0])
	for k in range(1, n_sp):
		_pillar("pier", at.call(-gh + k * pitch, 0, -D), D - 0.5, false, -float(s.angle))   # (height above its own base, deep in the chasm)
	# ledges along the side walls over the drop: a jump path across beside the bridge
	var ledges := _chasm_ledges(s, at, ac, gh, hw)
	# balustrades along both edges of the chasm, wall to wall, open at the bridge and where
	# a ledge path starts against a side wall
	for half: float in [-1.0, 1.0]:
		var n_b := int(floor((W - 0.6) / 2.0))
		for k in n_b:
			var v := -n_b * 1.0 + (k + 0.5) * 2.0
			if absf(v) < 2.5:
				continue
			if absf(v) > hw - 2.6 and ledges.has(signf(v)):
				continue
			var rail := Transform3D(Basis(ac, Vector3.UP, -ax * half), at.call(half * (gh + 0.35), v))
			if not _hang_gate(s, rail):
				_kit("balustrade", rail)
	# torches along the side walls, over both floors and above the drop
	for sd: float in [-1.0, 1.0]:
		for u: float in [-hl + 4.0, -gh - 3.0, -gh * 0.5, 0.0, gh * 0.5, gh + 3.0, hl - 4.0]:
			if not _near_door(s, Vector2(at.call(u, sd * hw).x, at.call(u, sd * hw).z), RuinGraph.DOOR_W):
				var on_ledge := false                              # (a ledge takes the torch's place)
				for l: Array in ledges.get(sd, []):
					on_ledge = on_ledge or absf(u - float(l[0])) < float(l[1]) * 0.5 + 0.6
				if not on_ledge:
					_torch(at.call(u, sd * hw), -ac * sd)
	_void_bands.append([c, ax, gh])
	if heights:
		var ribs_at := []
		var n := maxi(roundi(L / 8.0), 3)
		for k in range(1, n):
			ribs_at.append(L * (float(k) / n - 0.5))
		RuinHeights.hall(self, s, spring, ribs_at, [-gh * 0.55, 0.0, gh * 0.55])
		RuinHeights.hall_windows(self, s, spring)
		_void_bands.clear()
		return
	_barrel_vault(c, ax, ac, L, W, spring, 4.2, y)
	_void_bands.clear()
	# braziers hung low over the chasm: they light the bridge and the chasm's lips (the only
	# way across) while the drop stays black
	var apex_h := spring + arch_pt(0.5, W, 0.62).y
	for u: float in [-gh * 0.55, 0.0, gh * 0.55]:               # three along the long bridge
		braziers.append([at.call(u, 0, apex_h), apex_h - 8.0, _group])


const CHASM_PATH_CHANCE := 0.4                 # chasm halls with a ledge path along a side wall
const CHASM_PATH_BOTH := 0.1                   # ... of those, the rare one with a path on both walls
## The jumps a chasm ledge path is built from: [kind, weight, gap (m of air), rise (m up to
## the next ledge)]. Sized from tools/qa/ledge_path_test.gd's envelopes, leaving each jump
## out of reach of the simpler moves (but see kick):
##   hop       a running jump (a breather)
##   kick      a long way up: a running jump and a full mantle, or a kick off the side wall near the
##             top for a lower one (sized when the mantle reached 0.9 m; it is 2.1 since Dec 23 2026)
##   kickdash  too far and too high for a jump and a kick: jump, kick off the wall (it hands
##             your air dash back), air dash
##   dash      too far for a running jump (6 m): a dash jump, or a jump and an air dash
const CHASM_CLIMBS := [
	["kick", 2.0, Vector2(3.0, 4.2), Vector2(2.5, 2.8)],
	["kickdash", 1.5, Vector2(7.2, 8.0), Vector2(2.2, 2.4)],
	["hop", 0.8, Vector2(2.2, 3.2), Vector2(-0.4, 0.4)],
]
const CHASM_MIDDLE := ["dash", 0.0, Vector2(7.5, 9.0), Vector2(-0.4, 0.4)]
const CHASM_LEDGE_TOP := 5.0                    # highest a ledge top goes above the floor

## Some chasm halls get a ledge path along one side wall (rarely both): stone ledges on
## corbels or timber platforms over the drop, a 2.8 m piece or a 1.4 m half. It is hard from
## both ends: from each floor it climbs (wall kicks, kick and dash; at most one easy hop) to
## a high ledge, and the two high ledges are a dash apart in the middle, so whichever way you
## cross, you climb with the wall and dash over before dropping down the other side.
## Returns {side: [[u, width, height, kind], ...]} for the torches and balustrades.
func _chasm_ledges(s: Dictionary, at: Callable, ac: Vector3, gh: float, hw: float) -> Dictionary:
	var out := {}
	s.chasm_ledges = out                                      # (tests jump them)
	if rng.randf() >= CHASM_PATH_CHANCE and OS.get_environment("CHASM_PATH") == "":   # (CHASM_PATH=1: always, for looking at them)
		return out
	var sides := [-1.0 if rng.randf() < 0.5 else 1.0]
	if rng.randf() < CHASM_PATH_BOTH:
		sides = [-1.0, 1.0]
	for sd: float in sides:
		var style := "ledge_stone" if rng.randf() < 0.5 and not mine else "ledge_timber"
		var halves := []
		var mid := 0.0
		for attempt in 400:
			halves = [_climb_half(), _climb_half()]
			if halves[0].is_empty() or halves[1].is_empty():
				continue
			mid = 2.0 * gh - _half_len(halves[0]) - _half_len(halves[1])
			var dh: float = halves[1][-1][2] - halves[0][-1][2]
			if mid >= CHASM_MIDDLE[2].x and mid <= CHASM_MIDDLE[2].y and absf(dh) <= CHASM_MIDDLE[3].y:
				break
			halves = []
		if halves.is_empty():
			continue
		var list := []
		for e: int in 2:                                       # each half from its own floor's edge
			var dir := -1.0 if e == 0 else 1.0
			var u := 0.0
			for p: Array in halves[e]:
				var w: float = p[1]
				u += float(p[0]) + w * 0.5
				var piece := style + ("_half" if w < 2.0 else "")
				var bz: Vector3 = -ac * sd
				var uu := dir * (gh - u)
				_kit(piece, Transform3D(Basis(Vector3.UP.cross(bz), Vector3.UP, bz), at.call(uu, sd * hw, float(p[2]))))
				list.append([uu, w, float(p[2]), p[3]])
				u += w * 0.5
		out[sd] = list
		if OS.get_environment("CHASM_PATH") != "":
			var desc := func(h: Array) -> String:
				return ", ".join(h.map(func(p): return "%s %.1f m -> +%.1f" % [p[3], p[0], p[2]]))
			print("CHASM PATH %s side %d: from one end %s | dash %.1f m | from the other %s" % [style, sd, desc.call(halves[0]), mid, desc.call(halves[1])])
	return out


## one end of a ledge path, from the floor's edge out over the drop: 1-3 jumps, at least one
## of them a climb (kick or kickdash), at most one hop, rising to a high ledge (at least
## 2.2 m up, under CHASM_LEDGE_TOP). [[gap, width, height, kind], ...], or [] if it failed.
func _climb_half() -> Array:
	var plan := []
	var h := 0.0
	var climbs := 0
	var hops := 0
	for k in rng.randi_range(1, 3):
		var ok := []
		var total := 0.0
		for j: Array in CHASM_CLIMBS:
			if h + j[3].y > CHASM_LEDGE_TOP or (j[0] == "hop" and (hops > 0 or h + j[3].x < -0.4)):
				continue
			ok.append(j)
			total += float(j[1])
		if ok.is_empty():
			break
		var r := rng.randf() * total
		var j: Array = ok[-1]
		for q: Array in ok:
			r -= float(q[1])
			if r <= 0.0:
				j = q
				break
		h = snappedf(h + rng.randf_range(j[3].x, j[3].y), 0.1)
		plan.append([rng.randf_range(j[2].x, j[2].y), 1.4 if rng.randf() < 0.3 else 2.8, h, j[0]])
		if j[0] == "hop":
			hops += 1
		else:
			climbs += 1
	if climbs == 0 or h < 2.2:
		return []
	return plan


func _half_len(plan: Array) -> float:
	var n := 0.0
	for p: Array in plan:
		n += float(p[0]) + float(p[1])
	return n


## A whole great pier, base to capital (top = the capital's foot, absolute height).
func _great_pier(at: Vector3, top: float) -> void:
	var shaft_h := top - at.y - 1.1
	if mine:
		RuinMine.crib(self, at, top - at.y, false)
		shaft_h = 0.0
	elif works:
		RuinWorks.pier(self, at, top - at.y, false, 0.0, 2.2)
		shaft_h = 0.0
	else:
		_kit("great_pier_base", Transform3D(Basis(), at), "none")
	if shaft_h > 0.05:
		_kit("great_pier_shaft", Transform3D(Basis().scaled(Vector3(1, shaft_h, 1)), at + Vector3.UP * 1.1), "none")
	_kit("great_pier_capital", Transform3D(Basis(), Vector3(at.x, top, at.z)), "none")
	_claim(at, 1.4)
	fog_blockers.append([Vector2(at.x, at.z), 1.0])
	var col := CylinderShape3D.new()
	col.radius = 1.0
	col.height = top - at.y + 1.3
	_bodies.append([col, Transform3D(Basis(), Vector3(at.x, at.y + col.height * 0.5, at.z))])


const GREAT_R := 1.18            # a great pier shaft's half width


## A great pier that has come down: its base and a broken stump of shaft, the great arches
## it carried gone with it. into points into the hall; along runs down the arcade.
func _fallen_great_pier(p: Vector3, into: Vector3, along: Vector3) -> void:
	var heap := _wear.randf() < HEAP_CHANCE
	var stump := _wear.randf_range(1.4, 2.0) if heap else _wear.randf_range(2.0, 4.0)   # shaft left above the base
	var brk: String = ["great_pier_broken_a", "great_pier_broken_b", "great_pier_broken_c"][_wear.randi() % 3]
	var turned := _wear.randf() * TAU
	if mine:
		RuinMine.crib(self, p, 2.2 + stump, true)
	elif works:
		RuinWorks.pier(self, p, 2.2 + stump, true, turned, 2.2)
	else:
		_kit("great_pier_base", Transform3D(Basis(), p), "none")
		_kit("great_pier_shaft", Transform3D(Basis().scaled(Vector3(1, stump, 1)), p + Vector3.UP * 1.1), "none")
		_kit(brk, Transform3D(Basis(Vector3.UP, turned), p + Vector3.UP * (1.1 + stump)), "none")
	var h := 1.1 + stump + 1.1                          # (what you stand on: below the break's slanting crown)
	_claim(p, 1.6)
	fog_blockers.append([Vector2(p.x, p.z), 1.0])
	var col := CylinderShape3D.new()
	col.radius = 1.0
	col.height = h
	_bodies.append([col, Transform3D(Basis(), p + Vector3.UP * h * 0.5)])
	_later.append(_great_pier_debris.bind(p, into, along, h, heap))
	review_spots.append(["great_pier", p + into * 10.0 + along * 5.0 + Vector3.UP * 3.5, p + into * 3.5 + Vector3.UP * 1.0])


## What fell from a great pier: its capital out in the hall, voussoirs from the arches round
## the stump, and now and then the arch stones heaped against the stump down the arcade: a
## way up onto it.
func _great_pier_debris(p: Vector3, into: Vector3, along: Vector3, h: float, heap: bool) -> void:
	if heap:
		var sides := [-1.0, 1.0]
		if _wear.randf() < 0.5:
			sides.reverse()
		for sd: float in sides:
			var out: Vector3 = along * sd
			var ok := true
			for o: float in [2.0, 3.0, 4.0, 5.0]:
				if not _spot(p + out * o, 0.8):
					ok = false
			if ok:
				_cluster += 1
				var put := func(piece: String, xf: Transform3D, _grp: String, _tex: String) -> void:
					_debris(piece, xf, true)
				_rubble_heap(put, p + out * (GREAT_R + 0.1), out, h, _group, String(_room.wall))
				for o: float in [1.6, 2.6, 3.6, 4.6, 5.6]:
					_claim(p + out * o, 1.0)
				nospawn.append([Vector2(p.x, p.z) + Vector2(out.x, out.z) * 3.2, 2.6])
				break
	# (no fallen great drums for now: they looked awkward lying on the ground) its capital,
	# come to rest tilted on the floor out in the hall the way it fell
	var dir := into.rotated(Vector3.UP, _wear.randf_range(-0.5, 0.5))
	var cq := p + dir * _wear.randf_range(4.5, 6.5)
	var cr := _foot("great_pier_capital")             # (3.7 m across: its whole footprint, turned any way)
	if _spot(cq, cr):
		_cluster += 1
		_debris("great_pier_capital", Transform3D(Basis(Vector3.UP, _wear.randf() * TAU) * Basis(Vector3.RIGHT, _wear.randf_range(0.15, 0.3)), cq + Vector3.DOWN * 0.35))
		_claim(cq, cr)
	# voussoirs from the two great arches, down the arcade either side of the stump
	_cluster += 1
	for i in _wear.randi_range(3, 5):
		var q := p + along * (-1.0 if _wear.randf() < 0.5 else 1.0) * _wear.randf_range(2.2, 5.5) + into * _wear.randf_range(-0.5, 3.0)
		var pc: String = ["rubble_block_c", "rubble_slab", "rubble_block_a"][_wear.randi() % 3]
		if not _spot(q, _foot(pc)):
			continue
		var tl := _wear.randf_range(-0.2, 0.2)
		_debris(pc, Transform3D(Basis(Vector3.UP, _wear.randf() * TAU) * Basis(Vector3.RIGHT, tl), q + Vector3.DOWN * _sink(pc, tl)))
		_claim(q, _foot(pc))


## A straight stair from `foot` (the first step's front edge, on the floor) climbing along
## `up`: kit steps, a walkable ramp under them, and (rails) railings with newels both sides.
## gap (k0, k1): steps k0 .. k1 - 1 have fallen out, leaving the floor and their stone below.
func _straight_flight(foot: Vector3, up: Vector3, right: Vector3, width: float, steps: int, rails: bool, gap: Vector2i = Vector2i(-1, -1)) -> void:
	var rise := RuinGraph.STEP_RISE
	var run := RuinGraph.STEP_RUN
	var broken := gap.x >= 0
	for k in steps:
		if broken and k >= gap.x and k < gap.y:
			continue
		var front := foot + up * (k * run)
		var tread := foot.y + k * rise
		var base := foot.y - 0.1
		if tread - base > 0.01:
			_kit("stair_step", Transform3D(Basis(right * width, Vector3.UP * (tread - base), -up), Vector3(front.x, base, front.z)), "none")
		_kit("stair_tread", Transform3D(Basis(right * width, Vector3.UP, -up), Vector3(front.x, tread, front.z)), "none")
	var top := foot + up * (steps * run) + Vector3.UP * (steps * rise)
	var hw := width * 0.5
	var on := func(k: int) -> Vector3:                  # the ramp's line at step k's front edge
		return foot + up * (k * run) + Vector3.UP * (k * rise)
	# what you walk on: the ramp reaches the top 0.3 m early, then runs flat 0.9 m out onto the
	# level above, over the terrace wall's coping (its lip would otherwise stop you dead)
	var ramp_top := top - up * 0.3
	var flat_end := top + up * 0.6
	if broken:
		var lo_end: Vector3 = on.call(gap.x)
		var hi_start: Vector3 = on.call(gap.y)
		quad(_ramp, foot - right * hw, foot + right * hw, lo_end + right * hw, lo_end - right * hw)
		quad(_ramp, hi_start - right * hw, hi_start + right * hw, ramp_top + right * hw, ramp_top - right * hw)
		# the gap's two faces, solid down to the floor
		for e in [[lo_end, -0.05], [hi_start, 0.05]]:
			var q: Vector3 = e[0]
			var hgt := q.y - foot.y
			var face := BoxShape3D.new()
			face.size = Vector3(width, hgt, 0.1)
			_bodies.append([face, Transform3D(Basis(right, Vector3.UP, -up), Vector3(q.x, foot.y + hgt * 0.5, q.z) + up * float(e[1])), "stair_gap"])
		# the fallen steps: slabs lying low in the gap, and stones knocked off to the sides
		_cluster += 1
		var mid_u := (gap.x + gap.y) * 0.5 * run
		var n_x := maxi(1, int(floor(width / 1.5)))
		for i in n_x:
			var across := -hw + (i + 0.5) * width / n_x
			var q := foot + up * (mid_u + _wear.randf_range(-0.12, 0.12)) + right * across
			var b := Basis(right, Vector3.UP, -up) * Basis(Vector3.UP, _wear.randf_range(-0.08, 0.08)) * Basis(Vector3.RIGHT, _wear.randf_range(-0.06, 0.06))
			_debris("rubble_slab", Transform3D(b, q + Vector3.DOWN * _wear.randf_range(0.08, 0.15)))
		_later.append(_stair_gap_debris.bind(foot + up * mid_u, right, hw))
	else:
		quad(_ramp, foot - right * hw, foot + right * hw, ramp_top + right * hw, ramp_top - right * hw)
	quad(_ramp, ramp_top - right * hw, ramp_top + right * hw, flat_end + right * hw, flat_end - right * hw)
	# the flight's sides, closed down to the floor
	for sd: float in [-1.0, 1.0]:
		var e := right * sd * hw
		var outp := foot + e + right * sd * 5.0
		if broken:
			var lo_end: Vector3 = on.call(gap.x)
			var hi_start: Vector3 = on.call(gap.y)
			tri_toward(_s("wall"), foot + e, lo_end + e, Vector3(lo_end.x, foot.y, lo_end.z) + e, outp)
			quad_out(_s("wall"), Vector3(hi_start.x, foot.y, hi_start.z) + e, hi_start + e, top + e, Vector3(top.x, foot.y, top.z) + e, foot - e)
		else:
			tri_toward(_s("wall"), foot + e, top + e, Vector3(top.x, foot.y, top.z) + e, outp)
	if rails:
		for sd: float in [-1.0, 1.0]:
			var x := right * sd * (hw - 0.3)
			for k in steps:
				if broken and k >= gap.x - 1 and k <= gap.y:
					continue                           # (broken off with the steps)
				_kit("stair_rail", Transform3D(Basis(right, Vector3.UP, -up), foot + up * (k * run) + x + Vector3.UP * ((k + 1) * rise)))
				_claim(foot + up * (k * run) + x, 0.6)
			_kit("stair_newel", Transform3D(Basis(right, Vector3.UP, -up), foot + x))
			if heights:
				post_fires.append([foot + x + Vector3.UP * _mesh("stair_newel").get_aabb().end.y, _group])
			_claim(foot + x, 0.7)


## Stones knocked off a broken flight, lying on the floor beside it.
func _stair_gap_debris(mid: Vector3, right: Vector3, hw: float) -> void:
	_cluster += 1
	for i in _wear.randi_range(2, 3):
		var sd := -1.0 if _wear.randf() < 0.5 else 1.0
		var q := mid + right * sd * (hw + _wear.randf_range(0.9, 1.9)) + right.cross(Vector3.UP) * _wear.randf_range(-1.2, 1.2)
		var pc: String = STONES[_wear.randi() % STONES.size()]
		if not _spot(q, _foot(pc)):
			continue
		var tl := _wear.randf_range(-0.2, 0.2)
		_debris(pc, Transform3D(Basis(Vector3.UP, _wear.randf() * TAU) * Basis(Vector3.RIGHT, tl), q + Vector3.DOWN * _sink(pc, tl)))
		_claim(q, _foot(pc))


func _rotunda(s: Dictionary) -> void:
	var y: float = s.center.y
	var c: Vector3 = s.center
	var R: float = s.r
	var spring: float = s.height * 0.62
	_floor_poly(s.poly, y)
	_walls(s, [[0.0, 0.0], [DOOR_H, 0.0], [spring, 0.0]])
	var poly: PackedVector2Array = s.poly
	for k in poly.size():
		var p := Vector3(poly[k].x, y, poly[k].y)
		var inward := (c - p).normalized()
		if not _near_door(s, poly[k], RuinGraph.DOOR_W * 0.5 + 0.9) and _clear(p + inward * 0.5, 0.5):
			var broken := rng.randf() < 0.15
			_pillar("column", p + inward * 0.5, spring, broken, atan2(-inward.z, inward.x))   # columns ring the walls, squared to the room
			if k % 2 == 0 and not broken:
				_torch(p + inward * 0.92, inward)                                      # every other column, facing the middle
	# a low dome in rings, closed at the crown
	var hole := 0.0
	var rings := 8
	var dome_h := R * 0.55
	var dome := []
	var prev := []
	for ri in rings + 1:
		var t := float(ri) / rings
		var rr := lerpf(R, hole, t)
		var hh := spring + dome_h * sin(t * PI * 0.5)
		var ring := []
		for k in poly.size():
			var dir := (poly[k] - Vector2(c.x, c.z)).normalized()
			ring.append(Vector3(c.x + dir.x * rr, y + hh, c.z + dir.y * rr))
		dome.append(ring)
		if ri > 0 and not heights:
			for k in ring.size():
				var j := (k + 1) % ring.size()
				quad(_s("ceil"), prev[k], prev[j], ring[j], ring[k])
		prev = ring
	if heights:
		_later.append(RuinHeights.dome.bind(self, s, dome, 2))
		RuinHeights.round_windows(self, s, 0.0, spring)
	# a dome is always beyond the column torches' reach
	braziers.append([Vector3(c.x, y + spring + dome_h, c.z), clampf((spring + dome_h) * 0.28, 3.0, 4.5) if not heights else spring + dome_h - 7.5, _group])
	if mine:                                   # (what they dug all this for, in the middle of them)
		prism(_s("dark"), c, c + Vector3.UP * 0.9, 2.2, 8)
		RuinMine.prize(self, c + Vector3.UP * 0.9, rng.randf_range(2.5, 3.5))
	RuinRigging.ring_of_columns(self, s)


# ---------------- fighting pit (2026-12-15, Noah's layout) ----------------
# A round pit: its doorways RuinGraph.PIT_DEPTH (6 m) up the wall, its floor (the room's
# height) below. The way in (the doorway toward the start) has its portcullis stuck PIT_PORT_GAP
# up: slide under it (a slide is 1.3 m tall, standing 2.3) and drop in. Every other doorway is a
# way out, climbed round the wall: a pier from the floor, then wooden platforms out of the wall,
# sized from the movement tests (tools/qa/pit_test.gd ran the same route):
#   floor -> pier top (1.8 m: jump and mantle) -> platform 1 (1.6 m on, 1.6 up: the same)
#   platform 1 -> platform 2: two wall faces round (a 6.7 m gap), 2 m up: jump at the wall,
#     kick off it, air dash (kept 2 m: an air dash just under an edge snags on it)
#   platform 2 -> the landing under the doorway: a 6.7 m gap, 0.6 m up: a dash jump
# (gaps stay out of 5.5-6.5 m, which looks like a running jump but falls just short). A pit
# with one doorway has no portcullis: that doorway gets the climb. The boss's pit has a gate in
# every doorway instead (pit_gates), sealed until the rest of the floor is dead, then raised.
const PIT_PORT_GAP := 1.5
const PIT_PLAT_D := 2.5        # platforms stand this far out of the wall
const PIT_PLATS := [           # [faces before the doorway, width along the wall, top below the doorway]
	[0, 4.0, 0.0],             # the landing under the doorway
	[2, 4.0, 0.6],             # platform 2
	[4, 3.5, 2.6],             # platform 1
]
const PIT_PIER_UP := 1.8       # the climbing pedestal's top above the floor
const PIT_PED := 2.6           # ... and how wide it is
var pit_routes: Array = []     # per pit: [doorway, [platform tops and centres...], pier top] (tests climb them)
var pit_decks: Array = []      # its climb's platforms: [back edge's middle at the top, along the wall, inward, width, the pit's floor, material]
var pit_gates: Array = []      # the boss pit's doorways: [floor middle, normal out of the pit]


func _pit(s: Dictionary, si: int) -> void:
	var y: float = s.center.y
	var depth := RuinGraph.PIT_DEPTH
	var top := y + depth
	var c: Vector3 = s.center
	var R: float = s.r
	var poly: PackedVector2Array = s.poly
	var n := poly.size()
	var spring := depth + DOOR_H + (2.5 if not heights else 8.0)
	_floor_poly(poly, y)
	_walls(s, [[0.0, 0.0], [depth, 0.0], [depth + DOOR_H, 0.0], [spring, 0.0]])
	# a low dome, as the rotunda's
	var dome_h := R * 0.5
	var dome := []
	var prev := []
	for ri in 9:
		var t := ri / 8.0
		var rr := lerpf(R, 0.0, t)
		var hh := spring + dome_h * sin(t * PI * 0.5)
		var ring := []
		for k in n:
			var dir := (poly[k] - Vector2(c.x, c.z)).normalized()
			ring.append(Vector3(c.x + dir.x * rr, y + hh, c.z + dir.y * rr))
		dome.append(ring)
		if ri > 0 and not heights:
			for k in ring.size():
				quad(_s("ceil"), prev[k], prev[(k + 1) % n], ring[(k + 1) % n], ring[k])
		prev = ring
	if heights:
		_later.append(RuinHeights.dome.bind(self, s, dome, 2))
		RuinHeights.round_windows(self, s, depth, spring)
	braziers.append([Vector3(c.x, y + spring + dome_h, c.z), spring + dome_h - depth - 1.5, _group])   # hung down into the pit
	# the wall's faces: face k runs from corner k to k + 1
	var face := func(k: int) -> Array:                         # [middle xz, along, inward]
		var a := poly[posmod(k, n)]
		var b := poly[posmod(k + 1, n)]
		var al := (b - a).normalized()
		var inn := Vector2(al.y, -al.x)
		if inn.dot(Vector2(c.x, c.z) - (a + b) * 0.5) < 0.0:
			inn = -inn
		return [(a + b) * 0.5, al, inn]
	var face_of := func(p: Vector2) -> int:
		var best := 0
		var bd := INF
		for k in n:
			var d: float = (face.call(k)[0] as Vector2).distance_to(p)
			if d < bd:
				bd = d
				best = k
		return best
	# the way in: the doorway toward the start (the lower-numbered room); the rest are ways out
	var entry := -1
	var boss_pit: bool = g.boss_exit and si == g.exit
	if boss_pit and s.doors.size() == 1:
		entry = 0                    # (its one way in gets a landing kept clear, and a climb out beside it)
	if s.doors.size() > 1:
		var lowest := si
		for di in s.doors.size():
			var l: Dictionary = g.links[s.doors[di].link]
			var other: int = l.b if l.a == si else l.a
			if other < lowest:
				lowest = other
				entry = di
	var taken := {}                                           # faces with a doorway or a climb on them
	for di in s.doors.size():
		taken[face_of.call(Vector2(s.doors[di].pos.x, s.doors[di].pos.z))] = true
	if boss_pit:                                               # the boss's pit: a gate in every doorway, shut until the
		for d in s.doors:                                      # rest of the floor is dead (Dungeon hangs them: PitGate)
			pit_gates.append([d.pos, d.normal])
	if entry >= 0:
		var d: Dictionary = s.doors[entry]
		var nrm: Vector3 = d.normal
		if not boss_pit:
			var t := nrm.cross(Vector3.UP).normalized()
			var k := (DOOR_H - PIT_PORT_GAP) / DOOR_H
			var b := Basis(t, Vector3.UP * k, t.cross(Vector3.UP))
			_kit_iron("portcullis", Transform3D(b, d.pos + Vector3.UP * PIT_PORT_GAP))
			var box := BoxShape3D.new()
			box.size = Vector3(RuinGraph.DOOR_W + 0.2, DOOR_H - PIT_PORT_GAP + 0.4, 0.3)
			_bodies.append([box, Transform3D(Basis(t, Vector3.UP, t.cross(Vector3.UP)), d.pos + Vector3.UP * (PIT_PORT_GAP + (DOOR_H - PIT_PORT_GAP + 0.4) * 0.5)), "portcullis"])
		var under := Vector3(d.pos.x, y, d.pos.z) - nrm * 4.0
		nospawn.append([Vector2(under.x, under.z), 4.0])       # (where you land: keep it clear)
		_claim(under, 3.5)
	# a climb out to every other doorway, round whichever side of it is clear
	for di in s.doors.size():
		if di == entry and not (boss_pit and s.doors.size() == 1):
			continue
		var d: Dictionary = s.doors[di]
		var fd: int = face_of.call(Vector2(d.pos.x, d.pos.z))
		var side := 1
		var clash := func(sd: int) -> int:
			var hits := 0
			for f in range(1, 6):
				if taken.has(posmod(fd - sd * f, n)):
					hits += 1
			return hits
		if clash.call(-1) < clash.call(1):
			side = -1
		var tops := []
		for pl: Array in PIT_PLATS:
			var k: int = posmod(fd - side * int(pl[0]), n)
			taken[k] = true
			var f: Array = face.call(k)
			var at: Vector2 = f[0]
			var al: Vector2 = f[1]
			var inn: Vector2 = f[2]
			var ptop: float = top - float(pl[2])
			if boss_pit:                                     # (Dungeon hangs them: they fall when the fight starts, PitDeck)
				pit_decks.append([Vector3(at.x, ptop, at.y), Vector3(al.x, 0, al.y), Vector3(inn.x, 0, inn.y), pl[1], y, _mat("wood", "wood", _group)])
				_claim(Vector3(at.x, ptop, at.y) + Vector3(inn.x, 0, inn.y) * (PIT_PLAT_D * 0.5 - 0.15), 2.0)
			else:
				_pit_platform(Vector3(at.x, ptop, at.y), Vector3(al.x, 0, al.y), Vector3(inn.x, 0, inn.y), pl[1])
			tops.append([Vector3(at.x, ptop, at.y) + Vector3(inn.x, 0, inn.y) * PIT_PLAT_D * 0.5, ptop])
			if pl[0] > 0:
				_torch(Vector3(at.x, ptop, at.y), Vector3(inn.x, 0, inn.y), 2.6)          # (lights the way up)
		taken[posmod(fd - side * 3, n)] = true
		# the pier you climb first: in front of platform 1, a little back along the way
		var f1: Array = face.call(posmod(fd - side * 4, n))
		var dir1: Vector2 = f1[0] - Vector2(c.x, c.z)
		var pier_xz: Vector2 = Vector2(c.x, c.z) + dir1.normalized().rotated(deg_to_rad(-6.0 * side)) * (dir1.length() - 4.0)
		var pier := Vector3(pier_xz.x, y, pier_xz.y)
		# a broad square pedestal (a round pier's top is too small to catch: you glance off it),
		# its broken column still standing on the half away from the climb
		var inward1 := Vector3(c.x - pier.x, 0, c.z - pier.z).normalized()
		var pyaw := atan2(-inward1.z, inward1.x)
		var ped := RuinBlocks.slab(_s("block"), pier, Vector3(PIT_PED, PIT_PIER_UP + 0.5, PIT_PED), y + PIT_PIER_UP, pyaw)
		_bodies.append([ped[0], ped[1], "pit_pedestal"])
		var along1 := Vector3(-inward1.z, 0, inward1.x) * float(-side)
		_pillar("column", pier + Vector3.UP * PIT_PIER_UP + inward1 * 0.0 - along1 * (PIT_PED * 0.5 - 0.55) - inward1 * (PIT_PED * 0.5 - 0.55), rng.randf_range(1.2, 2.0), true)
		_claim(pier, 3.6)                                       # (room to run at it: no columns or fallen stone round it)
		pit_routes.append([d, tops, pier, y + PIT_PIER_UP, side])
	# broken columns about the floor: cover, landmarks, things to fight round
	var placed := 0
	for attempt in 60:
		if placed >= 6:
			break
		var a := rng.randf() * TAU
		var r := rng.randf_range(3.0, R - 5.0)
		var p := c + Vector3(cos(a) * r, 0, sin(a) * r)
		if _clear(p, 2.2):
			_pillar("column", p, rng.randf_range(1.6, 3.8), true, rng.randf() * TAU)
			placed += 1
	# torches round the floor, every other face, under no platform
	for k in n:
		if k % 2 == 0 and not taken.has(k):
			var f: Array = face.call(k)
			_torch(Vector3(f[0].x, y, f[0].y), Vector3(f[2].x, 0, f[2].y))


## A wooden platform out of a pit's wall: a deck of planks on two beams with struts under them,
## built in code (RuinBlocks, the wood material). at: the middle of the deck's back edge, on
## the wall, at the deck's top; along: the wall; inward: into the room.
func _pit_platform(at: Vector3, along: Vector3, inward: Vector3, width: float) -> void:
	var st := _s("wood")
	var b := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	if b.z.dot(inward) < 0.0:
		b = Basis(-along, Vector3.UP, (-along).cross(Vector3.UP))
	var mid := at + inward * (PIT_PLAT_D * 0.5 - 0.15)
	RuinBlocks.block(st, Transform3D(b, mid + Vector3.DOWN * 0.15), Vector3(width, 0.3, PIT_PLAT_D + 0.3))
	for s: float in [-1.0, 1.0]:
		var off := along * s * (width * 0.5 - 0.35)
		RuinBlocks.block(st, Transform3D(b, mid + off + Vector3.DOWN * 0.45), Vector3(0.3, 0.3, PIT_PLAT_D + 0.3))
		var foot := at + off + Vector3.DOWN * 1.6
		var tip := at + off + inward * (PIT_PLAT_D - 0.4) + Vector3.DOWN * 0.6
		var dirv := (tip - foot)
		var sb := Basis(along, dirv.normalized(), along.cross(dirv.normalized()))
		RuinBlocks.block(st, Transform3D(sb.orthonormalized(), (foot + tip) * 0.5), Vector3(0.22, dirv.length(), 0.22))
	_claim(Vector3(mid.x, at.y, mid.z), 2.0)                  # (keeps fallen stone and columns from under it)


func _cavern(s: Dictionary) -> void:
	var y: float = s.center.y
	var c: Vector3 = s.center
	var H: float = s.height
	_straighten(s)
	_floor_poly(s.poly, y)
	var top := _rock_walls(s, H * 0.85)
	var apex := c + Vector3.UP * (H + rng.randf_range(0.5, 2.0))
	if heights:
		var even := []                                                       # the walls' top without its jags, or they run up the roof as pleats
		for k in top.size():
			var sum := Vector3.ZERO
			for j in range(-5, 6):
				sum += top[posmod(k + j, top.size())]
			even.append(sum / 11.0)
		var rings := []
		for t: float in [0.0, 0.2, 0.42, 0.7, 1.0]:                          # (a little rounder than the plain cone)
			rings.append(range(top.size()).map(func(k: int) -> Vector3:
				return (top[k] as Vector3).lerp(even[k], minf(t * 3.0, 1.0)).lerp(apex, t) + Vector3.UP * sin(t * PI) * 0.7))
		_later.append(RuinHeights.dome.bind(self, s, rings, 0, true))
	for k in top.size() if not heights else 0:
		var j := (k + 1) % top.size()
		tri_toward(_s("rock"), top[k], top[j], apex, c + Vector3.UP)        # the rock roof, facing down into the cave
	if apex.y - y >= 7.0:                    # cave torches sit round the walls, far from the roof's middle
		braziers.append([apex - Vector3.UP * 0.3, clampf((apex.y - y) * 0.28, 3.0, 4.5), _group])
	var R: float = s.r
	# what has come down into the cave, more the more ruined it is (mostly rock, some ruin):
	# scree heaped against the walls (climbable in hops), loose rocks, and the lost city's
	# stone half swallowed by the floor
	var n_scree: int = [0, _wear.randi_range(0, 1), _wear.randi_range(1, 2), _wear.randi_range(2, 3)][_ruin]
	_screes(s, n_scree)
	var sink_max: float = [0.0, 0.4, 1.0, 1.6][_ruin]
	var dir := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
	var plans := {"colonnade": [0.0, 3.0, 2.0, 1.0][_ruin], "arcade": [0.0, 1.0, 2.0, 3.0][_ruin], "toppled": [0.0, 1.0, 2.0, 2.0][_ruin]}
	var plan := _pick([["colonnade", plans.colonnade], ["arcade", plans.arcade], ["toppled", plans.toppled]])
	if plan == "arcade" and not _buried_arcade(c, R, dir):
		plan = "colonnade"
	if plan == "toppled":
		_toppled_colonnade(c, R, dir, sink_max)
	elif plan == "colonnade":
		# a colonnade (standing, broken, fallen), sinking into the floor
		for k in 4:
			var p := c + dir * (-R * 0.45 + k * R * 0.3) + dir.cross(Vector3.UP) * R * 0.25
			if not _clear(p, 0.6) or _occupied(p, 0.8):
				continue
			var sk := _wear.randf_range(0.0, sink_max)
			match rng.randi() % 3:
				0: RuinRigging.column(self, p + Vector3.DOWN * sk, rng.randf_range(3.5, 5.5), sk)
				1: _pillar("column", p + Vector3.DOWN * sk, rng.randf_range(1.8, 3.0) + sk * 0.6, true)
				2: _fallen(p, minf(sk * 0.3, 0.3))
			if sk > 0.3:
				_rock_collar(p, 0.5)
	_boulders(s, [0, 1, 2, 3][_ruin])
	# an arch still standing against the wall (a little sunk in the most ruined caves): turn
	# round the room until its spot is clear of every doorway and of what's already there
	var wall_dir := -dir
	for tries in 8:
		var probe := c + wall_dir * (R * 0.5)
		if _clear(probe, 2.6) and not _occupied(probe, 2.2):
			break
		wall_dir = wall_dir.rotated(Vector3.UP, TAU / 8.0)
	var arch_c := c + wall_dir * (R * 0.5)
	if _clear(arch_c, 2.6) and not _occupied(arch_c, 2.2):
		var t := wall_dir.cross(Vector3.UP)
		var sk: float = _wear.randf_range(0.0, [0.0, 0.0, 0.2, 0.5][_ruin])
		for side: float in [-1.0, 1.0]:
			_pillar("column", arch_c + t * side * 2.1 + Vector3.DOWN * sk, 3.2, false, atan2(-t.z, t.x))
		_kit("arch_arcade", Transform3D(Basis(t, Vector3.UP, t.cross(Vector3.UP)), arch_c + Vector3.UP * (3.2 - sk)))
		_claim(arch_c, 1.2)
		_torch(arch_c + t * 2.1 - wall_dir * 0.42, -wall_dir)          # on the arch's column, facing the room
	for d in s.doors:                                                  # a pair framing every doorway, on the flat rock
		var n: Vector3 = d.normal
		var tt := n.cross(Vector3.UP)
		for sd: float in [-1.0, 1.0]:
			_torch(d.pos + tt * sd * 2.7, -n)


## The kit's rocks (tools/kit, built in Blender): boulders and clusters of stones, low to tall.
const ROCK_LOW := ["rock_cluster_c", "rock_cluster_d", "rock_cluster_e", "boulder_a"]       # knee high at most
const ROCK_MID := ["rock_cluster_b", "boulder_b"]                                           # waist to chest high
const ROCK_TALL := ["rock_cluster_a", "boulder_c"]                                          # over head height


## A kit rock, in the cave's rock stone (not the room's wall stone), turned any way and
## settled a little into the floor; it collides as one hull per stone (see _stone_hulls).
func _rock(piece: String, at: Vector3, sink: float = 0.08) -> void:
	var wall: String = _room.wall
	_room.wall = "Rock030"
	_kit(piece, Transform3D(Basis(Vector3.UP, _wear.randf() * TAU), at + Vector3.DOWN * sink))
	_room.wall = wall
	_claim(at, _foot(piece) * 0.8)
	fog_blockers.append([Vector2(at.x, at.z), _foot(piece) * 0.55])   # (the fog flows round it)


## Scree: rock come down against the cave wall in a heap, tall stones at the wall, lower ones
## further out, so it can be climbed in hops from the front (each step within a jump). n heaps,
## each clear of doorways and of each other.
func _screes(s: Dictionary, n: int) -> void:
	var poly: PackedVector2Array = s.poly
	var c2 := Vector2(s.center.x, s.center.z)
	var y: float = s.center.y
	var R: float = s.r
	var placed := 0
	for tries in 30:
		if placed >= n:
			break
		var o: Vector2 = poly[_wear.randi() % poly.size()]
		var inward := (c2 - o).normalized()
		var t := Vector2(-inward.y, inward.x)
		var w0 := _rock_inset(s, o, 1.2) + 0.6          # (the back stone's middle, just off the wall)
		var rows := [[w0, ROCK_TALL, 0.0], [w0 + 1.7, ROCK_MID, 1.1], [w0 + 3.2, ROCK_LOW, 1.6]]   # [out from the outline, pieces, spread across]
		var reach: float = w0 + 4.2
		if reach > R * 1.1 or _near_door(s, o, RuinGraph.DOOR_W * 0.5 + 5.0):
			continue
		var ok := Geometry2D.is_point_in_polygon(o + inward * reach, poly)
		for r in rows:
			for fv: float in [-1.0, 0.0, 1.0]:
				var q: Vector2 = o + inward * float(r[0]) + t * fv * maxf(float(r[2]), 0.6)
				var q3 := Vector3(q.x, y, q.y)
				if not _clear(q3, 0.8) or _occupied(q3, 0.8):
					ok = false
		if not ok:
			continue
		var top := Vector3.ZERO
		for r in rows:
			var pieces: Array = r[1]
			var count := 1 if float(r[2]) == 0.0 else 2
			for k in count:
				var fv := 0.0 if count == 1 else (-1.0 if k == 0 else 1.0) * float(r[2]) * _wear.randf_range(0.7, 1.0)
				var q: Vector2 = o + inward * (float(r[0]) + _wear.randf_range(-0.2, 0.2)) + t * fv
				_rock(pieces[_wear.randi() % pieces.size()], Vector3(q.x, y, q.y), _wear.randf_range(0.05, 0.15))
		var mid := o + inward * reach * 0.5
		nospawn.append([mid, reach * 0.55])
		review_spots.append(["scree", Vector3(o.x, y, o.y) + Vector3(inward.x, 0, inward.y) * (reach + 5.0) + Vector3(t.x, 0, t.y) * 3.0 + Vector3.UP * 3.0, Vector3(o.x, y, o.y) + Vector3(inward.x, 0, inward.y) * reach * 0.4 + Vector3.UP * 1.0])
		placed += 1


## Loose rocks about a cave's floor (a boulder or a low cluster), low enough to vault and
## fight round.
func _boulders(s: Dictionary, clusters: int) -> void:
	var c: Vector3 = s.center
	var R: float = s.r
	for k in clusters:
		for tries in 6:
			var a := _wear.randf() * TAU
			var q := c + Vector3(cos(a), 0, sin(a)) * R * _wear.randf_range(0.2, 0.7)
			var pc: String = ROCK_LOW[_wear.randi() % ROCK_LOW.size()] if _wear.randf() < 0.75 else "boulder_b"
			if not _spot(q, _foot(pc)):
				continue
			_rock(pc, q)
			break


## A rock or two against a sunk column's foot (so it reads as swallowed, not stood in a hole).
func _rock_collar(p: Vector3, col_r: float) -> void:
	var a0 := _wear.randf() * TAU
	for i in _wear.randi_range(1, 2):
		var a := a0 + PI * i + _wear.randf_range(-0.5, 0.5)
		_rock("boulder_a", p + Vector3(cos(a), 0, sin(a)) * (col_r + 0.45), _wear.randf_range(0.15, 0.3))


## An arcade the floor has swallowed: three columns sunk deep, the two arches between them
## springing from near the floor (in the most ruined caves low enough to slide under), rock
## heaped round their feet. False if there's no clear line for it.
func _buried_arcade(c: Vector3, R: float, dir: Vector3) -> bool:
	var spring: float = _wear.randf_range([0.0, 1.0, 0.4, -0.5][_ruin], [0.0, 1.8, 1.4, 0.6][_ruin])
	if mine:
		spring = 3.4                                           # (a row of props still holding up nothing: tall enough to fight under)
	var side := dir.cross(Vector3.UP)
	for tries in 8:
		var mid := c + side * R * 0.2
		var cols := []
		var ok := true
		for i in 3:
			var p := mid + dir * ((i - 1) * 4.2)
			if not _clear(p, 1.0) or _occupied(p, 1.0) or not _spot(p, 0.6):
				ok = false
			cols.append(p)
		for i in 2:
			var m: Vector3 = (cols[i] + cols[i + 1]) * 0.5
			if not _clear(m, 1.8) or _occupied(m, 1.4):
				ok = false
		if ok:
			var yaw := atan2(-dir.z, dir.x)
			for p: Vector3 in cols:
				_pillar("column", p + Vector3.DOWN * maxf(3.2 - spring, 0.0), maxf(spring, 3.2), false, yaw)
				if not mine:
					_rock_collar(p, 0.5)
			for i in 2:
				var m: Vector3 = (cols[i] + cols[i + 1]) * 0.5
				_kit("arch_arcade", Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), m + Vector3.UP * spring))
				_claim(m, 1.2)
			review_spots.append(["buried_arcade", mid + side * 8.0 + dir * 2.0 + Vector3.UP * 2.0, mid + Vector3.UP * 1.0])
			return true
		dir = dir.rotated(Vector3.UP, TAU / 8.0)
		side = dir.cross(Vector3.UP)
	return false


## A colonnade thrown down in one shock: broken stumps sunk in the floor, each column's drums
## lying in a line the same way, a capital at the end of one.
func _toppled_colonnade(c: Vector3, R: float, dir: Vector3, sink_max: float) -> void:
	var fall := dir.cross(Vector3.UP).rotated(Vector3.UP, _wear.randf_range(-0.35, 0.35))
	var last := Vector3.INF
	for k in 4:
		var p := c + dir * (-R * 0.45 + k * R * 0.3) - fall * R * 0.15
		if not _clear(p, 0.6) or _occupied(p, 0.8):
			continue
		var sk := _wear.randf_range(0.0, sink_max * 0.6)
		_pillar("column", p + Vector3.DOWN * sk, _wear.randf_range(1.4, 2.4) + sk, true)
		if sk > 0.3:
			_rock_collar(p, 0.5)
		var n := _wear.randi_range(2, 4)
		_later.append(_drum_line.bind(p + fall * 1.0, fall.rotated(Vector3.UP, _wear.randf_range(-0.12, 0.12)), n, minf(sk * 0.4, 0.3)))
		last = p + fall * (1.0 + n * 1.1 + 0.8)
	if last != Vector3.INF:
		_later.append(_lying_capital.bind(last))
		review_spots.append(["toppled", c + fall * 9.0 + dir * 3.0 + Vector3.UP * 3.5, c + fall * 1.5])


func _lying_capital(at: Vector3) -> void:
	if not _spot(at, 0.8):
		return
	_cluster += 1
	_debris("column_capital", Transform3D(Basis(Vector3.UP, _wear.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5), at + Vector3.UP * (0.69 - _wear.randf_range(0.1, 0.3))))
	_claim(at, 0.8)


## Caverns: give each doorway a straight stretch of wall (the outline's corners near it are
## pulled onto the door's line), so the flat band round the frame lies on one plane.
func _straighten(s: Dictionary) -> void:
	var poly: PackedVector2Array = s.poly
	for d in s.doors:
		var o := Vector2(d.pos.x, d.pos.z)
		var n := Vector2(d.normal.x, d.normal.z)
		var t := Vector2(-n.y, n.x)
		for k in poly.size():
			var v := poly[k] - o
			var along := v.dot(t)
			if absf(along) < ROCK_STRAIGHT and absf(v.dot(n)) < 3.0:
				poly[k] = o + t * along
	s.poly = poly


## One continuous rock surface round a cavern: a fine grid along the outline and up the wall.
## Each point leans in (more with height) and is pushed about by layered noise, scaled by
## how far it is from the nearest door frame: flat for ROCK_BAND round the frame's outline
## (jambs and arch), easing into full roughness over ROCK_EASE. Doorway openings are cut on
## exact grid lines, so the hole always matches the frame. Returns the top ring.
func _rock_walls(s: Dictionary, top_h: float) -> Array:
	var poly: PackedVector2Array = s.poly
	var y0: float = s.center.y
	var c := Vector2(s.center.x, s.center.z)
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.22
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.55
	_rock_noise = noise
	_rock_top = top_h
	# columns: points along the outline, ~0.6 m apart, plus exact door edges
	var pts := []            # [Vector2 point, inward Vector2]
	for k in poly.size():
		var a := poly[k]
		var b := poly[(k + 1) % poly.size()]
		var cuts := [0.0]
		var len := a.distance_to(b)
		var t := (b - a) / maxf(len, 0.001)
		for d in s.doors:
			var o := Vector2(d.pos.x, d.pos.z)
			var al := (o - a).dot(t)
			if absf((o - a).dot(Vector2(-t.y, t.x))) < 0.3:
				for e in [al - RuinGraph.DOOR_W * 0.5, al + RuinGraph.DOOR_W * 0.5]:
					if e > 0.05 and e < len - 0.05:
						cuts.append(e)
		var n := maxi(int(ceil(len / (1.35 if mine else 0.6))), 1)          # (hewn in bigger facets)
		for m in n:
			cuts.append(len * m / n)
		cuts.sort()
		var last := -1.0
		for e: float in cuts:
			if e - last > 0.04:
				pts.append(a + t * e)
				last = e
	# rows: exact door height, then up the wall
	var rows := [0.0, 1.0, 2.0, 3.0, DOOR_H]
	var hh := DOOR_H
	while hh < top_h - 0.5:
		hh += 1.0
		rows.append(minf(hh, top_h))
	if rows[rows.size() - 1] < top_h - 0.01:
		rows.append(top_h)
	var grid := []
	_rock_most = []
	var flat := []           # per column: inside a doorway opening (for cutting)
	for p: Vector2 in pts:
		var inward := (c - p).normalized()
		var col := []
		var least := -INF                          # (the mine's rougher rock never steps back as it rises, nor leans in fast, or you could mantle onto a shelf and through it)
		var last_v := 0.0
		for v: float in rows:
			var calm := clampf((_frame_dist(s, p, v) - ROCK_BAND) / ROCK_EASE, 0.0, 1.0)
			calm = calm * calm * (3.0 - 2.0 * calm)
			var f := v / top_h
			var lean := 3.6 * pow(f, 1.5)                                       # the walls close in overhead
			var wpos := Vector3(p.x, y0 + v, p.y)
			var rough := _roughness(wpos)
			if v < 0.6:
				rough = absf(rough) * 0.5                                       # meet the floor: only bulge inward
			var inset := (lean + rough) * calm
			if mine and v < 6.5:
				inset = maxf(minf(inset, least + (v - last_v) * 0.45) if is_finite(least) else inset, least)
				least = inset
				last_v = v
				if v <= 3.0:
					_rock_most.append([p, inset])
			var q := p + inward * inset
			col.append(Vector3(q.x, y0 + v, q.y))
		grid.append(col)
	var np := pts.size()
	var st := _s("rock")
	for k in np:
		var j := (k + 1) % np
		var mid: Vector2 = (pts[k] + pts[j]) * 0.5
		var in_door := _in_opening(s, mid)
		for r in rows.size() - 1:
			if in_door and rows[r + 1] <= DOOR_H + 0.001:
				continue
			if mine:
				RuinMine.facets(st, grid[k][r], grid[j][r], grid[j][r + 1], grid[k][r + 1], Vector3(c.x, y0 + rows[r], c.y), (k + r) % 2 == 0)
			else:
				quad(st, grid[k][r], grid[j][r], grid[j][r + 1], grid[k][r + 1])
	var top := []
	for col in grid:
		top.append(col[col.size() - 1])
	return top


var _rock_noise: FastNoiseLite
var _rock_most := []                           # (the mine) [a point on the outline, how far in the rock comes over it]
var _rock_top := 1.0


func _roughness(p: Vector3) -> float:
	return _rock_noise.get_noise_3dv(p) * 1.6 + _rock_noise.get_noise_3dv(p * 2.7) * (0.5 if not mine else 0.3) + (_rock_noise.get_noise_3dv(p * 5.3) * 1.3 if mine else 0.0)


## How far in from the outline point p the cavern's rock wall stands at height v (the same
## lean and noise _rock_walls built it with).
func _rock_inset(s: Dictionary, p: Vector2, v: float) -> float:
	if mine:                                   # (the furthest its rougher rock comes in round there, up to 3 m)
		var most := 0.0
		for q: Array in _rock_most:
			if p.distance_squared_to(q[0]) < 4.0:
				most = maxf(most, q[1])
		return most
	var calm := clampf((_frame_dist(s, p, v) - ROCK_BAND) / ROCK_EASE, 0.0, 1.0)
	calm = calm * calm * (3.0 - 2.0 * calm)
	var lean := 3.6 * pow(clampf(v / _rock_top, 0.0, 1.0), 1.5)
	var wpos := Vector3(p.x, float(s.center.y) + v, p.y)
	var rough := _roughness(wpos)
	if v < 0.6:
		rough = absf(rough) * 0.5
	return (lean + rough) * calm


## Distance (along the wall and up it) from a wall point to the nearest door frame's outline:
## the frame's jambs and arch, taken as a round-topped shape 4.2 m wide, 4.7 m tall.
func _frame_dist(s: Dictionary, p: Vector2, v: float) -> float:
	var best := INF
	for d in s.doors:
		var o := Vector2(d.pos.x, d.pos.z)
		var n := Vector2(d.normal.x, d.normal.z)
		var u := absf((p - o).dot(Vector2(-n.y, n.x)))
		var off := absf((p - o).dot(n))
		var hw := 2.1
		var spring := 4.7 - hw
		var dd: float
		if v <= spring:
			dd = maxf(u - hw, 0.0)
		else:
			dd = maxf(Vector2(u, v - spring).length() - hw, 0.0)
		best = minf(best, Vector2(dd, off).length())
	return best


func _in_opening(s: Dictionary, p: Vector2) -> bool:
	for d in s.doors:
		var o := Vector2(d.pos.x, d.pos.z)
		var n := Vector2(d.normal.x, d.normal.z)
		if absf((p - o).dot(Vector2(-n.y, n.x))) < RuinGraph.DOOR_W * 0.5 and absf((p - o).dot(n)) < 0.5:
			return true
	return false


func _chamber(s: Dictionary) -> void:
	var y: float = s.center.y
	var H: float = s.height
	_floor_poly(s.poly, y)
	_walls(s, [[0.0, 0.0], [DOOR_H, 0.0], [H + 0.7, 0.0]])       # (on past its ceiling: a hallway's vault is higher, and showed a gap)
	var idx := Geometry2D.triangulate_polygon(s.poly) if not mine else PackedInt32Array()
	if mine:
		RuinMine.lid(self, s.poly, y + H)
	for k in range(0, idx.size(), 3):
		var a: Vector2 = s.poly[idx[k]]
		var b: Vector2 = s.poly[idx[k + 1]]
		var cc: Vector2 = s.poly[idx[k + 2]]
		tri(_s("ceil"), Vector3(a.x, y + H, a.y), Vector3(b.x, y + H, b.y), Vector3(cc.x, y + H, cc.y))
	var poly: PackedVector2Array = s.poly
	var far_k := 0
	var far_d := -1.0
	for k in poly.size():
		var m := (poly[k] + poly[(k + 1) % poly.size()]) * 0.5
		var dd := _door_dist(s, m)
		if dd > far_d:
			far_d = dd
			far_k = k
	var wm := (poly[far_k] + poly[(far_k + 1) % poly.size()]) * 0.5
	var wpos := Vector3(wm.x, y, wm.y)
	_torch(wpos, (s.center - wpos))                                       # on the wall furthest from the doorways
	if rng.randf() < 0.5:
		_fallen(s.center + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)))     # (drums skip the clear zones)


# ---------------- hallways ----------------

func _hall(l: Dictionary) -> void:
	var path: PackedVector3Array = l.path
	var hw := RuinGraph.HALL_W * 0.5
	var n_arc := 12
	var prev := {}
	var walked := 0.0
	var next_torch := rng.randf_range(4.0, 7.0)
	var torch_side := 1.0
	var next_set := 1.6 if mine else 0.5                    # (the mine: how far along its next timber set stands; the waterworks: its next ring of stones)
	# the doorways at either end: the hallway starts and ends square to them, so its floor and
	# walls meet the room's edge exactly (no wedge-shaped gap where the hallway curves away)
	var end_n := [Vector3.ZERO, Vector3.ZERO]
	for e in 2:
		var at: Vector3 = path[0] if e == 0 else path[path.size() - 1]
		for d in g.spaces[l.a if e == 0 else l.b].doors:
			if Vector3(d.pos).distance_to(at) < 0.05:
				end_n[e] = d.normal
	# each point's level tangent and right-hand direction
	var rights := []
	for i in path.size():
		var tng: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)])
		tng.y = 0.0
		tng = tng.normalized()
		if i == 0 and end_n[0] != Vector3.ZERO:
			tng = Vector3(end_n[0].x, 0, end_n[0].z).normalized()
		elif i == path.size() - 1 and end_n[1] != Vector3.ZERO:
			tng = -Vector3(end_n[1].x, 0, end_n[1].z).normalized()
		rights.append(tng.cross(Vector3.UP).normalized())
	# on a bend the inside edge is shorter than the centre line: it can fold over itself (a
	# ridge you catch on, and black gaps) or, on a stair, climb the same height over a much
	# shorter run (a slope too steep to walk). Pull each side's edge in, point by point,
	# until no edge segment folds back or rises steeper than about 40 degrees.
	var hws_l := PackedFloat32Array()
	var hws_r := PackedFloat32Array()
	hws_l.resize(path.size())
	hws_r.resize(path.size())
	hws_l.fill(hw)
	hws_r.fill(hw)
	# its full width kept out of each doorway (the mouth of a hallway pulled narrower put its
	# wall across the opening, inside the frame: Noah, Dec 15 2026)
	var keep := []
	var along := 0.0
	var from_start := PackedFloat32Array()
	for i in path.size():
		if i > 0:
			along += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
		from_start.append(along)
	for i in path.size():
		keep.append(from_start[i] < MOUTH_KEEP or along - from_start[i] < MOUTH_KEEP)
	for _pass in 12:
		var changed := false
		for i in range(1, path.size()):
			var rise := absf(path[i].y - path[i - 1].y)
			var c_run := Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z)
			if c_run.length() < 0.02:
				continue
			for side in [-1.0, 1.0]:
				var arr: PackedFloat32Array = hws_l if side < 0.0 else hws_r
				var ea: Vector3 = path[i - 1] + rights[i - 1] * side * arr[i - 1]
				var eb: Vector3 = path[i] + rights[i] * side * arr[i]
				var e_run := Vector2(eb.x - ea.x, eb.z - ea.z)
				var bad := e_run.dot(c_run) < c_run.length_squared() * 0.25   # folded back or crushed
				bad = bad or (rise > 0.02 and e_run.length() < rise / 0.84)
				if bad and ((arr[i - 1] > 0.45 and not keep[i - 1]) or (arr[i] > 0.45 and not keep[i])):
					if not keep[i - 1]:
						arr[i - 1] = maxf(arr[i - 1] * 0.85, 0.45)
					if not keep[i]:
						arr[i] = maxf(arr[i] * 0.85, 0.45)
					changed = true
				if side < 0.0:
					hws_l = arr
				else:
					hws_r = arr
		if not changed:
			break
	for i in path.size():
		var p := path[i]
		var r: Vector3 = rights[i]
		var hw_l: float = hws_l[i]
		var hw_r: float = hws_r[i]
		var cur := {"p": p, "fl": p - r * hw_l, "fr": p + r * hw_r,
			"wl": p - r * hw_l + Vector3.UP * HALL_SPRING, "wr": p + r * hw_r + Vector3.UP * HALL_SPRING, "arc": []}
		for k in n_arc + 1:
			var a := arch_pt(float(k) / n_arc, RuinGraph.HALL_W, 0.6)
			var ax_k := a.x * (hw_l if a.x < 0.0 else hw_r) / hw
			cur.arc.append(p + r * ax_k + Vector3.UP * (HALL_SPRING + a.y))
		if i > 0:
			var rise: float = p.y - prev.p.y
			var run := Vector2(p.x - prev.p.x, p.z - prev.p.z).length()
			quad(_ramp, prev.fl, prev.fr, cur.fr, cur.fl)                  # what you walk on
			quad(_s("floor"), prev.fl, prev.fr, cur.fr, cur.fl)            # (under the kit steps on a flight: no gap can open beside them)
			if mine:
				cur.ring = RuinMine.ring(self, cur, r, smoothstep(0.0, 1.6, minf(from_start[i], along - from_start[i])))
				RuinMine.tunnel(self, prev.ring, cur.ring, i)
			elif works:
				cur.ring = RuinWorks.ring(cur, r, smoothstep(0.0, 1.6, minf(from_start[i], along - from_start[i])))
				for k in cur.ring.size() - 1:
					quad(_s("wall"), prev.ring[k], cur.ring[k], cur.ring[k + 1], prev.ring[k + 1])
			else:
				quad(_s("wall"), prev.fl + Vector3.DOWN * 0.6, cur.fl + Vector3.DOWN * 0.6, cur.wl, prev.wl)
				quad(_s("wall"), prev.fr + Vector3.DOWN * 0.6, prev.wr, cur.wr, cur.fr + Vector3.DOWN * 0.6)
				for k in n_arc:
					quad(_s("ceil"), prev.arc[k], prev.arc[k + 1], cur.arc[k + 1], cur.arc[k])
			walked += Vector3(p - prev.p).length()
			if walked > next_torch and i < path.size() - 2:
				_torch(p + r * torch_side * hw, -r * torch_side, 2.2)            # on the hallway wall
				torch_side = -torch_side
				next_torch = walked + rng.randf_range(8.0, 11.0)
			if mine:
				if walked > next_set and along - from_start[i] > 1.4:
					next_set = walked + 3.6
					RuinMine.hall_set(self, p, r, hw_l, hw_r)
			elif works:
				if walked > next_set and along - from_start[i] > 0.5:
					next_set = walked + 1.12
					var rib := int(walked / 1.12) % 4 == 0
					RuinWorks.line(RuinWorks.hand(self), cur.ring, r.cross(Vector3.UP), 1.6 if not rib else 1.2, 0.24 if rib else 0.08)
			elif i % 5 == 0:
				arch_band(_s("rib"), cur.wl, cur.wr, 0.5, -0.22, 0.6, n_arc)     # transverse ribs
		if i == 0 and mine:
			cur.ring = RuinMine.ring(self, cur, r, 0.0)
		elif i == 0 and works:
			cur.ring = RuinWorks.ring(cur, r, 0.0)
		if i == 0 or i == path.size() - 1:
			_hall_end(cur, rights[i], rights[i].cross(Vector3.UP) * (-1.0 if i == 0 else 1.0))
		prev = cur
	for f in l.get("flights", []):
		_flight_in_hall(path, f, RuinGraph.HALL_W + 0.3)


## The wall a hallway ends in, round the doorway's frame: a hallway is wider and higher than the door, and a small room's walls
## turn away beside it, so you saw out past them (Drayton, Dec 24 2026: "weird generation sometimes"). cut: the hallway's section
## there; inward: into the hallway, so this stands just off the room's own wall.
func _hall_end(cut: Dictionary, right: Vector3, inward: Vector3) -> void:
	var st := _s("wall")
	var p: Vector3 = cut.p + inward * 0.05
	var at := []                                         # [across, bottom, top] over the end, left to right
	var arc: Array = cut.arc
	var us := [-RuinGraph.DOOR_W * 0.5 - 0.001, -RuinGraph.DOOR_W * 0.5, RuinGraph.DOOR_W * 0.5, RuinGraph.DOOR_W * 0.5 + 0.001]
	for q: Vector3 in arc:
		us.append((q - cut.p).dot(right))
	for k in range(1, ARCH_CUTS):
		us.append(RuinGraph.DOOR_W * (float(k) / ARCH_CUTS - 0.5))
	us.sort()
	for u: float in us:
		var top := HALL_SPRING
		for k in arc.size() - 1:
			var a: float = (arc[k] - cut.p).dot(right)
			var e: float = (arc[k + 1] - cut.p).dot(right)
			if u >= a and u <= e and e > a:
				top = lerpf(arc[k].y, arc[k + 1].y, (u - a) / (e - a)) - cut.p.y
		at.append([u, (RuinMine.DOOR_TOP if mine else door_arch_y(u) + 0.08) if absf(u) <= RuinGraph.DOOR_W * 0.5 else -0.6, top + 0.05])
	for k in at.size() - 1:
		var a: Array = at[k]
		var e: Array = at[k + 1]
		if e[0] - a[0] > 0.002:
			quad(st, p + right * a[0] + Vector3.UP * a[1], p + right * e[0] + Vector3.UP * e[1], p + right * e[0] + Vector3.UP * e[2], p + right * a[0] + Vector3.UP * a[2])


## Slide a point along a doorway's normal (n, pointing out of the room) onto the room's
## wall line, if the wall is within 0.6 m of it.
static func _onto_wall(poly: PackedVector2Array, v: Vector3, n: Vector2) -> Vector3:
	var o := Vector2(v.x, v.z)
	var best := INF
	for k in poly.size():
		var a := poly[k]
		var e := poly[(k + 1) % poly.size()] - a
		var den := n.x * e.y - n.y * e.x                     # o + n t = a + e u
		if absf(den) < 0.0001:
			continue
		var d := a - o
		var t := (d.x * e.y - d.y * e.x) / den
		var u := (d.x * n.y - d.y * n.x) / den
		if u >= -0.001 and u <= 1.001 and absf(t) < absf(best):
			best = t
	if absf(best) > 0.6:
		return v
	return v + Vector3(n.x, 0.0, n.y) * best


## A flight of kit steps up a hallway (the hall's ramp under them is what you walk on).
## Each step is one stair_step block, scaled to the hall's width and down to the flight's
## foot, set along the curve and facing up the climb.
func _flight_in_hall(path: PackedVector3Array, f: Dictionary, width: float) -> void:
	var length: float = f.steps * f.run
	var foot: float = f.y0 if f.dir > 0 else f.y0 - f.steps * RuinGraph.STEP_RISE
	for k in int(f.steps):
		# step k counted from the bottom of the flight
		var s_front: float = f.s0 + k * f.run if f.dir > 0 else f.s0 + length - k * f.run
		var s_mid: float = s_front + f.run * 0.5 * f.dir
		var at := _along(path, s_front)
		var mid := _along(path, s_mid)
		var up_dir: Vector3 = (mid[0] - at[0])
		up_dir.y = 0.0
		up_dir = up_dir.normalized() if up_dir.length() > 0.001 else Vector3(mid[1]) * f.dir
		var right := up_dir.cross(Vector3.UP).normalized()
		var top := foot + (k + 1) * RuinGraph.STEP_RISE
		var base := foot - 0.3                                   # sink a little under the floor
		var tread := top - RuinGraph.STEP_RISE
		# the block under the step (stretched to the flight's foot), then the chamfered tread on top
		_kit("stair_step", Transform3D(Basis(right * width, Vector3.UP * (tread - base), -up_dir * 1.12), Vector3(at[0].x, base, at[0].z)), "none")
		_kit("stair_tread", Transform3D(Basis(right * width, Vector3.UP, -up_dir), Vector3(at[0].x, tread, at[0].z)), "none")


## Position and level tangent at a distance along a path (measured on the ground plan).
static func _along(path: PackedVector3Array, sd: float) -> Array:
	var done := 0.0
	for i in range(1, path.size()):
		var a := Vector2(path[i - 1].x, path[i - 1].z)
		var b := Vector2(path[i].x, path[i].z)
		var d := a.distance_to(b)
		if done + d >= sd or i == path.size() - 1:
			var t := clampf((sd - done) / maxf(d, 0.0001), 0.0, 1.0)
			var tg := Vector3(b.x - a.x, 0, b.y - a.y).normalized()
			return [path[i - 1].lerp(path[i], t), tg]
		done += d
	return [path[0], Vector3.FORWARD]


# ---------------- light ----------------
