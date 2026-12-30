extends Node3D
class_name Prop
## Level dressing, built entirely in code: Prop.make("barrel") etc.
## Solid props get a static collider (they block movement and the navmesh).
## Breakables (barrel/crate/urn) are "Strikeable": one swing smashes them and
## they may spill shards, a potion or (rarely) a weapon part.
## Wall decor (banners, vines...) are flat quads stuck to a wall face.

const SHARD := preload("res://scenes/pickups/shard.tscn")
const COIN := preload("res://scenes/pickups/coin.tscn")
const POTION := preload("res://scenes/pickups/potion.tscn")
const PART_DROP := preload("res://scenes/pickups/part_drop.tscn")

## size: sprite px; scale: x base pixel size; radius: collider before scaling (0 = walk-through)
const DEFS := {
	# breakables: pixel-art billboards
	"barrel": {"size": Vector2i(26, 32), "frames": 2, "scale": 1.4, "radius": 0.34, "break": true, "debris": Color(0.55, 0.36, 0.2)},
	"crate": {"size": Vector2i(28, 28), "frames": 2, "scale": 1.4, "radius": 0.36, "break": true, "debris": Color(0.6, 0.42, 0.24)},
	"urn": {"size": Vector2i(20, 26), "frames": 2, "scale": 1.4, "radius": 0.25, "break": true, "debris": Color(0.75, 0.4, 0.26)},
	# everything else: real 3D meshes (PropMesh); radius is the collider in metres
	"crystals": {"mesh": true, "radius": 0.42},
	"stalagmite": {"mesh": true, "radius": 0.38},
	"pillar": {"mesh": true, "radius": 0.45},
	"rubble": {"mesh": true, "radius": 0.0},
	"mushrooms": {"mesh": true, "radius": 0.0},
	"brazier": {"mesh": true, "radius": 0.32},
	"candles": {"mesh": true, "radius": 0.0},
	"sarcophagus": {"mesh": true, "radius": 0.0, "box": Vector3(0.9, 0.9, 1.95)},
	"wall_crystals": {"mesh": true, "wall": true},
	# flat wall hangings
	"banner": {"size": Vector2i(18, 44), "frames": 4, "scale": 1.6, "wall": true},
	"vines": {"size": Vector2i(28, 40), "frames": 2, "scale": 1.6, "wall": true},
}
const CRYSTAL_LIGHT := [Color(0.75, 0.45, 1.0), Color(0.4, 0.85, 1.0), Color(0.45, 1.0, 0.55), Color(1.0, 0.55, 0.2)]
const MUSHROOM_LIGHT := [Color(0.3, 1.0, 0.9), Color(1.0, 0.45, 0.85)]
const PX := 0.03
## Floor themes that have their own look for the breakables (<kind>_<theme>.png):
## frost caps, moss, ember cracks, crystal veins, cobwebs. Debris matches.
const VARIANT_DEBRIS := {
	"amethyst": Color(0.55, 0.38, 0.72), "grotto": Color(0.4, 0.5, 0.26), "ember": Color(0.35, 0.22, 0.17),
	"frost": Color(0.62, 0.72, 0.86), "crypt": Color(0.6, 0.56, 0.5),
}
## Set by LevelDresser for whatever is being dressed (a theme id, or "" for the default look).
static var variant := ""

var kind := ""
var px := PX
var broken := false
var _sprite: BillboardSprite
var _body: StaticBody3D
var _light: OmniLight3D
var _anim := 0.0
var _t := 0.0
var _base_energy := 0.0
var _debris := Color.WHITE


## Collider radius in metres after scaling.
static func radius_of(k: String) -> float:
	var d: Dictionary = DEFS[k]
	return float(d.get("radius", 0.0)) * float(d.get("scale", 1.0))


## Height in metres after scaling.
static func height_of(k: String) -> float:
	var d: Dictionary = DEFS[k]
	if not d.has("size"):
		return 0.0
	return d.size.y * PX * float(d.get("scale", 1.0))


static func make(k: String, frame: int = 0, tint: Color = Color.WHITE, with_light: bool = true) -> Prop:
	var p := Prop.new()
	p.kind = k
	p._build(frame, tint, with_light)
	return p


func _build(frame: int, tint: Color, with_light: bool) -> void:
	var d: Dictionary = DEFS[kind]
	var size: Vector2i = d.get("size", Vector2i.ZERO)
	px = PX * float(d.get("scale", 1.0))
	var tex := "res://assets/props/%s" % kind
	if d.get("mesh", false):
		PropMesh.build(kind, frame, self)
		_add_collider(d)
	elif d.get("wall", false):
		_build_wall(d, frame, tex)
	else:
		_sprite = BillboardSprite.new()
		var look := tex
		_debris = d.get("debris", Color.WHITE)
		if d.get("break", false) and VARIANT_DEBRIS.has(variant) and ResourceLoader.exists("%s_%s.png" % [tex, variant]):
			look = "%s_%s" % [tex, variant]
			_debris = VARIANT_DEBRIS[variant]
		_sprite.texture = load(look + ".png")
		_sprite.normal_map = load(tex + "_n.png")
		_sprite.emission_map = load(look + "_e.png")
		_sprite.hframes = d.frames
		_sprite.frame = frame
		_sprite.pixel_size = px
		_sprite.position.y = size.y * px * 0.5
		add_child(_sprite)
		if d.get("tint", false):
			_sprite.modulate = tint
		_add_collider(d)
		if d.get("break", false):
			add_to_group("Strikeable")
		if d.has("anim"):
			_anim = d.anim
			_t = randf() * 3.0
	# lights (braziers carry their own torch flame + light)
	if with_light:
		match kind:
			"crystals":
				_add_light(CRYSTAL_LIGHT[frame % 4], 0.65, 3.6, 0.9)
			"wall_crystals":
				_add_light(CRYSTAL_LIGHT[frame % 4], 0.45, 2.6, 0.0)
			"mushrooms":
				_add_light(MUSHROOM_LIGHT[frame % 2], 0.5, 2.4, 0.4)
			"candles":
				_add_light(Color(1.0, 0.75, 0.4), 0.6, 2.6, 0.45)
	set_process(_anim > 0.0 or kind == "candles")


func _add_collider(d: Dictionary) -> void:
	var r := radius_of(kind)
	if r <= 0.0 and not d.has("box"):
		return
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	var shape := CollisionShape3D.new()
	if d.has("box"):
		var b := BoxShape3D.new()
		b.size = d.box
		shape.shape = b
		shape.position.y = b.size.y * 0.5
	else:
		# as tall as the mesh (columns reach the ceiling, so you can't jump through them)
		var top := 2.0
		if d.get("mesh", false):
			top = maxf(_mesh_top(), 0.5)
		var cyl := CylinderShape3D.new()
		cyl.radius = r
		cyl.height = top
		shape.shape = cyl
		shape.position.y = top * 0.5
	_body.add_child(shape)
	add_child(_body)


## Highest point of the PropMesh parts built under this prop (local space).
func _mesh_top() -> float:
	var top := 0.0
	for c in get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var bb := mi.transform * mi.get_aabb()
			top = maxf(top, bb.end.y)
	return top


func _build_wall(d: Dictionary, frame: int, tex: String) -> void:
	var size: Vector2i = d.size
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size.x, size.y) * px
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(tex + ".png")
	m.normal_enabled = true
	m.normal_texture = load(tex + "_n.png")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 0.9
	var frames: int = d.frames
	m.uv1_scale = Vector3(1.0 / frames, 1, 1)
	m.uv1_offset = Vector3(float(frame) / frames, 0, 0)
	if d.get("glow", false):
		m.emission_enabled = true
		m.emission = Color.BLACK
		m.emission_texture = load(tex + "_e.png")
		m.emission_energy_multiplier = 2.0
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _add_light(c: Color, energy: float, rng: float, y: float) -> void:
	_light = OmniLight3D.new()
	_light.light_color = c
	_light.light_energy = energy
	_light.omni_range = rng
	_light.omni_attenuation = 1.6
	_light.position.y = y
	_base_energy = energy
	add_child(_light)


func _process(delta: float) -> void:
	_t += delta
	if _anim > 0.0 and _sprite:
		_sprite.frame = int(_t * _anim) % int(DEFS[kind].frames)
	if _light:
		_light.light_energy = _base_energy + sin(_t * 9.0) * 0.1 + sin(_t * 21.0) * 0.06


## How close a slide/dash has to get to smash this (its collider radius).
func smash_radius() -> float:
	return radius_of(kind)


## Called by the player's swing (group "Strikeable").
func struck() -> void:
	if broken:
		return
	broken = true
	remove_from_group("Strikeable")
	_sprite.frame = 1
	if _body:
		_body.queue_free()
		_body = null
	FX.debris(get_parent(), global_position + Vector3.UP * 0.5, _debris, 14, 3.0)
	_drop_loot()
	get_tree().call_group("Dungeon", "request_nav_rebake")


func _drop_loot() -> void:
	spill(get_parent(), global_position)


## What a smashed breakable spills at `at` (also the ruin's jars and urns, RuinPot): rarely a
## weapon part or a potion, often shards, sometimes coins.
static func spill(parent: Node, at: Vector3) -> void:
	var roll := randf()
	if roll < 0.04:
		var part = PART_DROP.instantiate()
		part.item = ItemDB.roll_part(Game.floor_num, 0.3)
		parent.add_child(part)
		part.global_position = at + Vector3(0, 0.1, 0)
	elif roll < 0.07:
		var pot = POTION.instantiate()
		parent.add_child(pot)
		pot.global_position = at + Vector3.UP * 0.5
	elif roll < 0.55:
		for i in randi_range(1, 3) if Game.tree_rules else 1:
			var s = SHARD.instantiate()
			parent.add_child(s)
			s.global_position = at + Vector3.UP * 0.5
	elif roll < 0.75:
		for i in randi_range(1, 2):
			var cn = COIN.instantiate()
			parent.add_child(cn)
			cn.global_position = at + Vector3.UP * 0.5
