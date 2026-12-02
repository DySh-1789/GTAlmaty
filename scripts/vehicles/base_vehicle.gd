class_name BaseVehicle
extends VehicleBody3D

const RESPRAY_COLORS: Array[Color] = [
	Color(0.95, 0.96, 0.98), # Pearl white
	Color(0.09, 0.10, 0.12), # Jet black
	Color(0.72, 0.76, 0.80), # Almaty silver
	Color(0.14, 0.34, 0.68), # Sapphire blue
	Color(0.78, 0.16, 0.18), # Crimson red
	Color(0.16, 0.56, 0.38), # Emerald green
	Color(0.94, 0.74, 0.18), # Taxi gold
	Color(0.46, 0.18, 0.54), # Deep plum
	Color(0.88, 0.42, 0.14), # Sunset orange
]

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
var is_boosting: bool = false
var is_drifting: bool = false
var is_honking: bool = false
var siren_active: bool = false

## Vehicle durability & turbo nitro
var vehicle_health: float = 100.0
var max_vehicle_health: float = 100.0
var is_wrecked: bool = false
var nitro_amount: float = 100.0

## Free-roam drift combo state
var drift_score: float = 0.0
var drift_multiplier: int = 1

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
var headlight_spot: SpotLight3D = null
var nitro_flame_mesh: MeshInstance3D = null
var paint_material: StandardMaterial3D = null
var engine_smoke_particles: CPUParticles3D = null
var drift_smoke_particles: CPUParticles3D = null
var ai_controller: Node = null

var _siren_timer: float = 0.0
var _horn_active: bool = false
var _audio_player: AudioStreamPlayer3D = null
var _audio_pb: AudioStreamGeneratorPlayback = null
var _audio_phase: float = 0.0
var _horn_phase: float = 0.0
var _siren_phase: float = 0.0
var _screech_phase: float = 0.0
var _crash_sound_timer: float = 0.0
var _headlight_mat_on: StandardMaterial3D = null
var _headlight_mat_off: StandardMaterial3D = null
var _taillight_mat_idle: StandardMaterial3D = null
var _taillight_mat_brake: StandardMaterial3D = null
var _siren_r_on: StandardMaterial3D = null
var _siren_r_off: StandardMaterial3D = null
var _siren_b_on: StandardMaterial3D = null
var _siren_b_off: StandardMaterial3D = null
var _impact_cooldown: float = 0.0
var _crash_damage_cooldown: float = 0.0
var _prev_velocity: Vector3 = Vector3.ZERO
var _drift_time: float = 0.0
var _drift_grace: float = 0.0
var _air_time: float = 0.0
var _air_start_pos: Vector3 = Vector3.ZERO
var _was_airborne: bool = false
var _burn_timer: float = 0.0
var _nitro_exhausted: bool = false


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
	_siren_r_on = MaterialPalette.get_always_emissive_mat("siren_r_on", Color(1.0, 0.1, 0.1), 4.0)
	_siren_r_off = MaterialPalette.get_mat("siren_r_off", Color(0.45, 0.08, 0.08), 0.3)
	_siren_b_on = MaterialPalette.get_always_emissive_mat("siren_b_on", Color(0.1, 0.4, 1.0), 4.0)
	_siren_b_off = MaterialPalette.get_mat("siren_b_off", Color(0.08, 0.14, 0.45), 0.3)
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


func get_lateral_speed_mps() -> float:
	return absf(linear_velocity.dot(global_transform.basis.x))


func repair_full() -> void:
	vehicle_health = max_vehicle_health
	nitro_amount = 100.0
	is_wrecked = false
	_burn_timer = 0.0
	if engine_smoke_particles != null:
		engine_smoke_particles.emitting = false


func repaint_random_color() -> void:
	if paint_material == null:
		return
	var cur := paint_material.albedo_color
	var choices: Array[Color] = []
	for col in RESPRAY_COLORS:
		if absf(cur.r - col.r) + absf(cur.g - col.g) + absf(cur.b - col.b) > 0.25:
			choices.append(col)
	if not choices.is_empty():
		paint_material.albedo_color = choices[randi() % choices.size()]


func apply_vehicle_damage(amount: float) -> void:
	if is_wrecked or amount <= 0.0:
		return
	var mass_resist := clampf(1500.0 / maxf(mass, 800.0), 0.35, 1.25)
	vehicle_health = clampf(vehicle_health - amount * mass_resist, 0.0, max_vehicle_health)
	if engine_smoke_particles != null:
		engine_smoke_particles.emitting = vehicle_health < 45.0
	if vehicle_health <= 0.0 and _burn_timer <= 0.0:
		_burn_timer = 3.0
		if is_player_controlled:
			GameState.status_banner.emit("МАШИНА ГОРИТ!", "Двигатель вышел из строя · Выходи [F]!", Color(1.0, 0.34, 0.18))


func set_player_driven(active: bool) -> void:
	is_player_controlled = active
	if active:
		_prev_velocity = linear_velocity
		_crash_damage_cooldown = 0.25
		_was_airborne = false
		_air_time = 0.0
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
		_update_headlight_spot()
	else:
		_bank_or_clear_drift(false)
		_horn_active = false
		is_honking = false
		is_boosting = false
		is_drifting = false
		if nitro_flame_mesh != null:
			nitro_flame_mesh.visible = false
		if drift_smoke_particles != null:
			drift_smoke_particles.emitting = false
		_update_headlight_spot()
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
	if _crash_sound_timer > 0.0:
		_crash_sound_timer -= delta

	# Handle critical burnout countdown
	if _burn_timer > 0.0:
		_burn_timer -= delta
		if _burn_timer <= 0.0 and not is_wrecked:
			is_wrecked = true
			apply_central_impulse(Vector3(0.0, mass * 3.8, 0.0))
			_crash_sound_timer = 0.38
			GameState.request_camera_shake(0.75)
			if is_player_controlled:
				GameState.apply_damage(55.0, "ВЗРЫВ АВТОМОБИЛЯ")

	var throttle_in := 0.0
	var steer_in := 0.0
	var brake_in := 0.0
	is_handbraking = false
	is_boosting = false
	is_drifting = false
	_horn_active = false
	is_honking = false

	if is_player_controlled and GameState.play_mode == GameState.PlayMode.DRIVING:
		# Apply crash damage on sudden high-speed horizontal deceleration (wall/car collision)
		var prev_flat := Vector2(_prev_velocity.x, _prev_velocity.z)
		var curr_flat := Vector2(linear_velocity.x, linear_velocity.z)
		var dv_kmh := (prev_flat - curr_flat).length() * 3.6
		if _crash_damage_cooldown <= 0.0 and dv_kmh >= 42.0:
			_crash_damage_cooldown = 1.0
			_crash_sound_timer = 0.24
			var crash_dmg := clampf((dv_kmh - 35.0) * 0.45, 6.0, 48.0)
			GameState.apply_damage(crash_dmg, "ТЯЖЁЛОЕ ДТП")
			apply_vehicle_damage(clampf((dv_kmh - 36.0) * 0.65, 6.0, 38.0))
			# Break unbanked drift combo on hard crash
			if drift_score >= 40.0:
				_bank_or_clear_drift(false)
				GameState.status_banner.emit("ДРИФТ СОРВАН", "Столкновение обнулило комбо!", Color(1.0, 0.42, 0.28))

		var fwd := Input.get_action_strength("move_forward")
		var back := Input.get_action_strength("move_back")
		var left := Input.get_action_strength("move_left")
		var right := Input.get_action_strength("move_right")
		steer_in = left - right # +Y rotation turns left in +Z-forward space
		is_handbraking = Input.is_action_pressed("jump")
		_horn_active = Input.is_action_pressed("horn")
		is_honking = _horn_active

		if is_police and Input.is_action_just_pressed("horn"):
			siren_active = not siren_active

		var fwd_speed := get_forward_speed_mps()
		if not is_wrecked and _burn_timer <= 0.0:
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

			# Nitro / Turbo Boost on Shift while accelerating forward
			var want_boost := Input.is_action_pressed("sprint") and throttle_in > 0.15
			if _nitro_exhausted and nitro_amount >= 22.0:
				_nitro_exhausted = false
			if want_boost and not _nitro_exhausted and nitro_amount > 1.0:
				is_boosting = true
				nitro_amount = maxf(0.0, nitro_amount - 34.0 * delta)
				if nitro_amount <= 1.0:
					_nitro_exhausted = true
			else:
				nitro_amount = minf(100.0, nitro_amount + 13.0 * delta)
		else:
			brake_in = 0.6

		# Track drift combo & stunt jump airtime
		_update_drift_and_stunts(delta)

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
		if nitro_flame_mesh != null:
			nitro_flame_mesh.visible = false
		if drift_smoke_particles != null:
			drift_smoke_particles.emitting = false
		_update_lights_and_sirens(delta, false)
		_update_vehicle_audio(delta, 0.0)
		_prev_velocity = linear_velocity
		return

	var speed_kmh := get_speed_kmh()
	var effective_max_speed := max_speed_kmh + (36.0 if is_boosting else 0.0)
	var speed_ratio := clampf(speed_kmh / maxf(effective_max_speed, 1.0), 0.0, 1.0)

	# Speed-sensitive steering for rock-solid Al-Farabi highway control
	var dynamic_steer_limit := lerpf(max_steer_angle, max_steer_angle * 0.38, speed_ratio)
	steering = move_toward(steering, steer_in * dynamic_steer_limit, delta * 3.8)

	# Engine force with smooth forward & reverse speed caps + Nitro boost
	var max_reverse_kmh := minf(max_speed_kmh * 0.35, 55.0)
	if (speed_kmh >= effective_max_speed and throttle_in > 0.0) or (speed_kmh >= max_reverse_kmh and throttle_in < 0.0):
		engine_force = 0.0
	else:
		var boost_mult := 1.48 if is_boosting else 1.0
		engine_force = throttle_in * base_engine_force * boost_mult

	# Braking & GTA Handbrake Drift
	if is_handbraking:
		brake = base_brake_force * 0.65
		for rw in rear_wheels:
			rw.wheel_friction_slip = drift_grip
	else:
		brake = brake_in * base_brake_force
		for rw in rear_wheels:
			rw.wheel_friction_slip = base_grip

	# Visual feedback for nitro & drift smoke
	if nitro_flame_mesh != null:
		nitro_flame_mesh.visible = is_boosting
		if is_boosting:
			nitro_flame_mesh.scale.z = randf_range(0.85, 1.35)
	if drift_smoke_particles != null:
		drift_smoke_particles.emitting = is_drifting and is_player_controlled

	# Subtle anti-roll stabilization so arcade cornering feels crisp
	var up_dot := global_transform.basis.y.y
	if up_dot > 0.35 and up_dot < 0.99:
		var tilt_axis := global_transform.basis.y.cross(Vector3.UP)
		apply_torque(tilt_axis * mass * 16.0)

	_update_lights_and_sirens(delta, brake_in > 0.1 or is_handbraking)
	_update_vehicle_audio(delta, speed_ratio)
	_prev_velocity = linear_velocity


func _count_grounded_wheels() -> int:
	var n := 0
	for w in front_wheels:
		if w.is_in_contact():
			n += 1
	for w in rear_wheels:
		if w.is_in_contact():
			n += 1
	return n


func _update_drift_and_stunts(delta: float) -> void:
	var grounded := _count_grounded_wheels()
	var spd_kmh := get_speed_kmh()
	var lat_mps := get_lateral_speed_mps()

	# 1. Drift combo detection (sideways slide on ground above 22 km/h)
	var sliding := grounded >= 2 and spd_kmh > 22.0 and (lat_mps > 3.8 or (is_handbraking and lat_mps > 2.4))
	if sliding:
		is_drifting = true
		_drift_grace = 1.15
		_drift_time += delta
		drift_multiplier = clampi(1 + int(floor(_drift_time / 1.4)), 1, 5)
		var rate := (lat_mps * 22.0 + spd_kmh * 0.85) * float(drift_multiplier)
		drift_score += rate * delta
		# Drifting also recharges Nitro faster!
		nitro_amount = minf(100.0, nitro_amount + 16.0 * delta)
		GameState.drift_updated.emit(int(round(drift_score)), drift_multiplier, true)
	elif drift_score > 0.0:
		_drift_grace -= delta
		if _drift_grace <= 0.0:
			_bank_or_clear_drift(true)
		else:
			GameState.drift_updated.emit(int(round(drift_score)), drift_multiplier, true)

	# 2. Stunt jump airtime detection
	if grounded == 0 and spd_kmh > 28.0:
		if not _was_airborne:
			_was_airborne = true
			_air_time = 0.0
			_air_start_pos = global_position
		_air_time += delta
	elif _was_airborne and grounded >= 2:
		var jump_dist := Vector2(global_position.x - _air_start_pos.x, global_position.z - _air_start_pos.z).length()
		var upright := global_transform.basis.y.y > 0.55
		if _air_time >= 0.72 and jump_dist >= 16.0 and upright:
			var bonus := clampi(int(round(jump_dist * 45.0 / 50.0)) * 50, 800, 4000)
			GameState.stunt_jumps_completed += 1
			GameState.add_money(bonus, "Безумный прыжок")
			GameState.request_camera_shake(0.28)
			GameState.status_banner.emit(
				"БЕЗУМНЫЙ ПРЫЖОК!",
				"Дальность: %d м · Полёт: %.1f с · +%s ₸" % [int(round(jump_dist)), _air_time, GameState.format_tenge(bonus)],
				Color(0.35, 0.92, 1.0)
			)
		_was_airborne = false
		_air_time = 0.0


func _bank_or_clear_drift(pay_out: bool) -> void:
	var final_pts := int(round(drift_score))
	if pay_out and final_pts >= 80:
		var payout := clampi(int(round(float(final_pts) * 0.45 / 10.0)) * 10, 50, 5000)
		if final_pts > GameState.best_drift_score:
			GameState.best_drift_score = final_pts
		GameState.add_money(payout, "Дрифт")
		if payout >= 250:
			GameState.status_banner.emit(
				"КРАСИВЫЙ ДРИФТ ×%d!" % drift_multiplier,
				"Очки: %d · Награда: +%s ₸" % [final_pts, GameState.format_tenge(payout)],
				Color(1.0, 0.62, 0.22)
			)
	drift_score = 0.0
	drift_multiplier = 1
	_drift_time = 0.0
	_drift_grace = 0.0
	GameState.drift_updated.emit(0, 1, false)


func _update_headlight_spot() -> void:
	if headlight_spot != null and is_instance_valid(headlight_spot):
		headlight_spot.visible = is_player_controlled and TimeOfDayManager.is_night


func _update_lights_and_sirens(delta: float, braking: bool) -> void:
	var t_mat := _taillight_mat_brake if braking else _taillight_mat_idle
	for tm in taillight_meshes:
		tm.material_override = t_mat

	if is_police:
		if siren_active:
			_siren_timer += delta * 7.5
			var red_phase := fposmod(_siren_timer, 2.0) < 1.0
			if siren_red_mesh != null:
				siren_red_mesh.material_override = _siren_r_on if red_phase else _siren_r_off
			if siren_blue_mesh != null:
				siren_blue_mesh.material_override = _siren_b_on if not red_phase else _siren_b_off
			if siren_light != null:
				siren_light.visible = true
				siren_light.light_color = Color(1.0, 0.18, 0.15) if red_phase else Color(0.18, 0.45, 1.0)
		else:
			if siren_red_mesh != null:
				siren_red_mesh.material_override = _siren_r_off
			if siren_blue_mesh != null:
				siren_blue_mesh.material_override = _siren_b_off
			if siren_light != null:
				siren_light.visible = false


func _on_night_changed(is_night: bool) -> void:
	var mat := _headlight_mat_on if is_night else _headlight_mat_off
	for hm in headlight_meshes:
		if is_instance_valid(hm):
			hm.material_override = mat
	_update_headlight_spot()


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
	# Simulated 5-gear RPM sawtooth curve + per-vehicle engine timbre
	var gear_rpm := fposmod(speed_ratio * 4.4, 1.0) * 0.55 + speed_ratio * 0.45
	var base_lo := 48.0
	var base_hi := 168.0
	if config_id == "gelik":
		base_lo = 38.0
		base_hi = 132.0
	elif config_id == "almaty_bus":
		base_lo = 34.0
		base_hi = 104.0
	elif config_id == "priora":
		base_lo = 58.0
		base_hi = 198.0
	var eng_freq := lerpf(base_lo, base_hi, clampf(gear_rpm, 0.0, 1.0)) * (1.24 if is_boosting else 1.0)

	for _i in range(avail):
		var s := 0.0
		if is_player_controlled:
			_audio_phase = fposmod(_audio_phase + eng_freq * dt, 1.0)
			# Multi-harmonic engine growl
			var h1 := sin(_audio_phase * TAU) * 0.50
			var h2 := sin(_audio_phase * 2.0 * TAU) * 0.28
			var h3 := sin(_audio_phase * 3.0 * TAU) * (0.18 if config_id == "gelik" or config_id == "priora" else 0.10)
			s += (h1 + h2 + h3) * 0.22
			if is_boosting:
				s += sin(_audio_phase * 5.0 * TAU) * 0.08
			if is_drifting:
				_screech_phase = fposmod(_screech_phase + 1180.0 * dt, 1.0)
				var screech := sin(_screech_phase * TAU + sin(_screech_phase * 7.0 * TAU) * 1.4)
				s += screech * 0.14
			if _crash_sound_timer > 0.0:
				s += randf_range(-0.45, 0.45) * (_crash_sound_timer / 0.24)
			if _horn_active and not is_police:
				_horn_phase = fposmod(_horn_phase + 420.0 * dt, 1.0)
				s += (sin(_horn_phase * TAU) * 0.72 + sin(_horn_phase * 1.25 * TAU) * 0.28) * 0.30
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
	if spd > 20.0:
		_crash_sound_timer = maxf(_crash_sound_timer, 0.16)
		GameState.request_camera_shake(clampf(spd * 0.003, 0.06, 0.32))
	if body is BaseVehicle and (body as BaseVehicle).is_police and spd > 22.0:
		_impact_cooldown = 2.0
		WantedManager.add_heat(135.0, "Таран патруля Жол Полициясы")
	elif body.is_in_group("pedestrians") and spd > 14.0:
		_impact_cooldown = 1.0
		if body.has_method("on_hit_by_vehicle"):
			var impact_v := _prev_velocity if _prev_velocity.length_squared() > linear_velocity.length_squared() else linear_velocity
			body.on_hit_by_vehicle(impact_v)
		WantedManager.add_heat(115.0, "Наезд на пешехода")
