extends StaticBody3D
class_name CrystalPillar
## A pillar of amethyst the Opalbuster's thrown crystal grows into where it lands (Dec 20 2026, with the Wrecker
## charge). It looks like the glowing wall amethysts of the old cave floors (Drayton, Dec 21 2026): faceted violet
## prisms (PropMesh.spike, PropMesh.crystal_mat 0) with a violet light. It is cover: a solid part of the level (layer 1), so it stops shots (the Crystal Wisp's included) and
## bodies, and the Wrecker charge that runs into it shatters it and is left stunned, a boss Exposed too (AbCharge). Stand a
## pillar between you and the Opalbuster and bait the charge into it. It lasts LIFE s, then crumbles; each
## Opalbuster keeps at most MAX_EACH up (the oldest goes).

const HEIGHT := 3.4              # tall and thick enough to swing round (2.3 and 0.42 until Dec 31 2026)
const RADIUS := 0.55             # collision
const RISE := 0.28               # growing out of the floor
const LIFE := 25.0                # (14 until Dec 31 2026)
const MAX_EACH := 3
const CLEAR := 1.0               # never grows on you: pushed out to this far from the player
const COLOR := Color(0.72, 0.45, 1.0)     # PropMesh.CRYSTAL_COLORS[0], the wall amethysts
const GLOW := Color(0.75, 0.45, 1.0)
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
	var mat := PropMesh.crystal_mat(0)
	# one tall prism and a cluster of leaning ones round its foot, like a wall amethyst grown out of the floor
	var main := MeshInstance3D.new()
	main.mesh = PropMesh.spike(6, 0.54, 0.44, HEIGHT - 0.6, 0.6, 0.06)
	main.material_override = mat
	main.rotation = Vector3(randf_range(-0.06, 0.06), 0.0, randf_range(-0.06, 0.06))
	_art.add_child(main)
	var n := 6
	for i in n:
		var h := randf_range(0.7, 1.8)
		var r := h * randf_range(0.15, 0.2)
		var m := MeshInstance3D.new()
		m.mesh = PropMesh.spike(6, r, r, h, r * 1.7, 0.06)
		m.material_override = mat
		var a := TAU * i / n + randf_range(-0.3, 0.3)
		var lean := randf_range(0.35, 0.7)
		m.position = Vector3(cos(a), 0.0, sin(a)) * randf_range(0.42, 0.62)
		m.rotation = Vector3(sin(a) * lean, randf() * TAU, -cos(a) * lean)
		_art.add_child(m)
	var light := OmniLight3D.new()
	light.light_color = GLOW
	light.light_energy = 0.8
	light.omni_range = 3.6
	light.position.y = HEIGHT * 0.55
	_art.add_child(light)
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
	get_tree().call_group("Player", "stone_gone", global_position, RADIUS + 0.6)
	queue_free()
