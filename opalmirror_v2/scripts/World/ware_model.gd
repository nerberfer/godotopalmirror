extends RefCounted
## A 3D model of any item, to hang up as goods (the merchant's cloak shows what he is really selling).
## Weapon heads, shafts, shield parts, staffs and hooks are the models you fight with; everything that had only an icon
## (gems, armour, boots, chains, gloves, scrolls, flasks, the healing draught) is in wares.glb, a node per item named like
## its icon (tools/models/wares_rig.py).
## No class_name on purpose: the merchant preloads it.

const WARES := preload("res://assets/models/props/wares.glb")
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
## How far each kind is turned (degrees) before it's hung.
const TURN := {"hook": Vector3(-90, 90, 0), "haft": Vector3(0, 0, 4), "staff": Vector3(0, 0, -4),
	"head_hatchet": Vector3(0, 0, 24), "head_sickle": Vector3(0, 0, 14)}


## An offer of the shop's as a model hanging from its origin, its back on the plane z = 0; null for a service.
static func for_offer(offer: Dictionary) -> Node3D:
	match offer.type:
		"part": return build(offer.item.kind, offer.item.type)
		"potion": return build("potion", "")
	return null


static func build(kind: String, type: String) -> Node3D:
	var item := Node3D.new()
	var tint := Color.WHITE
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
				tint = Weapon3D.HAFT_TINT.get(type, tint)
				n.scale.y = Weapon3D.HAFT_STRETCH.get(type, 1.0)
		"face", "rim", "emblem":
			_put(item, SHIELD % [kind, type])
		"staff":
			_put(item, STAFF % type)
		"hook":
			_pick(item, (load(LAUNCHER) as PackedScene), "Hook_" + type)
		_:
			_pick(item, WARES, kind if type == "" else "%s_%s" % [kind, type])
	_fit(item, kind, type)
	Outline.apply(item, ["*"])
	_finish(item, tint)
	return item


static func _put(item: Node3D, path: String) -> Node3D:
	var n := (load(path) as PackedScene).instantiate() as Node3D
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


## Crisp texels that don't flicker from across the room.
static func _finish(item: Node3D, tint: Color) -> void:
	for c in item.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.name == Outline.NODE_NAME:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as StandardMaterial3D
			if mat == null or Outline._is_hull(mat):
				continue
			mat = mat.duplicate()
			mat.albedo_color *= tint
			mat.albedo_texture = EnemyModel._mipped(mat.albedo_texture)
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			mi.set_surface_override_material(s, mat)
