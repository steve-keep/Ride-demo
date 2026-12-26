class_name CourseGenerator
extends Node3D

## Procedurally generates the closed-loop Mallorca coastal climb:
## - Path3D / Curve3D headland road loop (~1.2 km) with smooth C1 tangents
## - Weathered asphalt ribbon mesh with gravel shoulders and cliff-side aprons
## - Low limestone cliff parapet markers (single MultiMeshInstance3D draw call)
## - Procedural FastNoiseLite + SurfaceTool terrain conforming smoothly below the road

const ROAD_HALF_WIDTH: float = 3.4
const SHOULDER_WIDTH: float = 1.25
const SKIRT_DROP: float = 4.2
const ROAD_SAMPLE_SPACING: float = 2.0
const TERRAIN_BLEND_START: float = 4.6
const TERRAIN_BLEND_END: float = 26.0
const ROAD_CLEARANCE: float = 0.14
const SPATIAL_CELL_SIZE: float = 28.0

var path_node: Path3D
var curve: Curve3D
var road_mesh_instance: MeshInstance3D
var terrain_mesh_instance: MeshInstance3D
var marker_multimesh: MultiMeshInstance3D

var _loop_length: float = 0.0
var _sample_points: PackedVector3Array = PackedVector3Array()
var _sample_rights: PackedVector3Array = PackedVector3Array()
var _spatial_grid: Dictionary = {}


func build_course() -> void:
	_build_path()
	_cache_road_samples()
	_build_road_mesh()
	_build_cliff_markers()
	_build_terrain_mesh()


func get_loop_length() -> float:
	return _loop_length


## Samples position, tangent frame, and fractional grade at an arc-length distance
## along the closed loop. Wraps seamlessly across loop boundaries.
func sample_pose(distance: float) -> Dictionary:
	if curve == null or _loop_length <= 0.01:
		return {
			"position": Vector3.ZERO,
			"forward": Vector3.FORWARD,
			"right": Vector3.RIGHT,
			"up": Vector3.UP,
			"grade": 0.0,
			"basis": Basis.IDENTITY,
		}

	var wrapped: float = fposmod(distance, _loop_length)
	var step_d: float = 0.75
	var p_curr: Vector3 = curve.sample_baked(wrapped, true)
	var p_prev: Vector3 = curve.sample_baked(fposmod(wrapped - step_d, _loop_length), true)
	var p_next: Vector3 = curve.sample_baked(fposmod(wrapped + step_d, _loop_length), true)

	var delta_vec: Vector3 = p_next - p_prev
	var forward: Vector3 = delta_vec.normalized()
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD

	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	var up: Vector3 = right.cross(forward).normalized()

	var horiz: float = Vector2(delta_vec.x, delta_vec.z).length()
	var grade: float = 0.0
	if horiz > 0.0001:
		grade = clampf(delta_vec.y / horiz, -0.25, 0.25)

	# Godot Basis uses -Z as forward.
	var basis := Basis(right, up, -forward).orthonormalized()

	return {
		"position": p_curr,
		"forward": forward,
		"right": right,
		"up": up,
		"grade": grade,
		"basis": basis,
	}


func _build_path() -> void:
	path_node = Path3D.new()
	path_node.name = "ClimbPath"

	curve = Curve3D.new()
	curve.bake_interval = 1.0

	# Counter-clockwise headland loop (viewed from +Y) so `right` faces the ocean.
	# Rises smoothly from ~14 m along the bay to ~58 m at the coastal ridge crest.
	var waypoints: Array[Vector3] = [
		Vector3(172.0, 14.0, 18.0),
		Vector3(166.0, 17.5, -42.0),
		Vector3(144.0, 22.8, -100.0),
		Vector3(96.0, 29.6, -138.0),
		Vector3(36.0, 38.0, -148.0),
		Vector3(-24.0, 46.2, -132.0),
		Vector3(-82.0, 52.8, -118.0),
		Vector3(-140.0, 57.5, -86.0),
		Vector3(-174.0, 56.8, -28.0),
		Vector3(-172.0, 50.5, 34.0),
		Vector3(-142.0, 42.0, 88.0),
		Vector3(-88.0, 34.2, 120.0),
		Vector3(-26.0, 27.0, 134.0),
		Vector3(42.0, 21.0, 130.0),
		Vector3(106.0, 16.5, 108.0),
		Vector3(154.0, 14.4, 70.0),
	]

	var count: int = waypoints.size()
	for i in range(count):
		var p_prev: Vector3 = waypoints[(i - 1 + count) % count]
		var p_curr: Vector3 = waypoints[i]
		var p_next: Vector3 = waypoints[(i + 1) % count]
		var tangent: Vector3 = (p_next - p_prev) * 0.21
		curve.add_point(p_curr, -tangent, tangent)

	# Explicitly close loop with matching start tangent for C1 continuity.
	var start_tangent: Vector3 = (waypoints[1] - waypoints[count - 1]) * 0.21
	curve.add_point(waypoints[0], -start_tangent, start_tangent)

	path_node.curve = curve
	add_child(path_node)
	_loop_length = curve.get_baked_length()


func _cache_road_samples() -> void:
	_sample_points.clear()
	_sample_rights.clear()
	_spatial_grid.clear()

	var sample_count: int = maxi(64, int(ceil(_loop_length / ROAD_SAMPLE_SPACING)))
	for i in range(sample_count):
		var d: float = (float(i) / float(sample_count)) * _loop_length
		var p: Vector3 = curve.sample_baked(d, true)
		var p_next: Vector3 = curve.sample_baked(fposmod(d + 1.0, _loop_length), true)
		var fwd: Vector3 = (p_next - p).normalized()
		var right: Vector3 = fwd.cross(Vector3.UP).normalized()

		_sample_points.append(p)
		_sample_rights.append(right)

		var cell := Vector2i(int(floor(p.x / SPATIAL_CELL_SIZE)), int(floor(p.z / SPATIAL_CELL_SIZE)))
		if not _spatial_grid.has(cell):
			_spatial_grid[cell] = PackedInt32Array()
		var bucket: PackedInt32Array = _spatial_grid[cell]
		bucket.append(i)
		_spatial_grid[cell] = bucket


func _build_road_mesh() -> void:
	var asphalt_st := SurfaceTool.new()
	asphalt_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var shoulder_st := SurfaceTool.new()
	shoulder_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var count: int = _sample_points.size()
	var uv_tile_m: float = 12.0
	var accum_dist: float = 0.0

	for i in range(count):
		var idx0: int = i
		var idx1: int = (i + 1) % count
		var p0: Vector3 = _sample_points[idx0]
		var p1: Vector3 = _sample_points[idx1]
		var r0_dir: Vector3 = _sample_rights[idx0]
		var r1_dir: Vector3 = _sample_rights[idx1]

		var seg_len: float = p0.distance_to(p1)
		var v0: float = accum_dist / uv_tile_m
		var v1: float = (accum_dist + seg_len) / uv_tile_m
		accum_dist += seg_len

		# Road deck vertices (clockwise from +Y: l0 -> l1 -> r1 -> r0).
		var l0: Vector3 = p0 - r0_dir * ROAD_HALF_WIDTH
		var r0: Vector3 = p0 + r0_dir * ROAD_HALF_WIDTH
		var l1: Vector3 = p1 - r1_dir * ROAD_HALF_WIDTH
		var r1: Vector3 = p1 + r1_dir * ROAD_HALF_WIDTH

		_add_quad_uv(asphalt_st, l0, l1, r1, r0, Vector2(0.0, v0), Vector2(0.0, v1), Vector2(1.0, v1), Vector2(1.0, v0))

		# Beveled gravel/limestone shoulders sloping slightly down from asphalt edge.
		var outer_offset: float = ROAD_HALF_WIDTH + SHOULDER_WIDTH
		var ls0: Vector3 = p0 - r0_dir * outer_offset + Vector3(0.0, -0.32, 0.0)
		var ls1: Vector3 = p1 - r1_dir * outer_offset + Vector3(0.0, -0.32, 0.0)
		var rs0: Vector3 = p0 + r0_dir * outer_offset + Vector3(0.0, -0.32, 0.0)
		var rs1: Vector3 = p1 + r1_dir * outer_offset + Vector3(0.0, -0.32, 0.0)

		# Deep side skirts so cliff edges never show floating seams.
		var lb0: Vector3 = ls0 + Vector3(0.0, -SKIRT_DROP, 0.0)
		var lb1: Vector3 = ls1 + Vector3(0.0, -SKIRT_DROP, 0.0)
		var rb0: Vector3 = rs0 + Vector3(0.0, -SKIRT_DROP, 0.0)
		var rb1: Vector3 = rs1 + Vector3(0.0, -SKIRT_DROP, 0.0)

		var shoulder_col := Color(0.64, 0.60, 0.52)
		var skirt_col := Color(0.56, 0.52, 0.45)

		_add_quad_color(shoulder_st, ls0, ls1, l1, l0, shoulder_col)
		_add_quad_color(shoulder_st, r0, r1, rs1, rs0, shoulder_col)
		_add_quad_color(shoulder_st, lb0, lb1, ls1, ls0, skirt_col)
		_add_quad_color(shoulder_st, rs0, rs1, rb1, rb0, skirt_col)

	asphalt_st.generate_normals()
	shoulder_st.generate_normals()

	var road_mesh: ArrayMesh = asphalt_st.commit()
	var shoulder_mesh: ArrayMesh = shoulder_st.commit()

	road_mesh_instance = MeshInstance3D.new()
	road_mesh_instance.name = "AsphaltRoad"
	road_mesh_instance.mesh = road_mesh
	road_mesh_instance.material_override = _create_asphalt_material()
	road_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road_mesh_instance)

	var shoulder_instance := MeshInstance3D.new()
	shoulder_instance.name = "RoadShoulders"
	shoulder_instance.mesh = shoulder_mesh
	var shoulder_mat := StandardMaterial3D.new()
	shoulder_mat.vertex_color_use_as_albedo = true
	shoulder_mat.roughness = 0.96
	shoulder_mat.metallic = 0.0
	shoulder_instance.material_override = shoulder_mat
	add_child(shoulder_instance)


func _create_asphalt_material() -> StandardMaterial3D:
	var tex_w: int = 256
	var tex_h: int = 256
	var img := Image.create_empty(tex_w, tex_h, false, Image.FORMAT_RGBA8)

	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 901
	noise.frequency = 0.085
	noise.fractal_octaves = 3

	var fine_noise := FastNoiseLite.new()
	fine_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	fine_noise.seed = 1337
	fine_noise.frequency = 0.28

	for y in range(tex_h):
		var v: float = float(y) / float(tex_h)
		for x in range(tex_w):
			var u: float = float(x) / float(tex_w)
			var base: float = 0.28 + noise.get_noise_2d(float(x), float(y)) * 0.04
			base += fine_noise.get_noise_2d(float(x), float(y)) * 0.015

			# Subtle darker worn wheel tracks on left and right lanes.
			var track_l: float = exp(-pow((u - 0.28) / 0.11, 2.0))
			var track_r: float = exp(-pow((u - 0.72) / 0.11, 2.0))
			base -= (track_l + track_r) * 0.032

			var col := Color(base, base * 0.99, base * 0.97, 1.0)

			# Faint weathered limestone-white edge lines.
			var edge_dist: float = minf(absf(u - 0.055), absf(u - 0.945))
			if edge_dist < 0.012:
				col = col.lerp(Color(0.76, 0.74, 0.68), 0.72)

			# Worn dashed center line for grounded speed readability.
			if absf(u - 0.5) < 0.008 and v > 0.16 and v < 0.62:
				col = col.lerp(Color(0.78, 0.75, 0.69), 0.62)

			img.set_pixel(x, y, col)

	var albedo_tex := ImageTexture.create_from_image(img)

	var bump_noise := FastNoiseLite.new()
	bump_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bump_noise.seed = 204
	bump_noise.frequency = 0.16
	var normal_tex := NoiseTexture2D.new()
	normal_tex.width = 128
	normal_tex.height = 128
	normal_tex.seamless = true
	normal_tex.as_normal_map = true
	normal_tex.bump_strength = 1.1
	normal_tex.noise = bump_noise

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = albedo_tex
	mat.roughness = 0.88
	mat.metallic = 0.0
	mat.normal_enabled = true
	mat.normal_scale = 0.28
	mat.normal_texture = normal_tex
	return mat


func _build_cliff_markers() -> void:
	# Low weathered limestone barrier blocks spaced along the seaward edge (1 draw call).
	var spacing_m: float = 14.0
	var count: int = int(floor(_loop_length / spacing_m))

	var box := BoxMesh.new()
	box.size = Vector3(0.46, 0.68, 1.35)

	var block_mat := StandardMaterial3D.new()
	block_mat.albedo_color = Color(0.68, 0.64, 0.56)
	block_mat.roughness = 0.94
	block_mat.metallic = 0.0

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = count

	for i in range(count):
		var dist: float = float(i) * spacing_m
		var pose: Dictionary = sample_pose(dist)
		var pos: Vector3 = pose["position"]
		var right: Vector3 = pose["right"]
		var basis: Basis = pose["basis"]
		var marker_pos: Vector3 = pos + right * (ROAD_HALF_WIDTH + 0.68) + Vector3(0.0, 0.22, 0.0)
		mm.set_instance_transform(i, Transform3D(basis, marker_pos))

	marker_multimesh = MultiMeshInstance3D.new()
	marker_multimesh.name = "SeawardStoneMarkers"
	marker_multimesh.multimesh = mm
	marker_multimesh.material_override = block_mat
	add_child(marker_multimesh)


func _build_terrain_mesh() -> void:
	var grid_x: int = 128
	var grid_z: int = 112
	var min_x: float = -320.0
	var max_x: float = 320.0
	var min_z: float = -280.0
	var max_z: float = 280.0
	var step_x: float = (max_x - min_x) / float(grid_x - 1)
	var step_z: float = (max_z - min_z) / float(grid_z - 1)

	var noise_macro := FastNoiseLite.new()
	noise_macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise_macro.seed = 77
	noise_macro.frequency = 0.0068
	noise_macro.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise_macro.fractal_octaves = 4

	var noise_detail := FastNoiseLite.new()
	noise_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise_detail.seed = 313
	noise_detail.frequency = 0.032
	noise_detail.fractal_octaves = 3

	var positions := PackedVector3Array()
	var road_dists := PackedFloat32Array()
	positions.resize(grid_x * grid_z)
	road_dists.resize(grid_x * grid_z)

	for gz in range(grid_z):
		var z: float = min_z + float(gz) * step_z
		for gx in range(grid_x):
			var x: float = min_x + float(gx) * step_x
			var idx: int = gz * grid_x + gx

			var nearest: Dictionary = _find_nearest_road_point(x, z)
			var road_d: float = nearest["dist"]
			var road_y: float = nearest["road_y"]
			var signed_side: float = nearest["signed_side"] # > 0 = seaward, < 0 = inland

			var macro_n: float = noise_macro.get_noise_2d(x, z)
			var detail_n: float = noise_detail.get_noise_2d(x, z)

			# Raw headland height: rises inland toward limestone ridges, drops sharply to sea outside.
			var center_dist_norm: float = Vector2(x / 195.0, z / 160.0).length()
			var base_h: float = 0.0

			if signed_side < 0.0:
				# Inland side climbs gently into terraced Mallorcan limestone ridges.
				var inland_rise: float = clampf((-signed_side) * 0.42, 0.0, 56.0)
				var island_core: float = maxf(0.0, 1.0 - center_dist_norm) * 24.0
				base_h = road_y + inland_rise + island_core + macro_n * 22.0 + detail_n * 3.8
			else:
				# Seaward cliff plunges steeply beneath sea level (y = 0).
				var drop: float = pow(clampf(signed_side / 52.0, 0.0, 2.6), 1.35) * 44.0
				base_h = road_y - drop + macro_n * 11.0 + detail_n * 2.4

			# Outside outer headland perimeter, ensure terrain dips cleanly under ocean.
			if center_dist_norm > 1.08:
				var ocean_sink: float = clampf((center_dist_norm - 1.08) * 95.0, 0.0, 68.0)
				base_h -= ocean_sink

			# Conform smoothly below the road deck so hills never clip through asphalt.
			var conformed_y: float = base_h
			var target_y: float = road_y - ROAD_CLEARANCE
			if road_d <= TERRAIN_BLEND_START:
				conformed_y = target_y
			elif road_d < TERRAIN_BLEND_END:
				var t: float = (road_d - TERRAIN_BLEND_START) / (TERRAIN_BLEND_END - TERRAIN_BLEND_START)
				# Seaward edge drops faster for a cleaner coastal cliff silhouette.
				if signed_side > 0.0:
					t = pow(t, 0.78)
				var blend: float = t * t * (3.0 - 2.0 * t)
				conformed_y = lerpf(target_y, base_h, blend)
				# Safety clamp right beside the shoulder prevents steep noise spikes peeking up.
				if road_d < TERRAIN_BLEND_START + 4.0:
					conformed_y = minf(conformed_y, target_y + 0.15)

			positions[idx] = Vector3(x, conformed_y, z)
			road_dists[idx] = road_d

	# Compute vertex normals smoothly from heightfield neighbors for rock/scrub coloring.
	var normals := PackedVector3Array()
	normals.resize(grid_x * grid_z)
	for gz in range(grid_z):
		var z_prev: int = maxi(0, gz - 1)
		var z_next: int = mini(grid_z - 1, gz + 1)
		for gx in range(grid_x):
			var x_prev: int = maxi(0, gx - 1)
			var x_next: int = mini(grid_x - 1, gx + 1)
			var hl: float = positions[gz * grid_x + x_prev].y
			var hr: float = positions[gz * grid_x + x_next].y
			var hd: float = positions[z_prev * grid_x + gx].y
			var hu: float = positions[z_next * grid_x + gx].y
			var n := Vector3(hl - hr, 2.0 * step_x, hd - hu).normalized()
			normals[gz * grid_x + gx] = n

	var colors := PackedColorArray()
	colors.resize(grid_x * grid_z)

	var col_wet_rock := Color(0.36, 0.34, 0.30)
	var col_limestone_pale := Color(0.71, 0.67, 0.59)
	var col_limestone_warm := Color(0.58, 0.53, 0.45)
	var col_scrub_olive := Color(0.42, 0.45, 0.33)
	var col_scrub_dry := Color(0.54, 0.50, 0.38)
	var col_road_verge := Color(0.62, 0.58, 0.50)

	for i in range(positions.size()):
		var p: Vector3 = positions[i]
		var n: Vector3 = normals[i]
		var rd: float = road_dists[i]
		var tone_var: float = clampf(noise_detail.get_noise_2d(p.x * 1.4, p.z * 1.4) * 0.5 + 0.5, 0.0, 1.0)

		var rock_col: Color = col_limestone_warm.lerp(col_limestone_pale, tone_var)
		var scrub_col: Color = col_scrub_olive.lerp(col_scrub_dry, tone_var)

		# Blend scrub on gentler slopes, pale limestone on steeper cliff faces.
		var slope_rock: float = clampf((0.86 - n.y) / 0.24, 0.0, 1.0)
		var col: Color = scrub_col.lerp(rock_col, slope_rock)

		# Sun-bleached dusty verge right next to the road.
		if rd < 10.5:
			var verge_t: float = 1.0 - clampf((rd - TERRAIN_BLEND_START) / 5.9, 0.0, 1.0)
			col = col.lerp(col_road_verge, verge_t * 0.65)

		# Damp coastal limestone band near sea level.
		if p.y < 5.0:
			var shore_t: float = clampf((5.0 - p.y) / 5.5, 0.0, 1.0)
			col = col.lerp(col_wet_rock, shore_t * 0.85)

		colors[i] = col

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for gz in range(grid_z - 1):
		for gx in range(grid_x - 1):
			var i00: int = gz * grid_x + gx
			var i10: int = i00 + 1
			var i01: int = (gz + 1) * grid_x + gx
			var i11: int = i01 + 1

			# Clockwise from +Y: (i00, i10, i11) and (i00, i11, i01).
			_add_vertex_data(st, positions[i00], normals[i00], colors[i00], Vector2(float(gx) * 0.12, float(gz) * 0.12))
			_add_vertex_data(st, positions[i10], normals[i10], colors[i10], Vector2(float(gx + 1) * 0.12, float(gz) * 0.12))
			_add_vertex_data(st, positions[i11], normals[i11], colors[i11], Vector2(float(gx + 1) * 0.12, float(gz + 1) * 0.12))

			_add_vertex_data(st, positions[i00], normals[i00], colors[i00], Vector2(float(gx) * 0.12, float(gz) * 0.12))
			_add_vertex_data(st, positions[i11], normals[i11], colors[i11], Vector2(float(gx + 1) * 0.12, float(gz + 1) * 0.12))
			_add_vertex_data(st, positions[i01], normals[i01], colors[i01], Vector2(float(gx) * 0.12, float(gz + 1) * 0.12))

	var terrain_mesh: ArrayMesh = st.commit()

	var rock_noise := FastNoiseLite.new()
	rock_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rock_noise.seed = 512
	rock_noise.frequency = 0.08
	rock_noise.fractal_octaves = 3
	var rock_normal := NoiseTexture2D.new()
	rock_normal.width = 256
	rock_normal.height = 256
	rock_normal.seamless = true
	rock_normal.as_normal_map = true
	rock_normal.bump_strength = 2.0
	rock_normal.noise = rock_noise

	var terrain_mat := StandardMaterial3D.new()
	terrain_mat.vertex_color_use_as_albedo = true
	terrain_mat.roughness = 0.94
	terrain_mat.metallic = 0.0
	terrain_mat.normal_enabled = true
	terrain_mat.normal_scale = 0.35
	terrain_mat.normal_texture = rock_normal

	terrain_mesh_instance = MeshInstance3D.new()
	terrain_mesh_instance.name = "CoastalTerrain"
	terrain_mesh_instance.mesh = terrain_mesh
	terrain_mesh_instance.material_override = terrain_mat
	add_child(terrain_mesh_instance)


func _find_nearest_road_point(x: float, z: float) -> Dictionary:
	var best_dist_sq: float = INF
	var best_idx: int = 0
	var cx: int = int(floor(x / SPATIAL_CELL_SIZE))
	var cz: int = int(floor(z / SPATIAL_CELL_SIZE))
	var found_in_grid: bool = false

	# Search 3x3 local cells first (O(1) for vertices near road).
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if not _spatial_grid.has(key):
				continue
			var bucket: PackedInt32Array = _spatial_grid[key]
			for s_idx in bucket:
				var sp: Vector3 = _sample_points[s_idx]
				var ddx: float = x - sp.x
				var ddz: float = z - sp.z
				var dsq: float = ddx * ddx + ddz * ddz
				if dsq < best_dist_sq:
					best_dist_sq = dsq
					best_idx = s_idx
					found_in_grid = true

	# Fallback coarse scan for distant cliff/ocean vertices.
	if not found_in_grid:
		var count: int = _sample_points.size()
		for i in range(0, count, 3):
			var sp: Vector3 = _sample_points[i]
			var ddx: float = x - sp.x
			var ddz: float = z - sp.z
			var dsq: float = ddx * ddx + ddz * ddz
			if dsq < best_dist_sq:
				best_dist_sq = dsq
				best_idx = i

	var best_p: Vector3 = _sample_points[best_idx]
	var best_right: Vector3 = _sample_rights[best_idx]
	var offset_xz := Vector3(x - best_p.x, 0.0, z - best_p.z)
	var signed_side: float = offset_xz.dot(best_right)

	return {
		"dist": sqrt(best_dist_sq),
		"road_y": best_p.y,
		"signed_side": signed_side,
	}


static func _add_quad_uv(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	uva: Vector2,
	uvb: Vector2,
	uvc: Vector2,
	uvd: Vector2
) -> void:
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_uv(uvc)
	st.add_vertex(c)

	st.set_uv(uva)
	st.add_vertex(a)
	st.set_uv(uvc)
	st.add_vertex(c)
	st.set_uv(uvd)
	st.add_vertex(d)


static func _add_quad_color(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	col: Color
) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)

	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(c)
	st.set_color(col)
	st.add_vertex(d)


static func _add_vertex_data(
	st: SurfaceTool,
	pos: Vector3,
	norm: Vector3,
	col: Color,
	uv: Vector2
) -> void:
	st.set_normal(norm)
	st.set_color(col)
	st.set_uv(uv)
	st.add_vertex(pos)
