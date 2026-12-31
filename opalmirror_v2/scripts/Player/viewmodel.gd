extends CanvasLayer
class_name Viewmodel
## First-person weapon, drawn as pixel art on screen (Doom-style), so it can
## never clip into walls. Assembled from the equipped head + haft + gem, and
## animated with a different swing per head type.

signal impact   ## the moment the swing should deal damage

const HEAD_META := {
	"hatchet": {"attach": Vector2(34, 36), "socket": Vector2(19, 19)},
	"maul": {"attach": Vector2(26, 39), "socket": Vector2(26, 19)},
	"sickle": {"attach": Vector2(38, 48), "socket": Vector2(38, 37)},
	"pick": {"attach": Vector2(30, 32), "socket": Vector2(30, 16)},
	"spear": {"attach": Vector2(13, 57), "socket": Vector2(13, 42)},
}
const HAFT_LEN := {"wood": 76, "bone": 76, "iron": 76, "crystal": 76, "long": 100}
const GEM_SIZE := Vector2(10, 10)

## Where the grip sits, measured from the bottom-right corner of the screen
## (works at any aspect ratio), and the resting tilt. The grip is near the
## bottom edge so the haft runs off-screen as if held from below.
const CORNER_OFFSET := Vector2(-98, -4)
## Extra resting tilt per head (degrees, negative = leans toward screen centre).
## Long, straight weapons look stiff held upright, so the spear leans in.
const HEAD_IDLE_TILT := {"spear": -20.0, "sickle": -12.0}
## Per head: [grip offset (px), size] for the whole weapon, idle and swinging. The sickle sits
## lower and closer so its short handle runs off the bottom of the screen like the others.
const HEAD_REST := {"sickle": [Vector2(36, 95), 1.3]}
## Overall size of the weapon on screen.
const WEAPON_SCALE := 1.4
const RETURN_TIME := 0.16      # s: easing back to rest when a combo ends or is cut short
const IDLE_ROT := -0.22
## Combo swings for these heads are drawn bigger than their keyframes (1 = as keyed):
## wind-ups pull further back and strikes carry further through.
const ARC_EXAGGERATE := {"hatchet": 1.25}

## Swing keyframes: [duration, grip offset from BASE_POS, rotation (deg, added to idle), scale].
## Keyframe "strike" ends on the impact frame. Poses were laid out so the weapon
## head sweeps through the middle of the screen. Smears are arcs centred on the
## grip at the strike pose (smear images are 192x192 with the pivot in the middle).
const SMEAR_PIVOT := Vector2(96, 96)
const SWINGS := {
	"chop": {"keys": [[0.15, Vector2(26, -24), 33.0, 1.0], [0.08, Vector2(-86, -20), -39.0, 1.0],
		[0.08, Vector2(-106, -8), -52.0, 1.0], [0.22, Vector2(0, 0), 0.0, 1.0]], "strike": 1, "smear": "chop"},
	"slam": {"keys": [[0.3, Vector2(-16, -44), 8.0, 1.05], [0.08, Vector2(-61, 10), -13.0, 1.0],
		[0.12, Vector2(-61, 18), -18.0, 1.0], [0.25, Vector2(0, 0), 0.0, 1.0]], "strike": 1, "smear": "slam"},
	"sweep": {"keys": [[0.12, Vector2(44, -14), 68.0, 1.0], [0.09, Vector2(-116, -24), -56.0, 1.0],
		[0.06, Vector2(-136, -16), -66.0, 1.0], [0.2, Vector2(0, 0), 0.0, 1.0]], "strike": 1, "smear": "sweep"},
	"thrust": {"keys": [[0.14, Vector2(14, 26), 3.0, 0.9], [0.07, Vector2(-46, -44), -5.0, 1.3],
		[0.07, Vector2(-46, -44), -5.0, 1.3], [0.2, Vector2(0, 0), 0.0, 1.0]], "strike": 1, "smear": "thrust"},
}

var swinging := false
var _swing_tw: Tween
var _meteor_up := false     # weapon held overhead through a Meteor Strike plunge
# ---- shield (off-hand) ----
# Carried low at your left side, turned outward: you see its FRONT (emblem, gem) at a
# steep angle. Raised to block, it sweeps across and turns as it comes up, so you see
# its BACK (straps, your fist). Bashes and perfect blocks flick the front into view.
const SHIELD_SIZE := Vector2(64, 72)
const SHIELD_SOCKET := Vector2(32, 30)
const SHIELD_CARRY := Vector2(54, 30)         # centre, from the bottom-left corner
const SHIELD_SCALE := 2.2
const SHIELD_BLOCK_SCALE := 2.7
const CARRY_TURN := 62.0                      # degrees the carried shield is turned away from you
const FLASH_TURN := 55.0                      # how far a bash / perfect block turns it to show the front
var _shield: Node2D
var _front: Node2D
var _back: Node2D
var _block := false
var _block_k := 0.0
var _shield_hit := 0.0
var _bash_k := 0.0
var _flash := 0.0
# ---- grapple glove (Grappler off-hand): bottom-left, hook loaded on the wrist launcher ----
const GLOVE_POS := Vector2(66, -34)        # centre, from the bottom-left corner
const GLOVE_SCALE := 2.2
var _grapple: Node2D
var _hook_sprite: Sprite2D
var _hook_out := false
var _fire_k := 0.0
# ---- staff (Arcanist off-hand): bottom-left, its tip glows in the selected spell's colour ----
const STAFF_POS := Vector2(40, 46)      # bottom of the shaft sits below the screen edge, like the weapon
const STAFF_SCALE := 2.0
const STAFF_TIP := Vector2(10, 7)         # in the 20x88 staff sprite
var _staff: Node2D
var _tip: Sprite2D
var _cast_k := 0.0
var _spell_c := Color(0.8, 0.55, 1.0)
var _rig: Node2D
var _weapon: Node2D
var _smear: Sprite2D
# ---- combo-driven swings (MeleeCombo sets the pose every frame) ----
var _combo := false
var _facing := 1.0
## Heads with a 3D model (Weapon3D.HEADS) are drawn by it; the 2D _weapon node still
## carries the pose and just hides its sprites.
var _w3d: Weapon3D
## 3D hands and off-hand (Offhand3D, in _w3d's world): the class's right glove on the grip, the Guardian's
## shield with the left gauntlet on it, the Grappler's launcher arm. They take over from the shield and glove
## sprites, which still run (hidden) so the 3D models follow the same carry / block / bash / fire motion.
## Set OFFHAND_3D false to go back to the sprites.
const OFFHAND_3D := true
const REST_LIFT := Vector2(-6, -26)             # with hands: the weapon rests higher so the forearm shows
const SHIELD_3D_CARRY := Vector2(8, 7)          # 3D shield centre, from the shield sprite's carried spot...
const SHIELD_3D_BLOCK := Vector2(23, -15)       # ... and from its raised spot
const ARM_3D := Vector2(44, -28)                # the launcher fist, from the glove sprite's spot
const STAFF_3D := Vector2(42, -68)              # the Arcanist's left fist on the 3D staff, from the staff sprite's spot
var _off: Offhand3D
var _w3d_rect: TextureRect
var _use3d := false
var _trail: SwingTrail
const SkillLooks := preload("res://scripts/Player/skill_looks.gd")
var skills: SkillLooks             # skills that are ready or running, on your hands and what they hold
var _trail_on := false
var _blade_a := Vector2.ZERO       # blade edge, top and bottom, in weapon space
var _blade_b := Vector2.ZERO
var _t := 0.0
var _bob := Vector2.ZERO
var _arm_bob := Vector2.ZERO     # the launcher arm's bob (follows _bob)
var _arm_ready := 0.0            # 0 at ease (hanging loose) .. 1 up and aimed (firing, hook out)
var _arm_ready_t := 0.0          # how long it stays up after the hook comes back
const ARM_READY_HOLD := 1.0
const ARM_RELAX := Vector2(-6, 46)   # where the fist sits at ease, from the aimed spot (UI px): lower, by your side
var _speed := 0.0
const HandMotion := preload("res://scripts/Player/hand_motion.gd")
var motion := HandMotion.new()   # how the hands trail your turns, jumps, landings and dashes
const HandActs := preload("res://scripts/Player/hand_acts.gd")
var acts := HandActs.new()       # weapon changes, the off-hand's moves and each class's way of standing
var _w_shown := []               # what is in the weapon hand, and in the other, to tell a change of weapon
var _o_shown := []
var _w_wait := false             # the old one is on its way down; the new one is built when it is out of sight
var _o_wait := -1.0
var _kick := 0.0
## 3D swing channels from the combo pose (MeleeCombo paths): x = lean into the scene (deg),
## y = twist about the haft (deg), z = depth (x the usual distance). _x_mix blends the lean
## from the automatic one (follows the swing) to x.
var _x3 := Vector3(0.0, 0.0, 1.0)
var _x_mix := 0.0
var _rear_q: Array = []         # the reared-back arm a held strike draws on to from its cocked pose (track "rear")
var _rear_k := 0.0             # ... and how far into it (0..1)
var _track: Array = []          # an authored 3D swing (WeaponMovesets "track3d": camera-space keys)
var _track_u := 0.0             # how far along it (0..1)
var _track_w := 0.0             # how much it overrides the pose-driven model (0..1)
var _rel_w := 0.0               # a swing cut short: its weight when it was let go, and how far it has eased out
var _rel_k := 1.0
var _carry := false             # the blend onto the track carries the fist over in a straight line (ArmRig.carry)
var _from_track: Array = []     # the authored swing the combo came out of, where it left off, and how much
var _from_u := 0.0              # the blend into this one starts from there instead of from the pose
var _from_w := 0.0


func _ready() -> void:
	layer = 4
	_rig = Node2D.new()
	_rig.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_rig)
	_smear = Sprite2D.new()
	_smear.centered = false
	_smear.visible = false
	_rig.add_child(_smear)
	_trail = SwingTrail.new()
	_rig.add_child(_trail)
	_weapon = Node2D.new()
	_rig.add_child(_weapon)
	_weapon.rotation = _idle_rot()
	_weapon.scale = Vector2.ONE * WEAPON_SCALE
	_smear.scale = Vector2.ONE * WEAPON_SCALE
	_shield = Node2D.new()
	_shield.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_shield)
	_back = Node2D.new()
	_front = Node2D.new()
	_shield.add_child(_back)
	_shield.add_child(_front)
	_grapple = Node2D.new()
	_grapple.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_grapple)
	_staff = Node2D.new()
	_staff.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_staff)
	_w3d = Weapon3D.new()
	add_child(_w3d)
	if OFFHAND_3D:
		_off = Offhand3D.new()
		_off.w3d = _w3d
		_w3d.add_child(_off)
		_off.set_class(Game.player_class)
	_flask = Flask3D.new()
	_flask.w3d = _w3d
	_flask.visible = false
	_w3d.add_child(_flask)
	_w3d_rect = TextureRect.new()
	_w3d_rect.texture = _w3d.get_texture()
	_w3d_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_w3d_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_w3d_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_w3d_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_w3d_rect.visible = false
	add_child(_w3d_rect)
	move_child(_w3d_rect, 0)          # under the swing trail, shield, staff and glove
	skills = SkillLooks.new()
	skills.view = self
	add_child(skills)
	rebuild()
	_rebuild_off()
	_w_shown = _held_parts(WEAPON_PARTS)
	_o_shown = _held_parts(OFF_PARTS)
	Game.stats_changed.connect(_refit)


const WEAPON_PARTS := ["head", "haft"]
const OFF_PARTS := ["face", "rim", "emblem", "staff", "hook", "glove"]

func _held_parts(slots: Array) -> Array:
	var out := [Game.player_class]
	for sl in slots:
		var it = Game.equipped.get(sl)
		out.append([] if it == null else [it.get("type", ""), it.get("rarity", 0), it.get("name", "")])
	return out


## Your gear or your numbers changed. A different weapon or off-hand is put away and the new one brought up; anything
## else (a gem, a status) just changes on it. A swing never waits for it.
func _refit() -> void:
	var w := _held_parts(WEAPON_PARTS)
	var o := _held_parts(OFF_PARTS)
	var show: bool = HandMotion.on and is_inside_tree() and w[0] == _w_shown[0] and _t > 0.5
	if show and w != _w_shown and not (_combo or swinging or _meteor_up):
		if not _w_wait:
			acts.start_swap(HandMotion.HEFT.get(Game.equipped.head.type, 1.0))
			_w_wait = true
	elif not _w_wait or not show:
		_w_wait = false
		rebuild()
	if show and o != _o_shown:
		if _o_wait < 0.0:
			_o_wait = HandActs.AWAY
			acts.play("off_away")
	elif _o_wait < 0.0 or not show:
		_o_wait = -1.0
		_rebuild_off()
	_w_shown = w
	_o_shown = o


## The hands' own moves for this frame, and the new weapon built once the old one is down.
func _step_acts(delta: float) -> void:
	if _w_wait and (acts.swap_t < 0.0 or acts.swap_t + delta >= HandActs.AWAY or _combo or _meteor_up):
		_w_wait = false
		rebuild()
	if _o_wait >= 0.0:
		_o_wait -= delta
		if _o_wait < 0.0:
			_rebuild_off()
			acts.play("off_up")
	acts.step(delta, Game.player_class, _block, _combo or swinging or _meteor_up or _flask_up or _hook_out or _speed > 0.6
			or not (get_parent() as Player).is_on_floor() or climb_k() > 0.0)
	if _combo or _meteor_up:
		acts.swap_t = -1.0


func _rebuild_off() -> void:
	rebuild_shield()
	rebuild_grapple()
	rebuild_staff()


## Re-assemble both sides of the shield (hidden with no face).
## Front: face + rim + emblem + gem. Back: the face's inside + rim + emblem bolts.
func rebuild_shield() -> void:
	for side in [_front, _back]:
		for c in side.get_children():
			c.queue_free()
	var face = Game.equipped.get("face")
	_shield.visible = face != null
	if _off:
		_off.set_class(Game.player_class)
		_off.build_shield(Game.equipped)
	if face == null:
		return
	var half := SHIELD_SIZE * 0.5
	for slot in ["face", "rim", "emblem"]:
		var it = Game.equipped.get(slot)
		if it != null:
			var fs := _sprite(ItemDB.sprite_path(it))
			_rust(fs, it)
			fs.position = -half
			_front.add_child(fs)
	var g = Game.equipped.get("sgem")
	if g != null:
		var gs := _sprite(ItemDB.sprite_path(g))
		gs.position = SHIELD_SOCKET - GEM_SIZE * 0.5 - half
		_front.add_child(gs)
	var back_paths: Array[String] = ["res://assets/weapons/back_%s.png" % face.type]
	var rim = Game.equipped.get("rim")
	if rim != null:
		back_paths.append(ItemDB.sprite_path(rim))
	if Game.equipped.get("emblem") != null:
		back_paths.append("res://assets/weapons/back_bolts.png")
	for path in back_paths:
		var bs := _sprite(path)
		bs.position = -half
		_back.add_child(bs)


## Staff + a soft glow at its tip (hidden with no staff).
func rebuild_staff() -> void:
	for c in _staff.get_children():
		c.queue_free()
	_tip = null
	if _off:
		_off.set_class(Game.player_class)
		_off.build_staff(Game.equipped)
	var staff = Game.equipped.get("staff")
	_staff.visible = staff != null
	if staff == null:
		return
	var ss := _sprite("res://assets/weapons/staff_%s.png" % staff.type)
	_rust(ss, staff)
	ss.position = Vector2(-10, -88)          # pivot at the bottom of the shaft
	_staff.add_child(ss)
	var g := GradientTexture2D.new()
	g.width = 24
	g.height = 24
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.95))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	g.gradient = grad
	_tip = Sprite2D.new()
	_tip.texture = g
	_tip.position = Vector2(-10, -88) + STAFF_TIP
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_tip.material = add
	_staff.add_child(_tip)


func set_spell_color(c: Color) -> void:
	_spell_c = c
	if _tip and is_instance_valid(_tip):
		_tip.modulate = c


## Casting: the staff thrusts forward and the tip flares.
func cast(c: Color, kind: String = "arcane") -> void:
	_cast_k = 1.0
	acts.play(kind if HandActs.ACTS.has(kind) else "arcane")
	set_spell_color(c)


## Glove + loaded hook (hidden with no hook equipped).
func rebuild_grapple() -> void:
	for c in _grapple.get_children():
		c.queue_free()
	var hook = Game.equipped.get("hook")
	_grapple.visible = hook != null
	if hook == null:
		return
	if _off:
		_off.show_hook(hook)
	var glove = Game.equipped.get("glove")
	var gs := _sprite("res://assets/weapons/glove_%s.png" % (glove.type if glove != null else "leather"))
	if glove != null:
		_rust(gs, glove)
	gs.position = Vector2(-24, -24)
	_grapple.add_child(gs)
	_hook_sprite = _sprite("res://assets/weapons/icons/hook_%s.png" % hook.type)
	_rust(_hook_sprite, hook)
	_hook_sprite.position = Vector2(-10, -32)
	_grapple.add_child(_hook_sprite)


## Where the grapple rope leaves the 3D launcher, as a screen fraction (null: no 3D arm shown).
func rope_eye_frac():
	return _off.rope_eye_frac() if _off and _use3d else null


## The 3D launcher's docked hook, for the hook flying in the world: [MeshInstance3D, eye offset] or [].
func hook_model() -> Array:
	return _off.hook_model() if _off else []


## The hook has left the launcher (chain out) or come back.
func set_hook_out(out: bool) -> void:
	if out and not _hook_out:
		_fire_k = 1.0
		acts.play("fire")
	elif _hook_out and not out:
		acts.play("dock")
	_hook_out = out
	if _hook_sprite and is_instance_valid(_hook_sprite):
		_hook_sprite.visible = not out


func set_block(on: bool) -> void:
	_block = on


## A hit landed on the raised shield (perfect = flash bright).
func shield_hit(perfect: bool) -> void:
	_shield_hit = 1.0
	if _block:
		acts.play("perfect" if perfect else "hit")
	_shield.modulate = Color(1.8, 2.0, 2.2) if perfect else Color(1.25, 1.2, 1.15)
	if perfect:
		_flash = 1.0


func bash() -> void:
	_bash_k = 1.0
	_flash = 1.0
	acts.play("bash")


## Re-assemble the sprite from the equipped parts.
func rebuild() -> void:
	if swinging:
		return
	for c in _weapon.get_children():
		c.queue_free()
	var head: Dictionary = Game.equipped.head
	var haft: Dictionary = Game.equipped.haft
	_weapon.rotation = _idle_rot()
	var hlen: int = HAFT_LEN[haft.type]
	var grip_y := float(hlen - 14)
	var hm: Dictionary = HEAD_META[head.type]

	var haft_s := _sprite(ItemDB.sprite_path(haft))
	haft_s.position = Vector2(-6, -grip_y)
	_rust(haft_s, haft)
	var head_s := _sprite(ItemDB.sprite_path(head))
	_rust(head_s, head)
	head_s.position = Vector2(-hm.attach.x, -grip_y - hm.attach.y + 4)
	var head_h := float(head_s.texture.get_height())
	_blade_a = head_s.position + Vector2(0.5, head_h * 0.15)
	_blade_b = head_s.position + Vector2(0.5, head_h * 0.85)
	_weapon.add_child(haft_s)
	_weapon.add_child(head_s)
	var gem = Game.equipped.get("gem")
	if gem != null:
		var g := _sprite(ItemDB.sprite_path(gem))
		g.position = head_s.position + hm.socket - GEM_SIZE * 0.5
		_weapon.add_child(g)
	# Legendary/Epic parts shimmer slightly brighter
	var best: int = maxi(head.rarity, haft.rarity)
	_weapon.modulate = Color(1, 1, 1) * (1.0 + 0.06 * maxi(best - 2, 0))
	_use3d = Weapon3D.supports(head.type)
	_w3d_rect.visible = _use3d
	_w3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _use3d else SubViewport.UPDATE_DISABLED
	if _use3d:
		_w3d.assemble(head, haft, gem, Game.equipped.get("pommel"))
		if _off:
			_off.set_class(Game.player_class)
			_off.fit_hand(head.type)
		for c in _weapon.get_children():
			c.visible = false


## The combo-pose x (grip offset) at which the grip sits in the middle of the screen
## (during combos the rig has no rest offset).
func pose_centre_x() -> float:
	return 240.0 - (_screen().x + CORNER_OFFSET.x)


## The resting weapon's grip offset for this head (combos blend from and back to it).
func rest_offset() -> Vector2:
	return _rest()[0] + (REST_LIFT if _off else Vector2.ZERO)


func _rest() -> Array:
	return HEAD_REST.get(Game.equipped.head.type, [Vector2.ZERO, 1.0])


func _idle_rot() -> float:
	var head_type: String = Game.equipped.head.type
	return IDLE_ROT + deg_to_rad(HEAD_IDLE_TILT.get(head_type, 0.0))


## Rusted parts look it.
func _rust(s: Sprite2D, it) -> void:
	if it != null and it.get("rusted", false):
		s.modulate = ItemDB.RUST_TINT


func _sprite(path: String) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = load(path)
	s.centered = false
	return s


## Called by the player each frame for walk bob.
func set_motion(horizontal_speed: float, on_floor: bool) -> void:
	_speed = horizontal_speed if on_floor else 0.0


func kick(amount: float = 1.0) -> void:
	_kick = maxf(_kick, amount)


## A Glance: the weapon recoils against the swing's screen direction and settles back over
## BOUNCE_TIME (a fixed curve, so it behaves the same at any frame rate).
const BOUNCE_PX := 9.0
const BOUNCE_TIME := 0.22
var _bounce := Vector2.ZERO
var _bounce_dir := Vector2.ZERO
var _bounce_t := BOUNCE_TIME
func glance_bounce(swing_dir: Vector2) -> void:
	if swing_dir.length() < 0.01:
		swing_dir = Vector2(0, -1)
	_bounce_dir = -swing_dir.normalized()
	_bounce_t = 0.0


func _process(delta: float) -> void:
	if not _combo and _rel_k < 1.0:      # letting go of a swing that was cut short
		_rel_k = minf(_rel_k + delta / RETURN_TIME, 1.0)
		_track_w = _rel_w * (1.0 - _rel_k * _rel_k * (3.0 - 2.0 * _rel_k))
	_climb_t += delta
	if HandMotion.on:
		_step_acts(delta)
	elif _w_wait or _o_wait >= 0.0:       # switched off halfway
		_w_wait = false
		_o_wait = -1.0
		rebuild()
		_rebuild_off()
	_process_main(delta)
	_process_flask(delta)
	_move_hands(delta)
	_update_3d()
	_sample_trail(delta)
	skills.step(delta, get_parent() as Player)


## The hands trail the body (HandMotion). Not the weapon hand while it swings, nor a shield held up in a block.
func _move_hands(delta: float) -> void:
	var p := get_parent() as Player
	if p == null or p.head == null or p.camera == null:
		return
	motion.step(delta, p.head.global_rotation.y, p.camera.rotation.x, p.velocity, p.is_on_floor(), Player.RUN_SPEED,
			Game.equipped.head.type, _combo or swinging or _meteor_up, climb_k() > 0.0)
	_rig.position += motion.weapon.pos * motion.weapon_k
	var o := motion.off.pos * lerpf(1.0, 0.4, _block_k)
	_shield.position += o
	_grapple.position += o
	_staff.position += o
	if HandMotion.on:
		var a := acts.out
		_rig.position += Vector2(a[HandActs.WX], a[HandActs.WY]) * motion.weapon_k
		o = Vector2(a[HandActs.OX], a[HandActs.OY])
		_shield.position += o
		_grapple.position += o
		_staff.position += o


## The off-hand's own drive (a bash, a cast's thrust, the launcher's punch): 0..1, a little below as it recoils.
func _drive(was: float) -> float:
	return acts.out[HandActs.DRIVE] if HandMotion.on else was


## The 3D model follows the 2D pose: same grip point, roll, size and wrist turn.
func _update_3d() -> void:
	if not _use3d:
		return
	var real := get_viewport().get_visible_rect().size
	var k := scale.x
	if _w3d.size != Vector2i(real):
		_w3d.size = Vector2i(real)
	_w3d_rect.position = Vector2.ZERO
	_w3d_rect.size = real / k
	_w3d_rect.modulate = _weapon.modulate * skills.fade()
	var swing := rad_to_deg(_weapon.rotation - _idle_rot())
	var mk := motion.weapon_k
	var aw := Vector2(acts.out[HandActs.WROLL], acts.out[HandActs.WSIZE]) if HandMotion.on else Vector2.ZERO
	_w3d.pose((_rig.position + _weapon.position) * k, -_weapon.rotation - deg_to_rad(motion.weapon.roll + aw.x) * mk,
		absf(_weapon.scale.y) / WEAPON_SCALE * float(_rest()[1]) * (1.0 + (motion.weapon.size + aw.y) * mk), _facing, swing, _x3, _x_mix)
	var tw := _track_w if _combo or _rel_k < 1.0 else 0.0
	var fw := _from_w if _combo else 0.0
	# swings authored with the arm's joints: the arm rig is posed from them (blends run through the joints)
	var rig := _off != null and (tw > 0.0 or fw > 0.0) and (tw <= 0.0 or ArmRig.has_joints(_track)) \
			and (fw <= 0.0 or ArmRig.has_joints(_from_track))
	if rig:
		var q: Array = _off.pose_q() if tw < 1.0 or fw > 0.0 else ArmRig.REST   # the arm for the pose under the swing
		if fw > 0.0:
			q = ArmRig.mix(q, _kept_in_view(ArmRig.at(_from_track, _from_u), _view_from, _view_from_next), fw)
		if tw > 0.0:
			var qt := _kept_in_view(ArmRig.at(_track, _track_u), _view_k, _view_next)
			qt = _raised(qt, _rise_k)
			q = ArmRig.carry(q, qt, tw) if _carry else ArmRig.mix(q, qt, tw)
			if _rear_k > 0.0 and _rear_q.size() >= 7:
				q = ArmRig.mix(q, _rear_q, _rear_k * tw)
		# an authored swing moves the weapon through real depth: the 2D pose's own swell and shrink would push the head
		# off the swing's line (and bend its trail), so it fades out with the swing's weight
		var flat := WEAPON_SCALE / maxf(absf(_weapon.scale.y), 0.001)
		_off.pose_rig(q, lerpf(1.0, flat, clampf(maxf(tw, fw), 0.0, 1.0)))
	elif tw > 0.0 or fw > 0.0:
		var sc := _w3d.pivot.basis.get_scale().x
		var pos := _w3d.pivot.position
		var q := _w3d.pivot.basis.orthonormalized().get_rotation_quaternion()
		if fw > 0.0:                # start from the last swing (where it left off) rather than the pose
			var fk := track_eval(_from_track, _from_u)
			pos = pos.lerp(fk[0], fw)
			q = q.slerp((fk[1] as Basis).get_rotation_quaternion(), fw)
		if tw > 0.0:
			var tk := _track_at(_track_u)
			pos = pos.lerp(tk[0], tw)
			q = q.slerp((tk[1] as Basis).get_rotation_quaternion(), tw)
		_w3d.pivot.position = pos
		_w3d.pivot.basis = Basis(q).scaled(Vector3.ONE * sc)
	if _off:
		if not rig:
			_off.pose_hand(not (swinging or _combo))
		# the 3D off-hand rides on the (hidden) sprites' motion
		if _off.has_shield:
			_shield.visible = false
			var kb := _guard_k()
			_off.pose_shield((_shield.position + SHIELD_3D_CARRY.lerp(SHIELD_3D_BLOCK, kb)) * k, kb,
				_drive(sin(_bash_k * PI)), _flash)
		var arm := _off.has_arm and Game.equipped.get("hook") != null     # the launcher needs a hook
		_off.set_arm_visible(arm)
		if arm:
			_grapple.visible = false
			_off.pose_arm((_grapple.position + ARM_3D) * k, _drive(sin(_fire_k * PI * 0.5)), _hook_out, _arm_bob, 1.0 - _arm_ready)
		if _off.has_staff:
			_staff.visible = false
			var ck := _drive(sin(_cast_k * PI * 0.5))
			_off.pose_staff((_staff.position - Vector2(30, -22) * ck + STAFF_3D) * k, ck,
				0.8 + 0.15 * sin(Time.get_ticks_msec() * 0.006), _spell_c)
		if HandMotion.on:
			_off.turn_off_hand(Vector3(acts.out[HandActs.RX], acts.out[HandActs.RY], acts.out[HandActs.RZ]), acts.out[HandActs.NEAR])
		_off.pose_climb(climb_k(), _climb_t / maxf(_climb_len, 0.01), _climb_lip, _climb_fwd, (get_parent() as Player).camera)


# ---------------- mantle ----------------
var _climb_t := 9.0             # since the hand went up
var _climb_len := 0.0           # how long the haul lasts
var _climb_lip := Vector3.ZERO  # where on the ledge (world)
var _climb_fwd := Vector3.FORWARD
const CLIMB_IN := 0.07          # the hand is there at once...
const CLIMB_OFF := 0.8          # ... holds until this far through the haul...
const CLIMB_OUT := 0.22         # ... and comes back down
const CLIMB_SIDE := 0.2         # m left of the way you go

## The left hand goes onto the ledge (Player's mantle): its edge ahead of you, the way over it, how long, how high.
func climb(lip: Vector3, fwd: Vector3, time: float, _rise: float) -> void:
	_climb_t = 0.0
	_climb_len = time
	_climb_fwd = fwd
	_climb_lip = lip - fwd.cross(Vector3.UP) * CLIMB_SIDE


## How much of the arm is on the ledge (0..1).
func climb_k() -> float:
	var off := _climb_len * CLIMB_OFF
	if _climb_t < off:
		return smoothstep(0.0, CLIMB_IN, _climb_t)
	return 1.0 - smoothstep(0.0, CLIMB_OUT, _climb_t - off)


# ---------------- flask (Q) ----------------
const Flask3D := preload("res://scripts/Player/flask_3d.gd")
var _flask: Flask3D
var _flask_up := false
var _flask_k := 0.0             # 0 = put away, 1 = raised
var _flask_hide := false        # flask fully up: the weapon and off-hand are hidden
var _drink_k := 0.0             # 0..1 through a swig
const FLASK_DROP := 200.0       # how far everything else sinks while the flask is up

var _crouch_k := 0.0
var _crouch_want := 0.0

## Sliding / crouching: the weapon dips and tilts so you can feel it.
func set_crouch(k: float) -> void:
	_crouch_want = k

## The player tells us each frame: is the flask raised, and how far through a drink.
func set_flask(up: bool, drink: float) -> void:
	_flask_up = up
	_drink_k = drink

func _process_flask(delta: float) -> void:
	_flask_k = move_toward(_flask_k, 1.0 if _flask_up else 0.0, delta * 6.0)
	var fl = Game.equipped.get("flask")
	var k := _flask_k * _flask_k * (3.0 - 2.0 * _flask_k)
	_flask.visible = k > 0.01 and fl != null
	# weapon and off-hand sink out of view while the flask is up
	_crouch_k = move_toward(_crouch_k, _crouch_want, delta * 6.0)
	# (the 3D weapon is taller than its old sprite, so it sinks twice as far, and leaves the view
	# altogether once the flask is fully up)
	var sink := Vector2(0, FLASK_DROP * k * (2.0 if _off else 1.0)) + Vector2(-14, 30) * _crouch_k
	_flask_hide = k > 0.97
	_w3d.pivot.visible = not _flask_hide
	if _off:
		_off.visible = not _flask_hide
	_rig.position += sink
	_shield.position += sink
	_grapple.position += sink
	_staff.position += sink
	# hauling yourself up a ledge: the left hand lets go of what it holds, and the weapon is kept low out of the way
	var ck := climb_k()
	if ck > 0.0:
		_rig.position += Vector2(34, 105) * ck * (0.25 if _combo else 1.0)
		_shield.position += Vector2(-40, 190) * ck
		_staff.position += Vector2(-60, 230) * ck
	# (built before it is first raised, so that never hitches; a swig drains the dose it drinks)
	_flask.build(fl, clampf((Game.potions - clampf(_drink_k, 0.0, 1.0)) / float(maxi(Game.max_potions(), 1)), 0.0, 1.0))
	if not _flask.visible:
		return
	var screen := _screen()
	var held := Vector2(screen.x * 0.64, screen.y - 64.0) + _bob * 0.6
	var mouth := Vector2(screen.x * 0.53, screen.y * 0.5)
	# a swig: up to the mouth and tipped back, then down again
	var sw := sin(clampf(_drink_k, 0.0, 1.0) * PI)
	_flask.pose((held.lerp(mouth, sw) + Vector2(0, (1.0 - k) * 180.0)) * scale.x, sw)


## The screen in the weapon's own units. The world renders finer than the HUD's 480x270
## (WorldView.RENDER_SCALE), so this layer is scaled up to match and all the poses and
## offsets stay in 480x270 pixels.
func _screen() -> Vector2:
	var real := get_viewport().get_visible_rect().size
	var k := maxf(real.y / 270.0, 1.0)
	if not is_equal_approx(scale.x, k):
		scale = Vector2(k, k)
	return real / k


func _process_main(delta: float) -> void:
	_t += delta * (1.0 + _speed * 0.9)
	var amp := clampf(_speed / 6.0, 0.0, 1.0)
	_bob = Vector2(sin(_t * 1.0) * 6.0, absf(cos(_t * 1.0)) * 5.0) * amp + Vector2(0, sin(_t * 0.35) * 1.5) * (0.0 if HandMotion.on else 1.0)
	_kick = move_toward(_kick, 0.0, delta * 6.0)
	var shake := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _kick * 3.0
	var still := 0.0 if HandMotion.on else 1.0       # HandActs has its own moves for these
	# glance bounce: out fast, then eased back to rest
	_bounce_t = minf(_bounce_t + delta, BOUNCE_TIME)
	var bu := _bounce_t / BOUNCE_TIME
	_bounce = _bounce_dir * BOUNCE_PX * sin(minf(bu * 3.0, 1.0) * PI * 0.5) * (1.0 - bu) * (1.0 - bu)
	var screen := _screen()
	_rig.position = screen + CORNER_OFFSET + (Vector2.ZERO if _combo else rest_offset()) + _bob + shake + _bounce
	# shield: carried face-out at your side; sweeps across and turns its back to you to block
	_block_k = move_toward(_block_k, 1.0 if _block else 0.0, delta * 8.0)
	_shield_hit = move_toward(_shield_hit, 0.0, delta * 5.0)
	_bash_k = move_toward(_bash_k, 0.0, delta * 4.0)
	_flash = move_toward(_flash, 0.0, delta * 3.5)
	_shield.modulate = _shield.modulate.lerp(Color.WHITE, minf(1.0, delta * 8.0))
	var k := _guard_k()
	var sc: float = lerpf(SHIELD_SCALE, SHIELD_BLOCK_SCALE, k) + 0.3 * sin(_bash_k * PI)
	# turn: 0 deg = front faces you, 180 = back faces you
	var turn := lerpf(CARRY_TURN, 180.0, k)
	var fl := sin(_flash * PI * 0.5)
	turn = lerpf(turn, FLASH_TURN, fl)                     # bash / perfect block: show off the front
	var c := cos(deg_to_rad(turn))
	var show_front := c > 0.0
	_front.visible = show_front
	_back.visible = not show_front
	var width := maxf(absf(c), 0.06)
	var carry := Vector2(0, screen.y) + Vector2(SHIELD_CARRY.x, -SHIELD_CARRY.y) + Vector2(-_bob.x * 0.6, _bob.y)
	var raised := Vector2(screen.x * 0.5 - SHIELD_SIZE.x * sc * 0.42, screen.y - SHIELD_SIZE.y * sc * 0.36)
	_shield.position = carry.lerp(raised, k) + (Vector2(-5, 8) * _shield_hit + Vector2(0, -16) * sin(_bash_k * PI)) * still + shake
	_shield.rotation = lerpf(0.28, 0.03, k) - 0.06 * _shield_hit
	_shield.scale = Vector2(sc * width, sc)
	# the turned-away edge darkens a touch, so the turn reads as depth
	var shade := lerpf(0.72, 1.0, width)
	_front.modulate = Color(shade, shade, shade)
	_back.modulate = Color(shade, shade, shade)
	# grapple glove: punches toward the middle when the hook fires, eases back
	_fire_k = move_toward(_fire_k, 0.0, delta * 3.0)
	var fk := _drive(sin(_fire_k * PI * 0.5))
	# the launcher arm steps in tandem with the weapon (the same bob, a touch softer and a beat behind)
	_arm_bob = _arm_bob.lerp(_bob, minf(1.0, delta * 14.0))
	# at ease unless the grapple is in use: up fast when it fires, down slowly a moment after it comes back
	if _hook_out or _fire_k > 0.0:
		_arm_ready_t = ARM_READY_HOLD
	else:
		_arm_ready_t = maxf(_arm_ready_t - delta, 0.0)
	var up := _arm_ready_t > 0.0
	_arm_ready = move_toward(_arm_ready, 1.0 if up else 0.0, delta * (9.0 if up else 1.8))
	var relax := 1.0 - _arm_ready
	var rk := relax * relax * (3.0 - 2.0 * relax)
	var gpos := Vector2(0, screen.y) + Vector2(GLOVE_POS.x, GLOVE_POS.y) + _arm_bob * (0.85 + 0.5 * relax) + ARM_RELAX * rk
	_grapple.position = gpos + Vector2(28, -26) * fk + shake
	_grapple.rotation = 0.2 - 0.15 * fk
	_grapple.scale = Vector2.ONE * (GLOVE_SCALE + 0.25 * fk)
	# staff: leans in from the bottom-left, thrusts on a cast, tip pulses
	_cast_k = move_toward(_cast_k, 0.0, delta * 3.5)
	var ck := _drive(sin(_cast_k * PI * 0.5))
	var spos := Vector2(0, screen.y) + STAFF_POS + Vector2(-_bob.x * 0.6, _bob.y)
	_staff.position = spos + Vector2(30, -22) * ck + shake
	_staff.rotation = 0.38 - 0.22 * ck
	_staff.scale = Vector2.ONE * (STAFF_SCALE + 0.2 * ck)
	if _tip and is_instance_valid(_tip):
		_tip.scale = Vector2.ONE * (0.8 + 0.15 * sin(Time.get_ticks_msec() * 0.006) + 1.2 * ck)


## How far up the shield is.
func _guard_k() -> float:
	return acts.guard if HandMotion.on else _block_k * _block_k * (3.0 - 2.0 * _block_k)


## Plays the swing for the current head type. `speed` = attack speed multiplier.
func swing(speed: float) -> void:
	if swinging or _combo:
		return
	swinging = true
	var style: String = Game.stats.get("style", "chop")
	var data: Dictionary = SWINGS[style]
	var keys: Array = data["keys"]
	var whoosh := {"slam": "whoosh_heavy", "thrust": "whoosh_thrust"}.get(style, "whoosh_light") as String
	Sfx.play_later(whoosh, maxf(float(keys[0][0]) / maxf(speed, 0.1) - 0.11, 0.0), 0.0,
		clampf(sqrt(speed), 0.8, 1.25))
	var tw := create_tween()
	_swing_tw = tw
	for i in keys.size():
		var k: Array = keys[i]
		var dur: float = k[0] / maxf(speed, 0.1)
		var ease_type := Tween.EASE_OUT if i == data["strike"] else Tween.EASE_IN_OUT
		tw.tween_property(_weapon, "position", k[1], dur).set_trans(Tween.TRANS_QUAD).set_ease(ease_type)
		tw.parallel().tween_property(_weapon, "rotation", _idle_rot() + deg_to_rad(k[2]), dur).set_trans(Tween.TRANS_QUAD).set_ease(ease_type)
		tw.parallel().tween_property(_weapon, "scale", Vector2.ONE * k[3] * WEAPON_SCALE, dur)
		if i == data["strike"] - 1:
			tw.tween_callback(_show_smear.bind(data))
		if i == data["strike"]:
			tw.tween_callback(func(): impact.emit())
	tw.tween_callback(_end_swing)



# ---------------- combo-driven swings ----------------

## A MeleeCombo swing is starting (or chaining into its next step).
func combo_begin() -> void:
	if _swing_tw and _swing_tw.is_valid():
		_swing_tw.kill()
	swinging = true
	if not _combo:      # the rig stops adding the rest offset from here: the weapon carries it until the combo poses it
		_weapon.position += rest_offset()
	_combo = true


## The combo is over: back to idle.
## A dash or jump can cut a swing anywhere, so the weapon eases back to rest (RETURN_TIME)
## instead of snapping there.
func combo_end() -> void:
	# where it is now, in rest terms (at rest the rig gains this head's rest offset)
	var pos := _weapon.position - (rest_offset() if _combo else Vector2.ZERO)
	var rot := _weapon.rotation
	var size := absf(_weapon.scale.y)
	var fc := _facing
	_combo = false
	# an authored swing cut short (a dash, a jump, a primed special) is let go of over RETURN_TIME like the pose is,
	# not dropped: dropped, the arm jumped to rest in one frame. Until it has gone, the next swing can start from
	# it (combo_track, MeleeCombo._start_step)
	_rel_w = _track_w
	_rel_k = 0.0 if _track_w > 0.0 else 1.0
	_from_w = 0.0
	_trail_on = false
	swinging = false
	if _w_shown != _held_parts(WEAPON_PARTS):       # a new head ends the combo too: the old one is put away first
		_refit()
	elif not _w_wait:
		rebuild()
	_weapon.position = pos
	_weapon.rotation = rot
	_weapon.scale = Vector2.ONE * size
	_facing = fc
	if _swing_tw and _swing_tw.is_valid():
		_swing_tw.kill()
	_swing_tw = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_swing_tw.tween_property(_weapon, "position", Vector2.ZERO, RETURN_TIME)
	_swing_tw.tween_property(_weapon, "rotation", _idle_rot(), RETURN_TIME)
	_swing_tw.tween_property(_weapon, "scale", Vector2.ONE * WEAPON_SCALE, RETURN_TIME)
	_swing_tw.tween_property(self, "_facing", 1.0, RETURN_TIME)
	_swing_tw.tween_property(self, "_x3", Vector3(_x3.x, 0.0, 1.0), RETURN_TIME)
	_swing_tw.tween_property(self, "_x_mix", 0.0, RETURN_TIME)


## Pose from the combo. facing: 1 = as drawn, -1 = mirrored (blended through 0 it reads
## as the wrist turning). tremble: 0..1, the weapon shivers during hit-stop.
func set_combo_pose(pos: Vector2, rot_deg: float, sc: float, facing: float, tremble: float, extra: Array = []) -> void:
	if not _combo:
		return
	if extra.size() >= 3:               # 3D swing channels: lean into the scene, twist, depth
		_x3 = Vector3(extra[0], extra[1], extra[2])
		_x_mix = 1.0
	else:
		_x3 = Vector3(0.0, 0.0, 1.0)
		_x_mix = 0.0
	var ex: float = ARC_EXAGGERATE.get(Game.equipped.head.type, 1.0)
	var rest := rest_offset()
	pos = rest + (pos - rest) * ex      # about the resting grip: a swing starts exactly where the weapon rests
	rot_deg *= ex
	_facing = facing
	var shiver := Vector2.ZERO
	if tremble > 0.0:
		shiver = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 2.5 * tremble
	_weapon.position = pos + shiver
	_weapon.rotation = _idle_rot() + deg_to_rad(rot_deg)
	var fx := facing
	if absf(fx) < 0.12:
		fx = 0.12 * (1.0 if fx >= 0.0 else -1.0)      # never quite edge-on (it would vanish)
	_weapon.scale = Vector2(fx, 1.0) * sc * WEAPON_SCALE


## An authored 3D swing (keyframed in Blender, tools/models/swings): the weapon and arm follow it
## instead of the 2D pose, by weight w (the swing blends in from rest and back out on recovery).
## from_*: the authored swing this one was chained out of, and how much the blend starts from it
## (instead of from the pose) - so one swing carries straight on into the next.
func set_combo_track(track: Array, u: float, w: float, from_track: Array = [], from_u: float = 0.0,
		from_w: float = 0.0) -> void:
	_track = track
	_track_u = u
	_track_w = w if _combo and not track.is_empty() else 0.0
	_from_track = from_track
	_from_u = from_u
	_from_w = from_w if _combo and not from_track.is_empty() else 0.0


## The blend onto the authored swing is a carry from another swing's end to this one's cocked pose (MeleeCombo
## _chain_entry): the fist goes straight over, where blending joint by joint swung the weapon up and back down.
func set_combo_carry(on: bool) -> void:
	_carry = on


func combo_track() -> Array:
	return _track if _track_w > 0.0 and (_combo or _rel_k < 1.0) else []


func combo_track_u() -> float:
	return _track_u


func combo_track_w() -> float:
	return _track_w


## The track at u: [grip (camera space), weapon basis (unscaled), elbow (camera space)]. Smooth through the
## keys (Catmull-Rom positions, cubic quaternions), so the swing never eases to a stop at a key.
func _track_at(u: float) -> Array:
	return track_eval(_track, u)


## Between strikes the arm stays in sight (Drayton, Dec 29 2026): a swing's follow-through used to carry fist and axe
## right off the screen until the next wind-up brought them back, 0.4 s with nothing in your hand. Past the first
## number the nearer of fist and head slows down, and it never gets past the second. In half screen heights from the
## middle. `k` (MeleeCombo; moved over, wrist let go): 0 through the strike itself, so its path and what it hits are the
## swing as authored. The next wind-up blends from the settled arm (`from`).
const IN_VIEW := ["hatchet", "sickle", "maul", "pick", "spear"]
const VIEW_LOW := Vector2(0.74, 0.9)       # the fist
const VIEW_SIDE := Vector2(1.0, 1.35)      # the nearer of fist and head
const VIEW_RISE := Vector2(0.4, 0.68)      # a wind-up drawn back below the screen: the higher of fist and head
const VIEW_LOOSE := 0.8            # how far the wrist and forearm come back to how they are at rest
var _view_k := Vector2.ZERO
var _view_from := Vector2.ZERO
var _view_next := []        # the arm at the next strike's cock, and the same for the swing blended from
var _view_from_next := []
var _rise_k := 0.0          # how much a low wind-up is lifted into view


func set_combo_view(k: Vector2, from: Vector2, next: Array = []) -> void:
	if k == Vector2.ZERO and _view_k != Vector2.ZERO:
		_view_from_next = _view_next
	_view_k = k
	if k != Vector2.ZERO:
		_view_next = next
	_view_from = from


func set_combo_rise(k: float) -> void:
	_rise_k = k


func keeps_in_view() -> bool:
	return HandMotion.on and Game.equipped.head.type in IN_VIEW


func combo_view() -> Vector2:
	return _view_k


## The arm after a strike: the wrist lets go of the cut (the follow-throughs end with the forearm rolled right over,
## and the next cock turns it the other way: 150 deg in a quarter second, plain to see once the arm stays in sight),
## and shoulder and elbow alone bring the fist into view. A wrist that lifts the axe by itself looks broken (Drayton).
func _kept_in_view(q: Array, k: Vector2, next: Array) -> Array:
	if k == Vector2.ZERO or not keeps_in_view():
		return q
	q = q.duplicate()
	for j in [4, 5, 6]:
		var to := float(ArmRig.REST[j])
		if next.size() > j:          # never further than the next cock, or it would turn back again (the middle of the three)
			to = clampf(to, minf(float(q[j]), float(next[j])), maxf(float(q[j]), float(next[j])))
		q[j] = lerpf(float(q[j]), to, VIEW_LOOSE * k.y)
	var fist := ArmRig.pose(q).grip as Vector3
	var head := _head_at(q)
	var tf := tan(deg_to_rad(_w3d.cam.fov) * 0.5)
	var a := Vector2(fist.x, fist.y) / (maxf(-fist.z, 0.05) * tf)
	var b := head.x / (maxf(-head.z, 0.05) * tf)
	var by := Vector2(0.0, _over(-a.y, VIEW_LOW))
	if a.x > 0.0 and b > 0.0:
		by.x = -_over(minf(a.x, b), VIEW_SIDE)
	elif a.x < 0.0 and b < 0.0:
		by.x = _over(-maxf(a.x, b), VIEW_SIDE)
	by *= k.x * tf * maxf(-fist.z, 0.05)
	return ArmRig.reached(q, fist + Vector3(by.x, by.y, 0)) if by != Vector2.ZERO else q


## A strike drawn back low (the pick's pry, the spear's jab) sinks fist and head below the screen: the shoulder and
## elbow hold it up at the edge until it comes through.
func _raised(q: Array, k: float) -> Array:
	if k <= 0.0 or not keeps_in_view():
		return q
	var fist := ArmRig.pose(q).grip as Vector3
	var head := _head_at(q)
	var tf := tan(deg_to_rad(_w3d.cam.fov) * 0.5)
	var za := maxf(-fist.z, 0.05) * tf
	var zb := maxf(-head.z, 0.05) * tf
	var up := _over(minf(-fist.y / za, -head.y / zb), VIEW_RISE) * k * (za if fist.y / za > head.y / zb else zb)
	return ArmRig.reached(q, fist + Vector3(0, up, 0)) if up > 0.0 else q


## Where the weapon's head is with these joints (camera space).
func _head_at(q: Array) -> Vector3:
	var pz := ArmRig.pose(q)
	return (pz.grip as Vector3) + (pz.hand as Basis) * _off.weapon_turn(q).inverse() * (_w3d.strike_local() - Vector3(0, _off._hand_y, 0))


## How far v is over a soft limit (it slows from `soft.x` and never passes `soft.y`).
static func _over(v: float, soft: Vector2) -> float:
	if v <= soft.x:
		return 0.0
	var room := soft.y - soft.x
	return v - soft.x - room * (1.0 - exp(-(v - soft.x) / room))


## A held strike (a charge) rears back past its cocked pose: `q` is that arm (the swing's track "rear"), `k` how far.
func set_combo_rear(q: Array, k: float) -> void:
	_rear_q = q
	_rear_k = clampf(k, 0.0, 1.0)


## An authored swing at u: [grip (weapon-camera space), pivot basis, elbow]. Catmull-Rom through
## the keys (squad for the turn), so it flows through them without stopping.
static func track_eval(ks: Array, u: float) -> Array:
	var n := ks.size()
	var i := 0
	while i < n - 2 and u > float(ks[i + 1].t):
		i += 1
	var a: Dictionary = ks[i]
	var b: Dictionary = ks[i + 1]
	var pa: Dictionary = ks[maxi(i - 1, 0)]
	var pb: Dictionary = ks[mini(i + 2, n - 1)]
	var k := clampf((u - float(a.t)) / maxf(float(b.t) - float(a.t), 0.001), 0.0, 1.0)
	var q := [_track_basis(pa).get_rotation_quaternion(), _track_basis(a).get_rotation_quaternion(),
		_track_basis(b).get_rotation_quaternion(), _track_basis(pb).get_rotation_quaternion()]
	var r: Quaternion = (q[1] as Quaternion).spherical_cubic_interpolate(q[2], q[0], q[3], k)
	return [(a.grip as Vector3).cubic_interpolate(b.grip, pa.grip, pb.grip, k), Basis(r.normalized()),
		(a.elbow as Vector3).cubic_interpolate(b.elbow, pa.elbow, pb.elbow, k)]


## Where an authored swing puts the weapon's striking point at u, as view angles on the player's
## screen (deg: x right, y up), the same space the hit boxes use. The weapon layer has its own
## narrow camera, so the point is taken through it to the screen and back out through the player's.
func track_view(track: Array, u: float, point: int = Weapon3D.STRIKE_EDGE) -> Vector2:
	if not _use3d or _w3d == null or _w3d.cam == null or track.is_empty():
		return Vector2.ZERO
	var tk := track_eval(track, u)
	var c: Vector3 = (tk[0] as Vector3) + (tk[1] as Basis) * _w3d.strike_local(point)
	var tw := tan(deg_to_rad(_w3d.cam.fov) * 0.5)
	var pc := get_viewport().get_camera_3d()
	var tp := tan(deg_to_rad(pc.fov if pc else 75.0) * 0.5)
	var d := maxf(-c.z, 0.05)
	return Vector2(rad_to_deg(atan(c.x / d / tw * tp)), rad_to_deg(atan(c.y / d / tw * tp)))


static func _track_basis(key: Dictionary) -> Basis:
	var y := (key.axis as Vector3).normalized()      # along the haft, toward the head
	var x := (key.edge as Vector3)                   # the way the cutting edge faces
	x = (x - y * x.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


## perfect: the step was chained on the beat; its trail glows warm.
## special: a dash/slide/air/down step; its trail is cool opal and lingers a little longer.
func combo_trail(on: bool, perfect: bool = false, special: bool = false, milestone: bool = false, charged: bool = false, clean: bool = false) -> void:
	_trail_on = on
	if on:
		_trail.clear()
		var c: Color = Game.stats.get("gem_color", Color.WHITE)
		var tint := Color(1.0, 0.86, 0.55) if perfect else Color(1, 1, 1).lerp(c, 0.45)
		if special:
			tint = tint.lerp(Color(0.62, 0.9, 1.0), 0.5 if perfect else 0.75)
		if charged:
			tint = Color(1.0, 0.94, 0.74)             # a full hatchet charge: pale gold (opal means movement)
		if milestone:
			tint = Color(1.0, 0.7, 0.86)              # the strike that reaches a combo milestone: pink opal
		_trail.tint = tint
		_trail.keep = clean and Game.flawless_timing
		_trail.life = SwingTrail.LIFE * (1.6 if special or charged else 1.0)


## A Flawless hit (the `run`th this combo): opal flares over the weapon's head and fills the whole arc it just cut.
func flawless(run: int) -> void:
	_trail.flawless = minf(0.75 + 0.04 * run, 1.2)
	_trail.life = SwingTrail.LIFE * minf(2.5 + 0.2 * run, 5.0)
	_w3d.flash(minf(0.85 + 0.03 * run, 1.2))


func _sample_trail(delta: float) -> void:
	if _use3d and _w3d.looks:
		_w3d.looks.set_swinging(_trail_on)
	if _off and is_instance_valid(_off.looks):
		_off.looks.set_swinging(_bash_k > 0.0 or _cast_k > 0.0 or _fire_k > 0.0)
	if _trail_on and _use3d and not (keeps_in_view() and _view_k.y > 0.12):     # the cut, not the axe coming back up
		var b := _w3d.blade_screen()
		if b.size() == 2:
			var k := scale.x
			_trail.push(b[0] / k - _rig.position, b[1] / k - _rig.position)
	elif _trail_on and not _use3d:
		var xf := _weapon.transform
		_trail.push(xf * _blade_a, xf * _blade_b)
	_trail.age(delta)

# ---- Meteor Strike: raise the weapon overhead for the plunge, slam it down on landing ----

func meteor_raise() -> void:
	if _swing_tw and _swing_tw.is_valid():
		_swing_tw.kill()
	swinging = true
	_meteor_up = true
	var tw := create_tween()
	_swing_tw = tw
	tw.tween_property(_weapon, "position", Vector2(-20, -62), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_weapon, "rotation", _idle_rot() + deg_to_rad(16.0), 0.12)
	tw.parallel().tween_property(_weapon, "scale", Vector2.ONE * 1.15 * WEAPON_SCALE, 0.12)


## The landing: the weapon comes down hard, in time with the slam's damage.
func meteor_strike() -> void:
	if not _meteor_up:
		return
	_meteor_up = false
	if _swing_tw and _swing_tw.is_valid():
		_swing_tw.kill()
	var data: Dictionary = SWINGS["slam"]
	var keys: Array = data["keys"]
	var tw := create_tween()
	_swing_tw = tw
	tw.tween_property(_weapon, "position", keys[1][1] + Vector2(0, 10), 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_weapon, "rotation", _idle_rot() + deg_to_rad(-24.0), 0.05)
	tw.parallel().tween_property(_weapon, "scale", Vector2.ONE * 1.1 * WEAPON_SCALE, 0.05)
	_show_smear(data)
	kick(1.6)
	tw.tween_interval(0.12)
	tw.tween_property(_weapon, "position", Vector2.ZERO, 0.25).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(_weapon, "rotation", _idle_rot(), 0.25)
	tw.parallel().tween_property(_weapon, "scale", Vector2.ONE * WEAPON_SCALE, 0.25)
	tw.tween_callback(_end_swing)


## The plunge was cancelled (dash, void-out): lower the weapon.
func meteor_cancel() -> void:
	if not _meteor_up:
		return
	_meteor_up = false
	if _swing_tw and _swing_tw.is_valid():
		_swing_tw.kill()
	var tw := create_tween()
	_swing_tw = tw
	tw.tween_property(_weapon, "position", Vector2.ZERO, 0.15)
	tw.parallel().tween_property(_weapon, "rotation", _idle_rot(), 0.15)
	tw.parallel().tween_property(_weapon, "scale", Vector2.ONE * WEAPON_SCALE, 0.15)
	tw.tween_callback(_end_swing)


func _end_swing() -> void:
	swinging = false
	rebuild()


func _show_smear(data: Dictionary) -> void:
	_smear.texture = load("res://assets/weapons/smear_%s.png" % data["smear"])
	var strike_key: Array = data["keys"][data["strike"]]
	if data["smear"] == "thrust":
		_smear.position = strike_key[1] + Vector2(-70, -165) * WEAPON_SCALE   # speed lines ahead of the spear
	else:
		_smear.position = strike_key[1] - SMEAR_PIVOT * WEAPON_SCALE
	var c: Color = Game.stats.get("gem_color", Color.WHITE)
	_smear.modulate = Color(c.r, c.g, c.b, 0.9)
	_smear.visible = true
	var tw := create_tween()
	tw.tween_property(_smear, "modulate:a", 0.0, 0.18)
	tw.tween_callback(_smear.hide)


## The pale arc a fast swing leaves behind: a ribbon between the blade's top and bottom
## edge over the last few frames, fading from the newest sample to the oldest.
class SwingTrail extends Node2D:
	const LIFE := 0.1
	const KEEP := 0.35
	const OPAL := [Color(0.18, 0.78, 1.0), Color(0.55, 0.38, 1.0), Color(1.0, 0.32, 0.74), Color(0.2, 0.95, 0.7)]     # (HitSlash.OPAL_BANDS)
	var life := LIFE
	var tint := Color.WHITE
	var keep := false                # a clean click's swing: hold on to the whole arc, in case it lands Flawless...
	var flawless := 0.0              # ...and it did: opal, this strongly
	var _a: Array[Vector2] = []
	var _b: Array[Vector2] = []
	var _age: Array[float] = []

	func clear() -> void:
		_a.clear()
		_b.clear()
		_age.clear()
		flawless = 0.0
		queue_redraw()

	func push(a: Vector2, b: Vector2) -> void:
		if not _a.is_empty() and _a[-1].distance_to(a) < 0.5:
			return
		_a.append(a)
		_b.append(b)
		_age.append(0.0)

	func age(delta: float) -> void:
		for i in _age.size():
			_age[i] += delta
		while not _age.is_empty() and _age[0] > (maxf(life, KEEP) if keep and flawless <= 0.0 else life):
			_a.pop_front()
			_b.pop_front()
			_age.pop_front()
		queue_redraw()

	func _draw() -> void:
		for i in range(1, _a.size()):
			var k0 := maxf(1.0 - _age[i - 1] / life, 0.0)
			var k1 := maxf(1.0 - _age[i] / life, 0.0)
			if k1 <= 0.0:
				continue
			if flawless > 0.0:
				var c0 := _opal(i - 1)
				var c1 := _opal(i)
				var core0 := Color(c0.lerp(Color.WHITE, 0.45), minf(k0 * flawless, 1.0))
				var core1 := Color(c1.lerp(Color.WHITE, 0.45), minf(k1 * flawless, 1.0))
				c0.a = minf(0.6 * k0 * flawless, 1.0)
				c1.a = minf(0.6 * k1 * flawless, 1.0)
				_tri(_a[i - 1], _a[i], _b[i], core0, core1, c1)
				_tri(_a[i - 1], _b[i], _b[i - 1], core0, c1, c0)
				continue
			# newest samples brightest; the lower end of the edge a little softer
			var outer0 := Color(tint, 0.8 * k0 * k0)
			var outer1 := Color(tint, 0.8 * k1 * k1)
			var inner0 := Color(tint, 0.45 * k0 * k0)
			var inner1 := Color(tint, 0.45 * k1 * k1)
			# two triangles (a quad can twist when the blade turns fast, which won't triangulate)
			_tri(_a[i - 1], _a[i], _b[i], outer0, outer1, inner1)
			_tri(_a[i - 1], _b[i], _b[i - 1], outer0, inner1, inner0)

	func _opal(i: int) -> Color:
		var x := fposmod(i * 0.35 + _age[-1] * 5.0, 4.0)
		return (OPAL[int(x)] as Color).lerp(OPAL[(int(x) + 1) % 4], x - floorf(x))

	func _tri(p0: Vector2, p1: Vector2, p2: Vector2, c0: Color, c1: Color, c2: Color) -> void:
		if absf((p1 - p0).cross(p2 - p0)) < 0.5 or p0.distance_to(p1) > 220.0:
			return                                   # degenerate, or a jump across the screen
		draw_polygon(PackedVector2Array([p0, p1, p2]), PackedColorArray([c0, c1, c2]))
