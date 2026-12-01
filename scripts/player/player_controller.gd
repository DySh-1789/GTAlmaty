class_name PlayerController
extends CharacterBody3D

const WALK_SPEED: float = 5.8
const SPRINT_SPEED: float = 10.2
const JUMP_VELOCITY: float = 6.2
const GRAVITY: float = 18.0
const INTERACT_RANGE: float = 4.6

var visual_root: Node3D = null
var left_leg: MeshInstance3D = null
var right_leg: MeshInstance3D = null
var left_arm: MeshInstance3D = null
var right_arm: MeshInstance3D = null
var col_shape: CollisionShape3D = null

var _anim_time: float = 0.0
var _nearest_vehicle: BaseVehicle = null
var _interact_cooldown: float = 0.0
var _damage_cooldown: float = 0.0
var _peak_fall_speed: float = 0.0


func _ready() -> void:
	name = "Player"
	add_to_group("player")
	collision_layer = 2 # Player
	collision_mask = 1 | 4 | 8 # World, Vehicles, Pedestrians
	_build_collider_and_visuals()
	GameState.player = self


func _build_collider_and_visuals() -> void:
	col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.75
	col_shape.shape = cap
	col_shape.position = Vector3(0.0, 0.88, 0.0)
	add_child(col_shape)

	visual_root = Node3D.new()
	add_child(visual_root)

	var jacket_mat := MaterialPalette.get_mat("pl_jacket", Color(0.14, 0.22, 0.38), 0.75)
	var jeans_mat := MaterialPalette.get_mat("pl_jeans", Color(0.16, 0.20, 0.28), 0.85)
	var skin_mat := MaterialPalette.get_mat("pl_skin", Color(0.86, 0.68, 0.54), 0.70)
	var hair_mat := MaterialPalette.get_mat("pl_hair", Color(0.10, 0.09, 0.08), 0.85)
	var accent_mat := MaterialPalette.get_mat("pl_stripe", Color(0.95, 0.78, 0.22), 0.5)

	# Torso & Almaty bomber jacket stripe
	_add_limb(visual_root, Vector3(0.52, 0.64, 0.28), Vector3(0.0, 1.12, 0.0), jacket_mat)
	_add_limb(visual_root, Vector3(0.54, 0.10, 0.30), Vector3(0.0, 1.18, 0.0), accent_mat)
	# Head + Hair
	_add_limb(visual_root, Vector3(0.32, 0.34, 0.32), Vector3(0.0, 1.62, 0.0), skin_mat)
	_add_limb(visual_root, Vector3(0.34, 0.14, 0.35), Vector3(0.0, 1.76, -0.02), hair_mat)

	# Animated limbs
	left_leg = _add_limb(visual_root, Vector3(0.19, 0.76, 0.20), Vector3(0.14, 0.40, 0.0), jeans_mat)
	right_leg = _add_limb(visual_root, Vector3(0.19, 0.76, 0.20), Vector3(-0.14, 0.40, 0.0), jeans_mat)
	left_arm = _add_limb(visual_root, Vector3(0.15, 0.60, 0.16), Vector3(0.35, 1.10, 0.0), jacket_mat)
	right_arm = _add_limb(visual_root, Vector3(0.15, 0.60, 0.16), Vector3(-0.35, 1.10, 0.0), jacket_mat)


func _add_limb(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func teleport_on_foot(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_peak_fall_speed = 0.0
	visible = true
	col_shape.disabled = false


func on_hit_by_vehicle(impact_vel: Vector3, attacker_mass: float = 1500.0) -> void:
	if GameState.play_mode != GameState.PlayMode.ON_FOOT or _damage_cooldown > 0.0:
		return
	var spd_kmh := impact_vel.length() * 3.6
	if spd_kmh < 12.0:
		return
	_damage_cooldown = 0.85
	var mass_mult := clampf(attacker_mass / 1500.0, 0.85, 1.55)
	var dmg := clampf((spd_kmh - 10.0) * 0.9 * mass_mult, 8.0, 65.0)
	var flat_vel := Vector3(impact_vel.x, 0.0, impact_vel.z)
	var push_dir := flat_vel.normalized() if flat_vel.length_squared() > 0.01 else Vector3.BACK
	velocity = push_dir * clampf(impact_vel.length() * 0.65, 5.0, 12.0) + Vector3(0.0, 4.0, 0.0)
	GameState.apply_damage(dmg, "СБИТ МАШИНОЙ")


func _physics_process(delta: float) -> void:
	if _interact_cooldown > 0.0:
		_interact_cooldown -= delta
	if _damage_cooldown > 0.0:
		_damage_cooldown -= delta

	if GameState.play_mode == GameState.PlayMode.BUSTED:
		GameState.set_interact_prompt("")
		return

	if GameState.play_mode == GameState.PlayMode.DRIVING:
		_process_driving_mode()
		return

	_process_on_foot(delta)


func _process_driving_mode() -> void:
	var v := GameState.current_vehicle as BaseVehicle
	if v == null or not is_instance_valid(v):
		GameState.current_vehicle = null
		GameState.set_play_mode(GameState.PlayMode.ON_FOOT)
		visible = true
		col_shape.disabled = false
		return

	# Keep player node synced with vehicle for proximity queries
	global_position = v.global_position
	GameState.set_interact_prompt("[F] Выйти из %s" % v.display_name)

	if _interact_cooldown <= 0.0 and Input.is_action_just_pressed("interact"):
		_exit_vehicle(v)


func _process_on_foot(delta: float) -> void:
	# Gravity & fall damage tracking
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
		_peak_fall_speed = minf(_peak_fall_speed, velocity.y)
	else:
		if _peak_fall_speed < -13.0 and _damage_cooldown <= 0.0:
			_damage_cooldown = 0.6
			var fall_dmg := clampf((-_peak_fall_speed - 12.0) * 4.0, 5.0, 60.0)
			GameState.apply_damage(fall_dmg, "ПОТРАЧЕНО")
		_peak_fall_speed = 0.0
		if Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY

	# Camera-relative movement
	var input_vec := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	)

	var move_dir := Vector3.ZERO
	if input_vec.length_squared() > 0.01:
		var cam_yaw := 0.0
		if GameState.main_camera != null and is_instance_valid(GameState.main_camera):
			cam_yaw = GameState.main_camera.yaw
		# Forward direction of camera looking from behind
		var cam_fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw)).normalized()
		var cam_right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw)).normalized()
		move_dir = (cam_fwd * input_vec.y + cam_right * input_vec.x).normalized()

	var target_speed := SPRINT_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
	if move_dir.length_squared() > 0.01:
		velocity.x = lerpf(velocity.x, move_dir.x * target_speed, delta * 11.0)
		velocity.z = lerpf(velocity.z, move_dir.z * target_speed, delta * 11.0)
		var target_yaw := atan2(move_dir.x, move_dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, delta * 12.0)
		_animate_walk(delta, target_speed)
	else:
		velocity.x = lerpf(velocity.x, 0.0, delta * 10.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 10.0)
		_reset_limbs(delta)

	move_and_slide()

	# Check vehicle slide impacts while on foot
	for i in range(get_slide_collision_count()):
		var collider := get_slide_collision(i).get_collider()
		if collider is BaseVehicle:
			var veh := collider as BaseVehicle
			if not veh.is_player_controlled:
				on_hit_by_vehicle(veh.linear_velocity, veh.mass)
				break

	# Keep inside playable city bounds
	var lim := RoadNetwork.CITY_HALF_SIZE
	global_position.x = clampf(global_position.x, -lim, lim)
	global_position.z = clampf(global_position.z, -lim, lim)

	# Detect nearest vehicle to enter/hijack
	_nearest_vehicle = _find_nearest_vehicle()
	if _nearest_vehicle != null:
		var verb := "Угнать" if _nearest_vehicle.has_npc_driver else "Сесть в"
		GameState.set_interact_prompt("[F] %s %s" % [verb, _nearest_vehicle.display_name])
		if _interact_cooldown <= 0.0 and Input.is_action_just_pressed("interact"):
			_enter_vehicle(_nearest_vehicle)
	else:
		GameState.set_interact_prompt("")


func _find_nearest_vehicle() -> BaseVehicle:
	var best: BaseVehicle = null
	var best_d := INTERACT_RANGE
	for node in get_tree().get_nodes_in_group("vehicles"):
		if not (node is BaseVehicle):
			continue
		var v := node as BaseVehicle
		var d := global_position.distance_to(v.global_position)
		if d < best_d:
			best_d = d
			best = v
	return best


func _enter_vehicle(v: BaseVehicle) -> void:
	_interact_cooldown = 0.35
	_peak_fall_speed = 0.0
	visible = false
	col_shape.disabled = true
	velocity = Vector3.ZERO
	GameState.current_vehicle = v
	v.set_player_driven(true)
	GameState.set_play_mode(GameState.PlayMode.DRIVING)


func _exit_vehicle(v: BaseVehicle) -> void:
	_interact_cooldown = 0.35
	var exit_pos := v.get_exit_position()
	v.set_player_driven(false)
	GameState.current_vehicle = null
	GameState.set_play_mode(GameState.PlayMode.ON_FOOT)
	teleport_on_foot(exit_pos)


func _animate_walk(delta: float, speed: float) -> void:
	_anim_time += delta * speed * 1.45
	var swing := sin(_anim_time) * 0.58
	left_leg.rotation.x = swing
	right_leg.rotation.x = -swing
	left_arm.rotation.x = -swing * 0.75
	right_arm.rotation.x = swing * 0.75


func _reset_limbs(delta: float) -> void:
	left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.0, delta * 10.0)
	right_leg.rotation.x = lerpf(right_leg.rotation.x, 0.0, delta * 10.0)
	left_arm.rotation.x = lerpf(left_arm.rotation.x, 0.0, delta * 10.0)
	right_arm.rotation.x = lerpf(right_arm.rotation.x, 0.0, delta * 10.0)
