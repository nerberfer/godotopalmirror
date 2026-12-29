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
##           ARMOUR_CHIP of it (Drayton, Dec 23 2026: "a tiny bit of damage rather than 0 when it is up"). It draws no
##           blood, so gems and statuses don't get through. The hit still counts as a landed link for the string (MeleeCombo treats a struck enemy as hit).
##   SHELL   shut in its shell: hits on an intact plate wear it down, and at `plate_share` of max health it breaks
##           off (`plate_broken`). Plates break on damage, so a higher string multiplier breaks them faster.
##   In both, a bare side (a broken plate's glowing heart) takes HEART_CHIP of the hit
##   (Drayton, Dec 20 2026: it was unclear that the purple spots only open up once the whole shell is broken;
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

## The boss's plates (Drayton, Dec 21 2026: "the boss should have fewer armor plates, and they should stay on the ground
## when the player knocks them off. during it's next spin attack, it should recollect some of them as it tries to hit
## the player. then each failed cycle ... doesn't reset but it does lose some progress"): `plates` 4 over the model's 8
## `wedges`, two side by side a plate. With `rubble` a knocked-off stone lies where it lands (`_lying`). The Shell Roll
## calls `collect_start` and `collect_step`: stones it rolls near leap back onto the shell, the most whole plate that
## is missing any filled first, so it comes back with whole plates rather than a stone here and there. It takes back
## between COLLECT_MIN and COLLECT_MAX of what is lying about: rolled away from the rubble, it only calls in the least.
## `recall` brings the rest home as it rights itself, and they crumble when it dies.

signal plate_broken(i: int)

enum Mode { PLATES, ARMOUR, SHELL, OPEN }

## Plates round the shell. The model has `wedges` of them; fewer plates each cover several wedges side by side.
@export var plates := 8
@export var wedges := 8
## Knocked-off stones stay on the floor (the boss, whose Shell Roll picks some up again).
@export var rubble := false
## Each plate's toughness in the shell phase, as a share of the enemy's max health.
@export var plate_share := 0.12
@export var mode: Mode = Mode.PLATES

const STONE := Color(0.25, 0.34, 0.29)   # black basalt chips (Drayton, Dec 21 2026, picked basalt)
const HEART := Color(1.0, 0.45, 0.82)   # its magenta heart
const NUM_COLOR := Color(0.74, 0.68, 0.62)
const HEART_CHIP := 0.12         # a hit on the bare heart while it is still shelled does this much
const ARMOUR_CHIP := 0.05        # ...and one on a plate while it is up

var hp: Array[float] = []
var enemy: Enemy
var _skel: Skeleton3D
var _stones: Array = []          # per plate: its stone meshes, S0 first (the order they crack off)
var _dents: Array[float] = []    # per plate: how far it is driven in now (m), sprung back by _process
var _dent_v: Array[float] = []

const COLLECT_MIN := 0.2         # share of the lying stones a Shell Roll takes back at the least
const COLLECT_MAX := 0.4         # and at the most
const COLLECT_REACH := 1.3       # m past its body a stone leaps back from
const COLLECT_CALL := 0.6        # this far into the roll it starts calling in the least from anywhere

var _lying: Array[FallingPiece] = []
var _claimed: Array[int] = []    # per plate: stones on their way back to it
var _quota_min := 0              # this roll's stones still to take back, at least and at most
var _quota_max := 0
var _quota_all := 0
var _docks := 0                  # stones back this roll (their knock climbs in pitch)

const DENT_KICK := 2.4           # m/s a full-strength hit drives a plate in (about 7 cm at the deepest)
const DENT_HZ := 5.0             # its spring back
const DENT_DAMP := 0.35
const SHELL_MID := Vector3(0.0, 0.28, -0.12)   # the dome's middle in the Shell bone's frame (geodeback_rig.SHELL_C - BODY_J)


func _ready() -> void:
	enemy = get_parent() as Enemy
	_hide_hearts.call_deferred()


## The crystal clusters under each plate (Heart<i>Mesh) stand taller than the plates: hidden until it breaks.
func _hide_hearts() -> void:
	for w in wedges:
		var h := _part("Heart%dMesh" % w)
		if h:
			h.visible = false


## The model's wedges under plate i.
func wedges_of(i: int) -> Array:
	var per := wedges / plates
	return range(i * per, (i + 1) * per)


## Which way plate i's middle lies, round the model from its front toward its +x (radians).
func plate_angle(i: int) -> float:
	var per := wedges / plates
	return TAU * (float(i * per) + (per - 1) * 0.5) / float(wedges)


func _exit_tree() -> void:
	_drop_rubble()


## Dead: the stones still lying about crumble away.
func _drop_rubble() -> void:
	for st in _lying:
		if is_instance_valid(st):
			st.crumble()
	_lying.clear()


func _part(nm: String) -> Node3D:
	var m = enemy.model
	if m and is_instance_valid(m) and m.get("_model") != null:
		return (m.get("_model") as Node).find_child(nm, true, false) as Node3D
	return null


func _process(delta: float) -> void:
	_dent_step(delta)
	if enemy.is_dead:
		_drop_rubble()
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
	var a := plate_angle(i)
	m.set("forward", Vector3(sin(a), 0.0, cos(a)))


## Turn its front (the head) toward you again.
func face_front() -> void:
	if enemy.model and is_instance_valid(enemy.model):
		enemy.model.set("forward", Vector3(0, 0, 1))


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
			var any := true
			while any:                       # (a plate over several wedges: the edge stones of each first)
				any = false
				for w in wedges_of(j):
					var st := _part("Plate%dS%d" % [w, k])
					if st:
						st.set_meta("wedge", w)
						list.append(st)
						any = true
				k += 1
			_stones.append(list)
	return _stones[i]


## Stones a plate keeps at this much of its toughness left: one goes per equal share worn off, the last only when
## it breaks.
func _stones_left(i: int) -> int:
	var n := stones(i).size()
	if hp[i] <= 0.0:
		return 0
	return clampi(ceili(plate_frac(i) * n - 0.001), 1, n)


## Knock off the stones plate i no longer keeps: each one a tumbling copy, chips, dust and a crack.
func _crumble(i: int, away: Vector3) -> void:
	var list := stones(i)
	var keep := _stones_left(i)
	var sk := _skeleton()
	var lvl := enemy.get_parent()
	for k in list.size() - keep:
		var st := list[k] as MeshInstance3D
		if st == null or not st.visible:
			continue
		st.visible = false
		var b := _stone_bone(st)
		var at := _stone_point(st)
		var out := at - enemy.global_position
		out.y = 0.0
		out = out.normalized() if out.length() > 0.01 else -away
		var fling := out * randf_range(2.0, 3.2) + Vector3.UP * randf_range(2.2, 3.4) - away * 0.6
		if rubble:
			fling = out * randf_range(3.0, 6.5) + Vector3.UP * randf_range(2.6, 4.2)    # (clear of the shell)
			fling = fling.rotated(Vector3.UP, randf_range(-0.5, 0.5))
			var island := BossIsland.of(enemy)
			if island:                                              # not off the edge: back over the middle
				var in_ := (island.global_position - at).slide(Vector3.UP)
				if (in_ - fling.slide(Vector3.UP)).length() > island.radius() - 1.0:
					fling = in_.normalized() * fling.slide(Vector3.UP).length() + Vector3.UP * fling.y
		var piece := FallingPiece.spawn(lvl, st, sk, b, fling, enemy.global_position.y)
		if rubble and piece:
			piece.lay(at - _shell_mid())
			piece.add_crystals(randi_range(2, 3), 0.42)
			_lying.append(piece)
		FX.debris(lvl, at, STONE, 8, 3.2, 0.18)
		FX.puffs(lvl, at, Color(0.62, 0.56, 0.52), 4, 0.9, 0.3)
		FX.burst(lvl, at, HEART, 4, 2.2, 0.1)
		Sfx.play_at("geo_stone_fall", at, 0.0, randf_range(0.9, 1.1))


func _stone_bone(st: Node3D) -> int:
	var sk := _skeleton()
	return sk.find_bone("Plate%d" % int(st.get_meta("wedge", 0))) if sk else -1


## Where a stone's middle is now, carried by its bone.
func _stone_point(st: MeshInstance3D) -> Vector3:
	var at := st.global_transform * (st.mesh.get_aabb().get_center() if st.mesh else Vector3.ZERO)
	var sk := _skeleton()
	var b := _stone_bone(st)
	if sk and b >= 0:
		at = sk.global_transform * sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).affine_inverse() \
			* sk.global_transform.affine_inverse() * at
	return at


## The dome's middle in the world.
func _shell_mid() -> Vector3:
	var sk := _skeleton()
	var b := sk.find_bone("Shell") if sk else -1
	return sk.global_transform * sk.get_bone_global_pose(b) * SHELL_MID if b >= 0 else enemy.center()


# ---------------------------------------------------------------- the boss's rubble

## Stones lying on the floor (or still falling there).
func lying() -> Array[FallingPiece]:
	_lying = _lying.filter(func(p) -> bool: return is_instance_valid(p) and p.lying())
	return _lying


## A Shell Roll starts: how many of the stones lying about it will take back.
func collect_start() -> void:
	var n := lying().size()
	_quota_min = ceili(n * COLLECT_MIN)
	_quota_max = ceili(n * COLLECT_MAX)
	_quota_all = _quota_max
	_docks = 0


## Rolling, `u` (0 .. 1) of the way through: stones it passes near leap back on; late in the roll the least it takes
## back comes from wherever it lies, nearest first.
func collect_step(u: float) -> void:
	if _quota_max <= 0:
		return
	var c := enemy.global_position
	var near := func(p: FallingPiece) -> float: return Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length()
	var due := ceili(_quota_min * clampf((u - COLLECT_CALL) / (0.95 - COLLECT_CALL), 0.0, 1.0))
	var took := _quota_all - _quota_max
	var list := lying().duplicate()
	list.sort_custom(func(a, b) -> bool: return near.call(a) < near.call(b))
	for p: FallingPiece in list:
		if _quota_max <= 0:
			return
		if near.call(p) > enemy.body_radius + COLLECT_REACH and took >= due:
			return
		if not _call_back(p):
			return
		took += 1
		_quota_max -= 1


## Send stone p home to the most whole plate that is missing any. False when none is.
func _call_back(p: FallingPiece, wait := 0.0) -> bool:
	if _claimed.size() != plates:
		_claimed.resize(plates)
		_claimed.fill(0)
	var to := -1
	var most := -1.0
	for i in plates:
		var n := stones(i).size()
		var gone := n - _stones_left(i) - _claimed[i]
		var whole := plate_frac(i) + float(_claimed[i]) / maxf(n, 1)
		if gone > 0 and whole > most:
			most = whole
			to = i
	if to < 0:
		return false
	var slot := stones(to)[stones(to).size() - _stones_left(to) - _claimed[to] - 1] as MeshInstance3D
	_claimed[to] += 1
	p.fly_to(func() -> Vector3: return _stone_point(slot) if is_instance_valid(slot) else p.global_position,
		func() -> void: _dock(to), wait)
	FX.puffs(enemy.get_parent(), p.global_position, Color(0.62, 0.56, 0.52), 3, 0.8, 0.25)
	FX.burst(enemy.get_parent(), p.global_position, HEART, 4, 1.8, 0.1)
	return true


## A stone is back on plate i: one stone's share of its toughness with it, and a bare side closes over.
func _dock(i: int) -> void:
	if enemy.is_dead:
		return
	_claimed[i] = maxi(_claimed[i] - 1, 0)
	var tough: float = enemy.health_component.MaxHealth * plate_share
	var list := stones(i)
	if hp[i] <= 0.0:
		_sink_hearts(i)
	hp[i] = minf(maxf(hp[i], 0.0) + tough / list.size(), tough)
	var keep := _stones_left(i)
	for k in list.size():
		(list[k] as Node3D).visible = k >= list.size() - keep
	var at := _stone_point(list[list.size() - keep])
	_docks += 1
	FX.debris(enemy.get_parent(), at, STONE, 5, 2.2, 0.12)
	FX.burst(enemy.get_parent(), at, HEART, 5, 2.4, 0.1)
	Sfx.play_at("hit_stone", at, 1.0, minf(0.7 + 0.04 * _docks, 1.2))


## Every stone still lying about flies home (it rights itself: `regrow` closes the shell as they arrive).
func recall(over: float) -> void:
	for p in lying().duplicate():
		p.fly_to(enemy.center, func() -> void: pass, randf() * over)
	_lying.clear()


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
		for wd in wedges_of(i):
			var b := sk.find_bone("Plate%d" % wd)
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
	return wrapi(roundi(atan2(d.x, d.z) / TAU * wedges), 0, wedges) * plates / wedges


## Where a plate sits now (the middle of its bones), for effects.
func plate_point(i: int) -> Vector3:
	var sk := _skeleton()
	if sk:
		var sum := Vector3.ZERO
		var n := 0
		for w in wedges_of(i):
			var b := sk.find_bone("Plate%d" % w)
			if b >= 0:
				sum += sk.global_transform * sk.get_bone_global_pose(b).origin
				n += 1
		if n > 0:
			return sum / n
	var a := plate_angle(i)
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


## The share of a blow that reaches its health.
func lets_through() -> float:
	match mode:
		Mode.ARMOUR: return ARMOUR_CHIP
		Mode.SHELL: return HEART_CHIP
	return 1.0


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
		attack.damage *= ARMOUR_CHIP
		DamageNumber.spawn(enemy.get_parent(), at + Vector3.UP * 0.3, maxf(attack.damage, 1.0), NUM_COLOR)
		enemy.health_component.damage(attack)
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
	enemy.react_hit(away, 0.8 + 0.6 * strength, strength > 0.9, at)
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
## dully. (No word popups on any of this: Drayton, Dec 21 2026, "let's remove these word popups".)
func _chip(attack: Attack) -> void:
	attack.damage *= HEART_CHIP
	var lvl := enemy.get_parent()
	var at := enemy.center()
	FX.burst(lvl, at, HEART, 4, 2.0, 0.08)
	Sfx.play_at("hit_crystal", at, -6.0, 0.6)


## A hit that does next to nothing: sparks and grit kick back off the stone, and a dull clank.
func _clink(at: Vector3, away: Vector3) -> void:
	var lvl := enemy.get_parent()
	FX.debris(lvl, at, STONE, 4, 2.0, 0.1)
	FX.burst(lvl, at - away * 0.2, Color(1.0, 0.92, 0.75), 5, 2.6, 0.08)
	Sfx.play_at("hit_stone", at, -3.0, 0.7)
	enemy.react_hit(away, 0.2, false, at)


func _break(i: int, at: Vector3, toward: Vector3) -> void:
	hp[i] = 0.0
	_crumble(i, -toward)                 # whatever stones are left go with it
	for w in wedges_of(i):
		var mesh := _part("Plate%dMesh" % w)
		if mesh:
			mesh.visible = false
		var heart := _part("Heart%dMesh" % w)
		if heart:
			# the crystals underneath push up out of the heart
			heart.visible = true
			_grow(w, 0.2, 1.0, 0.35)
	var lvl := enemy.get_parent()
	# the plate bursts off in chunks toward you, dust hangs, and the heart flares underneath
	FX.debris(lvl, at, STONE, 14, 4.5, 0.3, -12.0, 1.0)
	FX.debris(lvl, at + toward * 0.2, STONE.darkened(0.3), 10, 3.0, 0.16)
	FX.puffs(lvl, at, Color(0.62, 0.56, 0.52), 8, 1.2, 0.35)
	FX.burst(lvl, at, HEART, 12, 3.5, 0.2)
	Sfx.play_at("crumble_block", at, 3.0, 0.9)
	Sfx.play_at("hit_crystal", at, 0.0, 0.8)
	plate_broken.emit(i)


## Scale wedge w's bone (its heart crystals; no stones show on it then), then call `after`.
func _grow(w: int, from: float, to: float, time: float, after := Callable()) -> void:
	var sk := _skeleton()
	var b := sk.find_bone("Plate%d" % w) if sk else -1
	if b < 0:
		if after.is_valid():
			after.call()
		return
	var set_k := func(k: float) -> void:
		if is_instance_valid(sk):
			sk.set_bone_pose_scale(b, Vector3.ONE * k)
	set_k.call(from)
	var tw := create_tween()
	tw.tween_method(set_k, from, to, time).set_trans(Tween.TRANS_BACK if to > from else Tween.TRANS_LINEAR).set_ease(Tween.EASE_OUT)
	if after.is_valid():
		tw.tween_callback(func() -> void:
			set_k.call(1.0)
			after.call())


## Plate i's crystals go back under the stone. With `soft` they shrink in first.
func _sink_hearts(i: int, soft := false) -> void:
	for w in wedges_of(i):
		var heart := _part("Heart%dMesh" % w)
		if heart == null or not heart.visible:
			continue
		if soft:
			_grow(w, 1.0, 0.1, 0.25, func() -> void:
				if is_instance_valid(heart):
					heart.visible = false)
		else:
			heart.visible = false


## Every plate grows back (the boss rights itself): the crystals sink back in and the stone closes over them.
func regrow() -> void:
	_setup()
	_claimed.clear()
	for i in plates:
		for w in wedges_of(i):
			var mesh := _part("Plate%dMesh" % w)
			if mesh:
				mesh.visible = true
		for st in stones(i):
			(st as Node3D).visible = true
		_sink_hearts(i, true)
		FX.puffs(enemy.get_parent(), plate_point(i), Color(0.62, 0.56, 0.52), 3, 0.8, 0.3)
