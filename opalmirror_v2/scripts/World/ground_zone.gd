extends Node3D
class_name GroundZone
## A strip of ground left by a legendary property (synergy plan): Ember Wake's fire line, Toxic
## Wake's trail, Glacial Run's frozen strip. It lies along a segment from `a` to `b`, `width` wide,
## for `life` seconds, and every `every` seconds touches the enemies standing on it. Frostglide
## asks `player_on("frost", pos)`. Statuses only: no holds, no poise, no stagger.

const KINDS := {
	"fire": {"color": Color(1.0, 0.45, 0.15), "every": 0.5},
	"toxic": {"color": Color(0.45, 0.85, 0.3), "every": 0.5},
	"frost": {"color": Color(0.6, 0.85, 1.0), "every": 1.0},
}

var kind := "fire"
var a := Vector3.ZERO
var b := Vector3.ZERO
var width := 1.4
var life := 3.0
var power := 1.0                 # the source item's power (ItemDB.item_power) x damage %

var _t := 0.0
var _tick := 0.0
var _mesh: MeshInstance3D
var _mat: StandardMaterial3D


## Lay a zone on the ground under the segment a -> b.
static func spawn(parent: Node, kind_: String, from: Vector3, to: Vector3, life_: float, width_: float = 1.4, power_: float = 1.0) -> GroundZone:
	var z := GroundZone.new()
	z.kind = kind_
	z.a = from
	z.b = to
	z.life = life_
	z.width = width_
	z.power = power_
	parent.add_child(z)
	return z


func _ready() -> void:
	add_to_group("GroundZone")
	var col: Color = KINDS[kind].color
	var mid := (a + b) * 0.5
	var along := b - a
	along.y = 0.0
	var length := maxf(along.length(), 0.3)
	global_position = Vector3(mid.x, minf(a.y, b.y) + 0.04, mid.z)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.albedo_color = Color(col.r, col.g, col.b, 0.5)
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, length + width * 0.5)
	plane.material = _mat
	_mesh = MeshInstance3D.new()
	_mesh.mesh = plane
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	if along.length() > 0.01:
		rotation.y = atan2(along.x, along.z)


func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
		return
	_mat.albedo_color.a = 0.5 * clampf((life - _t) / 0.6, 0.0, 1.0)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = float(KINDS[kind].every)
	var col: Color = KINDS[kind].color
	FX.burst(get_parent(), a.lerp(b, randf()) + Vector3.UP * 0.1, col, 3, 1.2, 0.1, 2.0 if kind == "fire" else 0.5, 0.4)
	for n in get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e.is_dead or not on(e.global_position, 0.4 + e.body_radius):
			continue
		match kind:
			"fire": e.apply_burn(ItemDB.STATUS_BASE.burn * power, 3.0)   # an Ember Wake burn (not weapon damage)
			"toxic": e.apply_poison(1, float(Game.stats.get("poison_dps", 0.0)) if float(Game.stats.get("poison_dps", 0.0)) > 0.0 else ItemDB.STATUS_BASE.poison * power)
			"frost": e.apply_chill(0.3, 1.5)


## Is this point on the strip (flat distance to the segment within width / 2 + slack)?
func on(pos: Vector3, slack: float = 0.0) -> bool:
	if absf(pos.y - global_position.y) > 2.0:
		return false
	var p := Vector2(pos.x, pos.z)
	var pa := Vector2(a.x, a.z)
	var pb := Vector2(b.x, b.z)
	var ab := pb - pa
	var t := 0.0 if ab.length_squared() < 0.0001 else clampf((p - pa).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(pa + ab * t) <= width * 0.5 + slack


static func player_on(tree: SceneTree, kind_: String, pos: Vector3) -> bool:
	for n in tree.get_nodes_in_group("GroundZone"):
		var z := n as GroundZone
		if z and z.kind == kind_ and z.on(pos, 0.2):
			return true
	return false
