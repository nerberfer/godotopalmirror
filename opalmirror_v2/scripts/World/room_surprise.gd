class_name RoomSurprise
extends Node3D
## A room that isn't as empty as it looks (Drayton, Dec 23 2026; notes/world-movement.md, "Quiet rooms"). Dungeon makes one for:
##   buried  enemies under the floor that burst out round you once you are partway into the room
##   wave    the same, but once the others in the room (`others`) are down to half their health
##   dozing  a Sentry standing there like a dead ruin, its eyes shut, that wakes as you come near or strike it
##   chest   a chest that springs enemies on you once you have taken something from it
## Buried enemies don't exist until they burst out (nothing can hit, lock on to or map them), but the floor bar counts
## them from the start (Dungeon.hidden). A chest's aren't counted until it is opened: you may leave it shut.

const WARN := 1.2                # s of hissing sand before they burst out (the sound's own burst is there)
const IN := 4.5                  # m past every doorway that counts as partway in
const NEAR := 7.5                # a dozing Sentry wakes this close...
const LINGER := 3.0              # ... or after this long in its room
const RING := Vector2(4.0, 8.5)  # m from you that they come up
const WAVE_AT := 0.5             # share of the others' health left when the second wave comes
const FIRST_ATTACK := 1.3        # s before the first of them may start an attack, and between each
const STAGGER := 0.5
const HEAVE := 0.35              # s a big one takes to come up
const WISP_Y := 1.3              # m up, where a Wisp hovers
const WISP_LIGHT := Color(1.0, 0.6, 0.9)

var dungeon: Node                # Dungeon
var room := -1
var kind := "buried"
var enemies: Array = []          # [[enemy kind, where on the floor, elite traits if any]]
var sleeper: Node3D = null       # dozing: the Sentry
var others: Array = []           # wave: who is fighting already; buried: Sentries dozing over them, which wake with them
var chest: Node3D = null
var dust := Color(0.78, 0.67, 0.5)
var sprung := false
var left := 0                    # chest: how many of them still stand
var _in_t := 0.0


func _physics_process(delta: float) -> void:
	var p = dungeon.player
	if sprung or p == null or not p.alive:
		return
	if kind == "dozing":
		if not is_instance_valid(sleeper) or sleeper.is_dead or not sleeper.asleep:
			sprung = true
			return
		if _inside(p.global_position, 0.0):
			_in_t += delta
		if _in_t > LINGER or (sleeper.distance_to_player() < NEAR and sleeper.can_see_player()):      # (from the hallway too)
			sprung = true
			sleeper.wake()
	elif kind == "buried" and (_inside(p.global_position, 0.0 if dungeon.only_hidden_left() else IN) or _woken()):
		spring()
	elif kind == "wave" and _worn():
		spring()


## You struck a Sentry dozing over them.
func _woken() -> bool:
	return others.any(func(e) -> bool: return not is_instance_valid(e) or e.is_dead or not e.asleep)


## The others have lost half their health between them.
func _worn() -> bool:
	var has := 0.0
	var full := 0.0
	for e in others:
		if is_instance_valid(e) and not e.is_dead:
			has += e.health_component.health / e.health_component.MaxHealth
		full += 1.0
	return has <= full * WAVE_AT


## In the room and at least `gap` m from each of its doorways (less in a small room).
func _inside(at: Vector3, gap: float) -> bool:
	var sp: Dictionary = dungeon.ruin.spaces[room]
	if absf(at.y - float(sp.center.y)) > 8.0 or not Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), sp.poly):
		return false
	gap = minf(gap, float(sp.radius) * 0.5)
	return sp.doors.all(func(d) -> bool: return Vector2(d.pos.x - at.x, d.pos.z - at.z).length() > gap)


## The floor hisses and trembles where each of them lies, then they burst out.
func spring() -> void:
	if sprung:
		return
	sprung = true
	left = enemies.size()
	var p = dungeon.player
	for row: Array in enemies:
		var near := _round_you(p.global_position, maxf(dungeon.SPAWN_ROOM.get(row[0], 0.8), 0.8))
		if near == Vector3.INF and row[1].distance_to(p.global_position) < RING.x:      # (you stand where it lies: tighter will do)
			near = _round_you(p.global_position, 0.8)
		if near != Vector3.INF:
			row[1] = near
	var mid := Vector3.ZERO
	for row: Array in enemies:
		mid += row[1] / enemies.size()
	Sfx.play_at("wisp_glint" if enemies.all(func(r) -> bool: return r[0] == "wisp") else "sand_blast", mid + Vector3.UP * 0.5)
	for k in 5:
		for row: Array in enemies:
			if row[0] == "wisp":                     # it blinks in: light gathers where it will be
				FX.burst(dungeon.entities, row[1] + Vector3.UP * WISP_Y, WISP_LIGHT, 3 + 2 * k, 1.5)
				continue
			FX.puffs(dungeon.entities, row[1] + Vector3.UP * 0.1, dust, 3 + k, 0.8 + 0.3 * k)
			if k > 1:
				FX.debris(dungeon.entities, row[1] + Vector3.UP * 0.1, dust, 3 + k, 1.2 + 0.4 * k)
		await get_tree().create_timer(WARN / 5.0, false, true).timeout
		if not is_inside_tree():
			return
	for e in others:
		if is_instance_valid(e) and not e.is_dead:
			e.wake()
	for i in enemies.size():
		_burst(enemies[i], i)
	if kind == "chest":
		dungeon.hud.show_message("AMBUSH!")


## Open floor of the room RING m from you and in sight of you, on your level or on its main floor; Vector3.INF if there's
## none (they come up where they were laid, then).
func _round_you(you: Vector3, clear: float) -> Vector3:
	var sp: Dictionary = dungeon.ruin.spaces[room]
	var space := get_world_3d().direct_space_state
	for tries in 60:
		var o := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(RING.x, RING.y)
		var level: float = you.y - 1.0 if tries < 30 else float(sp.center.y)
		var at := Vector3(you.x + o.x, level, you.z + o.z)
		if not Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), sp.poly):
			continue
		var g: Vector3 = dungeon._enemy_floor(at, clear)
		if g != Vector3.INF and space.intersect_ray(PhysicsRayQueryParameters3D.create(you, g + Vector3.UP * 1.2, 1)).is_empty():
			dungeon._taken.append(g)
			return g
	return Vector3.INF


func _burst(row: Array, i: int) -> void:
	var what: String = row[0]
	var at: Vector3 = row[1]
	var e = dungeon.ENEMY_SCENES[what].instantiate()
	dungeon.entities.add_child(e)
	e.global_position = at + Vector3.UP * 0.1
	var to: Vector3 = dungeon.player.global_position - at
	e.rotation.y = 0.0 if e.model else atan2(to.x, to.z)
	if kind != "chest":
		dungeon.hidden -= 1
		dungeon._enemies_alive -= 1              # (counted already: register_enemy counts it again)
	else:
		if not dungeon._cleared:
			dungeon._par += dungeon.PAR_PER_ENEMY
		e.killed.connect(_on_killed)
	dungeon.register_enemy(e, true)
	if row.size() > 2:
		e.make_elite(row[2])
	e.attack_timer = FIRST_ATTACK + STAGGER * i
	_alert(e)
	if what == "wisp":
		e.global_position = at + Vector3.UP * WISP_Y
		e.play_anim("blink_in", 1.0, true)
		Sfx.play_at("wisp_blink", e.global_position)
		FX.burst(dungeon.entities, e.global_position, WISP_LIGHT, 14, 3.0)
		return
	if e.flying:
		if e.anims.has("rise"):
			e.play_anim("rise", 1.0, true)
	else:
		e.launch(4.0)
	if e.model and dungeon.SPAWN_ROOM.get(what, 0.0) > 1.2 and what != "burrower":      # a big one heaves up out of the ground, not all at once
		e.model.raise = -e.body_height
		e.model.create_tween().tween_property(e.model, "raise", 0.0, HEAVE).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		FX.debris(dungeon.entities, at + Vector3.UP * 0.2, dust, 30, 6.5)
		if e.distance_to_player() < 10.0:
			dungeon.player.add_shake(0.2)
	FX.debris(dungeon.entities, at + Vector3.UP * 0.2, dust, 26, 4.5)
	FX.puffs(dungeon.entities, at + Vector3.UP * 0.2, dust, 14, 2.4)
	FX.dust_ring(dungeon.entities, at + Vector3.UP * 0.05, 1.3, dust)


## It knows you're there. (Its state machine starts a frame after it does.)
func _alert(e: Node) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(e) and not e.is_dead and e.state_machine.current_state is EnemyWander:
		e.state_machine.transition_to(e.state_machine.current_state.alert_state)


## A chest's ambush pays out once all of it is dead, where you stand.
func _on_killed(_e: Node) -> void:
	left -= 1
	if left > 0 or not is_inside_tree():
		return
	var at: Vector3 = dungeon.player.global_position + Vector3.UP * 0.6
	for scene: PackedScene in [dungeon.COIN_SCENE, dungeon.SHARD_SCENE]:
		for k in 4 + Game.floor_num:
			var n: Node3D = scene.instantiate()
			dungeon.entities.add_child.call_deferred(n)
			n.set_deferred("global_position", at)
	dungeon.hud.show_pickup("Ambush beaten!", Color(1.0, 0.85, 0.4))
