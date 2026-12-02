class_name PedestrianAI
extends CharacterBody3D

const WALK_SPEED: float = 2.1
const FLEE_SPEED: float = 5.6
const GRAVITY: float = 18.0

var walk_dir: Vector3 = Vector3.FORWARD
var visual_root: Node3D = null
var left_leg: MeshInstance3D = null
var right_leg: MeshInstance3D = null
var left_arm: MeshInstance3D = null
var right_arm: MeshInstance3D = null

var _anim_time: float = 0.0
var _turn_timer: float = 0.0
var _flee_timer: float = 0.0
var _flee_dir: Vector3 = Vector3.ZERO
var _knocked_down: bool = false
var _despawn_timer: float = 0.0
var _danger_check_timer: float = 0.0


func _ready() -> void:
	add_to_group("pedestrians")
	collision_layer = 8 # Layer 4 (Pedestrians)
	collision_mask = 1 | 4 # World, Vehicles
	_turn_timer = randf_range(5.0, 12.0)
	_build_visuals()


func setup(pos: Vector3, dir: Vector3) -> void:
	position = pos
	walk_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	if walk_dir.length_squared() < 0.01:
		walk_dir = Vector3(1.0, 0.0, 0.0)


func _build_visuals() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.68
	cs.shape = cap
	cs.position = Vector3(0.0, 0.84, 0.0)
	add_child(cs)

	visual_root = Node3D.new()
	add_child(visual_root)

	var shirt_palette: Array[Color] = [
		Color(0.80, 0.28, 0.24),
		Color(0.22, 0.52, 0.72),
		Color(0.28, 0.62, 0.36),
		Color(0.88, 0.72, 0.26),
		Color(0.54, 0.32, 0.66),
		Color(0.88, 0.88, 0.90),
	]
	var shirt_idx := randi() % shirt_palette.size()
	var shirt_mat := MaterialPalette.get_mat("ped_shirt_%d" % shirt_idx, shirt_palette[shirt_idx], 0.82)
	var pants_mat := MaterialPalette.get_mat("ped_pants", Color(0.18, 0.20, 0.24), 0.88)
	var skin_mat := MaterialPalette.get_mat("pl_skin", Color(0.86, 0.68, 0.54), 0.70)
	var hair_mat := MaterialPalette.get_mat("pl_hair", Color(0.10, 0.09, 0.08), 0.85)

	_add_box(visual_root, Vector3(0.46, 0.58, 0.24), Vector3(0.0, 1.06, 0.0), shirt_mat)
	_add_box(visual_root, Vector3(0.28, 0.30, 0.28), Vector3(0.0, 1.54, 0.0), skin_mat)
	_add_box(visual_root, Vector3(0.30, 0.12, 0.30), Vector3(0.0, 1.68, -0.01), hair_mat)
	left_leg = _add_box(visual_root, Vector3(0.16, 0.72, 0.18), Vector3(0.12, 0.38, 0.0), pants_mat)
	right_leg = _add_box(visual_root, Vector3(0.16, 0.72, 0.18), Vector3(-0.12, 0.38, 0.0), pants_mat)
	left_arm = _add_box(visual_root, Vector3(0.13, 0.54, 0.14), Vector3(0.30, 1.04, 0.0), shirt_mat)
	right_arm = _add_box(visual_root, Vector3(0.13, 0.54, 0.14), Vector3(-0.30, 1.04, 0.0), shirt_mat)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func on_hit_by_vehicle(impact_vel: Vector3) -> void:
	if _knocked_down:
		return
	_knocked_down = true
	_despawn_timer = 3.5
	velocity = impact_vel.normalized() * clampf(impact_vel.length() * 0.7, 6.0, 14.0) + Vector3(0.0, 4.5, 0.0)
	if visual_root != null:
		visual_root.rotation_degrees.x = 85.0


func _physics_process(delta: float) -> void:
	if _knocked_down:
		_despawn_timer -= delta
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		velocity.x = lerpf(velocity.x, 0.0, delta * 3.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 3.0)
		move_and_slide()
		if _despawn_timer <= 0.0:
			queue_free()
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	_danger_check_timer += delta
	if _danger_check_timer >= 0.30:
		_danger_check_timer = 0.0
		_check_nearby_danger()

	var move_dir := walk_dir
	var spd := WALK_SPEED
	if _flee_timer > 0.0:
		_flee_timer -= delta
		move_dir = _flee_dir
		spd = FLEE_SPEED
	else:
		_turn_timer -= delta
		var stepped_on_road := false
		var rn := GameState.road_network as RoadNetwork
		if rn != null:
			var probe := global_position + walk_dir * 2.2
			if rn.is_on_road(probe.x, probe.z, 0.6):
				stepped_on_road = true
		if _turn_timer <= 0.0 or is_on_wall() or stepped_on_road:
			_turn_timer = randf_range(6.0, 14.0)
			walk_dir = _pick_safe_sidewalk_dir(rn)
		move_dir = walk_dir

	velocity.x = move_dir.x * spd
	velocity.z = move_dir.z * spd
	move_and_slide()

	var lim := RoadNetwork.CITY_HALF_SIZE - 4.0
	global_position.x = clampf(global_position.x, -lim, lim)
	global_position.z = clampf(global_position.z, -lim, lim)

	if visual_root != null and move_dir.length_squared() > 0.01:
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, atan2(move_dir.x, move_dir.z), delta * 8.0)
		_anim_time += delta * spd * 2.2
		var sw := sin(_anim_time) * 0.55
		left_leg.rotation.x = sw
		right_leg.rotation.x = -sw
		if left_arm != null and right_arm != null:
			left_arm.rotation.x = -sw * 0.72
			right_arm.rotation.x = sw * 0.72


func _pick_safe_sidewalk_dir(rn: RoadNetwork) -> Vector3:
	var candidates: Array[Vector3] = [
		walk_dir.rotated(Vector3.UP, PI * 0.5).normalized(),
		walk_dir.rotated(Vector3.UP, -PI * 0.5).normalized(),
		-walk_dir,
	]
	if randf() > 0.5:
		var tmp := candidates[0]
		candidates[0] = candidates[1]
		candidates[1] = tmp
	if rn != null:
		for c in candidates:
			var probe := global_position + c * 2.6
			if not rn.is_on_road(probe.x, probe.z, 0.6):
				return c
	return candidates[0]


func _check_nearby_danger() -> void:
	if GameState.play_mode == GameState.PlayMode.DRIVING and GameState.current_vehicle != null and is_instance_valid(GameState.current_vehicle):
		var v := GameState.current_vehicle as BaseVehicle
		var off := global_position - v.global_position
		off.y = 0.0
		var d := off.length()
		if d > 0.1 and ((d < 11.5 and v.get_speed_kmh() > 24.0) or (d < 14.0 and v.is_honking)):
			_flee_timer = 3.5
			_flee_dir = off.normalized()
