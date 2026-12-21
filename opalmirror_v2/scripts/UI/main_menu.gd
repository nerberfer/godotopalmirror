extends Control
## Title screen ("Into the ruins", Drayton, Dec 21 2026): a torchlit first-floor room with a live enemy
## from the first floor standing in it, the title and menu in torch gold on the left.
## The room is a captured image (assets/ui/title/title_room.png, 960x540 like the world view); the enemy
## is a real enemy scene, AI off, in a transparent 3D viewport whose camera matches the capture's.
## Start Run opens the class picker: each class's own first-person view behind its details.

const C_TEXT := Color8(237, 230, 214)
const C_DIM := Color8(158, 153, 168)
const C_INK := Color8(8, 6, 14)
const C_GOLD := Color8(240, 196, 110)
const C_BAR := Color8(200, 130, 50)
const C_MARK := Color8(255, 210, 120)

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

## Torch-gold lettering: a gradient across each label; dark pixels (the shadow) keep their colour.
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
const GOLD_SHADER := """
shader_type canvas_item;
uniform float width = 100.0;
uniform float sheen = 0.0;
varying float vx;
void vertex() { vx = VERTEX.x; }
vec3 ramp(float t) {
	vec3 a = vec3(1.0, 0.925, 0.706);
	vec3 b = vec3(0.941, 0.769, 0.431);
	vec3 c = vec3(0.839, 0.588, 0.275);
	t = clamp(t, 0.0, 1.0) * 4.0;
	if (t < 1.0) return mix(a, b, t);
	if (t < 2.0) return mix(b, c, t - 1.0);
	if (t < 3.0) return mix(c, b, t - 2.0);
	return mix(b, a, t - 3.0);
}
void fragment() {
	vec4 t = texture(TEXTURE, UV) * COLOR;
	float lum = dot(COLOR.rgb, vec3(0.33));
	if (lum > 0.5) {
		float u = vx / max(width, 1.0);
		vec3 g = ramp(u);
		float s = sheen > 0.0 ? smoothstep(0.12, 0.0, abs(u - sheen)) * 0.25 : 0.0;
		t.rgb = g * (t.rgb / max(COLOR.rgb, vec3(0.001))) + s;
	}
	COLOR = t;
}
"""

var _settings: SettingsPanel
var _classes: Control
var _stage: SubViewport
var _cam: Camera3D
var _fx: Array = []
var qa_moves: Array = []           # tests: force these moves
var _enemies: Array[Node3D] = []
var _gold: Shader
var _title_mats: Array[ShaderMaterial] = []
var _items: Array[Dictionary] = []    # home menu rows: {button, label, bar, mark}
var _hot := 0
var _dev_floor := 5
var _dev_label: Label
var _class_rows: Array[Dictionary] = []
var _class_id := ""
var _home: Control              # the title, menu and their shades: hidden while the class picker is up
var _fade: Tween
var _class_desc: Label
var _passive_name: Label
var _passive_text: Label
var _kit_box: GridContainer
var _descend: Button
var _descend_label: Label
var _tip: HoverTip
var _t := 0.0


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = false
	Sfx.stop_ambience()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_gold = Shader.new()
	_gold.code = GOLD_SHADER

	add_child(_cover(load(ROOM_TEX)))
	_build_stage()
	var home_from := get_child_count()
	_add_shade(Vector2(0, 0), Vector2(1, 0), 0.62, Color(0, 0, 0, 0.82), PRESET_LEFT_WIDE, Vector2(300, 0))
	_add_shade(Vector2(0, 1), Vector2(0, 0), 0.5, Color(0, 0, 0, 0.6), PRESET_BOTTOM_WIDE, Vector2(0, 60))

	# title, two lines stepped like the mockup
	var opal := _gold_label("Opal", Game.FONT_LOGO, Vector2(34, 12))
	var mirror := _gold_label("Mirror", Game.FONT_LOGO, Vector2(56, 48))
	for l in [opal, mirror]:
		l.add_theme_constant_override("shadow_offset_x", 2)
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.add_theme_constant_override("outline_size", 3)
		l.add_theme_color_override("font_outline_color", Color(C_INK, 0.85))
		_title_mats.append(l.material as ShaderMaterial)
	var sub := _label(SUBTITLE, Game.FONT_SMALL, C_TEXT.darkened(0.08))
	sub.position = Vector2(38, 96)
	add_child(sub)

	var start := _menu_item("Begin a Run", 0)
	start.pressed.connect(func():
		Game.dev_floor = 1
		Game.dev_start = false
		_open_classes())
	_menu_item("Sandbox", 1).pressed.connect(Game.start_sandbox)
	var settings_btn := _menu_item("Settings", 2)
	_menu_item("Quit", 3).pressed.connect(func(): get_tree().quit())
	_set_hot(0)

	if Game.best_floor > 0:
		var best := _label("Deepest: floor %d  ·  level %d" % [Game.best_floor, Game.best_level], Game.FONT_SMALL, C_DIM)
		best.set_anchors_preset(PRESET_BOTTOM_LEFT)
		best.position = Vector2(40, -24)
		best.grow_vertical = GROW_DIRECTION_BEGIN
		add_child(best)
	_build_dev_row()
	# the room and its enemy stay put; only this layer swaps for the class picker
	_home = Control.new()
	_home.set_anchors_preset(PRESET_FULL_RECT)
	_home.mouse_filter = MOUSE_FILTER_IGNORE
	var home_nodes := get_children().slice(home_from)
	add_child(_home)
	for n in home_nodes:
		n.reparent(_home, false)

	_settings = SettingsPanel.new()
	add_child(_settings)
	settings_btn.pressed.connect(_settings.open)
	_build_class_picker()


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
		e.position = at
		var fwd: Vector3 = e.model.forward if e.model else Vector3(0, 0, 1)
		var to_cam := CAM_POS - at
		e.rotation.y = atan2(to_cam.x, to_cam.z) - atan2(fwd.x, fwd.z) + TURN * (1.0 if i % 2 == 0 else -0.6)
		e.set_meta("home", at)
		e.set_meta("phase", randf() * TAU)
		e.set_meta("hover", HOVER[i % HOVER.size()])
		e.set_meta("kind", kind)
		e.set_meta("side", 1.0 if i % 2 == 0 else -0.6)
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
	"sentry": {"roam": 0.0, "speed": 0.0, "chance": 0.35, "moves": [["charge_bolt", 1.2, "Bolt"], ["charge_fan", 1.6, "Laser"], ["charge_fan", 1.2, "Shockwave"]]},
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
				_mound(e, at, step, 0.0, delta)
				if d.length() < 0.05 or left <= 0.0:
					act = "rumble"
					left = DIG_RUMBLE
					e.play_anim("tunnel", 2.2)
			"rumble":
				_mound(e, at, Vector3.ZERO, clampf(1.0 - left / DIG_RUMBLE, 0.0, 1.0), delta)
				if left <= 0.0:
					act = "erupt"
					left = DIG_UP
					_go_under(e, false)
					e.rotation.y = _face_yaw(e, _cam_dir(at))  # it comes up already facing you
					e.play_anim("erupt", 1.0, true)
					e.set_meta("pop", 0.0)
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
		_pop_mound(e, delta)
		var y := 0.0
		if e.flying:
			y = float(e.get_meta("hover")) + sin(_t * 1.9 + float(e.get_meta("phase"))) * 0.15
		e.position = Vector3(at.x, y, at.z)
		if e._shadow:
			e._shadow.global_position = Vector3(at.x, 0.02, at.z)


func _face_yaw(e: Enemy, dir: Vector3) -> float:
	var fwd: Vector3 = e.model.forward if e.model else Vector3(0, 0, 1)
	return atan2(dir.x, dir.z) - atan2(fwd.x, fwd.z)


## Under the floor only the sand mound shows, as in game (AbBurrow).
func _go_under(e: Enemy, under: bool) -> void:
	if e.model:
		e.model.hidden = under
	if e._shadow:
		e._shadow.visible = not under


## The mound of sand over the tunnelling Burrower (AbBurrow's mesh and its heap's sand): long and low along its
## way while it travels, swelling round and trembling (k 0..1) before it bursts up.
func _mound(e: Enemy, at: Vector3, step: Vector3, k: float, delta: float) -> void:
	var mi: MeshInstance3D = e.get_meta("mound") if e.has_meta("mound") else null
	if mi == null:
		mi = MeshInstance3D.new()
		mi.mesh = AbBurrow._mound_mesh()
		var hump := e.model.find_child("Hump", true, false) as MeshInstance3D if e.model else null
		if hump and hump.mesh:
			mi.material_override = hump.get_active_material(0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stage.add_child(mi)
		e.set_meta("mound", mi)
		e.set_meta("mound_r", 0.8)
	var r := lerpf(float(e.get_meta("mound_r")), lerpf(0.8, 1.6, k * k * (3.0 - 2.0 * k)), minf(delta * 10.0, 1.0))
	e.set_meta("mound_r", r)
	var shake := 0.03 * k * sin(_t * 60.0)
	mi.position = at + Vector3(shake, -0.02, shake * 0.7)
	if step.length() > 0.001 and k <= 0.0:
		mi.basis = Basis.looking_at(step.normalized(), Vector3.UP)
	var length := lerpf(AbBurrow.MOUND_LEN, r * 2.0, k) if k > 0.0 else AbBurrow.MOUND_LEN
	mi.scale = Vector3(r, lerpf(AbBurrow.MOUND_H, 0.45, k) * (1.0 + 0.08 * sin(_t * 13.0)), length * 0.5)


## As it bursts up, the mound flattens out round it and goes.
func _pop_mound(e: Enemy, delta: float) -> void:
	if not e.has_meta("pop"):
		return
	var mi: MeshInstance3D = e.get_meta("mound") if e.has_meta("mound") else null
	var u := clampf((float(e.get_meta("pop")) + delta) / AbBurrow.POP_TIME, 0.0, 1.0)
	e.set_meta("pop", float(e.get_meta("pop")) + delta)
	if mi:
		var r := float(e.get_meta("mound_r"))
		mi.scale = Vector3(r * (1.0 + 0.25 * u), 0.45 * (1.0 - u) + 0.001, r * (1.0 + 0.25 * u))
	if u >= 1.0:
		if mi:
			mi.queue_free()
		e.remove_meta("mound")
		e.remove_meta("pop")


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
			FX.dust_ring(_stage, origin, 1.0)
			FX.debris(_stage, origin + Vector3.UP * 0.3, SandWave.SAND, 22, 4.5, 0.18, -10.0, 0.7)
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


# ---------------- home menu ----------------

func _menu_item(text: String, i: int) -> Button:
	var b := _flat_button(Vector2(150, 18))
	b.position = Vector2(30, 128 + i * 19)
	add_child(b)
	var bar := TextureRect.new()
	bar.texture = _bar_tex()
	bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bar.size = Vector2(110, 15)
	bar.position = Vector2(-6, 1)
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(bar)
	var edge := ColorRect.new()
	edge.color = C_GOLD
	edge.size = Vector2(1, 15)
	edge.mouse_filter = MOUSE_FILTER_IGNORE
	bar.add_child(edge)
	var l := _label(text, Game.FONT_BODY, C_TEXT)
	l.position = Vector2(4, -3)
	b.add_child(l)
	var mark := _label("◆", Game.FONT_SMALL, C_MARK)
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(mark)
	b.mouse_entered.connect(func(): _set_hot(i))
	_items.append({"label": l, "bar": bar, "mark": mark})
	return b


func _set_hot(i: int) -> void:
	_hot = i
	for k in _items.size():
		var it: Dictionary = _items[k]
		var on := k == i
		(it.bar as Control).visible = on
		(it.mark as Control).visible = on
		var l := it.label as Label
		l.position.x = 10.0 if on else 4.0
		var mark := it.mark as Control
		var lh := l.get_minimum_size()
		mark.position = Vector2(l.position.x + lh.x + 4, l.position.y + (lh.y - mark.get_minimum_size().y) * 0.5)
		if on:
			l.material = _gold_mat(l)
		else:
			l.material = null
			l.add_theme_color_override("font_color", C_TEXT.darkened(0.12))


## Bottom right: "Developer run: floor < 5 >" starts a run on any floor with a typical build (best-run records off).
func _build_dev_row() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	row.grow_horizontal = GROW_DIRECTION_BEGIN
	row.grow_vertical = GROW_DIRECTION_BEGIN
	row.position = Vector2(-16, -12)
	add_child(row)
	var go := _text_button("Developer run:  floor", Game.FONT_SMALL, C_DIM)
	go.pressed.connect(func():
		Game.dev_floor = _dev_floor
		Game.dev_start = true
		_open_classes())
	row.add_child(go)
	var less := _text_button("<", Game.FONT_SMALL, C_DIM)
	less.pressed.connect(func(): _step_dev(-1))
	row.add_child(less)
	_dev_label = _label(str(_dev_floor), Game.FONT_SMALL, C_TEXT)
	_dev_label.custom_minimum_size.x = 10
	_dev_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_dev_label)
	var more := _text_button(">", Game.FONT_SMALL, C_DIM)
	more.pressed.connect(func(): _step_dev(1))
	row.add_child(more)


func _step_dev(d: int) -> void:
	_dev_floor = clampi(_dev_floor + d, 1, LevelTheme.LAST_FLOOR)
	_dev_label.text = str(_dev_floor)


# ---------------- class picker ----------------

## Start Run -> pick a class (decides your off-hand, passive and starting kit). Full screen and mouse-blocking,
## so the controller's menu selection treats it as the top menu.
func _build_class_picker() -> void:
	_classes = Control.new()
	_classes.set_anchors_preset(PRESET_FULL_RECT)
	_classes.mouse_filter = MOUSE_FILTER_STOP
	_classes.visible = false
	add_child(_classes)
	_add_shade(Vector2(0, 0), Vector2(1, 0), 0.45, Color(0, 0, 0, 0.75), PRESET_LEFT_WIDE, Vector2(220, 0), _classes)
	_add_shade(Vector2(1, 0), Vector2(0, 0), 0.5, Color(0, 0, 0, 0.8), PRESET_RIGHT_WIDE, Vector2(240, 0), _classes)
	_add_shade(Vector2(0, 0), Vector2(0, 1), 0.6, Color(0, 0, 0, 0.6), PRESET_TOP_WIDE, Vector2(0, 50), _classes)

	var back := _text_button("< Back", Game.FONT_BODY, C_TEXT)
	back.position = Vector2(16, 8)
	back.pressed.connect(_close_classes)
	_classes.add_child(back)
	var head := _label("Choose your class", Game.FONT_TITLE, C_TEXT)
	head.set_anchors_preset(PRESET_CENTER_TOP)
	head.grow_horizontal = GROW_DIRECTION_BOTH
	head.position.y = 6
	_classes.add_child(head)

	var i := 0
	for id in ItemDB.CLASSES:
		var c: Dictionary = ItemDB.CLASSES[id]
		var b := _flat_button(Vector2(140, 36))
		b.position = Vector2(14, 66 + i * 40)
		_classes.add_child(b)
		var bar := TextureRect.new()
		bar.texture = _bar_tex()
		bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bar.size = Vector2(130, 36)
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(bar)
		var edge := ColorRect.new()
		edge.color = C_GOLD
		edge.size = Vector2(1, 36)
		edge.mouse_filter = MOUSE_FILTER_IGNORE
		bar.add_child(edge)
		var name_l := _label(String(c.name), Game.FONT_HEAD, C_TEXT)
		name_l.position = Vector2(8, -4)
		b.add_child(name_l)
		var off := _label("Off-hand: " + String(c.offhand), Game.FONT_SMALL, C_DIM)
		off.position = Vector2(9, 22)
		b.add_child(off)
		var locked: bool = c.get("locked", false)
		if locked:
			off.text = "Coming next"
		# a click picks the class (hovering only lights the name), so moving the mouse across the list
		# toward the details never switches class
		b.mouse_entered.connect(func(): _hover_class(id, true))
		b.mouse_exited.connect(func(): _hover_class(id, false))
		b.pressed.connect(func(): _select_class(id))
		_class_rows.append({"id": id, "name": name_l, "bar": bar, "off": off})
		i += 1

	# right-hand details
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 4)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -214
	panel.offset_right = -14
	panel.offset_top = 56
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	_classes.add_child(panel)
	_class_desc = _label("", Game.FONT_BODY, C_TEXT)
	_class_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_desc.custom_minimum_size.x = 200
	panel.add_child(_class_desc)
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.05, 0.03, 0.85)
	sb.border_color = C_GOLD
	sb.set_border_width_all(1)
	sb.set_content_margin_all(5)
	box.add_theme_stylebox_override("panel", sb)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 1)
	box.add_child(pv)
	_passive_name = _label("", Game.FONT_HEAD, C_GOLD)
	pv.add_child(_passive_name)
	_passive_text = _label("", Game.FONT_BODY, C_TEXT)
	_passive_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_passive_text.custom_minimum_size.x = 188
	pv.add_child(_passive_text)
	var starts := _label("Starts with", Game.FONT_SMALL, C_DIM)
	panel.add_child(starts)
	# two columns, so the kit fits above Descend at the larger text sizes
	_kit_box = GridContainer.new()
	_kit_box.columns = 2
	_kit_box.add_theme_constant_override("h_separation", 8)
	_kit_box.add_theme_constant_override("v_separation", 2)
	panel.add_child(_kit_box)

	_descend = _flat_button(Vector2(150, 24))
	var dn := StyleBoxFlat.new()
	dn.bg_color = Color(0.1, 0.08, 0.2, 0.92)
	dn.border_color = C_GOLD
	dn.set_border_width_all(1)
	var dh := dn.duplicate() as StyleBoxFlat
	dh.bg_color = Color(0.2, 0.13, 0.08, 0.95)
	dh.border_color = C_MARK
	_descend.add_theme_stylebox_override("normal", dn)
	_descend.add_theme_stylebox_override("hover", dh)
	_descend.add_theme_stylebox_override("pressed", dh)
	_descend.add_theme_stylebox_override("disabled", dn)
	_descend.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	_descend.grow_horizontal = GROW_DIRECTION_BEGIN
	_descend.grow_vertical = GROW_DIRECTION_BEGIN
	_descend.position = Vector2(-160, -36)
	_descend.pressed.connect(func():
		if not ItemDB.CLASSES[_class_id].get("locked", false):
			Game.start_run_as(_class_id))
	_classes.add_child(_descend)
	_descend_label = _label("", Game.FONT_BODY, C_TEXT)
	_descend_label.set_anchors_preset(PRESET_FULL_RECT)
	_descend_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_descend_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_descend.add_child(_descend_label)
	_tip = HoverTip.new()
	_classes.add_child(_tip)
	_select_class(ItemDB.CLASSES.keys()[0])


## The room and its enemy stay; the title and menu fade out as the class picker fades in, and back.
func _open_classes() -> void:
	_swap(_home, _classes)


func _close_classes() -> void:
	_tip.hide_tip()
	_swap(_classes, _home)


func _swap(out: Control, into: Control) -> void:
	if _fade:
		_fade.kill()
	if not into.visible:
		into.modulate.a = 0.0
		into.visible = true
	_fade = create_tween().set_parallel()
	_fade.tween_property(out, "modulate:a", 0.0, FADE_TIME)
	_fade.tween_property(into, "modulate:a", 1.0, FADE_TIME)
	_fade.chain().tween_callback(func(): out.visible = false)


## A class name under the cursor brightens; only a click selects it.
func _hover_class(id: String, on: bool) -> void:
	for row in _class_rows:
		if row.id == id and id != _class_id:
			(row.name as Label).add_theme_color_override("font_color", C_TEXT if on else C_TEXT.darkened(0.15))


func _select_class(id: String) -> void:
	if id == _class_id:
		return
	_class_id = id
	if _tip:
		_tip.hide_tip()
	var c: Dictionary = ItemDB.CLASSES[id]
	var kit_items := ItemDB.starting_kit(id)
	for row in _class_rows:
		var on: bool = row.id == id
		(row.bar as Control).visible = on
		var n := row.name as Label
		n.add_theme_font_size_override("font_size", Game.FONT_HEAD)      # selection shows by gold and the bar
		n.material = _gold_mat(n) if on else null
		if not on:
			n.add_theme_color_override("font_color", C_TEXT.darkened(0.15))
		(row.off as Label).add_theme_color_override("font_color", C_TEXT if on else C_DIM)
		(row.off as Label).position.y = 22.0 if on else 18.0
	_class_desc.text = String(c.desc)
	var passive := String(c.passive)
	var cut := passive.find(":")
	_passive_name.text = passive.substr(0, cut) if cut > 0 else "Passive"
	var rest := passive.substr(cut + 1).strip_edges() if cut > 0 else passive
	_passive_text.text = rest.substr(0, 1).to_upper() + rest.substr(1)
	for k in _kit_box.get_children():
		k.queue_free()
	for slot in c.kit:
		var kind: String = ItemDB.SLOT_DEFS[slot].kind
		var t: Dictionary = ItemDB.table_for(kind)
		if not t.has(c.kit[slot]):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		# hover for the item's tooltip, as in the inventory (a controller selects it the same way)
		row.mouse_filter = MOUSE_FILTER_STOP
		var item: Dictionary = kit_items.get(slot, {})
		if not item.is_empty():
			row.mouse_entered.connect(func():
				_tip.show_for(row, ItemDB.tooltip_bb(item, {}, {}, false, true), ItemDB.rarity_color(item)))
		var frame := PanelContainer.new()
		var fs := StyleBoxFlat.new()
		fs.bg_color = Color(0.06, 0.05, 0.1, 0.9)
		fs.border_color = Color(0.36, 0.3, 0.5)
		fs.set_border_width_all(1)
		fs.set_content_margin_all(1)
		frame.add_theme_stylebox_override("panel", fs)
		frame.mouse_filter = MOUSE_FILTER_IGNORE
		var icon := TextureRect.new()
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		var ip := ItemDB.icon_path({"kind": kind, "type": c.kit[slot]})
		if ResourceLoader.exists(ip):
			icon.texture = load(ip)
		icon.custom_minimum_size = Vector2(16, 16)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		frame.add_child(icon)
		row.add_child(frame)
		var nl := _label(String(t[c.kit[slot]].name), Game.FONT_BODY, C_TEXT)
		nl.custom_minimum_size.x = 72
		nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(nl)
		_kit_box.add_child(row)
	var locked: bool = c.get("locked", false)
	_descend.disabled = locked
	_descend_label.text = "Coming next" if locked else "Descend as " + String(c.name)
	_descend_label.material = null if locked else _gold_mat(_descend_label)


## Back (Esc, or B on a controller) closes the class picker.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quit") and _classes.visible and not _settings.visible:
		_close_classes()
		get_viewport().set_input_as_handled()


# ---------------- helpers ----------------

## A dark gradient over one edge of the screen so the text reads over the room.
func _add_shade(from: Vector2, to: Vector2, end: float, color: Color, preset: int, min_size: Vector2, parent: Node = self) -> void:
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
	parent.add_child(r)


func _bar_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(C_BAR, 0.55))
	g.set_color(1, Color(C_BAR, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 4
	return gt


func _gold_label(text: String, size: int, at: Vector2) -> Label:
	var l := _label(text, size, C_TEXT)
	l.position = at
	l.material = _gold_mat(l)
	add_child(l)
	return l


## The torch-gold gradient material for a label, spread over its own width.
func _gold_mat(l: Label) -> ShaderMaterial:
	l.add_theme_color_override("font_color", Color.WHITE)
	var m := ShaderMaterial.new()
	m.shader = _gold
	m.set_shader_parameter("width", maxf(l.get_minimum_size().x, 20.0))
	l.resized.connect(func(): m.set_shader_parameter("width", maxf(l.size.x, 20.0)))
	return m


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)          # Game.FONT_* pixels
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	return l


## An invisible button (the art is drawn by its children); still a Button so the controller can select it.
func _flat_button(min_size: Vector2) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.size = min_size
	b.focus_mode = Control.FOCUS_NONE
	for s in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	return b


## A small plain-text button (Back, the developer run row).
func _text_button(text: String, size: int, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", C_MARK)
	b.add_theme_color_override("font_pressed_color", C_MARK)
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	b.add_theme_constant_override("shadow_offset_x", 1)
	b.add_theme_constant_override("shadow_offset_y", 1)
	for s in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxEmpty.new()
		sb.content_margin_left = 2
		sb.content_margin_right = 2
		b.add_theme_stylebox_override(s, sb)
	return b
