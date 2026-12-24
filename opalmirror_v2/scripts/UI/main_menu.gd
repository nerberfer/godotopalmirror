extends Control
## Title screen ("Into the ruins", Drayton, Dec 21 2026): a torchlit first-floor room with a live enemy
## from the first floor standing in it, the title and menu in torch gold on the left.
## The room is a captured image (assets/ui/title/title_room.png, 960x540 like the world view); the enemy
## is a real enemy scene, AI off, in a transparent 3D viewport whose camera matches the capture's.
## It opens on the three save files (Drayton, Dec 24 2026: "make the current home screen a save file screen with 3 save
## files"); picking one takes you to the hub (Hub), where runs, the sandbox and past runs start.

const MenuArt := preload("res://scripts/UI/menu_art.gd")      # the lettering, bars and rows the in-game menus share
const SaveList := preload("res://scripts/UI/save_list.gd")
const C_TEXT := MenuArt.C_TEXT
const C_DIM := MenuArt.C_DIM
const C_GOLD := MenuArt.C_GOLD
const C_MARK := MenuArt.C_MARK

const SUBTITLE := "The mirror waits below."
const ROOM_TEX := "res://assets/ui/title/title_room.png"

## The capture's camera: 1.84 m over a flat floor (y 0), looking down -Z, level, 75 degree vertical FOV.
const CAM_POS := Vector3(0, 1.84, 0)
const CAM_FOV := 75.0
## Where the enemy stands in the room (in front of the arch, right of the menu), and a pack's spread.
const SPOT := Vector3(1.9, 0, -6.6)
const PACK_SPOTS := [Vector3(1.0, 0, -6.6), Vector3(2.8, 0, -5.8), Vector3(2.3, 0, -8.6)]
## Flyers hover lower than in a fight, so they sit in the room's light rather than up by the ceiling.
const HOVER := [1.5, 1.8, 2.3]
const TURN := 0.35              # radians off facing the camera: a three-quarter view

const FADE_TIME := 0.18
## The stage's floor: pure magenta (filmic keeps 1 at 1 and 0 at 0), unlit and unfogged.
const FLOOR_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
void fragment() { ALBEDO = vec3(1.0, 0.0, 1.0); }
"""
## The stage's view: the floor's magenta turns transparent; a blob shadow darkening it becomes black at that strength.
const UNKEY_SHADER := """
shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a > 0.5 && c.g < 0.03 && abs(c.r - c.b) < 0.04) {
		c = vec4(0.0, 0.0, 0.0, clamp(1.0 - max(c.r, c.b), 0.0, 1.0));
	}
	COLOR = c;
}
"""

var _settings: SettingsPanel
var _stage: SubViewport
var _cam: Camera3D
var _fx: Array = []
var qa_moves: Array = []           # tests: force these moves
var _enemies: Array[Node3D] = []
var _title_mats: Array[ShaderMaterial] = []
var _home: Control              # the title, saves and their shades: hidden while Settings is up
var _saves: Control             # the save files, Settings and Quit
var _save_list: SaveList
var _t := 0.0


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = false
	Sfx.stop_ambience()
	set_anchors_preset(Control.PRESET_FULL_RECT)

	add_child(_cover(load(ROOM_TEX)))
	_build_stage()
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
	_save_list.picked.connect(func(i: int):
		Game.open_slot(i)
		Game.go_hub())
	_saves.add_child(_save_list)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.position = Vector2(36, 236)
	_saves.add_child(row)
	for it in [["Settings", _settings.open], ["Quit", func(): get_tree().quit()]]:
		var b := MenuArt.text_button(it[0], Game.FONT_BODY, C_TEXT)
		b.pressed.connect(it[1])
		row.add_child(b)

	# the room and its enemy stay put; Settings takes the place of this layer
	_home = Control.new()
	_home.set_anchors_preset(PRESET_FULL_RECT)
	_home.mouse_filter = MOUSE_FILTER_IGNORE
	var home_nodes := get_children().slice(home_from)
	add_child(_home)
	for n in home_nodes:
		n.reparent(_home, false)

	add_child(_settings)
	_settings.visibility_changed.connect(func(): _home.visible = not _settings.visible)
	Game.close_slot()
	_save_list.refresh(Game.last_slot)


func _layer() -> Control:
	var c := Control.new()
	c.set_anchors_preset(PRESET_FULL_RECT)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	return c


# ---------------- the room and its enemy ----------------

## A full-screen picture of the room, cropped to cover any aspect (the world view's pixel size: nearest filter).
func _cover(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.set_anchors_preset(PRESET_FULL_RECT)
	r.mouse_filter = MOUSE_FILTER_IGNORE
	return r


## The 3D enemy: its own world, transparent, drawn over the room picture with the same crop.
func _build_stage() -> void:
	_stage = SubViewport.new()
	_stage.size = Vector2i(960, 540)
	_stage.transparent_bg = true
	_stage.own_world_3d = true
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_stage)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.45, 0.5)
	env.ambient_light_energy = 0.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.3, 0.2, 0.14)
	env.fog_density = 0.03
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_stage.add_child(we)

	_cam = Camera3D.new()
	_cam.fov = CAM_FOV
	_cam.position = CAM_POS
	_cam.current = true
	_stage.add_child(_cam)
	# the room's torches: right wall pillar, far left pillar; a dim warm fill from behind the camera
	for l in [[Vector3(5.6, 2.2, -5.2), 1.6, 9.0], [Vector3(-4.6, 2.2, -10.0), 1.0, 9.0], [Vector3(0.5, 3.0, 1.5), 0.8, 14.0]]:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.light_color = Color(1.0, 0.62, 0.3)
		o.light_energy = l[1]
		o.omni_range = l[2]
		_stage.add_child(o)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	_stage.add_child(floor_body)
	# The floor, drawn in a key colour the view below turns transparent: it hides what lies under the sand
	# (the Burrower's buried body) and lets the room picture show through, blob shadows included.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	ground.position.y = -0.01
	var gmat := ShaderMaterial.new()
	gmat.shader = Shader.new()
	gmat.shader.code = FLOOR_SHADER
	ground.material_override = gmat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stage.add_child(ground)

	var view := TextureRect.new()
	view.texture = _stage.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.set_anchors_preset(PRESET_FULL_RECT)
	view.mouse_filter = MOUSE_FILTER_IGNORE
	var vmat := ShaderMaterial.new()
	vmat.shader = Shader.new()
	vmat.shader.code = UNKEY_SHADER
	view.material = vmat
	add_child(view)
	# a second view of the same world for attack effects (FX_LAYER only), drawn over the first
	var fxv := SubViewport.new()
	fxv.size = _stage.size
	fxv.transparent_bg = true
	fxv.world_3d = _stage.find_world_3d()        # own_world_3d leaves world_3d empty
	fxv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(fxv)
	var fx_cam := Camera3D.new()
	fx_cam.fov = CAM_FOV
	fx_cam.position = CAM_POS
	fx_cam.cull_mask = FX_LAYER
	fxv.add_child(fx_cam)
	fx_cam.current = true
	_cam.cull_mask &= ~FX_LAYER
	var fx_view := _cover(fxv.get_texture())
	add_child(fx_view)
	_spawn_enemy()


## A random enemy of the first floor's environment (a swarmer brings its pack), idling in the room.
func _spawn_enemy() -> void:
	var dungeon: Script = load("res://scripts/World/dungeon.gd")
	var roster: Array = dungeon.ENV_ENEMIES[LevelTheme.ROUTE[0]]
	var kind: String = roster.pick_random()
	var count := int(dungeon.PACK_SIZE.get(kind, 1))
	var scene: PackedScene = dungeon.ENEMY_SCENES[kind]
	for i in count:
		var e := scene.instantiate() as Enemy
		_stage.add_child(e)
		e.make_dummy()
		e.set_physics_process(false)
		var at: Vector3 = SPOT if count == 1 else PACK_SPOTS[i % PACK_SPOTS.size()]
		if kind == "burrower":
			at = Vector3(2.3, 0, -8.2)            # it's big: further back, under the arch's light
			e.model.tint_sand(Color(0.83, 0.6, 0.38))
		e.position = at
		var fwd: Vector3 = e.model.forward if e.model else Vector3(0, 0, 1)
		var to_cam := CAM_POS - at
		var side := 0.0 if LIFE.get(kind, {}).get("face_you", false) else (1.0 if i % 2 == 0 else -0.6)
		e.rotation.y = atan2(to_cam.x, to_cam.z) - atan2(fwd.x, fwd.z) + TURN * side
		e.set_meta("home", at)
		e.set_meta("phase", randf() * TAU)
		e.set_meta("hover", HOVER[i % HOVER.size()])
		e.set_meta("kind", kind)
		e.set_meta("side", side)
		e.set_meta("left", randf_range(0.8, 2.5) + i * 0.7)
		if e._shadow:      # fog would tint it off the floor's key colour
			(e._shadow.mesh.material as StandardMaterial3D).disable_fog = true
		_enemies.append(e)
	_place_enemies()


## What each first-floor enemy does on the title screen: how far it roams from its spot, how fast, the share of
## its pauses that end in an attack, and the attack wind-ups it shows off ([game anim, wind-up s, state]).
## The scarab's dive also lunges a little; the Burrower's "dig" goes under, tunnels to another spot in the room,
## bursts up and slams a sand wave at you.
const LIFE := {
	"scarab": {"roam": 1.1, "speed": 1.4, "moves": [["dive_windup", 0.9]]},
	# rooted, as in game; it fires its real bolt, beam and ring at you (they pass harmlessly: no player here)
	# face_you: straight at you, no three-quarter turn (Drayton, Dec 22 2026: its eyes are all on its front, so it looked away)
	"sentry": {"face_you": true, "roam": 0.0, "speed": 0.0, "chance": 0.35, "moves": [["charge_bolt", 1.2, "Bolt"], ["charge_fan", 1.6, "Laser"], ["charge_fan", 1.2, "Shockwave"]]},
	"burrower": {"roam": 1.2, "speed": 1.1, "moves": [["bite", 1.2], ["dig", 1.2], ["dig", 1.2]]},
}
const LUNGE := [0.35, 4.5]
const FX_LAYER := 1 << 9
const HOLD_POSE := 0.45          # after the wind-up: the strike pose held a beat
const BOLT_AIM := 1.0            # the bolt flies at this height (the player's middle, as in game)
const CHANCE := 0.25             # share of pauses that end in an attack, unless LIFE says otherwise
const REST := [3.5, 6.0]         # s it waits after an attack
const PAUSE := [2.0, 4.0]        # s it waits after a stroll, or between pauses
# The Burrower's dig: s to sink (its burrow clip), tunnel speed m/s, s the mound swells before it bursts up,
# s of its erupt clip before the head slam, and the box in the room it may come up in (x, z ranges).
const DIG_SINK := 1.2
const DIG_SPEED := 3.2
const DIG_RUMBLE := 0.6
const DIG_UP := 1.3
const DIG_X := [0.6, 3.3]
const DIG_Z := [-9.0, -6.9]


func _place_enemies() -> void:
	_move_enemies(0.0)


## Each enemy idles, turns, strolls about its spot and now and then winds up an attack toward you
## (its AI is off: the menu drives its animation, place and facing).
func _move_enemies(delta: float) -> void:
	for e in _enemies:
		var kind: String = e.get_meta("kind")
		var life: Dictionary = LIFE.get(kind, {"roam": 0.0, "speed": 1.0, "moves": []})
		var home: Vector3 = e.get_meta("home")
		var at: Vector3 = e.get_meta("at", home)
		var act: String = e.get_meta("act", "idle")
		var left: float = float(e.get_meta("left", randf_range(1.0, 3.0))) - delta
		var face := _cam_dir(at)
		var vel := Vector3.ZERO
		match act:
			"walk":
				var to: Vector3 = e.get_meta("to")
				var d := to - at
				d.y = 0.0
				if d.length() < 0.08 or left <= 0.0:
					act = "idle"
					left = randf_range(PAUSE[0], PAUSE[1])
				else:
					vel = d.normalized() * float(life.speed)
					at += vel * delta
					face = vel
			"attack":
				if left <= HOLD_POSE and not e.get_meta("fired", true):
					e.set_meta("fired", true)
					_fire(e, String(e.get_meta("state")))
				if left <= 0.0:
					if kind == "scarab":
						act = "lunge"
						left = LUNGE[0]
						e.play_anim("dive", 1.0, true)
					else:
						act = "idle"
						left = randf_range(REST[0], REST[1])
						e.play_anim(e.idle_anim)
			"lunge":
				vel = _cam_dir(at) * float(LUNGE[1])
				at += vel * delta
				if left <= 0.0:
					act = "walk"                       # drift back to its spot
					e.set_meta("to", home)
					left = 3.0
					e.play_anim(e.idle_anim)
			"sink":
				if left <= 0.0:
					act = "tunnel"
					_go_under(e, true)
					e.play_anim("tunnel", 1.0, true)
					var to := at
					for _i in 12:                      # somewhere else in the room, not just next door
						to = Vector3(randf_range(DIG_X[0], DIG_X[1]), 0, randf_range(DIG_Z[0], DIG_Z[1]))
						if to.distance_to(at) > 1.6:
							break
					e.set_meta("to", to)
					e.set_meta("home", to)
					home = to
					left = 6.0
			"tunnel":
				var to: Vector3 = e.get_meta("to")
				var d := to - at
				d.y = 0.0
				var step := d.normalized() * minf(DIG_SPEED * delta, d.length())
				at += step
				face = d if d.length() > 0.05 else face
				_sand(e, at, -1.0)
				if d.length() < 0.05 or left <= 0.0:
					act = "rumble"
					left = DIG_RUMBLE
					e.play_anim("tunnel", 2.2)
			"rumble":
				_sand(e, at, clampf(1.0 - left / DIG_RUMBLE, 0.0, 1.0))
				if left <= 0.0:
					act = "erupt"
					left = DIG_UP
					_go_under(e, false)
					e.rotation.y = _face_yaw(e, _cam_dir(at))  # it comes up already facing you
					e.play_anim("erupt", 1.0, true)
					if e.has_meta("sand"):
						(e.get_meta("sand") as SandTrail).burst()
						e.remove_meta("sand")
			"erupt":
				if left <= 0.0:
					act = "attack"
					var w: float = DIG_SINK
					left = w + HOLD_POSE
					var sm := e.get_node_or_null("StateMachine")
					if sm and sm.has_node("SandWave"):
						sm.current_state = sm.get_node("SandWave")   # its head slam clip
					e.set_meta("state", "SandWave")
					e.set_meta("fired", false)
					e.play_attack_anim("burrow", w)
			_:
				if left <= 0.0:
					var moves: Array = qa_moves if not qa_moves.is_empty() else life.moves
					if not moves.is_empty() and (not qa_moves.is_empty() or randf() < float(life.get("chance", CHANCE))):
						var m: Array = moves.pick_random()
						if m[0] == "dig":
							act = "sink"
							left = DIG_SINK
							e.set_meta("state", "")
							var bsm := e.get_node_or_null("StateMachine")
							if bsm and bsm.has_node("Burrow"):
								bsm.current_state = bsm.get_node("Burrow")   # "burrow" is the dive, not the head slam
							e.play_attack_anim("burrow", DIG_SINK)
						else:
							act = "attack"
							left = float(m[1]) + HOLD_POSE     # the wind-up, then a beat holding the strike pose
							var state: String = m[2] if m.size() > 2 else ""
							var sm := e.get_node_or_null("StateMachine")
							if sm and sm.has_node(state):
								sm.current_state = sm.get_node(state)     # picks the clip for that attack (anim_map "State:anim")
							e.set_meta("state", state)
							e.set_meta("fired", false)
							e.play_attack_anim(m[0], float(m[1]))
					elif float(life.roam) > 0.0:
						act = "walk"
						var a := randf() * TAU
						e.set_meta("to", home + Vector3(cos(a), 0, sin(a)) * randf_range(0.4, 1.0) * float(life.roam))
						left = 4.0
						e.play_anim(e.idle_anim)
					else:
						left = randf_range(PAUSE[0], PAUSE[1])
		e.set_meta("act", act)
		e.set_meta("left", left)
		e.set_meta("at", at)
		e.velocity = vel                               # the model picks its travel clip and pace from this
		# turn smoothly toward where it's going, or toward you (a little to one side) when it stands
		var fwd: Vector3 = e.model.forward if e.model else Vector3(0, 0, 1)
		var want := atan2(face.x, face.z) - atan2(fwd.x, fwd.z)
		if act != "walk" and act != "lunge" and act != "tunnel":
			want += TURN * float(e.get_meta("side"))
		if act == "attack" and String(e.get_meta("state", "")) == "SandWave":
			want = _face_yaw(e, _cam_dir(at))         # the slam goes straight at you
		e.rotation.y = want if delta == 0.0 else lerp_angle(e.rotation.y, want, clampf(3.0 * delta, 0.0, 1.0))
		var y := 0.0
		if e.flying:
			y = float(e.get_meta("hover")) + sin(_t * 1.9 + float(e.get_meta("phase"))) * 0.15
		e.position = Vector3(at.x, y, at.z)
		if e._shadow:
			e._shadow.global_position = Vector3(at.x, 0.02, at.z)


func _face_yaw(e: Enemy, dir: Vector3) -> float:
	var fwd: Vector3 = e.model.forward if e.model else Vector3(0, 0, 1)
	return atan2(dir.x, dir.z) - atan2(fwd.x, fwd.z)


## Under the floor only its sand shows, as in game (AbBurrow).
func _go_under(e: Enemy, under: bool) -> void:
	if e.model:
		e.model.hidden = under
	if e._shadow:
		e._shadow.visible = not under


## The sand over the tunnelling Burrower, as in game (SandTrail): a swell that runs over it, then (k 0..1) a heap
## that swells and trembles before it bursts up.
func _sand(e: Enemy, at: Vector3, k: float) -> void:
	var tr: SandTrail = e.get_meta("sand") if e.has_meta("sand") else null
	if tr == null:
		tr = SandTrail.make(_stage, e.model.death_dust if e.model else SandWave.SAND)
		e.set_meta("sand", tr)
	tr.go(at)
	if k >= 0.0:
		tr.swell(at, 1.6, k)


## The Sentry's attacks and the Burrower's sand wave, made as in their abilities but aimed at the camera. With
## no player they hurt nothing.
func _fire(e: Enemy, state: String) -> void:
	var to := _cam_dir(e.position)
	match state:
		"SandWave":
			var origin := e.floor_point() + to * AbSandWave.SLAM_REACH
			var before := _stage.get_child_count()
			var wave := SandWave.new()
			_stage.add_child(wave)
			wave.launch(e, origin, to, 0.0)
			FX.dust_ring(_stage, origin, 1.0, SandWave.DUST)
			FX.debris(_stage, origin + Vector3.UP * 0.3, SandWave.DUST, 22, 4.5, 0.18, -10.0, 0.7)
			for i in range(before, _stage.get_child_count()):
				if _stage.get_child(i) != wave:
					_fx.append(_stage.get_child(i))
			if wave._spray:
				_fx.append(wave._spray)     # the ridge itself stays in the room's view: the key floor hides it under the sand
		"Bolt":
			var ab = e.get_node("StateMachine/Bolt")
			var from := e.center() + to * 0.5
			var aim := (CAM_POS - Vector3.UP * (CAM_POS.y - BOLT_AIM) - from).normalized()
			var b = ab.projectile.instantiate()
			_stage.add_child(b)
			b.global_position = from
			b.launch(aim * float(ab.speed), 0.0, e, 0.0, 0.0, 0.0, 4.0)
			_fx.append(b)
		"Laser":
			var arc = load("res://scripts/World/sand_arc.gd").new()
			_stage.add_child(arc)
			arc.launch(e, 0.0, [] as Array[String])
			arc._forward = to
			_fx.append(arc)
		"Shockwave":
			var wave = load("res://scripts/World/shockwave.gd").new()
			_stage.add_child(wave)
			var reach := Vector2(e.position.x - CAM_POS.x, e.position.z - CAM_POS.z).length() + 1.5
			wave.setup(e.floor_point(), AbBlast.SPEED, reach, 0.0, e)
			wave.set_color(AbBlast.SAND)
			wave.use_shards(AbBlast.SHARD, AbBlast.CRACK)
			_fx.append(wave)


## Attack effects draw in their own view, without the floor: the floor's key colour would tint their see-through
## parts. Everything they make is moved onto FX_LAYER, which only that view's camera sees.
func _layer_fx() -> void:
	_fx = _fx.filter(func(n): return is_instance_valid(n))
	for n in _fx:
		for v in n.find_children("*", "VisualInstance3D", true, false) + ([n] if n is VisualInstance3D else []):
			(v as VisualInstance3D).layers = FX_LAYER


func _cam_dir(at: Vector3) -> Vector3:
	var d := CAM_POS - at
	d.y = 0.0
	return d.normalized()


func _process(delta: float) -> void:
	_t += delta
	_move_enemies(delta)
	_layer_fx()
	# a slow sheen across the title every few seconds
	var s := fmod(_t, 7.0) / 1.6
	for m in _title_mats:
		m.set_shader_parameter("sheen", -0.3 + s * 1.6 if s < 1.0 else 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("quit") or _settings.visible or not _save_list.asking():
		return
	_save_list.cancel()
	get_viewport().set_input_as_handled()


# ---------------- helpers ----------------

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
