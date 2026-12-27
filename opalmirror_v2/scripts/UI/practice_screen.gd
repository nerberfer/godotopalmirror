extends "res://scripts/UI/practice_page.gd"
## The practice arena's enemies: a portrait of each down the left, a row an environment with its bosses apart (Drayton, Dec 24 2026: "the
## enemy menu look needs some work"), and the picked one on the right with how many of it, and the class, weapon and gear you
## fight in. One this save hasn't killed yet is only a dark shape. The portraits are baked from the enemies' own models by
## tools/qa/portraits.gd: run it after changing one's looks. No class_name on purpose: the HUD preloads it.

const FACES := "res://assets/ui/portraits/%s.png"
const TILE := 38.0
const GAP := 2.0
const BOSSES := 126.0            # where the bosses' side starts
const BAND := 61.0               # from one environment to the next
const VIEW := Rect2(264, 22, 188, 106)
const GROUND := {"sandstone": Color(0.34, 0.24, 0.14), "grotto": Color(0.13, 0.27, 0.19), "amethyst": Color(0.27, 0.16, 0.38)}
const C_WAIT := Color(0.5, 0.48, 0.52)      # until the lessons are finished
const C_SHAPE := Color(0.07, 0.05, 0.08)

var foe := ""
var many := 1
var typical := false
var fight_btn: Button
var tiles := {}                  # enemy -> its Button
var less: Button
var more: Button
var gear: Button
var _over := ""                  # the one the mouse is on
var _name: Label
var _where: Label
var _note: Label
var _count: Label
var _count_row: Control
var _stage: SubViewport
var _cam: Camera3D
var _model: Node3D
var _t := 0.0
var _shown := ""                 # who stands in the picture


func _ready() -> void:
	build("Enemies")
	var y := 20.0
	for r: Array in Practice.roster():
		words(String(LevelTheme.THEMES[LevelTheme.for_floor(Practice.floor_of(r[1][0]))].name), Vector2(0, y), Game.FONT_HEAD, MenuArt.C_GOLD)
		words("Bosses", Vector2(BOSSES, y + 3), Game.FONT_SMALL, MenuArt.C_DIM)
		for side in 2:
			for k in (r[side + 1] as Array).size():
				_tile(r[side + 1][k], Vector2(side * BOSSES + k * (TILE + GAP), y + 18.0), GROUND.get(r[0], Color(0.24, 0.2, 0.24)))
		y += BAND
	_tile(Practice.DUMMY, Vector2(0, y + 2.0), Color(0.24, 0.22, 0.22))
	words("Training Dummy", Vector2(TILE + 8, y + 5.0), Game.FONT_BODY)
	words("Takes hits, never fights back", Vector2(TILE + 8, y + 19.0), Game.FONT_SMALL, MenuArt.C_DIM)
	_view()
	_name = words("", Vector2(VIEW.position.x, VIEW.end.y + 2), Game.FONT_HEAD)
	_where = words("", Vector2(VIEW.position.x, VIEW.end.y + 19), Game.FONT_SMALL, MenuArt.C_DIM)
	var at := Vector2(VIEW.position.x, VIEW.end.y + 36.0)
	kit_rows(at)
	_count_row = choice("How many", at + Vector2(0, LINE * 2.0))
	less = _step("<", -1)
	_count = MenuArt.label("1", Game.FONT_BODY)
	_count.custom_minimum_size.x = 14
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	more = _step(">", 1)
	for c: Control in [less, _count, more]:
		_count_row.add_child(c)
	gear = cycle("Gear", at + Vector2(0, LINE * 3.0), func(_by: int): typical = not typical)
	_note = words("", at + Vector2(0, LINE * 4.0 + 1.0), Game.FONT_SMALL, MenuArt.C_DIM)
	fight_btn = MenuArt.text_button("Fight", Game.FONT_TITLE, MenuArt.C_GOLD)
	root.add_child(fight_btn)
	fight_btn.position = Vector2(VIEW.end.x - 48, at.y + LINE * 4.0 - 4.0)
	fight_btn.pressed.connect(func():
		if locked():
			close()
			get_tree().call_group("HUD", "show_lessons")
		elif foe == Practice.DUMMY and Challenge.on_dummy() != "":      # (the missions stay up until all are finished)
			Game.practice_challenge(Challenge.on_dummy(), cls, head)
		elif Practice.known(foe):
			Game.practice_fight(foe, many, typical, cls, head))


## The lessons come first (Drayton, Dec 24 2026: "finishing the combat lessons should be a prerequisite to being able to fight
## enemies in the practice arena"). The dummy is always there to hit.
func locked() -> bool:
	return foe != Practice.DUMMY and Challenge.left() > 0


func _step(text: String, by: int) -> Button:
	var b := MenuArt.text_button(text, Game.FONT_BODY, MenuArt.C_TEXT)
	b.pressed.connect(func():
		many = clampi(many + by, 1, Practice.MANY)
		show_all())
	return b


func _tile(id: String, at: Vector2, ground: Color) -> void:
	var b := MenuArt.flat_button(Vector2.ONE * TILE)
	b.focus_mode = Control.FOCUS_NONE
	root.add_child(b)
	b.position = at
	var back := Control.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.size = Vector2.ONE * TILE
	back.draw.connect(func():
		var on := id == foe
		var lit := 1.0 if Practice.known(id) else 0.55
		back.draw_rect(Rect2(Vector2.ZERO, back.size), ground * Color(lit * 0.6, lit * 0.6, lit * 0.6))
		back.draw_circle(Vector2(TILE * 0.5, TILE * 0.6), TILE * 0.38, ground * Color(lit, lit, lit, 0.9))
		if on or id == _over:                          # (over the picture, so nothing hangs outside)
			back.draw_rect(Rect2(0.5, 0.5, TILE - 1, TILE - 1), MenuArt.C_MARK if on else MenuArt.C_DIM, false, 1.0)
		else:
			back.draw_rect(Rect2(0.5, 0.5, TILE - 1, TILE - 1), Color(0, 0, 0, 0.6), false, 1.0))
	b.add_child(back)
	var pic := TextureRect.new()
	pic.texture = load(FACES % id) if ResourceLoader.exists(FACES % id) else null
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.position = Vector2.ONE
	pic.size = Vector2.ONE * (TILE - 2.0)
	b.add_child(pic)
	b.pressed.connect(pick.bind(id))
	b.mouse_entered.connect(_hover.bind(id))
	b.mouse_exited.connect(_hover.bind(""))
	b.set_meta("back", back)
	b.set_meta("pic", pic)
	tiles[id] = b


## The one under the mouse says its name, and the picked one again after it.
func _hover(id: String) -> void:
	_over = id
	show_all()


## The picked enemy itself, turning slowly in a room of its own.
func _view() -> void:
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", MenuArt.box(0))
	frame.position = VIEW.position
	frame.size = VIEW.size
	root.add_child(frame)
	_stage = SubViewport.new()
	_stage.size = Vector2i(VIEW.size) * 2
	_stage.own_world_3d = true
	_stage.transparent_bg = true
	_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.6, 0.72)
	env.environment.ambient_light_energy = 0.55
	_stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.5
	sun.rotation = Vector3(-0.8, 0.6, 0)
	_stage.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 32.0
	_stage.add_child(_cam)
	var pic := TextureRect.new()
	pic.texture = _stage.get_texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.position = Vector2.ONE
	pic.size = VIEW.size - Vector2.ONE * 2.0
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)


## On whoever you last fought here, else the first you can.
func open() -> void:
	visible = true
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	take_yours()
	var last: Dictionary = Game.get_meta("practice_last", {})
	many = last.get("many", 1)
	typical = last.get("typical", false)
	var first := String(last.get("foe", ""))
	for id: String in tiles:
		if (first == "" or last.has("challenge")) and Practice.known(id):
			first = id
			break
	pick(first if first != "" and Challenge.left() == 0 else Practice.DUMMY)
	Game.pad.select_control.call_deferred(tiles[foe])


func close() -> void:
	super()
	_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED


func pick(id: String) -> void:
	foe = id
	show_all()
	_stand(id)


func show_all() -> void:
	cls_btn.text = ItemDB.CLASSES[cls].name
	head_btn.text = ItemDB.HEADS[head].name
	for id: String in tiles:
		(tiles[id].get_meta("back") as Control).queue_redraw()
		(tiles[id].get_meta("pic") as Control).modulate = C_SHAPE if not Practice.known(id) else C_WAIT if id != Practice.DUMMY and Challenge.left() > 0 else Color.WHITE
	var says := _over if _over != "" else foe
	_name.text = Practice.name_of(says) if Practice.known(says) else "Unknown"
	_where.text = ("Boss of floor %d" if says.ends_with("_boss") else "From floor %d") % Practice.floor_of(says)
	if says == Practice.DUMMY:
		_where.text = "Takes hits, never fights back"
	elif not Practice.known(says):
		_where.text += ". Beat it in a run first"
	var known := Practice.known(foe)
	var lone := Practice.lone(foe)
	for row: Control in [_count_row, less, more]:
		row.modulate.a = 0.35 if lone or not known else 1.0
	less.disabled = lone
	more.disabled = lone
	_count.text = "1" if lone else str(many)
	gear.text = "Typical" if typical else "Starting"
	_note.text = "Gear and enemy of floor %d" % (Practice.floor_of(foe) if typical else 1)
	var wait := locked()
	if wait:
		_note.text = "Finish the lessons first: %d of %d" % [Challenge.all() - Challenge.left(), Challenge.all()]
	_note.add_theme_color_override("font_color", MenuArt.C_MARK if wait else MenuArt.C_DIM)
	fight_btn.text = "Lessons" if wait else "Fight"
	fight_btn.reset_size()
	fight_btn.position.x = VIEW.end.x - fight_btn.size.x
	fight_btn.modulate.a = 1.0 if known or wait else 0.25
	fight_btn.disabled = not known and not wait


func _stand(id: String) -> void:
	if _model and _shown == id:
		return
	_shown = id
	if _model:
		_model.queue_free()
	_model = Node3D.new()
	_stage.add_child(_model)
	var e: Enemy = Practice.scene_of(id).instantiate()
	_model.add_child(e)
	e.remove_from_group("Enemy")
	e.make_dummy()
	e.set_physics_process(false)
	e.set_process(false)
	e.position = Vector3.ZERO
	if e._shadow:
		e._shadow.visible = false
	e.face_lock = Vector3.BACK                          # (a model turns to the player by itself: here, to you)
	if e.model:
		e.model._face(true, 0.0)
	e.play_anim(e.idle_anim)
	_model.visible = false
	_t = 0.0
	for i in 2:                                         # (what hangs from its bones follows them a frame later)
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if not is_instance_valid(e) or e.is_queued_for_deletion() or id != _shown:
		return
	if not Practice.known(id):
		var dark := StandardMaterial3D.new()
		dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dark.albedo_color = Color(0.2, 0.17, 0.22)
		for gi: GeometryInstance3D in e.find_children("*", "GeometryInstance3D", true, false):
			gi.material_override = dark
			if gi is MeshInstance3D and gi.mesh is PlaneMesh:      # (the sand round a burrower, only a square like this)
				gi.visible = false
	var box := Hub.posed_box(e, id.begins_with("burrower"))
	var mid := e.transform * box.get_center()
	mid = Vector3(0, mid.y, 0)
	var half := Vector2(maxf(box.size.x, box.size.z * 0.7), box.size.y) * 0.5
	var far := maxf(half.y, half.x * _stage.size.y / _stage.size.x) * 1.2 / tan(deg_to_rad(_cam.fov * 0.5)) + box.size.z * 0.4
	_cam.position = mid + Vector3(0, far * 0.12, far)
	_cam.look_at(mid)
	_model.visible = true


func _process(delta: float) -> void:
	if visible and _model:
		_t += delta
		(_model.get_child(0) as Enemy).face_lock = Vector3.BACK.rotated(Vector3.UP, 0.45 * sin(_t * 0.6))
