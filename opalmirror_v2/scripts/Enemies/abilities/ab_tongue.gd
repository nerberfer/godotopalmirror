extends AbSnare
class_name AbTongue
## TOAD LEAPER - Tongue (Drayton, Dec 13 2026: Grotto asks you to combine moves).
##   A wet slurp (toad_slurp) and a WIND_STD wind-up: the toad stops and opens its mouth, nothing else
##   (Drayton, Dec 18 2026: no aim bar; it still turns its aim with you until lock_time before it fires).
##   Then a high sideways lash (Drayton, Dec 18 2026: a straight shot at your face read as "dash it",
##   not "duck it"): the tongue shoots out to one side (LASH_OUT), level at head height (HEIGHT above
##   its feet), and whips across to the other side (LASH_ARC either side of you, over LASH_SWEEP). A
##   sideways dash can't beat a sweep, so you go under: sliding or crouching as it passes is a
##   counter. Standing in it (a dash included) you're caught, the tongue sticks to you and yanks you
##   to the toad. It pairs with the swipe: a low edge means jump, a high tongue means duck.
##   It is a drawn tongue (flat, tapering, a sticky bulb on the end, bowed by the whip, sagging and
##   wobbling as it comes back), not a beam.
## Committed: a combo hold or a stagger can't cut it. About half the time (chain_chance) it goes
## straight into a committed Hop (AbHop.chained), so you slide and then jump: the second dodge
## chains onto the first counter (MeleeCombo chained dodges). Without the hop, its throat opens now.
const HEIGHT := 1.6
const THROAT_OPEN := 1.5           # s the throat sac stays open (weak spot) after the sequence
const PAST := 3.0                  # m the tongue reaches beyond its max range: backing off won't clear it
const AIM_W := 0.07                # aim line radius: a thick bar at chest height reads as "go under"
@export var chain_chance := 0.5

const LASH_OUT := 0.16             # s the tongue takes to shoot out to the side
const LASH_SWEEP := 0.42           # s it takes to whip across
const LASH_ARC := 55.0             # degrees either side of where you stood when it locked
const LASH_BOW := 0.9              # m the middle of the tongue trails behind its tip at full speed

var _under := false
var _lt := 0.0                     # time since it fired
var _side := 1.0                   # which side it starts on (+1 = its left)
var _ang := 0.0                    # where the tongue points now, radians from _dir about up
var _cur := Vector3.FORWARD        # ...as a direction
var _bow := 0.0                    # 0..1 how hard it is whipping now (bends the drawn tongue)

# the drawn tongue
const T_SEG := 14                  # rings along it
const T_SIDES := 8
const T_MOUTH := Vector3(0.0, -0.06, 0.3)       # inside the open mouth, from the jaw's hinge (up, forward), m
const T_COL := Color(0.84, 0.33, 0.4)
const T_TIP := Color(0.98, 0.58, 0.6)
const T_GROOVE := Color(0.58, 0.17, 0.26)
const T_EDGE := 0.02              # outline thickness, m
var _tongue: MeshInstance3D
var _skel: Skeleton3D
var _jaw := -1
var _chest := -1


func _init() -> void:
	super()
	dodged_by = ["slide"]
	committed = true
	windup = WIND_STD
	min_range = 3.0
	max_range = 7.0
	cooldown = 3.5
	weight = 2.5
	lock_time = 0.2
	whip_time = 0.15
	hit_width = 0.6
	pull_speed = 9.0
	origin_height = HEIGHT
	anim = "tongue"
	show_aim = false


func enter():
	_under = false
	super()
	if is_instance_valid(_vine):
		_vine.mesh = null                            # the beam's place is taken by the drawn tongue
	_tongue = MeshInstance3D.new()
	_tongue.mesh = ImmediateMesh.new()
	_tongue.top_level = true
	_tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tongue.visible = false
	enemy.add_child(_tongue)
	_tongue.global_transform = Transform3D.IDENTITY
	if _skel == null:
		var found := enemy.find_children("*", "Skeleton3D", true, false)
		if found.size() > 0:
			_skel = found[0] as Skeleton3D
			_jaw = _skel.find_bone("Jaw")
			_chest = _skel.find_bone("Chest")


func process(delta: float):
	if _phase == Phase.AIM or _phase == Phase.LOCK:
		var was := _phase
		super(delta)
		if was == Phase.LOCK and _phase == Phase.WHIP:
			Sfx.play_at("toad_tongue", _mouth())    # the wet crack as it fires: the wind-up is over
			_lt = 0.0
			_side = 1.0 if randf() < 0.5 else -1.0
			_ang = _side * deg_to_rad(LASH_ARC)
			_point()
			enemy.strike_in = LASH_OUT + LASH_SWEEP * 0.5
		return
	_t -= delta
	if _phase == Phase.WHIP:
		_lt += delta
		var arc := deg_to_rad(LASH_ARC)
		var k := clampf((_lt - LASH_OUT) / LASH_SWEEP, 0.0, 1.0)
		var prev := _ang
		_ang = _side * arc * (1.0 - 2.0 * smoothstep(0.0, 1.0, k))
		_bow = sin(PI * k)
		_point()
		var out := clampf(_lt / LASH_OUT, 0.0, 1.0)
		if not _hit and not _under and _lt >= LASH_OUT:
			_sweep_hit(prev, _ang)
		if _hit:
			_phase = Phase.RETRACT
			_t = 0.3
		elif k >= 1.0:
			_phase = Phase.RETRACT
			_t = 0.3
		_place(_vine, vine_width, _len * out)
	else:
		_bow = 0.0
		_place(_vine, vine_width, _len * clampf(_t / 0.3, 0.0, 1.0))
		if _t <= 0.0:
			finish()


## Point the tongue along _ang and find how far it reaches that way (max range + PAST, or a wall).
func _point() -> void:
	_cur = _dir.rotated(Vector3.UP, _ang)
	var from := _origin()
	var q := PhysicsRayQueryParameters3D.create(from, from + _cur * (max_range + PAST), 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	_len = from.distance_to(hit.position) if not hit.is_empty() else max_range + PAST


## Did the tongue pass your bearing between two angles of its sweep? Then you're under it, over it or caught.
func _sweep_hit(prev: float, now: float) -> void:
	if not enemy.player_alive():
		return
	var p: Player = enemy.player
	var rel := p.global_position - _origin()
	rel.y = 0.0
	var dist := rel.length()
	if dist < 0.05 or dist > _len + 0.5:
		return
	var bearing := _dir.signed_angle_to(rel / dist, Vector3.UP)
	var half := atan2(hit_width, dist)               # your width, as an angle from the toad
	if bearing < minf(prev, now) - half or bearing > maxf(prev, now) + half:
		return
	_contact(p)


func _clear_beams() -> void:
	super()
	if is_instance_valid(_tongue):
		_tongue.queue_free()
	_tongue = null


## The tongue replaces the vine beam: same calls, drawn as a tongue from the mouth.
func _place(mi: MeshInstance3D, radius: float, length: float) -> void:
	if mi != _vine or mi == null:
		super(mi, radius, length)
		return
	_draw_tongue(length)


## Where the tongue leaves the toad: inside its open mouth (the model's Jaw joint), else the hit line's start.
func _mouth() -> Vector3:
	if _skel != null and is_instance_valid(_skel) and _jaw >= 0:
		var b := (_skel.global_transform * _skel.get_bone_global_pose(_chest if _chest >= 0 else _jaw)).basis.orthonormalized()
		var at := (_skel.global_transform * _skel.get_bone_global_pose(_jaw)).origin
		return at + b * T_MOUTH
	return _origin()


static var _t_mat: StandardMaterial3D
static var _t_edge: StandardMaterial3D

func _draw_tongue(length: float) -> void:
	if not is_instance_valid(_tongue):
		return
	var im := _tongue.mesh as ImmediateMesh
	im.clear_surfaces()
	_tongue.visible = length > 0.05
	if not _tongue.visible:
		return
	if _t_mat == null:
		_t_mat = StandardMaterial3D.new()
		_t_mat.vertex_color_use_as_albedo = true
		_t_mat.roughness = 0.35
		_t_mat.emission_enabled = true
		_t_mat.emission = Color(0.4, 0.13, 0.17)       # it has to read as pink flesh in a dark room
		_t_edge = StandardMaterial3D.new()
		_t_edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_t_edge.albedo_color = Color(0.05, 0.02, 0.03)
		_t_edge.cull_mode = BaseMaterial3D.CULL_FRONT
	var root := _mouth()
	var back := _phase == Phase.RETRACT
	var tip := _origin() + _cur * length
	var slack := 0.0
	if back:
		slack = 1.0 - clampf(_t / 0.3, 0.0, 1.0)
		if _hit and enemy.player_alive():
			var p: Player = enemy.player                # stuck to your chest while it reels you in
			var to_me := root - p.global_position
			to_me.y = 0.0
			tip = p.global_position + to_me.normalized() * 0.45 + Vector3.UP * 0.15
			tip = root.lerp(tip, clampf(_t / 0.3 * 2.0, 0.0, 1.0))
	var span := tip - root
	var total := span.length()
	if total < 0.05:
		_tongue.visible = false
		return
	var fwd := span / total
	var side := fwd.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	var up := side.cross(fwd).normalized()
	var now := Time.get_ticks_msec() * 0.001
	var pts: Array[Vector3] = []
	var rads: Array[float] = []
	for i in T_SEG + 1:
		var u := float(i) / T_SEG
		var arch := sin(PI * u)
		var p := root + span * u - up * arch * (0.05 + 0.3 * slack) * minf(total, 3.0) / 3.0 \
				+ side * sin(u * TAU * 1.5 + now * 30.0) * arch * 0.12 * slack
		p += side * (-_side) * arch * _bow * LASH_BOW * minf(total, 6.0) / 6.0    # the middle trails the whip
		pts.append(p)
		# thick in the mouth, thin along its length, a sticky bulb on the end
		var r := lerpf(0.2, 0.11, smoothstep(0.0, 0.5, u))
		var bulb_from := 1.0 - minf(0.5 / total, 0.5)
		if u > bulb_from:
			var b := (u - bulb_from) / (1.0 - bulb_from)
			r = lerpf(r, 0.25, sin(minf(b * 1.5, 1.0) * PI * 0.5)) * sqrt(maxf(1.0 - pow(maxf(b - 0.45, 0.0) / 0.55, 2.0), 0.0))
		rads.append(r)
	for pass_i in 2:
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _t_mat if pass_i == 0 else _t_edge)
		var grow := 0.0 if pass_i == 0 else T_EDGE
		for i in T_SEG:
			for k in T_SIDES:
				var quad := [[i, k], [i + 1, k + 1], [i + 1, k], [i, k], [i, k + 1], [i + 1, k + 1]]
				for c in quad:
					var j: int = c[0]
					var a := TAU * float(c[1] % T_SIDES) / T_SIDES
					var along := (pts[mini(j + 1, T_SEG)] - pts[maxi(j - 1, 0)]).normalized()
					var s := along.cross(Vector3.UP)
					s = s.normalized() if s.length() > 0.01 else side
					var n := s.cross(along).normalized()
					var rr := rads[j] + (grow if rads[j] > 0.001 else grow * 0.5)
					# a broad tongue: 1.25 across, 0.8 thick
					var off := s * cos(a) * rr * 1.25 + n * sin(a) * rr * 0.8
					var uu := float(j) / T_SEG
					var col := T_COL.lerp(T_TIP, smoothstep(0.55, 1.0, uu))
					if c[1] % T_SIDES == 2:
						col = col.lerp(T_GROOVE, 0.8 * (1.0 - smoothstep(0.7, 0.95, uu)))   # the groove down its middle
					elif sin(a) < -0.5:
						col = col.darkened(0.25)                                             # its underside
					im.surface_set_normal((s * cos(a) * 0.8 + n * sin(a) * 1.25).normalized())
					im.surface_set_color(col)
					im.surface_add_vertex(pts[j] + off)
		im.surface_end()


## Aim level, at HEIGHT: the line runs flat toward you, to max range or the first wall.
func _track() -> void:
	if not enemy.player_alive():
		return
	var p: Player = enemy.player
	var flat := p.global_position + Vector3(p.velocity.x, 0.0, p.velocity.z) * lead - enemy.global_position
	flat.y = 0.0
	if flat.length() < 0.01:
		return
	_dir = flat.normalized()
	var from := _origin()
	var q := PhysicsRayQueryParameters3D.create(from, from + _dir * (max_range + PAST), 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	_len = from.distance_to(hit.position) if not hit.is_empty() else max_range + PAST
	_place(_aim, AIM_W, _len)


func _check_hit(reach: float) -> void:
	if not enemy.player_alive():
		return
	var p: Player = enemy.player
	var from := _origin()
	var rel := p.global_position - from
	rel.y = 0.0
	var along := rel.dot(_dir)
	if along <= 0.0 or along > reach + 0.5 or (rel - _dir * along).length() > hit_width:
		return
	_contact(p)


## The tongue is on you: ducked under it (a counter), jumped over it, or caught and pulled.
func _contact(p: Player) -> void:
	var from := _origin()
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var half := (body.shape as CapsuleShape3D).height * 0.5
	if body.global_position.y + half < from.y - 0.05:
		if not _under:
			_under = true
			p.melee.try_dodge(["slide"])           # slid (or crouched) under it on time: a counter
		return
	if body.global_position.y - half > from.y + 0.1:
		return                                       # over it
	_hit = true
	var hp: float = p.health_component.health
	if not Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 0.0, []) \
			or p.health_component.health >= hp:
		return                                       # no damage (immune after a hit, blocked, Ward): no pull
	var pull := enemy.global_position - p.global_position
	pull.y = 0.0
	p.velocity = pull.normalized() * pull_speed + Vector3.UP * 3.5
	p.add_shake(0.35)
	FX.burst(enemy.get_parent(), p.global_position, vine_col, 12, 2.5)


## The tongue is back in: maybe hop straight at you (the two-beat sequence), else the throat opens.
func finish() -> void:
	var hop := enemy.state_machine.get_node_or_null("Hop")
	if hop is AbHop and randf() < chain_chance and enemy.player_alive() and (hop as AbHop).chain_ok() \
			and enemy._group_clear((hop as AbHop).windup):
		_cd = cooldown
		(hop as AbHop).chained = true
		emit_signal("Transitioned", self, "Hop")
		return
	super()
	enemy.expose_weak(THROAT_OPEN)
