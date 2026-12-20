class_name PlateShell
extends Node
## Stone plates over the Geodeback's crystal heart (Drayton, Dec 20 2026: "i want the player to have to hit the
## plates to expose and deal damage to the actual enemy"). The shell is `plates` wedges round the body (the model's
## bones and meshes "Plate<i>" / "Plate<i>Mesh", Plate0 over the neck, counting round toward the model's +x). A hit
## lands on the wedge facing the attacker: while that plate holds, it takes the damage and the body takes none;
## once its toughness runs out it breaks off and bares the glowing heart on that side, and hits from that side
## reach the body in full. A child of the Enemy; `Enemy.take_hit` asks `absorb` first.
## Damage over time (burn, poison, siphon) doesn't come through take_hit, so it isn't stopped by the plates.
## Guarding (Drayton, Dec 20 2026, picked "turn a whole plate to you"): once a plate is gone, it keeps an intact
## plate toward you (`guard`, setting the model's `forward`), turning no faster than the model's `max_turn`, so you
## dash or slide round to its bare side. First pass: plates don't grow back, the numbers are first guesses.

## Wedges round the shell; must match the model's plates.
@export var plates := 8
## Each plate's toughness, as a share of the enemy's max health.
@export var plate_share := 0.12

const STONE := Color(0.53, 0.47, 0.42)
const HEART := Color(0.78, 0.55, 1.0)
const NUM_COLOR := Color(0.74, 0.68, 0.62)

var hp: Array[float] = []
var enemy: Enemy
var _skel: Skeleton3D
var _shake: Array[float] = []


func _ready() -> void:
	enemy = get_parent() as Enemy
	_hide_hearts.call_deferred()


## The crystal clusters under each plate (Heart<i>Mesh) stand taller than the plates: hidden until it breaks.
func _hide_hearts() -> void:
	for i in plates:
		var h := _part("Heart%dMesh" % i)
		if h:
			h.visible = false


func _part(nm: String) -> Node3D:
	var m = enemy.model
	if m and is_instance_valid(m) and m.get("_model") != null:
		return (m.get("_model") as Node).find_child(nm, true, false) as Node3D
	return null


func _process(_delta: float) -> void:
	guard()


## Which plate it turns toward you: the front while all hold; otherwise the intact plate nearest the one facing
## you now (so it turns as little as it can), then nearest the front.
func guard() -> void:
	var m = enemy.model
	if m == null or not is_instance_valid(m) or enemy.player == null or not is_instance_valid(enemy.player):
		return
	if hp.is_empty():
		_setup()
	var want := 0
	if broken_count() > 0 and broken_count() < plates:
		var facing := plate_toward(enemy.player.global_position)
		var best := 1 << 20
		for i in plates:
			if not intact(i):
				continue
			var score := _steps(i, facing) * 10 + _steps(i, 0)
			if score < best:
				best = score
				want = i
	var a := TAU * float(want) / float(plates)
	m.set("forward", Vector3(sin(a), 0.0, cos(a)))


func _steps(a: int, b: int) -> int:
	var d := absi(a - b) % plates
	return mini(d, plates - d)


func _setup() -> void:
	var tough: float = enemy.health_component.MaxHealth * plate_share
	hp.clear()
	_shake.clear()
	for i in plates:
		hp.append(tough)
		_shake.append(0.0)


func intact(i: int) -> bool:
	if hp.is_empty():
		_setup()
	return hp[i] > 0.0


func broken_count() -> int:
	var n := 0
	for i in plates:
		if not intact(i):
			n += 1
	return n


## The model's frame (it turns to face you), or the body's.
func _frame() -> Transform3D:
	var m = enemy.model
	if m and is_instance_valid(m) and m.get("_model") != null:
		return (m.get("_model") as Node3D).global_transform
	return enemy.global_transform


## The wedge facing a point in the world.
func plate_toward(world_pos: Vector3) -> int:
	var d := _frame().affine_inverse() * world_pos
	return wrapi(roundi(atan2(d.x, d.z) / TAU * plates), 0, plates)


## Where a plate sits now (its bone), for effects.
func plate_point(i: int) -> Vector3:
	var sk := _skeleton()
	if sk:
		var b := sk.find_bone("Plate%d" % i)
		if b >= 0:
			return sk.global_transform * sk.get_bone_global_pose(b).origin
	var a := TAU * float(i) / float(plates)
	return _frame() * Vector3(sin(a) * enemy.body_radius, enemy.body_height * 0.5, cos(a) * enemy.body_radius)


func _skeleton() -> Skeleton3D:
	if _skel and is_instance_valid(_skel):
		return _skel
	var m = enemy.model
	if m and is_instance_valid(m) and m.get("_model") != null:
		var sks := (m.get("_model") as Node).find_children("*", "Skeleton3D", true, false)
		if sks.size():
			_skel = sks[0]
	return _skel


## A hit (its damage already scaled by the enemy's own multipliers): true when a plate took it.
func absorb(attack: Attack) -> bool:
	if attack.attacker == null or not is_instance_valid(attack.attacker) or attack.damage <= 0.0:
		return false
	var i := plate_toward(attack.attacker.global_position)
	if not intact(i):
		return false
	hp[i] -= attack.damage
	var at := plate_point(i)
	var lvl := enemy.get_parent()
	DamageNumber.spawn(lvl, at + Vector3.UP * 0.3, attack.damage, NUM_COLOR)
	var away := enemy.global_position - attack.attacker.global_position
	away.y = 0.0
	enemy.react_hit(away.normalized(), 0.45)
	if hp[i] > 0.0:
		# chips: stone grains off the plate, and a crystal glint from the heart in the crack
		FX.debris(lvl, at, STONE, 6, 2.4, 0.12)
		Sfx.play_at("hit_stone", at, -1.0, 0.85)
	else:
		_break(i, at, -away.normalized())
	return true


func _break(i: int, at: Vector3, toward: Vector3) -> void:
	var mesh := _part("Plate%dMesh" % i)
	if mesh:
		mesh.visible = false
	var heart := _part("Heart%dMesh" % i)
	var sk := _skeleton()
	if heart and sk:
		# the crystals underneath push up out of the heart
		heart.visible = true
		var b := sk.find_bone("Plate%d" % i)
		if b >= 0:
			var grow := func(k: float) -> void:
				if is_instance_valid(sk):
					sk.set_bone_pose_scale(b, Vector3.ONE * k)
			grow.call(0.2)
			create_tween().tween_method(grow, 0.2, 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var lvl := enemy.get_parent()
	# the plate bursts off in chunks toward you, dust hangs, and the heart flares underneath
	FX.debris(lvl, at, STONE, 14, 4.5, 0.3, -12.0, 1.0)
	FX.debris(lvl, at + toward * 0.2, STONE.darkened(0.3), 10, 3.0, 0.16)
	FX.puffs(lvl, at, Color(0.62, 0.56, 0.52), 8, 1.2, 0.35)
	FX.burst(lvl, at, HEART, 12, 3.5, 0.2)
	Sfx.play_at("crumble_block", at, 3.0, 0.9)
	Sfx.play_at("hit_crystal", at, 0.0, 0.8)
	DamageNumber.spawn(lvl, at + Vector3.UP * 0.6, "BROKEN", HEART)
