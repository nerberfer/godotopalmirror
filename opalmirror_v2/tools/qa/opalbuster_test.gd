extends SceneTree
## Opalbuster attacks (Dec 20 2026): the Rampage (AbRampage), the Wrecker charge (AbCharge) and the pillars its
## thrown crystals grow (CrystalPillar).
## Usage: godot --headless --path . -s tools/qa/opalbuster_test.gd
##   setup:     the Rampage is committed (WIND_STD), the Wrecker committed, a breaker, WIND_HEAVY; poise 4
##   stand:     standing in front, the slam, the low sweep and the haymaker all hit
##   dodge all: dash out of the slam's strip, jump the low sweep, slide under the haymaker: no damage, ONE counter
##              that waits through the whole sequence (keep_counter), two chained links, and all three moves
##              noted for Full Circle (they reach the string when the counter fires)
##   wrong:     a jump over the slam or a dash through the low sweep's middle doesn't help
##   reel:      after the haymaker it is dazed, not Exposed (longer while held), then the attack ends
##   stays on you: running or dashing straight back, all three blows still land; sidestep, jump and slide, moving for real,
##              take no damage
##   alone:     while it does it no other enemy starts an attack, and it waits for one under way
##   wrecker:   standing in its lane you're hit and your string ends; a late dash out of the lane is a counter;
##              a pillar in its path shatters and leaves it stunned and Exposed; its crystals burn red during
##              the wind-up (nothing on the floor)
##   way round: on a navmesh, with a wall between you, it runs round the wall and reaches you instead of crashing
##   pillar:    a thrown crystal that lands grows a pillar (solid, layer 1); at most two per Opalbuster
##   dies glowing: killed in its combo while Exposed and elite, its club glow holds nothing that was freed
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _r = null
var _c = null
var _results: Array = []


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


var _lane_dir := Vector3.ZERO     # the Wrecker cases: a way out from the player clear of walls for 11 m


func _fwd() -> Vector3:
	if _lane_dir != Vector3.ZERO:
		return _lane_dir
	var f := -(_p.get_node("Head") as Node3D).global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func _side() -> Vector3:
	return _fwd().cross(Vector3.UP).normalized()


func _place(dist: float) -> void:
	_e.global_position = _p.global_position + _fwd() * dist + Vector3.DOWN * 1.0
	_e.velocity = Vector3.ZERO


func _state() -> String:
	return String(_e.state_machine.current_state.name) if _e.state_machine.current_state else ""


func _reset() -> void:
	_m.cancel()
	_m._disarm()
	_m._last_move = ""
	_m._counter_kind = ""
	_m._counter_pending = false
	_p._set_low(false)
	_p.health_component.clear_invuln()
	_p.velocity = Vector3.ZERO
	_e._hold_t = 0.0
	_e._hold_cd = 0.0
	_e.close_weak()


func _move(kind: String) -> void:
	if kind == "dash":
		_p._dash_ago = 0.05
		_p.health_component.grant_dash_invuln(0.15)
	if kind == "slide":
		_p._set_low(true)
	_m.movement(kind)


## Step the Rampage until `t` s into it (or it ends); the counter's timer runs as it would in play.
func _run(t: float) -> void:
	for i in 900:
		if _state() != "Rampage" or _r._t >= t:
			return
		_r.process(0.02)
		if _m.armed:
			_m._armed_t += 0.02


func _start(dist: float) -> float:
	_reset()
	_place(dist)
	_e.state_machine.transition_to("Rampage")
	return _p.health_component.health


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.player_class = "guardian"
		_game.start_sandbox()
	if _f == 50:
		_main()
	return false


## A bare floor far below the level, so runs and throws don't meet the sandbox's walls (the layout is random).
func _arena() -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	cs.shape = box
	b.add_child(cs)
	_e.get_parent().add_child(b)
	b.global_position = Vector3(0.0, -100.5, 0.0)
	_p.global_position = Vector3(0.0, -99.0, 0.0)
	_p.velocity = Vector3.ZERO


## (loaded, not named: a test script compiles before the autoloads the pillar's script uses)
func _pillar_script() -> GDScript:
	return load("res://scripts/Enemies/crystal_pillar.gd")


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _main() -> void:
	_p = get_first_node_in_group("Player")
	_m = _p.melee
	_game.god = false
	_p.health_component.MaxHealth = 1.0e6
	_p.health_component.health = 1.0e6
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()
	get_first_node_in_group("Dungeon").sandbox_spawn("opalbuster", [])
	await _frames(6)
	_e = get_first_node_in_group("Enemy")
	_p.set_physics_process(false)
	_arena()
	_e.health_component.MaxHealth = 1.0e4
	_e.health_component.heal(1.0e4)
	var sm = _e.state_machine
	_r = sm.get_node("Rampage")
	_c = sm.get_node("Charge")
	_check("setup", _r.committed and is_equal_approx(_r.windup, 1.2) and _c.committed and _c.breaker
			and is_equal_approx(_c.windup, 1.75) and is_equal_approx(_e.poise, 4.0) and _e.model != null,
			"rampage %.1f charge %.1f breaker %s poise %.1f" % [_r.windup, _c.windup, _c.breaker, _e.poise])
	_rampage()
	_e.state_machine.transition_to("EnemyChase")
	await _stays_on_you()
	await _alone()
	await _wrecker()
	await _pillars()
	await _way_round()
	await _dies_glowing()
	_done()


## Killed in its combo, wearing the Exposed look and an elite's when its club glow was made (Drayton, Dec 24 2026: a crash:
## the glow lit the looks' copies of its clubs too, and those are freed when it dies).
func _dies_glowing() -> void:
	_quiet()
	var o = load("res://scenes/enemies/opalbuster.tscn").instantiate()
	_e.get_parent().add_child(o)
	o.global_position = _p.global_position - _fwd() * 5.0 + Vector3.DOWN * 1.0
	o.make_elite(["swift"])
	await _frames(3)
	o.expose_weak(5.0)
	await _frames(10)
	var worn: int = o.looks.find_all().size()
	o.state_machine.transition_to("Rampage")
	await _frames(30)
	var glow = o.state_machine.get_node("Rampage").glow
	o.health_component.damage(Attack.new(99999.0, _p, 0.0))
	await _frames(20)
	var gone := 0
	for s in glow._side:
		for m in glow._side[s].meshes:
			gone += int(not is_instance_valid(m))
	_check("killed in its combo with looks on, its club glow holds nothing freed", worn > 0 and o.is_dead and gone == 0, "looks %d dead %s freed %d" % [worn, o.is_dead, gone])


func _rampage() -> void:
	# committed: a hold doesn't cut it
	_start(2.0)
	var t_slam: float = _r._t_slam                     # (the timeline is laid out as it starts)
	var t_low: float = _r._t_low
	var t_high: float = _r._t_high
	var sweep: float = _r.SWEEP
	_run(0.4)
	var held: bool = _e.beat_hold(1.0, 1.0)
	_check("a hold doesn't cut the committed Rampage", held and _state() == "Rampage", "held %s state %s" % [held, _state()])
	# standing: all three land
	var hp0 := _start(2.0)
	var hits := []
	for at in [t_slam + 0.02, t_low + sweep, t_high + sweep]:
		var before: float = _p.health_component.health
		_run(at)
		hits.append(_p.health_component.health < before)
		_p.health_component.clear_invuln()
	_check("standing: the slam, the low sweep and the haymaker all hit", hits == [true, true, true], str(hits))
	_e.state_machine.transition_to("EnemyChase")
	# dodge all three
	hp0 = _start(2.0)
	var si: float = 0.0
	_run(t_slam - 0.2)
	si = _e.strike_in
	_move("dash")
	_p.global_position += _side() * 2.2                  # sideways out of the strip
	_run(t_slam + 0.05)
	var c1: bool = _m.armed and _m._counter_pending and _m._counter_kind == "dash"
	_p.global_position -= _side() * 2.2
	_m._last_move = ""
	_run(t_low + sweep * 0.5 - 0.15)
	_move("jump")
	_p.global_position.y += 0.8
	_run(t_low + sweep)
	_p.global_position.y -= 0.8
	var c2: bool = _m.armed and _m._counter_kind == "jump"
	_run(t_high + sweep * 0.5 - 0.15)
	var still: bool = _m.armed and _m._counter_pending        # ~1.6 s after the first dodge: kept for the rest
	_move("slide")
	_run(t_high + sweep)
	_p._set_low(false)
	var c3: bool = _m.armed and _m._counter_kind == "slide"
	_check("strike_in counts to the slam", absf(si - 0.2) < 0.05, "%.2f s" % si)
	_check("dodge all three: no damage", _p.health_component.health == hp0, "damage %.1f" % (hp0 - _p.health_component.health))
	_check("dodge all three: one counter, kept through the sequence", c1 and c2 and c3 and still and _m._chain_dodges == 2,
			"dash %s jump %s slide %s kept %s chained %d" % [c1, c2, c3, still, _m._chain_dodges])
	_check("dodge all three: every move counts toward Full Circle", _m._dodge_moves.has("dash") and _m._dodge_moves.has("jump")
			and _m._dodge_moves.has("slide"), str(_m._dodge_moves.keys()))
	# the reel: Exposed, held longer, then over
	_run(_r._t_end + 0.05)
	_check("then it reels, not Exposed", _state() == "Rampage" and _r._phase == _r.Phase.REEL and not _e.exposed(),
			"state %s phase %d exposed %s" % [_state(), _r._phase, _e.exposed()])
	var reel_at: float = _r._t
	_e._hold_t = 1.0
	_run(reel_at + _r.REEL + 0.1)
	_check("a hold keeps it reeling", _state() == "Rampage" and _r._phase == _r.Phase.REEL, "state %s" % _state())
	_e._hold_t = 0.0
	_run(reel_at + 10.0)
	_check("it gathers itself and the attack ends", _state() != "Rampage", "state %s" % _state())
	# the wrong moves: jumping the slam, dashing straight back through the low sweep's middle
	hp0 = _start(2.0)
	_run(t_slam - 0.15)
	_move("jump")
	_p.global_position.y += 0.8
	_run(t_slam + 0.05)
	_p.global_position.y -= 0.8
	var slam_hit: bool = _p.health_component.health < hp0
	_p.health_component.clear_invuln()
	var hp1: float = _p.health_component.health
	_m._last_move = ""
	_run(t_low + sweep * 0.5 - 0.1)
	_move("dash")
	_p.global_position -= _fwd() * 0.6                   # a dash that stays in its reach
	_run(t_low + sweep)
	_p.global_position += _fwd() * 0.6
	_check("jumping the slam or dashing inside the sweep doesn't help", slam_hit and _p.health_component.health < hp1,
			"slam hit %s sweep damage %.1f" % [slam_hit, hp1 - _p.health_component.health])
	_e.state_machine.transition_to("EnemyChase")


## The combo with both of you really moving. "back": you run straight away from it. "dash": and dash away as each blow comes.
## "side": you run round it. "right": a sidestep, a jump and a slide, each on time. Returns the blows that hit you.
func _live(kind: String) -> int:
	_quiet()
	_reset()
	_p.global_position = Vector3(0.0, -99.0, 0.0)
	_place(3.0)
	await _frames(2)
	_e.state_machine.transition_to("Rampage")
	var hits := 0
	var hp: float = _p.health_component.health
	var moved := -1
	var move_t := 0.0
	var way := Vector3.ZERO
	var far := 0.0
	for i in 400:
		await physics_frame
		if _state() != "Rampage" or _r._phase == _r.Phase.REEL:
			break
		var dt := 1.0 / 60.0
		var away: Vector3 = (_p.global_position - _e.global_position).slide(Vector3.UP).normalized()
		var due := [_r._t_slam, _r._t_low + 0.21, _r._t_high + 0.21]
		for k in 3:
			if moved < k and _r._t >= due[k] - 0.25:
				moved = k
				move_t = 0.0
				way = away.cross(Vector3.UP)
				if kind == "dash":
					way = away
					_move("dash")
				elif kind == "right":
					_m._last_move = ""
					_move(["dash", "jump", "slide"][k])
		move_t += dt
		if kind == "back" or kind == "dash":
			_p.global_position += away * 6.2 * dt
		elif kind == "side":
			_p.global_position += away.cross(Vector3.UP) * 6.2 * dt
		if moved >= 0 and move_t < 0.24 and (kind == "dash" or kind == "right" and moved == 0):
			_p.global_position += way * (3.8 if kind == "dash" else 10.0) * dt
		if kind == "right" and moved == 1:
			_p.global_position.y = -99.0 + maxf(5.0 * move_t - 9.0 * move_t * move_t, 0.0) * 1.6
		if kind == "right" and moved == 2 and move_t > 0.5:
			_p._set_low(false)
		far = maxf(far, _e.distance_to_player())
		if _p.health_component.health < hp:
			hits += 1
			hp = _p.health_component.health
			_p.health_component.clear_invuln()
	_p._set_low(false)
	print("BUSTER   %s: %d hits, %.1f m away at most, counter '%s'" % [kind, hits, far, _m._counter_kind])
	return hits


func _stays_on_you() -> void:
	_check("running straight back, all three blows land", await _live("back") == 3)
	_check("dashing straight back from each, all three land", await _live("dash") == 3)
	_check("running round it doesn't clear the three", await _live("side") >= 2)
	_check("a sidestep, a jump and a slide on time clear all three", await _live("right") == 0)
	_quiet()
	_p.global_position = Vector3(0.0, -99.0, 0.0)
	await _frames(2)


func _alone() -> void:
	_reset()
	_place(3.0)
	var o = load("res://scenes/enemies/opalbuster.tscn").instantiate()
	_e.get_parent().add_child(o)
	o.global_position = _p.global_position - _fwd() * 5.0 + Vector3.DOWN * 1.0
	await _frames(3)
	o.state_machine.transition_to("EnemyChase")
	_e.state_machine.transition_to("Rampage")
	var began := false
	for i in 400:
		await physics_frame
		o.attack_timer = 0.0
		if _state() != "Rampage" or _r._phase == _r.Phase.REEL:
			break
		began = began or String(o.state_machine.current_state.name) not in ["EnemyChase", "EnemyWander"]
	_check("nobody else attacks while it does", not began)
	# the other is throwing: it waits for that, holding the floor, then goes
	_quiet()
	for n in ["Slam", "Charge", "Throw"]:
		_e.state_machine.get_node(n)._cd = 99.0
	_r._cd = 0.0
	_place(3.0)
	o.state_machine.transition_to("Throw")
	_e.state_machine.transition_to("EnemyChase")
	_e.attack_timer = 0.0
	var early := false
	var claimed := false
	var went := false
	for i in 400:
		_place(3.0)                                  # (no navmesh here to follow you on)
		await physics_frame
		var busy: bool = String(o.state_machine.current_state.name) == "Throw"
		claimed = claimed or _e._claim > 0.0
		o.attack_timer = 0.0
		for c in get_nodes_in_group("CrystalPillar"):
			c.queue_free()                           # (one grown between them would hide you)
		if _state() == "Rampage":
			early = busy and not went
			went = true
			break
	_check("it waits for another's attack to end, then goes", claimed and went and not early, "claimed %s went %s early %s" % [claimed, went, early])
	o.remove_from_group("Enemy")
	o.queue_free()
	for n in ["Slam", "Charge", "Throw"]:
		_e.state_machine.get_node(n)._cd = 0.0
	_quiet()
	for n in get_nodes_in_group("CrystalPillar"):
		n.queue_free()
	_p.global_position = Vector3(0.0, -99.0, 0.0)
	await _frames(2)


## Between cases it stands idle (no attacks of its own) and no stray shot is left flying.
func _quiet() -> void:
	_e.state_machine.transition_to("EnemyChase")
	_e.attack_timer = 99.0
	for n in get_nodes_in_group("EnemyShot"):
		n.queue_free()


func _charge_from(dist: float) -> float:
	_quiet()
	_reset()
	_m.streak = 5
	_c._cd = 0.0
	_place(dist)
	_e.attack_timer = 0.0
	_e.state_machine.transition_to("Charge")
	return _p.health_component.health


func _find_lane() -> void:
	var space: PhysicsDirectSpaceState3D = _p.get_world_3d().direct_space_state
	for i in 24:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0)
		var ok := true
		var side := d.cross(Vector3.UP)
		for h in [-0.85, -0.6, 0.4]:
			for w in [-0.6, 0.0, 0.6]:
				var from: Vector3 = _p.global_position + Vector3.UP * h + side * w
				var q := PhysicsRayQueryParameters3D.create(from, from + d * 11.0, 1)
				if not space.intersect_ray(q).is_empty():
					ok = false
		if ok:
			_lane_dir = d
			return


func _wrecker() -> void:
	_find_lane()
	_check("found a clear runway", _lane_dir != Vector3.ZERO)
	_m.cancel()
	# standing in the lane: hit, the string ends
	var hp0 := _charge_from(7.0)
	await _frames(60)
	var tint: float = _e.model.glow_tint.a
	await _frames(40)
	for i in 120:
		await physics_frame
		if _p.health_component.health < hp0 or _state() != "Charge":
			break
	_check("Wrecker: its crystals burn red", tint > 0.3, "tint %.2f" % tint)
	_check("Wrecker: standing in its lane, you're hit and the string ends", _p.health_component.health < hp0 and _m.streak == 0,
			"damage %.1f streak %d" % [hp0 - _p.health_component.health, _m.streak])
	_quiet()
	await _frames(150)
	# a late dash out of the lane: a counter
	_e.state_machine.transition_to("EnemyChase")
	hp0 = _charge_from(8.0)
	var dodged := false
	for i in 300:
		await physics_frame
		if _c._phase == _c.Phase.RUN and _c._t < _c.RUN_MAX - 0.05 and _e.strike_in < 0.25:
			_move("dash")
			_p.global_position += _side() * 2.4
			dodged = true
			break
	for i in 60:
		await physics_frame
	_check("Wrecker: a late dash out of its lane is a counter", dodged and _p.health_component.health == hp0 and _m._counter_kind == "dash",
			"dashed %s damage %.1f counter '%s'" % [dodged, hp0 - _p.health_component.health, _m._counter_kind])
	_p.global_position -= _side() * 2.4
	_quiet()
	await _frames(150)
	# a pillar in its path: it shatters, the Opalbuster is stunned and Exposed
	_e.state_machine.transition_to("EnemyChase")
	hp0 = _charge_from(8.0)
	var pil = _pillar_script().plant(_e.get_parent(), _p.global_position + _fwd() * 3.0 + Vector3.DOWN * 1.0, null)
	var stunned := false
	for i in 300:
		await physics_frame
		if _state() == "Charge" and _c._phase == _c.Phase.STUNNED:
			stunned = true
			break
	await _frames(2)
	_check("Wrecker: runs into a pillar, which shatters; stunned and Exposed", stunned and not is_instance_valid(pil) and _e.exposed()
			and _p.health_component.health == hp0, "stunned %s pillar gone %s exposed %s damage %.1f" % [stunned,
			not is_instance_valid(pil), _e.exposed(), hp0 - _p.health_component.health])
	_quiet()
	await _frames(300)


## A navmesh over a patch of the arena with a wall in it, like the real floors have.
func _way_round() -> void:
	_quiet()
	_reset()
	for n in get_nodes_in_group("CrystalPillar"):
		n.queue_free()
	_lane_dir = Vector3.FORWARD
	var region := NavigationRegion3D.new()
	_e.get_parent().add_child(region)
	var centre: Vector3 = _p.global_position + _fwd() * 4.0 + Vector3.DOWN * 1.0
	for spec in [[Vector3(30.0, 1.0, 30.0), centre + Vector3.DOWN * 0.5], [Vector3(4.0, 3.0, 0.6), centre + Vector3.UP * 1.5]]:
		var b := StaticBody3D.new()
		b.collision_layer = 1
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec[0]
		cs.shape = box
		b.add_child(cs)
		region.add_child(b)
		b.global_position = spec[1]
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.25
	nm.filter_baking_aabb = AABB(centre - Vector3(16.0, 3.0, 16.0), Vector3(32.0, 8.0, 32.0))
	region.navigation_mesh = nm
	region.bake_navigation_mesh(false)
	await _frames(10)
	var hp0 := _charge_from(8.0)
	var crashed := false
	for i in 300:
		await physics_frame
		if _state() != "Charge" or _p.health_component.health < hp0:
			break
		if _c._phase == _c.Phase.STUNNED:
			crashed = true
			break
	_check("Wrecker: round a wall to reach you on the navmesh (no crash)", not crashed and _p.health_component.health < hp0,
			"crashed %s damage %.1f" % [crashed, hp0 - _p.health_component.health])
	_quiet()
	region.queue_free()


func _pillars() -> void:
	_quiet()
	_reset()
	for n in get_nodes_in_group("CrystalPillar"):
		n.queue_free()
	await _frames(2)
	_place(7.0)
	var th = _e.state_machine.get_node("Throw")
	th._cd = 0.0
	_e.state_machine.transition_to("Throw")
	await _frames(int(th.windup * 60.0) + 4)
	_p.global_position += _side() * 3.0                  # step out of its way: it lands on the floor
	var grew := false
	for i in 180:
		await physics_frame
		if get_nodes_in_group("CrystalPillar").size() > 0:
			grew = true
			break
	var pil = get_nodes_in_group("CrystalPillar")[0] if grew else null
	_check("a thrown crystal that lands grows a pillar", grew and pil.collision_layer == 1, "grew %s state %s shots %d" % [grew, _state(), get_nodes_in_group("EnemyShot").size()])
	_p.global_position -= _side() * 3.0
	var room: Node = _e.get_parent()
	for i in 3:
		_pillar_script().plant(room, _p.global_position + _fwd() * (4.0 + i) + _side() * 3.0 + Vector3.DOWN, _e)
	await _frames(2)
	var mine := 0
	for n in get_nodes_in_group("CrystalPillar"):
		if n.maker == _e and not n._gone:
			mine += 1
	_check("at most two pillars each", mine == 2, "%d" % mine)


func _done() -> void:
	var failed := false
	for r in _results:
		print("BUSTER ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
