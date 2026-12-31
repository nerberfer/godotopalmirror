extends Control
## Title screen, over the hub itself (Drayton, Dec 27 2026): behind the title and the three save files is the real round
## hall, seen from where you arrive. Picking a save fades the menu and glides the view into the player's eyes: the
## hall you were looking at is the one you now walk in, with no loading in between.
## How: this scene builds the game scene as a hub beside itself, the player held and the HUD away, and looks at it through
## a camera of its own. A pick opens the save, puts it into the hall that stands there (Game.enter_hub, Hub.show_save) and
## hands the game over.
## The menu is up and in use before the hall is (Drayton, Dec 31 2026: "a long pause before you can click"): the game is read on a
## thread and the hall built in slices (LoadingScreen), with the loading mirror in the corner. A save picked before that waits for it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")      # the lettering, bars and rows the in-game menus share
const SaveList := preload("res://scripts/UI/save_list.gd")
const FightWarm := preload("res://scripts/World/fight_warm.gd")
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
const C_TEXT := MenuArt.C_TEXT

const SUBTITLE := "The mirror waits below."

## Where the title looks from, against the player's eyes: a little behind and above, and turned left so the mirror
## stands clear of the menu.
const BACK := 1.3                # m
const UP := 0.25
const TURN := 16.0               # degrees
const SWAY := Vector2(1.1, 0.45) # degrees it drifts across and up
const GLIDE := 1.0               # s from there into the player's eyes; you can already move
const FADE_OUT := 0.35           # s the menu takes to go
const FADE_IN := 0.8             # s the hall takes to come out of the dark
const WAIT_AT := Vector2(-64, -76) # the loading mirror's middle, from the bottom right corner
const HANDS := 440.0             # px below the screen your weapon rises from

var world: Node                  # the game scene behind the menu
var _player: Player
var _hud: CanvasLayer
var _cam: Camera3D
var _dark: ColorRect
var _gone := -1.0                # s since a save was picked, below 0 before that
var _settings: SettingsPanel
var _title_mats: Array[ShaderMaterial] = []
var _home: Control              # the title, saves and their shades: hidden while Settings is up
var _saves: Control             # the save files, Settings and Quit
var _save_list: SaveList
var _t := 0.0
var _wait: Control              # the loading mirror, while the hall is on its way
var _wait_fill := 0.0
var _wait_shown := 0.0
var _built := false
var _wanted := 0                # the save picked before that


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark = ColorRect.new()
	_dark.color = Color.BLACK
	_dark.set_anchors_preset(PRESET_FULL_RECT)
	_dark.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_dark)
	var home_from := get_child_count()
	_add_shade(Vector2(0, 0), Vector2(1, 0), 0.62, Color(0, 0, 0, 0.82), PRESET_LEFT_WIDE, Vector2(300, 0))
	_add_shade(Vector2(0, 1), Vector2(0, 0), 0.5, Color(0, 0, 0, 0.6), PRESET_BOTTOM_WIDE, Vector2(0, 60))

	# title, two lines stepped like the mockup
	for line in [["Opal", Vector2(34, 12)], ["Mirror", Vector2(56, 48)]]:
		var l := MenuArt.title(line[0], 40)
		l.position = line[1]
		add_child(l)
		_title_mats.append(l.material as ShaderMaterial)
	var sub := MenuArt.label(SUBTITLE, 9, C_TEXT.darkened(0.08))
	sub.position = Vector2(38, 96)
	add_child(sub)

	_settings = SettingsPanel.new()
	_saves = _layer()
	add_child(_saves)
	_save_list = SaveList.new()
	_save_list.position = Vector2(30, 118)
	_save_list.picked.connect(_pick)
	_saves.add_child(_save_list)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.position = Vector2(36, 236)
	_saves.add_child(row)
	for it in [["Settings", _settings.open], ["Quit", func(): get_tree().quit()]]:
		var b := MenuArt.text_button(it[0], Game.FONT_BODY, C_TEXT)
		b.pressed.connect(it[1])
		row.add_child(b)

	# the hall stays put; Settings takes the place of this layer
	_home = Control.new()
	_home.set_anchors_preset(PRESET_FULL_RECT)
	_home.mouse_filter = MOUSE_FILTER_IGNORE
	var home_nodes := get_children().slice(home_from)
	add_child(_home)
	for n in home_nodes:
		n.reparent(_home, false)

	add_child(_settings)
	_settings.visibility_changed.connect(func(): _home.visible = not _settings.visible)
	if Game.loading.sliced():
		_wait = _add_wait()
	Game.close_slot()
	_save_list.refresh(Game.last_slot)
	for i in 2:                                     # (the menu is up before the hall is built)
		await get_tree().process_frame
	_build_world()


func _layer() -> Control:
	var c := Control.new()
	c.set_anchors_preset(PRESET_FULL_RECT)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	return c


# ---------------- the hall behind it ----------------

## The game scene as a hub, as the save played last has it (another one's pedestals are put in when it is picked).
func _build_world() -> void:
	var scene: PackedScene
	if Game.loading.sliced():
		ResourceLoader.load_threaded_request(Game.GAME_SCENE)
		while ResourceLoader.load_threaded_get_status(Game.GAME_SCENE) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_wait_fill = 0.5 * (1.0 - exp(-_t * 0.5))      # (nearly all of it is one script and what that preloads: no telling how far it is)
			await get_tree().process_frame
		scene = ResourceLoader.load_threaded_get(Game.GAME_SCENE)
		Game.loading.set_behind(true)
	else:
		scene = load(Game.GAME_SCENE)
	var last := SaveSlots.read(Game.last_slot)
	if ItemDB.CLASSES.has(last.get("class", "")):
		Game.player_class = last["class"]
	Game.enter_hub()
	Game.progress = last
	world = scene.instantiate()
	var view := world.get_node("WorldView")
	if Game.loading.sliced():                       # (the HUD first, the rest a frame later)
		view.owner = null
		world.remove_child(view)
	get_tree().root.add_child(world)
	get_tree().root.move_child(world, get_index())  # drawn under the menu
	_hud = world.get_node("HUD")
	_hud.visible = false
	_hud.process_mode = PROCESS_MODE_DISABLED
	if Game.loading.sliced():
		await Game.loading.breathe()
		world.add_child(view)
		view.owner = world
	world.tree_exiting.connect(queue_free)
	_player = world.find_child("Player", true, false)
	_player.held = true
	_player.viewmodel.visible = false
	_cam = Camera3D.new()
	_cam.near = _player.camera.near
	_player.get_parent().add_child(_cam)
	_cam.make_current()
	_place_cam()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)  # (the player took it)
	var place: Node3D = world.find_child("Dungeon", true, false)
	if Game.loading.sliced() and not place.standing:
		await place.stood
	Game.loading.set_behind(false)
	Game.progress = {}
	Game.hub = false                                # (no save is open: nobody is in it yet)
	_built = true
	if _wait:
		create_tween().tween_property(_wait, "modulate:a", 0.0, FADE_OUT)
	if _wanted > 0:
		_pick(_wanted)
		return
	create_tween().tween_property(_dark, "color:a", 0.0, FADE_IN)
	while Game.loading.sliced() and _gone < 0.0 and await FightWarm.stock(true):
		await get_tree().create_timer(0.1).timeout


## Left some other way than by a pick: the hall goes with the menu.
func _exit_tree() -> void:
	if _gone < 0.0 and is_instance_valid(world):
		world.get_parent().remove_child.call_deferred(world)      # (before the next scene is in: it looks for its HUD by group)
		world.queue_free()


func _place_cam() -> void:
	var eyes: Transform3D = _player.camera.global_transform
	var turn := deg_to_rad(TURN + SWAY.x * sin(_t * 0.23))
	var seat := eyes
	seat.basis = eyes.basis * Basis.from_euler(Vector3(deg_to_rad(SWAY.y * sin(_t * 0.31)), turn, 0.0))
	seat.origin = eyes * Vector3(0.0, UP + 0.03 * sin(_t * 0.5), BACK)
	var k := smoothstep(0.0, 1.0, _gone / GLIDE)
	_cam.global_transform = seat.interpolate_with(eyes, k)
	_cam.fov = lerpf(float(Game.settings.fov), _player.camera.fov, k)


## Into the hall: from here on you play, while the view is still on its way to your eyes.
func _pick(i: int) -> void:
	if _gone >= 0.0:
		return
	if not _built and Game.loading.sliced():        # (the hall opens as soon as it stands)
		_wanted = i
		_saves.modulate.a = 0.45
		for b: Control in _saves.find_children("*", "Button", true, false):
			b.mouse_filter = MOUSE_FILTER_IGNORE
			b.focus_mode = FOCUS_NONE
		return
	Game.open_slot(i)
	if world == null:
		Game.go_hub()
		return
	_gone = 0.0
	Game.enter_hub()
	get_tree().get_first_node_in_group("Hub").show_save()
	get_tree().current_scene = world
	for b: Control in _home.find_children("*", "Button", true, false):
		b.mouse_filter = MOUSE_FILTER_IGNORE
	_player.held = false
	_player.refill()
	_player.viewmodel.visible = true
	_player.viewmodel.offset.y = HANDS
	_hud.process_mode = PROCESS_MODE_ALWAYS
	_hud.visible = true
	_hud.fade_in(GLIDE * 0.6, FADE_OUT)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	var tw := create_tween().set_parallel()
	tw.tween_property(_home, "modulate:a", 0.0, FADE_OUT)
	tw.tween_property(_dark, "color:a", 0.0, FADE_OUT)
	tw.tween_property(_player.viewmodel, "offset:y", 0.0, GLIDE * 0.6).set_delay(GLIDE * 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _arrived() -> void:
	_player.viewmodel.offset.y = 0.0
	_player.camera.make_current()
	_cam.queue_free()
	_hud.welcome()
	world.tree_exiting.disconnect(queue_free)
	queue_free()


func _process(delta: float) -> void:
	_t += delta
	if _wait and _wait.modulate.a > 0.0:
		var want := 1.0 if _built else maxf(_wait_fill, 0.5 + 0.5 * Game.loading.progress() if Game.loading.behind else 0.0)
		_wait_shown = move_toward(_wait_shown, want, delta * maxf(0.2, (want - _wait_shown) * 6.0))
		var m := _wait.get_child(0).material as ShaderMaterial
		m.set_shader_parameter("fill", _wait_shown)
		m.set_shader_parameter("t", _t)
	if _cam and is_instance_valid(_player):
		if _gone >= 0.0 and not get_tree().paused:
			_gone += minf(delta, 0.05)              # (a slow frame doesn't jump the glide)
		_place_cam()
		if _gone >= GLIDE:
			_arrived()
			return
	# a slow sheen across the title every few seconds
	var s := fmod(_t, 7.0) / 1.6
	for m in _title_mats:
		m.set_shader_parameter("sheen", -0.3 + s * 1.6 if s < 1.0 else 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if _gone >= 0.0 or not event.is_action_pressed("quit") or _settings.visible or not _save_list.asking():
		return
	_save_list.cancel()
	get_viewport().set_input_as_handled()


# ---------------- helpers ----------------

func _add_wait() -> Control:
	var c := Control.new()
	c.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	c.position = WAIT_AT
	c.mouse_filter = MOUSE_FILTER_IGNORE
	var s := Game.LoadingScreen.symbol()
	s.position = -s.size * 0.5
	c.add_child(s)
	var l := MenuArt.label("Loading", 11)
	l.material = MenuArt.letter_mat(l)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 80.0
	l.position = Vector2(-40, 27)
	c.add_child(l)
	add_child(c)
	return c


## A dark gradient over one edge of the screen so the text reads over the room.
func _add_shade(from: Vector2, to: Vector2, end: float, color: Color, preset: int, min_size: Vector2) -> void:
	var g := Gradient.new()
	g.set_color(0, color)
	g.set_color(1, Color(color, 0.0))
	g.set_offset(1, 1.0)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = from
	gt.fill_to = from + (to - from) * end / maxf(end, 0.001)
	gt.width = 64
	gt.height = 64
	var r := TextureRect.new()
	r.texture = gt
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_preset(preset)
	r.custom_minimum_size = min_size
	if preset == PRESET_RIGHT_WIDE:
		r.grow_horizontal = GROW_DIRECTION_BEGIN
	elif preset == PRESET_BOTTOM_WIDE:
		r.grow_vertical = GROW_DIRECTION_BEGIN
	r.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(r)
