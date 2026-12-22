extends "res://scripts/World/sand_arc.gd"
## The Sentries' dash attack: the arc as a curtain (DashVeil). The Unblinking Sentry's middle eyes send one as wide as its
## other arcs, so nothing but a dash gets you through; the floor Sentry's (AbShoot.curtain) is narrow, and a dash or slide out
## past its end still counts. Both took the place of a flying eyeball.

const MID := 1.15                      # where it is measured from (walls stop it at this height)

var _veil: ShaderMaterial
var _torn_t := -1.0                    # s since you dashed through it, at...
var _torn_at := 0.0                    # ... metres along it, for its size then
var _torn_r := 1.0


func _init() -> void:
	height = MID


func _ready() -> void:
	super._ready()
	_veil = DashVeil.make(Color(0.30, 0.04, 0.08), Color(1.0, 0.36, 0.26))


func _along(pos: Vector3) -> float:
	var d := pos - global_position
	d.y = 0.0
	return _forward.signed_angle_to(d, Vector3.UP) * _radius


func _draw_arc(alpha: float) -> void:
	_beam.clear_surfaces()
	_veil.set_shader_parameter("solid", alpha)
	var p := get_tree().get_first_node_in_group("Player") as Player
	if _torn_t >= 0.0:
		_torn_t += get_physics_process_delta_time()
		DashVeil.tear(_veil, _torn_at * _radius / _torn_r, _torn_t)
	elif p and not _returning:
		DashVeil.follow(_veil, _along(p.global_position), eta(p))
	_veil.set_shader_parameter("ends", half_angle * _radius)
	var foot := Vector3.DOWN * (height - 0.03)
	var started := false
	for i in SLICES:
		if _limits[i] < _radius:
			continue
		if not started:
			_beam.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _veil)
			started = true
		var u := (2.0 * i / SLICES - 1.0) * half_angle * _radius
		var w := (2.0 * (i + 1) / SLICES - 1.0) * half_angle * _radius
		DashVeil.piece(_beam, _ray(float(i) / SLICES) * _radius + foot, _ray(float(i + 1) / SLICES) * _radius + foot, u, w)
	if started:
		_beam.surface_end()


func _cross_player(p: Player, previous: float) -> void:
	var d := _distance(p.global_position)
	if d < 0.0:
		super._cross_player(p, previous)           # out past its end in time
		return
	if d < previous - 0.5 or d > _radius:
		return
	_passed = true
	if p.global_position.y - Player.FEET > global_position.y - height + DashVeil.TALL:
		return
	if p.try_reflect(self):
		judged.emit("mirror")
		return
	if not Enemy.strike_player(p, damage, self, 4.0, ["dash"]):
		_torn_t = 0.0
		_torn_at = _along(p.global_position)
		_torn_r = _radius
		DashVeil.broke(p)
		judged.emit("dodge")
		return
	judged.emit("block" if p.melee.just_blocked() else "hit")
