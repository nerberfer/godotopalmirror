extends EnemyAbility
class_name AbCharge
## OPALBUSTER - Wrecker charge (Dec 20 2026; the game's first combo breaker, `breaker`: landing it ends your string).
##   WINDUP (WIND_HEAVY 2.0 s, committed, `opal_wreck`: a bellow, two hoof scrapes, and the breakers' dissonant
##          crystal drone): it rears up and roars, drops low and scrapes its foot. Its crystals burn breaker red
##          (BREAKER_COLOR) and a red lane (`_lane`) runs from it along its aim for the last LANE_FROM s.
##   RUN:   it barrels along the lane at SPEED, steering at you (STEER rad/s) until DODGE_TIME before it reaches
##          you, then holds its line. Walking can't clear it; a dash or slide out of the lane late (a lane exit,
##          like the Scarab's dive) dodges it and primes a counter. Running into it hurts, mid-dash too (no
##          contact dodge), and ends your string.
##   CRASH: if it runs into a wall or a CrystalPillar (its own thrown crystals grow them; the pillar shatters) it is
##          stunned and Exposed for STUN s (a hold stops that clock, up to STUN_MAX): bait it into one.
##   SKID:  missing with nothing to stop it, it skids to a halt and turns round, no opening.

const SPEED := 11.0
const RUN_MAX := 1.3             # s at most
const STEER := 1.8               # rad/s it turns toward you while running
const HIT_R := 0.9               # contact: its body radius plus this
const LANE_HALF := 1.2           # judged lane (an exit counter needs your old spot inside it)
const LANE_FROM := 1.1           # the lane shows for this much of the wind-up's end
const LANE_LEN := 13.0
const STUN := 2.4
const STUN_MAX := 4.0
const SKID := 0.7
const KNOCK := 10.0
const CRYSTAL := Color(0.95, 0.5, 0.85)
const STONE := Color(0.55, 0.5, 0.55)

const CUE := preload("res://audio/sfx/enemy/opal_wreck.wav")

const LANE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.2, 0.14, 1.0);
uniform float power = 0.0;
uniform float flare = 0.0;
void fragment() {
	// UV.x across the lane, UV.y along it (0 at the Opalbuster). Pixel steps keep it in the game's look.
	float across = abs(UV.x - 0.5) * 2.0;
	float px = floor(UV.y * 52.0) / 52.0;
	float rim = step(0.86, across);
	float chev = step(0.62, fract(px * 7.0 - across * 0.55 - TIME * 2.4));
	float fade = (1.0 - smoothstep(0.55, 1.0, px)) * smoothstep(0.0, 0.04, px);
	float a = (rim * 0.85 + chev * (1.0 - rim) * 0.4 + 0.08) * fade * clamp(power + flare, 0.0, 1.6);
	ALBEDO = tint.rgb * a;
}
"""

enum Phase { WINDUP, RUN, STUNNED, SKID }
var _phase := Phase.WINDUP
var _t := 0.0
var _dir := Vector3.FORWARD
var _hit := false
var _locked := false
var _start := Vector3.ZERO
var _stun_t := 0.0
var _stun_time := 0.0
var _skid_v := Vector3.ZERO
var _lane: MeshInstance3D
var _lane_mat: ShaderMaterial
var _lane_len := LANE_LEN


func _init() -> void:
	windup = WIND_HEAVY
	breaker = true
	committed = true
	dodged_by = []


func enter():
	_phase = Phase.WINDUP
	_t = windup
	_hit = false
	_locked = false
	enemy.stop()
	enemy.play_attack_anim("wreck_windup", windup)
	enemy.telegraph(windup)
	play_cue(CUE, -2.0)
	_aim()


func process(delta: float):
	_t -= delta
	match _phase:
		Phase.WINDUP:
			_aim()
			var k := clampf((LANE_FROM - _t) / LANE_FROM, 0.0, 1.0)
			_tint(0.35 + 0.65 * clampf(1.0 - _t / windup, 0.0, 1.0))
			_show_lane(k, 0.0)
			if _t <= 0.0:
				_launch()
		Phase.RUN:
			if not _hit and enemy.player_alive():   # lands when it reaches you (Enemy.strike_in)
				var ahead := (enemy.player.global_position - enemy.global_position).dot(_dir)
				enemy.strike_in = maxf(ahead - enemy.body_radius - HIT_R, 0.0) / SPEED if ahead > -0.5 else 99.0
			else:
				enemy.strike_in = 99.0
			_show_lane(1.0 - clampf((RUN_MAX - _t) / 0.5, 0.0, 1.0), 0.6 if _locked else 0.0)
			if not _hit and enemy.player_alive():
				var flat := enemy.player.global_position - enemy.global_position
				flat.y = 0.0
				if flat.length() < enemy.body_radius + HIT_R and absf(enemy.height_gap()) < 1.6:
					_hit = true
					enemy.hit_player(damage_mult, KNOCK)  # a breaker: this ends your string (Enemy.hit_player)
					enemy.player.add_shake(0.8)
				elif _left_lane():
					_hit = true
			if _t <= 0.0:
				_skid()
		Phase.STUNNED:
			if not enemy.is_held():
				_stun_t += delta
			_stun_time += delta
			if _stun_t >= STUN or _stun_time >= STUN_MAX:
				finish()
		Phase.SKID:
			if _t <= 0.0:
				finish()


func physics_process(delta: float):
	match _phase:
		Phase.RUN:
			_steer(delta)
			enemy.move(_dir, SPEED)
			if _t < RUN_MAX - 0.08:
				for i in enemy.get_slide_collision_count():
					var c := enemy.get_slide_collision(i)
					if c.get_collider() is CrystalPillar:
						(c.get_collider() as CrystalPillar).shatter()
						_crash(true)
						return
				if enemy.wall_hit_normal() != Vector3.ZERO:
					_crash(false)
		Phase.SKID:
			_skid_v = _skid_v.move_toward(Vector3.ZERO, 14.0 * delta)
			enemy.move(_skid_v.normalized() if _skid_v.length() > 0.01 else _dir, _skid_v.length())
		_:
			enemy.stop()


func _aim() -> void:
	var d := enemy.direction_to_player()
	d.y = 0.0
	if d.length() > 0.01:
		_dir = d.normalized()


## While running it turns toward you, until you're DODGE_TIME away (then it holds its line) or it's past you.
func _steer(delta: float) -> void:
	if _locked or _hit or not enemy.player_alive():
		return
	if enemy.strike_in < MeleeCombo.DODGE_TIME:
		_locked = true
		enemy.face_lock = _dir
		return
	var want := enemy.player.global_position - enemy.global_position
	want.y = 0.0
	if want.length() < 0.1 or want.dot(_dir) < 0.0:
		return
	var ang := _dir.signed_angle_to(want.normalized(), Vector3.UP)
	_dir = _dir.rotated(Vector3.UP, clampf(ang, -STEER * delta, STEER * delta)).normalized()
	enemy.face_lock = _dir


func _launch() -> void:
	if not enemy.player_alive():
		finish()
		return
	_phase = Phase.RUN
	_t = RUN_MAX
	_start = enemy.global_position
	enemy.unstoppable = true
	enemy.winding = 0.0
	enemy.face_lock = _dir
	var ahead := (enemy.player.global_position - enemy.global_position).dot(_dir)
	enemy.strike_in = maxf(ahead - enemy.body_radius - HIT_R, 0.0) / SPEED    # the wind-up's countdown is over: now distance
	enemy.play_anim("charge", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.8)
	Sfx.play_at("whoosh_heavy", enemy.center(), 0.0, 0.75)


## A lane exit: your last dash or slide started in its path, it has reached that spot, and you are clear of it.
func _left_lane() -> bool:
	var melee := enemy.player.melee
	if not melee.can_evade():
		return false
	var o := melee.move_origin - enemy.global_position
	o.y = 0.0
	var side := _dir.cross(Vector3.UP)
	if o.dot(_dir) > enemy.body_radius + HIT_R or absf(o.dot(side)) > LANE_HALF + 0.4:
		return false                                  # not reached your old spot yet, or it wasn't in the lane
	var now := enemy.player.global_position - enemy.global_position
	now.y = 0.0
	if now.length() < enemy.body_radius + HIT_R + 0.2:
		return false
	return melee.try_evade()


func _crash(pillar: bool) -> void:
	_phase = Phase.STUNNED
	_stun_t = 0.0
	_stun_time = 0.0
	enemy.unstoppable = false
	enemy.strike_in = 99.0
	enemy.face_lock = Vector3.ZERO
	enemy.calm(0.15)
	_tint(0.0)
	_show_lane(0.0, 0.0)
	enemy.play_anim("stunned", 1.0, true)
	enemy.expose_weak(STUN)
	var at := enemy.center() + _dir * enemy.body_radius
	FX.debris(enemy.get_parent(), at, STONE, 18, 4.0)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.5, CRYSTAL, 10, 3.5, 0.12)
	FX.puffs(enemy.get_parent(), enemy.floor_point() + _dir * 0.6, STONE, 8, 1.5)
	if not pillar:
		Sfx.play_at("opal_crash", at)
	if enemy.player_alive() and enemy.distance_to_player() < 12.0:
		enemy.player.add_shake(0.5)


func _skid() -> void:
	_phase = Phase.SKID
	_t = SKID
	enemy.unstoppable = false
	enemy.strike_in = 99.0
	enemy.face_lock = Vector3.ZERO
	enemy.calm(0.2)
	_tint(0.0)
	_show_lane(0.0, 0.0)
	_skid_v = _dir * SPEED * 0.45
	enemy.play_anim("land", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.6)


## The crystals burn breaker red as the wind-up builds.
func _tint(k: float) -> void:
	var m := enemy.model as EnemyModel
	if m:
		var c := BREAKER_COLOR
		c.a = k
		m.glow_tint = c


## The red lane on the floor ahead, along the aim; it stops at the first wall.
func _show_lane(power: float, flare: float) -> void:
	if power <= 0.0 and flare <= 0.0:
		if _lane:
			_lane.visible = false
		return
	if _lane == null or not is_instance_valid(_lane):
		_lane = MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(LANE_HALF * 2.0, 1.0)
		_lane.mesh = pm
		_lane_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = LANE_SHADER
		_lane_mat.shader = sh
		_lane_mat.set_shader_parameter("tint", BREAKER_COLOR)
		_lane.material_override = _lane_mat
		_lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		enemy.get_parent().add_child(_lane)
		enemy.health_component.died.connect(_lane.queue_free)
	_lane.visible = true
	var from := enemy.floor_point() + Vector3.UP * 0.04
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.6, from + Vector3.UP * 0.6 + _dir * LANE_LEN, 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	_lane_len = from.distance_to(Vector3(hit.position.x, from.y, hit.position.z)) if not hit.is_empty() else LANE_LEN
	_lane_len = maxf(_lane_len, 1.0)
	# the plane's +Z end is UV.y = 1: lay it from the Opalbuster's feet outward
	var b := Basis.looking_at(-_dir, Vector3.UP)
	_lane.global_transform = Transform3D(b.scaled_local(Vector3(1.0, 1.0, _lane_len)), from + _dir * _lane_len * 0.5)
	_lane_mat.set_shader_parameter("power", power)
	_lane_mat.set_shader_parameter("flare", flare)


func exit():
	super.exit()
	_tint(0.0)
	_show_lane(0.0, 0.0)
	enemy.play_anim(enemy.idle_anim)
