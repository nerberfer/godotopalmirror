extends Node
## Autoload "Game": everything that survives between floors (and the save file).
## Player numbers come from `stats`, recomputed from equipped parts + boons.

signal xp_changed(xp: int, need: int, level: int)
signal coins_changed(amount: int)
signal leveled_up(level: int)
signal skills_changed
signal stats_changed
signal inventory_changed
signal item_crumbled(item_name: String)    # a Rusted part was replaced
signal potions_changed(count: int)

const SAVE_PATH := "user://save.cfg"      # settings and keys; progress is in the save files (SaveSlots)
const GAME_SCENE := "res://scenes/game_root.tscn"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const BAG_SIZE := 15
## Fraction of a floor's enemies you must slay before the mirror (exit) wakes up.
# ---- mode ----
var sandbox := false
var dev_floor := 1        # main-menu dev tool: start the next run on this floor
var island := false       # beyond the last floor's mirror, on the last boss's island (Dungeon._ready_island)
var dev_start := false    # main-menu dev tool: the next run is a developer run (any floor, even 1)
var combo_groove := true  # the combo beat: a music bed and drums played by your string (ComboGroove; a trial, F1 Compare tab: Music turns it off)
var music_v2 := true    # the music that follows the game (MusicDirector); off: the classic combo beat, or only ambience (F1 Compare tab: Music)
var flawless_timing := true   # a Flawless hit takes a click dead on the cue too, and has its own note and opal look (MeleeCombo._judge; F1 Compare tab: Flawless)
var guide_wind := true    # with a combo, between fights, a soft wind blows toward the nearest enemies (GuideWind; F1 Compare tab: Wind)
var enemy_holds := false  # combo hits hold an enemy (Enemy.beat_hold: no new attack until its poise runs out), as before Dec 28 2026; off: they attack on their own rhythm, in turns (Enemy._my_turn; a trial, F1 Compare tab: Enemies)
var kill_blows := true        # killing blows (a weapon hit that kills) set things off, not the last swing of a loop (KillBlows; a trial, F1 Compare tab: Big moment)
var combo_timer := true   # combos run on a timer that hits fill, and end when you lose health (MeleeCombo.running; a trial, F1 Compare tab: Combo rules)
var swing3d := true        # 3D swing paths (MeleeCombo shapes with "path"); off: the old flat swings, to compare
var swing_len := {}        # 3D swings per weapon head: strike length x this (default 2), same beat
var swing_cam := {}        # 3D swings per weapon head: camera roll and dip with the swing (default 1, 0 = off)
func swing_len_of(head: String) -> float:
	return float(swing_len.get(head, 2.0))
func swing_cam_of(head: String) -> float:
	return float(swing_cam.get(head, 1.0))
var dev_run := false      # a developer run: F1 dev menu, no best-run records     # test arena: no floors, spawn things from the F1 panel
var god := false         # sandbox: ignore damage
var player_class := "guardian"   # picked before each run (ItemDB.CLASSES): decides the off-hand
var sandbox_theme := 0   # sandbox: which LevelTheme the test rooms use
var sandbox_vault_floor := 1   # sandbox: the storeroom is a vault with this floor's jump puzzle
var sandbox_layout := ""       # sandbox: room type for every test room ("" = a mix)
var sandbox_ruin := true        # sandbox: build the floor with the new generator (RuinGraph); false = the old test hub
var ruin_rooms := 6
var ruin_force_kind := ""      # tests: make room 1 of every new floor this kind ("great", ...)
var ruin_floors := true        # normal floors use the new generator (false = the old grid floors)
var sandbox_great := ""        # sandbox: "" = the usual hub; else a hub + one great room of this type

# ---- current run ----
var floor_num: int = 1
# ---- combo style (Drayton, Dec 13 2026): every run starts with the whole combo system (all
# special strikes); enemies on later floors ask for longer, more varied strings.
# The opal clear chest rewards a floor cleared without losing any health to a hit. ----
const STYLE_MOVES := ["dash", "jump", "slide", "milestone"]    # the special strikes and combo milestones (inventory chips)
var floor_hurt := false         # lost health to a hit on this floor: no opal chest (Player.on_damage)
## F1 Effects tab (sandbox and dev runs only): synergy effects switched on without gear, merged
## into stats by recalc. "props": legendary property ids; "affix": affix id -> value.
var dev_effects := {"props": {}, "affix": {}}
## Same tab: status -> pips the weapon in your hand shows it at (WeaponLooks), whatever your gear says.
var dev_looks := {}
var dev_off_looks := {}         # the same for the off-hand
## F1 > Skills: notables and keystones switched on without learning them (perk -> true).
var dev_perks := {}
## The game as it was before parts had fixed effects (Drayton, Dec 30 2026: "we can do away with the tree for now and maybe reincorporate it
## later"; notes/parts.md): the skill tree, XP and levels, rolled bonus lines and reforging. On, all of that is back; tests of it set it.
var tree_rules := false
var had := {}                    # parts picked up this run (PartFX.key -> true): they don't turn up again
## Reflections found this run (Reflections.LIST id -> true), and those F1 > Effects switched on.
var reflections := {}
var dev_reflections := {}
var last_theme: int = -1        # LevelTheme index of the previous floor (no repeats)
var floor_seed: int = -1        # layout seed of the current floor (shown in bug reports)
var floor_theme: int = -1       # LevelTheme index of the current floor
var replay_seed: int = -1       # dev: >= 0 makes the next floor load rebuild this layout
# ---- progression within a run: shards are XP, coins buy things at merchants ----
var xp: int = 0                 # towards the next level
var level: int = 1
var skill_points: int = 0
var fresh_skills := {}         # learned since the tree's screen opened, so still undoable: {id: the last node of the click that bought it}
var at_mirror := false          # the level-up screen after the mirror is open: skill points can be spent
var level_screen := false       # show the level-up screen when the next floor loads
var mirror_from := 1            # the level before the last mirror's level-ups (for the level-up screen)
const SkillTree := preload("res://scripts/Important/skill_tree.gd")
const PartFX := preload("res://scripts/Items/part_fx.gd")
var tree: SkillTree             # this run's skill tree (rolled in new_run)
var skills: Dictionary = {}     # learned skill-tree node ids -> true
var perks: Dictionary = {}      # what learned notables and keystones do ("kindling", "air_jump"...) -> true
var coins: int = 0
var floors_since_shop := 0
var shop_here := false          # does this floor have a merchant?
var kills: int = 0
# for the run log (RunLog, Drayton, Dec 22 2026): written once when a run ends
const RunLog := preload("res://scripts/Important/run_log.gd")
var run_live := false           # a run is being played and isn't in the log yet
var run_time := 0.0             # s played, pauses left out
var damage_taken := 0.0
var best_string := 0.0          # the most damage one string dealt...
var best_links := 0             # ... the longest one's count...
var best_links_damage := 0.0    # ... and what it had dealt at that count
var combo_place := 0            # where best_links ranks among the save's logged runs (1 = best), 0 = nothing to rank against
var bosses: Array = []          # ids of the floor bosses beaten
var floors_cleared: Array = []  # {"floor", "time", "tier", "opal"} for each full clear
var trophies: int = 0           # elites killed since Trophy Hunter was learned, this run
var health: float = 100.0
var potions: int = 1
var bag: Array = []                 # BAG_SIZE entries, each an item Dictionary or null
var equipped: Dictionary = {}       # slot -> item or null (slots: ItemDB.SLOT_DEFS)
var boots_given := false            # the first chest of a run always holds boots
var boons: Dictionary = {}          # run-long multipliers/additions: class passive, levels, skill tree
var stats: Dictionary = {}

# ---- settings (saved in the "settings" section of the save file) ----
const SETTINGS_DEFAULTS := {
	"look_sensitivity": 0.5,   # slider 0..1; 0.5 = the original feel
	"invert_y": false,
	"fov": 75.0,
	"screen_shake": true,
	"fullscreen": false,
	"volume": 0.8,             # master volume 0..1
	"ambience_volume": 0.7,    # ambience loops 0..1
	"pad_sensitivity": 0.5,    # controller look speed, slider 0..1 (Gamepad.look_rate)
	"rumble": true,            # controller vibration
}
var settings: Dictionary = SETTINGS_DEFAULTS.duplicate()
signal settings_changed

## UI text: Enchanted Land (Sharkshock; free for personal use, see enchanted_land_readme.txt),
## with a flag added to the "1" (it read as an "l"),
## drawn without smoothing at screen resolution. In-world labels keep their bitmap font.
const UI_FONT := "res://assets/fonts/enchanted_land_opal.otf"
const PIXEL_FONT := "res://assets/fonts/opal_pixel.fnt"
const WORLD_FONT := "res://assets/fonts/opal_pixel_outline.fnt"   # outline baked in, for Label3D
var world_font: FontFile
var ui_font: FontFile           # the UI font (also used for in-world labels drawn on the HUD overlay)
var pixel_font: FontFile        # the old 9 px UI font: in-world Label3D text without a baked outline

# ---- key bindings (saved in the "keys" section; anything not saved keeps its default) ----
## Rebindable actions, in the order the Controls list shows them. Esc (quit) stays fixed.
const KEYBINDS := [
	["forward", "Move forward"], ["back", "Move back"], ["left", "Move left"], ["right", "Move right"],
	["jump", "Jump"], ["sprint", "Dash"], ["slide", "Crouch / slide"],
	["attack", "Attack"], ["block", "Off-hand (block, hook, cast)"],
	["drink", "Raise / lower flask"], ["interact", "Interact (merchant, mirror)"], ["inventory", "Inventory"], ["skills", "Skill tree"], ["map", "Map"],
	["salvage", "Salvage (in inventory)"], ["restart", "Restart (after death)"], ["sandbox_menu", "Sandbox menu"],
]
const BINDS_PER_ACTION := 2
var _default_binds: Dictionary = {}     # action -> Array of InputEvent (from project.godot)
var pad: Gamepad                        # controller: look, menu cursor, button names (gamepad.gd)
signal keybinds_changed

# ---- persistent ----
const LoadingScreen := preload("res://scripts/UI/loading_screen.gd")
var loading: LoadingScreen
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
const Unlocks := preload("res://scripts/Important/unlocks.gd")
var slot := 0                   # the open save file, 1 to SaveSlots.COUNT; 0 before one is picked: nothing is kept
var last_slot := 1              # the one played last
var progress: Dictionary = {}   # what it holds (SaveSlots.fresh)
var best_floor: int = 0
var best_level: int = 1
var _testing := false           # a -s script: never opens a real save

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Bitmap fonts only scale when told to; sizes that are multiples of 3 stay pixel-perfect.
	for path in [WORLD_FONT, PIXEL_FONT]:
		var bf := load(path) as FontFile
		if bf:
			bf.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
	pixel_font = load(PIXEL_FONT) as FontFile
	# Godot 4.8 can hold two copies of the UI font: the one the theme gives plain Labels and
	# the one load() returns. Configure the theme's copy and use it everywhere, or Labels
	# keep the import defaults (wrong text grid, uneven letter spacing).
	var uf := ThemeDB.get_default_theme().default_font as FontFile
	if uf == null or uf.resource_path != UI_FONT:
		uf = load(UI_FONT) as FontFile
	ui_font = uf
	if uf:
		uf.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		uf.hinting = TextServer.HINTING_NORMAL
		# half-step positioning: Godot 4.5+ otherwise snaps each letter to a whole 480x270 UI
		# pixel (2-3 screen pixels at 1440p), which spaces letters unevenly ("Da ma ge"). Half
		# steps keep each letter on the text's own pixel grid, as Godot 4.4 did.
		uf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_ONE_HALF
		uf.generate_mipmaps = false
	world_font = load(WORLD_FONT) as FontFile
	# Rich text fakes [b]/[i] by emboldening/slanting the font: on the 2x pixel grid that comes
	# out far too thick. Every rich-text style gets the plain UI font (a separate, untouched
	# variation for bold so nothing synthesises weight); bold text stands out by colour instead.
	if ui_font:
		var plain := FontVariation.new()
		plain.base_font = ui_font
		plain.variation_embolden = 0.0
		var theme := ThemeDB.get_default_theme()
		for style in ["normal_font", "italics_font", "mono_font"]:
			theme.set_font(style, "RichTextLabel", ui_font)
		for style in ["bold_font", "bold_italics_font"]:
			theme.set_font(style, "RichTextLabel", plain)
	get_tree().root.size_changed.connect(_fit_text_grid)
	_fit_text_grid()
	# square buttons, switches, slider handles and scrollbars for any control without its own
	# style (Godot's built-in ones are rounded), UiTheme
	# (merged into the default theme: a theme on the root window stops at CanvasLayers)
	ThemeDB.get_default_theme().merge_with(preload("res://scripts/UI/ui_theme.gd").build())
	_init_keybinds()
	_testing = get_tree().get_script() != null
	if _testing:                                       # keep its runs out of the real log and saves
		RunLog.path = "user://runs_qa.json"
		SaveSlots.dir = "user://saves_qa"
	_load()
	pad = Gamepad.new()
	pad.name = "Gamepad"
	add_child(pad)
	loading = LoadingScreen.new()
	loading.name = "Loading"
	add_child(loading)
	_apply_settings()
	new_run()


func _process(delta: float) -> void:
	if run_live and not get_tree().paused:
		run_time += minf(delta, 0.25)              # (not the time a floor takes to load)
	if slot > 0 and (run_live or sandbox or hub) and not get_tree().paused:
		progress["time"] = float(progress.get("time", 0.0)) + minf(delta, 0.25)


## Closing the game mid-run: that run is over too.
func _exit_tree() -> void:
	_log_run("left")
	_save_progress()


# ---------------- save files ----------------

## Play on save `i`; an empty one starts fresh.
func open_slot(i: int) -> void:
	_save_progress()
	slot = i
	last_slot = i
	progress = SaveSlots.read(i)
	if progress.is_empty():
		progress = SaveSlots.fresh()
	best_floor = int(progress.get("best_floor", 0))
	best_level = int(progress.get("best_level", 1))
	if ItemDB.CLASSES.has(progress.get("class", "")):
		player_class = progress["class"]
	Unlocks.refund(progress)
	Unlocks.bring_up(progress)
	_keep_class()
	if tree_open() and not progress.has("tree_seen"):
		progress["tree_seen"] = open_sections()
	RunLog.path = SaveSlots.runs_path(i)
	_save_progress()
	_save()


## Back to picking a save.
func close_slot() -> void:
	_save_progress()
	slot = 0
	progress = {}
	sandbox = false
	hub = false


## A game scene started without the title screen (from the editor) plays on the last save.
func _need_slot() -> void:
	if slot == 0 and not _testing:
		open_slot(last_slot)


func _save_progress() -> void:
	if slot == 0:
		return
	progress["best_floor"] = best_floor
	progress["best_level"] = best_level
	progress["played"] = Time.get_datetime_string_from_system(false, true)
	SaveSlots.write(slot, progress)


## You stand before a floor boss: from now on its pedestal in the hub isn't empty ("met" in the save).
func boss_met(boss: String) -> void:
	if slot <= 0 or dev_run or sandbox or boss in progress.get("met", []):
		return
	progress.get_or_add("met", []).append(boss)
	_save_progress()


## The fights a run deals (fight_deck.gd). "fights" in the save: biome -> the last cards dealt there, oldest first, so that the
## next run deals others.
const FIGHTS_KEPT := 40
var fights_run: Array = []
var _fights_dev := {}                # developer runs keep theirs out of the save

func _fights() -> Dictionary:
	return _fights_dev if dev_run or sandbox else progress.get_or_add("fights", {})


func fights_seen(biome: String) -> Array:
	return _fights().get(biome, [])


func fights_dealt(biome: String, ids: Array) -> void:
	var all: Array = fights_seen(biome) + ids
	_fights()[biome] = all.slice(-FIGHTS_KEPT)
	if not dev_run and not sandbox:
		_save_progress()


## A floor boss died: kept at once, whatever happens to the run after it.
func boss_beaten(boss: String) -> void:
	bosses.append(boss)
	boss_met(boss)
	if slot > 0 and not dev_run and not sandbox:
		var had := Unlocks.ready_gates(progress)
		SaveSlots.add_boss(progress, player_class, boss)
		_save_progress()
		_say_ready(had)


## Match the actual canvas scale, including editor embedding. Switching to two-pixel
## glyphs at 1080p made text visibly coarser than in a slightly smaller window.
func _fit_text_grid() -> void:
	if ui_font == null:
		return
	var scale := get_tree().root.get_final_transform().x.x
	if scale > 0.0 and not is_equal_approx(ui_font.oversampling, scale):
		ui_font.oversampling = scale


## UI font size for a size picked for the old 9 px pixel font (whose capitals were 7/9 of
## its size): Enchanted Land's capitals are a bit smaller, so sizes go up ~15% to match.
## UI type scale (Noah, Dec 21 2026: one size per role, in final pixels of the 480x270 UI;
## every label helper takes these directly). Small: tooltips, inventory text, lists, map
## labels, captions. Body: HUD labels, bars, buttons, settings and menu rows. Head: section
## headers, coins, prompt, class names. Title: screen and panel titles. Display: big HUD
## messages and the string score. Logo: the title screen's name.
const FONT_SMALL := 10
const FONT_BODY := 12
const FONT_HEAD := 14
const FONT_TITLE := 21
const FONT_DISPLAY := 25
const FONT_LOGO := 46


## Old pixel-font size -> pixels (world labels and the dev console still use it; the UI uses
## the FONT_* scale above).
func font_px(size: int) -> int:
	return maxi(10, int(round(size * 1.15)))


## Radians of turn per base-resolution (270p) pixel of mouse travel.
## Exponential so the slider feels even: 0.5 -> 0.004 (original), 0.8 -> ~3x.
func look_sensitivity() -> float:
	return 0.000641 * exp(3.662 * float(settings.look_sensitivity))


## Changes apply immediately; the save file is written once, a moment after the
## last change (sliders fire every frame while dragged).
func set_setting(key: String, value) -> void:
	if settings.get(key) == value:
		return
	settings[key] = value
	if key == "fullscreen":
		_apply_settings()
	settings_changed.emit()
	_queue_save()


var _save_pending := false

func _queue_save() -> void:
	if _save_pending:
		return
	_save_pending = true
	get_tree().create_timer(0.5, true).timeout.connect(_flush_save)


func _flush_save() -> void:
	_save_pending = false
	_save()


func _apply_settings() -> void:
	# The editor's embedded Game view can't change window mode (and doesn't like being asked).
	if Engine.is_embedded_in_editor():
		return
	var want_fs: bool = settings.fullscreen
	var mode := DisplayServer.window_get_mode()
	var is_fs := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if want_fs != is_fs:
		# exclusive fullscreen: the plain borderless mode on Windows is made 1 px taller than
		# the screen and can sit under the taskbar, which clipped the bottom of the HUD
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN if want_fs else DisplayServer.WINDOW_MODE_WINDOWED)


func new_run() -> void:
	_kept = {}
	carried = false
	floor_num = 1
	island = false
	hub = false
	boss_fight = {}
	practice = {}
	floor_hurt = false
	fights_run = []
	last_theme = -1
	xp = 0
	_xp_frac = 0.0
	level = 1
	skill_points = 0
	at_mirror = false
	level_screen = false
	mirror_from = 1
	coins = 0
	floors_since_shop = 0
	shop_here = false
	kills = 0
	run_time = 0.0
	damage_taken = 0.0
	best_string = 0.0
	best_links = 0
	best_links_damage = 0.0
	combo_place = 0
	bosses = []
	floors_cleared = []
	opal_run = 0
	order = {}
	finds = []
	had = {}
	floor_share = 0.0
	missions_were = {}
	trophies = 0
	potions = 1
	bag = []
	bag.resize(BAG_SIZE)
	equipped = ItemDB.starting_kit(player_class)
	for slot in ItemDB.SLOT_DEFS:
		if not equipped.has(slot):
			equipped[slot] = null
	boots_given = false
	reflections = {}
	boons = {"damage": 1.0, "speed": 1.0, "reach": 0.0, "move": 1.0, "max_health": 0.0, "heal_on_kill": 0.0, "dash_cd": 1.0, "spell_cd": 1.0, "kill_charge": 0.0, "back_dash": 0.0, "dmg_taken": 1.0, "jump": 1.0, "stam_regen": 1.0, "stam_max": 0.0}
	new_tree(randi())
	# the class passive rides along as a permanent boon
	var cb: Dictionary = ItemDB.CLASS_BOONS.get(player_class, {})
	for k in cb:
		if k in ADDITIVE_BOONS:
			boons[k] += cb[k]
		else:
			boons[k] *= cb[k]
	recalc()
	health = stats.max_health


## Every special strike is available from the start of every run (Drayton, Dec 13
## 2026: the full combo system is the game; later floors' enemies teach longer strings instead).
func special_unlocked(_ctx: String) -> bool:
	return true


## The opal chest: a floor cleared without losing any health to a hit (Drayton, Dec 13 2026). Enemy
## hits, chip damage through a normal block and hazards all count; perfect blocks, the Ward soaking a hit
## and falls, into an abyss too (Drayton, Dec 23 2026), don't. Gold guarantees a legendary, silver an epic, bronze one rarity better.
func opal_on() -> bool:
	return not floor_hurt


## A special move's name as the player sees it ("Dash strike", "Jump strike", "Combo milestone").
func move_title(u: String) -> String:
	if u == "milestone":
		return "Combo milestone"
	return "%s strike" % u.capitalize()


## How to use a special move, in plain lines (the inventory's move tooltips). No keybinds
## (Drayton): the moves are named, not their keys.
func move_howto(u: String) -> String:
	match u:
		"milestone":
			return "Every 5 combo is a milestone: 5, 10, 15...\nSkills and items use it.\nA hit is 1 combo. A strike after a dodge, a perfect block or a grapple is 2."
		"jump":
			return "In a combo, jump as the ring closes, then attack in the air (look down to strike downward)\nDodge an attack with it to hit harder and build your combo faster\nCan also start a combo"
	return "In a combo, %s as the ring closes, then attack\nDodge an attack with it to hit harder and build your combo faster\nCan also start a combo" % u


## How many doses your flask holds (0 without a flask).
func max_potions() -> int:
	return int(stats.get("flask_charges", 0))

## Recompute player stats; keeps health proportional when max health changes. `heal` is added
## before stats_changed goes out, so the live player picks up the final health in one go.
func recalc(heal: float = 0.0) -> void:
	_bind_worn()
	var old_max: float = stats.get("max_health", 100.0)
	var was_hollow := curse("hollow")
	if not tree_rules:
		perks = PartFX.worn(equipped)
	stats = ItemDB.compute_stats(equipped, boons)
	if sandbox or dev_run:
		_apply_dev_effects()
	if potions > max_potions():
		potions = max_potions()
		potions_changed.emit(potions)
	if old_max > 0.0 and was_hollow != curse("hollow"):
		health = clampf(health * stats.max_health / old_max, 1.0, stats.max_health)      # half max health is half your health too, both ways
	elif old_max > 0.0 and stats.max_health != old_max:
		health = clampf(health + (stats.max_health - old_max), 1.0, stats.max_health)
	if heal > 0.0:
		health = minf(health + heal, stats.max_health)
	stats_changed.emit()


## What you wear, with F1's test effects as items of their own: what the inventory lists and the weapon's looks count.
func kit() -> Dictionary:
	var out: Dictionary = equipped.duplicate()
	if sandbox or dev_run:
		for id in dev_effects.props:
			out["dev_prop_" + id] = {"kind": "dev", "prop": id}
		for id in dev_effects.affix:
			out["dev_affix_" + id] = {"kind": "dev", "affixes": [{"id": id}]}
	return out


## Merge the F1 Effects tab's switches into stats (on top of gear).
func _apply_dev_effects() -> void:
	for id in dev_effects.props:
		stats.props[id] = maxf(float(stats.props.get(id, 0.0)), 1.0)
	for id in dev_effects.affix:
		var v: float = dev_effects.affix[id]
		if ItemDB.COMBO_AFFIXES.has(id):
			stats.combo[id] = float(stats.combo.get(id, 0.0)) + v
			continue
		match id:
			"burn_pct", "poison_pct", "chill_pct", "shock_pct", "heal_pct", "expose_pct", "siphon_pct", "blood_cap":
				stats[id] += v / 100.0
			"burn_time", "chill_time", "arc_range", "poison_cap", "expose_time": stats[id] += v


# ---------------- difficulty ----------------

## Sized from tools/qa/build_curve.gd (notes/enemy-design.md "Floor curve"): floors 1 and 2 as they were, then steeper,
## since from there builds take off. Health grows slower than damage does, so builds still kill faster every floor.
func enemy_health_mult() -> float:
	return 1.0 + 0.18 * (floor_num - 1) + 0.08 * pow(_deep(), 2.0)

## Regular enemies (not bosses) from floor 3, on top of that: combos last with the combo timer, and one-hit too many of them.
const COMBO_HEALTH := 1.5

func combo_health_mult() -> float:
	return COMBO_HEALTH if combo_timer and floor_num >= 3 else 1.0

## Bosses by floor, on top of enemy_health_mult: you walk in with a long combo, so with a run's gear they fell before their first
## opening (Drayton, Dec 29 2026). Not on floor 1 (practice with starting gear), nor the Wisp, sized for this in its own scene.
const BOSS_COMBO_HEALTH := {2: 2.5, 4: 1.75, 6: 1.25}

## The Unblinking Sentry's own: its hide keeps most damage out between openings, so 2.5 took Drayton 4-5 cycles (Dec 29 2026; 2 wanted).
const SENTRY_COMBO_HEALTH := 1.1

func boss_combo_mult(sentry := false) -> float:
	if not combo_timer or not BOSS_COMBO_HEALTH.has(floor_num):
		return 1.0
	return SENTRY_COMBO_HEALTH if sentry else BOSS_COMBO_HEALTH[floor_num]

## Floors past the second.
func _deep() -> int:
	return maxi(floor_num - 2, 0)

## Enemies hit 30% harder than they used to across the board: dodging matters.
const ENEMY_DAMAGE_BASE := 1.3

func enemy_damage_mult() -> float:
	return ENEMY_DAMAGE_BASE * (1.0 + 0.12 * (floor_num - 1) + 0.18 * _deep())

## Chance that any given enemy spawns as an Elite.
func elite_chance() -> float:
	return minf(0.06 + 0.04 * (floor_num - 1) + 0.03 * _deep(), 0.5)

## Chance that an Elite has two traits.
func elite_double_chance() -> float:
	return 0.0 if floor_num < 3 else minf(0.35 + 0.08 * (floor_num - 3), 0.75)


# ---------------- XP and levels ----------------

## Shards are experience. Each level needs a little more; a level up gives +4 max
## health, +2% damage, a small heal and skill points for the tree (points_at).
## Levels only at the mirror (Drayton, Dec 14 2026): XP banks during a floor, and stepping through
## the mirror applies the levels it covers and opens the level-up screen on the next floor, the only
## place skill points are spent, all of them (must_spend). The sandbox levels at once (there's no mirror).
## Shards are worth SHARD_XP and the curve is flatter than before, for about two levels a floor.
const LEVEL_HEALTH := 4.0
const LEVEL_DAMAGE := 1.02
const SHARD_XP := 2

func xp_need(lv: int = -1) -> int:
	if lv < 0:
		lv = level
	return 30 + 10 * (lv - 1)

var _xp_frac := 0.0     # XP gain bonuses leave fractions; they carry over

## XP gain (an item bonus) scales what you pick up. It banks until the mirror; `now` (and the
## sandbox) levels at once (dev menu buttons).
func add_xp(n: int, now: bool = false) -> void:
	if not tree_rules:
		return
	_xp_frac += n * (1.0 + float(stats.get("xp_gain", 0.0)))
	var whole := int(_xp_frac)
	_xp_frac -= whole
	xp += whole
	if now or sandbox:
		while xp >= xp_need():
			_level_once()
			leveled_up.emit(level)
	xp_changed.emit(xp, xp_need(), level)

## Levels the banked XP covers (applied at the mirror), with `more` XP on top.
func pending_levels(more: int = 0) -> int:
	var n := 0
	var x := xp + more
	var lv := level
	while x >= xp_need(lv):
		x -= xp_need(lv)
		lv += 1
		n += 1
	return n

## The banked XP left over once those levels are paid for: your progress toward the next one.
func xp_toward() -> int:
	var x := xp
	for i in pending_levels():
		x -= xp_need(level + i)
	return x

## Skill points can be spent on the level-up screen after the mirror (and anywhere in the sandbox
## and developer runs, for testing).
func can_spend() -> bool:
	return tree_rules and (at_mirror or sandbox or dev_run)

## Points left, and something on the tree to learn with them. Every step on it costs one, so any point has a use
## until all that can be reached is learned.
func can_learn() -> bool:
	return tree_rules and skill_points > 0 and tree != null and tree.nodes.keys().any(func(id): return tree.open(id, skills))

## The level-up screen stays up until this is false (Drayton, Dec 21 2026: "not be closeable until all points are
## spent"). Not where points can be spent any time (the sandbox, dev runs).
func must_spend() -> bool:
	return at_mirror and not sandbox and not dev_run and can_learn()

## Skill points reaching a level gives: one more each level (Drayton, Dec 21 2026: enough for a full movement branch and two
## full status branches by floor 6, about level 10: 63 points). That is with the whole tree. With only your class's skills in it it is
## 3 every 2 levels, and each section this save has adds its share of the rest (Drayton, Dec 29 2026: not "able to buy all of the
## nodes off the bat").
func points_at(lv: int) -> int:
	return _points_to(lv) - _points_to(lv - 1)


func _points_to(lv: int) -> int:
	return (lv - 1) * (33 + open_sections().size() * (lv + 1)) / 22

func _level_once() -> void:
	xp -= xp_need()
	level += 1
	skill_points += points_at(level) + (2 if perk("prodigy") else 0)
	boons.max_health += LEVEL_HEALTH
	boons.damage *= LEVEL_DAMAGE
	recalc(LEVEL_HEALTH * 2.0)   # the heal goes in before the live player reads Game.health

## Without levels you grow by the same amount at every mirror: parts are as good on floor 1 as on 6, so this is all that keeps up with
## the enemies besides what you build (sized with tools/qa/build_curve.gd).
const FLOOR_HEALTH := 22.0
const FLOOR_DAMAGE := 1.24
const FLOOR_HEAL := 30.0

func mirror_gain() -> void:
	level += 1
	boons.max_health += FLOOR_HEALTH
	boons.damage *= FLOOR_DAMAGE
	recalc(FLOOR_HEAL - FLOOR_HEALTH)


## Stepping through the mirror: apply the banked levels. The next floor opens the level-up
## screen if anything was gained or points are waiting.
func _mirror_levels() -> void:
	mirror_from = level
	if not tree_rules:
		mirror_gain()
		level_screen = not sandbox
		return
	while xp >= xp_need():
		_level_once()
	level_screen = not sandbox and (level > mirror_from or can_learn())


const ADDITIVE_BOONS := ["max_health", "reach", "heal_on_kill", "kill_charge", "back_dash", "stam_max"]

# ---------------- skill tree (skill_tree.gd; notes/items.md "Skill tree") ----------------

## Roll a tree and forget what was learned (a new run; the sandbox's "New tree").
func new_tree(tree_seed: int, keep: Array = []) -> void:
	var all := all_open()
	tree = SkillTree.new(tree_seed, player_class) if all else SkillTree.new(tree_seed, player_class, Unlocks.locked_keys(progress),
			progress.get("new_keys", []), open_sections() + open_classes(), keep)
	skills = {}
	perks = {}
	fresh_skills = {}
	trophies = 0
	boons["tree"] = {}

func skill_node(id: String) -> Dictionary:
	return tree.nodes.get(id, {}) if tree else {}

func has_skill(id: String) -> bool:
	return skills.has(id)

## Has this notable or keystone been learned (its name in snake_case)?
func perk(id: String) -> bool:
	return perks.has(id) or (dev_perks.has(id) and (sandbox or dev_run))

## What a small road node counts for: double with Well Traveled (learned, or on `path`, for what a path would give).
func road_mult(path: Array = []) -> float:
	return 2.0 if perk("well_traveled") or path.any(func(id): return tree.nodes[id].perk == "well_traveled") else 1.0

## The nodes a click on `id` would learn: the shortest way there from what you have.
func skill_path(id: String) -> Array:
	return tree.path_to(id, skills)

## A legendary property worn (ItemDB.LEGENDARY_PROPS).
func has_prop(id: String) -> bool:
	return stats.get("props", {}).has(id)


## A cursed item's boon or price worn (Curses).
func curse(id: String) -> bool:
	return stats.get("curses", {}).has(id)


## The part of the way to `id` the points you have pay for.
func skill_buy(id: String) -> Array:
	return skill_path(id).slice(0, maxi(skill_points, 0))


## Learn a node and everything on the shortest way to it, or as much of that way as the points pay for (Drayton,
## Dec 23 2026). "" if anything was learned, else why not.
func take_skill(id: String) -> String:
	if skill_node(id).is_empty():
		return "No such skill"
	if has_skill(id) or tree.nodes[id].kind == "start":
		return "Already learned"
	var path := skill_path(id)
	if path.is_empty():
		return "Can't be reached"
	if not can_spend():
		return "Spend skill points at the mirror"
	path = skill_buy(id)
	if path.is_empty():
		return "No points left"
	for n: String in path:
		skills[n] = true
		fresh_skills[n] = path[-1]
		if tree.nodes[n].perk != "":
			perks[tree.nodes[n].perk] = true
			if tree.nodes[n].kind == "key" and _counts():
				_learned_key(tree.nodes[n].perk)
	skill_points -= path.size()
	_tree_changed()
	return ""


## Wildcards ask for a number of different keystones, over all runs.
func _learned_key(id: String) -> void:
	var seen: Array = progress.get_or_add("tally", {}).get_or_add("keys", [])
	if id not in seen:
		var had := Unlocks.ready_gates(progress)
		seen.append(id)
		_say_ready(had)


func _tree_changed() -> void:
	boons["tree"] = tree.stat_sums(skills.keys(), road_mult())
	recalc()
	skills_changed.emit()


## What was learned stays learned: the tree's screen opened, or you left it.
func lock_skills() -> void:
	fresh_skills = {}


## The nodes undoing `id` gives back (Drayton, Dec 23 2026: nothing is final until you hit Continue): the node,
## everything learned beyond it that would be cut off from your start, and, when it's where a click's path ended,
## the rest of that path, as far back as nothing else needs it. Empty if it can't be undone.
func skill_undo(id: String) -> Array:
	if not can_spend() or not fresh_skills.has(id):
		return []
	var out := {id: true}
	for n: String in _cut_off(out):
		out[n] = true
	if fresh_skills[id] == id:
		var ids: Array = fresh_skills.keys()           # (in the order they were learned)
		ids.reverse()
		for n: String in ids:
			if fresh_skills[n] != id or out.has(n):
				continue
			var less := out.duplicate()
			less[n] = true
			if not _cut_off(less).is_empty():
				break
			out = less
	return out.keys()


## The undoable nodes that can't be reached from your start any more without the ones in `gone`.
func _cut_off(gone: Dictionary) -> Array:
	var seen := {tree.start_id(): true}
	var queue: Array = [tree.start_id()]
	while not queue.is_empty():
		for n: String in tree.near[queue.pop_back()]:
			if (skills.has(n) and not gone.has(n) or tree.nodes[n].kind == "start") and not seen.has(n):
				seen[n] = true
				queue.append(n)
	return fresh_skills.keys().filter(func(n): return not gone.has(n) and not seen.has(n))


## Give back a node learned since the screen opened, and what goes with it (skill_undo). Returns what was undone.
func undo_skill(id: String) -> Array:
	var gone := skill_undo(id)
	if gone.is_empty():
		return gone
	for n: String in gone:
		skills.erase(n)
		fresh_skills.erase(n)
		perks.erase(tree.nodes[n].perk)
	var ends := {}                                     # a path that lost its end now ends at its last node left
	for n: String in fresh_skills:
		ends[fresh_skills[n]] = n
	for n: String in fresh_skills:
		if fresh_skills[n] in gone:
			fresh_skills[n] = ends[fresh_skills[n]]
	skill_points += gone.size()
	_tree_changed()
	return gone


# ---------------- coins ----------------

## Coin find (an item bonus) scales what you pick up.
func add_coins(n: int) -> void:
	if n <= 0:
		return
	coins += maxi(1, roundi(n * (1.0 + float(stats.get("coin_find", 0.0)))))
	coins_changed.emit(coins)

func spend(n: int) -> bool:
	if coins < n:
		return false
	coins -= n
	coins_changed.emit(coins)
	return true


## A merchant turns up every 2-3 floors: never on floor 1, 45% the floor after a
## shop's absence starts, and always by the third floor without one.
func roll_shop_floor() -> void:
	floors_since_shop += 1
	if floor_num <= 1:
		shop_here = false
	elif floors_since_shop >= 3:
		shop_here = true
	elif floors_since_shop == 2:
		shop_here = randf() < 0.45
	else:
		shop_here = false
	if shop_here:
		floors_since_shop = 0


# ---------------- cursed items ----------------

## Whether they turn up at all: an opal unlock (Drayton, Dec 29 2026; Unlocks, notes/progression.md).
var cursed_unlocked: bool:
	get:
		return all_open() or Unlocks.has(progress, Unlocks.CURSED)

## A cursed item you put on this floor: it can't come off until the next. The sandbox has no next floor, so there it comes off.
func bound(item) -> bool:
	return not sandbox and not Curses.of(item).is_empty() and int(item.get("bound", 0)) == floor_num

func _bind_worn() -> void:
	for slot in equipped:
		if not Curses.of(equipped[slot]).is_empty() and not equipped[slot].has("bound"):
			equipped[slot]["bound"] = floor_num
	for it in bag:
		if it != null:
			it.erase("bound")

## Why `item` can't go into `slot` now, "" if it can: a cursed one there won't come off, or the same price is worn already.
func cant_equip(item: Dictionary, slot: String = "") -> String:
	if slot == "":
		slot = slot_for(item)
	if bound(equipped.get(slot)):
		return "Your cursed %s stays on until the next floor." % ItemDB.SLOT_LABELS[slot]
	if item.has("curse"):
		for s in equipped:
			if s != slot and Curses.has(equipped[s], item.curse.price):
				return "You already wear a %s item." % Curses.PRICES[item.curse.price].name
	return ""


## Whether the workbench may use up `old` for `target`: not one that is stuck on, nor one whose place the target can't take.
func can_use_up(old: Dictionary, target: Dictionary) -> bool:
	if bound(old):
		return false
	var in_bag := bag.any(func(it): return is_same(it, target))
	for slot in equipped:
		if in_bag and is_same(equipped[slot], old):
			return cant_equip(target, slot) == ""
	return true


# ---------------- inventory ----------------

func bag_count() -> int:
	var n := 0
	for it in bag:
		if it != null:
			n += 1
	return n

## Returns false if the bag is full.
func add_to_bag(item: Dictionary) -> bool:
	for i in bag.size():
		if bag[i] == null:
			note_part(item)
			item.erase("bound")
			bag[i] = item
			inventory_changed.emit()
			return true
	return false

func note_part(item: Dictionary) -> void:
	if not tree_rules and not item.get("rusted", false):
		had[PartFX.key(item)] = true


## First equipment slot that accepts this item's kind.
func slot_for(item: Dictionary) -> String:
	if item.kind == "gem":
		return _gem_slot()
	var first := ""
	for slot in ItemDB.SLOT_DEFS:
		if ItemDB.slot_accepts(slot, item):
			if item.kind == "scroll" or (item.kind == "gem" and slot == "sgem"):
				# several slots take this kind: prefer an empty, usable one
				if first == "":
					first = slot
				if equipped.get(slot) == null:
					return slot
				continue
			return slot
	return first


## Where a quick-equipped gem goes (Drayton, Dec 18 2026): an empty gem socket (the
## weapon's first), else the socket holding the lower rarity, the weapon's on a tie.
func _gem_slot() -> String:
	var slots: Array = []
	for slot in ["gem", "sgem"]:
		if ItemDB.SLOT_DEFS.has(slot):
			slots.append(slot)
	if slots.is_empty():
		return ""
	for slot in slots:
		if equipped.get(slot) == null:
			return slot
	var free := slots.filter(func(s): return not bound(equipped[s]))
	if not free.is_empty():
		slots = free
	var best: String = slots[0]
	for slot in slots:
		if int(equipped[slot].get("rarity", 0)) < int(equipped[best].get("rarity", 0)):
			best = slot
	return best


## Equip the item in bag slot i (into `slot`, or the slot its kind belongs in);
## whatever was equipped there goes back into that bag slot. False if it can't (cant_equip).
func equip_from_bag(i: int, slot: String = "") -> bool:
	var item = bag[i]
	if item == null:
		return false
	if slot == "":
		slot = slot_for(item)
	if not ItemDB.slot_accepts(slot, item):
		return false
	if cant_equip(item, slot) != "":
		Sfx.play("combo_miss")
		return false
	Sfx.play("equip")
	bag[i] = _retire(equipped.get(slot))
	equipped[slot] = item
	recalc()
	inventory_changed.emit()
	return true

## Wear an item straight away (a chest's "Take and equip"), into the slot a quick-equip would pick.
## What it replaces goes to the bag; returns what the bag had no room for, or null.
func equip_item(item: Dictionary):
	var slot := slot_for(item)
	if slot == "" or cant_equip(item, slot) != "":
		return null if add_to_bag(item) else item
	Sfx.play("equip")
	var old = _retire(equipped.get(slot))
	note_part(item)
	equipped[slot] = item
	recalc()
	inventory_changed.emit()
	return old if old != null and not add_to_bag(old) else null

## The item being replaced: Rusted parts crumble instead of going back to the bag.
func _retire(old):
	if old != null and old.get("rusted", false):
		item_crumbled.emit(ItemDB.item_name(old))
		return null
	return old

func is_rusted(item) -> bool:
	return item != null and item.get("rusted", false)

## Take an optional item off (gem, armour, boots) into the first free bag slot.
## Rusted parts can't be stored: replace or salvage them.
func unequip(slot: String) -> bool:
	if equipped.get(slot) == null or ItemDB.SLOT_DEFS[slot].required or is_rusted(equipped.get(slot)) or bound(equipped.get(slot)):
		return false
	if add_to_bag(equipped[slot]):
		equipped[slot] = null
		recalc()
		inventory_changed.emit()
		return true
	return false

## Move an equipped item into bag slot i (empty, or holding the same kind to swap with).
func unequip_to(slot: String, i: int) -> bool:
	var cur = equipped.get(slot)
	if cur == null or bound(cur):
		return false
	if bag[i] == null:
		if ItemDB.SLOT_DEFS[slot].required or is_rusted(cur):
			return false
		bag[i] = cur
		equipped[slot] = null
	elif ItemDB.slot_accepts(slot, bag[i]) and cant_equip(bag[i], slot) == "":
		equipped[slot] = bag[i]
		bag[i] = _retire(cur)
	else:
		return false
	recalc()
	inventory_changed.emit()
	return true

## Swap two equipped slots that take the same kind (scrolls between scroll slots).
func swap_equipped(a: String, b: String) -> bool:
	if a == b or not ItemDB.slot_accepts(a, equipped.get(b)) or not ItemDB.slot_accepts(b, equipped.get(a)):
		return false
	var t = equipped.get(a)
	equipped[a] = equipped.get(b)
	equipped[b] = t
	recalc()
	inventory_changed.emit()
	return true

func swap_bag(a: int, b: int) -> void:
	var t = bag[a]
	bag[a] = bag[b]
	bag[b] = t
	inventory_changed.emit()

func salvage_equipped(slot: String) -> int:
	var it = equipped.get(slot)
	if it == null or ItemDB.SLOT_DEFS[slot].required or bound(it):
		return 0
	equipped[slot] = null
	var v := ItemDB.salvage_value(it)
	add_coins(v)
	Sfx.play("coins_gain")
	recalc()
	inventory_changed.emit()
	return v

# old names, still used in a few places
func unequip_gem() -> bool:
	return unequip("gem")

func unequip_gem_to(i: int) -> bool:
	return unequip_to("gem", i)

func salvage_equipped_gem() -> int:
	return salvage_equipped("gem")

func salvage(i: int) -> int:
	var item = bag[i]
	if item == null:
		return 0
	var v := ItemDB.salvage_value(item)
	bag[i] = null
	add_coins(v)
	Sfx.play("coins_gain")
	inventory_changed.emit()
	return v

func add_potion() -> bool:
	if potions >= max_potions():
		return false
	potions += 1
	potions_changed.emit(potions)
	return true

func use_potion() -> bool:
	if potions <= 0:
		return false
	potions -= 1
	potions_changed.emit(potions)
	return true


# ---------------- merchant (spend coins) ----------------

## Offers: {"type": "part"|"potion"|"reforge", "item": Dictionary?, "price": int, "label": String}
func roll_shop() -> Array:
	var offers: Array = []
	PartFX.offered.clear()
	for i in 3 if tree_rules else 4:
		# a floor ahead with more luck than chests, so stock is worth buying late (KAN-22)
		var it := ItemDB.roll_part(floor_num + 1, 0.8 + 0.25 * i)
		PartFX.offered[PartFX.key(it)] = true
		offers.append({"type": "part", "item": it, "price": ItemDB.price(it), "label": ItemDB.item_name(it)})
	PartFX.offered.clear()
	if not last_floor() and not orders().is_empty():      # (nothing about orders until there is one to make)
		offers.append({"type": "order", "price": order_price(), "label": "Order"})
	offers.append({"type": "potion", "price": 12 + 3 * floor_num, "label": "Healing Draught"})
	if not tree_rules:                                    # (reforging would change what a part does)
		return offers
	var fee := 20 + 6 * floor_num
	offers.append({"type": "reforge", "price": fee, "step": fee / 2, "label": "Reforge (replace one bonus)"})
	return offers

## An order costs what the part would hang for at about the quality it comes in.
func order_price() -> int:
	return 30 + 10 * floor_num


## Ask the merchant for something mastered (Drayton, Dec 29 2026: "after ordering, the first room on the next floor could have a package
## from the merchant with your item"): Uncommon at least, one order at a time. Returns "" or why not.
func order_item(id: String, price: int) -> String:
	if not order.is_empty():
		return "One order at a time"
	if not spend(price):
		return "Not enough coins"
	order = PartFX.order(id, floor_num + 1) if not tree_rules else ItemDB.make_item(id.get_slice(":", 0), id.get_slice(":", 1), maxi(ItemDB.roll_rarity(floor_num + 1, 1.3), 1), floor_num + 1)
	Sfx.play("merchant_buy")
	return ""


## Returns "" on success or a reason it failed.
func buy(offer: Dictionary) -> String:
	if coins < offer.price:
		return "Not enough coins"
	match offer.type:
		"part":
			if bag_count() >= BAG_SIZE:
				return "Bag is full"
			spend(offer.price)
			add_to_bag(offer.item)
		"potion":
			if potions >= max_potions():
				return "Flask is full"
			spend(offer.price)
			add_potion()
	Sfx.play("merchant_buy")
	return ""


## The merchant's focused reforge (Drayton, Dec 23 2026; it used to reroll everything you wore): pay, and see what one line of
## one worn item could be instead (ItemDB.reforge_lines, reforge_options). [] if you can't pay. Dearer each time.
func reforge_roll(offer: Dictionary, item: Dictionary, line: int) -> Array:
	if not spend(offer.price):
		return []
	offer.price += int(offer.step)
	Sfx.play("merchant_reroll")
	return ItemDB.reforge_options(item, line)


## Take one of them (or keep what you had: don't call this).
func reforge_take(item: Dictionary, line: int, pick) -> void:
	ItemDB.reforge_apply(item, line, pick)
	recalc()
	inventory_changed.emit()
	Sfx.play("merchant_buy")


# ---------------- workbench (move a status) ----------------

## Everything you have, worn first: [slot, or "" in the bag, item].
func owned() -> Array:
	var out: Array = []
	for slot in ItemDB.SLOT_DEFS:
		if equipped.get(slot) != null:
			out.append([slot, equipped[slot]])
	for it in bag:
		if it != null:
			out.append(["", it])
	return out


## Move a status (ItemDB.transfer_moves, transfer_lines). The old item is used up; if you wore it and the better one was in your
## bag, the better one takes its place.
func transfer(old: Dictionary, move: int, target: Dictionary, line: int) -> void:
	ItemDB.transfer_apply(old, move, target, line)
	var from: String = ""
	for e in owned():
		if e[0] != "" and is_same(e[1], old):
			from = e[0]
	if from == "":
		_unbag(old)
	else:
		equipped[from] = null
		if _unbag(target):
			equipped[from] = target
	recalc()
	inventory_changed.emit()


func _unbag(item: Dictionary) -> bool:
	for i in bag.size():
		if is_same(bag[i], item):
			bag[i] = null
			return true
	return false


# ---------------- flow ----------------

## Start a run as the given class (the main menu's class picker).
func start_run_as(cls: String) -> void:
	player_class = cls
	start_run()


# ---------------- unlocks (Unlocks, notes/progression.md) ----------------

var opal_run := 0                 # opal this run has earned

var floor_share := 0.0            # how much of this floor's enemies are dead (Dungeon), 0 once it has paid
var finds: Array = []             # what this run is sure to find on floor 1, in its first chests: "kind:type" (take_find)
var order := {}                   # what the merchant sends ahead to the next floor, an item (order_item)
var missions_were := {}           # gate -> its missions as they stood when the run began (missions_moved)


## Missions and mastery count in real runs only.
func _counts() -> bool:
	return run_live and slot > 0 and not sandbox and not dev_run and not all_open()


## One more of what a mission counts (Unlocks.GATES); `best`: `n` is a best to beat, not to add.
func tally(what: String, n: int = 1, best: bool = false) -> void:
	if not _counts():
		return
	var t: Dictionary = progress.get_or_add("tally", {})
	var old := int(t.get(what, 0))
	var now := maxi(old, n) if best else old + n
	if now == old:
		return
	var had := Unlocks.ready_gates(progress)
	t[what] = now
	_say_ready(had)


func _say_ready(had: Array) -> void:
	if all_open():
		return
	for g: String in Unlocks.ready_gates(progress):
		if g not in had:
			get_tree().call_group("HUD", "show_pickup", "New at the opal pool: %s" % Unlocks.gate_name(g), Color(0.62, 0.9, 1.0))


## An enemy took a status, or died to your weapon's head: a step to mastering it.
func practise(id: String) -> void:
	if not _counts() or Unlocks.mastered(progress, id):
		return
	var m: Dictionary = progress.get_or_add("mastery", {})
	m[id] = int(m.get(id, 0)) + 1
	if Unlocks.mastered(progress, id):
		var what: String = SkillTree.REGION_NAMES[id] if not id.contains(":") else ItemDB.HEADS[id.get_slice(":", 1)].name
		get_tree().call_group("HUD", "show_pickup", "%s mastered: order it from the merchant" % what, Color(1.0, 0.8, 0.4))


## What the merchant can be asked for, "kind:type": the gems of mastered statuses, and mastered weapon heads.
func orders() -> Array:
	var out: Array = ItemDB.HEADS.keys().map(func(h): return "head:" + h) + ItemDB.GEM_THEMES.keys().map(func(g): return "gem:" + g)
	return out if all_open() else out.filter(func(id):
		var type: String = id.get_slice(":", 1)
		return Unlocks.mastered(progress, ItemDB.GEM_THEMES[type][0] if id.begins_with("gem:") else id))


## The gates that can be seen and aren't yours, those this run moved first: [{"gate", "ready", "moved", "missions"}].
func missions_moved() -> Array:
	var out: Array = []
	if slot <= 0 or all_open():
		return out
	for g: String in Unlocks.gates():
		if Unlocks.has(progress, g) or not Unlocks.shown(progress, g):
			continue
		var now := Unlocks.missions(progress, g)
		out.append({"gate": g, "ready": Unlocks.ready(progress, g), "moved": missions_were.has(g) and str(missions_were[g]) != str(now), "missions": now})
	out.sort_custom(func(a, b): return int(a.ready) * 2 + int(a.moved) > int(b.ready) * 2 + int(b.moved))
	return out


## The classes this save can play (Unlocks.class_open). The free sandbox has them all.
func open_classes() -> Array:
	return ItemDB.CLASSES.keys().filter(func(c): return slot <= 0 or Unlocks.test_save(slot) or Unlocks.class_open(progress, c))


## Another save or the sandbox can leave you as a class this save hasn't opened: back to its own.
func _keep_class() -> void:
	if player_class not in open_classes():
		var own: String = progress.get("class", "guardian")
		player_class = own if own in open_classes() else "guardian"


## Nothing is locked: the testing save, the sandbox (combat practice has what the save has), developer runs, and with no save open (tests).
func all_open() -> bool:
	return slot <= 0 or sandbox and practice.is_empty() or dev_run or dev_start or dev_floor > 1 or Unlocks.test_save(slot)


## The statuses that turn up, on items and in the tree.
func open_statuses() -> Array:
	return SkillTree.STATUS.keys() if all_open() or not tree_rules else Unlocks.statuses(progress)


## What the skill tree has besides your own class's skills (SkillTree.SECTIONS).
func open_sections() -> Array:
	return SkillTree.SECTIONS if all_open() else Unlocks.sections(progress)


## Does this part turn up? The basic one of its slot does from the start, the others once bought (Unlocks.PARTS).
func part_open(kind: String, type: String) -> bool:
	return all_open() or not tree_rules or Unlocks.part_open(progress, kind, type)


## Does this named part (PartFX.PARTS) turn up? Unlocks.named_open says, but for saves and runs with everything open.
func named_open(id: String) -> bool:
	return all_open() or Unlocks.named_open(progress, id)


## The skill tree is closed on a save's first run; it is the first thing the opal pool sells (Drayton, Dec 29 2026: "after the first run,
## you have to spend 2 opal on unlocking the skill tree before any thing else"). Until then levels only bank their points.
func tree_open() -> bool:
	return tree_rules and (all_open() or Unlocks.tree_open(progress))


## What opened since you were last told: classes, and "tree". Told once.
func take_news() -> Array:
	if slot <= 0 or sandbox or dev_run or not practice.is_empty():
		return []
	var out: Array = progress.get("classes_new", []) if hub else []       # (a class is no use before the hub)
	if progress.has("tree_new") and tree_rules:
		out = out + ["tree"]
	if not out.is_empty():
		progress.erase("tree_new")
		if hub:
			progress.erase("classes_new")
		_save_progress()
	return out + ["pool"] if hub and pool_due() else out


## After a save's first run something has to be bought at the opal pool before the next (Drayton, Dec 29 2026). Said until it is.
func pool_due() -> bool:
	return progress.get("pool_due", false) and not all_open()


## The nodes the tree has gained since you last saw it on this save ("tree_seen": the sections it had): it grows them in.
func tree_growth() -> Array:
	if not tree_rules or all_open() or not tree_open() or not practice.is_empty():
		return []
	var old = tree_before()
	return [] if old == null else tree.nodes.keys().filter(func(id): return not old.nodes.has(id))


## This tree as it would be with the sections you last saw it with, or null if it has no others.
func tree_before():
	var seen: Array = progress.get("tree_seen", [])
	if open_sections().all(func(k): return k in seen):
		return null
	return SkillTree.new(tree.run_seed, player_class, Unlocks.locked_keys(progress), progress.get("new_keys", []), seen, tree.sockets)


func tree_seen() -> void:
	if not all_open() and practice.is_empty():
		progress["tree_seen"] = open_sections()
		_save_progress()


## This floor is cleared: its opal is yours at once, whatever happens to the run after it. Returns how much.
func earn_opal() -> int:
	if slot <= 0 or sandbox or dev_run:
		return 0
	var n := Unlocks.pay(progress, floor_num, island)
	opal_run += n
	floor_share = 0.0
	_save_progress()
	return n


func buy_unlock(id: String) -> bool:
	if all_open() or not Unlocks.buy(progress, id):
		return false
	progress.erase("pool_due")
	if id == "skills":
		progress["tree_new"] = true                      # (told once: take_news)
	elif ItemDB.CLASSES.has(id):
		progress.get_or_add("classes_new", []).append(id)
	if hub:
		new_tree(tree.run_seed, tree.sockets)                # (the one you can look at here)
	_save_progress()
	return true


## Opal for a roll of a slot's chest (Unlocks.Chests): the part that came out, "" if it can't be bought. Kept at once, before it is shown.
func open_opal_chest(what: String) -> String:
	var id := "" if all_open() else Unlocks.Chests.buy(progress, what, open_classes())
	if id != "":
		progress.erase("pool_due")
		_save_progress()
	return id


## A run has begun: its tree has rolled the keystones bought since the last one, and its first chests will hold the parts and gems
## (those this class can use; the others wait for a run that can).
func _begun() -> void:
	if all_open():
		return
	for g: String in Unlocks.gates():
		missions_were[g] = Unlocks.missions(progress, g)
	progress.erase("new_keys")
	var later: Array = []
	for id: String in progress.get("fresh", []):
		var find := id
		if not id.contains(":"):
			for gem: String in ItemDB.GEM_THEMES:
				if ItemDB.GEM_THEMES[gem][0] == id:
					find = "gem:" + gem
		if ItemDB.drop_kinds().has(PartFX.PARTS[id][0] if PartFX.PARTS.has(id) else find.get_slice(":", 0)):
			finds.append(find)
		else:
			later.append(id)
	progress["fresh"] = later
	_save_progress()


## Something just unlocked, for a chest's offer ({} when there is nothing left to show).
func take_find(luck: float) -> Dictionary:
	if finds.is_empty():
		return {}
	var id: String = finds.pop_front()
	return PartFX.order(id, floor_num) if not tree_rules else ItemDB.make_item(id.get_slice(":", 0), id.get_slice(":", 1), ItemDB.roll_rarity(floor_num, luck), floor_num)


# ---------------- the hub ----------------

var hub := false                  # in the round hall between runs (Hub): neither a run nor a floor

## Where a save starts, and where every run and the sandbox lead back to (Drayton, Dec 24 2026).
func go_hub() -> void:
	_need_slot()
	_record_best()
	_log_run("left")
	sandbox = false
	god = false
	dev_run = false
	enter_hub()
	to_game_scene()


## You as you stand in the hub: your class's kit, nothing else. (The title screen's hall is already there when a save is picked.)
func enter_hub() -> void:
	_keep_class()
	new_run()
	hub = true
	potions = max_potions()
	potions_changed.emit(potions)
	inventory_changed.emit()


## The class you hold in the hub and start the next run as; the save remembers it.
func pick_class(cls: String) -> void:
	player_class = cls
	enter_hub()
	if slot > 0:
		progress["class"] = cls
		_save_progress()


## (course_3: the course goes all the way round since Dec 23 2026, so times on the shorter ones, under "course" and "course_2", no longer count.)
const COURSE_LEAST := 10.0       # s: no run can be this quick. Stepping back over the finish once saved times under a second

## A finished movement course: true if it is this class's best yet.
func course_done(secs: float) -> bool:
	var was := course_best()
	if was > 0.0 and secs >= was:
		return false
	var all: Dictionary = progress.get_or_add(_course_key(), {})
	all[player_class] = snappedf(secs, 0.01)
	_save_progress()
	return true


## The Grappler has a course of its own since Dec 31 2026: its times on the old one don't count.
func _course_key() -> String:
	return "course_hook" if player_class == "grappler" else "course_3"


## This class's best time on the course, 0 without one.
func course_best() -> float:
	var best := float(progress.get(_course_key(), {}).get(player_class, 0.0))
	return best if best >= COURSE_LEAST else 0.0


func start_run() -> void:
	_need_slot()
	sandbox = false
	god = false
	_log_run("left")
	new_run()
	run_live = true
	dev_run = dev_start or dev_floor > 1
	dev_start = false
	if dev_floor > 1:                                # floor 1 starts as a normal run, with the dev menu
		_dev_setup(dev_floor)
	dev_floor = 1
	_begun()
	to_game_scene()

func start_sandbox() -> void:
	_need_slot()
	_log_run("left")
	sandbox = true
	new_run()
	potions = max_potions()
	coins = 500
	shop_here = true
	to_game_scene()

## The hub's developer run on "test": a test floor from the start (Drayton, Dec 31 2026: "we remove the sandbox in favor of a developer
## run. anything that i can do in the sandbox now should be doable in the dev run"). In the code a test floor is still `sandbox`.
func start_test() -> void:
	dev_run = true
	start_sandbox()


## From a developer run to a test floor, or a new one: no goal or clock, a few enemies and an empty boss pit. Your gear, health and
## the floor you are on, whose strength the enemies have, stay. `go`: where to once it is built (Dungeon._test_go); `with`: how to build it, by the name of its variable here.
func test_floor(go: Dictionary = {}, with: Dictionary = {}) -> void:
	if not sandbox:
		_log_run("left")
		sandbox = true
		sandbox_theme = LevelTheme.for_floor(floor_num)
		sandbox_ruin = true
		sandbox_great = ""
	for k: String in with:
		set(k, with[k])
	boss_fight = {}
	island = false
	shop_here = true
	set_meta("test_go", go)
	to_game_scene()


## Off the test floor: the developer run goes on, on a new floor of the number it was on.
func leave_test() -> void:
	sandbox = false
	boss_fight = {}
	island = false
	floor_hurt = false
	run_live = true
	to_game_scene()


## Start this floor again as `cls`: with gear for it (_dev_setup), or `bare` in a new run's.
func dev_restart(cls: String, bare: bool = false) -> void:
	_log_run("left")
	var f := floor_num
	player_class = cls
	new_run()
	floor_num = f
	if f > 1 and not bare:
		_dev_setup(f)
	run_live = not sandbox
	if sandbox:
		potions = max_potions()
		coins = maxi(coins, 500)
		shop_here = true
	to_game_scene()


## F1's boss fight as a run would have it: the gear, levels and skills of an average run by then (RunBuild), the boss as strong as on
## its own floor, in its own place. `roll`: the same build again (a retry after you die); -1: a new one.
var boss_fight := {}               # {"boss", "roll"} while the sandbox is one of these

func fight_boss(boss: String, roll: int = -1) -> void:
	_log_run("left")
	sandbox = true
	if roll < 0:
		roll = randi() & 0x7fffffff
	seed(roll)
	new_run()
	boss_fight = {"boss": boss, "roll": roll}
	for e in LevelTheme.ROUTE.size():
		if boss in LevelTheme.BOSSES.get(LevelTheme.ROUTE[e], []):
			floor_num = (e + 1) * LevelTheme.FLOORS_PER_ENV
	sandbox_theme = LevelTheme.for_floor(floor_num)
	sandbox_ruin = true
	sandbox_great = ""
	set_block_signals(true)                       # (hundreds of finds, and the scene is about to be replaced)
	RunBuild.to_boss(boss)
	set_block_signals(false)
	randomize()
	coins = 500
	island = boss in LevelTheme.ISLAND_BOSSES
	set_meta("sandbox_pit_boss", boss)
	to_game_scene()

# ---------------- combat practice ----------------

## The arena the hub's dummy leads to (Practice). {} anywhere else; "foe" is "" while there is no fight. "roll": what "typical" gear
## is rolled from, the same until you leave, so a second try is the same fight.
var practice := {}

func go_practice() -> void:
	if not progress.get("practiced", false):
		progress.practiced = true
		_save_progress()
	if Challenge.left() > 0:                           # (the guided fight, until it is won)
		practice_challenge(Challenge.resume())
	else:
		practice_fight("")


## `many` of `foe`, as class `cls` with weapon `head` ("" = the ones you have): in starting gear against its floor 1 strength, or
## (`typical`) in what a run has by its floor against its strength there. A floor 6 boss is fought on its island.
func practice_fight(foe: String, many: int = 1, typical: bool = false, cls: String = "", head: String = "") -> void:
	_log_run("left")
	var roll: int = practice.get("roll", randi() & 0x7fffffff)
	if head == "":
		head = practice.get("head", ItemDB.CLASSES[cls if cls != "" else player_class].kit.head)
	if cls != "":
		player_class = cls
	if foe != "":
		set_meta("practice_last", {"foe": foe, "many": many, "typical": typical})
	sandbox = true
	new_run()
	practice = {"foe": foe, "many": 1 if Practice.lone(foe) else many, "typical": typical, "head": head, "roll": roll}
	new_tree(randi())                                # (again, now that it is practice: with what the save has)
	if typical:
		seed(roll)
		floor_num = Practice.floor_of(foe)
		set_block_signals(true)                      # (as in fight_boss)
		RunBuild.to_boss(foe)
		var worn: Dictionary = equipped.head
		if worn.type != head:                        # as good a one, of the kind you want
			equipped.head = ItemDB.make_item("head", head, worn.rarity, floor_num)
			recalc()
		set_block_signals(false)
		randomize()
	else:
		equipped.head.type = head
		recalc()
	health = stats.max_health
	potions = max_potions()
	island = foe in LevelTheme.ISLAND_BOSSES
	to_game_scene()


## A lesson or test there (Challenge), in starting gear: as its own class if it has one.
func practice_challenge(id: String, cls: String = "", head: String = "") -> void:
	var c := Challenge.of(id)
	practice_fight(c.foes[0], 1, false, c.get("cls", cls), head)
	practice.challenge = id
	get_meta("practice_last").challenge = id


## The guided fight goes on to `id` without starting over; trying again is that one now.
func practice_goes_on(id: String) -> void:
	practice.foe = Challenge.of(id).foes[0]
	practice.challenge = id
	set_meta("practice_last", {"foe": practice.foe, "many": 1, "typical": false, "challenge": id})


## A lesson this save has finished, for good. (Saves from Dec 24 2026 may hold 2 for the gold medals of that day.)
func challenge_done(id: String) -> void:
	var all: Dictionary = progress.get_or_add("challenges", {})
	if not all.has(id):
		all[id] = 1
		_save_progress()


## Back in the arena with nobody to fight.
func practice_leave() -> void:
	practice_fight("")


## An enemy died in a run: from now on this save can practice against its kind ("killed").
func enemy_killed(kind: String) -> void:
	if slot <= 0 or dev_run or sandbox or kind == "" or kind in progress.get("killed", []):
		return
	progress.get_or_add("killed", []).append(kind)
	_save_progress()


## Every way into a floor, the hub or the arena: under the loading screen, which the Dungeon takes off again once the place stands.
func to_game_scene(again := false) -> void:
	if loading.sliced():
		if loading.up:
			return
		await loading.cover()
	else:
		get_tree().paused = false
	if again:
		get_tree().reload_current_scene()
	else:
		get_tree().change_scene_to_file(GAME_SCENE)


func to_menu() -> void:
	_record_best()
	_log_run("left")
	hub = false
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)

## Equip a specific part directly (sandbox weapon builder).
func force_equip(kind: String, type: String, rarity: int) -> void:
	var item := ItemDB.make_item(kind, type, rarity, floor_num)
	equipped[kind] = item
	recalc()
	inventory_changed.emit()

## The run ends at this floor's mirror: the island's (a dev run started past it goes on to the end of the route).
func last_floor() -> bool:
	return island or floor_num >= LevelTheme.ROUTE_FLOORS


## A combo goes through the mirror with you, its timer full (Drayton, Dec 28 2026: "make sure you can carry the combo from floor to
## floor"): {"melee", "hud"}, each taken once by the new floor's own.
var _kept := {}
var carried := false                # ...and its music, until the new floor's has started (Sfx.play_ambience)

func _keep_combo() -> void:
	_kept = {}
	carried = false
	var p := get_tree().get_first_node_in_group("Player")
	var hud := get_tree().get_first_node_in_group("HUD")
	if p and hud and p.melee.running():
		carried = true
		_kept = {"melee": p.melee.keep(), "hud": hud.kept_combo()}


func take_kept(who: String) -> Dictionary:
	var k: Dictionary = _kept.get(who, {})
	_kept.erase(who)
	return k


func next_floor() -> void:
	if not sandbox and last_floor():
		_mirror_levels()                                   # the last mirror still applies the banked XP
		level_screen = false                               # (no next floor to open the level-up screen on)
		_record_best()
		_log_run("won")
		get_tree().call_group("HUD", "show_victory")      # the end of the run
		return
	_mirror_levels()
	floor_share = 0.0
	_keep_combo()
	floor_hurt = false
	if not sandbox and floor_num == LevelTheme.LAST_FLOOR:
		island = true                                      # on to the last boss, still on this floor's count
		shop_here = false
	else:
		floor_num += 1
		if not sandbox:
			roll_shop_floor()
	_record_best()
	to_game_scene(true)

## Dev (Claude console): rebuild the current floor with the same layout and theme,
## keeping the run (gear, health, level). Used after a live fix that needs a fresh floor.
func replay_floor() -> void:
	replay_seed = floor_seed
	to_game_scene(true)

func restart_run() -> void:
	if practice.get("challenge", "") != "":
		practice_challenge(practice.challenge)
		return
	if not practice.is_empty():
		practice_fight(practice.foe, practice.many, practice.typical)
		return
	if sandbox and not boss_fight.is_empty():
		fight_boss(boss_fight.boss, boss_fight.roll)
		return
	if sandbox and dev_run:                            # (what you put on for the test stays on)
		health = stats.max_health
		potions = max_potions()
		test_floor()
		return
	_record_best()
	_log_run("left")
	if pool_due() and not sandbox and not dev_run:      # (the pool first)
		go_hub()
		return
	new_run()
	if not sandbox:
		_begun()
	run_live = not sandbox
	if sandbox:
		potions = max_potions()
		coins = 500
		shop_here = true
	to_game_scene(true)

## From the killing blow on, the end screen's delay included.
func player_dead() -> bool:
	var p := get_tree().get_first_node_in_group("Player") as Player
	return p != null and not p.alive


## The interact key just went down and you can use it (chests, the merchant, the workbench, mirrors).
func interacted() -> bool:
	return Input.is_action_just_pressed("interact") and not get_tree().paused and not player_dead()


func on_player_died() -> void:
	_record_best()
	_log_run("died")


## Put this run in the log, once: `how` it ended is "won", "died" or "left". Runs left on the first floor and
## developer runs left early aren't worth a line; a developer run that ends is kept, marked as one.
func _log_run(how: String) -> void:
	if not run_live:
		return
	run_live = false
	if sandbox or (how == "left" and (floor_num <= 1 or dev_run)):
		return
	var killer := ""
	if how == "died":
		var p := get_tree().get_first_node_in_group("Player")
		if p and p.get("health_component"):
			killer = p.health_component.last_hit_by
	var gear: Array = []
	var props: Array = []
	for slot in ItemDB.SLOT_DEFS:
		var item = equipped.get(slot)
		if item == null:
			continue
		gear.append({"slot": slot, "kind": item.kind, "type": item.type, "rarity": int(item.rarity), "name": ItemDB.item_name(item),
				"color": ItemDB.rarity_color(item).to_html(false), "tip": ItemDB.tooltip_bb(item, equipped, boons, false)})
		if String(item.get("prop", "")) != "":
			props.append(item.prop)
	var learned: Array = []
	for id: String in skills:
		var n: Dictionary = tree.nodes[id]
		if n.kind != "small":
			learned.append({"name": n.name, "desc": n.desc, "kind": n.kind, "color": (tree.COLORS[n.region] as Color).to_html(false)})
	if slot > 0:
		if not dev_run:
			if not all_open():
				opal_run += Unlocks.pay_part(progress, floor_num, floor_share)
				floor_share = 0.0
			if not all_open() and int(progress.get("runs", 0)) == 0:
				opal_run += Unlocks.first_run(progress)
			SaveSlots.add_run(progress, player_class, how == "won")
		_save_progress()
	combo_place = RunLog.combo_place(best_links, roundf(best_links_damage))
	RunLog.add({"date": Time.get_datetime_string_from_system(false, true), "end": how, "killer": killer, "dev": dev_run,
			"class": player_class, "head": equipped.head.type if equipped.get("head") else "", "floor": floor_num, "level": level,
			"time": roundf(run_time), "kills": kills, "coins": coins, "max_health": roundf(float(stats.max_health)),
			"damage_taken": roundf(damage_taken), "best_string": roundf(best_string), "best_links": best_links,
			"best_links_damage": roundf(best_links_damage),
			"bosses": bosses.duplicate(), "floors": floors_cleared.duplicate(true),
			"gear": gear, "props": props, "points": skills.size(), "skills": learned,
			"tree": tree.stat_lines(skills.keys(), road_mult()), "symbol": RunLog.symbol_of(tree, skills)})


## The current string's numbers, as each hit lands and as it counts (MeleeCombo).
func note_string(damage: float, links: int) -> void:
	best_string = maxf(best_string, damage)
	tally("combo", links, true)
	if links > best_links:
		best_links = links
		best_links_damage = damage
	elif links == best_links:
		best_links_damage = maxf(best_links_damage, damage)

func _record_best() -> void:
	if not run_live or dev_run:
		return
	best_floor = max(best_floor, floor_num)
	best_level = max(best_level, level)
	_save_progress()

var _old_best := [0, 1]

func _save() -> void:
	var cfg := ConfigFile.new()
	if _old_best[0] > 0:                               # from before the save files: an older version still reads it
		cfg.set_value("best", "floor", _old_best[0])
		cfg.set_value("best", "level", _old_best[1])
	cfg.set_value("saves", "last", last_slot)
	for k in settings:
		cfg.set_value("settings", k, settings[k])
	for pair in KEYBINDS:
		var a: String = pair[0]
		if not _same_events(_kbm_events(a), _default_binds.get(a, [])):
			var codes: Array = []
			for ev in _kbm_events(a):
				codes.append(_event_code(ev))
			cfg.set_value("keys", a, codes)
	cfg.save(SAVE_PATH)

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		_old_best = [int(cfg.get_value("best", "floor", 0)), int(cfg.get_value("best", "level", 1))]
		last_slot = clampi(int(cfg.get_value("saves", "last", 1)), 1, SaveSlots.COUNT)
		for k in SETTINGS_DEFAULTS:
			settings[k] = cfg.get_value("settings", k, SETTINGS_DEFAULTS[k])
		if cfg.has_section("keys"):
			for a in cfg.get_section_keys("keys"):
				if InputMap.has_action(a):
					var evs: Array = []
					for code in cfg.get_value("keys", a, []):
						var ev := _event_from_code(String(code))
						if ev != null:
							evs.append(ev)
					_set_events(a, evs)
	if not _testing:
		SaveSlots.bring_over(_old_best[0], _old_best[1])


# ---------------- key bindings ----------------

func _init_keybinds() -> void:
	if not InputMap.has_action("interact"):
		InputMap.add_action("interact")
		var ek := InputEventKey.new()
		ek.physical_keycode = KEY_E
		InputMap.action_add_event("interact", ek)
	if not InputMap.has_action("skills"):
		InputMap.add_action("skills")
		var kk := InputEventKey.new()
		kk.physical_keycode = KEY_R     # near WASD (R also restarts, but only on the death screen)
		InputMap.action_add_event("skills", kk)
	if not InputMap.has_action("salvage"):
		InputMap.add_action("salvage")
		var x := InputEventKey.new()
		x.physical_keycode = KEY_X
		InputMap.action_add_event("salvage", x)
	for pair in KEYBINDS:
		var evs: Array = []
		for ev in _kbm_events(pair[0]):
			evs.append(ev.duplicate())
		_default_binds[pair[0]] = evs
	Gamepad.add_bindings()


## The bindings of `action`, padded with nulls to BINDS_PER_ACTION.
## Controller buttons are fixed (Gamepad.BINDS) and never show here.
func get_binds(action: String) -> Array:
	var out: Array = []
	for ev in _kbm_events(action):
		if out.size() < BINDS_PER_ACTION:
			out.append(ev)
	while out.size() < BINDS_PER_ACTION:
		out.append(null)
	return out


## Put `ev` (or nothing) in binding `slot` of `action`. The same key is taken off any
## other action first; returns that action's label ("" if none) so the UI can say so.
func set_bind(action: String, slot: int, ev: InputEvent) -> String:
	var stolen := ""
	if ev != null:
		for pair in KEYBINDS:
			if pair[0] == action:
				continue
			var evs: Array = _kbm_events(pair[0])
			var keep: Array = []
			for e in evs:
				if _event_code(e) == _event_code(ev):
					stolen = pair[1]
				else:
					keep.append(e)
			if keep.size() != evs.size():
				_set_events(pair[0], keep)
	var binds := get_binds(action)
	for i in binds.size():           # the same key twice on one action: move it instead
		if ev != null and binds[i] != null and _event_code(binds[i]) == _event_code(ev):
			binds[i] = null
	binds[slot] = ev
	var evs2: Array = []
	for b in binds:
		if b != null:
			evs2.append(b)
	_set_events(action, evs2)
	keybinds_changed.emit()
	_queue_save()
	return stolen


func reset_keybinds() -> void:
	for a in _default_binds:
		var evs: Array = []
		for ev in _default_binds[a]:
			evs.append(ev.duplicate())
		_set_events(a, evs)
	keybinds_changed.emit()
	_queue_save()


## Short display name: "W", "Space", "Mouse 1", "Wheel up"...
func event_name(ev: InputEvent) -> String:
	if ev == null:
		return "-"
	if ev is InputEventMouseButton:
		match (ev as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT: return "Left click"
			MOUSE_BUTTON_RIGHT: return "Right click"
			MOUSE_BUTTON_MIDDLE: return "Middle click"
			MOUSE_BUTTON_WHEEL_UP: return "Wheel up"
			MOUSE_BUTTON_WHEEL_DOWN: return "Wheel down"
			MOUSE_BUTTON_XBUTTON1: return "Mouse 4"
			MOUSE_BUTTON_XBUTTON2: return "Mouse 5"
		return "Mouse %d" % (ev as InputEventMouseButton).button_index
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var code: Key = k.keycode
		if k.physical_keycode != KEY_NONE:
			code = DisplayServer.keyboard_get_keycode_from_physical(k.physical_keycode)
		return OS.get_keycode_string(code)
	return ev.as_text()


## The first key bound to `action`, for on-screen hints ("X: salvage"); the controller
## button instead while the controller is the last thing used.
func key_name(action: String) -> String:
	if pad and pad.active:
		var b := Gamepad.button_name(action)
		if b != "":
			return b
	var evs := _kbm_events(action)
	return event_name(evs[0]) if not evs.is_empty() else "unbound"


## `mouse` while playing on keyboard and mouse, `controller` while on a controller
## (for hints that name a click: "Right-click: equip").
func input_word(mouse: String, controller: String) -> String:
	return controller if pad and pad.active else mouse


## A short rumble on the controller (only while it's the device in use).
func rumble(weak: float, strong: float, time: float) -> void:
	if pad and pad.active and settings.get("rumble", true):
		pad.rumble(weak, strong, time)


## The keyboard and mouse events of `action` (the rebindable ones).
func _kbm_events(action: String) -> Array:
	var out: Array = []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey or ev is InputEventMouseButton:
			out.append(ev)
	return out


## Replace the keyboard and mouse events of `action`; its controller buttons stay.
func _set_events(action: String, evs: Array) -> void:
	for ev in _kbm_events(action):
		InputMap.action_erase_event(action, ev)
	for ev in evs:
		InputMap.action_add_event(action, ev)


func _same_events(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if _event_code(a[i]) != _event_code(b[i]):
			return false
	return true


## "k<physical key>", "c<keycode>" or "m<mouse button>" (how bindings are saved).
func _event_code(ev: InputEvent) -> String:
	if ev is InputEventMouseButton:
		return "m%d" % (ev as InputEventMouseButton).button_index
	if ev is InputEventKey:
		var k := ev as InputEventKey
		return ("k%d" % k.physical_keycode) if k.physical_keycode != KEY_NONE else ("c%d" % k.keycode)
	return ""


func _event_from_code(code: String) -> InputEvent:
	if code.length() < 2:
		return null
	var n := code.substr(1).to_int()
	match code[0]:
		"m":
			var mb := InputEventMouseButton.new()
			mb.button_index = n as MouseButton
			return mb
		"k":
			var k := InputEventKey.new()
			k.physical_keycode = n as Key
			return k
		"c":
			var c := InputEventKey.new()
			c.keycode = n as Key
			return c
	return null


## Dev tool: fast-forward a fresh run to floor f with roughly what a player has by then:
## levels (with their skill points unspent), coins, a full flask, and every gear slot filled
## with a part whose rarity is rolled for that floor.
const DEV_LEVELS_PER_FLOOR := 1.75
const DEV_COINS_PER_FLOOR := 45
const DEV_GEAR_PICKS := 3
const DEV_GEAR_LUCK := 1.0
func _dev_setup(f: int) -> void:
	floor_num = clampi(f, 1, LevelTheme.ROUTE_FLOORS)
	var target := 1 + roundi((floor_num - 1) * DEV_LEVELS_PER_FLOOR)
	if not tree_rules:
		target = 1
		for i in floor_num - 1:
			mirror_gain()
	while level < target:
		level += 1
		skill_points += points_at(level)
		boons.max_health += LEVEL_HEALTH
		boons.damage *= LEVEL_DAMAGE
	level_screen = skill_points > 0                  # spend them before the floor starts
	coins = DEV_COINS_PER_FLOOR * (floor_num - 1)
	# every slot this class can use gets a found part, rarity rolled for this floor
	var kit: Dictionary = ItemDB.CLASSES.get(player_class, ItemDB.CLASSES.guardian).kit
	for slot in ItemDB.SLOT_DEFS:
		if slot in ["head", "haft", "gem", "armor", "boots"] or slot in ["pommel", "sgem"] and not tree_rules or kit.has(slot):
			# a real player has picked the best of several finds per slot: best of DEV_GEAR_PICKS
			# rolls, at a floor ahead with some luck
			var kind := String(ItemDB.SLOT_DEFS[slot].kind)
			var best: Dictionary = {}
			for _i in DEV_GEAR_PICKS:
				var it: Dictionary = ItemDB.roll_part(floor_num + 1, DEV_GEAR_LUCK, kind)
				if best.is_empty() or int(it.rarity) > int(best.rarity):
					best = it
			equipped[slot] = best
	boots_given = true
	recalc()
	potions = max_potions()
	health = stats.max_health
