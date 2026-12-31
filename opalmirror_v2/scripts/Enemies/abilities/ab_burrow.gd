extends EnemyAbility
class_name AbBurrow
## It runs under the sand to beneath your feet, then the mound swells to the eruption's size and the ground rumbles
## before it erupts. Only the sink is interruptible.
## The attack that teaches the dash (Drayton, Dec 23 2026: walking on got you clear of it, and it should "teach dash
## dodges to the player early"): it closes in however fast you run and stays under you as it swells, until LOCK before
## it erupts, too late to walk, slide or jump off it. A dash as it rumbles gets you off, and within the dodge time it
## counters; one before the rumble is followed, and with no stamina left you are hit (Drayton: "we should be punishing poor stamina management").
## It feels like one leap of the Elder Burrower's hunt (AbHunt; Drayton, same day): the same swell, rumble cue, burst and
## blow, once, but "a little less punishing": it rumbles longer, and a dash on the cue is never too early.
##
## Underground it shows as a swell of sand running over it, with a banked furrow slumping behind (SandTrail;
## Drayton, Dec 20 2026: no particles, and not the old trail of dust rings, which read as donuts).
const TUNNEL := 2.6               # s at most: 10 m takes 1.25 s if you stand, longer if you run (it gains the same on you)
const TUNNEL_SPEED := 8.0         # m/s it gains on you, on top of how fast you run from it
const TUNNEL_MAX := 18.0
const RUMBLE := 0.75              # as long as its cue (elder_rumble): dash as you hear it (AbHunt.SWELL)
const STAY := 2.2                 # s it stays half out of the sand, open to you
const EXPOSED_HEIGHT := 1.65
const THROW := 4.0                # m/s sideways a hit from right under you throws you
const APART := 1.1                # m between them where their bodies no longer touch
const LOCK := 0.2                 # s before it erupts it stops following you (you walk 1.24 m in that time)
const LEAD := 0.1                 # s of your run it aims ahead of you, so extra move speed doesn't outrun it
const UNDER := 1.0                # m from you the swell starts (it goes on closing in; more than LEAD of any run)
const OVER := 3.0                 # feet this far above its floor are clear of it: no jump gets there
@export var erupt_radius := 2.0
@export var launch_vy := 6.0

enum Phase { SINK, TUNNEL, RUMBLE, EXPOSED }
var _phase := Phase.SINK
var _t := 0.0
var _layer := 0
var _mask := 0
var _height := 0.0
var _marker: MeshInstance3D
var _body: CollisionShape3D
var _standing: Shape3D
var _trail: SandTrail            # the sand moving over it while it's under
var _lead := Vector3.ZERO        # from its body to where its sand is, while that starts at the hole it dived into
var _lead_speed := 0.0
var _way := Vector3.ZERO         # the way it last travelled
var _shaken := false             # you dashed as it rumbled: it stays where it is
var _through: Player             # who it came up inside, until you're apart
const LEAD_TIME := 0.4           # s for the sand to come level with its body

func _init() -> void:
	dodged_by = ["dash"]

func enter():
	_phase = Phase.SINK
	_t = windup
	_shaken = false
	_way = Vector3.ZERO
	_layer = enemy.collision_layer
	_mask = enemy.collision_mask
	_height = enemy.body_height
	_body = enemy.get_node("CollisionShape3D")
	_standing = _body.shape
	enemy.stop()
	enemy.play_attack_anim("burrow", windup, 2)
	enemy.telegraph(windup)
	enemy.strike_in = windup + _eta() + RUMBLE

## s until it is under you.
func _eta() -> float:
	return minf(TUNNEL, enemy.distance_to_player() / TUNNEL_SPEED)

## Fished out of the sand.
func hook_open() -> bool:
	return _phase == Phase.TUNNEL or _phase == Phase.RUMBLE

func process(delta: float):
	_t -= delta
	match _phase:
		Phase.SINK:
			if _t <= 0.0:
				_phase = Phase.TUNNEL
				_t = TUNNEL
				enemy.winding = 0.0
				var hole := enemy.model.find_child("DirtHead", true, false) as Node3D if enemy.model else null
				_lead = hole.global_position - enemy.floor_point() if hole else Vector3.ZERO
				_lead.y = 0.0
				_lead_speed = _lead.length() / LEAD_TIME
				_go_under(true)
				enemy._hold_t = 0.0                  # a hold from above ground doesn't slow it down there
				enemy.play_anim("tunnel", 1.0, true)
		Phase.TUNNEL:
			enemy.strike_in = minf(_t, _eta()) + RUMBLE
			_sand(delta)
			if _t <= 0.0 or enemy.distance_to_player() <= UNDER:
				_phase = Phase.RUMBLE
				_t = RUMBLE
				enemy.play_anim("tunnel", 2.2)
				Sfx.play_at("elder_rumble", enemy.floor_point(), 1.0)
		Phase.RUMBLE:
			enemy.strike_in = _t
			if enemy.player_alive() and enemy.player.melee._last_move in ["dash", "blink"] and enemy.player.melee.move_ago() <= RUMBLE - _t:
				_shaken = true
			# the tunnel's dust swells out to the eruption's size, faster and faster, while the ground shakes
			var k := clampf(1.0 - _t / RUMBLE, 0.0, 1.0)
			_sand(delta)
			_trail.swell(enemy.floor_point(), erupt_radius, k)
			if enemy.player_alive() and enemy.distance_to_player() < erupt_radius * 3.0:
				enemy.player.add_shake(0.01 + 0.03 * k)
			if _t <= 0.0:
				_phase = Phase.EXPOSED
				_t = STAY
				_erupt()
		Phase.EXPOSED:
			if _t <= 0.0:
				finish()

## The sand over it. Its head went in ahead of its body, so the swell sets off from that hole.
func _sand(delta: float) -> void:
	if not is_instance_valid(_trail):
		_trail = SandTrail.make(enemy.get_parent(), enemy.model.death_dust if enemy.model else SandWave.SAND)
	_lead = _lead.move_toward(Vector3.ZERO, delta * _lead_speed)
	_trail.go(enemy.floor_point() + _lead)

## It comes up inside you: neither blocks the other until you're apart. Two bodies standing in each other carried one
## another into the sky.
func _pass_through() -> void:
	var p := enemy.player
	if p == null or enemy.distance_to_player() > APART:
		return
	_through = p
	enemy.add_collision_exception_with(p)
	p.add_collision_exception_with(enemy)

func _process(delta: float) -> void:
	super._process(delta)
	if _through == null:
		return
	if not is_instance_valid(_through):
		_through = null
	elif enemy.distance_to_player() > APART:
		enemy.remove_collision_exception_with(_through)
		_through.remove_collision_exception_with(enemy)
		_through = null

## It is still coming after you.
func _following() -> bool:
	return _phase == Phase.TUNNEL or _phase == Phase.RUMBLE and _t > LOCK and not _shaken

func physics_process(delta: float):
	if not _following() or not enemy.player_alive():
		enemy.stop()
		return
	var run := enemy.player.velocity
	run.y = 0.0
	var to := enemy.player.global_position + run * LEAD - enemy.global_position
	to.y = 0.0
	# Take the direct line on open ground. A remote navigation waypoint can
	# otherwise pull the short tunnel sideways even with a clear approach.
	var start := enemy.floor_point() + Vector3.UP * 0.4
	var target := enemy.player.global_position + Vector3.DOWN * (Player.FEET - 0.4)
	var query := PhysicsRayQueryParameters3D.create(start, target, 1)
	var clear := enemy.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	var dir := to.normalized() if clear else enemy.path_direction_to_player()
	if to.length() > 0.3:
		_way = dir
	# A readable speed toward you if you stand, and the same gain on you if you run.
	var fleeing := maxf(0.0, run.dot(to.normalized()))
	enemy.move(dir, minf(minf(TUNNEL_SPEED + fleeing, TUNNEL_MAX), to.length() / delta))

func _go_under(under: bool) -> void:
	if enemy._shadow:
		enemy._shadow.visible = not under
	if enemy.model:
		enemy.model.hidden = under                 # under the floor only the travelling mound shows (the model's heap read as a donut)
	enemy.unstoppable = under
	enemy.damage_taken_mult = 0.0 if under else 1.0
	enemy.collision_layer = 0 if under else _layer
	enemy.collision_mask = 1 if under else _mask

func _clear_marker() -> void:
	if is_instance_valid(_marker):
		_marker.hide()
		_marker.queue_free()
		_marker = null

## (AbSinkhole: the rope has you.)
func _spares(_p: Player) -> bool:
	return false

func _erupt() -> void:
	_clear_marker()
	_go_under(false)
	enemy.strike_in = 99.0
	enemy.play_anim("erupt", 1.0, true)
	# Lower the mesh independently of the sprite's hit-stop shake. Match the
	# capsule and melee target to the part still above the sand.
	var cap := _standing.duplicate() as CapsuleShape3D
	cap.height = EXPOSED_HEIGHT
	_body.shape = cap
	_body.position.y = EXPOSED_HEIGHT * 0.5
	enemy.body_height = EXPOSED_HEIGHT
	(enemy.sprite.mesh as QuadMesh).center_offset.y = -1.15
	_pass_through()
	enemy.calm()
	if is_instance_valid(_trail):
		_trail.burst()                               # the heap is thrown open round it
	_trail = null
	var at := enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), at, erupt_radius, SandWave.DUST)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.3, SandWave.DUST, 26, 6.0, 0.2, -11.0, 0.8)
	Sfx.play_at("elder_leap", at + Vector3.UP, 1.0)
	if not enemy.player_alive():
		return
	var p := enemy.player
	p.add_shake(0.3 if enemy.distance_to_player() < 6.0 else 0.12)
	var up := enemy.height_gap()
	if up <= -1.8 or up >= OVER or _spares(p):
		return
	var dist := enemy.distance_to_player()
	var from := p.melee.move_origin - enemy.global_position
	var was_in := Vector2(from.x, from.z).length() <= erupt_radius and absf(from.y - Player.FEET) < OVER
	if (dist <= erupt_radius or was_in) and p.melee.try_dodge(dodged_by):
		return
	if dist <= erupt_radius:
		var before := p.health_component.health
		enemy.hit_player(damage_mult, 5.0)
		if p.health_component.health < before:
			p.velocity.y = maxf(p.velocity.y, launch_vy)
			if dist < 1.0:                            # thrown clear of it, not straight up to come down on its head
				p.velocity += (_way if _way != Vector3.ZERO else Vector3.BACK) * THROW

func exit():
	super.exit()
	_clear_marker()
	if is_instance_valid(_trail):
		_trail.release()
	_trail = null
	_go_under(false)
	if _phase == Phase.EXPOSED:
		_body.shape = _standing
		_body.position.y = _height * 0.5
		enemy.body_height = _height
		(enemy.sprite.mesh as QuadMesh).center_offset.y = 0.0
		enemy.close_weak()
