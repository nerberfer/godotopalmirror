extends Node3D
class_name SporeCap
## The huge thorned toadstool cap the Sporemother throws like a saw blade at head height (AbPufferThrow): slide under it. (Drayton, Dec 23
## 2026, of the canopy of pods it replaced: "the attack to slide under needs a visual rework"; of three pictures, the "Spinning mushroom cap".)
## It grows over her head, spinning up (`hold`), and comes down to head height on its way to you (`throw`). It tips up toward you, so
## its glowing gills show from the front and pass over you as you slide. It turns after you until LOCK s before it is on you, too late
## to run clear of; crouching is safe but leaves nothing on you. A wall breaks it.
## Model: assets/models/fx/spore_cap.glb (tools/models/spore_fx.py).

signal cleared(at: Vector3)       # you slid under it: spores shaken out of its gills here

const MODEL := preload("res://assets/models/fx/spore_cap.glb")
const WHIRR := preload("res://audio/sfx/enemy/cap_whirr.wav")
const Y := 1.72                   # m over your floor its rim flies at
const LOW := 1.45                 # it hurts from here up (a slide and a crouch are under it)
const HALF := 1.75                # m either side that it catches you
const SLIDE_OUT := 1.6            # ...and a slide that carried you this far out from under it still counts
const EDGE := 1.1                 # m before its middle that it hits
const LOCK := 0.25
const PAST := 7.0                 # m it flies on behind you
const FAR := 16.0
const SPIN := 9.0                 # rad/s: any faster and the thorns seem to turn backwards at 60 frames a second
const TIP := 0.19                 # rad it is tipped up toward you

var enemy: Enemy
var damage := 10.0
var speed := 10.0
var gone := false                 # it has passed you, or broken
var _flying := false
var _dir := Vector3.FORWARD
var _from_y := 0.0
var _yours := 0.0                 # the floor under you: the pit has steps, and it follows them
var _way := 0.0
var _way_past := 0.0
var _spin := 2.0
var _disc: Node3D
var _air: MeshInstance3D
var _light: OmniLight3D
var _sound: AudioStreamPlayer3D
var _drip := 0.0

## The air it cuts: streaks round the thorns' tips.
const AIR := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float turn = 0.0;
uniform float power = 0.0;
varying vec2 at;
float rnd(float x) { return fract(sin(x * 91.7) * 4375.5); }
void vertex() { at = VERTEX.xz; }
void fragment() {
	float r = length(at);
	float row = floor(r * 13.0);
	float a = floor((atan(at.y, at.x) + turn * (0.75 + 0.5 * rnd(row))) * 22.0) / 22.0;
	float s = fract(a / 6.2831853 * floor(3.0 + 3.0 * rnd(row + 3.0)) + rnd(row + 7.0));
	float v = smoothstep(0.45, 1.0, s) * smoothstep(1.75, 2.05, r) * (1.0 - smoothstep(2.3, 2.6, r));
	ALBEDO = mix(vec3(0.35, 0.75, 0.25), vec3(0.9, 1.0, 0.65), floor(v * 4.0) / 4.0);
	ALPHA = floor(v * 5.0 + 0.4) / 5.0 * power;
}
"""


static func grow(by: Enemy, dmg: float, spd: float) -> SporeCap:
	var c := SporeCap.new()
	c.enemy = by
	c.damage = dmg
	c.speed = spd
	by.get_parent().add_child(c)
	return c


func _ready() -> void:
	_disc = MODEL.instantiate()
	add_child(_disc)
	Outline.apply(_disc)
	var ring := PlaneMesh.new()
	ring.size = Vector2.ONE * 5.2
	ring.material = GeodeRing._shader(AIR)
	_air = MeshInstance3D.new()
	_air.mesh = ring
	_air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_air)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.6, 1.0, 0.35)
	_light.omni_range = 4.5
	_light.position.y = -0.5
	add_child(_light)
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = WHIRR
	_sound.bus = &"SFX"
	_sound.max_distance = 40.0
	_sound.unit_size = 5.0
	add_child(_sound)


## In her wind-up: u (0 .. 1) of the way grown, over her head at `at`, facing you.
func hold(at: Vector3, u: float) -> void:
	_aim()
	global_position = at
	_spin = lerpf(1.5, SPIN, u * u)
	var pop := smoothstep(0.0, 0.7, u) * (1.0 + 0.12 * sin(u * 40.0) * (1.0 - u))
	_tilt(0.35 - 0.6 * smoothstep(0.6, 0.95, u))
	_disc.scale = Vector3(1.0, lerpf(1.6, 1.0, smoothstep(0.2, 0.9, u)), 1.0) * maxf(pop, 0.02)
	_light.light_energy = 1.2 * pop
	_power(u * u * 0.5)
	_turn(get_process_delta_time())


func throw() -> void:
	_flying = true
	_from_y = global_position.y
	_way = 0.0
	_disc.scale = Vector3.ONE
	_aim()
	_sound.play()
	_power(0.9)


## Seconds until it is on you (99: it has passed).
func eta() -> float:
	if gone or not _flying or not enemy.player_alive():
		return 99.0
	return maxf(_ahead() - EDGE, 0.0) / speed


func _ahead() -> float:
	return (enemy.player.global_position - global_position).slide(Vector3.UP).dot(_dir)


func _aim() -> void:
	if not is_instance_valid(enemy) or not enemy.player_alive():
		return
	var p := enemy.player.global_position
	var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 6.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_yours = hit.position.y
	var d := (p - global_position).slide(Vector3.UP)
	if d.length() > 0.3:
		_dir = d.normalized()


func _physics_process(delta: float) -> void:
	if not _flying:
		return
	if not is_instance_valid(enemy) or enemy.is_dead:
		_break()
		return
	if not gone and enemy.player_alive():
		if eta() > LOCK:
			_aim()
		elif _ahead() <= EDGE:
			_judge()
	var step := speed * delta
	var near := 1.0 - clampf(_ahead() / maxf(_ahead() + _way, 0.1), 0.0, 1.0) if enemy.player_alive() and not gone else 1.0
	_way += step
	if gone:
		_way_past += step
	# (down to head height by two thirds of the way)
	var y := lerpf(_from_y, _yours + Y, smoothstep(0.0, 0.62, near))
	var to := global_position + _dir * step
	to.y = y if not gone else global_position.y
	if _way > 0.8 and _blocked(to):
		_break()
		return
	global_position = to
	if _way_past > PAST or _way > FAR:
		_break()


func _process(delta: float) -> void:
	if not _flying:
		return
	_tilt(-TIP)
	_turn(delta)
	_light.light_energy = 1.3
	_drip += delta
	if _drip > 0.07:                                         # spores shaken out of the gills
		_drip = 0.0
		FX.puffs(get_parent(), global_position + Vector3(randf_range(-1.2, 1.2), -0.1, randf_range(-1.2, 1.2)), SporeWeb.COLOR, 2, 0.6, 0.12, -1.5, 0.6)


func _turn(delta: float) -> void:
	_disc.rotate_object_local(Vector3.UP, _spin * delta)
	(_air.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("turn", _disc.rotation.y)


func _power(v: float) -> void:
	(_air.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("power", v)


## Facing along its flight, its front edge raised by -x, with a wobble across.
func _tilt(x: float) -> void:
	global_basis = Basis(Vector3.UP, atan2(_dir.x, _dir.z)) * Basis(Vector3.RIGHT, x) * Basis(Vector3.BACK, 0.05 + 0.04 * sin(Time.get_ticks_msec() * 0.011))


func _blocked(to: Vector3) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = 0.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = to
	q.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _judge() -> void:
	gone = true
	var p := enemy.player
	var aside := absf((p.global_position - global_position).slide(Vector3.UP).dot(_dir.cross(Vector3.UP)))
	if aside > HALF + SLIDE_OUT:
		return
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var top := body.global_position.y + (body.shape as CapsuleShape3D).height * 0.5
	if top < _yours + LOW:
		if p.melee.try_dodge(["slide"], 0.6):
			cleared.emit(global_position)
			FX.puffs(get_parent(), p.camera.global_position + _dir * 0.6 + Vector3.UP * 0.5, SporeWeb.COLOR, 8, 1.6, 0.14, -2.0, 0.6)
	elif aside <= HALF:
		if Enemy.strike_player(p, damage, enemy, 5.0, []):
			p.add_shake(0.3)


func _break() -> void:
	gone = true
	var lvl := get_parent()
	FX.puffs(lvl, global_position, SporeWeb.COLOR, 16, 3.2, 0.28, -0.5, 0.7)
	for i in 5:
		var a := TAU * i / 5.0
		FX.debris(lvl, global_position + Vector3(cos(a), 0.1, sin(a)) * 1.2, Color(0.35, 0.5, 0.35), 5, 3.5, 0.16, -9.0, 0.7)
	Sfx.play_at("cap_break", global_position)
	queue_free()


## She was stopped before she threw it.
func drop() -> void:
	if not _flying:
		_break()
