extends Node3D
class_name Merchant
## The mirror trader (Drayton, Dec 22 2026, picked from three designs): a hooded figure with a cracked opal mirror for a
## face. He turns up on some floors (every 2-3 floors) and waits wrapped in his cloak; as you come near he turns to you and
## throws it open on the wares in its lining, which are what he is really selling, and closes it when you leave. Press Interact (E) next to him to trade coins for
## parts, potions and services. The stock is rolled once, so what you buy stays sold; press E again to reopen.
## The model and its clips come from tools/models/merchant_rig.py.

const MODEL := preload("res://assets/models/props/merchant.glb")
const WareModel := preload("res://scripts/World/ware_model.gd")
const CORD_END := Vector3(0, -0.09, 0.045)     # where a ware hangs from its hook (merchant_rig.py: ROPE, OFF)
const TALK_RANGE := 3.2       # was 1.8: too close (KAN-8)
const GREET_RANGE := 7.5      # he opens his cloak when you're this near and he can see you...
const LEAVE_RANGE := 10.5     # ...and wraps up again once you're this far
const TURN_SPEED := 2.2       # rad/s at most, turning to you
const TAG_Y := 2.62           # the name over his hood

const LANTERN := Color(1.0, 0.75, 0.4)
const FACE := Color(0.55, 0.88, 1.0)

var offers: Array = []
var open := false             # the cloak
var _inside := false
var _anim: AnimationPlayer
var _tag: ReadableLabel
var _lantern: OmniLight3D
var _face: OmniLight3D
var _opal: Array[StandardMaterial3D] = []
var _hung: Array[Node3D] = []        # the wares' cords and the lantern, put away while the cloak covers them
var _wares := []                     # [offer, its model]
var _t := 0.0
var _turning := false


func _ready() -> void:
	add_to_group("Merchant")
	offers = Game.roll_shop()
	_build_model()
	_tag = ReadableLabel.new()      # drawn on the HUD overlay in the UI font
	_tag.text = "Merchant"
	_tag.font_size = 12
	_tag.color = Color(1.0, 0.85, 0.4)
	_tag.show_within = 18.0
	_tag.full_size_at = 6.0
	_tag.position = Vector3(0, TAG_Y, 0)
	add_child(_tag)
	_lantern = _light(LANTERN, 0.5, 5.0, Vector3(-0.13, 1.0, 0.75))        # at his hip
	_face = _light(FACE, 0.5, 2.6, Vector3(0, 2.0, 0.65))
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = TALK_RANGE
	cs.shape = sh
	area.add_child(cs)
	area.position = Vector3(0, 0.9, 0)
	add_child(area)
	area.body_entered.connect(_on_body.bind(true))
	area.body_exited.connect(_on_body.bind(false))
	# solid to you only (as chests are): enemies, shots and hooks ignore him
	var body := StaticBody3D.new()
	body.collision_layer = 64
	body.collision_mask = 0
	var bc := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.42
	cyl.height = 2.3
	bc.shape = cyl
	bc.position.y = 1.15
	body.add_child(bc)
	add_child(body)
	rotation.y = randf() * TAU


func _build_model() -> void:
	var m := MODEL.instantiate() as Node3D
	m.name = "Model"
	add_child(m)
	Outline.apply(m)
	_anim = m.find_child("AnimationPlayer", true, false)
	for c in ["wrapped", "idle"]:
		_anim.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	_anim.play("wrapped")
	_anim.seek(randf() * _anim.current_animation_length)
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name == Outline.NODE_NAME:
			continue
		var nm := String(mi.name)
		if nm.begins_with("Ware") or nm == "Lantern":
			_hung.append(mi)
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as StandardMaterial3D
			if mat == null or mat.albedo_texture == null:
				continue
			mat = mat.duplicate()
			mat.albedo_texture = EnemyModel._mipped(mat.albedo_texture)
			mi.set_surface_override_material(i, mat)
			if nm in ["Face", "Brooch"] and mat.resource_name.begins_with("m_opal"):
				_opal.append(mat)
	_hang_stock(m)


## What he is selling, one to a hook.
func _hang_stock(m: Node3D) -> void:
	for o in offers:
		var hook := m.find_child("Ware%d" % _wares.size(), true, false)
		var w: Node3D = WareModel.for_offer(o) if hook else null
		if w == null:                                    # (reforging is a service)
			continue
		w.position = CORD_END
		hook.add_child(w)
		_wares.append([o, w])
	Game.coins_changed.connect(func(_n): _show_stock.call_deferred())


## What you've bought is gone from its hook.
func _show_stock() -> void:
	for w in _wares:
		w[1].visible = offers.any(func(o): return is_same(o, w[0]))


func _light(col: Color, energy: float, reach: float, at: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = reach
	l.position = at
	add_child(l)
	return l


func _on_body(body: Node3D, inside: bool) -> void:
	if not (body is Player):
		return
	_inside = inside
	# the prompt takes the place of the name over his head, off the figure
	_tag.text = "%s  Trade" % Game.key_name("interact") if inside else "Merchant"


## Press Interact (E) next to him to open his wares.
func _process(delta: float) -> void:
	_t += delta
	for m in _opal:                                    # the fire drifts through his face, a texel at a time
		m.uv1_offset = Vector3(floorf(_t * 3.0) / 48.0, floorf(_t * 1.7) / 48.0, 0)
	for w in _hung:
		w.visible = w.scale.x > 0.05
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	if p == null:
		return
	var to := p.global_position - global_position
	var flat := Vector2(to.x, to.z).length()
	if not open and (_inside or (to.length() < GREET_RANGE and _sees(p))):
		_set_open(true)
	elif open and not _inside and to.length() > LEAVE_RANGE:
		_set_open(false)
	if open and flat > 0.6:
		_turn_to(atan2(to.x, to.z), delta)
	# close up, the name comes down into view
	_tag.position.y = minf(TAG_Y, 1.55 + flat * 0.47)
	if _inside and not get_tree().paused and Input.is_action_just_pressed("interact"):
		get_tree().call_group("HUD", "show_shop", offers, _on_shop_closed.bind(Game.coins))


func _sees(p: Node3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 2.0, p.global_position + Vector3.UP * 0.6, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## He turns once you're well off to one side, then all the way.
func _turn_to(yaw: float, delta: float) -> void:
	var off := angle_difference(rotation.y, yaw)
	if absf(off) > 0.3:
		_turning = true
	elif absf(off) < 0.03:
		_turning = false
	if _turning:
		rotation.y += clampf(off * 3.0, -TURN_SPEED, TURN_SPEED) * delta


func _set_open(on: bool) -> void:
	open = on
	_anim.play("open" if on else "close", 0.2)
	_anim.queue("idle" if on else "wrapped")
	Sfx.play_at("merchant_open" if on else "merchant_close", global_position + Vector3.UP * 1.4)
	var tw := create_tween().set_parallel()
	var wait := 0.5 if on else 0.3                       # (as the cloak comes off the lantern, or covers it)
	tw.tween_property(_lantern, "light_energy", 1.5 if on else 0.5, 0.35).set_delay(wait)
	tw.tween_property(_face, "light_energy", 0.9 if on else 0.5, 0.35).set_delay(wait)


## He bows if you bought something.
func _on_shop_closed(had: int) -> void:
	if Game.coins < had:
		_anim.play("bow", 0.2)
		_anim.queue("idle")
