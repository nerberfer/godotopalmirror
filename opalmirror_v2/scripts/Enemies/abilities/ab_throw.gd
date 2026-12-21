extends EnemyAbility
class_name AbThrow
## OPALBUSTER - Crystal Toss. Digs both clubs into the floor, rips an amethyst up, hauls it overhead and hurls it at
## you (Drayton, Dec 21 2026: the old throws looked weird; the wind-up went from 0.75 s to WIND_STD so the heave
## reads). It arcs, so keep moving. Where it lands it grows into a CrystalPillar (Dec 20 2026): cover from shots, and
## something to bait the Wrecker charge (AbCharge) into. Cue `opal_throw_cue` (make_opal_sfx.py): a grunt, the dig
## and the stone tearing, a straining growl and a roar on the release; it ends on the throw.

const CRYSTAL := preload("res://scenes/enemies/projectiles/thrown_crystal.tscn")
const CUE := preload("res://audio/sfx/enemy/opal_throw_cue.wav")

@export var throw_speed: float = 10.0
@export var arc_gravity: float = 14.0

const DIG := 0.42 / 1.2           # the club bites the floor this far through the wind-up (opalbuster_rig DIG_AT / THROW_AT)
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
	var from := enemy.global_position + Vector3.UP * enemy.body_height * 0.9 + enemy.direction_to_player() * 0.6
	var held := (enemy.model as EnemyModel).part("HeldShard") if enemy.model else null
	if held:
		from = held.global_position                       # out of its fist at the release
	# lead the target a little
	var target: Vector3 = enemy.player.global_position + enemy.player.velocity * 0.35
	var flat := Vector3(target.x - from.x, 0, target.z - from.z)
	var t := clampf(flat.length() / throw_speed, 0.25, 1.6)
	var vy := (target.y - from.y + 0.5 * arc_gravity * t * t) / t
	var vel := flat / t + Vector3.UP * vy
	var c = CRYSTAL.instantiate()
	enemy.get_parent().add_child(c)
	c.global_position = from
	c.launch(vel, enemy.attack_damage * damage_mult, enemy, arc_gravity)
	c.landed.connect(_plant)


## The club bites the floor in front of its left side: grit and a crack as it wrenches the crystal up.
func _dig() -> void:
	var fwd := enemy.direction_to_player()
	var side := fwd.cross(Vector3.UP)
	var at := enemy.floor_point() + fwd * 1.1 - side * 0.5
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.15, GRIT, 10, 3.0, 0.12, -10.0, 0.45)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.2, CrystalPillar.COLOR, 5, 2.5, 0.09, -10.0, 0.4)
	FX.puffs(enemy.get_parent(), at, GRIT, 4, 0.8)        # its sound is in the cue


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
