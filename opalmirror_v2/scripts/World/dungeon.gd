extends Node3D
## Main scene: builds a new random floor every time it loads, then wires up the
## player, HUD, enemies, loot and the exit.

const FightDeck := preload("res://scripts/World/fight_deck.gd")
const ENEMY_SCENES := {
	"opalbuster": preload("res://scenes/enemies/opalbuster.tscn"),
	"geodeback": preload("res://scenes/enemies/geodeback.tscn"),
	"wisp": preload("res://scenes/enemies/crystal_wisp.tscn"),
	"scarab": preload("res://scenes/enemies/sand_scarab.tscn"),
	"sentry": preload("res://scenes/enemies/sand_sentry.tscn"),
	"burrower": preload("res://scenes/enemies/dune_burrower.tscn"),
	"puffer": preload("res://scenes/enemies/spore_puffer.tscn"),
	"lasher": preload("res://scenes/enemies/vine_lasher.tscn"),
	"toad": preload("res://scenes/enemies/toad_leaper.tscn"),
}
## Floor bosses (LevelTheme.BOSSES): never in the spawn pools, only in their arena or from the F1 menu.
const BOSS_SCENES := {
	"sentry_boss": preload("res://scenes/enemies/sentry_boss.tscn"),
	"geodeback_boss": preload("res://scenes/enemies/geodeback_boss.tscn"),
	"scarab_boss": preload("res://scenes/enemies/scarab_boss.tscn"),
	"puffer_boss": preload("res://scenes/enemies/puffer_boss.tscn"),
	"burrower_boss": preload("res://scenes/enemies/burrower_boss.tscn"),
	"toad_boss": preload("res://scenes/enemies/toad_boss.tscn"),
	"opalbuster_boss": preload("res://scenes/enemies/opalbuster_boss.tscn"),
	"hydra_boss": preload("res://scenes/enemies/hydra_boss.tscn"),
	"wisp_boss": preload("res://scenes/enemies/wisp_boss.tscn"),
}
const Package := preload("res://scripts/World/package.gd")
const ReflectionStand := preload("res://scripts/World/reflection_stand.gd")
const Workbench := preload("res://scripts/World/workbench.gd")
const PORTAL_SCENE := preload("res://scenes/world/exit_portal.tscn")
const FightWarm := preload("res://scripts/World/fight_warm.gd")
const POTION_SCENE := preload("res://scenes/pickups/potion.tscn")
const SHARD_SCENE := preload("res://scenes/pickups/shard.tscn")
const COIN_SCENE := preload("res://scenes/pickups/coin.tscn")
const CHEST_SCENE := preload("res://scenes/world/chest.tscn")
const CHEST_RULE_ROOM := 0.75     # chance the chest goes to a room with a chest rule, when the floor has one

# MeshLibrary item ids (assets/tileset.tres)
const TILE_WALL := 0
const TILE_CORNER_OUT := 1   # walls on two adjacent sides
const TILE_FLOOR := 2
const TILE_CORNER_IN := 3    # ceiling bevel where two walls meet at a convex corner

## Optional fixed seed for debugging a specific layout (-1 = random).
@export var debug_seed: int = -1

@onready var nav_region: NavigationRegion3D = $NavigationRegion3D
@onready var grid: GridMap = $NavigationRegion3D/GridMap
@onready var entities: Node3D = $Entities
@onready var player: Player = $Player
var hud = null   # the HUD lives outside the low-res world viewport (see game_root.tscn)
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")

var gen := DungeonGenerator.new()
var theme: Dictionary = {}
var dresser := LevelDresser.new()
const ROOM_HEIGHT := 6.0          # sandbox hub ceiling (corridors stay at the tile kit's 3.75 m)
const ROOM_HEIGHT_RANGE := Vector2(5.0, 8.0)   # other rooms: varies, bigger rooms tend taller
var tall_rooms: Dictionary = {}    # room index -> ceiling height: high-ceiling rooms
var vault_room := -1               # this floor's treasure room: a tall shaft with a jump puzzle
var vault: JumpPuzzle = null
var splits: Dictionary = {}        # room index -> RoomLayout (archetype: levels, ramps, perches...)
var cell_level: Dictionary = {}    # cell -> floor height (raised / sunken / ramp middle)
var room_base: Dictionary = {}     # room -> its floor height (rooms sit at different heights)
var corridor_y: Dictionary = {}    # corridor cell -> floor height
var corridor_ramps: Dictionary = {} # corridor stair cells (same format as RoomLayout ramps)
var corridor_ceil: Dictionary = {}  # corridor cell -> ceiling height, where it climbs (flat, over the top of the climb)
var deck_level: Dictionary = {}    # cell -> deck top (walkways over open floor; the floor stays at cell_level)
## Chance a wisp (the ranged enemy) starts up on a deck when its room has one.
const DECK_RANGED_CHANCE := 0.7
var _rebake_pending := false
var _enemies_alive := 0
var _enemies_dead := 0
var _portal = null
var _leaving := false
# ---- full clear: kill everything (Splitting minions too) for a chest at the mirror,
# better the faster you were. The clock runs from spawn and stops while the game is
# paused (every menu pauses). The big map doesn't stop it.
const PAR_BASE := 15.0         # s
const PAR_PER_ENEMY := 5.5     # s per enemy the floor starts with
const PAR_PER_ROOM := 4.0      # s per room
const PAR_FLOOR_TIGHTEN := 0.04  # par shrinks 4% per floor (you get stronger and faster)...
const PAR_FLOOR_MIN := 0.65      # ...down to 65%
const SILVER_MULT := 1.6       # silver up to this x par; any slower full clear is bronze
const CLEAR_LOG := "user://clear_times.csv"   # every full clear, for tuning par
## Opening the vault chest pushes both chest deadlines back, so the vault is never a
## time loss if you're quick at it (and nothing pauses, so nothing to exploit).
const VAULT_BONUS_BASE := 25.0
const VAULT_BONUS_PER_FLOOR := 2.5
const VAULT_BONUS_MAX := 45.0
var _bonus := 0.0
var _par_enemies := 0
const CLEAR_COLORS := {"opal": Color(0.62, 0.9, 1.0), "gold": Color(1.0, 0.85, 0.4), "silver": Color(0.82, 0.88, 1.0), "bronze": Color(0.85, 0.58, 0.38)}
var _clear_t := 0.0
var _par := 60.0
var _cleared := false
# ---- great rooms: shard trails, a high cache, an ambush on entry, sometimes launch vents ----
const AMBUSH_DROP := 3.5           # enemies drop in from this high
const VENT_CHANCE := 0.5           # each great room's random twist: launch vents
var _room_of: Dictionary = {}      # cell -> room index
var _ambush_left: Dictionary = {}  # great room -> ambushers still alive (-1 = not triggered yet)


## The place is built and everything in it stands (the title screen waits for it behind its menu).
signal stood
var standing := false

func _ready() -> void:
	await _build_place()
	standing = true
	stood.emit()
	Game.loading.uncover()


func _build_place() -> void:
	add_to_group("Dungeon")
	hud = get_tree().get_first_node_in_group("HUD")
	if hud == null:   # running dungeon.tscn directly (F6): make our own HUD
		hud = HUD_SCENE.instantiate()
		add_child(hud)
	await Game.loading.breathe(0.03)
	if Game.hub:
		await _ready_hub()
		return
	if not Game.practice.is_empty() and not Game.island:
		await _ready_practice()
		return
	if (Game.sandbox and Game.sandbox_ruin) or (not Game.sandbox and Game.ruin_floors):
		if Game.island:
			await _ready_island()
		else:
			await _ready_ruin()
		return
	if Game.sandbox and Game.sandbox_great != "":
		gen.make_sandbox_great(Game.sandbox_great == "vertical_shaft")
	elif Game.sandbox:
		gen.make_sandbox_hub()
	else:
		var seed_value := debug_seed
		if Game.replay_seed >= 0:     # dev: rebuild this floor's layout (Game.replay_floor)
			seed_value = Game.replay_seed
		gen.generate(Game.floor_num, seed_value)
		# never ship a 1-room floor, and make sure one room is roomy enough for the vault
		for k in 30:
			if gen.rooms.size() >= 3 and not _vault_candidates().is_empty():
				break
			gen.generate(Game.floor_num)
		Game.floor_seed = gen.last_seed
	_pick_tall_rooms()
	# floor theme: textures, light, fog (never the same as the previous floor)
	var ti := Game.sandbox_theme if Game.sandbox else LevelTheme.for_floor(Game.floor_num)
	if Game.replay_seed >= 0 and Game.floor_theme >= 0 and not Game.sandbox:
		ti = Game.floor_theme       # a rebuilt floor keeps its theme too
	Game.replay_seed = -1
	Game.floor_theme = ti
	Game.last_theme = ti
	theme = LevelTheme.THEMES[ti]
	Sfx.play_ambience(String(theme.get("id", "")))
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	LevelTheme.apply(theme, grid, we.environment if we else null)
	PropMesh.set_theme(theme)
	# corridors after the theme is set: they use its materials
	gen.find_chamfers()                 # diagonal walls at rooms' outer corners
	_build_corridors()
	var cell_h := {}      # cell -> its room's ceiling height (where rooms touch)
	for i in tall_rooms:
		for c in gen.room_cells[i]:
			cell_h[c] = tall_rooms[i]
	for i in tall_rooms:
		# sandbox rooms each show off a theme: build their walls in it
		var rt: int = DungeonGenerator.SANDBOX_ROOMS[i - 1][3] if Game.sandbox and i > 0 else -1
		PropMesh.set_theme(LevelTheme.THEMES[rt] if rt >= 0 else theme)
		var lay: Dictionary = {}
		if splits.has(i):
			lay = {"levels": splits[i].levels, "ramps": splits[i].ramps, "round": splits[i].round_cells,
				"decks": splits[i].decks, "rails": splits[i].rails, "posts": splits[i].posts,
				"deck_ramps": splits[i].deck_ramps, "plats": splits[i].plats}
		# each room is built at 0 under a holder lifted to its base height
		var b := float(room_base.get(i, 0.0))
		var holder := Node3D.new()
		holder.position.y = b
		nav_region.add_child(holder)
		var ceil_holder := Node3D.new()
		ceil_holder.position.y = b
		add_child(ceil_holder)
		var door_y := {}
		for c: Vector2i in gen.room_cells[i]:
			for d: Vector2i in DungeonGenerator.DIRS4:
				var n: Vector2i = c + d
				if gen.cells.has(n) and not gen.room_cells[i].has(n):
					door_y[n] = float(cell_level.get(n, 0.0)) - b
		var room_theme: Dictionary = LevelTheme.THEMES[rt] if rt >= 0 else theme
		var style := "cave" if CAVE_THEMES.has(String(room_theme.id)) else "angled"
		var rbody := TallRoom.build(holder, gen, i, cell_to_world, grid.scale.x, tall_rooms[i], cell_h, lay, ceil_holder, door_y, style)
		if i == vault_room:
			rbody.add_to_group("NoHook")      # vault walls / ceiling: hook-proof (rings only)
			if rbody.has_meta("ceiling"):
				(rbody.get_meta("ceiling") as Node).add_to_group("NoHook")
	PropMesh.set_theme(theme)
	if vault:
		vault.build(nav_region, Color(theme.torch))
		_block_vault_cells()
	# torches, props and wall decor (marks solid props in gen.blocked, so do it before spawning)
	dresser.gen = gen
	dresser.theme = theme
	dresser.rng = gen.rng
	dresser.parent = entities
	dresser.to_world = cell_to_world
	dresser.s = grid.scale.x
	dresser.tall_rooms = tall_rooms
	dresser.vault_room = vault_room
	dresser.room_base = room_base
	dresser.shaft_rooms = _shafts
	for i in splits:
		for c in splits[i].ramps:
			dresser.ramp_cells[c] = true
		for c in (splits[i] as RoomLayout).void_cells:
			dresser.void_cells[c] = true
		dresser.layout_rooms[i] = true
	dresser.solid_parent = nav_region   # solid things must sit under the nav region to be baked
	if Game.sandbox:
		_theme_sandbox_rooms()
	dresser.dress(Game.sandbox)
	_dress_layouts()
	_dress_great_rooms()
	_dress_shafts()
	_dress_alcoves()
	_place_merchant()

	# Player goes in first so enemies can find them.
	player.global_position = cell_to_world(gen.centers[gen.start_room]) + Vector3(0.75, 1.1, 0.75)
	if not Game.sandbox:
		_face_player_toward_exit()
		_spawn_exit()
		_spawn_enemies()
		_spawn_loot()
		_spawn_chests()

	player.died.connect(_on_player_died)
	player.damaged.connect(hud.flash_damage)
	player.health_component.health_changed.connect(hud.set_health)
	hud.set_health(player.health_component.health, player.health_component.MaxHealth)
	if Game.sandbox and vault:
		_spawn_vault_chest()
	if Game.sandbox:
		hud.set_sandbox()
		hud.setup_minimap(gen, grid, null, true)
		hud.show_message("SANDBOX\n%s" % theme.name)
	else:
		hud.set_floor(Game.floor_num)
		hud.set_mirror(_enemies_alive, _cleared)
		hud.setup_minimap(gen, grid, _portal, false)
		hud.show_message("Floor %d\n%s" % [Game.floor_num, theme.name])

	# GridMap builds its collision on the next frame; bake navigation after that.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_bake_navigation()


# ---------------- level geometry ----------------

const ROT_ANGLES := [0.0, PI / 2.0, PI, -PI / 2.0]

func _rot(v: Vector2i, a: float) -> Vector2i:
	return Vector2i(roundi(v.x * cos(a) + v.y * sin(a)), roundi(-v.x * sin(a) + v.y * cos(a)))

func _orient(a: float) -> int:
	return grid.get_orthogonal_index_from_basis(Basis(Vector3.UP, a))

## Picks the right kit piece + rotation for every floor cell based on which
## neighbours are empty. (Wall piece's wall faces local -Z; corner-out has
## walls on local -Z and +X; corner-in's bevel sits at the +X/-Z corner.)
## Every room has a high ceiling (ROOM_HEIGHT) so there's room to wall-jump in a
## fight; corridors stay low. Each floor's vault (treasure room) is taller still,
## with a jump puzzle up to its chest. In the sandbox the storeroom is the vault,
## for the floor picked in the F1 panel.
func _pick_tall_rooms() -> void:
	_shafts.clear()
	tall_rooms.clear()
	splits.clear()
	cell_level.clear()
	deck_level.clear()
	vault_room = -1
	vault = null
	for i in gen.rooms.size():
		# 5-8 m: a size-based lean plus some randomness
		var size_k := clampf((gen.room_cells[i].size() - 30.0) / 110.0, 0.0, 1.0)
		var hgt := lerpf(ROOM_HEIGHT_RANGE.x, ROOM_HEIGHT_RANGE.y, size_k * 0.6 + gen.rng.randf() * 0.4)
		tall_rooms[i] = ROOM_HEIGHT if Game.sandbox and i == 0 else snappedf(hgt, 0.25)
	var vault_floor := Game.floor_num
	if Game.sandbox:
		if Game.sandbox_great == "" and JumpPuzzle.room_fits(gen, 1):
			vault_room = 1
		vault_floor = Game.sandbox_vault_floor
	else:
		# the roomiest candidate: vaults want space for leaps across the shaft
		var best := 0
		for i in _vault_candidates():
			var sc := JumpPuzzle.room_score(gen, i)
			if sc > best:
				best = sc
				vault_room = i
	_add_recesses()
	_pick_split_levels()
	_assign_heights()
	if vault_room < 0:
		return
	vault = JumpPuzzle.new()
	var has_blink: bool = "blink" in Game.stats.spells or Game.bag.any(func(item):
		return item != null and item.kind == "scroll" and item.type == "blink")
	vault.plan(gen, vault_room, vault_floor, cell_to_world, grid.scale.x, gen.rng, Game.player_class, has_blink)
	if vault.ok:
		tall_rooms[vault_room] = maxf(vault.height, ROOM_HEIGHT)
	else:
		vault_room = -1
		vault = null


## Something fell into an abyss: the player loses some health and is put back where
## they last stood; enemies are gone for good.
func _on_void_entered(body: Node3D) -> void:
	if body is Player:
		if island:                                 # (where you last stood may have fallen away, or hold a crystal by now)
			(body as Player)._safe_pos = island.safe_spot(body.global_position,
					_boss_enemy.global_position if is_instance_valid(_boss_enemy) else Vector3.INF)
		(body as Player).void_out(0.0 if Game.hub else VOID_DAMAGE)      # (a fall in the hub costs only time)
	elif body.is_in_group("Enemy") and body.get("health_component") != null:
		var hc = body.get("health_component")
		hc.clear_invuln()
		hc.damage(Attack.new(999999.0, null, 0.0))


## Shaped walls: alcoves cut back into some rooms' walls (2 cells wide, 1-2 deep), where
## there's solid rock behind - never next to another room or corridor. Some hold a little
## loot. Not in the start / exit rooms, the vault or the sandbox.
var _alcoves: Array = []      # [room, inner cell] for loot

func _add_recesses() -> void:
	_alcoves.clear()
	if Game.sandbox:
		return
	for i in gen.rooms.size():
		if i == gen.start_room or i == gen.exit_room or i == vault_room or gen.rng.randf() > 0.55:
			continue
		var own: Dictionary = gen.room_cells[i]
		var want := gen.rng.randi_range(1, 3)
		var edge: Array = []
		for c in own:
			for d in DungeonGenerator.DIRS4:
				if not gen.cells.has(c + d):
					edge.append([c, d])
		edge.shuffle()
		for e in edge:
			if want <= 0:
				break
			var c: Vector2i = e[0]
			var d: Vector2i = e[1]
			var side := Vector2i(d.y, d.x)
			# the wall must run straight here (both cells along it are this room's, walled)
			if not own.has(c + side) or gen.cells.has(c + side + d):
				continue
			var depth := gen.rng.randi_range(1, 2)
			var cut: Array = []
			for k in range(1, depth + 1):
				cut.append(c + d * k)
				cut.append(c + side + d * k)
			var ok := true
			for q in cut:
				if q.x < 1 or q.y < 1 or q.x >= DungeonGenerator.GRID_W - 1 or q.y >= DungeonGenerator.GRID_H - 1:
					ok = false
				for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
					var nb: Vector2i = q + dd
					if gen.cells.has(nb) and not own.has(nb):
						ok = false          # another room / corridor right behind: keep the rock
			if not ok:
				continue
			for q in cut:
				own[q] = true
				gen.cells[q] = true
			var r: Rect2i = gen.rooms[i]
			for q in cut:
				r = r.expand(q).expand(q + Vector2i.ONE)
			gen.rooms[i] = r
			_alcoves.append([i, cut[cut.size() - 1]])
			want -= 1


## Room archetypes (RoomLayout): column forests, sunken arenas, split-level halls,
## terraced caverns. Not in the start room, exit room, vault or sandbox hub; some
## rooms stay flat. Ramps, stairs and jump-only perches are kept clear of props/spawns.
const LAYOUT_WEIGHTS := {"flat": 0.07, "column_forest": 0.06, "sunken_arena": 0.08, "split_hall": 0.07,
	"terraced": 0.06, "spiral": 0.05, "central_abyss": 0.07, "pillar_gauntlet": 0.06, "asym_pillars": 0.05, "overlapping": 0.06,
	"descending_pits": 0.05, "ramp_playground": 0.05, "floating_islands": 0.05, "broken_bridge": 0.05, "wall_run": 0.04,
	"mezzanine": 0.07, "courtyard": 0.06}
## Great rooms (big, floor 2+) pick from these instead.
const GREAT_WEIGHTS := {"grand_atrium": 0.35, "descending_pits": 0.2, "broken_bridge": 0.2, "courtyard": 0.15,
	"floating_islands": 0.1}
const VOID_DAMAGE := 0.5       # fraction of max health for falling into an abyss

func _pick_split_levels() -> void:
	Enemy.pit_spots.clear()
	# a Vertical Shaft on some floors: a medium room with a dead-end neighbour to lift
	if not Game.sandbox and Game.floor_num >= 2 and gen.rng.randf() < SHAFT_CHANCE:
		var cands: Array = []
		for i in gen.rooms.size():
			var r: Rect2i = gen.rooms[i]
			if i == gen.start_room or i == gen.exit_room or i == vault_room or gen.shapes[i] != "rect":
				continue                # the platform ring follows a rectangle's walls
			if r.size.x < 8 or r.size.y < 8 or r.size.x > 16 or r.size.y > 16:
				continue
			if gen.room_cells[i].size() != r.size.x * r.size.y - 4:
				continue                # a plain rectangle (no cuts or notches) for the platform ring
			var top := _shaft_top(i)
			if top >= 0 and _link_count(i) == 2:      # one way in, one way out
				cands.append([i, top])
		if not cands.is_empty():
			var pick: Array = cands[gen.rng.randi_range(0, cands.size() - 1)]
			_shafts[pick[0]] = pick[1]
	for i in gen.rooms.size():
		if i == gen.start_room or i == gen.exit_room or i == vault_room or (Game.sandbox and i == 0):
			continue
		# weighted pick; if it doesn't fit, try the others in random order
		var order: Array = []
		var r := gen.rng.randf()
		var great := gen.shapes[i] == "great"
		if _shafts.has(i):
			continue                    # a Vertical Shaft: built later, once the heights are known
		var table: Dictionary = GREAT_WEIGHTS if great else LAYOUT_WEIGHTS
		for k in table:
			r -= float(table[k])
			if r <= 0.0:
				order.append(k)
				break
		if great:
			# the other big archetypes next, in random order
			var big: Array = RoomLayout.GREAT_KINDS.duplicate()
			big.shuffle()
			for k in big:
				if not order.has(k):
					order.append(k)
		if Game.sandbox:
			# the F1 room picker, or a mix (each test room a different type)
			order = [Game.sandbox_layout if Game.sandbox_layout != "" else RoomLayout.KINDS[i % RoomLayout.KINDS.size()]]
			if Game.sandbox_great == "vertical_shaft":
				if i == 1:
					var st := _shaft_top(i)
					if st >= 0:
						_shafts[i] = st
				continue
			if Game.sandbox_great != "":
				if not great:
					continue            # the big-room test: only the great room gets a type
				order = [Game.sandbox_great]
		if order.is_empty() or order[0] == "flat":
			continue
		# fallbacks: the others in random order, the two that fit almost anywhere last
		var rest: Array = RoomLayout.KINDS.duplicate()
		rest.erase("column_forest")
		rest.erase("asym_pillars")
		rest.shuffle()
		rest.append_array(["asym_pillars", "column_forest"])
		for k in rest:
			if not order.has(k):
				order.append(k)
		var lay: RoomLayout = null
		for k in order:
			var depth := maxi(2, Game.sandbox_vault_floor) if Game.sandbox else Game.floor_num
			var cand := RoomLayout.new(gen, i, depth, gen.rng)
			if cand.build(k):
				lay = cand
				break
		if lay == null:
			continue
		splits[i] = lay
		# headroom: 3.75 m over the highest floor you fight on, 2.5 m over the tallest top
		tall_rooms[i] = maxf(float(tall_rooms[i]), maxf(lay.max_walk() + 3.75, lay.max_top() + 2.5))
		for c in lay.levels:
			cell_level[c] = lay.levels[c]
		for c in lay.ramps:
			cell_level[c] = (float(lay.ramps[c].lo) + float(lay.ramps[c].hi)) * 0.5
			gen.blocked[c] = true
			gen.reserved[c] = true
		for c in lay.perch:
			gen.blocked[c] = true
			gen.reserved[c] = true
		for c in lay.void_cells:
			gen.blocked[c] = true
			gen.reserved[c] = true
		for c in lay.decks:
			deck_level[c] = lay.decks[c]
			gen.reserved[c] = true          # nothing tall under a deck (the floor stays walkable)
		# spots over pits and chasms, at walkway height, for the wisps to hover out to
		for c in lay.own:
			if lay.void_cells.has(c) or (not lay.perch.has(c) and not lay.ramps.has(c) and lay.h(c) < -1.0):
				var w := cell_to_world(c)
				Enemy.pit_spots.append(Vector3(w.x, 0.0, w.z))
		# the foot and top of every ramp stay clear too
		for c in lay.ramps:
			var u: Vector2i = lay.ramps[c].u
			for e in [c + u, c - u]:
				if not lay.ramps.has(e) and gen.room_cells[i].has(e):
					gen.reserved[e] = true


# ---------------- rooms at different heights ----------------
# Each room gets a base height (steps of 1.5 m; the span grows with depth). Corridors
# (almost always room-to-room) either climb with stairs on a straight run, or stay at
# the higher room's height and arrive at a raised doorway in the lower room: a landing
# with stairs down, or (some) step blocks you mantle up. Rooms are built at 0 and
# lifted (holders in the build loop); cell_level / deck_level hold absolute heights.

const HEIGHT_STEP := 1.5
## Floor themes whose rooms get rough cave walls (the rest: clean angled ones).
const CAVE_THEMES := ["amethyst", "grotto", "ember"]
const SHAFT_CHANCE := 0.5          # a floor (2+) gets a Vertical Shaft

## How high a Vertical Shaft climbs.
static func shaft_height(f: int) -> float:
	return 18.0 if f <= 3 else (24.0 if f <= 6 else 30.0)
var _shafts: Dictionary = {}       # shaft room -> the room its high doorway leads to
const CLIMB_CHANCE := 0.0          # corridors stay flat (stairs in them broke your stride); they climb only
								   # into the vault or where a raised doorway won't fit, under a high flat ceiling
const JUMP_ONLY_CHANCE := 0.3      # a raised doorway gets step blocks instead of stairs
const STAIR_RISE := 1.0            # corridor stairs: up to 1 m per 1.5 m cell

## How far apart (lowest to highest room) a floor's rooms can be.
static func height_span(f: int) -> float:
	if f <= 1:
		return 3.0
	if f <= 3:
		return 4.5
	if f <= 5:
		return 6.0
	if f <= 7:
		return 9.0
	return 12.0


func _assign_heights() -> void:
	room_base.clear()
	corridor_y.clear()
	corridor_ramps.clear()
	corridor_ceil.clear()
	for i in gen.rooms.size():
		room_base[i] = 0.0
	if Game.sandbox and _shafts.is_empty():
		return                          # the sandbox stays level (except the shaft test)
	var comps := _corridor_comps()
	# base heights: a walk over the room graph from the vault (kept at 0) or the start
	var span := height_span(maxi(2, Game.sandbox_vault_floor) if Game.sandbox else Game.floor_num)
	var steps := int(span / HEIGHT_STEP)
	var root := vault_room if vault_room >= 0 else gen.start_room
	var done := {root: true}
	room_base[root] = 0.0 if vault_room >= 0 else HEIGHT_STEP * gen.rng.randi_range(0, steps)
	var queue: Array = [root]
	while not queue.is_empty():
		var i: int = queue.pop_front()
		for comp in comps:
			if not comp.doors.has(i):
				continue
			for j in comp.doors:
				if done.has(j):
					continue
				var r := gen.rng.randf()
				var delta := -3.0 if r < 0.15 else (-1.5 if r < 0.45 else (0.0 if r < 0.55 else (1.5 if r < 0.85 else 3.0)))
				room_base[j] = clampf(float(room_base[i]) + delta, 0.0, span)
				done[j] = true
				queue.append(j)
	# never a flat floor: even floor 1 asks you to climb somewhere
	var lo := INF
	var hi := -INF
	for i in room_base:
		lo = minf(lo, float(room_base[i]))
		hi = maxf(hi, float(room_base[i]))
	if hi - lo < 0.01 and gen.rooms.size() > 1:
		var pick := gen.exit_room if gen.exit_room != root else (root + 1) % gen.rooms.size()
		room_base[pick] = float(room_base[pick]) + HEIGHT_STEP
	# shafts: at their lower neighbours' level, the top room a full storey or more above
	for sh in _shafts:
		var lowest := INF
		for comp in comps:
			if comp.doors.has(sh):
				for r in comp.doors:
					if r != sh and r != _shafts[sh]:
						lowest = minf(lowest, float(room_base[r]))
		if lowest < INF:
			room_base[sh] = lowest
		var top_h := shaft_height(maxi(2, Game.sandbox_vault_floor) if Game.sandbox else Game.floor_num)
		room_base[_shafts[sh]] = float(room_base[sh]) + top_h
	# corridors
	for comp in comps:
		var rs: Array = comp.doors.keys()
		var shaft := -1
		for r in rs:
			if _shafts.has(r):
				shaft = r
		if shaft >= 0:
			# into a shaft: its doorways are its own business (_build_shafts)
			var hs := 0.0
			for r in rs:
				hs = maxf(hs, float(room_base[r]))
			var leads_up: bool = rs.has(_shafts[shaft])
			if not leads_up and rs.size() == 2 and absf(float(room_base[rs[0]]) - float(room_base[rs[1]])) > 0.01 \
					and _climb(comp, rs[0], rs[1]):
				continue
			for c in comp.cells:
				corridor_y[c] = hs
			for r in rs:
				if r != shaft and hs - float(room_base[r]) > 0.01:
					_raise_doorway(r, comp, hs - float(room_base[r]))
			continue
		var hc := 0.0
		for r in rs:
			hc = maxf(hc, float(room_base[r]))
		if rs.is_empty():
			for c in comp.cells:
				corridor_y[c] = 0.0
			continue
		# the vault's puzzle wants its floor clear: corridors into it climb if they can
		var want_climb := gen.rng.randf() < CLIMB_CHANCE or rs.has(vault_room)
		if rs.size() == 2 and absf(float(room_base[rs[0]]) - float(room_base[rs[1]])) > 0.01 \
				and want_climb and _climb(comp, rs[0], rs[1]):
			continue
		for c in comp.cells:
			corridor_y[c] = hc
		var failed := false
		for r in rs:
			var dh := hc - float(room_base[r])
			if dh > 0.01 and not _raise_doorway(r, comp, dh):
				failed = true
		if failed and rs.size() == 2 and _climb(comp, rs[0], rs[1]):
			continue
		if failed:
			push_warning("Dungeon: a raised doorway didn't fit")
	_build_shafts(comps)
	_apply_heights()


## Corridor components: {"cells": [...], "doors": {room: [[room cell, dir into the corridor], ...]}}.
func _corridor_comps() -> Array:
	var room_of := {}
	for i in gen.rooms.size():
		for c in gen.room_cells[i]:
			room_of[c] = i
	var comps: Array = []
	var seen := {}
	for c0 in gen.cells:
		if room_of.has(c0) or seen.has(c0):
			continue
		var cells: Array = []
		var doors := {}
		var stack: Array = [c0]
		seen[c0] = true
		while not stack.is_empty():
			var a: Vector2i = stack.pop_back()
			cells.append(a)
			for d: Vector2i in DungeonGenerator.DIRS4:
				var n: Vector2i = a + d
				if not gen.cells.has(n):
					continue
				if room_of.has(n):
					var r: int = room_of[n]
					if not doors.has(r):
						doors[r] = []
					doors[r].append([n, -d])
				elif not seen.has(n):
					seen[n] = true
					stack.append(n)
		comps.append({"cells": cells, "doors": doors})
	return comps


## A room for a shaft's high doorway to lead to: a neighbour reached only through the
## shaft (so lifting it doesn't strand anything else). -1 if none.
func _shaft_top(i: int) -> int:
	var comps := _corridor_comps()
	var links := {}
	for comp in comps:
		for r in comp.doors:
			links[r] = int(links.get(r, 0)) + 1
	var cands: Array = []
	for comp in comps:
		if comp.doors.has(i) and comp.doors.size() == 2:
			for j in comp.doors:
				if j != i and int(links[j]) == 1 and j != vault_room:
					cands.append(j)
	return cands[gen.rng.randi_range(0, cands.size() - 1)] if not cands.is_empty() else -1


func _link_count(i: int) -> int:
	var n := 0
	for comp in _corridor_comps():
		if comp.doors.has(i):
			n += 1
	return n


## Build each Vertical Shaft now that its doorways' heights are known (else fall back
## to raised doorways in a plain room).
func _build_shafts(comps: Array) -> void:
	for sh in _shafts:
		var b := float(room_base[sh])
		var doors: Array = []
		var by_comp: Array = []
		for comp in comps:
			if not comp.doors.has(sh):
				continue
			var cells: Array = []
			var dh := 0.0
			for e in comp.doors[sh]:
				var m: Vector2i = e[0]
				var dm: Vector2i = e[1]
				dh = maxf(dh, float(corridor_y.get(m + dm, 0.0)) - b)
				if not cells.has(m):
					cells.push_front(m)
			for e in comp.doors[sh]:
				for k in range(1, 3):
					var q: Vector2i = (e[0] as Vector2i) - (e[1] as Vector2i) * k
					if gen.room_cells[sh].has(q) and not cells.has(q):
						cells.append(q)
			doors.append({"cells": cells, "dh": dh})
			by_comp.append([comp, dh])
		var lay := RoomLayout.new(gen, sh, Game.floor_num, gen.rng)
		if lay.build_shaft(doors):
			splits[sh] = lay
			continue
		push_warning("Dungeon: Vertical Shaft didn't fit; plain room with raised doorways")
		for e in by_comp:
			if float(e[1]) > 0.01:
				_raise_doorway(sh, e[0], float(e[1]))


## The keep cells in front of each door from this corridor into room r, raised dh.
func _raise_doorway(r: int, comp: Dictionary, dh: float) -> bool:
	var cells: Array = []
	for e in comp.doors[r]:
		var m: Vector2i = e[0]
		var dm: Vector2i = e[1]
		for k in 3:
			var q: Vector2i = m - dm * k
			if gen.room_cells[r].has(q) and not cells.has(q):
				cells.append(q)
	var lay: RoomLayout = splits.get(r)
	var fresh := lay == null
	if fresh:
		lay = RoomLayout.new(gen, r, Game.floor_num, gen.rng)
	# jump-only only where the room has another way in (enemies can still get around)
	var jump_only := gen.rng.randf() < JUMP_ONLY_CHANCE and dh <= 4.5 and _door_count(r) >= 2
	if not lay.add_landing(cells, dh, jump_only):
		return false
	if fresh:
		splits[r] = lay
	return true


func _door_count(r: int) -> int:
	var n := 0
	var seen := {}
	for c in gen.room_cells[r]:
		for d: Vector2i in DungeonGenerator.DIRS4:
			var q: Vector2i = c + d
			if gen.cells.has(q) and not gen.room_cells[r].has(q) and not seen.has(q):
				seen[q] = true
				n += 1
	return n / 2          # doorways are ~2 cells wide


## Stairs on a straight run of the corridor between rooms a and b. False if there's
## no straight run long enough.
func _climb(comp: Dictionary, a: int, b: int) -> bool:
	var dh := float(room_base[b]) - float(room_base[a])
	var n := ceili(absf(dh) / STAIR_RISE - 0.0001)
	var inside := {}
	for c in comp.cells:
		inside[c] = true
	var dist := {}
	var front: Array = []
	for e in comp.doors[a]:
		var c: Vector2i = e[0] + e[1]
		if not dist.has(c):
			dist[c] = 0
			front.append(c)
	var maxd := 0
	while not front.is_empty():
		var nxt: Array = []
		for c: Vector2i in front:
			for d: Vector2i in DungeonGenerator.DIRS4:
				var q: Vector2i = c + d
				if inside.has(q) and not dist.has(q):
					dist[q] = int(dist[c]) + 1
					maxd = maxi(maxd, int(dist[q]))
					nxt.append(q)
		front = nxt
	var rows := {}
	for c in dist:
		var t: int = dist[c]
		if not rows.has(t):
			rows[t] = []
		rows[t].append(c)
	var room_near := func(c: Vector2i) -> bool:
		for d: Vector2i in DungeonGenerator.DIRS4:
			if gen.cells.has(c + d) and not inside.has(c + d):
				return true
		return false
	var best := -1
	var best_u := Vector2i.ZERO
	for st in range(1, maxd - n):
		var u := Vector2i.ZERO
		var ok := true
		for t in range(st, st + n + 1):
			if not rows.has(t) or (rows[t] as Array).size() != (rows[st] as Array).size():
				ok = false
				break
		if not ok:
			continue
		for t in range(st, st + n):
			for c: Vector2i in rows[t]:
				if room_near.call(c):
					ok = false
					break
				var found := Vector2i.ZERO
				for d: Vector2i in DungeonGenerator.DIRS4:
					if dist.get(c + d, -1) == t + 1:
						if found != Vector2i.ZERO:
							ok = false          # a corner, not a straight run
						found = d
				if found == Vector2i.ZERO or (u != Vector2i.ZERO and found != u):
					ok = false
				u = found
				if not ok:
					break
			if not ok:
				break
		if ok and (best < 0 or absi(st + n / 2 - maxd / 2) < absi(best + n / 2 - maxd / 2)):
			best = st
			best_u = u
	if best < 0:
		return false
	var ya := float(room_base[a])
	var ceil_top := maxf(ya, float(room_base[b])) + CorridorBuilder.CEIL
	for c in comp.cells:
		corridor_ceil[c] = ceil_top
		var t: int = dist.get(c, 0)
		if t < best:
			corridor_y[c] = ya
		elif t >= best + n:
			corridor_y[c] = float(room_base[b])
		else:
			var k := t - best
			var e0 := ya + dh * k / n
			var e1 := ya + dh * (k + 1) / n
			corridor_ramps[c] = {"u": best_u if dh > 0.0 else -best_u, "lo": minf(e0, e1), "hi": maxf(e0, e1), "stairs": true}
			corridor_y[c] = minf(e0, e1)
	return true


## Absolute heights for everything built after this: room cells and decks lifted by
## their room's base, corridor cells at their own height; room ceilings tall enough
## for raised doorways; new ramps / landings / step blocks kept clear of props.
func _apply_heights() -> void:
	Enemy.pit_spots.clear()
	for i in gen.rooms.size():
		var b := float(room_base.get(i, 0.0))
		var lay: RoomLayout = splits.get(i)
		for c in gen.room_cells[i]:
			var rel := 0.0
			if lay:
				rel = lay.h(c)
			if absf(b + rel) > 0.001:
				cell_level[c] = b + rel
			else:
				cell_level.erase(c)
		if lay == null:
			continue
		tall_rooms[i] = maxf(float(tall_rooms[i]), maxf(lay.max_walk() + 3.75, lay.max_top() + 2.5))
		for c in lay.decks:
			deck_level[c] = b + float(lay.decks[c])
		for c in lay.ramps:
			gen.blocked[c] = true
			gen.reserved[c] = true
		for c in lay.perch:
			gen.blocked[c] = true
			gen.reserved[c] = true
		for c in lay.deck_ramps:
			gen.reserved[c] = true
		for c in lay.void_cells:
			gen.blocked[c] = true
			gen.reserved[c] = true
		for c in lay.levels:
			if lay.keep.has(c):
				gen.reserved[c] = true          # raised doorway landings
		for c in lay.own:
			if lay.void_cells.has(c) or (not lay.perch.has(c) and not lay.ramps.has(c) and lay.h(c) < -1.0):
				var w := cell_to_world(c)
				Enemy.pit_spots.append(Vector3(w.x, b, w.z))
	for c in corridor_y:
		var y := float(corridor_y[c])
		if corridor_ramps.has(c):
			y = (float(corridor_ramps[c].lo) + float(corridor_ramps[c].hi)) * 0.5
			gen.reserved[c] = true
		if absf(y) > 0.001:
			cell_level[c] = y


## Some floors have a merchant (Game.shop_here: every 2-3 floors) in a room off the
## main path. In the sandbox they stand in the hub.
func _place_merchant() -> void:
	if not Game.shop_here:
		return
	var rooms: Array = []
	for i in gen.rooms.size():
		if i != gen.start_room and i != gen.exit_room and i != vault_room:
			rooms.append(i)
	if Game.sandbox:
		rooms = [0]
	rooms.shuffle()
	var sc: Vector2i = gen.centers[gen.start_room]
	for t in rooms.size() * 8:
		var i: int = rooms[t % rooms.size()]
		var c := gen.random_cell_in_room(i, 1)
		if gen.blocked.has(c) or gen.reserved.has(c):
			continue
		if absi(c.x - sc.x) + absi(c.y - sc.y) < 6:
			continue        # not on top of where you arrive (it'd open the shop at once)
		gen.blocked[c] = true
		var m := Merchant.new()
		entities.add_child(m)
		m.global_position = cell_to_world(c)
		return


## A little loot tucked in about half the alcoves.
func _dress_alcoves() -> void:
	for a in _alcoves:
		if gen.rng.randf() > 0.5:
			continue
		var c: Vector2i = a[1]
		if gen.blocked.has(c):
			continue
		var at := cell_to_world(c) + Vector3.UP * 0.5
		for k in gen.rng.randi_range(2, 4):
			var cn = COIN_SCENE.instantiate()
			cn.pop = false
			entities.add_child(cn)
			cn.global_position = at + Vector3(gen.rng.randf_range(-0.4, 0.4), 0, gen.rng.randf_range(-0.4, 0.4))


## Rewards on reachable perches, and fog pooled in deep pits.
func _dress_layouts() -> void:
	var fog_mat: FogMaterial = null
	for i in splits:
		var lay: RoomLayout = splits[i]
		for c in lay.reward:
			var top := cell_to_world(c) + Vector3.UP * 0.5
			for k in gen.rng.randi_range(3, 5):
				var sh = SHARD_SCENE.instantiate()
				sh.pop = false
				entities.add_child(sh)
				sh.global_position = top + Vector3(gen.rng.randf_range(-0.4, 0.4), 0, gen.rng.randf_range(-0.4, 0.4))
			if gen.rng.randf() < 0.15:
				var pot = POTION_SCENE.instantiate()
				pot.pop = false
				entities.add_child(pot)
				pot.global_position = top
		if lay.void_cells.is_empty():
			continue
		if fog_mat == null:
			fog_mat = FogMaterial.new()
			fog_mat.density = 1.6
			var fc: Color = theme.fog
			fog_mat.albedo = fc.lightened(0.35)
			fog_mat.emission = fc.lightened(0.15) * 0.5
			fog_mat.height_falloff = 0.0
			fog_mat.edge_fade = 0.3
		# the chasm's bounds: fog from its floor to a little under the walkway, and a
		# trigger below the bridges that voids you out
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for c in lay.void_cells:
			var w := cell_to_world(c)
			lo = lo.min(w)
			hi = hi.max(w)
		var s: float = grid.scale.x
		var span := Vector3(hi.x - lo.x + s, 0.0, hi.z - lo.z + s)
		var mid := Vector3((lo.x + hi.x) * 0.5, 0.0, (lo.z + hi.z) * 0.5)
		var top := -1.0
		var fv := FogVolume.new()
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		fv.material = fog_mat
		fv.size = Vector3(span.x, top - RoomLayout.ABYSS, span.z)
		entities.add_child(fv)
		var rb := float(room_base.get(i, 0.0))
		fv.global_position = Vector3(mid.x, (top + RoomLayout.ABYSS) * 0.5 + rb, mid.z)
		var area := Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 2 | 4            # the player and enemies
		area.monitorable = false
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(span.x, 6.0, span.z)
		cs.shape = box
		area.add_child(cs)
		entities.add_child(area)
		area.global_position = Vector3(mid.x, -3.2 - 3.0 + rb, mid.z)    # top at 3.2 m below the walkway
		area.body_entered.connect(_on_void_entered)
	# volumetric fog only inside the pit volumes (no global haze from it). The environment
	# resource outlives this floor, so switch it off again on floors without pits.
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		we.environment.volumetric_fog_enabled = fog_mat != null
		we.environment.volumetric_fog_density = 0.0
		we.environment.volumetric_fog_length = 32.0


func _vault_candidates() -> Array:
	var out: Array = []
	for i in gen.rooms.size():
		if i != gen.start_room and i != gen.exit_room and JumpPuzzle.room_fits(gen, i) and gen.shapes[i] != "great":
			out.append(i)
	return out


## Low platforms stand on the floor: keep props and spawns out of those cells.
func _block_vault_cells() -> void:
	for p in vault.plats:
		if float(p.top) > JumpPuzzle.SOLID_BELOW:
			continue
		var h: float = p.half
		for c in gen.room_cells[vault_room]:
			var w := cell_to_world(c)
			if absf(w.x - p.p.x) < h + 0.75 and absf(w.z - p.p.y) < h + 0.75:
				gen.blocked[c] = true


func _spawn_vault_chest() -> void:
	var c = CHEST_SCENE.instantiate()
	c.vault = true
	entities.add_child(c)
	c.global_position = vault.chest_position()


func _is_tall_cell(c: Vector2i) -> bool:
	for i in tall_rooms:
		if gen.room_cells[i].has(c):
			return true
	return false


## Corridors: generated geometry (CorridorBuilder), floors/walls under the nav region,
## ceilings outside it. (The GridMap stays, empty, for its cell <-> world maths.)
func _build_corridors() -> void:
	grid.clear()
	var cells: Array = []
	var tall := {}
	for c in gen.cells.keys():
		if _is_tall_cell(c):
			tall[c] = true
		else:
			cells.append(c)
	CorridorBuilder.build(nav_region, self, gen, cells, tall, cell_to_world, grid.scale.x, corridor_y, corridor_ramps, corridor_ceil)


func _build_tiles() -> void:
	grid.clear()
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for c in gen.cells.keys():
		if _is_tall_cell(c):
			continue   # built separately (TallRoom)
		var walls: Array[Vector2i] = []
		for d in dirs:
			if not gen.is_floor(c + d):
				walls.append(d)
		var item := TILE_FLOOR
		var angle := 0.0
		match walls.size():
			0:
				for diag in [Vector2i(1, -1), Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
					if not gen.is_floor(c + diag) and gen.is_floor(c + Vector2i(diag.x, 0)) and gen.is_floor(c + Vector2i(0, diag.y)):
						for a in ROT_ANGLES:
							if _rot(Vector2i(1, 0), a) + _rot(Vector2i(0, -1), a) == diag:
								item = TILE_CORNER_IN
								angle = a
						break
			1:
				item = TILE_WALL
				for a in ROT_ANGLES:
					if _rot(Vector2i(0, -1), a) == walls[0]:
						angle = a
			2:
				item = TILE_CORNER_OUT
				for a in ROT_ANGLES:
					var r1 := _rot(Vector2i(0, -1), a)
					var r2 := _rot(Vector2i(1, 0), a)
					if (r1 == walls[0] and r2 == walls[1]) or (r1 == walls[1] and r2 == walls[0]):
						angle = a
			_:
				push_warning("Dungeon: cell %s has %d walls; using floor" % [c, walls.size()])
		grid.set_cell_item(Vector3i(c.x, 0, c.y), item, _orient(angle))


## A dark slab just above the ceiling hides the occasional tiny gap where the
## kit has no piece for a corner.
func _add_ceiling_cap() -> void:
	var s: float = grid.scale.x
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.02, 0.015, 0.03)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# One flat sheet per row-run (no side faces, so nothing can flicker against the
	# tall rooms' walls), with holes over the tall rooms so their high ceilings show., with holes over the tall rooms so their high ceilings show
	for z in DungeonGenerator.GRID_H:
		var x := 0
		while x < DungeonGenerator.GRID_W:
			if _is_tall_cell(Vector2i(x, z)):
				x += 1
				continue
			var x_end := x
			while x_end < DungeonGenerator.GRID_W and not _is_tall_cell(Vector2i(x_end, z)):
				x_end += 1
			var box := PlaneMesh.new()
			box.size = Vector2((x_end - x) * s, s)
			box.material = mat
			var mi := MeshInstance3D.new()
			mi.mesh = box
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			mi.global_position = Vector3((x + x_end) * 0.5 * s, 2.5 * s + 0.12, (z + 0.5) * s)
			x = x_end


## Props call this when smashed: rebake (on a thread) once things settle.
func request_nav_rebake() -> void:
	if _rebake_pending:
		return
	_rebake_pending = true
	await get_tree().create_timer(0.4).timeout
	_rebake_pending = false
	if nav_region.navigation_mesh and not nav_region.is_baking():
		nav_region.bake_navigation_mesh(true)


## Sandbox: give each test room its own theme by moving its cells onto a second
## GridMap whose tile kit is re-textured. (Lighting/fog stay global: F1 theme.)
func _theme_sandbox_rooms() -> void:
	var libs := {}
	for i in range(1, gen.rooms.size()):
		var ti: int = DungeonGenerator.SANDBOX_ROOMS[i - 1][3]
		if ti < 0:
			continue
		var t: Dictionary = LevelTheme.THEMES[ti]
		dresser.room_themes[i] = t
		if not libs.has(ti):
			var g := GridMap.new()
			g.mesh_library = LevelTheme.themed_library(grid.mesh_library, t)
			g.cell_size = grid.cell_size
			g.cell_center_y = grid.cell_center_y
			g.transform = grid.transform
			g.collision_layer = grid.collision_layer
			g.collision_mask = grid.collision_mask
			nav_region.add_child(g)
			libs[ti] = g
		var gm: GridMap = libs[ti]
		for c in gen.room_cells[i]:
			var key := Vector3i(c.x, 0, c.y)
			gm.set_cell_item(key, grid.get_cell_item(key), grid.get_cell_item_orientation(key))
			grid.set_cell_item(key, GridMap.INVALID_CELL_ITEM)


func _bake_navigation() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 2.0           # (whole 0.25 m voxels: no rounding on every bake)
	nm.agent_max_climb = 0.25       # (steps are 0.2 m)
	# Ceilings live outside the nav region (TallRoom / CorridorBuilder put them on their
	# own bodies), so every height bakes: pits, decks, the Atrium's upper tier, and
	# (soon) rooms and corridors at different heights. Just keep the abyss floors out.
	var s: float = grid.scale.x
	nm.filter_baking_aabb = AABB(Vector3(-2, -6.0, -2), Vector3(DungeonGenerator.GRID_W * s + 4, 40.0, DungeonGenerator.GRID_H * s + 4))
	nav_region.navigation_mesh = nm
	nav_region.bake_navigation_mesh(false)


# ---------------- coordinates ----------------

## World position of the centre of grid cell c (on the floor).
## Cell centre at floor level (raised / sunken / ramp cells included).
func cell_to_world(c: Vector2i) -> Vector3:
	return grid.to_global(grid.map_to_local(Vector3i(c.x, 0, c.y))) + Vector3.UP * float(cell_level.get(c, 0.0))

## Centre of a room's middle 2x2 block.
func room_center(i: int) -> Vector3:
	return cell_to_world(gen.centers[i]) + Vector3(0.75, 0, 0.75)

func _face_player_toward_exit() -> void:
	var to := room_center(gen.exit_room) - player.global_position
	var head := player.get_node("Head") as Node3D
	head.rotation.y = atan2(-to.x, -to.z)


# ---------------- spawning ----------------

func _spawn_exit() -> void:
	var portal = PORTAL_SCENE.instantiate()
	entities.add_child(portal)
	portal.global_position = room_center(gen.exit_room)
	portal.entered.connect(_on_exit_entered)
	_portal = portal


## Relative spawn weights per enemy type for the current floor (0 = not unlocked yet).
## Each environment has its own three enemies. Until their rosters are built, every
## environment borrows the Amethyst three (the originals).
const ENV_ENEMIES := {
	"amethyst": ["opalbuster", "wisp", "geodeback"],
	"sandstone": ["scarab", "sentry", "burrower"],
	"grotto": ["puffer", "lasher", "toad"],
}
## Swarmers come in packs: one pick spawns this many together in the same room.
const PACK_SIZE := {"scarab": 3}

func _enemy_weights() -> Dictionary:
	var f: int = Game.floor_num
	var env: String = String(theme.get("id", "amethyst")) if theme else "amethyst"
	# environments without their own roster yet (crypt, frost, ember) can spawn every type
	var roster: Array = ENV_ENEMIES.get(env, ENEMY_SCENES.keys())
	var all := {
		"opalbuster": 1.0,
		"wisp": 0.7 + 0.05 * f,
		# one Geodeback on floor 1 (guaranteed below), more common from floor 2
		"geodeback": 0.0 if f < 2 else 0.25 + 0.1 * f,
		"scarab": 0.5,             # per pack of three
		"sentry": 0.6,
		# one Burrower on floor 1 (guaranteed below), more common from floor 2
		"burrower": 0.0 if f < 2 else 0.35,
		"puffer": 0.8,
		"lasher": 0.5 + 0.1 * maxi(f - 2, 0),
		"toad": 0.8,
	}
	var out := {}
	for k in roster:
		out[k] = float(all.get(k, 1.0))
	return out


func _pick_enemy_type() -> String:
	var weights := _enemy_weights()
	var total := 0.0
	for k in weights:
		total += weights[k]
	var roll := gen.rng.randf() * total
	for k in weights:
		roll -= weights[k]
		if roll <= 0.0:
			return k
	return "opalbuster"


func _spawn_enemies() -> void:
	var count: int = mini(3 + Game.floor_num * 2, 22)
	var tighten := maxf(1.0 - PAR_FLOOR_TIGHTEN * (Game.floor_num - 1), PAR_FLOOR_MIN)
	_par = roundf((PAR_BASE + count * PAR_PER_ENEMY + gen.rooms.size() * PAR_PER_ROOM) * tighten)
	_par_enemies = count
	var rooms: Array = range(gen.rooms.size())
	rooms.erase(gen.start_room)
	# Start with one of every enemy type that's unlocked on this floor, so floors
	# always have a mix; fill the rest by weight.
	var kinds: Array[String] = []
	var weights := _enemy_weights()
	for k in weights:
		if weights[k] > 0.0:
			kinds.append(k)
	if Game.floor_num == 1:
		# floor 1 gets exactly one "big" enemy from its roster
		for big in ["geodeback", "burrower"]:
			if weights.has(big):
				kinds.append(big)
	while kinds.size() < count:
		kinds.append(_pick_enemy_type())
	kinds.shuffle()
	rooms.shuffle()
	# expand packs: a pack shares one room and uses up several of the floor's slots
	var spawns: Array = []      # [kind, room index]
	var gi := 0
	for k in kinds:
		var ri0: int = rooms[gi % rooms.size()]
		gi += 1
		for _j in int(PACK_SIZE.get(k, 1)):
			spawns.append([k, ri0])
	for n in count:
		var ri: int = spawns[n][1]
		var kind: String = spawns[n][0]
		var e: Enemy = ENEMY_SCENES[kind].instantiate()
		entities.add_child(e)
		var c := gen.random_cell_in_room(ri, 1)
		e.global_position = cell_to_world(c) + Vector3(gen.rng.randf_range(-0.4, 0.4), 0.05, gen.rng.randf_range(-0.4, 0.4))
		# ranged enemies like the high ground: start up on a deck if the room has one
		if e.flying:
			var dc := _deck_cell_in_room(ri)
			if dc != Vector2i(-9999, -9999) and gen.rng.randf() < DECK_RANGED_CHANCE:
				e.global_position = _deck_point(dc) + Vector3.UP * 0.05
		register_enemy(e, true)
		# at least one elite per floor, more as you go deeper
		if n == 0 or randf() < Game.elite_chance():
			e.make_elite(_roll_elite_traits())


## A random deck cell in room ri (Vector2i(-9999, -9999) if it has none).
func _deck_cell_in_room(ri: int) -> Vector2i:
	var cells: Array = []
	for c in gen.room_cells[ri]:
		if deck_level.has(c):
			cells.append(c)
	if cells.is_empty():
		return Vector2i(-9999, -9999)
	return cells[gen.rng.randi_range(0, cells.size() - 1)]


## The top of the deck over cell c, in world space.
func _deck_point(c: Vector2i) -> Vector3:
	var w := cell_to_world(c)
	return Vector3(w.x, w.y - float(cell_level.get(c, 0.0)) + float(deck_level[c]), w.z)


func _roll_elite_traits() -> Array:
	var pool: Array = Enemy.ELITE_TRAITS.keys()
	pool.shuffle()
	var n := 2 if randf() < Game.elite_double_chance() else 1
	return pool.slice(0, n)


## Every enemy (including ones spawned mid-fight, like Splitting minions) goes through here.
func register_enemy(e: Enemy, _counts_for_mirror: bool = true) -> void:
	e.killed.connect(_on_enemy_killed)
	_enemies_alive += 1
	if hud and not Game.sandbox:
		_show_left()     # Splitting minions add to "left"


func _spawn_loot() -> void:
	for i in gen.rooms.size():
		if i == gen.start_room:
			continue
		if gen.rng.randf() < 0.15:
			var p = POTION_SCENE.instantiate()
			p.pop = false
			entities.add_child(p)
			p.global_position = cell_to_world(gen.random_cell_in_room(i, 1)) + Vector3.UP * 0.35
		for k in gen.rng.randi_range(0, 3):
			var s = SHARD_SCENE.instantiate()
			s.pop = false
			entities.add_child(s)
			s.global_position = cell_to_world(gen.random_cell_in_room(i, 1)) + Vector3.UP * 0.35
		# a few shards up on the walkways: a reason to climb
		var dc := _deck_cell_in_room(i)
		if dc != Vector2i(-9999, -9999):
			for k in gen.rng.randi_range(2, 4):
				var s = SHARD_SCENE.instantiate()
				s.pop = false
				entities.add_child(s)
				s.global_position = _deck_point(_deck_cell_in_room(i)) + Vector3.UP * 0.35


## The vault chest, plus an ordinary one from floor 2 (or whenever there's no vault).
func _spawn_chests() -> void:
	var n := 1 if Game.floor_num >= 2 else 0
	if vault:
		_spawn_vault_chest()
	else:
		n = maxi(n, 1)
	var rooms: Array = range(gen.rooms.size())
	rooms.erase(gen.start_room)
	rooms.erase(gen.exit_room)
	rooms.erase(vault_room)
	rooms.shuffle()
	for i in mini(n, rooms.size()):
		var c = CHEST_SCENE.instantiate()
		entities.add_child(c)
		c.global_position = cell_to_world(gen.random_cell_in_room(rooms[i], 1))


# ---------------- events ----------------

# ---------------- sandbox helpers (called by the F1 test panel) ----------------

## Spawn an enemy a few metres in front of the player.
var _spawn_batch: Array = []       # F1 spawns placed this frame
var _spawn_batch_frame := -1

func sandbox_spawn(kind: String, traits: Array) -> void:
	var head := player.get_node("Head") as Node3D
	var fwd := -head.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	# several in one click are placed in the same frame, before any is in physics: keep the
	# spots already handed out apart, or they all land on one spot and shove each other into walls
	if Engine.get_physics_frames() != _spawn_batch_frame:
		_spawn_batch_frame = Engine.get_physics_frames()
		_spawn_batch.clear()
	var spot := _spot_near_player(fwd, 6.0, 0.7, _spawn_batch)
	_spawn_batch.append(spot)
	var scene: PackedScene = BOSS_SCENES[kind] if BOSS_SCENES.has(kind) else ENEMY_SCENES["sentry" if kind == "dummy" else kind]
	var e: Enemy = scene.instantiate()
	entities.add_child(e)
	e.global_position = spot + Vector3.UP * 0.05
	register_enemy(e, false)
	if BOSS_SCENES.has(kind) and ruin != null and _in_pit(e.global_position, false):
		_pit_boss = e                      # its gates shut for this one too (_watch_pit)
	if kind == "dummy":
		e.walk_speed = 1.5                 # a Sentry is rooted: let it be knocked about and slide back
		e.knockback_resist = 0.0
		e.make_dummy()
	if not traits.is_empty():
		e.make_elite(traits)

func sandbox_kill_all() -> void:
	for node in get_tree().get_nodes_in_group("Enemy"):
		var e := node as Enemy
		if e and not e.is_dead:
			e.health_component.damage(Attack.new(1.0e9, null, 0.0))

func sandbox_loot(count: int = 6) -> void:
	for i in count:
		var d = preload("res://scenes/pickups/part_drop.tscn").instantiate()
		d.item = ItemDB.roll_part(Game.floor_num, 1.0)
		entities.add_child(d)
		var a := TAU * float(i) / float(count)
		d.global_position = _spot_near_player(Vector3(cos(a), 0, sin(a)), 2.5, 0.3)


func _on_enemy_killed(e: Enemy) -> void:
	_enemies_alive -= 1
	_enemies_dead += 1
	Game.floor_share = float(_enemies_dead) / (_enemies_dead + _enemies_alive)      # (what a run that ends here is paid)
	if Game.sandbox:
		return
	Game.enemy_killed(kind_of(e))
	if _boss != "" and e == _boss_enemy:
		if island:
			island.warn(0.0)
		Game.boss_beaten(_boss)
		if not island and not _boss_hurt:
			_boss_reward(e)
	_check_pit()
	_show_left()
	if _enemies_alive <= 0 and not _cleared:
		_full_clear(e)      # the mirror appears only once the whole floor is cleared


## A floor boss beaten without losing health to a hit, whatever happened earlier on the floor, drops a legendary (Drayton,
## Dec 29 2026). Not the last one: the run ends there. It lands on your side of the body, so you see it.
## Nothing on screen says why (Drayton, same day: "let's just let the player figure it out").
func _boss_reward(e: Enemy) -> void:
	var d = preload("res://scenes/pickups/part_drop.tscn").instantiate()
	d.item = ItemDB.roll_legendary(Game.floor_num)
	entities.add_child(d)
	var at := e.floor_point()
	at.y = e.floor_below()             # (it may die in the air)
	var to := player.global_position - at
	to.y = 0.0
	at += to.limit_length(1.6)
	var ground := ground_hit(at.x, at.z, at.y + 1.0, 4.0)
	d.global_position = ground if is_finite(ground.y) else e.floor_point()


## You lost health to a hit (Player.on_damage; the opal chest's rule, so falls, perfect blocks and Ward don't count).
func on_player_hurt() -> void:
	if _boss_hurt or island or Game.sandbox or not is_instance_valid(_boss_enemy) or _boss_enemy.is_dead:
		return
	var st = _boss_enemy.state_machine.current_state
	if _pit_shut or st != null and st.name != &"EnemyWander":
		_boss_hurt = true


## Its key in ENEMY_SCENES, "" for a boss or anything else.
func kind_of(e: Enemy) -> String:
	for k: String in ENEMY_SCENES:
		if ENEMY_SCENES[k].resource_path == e.scene_file_path:
			return k
	return ""


## The floor bar's count. While the boss's pit is sealed the boss isn't in it.
func _show_left() -> void:
	var pit := "" if _boss_enemy == null or island else ("sealed" if _pit_sealed else ("shut" if _pit_shut else "open"))
	hud.set_mirror(_others_alive() if _pit_sealed else _enemies_alive, _cleared, pit)
	hud.show_hidden(only_hidden_left())


## Enemies alive outside the boss's pit.
func _others_alive() -> int:
	var boss_up := is_instance_valid(_boss_enemy) and not _boss_enemy.is_dead
	return _enemies_alive - (1 if boss_up else 0)


## Once every other enemy on a boss floor is dead, the pit's gates rise.
func _check_pit() -> void:
	if not _pit_sealed or _others_alive() > 0:
		return
	_pit_sealed = false
	hud.set_clear_timer(_clear_t, _par, SILVER_MULT, "", _bonus, true)
	for g: PitGate in _pit_gates:
		g.open()
	if is_instance_valid(_boss_enemy) and not _boss_enemy.is_dead:
		Sfx.play("gate_open")
		hud.set_map_goal(ruin.exit)
		hud.show_message("THE PIT OPENS\n%s waits below" % _boss_enemy.display_name)


## Once the boss fights and you're inside its pit, the gates slam shut behind you, and rise again when it dies
## (Drayton, Dec 23 2026). If you ever end up outside, they rise too: nobody is locked out of the fight.
func _watch_pit(delta: float) -> void:
	if _pit_gates.is_empty() or _pit_sealed or player == null:
		return
	var up := is_instance_valid(_pit_boss) and not _pit_boss.is_dead
	if not _pit_shut:
		if up and player.alive and _pit_boss.state_machine.current_state != null \
				and _pit_boss.state_machine.current_state.name != &"EnemyWander":
			if _in_pit(player.global_position):
				_shut_pit(true)
			elif _pit_boss.provoked:
				_haul_in(delta)
		return
	_pit_out_t = 0.0 if _in_pit(player.global_position, false) else _pit_out_t + delta
	if not up or _pit_out_t > PIT_OUT:
		_shut_pit(false)


## You struck the boss from a doorway or the hallway: in you go, through the nearest gate, before they slam shut.
func _haul_in(delta: float) -> void:
	var to := Vector3.INF
	for g: PitGate in _pit_gates:
		var c: Vector3 = ruin.spaces[ruin.exit].center
		var way := g.global_basis.z * signf(g.global_basis.z.dot(c - g.global_position))
		var at := g.global_position + way * HAUL_IN + Vector3.UP * 1.05
		if player.global_position.distance_to(at) < player.global_position.distance_to(to):
			to = at
	player.velocity = Vector3.ZERO
	player.global_position = player.global_position.move_toward(to, HAUL_SPEED * delta)


func _shut_pit(shut: bool) -> void:
	_pit_shut = shut
	_pit_out_t = 0.0
	for g: PitGate in _pit_gates:
		if shut:
			g.slam()
		else:
			g.open()
	for pd: PitDeck in _pit_decks:
		if shut:
			pd.crumble()
		else:
			pd.rebuild()
	Sfx.play("gate_shut" if shut else "gate_open")
	if shut:
		player.add_shake(0.25)
		if _boss != "":
			Game.boss_met(_boss)
	if not Game.sandbox:
		_show_left()


## Inside the boss's pit and, with `clear`, not in one of its doorways (so a gate can come down behind you; once it's
## down, leaning on it still counts as inside).
func _in_pit(p: Vector3, clear: bool = true) -> bool:
	if not Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), ruin.spaces[ruin.exit].poly):
		return false
	if not clear:
		return true
	for g: PitGate in _pit_gates:
		var at: Vector3 = g.global_transform.affine_inverse() * p
		if absf(at.x) < PitGate.W * 0.5 + 0.6 and absf(at.z) < 1.0 and at.y > -1.0:
			return false
	return true


## On a boss floor the clear chest's clock stops as the pit opens: the boss fight takes as long as it takes
## (Drayton, Dec 22 2026).
func _timer_stopped() -> bool:
	return _boss != "" and not _pit_sealed


func _on_exit_entered() -> void:
	if _leaving:
		return
	if not _portal.awake:
		hud.show_message("THE MIRROR SLUMBERS\n%s" % ("open the chest to wake it" if _cleared else "slay %d more" % _enemies_alive))
		return
	_leaving = true
	hud.descend()


func _process(delta: float) -> void:
	_watch_pit(delta)
	if (not Game.sandbox or Game.sandbox_great != "") and player != null and player.alive and not _ambush_left.is_empty():
		_check_ambush()
	if Game.sandbox or Game.hub or island or _cleared or _leaving or player == null or not player.alive:
		return
	if _timer_stopped():
		return
	_clear_t += delta      # keeps running with the big map open (you're still moving)
	hud.set_clear_timer(_clear_t, _par, SILVER_MULT, "", _bonus)


# ---------------- great rooms ----------------

## A shard over every other platform in each Vertical Shaft (a reason to climb).
func _dress_shafts() -> void:
	for sh in _shafts:
		var lay: RoomLayout = splits.get(sh)
		if lay == null:
			continue
		var b := float(room_base.get(sh, 0.0))
		for k in range(1, lay.plats.size(), 2):
			var pl: Dictionary = lay.plats[k]
			var c: Vector2i = pl.cells[0]
			var w := cell_to_world(c)
			var sh_node = SHARD_SCENE.instantiate()
			sh_node.pop = false
			entities.add_child(sh_node)
			sh_node.global_position = Vector3(w.x, b + float(pl.top) + 0.9, w.z)


func _dress_great_rooms() -> void:
	_room_of.clear()
	for i in gen.rooms.size():
		for c in gen.room_cells[i]:
			_room_of[c] = i
	for i in gen.rooms.size():
		if gen.shapes[i] != "great" or i == gen.start_room or i == gen.exit_room or i == vault_room:
			continue
		_shard_trail(i)
		_high_cache(i)
		if not Game.sandbox or Game.sandbox_great != "":
			_ambush_left[i] = -1
		if gen.rng.randf() < VENT_CHANCE or Game.sandbox:     # always in the sandbox test
			_launch_vents(i)


## Where you'd stand on cell c: its deck if it has one, else its floor.
func _top_of(c: Vector2i) -> Vector3:
	return _deck_point(c) if deck_level.has(c) else cell_to_world(c)


## A line of shards along the room's high ground (decks, raised floors, pillar tops),
## each within a hop of the last: quick XP for whoever follows it without stopping.
func _shard_trail(i: int) -> void:
	var high: Array = []
	var lay: RoomLayout = splits.get(i)
	for c in gen.room_cells[i]:
		if lay and lay.void_cells.has(c):
			continue
		if deck_level.has(c) or float(cell_level.get(c, 0.0)) >= 1.4:
			high.append(c)
	if high.size() < 5:
		return
	var best: Array = []
	for attempt in 4:
		var start: Vector2i = high[gen.rng.randi_range(0, high.size() - 1)]
		var trail: Array = [start]
		var used := {start: true}
		while trail.size() < 16:
			var cur: Vector2i = trail.back()
			var cur_y := _top_of(cur).y
			var pick := Vector2i(-9999, -9999)
			var pick_d := INF
			for c: Vector2i in high:
				if used.has(c):
					continue
				var d := Vector2(c - cur).length()
				if d < 1.5 or d > 2.9 or absf(_top_of(c).y - cur_y) > 1.6:
					continue
				d += gen.rng.randf() * 0.3      # a little wander
				if d < pick_d:
					pick_d = d
					pick = c
			if pick == Vector2i(-9999, -9999):
				break
			trail.append(pick)
			used[pick] = true
		if trail.size() > best.size():
			best = trail
	if best.size() < 5:
		return
	for c: Vector2i in best:
		var sh = SHARD_SCENE.instantiate()
		sh.pop = false
		entities.add_child(sh)
		sh.global_position = _top_of(c) + Vector3.UP * 0.9


## A chest on the room's highest reward spot (the crow's nest in walkway rooms, the top
## pillar elsewhere): the climb is the price.
func _high_cache(i: int) -> void:
	var lay: RoomLayout = splits.get(i)
	if lay == null or lay.reward.is_empty():
		return
	var c: Vector2i = lay.reward[0]
	var ch = CHEST_SCENE.instantiate()
	entities.add_child(ch)
	ch.global_position = cell_to_world(c)


func _check_ambush() -> void:
	var lp := grid.to_local(player.global_position)
	var m := grid.local_to_map(lp)
	var room: int = _room_of.get(Vector2i(m.x, m.z), -1)
	if room >= 0 and _ambush_left.has(room) and int(_ambush_left[room]) == -1:
		_ambush(room)


## Walk into a great room and enemies drop in around you. They count for the full
## clear (par grows to match); killing them all spills a small cache where you stand.
func _ambush(i: int) -> void:
	var n := clampi(3 + (Game.floor_num - 1) / 2, 3, 8)     # 3 on floor 1, one more every 2 floors
	_ambush_left[i] = n
	_par += n * PAR_PER_ENEMY
	var pc := grid.local_to_map(grid.to_local(player.global_position))
	var here := Vector2i(pc.x, pc.z)
	var cells: Array = []
	var lay: RoomLayout = splits.get(i)
	for c: Vector2i in gen.room_cells[i]:
		if gen.blocked.has(c) and not deck_level.has(c):
			continue
		if lay and (lay.void_cells.has(c) or lay.perch.has(c) or lay.ramps.has(c)):
			continue
		var d := Vector2(c - here).length()
		if d >= 4.0 and d <= 10.0:
			cells.append(c)
	if cells.is_empty():
		return
	hud.show_message("AMBUSH!")
	var space := get_world_3d().direct_space_state
	for k in n:
		var e: Enemy = ENEMY_SCENES[_pick_enemy_type()].instantiate()
		# drop in from AMBUSH_DROP up, but never from inside or above whatever is overhead (a
		# ceiling, or the deck above a deck): clamp the drop to the headroom, and pick another
		# spot if there's no room (KAN-27: ambushers over high decks spawned in the ceiling)
		var at := Vector3.ZERO
		var drop := -1.0
		for _try in 8:
			var c: Vector2i = cells[gen.rng.randi_range(0, cells.size() - 1)]
			at = _top_of(c)
			var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.UP * (AMBUSH_DROP + 4.0), 1)
			var hit := space.intersect_ray(q)
			var room: float = (hit.position.y - at.y) if not hit.is_empty() else 99.0
			drop = minf(AMBUSH_DROP, room - e.body_height - 0.4)
			if drop >= 0.2:
				break
		drop = maxf(drop, 0.2)
		entities.add_child(e)
		e.global_position = at + Vector3.UP * drop
		register_enemy(e, true)
		e.killed.connect(_on_ambusher_killed.bind(i))
		FX.burst(entities, at + Vector3.UP * 0.3, Color(1.0, 0.35, 0.3), 18, 3.5)
		FX.dust_ring(entities, at + Vector3.UP * 0.05, 1.2)


func _on_ambusher_killed(_e: Enemy, i: int) -> void:
	_ambush_left[i] = int(_ambush_left[i]) - 1
	if int(_ambush_left[i]) > 0:
		return
	_ambush_left[i] = 0
	var at := player.global_position + Vector3.UP * 0.6
	for k in 4 + Game.floor_num:
		var cn = COIN_SCENE.instantiate()
		entities.add_child(cn)
		cn.global_position = at
	for k in 4 + Game.floor_num:
		var sh = SHARD_SCENE.instantiate()
		entities.add_child(sh)
		sh.global_position = at
	hud.show_pickup("Ambush beaten!", Color(1.0, 0.85, 0.4))


## Glowing vents on the open floor that throw you up past the room's high ground.
func _launch_vents(i: int) -> void:
	var lay: RoomLayout = splits.get(i)
	var top := 3.0
	if lay:
		top = maxf(lay.max_top(), 3.0)
	var vy := sqrt(2.0 * 9.8 * (top + 1.2))
	var cands: Array = []
	var space := get_world_3d().direct_space_state
	for c: Vector2i in gen.room_cells[i]:
		if gen.blocked.has(c) or gen.reserved.has(c) or deck_level.has(c) or not gen.walls_of(c).is_empty():
			continue
		if absf(float(cell_level.get(c, 0.0))) > 0.01:
			continue
		# near the high ground, so the launch puts you somewhere
		var near := false
		for dx in range(-2, 3):
			for dy in range(-2, 3):
				var o := c + Vector2i(dx, dy)
				if deck_level.has(o) or float(cell_level.get(o, 0.0)) >= 1.4:
					near = true
		if near:
			cands.append(c)
	cands.shuffle()
	var placed: Array = []
	for c: Vector2i in cands:
		if placed.size() >= 3:
			break
		var far := true
		for o: Vector2i in placed:
			if Vector2(c - o).length() < 5.0:
				far = false
		if far:
			placed.append(c)
			_vent(cell_to_world(c), vy)


func _vent(at: Vector3, vy: float) -> void:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2                  # the player
	entities.add_child(area)
	area.global_position = at
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.6
	cyl.height = 1.2
	cs.shape = cyl
	cs.position = Vector3.UP * 0.6
	area.add_child(cs)
	var col: Color = theme.torch
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.6
	dm.bottom_radius = 0.6
	dm.height = 0.06
	disc.mesh = dm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col.darkened(0.3)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.0
	disc.material_override = mat
	disc.position = Vector3.UP * 0.03
	area.add_child(disc)
	var p := CPUParticles3D.new()
	p.amount = 18
	p.lifetime = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.45
	p.direction = Vector3.UP
	p.spread = 6.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 3.5
	p.initial_velocity_max = 5.0
	FX.shape(p, FX.STREAK, 0.12)           # updraft streaks
	p.color = col
	area.add_child(p)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 0.8
	light.omni_range = 4.0
	light.position = Vector3.UP * 0.5
	area.add_child(light)
	area.body_entered.connect(func(b: Node3D):
		if b is Player:
			(b as Player).vent_launch(vy))


## Everything's dead: the mirror appears in the room where the last enemy (`last`) died, with a
## chest beside it, its tier set by the clear time.
func _full_clear(last: Enemy = null) -> void:
	_cleared = true
	if _portal == null and ruin:
		_portal = PORTAL_SCENE.instantiate()
		entities.add_child(_portal)
		_portal.global_position = _mirror_spot(last.global_position if last else player.global_position)
		_portal.entered.connect(_on_exit_entered)
		_portal.arrive()
		hud.set_map_mirror(_portal)
	_portal.waits_for_chest = true
	hud.set_mirror(0, true)
	var opals := Game.earn_opal()
	if opals > 0 and not Game.all_open():
		hud.show_pickup("+%d opal" % opals, Color(0.62, 0.9, 1.0))
	if island:                                     # the way home, and the symbol your path drew (Chest.last)
		hud.show_message("THE WAY HOME")
		_put_clear_chest("gold", false)
		return
	var tier := "gold" if _clear_t <= _par + _bonus else ("silver" if _clear_t <= _par * SILVER_MULT + _bonus else "bronze")
	var opal := not Game.sandbox and Game.opal_on()   # no health lost this floor
	hud.set_clear_timer(_clear_t, _par, SILVER_MULT, tier, _bonus)
	_log_clear(tier)
	Game.floors_cleared.append({"floor": Game.floor_num, "time": roundf(_clear_t), "tier": tier, "opal": opal})
	hud.show_message("FULL CLEAR  -  %s%s CHEST\ncleared in %s" % ["OPAL " if opal else "", tier.to_upper(), _clock(_clear_t)])
	_put_clear_chest(tier, opal)


func _put_clear_chest(tier: String, opal: bool) -> void:
	var c = CHEST_SCENE.instantiate()
	c.tier = tier
	c.opal = opal
	c.last = Game.last_floor()
	entities.add_child(c)
	c.global_position = _clear_chest_spot()
	FX.burst(entities, c.global_position + Vector3.UP * 0.6, CLEAR_COLORS["opal" if opal else tier], 24, 4.0)


## The clear chest was opened: the mirror wakes (Drayton, Dec 22 2026: "only accessible once the floor chest is open").
func on_clear_chest_opened() -> void:
	if _portal and _cleared and not _portal.awake:
		_portal.set_awake(true)
		hud.set_mirror(0, true, "", true)


## The vault chest was opened: more time for the clear chest (only while its clock runs).
func on_vault_opened() -> void:
	if Game.sandbox or _cleared or _timer_stopped() or _bonus > 0.0:
		return
	_bonus = roundf(minf(VAULT_BONUS_BASE + VAULT_BONUS_PER_FLOOR * Game.floor_num, VAULT_BONUS_MAX))
	hud.flash_clear_bonus(_bonus)
	hud.show_pickup("Vault opened: +%s on the chest times" % _clock(_bonus), Color(1.0, 0.85, 0.4))


## Append this clear to user://clear_times.csv (floor, time, par, vault bonus, tier,
## enemies, rooms, level, class) so par can be tuned from real runs.
func _log_clear(tier: String) -> void:
	if Game.dev_run:
		return
	var new_file := not FileAccess.file_exists(CLEAR_LOG)
	var f := FileAccess.open(CLEAR_LOG, FileAccess.READ_WRITE if not new_file else FileAccess.WRITE)
	if f == null:
		return
	if new_file:
		f.store_line("floor,time,par,vault_bonus,tier,enemies,rooms,level,class")
	f.seek_end()
	f.store_line("%d,%.1f,%.0f,%.0f,%s,%d,%d,%d,%s" % [Game.floor_num, _clear_t, _par, _bonus, tier,
			_par_enemies, ruin.spaces.size() if ruin else gen.rooms.size(), Game.level, Game.player_class])
	f.close()


func _clock(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]


const MIRROR_KILL_GAP := 3.0       # the mirror stands this far from the last kill (its drops lie there)...
const MIRROR_PLAYER_GAP := 4.0     # ... and from you, so it opens in view and not on top of you

## Where the mirror appears: open floor in the room where the last enemy died (at `died`), near the
## kill, in your sight and somewhere you can walk to, with room for the chest beside it. An enemy
## that died in a hallway counts for the room at the nearer end.
func _mirror_spot(died: Vector3) -> Vector3:
	var at2 := Vector2(died.x, died.z)
	var ri := _nearest_room(at2)
	var sp: Dictionary = ruin.spaces[ri]
	var poly: PackedVector2Array = sp.poly
	var mid := at2 if Geometry2D.is_point_in_polygon(at2, poly) else Vector2(sp.center.x, sp.center.z)
	var pl := player.global_position
	# the levels to try: under the kill, under you, the room's own floor
	var levels: Array[float] = []
	for y: float in [ground_hit(died.x, died.z, died.y + 0.5, 12.0).y, ground_hit(pl.x, pl.z, pl.y, 12.0).y, float(sp.center.y)]:
		if is_finite(y) and levels.all(func(o: float): return absf(o - y) > 0.4):
			levels.append(y)
	var space := get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.9
	var keep_off: Array = []                       # [spot, distance]
	for n in entities.get_children():
		if n is Merchant:
			keep_off.append([n.global_position, 5.0])
		elif n.is_in_group("Chest") or n.is_in_group("Workbench"):
			keep_off.append([n.global_position, 3.0])
	var cands: Array = []                          # [score, spot]
	for step in 14:
		var r := MIRROR_KILL_GAP + step * 1.5
		for k in 16:
			var p := mid + Vector2.from_angle(TAU * k / 16.0) * r
			if not Geometry2D.is_point_in_polygon(p, poly) or RuinGraph._poly_dist(poly, p) < 1.6:
				continue
			if ruin_builder.nospawn.any(func(ns): return p.distance_to(ns[0]) < ns[1]):
				continue                           # (a stair, a terrace edge)
			for y in levels:
				var g := ground_hit(p.x, p.y, y + 1.5, 3.0)
				if g == Vector3.INF or not _open_floor(g, y, 1.3):
					continue
				if keep_off.any(func(o): return g.distance_to(o[0]) < o[1]):
					continue
				var pq := PhysicsShapeQueryParameters3D.new()
				pq.shape = ball
				pq.transform = Transform3D(Basis(), g + Vector3.UP * 1.2)
				pq.collision_mask = 1
				if not space.intersect_shape(pq, 1).is_empty():
					continue
				var away := g.distance_to(pl)
				var score := r + away * 0.5 + (20.0 if away < MIRROR_PLAYER_GAP else 0.0)
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(pl + Vector3.UP * 0.5, g + Vector3.UP * 1.4, 1)).is_empty():
					score += 10.0
				cands.append([score, g])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var map := get_world_3d().navigation_map
	for need_path in [true, false]:                # (from a ledge or a pit's platform nothing below counts as walkable: drop down to it)
		for c in cands.slice(0, 60):
			var g: Vector3 = c[1]
			if need_path:
				var path := NavigationServer3D.map_get_path(map, pl, g, true)
				if path.is_empty() or path[path.size() - 1].distance_to(g) > 1.0:
					continue
			if _chest_spot_by(g) != Vector3.INF:
				return g
	var spot := _room_spot(ri, 1.2, 0.6)
	if spot == Vector3.INF:
		spot = ground_hit(pl.x, pl.z, pl.y, 12.0)
	return spot if spot != Vector3.INF else Vector3(sp.center)


## The room a point is in, or the one whose walls are nearest.
func _nearest_room(at: Vector2) -> int:
	var best := 0
	var best_d := INF
	for i in ruin.spaces.size():
		var poly: PackedVector2Array = ruin.spaces[i].poly
		if Geometry2D.is_point_in_polygon(at, poly):
			return i
		var d := RuinGraph._poly_dist(poly, at)
		if d < best_d:
			best_d = d
			best = i
	return best


## Open floor for the clear chest a couple of metres from the mirror at `at0` (INF if there's none).
func _chest_spot_by(at0: Vector3, half: float = 0.95) -> Vector3:
	# Floor level with the mirror (not a pit bottom or a ledge), with floor all round
	# the chest's footprint so it never hangs over an edge.
	var base_y := at0.y
	var under := ground_hit(at0.x, at0.z, at0.y + 1.0, 3.0)
	if under != Vector3.INF:
		base_y = under.y
	var space := get_world_3d().direct_space_state
	for r: float in [3.0, 2.5, 3.6, 2.1, 4.5]:
		for k in 16:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 16.0)
			var g := ground_hit(at0.x + dir.x * r, at0.z + dir.z * r, base_y + 1.5, 3.0)
			if g == Vector3.INF or absf(g.y - base_y) > 0.4:
				continue
			var solid := true
			for e: Vector3 in [Vector3(half, 0, 0), Vector3(-half, 0, 0), Vector3(0, 0, half), Vector3(0, 0, -half)]:
				var ge := ground_hit(g.x + e.x, g.z + e.z, g.y + 1.0, 1.5)
				if ge == Vector3.INF or absf(ge.y - g.y) > 0.3:
					solid = false
					break
			if solid and space.intersect_ray(PhysicsRayQueryParameters3D.create(
					Vector3(at0.x, base_y + 1.0, at0.z), g + Vector3.UP, 1)).is_empty():
				return g
	return Vector3.INF


## Where the clear chest goes: beside the mirror (old grid floors: a floor cell of the exit room near it).
func _clear_chest_spot() -> Vector3:
	if ruin:
		var by0: Vector3 = _portal.global_position if _portal else player.global_position
		var by := _chest_spot_by(by0)
		if by == Vector3.INF:
			by = _chest_spot_by(by0, 0.6)            # (cramped: the corners may overhang a little)
		if by != Vector3.INF:
			return by
		var pg := ground_hit(player.global_position.x, player.global_position.z, player.global_position.y + 1.0, 3.0)
		if pg != Vector3.INF:
			return pg
		return _portal.global_position if _portal else player.global_position    # (never out of reach: it wakes the mirror)
	var best := Vector3.ZERO
	var best_d := INF
	var at: Vector3 = _portal.global_position if _portal else player.global_position
	for c: Vector2i in gen.room_cells[gen.exit_room]:
		if gen.blocked.has(c) or gen.reserved.has(c):
			continue
		if splits.has(gen.exit_room) and (splits[gen.exit_room] as RoomLayout).void_cells.has(c):
			continue
		var w := cell_to_world(c)
		var d := absf(Vector2(w.x - at.x, w.z - at.z).length() - 3.0)
		if d < best_d:
			best_d = d
			best = w
	return best if best_d < INF else at + Vector3(2.0, 0.0, 0.0)


func _on_player_died() -> void:
	await get_tree().create_timer(1.2).timeout
	hud.show_death()


# ---------------- sandbox: movement practice range ----------------
const RANGE_ORIGIN := Vector3(3000, 0, 3000)
var _range_spawn := Vector3.INF

## Teleport to (building on first use) a huge open practice arena.
func sandbox_movement_range() -> void:
	if _range_spawn == Vector3.INF:
		_range_spawn = MovementRange.build(self, RANGE_ORIGIN)
	_clear_air()
	player.global_position = _range_spawn
	player.velocity = Vector3.ZERO


## Thin fog and even light, to see across a practice space.
func _clear_air() -> void:
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		we.environment.fog_density = 0.004
		we.environment.volumetric_fog_enabled = false
		we.environment.ambient_light_energy = maxf(we.environment.ambient_light_energy, 0.6)


## Where F1 wanted to go when it asked for this test floor (Game.test_floor): {"range": true} or {"room", "biome"}.
func _test_go() -> void:
	var go: Dictionary = Game.get_meta("test_go", {})
	Game.remove_meta("test_go")
	if go.has("range"):
		sandbox_movement_range()
	elif go.has("room"):
		sandbox_test_room(go.room, go.biome)


const TEST_ROOMS_ORIGIN := Vector3(-3000, 0, 3000)
const TEST_ROOMS_APART := Vector3(0, 0, 1200)      # from one biome's row to the next
var _test_rooms: TestRooms = null                  # the row you went to last
var _test_rows := {}                               # biome -> its row

## Into test room `i` of `biome` (its whole row is built on first use). Enemies left in the last room are removed.
func sandbox_test_room(i: int, biome: String = "sandstone") -> void:
	if not _test_rows.has(biome):
		var at := TEST_ROOMS_ORIGIN + TEST_ROOMS_APART * TestRooms.SETS.keys().find(biome)
		_test_rooms = TestRooms.new()
		_test_rooms.biome = biome
		_test_rows[biome] = _test_rooms
		add_child(_test_rooms)
		_test_rooms.global_position = at
		_test_rooms.build()
		_void_catch(at.y - 25.0, at - Vector3(0, 0, 200), at)      # (an abyss)
	_test_rooms = _test_rows[biome]
	_clear_test_rooms()
	_clear_air()
	player.global_position = _test_rooms.entrance(i)
	player.velocity = Vector3.ZERO
	(player.get_node("Head") as Node3D).rotation.y = 0.0


## The biome's fight in the middle of the test room the player is in (instead of any already there).
func sandbox_test_fight() -> void:
	if _test_rooms == null or _test_rooms.room < 0:
		hud.show_message("Go to a test room first")
		return
	_clear_test_rooms()
	for f in _test_rooms.fight_spots():
		var e: Enemy = ENEMY_SCENES[f[0]].instantiate()
		entities.add_child(e)
		e.global_position = f[1]
		register_enemy(e, false)


func _clear_test_rooms() -> void:
	for e: Node3D in get_tree().get_nodes_in_group("Enemy"):
		if e.global_position.x < TEST_ROOMS_ORIGIN.x * 0.5:
			e.queue_free()



# ---------------- new generator (prototype; see the project doc "level-generator") ----------------

var ruin: RuinGraph = null
var _boss := ""                # this floor's boss (LevelTheme.boss_for), spawned in the exit pit
var _boss_enemy: Enemy = null  # ... once it's there
var _boss_hurt := false        # it cost you health: no legendary (_boss_reward)
var _pit_gates: Array = []     # the boss pit's gates (PitGate)
var _pit_decks: Array = []     # its climb's platforms (PitDeck): down with the gates
var _pit_sealed := false       # they stay shut until every other enemy is dead (_check_pit)
var _pit_boss: Enemy = null    # who fights in it (in the sandbox too)
var _pit_shut := false         # ... and they're down again for that fight (_watch_pit)
var _pit_out_t := 0.0          # how long you've been outside it meanwhile (s)
const PIT_OUT := 1.0           # outside this long, they rise again
const HAUL_IN := 1.6           # how far inside the gate you're put when you strike the boss from outside (m)
const HAUL_SPEED := 30.0       # ... and how fast (m/s)
var ruin_builder: RuinBuilder = null
var ruin_props: RuinProps = null

## Sandbox only for now: a whole floor from RuinGraph + RuinBuilder (no grid, no tiles),
## a few enemies in the fight rooms, and an FPS readout.
func _ready_ruin() -> void:
	var ti := Game.sandbox_theme if Game.sandbox else LevelTheme.for_floor(Game.floor_num)
	if Game.replay_seed >= 0 and Game.floor_theme >= 0 and not Game.sandbox:
		ti = Game.floor_theme       # a rebuilt floor keeps its theme too (Game.replay_floor)
	Game.floor_theme = ti
	Game.last_theme = ti
	theme = LevelTheme.THEMES[ti]
	Sfx.play_ambience(String(theme.get("id", "")))
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	LevelTheme.apply(theme, grid, we.environment if we else null)
	PropMesh.set_theme(theme)
	get_viewport().use_occlusion_culling = true    # rooms behind walls aren't drawn (see RuinBuilder._commit)
	ruin = RuinGraph.new()
	ruin.force_kind = Game.ruin_force_kind
	ruin.biome = String(theme.get("id", ""))
	var seed_v: int = int(Game.get_meta("ruin_seed", debug_seed))      # (tests can fix the seed)
	if Game.replay_seed >= 0:
		seed_v = Game.replay_seed     # dev: rebuild this floor (Game.replay_floor)
	elif seed_v < 0:
		seed_v = randi() % 2147483647   # pick a seed we can report, so this floor can be rebuilt
	Game.replay_seed = -1
	Game.floor_seed = seed_v
	# (the last floor's boss waits beyond its mirror: _ready_island)
	_boss = "" if Game.sandbox or Game.floor_num == LevelTheme.LAST_FLOOR else LevelTheme.boss_for(String(theme.get("id", "")), Game.floor_num, seed_v)
	# every sandbox floor ends in a fighting pit too, kept empty, to test the bosses in (Drayton, Dec 20 2026:
	# "make sure i get a pit in each sandbox"; F1 World: Boss pit)
	ruin.boss_exit = _boss != "" or Game.sandbox or Game.get_meta("boss_floor_test", false)
	ruin.walkable = _boss != ""
	var n_rooms: int = Game.ruin_rooms if Game.sandbox else ruin_rooms_for_floor(Game.floor_num, seed_v)
	if seed_v >= 0:
		print("Ruin floor %d: seed %d, %d rooms" % [Game.floor_num, seed_v, n_rooms])   # replayable
	n_rooms = int(Game.get_meta("ruin_rooms_test", n_rooms))
	ruin.generate(n_rooms, seed_v)
	var roof := Node3D.new()
	add_child(roof)
	var b := RuinBuilder.new()
	ruin_builder = b
	b.g = ruin
	b.solid = nav_region
	b.roof = roof
	b.props = entities
	b.theme = theme
	b.heights = String(theme.get("id", "")) in RuinLook.BIOMES
	if b.heights:
		var depth := RuinLook.depth(String(theme.id), Game.floor_num)
		b.daylight = depth.x
		b.shut = depth.y
	b.ruin_base = int(Game.get_meta("ruin_level_test", ruin_level_for_floor(Game.floor_num, ruin.rng.seed)))
	await Game.loading.breathe(0.08)
	await b.build()
	await Game.loading.breathe(0.45)
	_pit_sealed = _boss != ""
	for pg in b.pit_gates:                         # (before the navigation is baked: no enemy plans a way through)
		var gate := PitGate.new()
		nav_region.add_child(gate)
		gate.setup(pg[0], pg[1], not _pit_sealed)
		gate.left = _others_alive
		_pit_gates.append(gate)
	for pd in b.pit_decks:
		var deck := PitDeck.new()
		nav_region.add_child(deck)
		deck.callv("setup", pd)
		_pit_decks.append(deck)
	var st: Dictionary = ruin.spaces[ruin.start]
	# until the colliders exist, hold the player just inside the first doorway (always kept
	# clear); _place_ruin_player then picks the final, checked spot
	player.global_position = st.center + Vector3(0, 1.1, 0)
	if not st.doors.is_empty():
		player.global_position = Vector3(st.doors[0].pos) - Vector3(st.doors[0].normal) * 2.5 + Vector3.UP * 1.1
	_hook_player()
	if Game.sandbox:
		hud.set_sandbox()
		hud.show_message("TEST FLOOR\n%s" % theme.name)
		_fps_readout()
	else:
		hud.set_floor(Game.floor_num)
		hud.show_message("FLOOR %d\n%s" % [Game.floor_num, theme.name])
	await get_tree().physics_frame
	await get_tree().physics_frame
	b.place_torches(get_world_3d().direct_space_state)
	b.place_rubble(get_world_3d().direct_space_state)
	await Game.loading.breathe(0.5)
	if not b.heights and not Game.get_meta("fog_off", false):       # ground fog in every room (torchlit, pushed aside by movers)
		var fog := RuinFog.new()
		add_child(fog)
		fog.setup(b, ruin, player)
	await get_tree().physics_frame                # (the rubble's boxes, before anything is placed round them)
	# props: loose bones and the like (no collision); then the props check drops any that
	# break a rule against the finished floor
	if not Game.get_meta("props_off", false):
		ruin_props = RuinProps.new()
		ruin_props.place(b, ruin, get_world_3d().direct_space_state)
		ruin_props.verify(get_world_3d().direct_space_state)
		ruin_props.build()
	await Game.loading.breathe(0.55)
	if String(theme.get("id", "")) == "grotto":
		RuinGrowth.hang(b, ruin, get_world_3d().direct_space_state)
	elif String(theme.get("id", "")) == "amethyst":
		RuinCrystals.grow(b, ruin, get_world_3d().direct_space_state)
	if b.heights:
		await RuinLook.dress(self, b, ruin, we, Game.floor_num)
	await Game.loading.breathe(0.75)
	_place_ruin_player(st)
	_ruin_lod_tick()
	var lod := Timer.new()                        # rooms far from the player drop to their shell
	lod.wait_time = 0.25
	lod.autostart = true
	lod.timeout.connect(_ruin_lod_tick)
	add_child(lod)
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := -lo
	for sp in ruin.spaces:
		for v: Vector2 in sp.poly:
			lo = lo.min(Vector3(v.x, sp.center.y, v.y))
			hi = hi.max(Vector3(v.x, sp.center.y, v.y))
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 2.0           # (whole 0.25 m voxels: no rounding on every bake)
	nm.agent_max_climb = 0.25       # (steps are 0.2 m)
	nm.region_min_size = 14         # (no patches under 12 m2 cut off from the rest, such as a fallen block's top: a
									# scarab beside one took it for where it stood and flew into its side for good)
	nm.filter_baking_aabb = AABB(lo - Vector3(40, 8, 40), hi - lo + Vector3(80, 30, 80))
	nav_region.navigation_mesh = nm
	nav_region.bake_navigation_mesh(false)        # (not threaded: done by the next line)
	# (_walks_out asks the map below, so async iterations are off, in project.godot: with them on the forced update came back with an
	# empty map. Turning them off here instead left the map empty for good in one start of six, and no enemy could find its way)
	NavigationServer3D.map_force_update(nav_region.get_navigation_map())
	await Game.loading.breathe(0.8)
	var wind := GuideWind.new()
	wind.dungeon = self
	add_child(wind)
	_void_catch(lo.y - 25.0, lo, hi)
	player.safe_min_y = lo.y - 1.5      # (rooms sit well below the old floors' 0)
	if not Game.sandbox:
		await _ruin_floor_content()
		await FightWarm.run(self)
		return
	hud.setup_ruin_minimap(ruin, null, true)
	for i in ruin.spaces.size():
		var sp: Dictionary = ruin.spaces[i]
		if sp.purpose != "fight" or i == ruin.exit:      # (the boss pit stays empty)
			continue
		for k in 2:
			var kind := _pick_ruin_enemy()
			var e: Enemy = ENEMY_SCENES[kind].instantiate()
			var spot := _enemy_spot(i, kind, e.flying)
			if spot == Vector3.INF:
				e.free()
				continue
			entities.add_child(e)
			e.global_position = spot + Vector3.UP * 0.1
			register_enemy(e, false)
	await FightWarm.run(self)
	_test_go()
	if Game.has_meta("sandbox_pit_boss"):                # asked for from the old hub, which has no pit
		var want := String(Game.get_meta("sandbox_pit_boss"))
		Game.remove_meta("sandbox_pit_boss")
		sandbox_boss_pit(want)


## The player, held still, and what the HUD shows of them.
func _hook_player() -> void:
	player.velocity = Vector3.ZERO
	player.died.connect(_on_player_died)
	player.damaged.connect(hud.flash_damage)
	player.health_component.health_changed.connect(hud.set_health)
	hud.set_health(player.health_component.health, player.health_component.MaxHealth)


# ---------------- between runs (Hub) ----------------

## The round hall and its movement course (Drayton, Dec 24 2026).
func _ready_hub() -> void:
	theme = LevelTheme.THEMES[0]
	Game.floor_theme = 0
	Sfx.play_ambience(String(theme.get("id", "")))
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	LevelTheme.apply(theme, grid, we.environment if we else null)
	PropMesh.set_theme(theme)
	if we:                                        # (you should see across it)
		we.environment.ambient_light_energy *= 1.8
		we.environment.fog_density *= 0.45
	get_viewport().use_occlusion_culling = true
	RuinHub.hooked = Game.player_class == "grappler"
	ruin = RuinHub.graph()
	var roof := Node3D.new()
	add_child(roof)
	var b := RuinBuilder.new()
	ruin_builder = b
	b.g = ruin
	b.solid = nav_region
	b.roof = roof
	b.props = entities
	b.theme = theme
	b.ruin_base = 1
	await Game.loading.breathe(0.1)
	await b.build()
	await Game.loading.breathe(0.4)
	player.global_position = Hub.ARRIVE
	player.get_node("Head").rotation.y = atan2(Hub.ARRIVE.x, Hub.ARRIVE.z)          # (toward the pool in the middle)
	player.safe_min_y = -0.5
	_hook_player()
	hud.set_hub()
	var place := Hub.new()
	place.hud = hud
	place.entities = entities
	place.builder = b
	add_child(place)
	while place.figures.size() < Hub.FIGURES.size():      # (built one a frame: Hub._figures)
		await get_tree().process_frame
		await Game.loading.breathe(0.4 + 0.45 * place.figures.size() / Hub.FIGURES.size())
	await get_tree().physics_frame
	await get_tree().physics_frame
	b.place_torches(get_world_3d().direct_space_state)
	place.wake_dummy()                            # (not before: it would land on you, see there)
	if not Game.get_meta("fog_off", false):
		var fog := RuinFog.new()
		add_child(fog)
		fog.setup(b, ruin, player)
	var r := Vector3(RuinHub.OUT, 0, RuinHub.OUT)
	_void_catch(-RuinSandstone.ABYSS + 8.0, -r, r)
	hud.setup_ruin_minimap(ruin, null, true)


## The practice arena (Drayton, Dec 24 2026), and the fight you picked there.
func _ready_practice() -> void:
	theme = LevelTheme.THEMES[0]
	Game.floor_theme = 0
	Sfx.play_ambience(String(theme.get("id", "")))
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	LevelTheme.apply(theme, grid, we.environment if we else null)
	PropMesh.set_theme(theme)
	if we:
		we.environment.ambient_light_energy *= 1.8
		we.environment.fog_density *= 0.45
	ruin = RuinArena.graph()
	var roof := Node3D.new()
	add_child(roof)
	var b := RuinBuilder.new()
	ruin_builder = b
	b.g = ruin
	b.solid = nav_region
	b.roof = roof
	b.props = entities
	b.theme = theme
	b.ruin_base = 1
	await Game.loading.breathe(0.1)
	await b.build()
	await Game.loading.breathe(0.4)
	var fight: bool = Game.practice.foe != ""
	player.global_position = RuinArena.START if fight else RuinArena.ARRIVE
	player.safe_min_y = -0.5
	_hook_player()
	hud.set_sandbox()
	var place := _practice()
	place.furnish(b)
	await get_tree().physics_frame
	await get_tree().physics_frame
	b.place_torches(get_world_3d().direct_space_state)
	_bake_round(RuinArena.FACE - 0.6)
	if not Game.get_meta("fog_off", false):
		var fog := RuinFog.new()
		add_child(fog)
		fog.setup(b, ruin, player)
	hud.setup_ruin_minimap(ruin, null, true)
	if fight:
		place.begin()


func _practice() -> Practice:
	var place := Practice.new()
	place.hud = hud
	place.dungeon = self
	add_child(place)
	return place


## The one round floor of a place without rooms, for its enemies to walk on.
func _bake_round(r: float) -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.agent_radius = 0.5
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.25
	nm.filter_baking_aabb = AABB(Vector3(-r, -1, -r), Vector3(r * 2.0, 4, r * 2.0))
	nav_region.navigation_mesh = nm
	nav_region.bake_navigation_mesh(false)
	NavigationServer3D.map_force_update(nav_region.get_navigation_map())


# ---------------- beyond the last mirror (BossIsland) ----------------

const ISLAND_START := 13.0       # m from its middle you arrive
const ISLAND_WAIT := 2.6         # s he lets you look round before he comes
var island: BossIsland = null    # we are on it

## The run's last fight (Drayton, Dec 23 2026): floor 6's mirror leads here, not to the end of the run. No rooms: `ruin` holds
## the island as its only one, so the map, the mirror and its chest find their way about it.
func _ready_island() -> void:
	var ti := LevelTheme.for_floor(LevelTheme.LAST_FLOOR)
	Game.floor_theme = ti
	Game.last_theme = ti
	theme = LevelTheme.THEMES[ti]
	Sfx.play_ambience(String(theme.get("id", "")))
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	LevelTheme.apply(theme, grid, we.environment if we else null)
	PropMesh.set_theme(theme)
	var seed_v: int = int(Game.get_meta("ruin_seed", debug_seed))
	if Game.replay_seed >= 0:
		seed_v = Game.replay_seed
	elif seed_v < 0:
		seed_v = randi() % 2147483647
	Game.replay_seed = -1
	Game.floor_seed = seed_v
	_boss = "" if Game.sandbox else LevelTheme.boss_for(String(theme.get("id", "")), LevelTheme.LAST_FLOOR, seed_v)
	island = BossIsland.new()
	nav_region.add_child(island)
	if we:
		island.air(we.environment)
	ruin = RuinGraph.new()
	ruin.spaces = [{"kind": "island", "purpose": "fight", "center": Vector3.ZERO, "angle": 0.0, "doors": [], "radius": island.radius(),
			"length": island.radius() * 2.0, "poly": island.outline()}]
	island.shrunk.connect(func():
		ruin.spaces[0].radius = island.radius()
		ruin.spaces[0].poly = island.outline())
	ruin_builder = RuinBuilder.new()
	player.global_position = Vector3(0, 1.1, ISLAND_START)
	_hook_player()
	if Game.sandbox:
		hud.set_sandbox()
		if Game.practice.is_empty():
			_fps_readout()
	else:
		hud.set_island()
		hud.show_message("BEYOND THE MIRROR")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.agent_radius = 0.5
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.25
	nav_region.navigation_mesh = nm
	nav_region.bake_navigation_mesh(false)
	NavigationServer3D.map_force_update(nav_region.get_navigation_map())
	var r := Vector3(island.radius(), 0, island.radius())
	_void_catch(-BossIsland.DEEP, -r, r)
	player.safe_min_y = -0.5
	hud.setup_ruin_minimap(ruin, null, true)
	if not Game.practice.is_empty():
		_practice().begin()
		return
	if Game.sandbox:
		if Game.has_meta("sandbox_pit_boss"):
			var want := String(Game.get_meta("sandbox_pit_boss"))
			Game.remove_meta("sandbox_pit_boss")
			sandbox_boss_pit(want)
		return
	_spawn_boss()
	if _boss != "":
		Game.boss_met(_boss)
	_show_left()


## The ground under a point: cast down from `from_y` (below any ceiling) and return where it
## lands, so spawns never end up under a floor or floating, whatever height a room sits at.
func ground_at(x: float, z: float, from_y: float) -> Vector3:
	var g := ground_hit(x, z, from_y)
	return g if g != Vector3.INF else Vector3(x, from_y - 1.5, z)


## Like ground_at, but Vector3.INF when there's no floor under the point (over the void
## outside the level), so callers can reject the spot instead of dropping things into it.
func ground_hit(x: float, z: float, from_y: float, depth: float = 40.0) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, from_y - depth, z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else Vector3.INF


## A floor spot near the player for sandbox spawns: tries `dist` along `dir`, then nearer and
## swung to either side, keeping only spots the player can see from eye height, that have
## real floor under them no more than 3 m below the player, and room for something of
## `radius`. Falls back to the player's own feet.
func _spot_near_player(dir: Vector3, dist: float, radius: float, avoid: Array = []) -> Vector3:
	var space := get_world_3d().direct_space_state
	var eye := player.global_position + Vector3.UP * 1.5
	var ball := SphereShape3D.new()
	ball.radius = radius
	for d: float in [dist, dist * 0.7, dist * 0.45, 1.5]:
		for swing: float in [0.0, 0.5, -0.5, 1.1, -1.1, 1.8, -1.8, PI]:
			var to := dir.rotated(Vector3.UP, swing) * d
			var target := eye + to
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, target, 1)).is_empty():
				continue
			var g := ground_hit(target.x, target.z, eye.y, 4.5)
			if g == Vector3.INF:
				continue
			var taken := false
			for a: Vector3 in avoid:                 # spots handed out this frame (bodies not in physics yet)
				if Vector2(a.x - g.x, a.z - g.z).length() < radius * 2.0 + 0.8:
					taken = true
			if taken:
				continue
			var pq := PhysicsShapeQueryParameters3D.new()
			pq.shape = ball
			pq.transform = Transform3D(Basis(), g + Vector3.UP * (radius + 0.15))
			pq.collision_mask = 1
			if space.intersect_shape(pq, 1).is_empty():
				return g
	return ground_at(player.global_position.x, player.global_position.z, eye.y)


## A spot on the ground near `around` with room for an enemy (nothing within 0.7 m at body
## height): tries a few places, Vector3.INF if none is clear.
## Put the player on open floor in the start room, with room all round them: the middle if
## it is clear (a rotunda's plinth, a dais or a pier can stand there), else the nearest clear
## spot on rings round it, then just inside a doorway. Faces the first doorway.
func _place_ruin_player(st: Dictionary) -> void:
	var space := get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.radius = 0.75                              # the player's own capsule plus a margin
	body.height = 2.2
	var c: Vector3 = st.center
	var cands: Array = [c]
	for ring: float in [1.5, 3.0, 4.5, 6.0]:
		for k in 12:
			var a := k * TAU / 12.0
			cands.append(c + Vector3(cos(a), 0, sin(a)) * ring)
	for d in st.doors:
		cands.append(Vector3(d.pos) - Vector3(d.normal) * 2.5)
	var spot := Vector3.INF
	for p: Vector3 in cands:
		var rq := PhysicsRayQueryParameters3D.create(Vector3(p.x, c.y + 2.0, p.z), Vector3(p.x, c.y - 2.0, p.z), 1)
		rq.exclude = [player.get_rid()]
		var rh := space.intersect_ray(rq)
		if rh.is_empty() or absf(rh.position.y - c.y) > 0.5:
			continue                                # off the floor, or up on a plinth or dais
		var gnd: Vector3 = rh.position
		var pq := PhysicsShapeQueryParameters3D.new()
		pq.shape = body
		pq.transform = Transform3D(Basis(), gnd + Vector3.UP * 1.2)
		pq.collision_mask = 1
		pq.exclude = [player.get_rid()]
		if not space.intersect_shape(pq, 1).is_empty():
			continue
		var on_stair := false
		for ns in ruin_builder.nospawn:
			if Vector2(gnd.x, gnd.z).distance_to(ns[0]) < ns[1]:
				on_stair = true
		if on_stair:
			continue
		spot = gnd
		break
	if spot == Vector3.INF:
		return                                      # (stays just inside the first doorway)
	player.global_position = spot + Vector3.UP * 1.1
	player.velocity = Vector3.ZERO
	if not st.doors.is_empty():
		var to: Vector3 = Vector3(st.doors[0].pos) - spot
		(player.get_node("Head") as Node3D).rotation.y = atan2(-to.x, -to.z)


func _clear_spot(around: Vector3, spread: float, from_y: float, radius: float = 0.7) -> Vector3:
	var space := get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = radius
	for tries in 24:
		var a := randf() * TAU
		var r := randf_range(0.0, spread)
		var g := ground_hit(around.x + cos(a) * r, around.z + sin(a) * r, from_y, 6.0)
		if g == Vector3.INF or not _open_floor(g, from_y - 1.5, minf(radius, 0.8)):
			continue
		var pq := PhysicsShapeQueryParameters3D.new()
		pq.shape = ball
		pq.transform = Transform3D(Basis(), g + Vector3.UP * maxf(1.1, radius + 0.15))
		pq.collision_mask = 1
		if not space.intersect_shape(pq, 1).is_empty():
			continue
		var near := false
		if ruin_builder:
			for ns in ruin_builder.nospawn:          # not on a stair or a terrace edge
				if Vector2(g.x, g.z).distance_to(ns[0]) < ns[1]:
					near = true
		for t: Vector3 in _taken:                 # not on top of something already placed
			if t.distance_to(g) < radius + 0.9:
				near = true
				break
		if near:
			continue
		_taken.append(g)
		return g
	return Vector3.INF


## True when `g` is the room's own floor (within a step of `floor_y`, not up on a rock or
## plinth), nothing solid is over it (a ray cast from above starts inside a tall platform and
## lands on the floor under it), and the ground `probe` m round it is level, not a ledge.
func _open_floor(g: Vector3, floor_y: float, probe: float) -> bool:
	if absf(g.y - floor_y) > 0.45 or _under_deck(g):
		return false
	var space := get_world_3d().direct_space_state
	var up := PhysicsRayQueryParameters3D.create(g + Vector3.UP * 0.05, g + Vector3.UP * 2.2, 1)
	if not space.intersect_ray(up).is_empty():
		return false
	for k in 4:
		var a := k * TAU / 4.0
		var h := ground_hit(g.x + cos(a) * probe, g.z + sin(a) * probe, g.y + 1.0, 2.0)
		if h == Vector3.INF or absf(h.y - g.y) > 0.3:
			return false
	return true


## True for a point below a raised end (a nave's mezzanine, a great hall's terrace): the space under it is
## walled off, so an enemy put there could never be reached and the floor never cleared.
func _under_deck(p: Vector3) -> bool:
	if ruin == null:
		return false
	for sp in ruin.spaces:
		var mezz := float(sp.get("mezz", 0))
		var tier := float(sp.get("tier_h", 0.0))
		if (mezz == 0.0 and tier == 0.0) or absf(p.y - float(sp.center.y)) > 1.5 \
				or not Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), sp.poly):
			continue
		var u := (p - Vector3(sp.center)).dot(Vector3.RIGHT.rotated(Vector3.UP, -float(sp.angle)))
		var deck := RuinGraph.NAVE_MEZZ_D if tier == 0.0 else float(sp.tier_depth)
		return u * (1.0 if tier > 0.0 else mezz) > float(sp.length) * 0.5 - deck - 0.3
	return false


func _pick_ruin_enemy() -> String:
	var weights := _enemy_weights()
	var total := 0.0
	for k in weights:
		total += weights[k]
	var roll := randf() * total
	for k in weights:
		roll -= weights[k]
		if roll <= 0.0:
			return k
	return "opalbuster"


## Frames per second in the corner, so performance can be checked on real machines.
func _fps_readout() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 12                                  # (under the F1 menu, 13)
	var lb := Label.new()
	lb.position = Vector2(4, 250)
	lb.add_theme_font_size_override("font_size", Game.FONT_SMALL)
	lb.modulate = Color(0.8, 1.0, 0.8)
	cl.add_child(lb)
	hud.add_child(cl)
	var tm := Timer.new()
	tm.wait_time = 0.5
	tm.autostart = true
	tm.timeout.connect(func(): lb.text = "%d fps" % Engine.get_frames_per_second())
	cl.add_child(tm)


# ---------------- full floors on the new generator ----------------

var _taken: Array = []          # spots already used by spawns (so nothing stacks)

## Rooms per floor: 6 or 7 on floor 1, growing to 9.
## How ruined a floor is (1 worn, 2 ruined, 3 collapsed): deeper floors are further gone,
## and now and then a floor is a step better or worse kept than its depth.
static func ruin_level_for_floor(f: int, seed_v: int) -> int:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v + 5
	var lvl := 1 + (f - 1) / 3
	var x := r.randf()
	lvl += -1 if x < 0.15 else (1 if x > 0.85 else 0)
	return clampi(lvl, 1, 3)


## A fixed seed (>= 0) fixes the room count too, so a seed replays the whole floor.
static func ruin_rooms_for_floor(f: int, seed_v: int = -1) -> int:
	var extra := randi() % 2
	if seed_v >= 0:
		var r := RandomNumberGenerator.new()
		r.seed = seed_v + 11
		extra = r.randi() % 2
	return clampi(6 + extra + (f - 1) / 3, 6, 9)


## A clear floor spot in space i (Vector3.INF if none): `radius` of room around it. In a great hall small
## things (loot) also land on its upper level; anything bigger stands on the main floor.
func _room_spot(i: int, radius: float = 0.7, spread_frac: float = 0.6) -> Vector3:
	var sp: Dictionary = ruin.spaces[i]
	var up := float(sp.get("tier_h", 0.0)) if radius < 0.5 and randf() < 0.5 else 0.0
	return _clear_spot(sp.center, float(sp.radius) * spread_frac, sp.center.y + up + 1.5, radius)


## Clear floor each enemy needs round it to start (m): its body and tail, not just its capsule.
const SPAWN_ROOM := {"geodeback": 2.0, "burrower": 2.0, "lasher": 1.6, "opalbuster": 1.4, "toad": 1.4, "sentry": 1.0}
const SPAWN_ROOM_MIN := 0.8
const SPAWN_ROOTED := ["sentry", "lasher"]      # can't walk: never up on a level you have to climb to, but for a stone stand (_roost)
const SPAWN_DOOR_GAP := 5.0                     # from a doorway (less in a small chamber)
const SPAWN_EDGE_GAP := 2.5                     # from a chasm's edge, past the clear floor above
const SPAWN_TERRACE := 0.3                      # walkers that start on a great hall's terrace, if its stair is whole
const SPAWN_WALKWAY := 0.5                      # flyers that start on a great hall's upper level, walkways included

## Where an enemy starts in space i (Vector3.INF if it has no room): anywhere on the open floor, with
## SPAWN_ROOM clear round it. Drayton, Dec 22 2026: walkers fight on open floor, only flyers may start on a
## great hall's walkways. Across a broken chasm bridge walkers start on the side you arrive on.
func _enemy_spot(i: int, kind: String, flying: bool, depth: Dictionary = {}) -> Vector3:
	var sp: Dictionary = ruin.spaces[i]
	var c: Vector3 = sp.center
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -float(sp.angle))      # along a long room
	var tier := float(sp.get("tier_h", 0.0))
	var up := false
	if tier > 0.0 and flying:
		up = randf() < SPAWN_WALKWAY
	elif tier > 0.0 and not kind in SPAWN_ROOTED and not ruin_builder.stair_gaps.has("s%d" % i):
		up = randf() < SPAWN_TERRACE
	var side := 0.0
	if sp.kind == "chasm" and bool(sp.get("broken", false)) and not flying:
		side = _arrival_side(i, ax, depth)
	var box := Rect2(sp.poly[0], Vector2.ZERO)
	for v: Vector2 in sp.poly:
		box = box.expand(v)
	var need: float = SPAWN_ROOM.get(kind, SPAWN_ROOM_MIN)
	# a cramped room settles for less; a walker must be able to walk to a doorway (rubble can cut off a corner)
	# unless nowhere in the room allows it (a pit, or a great hall whose only way out is up a broken stair)
	var walks: bool = not flying and sp.kind != "pit"
	for step: Array in ([[1.0, true], [0.7, true], [0.5, true]] if walks else []) + [[1.0, false], [0.7, false], [0.5, false]]:
		var ease: float = step[0]
		var room := maxf(need * ease, 0.6)
		var gap := minf(SPAWN_DOOR_GAP, float(sp.radius) * 0.7) * ease
		var level := tier if up else 0.0
		for tries in 60:
			var q := box.position + Vector2(randf(), randf()) * box.size
			if not Geometry2D.is_point_in_polygon(q, sp.poly):
				continue
			var u := (Vector3(q.x, c.y, q.y) - c).dot(ax)
			if up and not flying and u < float(sp.length) * 0.5 - float(sp.tier_depth) + room:
				continue                                       # (a walkway, or the terrace's edge)
			if sp.kind == "chasm" and (absf(u) < float(sp.gap) * 0.5 + SPAWN_EDGE_GAP + room or u * side < 0.0):
				continue
			var at := Vector3(q.x, c.y + level, q.y)
			if sp.doors.any(func(d): return Vector3(d.pos).distance_to(at) < gap):
				continue
			var g := _enemy_floor(at, room)
			if g != Vector3.INF and (not step[1] or _walks_out(g, sp)):
				_taken.append(g)
				return g
	return Vector3.INF


## The floor at `at` if it is level and clear for `room` m round it, low rubble included (an enemy
## started against a knee-high stone gets wedged on it); Vector3.INF if not.
func _enemy_floor(at: Vector3, room: float) -> Vector3:
	var g := ground_hit(at.x, at.z, at.y + 1.5, 3.0)
	if g == Vector3.INF or not _open_floor(g, at.y, room):
		return Vector3.INF
	for ns in ruin_builder.nospawn:
		if Vector2(g.x, g.z).distance_to(ns[0]) < ns[1]:
			return Vector3.INF
	for t: Vector3 in _taken:
		if t.distance_to(g) < room + 1.2:
			return Vector3.INF
	var body := CylinderShape3D.new()
	body.radius = room
	body.height = 1.7
	var pq := PhysicsShapeQueryParameters3D.new()
	pq.shape = body
	pq.transform = Transform3D(Basis(), g + Vector3.UP * 1.0)          # (from 0.15 m up)
	pq.collision_mask = 1
	return g if get_world_3d().direct_space_state.intersect_shape(pq, 1).is_empty() else Vector3.INF


## True when there's a walking path from `g` to one of the room's doorways.
func _walks_out(g: Vector3, sp: Dictionary) -> bool:
	var map := nav_region.get_navigation_map()
	for d in sp.doors:
		var to: Vector3 = Vector3(d.pos) - Vector3(d.normal) * 2.0
		var path := NavigationServer3D.map_get_path(map, g, to, true)
		if not path.is_empty() and path[path.size() - 1].distance_to(to) < 1.5:
			return true
	return false


## Which half of a chasm hall you come in on (-1 or 1 along `ax`): the doorway nearest the start.
func _arrival_side(i: int, ax: Vector3, depth: Dictionary) -> float:
	if depth.is_empty():
		depth = _room_depths()
	var best := 999
	var side := 0.0
	for d in ruin.spaces[i].doors:
		var l: Dictionary = ruin.links[d.link]
		var far := int(depth.get(l.b if l.a == i else l.a, 99))
		if far < best:
			best = far
			side = signf((Vector3(d.pos) - Vector3(ruin.spaces[i].center)).dot(ax))
	return side


## Enemies, potions, shards, chests and the merchant on a new-generator floor.
func _ruin_floor_content() -> void:
	_taken.clear()
	_taken.append(player.global_position + Vector3.DOWN * 1.1)
	_ruin_chests()            # (first: its spot is set by the room, so nothing else may take it)
	_ruin_package()
	_ruin_reflection()
	_ruin_workbench()
	await _ruin_enemies()
	_ruin_loot()
	_ruin_merchant()
	_check_pit()                                   # (nothing outside the pit: open at once)
	_show_left()
	hud.setup_ruin_minimap(ruin, null, false)


## F1: into a test floor's boss pit (the last room, behind its portcullis), standing on its floor a few
## metres in from the way in and looking at its middle; with `kind` (a BOSS_SCENES key) that boss is put in the
## middle too, and any other enemy in the pit removed. The old test hub has no pit: it reloads as a new-generator
## sandbox first.
func sandbox_boss_pit(kind: String = "") -> void:
	var out_there: bool = kind in LevelTheme.ISLAND_BOSSES
	if not Game.sandbox:                                 # (a developer run: on a test floor)
		Game.set_meta("sandbox_pit_boss", kind)
		Game.test_floor()
		Game.island = out_there
		return
	if ruin == null or kind != "" and out_there != Game.island:      # (the last floor's bosses fight on the island: over there, or back)
		Game.sandbox_ruin = true
		Game.island = out_there
		Game.sandbox_great = ""
		Game.set_meta("sandbox_pit_boss", kind)
		Game.to_game_scene()
		return
	var sp: Dictionary = ruin.spaces[ruin.exit]
	var c: Vector3 = sp.center
	var floor_y: float = c.y + float(sp.get("tier_h", 0.0)) + 1.5
	var way_in: Vector3 = Vector3(sp.doors[0].pos) - c if not sp.doors.is_empty() else Vector3.FORWARD
	way_in.y = 0.0
	way_in = way_in.normalized() if way_in.length() > 0.1 else Vector3.FORWARD
	var spot := Vector3.INF
	for f: float in [0.6, 0.5, 0.4, 0.3]:
		spot = _clear_spot(c + way_in * float(sp.radius) * f, 1.5, floor_y, 0.8)
		if spot != Vector3.INF:
			break
	if spot == Vector3.INF:
		spot = _room_spot(ruin.exit, 0.8, 0.6)
	if spot == Vector3.INF:
		spot = c
	if kind != "":
		for n in get_tree().get_nodes_in_group("Enemy"):
			var o := n as Enemy
			if o and not o.is_dead and Vector2(o.global_position.x - c.x, o.global_position.z - c.z).length() < float(sp.radius) + 2.0:
				o.remove_from_group("Enemy")
				o.queue_free()
		_spawn_boss(kind)
	if island:
		spot = Vector3(0, 0, ISLAND_START - (BossIsland.RINGS[0] - island.radius()))
	player.global_position = spot + Vector3.UP * 1.1
	player.velocity = Vector3.ZERO
	var to := c - spot
	player.rotation.y = atan2(-to.x, -to.z)               # (-Z forward: looking at the middle)
	if kind != "" and Game.boss_fight.get("boss", "") == kind:
		hud.show_message(RunBuild.text())


## Bosses that stand in the exact middle of the pit, not just near it: the Sentry never moves, so off centre one side had less
## ground to cross (Drayton, Dec 23 2026: "right in the center of the pit so that no side has a distance advantage").
const CENTERED_BOSSES := ["sentry_boss"]


## The floor's boss, in the middle of its pit (the exit room); it waits there until you drop in (EnemyWander). On the island: in
## its middle, facing you, fenced in (BossIsland.FENCE).
func _spawn_boss(kind: String = "") -> void:
	if kind == "":
		kind = _boss
	if island:
		var b: Enemy = BOSS_SCENES[kind].instantiate()
		b.collision_mask |= BossIsland.FENCE
		entities.add_child(b)
		b.global_position = Vector3.UP * 0.05
		_boss_enemy = b
		register_enemy(b, not Game.sandbox)
		if not Game.sandbox:
			(b.get_node("StateMachine/EnemyWander") as EnemyWander)._look_timer = ISLAND_WAIT
		return
	var spot := Vector3.INF
	if kind not in CENTERED_BOSSES:
		spot = _room_spot(ruin.exit, 2.0, 0.25)
		if spot == Vector3.INF:
			spot = _room_spot(ruin.exit, 1.5, 0.5)
	if spot == Vector3.INF:
		spot = ruin.spaces[ruin.exit].center
	var e: Enemy = BOSS_SCENES[kind].instantiate()
	entities.add_child(e)
	e.global_position = spot + Vector3.UP * 0.05
	_pit_boss = e
	if not Game.sandbox:
		_boss_enemy = e
	if not ruin.spaces[ruin.exit].doors.is_empty():
		var to: Vector3 = ruin.spaces[ruin.exit].doors[0].pos - spot
		e.rotation.y = atan2(to.x, to.z)              # facing a way in
	register_enemy(e, not Game.sandbox)
	_taken.append(spot)


## How far each room is from the start, in links (the floor's rooms grow grander and harder
## the further on they are).
func _room_depths() -> Dictionary:
	return ruin.depths()


const ROOM_MOST_MIN := 4         # enemies in one room: at most this many, or ROOM_MOST_K x the floor's average
const ROOM_MOST_K := 1.6
const CHAMBER_MOST := 2          # ... in a small chamber on a long hallway
const EMPTY_DRAW := 4.0          # how much likelier an empty room is to be picked

## A room with nothing in it: at most this many a floor, and never next to the start (Drayton, Dec 23 2026: "too many rooms
## that have nothing more to them than a couple xp crystals"; "i do like some rooms to be empty"). See "Quiet rooms" in
## notes/world-movement.md.
const QUIET_MOST := 1
const FILL_PAIR := 0.4           # how often a room filled past the floor's count gets two scarabs, not a lone enemy
## Rooms with open floor all round, where enemies can burst out of the ground.
const SURPRISE_ROOMS := ["nave", "cavern", "rotunda", "great", "fallen_arches", "giant"]
const WAVE_ROOMS := ["dune_bowl", "island", "chasm", "colonnade"]      # ... and these for a second wave: you are fighting there already
const TRAP_CHANCE := 0.6         # how often the floor's chest is one that springs an ambush
var hidden := 0                  # enemies still under the floor (RoomSurprise), in _enemies_alive but not in the tree
var trap_room := -1              # the room of the chest with an ambush: no other fight in it
var quiet_room := -1             # the room left empty, if any


## Nobody left that you could see: the map shows where the hidden ones are, and they wait no longer.
func only_hidden_left() -> bool:
	if hidden <= 0 and not get_tree().get_nodes_in_group("Enemy").any(func(e): return e.get("asleep") == true):
		return false
	for e in get_tree().get_nodes_in_group("Enemy"):
		if e.get("asleep") != true and not e.is_dead and e != _boss_enemy:
			return false
	return true


## Same mix, elites, mirror requirement and par as the old floors; the further a room is from the start, the more
## enemies it gets and the likelier they are elite. The count is the old floors' too, plus whatever it takes to leave no
## more than QUIET_MOST rooms empty: a scarab pack counts as three, so floor 1's went round only 4 of its 6 rooms.
func _ruin_enemies() -> void:
	if FightDeck.has(ruin.biome, Game.floor_num):
		await _deal_fights()
		return
	# the old floors' count, but never fewer than one more than the floor has rooms
	var count: int = maxi(mini(3 + Game.floor_num * 2, 22), ruin.spaces.size() + 1)
	var rooms: Array = range(ruin.spaces.size())
	rooms.erase(ruin.start)
	rooms.erase(trap_room)
	if _boss != "":
		rooms.erase(ruin.exit)                     # the boss's arena: it fights you alone
		_spawn_boss()
	var kinds: Array[String] = []
	var weights := _enemy_weights()
	for k in weights:
		if weights[k] > 0.0:
			kinds.append(k)
	if Game.floor_num == 1:
		for big in ["geodeback", "burrower"]:
			if weights.has(big):
				kinds.append(big)
	while kinds.size() < count:
		kinds.append(_pick_enemy_type())
	kinds.shuffle()
	var depth := _room_depths()
	var max_d := 1
	for r in rooms:
		max_d = maxi(max_d, int(depth.get(r, 1)))
	var weight := {}
	for r in rooms:
		var w := 1.0 + 2.0 * float(depth.get(r, 1)) / max_d          # the last rooms get about 3x the first
		if ruin.spaces[r].purpose == "passage":
			w *= 0.4                                                   # small chambers on long hallways: a few
		weight[r] = w
	# spread out: the more a room holds the less it draws, and none goes past `most`
	var most := maxi(ROOM_MOST_MIN, ceili(float(count) / rooms.size() * ROOM_MOST_K))
	var load := {}
	var groups := {}                               # room -> [[kind, how many]]
	for r in rooms:
		groups[r] = []
	var used := 0
	for k in kinds:
		var pack := mini(int(PACK_SIZE.get(k, 1)), count - used)
		if pack <= 0:
			break
		var draw := {}
		var total := 0.0
		for r in rooms:
			var has: int = load.get(r, 0)
			var small: bool = ruin.spaces[r].purpose == "passage"
			if has + pack > (CHAMBER_MOST if small else most) or not _fits_room(k, pack, r):
				continue
			draw[r] = weight[r] * (EMPTY_DRAW if has == 0 and not small else 1.0 / (1 + has))
			total += draw[r]
		var roll := randf() * total
		var ri0: int = rooms[-1]
		for r in draw:
			roll -= draw[r]
			ri0 = r
			if roll <= 0.0:
				break
		load[ri0] = int(load.get(ri0, 0)) + pack
		groups[ri0].append([k, pack])
		used += pack
	used += _fill_quiet_rooms(groups, depth)
	var tighten := maxf(1.0 - PAR_FLOOR_TIGHTEN * (Game.floor_num - 1), PAR_FLOOR_MIN)
	_par = roundf((PAR_BASE + used * PAR_PER_ENEMY + ruin.spaces.size() * PAR_PER_ROOM) * tighten)
	_par_enemies = used
	var placed := 0
	for ri in rooms:
		await Game.loading.breathe()
		for g: Array in groups[ri]:
			for _j in int(g[1]):
				var e: Enemy = ENEMY_SCENES[g[0]].instantiate()
				var spot := _roost(ri, g[0])
				if spot == Vector3.INF:
					spot = _enemy_spot(ri, g[0], e.flying, depth)
				if spot == Vector3.INF:
					spot = _room_spot(ri, 0.5, 0.85)
				if spot == Vector3.INF:
					e.free()
					continue
				entities.add_child(e)
				e.global_position = spot + Vector3.UP * 0.05
				register_enemy(e, true)
				var late := float(depth.get(ri, 1)) / max_d
				if (placed == 0 and late >= 0.5) or randf() < Game.elite_chance() * (0.5 + late):
					e.make_elite(_roll_elite_traits())
				placed += 1


## Fights are dealt as cards, a mix of enemies and how it starts (fight_deck.gd; Drayton, Dec 29 2026). Floors 1 and 2 hold more
## enemies than before so that they can share rooms, and their loot shrinks to match (loot_share).
const DEALT_LOOT := {1: 8.2, 2: 8.2, 3: 9.0, 4: 11.0, 5: 13.0, 6: 15.0}      # enemies a floor held before this, which its loot was set for
const DEALT_ELITES := 1.4        # floor 1 used to promise an elite in some rooms: this comes to as many
const QUIET_CHANCE := 0.55       # how often floors 1 and 2 leave a room empty (as often as before)...
const QUIET_LATER := 0.08        # ... and the floors after them
var loot_share := 1.0            # Enemy._drop_loot

func _deal_fights() -> void:
	var depth := _room_depths()
	var rooms: Array = range(ruin.spaces.size())
	rooms.erase(ruin.start)
	rooms.erase(trap_room)
	if _boss != "":
		rooms.erase(ruin.exit)                     # the boss's arena: it fights you alone
		_spawn_boss()
	rooms.shuffle()
	var small := func(r: int) -> bool: return ruin.spaces[r].purpose == "passage"
	if randf() < (QUIET_CHANCE if Game.floor_num <= 2 else QUIET_LATER):                     # never next to the start; a chamber on a hallway if there is one
		var can: Array = rooms.filter(func(r) -> bool: return int(depth.get(r, 1)) > 1)
		can.sort_custom(func(a, b) -> bool: return small.call(a) and not small.call(b))
		if not can.is_empty():
			quiet_room = can[0]
			rooms.erase(quiet_room)
	rooms.sort_custom(func(a, b) -> bool: return int(depth.get(a, 1)) < int(depth.get(b, 1)))
	var cards := FightDeck.deal(ruin.biome, Game.floor_num, rooms.map(func(r) -> Dictionary:
		return {"small": small.call(r), "ambush": String(ruin.spaces[r].kind) in SURPRISE_ROOMS,
				"wave": String(ruin.spaces[r].kind) in SURPRISE_ROOMS + WAVE_ROOMS}),
		Game.fights_seen(ruin.biome), Game.fights_run)
	_man_stands(rooms, cards, depth)
	Game.fights_dealt(ruin.biome, cards.map(func(c) -> String: return c.id))
	# as many elites as before: a champion is the only one on floor 2, and one of several from floor 3
	var champion: bool = cards.any(func(c) -> bool: return c.start == "champion")
	var elites := Game.elite_chance() * (DEALT_ELITES if Game.floor_num <= 2 else 1.0) * (0.0 if champion and Game.floor_num <= 2 else 1.0)
	var used := 0
	for i in rooms.size():
		used += _set_fight(rooms[i], cards[i], depth, elites)
		await Game.loading.breathe(0.82 + 0.08 * i / rooms.size())
	loot_share = minf(float(DEALT_LOOT[Game.floor_num]) / maxf(used, 1.0), 1.0)
	var tighten := maxf(1.0 - PAR_FLOOR_TIGHTEN * (Game.floor_num - 1), PAR_FLOOR_MIN)
	_par = roundf((PAR_BASE + used * PAR_PER_ENEMY + ruin.spaces.size() * PAR_PER_ROOM) * tighten)
	_par_enemies = used


## Rooms with a stone stand swap fights with others, so that somebody is up there to hook over to (RuinRigging). The floor's fights
## stay the ones dealt, and the rooms by the start keep theirs (floor 1 introduces its enemies there).
func _man_stands(rooms: Array, cards: Array, depth: Dictionary) -> void:
	var rooted := func(c: Dictionary) -> bool:
		return c.start != "ambush" and c.groups.any(func(g: Array) -> bool: return g[0] in SPAWN_ROOTED and not (c.start == "wave" and is_same(g, c.groups[-1])))
	var stands := func(r: int) -> bool: return ruin_builder != null and ruin_builder.roosts.has("s%d" % r)
	var takes := func(r: int, c: Dictionary) -> bool:
		var kind := String(ruin.spaces[r].kind)
		return c.start in ["ambush", "wave"] and kind in SURPRISE_ROOMS or c.start == "wave" and kind in WAVE_ROOMS or not c.start in ["ambush", "wave"]
	var near := func(r: int) -> bool: return int(depth.get(r, 1)) <= 1 and Game.floor_num == 1
	for i in rooms.size():
		if not stands.call(rooms[i]) or rooted.call(cards[i]) or near.call(rooms[i]):
			continue
		for j in rooms.size():
			if rooted.call(cards[j]) and not stands.call(rooms[j]) and not near.call(rooms[j]) \
					and (ruin.spaces[rooms[i]].purpose == "passage") == (ruin.spaces[rooms[j]].purpose == "passage") \
					and takes.call(rooms[i], cards[j]) and takes.call(rooms[j], cards[i]):
				var c: Dictionary = cards[i]
				cards[i] = cards[j]
				cards[j] = c
				break


## Puts a card's enemies in room `ri`. Returns how many there are, those still under the floor included.
func _set_fight(ri: int, card: Dictionary, depth: Dictionary, elites := 0.0) -> int:
	var up: Array = []                             # standing there
	var under: Array = []                          # [kind, how many] still to burst out
	var groups: Array = card.groups.filter(func(g: Array) -> bool: return g[0] in SPAWN_ROOTED) + card.groups.filter(func(g: Array) -> bool: return not g[0] in SPAWN_ROOTED)
	for g: Array in groups:                        # (those that can't walk first: the others stand round them)
		var n: int = mini(int(g[1]), CHAMBER_MOST) if ruin.spaces[ri].purpose == "passage" else int(g[1])
		if card.start == "ambush" and not g[0] in FightDeck.DOZES or card.start == "wave" and is_same(g, card.groups[-1]):
			under.append([g[0], n])
			continue
		for _j in n:
			var e: Enemy = ENEMY_SCENES[g[0]].instantiate()
			var spot := _fight_spot(ri, g[0], e.flying, depth, up)
			if spot == Vector3.INF:
				e.free()
				continue
			entities.add_child(e)
			e.global_position = spot + Vector3.UP * 0.05
			register_enemy(e, true)
			up.append(e)
			if card.start == "ambush":
				e.doze()
	if card.start == "champion":                   # the last of them that isn't a small one of a pair or pack
		var best: Array = up.filter(func(e) -> bool: return not kind_of(e) in ["scarab", "wisp"])
		if best.is_empty():
			best = up
		if not best.is_empty():
			best[-1].make_elite(_roll_elite_traits())
	else:
		for e: Enemy in up:
			if not e.asleep and randf() < elites:
				e.make_elite(_roll_elite_traits())
	if under.is_empty():
		for e: Enemy in up:
			if e.asleep:
				_surprise(ri, "dozing").sleeper = e
		return up.size()
	var s := _bury(ri, under, "wave" if card.start == "wave" else "buried")
	s.others = up
	if Game.floor_num > 2:                         # (floors 1 and 2: only those you can see)
		for row: Array in s.enemies:
			if randf() < elites:
				row.append(_roll_elite_traits())
	return up.size() + s.enemies.size()


## A free stone stand in room `ri` for an enemy that can't walk (RuinRigging), up there or out over the drop: hook over to it.
const ROOST_CHANCE := 0.9
func _roost(ri: int, kind: String) -> Vector3:
	if ruin_builder == null or not kind in SPAWN_ROOTED or randf() > ROOST_CHANCE:
		return Vector3.INF
	for top: Vector3 in ruin_builder.roosts.get("s%d" % ri, []):
		if not _taken.has(top):
			_taken.append(top)
			return top
	return Vector3.INF


## Where one of a fight's enemies stands: those that can't walk out in the middle and well apart, and the others round them, so that
## you can swing round one and sweep the rest up with the rope (Drayton, Dec 31 2026, "living pillars"; they stood deep in the room
## with the others between them and the way in). With nobody rooted, the others stand toward the way you come in.
const FIGHT_TRIES := 4
const ROOTED_APART := 8.0        # m
const ROUND_IT := Vector2(3.6, 6.0)      # m from the rooted one the others stand, if there is room
func _fight_spot(ri: int, kind: String, flying: bool, depth: Dictionary, others: Array) -> Vector3:
	var roost := _roost(ri, kind)
	if roost != Vector3.INF:
		return roost
	var way_in := _way_in(ri, depth)
	var mid: Vector3 = ruin.spaces[ri].center
	var best := Vector3.INF
	var top := -INF
	var by: Array = [] if kind in SPAWN_ROOTED else others.filter(func(o: Enemy) -> bool: return kind_of(o) in SPAWN_ROOTED)
	if not by.is_empty():
		var o: Enemy = by.pick_random()
		var near := _spot_by(ri, kind, flying, o.global_position)
		if near != Vector3.INF:
			return near
	for k in FIGHT_TRIES:
		var at := _enemy_spot(ri, kind, flying, depth)
		if at == Vector3.INF:
			break
		_taken.pop_back()
		var score := 0.0
		var rooted: Array = others.filter(func(o: Enemy) -> bool: return kind_of(o) in SPAWN_ROOTED)
		if kind in SPAWN_ROOTED:
			score = -Vector2(at.x - mid.x, at.z - mid.z).length()
			for o: Enemy in rooted:
				score -= maxf(ROOTED_APART - at.distance_to(o.global_position), 0.0) * 3.0
		else:
			score = -at.distance_to(way_in)
		if score > top:
			top = score
			best = at
	if best == Vector3.INF:
		return _room_spot(ri, 0.5, 0.85)
	_taken.append(best)
	return best


## Clear floor for a `kind` round `it`, on the room's own level; INF if there is none.
func _spot_by(ri: int, kind: String, flying: bool, it: Vector3) -> Vector3:
	var sp: Dictionary = ruin.spaces[ri]
	var room: float = SPAWN_ROOM.get(kind, SPAWN_ROOM_MIN)
	var turn := randf() * TAU
	for k in 24:
		var o := Vector2.from_angle(turn + TAU * 0.382 * k) * randf_range(ROUND_IT.x, ROUND_IT.y)
		var q := Vector2(it.x, it.z) + o
		if not Geometry2D.is_point_in_polygon(q, sp.poly):
			continue
		if sp.doors.any(func(d) -> bool: return Vector2(d.pos.x, d.pos.z).distance_to(q) < minf(SPAWN_DOOR_GAP, float(sp.radius) * 0.7)):
			continue
		var g := _enemy_floor(Vector3(q.x, sp.center.y, q.y), room * (1.0 if k < 12 else 0.7))
		if g != Vector3.INF and (flying or _walks_out(g, sp)):
			_taken.append(g)
			return g
	return Vector3.INF


## The doorway of room `ri` nearest the start.
func _way_in(ri: int, depth: Dictionary) -> Vector3:
	var best := 999
	var at: Vector3 = ruin.spaces[ri].center
	for d in ruin.spaces[ri].doors:
		var l: Dictionary = ruin.links[d.link]
		var far := int(depth.get(l.b if l.a == ri else l.a, 99))
		if far < best:
			best = far
			at = d.pos
	return at


func _fits_room(kind: String, pack: int, r: int) -> bool:
	return ruin.spaces[r].purpose != "passage" or (pack <= CHAMBER_MOST and float(SPAWN_ROOM.get(kind, 0.0)) < 2.0)


## Leave at most QUIET_MOST rooms without a fight: one with two groups gives one up, else a small group is added.
## Returns how many enemies it added.
func _fill_quiet_rooms(groups: Dictionary, depth: Dictionary) -> int:
	var none: Array = groups.keys().filter(func(r) -> bool: return groups[r].is_empty())
	var keep: Array = none.filter(func(r) -> bool: return int(depth.get(r, 1)) > 1)
	keep.shuffle()
	keep.sort_custom(func(a, b) -> bool: return ruin.spaces[a].purpose == "passage" and ruin.spaces[b].purpose != "passage")
	keep = keep.slice(0, QUIET_MOST)                # (a small chamber on a hallway is the best place to catch your breath)
	quiet_room = keep[0] if not keep.is_empty() else -1
	var lone: Array = []
	var weights := _enemy_weights()
	for k in weights:
		if not PACK_SIZE.has(k) and float(SPAWN_ROOM.get(k, 0.0)) < 2.0:
			lone.append(k)
	var added := 0
	for r in none:
		if r in keep:
			continue
		var from: Array = groups.keys().filter(func(o) -> bool: return groups[o].size() > 1 and groups[o].any(func(g) -> bool: return _fits_room(g[0], g[1], r)))
		if not from.is_empty():
			var o: int = from.pick_random()
			var g: Array = groups[o].filter(func(x) -> bool: return _fits_room(x[0], x[1], r)).pick_random()
			groups[o].erase(g)
			groups[r].append(g)
		elif weights.has("scarab") and randf() < FILL_PAIR:
			groups[r].append(["scarab", 2])
			added += 2
		else:
			groups[r].append([lone.pick_random(), 1])
			added += 1
	return added


func _surprise(ri: int, kind: String) -> RoomSurprise:
	var s := RoomSurprise.new()
	s.dungeon = self
	s.room = ri
	s.kind = kind
	if ruin.biome != "sandstone":
		s.dust = Color(0.36, 0.42, 0.3) if ruin.biome == "grotto" else Color(0.5, 0.42, 0.56)
	entities.add_child(s)
	s.global_position = ruin.spaces[ri].center
	s.add_to_group("Surprise")
	return s


## Enemies under the floor of space ri (`rows`: [kind, how many]...), spread over it. "buried" ones burst out as you walk in,
## a "wave" when the others are half dead.
func _bury(ri: int, rows: Array, how: String) -> RoomSurprise:
	var s := _surprise(ri, how)
	for row: Array in rows:
		for k in int(row[1]):
			var at := _enemy_spot(ri, row[0], false)
			if at == Vector3.INF:
				at = _room_spot(ri, 0.5, 0.85)
			if at != Vector3.INF:
				s.enemies.append([row[0], at])
	hidden += s.enemies.size()
	_enemies_alive += s.enemies.size()
	return s


## What a trapped chest springs on you: a scarab pack in Sandstone, two of the biome's smaller enemies after it.
func _set_trap(chest: Node3D) -> void:
	var s := _surprise(trap_room, "chest")
	s.chest = chest
	var kinds: Array = _enemy_weights().keys().filter(func(k) -> bool: return float(SPAWN_ROOM.get(k, 0.0)) < 2.0)
	for k in (int(PACK_SIZE.scarab) if ruin.biome == "sandstone" else 2):
		var kind: String = "scarab" if ruin.biome == "sandstone" else kinds.pick_random()
		var at := _enemy_spot(trap_room, kind, false)
		if at != Vector3.INF:
			s.enemies.append([kind, at])


## Something was taken from a chest (Chest.take).
func on_chest_taken(chest: Node3D) -> void:
	for s in get_tree().get_nodes_in_group("Surprise"):
		if s.chest == chest:
			s.spring()


## About as much XP lies about as before (1.5 crystals a room), but as trails (ShardTrail): the quiet room's first, then
## rooms that have a slide, a dash or platforms of their own.
const TRAIL_LEN := 5

func _ruin_loot() -> void:
	var rooms: Array = range(ruin.spaces.size())
	rooms.erase(ruin.start)
	if _boss != "":
		rooms.erase(ruin.exit)
	for i in rooms:
		if randf() < 0.15:
			var at := _room_spot(i, 0.3, 0.8)
			if at != Vector3.INF:
				var p = POTION_SCENE.instantiate()
				p.pop = false
				entities.add_child(p)
				p.global_position = at + Vector3.UP * 0.35
	var want := roundi(rooms.size() * 1.5 / TRAIL_LEN)
	rooms.shuffle()
	var rank := func(i: int) -> int:
		if i == quiet_room:
			return 0
		var s: Dictionary = ruin.spaces[i]
		return 1 if s.kind in ["island", "dune_bowl", "fallen_arches"] or not s.get("hang_routes", []).is_empty() else 2
	rooms.sort_custom(func(a, b) -> bool: return rank.call(a) < rank.call(b))
	for i in rooms:
		if want <= 0:
			return
		if ShardTrail.place(self, i) > 0:
			want -= 1


## A random spot on space i's main floor, whatever else stands there (Vector3.INF if it missed).
func _floor_in(i: int) -> Vector3:
	var sp: Dictionary = ruin.spaces[i]
	var a := randf() * TAU
	var r := randf() * float(sp.radius) * 0.7
	var p := Vector3(sp.center) + Vector3(cos(a), 0, sin(a)) * r
	if not Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), sp.poly):
		return Vector3.INF
	var g := ground_hit(p.x, p.z, float(sp.center.y) + 1.5, 3.0)
	return g if g != Vector3.INF and _open_floor(g, sp.center.y, 0.6) else Vector3.INF


## One chest a floor (no vault on these floors yet), in a room that isn't the start or the boss's pit.
func _ruin_chests() -> void:
	var rooms: Array = range(ruin.spaces.size())
	rooms.erase(ruin.start)
	if _boss != "":
		rooms.erase(ruin.exit)
	rooms.shuffle()
	# rooms with a chest rule (a dais, a stair up to a terrace) are the likelier place for it
	if ruin_builder and randf() < CHEST_RULE_ROOM:
		rooms.sort_custom(func(a, b): return ruin_builder.chest_spots.has("s%d" % a) and not ruin_builder.chest_spots.has("s%d" % b))
	var trap := randf() < float(Game.get_meta("chest_trap_test", TRAP_CHANCE))
	if trap:                                       # a chest with a catch: its room has no other fight
		var ok := func(i: int) -> bool: return String(ruin.spaces[i].kind) in SURPRISE_ROOMS and i != ruin.exit
		rooms.sort_custom(func(a, b): return ok.call(a) and not ok.call(b))
		trap = not rooms.is_empty() and ok.call(rooms[0])
	var want := String(Game.get_meta("chest_test_kind", ""))      # (tests: put it in a room of this kind)
	if want != "":
		rooms.sort_custom(func(a, b): return ruin.spaces[a].kind == want and ruin.spaces[b].kind != want)
	for i in rooms:
		var at := Vector3.INF
		# the room's own rule first (on a dais, or past the top of its stair: RuinBuilder.chest_spots)
		var rule = ruin_builder.chest_spots.get("s%d" % i) if ruin_builder else null
		if rule != null:
			at = ground_hit(rule.x, rule.z, rule.y + 1.5, 3.0)
			if at != Vector3.INF and absf(at.y - rule.y) > 0.3:
				at = Vector3.INF                      # (something else is there: fall back)
			if at == Vector3.INF:
				push_warning("RuinBuilder: chest rule for room %d (%s) not usable, placed freely" % [i, ruin.spaces[i].kind])
			if at != Vector3.INF:
				_taken.append(at)
		if at == Vector3.INF:
			at = _room_spot(i, 0.9, 0.7)
		if at == Vector3.INF:
			continue
		var c = CHEST_SCENE.instantiate()
		entities.add_child(c)
		c.global_position = at
		if trap and String(ruin.spaces[i].kind) in SURPRISE_ROOMS and i != ruin.exit:
			trap_room = i
			_set_trap(c)
		return


func _ruin_merchant() -> void:
	if not Game.shop_here:
		return
	var rooms: Array = range(ruin.spaces.size())
	rooms.erase(ruin.start)
	rooms.erase(trap_room)
	if _boss != "":
		rooms.erase(ruin.exit)
	rooms.shuffle()
	for room: float in [1.5, 1.0]:                 # room to throw the cloak open, if any has it
		for i in rooms:
			var at := _room_spot(i, room, 0.7)
			if at == Vector3.INF or at.distance_to(player.global_position) < 8.0:
				continue
			var m := Merchant.new()
			entities.add_child(m)
			m.global_position = at
			return


## What was ordered from the merchant on the floor before: a few steps ahead of where you arrive.
func _ruin_package() -> void:
	if Game.order.is_empty():
		return
	var feet := player.global_position + Vector3.DOWN * 1.1
	var ahead := -(player.get_node("Head") as Node3D).global_basis.z          # (the way you look as you arrive)
	ahead = Vector3(ahead.x, 0, ahead.z).normalized()
	var at := Vector3.INF
	for far: float in [4.2, 3.6, 5.0, 3.0]:
		at = _clear_spot(feet + ahead * far, 0.8, feet.y + 1.5, 0.6)
		if at != Vector3.INF and at.distance_to(feet) > 1.6:
			break
	if at == Vector3.INF:
		at = _room_spot(ruin.start, 0.6)
	if at == Vector3.INF:
		at = feet + ahead * 1.8
	var b := Package.new()
	b.item = Game.order
	Game.order = {}
	entities.add_child(b)
	b.global_position = at
	b.rotation.y = atan2(feet.x - at.x, feet.z - at.z)
	_taken.append(at)


## A Reflection to take or leave, by where you arrive: developer runs only while it is a test (notes/reflections.md).
func _ruin_reflection() -> void:
	if not Game.tree_rules or not Game.dev_run or Game.sandbox:        # (they are parts now: PartFX)
		return
	var left := Reflections.LIST.keys().filter(func(id): return not Game.reflections.has(id))
	if left.is_empty():
		return
	var at := _room_spot(ruin.start, 0.7)
	if at == Vector3.INF:
		return
	var s := ReflectionStand.new()
	s.id = left.pick_random()
	entities.add_child(s)
	s.global_position = at
	_taken.append(at)


## The workbench: from floor 3 (Drayton, Dec 23 2026), its back to a wall of the exit room, or of the nearest room to it that has the wall free (on a
## boss floor the nearest before the pit).
func _ruin_workbench() -> void:
	if Game.floor_num < 3 or not Game.tree_rules:            # (it changes what a part does, and those are fixed: PartFX)
		return
	var far := {ruin.exit: 0}                      # rooms by how many doorways they are from the exit
	var line: Array = [ruin.exit]
	for i in line:
		for l in ruin.links:
			if i in [l.a, l.b]:
				var to: int = l.b if l.a == i else l.a
				if not far.has(to):
					far[to] = far[i] + 1
					line.append(to)
	line.erase(ruin.start)
	line.append(ruin.start)
	line.erase(trap_room)
	if _boss != "":
		line.erase(ruin.exit)
	for i in line:
		var at := _bench_wall(i)
		if at.origin == Vector3.INF:
			continue
		var b := Workbench.new()
		entities.add_child(b)
		b.global_transform = at
		_taken.append(at.origin)
		_taken.append(at.origin + at.basis.z * 1.2)      # (room to stand at it)
		return
	push_warning("No wall for the workbench")


## Where a workbench can stand in space i: its back to a wall, clear floor under and before it, off the doorways and stairs.
func _bench_wall(i: int) -> Transform3D:
	var sp: Dictionary = ruin.spaces[i]
	var space := get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 1.5, 2.2)
	var flip := randf() * TAU
	var plain: Array = sp.get("plain", [])        # (a mine's walls are too rough but for these)
	for k in 48:
		var from: Vector3 = sp.center + Vector3.UP * 1.2
		if k >= 24:                                # (a pillar or a chasm in the middle: from anywhere in the room)
			from += Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * float(sp.radius) * 0.6
		var dir := Vector3.BACK.rotated(Vector3.UP, flip + k * 2.4)
		if k < plain.size():
			dir = Vector3(plain[k].x - from.x, 0, plain[k].y - from.z).normalized()
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * (float(sp.radius) * 2.0 + 4.0), 1))
		if hit.is_empty() or absf(hit.normal.y) > 0.1:
			continue
		var out: Vector3 = Vector3(hit.normal.x, 0, hit.normal.z).normalized()
		var face := Basis(Vector3.UP.cross(out), Vector3.UP, out)
		var at: Vector3 = hit.position + out * 0.55
		if not Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), sp.poly) or sp.doors.any(func(d): return Vector3(d.pos).distance_to(at) < 3.0):
			continue
		var g := ground_hit(at.x, at.z, from.y, 3.0)
		if g == Vector3.INF or absf(g.y - float(sp.center.y)) > 0.4:
			continue
		# the wall behind both ends, and level floor under every corner and where you stand
		var ok := true
		for x: float in [-0.95, 0.95]:
			var o := g + face.x * x + Vector3.UP
			var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(o, o - out * 1.0, 1))
			ok = ok and not wall.is_empty()
			for z: float in [-0.3, 0.4, 1.6]:
				var f := ground_hit(o.x + out.x * z, o.z + out.z * z, g.y + 1.0, 2.0)
				ok = ok and f != Vector3.INF and absf(f.y - g.y) < 0.12
		for t: Vector3 in _taken:
			ok = ok and t.distance_to(g) > 2.6
		for ns in ruin_builder.nospawn:
			ok = ok and Vector2(g.x, g.z).distance_to(ns[0]) > float(ns[1]) + 0.8
		if not ok:
			continue
		var pq := PhysicsShapeQueryParameters3D.new()
		pq.shape = box
		pq.transform = Transform3D(face, g + out * 0.75 + Vector3.UP * 0.95)
		pq.collision_mask = 1
		if space.intersect_shape(pq, 1).is_empty() and _walks_out(g + out * 1.3, sp):
			return Transform3D(face, g)
	return Transform3D(Basis(), Vector3.INF)


## A wide catch area far below the floor: anything that ever falls out of the level is a
## void fall (player back to safe ground, enemies gone), never an endless drop.
func _void_catch(y: float, lo: Vector3, hi: Vector3) -> void:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 0xFFFFFFFF
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(hi.x - lo.x + 200.0, 10.0, hi.z - lo.z + 200.0)
	cs.shape = box
	area.add_child(cs)
	add_child(area)
	area.global_position = Vector3((lo.x + hi.x) * 0.5, y, (lo.z + hi.z) * 0.5)
	area.body_entered.connect(_on_void_entered)


# ---------------- level detail by distance (new generator) ----------------

const LOD_LINKS := 2             # rooms more than this many links away show only their stone shell
var _lod_shown := {}             # group -> bool
var _lod_here: Array = []        # the room(s) the player was last found in

## Which rooms the player is in (or the two ends of the hallway they're walking).
func _player_rooms() -> Array:
	var p := player.global_position
	var q := Vector2(p.x, p.z)
	var found := []
	for i in ruin.spaces.size():
		var sp: Dictionary = ruin.spaces[i]
		if absf(p.y - float(sp.center.y)) < 10.0 and Geometry2D.is_point_in_polygon(q, sp.poly):
			found.append(i)
	if found.is_empty():
		var best := INF
		for l in ruin.links:
			for pt: Vector3 in l.path:
				var dd := Vector2(pt.x, pt.z).distance_to(q)
				if dd < best:
					best = dd
					found = [l.a, l.b]
		if best > RuinGraph.HALL_W * 2.0:
			found = []
	return found if not found.is_empty() else _lod_here


## The kind of room the player stands in for the music (MusicDirector): a ruin space's kind,
## "hall" between rooms, "" when unknown (old generator, test hub).
func music_room() -> String:
	if ruin == null or player == null or not is_instance_valid(player):
		return ""
	var p := player.global_position
	var q := Vector2(p.x, p.z)
	for sp: Dictionary in ruin.spaces:
		if absf(p.y - float(sp.center.y)) < 10.0 and Geometry2D.is_point_in_polygon(q, sp.poly):
			return String(sp.kind)
	return "hall"


## Show each room's and hallway's fine detail (kit pieces, torches, braziers) only within
## LOD_LINKS links of where the player is; further away, just the walls, floors and ceilings.
func _ruin_lod_tick() -> void:
	if ruin == null or ruin_builder == null or player == null:
		return
	var here := _player_rooms()
	if here.is_empty():
		return
	_lod_here = here
	var adj := {}
	for l in ruin.links:
		adj.get_or_add(l.a, []).append(l.b)
		adj.get_or_add(l.b, []).append(l.a)
	var depth := {}
	var todo := []
	for r in here:
		depth[r] = 0
		todo.append(r)
	while not todo.is_empty():
		var x: int = todo.pop_front()
		for y in adj.get(x, []):
			if not depth.has(y):
				depth[y] = depth[x] + 1
				todo.append(y)
	for grp: String in ruin_builder.group_rooms:
		var dmin := 99
		for r in ruin_builder.group_rooms[grp]:
			dmin = mini(dmin, int(depth.get(r, 99)))
		var show := dmin <= LOD_LINKS
		if _lod_shown.get(grp, true) == show and _lod_shown.has(grp):
			continue
		_lod_shown[grp] = show
		for n in ruin_builder.details.get(grp, []):
			if is_instance_valid(n):
				n.visible = show
				if n is Node3D and not (n is GeometryInstance3D):
					n.process_mode = Node.PROCESS_MODE_INHERIT if show else Node.PROCESS_MODE_DISABLED   # hidden torches stop flickering
	_idle_far_enemies(depth)


const IDLE_LINKS := 1            # enemies more than this many links from the player's room idle...
const IDLE_DIST := 30.0          # ...if they're also this far away and unhurt (so nothing chasing you freezes)

## Far-away enemies stop thinking and moving until the player comes within a link of their
## room. One that's close, hurt or already following the player never idles.
func _idle_far_enemies(depth: Dictionary) -> void:
	var pp := player.global_position
	for e in get_tree().get_nodes_in_group("Enemy"):
		var en := e as Node3D
		if en == null or not en.is_inside_tree() or en.get("is_dead"):
			continue
		var room := _ruin_room_at(en.global_position)
		var d := int(depth.get(room, 99)) if room >= 0 else 0
		var hc = en.get("health_component")
		var hurt: bool = hc != null and float(hc.health) < float(hc.MaxHealth)
		var idle := d > IDLE_LINKS and en.global_position.distance_to(pp) > IDLE_DIST and not hurt
		var want := Node.PROCESS_MODE_DISABLED if idle else Node.PROCESS_MODE_INHERIT
		if en.process_mode != want:
			en.process_mode = want


## The room a point is in (or the nearer end of the hallway it's in); -1 if neither.
func _ruin_room_at(p: Vector3) -> int:
	var q := Vector2(p.x, p.z)
	for i in ruin.spaces.size():
		var sp: Dictionary = ruin.spaces[i]
		if absf(p.y - float(sp.center.y)) < 10.0 and Geometry2D.is_point_in_polygon(q, sp.poly):
			return i
	var best := INF
	var room := -1
	for l in ruin.links:
		var path: PackedVector3Array = l.path
		for k in path.size():
			var dd := Vector2(path[k].x, path[k].z).distance_to(q)
			if dd < best:
				best = dd
				room = l.a if k < path.size() / 2 else l.b
	return room if best < RuinGraph.HALL_W * 2.0 else -1
