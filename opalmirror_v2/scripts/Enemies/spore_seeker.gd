extends Node3D
class_name SporeSeeker
## Spore Puffer's seeker spore (Drayton, Dec 20 2026: the triple pod shot "just puts dangerous goo
## everywhere"; this asks for the movement system instead). A glowing spore that hunts your chest a
## little faster than you run and keeps turning toward you, climbing after you too, so running,
## sidestepping and jumping only delay it: only a dash's i-frames get through. Dashing through it
## pops it and gives the dodge counter ("Dash dodge  Counter!"), whose surge carries you back at the
## puffer. A hit is a small spore puff, no lingering cloud.
## An opal ring (the movement colour, like the timing ring) closes on the spore as it comes in and
## flares once it is close enough to dash through (eta under MeleeCombo.DODGE_TIME).
## Groups: "EnemyShot" (eta: a move mid-string waits for it), "Strikeable" (a swing pops it),
## "SporeSeeker" (AbSeekers counts them).

const SPEED := 7.4               # m/s: a bit faster than your run (6.2)
const TURN := 2.5                # rad/s it can turn toward you: sidesteps make it loop round, not lose you
const LAUNCH_TIME := 0.45        # s drifting out of the mouth before it hunts
const LIFE := 7.0                # s hunting before it fizzles out
const HIT_R := 0.5               # m from your body's centre line
const BALL_R := 0.15
const CHEST_DROP := 0.55         # m under the eye it aims at
const RING_TARGET := 0.32        # m: the ring's radius once it is close enough to dash through
const RING_FAR := 0.75           # m added while the spore is still far off
const RING_FROM := 1.3           # s of eta at which the ring starts to close
const COLOR := Color(0.55, 0.95, 0.35)
const OPAL := Color(0.62, 0.9, 1.0)      # CrosshairArcs.C_STAM: movement

var source_name := "Spore Puffer's seekers"
var damage := 4.0
var velocity := Vector3.ZERO
var _delay := 0.0                # s waiting after the launch before this one hunts
var _t := 0.0
var _hunt_t := 0.0
var _done := false
var _player: Player
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _light: OmniLight3D
var _ball: MeshInstance3D

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform vec4 col : source_color = vec4(0.62, 0.9, 1.0, 1.0);
uniform float radius = 0.4;      // in quad units (quad half-size = 1)
uniform float width = 1.5;       // line width in pixels, whatever the distance
uniform float alpha = 0.8;
uniform float target = 0.2;      // the faint fixed circle
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float px = max(fwidth(d), 1e-5);
	float ring = 1.0 - smoothstep(width - 0.75, width + 0.25, abs(d - radius) / px);
	float tgt = (1.0 - smoothstep(0.25, 1.0, abs(d - target) / px)) * 0.4;
	float a = max(ring * alpha, tgt * alpha);
	ALBEDO = col.rgb;
	ALPHA = a;
}
"""
static var _shader: Shader


## Call right after adding it to the tree.
func launch(from: Vector3, vel: Vector3, dmg: float, delay: float, src: Enemy) -> void:
	global_position = from
	velocity = vel
	damage = dmg
	_delay = delay
	if src:
		source_name = src.display_name + "'s seekers"
	_player = get_tree().get_first_node_in_group("Player") as Player
	_build()


func _ready() -> void:
	add_to_group("EnemyShot")
	add_to_group("Strikeable")
	add_to_group("SporeSeeker")


func _build() -> void:
	_ball = MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = BALL_R
	m.height = BALL_R * 2.0
	m.radial_segments = 12
	m.rings = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.55, 0.2)
	mat.emission_enabled = true
	mat.emission = COLOR
	mat.emission_energy_multiplier = 1.1
	m.material = mat
	_ball.mesh = m
	add_child(_ball)
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.light_energy = 0.5
	_light.omni_range = 1.8
	add_child(_light)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = RING_SHADER
	_ring = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 2.0 * (RING_TARGET + RING_FAR + 0.15)
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = _shader
	_ring_mat.set_shader_parameter("col", OPAL)
	q.material = _ring_mat
	_ring.mesh = q
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func _aim() -> Vector3:
	if _player == null or not is_instance_valid(_player):
		return global_position + velocity
	return _player.camera.global_position + Vector3.DOWN * CHEST_DROP


## Seconds until it reaches `p` (99 while still launching or heading away). MeleeCombo._threat_soon
## reads it, and the ring closes on it.
func eta(p: Node3D) -> float:
	if _done or _t < LAUNCH_TIME + _delay:
		return 99.0
	var to := _aim() - global_position
	var closing := velocity.dot(to.normalized())
	if closing <= 0.5:
		return 99.0
	return maxf(to.length() - HIT_R, 0.0) / closing


func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	var was := global_position
	if _t < LAUNCH_TIME + _delay:
		# drifting out of the mouth, slowing and bobbing while it waits its turn
		velocity = velocity.lerp(Vector3.ZERO, clampf(delta * 3.0, 0.0, 1.0)) + Vector3.UP * sin(_t * 7.0) * 0.04
	else:
		_hunt_t += delta
		var to := _aim() - global_position
		var want := to.normalized()
		var cur := velocity.normalized() if velocity.length() > 0.1 else want
		var ang := cur.angle_to(want)
		# missed and you're behind it: it slows and turns harder, so it comes back at you instead
		# of circling you (a fixed turn rate orbits anything inside its turning circle)
		var spd := lerpf(velocity.length(), SPEED * (0.5 + 0.5 * maxf(cos(ang), 0.0)), clampf(delta * 4.0, 0.0, 1.0))
		var turn := TURN * (1.0 + 1.5 * clampf(1.0 - to.length() / 3.0, 0.0, 1.0))
		if ang > 0.001:
			var axis := cur.cross(want)
			if axis.length() < 0.001:
				axis = Vector3.UP
			cur = cur.rotated(axis.normalized(), minf(ang, turn * delta))
		velocity = cur * maxf(spd, 2.0)
		if _hunt_t > LIFE:
			_pop(false)
			return
	global_position += velocity * delta
	# walls and floors pop it harmlessly
	var q := PhysicsRayQueryParameters3D.create(was, global_position + velocity.normalized() * BALL_R, 1)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		_pop(false)
		return
	_check_player()


func _check_player() -> void:
	var p := _player
	if p == null or not is_instance_valid(p) or not p.alive:
		return
	# distance to the body's centre line (feet to eye)
	var feet := p.global_position
	var eye: Vector3 = p.camera.global_position
	var seg := eye - feet
	var k := clampf((global_position - feet).dot(seg) / maxf(seg.length_squared(), 0.01), 0.0, 1.0)
	if global_position.distance_to(feet + seg * k) > HIT_R:
		return
	var dashing: bool = p.health_component._dash_invuln > 0.0
	if not Enemy.strike_player(p, damage, self, 2.0, ["dash"]):
		_pop(true)                    # dashed through in time: the counter is primed
	elif dashing:
		_pop(true)                    # the same dash went through another one first
	else:
		_burst()


func _process(delta: float) -> void:
	if _done or _ring == null:
		return
	var e := eta(_player) if _player else 99.0
	var close := e < MeleeCombo.DODGE_TIME
	var k := clampf(e / RING_FROM, 0.0, 1.0)
	var half := RING_TARGET + RING_FAR + 0.15
	var r := RING_TARGET + RING_FAR * k
	var pulse := 0.5 + 0.5 * sin(_t * 10.0)
	var a := 0.35 + 0.2 * pulse
	var w := 1.5
	if e < 50.0:
		a = lerpf(0.9, 0.45, k)
	if close:
		r = RING_TARGET * (1.0 + 0.08 * pulse)
		a = 1.0
		w = 3.0                       # flares: thick and bright, dash now
	_ring_mat.set_shader_parameter("radius", r / half)
	_ring_mat.set_shader_parameter("target", RING_TARGET / half)
	_ring_mat.set_shader_parameter("width", w)
	_ring_mat.set_shader_parameter("alpha", a)
	_ring_mat.set_shader_parameter("col", OPAL.lerp(Color.WHITE, 0.45) if close else OPAL)
	_ball.scale = Vector3.ONE * (1.0 + 0.12 * sin(_t * 14.0))
	_light.light_energy = 0.5 + (0.4 if close else 0.0)
	if randf() < delta * 14.0:
		FX.burst(get_parent(), global_position, COLOR, 1, 0.3, 0.07, 0.0, 0.4)


## Called by the player's swing.
func struck() -> void:
	_pop(false)


func _pop(dodged: bool) -> void:
	if _done:
		return
	_done = true
	FX.burst(get_parent(), global_position, OPAL if dodged else COLOR, 16 if dodged else 10, 3.5, 0.12, 0.0, 0.45)
	if dodged:
		FX.burst(get_parent(), global_position, Color(1, 1, 1), 6, 2.0, 0.08, 0.0, 0.3)
	Sfx.play_at("seeker_pop", global_position)
	queue_free()


## It hit you: a small spore puff, no lingering cloud.
func _burst() -> void:
	if _done:
		return
	_done = true
	FX.burst(get_parent(), global_position, COLOR, 18, 2.0, 0.2, -1.0, 0.8)
	Sfx.play_at("spore_puff", global_position)
	queue_free()
