extends Area3D
## A part lying on the floor as its 3D model (WareModel), slowly turning, with a light beam in its rarity colour.
## Walk over it to put it in your bag (Tab to open).

var item: Dictionary = {}

var _t := 0.0
var _cooldown := 0.0

const WareModel := preload("res://scripts/World/ware_model.gd")
const SPIN := 0.9              # rad/s

var icon: Node3D
@onready var beam: MeshInstance3D = $Beam
var label: ReadableLabel        # the name, drawn on the HUD overlay in the UI font
var tags: ReadableLabel         # its themes under the name ("Burn · Precision"), if any
@onready var light: OmniLight3D = $OmniLight3D

func _ready() -> void:
	label = ReadableLabel.new()
	label.position = Vector3(0, 1.0, 0)
	label.font_size = 9
	label.show_within = 6.0
	label.full_size_at = 3.0
	add_child(label)
	if item.is_empty():
		item = ItemDB.roll_part(Game.floor_num)
	var col := ItemDB.rarity_color(item)
	icon = WareModel.loose(item.kind, item.type, int(item.get("rarity", 0)), 0.3, item.get("part", ""))
	if item.get("rusted", false):
		WareModel.tint(icon, ItemDB.RUST_TINT)
	icon.rotation.y = randf() * TAU
	add_child(icon)
	label.text = ItemDB.item_name(item)
	label.color = col
	var th := ItemDB.sorted_themes(ItemDB.item_themes(item))
	if not th.is_empty():
		tags = ReadableLabel.new()
		tags.position = Vector3(0, 0.86, 0)
		tags.font_size = 8
		tags.show_within = 6.0
		tags.full_size_at = 3.0
		var names: Array[String] = []
		for t in th:
			names.append(ItemDB.THEMES[t].name)
		tags.text = " · ".join(names)
		tags.color = ItemDB.theme_color(th[0])
		add_child(tags)
	light.light_color = col
	light.light_energy = 0.6 + 0.35 * item.rarity
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_texture = preload("res://assets/sprites/loot_beam.png")
	mat.albedo_color = Color(col.r, col.g, col.b, 0.55 + 0.1 * item.rarity)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var quad := QuadMesh.new()
	quad.size = Vector2(0.35, 1.6 + 0.6 * item.rarity)
	quad.material = mat
	beam.mesh = quad
	beam.position.y = quad.size.y * 0.5
	body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	_t += delta
	_cooldown -= delta
	icon.position.y = 0.45 + sin(_t * 2.5) * 0.07
	icon.rotation.y += SPIN * delta
	# show the name only when the player is near
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	label.visible = p != null and p.global_position.distance_to(global_position) < 5.0
	if tags:
		tags.visible = label.visible
	# re-try pickup if the player is standing on it after freeing bag space
	if _cooldown <= 0.0 and p != null and overlaps_body(p):
		_try_pickup(p)

func _on_body_entered(body: Node3D) -> void:
	_try_pickup(body)

func _try_pickup(body: Node3D) -> void:
	if not (body is Player) or _cooldown > 0.0:
		return
	_cooldown = 1.0
	if Game.add_to_bag(item):
		Sfx.play("part")
		get_tree().call_group("HUD", "show_pickup", "+ " + ItemDB.item_name(item), ItemDB.rarity_color(item))
		FX.burst(get_parent(), global_position + Vector3.UP * 0.5, ItemDB.rarity_color(item), 12, 2.5, 0.12)
		queue_free()
	else:
		get_tree().call_group("HUD", "show_pickup", "Bag full - press Tab to salvage", Color(1, 0.5, 0.4))
