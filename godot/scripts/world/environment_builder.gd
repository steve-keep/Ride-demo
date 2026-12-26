class_name EnvironmentBuilder
extends RefCounted

## Builds the grounded sunlit Mallorca coastal environment:
## - WorldEnvironment with ACES tonemapping, Mediterranean sky, and warm depth fog
## - Low-angle DirectionalLight3D with soft PCF shadows
## - Desaturated ocean plane at y = 0 with gently animated procedural ripples


static func build(parent: Node3D) -> Dictionary:
	var sun: DirectionalLight3D = _create_sun(parent)
	var world_env: WorldEnvironment = _create_world_environment(parent)
	var ocean: MeshInstance3D = _create_ocean(parent)

	return {
		"sun": sun,
		"world_environment": world_env,
		"ocean": ocean,
		"ocean_material": ocean.material_override as StandardMaterial3D,
	}


static func _create_sun(parent: Node3D) -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "CoastalSun"
	# Low-angle golden Mediterranean sun (~22 deg elevation) grazing limestone cliffs.
	sun.rotation_degrees = Vector3(-22.0, -48.0, 0.0)
	sun.light_color = Color(1.0, 0.92, 0.79)
	sun.light_energy = 2.35
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	# Balanced shadow splits for crisp rider/road shadows and low mobile GPU cost.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 175.0
	sun.directional_shadow_fade_start = 0.82
	parent.add_child(sun)
	return sun


static func _create_world_environment(parent: Node3D) -> WorldEnvironment:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.29, 0.46, 0.68)
	sky_mat.sky_horizon_color = Color(0.84, 0.79, 0.70)
	sky_mat.sky_curve = 0.14
	sky_mat.ground_horizon_color = Color(0.71, 0.68, 0.60)
	sky_mat.ground_bottom_color = Color(0.22, 0.27, 0.28)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.12
	sky_mat.energy_multiplier = 1.0

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	# ACES tonemapping for filmic sunlit highlight roll-off without oversaturation.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 4.5

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.72
	env.ambient_light_energy = 0.65

	# Subtle warm coastal depth fog (supported identically on Forward+ and Mobile).
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.82, 0.78, 0.71)
	env.fog_light_energy = 0.82
	env.fog_depth_begin = 95.0
	env.fog_depth_end = 760.0
	env.fog_depth_curve = 1.35
	env.fog_sky_affect = 0.20

	# Grounded desaturated film response.
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.88
	env.adjustment_contrast = 1.04
	env.adjustment_brightness = 1.0

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	parent.add_child(world_env)
	return world_env


static func _create_ocean(parent: Node3D) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2400.0, 2400.0)
	plane.subdivide_width = 24
	plane.subdivide_depth = 24

	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 418
	noise.frequency = 0.045
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3

	var normal_tex := NoiseTexture2D.new()
	normal_tex.width = 256
	normal_tex.height = 256
	normal_tex.seamless = true
	normal_tex.as_normal_map = true
	normal_tex.bump_strength = 1.5
	normal_tex.noise = noise

	var ocean_mat := StandardMaterial3D.new()
	# Deep muted Mediterranean slate-teal (avoids plastic bright cyan).
	ocean_mat.albedo_color = Color(0.14, 0.28, 0.36)
	ocean_mat.roughness = 0.22
	ocean_mat.metallic = 0.08
	ocean_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	ocean_mat.normal_enabled = true
	ocean_mat.normal_scale = 0.42
	ocean_mat.normal_texture = normal_tex
	ocean_mat.uv1_scale = Vector3(54.0, 54.0, 1.0)

	var ocean := MeshInstance3D.new()
	ocean.name = "OceanPlane"
	ocean.mesh = plane
	ocean.material_override = ocean_mat
	ocean.position = Vector3(0.0, 0.0, 0.0)
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ocean)
	return ocean


## Gently scrolls ocean ripple normals for calm coastal shimmer.
static func animate_ocean(ocean_mat: StandardMaterial3D, delta: float) -> void:
	if ocean_mat == null:
		return
	var offset: Vector3 = ocean_mat.uv1_offset
	offset.x = fposmod(offset.x + delta * 0.014, 1.0)
	offset.y = fposmod(offset.y + delta * 0.009, 1.0)
	ocean_mat.uv1_offset = offset
