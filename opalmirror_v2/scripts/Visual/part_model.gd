extends RefCounted
## A named part's own model (Drayton, Dec 30 2026: "i'd like the parts to have visuals that represent the effect in some way and the
## higher rarity ones should look cooler and cooler"; notes/parts.md "Looks"). assets/models/parts/<part id>.glb, laid out like the
## plain model it stands in for; a part without one wears its base type's. Two things a .glb may ask for by name:
##   an animation called "idle" loops by itself;
##   a material called "fx_<name>" is drawn with res://shaders/parts/<name>.gdshader instead (it may take the material's
##   picture and colour as `albedo_tex` and `albedo`), and a mesh whose first material is one has no black line.
## A shaft's file has one node per weapon family ("maul", "short", "sickle", "spear"), as each holds a different length.
## No class_name on purpose: its users preload it.

const DIR := "res://assets/models/parts/%s.glb"
const SHADER := "res://shaders/parts/%s.gdshader"
static var _has := {}


static func has(part: String) -> bool:
	if part == "":
		return false
	if not _has.has(part):
		_has[part] = ResourceLoader.exists(DIR % part)
	return _has[part]


static func path(part: String) -> String:
	return DIR % part


## A fresh one (null without a model of its own). `pool`: which of a shaft's nodes.
static func make(part: String, pool := "") -> Node3D:
	if not has(part):
		return null
	var n := Weapon3D.stocked(DIR % part).instantiate() as Node3D
	if pool != "":
		var others := n.find_children("*", "Node3D", true, false).filter(func(c): return String(c.name) in Weapon3D.POOL.values() and String(c.name) != pool)
		for c: Node in others:
			c.get_parent().remove_child(c)
			c.free()
	start(n)
	return n


## Its shaders on, its idle running.
static func start(n: Node3D) -> void:
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m != null and m.resource_name.begins_with("fx_"):
				var s := ShaderMaterial.new()
				s.shader = load(SHADER % m.resource_name.trim_prefix("fx_"))
				if m is StandardMaterial3D:
					s.set_shader_parameter("albedo_tex", (m as StandardMaterial3D).albedo_texture)
					s.set_shader_parameter("albedo", (m as StandardMaterial3D).albedo_color)
				mi.set_surface_override_material(i, s)
	for a: AnimationPlayer in n.find_children("*", "AnimationPlayer", true, false):
		if a.has_animation("idle"):
			a.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
			a.autoplay = "idle"
