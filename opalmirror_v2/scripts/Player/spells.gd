extends RefCounted
class_name Spells
## Arcanist spells (one per scroll). Damage is a multiple of your weapon damage,
## scaled by staff power and scroll rarity. Charges / recharge live on the Player.
##
## Balance: one charge every ~2.5 s at ~1.1x weapon damage is about a quarter of
## melee DPS sustained; a full bar (2-4 charges) is a burst, not a replacement.

const BOLT_SPEED := 26.0
const SHARD_SPEED := 30.0
const SPARK_RANGE := 18.0
const SPARK_JUMP := 6.0
const STONE_RANGE := 16.0
const STONE_RADIUS := 2.6
const BLINK_DIST := 7.0       # Blink goes where you aim, up to this far
const BLINK_UP := 1.5          # ...but never more than this much higher (no blinking up walls to ledges)
const BOLT_JUMP_V := 5.2       # Arcane Bolt fired steeply down in mid-air pops you up (about one jump)
const BOLT_JUMP_DOT := 0.6     # how steeply down you have to aim
const WARD_TIME := 5.0


## Where Blink puts you: where you're aiming (the first thing your aim hits, or BLINK_DIST
## out), but no more than BLINK_UP above where you are. Standing on what you aimed at if it's
## a floor; just off it if it's a wall. Vault grates (layer 64) don't stop it. INF = nowhere fits.
static func blink_target(p: Player, eye: Vector3, dir: Vector3) -> Vector3:
	var space := p.get_world_3d().direct_space_state
	var feet_off := 1.0                                   # Player.FEET: body centre -> feet
	var end := eye + dir * BLINK_DIST
	var q := PhysicsRayQueryParameters3D.create(eye, end, 1)
	q.exclude = [p.get_rid()]
	var r := space.intersect_ray(q)
	var to: Vector3
	if r.is_empty():
		to = end - Vector3.UP * (eye.y - p.global_position.y)   # open air: aiming level keeps you level
	else:
		var hit: Vector3 = r.position
		var n: Vector3 = r.normal
		if n.y > 0.6:
			to = hit + Vector3.UP * (feet_off + 0.05)     # a floor / ledge top: stand on it
		else:
			to = hit + n * 0.6 - Vector3.UP * (eye.y - p.global_position.y)   # a wall: just off it, eyes where you aimed
	# no more than BLINK_UP higher (measured at the body's centre)
	var cap := p.global_position.y + BLINK_UP
	to.y = minf(to.y, cap)      # still over to where you aimed, just not up to it
	# don't end up inside anything: try nudging up a little, then back toward where you are
	var shape := CapsuleShape3D.new()
	shape.radius = 0.5
	shape.height = 2.3
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = shape
	sq.collision_mask = 1
	sq.exclude = [p.get_rid()]
	var back := (p.global_position - to)
	for k in 12:
		var cand := to + Vector3.UP * (0.25 * (k % 3)) + back * (0.12 * (k / 3))
		sq.transform = Transform3D(Basis.IDENTITY, cand + Vector3.UP * 0.15)
		if space.intersect_shape(sq, 1).is_empty():
			return cand
	return Vector3.INF


## Cast `kind` from the player. Returns false if it fizzled (nothing to hit).
## `again`: Twin Cast's second shot, on the same string and multiplier as the first (what cast left in p.melee.last_cast).
static func cast(p: Player, kind: String, mult: float, again: bool = false) -> bool:
	var st: Dictionary = Game.stats
	var power: float = float(st.spell_power) * mult
	var base: float = float(st.spell_base) * power   # the staff's own damage, never the weapon's (ItemDB.STATUS_BASE)
	var eye: Vector3 = p.camera.global_position
	var dir: Vector3 = -p.camera.global_transform.basis.z
	var col: Color = ItemDB.spell_info(kind).color
	var crit := false                       # spells don't crit (an Amethyst in the staff exposes instead)
	var cm: float = float(st.crit_mult) if crit else 1.0
	var first: Enemy = null
	if kind == "spark":
		first = _aim_enemy(p, eye, dir, SPARK_RANGE, 7.0)
		if first == null:
			return false
	var blink_to := Vector3.INF
	if kind == "blink":
		blink_to = blink_target(p, eye, dir)
		if blink_to == Vector3.INF:
			return false
	var combo: Dictionary = p.melee.last_cast if again else p.melee.spell_cast(kind)
	p.melee.last_cast = combo
	var string_id: int = combo.string
	var beat: float = combo.mult
	match kind:
		"arcane":
			var ab := PlayerBolt.fire(p.get_parent(), eye + dir * 0.6, dir * SHARD_SPEED, base * 0.7 * cm, kind, col, 0.14)
			ab.crit = crit
			ab.spell_string = string_id
			ab.beat = beat
			ab.caster = p
			# bolt jump: aimed steeply down in mid-air, the recoil pops you up
			if not p.is_on_floor() and -dir.y > BOLT_JUMP_DOT:
				p.velocity.y = maxf(p.velocity.y, BOLT_JUMP_V)
				var push := Vector3(-dir.x, 0, -dir.z) * 2.0
				p.velocity.x += push.x
				p.velocity.z += push.z
				FX.burst(p.get_parent(), p.global_position + Vector3.DOWN * 0.8, col, 12, 2.5)
		"firebolt":
			var b := PlayerBolt.fire(p.get_parent(), eye + dir * 0.6, dir * BOLT_SPEED, base * 1.0 * cm, kind, col, 0.2)
			b.splash = 1.8
			b.crit = crit
			b.spell_string = string_id
			b.beat = beat
			b.caster = p
		"frost":
			for a in [-7.0, 0.0, 7.0]:
				var d := dir.rotated(Vector3.UP, deg_to_rad(a))
				var b := PlayerBolt.fire(p.get_parent(), eye + d * 0.6, d * SHARD_SPEED, base * 0.4 * cm, kind, col, 0.13)
				b.crit = crit
				b.spell_string = string_id
				b.beat = beat
				b.caster = p
		"spark":
			var hit: Array = [first]
			var from := eye + dir * 0.5 + Vector3.DOWN * 0.3
			var dmg := base * 0.7 * cm
			var cur: Enemy = first
			for k in 4:
				_beam(p.get_parent(), from, cur.center(), col)
				_hurt(p, cur, dmg, crit, kind, string_id, beat)
				from = cur.center()
				dmg *= 0.8
				var nxt: Enemy = null
				var best := SPARK_JUMP
				for node in p.get_tree().get_nodes_in_group("Enemy"):
					var e := node as Enemy
					if e == null or e.is_dead or hit.has(e):
						continue
					var dd: float = e.center().distance_to(from)
					if dd < best:
						best = dd
						nxt = e
				if nxt == null:
					break
				hit.append(nxt)
				cur = nxt
		"stone":
			var space := p.get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * STONE_RANGE, 1)
			q.exclude = [p.get_rid()]
			var r := space.intersect_ray(q)
			var at: Vector3 = (r.position as Vector3) if not r.is_empty() else eye + dir * STONE_RANGE
			var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 12.0, 1)
			var g := space.intersect_ray(down)
			if not g.is_empty():
				at = g.position
			FX.dust_ring(p.get_parent(), at + Vector3.UP * 0.05, STONE_RADIUS * 0.6)
			var dmg := base * 1.4 * cm
			p.get_tree().create_timer(0.35).timeout.connect(func():
				if not is_instance_valid(p):
					return
				FX.debris(p.get_parent(), at + Vector3.UP * 0.3, col, 22, 5.0)
				FX.dust_ring(p.get_parent(), at + Vector3.UP * 0.05, STONE_RADIUS)
				smash_near(p.get_tree(), at, STONE_RADIUS)
				for node in p.get_tree().get_nodes_in_group("Enemy"):
					var e := node as Enemy
					if e and not e.is_dead and Vector2(e.global_position.x - at.x, e.global_position.z - at.z).length() < STONE_RADIUS + e.body_radius:
						_hurt(p, e, dmg, crit, kind, string_id, beat)
						e.stagger(1.0)
			)
		"blink":
			var start := p.global_position
			FX.burst(p.get_parent(), start, col, 14, 3.0)
			p.global_position = blink_to
			p.health_component.grant_invuln(0.25)
			FX.burst(p.get_parent(), blink_to, col, 14, 3.0)
			if Game.perk("blink_edge"):
				p.skill_fx.blink_cut(start, blink_to, base * 0.7, string_id, beat)
		"ward":
			p.ward_hp = float(st.max_health) * 0.3 * power
			p.ward_max = p.ward_hp
			p.ward_t = WARD_TIME
			FX.burst(p.get_parent(), p.global_position + Vector3.UP, col, 30, 4.0, 0.2, 0.0, 0.6)
			_ward_shell(p, col)
			p.get_tree().call_group("HUD", "ward_flash", "cast")
			DamageNumber.spawn(p.get_parent(), p.global_position + p.fwd_point(2.0) + Vector3.UP * 0.8, "WARD", col)
	return true


## Arcane Weave: a free Arcane Bolt where you're looking, at `share` of its power, on the string's multiplier.
static func weave(p: Player, share: float, string_id: int, beat: float, at: Vector3 = Vector3.ZERO) -> void:
	var dir: Vector3 = -p.camera.global_transform.basis.z if at == Vector3.ZERO else at
	var dmg: float = float(Game.stats.spell_base) * float(Game.stats.spell_power) * 0.7 * share
	var b := PlayerBolt.fire(p.get_parent(), p.camera.global_position + dir * 0.6, dir * SHARD_SPEED, dmg, "arcane",
			ItemDB.spell_info("arcane").color, 0.12)
	b.spell_string = string_id
	b.beat = beat
	b.caster = p


## A bolt landed. Splash for Firebolt; on-hit effects for everything.
static func bolt_hit(b: PlayerBolt, target: Enemy) -> void:
	var p := b.caster
	FX.burst(b.get_parent(), b.global_position, b.color, 10 if b.splash <= 0.0 else 18, 3.0)
	if not is_instance_valid(p):
		return
	if target != null and not target.is_dead:
		_hurt(p, target, b.damage, b.crit, b.kind, b.spell_string, b.beat)
		if target.is_dead and b.kind == "arcane" and Game.perk("echo_bolt"):
			# (deferred: not from inside the physics callback, and the bolt is gone by then)
			p.skill_fx.echo_bolt.call_deferred({"velocity": b.velocity, "damage": b.damage, "kind": b.kind, "color": b.color,
					"string": b.spell_string, "beat": b.beat}, target.center())
	smash_near(b.get_tree(), b.global_position, b.splash)
	if b.splash > 0.0:
		for node in b.get_tree().get_nodes_in_group("Enemy"):
			var e := node as Enemy
			if e and e != target and not e.is_dead and e.center().distance_to(b.global_position) < b.splash + e.body_radius:
				_hurt(p, e, b.damage * 0.5, b.crit, b.kind, b.spell_string, b.beat)


## Damage + the scroll's own effect + the staff gem's.
## Spells break barrels, crates and urns they hit or land near (KAN-11). Duck-typed like the
## player's slide smash, to avoid a preload loop through the Prop class.
static func smash_along(tree: SceneTree, a: Vector3, b: Vector3, radius: float) -> void:
	var a2 := Vector2(a.x, a.z)
	var ab := Vector2(b.x, b.z) - a2
	var len2 := maxf(ab.length_squared(), 0.0001)
	for node in tree.get_nodes_in_group("Strikeable"):
		if not node.has_method("smash_radius"):
			continue
		var n3 := node as Node3D
		var p2 := Vector2(n3.global_position.x, n3.global_position.z)
		var t := clampf((p2 - a2).dot(ab) / len2, 0.0, 1.0)
		var y := lerpf(a.y, b.y, t)
		# props stand on the floor and are about 1-1.5 m tall: the bolt must pass at that height
		if y < n3.global_position.y - 0.2 or y > n3.global_position.y + 1.6:
			continue
		if p2.distance_to(a2 + ab * t) <= float(node.call("smash_radius")) + radius:
			node.call("struck")


static func smash_near(tree: SceneTree, at: Vector3, radius: float) -> void:
	for node in tree.get_nodes_in_group("Strikeable"):
		if not node.has_method("smash_radius"):
			continue
		var n3 := node as Node3D
		var flat := Vector2(n3.global_position.x - at.x, n3.global_position.z - at.z).length()
		if flat <= float(node.call("smash_radius")) + radius + 0.35 and absf(n3.global_position.y - at.y) < 2.0:
			node.call("struck")


static func _hurt(p: Player, e: Enemy, dmg: float, crit: bool, kind: String, string_id: int, beat: float) -> void:
	var st: Dictionary = Game.stats
	var mult := (beat if p.alive else 1.0) * p.skill_fx.hit_mult(e)
	var atk := Attack.new(dmg * mult, p, 3.0)
	atk.beat = mult
	atk.crit = crit
	e.set_meta("spell_hit", true)
	var hp_before := e.health_component.health
	e.hit_with.emit(p.melee.spell_move)
	e.take_hit(atk)
	p.skill_fx.overkill(e, atk.damage - hp_before)
	p.melee.spell_landed(string_id, hp_before - e.health_component.health)
	p.skill_fx.on_hit(e, dmg * mult)
	match kind:
		"firebolt": e.apply_burn(dmg * 0.3, 3.0)
		"frost": e.apply_chill(0.4, 2.0)
	for g: String in st.mgems:
		match g:
			"ruby": e.apply_burn(dmg * 0.4, 3.0)
			"sapphire": e.apply_chill(0.4, 2.5)
			"topaz": e.apply_charge()
			"malachite": e.apply_poison(2, ItemDB.STATUS_BASE.poison * float(st.ogem_power))
			"emerald": e.apply_siphon(ItemDB.STATUS_BASE.siphon * float(st.ogem_power))
			"amethyst": e.expose(ItemDB.STAFF_EXPOSE)
	if is_instance_valid(e):
		e.remove_meta("spell_hit")


## Enemy closest to the crosshair inside a cone, with line of sight.
static func _aim_enemy(p: Player, eye: Vector3, dir: Vector3, rng: float, cone: float) -> Enemy:
	var space := p.get_world_3d().direct_space_state
	var best: Enemy = null
	var best_a := cone
	for node in p.get_tree().get_nodes_in_group("Enemy"):
		var e := node as Enemy
		if e == null or e.is_dead:
			continue
		var to: Vector3 = e.center() - eye
		if to.length() > rng:
			continue
		var a: float = rad_to_deg(dir.angle_to(to))
		if a > best_a:
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, e.center(), 1)
		q.exclude = [p.get_rid()]
		if not space.intersect_ray(q).is_empty():
			continue
		best_a = a
		best = e
	return best


## A short-lived glowing line (lightning).
## A golden shell that blooms out from the player (seen from inside as a wave rushing outward).
static func _ward_shell(p: Player, col: Color) -> void:
	var m := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 24
	sph.rings = 12
	m.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(col.r, col.g, col.b, 0.55)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(m)
	m.position = Vector3.UP * 1.0
	m.scale = Vector3.ONE * 0.4
	var tw := m.create_tween().set_parallel(true)
	tw.tween_property(m, "scale", Vector3.ONE * 5.0, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.55)
	tw.chain().tween_callback(m.queue_free)


static func _beam(parent: Node, a: Vector3, b: Vector3, col: Color, thick: float = 1.0, plain: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06 * thick, 0.06 * thick, 1.0)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col if plain else col.lightened(0.5)          # `plain`: the colour itself, see-through if it is
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if plain and col.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var d := b - a
	mi.global_position = a + d * 0.5
	if d.length() > 0.05:
		mi.look_at(b, Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT)
	mi.scale = Vector3(1, 1, d.length())
	mi.get_tree().create_timer(0.14).timeout.connect(mi.queue_free)
