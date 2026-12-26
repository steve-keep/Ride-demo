class_name CyclingPhysics
extends RefCounted

## Pure road-cycling physics model with zero scene-tree dependencies.
## Computes forward speed from rider power, total mass, road grade,
## rolling resistance, and aerodynamic drag. Designed to be reused directly
## with future FTMS trainer input or headless unit tests.

const GRAVITY: float = 9.80665

# Physical parameters (SI units)
var rider_mass_kg: float = 75.0
var bike_mass_kg: float = 8.0
var crr: float = 0.0045
var cda: float = 0.32
var air_density: float = 1.20
var drivetrain_efficiency: float = 0.97

# Numerical safety bounds
var min_speed_mps: float = 0.0
var max_speed_mps: float = 28.0        # ~100.8 km/h terminal cap
var max_drive_force_n: float = 420.0   # Caps wheel force at near-zero speed
var low_speed_epsilon: float = 0.5     # Prevents 1/v blowup when launching from rest
var max_substep_s: float = 0.02

# Live simulation state
var speed_mps: float = 0.0
var power_watts: float = 200.0
var grade: float = 0.0


func get_total_mass_kg() -> float:
	return maxf(rider_mass_kg + bike_mass_kg, 1.0)


func get_speed_kmh() -> float:
	return speed_mps * 3.6


func get_grade_percent() -> float:
	return grade * 100.0


func reset(initial_speed_mps: float = 0.0, initial_watts: float = 200.0, initial_grade: float = 0.0) -> void:
	speed_mps = clampf(initial_speed_mps, min_speed_mps, max_speed_mps)
	power_watts = maxf(initial_watts, 0.0)
	grade = initial_grade


## Advances the simulation by `delta` seconds using sub-stepped semi-implicit
## integration. Returns the updated forward speed in m/s.
func step(delta: float, watts: float, road_grade: float) -> float:
	power_watts = maxf(watts, 0.0)
	grade = clampf(road_grade, -0.30, 0.30)

	if delta <= 0.0:
		return speed_mps

	var substeps: int = maxi(1, int(ceil(delta / max_substep_s)))
	var dt: float = delta / float(substeps)
	var total_mass: float = get_total_mass_kg()
	var slope_rad: float = atan(grade)
	var sin_theta: float = sin(slope_rad)
	var cos_theta: float = cos(slope_rad)
	var wheel_power: float = power_watts * drivetrain_efficiency

	for _i in range(substeps):
		var gravity_force: float = total_mass * GRAVITY * sin_theta
		var rolling_mag: float = crr * total_mass * GRAVITY * cos_theta
		var aero_force: float = 0.5 * air_density * cda * speed_mps * absf(speed_mps)

		var drive_force: float = 0.0
		if wheel_power > 0.0:
			drive_force = minf(wheel_power / maxf(speed_mps, low_speed_epsilon), max_drive_force_n)

		# Static resistance at rest prevents phantom creeping when drive <= resistance.
		if speed_mps <= 0.001:
			var net_static: float = drive_force - gravity_force
			if net_static <= rolling_mag:
				speed_mps = 0.0
				continue

		var rolling_force: float = rolling_mag if speed_mps > 0.0 else 0.0
		var net_force: float = drive_force - gravity_force - rolling_force - aero_force
		var accel: float = net_force / total_mass
		speed_mps = clampf(speed_mps + accel * dt, min_speed_mps, max_speed_mps)

	return speed_mps


## Solves the steady-state forward speed (m/s) where propulsive power balances
## gravity, rolling resistance, and aerodynamic drag using safeguarded bisection.
func solve_steady_state_speed(watts: float, road_grade: float) -> float:
	var wheel_power: float = maxf(watts, 0.0) * drivetrain_efficiency
	var clamped_grade: float = clampf(road_grade, -0.30, 0.30)
	var total_mass: float = get_total_mass_kg()
	var slope_rad: float = atan(clamped_grade)
	var base_resist: float = total_mass * GRAVITY * (sin(slope_rad) + crr * cos(slope_rad))
	var aero_k: float = 0.5 * air_density * cda

	# Power balance function: f(v) = aero_k * v^3 + base_resist * v - wheel_power
	var f_low: float = -wheel_power
	var f_high: float = aero_k * max_speed_mps * max_speed_mps * max_speed_mps + base_resist * max_speed_mps - wheel_power

	if wheel_power <= 0.0:
		# Coasting: speed is 0 uphill or terminal velocity downhill where aero drag balances gravity.
		if base_resist >= 0.0:
			return 0.0
		return clampf(sqrt(-base_resist / aero_k), min_speed_mps, max_speed_mps)

	if f_high <= 0.0:
		return max_speed_mps

	# If static force cannot overcome steep climb at low speed ceiling, return 0.
	if base_resist > max_drive_force_n:
		return 0.0

	var lo: float = 0.0
	var hi: float = max_speed_mps
	for _iter in range(36):
		var mid: float = 0.5 * (lo + hi)
		var f_mid: float = aero_k * mid * mid * mid + base_resist * mid - wheel_power
		if f_mid < 0.0:
			lo = mid
			f_low = f_mid
		else:
			hi = mid
		if (hi - lo) < 0.0005:
			break

	# Handle the rare case where f_low == 0 (0 W on exact break-even slope).
	if is_zero_approx(f_low) and base_resist >= 0.0:
		return 0.0

	return clampf(0.5 * (lo + hi), min_speed_mps, max_speed_mps)


## Returns individual resistive and propulsive forces (Newtons) for telemetry/debugging.
func get_force_breakdown(watts: float, road_grade: float, at_speed_mps: float) -> Dictionary:
	var total_mass: float = get_total_mass_kg()
	var slope_rad: float = atan(clampf(road_grade, -0.30, 0.30))
	var wheel_power: float = maxf(watts, 0.0) * drivetrain_efficiency
	var v: float = maxf(at_speed_mps, 0.0)

	var drive_n: float = 0.0
	if wheel_power > 0.0:
		drive_n = minf(wheel_power / maxf(v, low_speed_epsilon), max_drive_force_n)

	return {
		"drive_n": drive_n,
		"gravity_n": total_mass * GRAVITY * sin(slope_rad),
		"rolling_n": crr * total_mass * GRAVITY * cos(slope_rad),
		"aero_n": 0.5 * air_density * cda * v * v,
	}
