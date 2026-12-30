extends SceneTree
## Every weapon head in its three looks, on a shaft of the same look, as held (Weapon3D.assemble), on one sheet.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/qa/weapon_sheet.gd   (QA_OUT=<file.png>)
## QA_ZOOM=1: the heads close up. QA_HAFT=<type>: all on that shaft. QA_NOGEM=1: empty settings.
## QA_HEAD=<type>: that head on each of the five shafts (with QA_ZOOM=haft, the shafts close up).
## Headless it only checks that every head, shaft and gem has its model in each look and that the hand is on the grip.
const W := 420
const H := 560
const GEMS := ["ruby", "sapphire", "emerald", "amethyst", "topaz", "malachite"]
const RAR := [0, 2, 4]
var _f := 0
var _bad := 0
var _views: Array = []


func _process(_d: float) -> bool:
	_f += 1
	if _f == 2:
		_check()
		if DisplayServer.get_name() != "headless":
			_build()
	if _f == 8:
		if not _views.is_empty():
			var sheet := Image.create(W * 5, H * 3, false, Image.FORMAT_RGBA8)
			sheet.fill(Color(0.23, 0.19, 0.17))
			for i in _views.size():
				var im: Image = _views[i].get_texture().get_image()
				im.convert(Image.FORMAT_RGBA8)
				sheet.blend_rect(im, Rect2i(0, 0, W, H), Vector2i(i % 5 * W, i / 5 * H))
			var out := OS.get_environment("QA_OUT")
			sheet.save_png(out if out != "" else "user://weapon_sheet.png")
		print("WEAPONS ", "FAILED" if _bad else "ALL PASS")
		quit(1 if _bad else 0)
	return false


func _ok(c: bool, what: String) -> void:
	if not c:
		_bad += 1
		print("WEAPONS FAIL ", what)


func _part(kind: String, type: String, rarity: int) -> Dictionary:
	return {"kind": kind, "type": type, "rarity": rarity, "affixes": [], "ilvl": 1}


func _check() -> void:
	var W3: Script = load("res://scripts/Player/weapon_3d.gd")
	var db: Script = load("res://scripts/Items/item_db.gd")
	var w = W3.new()
	root.add_child(w)
	for head: String in db.table_for("head"):
		for rarity: int in RAR:
			for haft: String in db.table_for("haft"):
				w.assemble(_part("head", head, rarity), _part("haft", haft, rarity), _part("gem", GEMS[rarity], 1))
				var name_ := "%s on %s, rarity %d" % [head, haft, rarity]
				_ok(w._blade_a != null and w._blade_b != null, name_ + ": the ends of its edge")
				var box: AABB = (w._model.get_child(0).get_child(0) as MeshInstance3D).mesh.get_aabb()
				_ok(box.position.y < -w._model.position.y - 0.05 and box.end.y > -w._model.position.y + 0.05, name_ + ": the hand on its shaft")
				var gems: Array = w._head.find_children("*_" + GEMS[rarity], "MeshInstance3D", true, false)
				_ok(not gems.is_empty(), name_ + ": its gem")
	for g: String in db.table_for("gem"):
		for shape: String in ["rough", "steel", "relic", "loose"]:
			var n: Node = W3.piece("gems", shape + "_" + g)
			_ok(n != null, "%s in the %s setting" % [g, shape])
			if n:
				n.free()
	w.queue_free()


func _build() -> void:
	var W3: Script = load("res://scripts/Player/weapon_3d.gd")
	var hafts := ["wood", "bone", "iron", "crystal", "long"]
	var k := 0
	for r in 3:
		for i in 5:
			var head: String = ["hatchet", "pick", "maul", "spear", "sickle"][i] if OS.get_environment("QA_HEAD") == "" else OS.get_environment("QA_HEAD")
			var w = W3.new()
			root.add_child(w)
			w.size = Vector2i(W, H)
			var haft: String = hafts[(k + r) % 5 if OS.get_environment("QA_HEAD") == "" else i] if OS.get_environment("QA_HAFT") == "" else OS.get_environment("QA_HAFT")
			w.assemble(_part("head", head, RAR[r]), _part("haft", haft, RAR[r]), _part("gem", GEMS[k % 6], 1) if OS.get_environment("QA_NOGEM") == "" else null)
			w._model.position = Vector3.ZERO
			w.pivot.basis = Basis(Vector3.BACK, 0.2) * Basis(Vector3.RIGHT, -0.15) * Basis(Vector3.UP, deg_to_rad(200.0))
			w.pivot.position = Vector3(0.06, {"sickle": -0.1, "maul": 0.0, "spear": 0.12}.get(head, 0.1), {"spear": -1.75, "sickle": -1.1}.get(head, -1.35))
			if OS.get_environment("QA_ZOOM") != "":
				w.pivot.position = {"hatchet": Vector3(0.075, -0.075, -0.62), "pick": Vector3(0.07, -0.08, -0.68), "maul": Vector3(0.045, -0.235, -0.62),
						"spear": Vector3(0.04, -0.2, -0.62), "sickle": Vector3(0.075, -0.2, -0.78)}[head]
			if OS.get_environment("QA_ZOOM") == "haft":
				w.pivot.position = Vector3(-0.045, 0.20, -0.80)
			_views.append(w)
			k += 1
