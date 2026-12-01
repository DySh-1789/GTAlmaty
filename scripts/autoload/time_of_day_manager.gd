extends Node

signal time_changed(hour: float)
signal night_mode_changed(is_night: bool)

## Start in bright Almaty late afternoon (15:30) so mountains & golden crown shine immediately.
var time_of_day: float = 15.5
## In-game hours per real second (~12 minutes per full 24h cycle).
var hours_per_second: float = 0.033
var paused_cycle: bool = false
var is_night: bool = false

var sun_light: DirectionalLight3D = null
var world_env: WorldEnvironment = null
var _sky_material: ProceduralSkyMaterial = null


func register_environment(light: DirectionalLight3D, env: WorldEnvironment) -> void:
	sun_light = light
	world_env = env
	if world_env != null and world_env.environment != null and world_env.environment.sky != null:
		var mat := world_env.environment.sky.sky_material
		if mat is ProceduralSkyMaterial:
			_sky_material = mat
	_apply_lighting()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("time_skip"):
		advance_hours(3.0)

	if paused_cycle:
		return

	time_of_day = fposmod(time_of_day + delta * hours_per_second, 24.0)
	_apply_lighting()
	time_changed.emit(time_of_day)


func advance_hours(hours: float) -> void:
	time_of_day = fposmod(time_of_day + hours, 24.0)
	_apply_lighting()
	time_changed.emit(time_of_day)


func get_time_string() -> String:
	var h := int(floor(time_of_day)) % 24
	var m := int(floor((time_of_day - floor(time_of_day)) * 60.0)) % 60
	return "%02d:%02d" % [h, m]


func _apply_lighting() -> void:
	var new_night := time_of_day < 6.2 or time_of_day >= 19.8
	if new_night != is_night:
		is_night = new_night
		night_mode_changed.emit(is_night)

	# Sun angle: 5:30 = sunrise (0 deg), 12:30 = high noon (-68 deg), 19:30 = sunset
	var is_daytime := time_of_day >= 5.5 and time_of_day <= 19.5
	var day_progress := clampf((time_of_day - 5.5) / 14.0, 0.0, 1.0)
	var sun_elev := sin(day_progress * PI)

	if sun_light != null and is_instance_valid(sun_light):
		if is_daytime:
			var pitch := lerpf(-8.0, -68.0, sun_elev)
			var yaw := lerpf(65.0, -65.0, day_progress)
			sun_light.rotation_degrees = Vector3(pitch, yaw, 0.0)
			sun_light.light_energy = lerpf(0.0, 1.35, sun_elev)
			var warm := Color(1.0, 0.62, 0.36)
			var noon := Color(1.0, 0.97, 0.91)
			sun_light.light_color = warm.lerp(noon, clampf(sun_elev * 1.5, 0.0, 1.0))
		else:
			# Cool Almaty moonlight over mountains, fading cleanly from 0 at dawn/dusk
			var night_dist := minf(fposmod(time_of_day - 19.5, 24.0), fposmod(5.5 - time_of_day, 24.0))
			var moon_fade := clampf(night_dist / 0.6, 0.0, 1.0)
			sun_light.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
			sun_light.light_energy = 0.24 * moon_fade
			sun_light.light_color = Color(0.55, 0.68, 0.95)

	if world_env != null and is_instance_valid(world_env) and world_env.environment != null:
		var env := world_env.environment
		var daylight := clampf(sun_elev, 0.0, 1.0) if is_daytime else 0.0
		var sunset_factor := 0.0
		if time_of_day >= 17.2 and time_of_day <= 20.2:
			sunset_factor = 1.0 - absf(time_of_day - 18.7) / 1.5
		elif time_of_day >= 5.2 and time_of_day <= 7.8:
			sunset_factor = 1.0 - absf(time_of_day - 6.5) / 1.3
		sunset_factor = clampf(sunset_factor, 0.0, 1.0)

		var night_top := Color(0.03, 0.05, 0.13)
		var day_top := Color(0.18, 0.48, 0.86)
		var sunset_top := Color(0.25, 0.22, 0.48)

		var night_horizon := Color(0.07, 0.10, 0.20)
		var day_horizon := Color(0.68, 0.83, 0.96)
		var sunset_horizon := Color(0.95, 0.48, 0.28)

		var top_col := night_top.lerp(day_top, daylight).lerp(sunset_top, sunset_factor * 0.7)
		var hor_col := night_horizon.lerp(day_horizon, daylight).lerp(sunset_horizon, sunset_factor * 0.85)

		if _sky_material != null:
			_sky_material.sky_top_color = top_col
			_sky_material.sky_horizon_color = hor_col
			_sky_material.ground_horizon_color = hor_col.darkened(0.25)
			_sky_material.ground_bottom_color = Color(0.10, 0.11, 0.13)

		env.ambient_light_energy = lerpf(0.25, 0.72, daylight)
		env.ambient_light_color = hor_col.lerp(Color.WHITE, 0.35)
		env.fog_light_color = hor_col
		env.fog_density = lerpf(0.0014, 0.00055, daylight)
