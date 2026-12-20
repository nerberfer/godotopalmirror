extends Node3D
class_name EnemyModel
## Shows an enemy as a 3D model (a .glb with its own animations) in place of its billboard sprite.
##
## The enemy keeps its Sprite node, so all the code that drives it (frames, tints, hit flashes,
## lunges, the death squash, abilities that hang effects off it) still works. This node hides the
## sprite's quad and copies what happens to the sprite onto the model:
##   - the enemy's current animation -> the model's clip (anim_map renames; "State:anim" keys pick
##     a clip by the state machine's current state, for anims that two abilities share)
##   - attack timing: a clip's strike_at second lands when the sprite's impact frame would
##   - the sprite's tint (modulate), hit flash, glow, scale and position nudges
## and it turns the model to face the player.
##
## It also gives the body its own reactions (Drayton, Dec 20 2026, from the 3D enemy review: the models never
## flinched, showed nothing when held, and died by the sprite's squash):
##   - hit(): a recoil, the body tipping away from the blow on a spring (overshoot and settle), sized by the grade
##   - held by a combo: leaning back, its clip slowed, and a strain shake that grows as its poise drains
##   - break_free(): a shrug (rears back and squashes, then springs at you) before its attack
##   - the lock: when an attack is MeleeCombo.DODGE_TIME from landing, a warm flash and a one-frame hitch
##   - death: it leaves the enemy node, falls if it flew, topples along the killing blow, settles and sinks

@export var scene: PackedScene
## game anim name (or "StateName:anim") -> clip name in the model
@export var anim_map: Dictionary = {}
## clip name -> seconds into the clip where the attack lands (these clips play once and hold)
@export var strike_at: Dictionary = {}
## other clips that play once and hold their last pose (everything else loops)
@export var one_shots: Array[String] = []
## the model's own front, in its local space (turned to face the player)
@export var forward := Vector3(0, 0, 1)
@export var model_scale := 1.0
@export var model_offset := Vector3.ZERO
@export var turn_speed := 5.0
## Seconds to blend from one clip into the next.
@export var blend_time := 0.12
## Clips to swap while the enemy is travelling, e.g. {"idle": "slither"}: the game plays one anim ("walk") whether
## it stands or moves, so the model picks its moving clip from the enemy's speed.
@export var move_map: Dictionary = {}
## Ground speed (m/s) at which a moving clip plays at normal speed.
@export var move_ref_speed := 3.0
## The model's own direction of travel in its moving clips (e.g. a worm crawls along its length), if it differs
## from `forward`. Zero: use `forward`.
@export var move_forward := Vector3.ZERO
## Turn toward the direction of travel while moving (worms, beetles). Off: keep facing the player while it
## moves, for enemies that strafe round you (the toad).
@export var face_travel := true
## Bone name prefix of hanging chains that trail behind the model as it moves and turns (TentacleDrag,
## bones "<prefix><i>_<k>"). Empty: none.
@export var drag_prefix := ""
## Degrees it topples over when it dies (a beetle flips onto its back, a worm only slumps).
@export var death_topple := 85.0

## Recoil spring: tip in radians (world x/z), stiffness and damping (about 0.35 of critical: one overshoot, then it settles).
const SPRING_K := 180.0
const SPRING_C := 9.5
const HIT_KICK := 3.0          # rad/s of tip per unit of hit strength (a Solid hit peaks near 10 degrees)
const TIP_MAX := 0.5
const SQUASH_K := 260.0
const SQUASH_C := 12.0
## Held by a combo: lean back this far (radians), play its clip this fast, shake this much (m) from full poise to none.
const HOLD_LEAN := 0.1
const HELD_SPEED := 0.55
const STRAIN_MIN := 0.004
const STRAIN_MAX := 0.025
## Breaking free: rear back for SHRUG_REAR s of the enemy's BREAK_SHRUG, then spring at the player.
const SHRUG_REAR := 0.2
## The lock flash and the hitch that goes with it.
const LOCK_FLASH := 0.16
const LOCK_HITCH := 0.06
const C_LOCK := Color(1.0, 0.9, 0.7)
## Death: tip acceleration (rad/s^2), fall gravity, time lying there, time sinking.
const DEATH_SPIN := 16.0
const DEATH_FALL := 18.0
const DEATH_REST := 1.1
const DEATH_SINK := 0.9

var enemy: Node3D
var sprite: Node3D
var ap: AnimationPlayer
var _model: Node3D
var _clip := ""
var _game_anim := ""
var _last_t := 0.0
var _mats: Array = []          # [material, base albedo, base emission energy, emission on?, base emission colour]
var _home := Vector3.INF
var _tint := Color.WHITE
var _flashing := false
var _glow := 1.0
## Width (metres, in the world) of the gold exposure outline drawn round the model (an inverted hull).
const OUTLINE_WIDTH := 0.03
var _outline_pairs: Array = []  # [model material, its outline pass]
var _outline_col := Color.TRANSPARENT
var _tip := Vector2.ZERO        # the recoil/lean tip (world x, z), radians
var _tip_v := Vector2.ZERO
var _sq := 0.0                  # + stretched up, - squashed
var _sq_v := 0.0
var _blow := Vector3.ZERO       # direction of the last hit (for the death)
var _shrug := -1.0              # s into a break-free shrug (< 0: none)
var _lock_armed := false
var _lock_t := 0.0
var _was_lock := 0.0
var _hitch := 0.0
var _strain_t := 0.0
var _box := AABB()              # the model's bounds in this node's space
var _dead := false
var _death_t := 0.0
var _death_axis := Vector3.RIGHT
var _death_ang := 0.0
var _death_av := 0.0
var _death_pivot := Vector3.ZERO
var _death_base := Transform3D.IDENTITY
var _fall := 0.0
var _fall_v := 0.0
var _fallen := 0.0


func _ready() -> void:
	enemy = get_parent() as Node3D
	if "model" in enemy:
		enemy.set("model", self)
	sprite = enemy.get_node_or_null("Sprite") as Node3D
	_model = scene.instantiate() as Node3D
	add_child(_model)
	_model.position = model_offset
	_model.scale = Vector3.ONE * model_scale
	var aps := _model.find_children("*", "AnimationPlayer", true, false)
	ap = aps[0] if aps.size() else null
	if drag_prefix != "":
		for sk in _model.find_children("*", "Skeleton3D", true, false):
			var drag := TentacleDrag.new()
			drag.prefix = drag_prefix
			sk.add_child(drag)
	if ap:
		for nm in ap.get_animation_list():
			var a := ap.get_animation(nm)
			a.loop_mode = Animation.LOOP_NONE if (strike_at.has(nm) or one_shots.has(nm)) else Animation.LOOP_LINEAR
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s)
			if mat is StandardMaterial3D:
				var own := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				m.set_surface_override_material(s, own)
				_mats.append([own, own.albedo_color, own.emission_energy_multiplier, own.emission_enabled, own.emission])
				# not on the model's own black hull outline (unshaded): its faces point inward, so a grown copy
				# of it would wrap the whole model in the outline colour
				if own.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
					_outline_pairs.append([own, _make_outline(m)])
	if sprite:
		_home = sprite.position
		(sprite as VisualInstance3D).layers = 0                 # no camera draws the quad; its children (effects) still show
		(sprite as GeometryInstance3D).transparency = 1.0
		(sprite as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_face(true, 0.0)
	_box = _bounds()


func _process(delta: float) -> void:
	if _dead:
		_die_step(delta)
		return
	if sprite == null or not is_instance_valid(sprite):
		return
	if enemy.get("is_dead"):
		_start_death()
		return
	_play()
	_react(delta)
	_face(false, delta)
	_paint()
	_paint_outline()


## A landed hit: the body tips away along `dir` (world, flattened), `strength` about 1 for a Solid hit.
## Heavier enemies tip less; one that is running out of poise tips more, so the hold visibly wears it down.
func hit(dir: Vector3, strength: float) -> void:
	dir.y = 0.0
	if dir.length() < 0.01 or _dead:
		return
	dir = dir.normalized()
	_blow = dir
	var resist: float = 1.0 - 0.4 * float(enemy.get("knockback_resist"))
	var worn: float = 1.0 + 0.5 * (1.0 - float(enemy.call("poise_frac"))) if enemy.has_method("poise_frac") else 1.0
	_tip_v += Vector2(dir.x, dir.z) * HIT_KICK * strength * resist * worn
	_sq_v -= 2.5 * strength * resist


## Out of poise: a shrug before its attack (Enemy.BREAK_SHRUG).
func break_free() -> void:
	_shrug = 0.0


## Springs, hold lean, strain, shrug and the lock flash; then this node's transform (the sprite's nudges and
## scale, times the tip and squash).
func _react(delta: float) -> void:
	var away := Vector3.ZERO
	if enemy.has_method("direction_to_player"):
		away = -(enemy.direction_to_player() as Vector3)
		away.y = 0.0
		away = away.normalized() if away.length() > 0.01 else Vector3.ZERO
	var held: bool = enemy.has_method("is_held") and enemy.is_held()
	var pf: float = enemy.poise_frac() if enemy.has_method("poise_frac") else 1.0
	var tip_to := Vector2.ZERO
	var sq_to := 0.0
	if held:
		var lean := HOLD_LEAN * (0.6 + 0.4 * (1.0 - pf))
		tip_to = Vector2(away.x, away.z) * lean
	if _shrug >= 0.0:
		var was := _shrug
		_shrug += delta
		if _shrug < SHRUG_REAR:
			tip_to = Vector2(away.x, away.z) * 0.14            # rears back, gathering itself
			sq_to = -0.12
		elif was < SHRUG_REAR:
			_tip_v -= Vector2(away.x, away.z) * HIT_KICK * 1.4  # ...and throws itself at you
			_sq_v += 4.0
		if _shrug > 0.6:
			_shrug = -1.0
	# the springs, in small steps so a slow frame can't blow them up
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 1.0 / 120.0)
		left -= dt
		_tip_v += (-SPRING_K * (_tip - tip_to) - SPRING_C * _tip_v) * dt
		_tip += _tip_v * dt
		_sq_v += (-SQUASH_K * (_sq - sq_to) - SQUASH_C * _sq_v) * dt
		_sq += _sq_v * dt
	if _tip.length() > TIP_MAX:
		_tip = _tip.normalized() * TIP_MAX
	_sq = clampf(_sq, -0.3, 0.3)
	# the lock: the attack is now DODGE_TIME from landing (strike_in: 99 when nothing is coming)
	var si: float = float(enemy.get("strike_in")) if "strike_in" in enemy else 99.0
	if si < 50.0 and si > MeleeCombo.DODGE_TIME + 0.05:
		_lock_armed = true
	elif _lock_armed and si <= MeleeCombo.DODGE_TIME and si > -0.5:
		_lock_armed = false
		_lock_t = LOCK_FLASH
		_hitch = LOCK_HITCH
	elif si >= 50.0:
		_lock_armed = false
	_lock_t = maxf(_lock_t - delta, 0.0)
	if ap:
		if _hitch > 0.0:
			_hitch -= delta
			ap.speed_scale = 0.0
		elif held and float(enemy.get("winding")) <= 0.0 and si >= 50.0:
			ap.speed_scale *= HELD_SPEED          # not while a committed wind-up plays: its strike is timed to the clip
	# strain: a shake that grows as the hold drains its poise
	var shake := Vector3.ZERO
	if held:
		_strain_t += delta
		var amp := lerpf(STRAIN_MIN, STRAIN_MAX, 1.0 - pf)
		shake = Vector3(sin(_strain_t * TAU * 21.0), 0.0, cos(_strain_t * TAU * 17.0)) * amp
	# nudges the code gives the sprite (lunges, hit shake) and its scale (blink); the death squash is ours now
	position = sprite.position - _home + shake
	visible = sprite.visible
	var sc: Vector3 = sprite.scale
	var stretch := Vector3(sc.x * (1.0 - 0.5 * _sq), sc.y * (1.0 + _sq), sc.z * (1.0 - 0.5 * _sq))
	var axis := Vector3(_tip.y, 0.0, -_tip.x)       # UP x tip direction: tips the top toward the tip
	var b := Basis.from_scale(stretch)
	if axis.length() > 0.0001:
		b = Basis(enemy.global_basis.inverse() * axis.normalized(), _tip.length()).orthonormalized() * b
	transform.basis = b


## The model's bounds in this node's space (for the death: how far it falls, how deep it sinks).
func _bounds() -> AABB:
	var box := AABB()
	var first := true
	var inv := global_transform.affine_inverse()
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var bb: AABB = (inv * m.global_transform) * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	return box


func _start_death() -> void:
	_dead = true
	var floor_y: float = (enemy.call("floor_point") as Vector3).y if enemy.has_method("floor_point") else enemy.global_position.y
	var dir := _blow
	if dir == Vector3.ZERO and enemy.has_method("direction_to_player"):
		dir = -(enemy.direction_to_player() as Vector3)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.BACK
	# outlive the enemy node (it frees itself 0.4 s after dying): carry on in the level
	var lvl := enemy.get_parent()
	if lvl:
		reparent(lvl, true)
	for pair in _outline_pairs:
		(pair[0] as StandardMaterial3D).next_pass = null
	_lock_t = 0.0
	_paint(true)
	var g := global_transform
	var bottom := INF
	for i in 8:
		bottom = minf(bottom, (g * _box.get_endpoint(i)).y)
	_fall = maxf(bottom - floor_y, 0.0) if bottom < INF else 0.0
	_death_axis = Vector3.UP.cross(dir).normalized()
	# a standing body tips over its own edge, not about its middle; a falling one tumbles about itself
	var reach := 0.5 * maxf(_box.size.x, _box.size.z) * g.basis.get_scale().x
	_death_pivot = g.origin + (dir * reach * 0.5 if _fall < 0.2 else Vector3.ZERO)
	_death_base = g
	_death_av = 1.5 + _tip_v.length()                 # the killing blow's own kick starts it going
	_death_ang = 0.0


func _die_step(delta: float) -> void:
	_death_t += delta
	if ap:
		ap.speed_scale = maxf(ap.speed_scale - delta * 3.0, 0.0)   # the clip winds down to a stop
	var target := deg_to_rad(death_topple)
	if _death_ang < target or _death_av < 0.0:
		_death_av += DEATH_SPIN * delta
		_death_ang += _death_av * delta
		if _death_ang >= target and _death_av > 0.0:
			_death_ang = target
			_death_av = -_death_av * 0.22                   # lands and bounces a little
			if absf(_death_av) < 0.4:
				_death_av = 0.0
	if _fallen < _fall:
		_fall_v += DEATH_FALL * delta
		_fallen = minf(_fallen + _fall_v * delta, _fall)
	var sink := 0.0
	if _death_t > DEATH_REST:
		var k := clampf((_death_t - DEATH_REST) / DEATH_SINK, 0.0, 1.0)
		sink = k * k * (_box.size.y * _death_base.basis.get_scale().y * 1.1 + 0.2)
	var r := Basis(_death_axis, _death_ang)
	var t := _death_base
	t.origin = _death_pivot + r * (_death_base.origin - _death_pivot)
	t.basis = r * _death_base.basis
	t.origin.y -= _fallen + sink
	global_transform = t
	if _death_t > DEATH_REST + DEATH_SINK:
		queue_free()


func _clip_for(game_anim: String) -> String:
	var sm = enemy.get_node_or_null("StateMachine")
	if sm and sm.get("current_state"):
		var key := "%s:%s" % [String(sm.current_state.name), game_anim]
		if anim_map.has(key):
			return anim_map[key]
	return anim_map.get(game_anim, game_anim)


func _play() -> void:
	if ap == null:
		return
	var game_anim: String = enemy.get("_anim")
	var t: float = enemy.get("_anim_t")
	var speed: float = enemy.get("_anim_speed")
	var clip := _clip_for(game_anim)
	var ground := _ground_speed()
	var moving := move_map.has(clip) and ground > 0.3
	if moving:
		clip = move_map[clip]
	if not ap.has_animation(clip):
		return
	# restart on a new clip, or when the same game anim starts over (another bite)
	var restart := clip != _clip or (game_anim == _game_anim and t < _last_t)
	_game_anim = game_anim
	_last_t = t
	if restart:
		if clip != _clip:
			# ease from one clip into the next instead of popping (slower into and out of travelling)
			var moving_change := move_map.values().has(clip) or move_map.values().has(_clip)
			ap.play(clip, blend_time * (2.5 if moving_change else 1.0))
		else:
			ap.play(clip)
			ap.seek(0.0, true)
		_clip = clip
	if moving:
		ap.speed_scale = clampf(ground / move_ref_speed, 0.6, 1.8)
	elif strike_at.has(clip):
		# play_attack_anim: speed = impact_frame / windup (impact frame 2), so windup = 2 / speed
		ap.speed_scale = float(strike_at[clip]) * speed / 2.0
	else:
		ap.speed_scale = speed


func _ground_speed() -> float:
	var v = enemy.get("velocity")
	return Vector2(v.x, v.z).length() if v is Vector3 else 0.0


func _face(snap: bool, delta: float) -> void:
	if not enemy.has_method("direction_to_player") or enemy.get("player") == null:
		return
	var d: Vector3 = enemy.direction_to_player()
	var fwd := forward
	var lock = enemy.get("face_lock")
	if lock is Vector3 and lock != Vector3.ZERO:
		d = lock                         # an attack has locked its aim: show where it will really hit
	elif face_travel and not move_map.is_empty() and _ground_speed() > 0.3 and enemy.collision_layer != 0:
		d = enemy.velocity               # travelling (and above ground): head the way it goes
		if move_forward != Vector3.ZERO:
			fwd = move_forward
	d.y = 0.0
	if d.length() < 0.01:
		return
	var want := atan2(d.x, d.z) - atan2(fwd.x, fwd.z)
	var r := _model.rotation
	r.y = want if snap else lerp_angle(r.y, want, clampf(turn_speed * delta, 0.0, 1.0))
	_model.rotation = r


func _paint(force: bool = false) -> void:
	var bs: BillboardSprite = null
	if sprite and is_instance_valid(sprite):
		bs = sprite as BillboardSprite
	var tint: Color = bs.modulate if bs else Color.WHITE
	var flashing: bool = bs != null and bs.get("_flash_t") > 0.0
	var glow: float = bs.glow if bs else 1.0
	if _dead:
		tint = Color.WHITE
		flashing = false
		glow = 1.0
	var lock := _lock_t / LOCK_FLASH
	if not force and lock <= 0.0 and _was_lock <= 0.0 and tint == _tint and flashing == _flashing and is_equal_approx(glow, _glow):
		return
	_tint = tint; _flashing = flashing; _glow = glow; _was_lock = lock
	for e in _mats:
		var mat: StandardMaterial3D = e[0]
		var base: Color = e[1]
		mat.albedo_color = Color(base.r * tint.r, base.g * tint.g, base.b * tint.b, base.a * tint.a)
		if flashing:                                   # the hit flash: lit white, like the sprite's
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.95, 0.95)
			mat.emission_energy_multiplier = 1.6
		elif lock > 0.0 and mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
			# the lock: a warm flash over the body, its glowing parts flaring hardest
			mat.emission_enabled = true
			if e[3]:
				mat.emission = e[4]
				mat.emission_energy_multiplier = float(e[2]) * glow * (1.0 + 3.0 * lock)
			else:
				mat.emission = C_LOCK
				mat.emission_energy_multiplier = 0.9 * lock
		else:
			mat.emission_enabled = e[3]
			mat.emission = e[4]
			mat.emission_energy_multiplier = float(e[2]) * glow


## An outline pass for one mesh: its back faces pushed out along the normals, drawn unshaded in the outline colour.
## The grow is in the mesh's own space, so divide out its scale to keep the line the same width on every model.
func _make_outline(m: MeshInstance3D) -> StandardMaterial3D:
	var o := StandardMaterial3D.new()
	o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	o.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	o.cull_mode = BaseMaterial3D.CULL_FRONT
	o.grow = true
	var s := m.global_transform.basis.get_scale()
	o.grow_amount = OUTLINE_WIDTH / maxf((s.x + s.y + s.z) / 3.0, 0.001)
	return o


## Mirror the sprite's outline (the gold exposure outline set by Enemy.expose_weak, fading at the end)
## onto the model, since the sprite itself isn't drawn.
func _paint_outline() -> void:
	var bs := sprite as BillboardSprite
	var col := Color.TRANSPARENT
	if bs and bs.material_overlay != null and bs._outline != null:
		col = bs._outline.albedo_color
	if col == _outline_col:
		return
	var was_on := _outline_col.a > 0.0
	_outline_col = col
	var on := col.a > 0.0
	for pair in _outline_pairs:
		var o: StandardMaterial3D = pair[1]
		o.albedo_color = col
		if on != was_on:
			(pair[0] as StandardMaterial3D).next_pass = o if on else null


## The outline colour the model is drawing now (transparent when off); for QA.
func outline_color() -> Color:
	return _outline_col
