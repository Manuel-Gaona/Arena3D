extends Node3D
class_name VFXManager
## Efectos visuales 3D en cliente: explosiones de particulas al eliminar,
## numeros flotantes de dano y anillos de choque.

var _bursts: Array[Dictionary] = []
var _popups: Array[Dictionary] = []


func spawn_elimination_burst(pos: Vector3, color: Color) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var group := Node3D.new()
	group.position = pos
	add_child(group)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.lerp(Color.WHITE, 0.35)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var shards: Array[Dictionary] = []
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.18, 0.18, 0.18)

	for _i in range(14):
		var m := MeshInstance3D.new()
		m.mesh = box_mesh
		m.material_override = mat
		group.add_child(m)
		var vel := Vector3(randf_range(-5.5, 5.5), randf_range(2.0, 7.5), randf_range(-5.5, 5.5))
		var spin := Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
		shards.append({"node": m, "vel": vel, "spin": spin})

	# Luz flash breve
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 4.0
	light.omni_range = 7.0
	group.add_child(light)

	_bursts.append({"root": group, "mat": mat, "light": light, "shards": shards, "time": 0.0, "dur": 0.65})


func spawn_damage_popup(pos: Vector3, amount: int, is_kill: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.text = "-%d!" % amount if is_kill else "-%d" % amount
	lbl.font_size = 54 if is_kill else 40
	lbl.outline_size = 12
	lbl.modulate = Color(1.0, 0.25, 0.22) if is_kill else Color(1.0, 0.88, 0.28)
	lbl.position = pos + Vector3(randf_range(-0.3, 0.3), 0.4, randf_range(-0.3, 0.3))
	add_child(lbl)
	_popups.append({"node": lbl, "time": 0.0, "dur": 0.72})


func _process(delta: float) -> void:
	# Actualizar explosiones
	for i in range(_bursts.size() - 1, -1, -1):
		var b: Dictionary = _bursts[i]
		b["time"] = float(b["time"]) + delta
		var t := float(b["time"]) / float(b["dur"])
		if t >= 1.0:
			var r: Node3D = b["root"]
			if is_instance_valid(r):
				r.queue_free()
			_bursts.remove_at(i)
			continue

		var mat: StandardMaterial3D = b["mat"]
		mat.albedo_color.a = clampf(1.0 - t, 0.0, 1.0)
		var light: OmniLight3D = b["light"]
		if is_instance_valid(light):
			light.light_energy = maxf(0.0, 4.0 * (1.0 - t * 2.5))

		for s in b["shards"]:
			var n: MeshInstance3D = s["node"]
			var v: Vector3 = s["vel"]
			v.y -= 14.0 * delta
			s["vel"] = v
			n.position += v * delta
			n.rotation += (s["spin"] as Vector3) * delta
			var sc := clampf(1.0 - t * 0.7, 0.1, 1.0)
			n.scale = Vector3(sc, sc, sc)

	# Actualizar popups de dano
	for i in range(_popups.size() - 1, -1, -1):
		var p: Dictionary = _popups[i]
		p["time"] = float(p["time"]) + delta
		var t := float(p["time"]) / float(p["dur"])
		var lbl: Label3D = p["node"]
		if t >= 1.0 or not is_instance_valid(lbl):
			if is_instance_valid(lbl):
				lbl.queue_free()
			_popups.remove_at(i)
			continue
		lbl.position.y += 1.9 * delta
		lbl.modulate.a = clampf(1.0 - pow(t, 1.8), 0.0, 1.0)
