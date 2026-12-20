extends StaticBody3D
class_name CrystalPillar
## A pillar of opal crystal the Opalbuster's thrown crystal grows into where it lands (Dec 20 2026, with the Wrecker
## charge). It is cover: a solid part of the level (layer 1), so it stops shots (the Crystal Wisp's included) and
## bodies, and the Wrecker charge that runs into it shatters it and is left stunned and Exposed (AbCharge). Stand a
## pillar between you and the Opalbuster and bait the charge into it. It lasts LIFE s, then crumbles; each
## Opalbuster keeps at most MAX_EACH up (the oldest goes).

const HEIGHT := 2.3
const RADIUS := 0.42             # collision
const RISE := 0.28               # growing out of the floor
const LIFE := 14.0
const MAX_EACH := 2
const CLEAR := 1.0               # never grows on you: pushed out to this far from the player
const COLOR := Color(0.9, 0.48, 0.82)
const GLOW := Color(0.95, 0.35, 0.75)
const STONE := Color(0.5, 0.42, 0.5)

var maker: Node = null
var _t := 0.0
var _art: Node3D
var _gone := false


## Plant one at `at` (a floor point) for `by`. Returns it, or null when there's no room.
static func plant(parent: Node, at: Vector3, by: Node) -> CrystalPillar:
	var p := parent.get_tree().get_first_node_in_group("Player") as Node3D
	if p:
		var away := at - p.global_position
		away.y = 0.0
		if away.length() < CLEAR:
			at += (away.normalized() if away.length() > 0.05 else Vector3.FORWARD) * (CLEAR - away.length())
	var mine: Array = []
	for n in parent.get_tree().get_nodes_in_group("CrystalPillar"):
		if n.maker == by and not n._gone:
			mine.append(n)
	while mine.size() >= MAX_EACH:
		(mine.pop_front() as CrystalPillar).shatter(false)
	var c := CrystalPillar.new()
	c.maker = by
	parent.add_child(c)
	c.global_position = at
	c.rotation.y = randf() * TAU
	c._sprout()
	return c


func _ready() -> void:
	add_to_group("CrystalPillar")
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = RADIUS
	cyl.height = HEIGHT
	shape.shape = cyl
	shape.position.y = HEIGHT * 0.5
	add_child(shape)
	_art = Node3D.new()
	add_child(_art)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR
	mat.roughness = 0.35
	mat.metallic = 0.1
	mat.emission_enabled = true
	mat.emission = GLOW
	mat.emission_energy_multiplier = 0.45
	# one tall shard and a few leaning ones round its foot: hexagonal prisms with pointed tops
	for s in [[0.0, 0.0, 0.0, 0.0, 0.46, HEIGHT], [0.38, 0.0, 0.0, 24.0, 0.24, 1.2], [-0.3, 0.0, 0.22, -28.0, 0.2, 0.95],
			[0.05, 0.0, -0.38, 30.0, 0.22, 1.05]]:
		var m := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.radial_segments = 6
		cm.rings = 1
		cm.bottom_radius = s[4]
		cm.top_radius = s[4] * 0.15
		cm.height = s[5]
		m.mesh = cm
		m.material_override = mat
		m.position = Vector3(s[0], s[5] * 0.5 - 0.05, s[2])
		m.rotation_degrees = Vector3(s[3], 0.0, s[3] * 0.4)
		_art.add_child(m)
	_art.position.y = -HEIGHT


func _sprout() -> void:
	FX.debris(get_parent(), global_position + Vector3.UP * 0.2, STONE, 12, 3.5, 0.14, -10.0, 0.5)
	FX.debris(get_parent(), global_position + Vector3.UP * 0.4, COLOR, 8, 3.0, 0.1, -10.0, 0.45)
	FX.dust_ring(get_parent(), global_position, 0.6)
	Sfx.play_at("opal_pillar", global_position + Vector3.UP * 0.5)


func _process(delta: float) -> void:
	if _gone:
		return
	_t += delta
	var u := clampf(_t / RISE, 0.0, 1.0)
	_art.position.y = -HEIGHT * pow(1.0 - u, 3.0)
	if _t >= LIFE:
		shatter(false)


## Burst (hit by the Wrecker charge) or crumble away (old age, or the Opalbuster planting too many).
func shatter(hard: bool = true) -> void:
	if _gone:
		return
	_gone = true
	var mid := global_position + Vector3.UP * HEIGHT * 0.45
	FX.debris(get_parent(), mid, COLOR, 26 if hard else 12, 6.0 if hard else 2.5, 0.16, -10.0, 0.7)
	FX.burst(get_parent(), mid, GLOW, 18 if hard else 6, 5.0 if hard else 2.0, 0.14)
	if hard:
		FX.puffs(get_parent(), global_position + Vector3.UP * 0.3, STONE, 10, 2.0)
	Sfx.play_at("opal_crash" if hard else "opal_pillar", mid, 0.0 if hard else -6.0, 1.0 if hard else 0.8)
	queue_free()
