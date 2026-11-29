extends RefCounted
class_name PlayerVisuals
## Constructor de personajes 3D estilizados (Operativo Tactico y Zombi Mutante) y
## armas en 1ra persona diferenciadas por tier (0 Pistola, 1 Subfusil, 2 Rifle, 3 Rayo Cuantico).
## Incluye interfaz limpia para sustituir facilmente por modelos .glb externos.

const CHARACTER_MODEL_PATH := "res://assets/models/operative.glb"
const ZOMBIE_MODEL_PATH := "res://assets/models/zombie.glb"
const WEAPON_MODEL_FMT := "res://assets/models/weapon_tier_%d.glb"


static func try_instance_external(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var res := load(path)
	if res is PackedScene:
		var inst := (res as PackedScene).instantiate()
		if inst is Node3D:
			return inst
	return null


static func build_character_rig(parent: Node3D, primary_color: Color, is_zombie: bool, is_bounty: bool) -> Dictionary:
	for child in parent.get_children():
		child.queue_free()

	var ext_path := ZOMBIE_MODEL_PATH if is_zombie else CHARACTER_MODEL_PATH
	var ext_model := try_instance_external(ext_path)
	if ext_model != null:
		parent.add_child(ext_model)
		return {"root": ext_model, "external": true}

	var rig_root := Node3D.new()
	rig_root.name = "RigRoot"
	parent.add_child(rig_root)

	if is_zombie:
		return _build_zombie_rig(rig_root)
	return _build_operative_rig(rig_root, primary_color, is_bounty)


static func _build_operative_rig(rig_root: Node3D, primary_color: Color, is_bounty: bool) -> Dictionary:
	var trim_col := Color(0.98, 0.72, 0.24) if is_bounty else primary_color.lerp(Color(0.5, 0.5, 0.5), 0.25)
	var mat_offwhite := VisualKit.pbr("op_armor", VisualKit.OFFWHITE, 0.42, 0.25, {"noise_freq": 0.05, "bump": 2.5})
	var mat_graphite := VisualKit.pbr("op_under", VisualKit.GRAPHITE, 0.56, 0.38, {"noise_freq": 0.06, "bump": 3.0})
	var mat_gunmetal := VisualKit.pbr("op_metal", VisualKit.GUNMETAL, 0.34, 0.72, {"noise_freq": 0.08, "bump": 2.0})
	var mat_trim := VisualKit.pbr(
		"op_trim_" + trim_col.to_html(false) + ("_b" if is_bounty else ""),
		trim_col, 0.36, 0.45,
		{"emission": trim_col, "emission_energy": 1.0} if is_bounty else {}
	)
	var visor_col := VisualKit.ACCENT_AMBER if is_bounty else primary_color
	var mat_visor := VisualKit.emissive("op_visor_" + visor_col.to_html(false), visor_col, 2.0)

	# Cadera / Pelvis
	var hips := _pivot(rig_root, "Hips", Vector3(0, 0.95, 0))
	_capsule(hips, Vector3(0, 0, 0), 0.14, 0.32, mat_graphite, Vector3(0, 0, 90))
	_box(hips, Vector3(0, 0.04, 0), Vector3(0.32, 0.08, 0.22), mat_gunmetal)

	# Piernas articuladas (cadera -> muslo -> rodilla -> espinilla -> bota)
	var left_leg := _pivot(rig_root, "LeftLeg", Vector3(-0.13, 0.92, 0))
	var right_leg := _pivot(rig_root, "RightLeg", Vector3(0.13, 0.92, 0))
	var left_knee := _pivot(left_leg, "LeftKnee", Vector3(0, -0.46, 0))
	var right_knee := _pivot(right_leg, "RightKnee", Vector3(0, -0.46, 0))

	for i in range(2):
		var leg: Node3D = left_leg if i == 0 else right_leg
		var knee: Node3D = left_knee if i == 0 else right_knee
		_capsule(leg, Vector3(0, -0.23, 0), 0.085, 0.46, mat_graphite)
		_box(leg, Vector3(-0.07 if i == 0 else 0.07, -0.20, 0), Vector3(0.05, 0.22, 0.12), mat_trim)
		_sphere(knee, Vector3(0, 0.02, -0.06), 0.075, mat_offwhite, Vector3(1.0, 0.9, 0.8))
		_capsule(knee, Vector3(0, -0.22, 0), 0.075, 0.44, mat_offwhite)
		_capsule(knee, Vector3(0, -0.41, -0.04), 0.085, 0.24, mat_gunmetal, Vector3(90, 0, 0))

	# Torso anatomico + armadura pectoral + mochila compacta
	var torso := _pivot(rig_root, "Torso", Vector3(0, 0.98, 0))
	_capsule(torso, Vector3(0, 0.14, 0), 0.14, 0.34, mat_graphite)
	_capsule(torso, Vector3(0, 0.36, 0), 0.18, 0.44, mat_offwhite, Vector3(0, 0, 90), Vector3(1.0, 1.0, 0.75))
	_box(torso, Vector3(0, 0.38, -0.14), Vector3(0.32, 0.26, 0.08), mat_gunmetal)
	_box(torso, Vector3(0, 0.40, -0.185), Vector3(0.20, 0.05, 0.03), mat_trim)
	_sphere(torso, Vector3(0, 0.37, -0.19), 0.045, mat_visor)
	# Jetpack compacto
	_box(torso, Vector3(0, 0.36, 0.17), Vector3(0.26, 0.30, 0.12), mat_gunmetal)
	_cyl(torso, Vector3(-0.08, 0.34, 0.21), 0.045, 0.26, mat_trim)
	_cyl(torso, Vector3(0.08, 0.34, 0.21), 0.045, 0.26, mat_trim)

	# Brazos con hombreras redondeadas, antebrazos y guantes
	var left_arm := _pivot(torso, "LeftArm", Vector3(-0.27, 0.55, 0))
	var right_arm := _pivot(torso, "RightArm", Vector3(0.27, 0.55, 0))
	for arm in [left_arm, right_arm]:
		_sphere(arm, Vector3(0, 0.01, 0), 0.105, mat_offwhite, Vector3(1.0, 0.85, 1.05))
		_capsule(arm, Vector3(0, -0.16, 0), 0.062, 0.28, mat_graphite)
		_capsule(arm, Vector3(0, -0.36, -0.02), 0.068, 0.26, mat_offwhite)
		_box(arm, Vector3(0, -0.36, -0.06), Vector3(0.04, 0.16, 0.04), mat_trim)
		_sphere(arm, Vector3(0, -0.51, -0.03), 0.062, mat_gunmetal)
	right_arm.rotation.x = 0.85

	# Cabeza / Casco estilizado con visor envolvente
	var head_node := _pivot(torso, "HeadRig", Vector3(0, 0.72, 0))
	_cyl(head_node, Vector3(0, -0.06, 0), 0.065, 0.14, mat_graphite)
	_sphere(head_node, Vector3(0, 0.11, 0), 0.155, mat_offwhite, Vector3(1.0, 1.05, 1.1))
	_box(head_node, Vector3(0, 0.23, 0.02), Vector3(0.11, 0.06, 0.24), mat_trim)
	_capsule(head_node, Vector3(0, 0.11, -0.14), 0.05, 0.22, mat_visor, Vector3(0, 0, 90))
	_cyl(head_node, Vector3(0.15, 0.18, 0.04), 0.014, 0.16, mat_gunmetal)

	return {
		"root": rig_root,
		"hips": hips,
		"torso": torso,
		"left_leg": left_leg,
		"right_leg": right_leg,
		"left_knee": left_knee,
		"right_knee": right_knee,
		"left_arm": left_arm,
		"right_arm": right_arm,
		"head": head_node,
	}


static func _build_zombie_rig(rig_root: Node3D) -> Dictionary:
	var mat_skin := VisualKit.pbr("zmb_skin", Color(0.36, 0.42, 0.30), 0.76, 0.04, {"noise_freq": 0.05, "bump": 5.0})
	var mat_rags := VisualKit.pbr("zmb_rags", Color(0.14, 0.13, 0.12), 0.88, 0.02, {"noise_freq": 0.06, "bump": 4.0})
	var mat_eyes := VisualKit.emissive("zmb_eyes", Color(1.0, 0.18, 0.14), 2.2)
	var mat_toxic := VisualKit.emissive("zmb_toxic", Color(0.28, 0.84, 0.24), 1.2)

	var hips := _pivot(rig_root, "Hips", Vector3(0, 0.92, 0))
	_capsule(hips, Vector3(0, 0, 0), 0.13, 0.30, mat_rags, Vector3(0, 0, 90))

	var left_leg := _pivot(rig_root, "LeftLeg", Vector3(-0.13, 0.90, 0))
	var right_leg := _pivot(rig_root, "RightLeg", Vector3(0.13, 0.90, 0))
	var left_knee := _pivot(left_leg, "LeftKnee", Vector3(0, -0.45, 0))
	var right_knee := _pivot(right_leg, "RightKnee", Vector3(0, -0.45, 0))
	for i in range(2):
		var leg: Node3D = left_leg if i == 0 else right_leg
		var knee: Node3D = left_knee if i == 0 else right_knee
		_capsule(leg, Vector3(0, -0.22, 0), 0.075, 0.45, mat_rags)
		_capsule(knee, Vector3(0, -0.22, 0), 0.065, 0.44, mat_skin)
		_capsule(knee, Vector3(0, -0.41, -0.04), 0.075, 0.22, mat_rags, Vector3(90, 0, 0))

	# Torso encorvado con nucleo toxico y hombro asimetrico
	var torso := _pivot(rig_root, "Torso", Vector3(0, 0.94, 0))
	torso.rotation.x = -0.25
	_capsule(torso, Vector3(0, 0.14, 0), 0.13, 0.34, mat_rags)
	_capsule(torso, Vector3(0, 0.35, 0), 0.17, 0.42, mat_rags, Vector3(0, 0, 90), Vector3(1.0, 1.0, 0.78))
	_sphere(torso, Vector3(0.02, 0.34, -0.15), 0.08, mat_toxic)
	_sphere(torso, Vector3(-0.04, 0.42, 0.15), 0.07, mat_toxic)

	# Brazos largos (+30% antebrazo) con hombro derecho elevado asimetrico
	var left_arm := _pivot(torso, "LeftArm", Vector3(-0.27, 0.51, 0))
	var right_arm := _pivot(torso, "RightArm", Vector3(0.28, 0.58, 0))
	for arm in [left_arm, right_arm]:
		_sphere(arm, Vector3(0, 0, 0), 0.09, mat_skin)
		_capsule(arm, Vector3(0, -0.16, 0), 0.056, 0.28, mat_rags)
		_capsule(arm, Vector3(0, -0.42, -0.03), 0.052, 0.38, mat_skin)
		_sphere(arm, Vector3(0, -0.62, -0.05), 0.062, mat_skin)
	left_arm.rotation.x = 1.25
	right_arm.rotation.x = 1.38

	# Cabeza adelantada con ojos rojos brillantes
	var head_node := _pivot(torso, "HeadRig", Vector3(0, 0.68, -0.08))
	_cyl(head_node, Vector3(0, -0.05, 0.03), 0.06, 0.14, mat_skin)
	_sphere(head_node, Vector3(0, 0.11, 0), 0.145, mat_skin, Vector3(0.95, 1.05, 1.1))
	_sphere(head_node, Vector3(-0.06, 0.13, -0.14), 0.032, mat_eyes)
	_sphere(head_node, Vector3(0.06, 0.13, -0.14), 0.032, mat_eyes)

	return {
		"root": rig_root,
		"hips": hips,
		"torso": torso,
		"left_leg": left_leg,
		"right_leg": right_leg,
		"left_knee": left_knee,
		"right_knee": right_knee,
		"left_arm": left_arm,
		"right_arm": right_arm,
		"head": head_node,
	}


static func build_fp_weapon_rig(weapon_root: Node3D, accent_color: Color, tier: int = 1) -> Dictionary:
	for child in weapon_root.get_children():
		if child.name != "Muzzle":
			child.queue_free()

	var clamped_tier := clampi(tier, 0, 3)
	var mat_glow := VisualKit.emissive("fp_glow_" + str(clamped_tier) + "_" + accent_color.to_html(false), accent_color, 1.8).duplicate() as StandardMaterial3D
	var rails: Array = []
	var muzzle_pos := Vector3(0, 0.03, -0.50)

	var ext_weapon := try_instance_external(WEAPON_MODEL_FMT % clamped_tier)
	if ext_weapon != null:
		weapon_root.add_child(ext_weapon)
	else:
		var mat_steel := VisualKit.pbr("wp_steel", VisualKit.GUNMETAL, 0.30, 0.78, {"noise_freq": 0.09, "bump": 2.0})
		var mat_poly := VisualKit.pbr("wp_poly", Color(0.09, 0.10, 0.12), 0.68, 0.12, {"noise_freq": 0.08, "bump": 2.5})
		var mat_olive := VisualKit.pbr("wp_olive", Color(0.28, 0.31, 0.24), 0.48, 0.45, {"noise_freq": 0.07, "bump": 2.5})
		var mat_ceramic := VisualKit.pbr("wp_ceram", VisualKit.OFFWHITE, 0.26, 0.30, {"noise_freq": 0.05, "bump": 1.8})

		match clamped_tier:
			0:
				# Tier 0: Pistola tactica (corredera acero, armazon polimero negro, empuñadura inclinada, miras)
				_box(weapon_root, Vector3(0, -0.02, 0.02), Vector3(0.065, 0.05, 0.30), mat_poly)
				_box(weapon_root, Vector3(0, 0.03, 0.01), Vector3(0.068, 0.055, 0.32), mat_steel)
				var grip := _box(weapon_root, Vector3(0, -0.10, 0.10), Vector3(0.055, 0.14, 0.075), mat_poly)
				grip.rotation_degrees.x = 16.0
				_box(weapon_root, Vector3(0, 0.065, 0.12), Vector3(0.03, 0.02, 0.02), mat_steel)
				rails.append(_box(weapon_root, Vector3(0, 0.068, -0.12), Vector3(0.014, 0.016, 0.014), mat_glow))
				muzzle_pos = Vector3(0, 0.03, -0.19)
			1:
				# Tier 1: Subfusil Plasma (compacto, empuñadura frontal, celula cilindrica teal arriba, guardamanos ventilado)
				var mat_teal := VisualKit.emissive("fp_smg_cell", VisualKit.ACCENT_TEAL, 1.5)
				_box(weapon_root, Vector3(0, 0.01, 0.02), Vector3(0.10, 0.12, 0.40), mat_poly)
				_box(weapon_root, Vector3(0, 0.03, -0.18), Vector3(0.085, 0.085, 0.28), mat_steel)
				_box(weapon_root, Vector3(0, -0.10, 0.12), Vector3(0.06, 0.14, 0.08), mat_poly)
				_cyl(weapon_root, Vector3(0, -0.09, -0.18), 0.028, 0.12, mat_poly)
				_cyl(weapon_root, Vector3(0, 0.09, -0.04), 0.034, 0.22, mat_teal, Vector3(90, 0, 0))
				for v in range(3):
					_box(weapon_root, Vector3(0, 0.03, -0.10 - v * 0.07), Vector3(0.095, 0.022, 0.024), mat_glow)
				muzzle_pos = Vector3(0, 0.03, -0.35)
			2:
				# Tier 2: Rifle Pesado (cañon largo + freno de boca, culata, cargador, mira telescopica, oliva/ambar)
				var mat_amber := VisualKit.emissive("fp_rifle_amb", VisualKit.ACCENT_AMBER, 1.2)
				_box(weapon_root, Vector3(0, 0.01, 0.0), Vector3(0.10, 0.12, 0.48), mat_olive)
				_box(weapon_root, Vector3(0, 0.0, 0.30), Vector3(0.075, 0.13, 0.18), mat_poly) # Culata
				_box(weapon_root, Vector3(0, -0.11, 0.10), Vector3(0.06, 0.15, 0.08), mat_poly)
				_box(weapon_root, Vector3(0, -0.11, -0.06), Vector3(0.055, 0.15, 0.09), mat_steel) # Cargador
				_cyl(weapon_root, Vector3(0, 0.03, -0.38), 0.024, 0.34, mat_steel, Vector3(90, 0, 0)) # Canon largo
				_cyl(weapon_root, Vector3(0, 0.03, -0.55), 0.036, 0.08, mat_steel, Vector3(90, 0, 0)) # Freno de boca
				_cyl(weapon_root, Vector3(0, 0.115, -0.02), 0.032, 0.26, mat_steel, Vector3(90, 0, 0)) # Mira telescopica
				rails.append(_box(weapon_root, Vector3(0, 0.04, -0.15), Vector3(0.106, 0.02, 0.22), mat_amber))
				muzzle_pos = Vector3(0, 0.03, -0.60)
			3:
				# Tier 3: Rayo Cuantico (cuerpo ceramico blanco, 3 anillos TorusMesh, nucleo violeta, prismas emisores)
				var mat_violet := VisualKit.emissive("fp_q_core", Color(0.80, 0.32, 0.98), 2.5)
				_box(weapon_root, Vector3(0, 0.01, 0.04), Vector3(0.11, 0.13, 0.44), mat_ceramic)
				_box(weapon_root, Vector3(0, -0.10, 0.12), Vector3(0.06, 0.14, 0.08), mat_poly)
				_cyl(weapon_root, Vector3(0, 0.03, -0.32), 0.022, 0.38, mat_steel, Vector3(90, 0, 0))
				_sphere(weapon_root, Vector3(0, 0.06, -0.08), 0.055, mat_violet)
				for i in range(3):
					var t_mesh := TorusMesh.new()
					t_mesh.inner_radius = 0.042
					t_mesh.outer_radius = 0.065
					var tm := MeshInstance3D.new()
					tm.mesh = t_mesh
					tm.material_override = mat_ceramic if i % 2 == 0 else mat_glow
					tm.position = Vector3(0, 0.03, -0.22 - i * 0.11)
					tm.rotation_degrees.x = 90.0
					weapon_root.add_child(tm)
					rails.append(tm)
				_box(weapon_root, Vector3(-0.065, 0.03, -0.34), Vector3(0.018, 0.03, 0.26), mat_violet)
				_box(weapon_root, Vector3(0.065, 0.03, -0.34), Vector3(0.018, 0.03, 0.26), mat_violet)
				muzzle_pos = Vector3(0, 0.03, -0.54)

	var flash_mesh := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.085
	sp.height = 0.17
	flash_mesh.mesh = sp
	flash_mesh.material_override = mat_glow
	flash_mesh.position = muzzle_pos
	flash_mesh.visible = false
	weapon_root.add_child(flash_mesh)

	var flash_light := OmniLight3D.new()
	flash_light.light_color = accent_color
	flash_light.light_energy = 0.0
	flash_light.omni_range = 5.0
	flash_light.shadow_enabled = false
	flash_light.position = muzzle_pos + Vector3(0, 0.02, -0.02)
	weapon_root.add_child(flash_light)

	var muzzle := weapon_root.get_node_or_null("Muzzle")
	if muzzle:
		muzzle.position = muzzle_pos

	return {
		"glow_mat": mat_glow,
		"flash_mesh": flash_mesh,
		"flash_light": flash_light,
		"rails": rails,
		"tier": clamped_tier,
	}


static func _pivot(parent: Node3D, p_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = p_name
	n.position = pos
	parent.add_child(n)
	return n


static func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m


static func _capsule(
	parent: Node3D,
	pos: Vector3,
	r: float,
	h: float,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO,
	sc: Vector3 = Vector3.ONE
) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 14
	c.rings = 4
	m.mesh = c
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot_deg
	m.scale = sc
	parent.add_child(m)
	return m


static func _cyl(
	parent: Node3D,
	pos: Vector3,
	r: float,
	h: float,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 14
	m.mesh = c
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot_deg
	parent.add_child(m)
	return m


static func _sphere(
	parent: Node3D,
	pos: Vector3,
	r: float,
	mat: Material,
	sc: Vector3 = Vector3.ONE
) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 14
	s.rings = 8
	m.mesh = s
	m.material_override = mat
	m.position = pos
	m.scale = sc
	parent.add_child(m)
	return m
