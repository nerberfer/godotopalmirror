class_name EnemyLooks
extends Node3D
## How an enemy's elite traits and statuses show on its body (Drayton, Dec 21 2026; plan: the Claude Doc "Elite and
## status indicators: plan"). Every look is an accent over the model's own skin, elites the quietest; attack cues
## (glowing eyes, wind-up glows, ground markers) are never touched. Works on any EnemyModel: it draws on copies of
## the model's meshes that share its skeleton (shaders/enemy/), built the first time the enemy needs one.
## Enemy makes one in _ready; it reads the enemy's status itself, and Enemy tells it about single events
## (shield_hit, drain, vent, thaw).

const SKIN := preload("res://shaders/enemy/looks.gdshader")
const GLASS := preload("res://shaders/enemy/glass_shell.gdshader")
const GHOST := preload("res://shaders/enemy/afterimage.gdshader")
const NODE_NAME := "EnemyLook"
const EXPOSED := preload("res://shaders/enemy/exposed.gdshader")
const EXPOSED_LINE := preload("res://shaders/enemy/exposed_line.gdshader")
const EXPOSED_NAME := "EnemyLookExposed"
const GLOW := preload("res://shaders/enemy/kill_glow.gdshader")
const GLOW_BODY := preload("res://shaders/enemy/kill_glow_body.gdshader")
const GLOW_NAME := "EnemyLookGlow"
const GLOW_LAYERS := [[2.0, 0.34, Color("e8604c")], [3.5, 0.20, Color("d8402f")], [5.5, 0.13, Color("cc2e24")],
		[8.0, 0.08, Color("b8221e")], [11.0, 0.05, Color("a01a1a")]]     # [pixels out, strength, colour]
const FLARE := 0.28                # s the glow flares as it catches
const BURST := 0.32                # s the light takes to fly outward as the promised hit lands
const BURST_SPREAD := 1.8          # ...to this many times further out
const READY_AGAIN := 1.5           # s before the same enemy's glow makes its sound again
const DOOM_NEAR := 6.0             # m: only what your next swing could be meant for glows
const PULSE := 1.2                 # s from one high of the Exposed pulse to the next
const EXPOSED_IN := 0.08           # s it takes to come up
const EASE := 5.0                  # looks fade in and out in about 0.2 s
const FULL_STRENGTH := 2           # the newest statuses at full strength; older ones step back to DIMMED
const DIMMED := 0.4
const COUNT_FROM := 2              # a status's stacks are counted over the head from this many

const C_BLOOD := Color(0.62, 0.03, 0.08)
const C_IRON := Color(0.42, 0.40, 0.39)
const C_GLASS := Color(1.0, 0.93, 0.86)
const C_ICE := Color(0.72, 0.88, 1.0)
const C_EMBER := Color(1.3, 0.6, 0.2)
const C_EMBER_GREEN := Color(0.55, 1.3, 0.2)
const C_SEAM := Color(0.74, 0.55, 0.96)

static var _meshes := {}           # [hull mesh, its rest transform] -> the mesh with CUSTOM0

static var _warm := {}             # enemy scenes whose meshes are built
static var _rests := {}            # [enemy scene, path of the mesh in the model] -> its rest transform

var e: Enemy
var model: EnemyModel
var _nodes: Array = []             # the skin copies
var _glass_nodes: Array = []
var _skin: ShaderMaterial
var _glass: ShaderMaterial
var _ghosts: Array = []            # [material, how far behind (s), strength]
var _built := false
var _rest := AABB()
var _k := {}                       # look -> strength now (0..1)
var _since := {}                   # status -> when it began (ms), for the newest two
var _dust := {}                    # look -> its particles
var _pulse := 0.0
var _hit := 0.0
var _plates := 1.0
var _vent := 0.0
var _was := Vector3.INF
var _vel := Vector3.ZERO
var _tag: EnemyTag
var _exposed_mats: Array = []      # [edge light, outer line]
var _exposed_nodes: Array = []
var _exposed_k := 0.0
var _glow_mats: Array = []
var _glow_nodes: Array = []
var _doom := 0.0                   # how brightly the glow says the next hit kills
var _flare := 0.0
var burst := false                 # the hit it promised landed
var _out := 0.0
var _ready_was := -99.0            # when the glow last made its sound (s)
var _exposed_t := 0.0              # s into the pulse


static func attach(enemy: Enemy, m: EnemyModel) -> EnemyLooks:
	var l := EnemyLooks.new()
	l.e = enemy
	l.model = m
	enemy.add_child(l)
	if not _warm.has(enemy.scene_file_path):
		_warm[enemy.scene_file_path] = true          # build this kind's meshes now, as the floor loads (10-50 ms), not at the first hit
		for mi in l._solid():
			_with_rest(_hull(mi), l._rest_of(mi))
	return l


## Its Exposed light and kill glow, hidden, so their shaders are ready before the first fight (fight_warm.gd, which frees them).
func warm() -> Array:
	var out: Array = []
	for m: Material in exposed_mats(model.red_body) + [_glow_mat(GLOW_BODY, 3), _glow_mat(GLOW, 4)]:
		out += _copies(m, 0, NODE_NAME + "Warm")
	for n: MeshInstance3D in out:
		n.visible = false
	return out


func _process(delta: float) -> void:
	if model == null or not is_instance_valid(model):
		return
	if e.is_dead:
		_glow_out(delta)
		return
	_exposed_step(delta)
	_glow_step(delta)
	_blur_step(delta)
	var st := e.status
	var elite := not e.elite_traits.is_empty()
	if not elite and _k.is_empty() and st.count() == 0 and not st.frozen():
		return
	var want := _status_wants(st)
	for t in e.elite_traits:
		want[t] = 1.0
	want["shielded"] = 1.0 if e.shield_hits > 0 else 0.0
	if not _built:
		_build()
	var skin_on := false
	for id in want:
		if id != "shielded" and float(want[id]) > 0.0:
			_k[id] = _k.get(id, 0.0)
	for id in _k.keys():
		var k: float = move_toward(_k[id], want.get(id, 0.0), delta * EASE)
		_k[id] = k
		if k <= 0.0 and float(want.get(id, 0.0)) <= 0.0:
			_k.erase(id)
		skin_on = skin_on or k > 0.0
		_skin.set_shader_parameter("volatile_k" if id == "volatile" else id, k)
	_levels(st, delta)
	for n in _nodes:
		(n as MeshInstance3D).visible = skin_on
	_ice_step(st.frozen() and model.visible)
	_glass_step(delta)
	_ghost_step(delta)
	_dust_step(want)
	_counts(st)


## The strength each status should show at.
func _status_wants(st: EnemyStatus) -> Dictionary:
	var on := {"burn": st.burning(), "poison": st.poisoned(), "chill": st.chilled() and not st.frozen(),
			"frozen": st.frozen(), "shock": st.charged(), "siphon": st.siphoned()}
	var live: Array = []
	for id in on:
		if on[id]:
			if not _since.has(id):
				_since[id] = Time.get_ticks_msec()
			live.append(id)
		else:
			_since.erase(id)
	live.sort_custom(func(a, b): return _since[a] > _since[b])
	var out := {}
	for i in live.size():
		out[live[i]] = 1.0 if i < FULL_STRENGTH or live[i] == "frozen" else DIMMED
	if out.has("burn"):
		# taller flames for a stronger burn: what it has left against the enemy's health
		var left: float = st.burn_dps * st.burn_t / maxf(e.health_component.MaxHealth * 0.3, 1.0)
		out.burn *= clampf(0.45 + 0.55 * left, 0.45, 1.0)
	_fused(st, out)
	return out


## Fusions at work on it (Drayton, Dec 23 2026: each gets a look of its own, not just its name): the shader's uniform for each.
func _fused(st: EnemyStatus, out: Dictionary) -> void:
	var on := {
		"steam_burst": st.burning() and st.chilled(),                # it steams: freeze it now
		"toxic_flare": st.burning() and st.poisoned(),
		"melting_point": st.burning() and st._burn_age >= EnemyStatus.MELT_AT,
		"boiling_blood": st.burning() and st.siphoned(),
		"numbing_venom": st.poisoned() and st.chilled(),
		"leech": st.poisoned() and st.siphoned(),
		"superconductor": st.charged() and st.chilled(),
		"faultline": st.frozen(),
		"open_vein": st.siphoned() and st.exposed(),
	}
	for id: String in on:
		if on[id] and Game.perk(id):
			out[id] = 1.0


func _levels(st: EnemyStatus, delta: float) -> void:
	var hp := clampf(e.health_component.health / maxf(e.health_component.MaxHealth, 1.0), 0.0, 1.0)
	if st.burning():
		_ease("white", float(st.white_hot()), delta)
	if st.poisoned():
		_ease("poison_reach", clampf(float(st.poison_stacks) / st.full(), 0.0, 1.0), delta)
		_ease("poison_over", clampf(float(st.poison_stacks - st.full()) / st.full(), 0.0, 1.0), delta)      # Bottomless
	if st.charged():
		_ease("stored", clampf(st.stored / maxf(e.health_component.MaxHealth * 0.15, 1.0), 0.0, 1.0), delta)      # Capacitor
	if st.chilled():
		_ease("chill_reach", 0.35 + 0.65 * clampf(float(st.chill_build) / st.freeze_at(), 0.0, 1.0), delta)
	if "volatile" in e.elite_traits:
		_pulse = fmod(_pulse + delta * lerpf(14.0, 4.0, hp), TAU)
		_skin.set_shader_parameter("pulse", _pulse)
	if "splitting" in e.elite_traits:
		_ease("seam", 1.0 - hp, delta)
	if "bulwark" in e.elite_traits:
		var left := 0.25 + 0.75 * ceilf(hp * 4.0) / 4.0      # a quarter of its health, a quarter of its iron
		if left < _plates - 0.01:
			FX.debris(e.get_parent(), e.global_position + Vector3.UP * e.body_height * 0.85, C_IRON, 14, 3.0, 0.13, -12.0, 0.8)
			Sfx.play_at("hit_stone", e.center(), -6.0, 1.25)
		_plates = left
		_skin.set_shader_parameter("plates", left)


var _eased := {}
func _ease(id: String, to: float, delta: float) -> void:
	_eased[id] = move_toward(_eased.get(id, 0.0), to, delta * 2.0)
	_skin.set_shader_parameter(id, _eased[id])


# ---------------- Exposed ----------------

## The two materials of the Exposed look: the light on the body's edges, and the line round it, drawn after.
static func exposed_mats(red_body: bool) -> Array:
	var out: Array = []
	for sh in [EXPOSED, EXPOSED_LINE]:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.render_priority = out.size() + 1
		m.set_shader_parameter("red_body", red_body)
		out.append(m)
	return out


## Strength 0..1 and `t` s into the pulse, which starts at its high.
static func pulse_exposed(mats: Array, k: float, t: float) -> void:
	for m in mats:
		(m as ShaderMaterial).set_shader_parameter("strength", k)
		(m as ShaderMaterial).set_shader_parameter("beat", 0.5 + 0.5 * cos(TAU * t / PULSE))


func _exposed_step(delta: float) -> void:
	var to := e.exposed_left()
	if to <= 0.0 and _exposed_k <= 0.0:
		return
	if _exposed_nodes.is_empty():
		_exposed_mats = exposed_mats(model.red_body)
		_exposed_nodes = _copies(_exposed_mats[0], 0, EXPOSED_NAME) + _copies(_exposed_mats[1], 0, EXPOSED_NAME + "Line")
	_exposed_t = _exposed_t + delta if _exposed_k > 0.0 else 0.0
	_exposed_k = move_toward(_exposed_k, to, delta / (EXPOSED_IN if to > _exposed_k else Enemy.EXPOSURE_FADE))
	pulse_exposed(_exposed_mats, _exposed_k, _exposed_t)
	for n in _exposed_nodes:
		(n as MeshInstance3D).visible = _exposed_k > 0.0


## How strongly it shows as Exposed now (0..1); for QA.
func exposed_shown() -> float:
	return _exposed_k if not _exposed_nodes.is_empty() and (_exposed_nodes[0] as MeshInstance3D).visible else 0.0


# ---------------- the kill glow: your next hit kills it ----------------

## Not on a floor boss (it has its bar) or a training dummy.
func _glow_step(delta: float) -> void:
	if e.boss or e.dummy:
		return
	var on := e.shield_hits <= 0 and doomed()
	if on and _doom <= 0.0:
		_flare = 1.0
		var now := Time.get_ticks_msec() * 0.001
		if now - _ready_was > READY_AGAIN:
			Sfx.play_at("kill_ready", e.center())
		_ready_was = now
	_doom = move_toward(_doom, 1.0 if on else 0.0, delta * (14.0 if on else 7.0))
	_flare = move_toward(_flare, 0.0, delta / FLARE)
	if _glow_nodes.is_empty():
		if _doom <= 0.0:
			return
		_glow_nodes = _copies(_glow_mat(GLOW_BODY, 3), 0, GLOW_NAME + "Body")          # (after the line round an Exposed one)
		for i in GLOW_LAYERS.size():
			var m := _glow_mat(GLOW, 4 + i)
			m.set_shader_parameter("reach_px", GLOW_LAYERS[i][0])
			m.set_shader_parameter("alpha", GLOW_LAYERS[i][1])
			m.set_shader_parameter("light", GLOW_LAYERS[i][2])
			_glow_mats.append(m)
			_glow_nodes += _copies(m, 0, GLOW_NAME + str(i) + "_")
	for n in _glow_nodes:
		(n as MeshInstance3D).visible = _doom > 0.0
	if _doom > 0.0:
		for m in _glow_mats:
			m.set_shader_parameter("strength", _doom)
			m.set_shader_parameter("flare", _flare * _flare)


## It died glowing: to your hit (`burst`, set by Player) the light flies outward; to anything else it just goes out.
func _glow_out(delta: float) -> void:
	if _glow_nodes.is_empty():
		return
	_out += delta / (BURST if burst else BURST * 0.3)
	if _out >= 1.0:
		drop_glow()
		return
	var wide := 1.0 - pow(1.0 - _out, 2.0)
	for m in _glow_mats:
		m.set_shader_parameter("strength", pow(1.0 - _out, 1.6) * (1.3 if burst else 1.0))
		m.set_shader_parameter("flare", 0.5 * pow(1.0 - _out, 6.0) if burst else 0.0)
		m.set_shader_parameter("spread", BURST_SPREAD * wide if burst else 0.0)


## The body can outlive its enemy (EnemyModel plays the death out): the glow may not.
func _exit_tree() -> void:
	drop_glow()


## The body is about to be cut up or melt (EnemyModel): nothing may be left on it.
func drop_glow() -> void:
	for n in _glow_nodes:
		if is_instance_valid(n):
			(n as Node).free()
	_glow_nodes.clear()


static func _glow_mat(sh: Shader, order: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = order
	return m


## It glows now, so you have seen the promise.
func glowing() -> bool:
	return _doom > 0.3


## Your next hit would kill it (MeleeCombo.next_blow). One you haven't hurt yet says so only while you aim at it in
## reach, or a strong build would light up a whole swarm for as long as it is near.
func doomed() -> bool:
	if Game.curse("blind"):
		return false
	if e.player != null and is_instance_valid(e.player) and e.player.melee.promised(e):
		return true                                      # (you clicked on its glow: it stays until that hit lands)
	return e.player != null and is_instance_valid(e.player) and e.collision_layer != 0 \
			and e.global_position.distance_to(e.player.global_position) < DOOM_NEAR + e.body_radius \
			and (e.health_component.health < e.health_component.MaxHealth - 0.5 or e.player.melee.aimed_at() == e) \
			and e.damage_from(e.player.melee.next_blow(e)) >= e.health_component.health


# ---------------- the glass shell ----------------

func _glass_step(delta: float) -> void:
	if _glass_nodes.is_empty():
		if e.shield_hits <= 0:
			return
		_glass = ShaderMaterial.new()
		_glass.shader = GLASS
		_fit(_glass)
		_glass_nodes = _copies(_glass, 1)
	_hit = maxf(_hit - delta * 5.0, 0.0)
	var on := e.shield_hits > 0
	for n in _glass_nodes:
		(n as MeshInstance3D).visible = on
	if on:
		_glass.set_shader_parameter("cracks", 1.0 - float(e.shield_hits) / Enemy.SHIELD_HITS)
		_glass.set_shader_parameter("hit", _hit)
		_glass.set_shader_parameter("alpha", 0.45 if e.exposed() else 1.0)    # the Exposed light comes first


## A blow on the glass (Enemy.take_hit): it cracks further, or bursts on the last one.
func shield_hit() -> void:
	_hit = 1.0
	var at := e.center()
	if e.shield_hits <= 0:
		FX.debris(e.get_parent(), at, C_GLASS, 30, 4.5, 0.13, -9.0, 0.8)
		FX.burst(e.get_parent(), at, C_GLASS, 14, 5.0, 0.1, -2.0, 0.35)
		Sfx.play_at("hit_crystal", at, 0.0, 0.8)
	else:
		FX.debris(e.get_parent(), at + e.direction_to_player() * e.body_radius, C_GLASS, 7, 2.5, 0.08, -9.0, 0.5)


# ---------------- ice at the feet of a frozen enemy ----------------

var _ice: Node3D
func _ice_step(on: bool) -> void:
	if _ice == null:
		if not on:
			return
		_ice = Node3D.new()
		add_child(_ice)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.62, 0.8, 0.95, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.25
		mat.emission_enabled = true
		mat.emission = Color(0.12, 0.2, 0.3)
		for i in 7:
			var shard := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.height = e.body_height * randf_range(0.10, 0.22)
			cone.bottom_radius = cone.height * 0.24
			cone.radial_segments = 4
			cone.rings = 1
			cone.material = mat
			shard.mesh = cone
			shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + randf_range(-0.3, 0.3)) / 7.0)
			shard.position = out * e.body_radius * randf_range(0.95, 1.15) + Vector3.UP * cone.height * 0.4
			shard.rotation = Vector3(out.z, 0.0, -out.x) * 0.4
			_ice.add_child(shard)
	_ice.visible = on and e.is_on_floor()
	if on and _block == null and Game.perk("absolute_zero"):
		_block = _ice_block()
	if _block:
		_block.visible = on


## Absolute Zero: a thick block of ice round the whole body, until your hit breaks it.
var _block: MeshInstance3D
func _ice_block() -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.radial_segments = 6
	c.rings = 1
	c.height = e.body_height * 1.12
	c.bottom_radius = e.body_radius * 1.45
	c.top_radius = e.body_radius * 1.05
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.78, 0.98, 0.34)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.08
	mat.metallic_specular = 0.9
	mat.rim_enabled = true
	mat.rim = 1.0
	mat.emission_enabled = true
	mat.emission = Color(0.10, 0.20, 0.32)
	c.material = mat
	var b := MeshInstance3D.new()
	b.mesh = c
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.position.y = c.height * 0.5
	b.rotation = Vector3(0.03, randf() * TAU, -0.03)
	add_child(b)
	return b


# ---------------- afterimage ----------------

func _ghost_step(delta: float) -> void:
	if "swift" not in e.elite_traits:
		return
	if _ghosts.is_empty():
		for g in ([[0.055, 0.10], [0.11, 0.05]] if _nodes.size() < 40 else [[0.08, 0.10]]):   # the Sentry is 90 parts
			var m := ShaderMaterial.new()
			m.shader = GHOST
			_ghosts.append([m, g[0], g[1], _copies(m, -1)])
	var at := e.global_position
	if _was != Vector3.INF and delta > 0.0:
		_vel = _vel.lerp((at - _was) / delta, clampf(delta * 8.0, 0.0, 1.0))
	_was = at
	var speed := _vel.length()
	var k := clampf((speed - 0.8) / 3.0, 0.0, 1.0)
	for g in _ghosts:
		(g[0] as ShaderMaterial).set_shader_parameter("lag", -_vel.limit_length(9.0) * float(g[1]))
		(g[0] as ShaderMaterial).set_shader_parameter("alpha", float(g[2]) * k)
		for n in g[3]:
			(n as MeshInstance3D).visible = k > 0.02


# ---------------- Phantom: you dash through it ----------------

const BLUR_FADE := 0.22            # s, once you are out of it
const BLUR := [[0.16, 0.0, 0.11], [0.0, 0.07, 0.08], [0.0, -0.07, 0.08], [0.34, 0.0, 0.06]]     # copies: m along the dash, m to its side, strength
var _blur: Array = []              # [material, its row of BLUR, its nodes]
var _blur_k := 0.0
var _blur_dir := Vector3.ZERO

## Called while you pass through it: its body smears along your dash (Drayton, Dec 23 2026: on the lighter side).
func phase(dir: Vector3) -> void:
	_blur_dir = dir
	_blur_k = 1.0
	if _blur.is_empty():
		for row: Array in BLUR:
			var m := ShaderMaterial.new()
			m.shader = GHOST
			m.set_shader_parameter("color", Vector3(0.78, 0.90, 0.92))      # paler than frost
			_blur.append([m, row, _copies(m, -1)])
			if _blur[0][2].size() >= 40:                  # (the Sentry is 90 parts: one is enough)
				break


func _blur_step(delta: float) -> void:
	if _blur_k <= 0.0:
		return
	_blur_k = maxf(_blur_k - delta / BLUR_FADE, 0.0)
	var side := _blur_dir.cross(Vector3.UP)
	for b in _blur:
		(b[0] as ShaderMaterial).set_shader_parameter("lag", (_blur_dir * b[1][0] + side * b[1][1]) * (0.5 + 0.5 * _blur_k))
		(b[0] as ShaderMaterial).set_shader_parameter("alpha", b[1][2] * _blur_k)
		for n in b[2]:
			(n as MeshInstance3D).visible = _blur_k > 0.0


# ---------------- particles ----------------

func _dust_step(want: Dictionary) -> void:
	_vent = maxf(_vent - get_process_delta_time(), 0.0)
	var h := e.body_height
	var r := e.body_radius
	for id in ["burn", "chill", "shock", "volatile", "vampiric", "frenzied", "boiling_blood", "steam_burst"]:
		var on: bool = float(want.get(id, 0.0)) > 0.0 and model.visible
		if id == "frenzied":
			on = on and _vent > 0.0
		if not _dust.has(id):
			if not on:
				continue
			_dust[id] = _make_dust(id, h, r)
		(_dust[id] as CPUParticles3D).emitting = on
		if id == "burn":
			(_dust[id] as CPUParticles3D).color = C_EMBER_GREEN if want.has("toxic_flare") else C_EMBER


func _make_dust(id: String, h: float, r: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var box := Vector3(r, h * 0.35, r)
	var mid := h * 0.5
	match id:
		"burn":
			FX.shape(p, FX.STREAK, 0.06)
			_flow(p, C_EMBER, 7, 0.7, 2.0)
		"chill":
			FX.shape(p, FX.PUFF, 0.12)
			_flow(p, Color(0.75, 0.88, 1.0, 0.35), 4, 1.3, -0.3)
			box.y = h * 0.15
			mid = h * 0.2
		"shock":
			FX.shape(p, FX.STREAK, 0.05)
			_flow(p, Color(1.3, 1.1, 0.5), 4, 0.2, 2.6)
			p.spread = 180.0
		"volatile":
			FX.shape(p, FX.STREAK, 0.035)
			_flow(p, Color(1.3, 0.5, 0.15), 5, 0.9, 1.3)
		"steam_burst":
			FX.shape(p, FX.PUFF, 0.24)
			_flow(p, Color(0.93, 0.96, 1.0, 0.5), 12, 1.0, 1.3)
			box.y = h * 0.2
			mid = h * 0.7
		"boiling_blood":
			FX.shape(p, FX.PUFF, 0.20)
			_flow(p, Color(1.0, 0.66, 0.68, 0.45), 9, 0.9, 1.1)
			box.y = h * 0.2
			mid = h * 0.75
		"vampiric":
			FX.shape(p, FX.PUFF, 0.12)
			_flow(p, Color(0.35, 0.0, 0.04, 0.4), 4, 1.1, 0.35)
			box.y = h * 0.1
			mid = h * 0.12
		"frenzied":
			FX.shape(p, FX.PUFF, 0.15)
			_flow(p, Color(0.8, 0.74, 0.72, 0.4), 12, 0.7, 2.0)
			box.y = h * 0.05
			mid = h * 0.95
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.position = Vector3(0.0, mid, 0.0)
	add_child(p)
	return p


func _flow(p: CPUParticles3D, col: Color, n: int, life: float, up: float) -> void:
	p.color = col
	p.amount = n
	p.lifetime = life
	p.direction = Vector3.UP if up >= 0.0 else Vector3.DOWN
	p.spread = 14.0
	p.initial_velocity_min = absf(up) * 0.6
	p.initial_velocity_max = absf(up)
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3


## An attack just ended (Enemy.calm): a Frenzied elite lets off steam.
func vent() -> void:
	_vent = 0.5


## The freeze is over: the ice cracks off.
func thaw() -> void:
	FX.debris(e.get_parent(), e.center(), C_ICE, 16, 2.6, 0.11, -9.0, 0.6)
	if _block and _block.visible:
		_block.visible = false
		FX.debris(e.get_parent(), e.center(), C_ICE, 34, 5.5, 0.22, -10.0, 0.9)
		FX.burst(e.get_parent(), e.center(), C_ICE, 16, 6.0, 0.12, 0.0, 0.35)


## A thin thread of `col` from one spot to another (siphon ticks to you, a Vampiric elite's heal to it).
## `stream`: drops running the whole way instead of soft puffs, which swell over the screen when there are many.
static func drain(parent: Node, from: Vector3, to: Vector3, col: Color, n: int = 8, stream: bool = false) -> void:
	var d := to - from
	var p := CPUParticles3D.new()
	FX.shape(p, FX.STREAK if stream else FX.PUFF, 0.085 if stream else 0.05)
	p.amount = n
	p.lifetime = 0.45
	p.one_shot = true
	p.explosiveness = 0.35
	p.direction = d.normalized()
	p.spread = 4.0
	p.initial_velocity_min = d.length() / 0.5
	p.initial_velocity_max = d.length() / 0.42
	p.gravity = Vector3.ZERO
	p.color = col
	parent.add_child(p)
	p.global_position = from
	p.emitting = true
	p.get_tree().create_timer(1.4).timeout.connect(p.queue_free)


# ---------------- stack counters ----------------

func _counts(st: EnemyStatus) -> void:
	var parts: Array = []
	if st.poisoned() and st.poison_stacks >= COUNT_FROM:
		parts.append(["Poison %d" % st.poison_stacks, Color(0.75, 0.97, 0.5)])
	if st.chilled() and st.chill_build >= COUNT_FROM:
		parts.append(["Chill %d" % st.chill_build, Color(0.88, 0.96, 1.0)])
	if st.burning() and st.burn_count() >= COUNT_FROM:
		parts.append(["Burn %d" % st.burn_count(), Color(1.0, 0.82, 0.4)])
	if _tag == null:
		if parts.is_empty():
			return
		_tag = EnemyTag.new()
		_tag.font_size = 9
		_tag.full_size_at = 6.0
		_tag.show_within = 16.0
		add_child(_tag)
	_tag.position = Vector3.UP * (e.body_height + (0.72 if not e.elite_traits.is_empty() else 0.35))
	_tag.alpha = 1.0 if model.visible else 0.0
	_tag.set_parts(parts)


# ---------------- the copies ----------------

## Enemy.on_death: the body plays its own death with nothing on it (its end cuts up or melts every mesh it has).
func end() -> void:
	if "splitting" in e.elite_traits:
		FX.burst(e.get_parent(), e.center(), C_SEAM, 16, 4.0, 0.1, -2.0, 0.4)
	for n in find_all():
		if not (n in _glow_nodes and glowing()):         # (the kill glow bursts, or fades: _glow_out)
			(n as Node).free()
	if not glowing():
		_glow_nodes.clear()
	_nodes.clear()
	_glass_nodes.clear()
	_ghosts.clear()
	_blur.clear()
	_blur_k = 0.0
	_exposed_nodes.clear()
	_exposed_k = 0.0
	if _tag:
		_tag.queue_free()
		_tag = null
	for id in _dust:
		(_dust[id] as CPUParticles3D).emitting = false
	if _ice:
		_ice.visible = false
	if _block:
		_block.visible = false


func find_all() -> Array:
	return model.find_children(NODE_NAME + "*", "MeshInstance3D", true, false) if model and is_instance_valid(model) else []


func _build() -> void:
	_built = true
	_skin = ShaderMaterial.new()
	_skin.shader = SKIN
	_nodes = _copies(_skin, 0)
	_fit(_skin)
	var fwd := model.forward
	_skin.set_shader_parameter("side", fwd.cross(Vector3.UP).normalized())
	_skin.set_shader_parameter("mid", _rest.get_center().dot(fwd.cross(Vector3.UP).normalized()))
	_skin.set_shader_parameter("red_body", model.red_body)
	var pink := EnemyStatus.C_SIPHON
	_skin.set_shader_parameter("siphon_color", Vector3(pink.r, pink.g, pink.b))


func _fit(m: ShaderMaterial) -> void:
	var foot := maxf(_rest.position.y, -0.1)          # the Burrower's rest pose goes on below the floor
	m.set_shader_parameter("height", maxf(_rest.end.y - foot, 0.1))
	m.set_shader_parameter("foot", foot)
	m.set_shader_parameter("fine", pow(1.9 / maxf(_rest.size.y, 0.3), 0.6))


## The model's own meshes, without outlines, looks and a Sentry's joined-up shard blocks.
func _solid() -> Array:
	var out: Array = []
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		if (mi as MeshInstance3D).mesh and nm != Outline.NODE_NAME and not nm.begins_with(NODE_NAME) \
				and not nm.begins_with("Shell") and not nm.begins_with("Bit") and _hull(mi) != null:
			out.append(mi)
	return out


## A mesh's hull with welded normals: its outline's, if it has one.
static func _hull(mi: MeshInstance3D) -> Mesh:
	var line := mi.get_node_or_null(Outline.NODE_NAME) as MeshInstance3D
	return line.mesh if line else Outline._hull_for(mi.mesh, true)


## One copy of every solid mesh of the model, drawn with `mat`, posed by the same skeleton.
func _copies(mat: Material, order: int, node_name := NODE_NAME) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in _solid():
		var mesh := _with_rest(_hull(mi), _rest_of(mi))
		var o := MeshInstance3D.new()
		o.name = node_name
		o.mesh = mesh
		o.material_override = mat
		o.sorting_offset = order * 0.05
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		o.layers = mi.layers
		o.extra_cull_margin = maxf(mi.extra_cull_margin, 0.5)
		if mi.skin:
			o.skin = mi.skin
			o.skeleton = NodePath("../" + String(mi.skeleton))
		mi.add_child(o, true)          # (readable names: _solid and find_all know a copy by its name, and Godot renames a second one)
		out.append(o)
		if mi.is_visible_in_tree() or not model.visible:
			var box: AABB = mesh.get_meta("rest")
			_rest = box if _rest.size == Vector3.ZERO else _rest.merge(box)
	return out


## Where a mesh's own space sits in the EnemyModel's (a skinned mesh's vertices are in its skeleton's), as it stood when
## the first enemy of this kind was made: posed parts move, and every new pose would build all the meshes again (40-160 ms).
func _rest_of(mi: MeshInstance3D) -> Transform3D:
	var key := [e.scene_file_path, model.get_path_to(mi)]
	if _rests.has(key):
		return _rests[key]
	var n: Node3D = mi
	if mi.skin and mi.get_node_or_null(mi.skeleton) is Node3D:
		n = mi.get_node(mi.skeleton) as Node3D
	var t := Transform3D.IDENTITY
	while n != null and n != model:
		t = n.transform * t
		n = n.get_parent() as Node3D
	_rests[key] = t
	return t


static func _with_rest(hull: Mesh, rest: Transform3D) -> ArrayMesh:
	var key := [hull, Vector3i(rest.origin * 100.0), Vector3i(rest.basis.get_euler() * 100.0)]
	if _meshes.has(key):
		return _meshes[key]
	var out := ArrayMesh.new()
	var box := AABB()
	var first := true
	for s in hull.get_surface_count():
		var arr := hull.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var c := PackedFloat32Array()
		c.resize(v.size() * 4)
		for i in v.size():
			var p := rest * v[i]
			c[i * 4] = p.x
			c[i * 4 + 1] = p.y
			c[i * 4 + 2] = p.z
			c[i * 4 + 3] = (rest.basis * n[i]).normalized().y
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else:
				box = box.expand(p)
		arr[Mesh.ARRAY_CUSTOM0] = c
		var flags := (hull as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		flags |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	out.set_meta("rest", box)
	_meshes[key] = out
	return out
