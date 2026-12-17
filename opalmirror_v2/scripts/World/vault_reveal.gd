extends Node
## Vault: a set of hidden ledges that appear when something triggers them.
##   Arcanist rune: shoot the rune and the ledges appear for `duration` seconds.
##   Guardian turret: reflect a bolt back into it and they appear for good (duration 0).
## The ledges are plain bodies built by JumpPuzzle; this only switches them on and off.

var bodies: Array = []          # StaticBody3D ledges (and their glow bands as children)
var duration := 4.0             # 0 = stay forever once revealed
var color := Color(0.8, 0.55, 1.0)
var _t := 0.0
var _on := false


func _ready() -> void:
	_apply(false)


func trigger() -> void:
	if _on and duration <= 0.0:
		return
	_t = duration
	if not _on:
		_apply(true)
		for b in bodies:
			if is_instance_valid(b):
				FX.burst(get_parent(), (b as Node3D).global_position, color, 10, 2.5)


func _physics_process(delta: float) -> void:
	if not _on or duration <= 0.0:
		return
	_t -= delta
	# blink for the last second so you know they're going
	var warn := _t < 1.0 and int(_t * 8.0) % 2 == 0
	for b in bodies:
		if is_instance_valid(b):
			for c in (b as Node).get_children():
				if c is MeshInstance3D:
					(c as MeshInstance3D).transparency = 0.6 if warn else 0.0
	if _t <= 0.0:
		_apply(false)


func _apply(on: bool) -> void:
	_on = on
	for b in bodies:
		if not is_instance_valid(b):
			continue
		for c in (b as Node).get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred("disabled", not on)
			elif c is MeshInstance3D:
				(c as MeshInstance3D).transparency = 0.0 if on else 0.85
