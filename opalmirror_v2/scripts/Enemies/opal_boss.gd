class_name OpalBoss
extends Node
## THE OPALBUSTER BOSS (Dec 22 2026; rebuilt Dec 23 2026 with Drayton: "i like the idea of the crystals being central to the fight
## (wall jumps to dodge, forcing him to crash into them, etc. but i feel like the fight just doesn't feel very cool"), a child node
## named "Boss". He fights you on the island beyond the last mirror (BossIsland), which has no walls to climb. The crystals are the
## fight: his slams make them, you climb them to live through the floor, he stuns himself on them, and each use costs you some:
##   DUEL     (AbDuel)          three or four blows, one clear answer each; the slam that ends a string
##                              leaves a crystal, if fewer than OpalPillar.MAX_EACH stand (grow)
##   RING     (AbPillarRing)    from the second stage: a clap, and every crystal fires once in turn (PillarBeam)
##   FLOOR    (AbLiveFloor)     the floor turns to crystal: kick from crystal to crystal, or off one and onto his back
##   CHARGE   (AbPillarCharge)  only a crystal in his way stuns him
##   BREAK    (AbIslandBreak)   the end of a stage: the island's outer ring falls away
## He takes full damage all the time and more while stunned (Drayton agreed). A stage a third of his health.

const SEQUENCES := [               # (each opens on what is new, so that you see it however fast you are)
	[["Duel", "Duel", "Floor", "Duel", "Charge"], ["Duel", "Duel", "Charge", "Duel", "Floor"]],
	[["Duel", "Ring", "Duel", "Floor", "Duel", "Charge"], ["Duel", "Duel", "Charge", "Duel", "Ring", "Duel", "Floor"]],
	[["Duel", "Duel", "Ring", "Duel", "Floor", "Charge"], ["Duel", "Floor", "Charge", "Duel", "Duel", "Ring", "Duel", "Charge"]],
]
const STRINGS := [
	[["slam", "plough", "slam"], ["plough", "slam", "slam"], ["plough", "plough", "slam"]],
	[["lunge", "plough", "slam"], ["slam", "lunge", "slam"], ["plough", "lunge", "slam"]],
	[["plough", "lunge", "slam", "slam"], ["lunge", "slam", "plough", "slam"], ["slam", "plough", "lunge", "slam"], ["lunge", "lunge", "slam"]],
]
const NEED := [1, 2, 2]           # crystals he has to go through to be stunned (the marks last from one charge to the next)
const RUNS := [1, 2, 2]           # runs in one charge
const SHOT_MULT := 0.9            # a beam's damage, x attack_damage
const GIVE_UP := 4.0              # s he follows you for a string before he goes on to the next thing
const TOO_NEAR := 4.8             # m: nearer than this he gives ground as he winds up...
const GIVE := 7.5                 # ... at m/s
const GIVE_FOR := 0.5             # ... for the first s of it
const MARK := Color(0.85, 0.55, 1.0)
const EDGE_ROOM := 2.4            # m from the island's edge a crystal may stand
const YOUR_ROOM := 2.0            # ... from you
const HIS_ROOM := 2.9             # ... from him
const PAIR_EDGE := 1.7            # ... a crystal of a pair to the edge (there is little room at the end)
const PAIR_FAR := [4.8, 5.4, 6.2, 7.0, 4.2]      # ... and the middle of a pair from him: near enough to dive at him
const BETWEEN := 5.5              # ... and from another: room for him to pass, so they never wall him off

var enemy: Enemy
var stage := 0
var middle := Vector3.ZERO        # the island's
var smashed := 0
var _chase := 0.0
var _path := OpalPath.new()
var _lane: OpalPath               # ... and through them, for his charge
var _last_kind := -1
var _strings := []                # those left before he starts over (next_string)
var _volley: Array[OpalPillar] = []      # still to answer his clap...
var _beat := 0.0                  # ... this far apart
var _beat_t := 0.0
var glow: ClubGlow                # which fist is coming


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.boss_mark_color = MARK
	enemy.killed.connect(func(_e: Enemy) -> void:
		for p in OpalPillar.all_of(enemy):
			p.shatter(Vector3.ZERO))
	_begin.call_deferred()


func _begin() -> void:
	var island := BossIsland.of(enemy)
	middle = island.global_position if island else enemy.floor_point()
	if island:
		island.shrunk.connect(_shrunk)
	var m := enemy.model as EnemyModel
	glow = ClubGlow.new()
	enemy.add_child(glow)
	if m:
		glow.setup(m)
	enemy.sequences = SEQUENCES[0]
	_map()
	reset_marks()


func _map() -> void:
	_path = OpalPath.new()
	_path.setup(enemy.get_world_3d(), middle, enemy.body_radius)
	_lane = _path.bare()


## How far from the middle there is floor.
func room() -> float:
	var island := BossIsland.of(enemy)
	return island.radius() if island else 14.0


## The ring round the island is gone, and what stood on it.
func _shrunk() -> void:
	for p in pillars():
		if (p.global_position - middle).slide(Vector3.UP).length() > room() - OpalPillar.RADIUS * 0.7:
			p.shatter(Vector3.ZERO)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not enemy.is_dead:
		_map()


## His next string of blows (AbDuel): every kind once before any comes again.
func next_string() -> Array:
	if _strings.is_empty():
		_strings = (STRINGS[stage] as Array).duplicate()
		_strings.shuffle()
		if stage == 0 and _path and enemy.health_component.health >= enemy.health_component.MaxHealth:
			_strings = (STRINGS[0] as Array).duplicate()
			_strings.reverse()                               # (the fight opens on one of each)
	return _strings.pop_back()


# ---------------------------------------------------------------- his crystals
## May one stand there?
func fits(at: Vector3, others: Array[OpalPillar], edge: float = EDGE_ROOM) -> bool:
	if (at - middle).slide(Vector3.UP).length() > room() - edge:
		return false
	if (at - enemy.global_position).slide(Vector3.UP).length() < HIS_ROOM or (at - enemy.player.global_position).slide(Vector3.UP).length() < YOUR_ROOM:
		return false
	return others.all(func(p: OpalPillar) -> bool: return (p.global_position - at).slide(Vector3.UP).length() >= BETWEEN)


## A crystal torn up out of the floor there, or as near to it as one fits. None while enough of them stand.
func grow(at: Vector3) -> OpalPillar:
	at.y = middle.y
	var mine := pillars()
	if mine.size() >= OpalPillar.MAX_EACH:
		return null
	for ring: float in [0.0, 1.0, 2.0, 3.0, 4.2, 5.5, 7.0]:
		for i in (1 if ring == 0.0 else 12):
			var spot := at + Vector3(sin(i * TAU / 12.0), 0, cos(i * TAU / 12.0)) * ring
			if fits(spot, mine):
				return OpalPillar.plant(enemy.get_parent(), spot, randf() * TAU, enemy)
	return null


## Where one more would stand face to face with `a`, the two of them near you; INF if nowhere.
func partner_spot(a: OpalPillar, near: float) -> Vector3:
	var none: Array[OpalPillar] = []
	var best := Vector3.INF
	var least := near
	for i in 6:
		var way := Vector3(sin(a.rotation.y + i * TAU / 6.0), 0, cos(a.rotation.y + i * TAU / 6.0))
		var spot := a.global_position + way * OpalPillar.APART
		var d := (a.global_position + way * OpalPillar.APART * 0.5 - enemy.player.global_position).slide(Vector3.UP).length()
		if d < least and fits(spot, none, PAIR_EDGE):
			least = d
			best = spot
	return best


## Two face to face, a kick apart, near you and in reach of his back: [where, where, which way they face]; empty if they don't fit.
func pair_spots() -> Array:
	var to := enemy.direction_to_player().slide(Vector3.UP).normalized()
	var none: Array[OpalPillar] = []
	var best := []
	var least := INF
	for far: float in PAIR_FAR:
		for turn: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2, PI]:
			var dir := to.rotated(Vector3.UP, turn)
			var mid := enemy.global_position + dir * far
			mid.y = middle.y
			for lean: float in [0.0, 0.5, -0.5]:
				var side := dir.cross(Vector3.UP).rotated(Vector3.UP, lean)
				var a := mid + side * OpalPillar.APART * 0.5
				var b := mid - side * OpalPillar.APART * 0.5
				if not fits(a, none, PAIR_EDGE) or not fits(b, none, PAIR_EDGE):
					continue
				var cost := (mid - enemy.player.global_position).slide(Vector3.UP).length() + absf(lean)
				if cost < least:
					least = cost
					best = [a, b, atan2(side.x, side.z)]
	return best


## The first of a wind-up, `t` s in: he backs off until you can see all of him. True: he is moving.
func give_ground(t: float) -> bool:
	if t > GIVE_FOR or enemy.distance_to_player() > TOO_NEAR:
		return false
	var away := -enemy.direction_to_player().slide(Vector3.UP).normalized()
	enemy.face_lock = -away                     # (or he would turn the way he goes)
	enemy.move(away, GIVE)
	if fmod(t, 0.16) < get_physics_process_delta_time():
		FX.puffs(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.15, OpalPillar.STONE, 3, 1.2, 0.3)
	return true


func pillars() -> Array[OpalPillar]:
	return OpalPillar.all_of(enemy)


func need() -> int:
	return int(NEED[stage])


func reset_marks() -> void:
	smashed = 0
	_marks()


## He went through one of his pillars. True: that was the last one he could take.
func smash() -> bool:
	smashed += 1
	_marks()
	return smashed >= need()


func _marks() -> void:
	var m: Array[float] = []
	for i in need():
		m.append(1.0 if i < smashed else 0.0)
	enemy.boss_marks = m


## Round his pillars to there: see OpalPath.way.
func way_to(at: Vector3) -> Vector4:
	return _path.way(enemy.global_position, at, pillars())


## Round nothing: as if none of them stood.
func lane_to(at: Vector3) -> Vector4:
	return _lane.way(enemy.global_position, at, [])


# ---------------------------------------------------------------- his crystals fire (AbPillarRing)
func beams() -> Array[PillarBeam]:
	var out: Array[PillarBeam] = []
	for n in get_tree().get_nodes_in_group("PillarBeam"):
		if n is PillarBeam and n.boss == self and not n.is_queued_for_deletion():
			out.append(n)
	return out


## Every pillar once, nearest him first, `beat` s apart.
func volley(beat: float) -> void:
	quiet()
	var at := enemy.global_position
	var left := pillars()
	while not left.is_empty():
		left.sort_custom(func(a, b): return a.global_position.distance_to(at) < b.global_position.distance_to(at))
		_volley.append(left.pop_front())
		at = _volley.back().global_position
	_beat = beat
	_beat_t = 0.0


## No more shots for now, and none of those still charging (the floor is about to go live: one thing at a time).
func quiet() -> void:
	_volley.clear()
	for b in beams():
		if b._fired < 0.0:
			b.queue_free()


## Some of them have yet to fire.
func answering() -> bool:
	return not _volley.is_empty() or not beams().is_empty()


func _shoot(p: OpalPillar) -> void:
	var bag := [0, 1, 2]
	bag.erase(_last_kind)
	_last_kind = bag.pick_random()
	PillarBeam.from(p, self, _last_kind, enemy.attack_damage * SHOT_MULT)


func _fire_pillars(delta: float) -> void:
	if _volley.is_empty() or not enemy.player_alive():
		return
	_beat_t -= delta
	if _beat_t <= 0.0:
		_beat_t = _beat
		var p: OpalPillar = _volley.pop_front()
		if is_instance_valid(p) and not p._gone:
			_shoot(p)


func _physics_process(delta: float) -> void:
	if enemy.is_dead:
		return
	_fire_pillars(delta)
	var hc := enemy.health_component
	var now := clampi(int((1.0 - hc.health / maxf(hc.MaxHealth, 1.0)) * 3.0), 0, 2)
	var st := enemy.state_machine.current_state
	if now > stage and st is EnemyChase and not "Break" in enemy._seq:      # a stage at a time, and never in the middle of an attack
		stage += 1
		enemy.sequences = SEQUENCES[stage]
		enemy._seq = ["Break"]
		_strings.clear()
		reset_marks()
	# you keep away from his fists: on with the next thing
	if st is EnemyChase and not enemy._seq.is_empty() and String(enemy._seq[0]) == "Duel" and enemy.attack_timer <= 0.0:
		_chase += delta
		if _chase > GIVE_UP:
			enemy._seq.pop_front()
			_chase = 0.0
	else:
		_chase = 0.0
