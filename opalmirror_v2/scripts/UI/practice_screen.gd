extends CanvasLayer
## The combat practice menu: every enemy and boss down the left, by environment, and the picked one on the right with how many of
## it, and the class, weapon and gear you fight in. One this save hasn't killed yet is only a dark shape.
## No class_name on purpose: the HUD preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const SIZE := Vector2(452, 252)
const LOOK := {"saturation": 0.3, "tint": Color(0.62, 0.56, 0.54), "left": 0.97, "left_reach": 1.6}
const COL := 124.0
const ROW := 15.0
const VIEW := Rect2(264, 22, 188, 106)
const LINE := 16.0
const C_DARK := Color(0.36, 0.34, 0.4)

var foe := ""
var many := 1
var typical := false
var cls := ""
var head := ""
var fight_btn: Button
var tiles := {}                  # enemy -> its Button
var less: Button
var more: Button
var gear: Button
var cls_btn: Button
var head_btn: Button
var _name: Label
var _where: Label
var _note: Label
var _count: Label
var _count_row: Control
var _stage: SubViewport
var _cam: Camera3D
var _model: Node3D
var _t := 0.0


func _ready() -> void:
	layer = 14
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var back := MenuArt.backdrop(LOOK)
	add_child(back)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(root)
	root.set_anchors_preset(Control.PRESET_CENTER)
	root.offset_left = -SIZE.x * 0.5
	root.offset_top = -SIZE.y * 0.5
	root.offset_right = SIZE.x * 0.5
	root.offset_bottom = SIZE.y * 0.5
	var title := MenuArt.title("Combat Practice", Game.FONT_TITLE)
	title.position = Vector2(0, -6)
	root.add_child(title)
	var out := MenuArt.text_button("Back", Game.FONT_BODY, MenuArt.C_DIM)
	root.add_child(out)
	out.position = Vector2(SIZE.x - 34, -2)
	out.pressed.connect(close)
	var y := 26.0
	for r: Array in Practice.roster():
		var env := MenuArt.label(String(LevelTheme.THEMES[LevelTheme.for_floor(Practice.floor_of(r[1][0]))].name), Game.FONT_HEAD, MenuArt.C_GOLD)
		env.position = Vector2(0, y)
		root.add_child(env)
		var fl := MenuArt.label("Floors %d-%d" % [Practice.floor_of(r[1][0]), Practice.floor_of(r[2][0])], Game.FONT_SMALL, MenuArt.C_DIM)
		root.add_child(fl)
		fl.position = Vector2(COL + 8, y + 3)
		y += 19.0
		for side in 2:
			for k in (r[side + 1] as Array).size():
				_tile(root, r[side + 1][k], Vector2(side * (COL + 4), y + k * ROW))
		y += ROW * 3 + 10.0
	_tile(root, Practice.DUMMY, Vector2(0, y - 2))
	_view(root)
	_name = MenuArt.label("", Game.FONT_HEAD)
	_name.position = Vector2(VIEW.position.x, VIEW.end.y + 2)
	root.add_child(_name)
	_where = MenuArt.label("", Game.FONT_SMALL, MenuArt.C_DIM)
	_where.position = Vector2(VIEW.position.x, VIEW.end.y + 19)
	root.add_child(_where)
	var y0 := VIEW.end.y + 36.0
	cls_btn = _cycle(root, "Class", y0, func(by: int):
		var ids: Array = ItemDB.CLASSES.keys()
		cls = ids[posmod(ids.find(cls) + by, ids.size())]
		head = ItemDB.CLASSES[cls].kit.head)
	head_btn = _cycle(root, "Weapon", y0 + LINE, func(by: int):
		var ids: Array = ItemDB.HEADS.keys()
		head = ids[posmod(ids.find(head) + by, ids.size())])
	_count_row = _choice(root, "How many", y0 + LINE * 2.0)
	less = _step("<", -1)
	_count = MenuArt.label("1", Game.FONT_BODY)
	_count.custom_minimum_size.x = 14
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	more = _step(">", 1)
	for c: Control in [less, _count, more]:
		_count_row.add_child(c)
	gear = _cycle(root, "Gear", y0 + LINE * 3.0, func(_by: int): typical = not typical)
	_note = MenuArt.label("", Game.FONT_SMALL, MenuArt.C_DIM)
	_note.position = Vector2(VIEW.position.x, y0 + LINE * 4.0 + 1.0)
	root.add_child(_note)
	fight_btn = MenuArt.text_button("Fight", Game.FONT_TITLE, MenuArt.C_GOLD)
	root.add_child(fight_btn)
	fight_btn.position = Vector2(VIEW.end.x - 48, y0 + LINE * 4.0 - 4.0)
	fight_btn.pressed.connect(func():
		if Practice.known(foe):
			Game.practice_fight(foe, many, typical, cls, head))


func _choice(root: Control, text: String, y: float) -> HBoxContainer:
	var l := MenuArt.label(text, Game.FONT_BODY, MenuArt.C_DIM)
	l.position = Vector2(VIEW.position.x, y)
	root.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	root.add_child(row)
	row.position = Vector2(VIEW.position.x + 62, y)
	return row


## A value you step through: a click takes the next one, the arrows either way.
func _cycle(root: Control, text: String, y: float, turn: Callable) -> Button:
	var row := _choice(root, text, y)
	var step := func(by: int) -> void:
		turn.call(by)
		_show()
	var back := MenuArt.text_button("<", Game.FONT_BODY, MenuArt.C_TEXT)
	back.pressed.connect(step.bind(-1))
	var b := MenuArt.text_button("", Game.FONT_BODY, MenuArt.C_TEXT)
	b.custom_minimum_size.x = 62
	b.pressed.connect(step.bind(1))
	var on := MenuArt.text_button(">", Game.FONT_BODY, MenuArt.C_TEXT)
	on.pressed.connect(step.bind(1))
	for c: Control in [back, b, on]:
		row.add_child(c)
	return b


func _step(text: String, by: int) -> Button:
	var b := MenuArt.text_button(text, Game.FONT_BODY, MenuArt.C_TEXT)
	b.pressed.connect(func():
		many = clampi(many + by, 1, Practice.MANY)
		_show())
	return b


func _tile(root: Control, id: String, at: Vector2) -> void:
	var b := MenuArt.flat_button(Vector2(COL, ROW))
	b.focus_mode = Control.FOCUS_NONE
	root.add_child(b)
	b.position = at
	var bar := MenuArt.bar(Vector2(COL - 8, ROW - 1))
	bar.position = Vector2(-4, 0)
	b.add_child(bar)
	var l := MenuArt.label("", Game.FONT_BODY)
	l.position = Vector2(2, -2)
	b.add_child(l)
	b.pressed.connect(pick.bind(id))
	b.mouse_entered.connect(func():
		if Practice.known(id):
			l.add_theme_color_override("font_color", MenuArt.C_MARK))
	b.mouse_exited.connect(_show)
	b.set_meta("bar", bar)
	b.set_meta("label", l)
	tiles[id] = b


## The picked enemy itself, turning slowly in a room of its own.
func _view(root: Control) -> void:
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


func open() -> void:
	visible = true
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var last: Dictionary = Game.get_meta("practice_last", {})
	cls = Game.player_class
	head = Game.practice.head
	many = last.get("many", 1)
	typical = last.get("typical", false)
	var first := String(last.get("foe", ""))
	for id: String in tiles:
		if first == "" and Practice.known(id):
			first = id
	pick(first if first != "" else Practice.DUMMY)
	Game.pad.select_control.call_deferred(tiles[foe])


func close() -> void:
	visible = false
	_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED


func pick(id: String) -> void:
	var other := id != foe
	foe = id
	_show()
	if other or _model == null:
		_stand(id)


func _show() -> void:
	for id: String in tiles:
		var on := id == foe
		(tiles[id].get_meta("bar") as Control).visible = on
		var l := tiles[id].get_meta("label") as Label
		var got := Practice.known(id)
		l.text = Practice.name_of(id) if got else "???"
		l.add_theme_color_override("font_color", MenuArt.C_MARK if on and got else (MenuArt.C_TEXT if got else C_DARK))
	var known := Practice.known(foe)
	var boss := foe.ends_with("_boss")
	var lone := Practice.lone(foe)
	cls_btn.text = ItemDB.CLASSES[cls].name
	head_btn.text = ItemDB.HEADS[head].name
	_name.text = Practice.name_of(foe) if known else "???"
	_where.text = ("Boss of floor %d" if boss else "From floor %d") % Practice.floor_of(foe) if known else "Beat it in a run first"
	if foe == Practice.DUMMY:
		_where.text = "Takes hits, never fights back"
	for row: Control in [_count_row, less, more]:
		row.modulate.a = 0.35 if lone or not known else 1.0
	less.disabled = lone
	more.disabled = lone
	_count.text = "1" if lone else str(many)
	gear.text = "Typical" if typical else "Starting"
	_note.text = "Gear and enemy of floor %d" % (Practice.floor_of(foe) if typical else 1)
	fight_btn.modulate.a = 1.0 if known else 0.25
	fight_btn.disabled = not known


func _stand(id: String) -> void:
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
	if not is_instance_valid(e) or e.is_queued_for_deletion() or id != foe:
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
	var far := maxf(half.y, half.x * VIEW.size.y / VIEW.size.x) * 1.2 / tan(deg_to_rad(_cam.fov * 0.5)) + box.size.z * 0.4
	_cam.position = mid + Vector3(0, far * 0.12, far)
	_cam.look_at(mid)
	_model.visible = true


func _process(delta: float) -> void:
	if visible and _model:
		_t += delta
		(_model.get_child(0) as Enemy).face_lock = Vector3.BACK.rotated(Vector3.UP, 0.45 * sin(_t * 0.6))


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_action_pressed("quit"):
		close()
	get_viewport().set_input_as_handled()              # nothing under it hears the keys
