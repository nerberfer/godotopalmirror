extends CanvasLayer
## In-game HUD + its menus (skill tree, shop, death, pause).
## Built in code so it scales cleanly at the game's 320x240 resolution.

const ICON_CROSS := preload("res://assets/ui/crosshair.png")

const C_TEXT := Color(0.93, 0.9, 0.84)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_ACCENT := Color(0.55, 0.9, 0.95)
const C_GOLD := Color(1.0, 0.85, 0.4)
const Vitals := preload("res://scripts/UI/vitals.gd")

var _vitals: Vitals               # health, blood shield, XP, level, flask and coins (top left)
var _floor_bar: FloorBar
var _boss_bar: BossBar
var _message: Label
var _vignette: ColorRect
var _low_hp: ColorRect            # red glow at the screen edges when you're low
var _low_mat: ShaderMaterial
var _hp_frac := 1.0
var _skill_hint: Label            # "Skill point ready" under the level gem while you have points
var _pulse_t := 0.0
const LOW_HP := 0.35              # the edge glow starts below this much health
const LOW_HP_SHADER := """
shader_type canvas_item;
uniform float strength = 0.0;
uniform vec4 tint : source_color = vec4(0.85, 0.05, 0.08, 1.0);
void fragment() {
	vec2 d = abs(UV * 2.0 - 1.0);
	// distance to the nearest edge, squared off so the corners glow most
	float e = max(d.x, d.y);
	float c = length(d) * 0.7071;
	float v = smoothstep(0.62, 1.0, max(e, c));
	COLOR = vec4(tint.rgb, v * strength);
}
"""
var _ward_fx: ColorRect          # golden shimmering screen edge while a Ward is up
var _ward_mat: ShaderMaterial
var _ward_flash := 0.0            # mirrors the shader's "flash" (get_shader_parameter is null until set)
const WARD_SHADER := """
shader_type canvas_item;
uniform float strength = 0.0;   // 0..1, how much Ward is left
uniform float flash = 0.0;      // spikes on cast, on hits and when it shatters
uniform vec4 tint : source_color = vec4(1.0, 0.85, 0.4, 1.0);
void fragment() {
	vec2 c = UV - 0.5;
	float edge = smoothstep(0.38, 0.72, length(c * vec2(1.25, 1.0)));
	// a slow interference shimmer that reads as a hex-ish barrier
	float h = sin(UV.x * 46.0 + UV.y * 27.0 + TIME * 3.0) * sin(UV.y * 46.0 - UV.x * 27.0 - TIME * 2.2);
	float lines = smoothstep(0.55, 0.9, abs(h));
	float pulse = 0.85 + 0.15 * sin(TIME * 5.0);
	float a = edge * (0.22 + 0.35 * lines) * strength * pulse;
	a += edge * flash * 0.75 + flash * 0.1;
	COLOR = vec4(mix(tint.rgb, vec3(1.0), flash * 0.5), clamp(a, 0.0, 0.9));
}
"""
var _snare_fx: ColorRect         # spore-green fungal threads closing in from the edges while you're ensnared
var _snare_mat: ShaderMaterial
const SNARE_SHADER := """
shader_type canvas_item;
uniform float strength = 0.0;   // Player.snare_k: 1 caught, fading to 0
uniform vec4 tint : source_color = vec4(0.55, 0.85, 0.35, 1.0);
float line(vec2 p, float k) {
	// wandering threads: the distance to a wavy line, thin and bright at its core
	float w = sin(p.x * k + sin(p.y * 2.3 + k) * 1.7 + TIME * 0.6) * 0.5 + 0.5;
	return smoothstep(0.93, 1.0, w);
}
void fragment() {
	vec2 c = UV - 0.5;
	float r = length(c * vec2(1.25, 1.0));
	// the reach of the threads shrinks back toward the edges as the hold wears off
	float edge = smoothstep(0.62 - 0.22 * strength, 0.78, r);
	vec2 q = vec2(atan(c.y, c.x) * 6.0, r * 10.0);
	float th = max(max(line(q, 3.1), line(q.yx + 1.7, 4.3)), line(q * vec2(1.3, 0.7) + 3.0, 2.2));
	float a = edge * (0.18 + 0.65 * th) * strength;
	COLOR = vec4(mix(tint.rgb, vec3(0.85, 1.0, 0.6), th * 0.5), clamp(a, 0.0, 0.85));
}
"""
const EndScreen := preload("res://scripts/UI/end_screen.gd")
const PauseScreen := preload("res://scripts/UI/pause_screen.gd")
const ShopScreen := preload("res://scripts/UI/shop_screen.gd")
const WorkbenchScreen := preload("res://scripts/UI/workbench_screen.gd")
var _hud_root: Control            # everything shown while playing: hidden behind the full-screen menus
var _world_text: Control
var _death_panel: EndScreen
var _minimap: Minimap
var _pause_panel: PauseScreen
var _settings: SettingsPanel
var _shop_panel: ShopScreen
var _bench_panel: WorkbenchScreen
var _cross: TextureRect          # the crosshair (flashes on the combo beat)
var _cross_tw: Tween
var _prompt: Label             # "E  Trade" etc. when you're next to something
const SkillScreen := preload("res://scripts/UI/skill_screen.gd")
var _skill_panel: SkillScreen     # the skill tree, and the level-up screen after the mirror
var _shop_on_close: Callable
const CROSSHAIR_ARCS := preload("res://scripts/UI/crosshair_arcs.gd")
var _arcs: Control                # stamina + off-hand arcs around the crosshair
var _primed_spell_label: Label
var _log: VBoxContainer
var _inventory: InventoryUI
var _chest_screen: ChestScreen
const SymbolScreen := preload("res://scripts/UI/symbol_screen.gd")
var _symbol_screen: SymbolScreen  # the last floor's chest: your path's symbol
const RunLogScreen := preload("res://scripts/UI/run_log_screen.gd")
const PracticeScreen := preload("res://scripts/UI/practice_screen.gd")
const LessonScreen := preload("res://scripts/UI/lesson_screen.gd")
const PracticeAsk := preload("res://scripts/UI/practice_ask.gd")
const UnlockPopup := preload("res://scripts/UI/unlock_popup.gd")
const ClassScreen := preload("res://scripts/UI/class_screen.gd")
const OpalScreen := preload("res://scripts/UI/opal_screen.gd")
var _practice_screen: PracticeScreen
var _lesson_screen: LessonScreen
var _practice_ask: PracticeAsk   # the hub's mirror, before you ever practiced
var _class_screen: ClassScreen    # the hub's mirror
var _opal_screen: OpalScreen      # the hub's pool
var _unlock_popup: UnlockPopup    # the skill tree or a class just opened
var _run_log: RunLogScreen        # past runs, from the end screen
var _sandbox_ui: SandboxUI = null
var _menu_open := false
# style rank (right side): your rank (opal chests earned), a bar toward this floor's opal chest, the goal
const C_STYLE := Color(1.0, 0.9, 0.62)
const C_STYLE_DIM := Color(0.62, 0.6, 0.56)
const C_OPAL := Color(0.62, 0.9, 1.0)
var _style_box: Control
var _style_panel: StylePanel
var _melee: MeleeCombo = null
var _combo_list: ComboList
var _combo_pop: Label
var _combo_pop_tw: Tween
var _str_hits := 0
var _str_mult := 1.0
var _str_flawless := 0


## The low-health edge glow's pulse, and the gold flash of the XP ring as a level is banked (once: Drayton,
## Dec 23 2026, it flashed the whole time a level waited).
const GOLD_FLASH := 1.6
var _gold_t := 0.0
var _pend := -1                   # levels banked last frame
func _process(delta: float) -> void:
	_pulse_t += delta
	_update_style(delta)
	_tick_primed_spell(delta)
	_tick_timing_hint(delta)
	if _low_mat:
		var low := clampf((LOW_HP - _hp_frac) / LOW_HP, 0.0, 1.0) if _hp_frac > 0.0 else 0.0
		var beat := 0.5 + 0.5 * sin(_pulse_t * lerpf(3.0, 7.0, low))      # faster the lower you are
		_low_mat.set_shader_parameter("strength", (0.35 + 0.45 * low + 0.2 * beat * low) if low > 0.0 else 0.0)
	if _vitals and _skill_hint:
		# banked levels wait for the mirror (the sandbox and dev runs can spend points any time)
		var pend := Game.pending_levels()
		var spend_now := Game.can_spend() and not Game.at_mirror and Game.skill_points > 0
		_skill_hint.visible = pend > 0 or spend_now
		if _skill_hint.visible:
			if pend > 0:
				_skill_hint.text = "+%d level%s at the mirror" % [pend, "s" if pend > 1 else ""]
			else:
				_skill_hint.text = "Skill point%s ready  -  %s" % ["s" if Game.skill_points > 1 else "", Game.key_name("skills")]
		if pend > _pend and _pend >= 0:
			_gold_t = GOLD_FLASH
		_pend = pend
		_gold_t = maxf(_gold_t - delta, 0.0)
		_vitals.set_gold(smoothstep(0.0, 1.0, _gold_t / GOLD_FLASH))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	# crisp in-world text (damage numbers, nameplates) is drawn here, under everything else
	var world_text := Control.new()
	world_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	world_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_text.add_to_group("WorldTextLayer")
	add_child(world_text)
	_world_text = world_text
	_build_hud()
	_build_menus()
	_skill_panel = SkillScreen.new()
	add_child(_skill_panel)
	_skill_panel.view.picked.connect(_on_skill_picked)
	_skill_panel.close.pressed.connect(_leave_skills)
	_skill_panel.gear.pressed.connect(_open_inventory)
	_inventory = InventoryUI.new()
	add_child(_inventory)
	_inventory.visibility_changed.connect(_hide_hud)
	_inventory.closed.connect(func():
		_menu_open = _skill_panel.visible or _chest_screen.aside      # (back to what it was opened from)
		_skill_panel.set_process_input(true)
		if _chest_screen.aside and not _skill_panel.visible:
			_chest_screen.bring_back())
	_chest_screen = ChestScreen.new()
	add_child(_chest_screen)
	_chest_screen.visibility_changed.connect(_hide_hud)
	_chest_screen.closed.connect(func(): _menu_open = false)
	_chest_screen.gear.pressed.connect(_open_inventory)
	_chest_screen.tree.pressed.connect(func(): show_skills())
	_symbol_screen = SymbolScreen.new()
	add_child(_symbol_screen)
	_symbol_screen.closed.connect(func(): _menu_open = false)
	_run_log = RunLogScreen.new()
	add_child(_run_log)
	_run_log.visibility_changed.connect(func():
		if Game.hub and not _run_log.visible and _menu_open and not _pause_panel.visible:
			_close_pause())
	if Game.hub:
		_class_screen = ClassScreen.new()
		add_child(_class_screen)
		_class_screen.visibility_changed.connect(func():
			if not _class_screen.visible and _menu_open:
				_close_pause())
		_practice_ask = PracticeAsk.new()
		add_child(_practice_ask)
		_practice_ask.closed.connect(_close_pause)
		_practice_ask.anyway.connect(_class_screen.open)
	if Game.hub or not Game.sandbox and not Game.dev_run:      # the hub's pool, and the end of a run's
		_opal_screen = OpalScreen.new()
		add_child(_opal_screen)
		_opal_screen.visibility_changed.connect(_left_pool)
	if not Game.practice.is_empty():
		_practice_screen = PracticeScreen.new()
		_lesson_screen = LessonScreen.new()
		for page: CanvasLayer in [_practice_screen, _lesson_screen]:
			add_child(page)
			page.visibility_changed.connect(func():
				if not page.visible and _menu_open and not _pause_panel.visible and not _death_panel.visible:
					_close_pause())
	elif Game.sandbox or Game.dev_run:               # developer runs (main menu dev tool, any floor) get the F1 menu too
		_sandbox_ui = SandboxUI.new()
		add_child(_sandbox_ui)
		_sandbox_ui.closed.connect(func(): _menu_open = false)
	add_to_group("HUD")
	Game.coins_changed.connect(_on_coins)
	Game.xp_changed.connect(_on_xp)
	Game.leveled_up.connect(_on_level_up)
	Game.potions_changed.connect(_on_potions)
	Game.stats_changed.connect(func(): _on_potions(Game.potions))     # a new flask holds more / less
	Game.keybinds_changed.connect(func(): _on_potions(Game.potions))  # the flask hint names the key or pad button
	_on_coins(Game.coins)
	_on_xp(Game.xp, Game.xp_need(), Game.level)
	_on_potions(Game.potions)
	welcome()


## The pool closed: back to the end of the run it was opened from, or to the hub, where what you bought is told and grows in.
func _left_pool() -> void:
	_death_panel.step_back(_opal_screen.visible)
	_hide_hud()
	if _opal_screen.visible or not _menu_open:
		return
	if _death_panel.visible:
		_death_panel.refresh()
		_death_panel.list.start()
		return
	_close_pause()
	if Game.pool_due():
		return
	var news := Game.take_news()
	if not news.is_empty():
		_say_news.call_deferred(news)
	elif not Game.tree_growth().is_empty():
		_show_growth.call_deferred()


## What there is to say as you arrive: what opened, levels gained, new sections of the tree. (The title screen calls it once you are in
## its hall: no save was open when that was built.)
func welcome() -> void:
	if Game.loading.up:                              # (its screens pause the game, and the loading screen lets it go on)
		Game.loading.finished.connect(welcome, CONNECT_ONE_SHOT)
		return
	var news := Game.take_news()
	if not news.is_empty():
		_say_news.call_deferred(news)
	elif Game.level_screen and not Game.tree_open():      # (a save's first run: the levels, but no tree yet)
		Game.level_screen = false
		_say_levels.call_deferred()
	elif Game.level_screen:
		show_level_screen.call_deferred()
	elif Game.hub and not Game.tree_growth().is_empty():
		_show_growth.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if Game.player_dead() and not _death_panel.visible:      # (dying: a menu opened now would sit over the end screen)
		return
	if event.is_action_pressed("map") and not _menu_open:
		_minimap.toggle_big()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("quit") and _minimap and _minimap.big:
		_minimap.toggle_big()
		get_viewport().set_input_as_handled()
		return
	if _sandbox_ui and event.is_action_pressed("sandbox_menu"):
		if _sandbox_ui.visible:
			_sandbox_ui.close()
		elif not _menu_open:
			_menu_open = true
			_sandbox_ui.open()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("skills") and not _death_panel.visible:
		if _skill_panel.visible and _inventory.visible:
			_inventory.close()
		elif _skill_panel.visible:
			_leave_skills()
		elif not Game.tree_rules:                        # (what you have is in the inventory)
			if _inventory.visible:
				_inventory.close()
			elif not _menu_open or _chest_screen.is_up():
				_open_inventory()
		elif not Game.tree_open():
			show_pickup("The skill tree opens after your first run" if Game.progress.get("runs", 0) == 0 else "The opal pool sells the skill tree")
		elif not _menu_open or _chest_screen.is_up():
			show_skills()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("inventory"):
		if _inventory.visible:
			_inventory.close()
		elif not _menu_open or _skill_panel.visible or _chest_screen.is_up():
			_open_inventory()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("quit"):
		if _inventory.visible:
			_inventory.close()
		elif _skill_panel.visible:
			_leave_skills()
		elif _shop_panel.visible:
			_shop_panel.back()                         # (a step back in a reforge, else you leave)
		elif _bench_panel.visible:
			_bench_panel.back()
		elif _chest_screen.visible:
			_chest_screen.nudge()                    # (a choice first)
		elif _sandbox_ui and _sandbox_ui.visible:
			_sandbox_ui.close()
		elif _settings and _settings.visible:
			_settings.close()
		elif _pause_panel.visible:
			_close_pause()
		elif not _menu_open:
			_open_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart") and _death_panel.visible and Game.pool_due() and _death_panel.pool:
		_opal_screen.open()
	elif event.is_action_pressed("restart") and _death_panel.visible:
		Game.restart_run()


# ---------------- public API (called by dungeon.gd) ----------------

func set_health(current: float, maximum: float) -> void:
	_hp_frac = current / maxf(maximum, 1.0)
	_vitals.set_health(current, maximum)

## The blood shield: `cur` of `cap`, round the glass. Winter Heart (it chills what you hit) frosts it.
func set_blood(cur: float, cap: float) -> void:
	if _vitals:
		_vitals.set_shield(cur / maxf(cap, 1.0) if cur > 0.05 else 0.0, Game.perk("winter_heart"))

## A raised flask: the health its next dose gives, on top of what a slow draught still has `coming`.
func set_dose(coming: float, dose: float) -> void:
	if _vitals:
		_vitals.set_dose(coming, dose)

func set_stamina(cur: float, mx: float) -> void:
	if _arcs:
		_arcs.set_stamina(cur, mx)

func flash_stamina() -> void:
	if _arcs:
		_arcs.flash()

## Shield guard meter under the health bar (only shown with a shield).
## The off-hand's resource (shield guard, grapple hooks, spell charges): the lower-right
## arc by the crosshair.
func set_guard(cur: float, mx: float, broken: bool, has_shield: bool) -> void:
	if _arcs:
		_arcs.set_offhand(cur, mx, broken, has_shield)

## Grappler: what you aim at would hold your weight.
func set_swing_aim(on: bool, catch: bool) -> void:
	if _arcs:
		_arcs.swing_aim = on
		_arcs.catch_aim = catch


## Arcanist: a movement-primed cast flashes its spell name beside the reticle as it fires
## (Drayton, Dec 13 2026: a preview on every move popped up constantly while bunnyhopping).
const SPELL_FLASH := 0.9           # s on screen, fading over the last SPELL_FADE
const SPELL_FADE := 0.3
var _primed_spell_t := 0.0

func flash_primed_spell(text: String, color: Color) -> void:
	if _primed_spell_label:
		_primed_spell_label.text = text
		_primed_spell_label.visible = true
		_primed_spell_label.modulate.a = 1.0
		_primed_spell_label.add_theme_color_override("font_color", color)
		_primed_spell_t = SPELL_FLASH

func _tick_primed_spell(delta: float) -> void:
	if _primed_spell_t <= 0.0 or _primed_spell_label == null:
		return
	_primed_spell_t -= delta
	_primed_spell_label.modulate.a = clampf(_primed_spell_t / SPELL_FADE, 0.0, 1.0)
	if _primed_spell_t <= 0.0:
		_primed_spell_label.hide()


func set_floor(n: int) -> void:
	_floor_bar.floor_text = "Floor %d" % n
	_floor_bar.refresh()

## Beyond the last mirror: no floor number, no clock.
func set_island() -> void:
	_floor_bar.island = true
	_floor_bar.refresh()

## Between runs, in the round hall (Hub).
func set_hub() -> void:
	_floor_bar.hub = true
	_floor_bar.refresh()


## The movement course's clock (below 0: not running) and the best time to beat.
func set_course(secs: float, best: float) -> void:
	if secs < 0.0 and _floor_bar.course < 0.0:
		return
	_floor_bar.course = secs
	_floor_bar.course_best = best
	_floor_bar.refresh()


## The practice arena's stations; from the pause and end screens they open on top of them.
func show_practice() -> void:
	_open_page(_practice_screen.open)


## With `lesson` picked, or the one that is next.
func show_lessons(lesson: String = "") -> void:
	_open_page(_lesson_screen.open.bind(lesson))


func _open_page(open: Callable) -> void:
	_menu_open = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	open.call()


## The hub's mirror.
func show_classes() -> void:
	if _menu_open:
		return
	if Game.pool_due():
		show_opal_pool()
		return
	_menu_open = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if PracticeAsk.due():
		_practice_ask.open()
	else:
		_class_screen.open()


## The hub's book.
func show_run_log() -> void:
	if _menu_open:
		return
	_menu_open = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_run_log.open()


## The hub's pool.
func show_opal_pool() -> void:
	if not _menu_open:
		_open_page(_opal_screen.open)


func setup_minimap(gen: DungeonGenerator, grid: GridMap, portal: Node3D, reveal_all: bool) -> void:
	_minimap.setup(gen, grid, portal, reveal_all)


## New-generator floors: swap the grid map for the vellum sheet drawn from the room outlines.
func setup_ruin_minimap(graph: RuinGraph, portal: Node3D, reveal_all: bool) -> void:
	if not (_minimap is RuinMap):
		var parent := _minimap.get_parent()
		var at := _minimap.get_index()
		_minimap.queue_free()
		_minimap = RuinMap.new()
		parent.add_child(_minimap)
		parent.move_child(_minimap, at)
	(_minimap as RuinMap).setup_ruin(graph, portal, reveal_all)


## The mirror has appeared (Dungeon._full_clear): on the map from now on.
func set_map_mirror(portal: Node3D) -> void:
	_minimap.portal = portal


## The boss pit's gates opened: show room i on the map and point the way to it.
func set_map_goal(i: int) -> void:
	if _minimap is RuinMap:
		(_minimap as RuinMap).set_goal(i)


## Only enemies you can't see are left (RoomSurprise): the map marks them after all.
func show_hidden(on: bool) -> void:
	if _minimap is RuinMap:
		(_minimap as RuinMap).show_hidden = on


func set_sandbox() -> void:
	_floor_bar.sandbox = true
	_floor_bar.refresh()

## `left`: enemies still alive on the floor; the chest and mirror appear once they're all slain (`cleared`).
## A floor boss has started fighting (EnemyWander.exit): its bar comes up at the top.
func show_boss(e: Enemy) -> void:
	if _boss_bar:
		_boss_bar.show_boss(e)


## `pit`: a boss floor's pit, "sealed" (left leaves the boss out) or "open". `awake`: the chest was opened.
func set_mirror(left: int, cleared: bool = false, pit: String = "", awake: bool = false) -> void:
	_floor_bar.awake = awake
	_floor_bar.pit = pit
	_floor_bar.left = left
	_floor_bar.cleared = cleared
	_floor_bar.refresh()

## The full-clear clock in the top bar (time vs par, plus the par track). `tier` set =
## cleared: the time is final. `stopped`: a boss floor's clock, stopped once only the boss is left.
func set_clear_timer(t: float, par: float, silver_mult: float, tier: String = "", bonus: float = 0.0, stopped: bool = false) -> void:
	if not _floor_bar:
		return
	_floor_bar.t = t
	_floor_bar.par = par
	_floor_bar.silver = silver_mult
	_floor_bar.tier = tier
	_floor_bar.bonus = bonus
	_floor_bar.stopped = stopped
	_floor_bar.refresh()

## Flash "+0:30" on the bar (the vault's time bonus).
func flash_clear_bonus(secs: float) -> void:
	if _floor_bar:
		_floor_bar.flash_bonus(secs)

## Is the big map open?
func map_open() -> bool:
	return _minimap != null and _minimap.big

## What pressing Interact would do here ("" hides it).
func set_prompt(text: String) -> void:
	if _prompt:
		_prompt.text = text

## Small stacking message in the bottom-left (loot pickups etc.).
func show_pickup(text: String, color: Color = C_TEXT) -> void:
	var l := _label(text, Game.FONT_BODY, color)
	_log.add_child(l)
	if _log.get_child_count() > 5:
		_log.get_child(0).queue_free()
	var tw := l.create_tween()
	tw.tween_interval(2.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)

## Ward overlay: `frac` = Ward left (0 hides it). Called every frame by the player.
func set_ward(frac: float) -> void:
	if _ward_fx == null:
		return
	_ward_fx.visible = frac > 0.0 or _ward_flash > 0.01
	_ward_mat.set_shader_parameter("strength", clampf(frac, 0.0, 1.0))

## "cast", "hit" or "break": a bright flash that fades.
func ward_flash(kind: String) -> void:
	if _ward_fx == null:
		return
	_ward_fx.visible = true
	var peak: float = {"cast": 1.0, "hit": 0.55, "break": 1.0}.get(kind, 0.5)
	_ward_mat.set_shader_parameter("tint", Color(1.0, 0.5, 0.3) if kind == "break" else Color(1.0, 0.85, 0.4))
	_set_ward_flash(peak)
	var tw := create_tween()
	tw.tween_method(_set_ward_flash, peak, 0.0, 0.5 if kind == "hit" else 0.7)

func _set_ward_flash(v: float) -> void:
	_ward_flash = v
	_ward_mat.set_shader_parameter("flash", v)

## Caught in the Spore Puffer's net (Player.ensnare): fungal threads at the screen edges, fading with the hold.
func set_snare(k: float) -> void:
	if _snare_fx == null:
		return
	_snare_fx.visible = k > 0.01
	_snare_mat.set_shader_parameter("strength", k)

func flash_damage(_amount: float = 0.0) -> void:
	_vignette.color.a = 0.45
	var tw := create_tween()
	tw.tween_property(_vignette, "color:a", 0.0, 0.4)

func show_message(text: String) -> void:
	if Game.loading.says(text):
		return
	if Game.loading.up:                              # (once you can see it)
		Game.loading.finished.connect(show_message.bind(text), CONNECT_ONE_SHOT)
		return
	_message.text = text
	_message.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(_message, "modulate:a", 0.0, 0.6)

## The run's end: through the last floor's mirror.
func show_victory() -> void:
	_death_panel.open(true)
	_open_menu(_death_panel)


func show_death() -> void:
	var p := get_tree().get_first_node_in_group("Player")
	_death_panel.open(false, p.health_component.last_hit_by if p and p.get("health_component") else "")
	_open_menu(_death_panel)


# ---------------- internals ----------------

# ---------------- merchant (a stall on some floors; coins) ----------------

## Open a merchant's wares. `offers` stays with the merchant, so bought items stay gone.
## `on_close` runs when you walk away (Leave / Esc).
func show_shop(offers: Array, on_close: Callable = Callable()) -> void:
	_shop_on_close = on_close
	_shop_panel.open(offers)
	_open_menu(_shop_panel)

## A workbench's screen; `on_made` gets the item used up, the finished one and the effect's colour if you make something.
func show_workbench(on_made: Callable) -> void:
	for c in _bench_panel.made.get_connections():
		_bench_panel.made.disconnect(c.callable)
	_bench_panel.made.connect(on_made)
	_bench_panel.open()
	_open_menu(_bench_panel)

## A chest's choice (Chest calls this when you open it).
func show_chest(chest: Area3D) -> void:
	if _menu_open:
		return
	_menu_open = true
	_chest_screen.open(chest)

## The last floor's chest (Chest calls this): the lid goes up on the symbol your path drew.
func show_symbol(chest: Area3D) -> void:
	if _menu_open:
		return
	_menu_open = true
	chest.open_lid()
	_symbol_screen.open()


func _close_shop() -> void:
	_shop_panel.visible = false
	_bench_panel.visible = false
	_menu_open = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	var cb := _shop_on_close
	_shop_on_close = Callable()
	if cb.is_valid():
		cb.call()

## Step through the mirror: on to the next floor.
func descend() -> void:
	_menu_open = false
	Game.next_floor()

func _open_menu(panel: Control) -> void:
	_menu_open = true
	panel.visible = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _open_pause() -> void:
	_pause_panel.open()
	_open_menu(_pause_panel)

func _close_pause() -> void:
	_pause_panel.visible = false
	_menu_open = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _on_coins(n: int) -> void:
	_vitals.set_coins(n)

## The ring is the progress toward the next level not yet banked; the number is the level you are until the mirror.
func _on_xp(_x: int, _need: int, lv: int) -> void:
	if not Game.tree_rules:                              # (no levels: the gem has your floor)
		_vitals.set_xp(0.0, Game.floor_num)
		return
	_vitals.set_xp(float(Game.xp_toward()) / Game.xp_need(lv + Game.pending_levels()), lv)

func _on_level_up(lv: int) -> void:
	show_message("LEVEL %d" % lv)
	show_pickup("Level up! +%d max health, +2%% damage, +%d skill points (%s)" % [int(Game.LEVEL_HEALTH), Game.points_at(lv), Game.key_name("skills")], Color(0.75, 0.95, 1.0))   # sandbox and dev buttons only

func _on_potions(n: int) -> void:
	_vitals.set_flask(n, Game.max_potions(), Game.equipped.get("flask"), Game.key_name("drink"))


# ---------------- construction ----------------

func _label(text: String, size: int, color: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)          # Game.FONT_* pixels
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l

## Pin a control's top-left corner to an anchor point (0..1 of the screen) plus a pixel offset.
func _place(c: Control, anchor: Vector2, offset: Vector2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + c.custom_minimum_size.x
	c.offset_bottom = offset.y + c.custom_minimum_size.y

func _icon(tex: Texture2D) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.stretch_mode = TextureRect.STRETCH_KEEP
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return t

func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_hud_root = root

	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.color = Color(0.7, 0.0, 0.05, 0.0)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_vignette)
	_low_hp = ColorRect.new()
	_low_hp.set_anchors_preset(Control.PRESET_FULL_RECT)
	_low_hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_low_mat = ShaderMaterial.new()
	var low_sh := Shader.new()
	low_sh.code = LOW_HP_SHADER
	_low_mat.shader = low_sh
	_low_hp.material = _low_mat
	root.add_child(_low_hp)

	_ward_fx = ColorRect.new()
	_ward_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ward_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = WARD_SHADER
	_ward_mat = ShaderMaterial.new()
	_ward_mat.shader = sh
	_ward_fx.material = _ward_mat
	_ward_mat.set_shader_parameter("strength", 0.0)
	_ward_mat.set_shader_parameter("flash", 0.0)
	_ward_fx.visible = false
	root.add_child(_ward_fx)

	_snare_fx = ColorRect.new()
	_snare_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_snare_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var snare_sh := Shader.new()
	snare_sh.code = SNARE_SHADER
	_snare_mat = ShaderMaterial.new()
	_snare_mat.shader = snare_sh
	_snare_fx.material = _snare_mat
	_snare_fx.visible = false
	root.add_child(_snare_fx)

	# health, XP, flask and coins (top-left)
	_vitals = Vitals.new()
	root.add_child(_vitals)

	# pickup log (bottom-left)
	_log = VBoxContainer.new()
	_place(_log, Vector2(0, 1), Vector2(6, -76))
	_log.add_theme_constant_override("separation", 0)
	root.add_child(_log)

	# interaction prompt (just under the crosshair)
	_prompt = _label("", Game.FONT_HEAD, C_TEXT)
	_prompt.custom_minimum_size = Vector2(240, 0)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_prompt, Vector2(0.5, 0.5), Vector2(-120, 18))
	root.add_child(_prompt)

	# a level or skill points waiting: under the level gem
	_skill_hint = _label("", Game.FONT_BODY, Color(1.0, 0.85, 0.4))
	_place(_skill_hint, Vector2(0, 0), Vector2(6, 68))
	_skill_hint.visible = false
	root.add_child(_skill_hint)

	# enemies left, floor and clear time, over the time to beat (top-centre)
	_floor_bar = FloorBar.new()
	root.add_child(_floor_bar)
	_floor_bar.refresh.call_deferred()
	# a floor boss's name, health and shell plates, in its place while the boss fights
	_boss_bar = BossBar.new()
	_boss_bar.instead_of = _floor_bar
	root.add_child(_boss_bar)

	# crosshair
	var cross := _icon(ICON_CROSS)
	_place(cross, Vector2(0.5, 0.5), Vector2(-3, -3))
	root.add_child(cross)
	_cross = cross
	# stamina (lower left) and off-hand (lower right) arcs around it
	_arcs = CROSSHAIR_ARCS.new()
	cross.add_child(_arcs)                      # drawn around the crosshair's exact centre
	_arcs.centre = Vector2(3.5, 3.5)            # (crosshair.png is 7x7)

	# big centre message
	_message = _label("", Game.FONT_DISPLAY, C_TEXT)
	_message.custom_minimum_size = Vector2(300, 30)
	_place(_message, Vector2(0.5, 0.5), Vector2(-150, -60))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.modulate.a = 0.0
	root.add_child(_message)
	_build_style(root)
	# minimap (top-right); M toggles the full map
	_minimap = Minimap.new()
	root.add_child(_minimap)
	# the in-game HUD must never catch the mouse (menus have their own controls)
	_ignore_mouse(root)

## The combo's beat window just opened: the crosshair flashes gold and swells for its length.
func beat_cue(window: float) -> void:
	if _cross == null:
		return
	if _cross_tw:
		_cross_tw.kill()
	_cross.pivot_offset = _cross.size * 0.5
	_cross.modulate = Color(1.0, 0.85, 0.35)
	_cross.scale = Vector2.ONE * 1.8
	_cross_tw = create_tween().set_parallel(true)
	_cross_tw.tween_property(_cross, "scale", Vector2.ONE, maxf(window, 0.08)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_cross_tw.tween_property(_cross, "modulate", Color.WHITE, maxf(window, 0.08))


## A click off the beat: the crosshair ring flashes faintly red.
## d: real seconds from the click cue when you clicked (- early, + late).
## charge: a hatchet charge let go off the beat (the hint says "let go" instead of "click").
func beat_miss(d: float = 0.0, charge: bool = false) -> void:
	if _arcs:
		_arcs.miss(d)
	_timing_misses += 1
	if _timing_misses >= TIMING_HINT_MISSES:
		_timing_misses = 0
		_show_timing_hint(d, charge)


## Steady Hands let a mistimed click pass.
func beat_held() -> void:
	if Game.combo_timer:
		_style_panel.saved()
	elif _arcs:
		_arcs.held()


## Steady Hands took a hit: the combo on the score panel drops to what is left of it (MeleeCombo._halve).
func combo_halved(count: int, mult: float) -> void:
	_str_hits = count
	_str_mult = mult


## The combo was lost at `n` (MeleeCombo._watch_alive): the lit circle shatters, and from OVER_SOUND_FROM on a note falls.
const OVER_SOUND_FROM := 3
func combo_over(n: int) -> void:
	if Game.combo_timer:
		_style_panel.lost()
	elif _arcs:
		_arcs.combo_over(n)
	if n >= OVER_SOUND_FROM:
		Sfx.play("combo_over")


## A timed click (or a move on the beat) continued the string: the run of misses is over.
func beat_ok() -> void:
	_timing_misses = 0
	if _timing_hint_t > 0.0:
		_timing_hint_t = minf(_timing_hint_t, TIMING_HINT_FADE)    # got it: fade the hint out now


## Timing hint (Drayton, Dec 16 2026, from the new player critique): TIMING_HINT_MISSES mistimed
## clicks in a row show one line under the reticle saying how to time it, and whether the
## clicks came early or late. It shows again only after another run of misses.
const TIMING_HINT_MISSES := 3
const TIMING_HINT_TIME := 3.5      # s on screen, fading over the last TIMING_HINT_FADE
const TIMING_HINT_FADE := 0.6
const C_TIMING_HINT := Color(1.0, 0.93, 0.78)
var _timing_misses := 0
var _timing_hint_t := 0.0
var _timing_hint: Label

func _show_timing_hint(d: float, charge: bool) -> void:
	if _timing_hint == null:
		return
	var when := "Too early" if d < 0.0 else "Too late"
	var how := "let go as the ring closes on the circle" if charge else "click as the ring meets the circle"
	_timing_hint.text = "%s: %s" % [when, how]
	_timing_hint.modulate.a = 1.0
	_timing_hint.visible = true
	_timing_hint_t = TIMING_HINT_TIME

func _tick_timing_hint(delta: float) -> void:
	if _timing_hint_t <= 0.0 or _timing_hint == null:
		return
	_timing_hint_t -= delta
	_timing_hint.modulate.a = clampf(_timing_hint_t / TIMING_HINT_FADE, 0.0, 1.0)
	if _timing_hint_t <= 0.0:
		_timing_hint.hide()


## The style rank panel: right side, below the minimap, with the string list under it.
func _build_style(root: Control) -> void:
	_style_box = Control.new()
	_style_box.custom_minimum_size = Vector2(200, 150)
	_place(_style_box, Vector2(1, 0.5), Vector2(-206, -26))
	root.add_child(_style_box)
	_style_panel = StylePanel.new()
	_style_panel.size = Vector2(200, 70)
	_style_box.add_child(_style_panel)
	_combo_list = ComboList.new()                    # the last string: bottom-right corner
	_combo_list.custom_minimum_size = Vector2(200, 80)
	_place(_combo_list, Vector2(1, 1), Vector2(-206, -80))
	root.add_child(_combo_list)
	_ignore_mouse(_combo_list)
	_ignore_mouse(_style_box)
	var kept: Dictionary = Game.take_kept("hud")       # a combo carried through the mirror
	if not kept.is_empty():
		_str_hits = kept.hits
		_str_mult = kept.mult
		_str_flawless = kept.flawless
		_str_score = kept.score
		_combo_list.keep(kept.rows)
	# "5 combo!", popped just above the reticle at a milestone
	_mile_pop = _label("", Game.FONT_BODY, C_MILE)
	_mile_pop.custom_minimum_size = Vector2(120, 0)
	_place(_mile_pop, Vector2(0.5, 0.5), Vector2(10, -4))
	_mile_pop.modulate.a = 0.0
	root.add_child(_mile_pop)
	_ignore_mouse(_mile_pop)
	# the per-hit popup just below and right of the reticle
	_combo_pop = _label("", Game.FONT_SMALL, C_STYLE_DIM)
	_combo_pop.custom_minimum_size = Vector2(120, 0)
	_place(_combo_pop, Vector2(0.5, 0.5), Vector2(10, 6))
	_combo_pop.modulate.a = 0.0
	root.add_child(_combo_pop)
	_ignore_mouse(_combo_pop)
	_primed_spell_label = _label("", Game.FONT_BODY, Color.WHITE)
	_place(_primed_spell_label, Vector2(0.5, 0.5), Vector2(14, -17))
	root.add_child(_primed_spell_label)
	_ignore_mouse(_primed_spell_label)
	_primed_spell_label.hide()
	# timing hint: centred under the reticle, below the hit text
	_timing_hint = _label("", Game.FONT_BODY, C_TIMING_HINT)
	_timing_hint.custom_minimum_size = Vector2(240, 0)
	_timing_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_timing_hint, Vector2(0.5, 0.5), Vector2(-120, 30))
	root.add_child(_timing_hint)
	_ignore_mouse(_timing_hint)
	_timing_hint.hide()


const C_COMBO_OVER := Color(0.5, 0.52, 0.6, 0.6)
func _update_style(delta: float) -> void:
	if _style_box == null:
		return
	if _melee == null or not is_instance_valid(_melee):
		var p := get_tree().get_first_node_in_group("Player")
		_melee = p.get("melee") if p else null
		if _melee == null:
			_style_box.visible = false
			return
	_style_box.visible = not _menu_open
	_combo_list.visible = not _menu_open
	var m := _melee
	var sp := _style_panel
	sp.hits = _str_hits                              # the last string's own numbers
	sp.mult = _str_mult
	sp.flawless = _str_flawless
	sp.score = _str_score
	sp.show_time(m, delta)
	sp.queue_redraw()
	# lit while the combo is alive, dark the moment it is over (Drayton, Dec 27 2026)
	var light := Color.WHITE if m.alive else C_COMBO_OVER
	sp.modulate = sp.modulate.lerp(light, minf(delta * 14.0, 1.0))
	_combo_list.modulate = sp.modulate


## What the panel and the list show, for the next floor (Game.next_floor).
func kept_combo() -> Dictionary:
	return {"hits": _str_hits, "mult": _str_mult, "flawless": _str_flawless, "score": _str_score, "rows": _combo_list.rows()}


## The first health lost on a floor: the opal chest is gone (the floor bar's gem loses its opal colour).
func opal_lost() -> void:
	show_pickup("Hit taken: opal chest lost", C_STYLE_DIM)


const COUNTER_NAMES := {"dash": "Dash dodge", "jump": "Jump dodge", "slide": "Slide dodge", "block": "Perfect block", "ward": "Ward"}
const C_COUNTER := Color(0.66, 1.0, 0.78)


## A dodge (or perfect block) just primed a counter: say so by the reticle right away, in the
## counter colour, before the counter strike lands and adds its rows to the string list.
func combo_counter(kind: String) -> void:
	if _combo_pop == null:
		return
	_combo_pop.text = "Perfect block  Counter!" if kind == "block" else String(COUNTER_NAMES.get(kind, "Dodge")) + "  Counter!"
	_combo_pop.add_theme_color_override("font_color", C_COUNTER)
	if _combo_pop_tw:
		_combo_pop_tw.kill()
	_combo_pop.modulate.a = 1.0
	_combo_pop.offset_top = 6.0
	_combo_pop.offset_bottom = 6.0
	_combo_pop_tw = create_tween().set_parallel(true)
	_combo_pop_tw.tween_property(_combo_pop, "modulate:a", 0.0, 0.4).set_delay(0.6)
	_combo_pop_tw.tween_property(_combo_pop, "offset_top", 2.0, 1.0)


## A strike hit nothing: the combo count starts over (the swings carry on). A quiet "Miss" pops
## where the hit text goes.
func combo_whiff() -> void:
	if _combo_pop == null:
		return
	_combo_pop.text = "Miss"
	_combo_pop.add_theme_color_override("font_color", Color(0.85, 0.45, 0.4))
	if _combo_pop_tw:
		_combo_pop_tw.kill()
	_combo_pop.modulate.a = 0.85
	_combo_pop.offset_top = 6.0
	_combo_pop.offset_bottom = 6.0
	_combo_pop_tw = create_tween().set_parallel(true)
	_combo_pop_tw.tween_property(_combo_pop, "modulate:a", 0.0, 0.4).set_delay(0.25)
	_combo_pop_tw.tween_property(_combo_pop, "offset_top", 2.0, 0.65)


## A new string started: clear the list.
## The string's total damage so far (MeleeCombo._add_score): the style panel counts up to it.
var _str_score := 0.0
func combo_score(total: float) -> void:
	_flush_string()
	_str_score = total


## A new string started (or a whiff restarted it). The last string's list and numbers stay up
## until the new one actually lands a hit (Drayton: one stray swing wiped them), so this only
## marks them to clear; the first combo_hit / combo_score of the new string clears them.
var _string_pending := false
func combo_string_start() -> void:
	_string_pending = true


func _flush_string() -> void:
	if not _string_pending:
		return
	_string_pending = false
	_str_score = 0.0
	_str_hits = 0
	_str_mult = 1.0
	_str_flawless = 0
	if _combo_list:
		_combo_list.clear_rows()


## A combo step hit: a quiet popup by the reticle ("Combo x2 + Dash"), and a row in the list.
## `counter`: what set up a counter step ("dash"/"jump"/"slide" dodge, "block"), else "".
## `mult`: the string's running multiplier (only climbs while the string lasts); `bonus`: this
## hit's one-off finisher / dodge counter bonus on top, shown apart as "+N%".
func combo_hit(count: int, move: String, tags: Array, finisher: bool, mult: float = 1.0, grade: int = 1, counter: String = "", bonus: float = 1.0) -> void:
	if _combo_list == null:
		return
	_flush_string()
	_str_hits = count
	_str_mult = mult
	if grade == 2:
		_str_flawless += 1
		if _arcs:
			_arcs.flawless_burst()                   # a gold diamond out from the crosshair
	var special := not tags.is_empty()
	# a counter reads as two links, the dodge or block that set it up, then the attack it fired; so does a grapple.
	# A move that dodged nothing isn't a link (MeleeCombo._earned): its strike is one opal row
	var moved: Array = tags.filter(func(t): return t in ["Dash", "Jump", "Slide", "Grapple", "Blink", "Ward"])
	if counter != "":
		# a counter: the dodge (or perfect block) that set it up, then the attack, both in the counter colour
		_combo_list.add_row(COUNTER_NAMES.get(counter, "Counter"), true, false, true, false, 1, true)
	elif "Grapple" in moved:
		_combo_list.add_row("Grapple", true, false, true)
	_combo_list.add_row(move + ("  Counter" if counter != "" else "") + ("  Charged" if "Charged" in tags else ""),
			special, finisher, false, false, grade, counter != "")
	var text := "Combo x%d" % count
	for t in tags:
		var tag := String(t)
		if tag == "Counter" and counter != "":
			tag = "Block counter" if counter == "block" else "Dodge counter"
		text += " + " + tag
	if finisher:
		text += "  Finisher"
	if bonus > 1.001:
		text += "  " + MeleeCombo.bonus_text(bonus)
	if grade != 1:
		text += "  " + String(MeleeCombo.GRADE_NAMES[grade])
		if grade == 2 and _melee and _melee.flawless_count > 1:
			text += " x%d" % _melee.flawless_count
	_combo_pop.text = text
	_combo_pop.add_theme_color_override("font_color", C_STYLE if finisher else (C_OPAL if special else C_STYLE_DIM))
	if _combo_pop_tw:
		_combo_pop_tw.kill()
	_combo_pop.modulate.a = 0.85
	_combo_pop.offset_top = 6.0
	_combo_pop.offset_bottom = 6.0
	_combo_pop_tw = create_tween().set_parallel(true)
	_combo_pop_tw.tween_property(_combo_pop, "modulate:a", 0.0, 0.5).set_delay(0.35)
	_combo_pop_tw.tween_property(_combo_pop, "offset_top", 2.0, 0.85)


## The hit just shown was worth more than it said (a killing blow with another move: KillBlows).
func combo_more(count: int) -> void:
	if _combo_list == null:
		return
	_combo_pop.text = _combo_pop.text.replace("Combo x%d" % _str_hits, "Combo x%d" % count)
	_str_hits = count


## The combo reached a milestone: "5 combo!" pops beside the reticle like the hit text (just above it, a size
## bigger, in pink) with a chime and a burst out of the crosshair, and joins the list. `nth`: how many this combo has reached.
const C_MILE := Color(1.0, 0.7, 0.86)
var _mile_pop: Label
var _mile_tw: Tween
func milestone(n: int, nth: int = 1) -> void:
	if _combo_list:
		_combo_list.add_row("%d combo" % n, true, false, false, true)
	if _mile_pop == null:
		return
	_mile_pop.text = "%d combo!" % n
	Sfx.play("perfect_block", -2.0, 1.25)
	if _mile_tw:
		_mile_tw.kill()
	_mile_pop.modulate.a = 1.0
	_mile_pop.offset_top = -4.0
	_mile_pop.offset_bottom = -4.0
	_mile_tw = create_tween().set_parallel(true)
	_mile_tw.tween_property(_mile_pop, "modulate:a", 0.0, 0.5).set_delay(0.6)
	_mile_tw.tween_property(_mile_pop, "offset_top", -8.0, 1.1)
	if _arcs:
		_arcs.milestone_burst(nth % 2 == 0)               # out from the centre (the edge flash read as a hit)


## A combo step started on the beat (streak > 0): the crosshair ring ripples out.
func beat_hit(streak: int, finisher: bool) -> void:
	if _arcs and streak > 0:
		_arcs.ripple(finisher)


func _ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)

# ---------------- skill tree (K) ----------------

## Over a chest's choice too, to plan by (Drayton, Dec 22 2026); it closes back to it.
func show_skills(says: String = "") -> void:
	Game.lock_skills()
	_chest_screen.put_aside()
	_skill_panel.open("Skill Tree", says, ("Back to the chest  (%s)" if _chest_screen.aside else "Close  (%s)")
			% Game.key_name("quit" if Game.pad.active else "skills"))      # (in a menu the D-pad selects)
	_open_menu(_skill_panel)

## What has been unlocked grows into the tree, or (`first`) all of it (Drayton, Dec 29 2026: "it could actually expand as unlocks happen").
func _show_growth(first: bool = false) -> void:
	var before = null if first else Game.tree_before()
	var ids: Array = Game.tree.nodes.keys() if first else Game.tree_growth()
	show_skills("Unlocked. Levels give points to spend." if first else "")
	_skill_panel.view.grow(ids, before)
	Sfx.play("skill_unlock")


## What this save has just opened, before anything else; then the level screen if there is one.
func _say_news(news: Array) -> void:
	_unlock_popup = UnlockPopup.new()
	add_child(_unlock_popup)
	_unlock_popup.visibility_changed.connect(_hide_hud)
	_unlock_popup.done.connect(func(see: bool):
		_close_pause()
		if "tree" in news:
			Game.tree_seen()
		if "pool" in news:
			_open_page(_opal_screen.open)
			return
		if Game.level_screen and Game.tree_open():
			show_level_screen("tree" in news)
		elif Game.level_screen:
			Game.level_screen = false
			_say_levels()
		elif see:
			_show_growth(true))
	_open_page(_unlock_popup.open.bind(news))


func _say_levels() -> void:
	if not Game.tree_rules:
		show_pickup("+%d max health · +%d%% damage" % [int(Game.FLOOR_HEALTH), roundi((Game.FLOOR_DAMAGE - 1.0) * 100.0)], Color(0.75, 0.95, 1.0))
		return
	var gained := Game.level - Game.mirror_from
	show_message("LEVEL %d" % Game.level)
	show_pickup("+%d max health · +%d%% damage" % [int(Game.LEVEL_HEALTH) * gained, roundi((pow(Game.LEVEL_DAMAGE, gained) - 1.0) * 100.0)], Color(0.75, 0.95, 1.0))


## The level-up screen (Drayton, Dec 14 2026): the new floor opens paused on the skill tree after
## the mirror, with what the levels gave; the only place skill points are spent.
func show_level_screen(first: bool = false) -> void:
	Game.level_screen = false
	Game.at_mirror = true
	Game.lock_skills()
	var gained := Game.level - Game.mirror_from
	var gain := "Spend your points"
	if gained > 0:
		var points := 0
		for lv in range(Game.mirror_from + 1, Game.level + 1):
			points += Game.points_at(lv)
		gain = "+%d max health · +%d%% damage · +%d points" % [int(Game.LEVEL_HEALTH) * gained,
				roundi((pow(Game.LEVEL_DAMAGE, gained) - 1.0) * 100.0), points]
	_skill_panel.open(("Level %d" % Game.level) if gained > 0 else "The Mirror", gain, "Continue")
	_open_menu(_skill_panel)
	if first:
		_skill_panel.view.grow(Game.tree.nodes.keys())
	if gained > 0:
		Sfx.play("skill_unlock")

## The inventory; from the skill tree it opens on top of it (Drayton, Dec 21 2026), and from a chest's choice
## it closes back to that (Drayton, Dec 22 2026).
func _open_inventory() -> void:
	_menu_open = true
	_skill_panel.set_process_input(false)            # (its own wheel scrolling)
	_chest_screen.put_aside()
	_inventory.open(_skill_panel.visible or _chest_screen.aside)

## The button, the skills key, Esc or B: only once every point that can be spent is.
func _leave_skills() -> void:
	if Game.must_spend():
		_skill_panel.nudge()
		return
	_close_skills()

func _close_skills() -> void:
	Game.at_mirror = false
	Game.lock_skills()
	_skill_panel.visible = false
	if _chest_screen.aside:                          # (still paused, and still to be chosen)
		_chest_screen.bring_back()
		return
	_menu_open = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _on_skill_picked(id: String) -> void:
	var view := _skill_panel.view
	if Game.has_skill(id):
		if view.lighting(id):                            # (the path is still on its way there)
			return
		var gone := Game.undo_skill(id)
		if not gone.is_empty():
			view.put_out(gone)
			Sfx.play("skill_undo")
	else:
		var path := Game.skill_buy(id)
		if Game.take_skill(id) == "":
			view.light_up(path)
		elif Game.can_spend() and Game.skill_points <= 0:
			_skill_panel.nudge()
	_skill_panel.refresh()


## The full-screen menus in the title screen's style: the end of a run, pause (with Settings) and the merchant.
func _build_menus() -> void:
	_death_panel = EndScreen.new()
	add_child(_death_panel)
	_death_panel.list.add("Return to the Hub", Game.go_hub)
	_death_panel.again = _death_panel.list.add("Try Again  (%s)" % Game.key_name("restart"), Game.restart_run)
	if not Game.hub and not Game.sandbox and not Game.all_open():
		_death_panel.pool = _death_panel.list.add("Opal Pool", func(): _opal_screen.open())
	_death_panel.see_run = _death_panel.list.add("See This Run", func(): _run_log.open())
	if not Game.practice.is_empty():
		_death_panel.list.add("Choose Another Fight", show_practice)
		_death_panel.list.add("Lessons", show_lessons)
	_death_panel.list.add("Quit", func(): get_tree().quit())

	_pause_panel = PauseScreen.new()
	add_child(_pause_panel)
	_settings = SettingsPanel.new()
	add_child(_settings)
	_pause_panel.list.add("Resume", _close_pause)
	if not Game.practice.is_empty():
		if Game.practice.foe != "":
			_pause_panel.list.add("Restart Fight", Game.restart_run)
		_pause_panel.list.add("Lessons", show_lessons)
		_pause_panel.list.add("Choose a Fight", show_practice)
		if Game.island:
			_pause_panel.list.add("Return to the Arena", Game.practice_leave)
	elif not Game.hub:
		_pause_panel.list.add("Restart Run", Game.restart_run)
	var settings_btn := _pause_panel.list.add("Settings", _settings.open)
	if Game.hub:
		_pause_panel.list.add("Change Save", func():
			Game.close_slot()
			Game.to_menu())
		_pause_panel.add_dev_row()
	else:
		_pause_panel.list.add("Return to the Hub", Game.go_hub)
	_pause_panel.list.add("Quit", func(): get_tree().quit())
	_settings.visibility_changed.connect(func():            # Settings takes the pause menu's place
		if _settings.visible:
			_pause_panel.visible = false)
	_settings.closed.connect(func():
		_pause_panel.open(true)
		settings_btn.grab_focus())

	_shop_panel = ShopScreen.new()
	add_child(_shop_panel)
	_shop_panel.left.connect(_close_shop)
	_bench_panel = WorkbenchScreen.new()
	add_child(_bench_panel)
	_bench_panel.left.connect(_close_shop)
	for menu in [_death_panel, _pause_panel, _settings, _shop_panel, _bench_panel]:
		menu.visibility_changed.connect(_hide_hud)


## From the title screen into the hub: everything you see while playing comes up softly.
func fade_in(secs: float, after: float) -> void:
	for c: Control in [_hud_root, _world_text]:
		c.modulate.a = 0.0
		create_tween().tween_property(c, "modulate:a", 1.0, secs).set_delay(after)


## The health bar, minimap and floating text make way for a full-screen menu.
func _hide_hud() -> void:
	var up := _death_panel.visible or _pause_panel.visible or _settings.visible or _shop_panel.visible or _bench_panel.visible or _opal_screen != null and _opal_screen.visible \
			or _unlock_popup != null and _unlock_popup.visible or _inventory != null and _inventory.visible \
			or _chest_screen != null and (_chest_screen.visible or _chest_screen.aside)
	_hud_root.visible = not up
	_world_text.visible = not up
