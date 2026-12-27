extends Node3D
## Wall torch: animated flame sprite + flickering light.

@export var frames: int = 4
@export var fps: float = 9.0
@export var base_energy: float = 1.4

const DIM := 0.75                # trial (Drayton, Dec 23 2026: "reduce torchlight by 25% just to see"); 1.0 undoes it

var _t := 0.0

@onready var sprite: Sprite3D = $Sprite3D
@onready var light: OmniLight3D = $OmniLight3D

func _ready() -> void:
	_t = randf() * 10.0
	# A flame gives light, not shade; as a caster, each new frame of it made every light in reach redraw its shadows.
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(delta: float) -> void:
	_t += delta
	sprite.frame = int(_t * fps) % frames
	light.light_energy = (base_energy + sin(_t * 11.0) * 0.12 + sin(_t * 23.0) * 0.08) * DIM
