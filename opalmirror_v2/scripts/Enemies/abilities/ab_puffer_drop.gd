extends AbPuffer
class_name AbPufferDrop
## SPOREMOTHER - Umbrella drop. She floats up over your head and opens her tentacles like an umbrella; its shadow closes in on you.
## It stays over you until LOCK s before she lands, too late to walk out of: dash clear. She sits squashed on the floor with mushrooms
## heaving up round her, then they go out in a ring: jump it. A spore for each.
## From the third stage it can be a double ("Double"): the ring's heave throws her straight back up over you for another.

const WAVE := preload("res://scripts/World/shockwave.gd")
const CUE := preload("res://audio/sfx/enemy/mother_drop.wav")
const SKIN := {"pieces": preload("res://assets/models/fx/spore_ring.glb"), "tint": Color(0.45, 0.9, 0.3), "hot": Color(0.85, 1.0, 0.6),
		"deep": Color(0.5, 0.85, 0.5)}
const WINDS := [1.35, 1.15, 1.08, 1.02]  # s, by stage
const AGAIN := [1.2, 1.2, 1.2, 1.1]                # ...and the second of a double: time to land from the ring's jump and dash
const REACH := 2.3                # m from her middle that she comes down on
const HIGH := 4.3                 # m over the floor she drops from
const FALL := 0.22                # s
const LOCK := 0.3                 # s before she lands that she stops following you (you run 1.9 m in that)
const RING_WAIT := 0.45           # s from landing to the ring
const RING_R := 1.5
const RING_SPEED := 8.0
const RING_REACH := 11.0
const GET_UP := 0.35              # s after the ring leaves: the next attack begins with it still running

enum Phase { WIND, FALL, SQUASH, UP }
var phase := Phase.WIND
var _hover := 0.0
var _wind: float = WINDS[0]
var _floor := 0.0
var _mask := 0
var _shade: MeshInstance3D
var _held: GeodeRing
var _ring: Node3D
var bounces := 0                  # drops still to come after this one
var _was_in := false              # you were under her when you dashed


func _init() -> void:
	super()
	dodged_by = ["dash"]
	windup = WINDS[0] + FALL


func enter():
	_hover = enemy.hover_height
	_mask = enemy.collision_mask
	bounces = 1 if boss().now == "Double" else 0
	_ring = null
	_rise(WINDS[mini(boss().stage, 3)])


func _rise(wind: float) -> void:
	phase = Phase.WIND
	_t = 0.0
	_wind = wind
	windup = _wind + FALL
	_was_in = false
	enemy.hover_height = HIGH
	enemy.play_attack_anim("drop", _wind + FALL)
	enemy.telegraph(_wind + FALL)
	play_cue(CUE)
	_cue_player.pitch_scale = 1.8 / windup        # (the cue is 1.8 s long)
	if enemy.player:
		enemy.add_collision_exception_with(enemy.player)
	_shade = _make_shade()


func step(_delta: float) -> void:
	match phase:
		Phase.WIND:
			enemy.strike_in = minf(_wind + FALL - _t, _ring_in())
			_show_shade(_t / _wind)
			if _t >= _wind:
				phase = Phase.FALL
				_t = 0.0
				_floor = enemy.floor_point().y
				enemy.kinematic = true
				enemy.unstoppable = true
				enemy.collision_mask = 0
				Sfx.play_at("whoosh_heavy", enemy.center(), 1.0, 0.7)
		Phase.FALL:
			enemy.strike_in = maxf(FALL - _t, 0.0)
			_show_shade(1.0)
		Phase.SQUASH:
			var u := _t / RING_WAIT
			if is_instance_valid(_held):
				_held.show_held(RING_R, smoothstep(0.0, 0.8, u))
			enemy.strike_in = RING_WAIT - _t + _ring_eta()
			if _t >= RING_WAIT:
				_send_ring()
		Phase.UP:
			enemy.strike_in = _ring_in()
			if bounces > 0:
				bounces -= 1
				_rise(AGAIN[mini(boss().stage, 3)])
			elif _t >= GET_UP:
				done()


func _ring_in() -> float:
	return _ring.time_to_contact(enemy.player) if is_instance_valid(_ring) and enemy.player_alive() else 99.0


func _ring_eta() -> float:
	return maxf(to_you().length() - RING_R - 0.8, 0.0) / RING_SPEED if enemy.player_alive() else 99.0


func physics_process(delta: float):
	match phase:
		Phase.WIND:
			var way := to_you() if enemy.player_alive() else Vector3.ZERO
			if _t < _wind + FALL - LOCK:
				# over you well before the end, and with you from then on
				enemy.move(way, minf(way.length() * 9.0, lerpf(5.0, 13.0, clampf(_t / 0.6, 0.0, 1.0))))
			else:
				enemy.stop()
		Phase.FALL:
			enemy.velocity = Vector3.DOWN * clampf((enemy.global_position.y - _floor) / maxf(FALL - _t, delta), 0.0, 60.0)
			if _t >= FALL or enemy.global_position.y <= _floor + 0.05:
				enemy.global_position.y = _floor + 0.02
				_land()
		_:
			enemy.stop()


func _land() -> void:
	phase = Phase.SQUASH
	_t = 0.0
	enemy.velocity = Vector3.ZERO
	enemy.kinematic = false
	enemy.unstoppable = false
	enemy.collision_mask = _mask
	enemy.hover_height = 0.05
	enemy.reset_hover_base()
	enemy.winding = 0.0
	_free_shade()
	var lvl := enemy.get_parent()
	var at := enemy.floor_point()
	FX.dust_ring(lvl, at, 2.2, SporeWeb.COLOR.darkened(0.35))
	FX.puffs(lvl, at + Vector3.UP * 0.3, SporeWeb.COLOR, 18, 4.0, 0.25, -1.0, 0.6)
	Sfx.play_at("mother_land", at + Vector3.UP * 0.5, 2.0)
	_judge()
	_held = GeodeRing.new()
	_held.wear(SKIN)
	_held.setup(GeodeRing.Kind.LOW, RING_REACH, RING_R)
	lvl.add_child(_held)
	_held.global_position = at + Vector3.UP * 0.04
	_held.show_held(RING_R, 0.0)
	if enemy.player_alive():
		enemy.player.add_shake(0.45)


## Under her as she lands: hurt, unless you are in the middle of the dash out. Out from under her by a dash just now: clean.
func _judge() -> void:
	if not enemy.player_alive() or absf(enemy.height_gap()) > 3.0:
		return
	var p := enemy.player
	var melee := p.melee
	var hp := p.health_component.health
	var in_it := to_you().length() < REACH
	var was := melee.move_origin - enemy.global_position
	was.y = 0.0
	var from_it := was.length() < REACH + 0.2
	if in_it and not from_it:
		enemy.hit_player(damage_mult, 6.0)
		return
	if from_it and melee.try_dodge(["dash"], LOCK + 0.2):
		boss().dodged(enemy.floor_point() + Vector3.UP * 0.8, 1, true)
	elif in_it:
		enemy.hit_player(damage_mult, 6.0)
		if p.health_component.health < hp:
			p.velocity += to_you().normalized() * 3.0


func _send_ring() -> void:
	phase = Phase.UP
	_t = 0.0
	enemy.hover_height = _hover
	enemy.reset_hover_base()
	var lvl := enemy.get_parent()
	var wave := WAVE.new()
	wave.look = _held
	wave.show_from = RING_R
	_held = null
	lvl.add_child(wave)
	wave.setup(enemy.floor_point(), RING_SPEED, RING_REACH, enemy.attack_damage * damage_mult, enemy)
	wave._r = RING_R
	var b := boss()
	wave.cleared.connect(func() -> void: b.dodged(b.enemy.player.global_position + Vector3.DOWN * 0.8, 1))
	_ring = wave
	Sfx.play_at("mother_ring", enemy.floor_point() + Vector3.UP * 0.4)


# ---------------------------------------------------------------- her shadow on the floor

const SHADE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
uniform vec3 rim : source_color = vec3(0.55, 0.9, 0.35);
uniform float k = 0.0;          // 0 high up .. 1 about to drop
void fragment() {
	vec2 p = (floor(UV * 64.0) + 0.5) / 64.0 * 2.0 - 1.0;
	float a = atan(p.y, p.x) + TIME * 0.25;
	float web = 0.5 + 0.5 * cos(a * 8.0);                    // the eight tentacles, and the skin sagging between them
	float edge = 0.86 + 0.13 * pow(web, 3.0);
	float r = length(p);
	float rib = step(0.965, web) * step(0.2, r);
	float on = 1.0 - step(edge, r);
	float line = on * step(edge - 0.07, r);
	ALBEDO = mix(vec3(0.02, 0.05, 0.03), rim, max(line, rib * 0.35 * k));
	ALPHA = on * mix(0.15, 0.62, k) + line * (0.2 + 0.4 * k);
}
"""


func _make_shade() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * REACH * 2.0 / 0.93
	plane.material = GeodeRing._shader(SHADE)
	mi.mesh = plane
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	enemy.get_parent().add_child(mi)
	return mi


func _show_shade(u: float) -> void:
	if not is_instance_valid(_shade):
		return
	_shade.global_position = enemy.floor_point() + Vector3.UP * 0.05
	_shade.scale = Vector3.ONE * lerpf(0.35, 1.0, smoothstep(0.0, 0.55, u))
	(_shade.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("k", smoothstep(0.1, 1.0, u))


func _free_shade() -> void:
	if is_instance_valid(_shade):
		_shade.queue_free()
	_shade = null


func exit():
	super()
	_free_shade()
	if is_instance_valid(_held):
		_held.queue_free()
	_held = null
	enemy.kinematic = false
	enemy.velocity = Vector3.ZERO
	enemy.collision_mask = _mask
	enemy.hover_height = _hover
	enemy.reset_hover_base()
	if is_instance_valid(enemy.player):
		enemy.remove_collision_exception_with(enemy.player)
