extends CanvasLayer
## In-game HUD + its menus (skill tree, shop, death, pause).
## Built in code so it scales cleanly at the game's 320x240 resolution.

const ICON_HEART := preload("res://assets/ui/heart.png")
const ICON_SHARD := preload("res://assets/ui/shard_icon.png")
const ICON_COIN := preload("res://assets/ui/coin_icon.png")
const ICON_XP := preload("res://assets/ui/xp_icon.png")
const ICON_CROSS := preload("res://assets/ui/crosshair.png")
const ICON_POTION := preload("res://assets/sprites/potion.png")

const C_TEXT := Color(0.93, 0.9, 0.84)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_ACCENT := Color(0.55, 0.9, 0.95)
const C_GOLD := Color(1.0, 0.85, 0.4)
const C_PANEL := Color(0.06, 0.05, 0.09, 0.92)
const C_HP := Color(0.82, 0.22, 0.24)
const C_HP_BACK := Color(0.2, 0.08, 0.1)

var _hp_bar: ProgressBar
var _blood_bar: ProgressBar      # blood shield (legendary Blood Ward / Vein Runner)
var _hp_label: Label
var _shard_label: Label
var _floor_bar: FloorBar
var _boss_bar: BossBar
var _message: Label
var _vignette: ColorRect
var _low_hp: ColorRect            # red glow at the screen edges when you're low
var _low_mat: ShaderMaterial
var _hp_frac := 1.0
var _xp_fill: StyleBoxFlat
var _skill_hint: Label            # "Skill point ready" over the XP bar while you have points
var _pulse_t := 0.0
const LOW_HP := 0.35              # the edge glow starts below this much health
const C_XP := Color(0.55, 0.85, 1.0)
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
var _death_panel: Control
var _death_stats: Label
var _death_title: Label
var _minimap: Minimap
var _pause_panel: Control
var _settings: SettingsPanel
var _shop_panel: Control
var _shop_box: VBoxContainer
var _shop_info: RichTextLabel
var _shop_shards: Label          # "You have N coins"
var _coin_label: Label
var _cross: TextureRect          # the crosshair (flashes on the combo beat)
var _cross_tw: Tween
var _prompt: Label             # "E  Trade" etc. when you're next to something
var _level_label: Label
var _xp_bar: ProgressBar
var _skill_panel: Control
var _skill_tree: SkillTreeView
var _skill_title: Label          # "Skill Tree", or "Level N" on the level-up screen after the mirror
var _skill_gain: Label           # the level-up screen: what the levels gave
var _skill_close: Button         # "Close (K)", or "Continue" on the level-up screen
var _skill_info: Label
var _skill_card: RichTextLabel
var _skill_learned: RichTextLabel
var _skill_hover := ""
var _shop_leave := "Descend  >"   # what the shop's last button says / does
var _shop_on_close: Callable
var _guard_bar: ProgressBar
const STAMINA_BAR := preload("res://scripts/UI/stamina_bar.gd")
var _stamina: Control           # (old top-left meter: hidden, the arcs show stamina now)
const CROSSHAIR_ARCS := preload("res://scripts/UI/crosshair_arcs.gd")
var _arcs: Control                # stamina + off-hand arcs around the crosshair
var _spell_label: Label
var _primed_spell_label: Label
var _guard_fill: StyleBoxFlat
var _flask_label: Label
var _flask_icon: TextureRect
var _flask_icon_type := "-"
var _log: VBoxContainer
var _inventory: InventoryUI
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
var _str_moves := 0
var _str_mult := 1.0
var _str_flawless := 0
var _last_double := false         # the last Encore loop was a Full Circle
var _circle_pop: Label
var _circle_tw: Tween
var _str_encores := 0


## Pulses: the low-health edge glow, and the XP bar while a skill point waits.
func _process(delta: float) -> void:
	_pulse_t += delta
	_update_style(delta)
	_tick_primed_spell(delta)
	_tick_timing_hint(delta)
	if _low_mat:
		var low := clampf((LOW_HP - _hp_frac) / LOW_HP, 0.0, 1.0) if _hp_frac > 0.0 else 0.0
		var beat := 0.5 + 0.5 * sin(_pulse_t * lerpf(3.0, 7.0, low))      # faster the lower you are
		_low_mat.set_shader_parameter("strength", (0.35 + 0.45 * low + 0.2 * beat * low) if low > 0.0 else 0.0)
	if _xp_fill and _skill_hint:
		# banked levels wait for the mirror (the sandbox and dev runs can spend points any time)
		var pend := Game.pending_levels()
		var spend_now := Game.can_spend() and not Game.at_mirror and Game.skill_points > 0
		_skill_hint.visible = pend > 0 or spend_now
		if _skill_hint.visible:
			var k := 0.5 + 0.5 * sin(_pulse_t * 5.0)
			_xp_fill.bg_color = C_XP.lerp(Color(1.0, 0.85, 0.4), k)
			_level_label.add_theme_color_override("font_color", C_ACCENT.lerp(Color(1.0, 0.85, 0.4), k))
			if pend > 0:
				_skill_hint.text = "+%d level%s at the mirror" % [pend, "s" if pend > 1 else ""]
			else:
				_skill_hint.text = "Skill point%s ready  -  %s" % ["s" if Game.skill_points > 1 else "", Game.key_name("skills")]
			_skill_hint.modulate.a = 0.6 + 0.4 * k
		else:
			_xp_fill.bg_color = C_XP
			_level_label.add_theme_color_override("font_color", C_ACCENT)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	# crisp in-world text (damage numbers, nameplates) is drawn here, under everything else
	var world_text := Control.new()
	world_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	world_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_text.add_to_group("WorldTextLayer")
	add_child(world_text)
	_build_hud()
	_death_panel = _build_death_panel()
	_pause_panel = _build_pause_panel()
	_shop_panel = _build_shop_panel()
	_skill_panel = _build_skill_panel()
	_inventory = InventoryUI.new()
	add_child(_inventory)
	_inventory.closed.connect(func(): _menu_open = false)
	if Game.sandbox or Game.dev_run:                 # developer runs (main menu dev tool, any floor) get the F1 menu too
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
	if Game.level_screen:
		show_level_screen.call_deferred()


func _input(event: InputEvent) -> void:
	# merchant: the wheel scrolls the item description from anywhere in the shop,
	# so you can keep hovering the item you're reading about
	if _shop_panel and _shop_panel.visible and not (_settings and _settings.visible):
		if ScrollText.wheel(_shop_info, event):
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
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
		if _skill_panel.visible:
			_close_skills()
		elif not _menu_open:
			show_skills()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("inventory"):
		if _inventory.visible:
			_inventory.close()
		elif not _menu_open:
			_menu_open = true
			_inventory.open()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("quit"):
		if _skill_panel.visible:
			_close_skills()
		elif _shop_panel.visible:
			_close_shop()
		elif _inventory.visible:
			_inventory.close()
		elif _sandbox_ui and _sandbox_ui.visible:
			_sandbox_ui.close()
		elif _settings and _settings.visible:
			_settings.close()
		elif _pause_panel.visible:
			_close_pause()
		elif not _menu_open:
			_open_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart") and _death_panel.visible:
		Game.restart_run()


# ---------------- public API (called by dungeon.gd) ----------------

func set_health(current: float, maximum: float) -> void:
	_hp_frac = current / maxf(maximum, 1.0)
	_hp_bar.max_value = maximum
	_hp_bar.value = current
	_hp_label.text = "%d/%d" % [ceili(current), ceili(maximum)]

## The blood shield: `cur` of `cap` (0 hides the bar).
func set_blood(cur: float, cap: float) -> void:
	if _blood_bar == null:
		return
	_blood_bar.visible = cur > 0.05
	_blood_bar.max_value = maxf(cap, 1.0)
	_blood_bar.value = cur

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


## Selected regular spell under the charge bar.
func set_spell(text: String, col: Color) -> void:
	if _spell_label == null:
		return
	_spell_label.text = text
	_spell_label.add_theme_color_override("font_color", col)

func set_floor(n: int) -> void:
	_floor_bar.floor_text = "F%d" % n
	_floor_bar.refresh()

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


func set_sandbox() -> void:
	_floor_bar.sandbox = true
	_floor_bar.refresh()

## `left`: enemies still alive on the floor; the mirror wakes once they're all slain (`cleared`).
## A floor boss has started fighting (EnemyChase.enter): its bar comes up at the top.
func show_boss(e: Enemy) -> void:
	if _boss_bar:
		_boss_bar.show_boss(e)


## `pit`: a boss floor's pit, "sealed" (left leaves the boss out) or "open".
func set_mirror(left: int, cleared: bool = false, pit: String = "") -> void:
	_floor_bar.pit = pit
	_floor_bar.left = left
	_floor_bar.cleared = cleared
	_floor_bar.refresh()

## The full-clear clock in the top bar (time vs par, plus the par track). `tier` set =
## cleared: the time is final.
func set_clear_timer(t: float, par: float, silver_mult: float, tier: String = "", bonus: float = 0.0) -> void:
	if not _floor_bar:
		return
	_floor_bar.t = t
	_floor_bar.par = par
	_floor_bar.silver = silver_mult
	_floor_bar.tier = tier
	_floor_bar.bonus = bonus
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
	var l := _label(text, 8, color)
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

## A short note above the reticle (the opal chest's reward): first line as an opal title, the
## rest as plain lines under it.
var _unlock_title: Label
var _unlock_body: Label
var _unlock_tw: Tween
## The big message sits above the reticle, where the opal chest's reward note goes; while that
## note is up (they can come together: the floor chest also levels you up), it moves below.
func _place_message() -> void:
	var low := _unlock_title != null and _unlock_title.modulate.a > 0.05
	_message.offset_top = 40.0 if low else -60.0
	_message.offset_bottom = _message.offset_top + 30.0


func show_unlock(text: String) -> void:
	var lines := text.split("\n")
	_unlock_title.text = lines[0]
	# Encore keeps its own pink everywhere (string list, popups); the strikes are opal (movement)
	_unlock_title.add_theme_color_override("font_color", C_ENCORE if lines[0].begins_with("Encore") else C_OPAL)
	_unlock_body.text = "\n".join(lines.slice(1))
	if _unlock_tw:
		_unlock_tw.kill()
	_unlock_title.modulate.a = 1.0
	_unlock_body.modulate.a = 1.0
	_unlock_tw = create_tween().set_parallel(true)
	_unlock_tw.tween_property(_unlock_title, "modulate:a", 0.0, 1.0).set_delay(4.0)
	_unlock_tw.tween_property(_unlock_body, "modulate:a", 0.0, 1.0).set_delay(4.0)
	_place_message()                                 # a message already up moves out of the way
	Sfx.play("skill_unlock")


func show_message(text: String) -> void:
	_message.text = text
	_place_message()
	_message.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(_message, "modulate:a", 0.0, 0.6)

## The run's end: through the last floor's mirror.
func show_victory() -> void:
	_death_title.text = "The Mirror Is Behind You"
	_death_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_death_stats.text = "Run complete: all %d floors\nLevel %d    Kills: %d    Coins: %d" % [
		Game.floor_num, Game.level, Game.kills, Game.coins]
	_open_menu(_death_panel)


func show_death() -> void:
	var p := get_tree().get_first_node_in_group("Player")
	var killer: String = p.health_component.last_hit_by if p and p.get("health_component") else ""
	_death_stats.text = ("Killed by: %s\n\n" % killer if killer != "" else "") + "Reached floor %d\nLevel %d    Kills: %d    Coins: %d\n\nBest: floor %d, level %d" % [
		Game.floor_num, Game.level, Game.kills, Game.coins, Game.best_floor, Game.best_level]
	_open_menu(_death_panel)


# ---------------- internals ----------------

# ---------------- merchant (a stall on some floors; coins) ----------------

## Open a merchant's wares. `offers` stays with the merchant, so bought items stay gone.
## `on_close` runs when you walk away (Leave / Esc).
func show_shop(offers: Array, on_close: Callable = Callable()) -> void:
	_shop_on_close = on_close
	_shop_leave = "Leave"
	_fill_shop(offers)
	_open_menu(_shop_panel)

func _close_shop() -> void:
	_shop_panel.visible = false
	_menu_open = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	var cb := _shop_on_close
	_shop_on_close = Callable()
	if cb.is_valid():
		cb.call()

func _fill_shop(offers: Array) -> void:
	for c in _shop_box.get_children():
		_shop_box.remove_child(c)
		c.queue_free()
	_shop_shards.text = "You have %d coins" % Game.coins
	for offer in offers:
		var b := _button("%s   %d" % [offer.label, offer.price])
		if offer.type == "part":
			b.add_theme_color_override("font_color", ItemDB.rarity_color(offer.item))
		b.disabled = Game.coins < offer.price
		b.mouse_entered.connect(_shop_hover.bind(offer))
		b.focus_entered.connect(_shop_hover.bind(offer))
		b.pressed.connect(_shop_buy.bind(offer, offers))
		_shop_box.add_child(b)
	var go := _button(_shop_leave)
	go.pressed.connect(_close_shop)
	_shop_box.add_child(go)

## Step through the mirror: on to the next floor.
func descend() -> void:
	_menu_open = false
	Game.next_floor()

func _shop_hover(offer: Dictionary) -> void:
	match offer.type:
		"part": ScrollText.set_text(_shop_info, ItemDB.tooltip_bb(offer.item, Game.equipped, Game.boons, true))
		"potion": ScrollText.set_text(_shop_info, "+1 dose for your flask (Q raises it, click drinks).\nFlask: %d / %d" % [Game.potions, Game.max_potions()])
		"reforge": ScrollText.set_text(_shop_info, "Rerolls the random bonuses on\nyour equipped head, shaft and gem.")

func _shop_buy(offer: Dictionary, offers: Array) -> void:
	var err := Game.buy(offer)
	if err != "":
		_shop_info.text = err
		return
	if offer.type == "part":
		offers.erase(offer)
		_shop_info.text = "Bought! It's in your bag (Tab)."
	_fill_shop(offers)

func _open_menu(panel: Control) -> void:
	_menu_open = true
	panel.visible = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _open_pause() -> void:
	_open_menu(_pause_panel)

func _close_pause() -> void:
	_pause_panel.visible = false
	_menu_open = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _on_coins(n: int) -> void:
	_coin_label.text = str(n)

func _on_xp(x: int, need: int, lv: int) -> void:
	_xp_bar.max_value = need
	_xp_bar.value = mini(x, need)                    # banked past a level: full until the mirror
	_level_label.text = "Lv %d" % lv

func _on_level_up(lv: int) -> void:
	show_message("LEVEL %d" % lv)
	show_pickup("Level up! +%d max health, +2%% damage, +1 skill point (%s)" % [int(Game.LEVEL_HEALTH), Game.key_name("skills")], Color(0.75, 0.95, 1.0))   # sandbox and dev buttons only

func _on_potions(n: int) -> void:
	# the icon is your equipped flask (its inventory icon; rusty if Rusted)
	var fl = Game.equipped.get("flask")
	var ty: String = (fl.type + ("_r" if fl.get("rusted", false) else "")) if fl != null else ""
	if fl != null and n <= 0:
		ty += "_empty"
	if ty != _flask_icon_type and _flask_icon:
		_flask_icon_type = ty
		_flask_icon.texture = load(ItemDB.icon_path(fl).replace(".png", "_empty.png") if n <= 0 else ItemDB.icon_path(fl)) if fl != null else ICON_POTION
		_flask_icon.modulate = ItemDB.RUST_TINT if fl != null and fl.get("rusted", false) else (Color(1, 1, 1, 0.35) if fl == null else Color.WHITE)
	_flask_label.text = "%d/%d  %s" % [n, Game.max_potions(), Game.key_name("drink")]


# ---------------- construction ----------------

func _label(text: String, size: int, color: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	# sizes are given for the old 240p layout; bump them for readability at 270p
	l.add_theme_font_size_override("font_size", Game.font_px(size + (2 if size <= 10 else 4)))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l

func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", Game.font_px(12))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.14, 0.12, 0.2)
	normal.border_color = Color(0.3, 0.28, 0.4)
	normal.set_border_width_all(1)
	normal.set_content_margin_all(4)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.2, 0.3, 0.36)
	hover.border_color = C_ACCENT
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	return b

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

	# health (top-left)
	var hp_row := HBoxContainer.new()
	_place(hp_row, Vector2(0, 0), Vector2(6, 6))
	hp_row.add_theme_constant_override("separation", 3)
	root.add_child(hp_row)
	hp_row.add_child(_icon(ICON_HEART))
	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(90, 10)
	_hp_bar.show_percentage = false
	_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = C_HP
	var back := StyleBoxFlat.new()
	back.bg_color = C_HP_BACK
	back.border_color = Color(0, 0, 0)
	back.set_border_width_all(1)
	_hp_bar.add_theme_stylebox_override("fill", fill)
	_hp_bar.add_theme_stylebox_override("background", back)
	hp_row.add_child(_hp_bar)
	_hp_label = _label("100/100", 8)
	hp_row.add_child(_hp_label)

	# blood shield (thin crimson bar over the health bar; Blood Ward / Vein Runner)
	_blood_bar = ProgressBar.new()
	_blood_bar.show_percentage = false
	_blood_bar.custom_minimum_size = Vector2(90, 2)
	_blood_bar.size = Vector2(90, 2)
	_place(_blood_bar, Vector2(0, 0), Vector2(19, 4))
	var bfill := StyleBoxFlat.new()
	bfill.bg_color = Color(0.95, 0.2, 0.32)
	var bback := StyleBoxFlat.new()
	bback.bg_color = Color(0.15, 0.03, 0.06)
	_blood_bar.add_theme_stylebox_override("fill", bfill)
	_blood_bar.add_theme_stylebox_override("background", bback)
	_blood_bar.visible = false
	root.add_child(_blood_bar)

	# guard (thin bar under the health bar, shield only)
	_guard_bar = ProgressBar.new()
	_guard_bar.show_percentage = false
	_guard_bar.custom_minimum_size = Vector2(90, 3)
	_guard_bar.size = Vector2(90, 3)
	_place(_guard_bar, Vector2(0, 0), Vector2(19, 18))
	_guard_fill = StyleBoxFlat.new()
	_guard_fill.bg_color = Color(0.62, 0.78, 0.95)
	var gback := StyleBoxFlat.new()
	gback.bg_color = Color(0.08, 0.08, 0.12)
	_guard_bar.add_theme_stylebox_override("fill", _guard_fill)
	_guard_bar.add_theme_stylebox_override("background", gback)
	_guard_bar.visible = false
	root.add_child(_guard_bar)
	_guard_bar.visible = false      # shown by the crosshair arcs now
	# stamina pips just under the health bar (and the guard bar, when there is one)
	_stamina = STAMINA_BAR.new()
	_place(_stamina, Vector2(0, 0), Vector2(19, 23))
	root.add_child(_stamina)
	_stamina.visible = false      # shown by the crosshair arcs now
	_spell_label = _label("", 8, Color.WHITE)
	_place(_spell_label, Vector2(0, 0), Vector2(6, 44))     # below the flask row (24-40; the top bar has the middle)
	root.add_child(_spell_label)

	# flask (under health)
	var flask := HBoxContainer.new()
	_place(flask, Vector2(0, 0), Vector2(6, 24))
	flask.add_theme_constant_override("separation", 2)
	root.add_child(flask)
	_flask_icon = _icon(ICON_POTION)
	flask.add_child(_flask_icon)
	_flask_label = _label("x1", 8)
	flask.add_child(_flask_label)

	# pickup log (bottom-left)
	_log = VBoxContainer.new()
	_place(_log, Vector2(0, 1), Vector2(6, -76))
	_log.add_theme_constant_override("separation", 0)
	root.add_child(_log)

	# coins (top-right)
	var sh_row := HBoxContainer.new()
	_place(sh_row, Vector2(1, 0), Vector2(-52, 6))
	sh_row.add_theme_constant_override("separation", 3)
	root.add_child(sh_row)
	var coin_icon := _icon(ICON_COIN)
	coin_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh_row.add_child(coin_icon)
	_coin_label = _label("0", 10, Color(1.0, 0.85, 0.35))
	_coin_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh_row.add_child(_coin_label)

	# interaction prompt (just under the crosshair)
	_prompt = _label("", 10, C_TEXT)
	_prompt.custom_minimum_size = Vector2(240, 0)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_prompt, Vector2(0.5, 0.5), Vector2(-120, 18))
	root.add_child(_prompt)

	# level + XP (bottom centre: shards you pick up fill it)
	var xp_row := HBoxContainer.new()
	_place(xp_row, Vector2(0.5, 1), Vector2(-74, -18))
	xp_row.add_theme_constant_override("separation", 4)
	root.add_child(xp_row)
	var xi := _icon(ICON_XP)
	xi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_row.add_child(xi)
	_level_label = _label("Lv 1", 8, C_ACCENT)
	_level_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_row.add_child(_level_label)
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(110, 4)
	_xp_bar.show_percentage = false
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var xfill := StyleBoxFlat.new()
	xfill.bg_color = C_XP
	_xp_fill = xfill
	var xback := StyleBoxFlat.new()
	xback.bg_color = Color(0.08, 0.08, 0.14, 0.85)
	xback.border_color = Color(0, 0, 0)
	xback.set_border_width_all(1)
	_xp_bar.add_theme_stylebox_override("fill", xfill)
	_xp_bar.add_theme_stylebox_override("background", xback)
	xp_row.add_child(_xp_bar)
	_skill_hint = _label("", 8, Color(1.0, 0.85, 0.4))
	_skill_hint.custom_minimum_size = Vector2(240, 0)
	_skill_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_skill_hint, Vector2(0.5, 1), Vector2(-120, -30))
	_skill_hint.visible = false
	root.add_child(_skill_hint)

	# floor | mirror | clear time vs par, with the par track (top-centre)
	_floor_bar = FloorBar.new()
	_floor_bar.beside = _hp_label
	root.add_child(_floor_bar)
	_floor_bar.refresh.call_deferred()
	# a floor boss's name, health and shell plates, under it once the boss fights
	_boss_bar = BossBar.new()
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
	_unlock_title = _label("", 18, C_OPAL)
	_unlock_title.custom_minimum_size = Vector2(300, 0)
	_unlock_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_unlock_title, Vector2(0.5, 0.5), Vector2(-150, -82))
	_unlock_title.modulate.a = 0.0
	root.add_child(_unlock_title)
	_ignore_mouse(_unlock_title)
	_unlock_body = _label("", 8, C_TEXT)
	_unlock_body.custom_minimum_size = Vector2(300, 0)
	_unlock_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_unlock_body, Vector2(0.5, 0.5), Vector2(-150, -58))
	_unlock_body.modulate.a = 0.0
	root.add_child(_unlock_body)
	_ignore_mouse(_unlock_body)
	_message = _label("", 18, C_TEXT)
	_message.custom_minimum_size = Vector2(300, 30)
	_place(_message, Vector2(0.5, 0.5), Vector2(-150, -60))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.modulate.a = 0.0
	root.add_child(_message)
	_build_style(root)
	# minimap (top-right, under the shards); M toggles the full map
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
	_place(_style_box, Vector2(1, 0.5), Vector2(-206, -22))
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
	# "ENCORE xN", popped just above the reticle when a loop begins
	_encore_pop = _label("", 8, C_ENCORE)
	_encore_pop.custom_minimum_size = Vector2(120, 0)
	_place(_encore_pop, Vector2(0.5, 0.5), Vector2(10, -4))
	_encore_pop.modulate.a = 0.0
	root.add_child(_encore_pop)
	_ignore_mouse(_encore_pop)
	# "Full Circle!": under the reticle, big, punched in (an Encore loop that used all three moves)
	_circle_pop = _label("Full Circle!", 14, C_ENCORE)
	_circle_pop.custom_minimum_size = Vector2(160, 0)
	_circle_pop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_circle_pop, Vector2(0.5, 0.5), Vector2(-80, 16))
	_circle_pop.pivot_offset = Vector2(80, 8)
	_circle_pop.modulate.a = 0.0
	root.add_child(_circle_pop)
	_ignore_mouse(_circle_pop)
	# the per-hit popup just below and right of the reticle
	_combo_pop = _label("", 6, C_STYLE_DIM)
	_combo_pop.custom_minimum_size = Vector2(120, 0)
	_place(_combo_pop, Vector2(0.5, 0.5), Vector2(10, 6))
	_combo_pop.modulate.a = 0.0
	root.add_child(_combo_pop)
	_ignore_mouse(_combo_pop)
	_primed_spell_label = _label("", 8, Color.WHITE)
	_place(_primed_spell_label, Vector2(0.5, 0.5), Vector2(14, -17))
	root.add_child(_primed_spell_label)
	_ignore_mouse(_primed_spell_label)
	_primed_spell_label.hide()
	# timing hint: centred under the reticle, below the hit text
	_timing_hint = _label("", 8, C_TIMING_HINT)
	_timing_hint.custom_minimum_size = Vector2(240, 0)
	_timing_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_timing_hint, Vector2(0.5, 0.5), Vector2(-120, 30))
	root.add_child(_timing_hint)
	_ignore_mouse(_timing_hint)
	_timing_hint.hide()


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
	sp.hits = _str_hits                              # the last string's own numbers: moving after it
	sp.moves = _str_moves                            # (which clears the combo's live list) mustn't change them
	sp.mult = _str_mult
	sp.flawless = _str_flawless
	sp.encores = _str_encores
	sp.score = _str_score
	sp.show_opal = not Game.sandbox                  # (the sandbox has no clear chest)
	sp.opal = Game.opal_on()
	sp.queue_redraw()


## The first health lost on a floor: the opal chest is gone (its diamond goes dark).
func opal_lost() -> void:
	show_pickup("Hit taken: no opal chest this floor", C_STYLE_DIM)


const COUNTER_NAMES := {"dash": "Dash dodge", "jump": "Jump dodge", "slide": "Slide dodge", "block": "Perfect block"}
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
	_str_moves = 0
	_str_mult = 1.0
	_str_flawless = 0
	_str_encores = 0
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
	# a special reads as two links: the movement that set it up, then the attack it fired
	if "Encore" in tags:                             # (the count comes from encore(): a double adds two)
		_combo_list.add_row(("Encore x%d  Full Circle" if _last_double else "Encore x%d") % _str_encores, true, false, false, true)
	var moved: Array = tags.filter(func(t): return t in ["Dash", "Jump", "Slide", "Grapple", "Blink", "Ward"])
	if counter != "":
		# a counter: the dodge (or perfect block) that set it up, then the attack, both in the counter colour
		_str_moves += 1
		_combo_list.add_row(COUNTER_NAMES.get(counter, "Counter"), true, false, true, false, 1, true)
	elif not moved.is_empty():
		_str_moves += 1
		_combo_list.add_row(moved[0], true, false, true)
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


## An Encore loop began: "Encore xN" pops beside the reticle like the hit text (just above it,
## a size bigger, Encore's colour), the crosshair ripples pink and the screen edges flash it.
const C_ENCORE := Color(1.0, 0.7, 0.86)
var _encore_pop: Label
var _encore_tw: Tween
func encore(n: int, double: bool = false) -> void:
	_str_encores = n
	_last_double = double
	if _encore_pop == null:
		return
	_encore_pop.text = "Encore x%d" % n
	if double and _circle_pop:                     # Full Circle: punched in under the reticle
		if _circle_tw:
			_circle_tw.kill()
		_circle_pop.modulate.a = 1.0
		_circle_pop.scale = Vector2.ONE * 1.6
		_circle_tw = create_tween().set_parallel(true)
		_circle_tw.tween_property(_circle_pop, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_circle_tw.tween_property(_circle_pop, "modulate:a", 0.0, 0.5).set_delay(0.9)
		Sfx.play("perfect_block", -2.0, 1.25)
	if _encore_tw:
		_encore_tw.kill()
	_encore_pop.modulate.a = 1.0
	_encore_pop.offset_top = -4.0
	_encore_pop.offset_bottom = -4.0
	_encore_tw = create_tween().set_parallel(true)
	_encore_tw.tween_property(_encore_pop, "modulate:a", 0.0, 0.5).set_delay(0.6)
	_encore_tw.tween_property(_encore_pop, "offset_top", -8.0, 1.1)
	if _arcs:
		_arcs.encore_burst(double)                 # out from the centre (the edge flash read as a hit)


## A combo step started on the beat (streak > 0): the crosshair ring ripples out.
func beat_hit(streak: int, finisher: bool) -> void:
	if _arcs and streak > 0:
		_arcs.ripple(finisher)


func _ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)

func _panel(title: String, title_color: Color) -> Array:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0, 0, 0, 0.55)
	bg.visible = false
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL
	sb.border_color = Color(0.35, 0.3, 0.45)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	var t := _label(title, 16, title_color)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	return [bg, box, t]

func _build_shop_panel() -> Control:
	var p := _panel("Mirror Merchant", Color(1.0, 0.85, 0.4))
	var box: VBoxContainer = p[1]
	_shop_shards = _label("", 8, C_ACCENT)
	_shop_shards.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_shop_shards)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_shop_box = VBoxContainer.new()
	_shop_box.add_theme_constant_override("separation", 2)
	row.add_child(_shop_box)
	# item details sit beside the list so long tooltips never push off-screen
	_shop_info = RichTextLabel.new()
	_shop_info.bbcode_enabled = true
	_shop_info.fit_content = false      # fixed size so hovering never re-centres the panel
	ScrollText.setup(_shop_info)        # long descriptions scroll with the mouse wheel
	_shop_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_shop_info.custom_minimum_size = Vector2(170, 196)
	_shop_info.add_theme_font_size_override("normal_font_size", Game.font_px(9))
	_shop_info.add_theme_font_size_override("bold_font_size", Game.font_px(9))
	_shop_info.add_theme_color_override("default_color", C_TEXT)
	_shop_info.text = "[color=#a8a2b4]Hover an item for details.[/color]"
	row.add_child(_shop_info)
	return p[0]

# ---------------- skill tree (K) ----------------

func _build_skill_panel() -> Control:
	var p := _panel("Skill Tree", C_ACCENT)
	var box: VBoxContainer = p[1]
	_skill_title = p[2]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	_skill_tree = SkillTreeView.new()
	_skill_tree.hovered.connect(func(id: String):
		_skill_hover = id
		_show_skill_card(id, ""))
	_skill_tree.picked.connect(_on_skill_picked)
	row.add_child(_skill_tree)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 4)
	row.add_child(side)
	_skill_gain = _label("", 10, Color(0.75, 0.95, 1.0))     # the level-up screen: what the levels gave
	_skill_gain.custom_minimum_size = Vector2(158, 0)
	_skill_gain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skill_gain.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skill_gain.visible = false
	side.add_child(_skill_gain)
	_skill_card = _skill_text(Vector2(158, 96))
	side.add_child(_skill_card)
	_skill_learned = _skill_text(Vector2(158, 62))
	side.add_child(_skill_learned)
	_skill_info = _label("", 8, Color(1.0, 0.85, 0.4))
	_skill_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	side.add_child(_skill_info)
	_skill_close = _button("Close  (%s)" % Game.key_name("skills"))
	_skill_close.pressed.connect(_close_skills)
	side.add_child(_skill_close)
	return p[0]

## A boxed, word-wrapped text panel for the skill tree's side column.
func _skill_text(size: Vector2) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.custom_minimum_size = size
	r.add_theme_font_size_override("normal_font_size", Game.font_px(10))
	r.add_theme_font_size_override("bold_font_size", Game.font_px(10))
	r.add_theme_color_override("default_color", C_TEXT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.07, 0.13)
	sb.border_color = Color(0.3, 0.27, 0.4)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(4)
	r.add_theme_stylebox_override("normal", sb)
	return r

func show_skills() -> void:
	_skill_hover = ""
	_skill_title.text = "Skill Tree"
	_skill_gain.visible = false
	_skill_card.custom_minimum_size.y = 96
	_skill_close.text = "Close  (%s)" % Game.key_name("skills")
	_fill_skills()
	_open_menu(_skill_panel)

## The level-up screen (Drayton, Dec 14 2026): the new floor opens paused on the skill tree after
## the mirror, with what the levels gave; the only place skill points are spent.
func show_level_screen() -> void:
	Game.level_screen = false
	Game.at_mirror = true
	_skill_hover = ""
	var gained := Game.level - Game.mirror_from
	_skill_title.text = ("Level %d" % Game.level) if gained > 0 else "The Mirror"
	_skill_gain.visible = true
	_skill_card.custom_minimum_size.y = 64            # room for the gains line above it
	if gained > 0:
		_skill_gain.text = "+%d level%s:  +%d max health, +%d%% damage, healed" % [gained, "s" if gained > 1 else "",
				int(Game.LEVEL_HEALTH) * gained, roundi((pow(Game.LEVEL_DAMAGE, gained) - 1.0) * 100.0)]
	else:
		_skill_gain.text = "Spend your saved skill points, or keep them for later."
	_skill_close.text = "Continue"
	_fill_skills()
	_open_menu(_skill_panel)
	if gained > 0:
		Sfx.play("skill_unlock")

func _close_skills() -> void:
	Game.at_mirror = false
	_skill_panel.visible = false
	_menu_open = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _on_skill_picked(id: String) -> void:
	var err := Game.take_skill(id)
	if err == "":
		Sfx.play("skill_unlock")
	_fill_skills()
	_show_skill_card(id, err)

## Refresh the tree, the points line and the "learned so far" list.
func _fill_skills() -> void:
	_skill_tree.queue_redraw()
	_skill_info.text = "%d skill point%s" % [Game.skill_points, "" if Game.skill_points == 1 else "s"]
	var lines := PackedStringArray(["[color=#%s]Learned so far[/color]" % C_ACCENT.to_html(false)])
	var any := false
	for pid: String in Game.SKILL_TREE:
		var path: Dictionary = Game.SKILL_TREE[pid]
		var ids := PackedStringArray(["%s.t" % pid])
		for a in 2:
			for k in 3:
				ids.append("%s.%d.%d" % [pid, a, k])
		for id in ids:
			if Game.has_skill(id):
				any = true
				var nd: Dictionary = Game.skill_node(id)
				var col: Color = C_GOLD if id.ends_with(".2") and id.get_slice_count(".") == 3 else Color(path.color)
				lines.append("[color=#%s]%s[/color]" % [col.to_html(false), nd.name])
	if not any:
		lines.append("[color=#%s]Nothing yet. Each level gives a point at the mirror.[/color]" % C_DIM.to_html(false))
	_skill_learned.text = "\n".join(lines)
	_skill_learned.scroll_active = lines.size() > 5
	_show_skill_card(_skill_hover, "")


## The details card for a node (or a short how-to when nothing is hovered).
func _show_skill_card(id: String, err: String) -> void:
	var nd: Dictionary = Game.skill_node(id) if id != "" else {}
	if nd.is_empty():
		_skill_card.text = "Hover a node to see what it does.\n[color=#%s]Paths grow out from the centre: learn a node to open the next. Stars are abilities.[/color]" % C_DIM.to_html(false)
		return
	var pid := id.get_slice(".", 0)
	var path: Dictionary = Game.SKILL_TREE[pid]
	var cap := id.get_slice_count(".") == 3 and id.ends_with(".2")
	var where: String = path.name
	if id.get_slice(".", 1) != "t":
		var arms: Array = path.arms
		where += " > " + String(arms[int(id.get_slice(".", 1))].name)
	var head := "[color=#%s]%s[/color]" % [Color(path.color).to_html(false), nd.name]
	if cap:
		head += "  [color=#%s]ABILITY[/color]" % C_GOLD.to_html(false)
	var state := ""
	if err != "":
		state = "[color=#ff7a66]%s[/color]" % err
	elif Game.has_skill(id):
		state = "[color=#%s]Learned[/color]" % Color(path.color).to_html(false)
	elif not Game.can_take_skill(id):
		state = "[color=#%s]Learn the node before it first[/color]" % C_DIM.to_html(false)
	elif Game.skill_points <= 0:
		state = "[color=#%s]No skill points (level up)[/color]" % C_DIM.to_html(false)
	elif not Game.can_spend():
		state = "[color=#%s]Spend skill points at the mirror[/color]" % C_DIM.to_html(false)
	else:
		state = "[color=#%s]Click to learn (1 point)[/color]" % C_GOLD.to_html(false)
	_skill_card.text = "%s\n%s\n[color=#%s]%s[/color]\n%s" % [head, nd.desc, C_DIM.to_html(false), where, state]


func _build_death_panel() -> Control:
	var p := _panel("You Died", Color(0.9, 0.3, 0.3))
	var box: VBoxContainer = p[1]
	_death_title = p[2]
	_death_stats = _label("", 10)
	_death_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_death_stats)
	var retry := _button("Try again  (R)")
	retry.pressed.connect(Game.restart_run)
	box.add_child(retry)
	var menu := _button("Main menu")
	menu.pressed.connect(Game.to_menu)
	box.add_child(menu)
	var quit := _button("Quit")
	quit.pressed.connect(func(): get_tree().quit())
	box.add_child(quit)
	return p[0]

func _build_pause_panel() -> Control:
	var p := _panel("Paused", C_TEXT)
	var box: VBoxContainer = p[1]
	var resume := _button("Resume  (Esc)")
	resume.pressed.connect(_close_pause)
	box.add_child(resume)
	var restart := _button("Restart run")
	restart.pressed.connect(Game.restart_run)
	box.add_child(restart)
	var settings_btn := _button("Settings")
	box.add_child(settings_btn)
	_settings = SettingsPanel.new()
	add_child(_settings)
	settings_btn.pressed.connect(_settings.open)
	_settings.closed.connect(settings_btn.grab_focus)
	var menu := _button("Main menu")
	menu.pressed.connect(Game.to_menu)
	box.add_child(menu)
	var quit := _button("Quit")
	quit.pressed.connect(func(): get_tree().quit())
	box.add_child(quit)
	return p[0]
