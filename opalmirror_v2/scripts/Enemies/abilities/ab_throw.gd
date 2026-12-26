extends EnemyAbility
class_name AbThrow
## OPALBUSTER - Crystal Hammer (Drayton, Dec 24 2026: "the crystal throw attack is pretty janky looking": he has no hands, yet
## he tore a crystal up, carried it overhead and lobbed it). His left fist goes into the floor (DIG) and drives a spear of
## amethyst up out of it; it hangs spinning in the air before him while he winds his right fist all the way back, and he
## hammers it at you, fast and nearly flat, leading you a little. A dash or slide through it, or late out of its way, dodges
## it. Where it lands it grows into a CrystalPillar (Dec 20 2026): cover from shots, and something to bait the Wrecker charge
## (AbCharge) into. Cue `opal_throw_cue` (make_opal_sfx.py): a grunt, the stone tearing, a straining growl and a roar on the
## blow; it ends on it.

const CRYSTAL := preload("res://scenes/enemies/projectiles/thrown_crystal.tscn")
const CUE := preload("res://audio/sfx/enemy/opal_throw_cue.wav")

@export var throw_speed: float = 17.0
@export var arc_gravity: float = 6.0

const HANGS := Vector3(0.12, 1.42, 2.0)   # where he strikes it, in the model's own space (opalbuster_rig SPEAR_AT)
const LEAD := 0.3                 # s of your own movement he allows for, at most
const DIG := 0.42 / 1.2           # the fist bites the floor this far through the wind-up (opalbuster_rig DIG_AT / THROW_AT)
const GRIT := Color(0.5, 0.42, 0.5)

var _t := 0.0
var _thrown := false
var _dug := false

func enter():
	_t = windup
	_thrown = false
	_dug = false
	enemy.stop()
	enemy.play_attack_anim("throw", windup)
	enemy.telegraph(windup)
	play_cue(CUE, -4.0, CUE.get_length() - windup)

func process(delta: float):
	_t -= delta
	if not _dug and _t <= windup * (1.0 - DIG):
		_dug = true
		_dig()
	if not _thrown and _t <= 0.0:
		_thrown = true
		_throw()
	if _thrown and _t <= -0.5:
		finish()

func physics_process(_delta: float):
	enemy.stop()

func _throw() -> void:
	if not enemy.player_alive():
		return
	var m := enemy.model as EnemyModel
	var held := m.part("HeldShard") as MeshInstance3D if m else null
	var from := enemy.floor_point() + Vector3.UP * enemy.body_height * 0.6
	if held:
		from = _reachable((held.get_parent() as Node3D).global_transform * HANGS)
	var target: Vector3 = enemy.player.global_position
	var flat := (target - from).slide(Vector3.UP)
	target += enemy.player.velocity.slide(Vector3.UP) * minf(flat.length() / throw_speed, LEAD)      # where you are going
	flat = (target - from).slide(Vector3.UP)
	var t := clampf(flat.length() / throw_speed, 0.08, 1.2)
	var vy := (target.y - from.y + 0.5 * arc_gravity * t * t) / t
	var vel := flat / t + Vector3.UP * clampf(vy, -throw_speed, throw_speed)
	var c = CRYSTAL.instantiate()
	enemy.get_parent().add_child(c)
	c.global_position = from
	c.launch(vel, enemy.attack_damage * damage_mult, enemy, arc_gravity)
	c.landed.connect(_plant)
	if held:
		(c.get_node("Crystal") as ThrownAmethyst).wear(held, (held.get_parent() as Node3D).global_basis.get_scale().x)
	var lvl := enemy.get_parent()
	FX.burst(lvl, from, Color(1.0, 0.75, 0.92), 18, 7.0, 0.13, -2.0, 0.3)
	FX.debris(lvl, from, CrystalPillar.COLOR, 10, 4.0, 0.08, -10.0, 0.5)
	Sfx.play_at("hit_crystal", from, 2.0, 0.6)
	Sfx.play_at("whoosh_heavy", from, 0.0, 0.9)
	if enemy.distance_to_player() < 8.0:
		enemy.player.add_shake(0.2)


## The crystal hangs a long way before him: nearer than that if a wall or you stand there.
func _reachable(at: Vector3) -> Vector3:
	var back := enemy.global_position
	back.y = at.y
	var q := PhysicsRayQueryParameters3D.create(back, at, 1 | 2)
	q.exclude = [enemy.get_rid()]
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return at
	return back + (at - back).normalized() * maxf(back.distance_to(hit.position) - 0.45, 0.2)


## The fist bites the floor before its left side, and the crystal bursts up between you.
func _dig() -> void:
	var fwd := enemy.direction_to_player().slide(Vector3.UP).normalized()
	var side := fwd.cross(Vector3.UP)
	var fist := enemy.floor_point() + fwd * 1.8 - side * 0.75
	var up := enemy.floor_point() + fwd * 2.05 - side * 0.15
	var lvl := enemy.get_parent()
	FX.dust_ring(lvl, fist, 0.7)
	FX.puffs(lvl, fist, GRIT, 5, 1.2)
	FX.debris(lvl, up + Vector3.UP * 0.15, GRIT, 16, 4.2, 0.13, -11.0, 0.6)
	FX.debris(lvl, up + Vector3.UP * 0.2, CrystalPillar.COLOR, 12, 4.6, 0.09, -11.0, 0.6)
	FX.burst(lvl, up + Vector3.UP * 0.2, Color(1.0, 0.6, 0.85), 10, 5.0, 0.1, -3.0, 0.3)
	if enemy.player_alive() and enemy.distance_to_player() < 9.0:
		enemy.player.add_shake(0.2)                         # (its sound is in the cue)


## The crystal hit the level: a pillar grows from the floor under where it struck (not on a wall or a ledge).
func _plant(at: Vector3, vel: Vector3) -> void:
	if not is_instance_valid(enemy) or enemy.is_dead:
		return
	var from := at - vel.normalized() * 0.3 + Vector3.UP * 0.4
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.5, 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7 or hit.collider is CrystalPillar:
		return
	CrystalPillar.plant(enemy.get_parent(), hit.position, enemy)
