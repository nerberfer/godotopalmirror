class_name HubRack
extends Node3D
## The hub's weapon rack (Drayton, Dec 24 2026: "there should be a weapon rack as well"): every weapon there is, by the training
## dummy. Look at one and Interact takes it, on the class's own shaft; the one you held goes back. Only for the hall: a run
## starts with the class's own weapon (Game.new_run).

const WareModel := preload("res://scripts/World/ware_model.gd")
const ARMS := [["hatchet", "iron"], ["maul", "wood"], ["spear", "long"], ["sickle", "bone"], ["pick", "iron"]]
const APART := 0.66
const REACH := 3.0               # m in front of it you can take one from
const AIM := 0.35                # rad off your view a weapon may be

var wood: Material
var inside := false
var pick := ""                   # the head you are looking at
var _arms := {}                  # head -> its model
var _tag: ReadableLabel


func _ready() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sd: float in [-1.0, 1.0]:
		_plank(st, Vector3(sd * 1.75, 0.85, 0), Vector3(0.14, 1.7, 0.14))
		_plank(st, Vector3(sd * 1.75, 0.07, 0.25), Vector3(0.18, 0.14, 0.9))
	for y: float in [0.45, 1.45]:
		_plank(st, Vector3(0, y, 0), Vector3(3.6, 0.12, 0.12))
	_plank(st, Vector3(0, 0.08, 0.42), Vector3(3.6, 0.1, 0.3))
	var frame := MeshInstance3D.new()
	frame.mesh = st.commit()
	frame.material_override = wood
	add_child(frame)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.7, 1.8, 0.7)
	cs.shape = box
	cs.position = Vector3(0, 0.9, 0.2)
	body.add_child(cs)
	add_child(body)
	for k in ARMS.size():
		_hang(ARMS[k][0], ARMS[k][1], (k - (ARMS.size() - 1) * 0.5) * APART)
	_tag = ReadableLabel.new()
	_tag.font_size = 12
	_tag.color = Color(1.0, 0.85, 0.4)
	_tag.show_within = 16.0
	_tag.full_size_at = 5.0
	add_child(_tag)
	_say("")
	show_taken()


func _plank(st: SurfaceTool, at: Vector3, size: Vector3) -> void:
	RuinBlocks.block(st, Transform3D(Basis(), at), size)


## One weapon leaning in the rack, a little larger than life.
func _hang(head: String, haft: String, x: float) -> void:
	var w := WareModel.weapon(head, haft)
	var tall := 0.0
	for mi: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = WareModel._within(w, mi) * mi.mesh.get_aabb()
		tall = maxf(tall, maxf(b.end.y, -b.position.y) * 2.0)
	var k := clampf((2.4 if head == "spear" else 1.9) / tall, 1.0, 1.9)
	add_child(w)
	w.transform = Transform3D(Basis(Vector3.RIGHT, -0.14) * Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3.ONE * k),
			Vector3(x, 0.12 + tall * k * 0.5, 0.24))
	_arms[head] = w


## The weapon you hold has left the rack; the others lean in it.
func show_taken() -> void:
	for head: String in _arms:
		(_arms[head] as Node3D).visible = head != Game.equipped.head.type
	pick = ""


func take(head: String) -> void:
	var item: Dictionary = ItemDB.starting_kit(Game.player_class).head
	item.type = head
	Game.equipped.head = item
	Game.recalc()
	Game.inventory_changed.emit()
	Sfx.play("equip")
	show_taken()


func _process(_delta: float) -> void:
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null or get_tree().paused:
		return
	var at := to_local(p.global_position)
	inside = absf(at.x) < 2.4 and at.z > 0.0 and at.z < REACH
	_say(_looked_at(p.camera) if inside else "")
	if pick != "" and Input.is_action_just_pressed("interact"):
		take(pick)


## The weapon nearest the middle of your view, "" if none is close to it.
func _looked_at(cam: Camera3D) -> String:
	var best := AIM
	var out := ""
	for head: String in _arms:
		var w: Node3D = _arms[head]
		if not w.visible:
			continue
		var to := to_global(Vector3(w.position.x, 1.2, w.position.z)) - cam.global_position
		var ahead := -cam.global_basis.z
		var off := Vector2(to.x, to.z).angle_to(Vector2(ahead.x, ahead.z))
		if absf(off) < best:
			best = absf(off)
			out = head
	return out


func _say(head: String) -> void:
	pick = head
	if head == "":
		_tag.text = "Weapons"
		_tag.position = Vector3(0, 2.75, 0.2)
	else:
		_tag.text = "%s  Take the %s" % [Game.key_name("interact"), ItemDB.HEADS[head].name]
		_tag.position = Vector3((_arms[head] as Node3D).position.x, 2.75, 0.2)
