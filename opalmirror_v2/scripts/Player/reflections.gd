class_name Reflections
extends RefCounted
## Reflections: drops that change what your strikes, your movement and your kills do, all kept until the run ends (Drayton, Dec 30 2026;
## notes/reflections.md). A rough test: only developer runs and the sandbox have them.
## Isaac's items all change one thing, the tear, so any two combine. Here that thing is the cut (cut.gd): makers put one in the
## world (a swing that goes on, the twin, a dash, a thrown body, the trail), changers alter every one (ring, flight, twin, pace).
## So a new Reflection is a maker or a changer, never a rule about another Reflection.
## A cut carries your gear's statuses and scores, but never crits or makes another cut. It adds to the
## combo only as the strike it came from: one that the blade missed with counts once its cut lands.

const Cut := preload("res://scripts/Player/cut.gd")

const LIST := {
	"loosed_edge": {"name": "Loosed Edge", "text": "Timed strikes fly on for 10 m"},
	"full_moon": {"name": "Full Moon", "text": "Strikes sweep all the way around you"},
	"mirror_twin": {"name": "Mirror Twin", "text": "Your reflection copies each hit from behind the target"},
	"quicksilver": {"name": "Quicksilver", "text": "Your beat is 40% faster, hits deal 70%"},
	"wake": {"name": "Wake", "text": "You leave a trail for 3 s: your gear's statuses, or cuts"},
	"domino": {"name": "Domino", "text": "Killed enemies fly the way you hit them, into others"},
}
const FLY := 10.0
const SPEED := 22.0
const FLY_K := 0.7               # shares of what the strike deals
const RING_K := 0.7
const TWIN_K := 0.5
const TWIN_PAST := 0.6           # m past the target the twin's cut goes, unless it flies
const QUICK := 1.4
const QUICK_DMG := 0.7
const HEAVY := 0.6               # Great Weight
const HEAVY_DMG := 1.7
const TRAIL_T := 3.0
const TRAIL_STEP := 0.9
const TRAIL_W := 1.3
const TRAIL_TICK := 0.5
const TRAIL_CUT := 0.2           # of weapon damage a touch, with no status on your gear
const TRAIL_STATUS := 0.5        # ...and with one, the hit its statuses are worth
const THROW := 6.0
const THROW_CONE := 25.0         # deg: a thrown body finds an enemy this close to its way
const THROW_T := 0.16
const SMASH_R := 2.5             # Full Moon: a body lands on everyone this near
const MOST := 40                 # cuts at once
const HANG_T := 3.0              # Still Life: how long a cut hangs where it ends
const HANG_K := 0.3              # ...the share of it that a touch deals
const HANG_AGAIN := 1.0          # s until the same one cuts the same enemy again
const HANG_MOST := 8             # the oldest goes first
const HANG_AT := 0.8             # of your reach: where a strike of yours hangs
const REFRAIN := 3               # timed strikes that repeat a movement strike
const REFRAIN_K := 0.6
const REFRAIN_T := 0.1           # s after the strike it goes with
const REFRAIN_DASH := 2.0        # m further a dash strike's copy goes

var p: Player
var _struck: Array = []          # enemies this strike landed on
var _trail: Array = []           # GroundZones, for their look
var _trail_from := Vector3.INF
var _touched := {}               # enemy id -> s until the trail touches it again
var _last: Enemy                 # the last one struck: what the twin stands behind
var _due: Array = []             # [s left, what to do]
var _hung: Array = []            # Still Life's cuts, oldest first
var _refrain := {}               # the movement strike to repeat: move, mult, across, left


func _init(owner: Player) -> void:
	p = owner
	p.tree_exiting.connect(_drop)


## Nothing still to come outlives you (what is due holds on to this, too).
func _drop() -> void:
	_due.clear()


static func has(id: String) -> bool:
	return Game.perk(id) or (Game.sandbox or Game.dev_run) and Game.practice.is_empty() and (Game.reflections.has(id) or Game.dev_reflections.has(id))


## How much faster everything you make goes.
static func pace() -> float:
	return (QUICK if has("quicksilver") else 1.0) * (HEAVY if Game.perk("great_weight") else 1.0)


## Every weapon hit is multiplied by this (Player.melee_base, so the red glow knows it).
static func damage_mult() -> float:
	return (QUICK_DMG if has("quicksilver") else 1.0) * (HEAVY_DMG if Game.perk("great_weight") else 1.0)


# ---------------- makers ----------------

## The swing itself landed (MeleeCombo._hit_enemies).
func landed(foes: Array, fresh: bool) -> void:
	if fresh:
		_struck = []
	_struck.append_array(foes)
	_last = foes[0]


## The swing is over (`move`: MeleeCombo._ctx). Gives back the cut the strike goes on as, or null. `mult` is what it was worth, `across` its line, `timed` on the beat.
func on_strike(mult: float, across: Vector3, timed: bool, hit_ids: Dictionary, beat: float, move := "") -> Node3D:
	var foes := _struck
	_struck = []
	var flies := timed and has("loosed_edge")
	var flat := p._look_flat()
	var way := flat
	var look: Vector3 = -p.camera.global_basis.z
	if look.y > 0.2:
		way = look                                   # up at a flyer; never down, or it would end in the floor at your feet
	var at: Vector3 = p.camera.global_position + Vector3.DOWN * 0.35
	var own: Node3D = null
	if flies and not has("full_moon"):
		way = _aim(at)
	if flies or has("full_moon"):
		own = _cut(at + (Vector3.ZERO if has("full_moon") else way * 0.6), way, across, flies, float(Game.stats.reach),
				mult * (FLY_K if flies else RING_K), hit_ids.duplicate())
		if own != null:
			own.own = true
	elif has("still_life"):
		_hang(at, way, across, mult, hit_ids)
	if has("refrain"):
		_repeat(mult, across, timed, move)
	if has("mirror_twin") and not foes.is_empty() and is_instance_valid(foes[0]):
		var e: Enemy = foes[0]
		var there := e.global_position
		var off := there - p.global_position
		off.y = 0.0
		off = off.normalized() if off.length() > 0.05 else flat
		var gap := e.body_radius + 1.1
		var goes := gap + e.body_radius + TWIN_PAST
		_later(beat * 0.5, func():
			var from := there + off * gap
			from.y = at.y
			if p.skill_fx.walled(Vector3(there.x, at.y, there.z), from):
				from = Vector3(there.x, at.y, there.z)
			FX.burst(p.get_parent(), from, _colour(), 10, 2.5, 0.1, 0.0, 0.3)
			_cut(from, -off, across, flies, goes, mult * TWIN_K, {}))
	return own


## From `at` to what the crosshair is on: up, down or ahead.
func _aim(at: Vector3) -> Vector3:
	var eye: Vector3 = p.camera.global_position
	var look: Vector3 = -p.camera.global_basis.z
	var to := eye + look * (float(Game.stats.reach) + FLY)
	var wall := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to, 1))
	if not wall.is_empty():
		to = wall.position
	return look if eye.distance_to(to) < 1.5 else (to - at).normalized()


## The strike's own cut never met anyone.
func missed() -> void:
	if p.in_fight():
		p.get_tree().call_group("HUD", "combo_whiff")


## Still Life: the strike stays where it was swung.
func _hang(at: Vector3, way: Vector3, across: Vector3, mult: float, hit_ids: Dictionary) -> void:
	var to := at + way * float(Game.stats.reach) * HANG_AT
	var wall := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, to, 1))
	_cut(to if wall.is_empty() else wall.position - way * 0.1, way, across, false, 0.0, mult, hit_ids.duplicate())


## A cut has come to rest: only so many hang at once.
func hung(c: Node3D) -> void:
	_hung = _hung.filter(func(o): return is_instance_valid(o) and not o.is_queued_for_deletion())
	_hung.append(c)
	if _hung.size() > HANG_MOST:
		_hung.pop_front().queue_free()


## Refrain: a timed strike throws a copy of the last movement strike; a new movement strike is what the next ones copy.
func _repeat(mult: float, across: Vector3, timed: bool, move: String) -> void:
	if timed and int(_refrain.get("left", 0)) > 0:
		_refrain.left -= 1
		var was := _refrain.duplicate()
		_later(REFRAIN_T, func(): _copy(was))
	if move in MeleeCombo.MOVE_STRIKES or move == "grapple":
		_refrain = {"move": move, "mult": mult, "across": across, "left": REFRAIN}


## A dash strike's copy goes further, a jump strike's comes down upright, a slide strike's runs along the ground.
func _copy(was: Dictionary) -> void:
	var flat := p._look_flat()
	var look: Vector3 = -p.camera.global_basis.z
	var way := look if look.y > 0.2 else flat
	var at: Vector3 = p.camera.global_position + Vector3.DOWN * 0.35
	var across: Vector3 = was.across
	var goes := float(Game.stats.reach)
	match was.move:
		"dash", "grapple":
			goes += REFRAIN_DASH
		"slide":
			at = p.global_position + Vector3.DOWN * (Player.FEET - 0.35)
			way = flat
			across = flat.cross(Vector3.UP)
		_:
			across = flat.cross(Vector3.UP) * 0.3 + Vector3.UP
	var flies := has("loosed_edge")
	if flies and was.move in ["dash", "grapple"] and not has("full_moon"):
		way = _aim(at)
	Sfx.play_at("whoosh_light", at, -7.0, 1.2)
	_cut(at + (Vector3.ZERO if has("full_moon") else way * 0.6), way, across, flies, goes, float(was.mult) * REFRAIN_K, {})


## A dash looses one ahead of you, if yours fly and your movement leaves something behind.
func on_dash() -> void:
	if has("wake") and has("loosed_edge"):
		_cut(p.global_position + Vector3.UP * 0.2, p._dash_dir.normalized(), p._dash_dir.cross(Vector3.UP), true, 0.0, FLY_K, {})


## An enemy of yours died to a hit worth `mult` going `way`: its body is thrown, and hits whoever it meets.
func felled(e: Enemy, way: Vector3, mult: float) -> void:
	if not has("domino") or e.boss:
		return
	way.y = 0.0
	way = way.normalized() if way.length() > 0.05 else p._look_flat()
	_throw(e, way, mult, true)
	if has("mirror_twin"):
		_throw(e, -way, mult * TWIN_K, false)


func _throw(e: Enemy, way: Vector3, mult: float, body: bool) -> void:
	var on := has("loosed_edge")
	var far := THROW * (2.0 if on else 1.0)
	var from := e.global_position + Vector3.UP * minf(e.body_height * 0.5, 0.9)
	var aim: Enemy = null
	var best := far
	for o: Enemy in p.skill_fx.near(from, far, [e]):
		var to := o.global_position - e.global_position
		to.y = 0.0
		var d := to.length()
		if d < best and (d < 0.4 or rad_to_deg(way.angle_to(to.normalized())) <= THROW_CONE) and not p.skill_fx.walled(from, o.center()):
			best = d
			aim = o
	if aim != null and best > 0.4:
		way = aim.global_position - e.global_position
		way.y = 0.0
		way = way.normalized()
	var wall := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * (far + 0.4), 1))
	var goes := far if wall.is_empty() else maxf(from.distance_to(wall.position) - 0.4, 0.0)
	if aim != null and not on:
		goes = minf(goes, best)                       # it stops at the first; loosed, it goes on through them all
	if body and e.model != null:
		e.model.hurled = way * maxf(goes - 0.5, 0.1)
	if on or not body:
		_cut(from, way, way.cross(Vector3.UP), false, maxf(goes, 0.5), mult, {e.get_instance_id(): true}, true)
	var who := [aim]                                 # (in an array: a lambda complains about a freed object)
	_later(THROW_T / pace(), func():
		var at := from + way * goes
		var hits: Array = []
		if has("full_moon"):
			hits = p.skill_fx.near(at, SMASH_R)
			FX.dust_ring(p.get_parent(), at + Vector3.DOWN * 0.5, SMASH_R)
		elif is_instance_valid(who[0]) and not who[0].is_dead and not on and body:
			hits = [who[0]]
		if hits.is_empty():
			return
		Sfx.play_at("hit_heavy", at, -2.0)
		p.add_shake(0.2)
		for o: Enemy in hits:
			if not p.skill_fx.walled(from, o.center()):
				touch(o, mult, way))


# ---------------- changers ----------------

## Puts one cut in the world, as your Reflections shape it.
func _cut(at: Vector3, way: Vector3, across: Vector3, flies: bool, reach: float, mult: float, done: Dictionary, plain := false) -> Node3D:
	if p.get_tree().get_nodes_in_group("Cut").size() >= MOST:
		return null
	var c := Cut.new()
	c.by = self
	c.ring = has("full_moon") and not plain
	c.dir = way.normalized()
	c.side = across.normalized() if across.length() > 0.1 else c.dir.cross(Vector3.UP).normalized()
	c.half = maxf(Cut.HALF * (1.0 if across.length() > 0.1 else 0.45), 0.3)
	c.from_r = 0.4 if c.ring else 0.0
	c.reach = reach + (FLY if flies else 0.0)
	c.speed = (SPEED if flies or plain else SPEED * 0.8) * pace()
	c.mult = mult
	c.hang = HANG_T if has("still_life") else 0.0
	c.colour = _colour()
	c.hit = done
	c.position = at
	p.get_parent().add_child(c)
	if flies:
		Sfx.play_at("whoosh_light", at, -6.0, 1.35)
	return c


## A cut, a thrown body or the twin meets an enemy.
func touch(e: Enemy, mult: float, way: Vector3) -> void:
	if e.is_dead:
		return
	var dmg := float(Game.stats.damage) * p.melee_base(e) * mult
	var charged: bool = e.status.charged()
	var hp_was: float = e.health_component.health
	var atk := Attack.new(dmg, p, 0.0)
	atk.slashed = true                                # (its mark shows the hit: a white flash this often would hide a wind-up)
	e.take_hit(atk)
	p.melee._add_score(hp_was - e.health_component.health)
	p.gear_statuses(e, dmg, charged)
	HitSlash.spawn(p, e, e.center(), way.cross(Vector3.UP))
	Sfx.play_at(Sfx.hit_sound(e), e.center(), -7.0, 1.15)
	if e.is_dead:
		felled(e, way, mult)


## Steel, turned the colour of what your gear carries.
func _colour() -> Color:
	var st: Dictionary = Game.stats
	for k: Array in [["burn", "burn"], ["poison", "poison"], ["slow", "chill"], ["charge", "charge"], ["siphon", "blood"]]:
		if float(st.get(k[0], 0.0)) > 0.0:
			return Cut.STEEL.lerp(ItemDB.theme_color(k[1]), 0.7)
	return Cut.STEEL


func _later(t: float, what: Callable) -> void:
	_due.append([t, what])


# ---------------- every frame ----------------

func tick(delta: float) -> void:
	var now: Array = []
	for d: Array in _due.duplicate():
		d[0] -= delta
		if d[0] <= 0.0:
			_due.erase(d)
			now.append(d[1])
	if p.alive:
		for f: Callable in now:
			f.call()
	if has("wake"):
		_lay()
	elif _trail.is_empty():
		return
	else:
		_trail_from = Vector3.INF
	_trail_tick(delta)


## The trail: a piece for every step you take near the ground.
func _lay() -> void:
	var at := p.global_position + Vector3.DOWN * Player.FEET
	if not p.is_on_floor():
		_trail_from = Vector3.INF
		return
	if _trail_from == Vector3.INF:
		_trail_from = at
	if at.distance_to(_trail_from) < TRAIL_STEP:
		return
	if at.distance_to(_trail_from) < TRAIL_STEP * 4.0:
		_piece(_trail_from, at)
		if has("mirror_twin") and is_instance_valid(_last) and not _last.is_dead and _last.global_position.distance_to(at) < 8.0:
			var c := _last.global_position * 2.0             # your twin walks the far side of whoever you last struck
			var a := Vector3(c.x - _trail_from.x, _trail_from.y, c.z - _trail_from.z)
			var b := Vector3(c.x - at.x, at.y, c.z - at.z)
			if not p.skill_fx.walled(_last.center(), b + Vector3.UP):
				_piece(a, b)
	_trail_from = at


func _piece(a: Vector3, b: Vector3) -> void:
	var z := GroundZone.new()                        # (its look only: a "cut" does nothing by itself)
	z.kind = "cut"
	z.tint = _colour()
	z.a = a + Vector3.UP * 0.5
	z.b = b + Vector3.UP * 0.5
	z.width = _trail_w()
	z.life = TRAIL_T
	p.get_parent().add_child(z)
	_trail.append(z)


func _trail_w() -> float:
	return TRAIL_W * (2.0 if has("full_moon") else 1.0)


func _trail_tick(delta: float) -> void:
	_trail = _trail.filter(func(z): return is_instance_valid(z) and not z.is_queued_for_deletion())
	for id in _touched.keys():
		_touched[id] -= delta * pace()
		if _touched[id] <= 0.0:
			_touched.erase(id)
	if _trail.is_empty():
		return
	for n in p.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e.is_dead or e.newborn() or e.collision_layer == 0 or _touched.has(e.get_instance_id()):
			continue
		if not _trail.any(func(z): return z.on(e.floor_point(), e.body_radius)):
			continue
		_touched[e.get_instance_id()] = TRAIL_TICK
		if _colour() == Cut.STEEL:
			touch(e, TRAIL_CUT, p._look_flat())
		else:
			p.gear_statuses(e, float(Game.stats.damage) * p.melee_base(e) * TRAIL_STATUS, e.status.charged())
