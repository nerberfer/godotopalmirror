extends StaticBody3D
## Vault switch body. Two kinds:
##   "rune"   (Arcanist) - any player bolt that hits it triggers `reveal`.
##   "turret" (Guardian) - fires bolts along `aim` every `period` s that knock you off
##            ledges unless you block them; a bolt reflected back into it (Mirror
##            emblem) breaks it and triggers `reveal` for good.
## "crack" (Guardian) - a cracked wall: a shield bash breaks it.

const BOLT_SCENE := preload("res://scenes/enemies/projectiles/bolt.tscn")

var kind := "rune"
var reveal: Node = null          # vault_reveal.gd
var aim := Vector3.FORWARD
var period := 1.4
var bolt_speed := 11.0
var bolt_knock := 9.0            # blocking cuts it to 30% (Player)
var color := Color(0.8, 0.55, 1.0)
var _t := 0.0
var _dead := false


func _ready() -> void:
	_t = randf() * period
	if kind == "crack":
		add_to_group("BashBreak")


func _physics_process(delta: float) -> void:
	if kind != "turret" or _dead:
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = period
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	if p == null or p.global_position.distance_to(global_position) > 22.0:
		return        # only fire while you're in the vault and close
	var b = BOLT_SCENE.instantiate()
	get_parent().add_child(b)
	b.global_position = global_position + aim * 0.7
	b.launch(aim * bolt_speed, 3.0, self, 0.0, 0.0, 0.0, 3.0)
	b.set("knock", bolt_knock)


## Arcanist bolt hit (PlayerBolt).
func rune_hit() -> void:
	if kind == "rune" and reveal != null:
		reveal.call("trigger")
		FX.burst(get_parent(), global_position, color, 12, 3.0)


## A reflected enemy bolt hit us (projectile.gd).
func reflected_hit() -> void:
	if kind != "turret" or _dead:
		return
	_dead = true
	FX.burst(get_parent(), global_position, color, 24, 4.0)
	for c in get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).transparency = 0.7
	if reveal != null:
		reveal.call("trigger")


## Shield bash (Player).
func bash_break() -> void:
	if kind != "crack" or _dead:
		return
	_dead = true
	FX.debris(get_parent(), global_position, Color(0.6, 0.55, 0.5), 30, 4.5)
	queue_free()
