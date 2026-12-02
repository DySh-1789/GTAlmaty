class_name GTACamera
extends Node3D

const DIST_PRESETS_FOOT: Array[float] = [5.2, 7.0, 3.8]
const DIST_PRESETS_CAR: Array[float] = [8.2, 11.0, 5.5]
const MOUSE_SENS: float = 0.0032

var yaw: float = PI # Start facing south (+Z) toward Trans-Ili Alatau mountains!
var pitch: float = -0.22
var preset_idx: int = 0

var spring_arm: SpringArm3D = null
var camera: Camera3D = null
var _mouse_idle_time: float = 2.0
var _shake_trauma: float = 0.0


func _ready() -> void:
	name = "GTACamera"
	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 6.0
	spring_arm.collision_mask = 1 # World geometry only
	spring_arm.margin = 0.35
	add_child(spring_arm)

	camera = Camera3D.new()
	camera.fov = 68.0
	camera.near = 0.15
	camera.far = 2600.0 # Far enough to see snow-capped Trans-Ili Alatau peaks clearly!
	spring_arm.add_child(camera)
	camera.current = true

	GameState.main_camera = self
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func add_shake(intensity: float) -> void:
	_shake_trauma = clampf(_shake_trauma + intensity, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		yaw -= mm.relative.x * MOUSE_SENS
		pitch = clampf(pitch - mm.relative.y * MOUSE_SENS, -1.10, 0.38)
		_mouse_idle_time = 0.0
	elif event is InputEventMouseButton and event.pressed and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
		if GameState.play_mode != GameState.PlayMode.BUSTED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("camera_mode"):
		preset_idx = (preset_idx + 1) % DIST_PRESETS_CAR.size()

	_mouse_idle_time += delta

	var target_pos := GameState.get_player_world_position()
	var is_driving := (GameState.play_mode == GameState.PlayMode.DRIVING and GameState.current_vehicle != null and is_instance_valid(GameState.current_vehicle))
	var look_back_offset := 0.0

	if is_driving:
		var v := GameState.current_vehicle as BaseVehicle
		var h_offset := 2.4 if v.config_id != "almaty_bus" else 3.6
		target_pos = v.global_position + Vector3(0.0, h_offset, 0.0)

		# Smoothly auto-align camera behind forward-moving car after 1.1s of no mouse input
		var spd := v.get_speed_kmh()
		if _mouse_idle_time > 1.1 and v.get_forward_speed_mps() > 2.8:
			var fwd := v.global_transform.basis.z
			var desired_yaw := atan2(-fwd.x, -fwd.z)
			yaw = lerp_angle(yaw, desired_yaw, delta * 2.8)

		if Input.is_action_pressed("look_back"):
			look_back_offset = PI

		var target_len := DIST_PRESETS_CAR[preset_idx]
		if v.config_id == "almaty_bus":
			target_len += 4.5
		spring_arm.spring_length = lerpf(spring_arm.spring_length, target_len, delta * 5.0)
		var nitro_fov := 8.5 if v.is_boosting else 0.0
		var target_fov := lerpf(68.0, 84.0, clampf(spd / 190.0, 0.0, 1.0)) + nitro_fov
		camera.fov = lerpf(camera.fov, target_fov, delta * 5.0)
		if v.is_boosting:
			_shake_trauma = maxf(_shake_trauma, 0.10)
	else:
		target_pos += Vector3(0.0, 1.75, 0.0)
		spring_arm.spring_length = lerpf(spring_arm.spring_length, DIST_PRESETS_FOOT[preset_idx], delta * 6.0)
		camera.fov = lerpf(camera.fov, 66.0, delta * 5.0)

	# Decay camera shake cleanly on camera local offsets
	if _shake_trauma > 0.001:
		var mag := _shake_trauma * _shake_trauma * 0.35
		camera.h_offset = randf_range(-mag, mag)
		camera.v_offset = randf_range(-mag, mag)
		_shake_trauma = maxf(0.0, _shake_trauma - delta * 2.2)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0

	global_position = global_position.lerp(target_pos, clampf(delta * 14.0, 0.0, 1.0))
	rotation = Vector3(pitch, yaw + look_back_offset, 0.0)
