extends TextureRect
## What you carry, whole, as its real 3D model: the weapon with its head, shaft and pommel, the shield with its face, rim and
## emblem, the staff or the hook (inventory). Drawn once each time it changes, at the screen's own resolution, so it follows
## the models by itself. The items' flat pictures (assets/ui/items) are made in the same light by tools/ui/item_pictures.gd.
## No class_name on purpose: its users preload it.

const WareModel := preload("res://scripts/World/ware_model.gd")
const FILL := 0.96

var _view: SubViewport
var _cam: Camera3D
var _pivot: Node3D
var _shown := ""


func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_view = SubViewport.new()
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_view.add_child(room())
	_pivot = Node3D.new()
	_view.add_child(_pivot)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.position = Vector3(0, 0, 4)
	_view.add_child(_cam)
	_cam.current = true
	texture = _view.get_texture()


## The light items are shown in: a warm key from the upper left, a cool fill and a torch behind.
static func room() -> Node3D:
	var r := Node3D.new()
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.74, 0.9)
	e.ambient_light_energy = 0.75
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.95, 0.9, 0.8)
	sm.sky_horizon_color = Color(0.5, 0.45, 0.5)
	sm.ground_bottom_color = Color(0.12, 0.1, 0.16)
	sky.sky_material = sm
	e.sky = sky
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	we.environment = e
	r.add_child(we)
	for l: Array in [[Vector3(-42, -38, 0), Color(1.0, 0.9, 0.76), 1.55], [Vector3(-15, 60, 0), Color(0.6, 0.72, 1.0), 0.8],
			[Vector3(-30, 165, 0), Color(1.0, 0.8, 0.6), 1.2]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_color = l[1]
		d.light_energy = l[2]
		r.add_child(d)
	return r


## The weapon you hold; nothing without a head or a shaft.
func show_weapon(gear: Dictionary) -> void:
	var head = gear.get("head")
	var haft = gear.get("haft")
	if head == null or haft == null:
		_show("", null)
		return
	var gem: String = gear.gem.type if gear.get("gem") != null else ""
	var pommel = gear.get("pommel")
	_show("weapon|%s|%s|%s|%s|%s|%s|%s|%s" % [head.get("part", ""), haft.get("part", ""), head.type, ItemDB.look_of(head), haft.type, ItemDB.look_of(haft), gem, "" if pommel == null else pommel.type + pommel.get("part", "")],
			func(): return WareModel.weapon(head, haft, gem, pommel), Vector3(0, -30, -76), 1.5)


## What your class holds in its other hand.
func show_offhand(gear: Dictionary) -> void:
	var parts: Array = []
	for k in ["face", "rim", "emblem", "staff", "hook"]:
		if gear.get(k) != null:
			parts.append([k, gear[k].type, ItemDB.LOOKS.find(ItemDB.look_of(gear[k])), gear[k].get("part", "")])
	if parts.is_empty():
		_show("", null)
		return
	var turn := Vector3(6, -24, 0)
	match parts[0][0]:
		"staff": turn = Vector3(0, -20, -10)
		"hook": turn = Vector3(-90, 90, 0)
	var gem: String = gear.sgem.type if gear.get("sgem") != null else ""
	_show(str(parts) + gem, func() -> Node3D:
		var n := Node3D.new()
		for p in parts:
			n.add_child(WareModel.raw(p[0], p[1], p[2], gem != "" and gear.get("emblem") == null, p[3]))
		Weapon3D.set_gems(n, gem)
		return n, turn)


func _show(what: String, make, turn := Vector3.ZERO, light := 1.0) -> void:
	visible = make != null
	var px := Vector2i((size * get_viewport().get_screen_transform().get_scale().x).ceil()).max(Vector2i(2, 2))
	if what == _shown and _view.size == px:
		return
	_shown = what
	_view.size = px
	for c in _pivot.get_children():
		_pivot.remove_child(c)
		c.queue_free()
	if make == null:
		return
	var it: Node3D = make.call()
	_pivot.add_child(it)
	it.rotation_degrees = turn
	if light != 1.0:                                      # dark iron, lifted to read on a dark menu
		WareModel.tint(it, Color(light, light, light))
	var box := _bounds(it)
	it.position = -Vector3(box.get_center().x, box.get_center().y, 0.0)
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.size = maxf(maxf(box.size.y, box.size.x * px.y / float(px.x)) / FILL, 0.01)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## How much of the view it covers.
static func _bounds(it: Node3D) -> AABB:
	var box := AABB()
	for mi: MeshInstance3D in it.find_children("*", "MeshInstance3D", true, false):
		if mi.name == Outline.NODE_NAME:
			continue
		var x := mi.transform
		var p: Node = mi.get_parent()
		while p != it:
			x = (p as Node3D).transform * x
			p = p.get_parent()
		x = Transform3D(it.basis, Vector3.ZERO) * x
		for s in mi.mesh.get_surface_count():
			if Outline._is_hull(mi.mesh.surface_get_material(s)):
				continue
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				box = AABB(x * v, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(x * v)
	return box
