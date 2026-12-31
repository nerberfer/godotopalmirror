extends Node3D
## Gets ready, while a floor loads, what a fight would otherwise build or compile the first time it shows, each a hitch of 10 to 80 ms
## (Drayton, Dec 27 2026: "bad lag spikes with the new look ... during fights mostly"): the pieces of the enemies' rings, the models of
## what can drop, the Exposed light and the kill glow on each kind of enemy, the particles, blood and kill sparks.
## The nodes are hidden (Godot readies a node's shaders when it enters the tree, seen or not) and go again after FRAMES.
## No class_name on purpose: its user preloads it.

const WareModel := preload("res://scripts/World/ware_model.gd")
const CoinModel := preload("res://scripts/World/coin_model.gd")
const FRAMES := 8

static var _wares := {}            # items whose models are read

var _left := FRAMES
var _copies: Array = []


## Call once the floor's enemies stand.
static func run(floor_: Node3D) -> void:
	await Game.loading.breathe(0.92)
	await stock()                                    # (first: the node below goes again after FRAMES, however long this takes)
	var w := new()
	w.visible = false
	w.process_mode = PROCESS_MODE_ALWAYS             # (under the loading screen the tree is paused)
	floor_.add_child(w)
	w._fill()


## The models of what can drop; `just_one`: the next of them, false once all are read (the title screen does some while it waits, so a
## first run's floor is up the sooner).
static func stock(just_one := false) -> bool:
	var kinds := ItemDB.drop_kinds().keys()
	kinds.append("potion")
	for kind: String in kinds:
		for type: String in (ItemDB.table_for(kind).keys() if kind != "potion" else [""]):
			for rarity: int in ([0, 1, 3] if kind in ItemDB.LOOKED else [0]):     # (one of each look)
				var which := "%s %s %d" % [kind, type, rarity]
				if _wares.has(which):
					continue
				_wares[which] = true
				WareModel.loose(kind, type, rarity).free()   # (its scene and outline stay: Weapon3D.stocked)
				if just_one:
					return true
				await Game.loading.breathe()
	return false


func _fill() -> void:
	GeodeRing.meshes_of(GeodeRing.PIECES)
	for style in [FX.STREAK, FX.PUFF, FX.GRAIN]:
		var p := CPUParticles3D.new()
		FX.shape(p, style, 0.1)
		p.emitting = false
		add_child(p)
	add_child(CoinModel.build())
	var drops := MultiMesh.new()                    # (as BloodSpray._update_splats has them)
	drops.transform_format = MultiMesh.TRANSFORM_3D
	drops.use_colors = true
	drops.mesh = BloodSpray._get_splat_mesh()
	drops.instance_count = 1
	var blood := MultiMeshInstance3D.new()
	blood.multimesh = drops
	add_child(blood)
	add_child(KillBurst._quad(0.1, Color.WHITE, KillBurst._soft()))
	add_child(KillBurst._quad(0.1, Color.WHITE, KillBurst._spark()))
	if Game.stats.grapple:                          # what the attacks only the hook clears put on the floor (HookOnly)
		for m: Material in [SinkHole.skin(), SporeFlood.skin(), Quake.skin()]:
			var q := MeshInstance3D.new()
			q.mesh = QuadMesh.new()
			q.material_override = m
			add_child(q)
	var seen := {}
	for n in get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e and e.looks and not seen.has(e.scene_file_path):
			seen[e.scene_file_path] = true
			_copies += e.looks.warm()


func _process(_delta: float) -> void:
	_left -= 1
	if _left <= 0:
		for n in _copies:
			if is_instance_valid(n):
				(n as Node).queue_free()
		queue_free()
