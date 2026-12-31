class_name Hub
extends Node3D
## Between runs (Drayton, Dec 24 2026): the round hall a save starts in and every run leads back to. RuinHub builds its stone;
## this puts in what you use:
##   the opal mirror         asks for your class (class_screen.gd), then begins a run
##   the training dummy      to hit; Interact: on to the practice arena (Practice)
##   the book                past runs
##   the pool                in the middle: opal for what this save hasn't unlocked (opal_screen.gd)
##   nine pedestals          the floor bosses: empty until this save has met one, dark stone until it has beaten it,
##                           a symbol on its front for each class that has (HubSeals)
##   the course              a gallery of its own all the way round the hall, timed from line to line, best kept per class; the
##                           Grappler has one of its own there (RuinHub.hooked)
## The wall behind the pool is left free for run modifiers.

const PORTAL := preload("res://scenes/world/exit_portal.tscn")
const DUMMY := preload("res://scenes/enemies/sand_sentry.tscn")
const WareModel := preload("res://scripts/World/ware_model.gd")
const ARRIVE := RuinHub.ARRIVE
const MODELS := "res://assets/models/enemies/"
## [boss, its model, the pose it stands in, how tall its figure is], in the order you meet them.
const FIGURES := [
	["scarab_boss", "scarab_boss", "stand", 0.8], ["sentry_boss", "sentry_boss", "idle", 1.2], ["burrower_boss", "elder_burrower", "idle", 1.55],
	["toad_boss", "toad_boss", "idle", 1.0], ["hydra_boss", "hydra_boss", "idle", 1.4], ["puffer_boss", "puffer_boss", "float", 1.15],
	["geodeback_boss", "geodeback", "idle", 1.0], ["opalbuster_boss", "opalbuster", "stance", 1.15], ["wisp_boss", "wisp_boss", "float", 1.25]]
const FALLEN := -4.0             # below this on the course you have fallen
const FIGURE_WIDE := 1.45
const FIGURE_TALL := 1.6         # the tallest the biggest boss's figure may stand
const WARM := Color(1.0, 0.72, 0.42)
const ICE := Color(0.55, 0.85, 1.0)
const GOLD := Color(1.0, 0.82, 0.4)

var hud
var entities: Node3D
var builder: RuinBuilder
var figures := {}                # boss -> its HubStation
var mirror: Node3D
var book: HubStation
var pool: HubStation
var dummy: Enemy
var time := -1.0                 # seconds on the course, below 0 while you aren't
var _last_s := 0.0
var _stones: Array[CrumbleBlock] = []
var swings: Array[HubSwing] = []
var glides: Array[HubGlide] = []
var slams: Array[HubSlam] = []
var _course_tag: ReadableLabel
var _sizes := {}                 # boss -> its [height, width] in the game, m; every figure waits for all nine
var _shown := ""                 # what of the save the pedestals show (_done)
signal _all_measured


func _ready() -> void:
	add_to_group("Hub")
	_mirrors()
	_figures(Game.loading.up or Game.loading.behind)
	for deg: float in [150.0, 165.0, 185.0]:         # over the pedestals
		_lamp(self, RuinHub.round_at(deg, 10.6) + Vector3.UP * 3.0, WARM, 1.7, 7.0)
	_book()
	pool = _station(Vector3.ZERO, "Opal Pool", "Spend opal", 2.1, RuinHub.POOL.x + 1.7, 0.0)
	pool.tag.color = ICE
	pool.tag.show_within = 24.0                      # (as the mirrors' names)
	pool.tag.full_size_at = 7.0
	pool.used.connect(hud.show_opal_pool)
	_lines()
	_hazards()
	var decor := HubDecor.new()
	decor.builder = builder
	add_child(decor)
	var look := Timer.new()                          # the pool's light rises while a chest in it can be opened
	look.wait_time = 0.5
	look.autostart = true
	look.timeout.connect(func(): decor.pool_light(can_open()))
	add_child(look)
	decor.pool_light(can_open(), true)


## Is there opal for one of the pool's chests?
func can_open() -> bool:
	if Game.slot <= 0 or Game.all_open() or Game.tree_rules:
		return false
	var cost: int = Game.Unlocks.Chests.cheapest(Game.progress, Game.open_classes())
	return cost > 0 and int(Game.progress.get("opal", 0)) >= cost


# ---------------------------------------------------------------- the ways out

func _mirrors() -> void:
	mirror = PORTAL.instantiate()
	mirror.says = "Begin a run"
	add_child(mirror)
	var at := RuinHub.mirror()
	mirror.position = at + Vector3.UP * RuinHub.STEP
	mirror.rotation.y = RuinHub.inward(at)
	mirror.stand_awake()
	mirror.entered.connect(func(): hud.show_classes())
	_lamp(self, at * 0.82 + Vector3.UP * 3.4, ICE, 2.2, 9.0)
	_lamp(self, RuinHub.round_at(RuinHub.DOOR, RuinHub.R + 2.5) + Vector3.UP * 2.6, ICE, 1.8, 7.0)      # to the course
	_name(mirror, Vector3(0, 3.55, 0), "Begin a run", ICE).full_size_at = 14.0       # (read from where you arrive)


func _name(on: Node3D, at: Vector3, text: String, color: Color) -> ReadableLabel:
	var l := ReadableLabel.new()
	l.text = text
	l.color = color
	l.font_size = 12
	l.show_within = 24.0
	l.full_size_at = 7.0
	on.add_child(l)
	l.position = at
	return l


# ---------------------------------------------------------------- your class

## You take up a class at the mirror (class_screen.gd): its kit is in your hands from now on.
func take(id: String) -> void:
	if id == Game.player_class:
		return
	Game.pick_class(id)          # (the course stands as it was built: a run begins right after, and leads back to a new hall)
	time = -1.0
	Sfx.play("equip")
	_say_best()


# ---------------------------------------------------------------- what this save has done

## The title screen's hall was built for the save played last; now this one was picked. The pedestals stand behind you as you
## arrive, so they change one a frame, unseen.
func show_save() -> void:
	_say_best()
	if _done() == _shown:
		return
	if _sizes.size() < FIGURES.size():
		await _all_measured
	await get_tree().process_frame
	for st: HubStation in figures.values():
		st.queue_free()
	figures.clear()
	_figures(true)


## What the pedestals show of the open save.
func _done() -> String:
	return JSON.stringify([Game.progress.get("bosses", {}), Game.progress.get("met", [])])


func _figures(one_a_frame := false) -> void:
	_shown = _done()
	for i in FIGURES.size():
		if one_a_frame:
			await get_tree().process_frame
			if not is_inside_tree():
				return
		var f: Array = FIGURES[i]
		var won: Array = []
		var by: Dictionary = Game.progress.get("bosses", {})
		for id: String in ItemDB.CLASSES:
			if int(by.get(id, {}).get(f[0], 0)) > 0:
				won.append(id)
		var met: bool = not won.is_empty() or f[0] in Game.progress.get("met", [])
		var st := _station(RuinHub.trophy(i), _boss_name(f[0]) if not won.is_empty() else ("Not beaten yet" if met else ""), "", RuinHub.TROPHY_H + float(f[3]) + 0.55, 2.0, 0.8)
		st.tag.color = GOLD if not won.is_empty() else Color(0.62, 0.6, 0.66)
		st.tag.font_size = 10
		st.tag.show_within = 3.6
		if not won.is_empty():
			_lamp(st, Vector3(0, RuinHub.TROPHY_H + 1.5, 1.1), WARM, 1.3, 3.2)
		figures[f[0]] = st
		if not met and _sizes.has(f[0]):
			continue
		if not met:                                     # (measured all the same, for the shared scale, then gone)
			var ghost := _figure(f, false, true)
			ghost.position.y = -60.0
			add_child(ghost)
			continue
		var figure := _figure(f, not won.is_empty())
		st.add_child(figure)
		var seals := HubSeals.new()
		st.add_child(seals)
		seals.setup(won, figure)


func _boss_name(boss: String) -> String:
	var dungeon: Script = load("res://scripts/World/dungeon.gd")
	var state: SceneState = (dungeon.BOSS_SCENES[boss] as PackedScene).get_state()
	for k in state.get_node_property_count(0):
		if state.get_node_property_name(0, k) == "display_name":
			return state.get_node_property_value(0, k)
	return ""


## How much its scene scales the boss's model up in a fight (EnemyModel.model_scale, 1 if it doesn't).
func _model_scale(boss: String) -> float:
	var dungeon: Script = load("res://scripts/World/dungeon.gd")
	var state: SceneState = (dungeon.BOSS_SCENES[boss] as PackedScene).get_state()
	for node in state.get_node_count():
		for k in state.get_node_property_count(node):
			if state.get_node_property_name(node, k) == "model_scale":
				return float(state.get_node_property_value(node, k))
	return 1.0


## A boss as a small still figure; one you haven't beaten is only its shape in dark stone.
func _figure(f: Array, beaten: bool, ghost := false) -> Node3D:
	var turn := Node3D.new()
	turn.position.y = RuinHub.TROPHY_H
	var n := (load(MODELS + String(f[1]) + ".glb") as PackedScene).instantiate() as Node3D
	turn.add_child(n)
	var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap and ap.has_animation(f[2]):
		ap.play(f[2])
		ap.seek(0.3, true)
		ap.pause()
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.17, 0.155, 0.16)
	stone.roughness = 1.0
	var clear := StandardMaterial3D.new()
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.albedo_color = Color(0, 0, 0, 0)
	for loose: String in ["Bit*", "Dirt*", "Hump", "HeldShard"]:       # (what it breaks into, digs up or picks up)
		for mi: MeshInstance3D in n.find_children(loose, "MeshInstance3D", true, false):
			mi.visible = false
	Outline.apply(n)
	if not beaten:
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			if mi.name == Outline.NODE_NAME:
				continue
			for s in mi.mesh.get_surface_count():
				if mi.get_surface_override_material(s) != null:       # (its baked outline, which Outline has hidden)
					continue
				var own := mi.get_active_material(s) as BaseMaterial3D
				if own and own.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					mi.set_surface_override_material(s, clear)       # (wet strands and the like: no stone sheets)
				else:
					mi.set_surface_override_material(s, stone)
	if f[0] == "burrower_boss":                        # it comes up out of sand; the rest of it is inside the plinth
		var mound := MeshInstance3D.new()
		var heap := SphereMesh.new()
		heap.radius = 0.52
		heap.height = 0.3
		heap.radial_segments = 14
		heap.rings = 8
		mound.mesh = heap
		mound.material_override = builder._mat("floor", builder.g.spaces[0].floor_tex) if beaten else stone
		turn.add_child(mound)
		_fit(n, f, mound, ghost)
	else:
		_fit(n, f, null, ghost)
	return turn


## Stood on its plinth, a long tail hanging out behind. Every figure is the boss at one shared scale, so they keep the sizes
## they have in a fight (Drayton, Dec 24 2026: "more proportional to each other"): the biggest fills its plinth.
func _fit(n: Node3D, f: Array, mound: Node3D = null, ghost := false) -> void:
	n.visible = false
	if f[0] == "hydra_boss":
		await _raise_necks(n)
	for i in 2:                                         # (what hangs from its bones follows them a frame later)
		if not is_inside_tree():
			return
		await get_tree().process_frame
	var sunk: bool = f[0] == "burrower_boss"           # (what is under its floor doesn't count)
	var box := posed_box(n, sunk)
	var deep := minf(box.size.z, maxf(box.size.x, box.size.y) * 1.2)
	var life := _model_scale(f[0])
	_sizes[f[0]] = [box.size.y * life, maxf(box.size.x, deep) * life]
	if ghost:
		n.get_parent().queue_free()
	if _sizes.size() < FIGURES.size():
		await _all_measured
	else:
		_all_measured.emit()
	if ghost:
		return
	var shared := INF
	for s: Array in _sizes.values():
		shared = minf(shared, minf(FIGURE_TALL / maxf(s[0], 0.1), FIGURE_WIDE / maxf(s[1], 0.1)))
	var k := shared * life
	n.scale = Vector3.ONE * k
	var st := n.get_parent().get_parent() as HubStation
	if st and st.tag:
		st.tag.position.y = RuinHub.TROPHY_H + box.size.y * k + 0.55
	n.position = -Vector3(box.get_center().x, box.position.y, box.end.z - deep * 0.5) * k
	if mound:
		mound.position = Vector3(clampf(n.position.x, -0.1, 0.1), 0, clampf(n.position.z, -0.1, 0.1))
	n.visible = true


## The Thorn Hydra's clips leave its necks lying straight out; in a fight HydraNecks poses them. So it does here once, at
## life size and out of sight (it measures in metres), and the pose is kept.
func _raise_necks(n: Node3D) -> void:
	var sk := n.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	n.top_level = true
	n.global_transform = Transform3D(Basis(), Vector3(0, -80, 0))
	var necks := HydraNecks.new()
	necks.floor_y = -80.0
	var heads := [[Vector3(1.75, 1.5, 1.5), Vector3(0.45, -0.1, 1.0), 0.5], [Vector3(-1.7, 2.7, 1.1), Vector3(-0.45, 0.0, 1.0), 0.35], [Vector3(0.1, 3.9, 0.7), Vector3(0.0, -0.25, 1.0), 0.8]]
	for h in 3:
		necks.at[h] = Vector3(0, -80, 0) + heads[h][0]
		necks.aim[h] = (heads[h][1] as Vector3).normalized()
		necks.jaw[h] = heads[h][2]
	var kept: Array[Transform3D] = []
	necks.modification_processed.connect(func():       # (a modifier's pose lasts only for this moment)
		kept.clear()
		for b in sk.get_bone_count():
			kept.append(sk.get_bone_global_pose(b)))
	sk.add_child(necks)
	for i in 4:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	necks.free()
	(n.find_child("AnimationPlayer", true, false) as AnimationPlayer).active = false
	for b in kept.size():
		var up := sk.get_bone_parent(b)
		sk.set_bone_pose(b, kept[up].affine_inverse() * kept[b] if up >= 0 else kept[b])
	n.top_level = false
	n.transform = Transform3D()


## How much room a model takes in the pose it stands in, from some of its points (a skinned mesh's own box is its rest pose's).
static func posed_box(n: Node3D, sunk := false) -> AABB:
	var xs: Array = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible or mi.mesh == null:
			continue
		var to := Transform3D.IDENTITY
		var up: Node = mi
		while up != n:
			to = (up as Node3D).transform * to
			up = up.get_parent()
		var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.skin else null
		var bones: Array[Transform3D] = []
		if sk:
			for k in mi.skin.get_bind_count():
				var bone := mi.skin.get_bind_bone(k)
				if bone < 0:
					bone = sk.find_bone(mi.skin.get_bind_name(k))
				bones.append(sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(k))
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var per := (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size() / points.size() if sk else 0
			for k in range(0, points.size(), maxi(points.size() / 200, 1)):
				var p := points[k]
				if sk:
					var moved := Vector3.ZERO
					for j in per:
						moved += bones[arrays[Mesh.ARRAY_BONES][k * per + j]] * p * float(arrays[Mesh.ARRAY_WEIGHTS][k * per + j])
					p = moved
				p = to * p
				if sunk and p.y < 0.0:
					continue
				for axis in 3:
					xs[axis].append(p[axis])
	var lo := Vector3.ZERO
	var hi := Vector3.ZERO
	for axis in 3:
		xs[axis].sort()
		lo[axis] = xs[axis][xs[axis].size() / 200]         # (a stray point or two doesn't count)
		hi[axis] = xs[axis][xs[axis].size() * 199 / 200]
	return AABB(lo, hi - lo)


func _book() -> void:
	book = _station(RuinHub.book(), "Past runs", "Read past runs", 2.1, 2.0, 0.8)
	book.used.connect(hud.show_run_log)
	var b := _book_model()
	b.position = Vector3(0, 1.14, 0)
	b.rotation.x = 0.38                                # (tipped toward the reader)
	book.add_child(b)
	_lamp(book, Vector3(0, 2.0, 0.9), WARM, 1.0, 3.6)


## An open book: a leather cover under two thick, curved halves of pages with lines of writing.
func _book_model() -> Node3D:
	var root := Node3D.new()
	var parts := {Color(0.34, 0.13, 0.1): SurfaceTool.new(), Color(0.86, 0.78, 0.6): SurfaceTool.new(), Color(0.32, 0.24, 0.2): SurfaceTool.new()}
	var st: Array = parts.values()
	for s: SurfaceTool in st:
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
	RuinBlocks.block(st[0], Transform3D(Basis(), Vector3(0, -0.02, 0)), Vector3(0.94, 0.04, 0.62))
	for sd: float in [-1.0, 1.0]:
		var top := func(k: int) -> Vector2:            # the page's curve, out from the spine
			var u := k / 8.0
			return Vector2(sd * (0.01 + u * 0.42), 0.035 + 0.075 * sin(minf(u * 1.35 + 0.12, 1.0) * PI) * (1.0 - u * 0.45))
		for k in 8:
			var a: Vector2 = top.call(k)
			var c: Vector2 = top.call(k + 1)
			var core := Vector3((a.x + c.x) * 0.5, -0.3, 0)
			RuinBuilder.quad_out(st[1], Vector3(a.x, a.y, -0.27), Vector3(c.x, c.y, -0.27), Vector3(c.x, c.y, 0.27), Vector3(a.x, a.y, 0.27), core)
			for z: float in [-0.27, 0.27]:
				RuinBuilder.quad_out(st[1], Vector3(a.x, 0, z), Vector3(c.x, 0, z), Vector3(c.x, c.y, z), Vector3(a.x, a.y, z), Vector3(a.x, 0.02, 0))
			if k in [1, 2, 3, 4, 5, 6]:
				for row in 9:
					if (row * 7 + k * 3 + int(sd)) % 11 == 0 or (row == 8 and k > 3):
						continue
					var z := -0.21 + row * 0.052
					RuinBuilder.quad_out(st[2], Vector3(a.x, a.y + 0.003, z), Vector3(c.x, c.y + 0.003, z), Vector3(c.x, c.y + 0.003, z + 0.014), Vector3(a.x, a.y + 0.003, z + 0.014), core)
		var e: Vector2 = top.call(8)
		RuinBuilder.quad_out(st[1], Vector3(e.x, 0, -0.27), Vector3(e.x, 0, 0.27), Vector3(e.x, e.y, 0.27), Vector3(e.x, e.y, -0.27), Vector3.ZERO)
	for c: Color in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = (parts[c] as SurfaceTool).commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		mi.material_override = m
		root.add_child(mi)
	return root


# ---------------------------------------------------------------- practice

## Only once the floor has stood a moment (Drayton, Dec 23 2026: it "spawns on top of you"): the scene puts the player at
## the middle, moves them to where they arrive, and a body made there in the same frame rode along on their head.
func wake_dummy() -> void:
	dummy = DUMMY.instantiate()
	entities.add_child(dummy)
	dummy.global_position = RuinHub.dummy() + Vector3.UP * (RuinHub.STEP + 0.05)              # (a Sentry is rooted: no blow or hook moves it)
	dummy.rotation.y = RuinHub.inward(RuinHub.dummy())
	dummy.make_dummy()
	var way := _station(RuinHub.dummy(), "Combat Practice", "Enter combat practice", 3.3, 2.3, 0.0)
	way.used.connect(Game.go_practice)
	way.tag.show_within = 24.0
	way.tag.full_size_at = 7.0
	_lamp(self, RuinHub.dummy() * 0.82 + Vector3.UP * 3.4, WARM, 2.6, 8.0)


## The lines the clock runs between, a cold one and a gold one, and the name by the way in.
func _lines() -> void:
	for l: Array in [[RuinHub.START_LINE, ICE], [RuinHub.FINISH_LINE, GOLD]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(8.4, 0.03, 0.16)
		mi.mesh = box
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = l[1]
		mi.material_override = m
		add_child(mi)
		mi.position = RuinHub.at(l[0], 0.0, 0.02)
		mi.rotation.y = RuinHub.turn(l[0])
		_lamp(self, RuinHub.at(l[0], 0.0, 2.2), l[1], 2.4, 12.0)
	_course_tag = _name(self, RuinHub.round_at(RuinHub.DOOR, RuinHub.R - 1.0) + Vector3.UP * 4.55, "", ICE)
	_say_best()


## The stones that drop away, swing, glide and slam.
func _hazards() -> void:
	var made := RuinHub.parts()
	for c: Array in made.crumble:
		var body := StaticBody3D.new()
		var xf := Transform3D(RuinHub._square(c[0]), RuinHub.at(c[0], c[1], float(c[4]) - 0.22))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for half: float in [-1.0, 1.0]:                # (cracked across)
			RuinBlocks.block(st, Transform3D(Basis(Vector3.UP, half * 0.02), Vector3(0, half * 0.012, half * float(c[3]) * 0.25)), Vector3(float(c[2]) - 0.05, 0.44, float(c[3]) * 0.5 - 0.03))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = builder._mat("block", builder.g.spaces[1].wall_tex)
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(c[2], 0.44, c[3])
		cs.shape = box
		body.add_child(cs)
		add_child(body)
		body.global_transform = xf
		var glow := MeshInstance3D.new()               # red light in the cracks: the vault's sign for a stone that won't hold
		var gm := BoxMesh.new()
		gm.size = Vector3(float(c[2]) - 0.12, 0.3, float(c[3]) - 0.12)
		glow.mesh = gm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.32, 0.18)
		glow.material_override = m
		add_child(glow)
		glow.global_transform = xf.translated(Vector3.DOWN * 0.09)
		var stone := CrumbleBlock.new()
		stone.body = body
		stone.band = glow
		stone.top = c[4]
		stone.half = minf(c[2], c[3]) * 0.5
		add_child(stone)
		_stones.append(stone)
	for i in made.swing.size():
		var sw := HubSwing.new()
		sw.setup(made.swing[i], builder)
		add_child(sw)
		swings.append(sw)
	for i in made.glide.size():
		var gl := HubGlide.new()
		gl.setup(made.glide[i], i, builder)
		add_child(gl)
		glides.append(gl)
		_lamp(gl, Vector3.UP * 2.6, WARM, 1.7, 7.0)
	for r: Array in made.slam:
		var ram := HubSlam.new()
		ram.setup(r[0], r[1], (float(r[0]) - float(made.slam[0][0])) / Player.RUN_SPEED, builder)
		add_child(ram)
		slams.append(ram)
		_lamp(self, RuinHub.at(r[0], 0.0, RuinHub.LOW + 3.6), WARM, 1.7, 7.5)
	if RuinHub.hooked:
		for q: Array in RuinHub.HOOK_PILLARS:
			_lamp(self, RuinHub.at(q[0], -q[1], RuinHub.LOW + 2.4), WARM, 2.6, 9.0)
		for q: Array in [RuinHub.HOOK_WALL, RuinHub.HOOK_WINDOW]:
			for side: float in [-2.0, 2.0]:                # (a face each)
				_lamp(self, RuinHub.at((q[0] + q[1]) * 0.5 + side * 1.6, 0.0, float(q[2]) + 1.2), WARM, 1.8, 8.0)
	for i: Array in made.isles + made.crumble.slice(0 if RuinHub.hooked else 5).map(func(c): return [c[0], c[0], c[1], 0.0, c[4]]):      # (you must see what you jump to)
		_lamp(self, RuinHub.at((i[0] + i[1]) * 0.5, i[2], float(i[4]) + 2.6), WARM, 1.7, 7.5)


## A fall ends the attempt: back to the start, facing it, with every stone whole (Drayton, Dec 23 2026).
func _fell(p: Player) -> void:
	time = -1.0
	for s in _stones:
		s.mend()
	p._safe_pos = RuinHub.at(RuinHub.BEGIN, 0.0, Player.FEET)
	p.void_out(0.0)
	p.refill()                                   # full bars for the next try (Drayton, Dec 24 2026)
	var way := RuinHub.way(RuinHub.BEGIN)
	(p.get_node("Head") as Node3D).rotation.y = atan2(-way.x, -way.z)


func _say_best() -> void:
	var best := Game.course_best()
	_course_tag.text = "Movement course" + ("\nBest  %s" % clock(best) if best > 0.0 else "")


static func clock(s: float) -> String:
	return "%d:%05.2f" % [int(s) / 60, fmod(s, 60.0)]


func _physics_process(delta: float) -> void:
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null:
		return
	var w := RuinHub.where(p.global_position)
	var on: bool = absf(w.y) < (RuinHub.OUT - RuinHub.IN) * 0.5 + 1.0
	if on and p.global_position.y < FALLEN:
		_fell(p)
		w = RuinHub.where(p.global_position)
	if time >= 0.0:
		time += delta
	if on and time >= Game.COURSE_LEAST and _last_s > RuinHub.LOOP * 0.5 and w.x < RuinHub.START_LINE:      # (s starts over at the finish)
		_finish(p)
	elif on and w.x >= RuinHub.START_LINE and w.x < RuinHub.LOOP * 0.5 and _last_s < RuinHub.START_LINE and _last_s > -20.0:      # (not stepping back over the finish)
		time = 0.0
		Sfx.play("ui_click")
	elif on and w.x < RuinHub.START_LINE or not on:
		time = -1.0
	_last_s = w.x if on else -100.0
	hud.set_course(time, Game.course_best())


func _finish(p: Node3D) -> void:
	var t := time
	time = -1.0
	var first := Game.course_best() <= 0.0
	var best := Game.course_done(t)
	hud.show_message(clock(t) + ("" if first or not best else "\nNew best"))
	Sfx.play("mirror_awaken" if best else "ui_click")
	FX.burst(self, p.global_position, GOLD, 40 if best else 14, 5.0)
	_say_best()


# ---------------------------------------------------------------- shared

func _station(at: Vector3, title: String, prompt: String, tag_y: float, reach: float, ahead: float) -> HubStation:
	var st := HubStation.new()
	st.title = title
	st.prompt = prompt
	st.tag_y = tag_y
	st.reach = reach
	st.ahead = ahead
	add_child(st)
	st.position = at
	st.rotation.y = RuinHub.inward(at)
	return st


func _lamp(on: Node3D, at: Vector3, c: Color, e: float, r: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = e
	l.omni_range = r
	on.add_child(l)
	l.position = at
