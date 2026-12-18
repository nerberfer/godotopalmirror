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
## A node in the model (never animated) that swells by expose_swell while the enemy is Exposed, e.g. the
## toad's throat sac, so its opening shows on the body as well as in the gold outline.
@export var expose_node := ""
@export var expose_swell := 1.0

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
var _swell_node: Node3D
var _swell := 0.0


func _ready() -> void:
	enemy = get_parent() as Node3D
	sprite = enemy.get_node_or_null("Sprite") as Node3D
	_model = scene.instantiate() as Node3D
	add_child(_model)
	_model.position = model_offset
	_model.scale = Vector3.ONE * model_scale
	var aps := _model.find_children("*", "AnimationPlayer", true, false)
	ap = aps[0] if aps.size() else null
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
				_outline_pairs.append([own, _make_outline(m)])
	if expose_node != "":
		_swell_node = _model.find_child(expose_node, true, false) as Node3D
	if sprite:
		_home = sprite.position
		(sprite as VisualInstance3D).layers = 0                 # no camera draws the quad; its children (effects) still show
		(sprite as GeometryInstance3D).transparency = 1.0
		(sprite as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_face(true, 0.0)


func _process(delta: float) -> void:
	if sprite == null or not is_instance_valid(sprite):
		return
	_play()
	_face(false, delta)
	# nudges the code gives the sprite (lunges, hit shake) and its scale (death squash, blink)
	position = sprite.position - _home
	scale = sprite.scale
	visible = sprite.visible
	_paint()
	_paint_outline()
	_swell_exposed(delta)


func _swell_exposed(delta: float) -> void:
	if _swell_node == null:
		return
	var on: bool = enemy.has_method("exposed") and enemy.exposed()
	_swell = move_toward(_swell, 1.0 if on else 0.0, delta * (6.0 if on else 2.5))
	var k := ease(_swell, -2.0)                     # eases in and out
	_swell_node.scale = Vector3.ONE * (1.0 + (expose_swell - 1.0) * k * (1.0 + 0.04 * sin(Time.get_ticks_msec() * 0.012)))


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


func _paint() -> void:
	var bs := sprite as BillboardSprite
	var tint: Color = bs.modulate if bs else Color.WHITE
	var flashing: bool = bs != null and bs.get("_flash_t") > 0.0
	var glow: float = bs.glow if bs else 1.0
	if tint == _tint and flashing == _flashing and is_equal_approx(glow, _glow):
		return
	_tint = tint; _flashing = flashing; _glow = glow
	for e in _mats:
		var mat: StandardMaterial3D = e[0]
		var base: Color = e[1]
		mat.albedo_color = Color(base.r * tint.r, base.g * tint.g, base.b * tint.b, base.a * tint.a)
		if flashing:                                   # the hit flash: lit white, like the sprite's
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.95, 0.95)
			mat.emission_energy_multiplier = 1.6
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
