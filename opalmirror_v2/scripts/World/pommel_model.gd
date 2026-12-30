extends RefCounted
## The pommels as models, one per base type (ItemDB.POMMELS), built in code with the flasks' tools (flask_model.gd). The shaft goes in
## at the top. No class_name on purpose: its users preload it.

const F := preload("res://scripts/World/flask_model.gd")
const STEEL := ["1b1b20", "6a6a70", Vector3(90, 70, 90), 0.5, 0.65]
const HORN := ["1c120a", "a8895c", Vector3(60, 160, 60), 0.6]
const CRYSTAL := ["0e2436", "8fd0e6", Vector3(40, 40, 40), 0.18, 0.1]
const COLLAR := [[0.0, 0.03], [0.026, 0.03], [0.03, 0.036], [0.03, 0.05], [0.026, 0.056], [0.026, 0.085], [0.0, 0.085]]


static func build(type: String) -> Node3D:
	var root := Node3D.new()
	root.name = "pommel_" + type
	F._part(root, "SolidCollar", [F._lathe(F._round(COLLAR)), F._ring(0.03, 0.06, 0.004)], F._solid(F.BRASS if type != "iron" else F.IRON, F.VERDIGRIS if type != "iron" else {}))
	match type:
		"iron":                                      # a heavy flanged weight
			var bits := [F._lathe(F._round([[0.0, -0.062], [0.012, -0.06], [0.034, -0.048], [0.048, -0.02], [0.044, 0.008], [0.028, 0.026], [0.02, 0.034]]))]
			for i in 6:
				var a := TAU * i / 6.0
				var u := Vector3(sin(a), 0, cos(a))
				bits.append(F._tube([u * 0.02 + Vector3.UP * 0.028, u * 0.05 + Vector3.UP * 0.006, u * 0.056 + Vector3.DOWN * 0.02, u * 0.04 + Vector3.DOWN * 0.048], [0.004, 0.009, 0.009, 0.004], 8))
			F._part(root, "SolidWeight", bits, F._solid(STEEL, F.RUST))
		"horn":                                      # a curled tip of horn
			var path := F._smooth([Vector3(0, 0.034, 0), Vector3(0, 0.0, 0), Vector3(0.012, -0.034, 0), Vector3(0.044, -0.058, 0), Vector3(0.08, -0.052, 0), Vector3(0.094, -0.022, 0)], 6)
			var wide := []
			for i in path.size():
				var t := i / float(path.size() - 1)
				wide.append(lerpf(0.027, 0.003, pow(t, 1.3)) * (1.0 + 0.06 * sin(t * 40.0)))
			F._part(root, "SolidHorn", [F._tube(path, wide, 14)], F._solid(HORN))
		_:                                           # cut glass held in brass claws
			F._part(root, "SolidGlass", [F._ball(Vector3(0, -0.012, 0), 0.044)], F._solid(CRYSTAL))
			var claws := []
			for i in 4:
				var a := TAU * (i + 0.5) / 4.0
				var u := Vector3(sin(a), 0, cos(a))
				claws.append(F._tube([u * 0.02 + Vector3.UP * 0.036, u * 0.044 + Vector3.UP * 0.014, u * 0.05 + Vector3.DOWN * 0.014, u * 0.036 + Vector3.DOWN * 0.042], [0.006, 0.006, 0.005, 0.003], 8))
			F._part(root, "SolidClaws", claws, F._solid(F.BRASS, F.VERDIGRIS))
	return root
