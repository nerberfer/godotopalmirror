extends SceneTree
## Makes the menus' item pictures (assets/ui/items/<kind>_<type>.png, with _rough, _steel or _relic for the kinds that
## look by their rarity: ItemDB.LOOKED) from the game's own 3D models: every item ItemDB
## knows, empty flasks, the healing draught and the merchant's order. Run it again whenever a model changes
## (weapon heads, shafts, gems, shield parts, staffs, hooks, wares.glb), then --import.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 320x180 --fixed-fps 60 -s tools/ui/item_pictures.gd
## ONLY=head,gem makes just those kinds. PARTS=loosed_edge,domino makes just those named parts' (part_<id>.png; PARTS=all: every one with
## a model of its own). OUT=<folder> writes somewhere else.
const KINDS := ["head", "haft", "pommel", "gem", "armor", "boots", "face", "rim", "emblem", "hook", "chain", "glove", "staff", "scroll", "flask"]
const SHOT := 1024              # drawn this big, then shrunk: smooth edges without the outline going thin
const SIZE := 192
const EDGE := 6                 # empty pixels left round the item
const HAFT_SKIP := 0.13
const HAFT_PART := 0.5         # ... and of a named shaft's
const STAFF_PART := 0.46        # of a staff's length is shown
## How far each kind is turned to the side, in degrees.
const YAW := {"head": -28.0, "gem": 18.0, "pommel": 12.0, "armor": -24.0, "boots": -22.0, "face": -26.0, "rim": -26.0, "emblem": -20.0, "hook": -20.0,
	"glove": -20.0, "flask": -15.0, "potion": -15.0, "order": -30.0}
## Long thin heads lie across the corner, so they fill the picture (degrees).
const LEAN := {"head_pick": 38.0, "head_spear": -42.0, "head_sickle": -14.0}
## Dark iron and wood are lifted, so they read on a dark slot (1 = as lit).
const LIFT := {"gem": 0.78, "head": 0.66, "haft": 0.72, "staff": 0.75, "hook": 0.8, "chain": 0.75, "glove": 0.85}

var _wares
var _db
var _queue: Array = []
var _view: SubViewport
var _pivot: Node3D
var _f := 0
var _i := -1


func _process(_d: float) -> bool:
	_f += 1
	if _f < 3:
		return false
	if _f == 3:
		_setup()
		return false
	match (_f - 4) % 3:
		0:
			_i += 1
			if _i >= _queue.size():
				print("ITEM PICTURES ", _queue.size())
				quit()
				return true
			for c in _pivot.get_children():
				c.free()
			_pivot.add_child(_model(_queue[_i]))
			_pivot.rotation_degrees = Vector3(14 if _queue[_i][0] == "order" else 8, YAW.get(_queue[_i][0], 0.0), LEAN.get("%s_%s" % [_queue[_i][0], _queue[_i][1]], 0.0))
		2:
			_save(_queue[_i])
	return false


func _model(q: Array) -> Node3D:
	if q[0] == "order":
		var p: Node3D = load("res://assets/models/props/package.glb").instantiate()
		Outline.apply(p)
		var box := AABB()
		for m: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
			var x := Transform3D.IDENTITY
			var n: Node = m
			while n != p:
				x = (n as Node3D).transform * x
				n = n.get_parent()
			var b := x * m.mesh.get_aabb()
			box = b if box.size == Vector3.ZERO else box.merge(b)
		var k := 0.55 / maxf(box.size.x, box.size.y)
		p.scale = Vector3.ONE * k
		p.position = -box.get_center() * k
		return p
	var it: Node3D = _wares.loose(q[0], q[1], q[3], 0.12, q[4] if q.size() > 4 else "")
	if q[0] in ["flask", "potion"]:                  # (tipped a little, so the liquid's top shows)
		_wares.FlaskModel.set_all(it, "still", 1.0)
	if q[2]:
		_wares.drain(it)
		_wares.FlaskModel.set_all(it, "body", 0.5)      # (clear glass is lost at the size the HUD draws it)
	return it


func _save(q: Array) -> void:
	var img := _view.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	var used := img.get_used_rect()
	if used.size.x == 0:
		push_error("nothing drawn for %s" % [q])
		return
	var cut: bool = q[0] == "staff" or q[0] == "haft" and q.size() > 4                # just the head of a staff, its pole running out of the corner
	if cut:
		var side := roundi(maxi(used.size.x, used.size.y) * (STAFF_PART if q[0] == "staff" else HAFT_PART))
		var skip := 0 if q[0] == "staff" else roundi(maxi(used.size.x, used.size.y) * HAFT_SKIP)      # (the bare stub that goes into the head)
		used = Rect2i(used.end.x - side - skip, used.position.y + skip, side, side)
	img = img.get_region(used)
	var k := float(SIZE if cut and q[0] == "haft" else SIZE - EDGE * 2) / maxi(used.size.x, used.size.y)
	img.resize(maxi(roundi(used.size.x * k), 1), maxi(roundi(used.size.y * k), 1), Image.INTERPOLATE_LANCZOS)
	var lift: float = LIFT.get(q[0], 1.0)
	if lift != 1.0:
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(pow(c.r, lift), pow(c.g, lift), pow(c.b, lift), c.a))
	var out := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(0, SIZE - img.get_height()) if cut else (Vector2i(SIZE, SIZE) - img.get_size()) / 2)
	var dir := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "res://assets/ui/items"
	if q.size() > 4:
		out.save_png("%s/part_%s.png" % [dir, q[4]])
		return
	out.save_png("%s/%s%s%s.png" % [dir, q[0], "_" + q[1] if q[1] != "" else "", "_empty" if q[2] else "_" + _db.LOOKS[q[3]] if q[0] in _db.LOOKED else ""])



func _setup() -> void:
	_wares = load("res://scripts/World/ware_model.gd")
	var db = load("res://scripts/Items/item_db.gd")
	_db = db
	_view = SubViewport.new()
	_view.size = Vector2i(SHOT, SHOT)
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_view.add_child(load("res://scripts/UI/item_view.gd").room())
	_pivot = Node3D.new()
	_view.add_child(_pivot)
	var cam := Camera3D.new()
	cam.fov = 20
	cam.position = Vector3(0, 0, 3.0)
	_view.add_child(cam)
	cam.make_current()
	var only := OS.get_environment("ONLY").split(",", false)
	if OS.has_environment("PARTS"):
		var own = load("res://scripts/Visual/part_model.gd")
		var named: Dictionary = db.PartFX.PARTS
		for id: String in named:
			if own.has(id) and (OS.get_environment("PARTS") == "all" or id in OS.get_environment("PARTS").split(",")):
				_queue.append([named[id][0], named[id][1], false, named[id][2], id])
		return
	for k in ["potion", "order"] + KINDS:
		if not only.is_empty() and not k in only:
			continue
		if k in ["potion", "order"]:
			_queue.append([k, "", false, 0])
			continue
		for t in db.table_for(k):
			for r in [0, 1, 3] if k in db.LOOKED else [0]:
				_queue.append([k, t, false, r])
			if k == "flask":
				_queue.append([k, t, true, 0])
