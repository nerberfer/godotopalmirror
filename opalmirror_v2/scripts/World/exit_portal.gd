extends Area3D
## The Opal Mirror: the exit to the next floor. It appears in the room where the floor's last
## enemy died (`Dungeon._full_clear`, `arrive`), asleep until you open the clear chest beside it
## (Drayton, Dec 22 2026). On the old grid floors it stands in the exit room from the start;
## trying it while it sleeps says what it is waiting for. Get close (within ~2 m) and press Interact (E):
## emits `entered` then.

signal entered

@export var frames: int = 6
@export var fps: float = 10.0

var awake := false
var waits_for_chest := false     # the floor is cleared: only the chest is left to open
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

## Appear, still asleep: a sliver that opens into the mirror.
func arrive() -> void:
	FX.burst(get_parent(), global_position + Vector3.UP * 1.4, Color(0.8, 0.6, 1.0), 16, 3.0, 0.2)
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
	get_tree().call_group("HUD", "set_prompt", ("%s  Step through the mirror" % k) if awake else (
			("Open the chest to wake the mirror") if waits_for_chest else ("%s  The mirror slumbers" % k)))
