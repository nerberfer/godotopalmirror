class_name PlateShell
extends Node
## Stone plates over the Geodeback's crystal heart. The shell is `plates` wedges round the body (the model's bones
## and meshes "Plate<i>" / "Plate<i>Mesh", Plate0 over the neck, counting round toward the model's +x). A hit lands
## on the wedge facing the attacker. A child of the Enemy; `Enemy.take_hit` asks `absorb` first.
## Modes:
##   PLATES  the Geodeback on the floors (Drayton, Dec 20 2026: "i want the player to have to hit the plates to
##           expose and deal damage to the actual enemy"): while the plate facing you holds it takes the damage and
##           the body none; at `plate_share` of max health it breaks off and bares the heart, and hits from that side
##           reach the body in full. Guarding (Drayton picked "turn a whole plate to you"): once a plate is gone it
##           keeps an intact plate toward you (`guard`), turning no faster than the model's `max_turn`, so you dash
##           or slide round to its bare side. Plates don't grow back.
## The Geodeback boss (`geodeback_boss.tscn`, Drayton: "this one can use the plates to make sure the player
## understands the importance of long combos building to high multipliers") uses the other three, set by
## `AbShellPhase`:
##   ARMOUR  out of its shell (and while it spins): a hit on a plate clinks off, the plates take nothing, the body
##           nothing. The hit still counts as a landed link for the string (MeleeCombo treats a struck enemy as hit).
##   SHELL   shut in its shell: hits on an intact plate wear it down, and at `plate_share` of max health it breaks
##           off (`plate_broken`). Plates break on damage, so a higher string multiplier breaks them faster.
##   In both, a bare side (a broken plate's glowing heart) takes HEART_CHIP of the hit, with "BREAK EVERY PLATE" now
##   and then (Drayton, Dec 20 2026: it was unclear that the purple spots only open up once the whole shell is broken;
##   a hit there now does a little, much reduced, instead of nothing). Broken plates stay broken until it has flipped
##   (AbShellPhase).
##   OPEN    flipped on its back: nothing is absorbed, the body takes the hit.
## Damage over time (burn, poison, siphon) doesn't come through take_hit, so it isn't stopped by the plates.
## Crumbling (Drayton, Dec 21 2026: "the shell should slowly crumble away as each section is hit", and hits on it
## didn't feel "heavy or impactful enough"): each wedge is several stones (meshes "Plate<i>S<k>", S0 at its edge, the
## last over its heart). As a wedge wears down its stones crack off one at a time (`_crumble`: a copy of the stone
## tumbles away, `FallingPiece`), so the shell visibly erodes, and the last goes as it breaks. Each hit that wears a
## plate down is heavy: the struck plate is driven in and springs back (`_dent`), the body rocks, stone chips and
## dust fly by how hard it was, a deep crunch (`geo_plate_hit`) and a shake and longer hit-stop for the player
## (`MeleeCombo.stone_hit`).

signal plate_broken(i: int)

enum Mode { PLATES, ARMOUR, SHELL, OPEN }

## Wedges round the shell; must match the model's plates.
@export var plates := 8
## Each plate's toughness in the shell phase, as a share of the enemy's max health.
@export var plate_share := 0.12
@export var mode: Mode = Mode.PLATES

const STONE := Color(0.3, 0.28, 0.34)   # black basalt chips (Drayton, Dec 21 2026, picked basalt)
const HEART := Color(1.0, 0.45, 0.82)   # its magenta heart
const NUM_COLOR := Color(0.74, 0.68, 0.62)
const CLINK_TEXT_GAP := 1.6      # s between "ARMOURED" popups
const HEART_CHIP := 0.12         # a hit on the bare heart while it is still shelled does this much
const HINT_GAP := 3.0            # s between "BREAK EVERY PLATE" popups

var hp: Array[float] = []
var enemy: Enemy
var _skel: Skeleton3D
var _clink_t := 0.0
var _hint_t := 0.0
var _stones: Array = []          # per plate: its stone meshes, S0 first (the order they crack off)
var _dents: Array[float] = []    # per plate: how far it is driven in now (m), sprung back by _process
var _dent_v: Array[float] = []

const DENT_KICK := 2.4           # m/s a full-strength hit drives a plate in (about 7 cm at the deepest)
const DENT_HZ := 5.0             # its spring back
const DENT_DAMP := 0.35
const SHELL_MID := Vector3(0.0, 0.28, -0.12)   # the dome's middle in the Shell bone's frame (geodeback_rig.SHELL_C - BODY_J)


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


func _process(delta: float) -> void:
	_clink_t -= delta
	_hint_t -= delta
	_dent_step(delta)
	if mode == Mode.PLATES:
		guard()


## The floors' Geodeback: the front toward you while every plate holds (or none do); otherwise the intact plate
## nearest the one facing you.
func guard() -> void:
	if enemy.model == null or not is_instance_valid(enemy.model) or enemy.player == null or not is_instance_valid(enemy.player):
		return
	var n := broken_count()
	face_plate(nearest_intact() if n > 0 and n < plates else 0)


## The intact plate to turn toward you: the one nearest the plate facing you now (so it turns as little as it
## can), then nearest the front. -1 when none are left.
func nearest_intact() -> int:
	if enemy.player == null or not is_instance_valid(enemy.player):
		return 0
	var facing := plate_toward(enemy.player.global_position)
	var best := 1 << 20
	var want := -1
	for i in plates:
		if not intact(i):
			continue
		var score := _steps(i, facing) * 10 + _steps(i, 0)
		if score < best:
			best = score
			want = i
	return want


## Turn plate i toward you (the model's `forward` is that plate's direction).
func face_plate(i: int) -> void:
	var m = enemy.model
	if m == null or not is_instance_valid(m):
		return
	var a := TAU * float(i) / float(plates)
	m.set("forward", Vector3(sin(a), 0.0, cos(a)))


func _steps(a: int, b: int) -> int:
	var d := absi(a - b) % plates
	return mini(d, plates - d)


func _setup() -> void:
	var tough: float = enemy.health_component.MaxHealth * plate_share
	hp.clear()
	for i in plates:
		hp.append(tough)


## Plate i's stones, S0 first (empty if the model has none: an older model with one mesh a plate).
func stones(i: int) -> Array:
	if _stones.size() != plates:
		_stones.clear()
		for j in plates:
			var list := []
			var k := 0
			while true:
				var st := _part("Plate%dS%d" % [j, k])
				if st == null:
					break
				list.append(st)
				k += 1
			_stones.append(list)
	return _stones[i]


## Stones a plate keeps at this much of its toughness left: one goes per equal share worn off, the last only when
## it breaks.
func _stones_left(i: int) -> int:
	var n := stones(i).size()
	if hp[i] <= 0.0:
		return 0
	return clampi(ceili(plate_frac(i) * n), 1, n)


## Knock off the stones plate i no longer keeps: each one a tumbling copy, chips, dust and a crack.
func _crumble(i: int, away: Vector3) -> void:
	var list := stones(i)
	var keep := _stones_left(i)
	var sk := _skeleton()
	var b := sk.find_bone("Plate%d" % i) if sk else -1
	var lvl := enemy.get_parent()
	for k in list.size() - keep:
		var st := list[k] as MeshInstance3D
		if st == null or not st.visible:
			continue
		st.visible = false
		var at: Vector3 = plate_point(i)
		if st.mesh:
			at = st.global_transform * st.mesh.get_aabb().get_center()
			if sk and b >= 0:
				at = sk.global_transform * sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).affine_inverse() \
					* sk.global_transform.affine_inverse() * at
		var out := at - enemy.global_position
		out.y = 0.0
		out = out.normalized() if out.length() > 0.01 else -away
		var fling := out * randf_range(2.0, 3.2) + Vector3.UP * randf_range(2.2, 3.4) - away * 0.6
		FallingPiece.spawn(lvl, st, sk, b, fling, enemy.global_position.y)
		FX.debris(lvl, at, STONE, 8, 3.2, 0.18)
		FX.puffs(lvl, at, Color(0.62, 0.56, 0.52), 4, 0.9, 0.3)
		FX.burst(lvl, at, HEART, 4, 2.2, 0.1)
		Sfx.play_at("geo_stone_fall", at, 0.0, randf_range(0.9, 1.1))


## A hit drives plate i in along its outward line, on a stiff spring that rebounds once (`_dent_step`).
func _dent(i: int, strength: float) -> void:
	if _dents.size() != plates:
		_dents.resize(plates)
		_dents.fill(0.0)
		_dent_v.resize(plates)
		_dent_v.fill(0.0)
	_dent_v[i] += DENT_KICK * clampf(strength, 0.3, 1.4)


func _dent_step(delta: float) -> void:
	if _dents.is_empty():
		return
	var sk := _skeleton()
	if sk == null:
		return
	var w := TAU * DENT_HZ
	for i in plates:
		var d: float = _dents[i]
		var v: float = _dent_v[i]
		if d == 0.0 and v == 0.0:
			continue
		v += (-w * w * d - 2.0 * DENT_DAMP * w * v) * delta
		d += v * delta
		if absf(d) < 0.0005 and absf(v) < 0.01:
			d = 0.0
			v = 0.0
		_dents[i] = d
		_dent_v[i] = v
		var b := sk.find_bone("Plate%d" % i)
		if b < 0:
			continue
		var rest := sk.get_bone_rest(b).origin
		var dir := (rest - SHELL_MID).normalized()
		sk.set_bone_pose_position(b, rest - dir * d)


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


## How much of plate i is left (0 .. 1), for the boss bar.
func plate_frac(i: int) -> float:
	if hp.is_empty():
		_setup()
	return clampf(hp[i] / maxf(enemy.health_component.MaxHealth * plate_share, 0.001), 0.0, 1.0)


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


## A hit (its damage already scaled by the enemy's own multipliers): true when the shell took it.
func absorb(attack: Attack) -> bool:
	if mode == Mode.OPEN or attack.damage <= 0.0:
		return false
	var from: Vector3 = enemy.global_position + enemy.global_basis.z
	if attack.attacker != null and is_instance_valid(attack.attacker):
		from = attack.attacker.global_position
	var i := plate_toward(from)
	var at := plate_point(i)
	var away := enemy.global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	if mode == Mode.PLATES and not intact(i):
		return false                     # its bare side: the body takes it
	if not intact(i):
		_chip(attack)                    # the bare heart while still shelled: a little gets through
		return false
	if mode == Mode.ARMOUR:
		_clink(at, away)
		return true
	var tough: float = maxf(enemy.health_component.MaxHealth * plate_share, 0.001)
	var strength := clampf(attack.damage / tough * 2.5, 0.35, 1.3)   # how hard it was, for the feedback
	attack.stone = strength
	hp[i] -= attack.damage
	var lvl := enemy.get_parent()
	if attack.beat > 1.0:
		# on the beat: the string's multiplier beside it, so you see a longer string break stone faster
		var txt := "%d  x%s" % [roundi(attack.damage), String.num(attack.beat, 2).trim_suffix("0").trim_suffix(".")]
		DamageNumber.spawn(lvl, at + Vector3.UP * 0.3, txt, DamageNumber.BEAT_COLOR.lerp(NUM_COLOR, 0.35))
	else:
		DamageNumber.spawn(lvl, at + Vector3.UP * 0.3, attack.damage, NUM_COLOR)
	# heavy: the plate is driven in and springs back, the body rocks, chips and dust by how hard it was, a deep
	# crunch, and the player's swing stops longer and shakes (MeleeCombo.stone_hit)
	enemy.react_hit(away, 0.8 + 0.6 * strength, strength > 0.9)
	_dent(i, strength)
	FX.debris(lvl, at, STONE, int(6 + 8 * strength), 2.4 + 1.6 * strength, 0.12 + 0.06 * strength)
	FX.puffs(lvl, at, Color(0.62, 0.56, 0.52), int(2 + 3 * strength), 0.7, 0.28)
	Sfx.play_at("geo_plate_hit", at, -3.0 + 3.0 * strength, randf_range(0.92, 1.05) - 0.08 * strength)
	Sfx.play_at("hit_stone", at, 0.0, 0.8)
	if attack.attacker != null and is_instance_valid(attack.attacker) and attack.attacker is Player:
		var pl := attack.attacker as Player
		pl.add_shake(0.1 + 0.14 * strength)
		if pl.melee:
			pl.melee.stone_hit(strength)
	if hp[i] > 0.0:
		_crumble(i, away)
	else:
		_break(i, at, -away)
	return true


## A hit on the bare heart before the whole shell is broken: HEART_CHIP of it reaches the body, the crystals ring
## dully, and now and then "BREAK EVERY PLATE" says why so little.
func _chip(attack: Attack) -> void:
	attack.damage *= HEART_CHIP
	var lvl := enemy.get_parent()
	var at := enemy.center()
	FX.burst(lvl, at, HEART, 4, 2.0, 0.08)
	Sfx.play_at("hit_crystal", at, -6.0, 0.6)
	if _hint_t <= 0.0:
		_hint_t = HINT_GAP
		DamageNumber.spawn(lvl, at + Vector3.UP * 0.9, "BREAK EVERY PLATE", HEART)


## A hit that does nothing: sparks and grit kick back off the stone, a dull clank, and now and then "ARMOURED".
func _clink(at: Vector3, away: Vector3) -> void:
	var lvl := enemy.get_parent()
	FX.debris(lvl, at, STONE, 4, 2.0, 0.1)
	FX.burst(lvl, at - away * 0.2, Color(1.0, 0.92, 0.75), 5, 2.6, 0.08)
	Sfx.play_at("hit_stone", at, -3.0, 0.7)
	enemy.react_hit(away, 0.2)
	if _clink_t <= 0.0:
		_clink_t = CLINK_TEXT_GAP
		DamageNumber.spawn(lvl, at + Vector3.UP * 0.5, "ARMOURED", NUM_COLOR)


func _break(i: int, at: Vector3, toward: Vector3) -> void:
	hp[i] = 0.0
	_crumble(i, -toward)                 # whatever stones are left go with it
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
	plate_broken.emit(i)


## Every plate grows back (the boss rights itself, or bursts out of its shell): the crystals sink back in and the
## stone closes over them.
func regrow() -> void:
	_setup()
	var sk := _skeleton()
	for i in plates:
		var mesh := _part("Plate%dMesh" % i)
		var heart := _part("Heart%dMesh" % i)
		if mesh:
			mesh.visible = true
		for st in stones(i):
			(st as Node3D).visible = true
		if heart and heart.visible and sk:
			var b := sk.find_bone("Plate%d" % i)
			var shrink := func(k: float) -> void:
				if is_instance_valid(sk) and b >= 0:
					sk.set_bone_pose_scale(b, Vector3.ONE * k)
			var tw := create_tween()
			tw.tween_method(shrink, 1.0, 0.1, 0.25)
			tw.tween_callback(func() -> void:
				shrink.call(1.0)
				if is_instance_valid(heart):
					heart.visible = false)
		if mesh:
			FX.puffs(enemy.get_parent(), plate_point(i), Color(0.62, 0.56, 0.52), 3, 0.8, 0.3)
