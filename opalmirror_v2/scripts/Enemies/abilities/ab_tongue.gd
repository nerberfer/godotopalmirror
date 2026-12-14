extends AbSnare
class_name AbTongue
## TOAD LEAPER - Tongue (Drayton, Dec 13 2026: Grotto asks you to combine moves).
##   A wet slurp (toad_slurp) and a WIND_STD wind-up while the aim line tracks you, then the tongue
##   shoots out level at chest height (HEIGHT above its feet). Slide or crouch under it: on contact
##   that's a counter. Dashing or sliding out of its line also counts (EnemyAbility.evade). A
##   standing hit, a dash through it included, yanks you toward the toad.
## Committed: a combo hold or a stagger can't cut it. About half the time (chain_chance) it goes
## straight into a committed Hop (AbHop.chained), so you slide and then jump: the second dodge
## chains onto the first counter (MeleeCombo chained dodges). Without the hop, its throat opens now.
const HEIGHT := 1.6
const THROAT_OPEN := 1.5           # s the throat sac stays open (weak spot) after the sequence
const PAST := 3.0                  # m the tongue reaches beyond its max range: backing off won't clear it
const AIM_W := 0.07                # aim line radius: a thick bar at chest height reads as "go under"
@export var chain_chance := 0.5

var _under := false


func _init() -> void:
	super()
	dodged_by = ["dash", "slide"]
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


func enter():
	_under = false
	super()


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
	if not Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 0.0, []):
		return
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
