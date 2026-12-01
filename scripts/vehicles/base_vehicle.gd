class_name BaseVehicle
extends VehicleBody3D

var config_id: String = "camry_70"
var display_name: String = "Toyota Camry 70"
var is_police: bool = false
var max_speed_kmh: float = 190.0
var base_engine_force: float = 4400.0
var base_brake_force: float = 115.0
var max_steer_angle: float = 0.48
var base_grip: float = 3.0
var drift_grip: float = 0.85
var body_half_width: float = 1.0

var is_player_controlled: bool = false
var has_npc_driver: bool = false
var is_handbraking: bool = false
var siren_active: bool = false

## AI inputs (0..1 throttle, -1..1 steer, 0..1 brake)
var ai_throttle: float = 0.0
var ai_steer: float = 0.0
var ai_brake: float = 0.0

var front_wheels: Array[VehicleWheel3D] = []
var rear_wheels: Array[VehicleWheel3D] = []
var headlight_meshes: Array[MeshInstance3D] = []
var taillight_meshes: Array[MeshInstance3D] = []
var siren_red_mesh: MeshInstance3D = null
var siren_blue_mesh: MeshInstance3D = null
var siren_light: OmniLight3D = null
var ai_controller: Node = null

var _siren_timer: float = 0.0
var _horn_active: bool = false
var _audio_player: AudioStreamPlayer3D = null
var _audio_pb: AudioStreamGeneratorPlayback = null
var _audio_phase: float = 0.0
var _horn_phase: float = 0.0
var _siren_phase: float = 0.0
var _headlight_mat_on: StandardMaterial3D = null
var _headlight_mat_off: StandardMaterial3D = null
var _taillight_mat_idle: StandardMaterial3D = null
var _taillight_mat_brake: StandardMaterial3D = null
var _impact_cooldown: float = 0.0
var _crash_damage_cooldown: float = 0.0
var _prev_velocity: Vector3 = Vector3.ZERO


func _ready() -> void:
	add_to_group("vehicles")
	if is_police:
		add_to_group("police_vehicles")
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	TimeOfDayManager.night_mode_changed.connect(_on_night_changed)

	_headlight_mat_on = MaterialPalette.get_always_emissive_mat("car_headlight_on", Color(1.0, 0.97, 0.85), 3.0)
	_headlight_mat_off = MaterialPalette.get_mat("car_headlight_off", Color(0.85, 0.86, 0.88), 0.25)
	_taillight_mat_idle = MaterialPalette.get_always_emissive_mat("car_tail_idle", Color(0.75, 0.08, 0.08), 1.1)
	_taillight_mat_brake = MaterialPalette.get_always_emissive_mat("car_tail_brake", Color(1.0, 0.14, 0.10), 3.4)
	_on_night_changed(TimeOfDayManager.is_night)

	_setup_audio()


func _exit_tree() -> void:
	if _audio_player != null and _audio_player.playing:
		_audio_player.stop()
	_audio_pb = null


func _setup_audio() -> void:
	_audio_player = AudioStreamPlayer3D.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 16000.0
	gen.buffer_length = 0.12
	_audio_player.stream = gen
	_audio_player.unit_size = 18.0
	_audio_player.max_distance = 110.0
	_audio_player.volume_db = -14.0
	add_child(_audio_player)


func get_speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func get_forward_speed_mps() -> float:
	# VehicleBody3D forward axis is +Z
	return linear_velocity.dot(global_transform.basis.z)


func set_player_driven(active: bool) -> void:
	is_player_controlled = active
	if active:
		_prev_velocity = linear_velocity
		_crash_damage_cooldown = 0.25
		if has_npc_driver:
			has_npc_driver = false
			if is_police:
				WantedManager.add_heat(220.0, "Угон патруля Жол Полициясы")
			else:
				WantedManager.add_heat(70.0, "Угон автомобиля")
		if ai_controller != null and is_instance_valid(ai_controller):
			ai_controller.queue_free()
			ai_controller = null
		if is_police:
			siren_active = true
	else:
		_horn_active = false
		engine_force = 0.0
		brake = base_brake_force * 0.45
		steering = 0.0
		is_handbraking = false
		for rw in rear_wheels:
			rw.wheel_friction_slip = base_grip
		if not (is_police and siren_active) and _audio_player != null and _audio_player.playing:
			_audio_player.stop()
			_audio_pb = null


func get_exit_position() -> Vector3:
	# Prefer driver's left (+X), then passenger's right (-X), behind (-Z), ahead (+Z), avoiding solid walls
	var side_dist := body_half_width + 1.35
	var raw_dirs: Array[Vector3] = [
		global_transform.basis.x,
		-global_transform.basis.x,
		-global_transform.basis.z,
		global_transform.basis.z,
	]
	var distances: Array[float] = [side_dist, side_dist, 3.6, 3.6]
	var lim := RoadNetwork.CITY_HALF_SIZE - 2.0
	var world_3d := get_world_3d()
	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state if world_3d != null else null
	var exclude: Array[RID] = [get_rid()]
	var origin := global_position + Vector3(0.0, 1.0, 0.0)

	var fallback := global_position + Vector3(0.0, 2.4, 0.0)
	fallback.x = clampf(fallback.x, -lim, lim)
	fallback.z = clampf(fallback.z, -lim, lim)
	fallback.y = maxf(fallback.y, RoadNetwork.get_elevation(fallback.x, fallback.z) + 0.9)

	for i in range(raw_dirs.size()):
		var flat := Vector3(raw_dirs[i].x, 0.0, raw_dirs[i].z)
		if flat.length_squared() < 0.001:
			continue
		flat = flat.normalized()
		var pos := global_position + flat * distances[i] + Vector3(0.0, 0.6, 0.0)
		pos.x = clampf(pos.x, -lim, lim)
		pos.z = clampf(pos.z, -lim, lim)
		pos.y = maxf(pos.y, RoadNetwork.get_elevation(pos.x, pos.z) + 0.9)
		if space == null:
			return pos
		var query := PhysicsRayQueryParameters3D.create(origin, pos + Vector3(0.0, 0.4, 0.0), 1, exclude)
		if space.intersect_ray(query).is_empty():
			return pos

	return fallback


func _physics_process(delta: float) -> void:
	if _impact_cooldown > 0.0:
		_impact_cooldown -= delta
	if _crash_damage_cooldown > 0.0:
		_crash_damage_cooldown -= delta

	var throttle_in := 0.0
	var steer_in := 0.0
	var brake_in := 0.0
	is_handbraking = false
	_horn_active = false

	if is_player_controlled and GameState.play_mode == GameState.PlayMode.DRIVING:
		# Apply crash damage on sudden high-speed horizontal deceleration (wall/car collision)
		var prev_flat := Vector2(_prev_velocity.x, _prev_velocity.z)
		var curr_flat := Vector2(linear_velocity.x, linear_velocity.z)
		var dv_kmh := (prev_flat - curr_flat).length() * 3.6
		if _crash_damage_cooldown <= 0.0 and dv_kmh >= 42.0:
			_crash_damage_cooldown = 1.0
			var crash_dmg := clampf((dv_kmh - 35.0) * 0.45, 6.0, 48.0)
			GameState.apply_damage(crash_dmg, "ТЯЖЁЛОЕ ДТП")

		var fwd := Input.get_action_strength("move_forward")
		var back := Input.get_action_strength("move_back")
		var left := Input.get_action_strength("move_left")
		var right := Input.get_action_strength("move_right")
		steer_in = left - right # +Y rotation turns left in +Z-forward space
		is_handbraking = Input.is_action_pressed("jump")
		_horn_active = Input.is_action_pressed("horn")

		if is_police and Input.is_action_just_pressed("horn"):
			siren_active = not siren_active

		var fwd_speed := get_forward_speed_mps()
		if fwd > 0.05:
			if fwd_speed < -1.5:
				brake_in = fwd
			else:
				throttle_in = fwd
		elif back > 0.05:
			if fwd_speed > 1.5:
				brake_in = back
			else:
				throttle_in = -back * 0.65

		# Easy flip-recovery if player rolls over
		if global_transform.basis.y.y < 0.25 and absf(steer_in) > 0.2:
			apply_torque_impulse(global_transform.basis.z * steer_in * mass * 2.2)
	elif has_npc_driver:
		throttle_in = ai_throttle
		steer_in = ai_steer
		brake_in = ai_brake
	else:
		# Parked car gently braked
		brake = base_brake_force * 0.35
		engine_force = 0.0
		steering = 0.0
		_update_lights_and_sirens(delta, false)
		_update_vehicle_audio(delta, 0.0)
		_prev_velocity = linear_velocity
		return

	var speed_kmh := get_speed_kmh()
	var speed_ratio := clampf(speed_kmh / maxf(max_speed_kmh, 1.0), 0.0, 1.0)

	# Speed-sensitive steering for rock-solid Al-Farabi highway control
	var dynamic_steer_limit := lerpf(max_steer_angle, max_steer_angle * 0.38, speed_ratio)
	steering = move_toward(steering, steer_in * dynamic_steer_limit, delta * 3.8)

	# Engine force with smooth forward & reverse speed caps
	var max_reverse_kmh := minf(max_speed_kmh * 0.35, 55.0)
	if (speed_kmh >= max_speed_kmh and throttle_in > 0.0) or (speed_kmh >= max_reverse_kmh and throttle_in < 0.0):
		engine_force = 0.0
	else:
		engine_force = throttle_in * base_engine_force

	# Braking & GTA Handbrake Drift
	if is_handbraking:
		brake = base_brake_force * 0.65
		for rw in rear_wheels:
			rw.wheel_friction_slip = drift_grip
	else:
		brake = brake_in * base_brake_force
		for rw in rear_wheels:
			rw.wheel_friction_slip = base_grip

	# Subtle anti-roll stabilization so arcade cornering feels crisp
	var up_dot := global_transform.basis.y.y
	if up_dot > 0.35 and up_dot < 0.99:
		var tilt_axis := global_transform.basis.y.cross(Vector3.UP)
		apply_torque(tilt_axis * mass * 16.0)

	_update_lights_and_sirens(delta, brake_in > 0.1 or is_handbraking)
	_update_vehicle_audio(delta, speed_ratio)
	_prev_velocity = linear_velocity


func _update_lights_and_sirens(delta: float, braking: bool) -> void:
	var t_mat := _taillight_mat_brake if braking else _taillight_mat_idle
	for tm in taillight_meshes:
		tm.material_override = t_mat

	if is_police:
		if siren_active:
			_siren_timer += delta * 7.5
			var red_phase := fposmod(_siren_timer, 2.0) < 1.0
			if siren_red_mesh != null:
				siren_red_mesh.material_override = MaterialPalette.get_always_emissive_mat("siren_r_on", Color(1.0, 0.1, 0.1), 4.0) if red_phase else MaterialPalette.get_mat("siren_r_off", Color(0.45, 0.08, 0.08), 0.3)
			if siren_blue_mesh != null:
				siren_blue_mesh.material_override = MaterialPalette.get_always_emissive_mat("siren_b_on", Color(0.1, 0.4, 1.0), 4.0) if not red_phase else MaterialPalette.get_mat("siren_b_off", Color(0.08, 0.14, 0.45), 0.3)
			if siren_light != null:
				siren_light.visible = true
				siren_light.light_color = Color(1.0, 0.18, 0.15) if red_phase else Color(0.18, 0.45, 1.0)
		else:
			if siren_red_mesh != null:
				siren_red_mesh.material_override = MaterialPalette.get_mat("siren_r_off", Color(0.45, 0.08, 0.08), 0.3)
			if siren_blue_mesh != null:
				siren_blue_mesh.material_override = MaterialPalette.get_mat("siren_b_off", Color(0.08, 0.14, 0.45), 0.3)
			if siren_light != null:
				siren_light.visible = false


func _on_night_changed(is_night: bool) -> void:
	var mat := _headlight_mat_on if is_night else _headlight_mat_off
	for hm in headlight_meshes:
		if is_instance_valid(hm):
			hm.material_override = mat


func _update_vehicle_audio(_delta: float, speed_ratio: float) -> void:
	if _audio_player == null:
		return
	var should_play := is_player_controlled or (is_police and siren_active)
	if not should_play:
		if _audio_player.playing:
			_audio_player.stop()
			_audio_pb = null
		return

	if not _audio_player.playing:
		_audio_player.play()
		_audio_pb = _audio_player.get_stream_playback() as AudioStreamGeneratorPlayback

	if _audio_pb == null:
		return

	var avail := _audio_pb.get_frames_available()
	if avail <= 0:
		return

	var dt := 1.0 / 16000.0
	var eng_freq := lerpf(52.0, 175.0, speed_ratio)
	for _i in range(avail):
		var s := 0.0
		if is_player_controlled:
			_audio_phase = fposmod(_audio_phase + eng_freq * dt, 1.0)
			# Soft warm engine rumble
			s += (sin(_audio_phase * TAU) * 0.55 + sin(_audio_phase * 2.0 * TAU) * 0.25) * 0.22
			if _horn_active and not is_police:
				_horn_phase = fposmod(_horn_phase + 420.0 * dt, 1.0)
				s += (sin(_horn_phase * TAU) * 0.75 + sin(_horn_phase * 2.0 * TAU) * 0.25) * 0.32
		if is_police and siren_active:
			var wail_freq := lerpf(640.0, 1020.0, 0.5 + 0.5 * sin(_siren_timer * 1.4))
			_siren_phase = fposmod(_siren_phase + wail_freq * dt, 1.0)
			s += sin(_siren_phase * TAU) * 0.26
		s = clampf(s, -0.85, 0.85)
		_audio_pb.push_frame(Vector2(s, s))


func _on_body_entered(body: Node) -> void:
	if not is_player_controlled:
		if body.is_in_group("player") and body.has_method("on_hit_by_vehicle"):
			var hit_vel := _prev_velocity if _prev_velocity.length_squared() > linear_velocity.length_squared() else linear_velocity
			body.on_hit_by_vehicle(hit_vel, mass)
		return
	if _impact_cooldown > 0.0:
		return
	var spd := maxf(get_speed_kmh(), _prev_velocity.length() * 3.6)
	if body is BaseVehicle and (body as BaseVehicle).is_police and spd > 22.0:
		_impact_cooldown = 2.0
		WantedManager.add_heat(135.0, "Таран патруля Жол Полициясы")
	elif body.is_in_group("pedestrians") and spd > 14.0:
		_impact_cooldown = 1.0
		if body.has_method("on_hit_by_vehicle"):
			var impact_v := _prev_velocity if _prev_velocity.length_squared() > linear_velocity.length_squared() else linear_velocity
			body.on_hit_by_vehicle(impact_v)
		WantedManager.add_heat(115.0, "Наезд на пешехода")
