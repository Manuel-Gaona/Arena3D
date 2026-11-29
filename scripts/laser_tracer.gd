extends Node3D
## Efecto visual avanzado del rayo laser: nucleo blanco brillante + halo de color + flash de impacto.

const DURATION := 0.16

var _elapsed := 0.0
var _core_mat: StandardMaterial3D
var _outer_mat: StandardMaterial3D
var _impact_mat: StandardMaterial3D
var _impact_light: OmniLight3D


func setup(from_pos: Vector3, to_pos: Vector3, color: Color, did_hit: bool) -> void:
	var distance := from_pos.distance_to(to_pos)
	if distance < 0.05:
		queue_free()
		return

	var mid := (from_pos + to_pos) * 0.5
	var direction := (to_pos - from_pos).normalized()
	var up := Vector3.UP if absf(direction.dot(Vector3.UP)) <= 0.99 else Vector3.RIGHT

	# Nucleo interior blanco incandescente
	var core := MeshInstance3D.new()
	var c_mesh := CylinderMesh.new()
	c_mesh.top_radius = 0.016
	c_mesh.bottom_radius = 0.016
	c_mesh.height = distance
	c_mesh.radial_segments = 6
	core.mesh = c_mesh
	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_core_mat.emission_enabled = true
	_core_mat.emission = Color.WHITE
	_core_mat.emission_energy_multiplier = 3.0
	_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.material_override = _core_mat
	add_child(core)
	core.global_position = mid
	core.look_at(to_pos, up)
	core.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	# Halo exterior coloreado
	var outer := MeshInstance3D.new()
	var o_mesh := CylinderMesh.new()
	o_mesh.top_radius = 0.048
	o_mesh.bottom_radius = 0.048
	o_mesh.height = distance
	o_mesh.radial_segments = 8
	outer.mesh = o_mesh
	_outer_mat = StandardMaterial3D.new()
	_outer_mat.albedo_color = Color(color.r, color.g, color.b, 0.55)
	_outer_mat.emission_enabled = true
	_outer_mat.emission = color
	_outer_mat.emission_energy_multiplier = 2.2
	_outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer.material_override = _outer_mat
	add_child(outer)
	outer.global_position = mid
	outer.look_at(to_pos, up)
	outer.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	if did_hit:
		var spark := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.18
		sphere.height = 0.36
		spark.mesh = sphere
		_impact_mat = StandardMaterial3D.new()
		_impact_mat.albedo_color = Color(1.0, 0.95, 0.65, 1.0)
		_impact_mat.emission_enabled = true
		_impact_mat.emission = color.lerp(Color.WHITE, 0.5)
		_impact_mat.emission_energy_multiplier = 5.0
		_impact_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_impact_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark.material_override = _impact_mat
		add_child(spark)
		spark.global_position = to_pos

		_impact_light = OmniLight3D.new()
		_impact_light.light_color = color
		_impact_light.light_energy = 2.5
		_impact_light.omni_range = 4.5
		add_child(_impact_light)
		_impact_light.global_position = to_pos


func _process(delta: float) -> void:
	_elapsed += delta
	var alpha := clampf(1.0 - (_elapsed / DURATION), 0.0, 1.0)
	if _core_mat:
		_core_mat.albedo_color.a = alpha
	if _outer_mat:
		_outer_mat.albedo_color.a = alpha * 0.55
	if _impact_mat:
		_impact_mat.albedo_color.a = alpha
	if _impact_light:
		_impact_light.light_energy = 2.5 * alpha
	if _elapsed >= DURATION:
		queue_free()
