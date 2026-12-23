extends RefCounted
class_name LevelTheme
## Per-floor look: wall/floor textures, lighting, fog, torch colour and which
## kinds of rooms (and therefore props) show up. A floor never repeats the
## previous floor's theme.

const THEMES := [
	{
		"id": "sandstone", "name": "Sandstone Halls", "wall_decals": [0, 1, 2, 7], "floor_decals": [0],
		"atlas": "res://assets/tileset_atlas.png", "normal": "res://assets/tileset_atlas_n.png", "emission": "",
		"ambient": Color(0.42, 0.36, 0.5), "ambient_energy": 0.22,
		"fog": Color(0.05, 0.04, 0.09), "fog_density": 0.045, "bg": Color(0.01, 0.008, 0.015),
		"torch": Color(1.0, 0.62, 0.3), "flame": Color(1, 1, 1),
		"crystal": 1, "banner": 0, "stone": Color(1.0, 0.92, 0.8),
		"roles": {"storeroom": 3.0, "ruins": 2.0, "shrine": 1.0, "ossuary": 1.0, "crystal_garden": 1.0, "plain": 1.5},
		"wall_decor": ["banner"],
	},
	{
		"id": "amethyst", "name": "Amethyst Caverns", "wall_decals": [0, 1], "floor_decals": [0],
		"atlas": "res://assets/themes/amethyst.png", "normal": "res://assets/themes/amethyst_n.png", "emission": "res://assets/themes/amethyst_e.png",
		"ambient": Color(0.4, 0.33, 0.5), "ambient_energy": 0.2, "glow": 1.0,
		"fog": Color(0.07, 0.03, 0.11), "fog_density": 0.05, "bg": Color(0.015, 0.006, 0.025),
		"torch": Color(1.0, 0.58, 0.55), "flame": Color(1.0, 0.85, 1.25),
		"crystal": 0, "banner": 3, "stone": Color(0.85, 0.78, 1.0),
		"roles": {"crystal_garden": 4.0, "ruins": 1.5, "fungal": 1.0, "storeroom": 1.0, "plain": 1.0},
		"wall_decor": ["wall_crystals"],
	},
	{
		"id": "grotto", "name": "Mossy Grotto", "wall_decals": [0, 2, 4, 4, 5, 5, 7], "floor_decals": [0, 2, 2, 3],
		"atlas": "res://assets/themes/grotto.png", "normal": "res://assets/themes/grotto_n.png", "emission": "",
		"ambient": Color(0.3, 0.44, 0.34), "ambient_energy": 0.24,
		"fog": Color(0.03, 0.07, 0.045), "fog_density": 0.055, "bg": Color(0.006, 0.014, 0.008),
		"torch": Color(1.0, 0.72, 0.38), "flame": Color(1, 1, 1),
		"crystal": 2, "banner": 2, "stone": Color(0.85, 0.95, 0.82),
		"roles": {"fungal": 4.0, "ruins": 2.0, "storeroom": 1.0, "crystal_garden": 1.0, "plain": 1.0},
		"wall_decor": ["vines"],
	},
	{
		"id": "ember", "name": "Ember Depths", "wall_decals": [0, 1], "floor_decals": [0],
		"atlas": "res://assets/themes/ember.png", "normal": "res://assets/themes/ember_n.png", "emission": "res://assets/themes/ember_e.png",
		"ambient": Color(0.52, 0.38, 0.3), "ambient_energy": 0.34, "glow": 1.1,      # brighter (KAN-21)
		"fog": Color(0.13, 0.05, 0.03), "fog_density": 0.036, "bg": Color(0.03, 0.01, 0.005),
		"torch": Color(1.0, 0.62, 0.34), "flame": Color(1.15, 0.8, 0.7),
		"crystal": 3, "banner": 0, "stone": Color(0.75, 0.62, 0.58),
		"roles": {"shrine": 2.0, "ruins": 2.5, "crystal_garden": 1.5, "storeroom": 1.0, "ossuary": 1.0, "plain": 1.0},
		"wall_decor": ["banner"],
	},
	{
		"id": "frost", "name": "Frost Vault", "wall_decals": [0, 1, 2], "floor_decals": [0, 3],
		"atlas": "res://assets/themes/frost.png", "normal": "res://assets/themes/frost_n.png", "emission": "",
		"ambient": Color(0.38, 0.48, 0.66), "ambient_energy": 0.28,
		"fog": Color(0.05, 0.07, 0.12), "fog_density": 0.05, "bg": Color(0.008, 0.012, 0.025),
		"torch": Color(0.75, 0.85, 1.0), "flame": Color(0.6, 0.95, 1.6),
		"crystal": 1, "banner": 1, "stone": Color(0.82, 0.92, 1.05),
		"roles": {"crystal_garden": 2.0, "storeroom": 2.0, "shrine": 1.5, "ruins": 1.5, "plain": 1.0},
		"wall_decor": ["wall_crystals", "banner"],
	},
	{
		"id": "crypt", "name": "Bone Crypt", "wall_decals": [0, 1, 2, 5], "floor_decals": [0],
		"atlas": "res://assets/themes/crypt.png", "normal": "res://assets/themes/crypt_n.png", "emission": "",
		"ambient": Color(0.4, 0.42, 0.34), "ambient_energy": 0.22,
		"fog": Color(0.045, 0.05, 0.035), "fog_density": 0.05, "bg": Color(0.01, 0.012, 0.008),
		"torch": Color(0.6, 1.0, 0.55), "flame": Color(0.55, 1.3, 0.6),
		"crystal": 2, "banner": 3, "stone": Color(0.95, 0.93, 0.85),
		"roles": {"ossuary": 4.0, "shrine": 2.0, "storeroom": 1.0, "ruins": 1.0, "plain": 1.0},
		"wall_decor": ["banner"],
	},
]


## The run's fixed route: each environment lasts FLOORS_PER_ENV floors, in this order.
const ROUTE := ["sandstone", "grotto", "amethyst", "crypt", "frost", "ember"]
const FLOORS_PER_ENV := 2
## The run's last floor: its mirror leads to the island and the last boss (Dungeon._ready_island; Drayton, Dec 23 2026), and the
## mirror there ends the run (Drayton, Dec 22 2026: "for now", instead of going on to
## the unfinished floors 7-12, which mix every enemy together). Set it back to ROUTE_FLOORS for the whole route.
const LAST_FLOOR := 6
const ROUTE_FLOORS := 12         # every floor on the route; the dev tools can still start on 7-12
## Floor bosses (Drayton, Dec 20 2026: "each set of 2 floors should have a boss at the end that ensures the player
## understands certain core mechanics", each "a more complex version of an existing enemy on the floor"): the
## environment's second floor ends in a fighting pit (RuinGraph.boss_exit) with this boss in it (Dungeon.BOSS_SCENES).
## An area can have several (Drayton, Dec 22 2026: "the 3 sandstone bosses"): a run meets one of them, drawn from the
## floor's seed, so a rebuilt floor keeps its boss.
const BOSSES := {"sandstone": ["scarab_boss", "sentry_boss", "burrower_boss"], "grotto": ["toad_boss", "hydra_boss", "puffer_boss"], "amethyst": ["geodeback_boss", "opalbuster_boss", "wisp_boss"]}

## The last floor's fight you on the island beyond its mirror (BossIsland), not in a pit.
const ISLAND_BOSSES: Array = BOSSES.amethyst

## The boss at the end of floor f in environment `env` ("" if none); `pick` (the floor's seed) chooses among several.
static func boss_for(env: String, f: int, pick: int = 0) -> String:
	var all: Array = BOSSES.get(env, [])
	if all.is_empty() or f % FLOORS_PER_ENV != 0:
		return ""
	return String(all[posmod(hash(pick), all.size())])

## Theme index for a floor on the route.
static func for_floor(f: int) -> int:
	var id: String = ROUTE[clampi((f - 1) / FLOORS_PER_ENV, 0, ROUTE.size() - 1)]
	for i in THEMES.size():
		if THEMES[i].id == id:
			return i
	return 0


static func pick(previous: int, rng: RandomNumberGenerator) -> int:
	var choices: Array = range(THEMES.size())
	choices.erase(previous)
	return choices[rng.randi_range(0, choices.size() - 1)]


## Swap the tile kit's textures and set up the environment for theme `t`.
static func apply(t: Dictionary, grid: GridMap, env: Environment) -> void:
	var lib := grid.mesh_library
	var done := {}
	for id in lib.get_item_list():
		var mesh := lib.get_item_mesh(id)
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null or done.has(mat):
				continue
			done[mat] = true
			_texture_tiles(mat, t)
	if env:
		env.ambient_light_color = t.ambient
		env.ambient_light_energy = t.ambient_energy
		env.fog_light_color = t.fog
		env.fog_density = t.fog_density
		env.background_color = t.bg


static func _texture_tiles(mat: StandardMaterial3D, t: Dictionary) -> void:
	mat.albedo_texture = load(t.atlas)
	mat.normal_texture = load(t.normal)
	mat.normal_enabled = true
	if t.emission != "":
		mat.emission_enabled = true
		mat.emission_texture = load(t.emission)
		mat.emission = Color.BLACK
		mat.emission_energy_multiplier = float(t.get("glow", 1.2))
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	else:
		mat.emission_enabled = false


## A copy of the tile kit with its own material in theme `t` (sandbox: one per test room).
static func themed_library(base: MeshLibrary, t: Dictionary) -> MeshLibrary:
	var lib := MeshLibrary.new()
	var mats := {}
	for id in base.get_item_list():
		lib.create_item(id)
		lib.set_item_name(id, base.get_item_name(id))
		var mesh := base.get_item_mesh(id)
		if mesh:
			var copy := mesh.duplicate() as Mesh
			for si in copy.get_surface_count():
				var src := mesh.surface_get_material(si) as StandardMaterial3D
				if src == null:
					continue
				if not mats.has(src):
					var m := src.duplicate() as StandardMaterial3D
					_texture_tiles(m, t)
					mats[src] = m
				copy.surface_set_material(si, mats[src])
			lib.set_item_mesh(id, copy)
		lib.set_item_mesh_transform(id, base.get_item_mesh_transform(id))
		lib.set_item_shapes(id, base.get_item_shapes(id))
	return lib


static func pick_role(t: Dictionary, rng: RandomNumberGenerator) -> String:
	var roles: Dictionary = t.roles
	var total := 0.0
	for k in roles:
		total += roles[k]
	var roll := rng.randf() * total
	for k in roles:
		roll -= roles[k]
		if roll <= 0.0:
			return k
	return "plain"
