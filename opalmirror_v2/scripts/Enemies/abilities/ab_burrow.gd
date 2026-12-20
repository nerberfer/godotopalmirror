extends EnemyAbility
class_name AbBurrow
## Track for up to 1.25 s, stop, then the dust over the burrower grows to the eruption's size and the ground
## rumbles before it erupts. Only the sink is interruptible.
const TUNNEL := 1.25
const TUNNEL_SPEED := 8.0
const RUMBLE := 0.8               # long enough to read the dust swelling to the eruption's size
const EXPOSE := 2.2
const EXPOSED_HEIGHT := 1.65
const STOP_SHORT := 1.15
@export var erupt_radius := 2.0
@export var launch_vy := 9.0

enum Phase { SINK, TUNNEL, RUMBLE, EXPOSED }
var _phase := Phase.SINK
var _t := 0.0
var _dust := 0.0
var _layer := 0
var _mask := 0
var _height := 0.0
var _marker: MeshInstance3D
var _body: CollisionShape3D
var _standing: Shape3D

func _init() -> void:
	dodged_by = ["jump"]

func enter():
	_phase = Phase.SINK
	_t = windup
	_dust = 0.0
	_layer = enemy.collision_layer
	_mask = enemy.collision_mask
	_height = enemy.body_height
	_body = enemy.get_node("CollisionShape3D")
	_standing = _body.shape
	enemy.stop()
	enemy.play_attack_anim("burrow", windup, 2)
	enemy.telegraph(windup)
	enemy.strike_in = windup + TUNNEL + RUMBLE

func process(delta: float):
	_t -= delta
	match _phase:
		Phase.SINK:
			if _t <= 0.0:
				_phase = Phase.TUNNEL
				_t = TUNNEL
				enemy.winding = 0.0
				_go_under(true)
				enemy.play_anim("tunnel", 1.0, true)
		Phase.TUNNEL:
			enemy.strike_in = minf(_t, maxf(0.0, enemy.distance_to_player() - STOP_SHORT) / TUNNEL_SPEED) + RUMBLE
			_trail(delta, 0.6)
			if _t <= 0.0 or enemy.distance_to_player() <= STOP_SHORT + 0.05:
				_phase = Phase.RUMBLE
				_t = RUMBLE
				enemy.stop()
				enemy.play_anim("tunnel", 2.2)
				_dust = 0.0
				Sfx.play_at("burrow", enemy.floor_point(), 0.0, 0.6)
		Phase.RUMBLE:
			enemy.strike_in = _t
			# the tunnel's dust swells out to the eruption's size, faster and faster, while the ground shakes
			var k := clampf(1.0 - _t / RUMBLE, 0.0, 1.0)
			_trail(delta, lerpf(0.6, erupt_radius, k * k * (3.0 - 2.0 * k)), lerpf(0.08, 0.035, k))
			if enemy.player_alive() and enemy.distance_to_player() < erupt_radius * 3.0:
				enemy.player.add_shake(0.012 + 0.03 * k)
			if _t <= 0.0:
				_phase = Phase.EXPOSED
				_t = EXPOSE
				_erupt()
		Phase.EXPOSED:
			if _t <= 0.0:
				finish()

func _trail(delta: float, radius: float, every: float = 0.08) -> void:
	_dust -= delta
	if _dust <= 0.0:
		_dust = every
		FX.dust_ring(enemy.get_parent(), enemy.floor_point(), radius)

func physics_process(delta: float):
	if _phase != Phase.TUNNEL or not enemy.player_alive():
		enemy.stop()
		return
	# Approach at a readable speed without overshooting a nearby player.
	var gap := maxf(0.0, enemy.distance_to_player() - STOP_SHORT)
	# Take the direct line on open ground. A remote navigation waypoint can
	# otherwise pull the short tunnel sideways even with a clear approach.
	var start := enemy.floor_point() + Vector3.UP * 0.4
	var target := enemy.player.global_position + Vector3.DOWN * (Player.FEET - 0.4)
	var query := PhysicsRayQueryParameters3D.create(start, target, 1)
	var clear := enemy.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	var dir := enemy.direction_to_player() if clear else enemy.path_direction_to_player()
	enemy.move(dir, minf(TUNNEL_SPEED, gap / delta))

func _go_under(under: bool) -> void:
	if enemy._shadow:
		enemy._shadow.visible = not under
	enemy.unstoppable = under
	enemy.damage_taken_mult = 0.0 if under else 1.0
	enemy.collision_layer = 0 if under else _layer
	enemy.collision_mask = 1 if under else _mask

func _clear_marker() -> void:
	if is_instance_valid(_marker):
		_marker.hide()
		_marker.queue_free()
		_marker = null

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
	enemy.expose_weak(EXPOSE)
	enemy.calm()
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), erupt_radius)
	FX.debris(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.3, Color(0.55, 0.45, 0.32), 26, 5.0)
	if not enemy.player_alive():
		return
	var p := enemy.player
	var dist := enemy.distance_to_player()
	if dist > erupt_radius:
		var start := p.melee.move_origin - enemy.global_position
		if Vector2(start.x, start.z).length() <= erupt_radius and absf(start.y - Player.FEET) < 0.8:
			p.melee.try_evade()
	elif enemy.height_gap() >= 0.8:
		p.melee.try_dodge(dodged_by)
	elif enemy.height_gap() > -1.8:
		var before := p.health_component.health
		enemy.hit_player(damage_mult, 3.0)
		if p.health_component.health < before:
			p.velocity.y = maxf(p.velocity.y, launch_vy)
			p.add_shake(0.35)

func exit():
	super.exit()
	_clear_marker()
	_go_under(false)
	if _phase == Phase.EXPOSED:
		_body.shape = _standing
		_body.position.y = _height * 0.5
		enemy.body_height = _height
		(enemy.sprite.mesh as QuadMesh).center_offset.y = 0.0
		enemy.close_weak()
