extends Area3D
## The Opal Mirror: the exit to the next floor. It appears, awake, in the room where the
## floor's last enemy died (`Dungeon._full_clear`, `arrive`). On the old grid floors it
## stands in the exit room and stays dormant until then; entering it while
## dormant just shows how many are left. Get close (within ~2 m) and press Interact (E):
## emits `entered` then.

signal entered

@export var frames: int = 6
@export var fps: float = 10.0

var awake := false
var _t := 0.0
var _inside := false

@onready var sprite: Sprite3D = $Sprite3D
@onready var light: OmniLight3D = $OmniLight3D

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_apply_look()

func set_awake(v: bool) -> void:
	if v and not awake:
		Sfx.play("mirror_awaken")
	awake = v
	_apply_look()
	if _inside:
		_show_prompt()
	if awake:
		FX.burst(get_parent(), global_position + Vector3.UP * 1.4, Color(0.8, 0.6, 1.0), 40, 5.0, 0.2)

## Appear awake: a sliver of light that opens into the mirror.
func arrive() -> void:
	set_awake(true)
	sprite.scale = Vector3(0.03, 1.0, 1.0)
	create_tween().tween_property(sprite, "scale", Vector3.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _apply_look() -> void:
	sprite.modulate = Color.WHITE if awake else Color(0.35, 0.33, 0.45)

func _process(delta: float) -> void:
	if _inside and not get_tree().paused and Input.is_action_just_pressed("interact"):
		Sfx.play("mirror_enter" if awake else "mirror_slumber")
		entered.emit()
	_t += delta * (1.0 if awake else 0.25)
	sprite.frame = int(_t * fps) % frames
	light.light_energy = (1.6 + sin(_t * 4.0) * 0.3) if awake else 0.35

func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		_inside = true
		_show_prompt()

func _on_body_exited(body: Node3D) -> void:
	if body is Player:
		_inside = false
		get_tree().call_group("HUD", "set_prompt", "")

func _show_prompt() -> void:
	var k := Game.key_name("interact")
	get_tree().call_group("HUD", "set_prompt", ("%s  Step through the mirror" % k) if awake else ("%s  The mirror slumbers" % k))
