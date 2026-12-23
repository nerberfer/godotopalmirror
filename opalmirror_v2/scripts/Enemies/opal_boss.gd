class_name OpalBoss
extends Node
## THE OPALBUSTER BOSS (Dec 22 2026), a child node named "Boss". Drayton's idea: "attacks that force players to keep extended
## airtime (jump, dash, and a couple of wall jumps on crystal walls that he throws)", and "the stun goal should also be getting
## him to charge into his own crystal walls" (pillars since: "i'd prefer if they were big crystal pillars"). They are both your way up and your way to open him, and every stun costs
## you some of them:
##   PILLARS  (AbPillarThrow)  he throws them where you stand, so you choose where they go. They fire at you all the while
##                            (PillarBeam), so leaving them up costs
##   CLUBS    (AbClubs)        his three blows in a changing order; between everything else he gallops you down (OpalStalk)
##   RING     (AbPillarRing)   a clap, and every pillar fires in turn
##   FLOOR    (AbLiveFloor)    the floor goes live: stay off it
##   BACK     (AbBackstep)     a leap back before each big one, so you see all of him
##   CHARGE   (AbPillarCharge) only his pillars stop him; smash enough of them and he lies stunned
## He takes full damage all the time and more while stunned (Drayton agreed). A stage a third of his health: more pillars,
## more of each attack, more pillars to stun him.

const SEQUENCES := [
	[["Pillars", "Clubs", "Back", "Charge", "Pillars", "Back", "Floor", "Back", "Charge"]],
	[["Pillars", "Clubs", "Back", "Charge", "Pillars", "Back", "Ring", "Clubs", "Back", "Charge", "Pillars", "Back", "Floor", "Back", "Charge"],
			["Pillars", "Back", "Floor", "Back", "Charge", "Pillars", "Clubs", "Back", "Charge", "Pillars", "Back", "Ring", "Clubs", "Back", "Charge"]],
	[["Pillars", "Back", "Ring", "Clubs", "Back", "Charge", "Pillars", "Back", "Floor", "Back", "Charge", "Clubs"],
			["Pillars", "Back", "Floor", "Back", "Charge", "Pillars", "Clubs", "Back", "Charge", "Pillars", "Back", "Ring", "Clubs"]],
]
## Drayton, Dec 22 2026: "the pillar throw to charge frequency is off. seems like there are usually 4 or so crystals on the stage".
## So every throw is followed by a charge an attack or two later, and he throws only to 2 or 3. More marks to a stun, so more
## charges don't mean more stuns.
const PILLARS := [2, 3, 3]        # he throws until this many stand
const NEED := [2, 3, 4]           # pillars he has to go through to be stunned (the marks last from one charge to the next)
const RUNS := [2, 2, 3]           # runs in one charge
const SHOT_EVERY := [3.5, 2.8, 2.2]      # s between one pillar's shot and the next one's warning
const SHOT_MULT := 0.9            # a beam's damage, x attack_damage
const CLEAR := 1.3                # s: no beam leaves with a blow of his this close...
const AFTER := 0.42               # ... nor this soon after one: you may still be in the air from it
const GIVE_UP := 4.0              # s he follows you for his clubs before he goes on to the next thing
const MARK := Color(0.85, 0.55, 1.0)

var enemy: Enemy
var stage := 0
var middle := Vector3.ZERO        # the pit's floor, where he was put
var smashed := 0
var _chase := 0.0
var _path := OpalPath.new()
var _lane: OpalPath               # ... and through them, for his charge
var _next_shot := 3.0
var _last_kind := -1
var _volley: Array[OpalPillar] = []      # still to answer his clap...
var _beat := 0.0                  # ... this far apart
var _beat_t := 0.0
var _calm := 0.0                  # s since a blow of his was about to land
var glow: ClubGlow                # which fist is coming


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.boss_mark_color = MARK
	enemy.killed.connect(func(_e: Enemy) -> void:
		for p in OpalPillar.all_of(enemy):
			p.shatter(Vector3.ZERO))
	_begin.call_deferred()


func _begin() -> void:
	middle = enemy.floor_point()
	var m := enemy.model as EnemyModel
	glow = ClubGlow.new()
	enemy.add_child(glow)
	if m:
		glow.setup(m)
	enemy.sequences = SEQUENCES[0]
	_path.setup(enemy.get_world_3d(), middle, enemy.body_radius)
	_lane = _path.bare()
	reset_marks()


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


## Round the pit's stone only.
func lane_to(at: Vector3) -> Vector4:
	return _lane.way(enemy.global_position, at, [])


# ---------------------------------------------------------------- his pillars fire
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
	_next_shot = float(SHOT_EVERY[stage])
	for b in beams():
		if b._fired < 0.0:
			b.queue_free()


## May a charged pillar fire now? Not while a blow of his is about to land, nor while you are off the floor for him.
func beam_may_fire() -> bool:
	var st := enemy.state_machine.current_state
	if st is AbLiveFloor or st is AbClubs and not (st as AbClubs).resting():
		return false
	if st is AbPillarCharge and (st as AbPillarCharge)._phase == AbCharge.Phase.RUN:
		return false
	for b in beams():
		if b._fired >= 0.0 and b._fired < PillarBeam.SWEEP:
			return false
	return _calm > AFTER


## A pillar stands lit, waiting for a gap in his blows (AbClubs leaves one).
func beam_waits() -> bool:
	return beams().any(func(b: PillarBeam) -> bool: return b.ready_to_fire())


func beam_fired() -> void:
	_next_shot = float(SHOT_EVERY[stage])


func _shoot(p: OpalPillar) -> void:
	var bag := [0, 1, 2]
	bag.erase(_last_kind)
	_last_kind = bag.pick_random()
	PillarBeam.from(p, self, _last_kind, enemy.attack_damage * SHOT_MULT)


func _fire_pillars(delta: float) -> void:
	var st := enemy.state_machine.current_state
	if not enemy.player_alive() or st is EnemyWander or st is AbLiveFloor \
			or st is AbPillarCharge and (st as AbPillarCharge)._phase == AbCharge.Phase.STUNNED:
		return
	if not _volley.is_empty():
		_beat_t -= delta
		if _beat_t <= 0.0:
			_beat_t = _beat
			var p: OpalPillar = _volley.pop_front()
			if is_instance_valid(p) and not p._gone:
				_shoot(p)
		return
	if not beams().is_empty():
		return
	_next_shot -= delta
	if _next_shot > 0.0:
		return
	var eye: Camera3D = enemy.player.camera
	var best: OpalPillar = null
	var most := -INF
	for p in pillars():                                  # one you can see if there is one, and near you
		var to := p.global_position - eye.global_position
		if to.length() < 2.2 or to.length() > 15.0:
			continue
		var seen := (-eye.global_basis.z).slide(Vector3.UP).normalized().dot(to.slide(Vector3.UP).normalized())
		var good := 2.0 * float(seen > 0.6) + seen - to.length() * 0.05 + randf() * 0.5
		if good > most:
			most = good
			best = p
	if best:
		_shoot(best)


func _physics_process(delta: float) -> void:
	if enemy.is_dead:
		return
	_calm = _calm + delta if enemy.strike_in > CLEAR else 0.0
	_fire_pillars(delta)
	var hc := enemy.health_component
	var now := clampi(int((1.0 - hc.health / maxf(hc.MaxHealth, 1.0)) * 3.0), 0, 2)
	var st := enemy.state_machine.current_state
	if now > stage and st is EnemyChase and enemy._seq.is_empty():      # once this round is over, a stage at a time: no
		stage += 1                                                      # round is cut short of its charge, no stage skipped
		enemy.sequences = SEQUENCES[stage]
		_marks()
	# you keep away from his clubs: on with the next thing
	if st is EnemyChase and not enemy._seq.is_empty() and String(enemy._seq[0]) == "Clubs" and enemy.attack_timer <= 0.0:
		_chase += delta
		if _chase > GIVE_UP:
			enemy._seq.pop_front()
			_chase = 0.0
	else:
		_chase = 0.0
