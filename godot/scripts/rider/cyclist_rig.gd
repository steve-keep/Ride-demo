class_name CyclistRig
extends Node3D

## Code-built road bike + capsule rider rig for the Mallorca cycling spike.
## Forward direction is local -Z. Origin sits at the tire contact patch (y = 0).

const WHEEL_RADIUS: float = 0.34

var _lean_root: Node3D
var _front_wheel: Node3D
var _rear_wheel: Node3D
var _rider_body: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _torso_pivot: Node3D

var _wheel_angle: float = 0.0
var _crank_phase: float = 0.0
var _current_lean: float = 0.0
var _prev_forward: Vector3 = Vector3.FORWARD


func build_rig() -> void:
	_lean_root = Node3D.new()
	_lean_root.name = "LeanRoot"
	add_child(_lean_root)

	var frame_mat := _make_material(Color(0.16, 0.18, 0.21), 0.38, 0.35)
	var metal_mat := _make_material(Color(0.58, 0.60, 0.63), 0.28, 0.85)
	var tire_mat := _make_material(Color(0.11, 0.12, 0.14), 0.88, 0.0)
	var jersey_mat := _make_material(Color(0.24, 0.37, 0.44), 0.78, 0.0)
	var bib_mat := _make_material(Color(0.13, 0.15, 0.17), 0.82, 0.0)
	var helmet_mat := _make_material(Color(0.86, 0.85, 0.81), 0.32, 0.05)
	var skin_mat := _make_material(Color(0.76, 0.60, 0.48), 0.72, 0.0)

	# Wheel hubs along -Z (forward).
	var rear_hub := Vector3(0.0, WHEEL_RADIUS, 0.52)
	var front_hub := Vector3(0.0, WHEEL_RADIUS, -0.52)
	var bb := Vector3(0.0, 0.30, 0.10)           # bottom bracket
	var seat_top := Vector3(0.0, 0.82, 0.27)     # seat cluster
	var head_bot := Vector3(0.0, 0.64, -0.34)    # lower head tube
	var head_top := Vector3(0.0, 0.82, -0.30)    # upper head tube
	var stem_tip := Vector3(0.0, 0.88, -0.40)    # handlebar center
	var saddle_pos := Vector3(0.0, 0.94, 0.31)

	# Wheels with visible cross spokes so speed reads clearly on mobile.
	_rear_wheel = _build_wheel("RearWheel", rear_hub, tire_mat, metal_mat)
	_front_wheel = _build_wheel("FrontWheel", front_hub, tire_mat, metal_mat)
	_lean_root.add_child(_rear_wheel)
	_lean_root.add_child(_front_wheel)

	# Diamond road bike frame + fork + seatpost.
	_add_tube(_lean_root, rear_hub + Vector3(0.055, 0, 0), bb + Vector3(0.03, 0, 0), 0.013, frame_mat)
	_add_tube(_lean_root, rear_hub + Vector3(-0.055, 0, 0), bb + Vector3(-0.03, 0, 0), 0.013, frame_mat)
	_add_tube(_lean_root, rear_hub + Vector3(0.055, 0, 0), seat_top + Vector3(0.02, 0, 0), 0.011, frame_mat)
	_add_tube(_lean_root, rear_hub + Vector3(-0.055, 0, 0), seat_top + Vector3(-0.02, 0, 0), 0.011, frame_mat)
	_add_tube(_lean_root, bb, seat_top, 0.020, frame_mat)
	_add_tube(_lean_root, bb, head_bot, 0.023, frame_mat)
	_add_tube(_lean_root, seat_top, head_top, 0.018, frame_mat)
	_add_tube(_lean_root, head_bot, head_top, 0.022, frame_mat)
	_add_tube(_lean_root, head_bot, front_hub + Vector3(0.05, 0, 0), 0.014, frame_mat)
	_add_tube(_lean_root, head_bot, front_hub + Vector3(-0.05, 0, 0), 0.014, frame_mat)
	_add_tube(_lean_root, seat_top, saddle_pos, 0.014, metal_mat)
	_add_tube(_lean_root, head_top, stem_tip, 0.016, metal_mat)

	# Drop handlebar bar.
	_add_tube(_lean_root, stem_tip + Vector3(-0.21, 0, 0), stem_tip + Vector3(0.21, 0, 0), 0.014, frame_mat)
	# Saddle.
	var saddle := MeshInstance3D.new()
	var saddle_mesh := BoxMesh.new()
	saddle_mesh.size = Vector3(0.14, 0.04, 0.25)
	saddle.mesh = saddle_mesh
	saddle.material_override = bib_mat
	saddle.position = saddle_pos
	_lean_root.add_child(saddle)

	# Rider assembly.
	_rider_body = Node3D.new()
	_rider_body.name = "RiderBody"
	_rider_body.position = saddle_pos + Vector3(0.0, 0.07, 0.02)
	_lean_root.add_child(_rider_body)

	# Pelvis / shorts base.
	var hips := MeshInstance3D.new()
	var hips_mesh := CapsuleMesh.new()
	hips_mesh.radius = 0.13
	hips_mesh.height = 0.28
	hips.mesh = hips_mesh
	hips.material_override = bib_mat
	hips.rotation.z = PI * 0.5
	_rider_body.add_child(hips)

	# Hinged torso leaning toward the hoods.
	_torso_pivot = Node3D.new()
	_torso_pivot.name = "TorsoPivot"
	_torso_pivot.position = Vector3(0.0, 0.04, -0.02)
	_torso_pivot.rotation_degrees = Vector3(-44.0, 0.0, 0.0)
	_rider_body.add_child(_torso_pivot)

	var torso := MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.145
	torso_mesh.height = 0.62
	torso.mesh = torso_mesh
	torso.material_override = jersey_mat
	torso.position = Vector3(0.0, 0.28, 0.0)
	torso.scale = Vector3(1.12, 1.0, 0.78)
	_torso_pivot.add_child(torso)

	# Arms reaching down to handlebar hoods.
	_add_tube(_torso_pivot, Vector3(-0.18, 0.44, -0.02), Vector3(-0.19, 0.36, -0.44), 0.044, skin_mat)
	_add_tube(_torso_pivot, Vector3(0.18, 0.44, -0.02), Vector3(0.19, 0.36, -0.44), 0.044, skin_mat)

	# Head + clean road helmet.
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.105
	head_mesh.height = 0.21
	head.mesh = head_mesh
	head.material_override = skin_mat
	head.position = Vector3(0.0, 0.66, -0.04)
	_torso_pivot.add_child(head)

	var helmet := MeshInstance3D.new()
	var helmet_mesh := SphereMesh.new()
	helmet_mesh.radius = 0.122
	helmet_mesh.height = 0.18
	helmet.mesh = helmet_mesh
	helmet.material_override = helmet_mat
	helmet.position = Vector3(0.0, 0.70, -0.04)
	helmet.scale = Vector3(0.95, 0.85, 1.24)
	_torso_pivot.add_child(helmet)

	# Simple articulated legs oscillating with crank phase.
	_left_leg = _build_leg("LeftLeg", Vector3(-0.12, -0.02, -0.02), bib_mat, skin_mat)
	_right_leg = _build_leg("RightLeg", Vector3(0.12, -0.02, -0.02), bib_mat, skin_mat)
	_rider_body.add_child(_left_leg)
	_rider_body.add_child(_right_leg)


## Aligns the bike to the sampled road pose and drives wheel spin, cadence, and lean.
func update_motion(delta: float, speed_mps: float, watts: float, pose: Dictionary, lookahead_forward: Vector3) -> void:
	var pos: Vector3 = pose["position"]
	var basis: Basis = pose["basis"]
	var forward: Vector3 = pose["forward"]

	global_position = pos + Vector3(0.0, 0.015, 0.0)
	global_transform.basis = basis

	# Spin wheels proportionally to linear ground speed (negative X rolls forward along -Z).
	var d_angle: float = (speed_mps * delta) / WHEEL_RADIUS
	_wheel_angle = fposmod(_wheel_angle + d_angle, TAU)
	_rear_wheel.rotation.x = -_wheel_angle
	_front_wheel.rotation.x = -_wheel_angle

	# Drive subtle pedaling cadence when rider is putting out watts.
	var target_cadence_hz: float = 0.0
	if watts > 8.0 and speed_mps > 0.35:
		target_cadence_hz = lerpf(1.05, 1.55, clampf(watts / 450.0, 0.0, 1.0))
	_crank_phase = fposmod(_crank_phase + target_cadence_hz * TAU * delta, TAU)

	var leg_amp: float = 0.42 if target_cadence_hz > 0.0 else 0.08
	_left_leg.rotation.x = 0.35 + sin(_crank_phase) * leg_amp
	_right_leg.rotation.x = 0.35 + sin(_crank_phase + PI) * leg_amp

	# Gentle upper-body breathing/effort sway under power.
	var effort: float = clampf(watts / 450.0, 0.0, 1.0)
	var rock: float = sin(_crank_phase) * 0.035 * effort if target_cadence_hz > 0.0 else 0.0
	_torso_pivot.rotation.z = rock

	# Subtle cornering lean from horizontal curvature.
	var cross_y: float = _prev_forward.cross(lookahead_forward).y
	var target_lean: float = clampf(cross_y * speed_mps * 0.28, -0.22, 0.22)
	_current_lean = lerpf(_current_lean, target_lean, 1.0 - exp(-5.0 * delta))
	_lean_root.rotation.z = _current_lean
	_prev_forward = forward


func _build_wheel(node_name: String, hub_pos: Vector3, tire_mat: StandardMaterial3D, metal_mat: StandardMaterial3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = node_name
	pivot.position = hub_pos

	var tire := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = WHEEL_RADIUS - 0.036
	torus.outer_radius = WHEEL_RADIUS
	torus.rings = 24
	torus.ring_segments = 8
	tire.mesh = torus
	tire.material_override = tire_mat
	# Rotate torus from XZ plane into YZ rolling plane.
	tire.rotation.z = PI * 0.5
	pivot.add_child(tire)

	# 4 slim cross-spokes so spinning reads clearly at low mobile resolution.
	for i in range(4):
		var spoke := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.004
		cyl.bottom_radius = 0.004
		cyl.height = (WHEEL_RADIUS - 0.03) * 2.0
		spoke.mesh = cyl
		spoke.material_override = metal_mat
		spoke.rotation.x = float(i) * (PI / 4.0)
		pivot.add_child(spoke)

	# Hub axle cap.
	var hub := MeshInstance3D.new()
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.025
	hub_mesh.bottom_radius = 0.025
	hub_mesh.height = 0.11
	hub.mesh = hub_mesh
	hub.material_override = metal_mat
	hub.rotation.z = PI * 0.5
	pivot.add_child(hub)

	return pivot


func _build_leg(node_name: String, hip_pos: Vector3, bib_mat: StandardMaterial3D, skin_mat: StandardMaterial3D) -> Node3D:
	var leg := Node3D.new()
	leg.name = node_name
	leg.position = hip_pos

	_add_tube(leg, Vector3.ZERO, Vector3(0.0, -0.34, -0.14), 0.062, bib_mat)
	_add_tube(leg, Vector3(0.0, -0.34, -0.14), Vector3(0.0, -0.66, 0.04), 0.046, skin_mat)
	return leg


static func _add_tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: StandardMaterial3D) -> void:
	var diff: Vector3 = b - a
	var length: float = diff.length()
	if length < 0.001:
		return

	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 8

	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat

	var up_dir: Vector3 = diff / length
	var ref: Vector3 = Vector3.RIGHT if absf(up_dir.dot(Vector3.RIGHT)) < 0.99 else Vector3.FORWARD
	var x_axis: Vector3 = up_dir.cross(ref).normalized()
	var z_axis: Vector3 = x_axis.cross(up_dir).normalized()
	inst.transform = Transform3D(Basis(x_axis, up_dir, z_axis), (a + b) * 0.5)
	parent.add_child(inst)


static func _make_material(albedo: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = rough
	mat.metallic = metal
	return mat
