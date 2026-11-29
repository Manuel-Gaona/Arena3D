extends RefCounted
class_name VisualKit
## Biblioteca central de direccion de arte: paleta unificada, materiales PBR ligeros con mapas de
## normales compartidos (cambio de mapa instantaneo sin tirones), shaders cacheados y post-procesado Forward+.

static var _cache: Dictionary = {}
static var _grid_shader: Shader = null
static var _wood_shader: Shader = null
static var _turf_shader: Shader = null
static var _hazard_shader: Shader = null
static var _prewarmed: bool = false

# Paleta profesional AA estilizada (superficies neutras + acentos focales controlados)
const INK := Color(0.055, 0.065, 0.085)
const GRAPHITE := Color(0.13, 0.14, 0.16)
const GUNMETAL := Color(0.22, 0.24, 0.27)
const CONCRETE := Color(0.58, 0.59, 0.60)
const OFFWHITE := Color(0.82, 0.82, 0.80)
const ACCENT_CORAL := Color(1.0, 0.36, 0.31)
const ACCENT_TEAL := Color(0.25, 0.78, 0.72)
const ACCENT_AMBER := Color(0.98, 0.70, 0.30)
const TEXT := Color(0.93, 0.94, 0.96)
const TEXT_MUTED := Color(0.60, 0.64, 0.70)


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func clear_cache() -> void:
	_cache.clear()
	_prewarmed = false


static func prewarm() -> void:
	if _prewarmed or is_headless():
		return
	_prewarmed = true
	# Pre-generar los 3 mapas de normales base compartidos (128x128, 2 octavas = <2ms total)
	# y compilar los 4 shaders base una sola vez al inicio.
	_shared_normal_tex(0.025, 4.5)
	_shared_normal_tex(0.045, 3.0)
	_shared_normal_tex(0.060, 5.0)
	_ensure_shaders()


static func _shared_normal_tex(frequency: float, bump: float) -> NoiseTexture2D:
	# Cuantizar frecuencia y bump en 3 perfiles compartidos para no generar decenas de texturas distintas
	var q_freq := snappedf(frequency, 0.02)
	var q_bump := snappedf(bump, 2.0)
	var cache_key := "sh_nrm:%.2f:%.1f" % [q_freq, q_bump]
	if _cache.has(cache_key):
		return _cache[cache_key] as NoiseTexture2D

	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.frequency = maxf(0.015, q_freq)
	noise.fractal_octaves = 2
	noise.seed = 1337

	var tex := NoiseTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	tex.as_normal_map = true
	tex.bump_strength = clampf(q_bump, 1.5, 8.0)
	tex.noise = noise

	_cache[cache_key] = tex
	return tex


static func noise_tex(
	key: String,
	frequency: float,
	octaves: int,
	as_normal: bool = false,
	bump: float = 6.0,
	ramp_a: Color = Color.BLACK,
	ramp_b: Color = Color.WHITE
) -> NoiseTexture2D:
	if as_normal:
		return _shared_normal_tex(frequency, bump)

	var cache_key := "ntex:%s:%.2f:%s:%s" % [
		key, frequency, ramp_a.to_html(false), ramp_b.to_html(false)
	]
	if _cache.has(cache_key):
		return _cache[cache_key] as NoiseTexture2D

	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.frequency = frequency
	noise.fractal_octaves = mini(octaves, 2)
	noise.seed = key.hash()

	var tex := NoiseTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	tex.noise = noise

	var grad := Gradient.new()
	grad.colors = PackedColorArray([ramp_a, ramp_b])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	tex.color_ramp = grad

	_cache[cache_key] = tex
	return tex


static func pbr(key: String, albedo: Color, roughness: float, metallic: float, opts: Dictionary = {}) -> Material:
	var cache_key := "pbr:%s:%s:%.2f:%.2f:%s" % [key, albedo.to_html(true), roughness, metallic, str(opts)]
	if _cache.has(cache_key):
		return _cache[cache_key] as Material

	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic

	if is_headless():
		_cache[cache_key] = mat
		return mat

	var freq := float(opts.get("noise_freq", 0.025))
	var bump := float(opts.get("bump", 4.5))
	var normal_scale := float(opts.get("normal_scale", 0.45))
	var uv_scale := float(opts.get("uv_scale", 0.25))

	# Reutilizar mapa de normales compartido en lugar de generar 3 texturas 512x512 nuevas por cada color
	if bump > 0.1:
		mat.normal_enabled = true
		mat.normal_texture = _shared_normal_tex(freq, bump)
		mat.normal_scale = normal_scale
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE * uv_scale

	if opts.has("emission"):
		var e_col: Color = opts["emission"]
		mat.emission_enabled = true
		mat.emission = e_col
		mat.emission_energy_multiplier = float(opts.get("emission_energy", 1.0))

	_cache[cache_key] = mat
	return mat


static func emissive(key: String, color: Color, energy: float = 1.2) -> StandardMaterial3D:
	var cache_key := "emi:%s:%s:%.2f" % [key, color.to_html(false), energy]
	if _cache.has(cache_key):
		return _cache[cache_key] as StandardMaterial3D

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.28
	mat.metallic = 0.25
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	_cache[cache_key] = mat
	return mat


static func _ensure_shaders() -> void:
	if _grid_shader == null:
		_grid_shader = Shader.new()
		_grid_shader.code = """
shader_type spatial;
uniform vec3 base_color : source_color;
uniform vec3 line_color : source_color;
uniform float tile_size = 4.0;
uniform float emit_energy = 0.45;
uniform sampler2D noise_normal : hint_normal;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv_p = wp.xz * 0.14;
	vec2 g = abs(fract(wp.xz / tile_size - 0.5) - 0.5) / max(fwidth(wp.xz / tile_size), vec2(0.002));
	float line = (1.0 - min(min(g.x, g.y), 1.0)) * 0.72;
	float checker = mod(floor(wp.x / tile_size) + floor(wp.z / tile_size), 2.0);
	vec3 col = mix(base_color * 0.94, base_color * 1.06, checker);
	ALBEDO = mix(col, line_color, line);
	EMISSION = line_color * (line * emit_energy);
	ROUGHNESS = mix(0.68, 0.30, line);
	METALLIC = mix(0.22, 0.45, line);
	NORMAL_MAP = texture(noise_normal, uv_p).rgb;
	NORMAL_MAP_DEPTH = 0.40;
}
"""
	if _wood_shader == null:
		_wood_shader = Shader.new()
		_wood_shader.code = """
shader_type spatial;
uniform vec3 c1 : source_color;
uniform vec3 c2 : source_color;
uniform sampler2D noise_normal : hint_normal;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv_p = wp.xz * 0.12;
	float grain = sin(wp.x * 2.2 + sin(wp.z * 0.42) * 2.1) * 0.5 + 0.5;
	float plank = step(0.965, fract(wp.z * 0.32));
	vec3 col = mix(c2, c1, grain);
	ALBEDO = mix(col, c2 * 0.52, plank);
	ROUGHNESS = mix(0.64, 0.88, plank);
	METALLIC = 0.04;
	NORMAL_MAP = texture(noise_normal, uv_p).rgb;
	NORMAL_MAP_DEPTH = 0.38;
}
"""
	if _turf_shader == null:
		_turf_shader = Shader.new()
		_turf_shader.code = """
shader_type spatial;
uniform vec3 c1 : source_color;
uniform vec3 c2 : source_color;
uniform sampler2D noise_normal : hint_normal;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv_p = wp.xz * 0.18;
	float stripe = mod(floor(wp.x / 5.0), 2.0);
	float dist_c = length(wp.xz);
	float ring = smoothstep(0.24, 0.04, abs(dist_c - 12.0));
	float box_line = smoothstep(0.20, 0.03, abs(abs(wp.x) - 24.0)) * step(abs(wp.z), 16.0);
	float lines = max(ring, box_line);
	vec3 col = mix(c1, c2, stripe);
	ALBEDO = mix(col, vec3(0.86, 0.87, 0.84), lines * 0.85);
	EMISSION = vec3(0.86, 0.87, 0.84) * lines * 0.25;
	ROUGHNESS = mix(0.82, 0.55, lines);
	NORMAL_MAP = texture(noise_normal, uv_p).rgb;
	NORMAL_MAP_DEPTH = 0.45;
}
"""
	if _hazard_shader == null:
		_hazard_shader = Shader.new()
		_hazard_shader.code = """
shader_type spatial;
uniform vec3 ca : source_color;
uniform vec3 cb : source_color;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float s = step(0.5, fract((wp.x + wp.z + wp.y) * 1.1));
	ALBEDO = mix(ca, cb, s);
	ROUGHNESS = 0.52;
	METALLIC = 0.22;
}
"""


static func grid_floor(key: String, base_col: Color, line_col: Color, tile_size: float = 4.0, emit_strength: float = 0.45) -> Material:
	var cache_key := "grid:%s:%s:%s:%.1f:%.2f" % [key, base_col.to_html(false), line_col.to_html(false), tile_size, emit_strength]
	if _cache.has(cache_key):
		return _cache[cache_key] as Material

	if is_headless():
		return pbr(key + "_hl", base_col, 0.7, 0.2)

	_ensure_shaders()
	var mat := ShaderMaterial.new()
	mat.shader = _grid_shader
	mat.set_shader_parameter("base_color", base_col)
	mat.set_shader_parameter("line_color", line_col)
	mat.set_shader_parameter("tile_size", tile_size)
	mat.set_shader_parameter("emit_energy", emit_strength)
	mat.set_shader_parameter("noise_normal", _shared_normal_tex(0.03, 5.0))
	_cache[cache_key] = mat
	return mat


static func wood(key: String, light_wood: Color, dark_wood: Color) -> Material:
	var cache_key := "wood:%s:%s:%s" % [key, light_wood.to_html(false), dark_wood.to_html(false)]
	if _cache.has(cache_key):
		return _cache[cache_key] as Material

	if is_headless():
		return pbr(key + "_hl", light_wood, 0.76, 0.0)

	_ensure_shaders()
	var mat := ShaderMaterial.new()
	mat.shader = _wood_shader
	mat.set_shader_parameter("c1", light_wood)
	mat.set_shader_parameter("c2", dark_wood)
	mat.set_shader_parameter("noise_normal", _shared_normal_tex(0.04, 4.5))
	_cache[cache_key] = mat
	return mat


static func turf(key: String, c1: Color, c2: Color) -> Material:
	var cache_key := "turf:%s:%s:%s" % [key, c1.to_html(false), c2.to_html(false)]
	if _cache.has(cache_key):
		return _cache[cache_key] as Material

	if is_headless():
		return pbr(key + "_hl", c1, 0.8, 0.0)

	_ensure_shaders()
	var mat := ShaderMaterial.new()
	mat.shader = _turf_shader
	mat.set_shader_parameter("c1", c1)
	mat.set_shader_parameter("c2", c2)
	mat.set_shader_parameter("noise_normal", _shared_normal_tex(0.06, 5.0))
	_cache[cache_key] = mat
	return mat


static func hazard_stripes(color_a: Color, color_b: Color) -> Material:
	var cache_key := "haz:%s:%s" % [color_a.to_html(false), color_b.to_html(false)]
	if _cache.has(cache_key):
		return _cache[cache_key] as Material

	if is_headless():
		return pbr("haz_hl", color_a, 0.6, 0.2)

	_ensure_shaders()
	var mat := ShaderMaterial.new()
	mat.shader = _hazard_shader
	mat.set_shader_parameter("ca", color_a)
	mat.set_shader_parameter("cb", color_b)
	_cache[cache_key] = mat
	return mat


static func configure_environment(env: Environment, sun: DirectionalLight3D, p: Dictionary) -> void:
	if is_headless():
		return

	if env != null:
		env.background_mode = Environment.BG_SKY
		if env.sky == null:
			env.sky = Sky.new()
		if not (env.sky.sky_material is ProceduralSkyMaterial):
			env.sky.sky_material = ProceduralSkyMaterial.new()

		var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
		sky_mat.sky_top_color = p.get("sky_top", Color(0.12, 0.22, 0.38))
		sky_mat.sky_horizon_color = p.get("sky_horizon", Color(0.45, 0.56, 0.72))
		sky_mat.ground_bottom_color = p.get("ground_bottom", INK)
		sky_mat.ground_horizon_color = p.get("ground_horizon", sky_mat.sky_horizon_color.darkened(0.4))
		sky_mat.sky_energy_multiplier = float(p.get("sky_energy", 1.0))
		sky_mat.sun_angle_max = 20.0

		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = float(p.get("ambient_energy", 0.55))
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = float(p.get("exposure", 1.02))
		env.tonemap_white = 6.0

		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 1.6
		env.ssao_power = 1.5

		env.ssil_enabled = true
		env.ssil_intensity = 0.45
		env.ssil_radius = 4.0

		env.glow_enabled = true
		env.glow_intensity = 0.60
		env.glow_strength = 0.90
		env.glow_bloom = 0.04
		env.glow_hdr_threshold = 1.05
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_light_color = p.get("fog_color", Color(0.32, 0.40, 0.54))
		env.fog_density = float(p.get("fog_density", 0.003))
		env.fog_aerial_perspective = 0.35
		env.fog_sky_affect = 0.6

		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = float(p.get("vol_fog_density", 0.014))
		env.volumetric_fog_albedo = p.get("vol_fog_albedo", Color(0.48, 0.58, 0.72))
		env.volumetric_fog_anisotropy = 0.35
		env.volumetric_fog_length = 80.0

		env.adjustment_enabled = true
		env.adjustment_contrast = 1.06
		env.adjustment_saturation = float(p.get("saturation", 0.95))

	if sun != null:
		sun.light_color = p.get("sun_color", Color(1.0, 0.96, 0.90))
		sun.light_energy = float(p.get("sun_energy", 1.15))
		sun.rotation_degrees = p.get("sun_rot", Vector3(-42.0, -35.0, 0.0))
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 140.0
		sun.directional_shadow_blend_splits = true
		sun.shadow_blur = 1.4
		sun.light_angular_distance = 1.2
		sun.shadow_normal_bias = 1.2
