extends EnemyAbility
class_name AbHunt
## ELDER BURROWER - the hunt: it sinks into the floor and comes after you, leaps out from beneath your feet, over and in
## again, `leaps` times on a steady beat (GAP from one to the next). Get off the last one and it overreaches and comes
## down on its back (AbBeach); let it hit you and it only digs itself in anew.
## Each leap but the last leaves a pit of quicksand (Quicksand). Walk into one and it holds you, and the Burrower drops
## its beat and comes straight for you: CAUGHT_BITE later it comes up under you, still held. That one can't be dodged, only blocked
## (Drayton, Dec 23 2026: a sand trap "should guarantee that the next eruption hits"); it throws you clear.
## The sand running at you shows where it is; it swells and shakes under you until LOCK before the leap, too late to walk,
## slide or jump off it: only a dash gets you out (Drayton, Dec 22 2026: "i am ok with the dash dodge being necessary to
## dodge the jumping attacks"), and it counters. A dash that dodges gives its stamina back,
## so one bar lasts a whole hunt; run out by dashing at nothing and it hits you (Drayton, Dec 23 2026).
## `gap` is shorter than a counter stays primed, so dodging one after
## the other keeps the combo and adds to it; or strike the body as it goes by overhead.
## The rumble and its timing are the plain Burrower's (AbBurrow; Drayton, Dec 23 2026: "this feels great. can we actually change
## the boss to this timing too?"): a dash as it rumbles gets you off, in the dodge time it counters, before the rumble it is
## followed.
## The last of every sequence (BurrowerBoss.SEQUENCES). chase(): one leap that opens nothing, when you hide from it and
## when it comes back from lying on its back.
@export var radius := 2.0
@export var launch_vy := 6.0
var leaps := 4
var gap := 1.25                  # s from one leap to the next

const FIRST := 2.0               # s from going under to the first leap
const SINK := 1.2                # s it takes to go under
const CAUGHT_BITE := 1.2         # s from the quicksand catching you to the leap
const OVERREACH := 0.42          # s it rises on the last leap before it goes over
const PIT := 1.7                 # m the quicksand it leaves reaches
const SWELL := 0.75              # s the ground swells under you first: as long as its cue (elder_rumble), as AbBurrow.RUMBLE
const LOCK := 0.2                # s before a leap its spot is fixed
const TUNNEL_MAX := 20.0         # m/s
const LAND_AT := 0.5             # s into a leap its head is back in the floor, SPAN further on (burrower_boss.py)
const SPAN := 4.8
const OVER := 3.0                # m up you are clear of its jaws: no jump gets there
const BODY_TIME := 0.95          # s the body is there to be struck
const CLIP := 1.2
const SURFACED := 1.7            # s it hangs dazed after the last one, before it fights on

var _t := 0.0                    # s to the next leap
var _since := 99.0               # s since the last
var _n := 0
var _at := Vector3.ZERO          # where the sand is
var _trail: SandTrail
var _heading := Vector3.FORWARD
var _layer := 4
var _mask := 7
var _done := false
var _caught := false             # the quicksand has you: the next leap hits
var _swelling := false
var _shaken := false             # you dashed as it rumbled: it comes up where you were (_left)
var _left := Vector3.ZERO
var _count := 3                  # leaps this time
var _sink := 0.0
var _chase := false              # one leap, and it opens nothing
var _is_under := false
var _over_t := -1.0              # s until it goes over on its back
var _pits: Array[Quicksand] = []


func _init() -> void:
	dodged_by = ["dash"]
	committed = true


func chase(is_under: bool) -> void:
	_chase = true
	_is_under = is_under


## Its body is up out of the floor.
func leaping() -> bool:
	return _n > 0


func usable(_dist: float, _sees: bool) -> bool:
	return _cd <= 0.0


func enter():
	_layer = 4
	_mask = 7
	_n = 0
	_shaken = false
	_t = FIRST
	_since = 99.0
	_done = false
	_caught = false
	_swelling = false
	_at = enemy.floor_point()
	enemy.stop()
	_count = 1 if _chase else leaps
	_over_t = -1.0
	_sink = 0.0 if _is_under else SINK
	if not _is_under:
		enemy.play_attack_anim("burrow", SINK, 2)
		Sfx.play_at("elder_dive", enemy.center(), -2.0, 1.2)
	else:
		_go_under()


func _go_under() -> void:
	_under()
	enemy.play_anim("tunnel", 1.0, true)
	Sfx.play_at("burrow", _at, 0.0, 0.7)


func _under() -> void:
	enemy.collision_layer = 0
	enemy.collision_mask = 1
	enemy.unstoppable = true
	enemy.damage_taken_mult = 0.0
	if enemy.model:
		enemy.model.hidden = true
	if enemy._shadow:
		enemy._shadow.visible = false


func _over() -> void:
	enemy.collision_layer = _layer
	enemy.collision_mask = _mask
	enemy.damage_taken_mult = 1.0
	if enemy.model:
		enemy.model.hidden = false


func process(delta: float):
	if not enemy.player_alive():
		finish()
		return
	if _sink > 0.0:
		_sink -= delta
		enemy.strike_in = 99.0
		if _sink <= 0.0:
			_go_under()
		return
	_since += delta
	if _over_t > 0.0:
		_over_t -= delta
		if _over_t <= 0.0:
			enemy.state_machine.transition_to("Beach")
		return
	if _done:
		enemy.strike_in = 99.0
		if _since >= SURFACED:
			finish()
		return
	_t -= delta
	enemy.strike_in = maxf(_t, 0.0)
	if _n > 0:
		if _since >= BODY_TIME and enemy.collision_layer != 0:
			enemy.collision_layer = 0
			enemy.damage_taken_mult = 0.0
		if _since >= CLIP - 0.05 and enemy.model:
			enemy.model.hidden = true
	if _t <= SWELL and not _swelling:
		# (late in the fight the next one rumbles just before its head is back in the floor)
		_swelling = true
		Sfx.play_at("elder_rumble", _at if is_instance_valid(_trail) else enemy.global_position + _heading * SPAN, 1.0)
	var melee := enemy.player.melee
	if _swelling and not _shaken and not _caught and melee._last_move in ["dash", "blink"] and melee.move_ago() <= SWELL - _t:
		_shaken = true
		_left = melee.move_origin
	if _n == 0 or _since >= LAND_AT:
		_run(delta)
	if _t <= 0.0:
		_leap()


## The sand runs to you, timed to be under you as the ground swells, then follows you until LOCK.
func _run(delta: float) -> void:
	if not is_instance_valid(_trail):
		if _n > 0:
			_at = _floor(enemy.global_position + _heading * SPAN)
			FX.dust_ring(enemy.get_parent(), _at, 1.2, SandWave.DUST)
		_trail = SandTrail.make(enemy.get_parent(), enemy.model.death_dust if enemy.model else SandWave.SAND)
	if _t > LOCK:
		var to := (_left if _shaken else enemy.player.global_position) - _at
		to.y = 0.0
		var left := maxf(_t - LOCK - 0.1, delta)
		var step := minf(to.length() / left, TUNNEL_MAX) * delta
		if _n == 0:
			step = minf(step, 9.0 * delta)
		# (nothing keeps it from someone who is stuck)
		_at = _floor(_at + to.limit_length(step)) if not _caught else _under_you(_at + to.limit_length(step))
	_trail.go(_at)
	if _t <= SWELL:
		var k := clampf(1.0 - _t / SWELL, 0.0, 1.0)
		_trail.swell(_at, radius, k)
		enemy.player.add_shake(0.01 + 0.03 * k)


func _floor(at: Vector3) -> Vector3:
	var from := Vector3(at.x, _at.y + 1.0, at.z)
	var space := enemy.get_world_3d().direct_space_state
	# (never through a wall: it stops short of it)
	var side := PhysicsRayQueryParameters3D.create(_at + Vector3.UP * 0.6, from + Vector3.DOWN * 0.4, 1)
	var wall := space.intersect_ray(side)
	if not wall.is_empty() and absf((wall.normal as Vector3).y) < 0.6:
		return _at
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, 1))
	return hit.position if not hit.is_empty() else _at


func _under_you(at: Vector3) -> Vector3:
	return Vector3(at.x, enemy.player.global_position.y - Player.FEET, at.z)


## Which way it leaps: on the way it was running if there is room, else the clearest way round.
func _pick_way() -> Vector3:
	var on := _trail._way if is_instance_valid(_trail) else Vector3.FORWARD
	var space := enemy.get_world_3d().direct_space_state
	var best := on
	var best_s := -INF
	for i in 12:
		var d := on.rotated(Vector3.UP, TAU * i / 12.0)
		var far := SPAN + 1.5
		var from := _at + Vector3.UP * 0.8
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * far, 1))
		var room := from.distance_to(hit.position) if not hit.is_empty() else far
		var land := _at + d * SPAN + Vector3.UP * 1.0
		var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(land, land + Vector3.DOWN * 2.2, 1))
		var s := room - (4.0 if ground.is_empty() else 0.0) + 0.6 * d.dot(on)
		if s > best_s:
			best_s = s
			best = d
	return best


func _leap() -> void:
	_n += 1
	_since = 0.0
	_swelling = false
	_shaken = false
	var last := _n >= _count
	var stuck := _caught
	if stuck:
		_at = _under_you(enemy.player.global_position)
	_heading = enemy.direction_to_player() if last else _pick_way()
	if _heading.length() < 0.1:
		_heading = Vector3.FORWARD
	enemy.global_position = _at + Vector3.UP * 0.02
	enemy.velocity = Vector3.ZERO
	_over()
	enemy.face_lock = _heading
	if enemy.model:
		enemy.model._face(true, 0.0)
	enemy.play_anim("erupt" if last else "breach", 1.0, true)
	if is_instance_valid(_trail):
		_trail.burst()
	_trail = null
	FX.dust_ring(enemy.get_parent(), _at, radius, SandWave.DUST)
	FX.debris(enemy.get_parent(), _at + Vector3.UP * 0.3, SandWave.DUST, 26, 6.0, 0.2, -11.0, 0.8)
	Sfx.play_at("elder_leap", _at + Vector3.UP, 1.0, 1.0 + 0.05 * (_n - 1))
	var hit := _strike()
	if stuck:
		_caught = false
		enemy.player.mire(0.0)
		_close_pits()
	if not last and not stuck:                    # (none under someone it has just thrown up: they would land in it)
		var q := Quicksand.make(enemy.get_parent(), _at, PIT, enemy.model.death_dust if enemy.model else SandWave.SAND, enemy.player)
		q.caught.connect(_on_caught)
		_pits.append(q)
	if last:
		_done = true
		enemy.face_lock = Vector3.ZERO
		enemy.unstoppable = false
		if enemy._shadow:
			enemy._shadow.visible = true
		_close_pits()
		var boss := enemy.get_node("Boss") as BurrowerBoss
		if not _chase and boss.notch > 0:             # (nothing dodged since it last fell: it stays up)
			boss.clean = not hit
			_over_t = OVERREACH
	else:
		_t = gap


## The quicksand has you: it comes for you there and then.
func _on_caught() -> void:
	if not _done:
		_t = CAUGHT_BITE
		_caught = true
		_swelling = false
		_shaken = false


func _close_pits() -> void:
	for q in _pits:
		if is_instance_valid(q):
			q.close()
	_pits.clear()


## True if it hit you.
func _strike() -> bool:
	var p := enemy.player
	var dist := enemy.distance_to_player()
	p.add_shake(0.3 if dist < 6.0 else 0.12)
	var up := enemy.height_gap()
	if up <= -1.8 or up >= OVER:
		return false
	var from := p.melee.move_origin - enemy.global_position
	var was_in := Vector2(from.x, from.z).length() <= radius
	if not _caught and (dist <= radius or was_in) and p.melee.try_dodge(dodged_by):
		return false
	if dist > radius:
		return false
	var before := p.health_component.health
	if _caught:
		Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 5.0, [])
	else:
		enemy.hit_player(damage_mult, 5.0)
	if p.health_component.health < before:
		p.velocity.y = maxf(p.velocity.y, launch_vy)
		return true
	return false


func physics_process(_delta: float):
	enemy.stop()


func exit():
	super.exit()
	_over()
	if enemy._shadow:
		enemy._shadow.visible = true
	if is_instance_valid(_trail):
		_trail.release()
	_trail = null
	_close_pits()
	_chase = false
	_is_under = false
