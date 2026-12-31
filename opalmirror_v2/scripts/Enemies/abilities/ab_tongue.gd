extends AbSnare
class_name AbTongue
## TOAD LEAPER - Tongue (Drayton, Dec 13 2026: Grotto asks you to combine moves).
##   A wet slurp (toad_slurp) and a WIND_TOAD wind-up: the toad rears up on its hind legs, as tall as you, and opens
##   its mouth at your head's height (Drayton, Dec 29 2026: it "looks just as much like you could jump over it"; the
##   Mossback lies flat, so the tongue came from knee height and crossed the floor below your crosshair).
##   No aim bar (Drayton, Dec 18 2026); it still turns its aim with you until lock_time before it fires.
##   Then a high sideways lash (Drayton, Dec 18 2026: a straight shot at your face read as "dash it",
##   not "duck it"): the tongue shoots out to one side (LASH_OUT), level with your eyes (HEIGHT above
##   the floor you stand on), and whips across to the other side (LASH_ARC either side of you, over LASH_SWEEP). A
##   sideways dash can't beat a sweep, so you go under: sliding or crouching as it passes is a
##   counter. Standing in it (a dash included) you're caught, the tongue sticks to you and yanks you
##   to the toad. It pairs with the swipe: a low edge means jump, a high tongue means duck.
##   It is a drawn tongue (flat, tapering, a sticky bulb on the end, bowed by the whip, sagging and
##   wobbling as it comes back), not a beam.
## Committed: a combo hold or a stagger can't cut it. About half the time (chain_chance) it goes
## straight into a committed Hop (AbHop.chained), so you slide and then jump: the second dodge
## chains onto the first counter (MeleeCombo chained dodges). Without holds only when it is alone with you: in a group two in a row eat
## the breather (Enemy._my_turn). Without the hop, its throat opens now.
const HEIGHT := 2.05               # m over your floor: your eyes are at 2.15, the top of your head at 2.3, a slide's at 1.3
const STEP := 1.0                  # m your floor may be over or under its own for the tongue to keep to yours
const THROAT_OPEN := 1.5           # s the throat sac stays open (weak spot) after the sequence
const PAST := 3.0                  # m the tongue reaches beyond its max range: backing off won't clear it
const AIM_W := 0.07                # aim line radius (not shown: show_aim)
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

# the drawn tongue (ToadTongue)
const T_MOUTH := Vector3(0.0, -0.06, 0.3)       # inside the open mouth, from the jaw's hinge (up, forward), m
var _tongue: ToadTongue
var _skel: Skeleton3D
var _jaw := -1
var _head := -1


func _init() -> void:
	super()
	dodged_by = ["slide"]
	committed = true
	windup = WIND_TOAD
	clip_windup = WIND_STD
	start_pitch = WIND_STD / WIND_TOAD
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
	origin_height = HEIGHT
	super()
	if is_instance_valid(_vine):
		_vine.mesh = null                            # the beam's place is taken by the drawn tongue
	_tongue = ToadTongue.new()
	enemy.add_child(_tongue)
	if _skel == null:
		var found := enemy.find_children("*", "Skeleton3D", true, false)
		if found.size() > 0:
			_skel = found[0] as Skeleton3D
			_jaw = _skel.find_bone("Jaw")
			_head = _skel.find_bone("Head")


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
		var b := (_skel.global_transform * _skel.get_bone_global_pose(_head if _head >= 0 else _jaw)).basis.orthonormalized()
		var at := (_skel.global_transform * _skel.get_bone_global_pose(_jaw)).origin
		return at + b * T_MOUTH
	return _origin()


func _draw_tongue(length: float) -> void:
	if not is_instance_valid(_tongue):
		return
	var root := _mouth()
	var tip := _origin() + _cur * length
	var slack := 0.0
	if _phase == Phase.RETRACT:
		slack = 1.0 - clampf(_t / 0.3, 0.0, 1.0)
		if _hit and enemy.player_alive():
			var p: Player = enemy.player                # stuck to your chest while it reels you in
			var to_me := root - p.global_position
			to_me.y = 0.0
			tip = p.global_position + to_me.normalized() * 0.45 + Vector3.UP * 0.15
			tip = root.lerp(tip, clampf(_t / 0.3 * 2.0, 0.0, 1.0))
	_tongue.stretch(root, tip if length > 0.05 else root, slack, -_side * _bow * LASH_BOW, NAN, not (_phase == Phase.RETRACT and _hit))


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
	if p.is_on_floor():                              # level with your eyes on a step or a slope too, not with its own
		var body := p.get_node("CollisionShape3D") as CollisionShape3D
		var feet := body.global_position.y - (body.shape as CapsuleShape3D).height * 0.5
		origin_height = HEIGHT + clampf(feet - enemy.global_position.y, -STEP, STEP)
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
	if hop is AbHop and randf() < chain_chance and (Game.enemy_holds or not enemy._company()) and enemy.player_alive() and (hop as AbHop).chain_ok() \
			and enemy._group_clear((hop as AbHop).windup):
		_cd = cooldown
		(hop as AbHop).chained = true
		emit_signal("Transitioned", self, "Hop")
		return
	super()
	enemy.expose_weak(THROAT_OPEN)
