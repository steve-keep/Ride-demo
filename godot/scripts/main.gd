extends Node3D

## Bootstrap scene script for the Mallorca Coastal Climb Godot 4 spike.
## Assembles environment, procedural course, cyclist rig, pure cycling physics,
## smooth broadcast chase camera, and translucent Android telemetry HUD.

const DEFAULT_WATTS: float = 200.0
const CAMERA_BACK_DIST: float = 5.6
const CAMERA_UP_HEIGHT: float = 2.65
const CAMERA_SEA_OFFSET: float = 1.05
const CAMERA_LOOK_AHEAD: float = 5.5

var _physics: CyclingPhysics
var _course: CourseGenerator
var _cyclist: CyclistRig
var _hud: BroadcastHud
var _camera: Camera3D
var _ocean_material: StandardMaterial3D

var _target_watts: float = DEFAULT_WATTS
var _distance_m: float = 0.0
var _current_pose: Dictionary = {}
var _cam_initialized: bool = false


func _ready() -> void:
	# 1. Sunlit Mediterranean atmosphere, sun, and ocean plane at y = 0.
	var env_refs: Dictionary = EnvironmentBuilder.build(self)
	_ocean_material = env_refs.get("ocean_material") as StandardMaterial3D

	# 2. Closed-loop coastal cliff Path3D, asphalt ribbon, and conforming terrain.
	_course = CourseGenerator.new()
	_course.name = "CourseGenerator"
	add_child(_course)
	_course.build_course()

	# 3. Decoupled pure cycling physics (pre-warmed near steady state on frame 1).
	_physics = CyclingPhysics.new()
	_current_pose = _course.sample_pose(_distance_m)
	var start_speed: float = _physics.solve_steady_state_speed(_target_watts, _current_pose["grade"])
	_physics.reset(start_speed, _target_watts, _current_pose["grade"])

	# 4. Placeholder road bike + rider rig.
	_cyclist = CyclistRig.new()
	_cyclist.name = "CyclistRig"
	add_child(_cyclist)
	_cyclist.build_rig()
	var lookahead_pose: Dictionary = _course.sample_pose(_distance_m + 6.0)
	_cyclist.update_motion(0.0, _physics.speed_mps, _target_watts, _current_pose, lookahead_pose["forward"])

	# 5. Smooth broadcast-style Camera3D behind and above rider.
	_camera = Camera3D.new()
	_camera.name = "BroadcastCamera"
	_camera.fov = 52.0
	_camera.near = 0.25
	_camera.far = 1400.0
	_camera.current = true
	add_child(_camera)
	_update_camera(0.0)

	# 6. Minimal translucent dark telemetry HUD.
	_hud = BroadcastHud.new()
	_hud.name = "BroadcastHud"
	add_child(_hud)
	_hud.build_hud(_target_watts)
	_hud.watts_changed.connect(_on_watts_changed)
	_hud.update_telemetry(_physics.get_speed_kmh(), _physics.get_grade_percent(), _target_watts)


func _physics_process(delta: float) -> void:
	_current_pose = _course.sample_pose(_distance_m)
	var road_grade: float = _current_pose["grade"]
	var speed_mps: float = _physics.step(delta, _target_watts, road_grade)

	var loop_len: float = _course.get_loop_length()
	if loop_len > 0.01:
		_distance_m = fposmod(_distance_m + speed_mps * delta, loop_len)

	_current_pose = _course.sample_pose(_distance_m)
	var lookahead_pose: Dictionary = _course.sample_pose(_distance_m + 6.0)
	_cyclist.update_motion(delta, speed_mps, _target_watts, _current_pose, lookahead_pose["forward"])


func _process(delta: float) -> void:
	EnvironmentBuilder.animate_ocean(_ocean_material, delta)
	_update_camera(delta)
	_hud.update_telemetry(_physics.get_speed_kmh(), _physics.get_grade_percent(), _target_watts)


func _update_camera(delta: float) -> void:
	if _current_pose.is_empty():
		return

	var rider_pos: Vector3 = _current_pose["position"]
	var forward: Vector3 = _current_pose["forward"]
	var right: Vector3 = _current_pose["right"]

	# Frame the rider slightly left-of-center so the sunlit coastline opens up on the right.
	var desired_pos: Vector3 = (
		rider_pos
		- forward * CAMERA_BACK_DIST
		+ Vector3.UP * CAMERA_UP_HEIGHT
		+ right * CAMERA_SEA_OFFSET
	)
	var look_target: Vector3 = rider_pos + forward * CAMERA_LOOK_AHEAD + Vector3.UP * 1.15

	if not _cam_initialized or delta <= 0.0:
		_camera.global_position = desired_pos
		_camera.look_at(look_target, Vector3.UP)
		_cam_initialized = true
		return

	var follow_t: float = 1.0 - exp(-5.2 * delta)
	_camera.global_position = _camera.global_position.lerp(desired_pos, follow_t)

	if _camera.global_position.distance_squared_to(look_target) > 0.01:
		var desired_xform: Transform3D = _camera.global_transform.looking_at(look_target, Vector3.UP)
		var rot_t: float = 1.0 - exp(-6.4 * delta)
		_camera.global_transform.basis = _camera.global_transform.basis.slerp(desired_xform.basis, rot_t).orthonormalized()


func _on_watts_changed(watts: float) -> void:
	_target_watts = clampf(watts, 0.0, 500.0)
