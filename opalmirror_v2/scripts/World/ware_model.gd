extends RefCounted
## A 3D model of any item: hung up as goods (`build`: the merchant's cloak shows what he is really selling), lying about to be
## picked up (`loose`: potions and part drops) or in your hand (`raw`: the flask).
## Weapon heads, shafts, shield parts, staffs and hooks are the models you fight with; everything that had only an icon
## (gems, armour, boots, chains, gloves, scrolls) is in wares.glb, a node per item named like its picture
## (tools/models/wares_rig.py); flasks and the healing draught are built in code (flask_model.gd).
## No class_name on purpose: its users preload it.

const WARES := preload("res://assets/models/props/wares.glb")
const FlaskModel := preload("res://scripts/World/flask_model.gd")
const SHIELD := "res://assets/models/shield/shield_%s_%s.glb"
const STAFF := "res://assets/models/staff/staff_%s.glb"
const LAUNCHER := "res://assets/models/hands/hand_grappler_l.glb"
## The room an item has, width and height in metres, and how much it may be blown up to fill it.
const ROOM := Vector2(0.34, 0.46)
const SIDE := 0.175                           # ... and never further than this to one side: the cloak clears that much (merchant_rig.py, HALF)
const ROOMS := {"haft": Vector2(0.3, 0.66), "staff": Vector2(0.3, 0.7), "gem": Vector2(0.17, 0.25), "potion": Vector2(0.2, 0.29),
	"flask": Vector2(0.22, 0.3), "emblem": Vector2(0.32, 0.36), "hook": Vector2(0.24, 0.32), "chain": Vector2(0.28, 0.32), "glove": Vector2(0.24, 0.36)}
const GROW := 1.45
const GROWS := {"hook": 2.4}
## Lying about: the longer side of an item, and how much it may be blown up.
const LOOSE := 0.5
const LOOSE_SIZE := {"haft": 0.72, "staff": 0.85, "gem": 0.34, "potion": 0.42, "flask": 0.42}
const LOOSE_GROW := 3.0
const LEAN := {"haft": Vector3(0, 0, -40), "staff": Vector3(0, 0, -40)}
## How far each kind is turned (degrees) before it's hung.
const TURN := {"hook": Vector3(-90, 90, 0), "haft": Vector3(0, 0, 4), "staff": Vector3(0, 0, -4),
	"head_hatchet": Vector3(0, 0, 24), "head_sickle": Vector3(0, 0, 14)}


## An offer of the shop's as a model hanging from its origin, its back on the plane z = 0; null for a service.
static func for_offer(offer: Dictionary) -> Node3D:
	match offer.type:
		"part": return build(offer.item.kind, offer.item.type)
		"potion": return build("potion", "")
	return null


## The item hanging from its origin, its back on the plane z = 0.
static func build(kind: String, type: String) -> Node3D:
	var item := _parts(kind, type)
	_fit(item, kind, type)
	return _dress(item)


## The item floating round its origin, to turn about Y. glow: how much of its own colour it gives off, so it reads in the dark
## as the unlit sprites did.
static func loose(kind: String, type: String, glow := 0.3) -> Node3D:
	var item := _parts(kind, type)
	var turn := Basis.from_euler(LEAN.get(kind, TURN.get(kind + "_" + type, TURN.get(kind, Vector3.ZERO))) * (PI / 180.0))
	var box := AABB()
	for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		var b := Transform3D(turn, Vector3.ZERO) * _within(item, mi) * mi.mesh.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	var k := minf(LOOSE_SIZE.get(kind, LOOSE) / maxf(box.size.x, box.size.y), LOOSE_GROW)
	for c: Node3D in item.get_children():
		c.transform = Transform3D(Basis.from_scale(Vector3.ONE * k), -box.get_center() * k) * Transform3D(turn, Vector3.ZERO) * c.transform
	return _dress(item, glow)


## The item as it was modelled, life size.
static func raw(kind: String, type: String) -> Node3D:
	return _dress(_parts(kind, type))


## A whole weapon, its head on its shaft, life size and centred.
static func weapon(head: String, haft: String) -> Node3D:
	var pool: String = Weapon3D.POOL.get(head, "short")
	var own := Weapon3D.DIR + "haft_%s_%s.glb" % [pool, haft]
	var item := Node3D.new()
	_put(item, own if ResourceLoader.exists(own) else Weapon3D.DIR + Weapon3D.POOL_HAFT[pool]).scale.y = Weapon3D.shaft_len(head)
	_put(item, Weapon3D.DIR + Weapon3D.HEADS[head]).scale = Weapon3D.HEAD_SCALE.get(head, Vector3.ONE)
	item.set_meta("tint", Color.WHITE)
	var box := AABB()
	for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		var b := _within(item, mi) * mi.mesh.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	for c: Node3D in item.get_children():
		c.position -= box.get_center()
	return _dress(item, 0.3)


## A flask with nothing in it.
static func drain(item: Node3D) -> void:
	FlaskModel.drain(item)


static func tint(item: Node3D, by: Color) -> void:
	for mat in mats(item):
		mat.albedo_color *= by
	FlaskModel.set_all(item, "tint", by)


static func _parts(kind: String, type: String) -> Node3D:
	var item := Node3D.new()
	var col := Color.WHITE
	match kind:
		"head":
			_put(item, Weapon3D.DIR + Weapon3D.HEADS[type]).scale = Weapon3D.HEAD_SCALE.get(type, Vector3.ONE)
		"haft":
			var pool := "short"                       # as it would look on the weapon you carry
			if Game.equipped.get("head") != null:
				pool = Weapon3D.POOL.get(Game.equipped.head.type, pool)
			var own := Weapon3D.DIR + "haft_%s_%s.glb" % [pool, type]
			var has_own := ResourceLoader.exists(own)
			var n := _put(item, own if has_own else Weapon3D.DIR + Weapon3D.POOL_HAFT[pool])
			if not has_own:
				col = Weapon3D.HAFT_TINT.get(type, col)
				n.scale.y = Weapon3D.HAFT_STRETCH.get(type, 1.0)
			if Game.equipped.get("head") != null:
				n.scale.y *= Weapon3D.shaft_len(Game.equipped.head.type)
		"face", "rim", "emblem":
			_put(item, SHIELD % [kind, type])
		"staff":
			_put(item, STAFF % type)
		"hook":
			_pick(item, _scene(LAUNCHER), "Hook_" + type)
		"flask", "potion":
			item.add_child(FlaskModel.build(kind if type == "" else "%s_%s" % [kind, type]))
			item.set_meta("lined", FlaskModel.LINED)
		_:
			_pick(item, WARES, kind if type == "" else "%s_%s" % [kind, type])
	item.set_meta("tint", col)
	return item


## The scenes, kept once read: one that nobody holds is read from disk again, and outlined again, for every drop.
static var _scenes := {}

static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


static func _put(item: Node3D, path: String) -> Node3D:
	var n := _scene(path).instantiate() as Node3D
	item.add_child(n)
	return n


## One node out of a scene.
static func _pick(item: Node3D, scene: PackedScene, node: String) -> void:
	var s := scene.instantiate()
	var n := s.find_child(node, true, false) as Node3D
	if n:
		n.owner = null
		n.get_parent().remove_child(n)
		n.transform = Transform3D.IDENTITY
		n.visible = true
		item.add_child(n)
	else:
		push_warning("no model for " + node)
	s.free()


static func _fit(item: Node3D, kind: String, type: String) -> void:
	var turn := Basis.from_euler(TURN.get(kind + "_" + type, TURN.get(kind, Vector3.ZERO)) * (PI / 180.0))
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var tops: Array[Vector3] = []
	for c in item.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var x := Transform3D(turn, Vector3.ZERO) * _within(item, mi)
		for s in mi.mesh.get_surface_count():
			if Outline._is_hull(mi.mesh.surface_get_material(s)):
				continue
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p: Vector3 = x * v
				lo = lo.min(p)
				hi = hi.max(p)
				tops.append(p)
	if tops.is_empty():
		return
	var room: Vector2 = ROOMS.get(kind, ROOM)
	var size := hi - lo
	# it hangs from the middle of its highest edge
	var at := 0.0
	var n := 0
	for p in tops:
		if p.y > hi.y - size.y * 0.04:
			at += p.x
			n += 1
	at /= n
	var hold := Vector3(at, hi.y, lo.z)
	var side := maxf(hi.x - at, at - lo.x)            # (never further to one side than the cloak clears)
	var k := minf(minf(minf(room.x / size.x, SIDE / side), room.y / size.y), GROWS.get(kind, GROW))
	for c in item.get_children():
		var m := c as Node3D
		m.transform = Transform3D(turn, -hold) * m.transform
		m.transform = Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO) * m.transform


static func _within(item: Node3D, n: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	var p: Node = n
	while p != item:
		x = (p as Node3D).transform * x
		p = p.get_parent()
	return x


## The game's one outline, and crisp texels that don't flicker from across the room. Its materials are its own from here on.
static func _dress(item: Node3D, glow := 0.0) -> Node3D:
	Outline.apply(item, item.get_meta("lined", ["*"]))
	if glow > 0.0:
		FlaskModel.set_all(item, "glow", glow)
	var col: Color = item.get_meta("tint")
	for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		if mi.name == Outline.NODE_NAME:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as StandardMaterial3D
			if mat == null or Outline._is_hull(mat):
				continue
			mat = mat.duplicate()
			mat.albedo_color *= col
			mat.albedo_texture = EnemyModel._mipped(mat.albedo_texture)
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			if glow > 0.0 and not mat.emission_enabled:
				mat.emission_enabled = true
				mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				mat.emission = mat.albedo_color
				mat.emission_texture = mat.albedo_texture
				mat.emission_energy_multiplier = glow
			mi.set_surface_override_material(s, mat)
		if glow > 0.0:                                 # (it turns and bobs: with a shadow, every light on it would draw all of its own again each frame)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return item


static func mats(item: Node3D) -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		if mi.name != Outline.NODE_NAME:
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_surface_override_material(s) as StandardMaterial3D
				if mat:
					out.append(mat)
	return out
