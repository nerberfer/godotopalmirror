extends RefCounted
## What the skill tree's notables and keystones do in a fight (SkillTree's texts say it to the player;
## notes/items.md "Skill tree"). Player.skill_fx holds one; MeleeCombo, Spells, EnemyStatus and Enemy call in here.
## Ones that are a single condition sit where they act instead (grep Game.perk). Skill effects never add a link,
## never hold, never spend poise, and extra hits only count toward the string's score.
## No class_name on purpose (see skill_tree.gd).

const KINDLING := 0.2
const KINDLE_TIME := 3.0
const TOXIC_TEMPO := 0.02
const HEMORRHAGE := 1.1
const CAPACITOR := 0.1
const CAPACITOR_R := 4.0
const HERALD := 0.4
const HERALD_R := 6.0
const PIERCE_R := 3.0
const AFTERIMAGE := 0.4
const AFTERIMAGE_T := 0.3
const SHEAR := 0.5
const SHEAR_R := 2.0
const SKYFALL := 0.6
const SKYFALL_R := 4.0
const SWEEP_DEG := 60.0          # each side of where you look
const TUG_TIME := 0.07           # Undertow: about a metre at Enemy.YANK_SPEED
const ENCORE_R := 4.0
const HEARTH_R := 6.0
const RIME_REACH := 1.4
const RIME_CD := 1.0
const PASS_R := 6.0              # Spreading Flame, Contagion

var p: Player
var riptide := false             # a slide strike landed: the next timed plain step is a dash strike
var _unmasked := 0               # the string whose free exposure is spent (MeleeCombo._string_serial)
var _rime := {}                  # enemy id -> cooldown left
var _was_sliding := false


func _init(owner: Player) -> void:
	p = owner


# ---------------- every frame ----------------

func tick(delta: float) -> void:
	var sliding: bool = p._sliding
	if sliding and not _was_sliding and Game.perk("ash_walker"):
		p.legend.start_trail("fire", 4.0, 2.0, 2.0, float(Game.stats.tree_power), true)
	_was_sliding = sliding
	for k in _rime.keys():
		_rime[k] = float(_rime[k]) - delta
		if _rime[k] <= 0.0:
			_rime.erase(k)
	if p._dash_t > 0.0 and Game.perk("rime_step"):
		for e: Enemy in near(p.global_position, RIME_REACH):
			if e.status.chilled() and not _rime.has(e.get_instance_id()):
				_rime[e.get_instance_id()] = RIME_CD
				e.apply_chill(0.3, 2.0)


## Hearthside: stamina comes back faster near a fire.
func stamina_mult() -> float:
	if Game.perk("hearthside"):
		for e: Enemy in near(p.global_position, HEARTH_R):
			if e.status.burning():
				return 1.2
	return 1.0


## Living enemies within `r` of a point, body to body, except those in `skip`.
func near(at: Vector3, r: float, skip: Array = []) -> Array:
	var out: Array = []
	for n in p.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e != null and not e.is_dead and not e in skip and e.center().distance_to(at) <= r + e.body_radius:
			out.append(e)
	return out


# ---------------- any hit of yours ----------------

## Damage against this enemy for what's on it (weapon hits and spells).
func hit_mult(e: Enemy) -> float:
	var m := 1.0
	if Game.perk("toxic_tempo") and e.status.poisoned():
		m += TOXIC_TEMPO * e.status.poison_stacks
	if Game.perk("hemorrhage") and e.status.siphoned():
		m *= HEMORRHAGE
	return m


## After a weapon hit or spell for `dmg`.
func on_hit(e: Enemy, dmg: float) -> void:
	if dmg <= 0.0 or e.is_dead:
		return
	if Game.perk("capacitor") and e.status.charged():
		e.status.stored += dmg * CAPACITOR
	if Game.perk("kindling") and not e.has_meta("kindled"):
		e.set_meta("kindled", true)
		e.apply_burn(dmg * KINDLING, KINDLE_TIME)


# ---------------- combo steps (MeleeCombo) ----------------

## Damage for this step whoever it hits.
func step_mult(m: MeleeCombo) -> float:
	var k := 1.0
	if m._finisher and m._string_clean and Game.perk("curtain_call"):
		k *= 1.15
	if m._ctx == "dash" and p.dashed_back and Game.perk("backstep"):
		k *= 1.25
	if m._ctx == "grapple" and Game.perk("swing_weight"):
		k *= 1.0 + 0.02 * m.grapple_speed
	return k


## Damage for this step against this enemy.
func target_mult(m: MeleeCombo, e: Enemy) -> float:
	var k := 1.0
	if m._finisher:
		if e.status.burning() and Game.perk("flashpoint"):
			k *= 1.2
		if e.status.frozen() and Game.perk("brittle_bones"):
			k *= 1.3
	if m._step_counter and m._step_counter_kind != "block" and e.status.chilled() and Game.perk("frostbite"):
		k *= 1.1
	if m._step_grade == 2 and e.exposed() and Game.perk("read_the_gap"):
		k *= 1.25
	return k


## Statuses a step puts on each enemy it hits.
func on_step_hit(m: MeleeCombo, e: Enemy) -> void:
	if e.is_dead:
		return
	if m._perfect and Game.perk("venom_edge"):
		e.apply_poison(1, m._poison_dps())
	if m._ctx == "dash" and Game.perk("live_wire"):
		e.apply_charge()
	if m._ctx == "slide" and Game.perk("red_tide"):
		e.apply_siphon(m._siphon_dps())
	if m._step_counter and m._step_counter_kind != "block" and Game.perk("seam_finder"):
		e.expose(1.0)
	if m._ctx == "slide" and Game.perk("undertow"):
		e.yank(p, TUG_TIME)


## Once per step that landed: `landed` the enemies the blade hit, `dmg` the first one's hit, `exposed` if one of them was.
func on_step(m: MeleeCombo, landed: Array, dmg: float, exposed: bool) -> void:
	if m._finisher and exposed and Game.perk("pressure"):
		give_stamina(1.0)
	if m._ctx == "slide" and Game.perk("riptide"):
		riptide = true
	if landed.is_empty() or dmg <= 0.0:
		return
	var tgt: Enemy = landed[0]
	var at := tgt.center()
	var parent := p.get_parent()
	if m._step_grade == 2 and Game.perk("storm_herald"):
		var hit := {tgt: 1}
		for o: Enemy in near(at, HERALD_R, landed):
			if o.status.charged() and not hit.has(o):
				EnemyStatus.arc(tgt, o, dmg * HERALD, p, hit)
		if hit.size() > 1:
			Sfx.play_at("chain_spark", at, -5.0)
	match m._ctx:
		"dash":
			if Game.perk("piercing_dash"):
				_pierce(m, landed, dmg)
			if m._perfect and Game.perk("afterimage"):
				_afterimage(m, landed, dmg)
		"air", "down":
			if Game.perk("wind_shear"):
				FX.slash_ring(parent, at, SHEAR_R, Color(0.75, 0.95, 1.0))
				for o: Enemy in near(at, SHEAR_R, landed):
					m._side_hit(o, dmg * SHEAR)
			if m._finisher and Game.perk("skyfall"):
				FX.dust_ring(parent, tgt.floor_point() + Vector3.UP * 0.05, SKYFALL_R)
				Sfx.play_at("land_heavy", at, 0.0)
				p.add_shake(0.4)
				for o: Enemy in near(at, SKYFALL_R, landed):
					m._side_hit(o, dmg * SKYFALL)
		"slide":
			if Game.perk("sweeping_slide"):
				_sweep(m, landed, dmg)


## Piercing Dash: the nearest enemy behind the one you struck takes the hit as well.
func _pierce(m: MeleeCombo, landed: Array, dmg: float) -> void:
	var tgt: Enemy = landed[0]
	var dir := tgt.center() - p.global_position
	dir.y = 0.0
	dir = dir.normalized()
	var best: Enemy = null
	var best_d := INF
	for o: Enemy in near(tgt.center(), PIERCE_R, landed):
		var to := o.center() - tgt.center()
		if Vector3(to.x, 0.0, to.z).normalized().dot(dir) > 0.5 and to.length() < best_d:
			best = o
			best_d = to.length()
	if best == null:
		return
	m._side_hit(best, dmg)
	HitSlash.spawn(p, best, best.center() - dir * best.body_radius * 0.7, dir, p.melee_slash)


## Afterimage: the same strike once more, a moment later.
func _afterimage(m: MeleeCombo, landed: Array, dmg: float) -> void:
	var from := landed.duplicate()
	p.get_tree().create_timer(AFTERIMAGE_T, false).timeout.connect(func():
		if not is_instance_valid(p) or not p.alive:
			return
		for e in from:
			if is_instance_valid(e) and not e.is_dead:
				m._side_hit(e, dmg * AFTERIMAGE)
				FX.burst(p.get_parent(), e.center(), Color(0.62, 0.9, 1.0), 12, 4.0, 0.12, 0.0, 0.35)
				Sfx.play_at("hit_flesh", e.center(), -7.0, 1.25))


## Sweeping Slide: everything in reach within 60 degrees either side.
func _sweep(m: MeleeCombo, landed: Array, dmg: float) -> void:
	var fwd := p._look_flat()
	for o: Enemy in near(p.global_position, float(Game.stats.reach), landed):
		var to := o.center() - p.global_position
		to.y = 0.0
		if to.length() > 0.3 and rad_to_deg(fwd.angle_to(to.normalized())) > SWEEP_DEG:
			continue
		if walled(p.camera.global_position, o.center()):
			continue
		m._side_hit(o, dmg)
		FX.burst(p.get_parent(), o.center(), Color(0.85, 0.95, 1.0), 8, 3.5, 0.1, 0.0, 0.3)


## An Encore loop started.
func on_encore(m: MeleeCombo) -> void:
	if Game.perk("encore_stride"):
		give_stamina(1.0)
	var fire := Game.perk("searing_encore")
	var blood := Game.perk("sanguine_encore")
	if not fire and not blood:
		return
	for e: Enemy in near(p.global_position, ENCORE_R):
		if walled(p.global_position, e.center()):
			continue
		if fire:
			e.apply_burn(ItemDB.STATUS_BASE.burn * float(Game.stats.tree_power), KINDLE_TIME)
		if blood:
			e.apply_siphon(m._siphon_dps())


func walled(a: Vector3, b: Vector3) -> bool:
	return not p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()


func give_stamina(n: float) -> void:
	p.stamina = minf(p.stamina + n, p._stamina_max())


## Unmasked: once per string an exposure ignores its cooldown.
func unmask() -> bool:
	if not Game.perk("unmasked"):
		return false
	var serial: int = p.melee.status_string()
	if serial == 0 or serial == _unmasked:
		return false
	_unmasked = serial
	return true


# ---------------- spells ----------------

## Blink Edge: Blink cuts what it passes.
func blink_cut(from: Vector3, to: Vector3, dmg: float, string_id: int, beat: float) -> void:
	for n in p.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e.is_dead:
			continue
		var c := e.center()
		if Geometry3D.get_closest_point_to_segment(c, from, to).distance_to(c) <= 1.0 + e.body_radius:
			Spells._hurt(p, e, dmg, false, "blink", string_id, beat)
			HitSlash.spawn(p, e, c, (to - from).normalized())


## Echo Bolt: the bolt that killed this enemy goes on as two, at the nearest others if there are any in sight.
func echo_bolt(b: Dictionary, from: Vector3) -> void:
	var dirs: Array = []
	var others := near(from, 12.0)
	others.sort_custom(func(x, y): return x.center().distance_squared_to(from) < y.center().distance_squared_to(from))
	for o: Enemy in others:
		if dirs.size() < 2 and not walled(from, o.center()):
			dirs.append((o.center() - from).normalized())
	var flat := Vector3(b.velocity.x, 0.0, b.velocity.z).normalized()
	for a in [-0.5, 0.5]:
		if dirs.size() < 2 and flat != Vector3.ZERO:
			dirs.append(flat.rotated(Vector3.UP, a))
	for d: Vector3 in dirs:
		var n := PlayerBolt.fire(p.get_parent(), from + d * 0.3, d * b.velocity.length(), b.damage, b.kind, b.color, 0.14)
		n.spell_string = b.string
		n.beat = b.beat
		n.caster = p
