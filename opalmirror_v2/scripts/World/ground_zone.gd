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
	"cut": {"color": Color(0.72, 0.88, 1.0), "every": 99.0},      # Wake (Reflections): the look only
}

var kind := "fire"
var a := Vector3.ZERO
var b := Vector3.ZERO
var width := 1.4
var tint := Color.TRANSPARENT    # instead of the kind's own colour
var life := 3.0
var power := 1.0                 # the source item's power (ItemDB.item_power) x damage %

var _t := 0.0
var _tick := 0.0
var _mesh: MeshInstance3D
var _mat: Material

## Soft-edged ground film: a ragged noisy border, faded ends (so the overlapping pieces of one
## trail blend into one strip), patterned in world space so pieces line up. Frost adds cracks
## and glints.
const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color;
uniform float fade = 1.0;
uniform float length_m = 2.0;
uniform float width_m = 1.6;
uniform float frost = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 m = vec2((UV.x - 0.5) * width_m, (UV.y - 0.5) * length_m);
	vec2 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
	float n = vn(w * 2.2) * 0.6 + vn(w * 5.5) * 0.4;
	float side = abs(m.x) / (width_m * 0.5) + (n - 0.5) * 0.45;
	float across = 1.0 - smoothstep(0.45, 0.95, side);
	float ends = smoothstep(0.0, width_m * 0.45, length_m * 0.5 - abs(m.y) + (n - 0.5) * 0.4);
	float a = across * ends;
	vec3 col = tint.rgb * (0.75 + 0.5 * n);
	float crack = 1.0 - smoothstep(0.0, 0.035, abs(vn(w * 3.1 + 7.0) - 0.5));
	crack = max(crack, 1.0 - smoothstep(0.0, 0.03, abs(vn(w * 6.3 - 3.0) - 0.5)) * 0.6);
	float glint = step(0.992, h(floor(w * 18.0))) * (0.5 + 0.5 * sin(TIME * 6.0 + h(floor(w * 18.0)) * 40.0));
	col = mix(col, vec3(1.0), clamp((crack * 0.7 + glint) * frost, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = clamp(a * (0.42 + 0.3 * frost * crack) * fade, 0.0, 1.0);
}
"""
static var _shader: Shader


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
	var col: Color = KINDS[kind].color if tint.a <= 0.0 else tint
	var mid := (a + b) * 0.5
	var along := b - a
	along.y = 0.0
	var length := maxf(along.length(), 0.3)
	# Lie on the real floor: the trail's points are the player's position, which can be in the
	# air (dash, jump) or above the feet, so the strip used to float.
	var ya := _floor_y(a, mid.y)
	var yb := _floor_y(b, ya)
	global_position = Vector3(mid.x, (ya + yb) * 0.5 + 0.03, mid.z)
	a.y = ya
	b.y = yb
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var sm := ShaderMaterial.new()
	sm.shader = _shader
	var full := length + width * 0.5
	sm.set_shader_parameter("tint", col)
	sm.set_shader_parameter("length_m", full)
	sm.set_shader_parameter("width_m", width)
	sm.set_shader_parameter("frost", 1.0 if kind == "frost" else 0.0)
	_mat = sm
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, full)
	plane.material = _mat
	_mesh = MeshInstance3D.new()
	_mesh.mesh = plane
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	var yaw := atan2(along.x, along.z) if along.length() > 0.01 else 0.0
	rotation = Vector3(-atan2(yb - ya, length), yaw, 0.0)


## Height of the floor under `p` (world layer), or `fallback` if there's none within reach.
func _floor_y(p: Vector3, fallback: float) -> float:
	var from := Vector3(p.x, p.y + 0.4, p.z)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return float(hit.position.y) if not hit.is_empty() else fallback


func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
		return
	var k := clampf((life - _t) / 0.6, 0.0, 1.0)
	if _mat is ShaderMaterial:
		(_mat as ShaderMaterial).set_shader_parameter("fade", k)
	elif _mat is StandardMaterial3D:
		(_mat as StandardMaterial3D).albedo_color.a = 0.5 * k
	_tick -= delta
	if _tick > 0.0 or kind == "cut":
		return
	_tick = float(KINDS[kind].every)
	var col: Color = KINDS[kind].color
	var at := a.lerp(b, randf()) + Vector3.UP * 0.1
	if kind == "fire":
		FX.burst(get_parent(), at, col, 3, 1.2, 0.1, 2.0, 0.4)       # embers
	else:
		FX.puffs(get_parent(), at, col, 3, 1.2, 0.1, 0.5, 0.4)       # toxic or frost haze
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
