class_name TrafficAI
extends Node

var vehicle: BaseVehicle = null
var road_network: RoadNetwork = null
var from_node_id: int = 0
var to_node_id: int = 1
var target_pos: Vector3 = Vector3.ZERO
var cruise_speed_kmh: float = 44.0

var _stuck_timer: float = 0.0
var _reverse_timer: float = 0.0
var _reverse_steer: float = 0.65
var _obstacle_check_timer: float = 0.0
var _blocked_by_player: bool = false
var _blocked_by_vehicle: bool = false


func setup(v: BaseVehicle, net: RoadNetwork, start_from: int, start_to: int) -> void:
	vehicle = v
	road_network = net
	from_node_id = start_from
	to_node_id = start_to
	v.has_npc_driver = true
	v.ai_controller = self
	cruise_speed_kmh = randf_range(36.0, 54.0)
	if v.config_id == "almaty_bus":
		cruise_speed_kmh = 34.0
	target_pos = road_network.get_lane_point(from_node_id, to_node_id, 1.0, 4.6)


func _physics_process(delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or not vehicle.has_npc_driver:
		queue_free()
		return
	if road_network == null:
		return

	var pos := vehicle.global_position
	var flat_to_target := Vector3(target_pos.x - pos.x, 0.0, target_pos.z - pos.z)
	if flat_to_target.length() < 11.5:
		_pick_next_node()
		flat_to_target = Vector3(target_pos.x - pos.x, 0.0, target_pos.z - pos.z)

	_obstacle_check_timer += delta
	if _obstacle_check_timer >= 0.15:
		_obstacle_check_timer = 0.0
		_update_blockers()

	var spd := vehicle.get_speed_kmh()
	if _reverse_timer > 0.0:
		_reverse_timer -= delta
		vehicle.ai_throttle = -0.45
		vehicle.ai_brake = 0.0
		vehicle.ai_steer = _reverse_steer
		return

	if _blocked_by_player:
		vehicle.ai_throttle = 0.0
		vehicle.ai_brake = 0.85
		vehicle.ai_steer = 0.0
		_stuck_timer = 0.0
		return

	if _blocked_by_vehicle:
		vehicle.ai_throttle = 0.0
		vehicle.ai_brake = 0.85
		vehicle.ai_steer = 0.0
		if spd < 2.5:
			_stuck_timer += delta
			if _stuck_timer > 5.0:
				_stuck_timer = 0.0
				_reverse_timer = 1.4
				_reverse_steer = 0.75 if randf() > 0.5 else -0.75
		else:
			_stuck_timer = 0.0
		return

	if spd < 2.5:
		_stuck_timer += delta
		if _stuck_timer > 3.8:
			_stuck_timer = 0.0
			_reverse_timer = 1.25
			_reverse_steer = 0.65 if randf() > 0.5 else -0.65
			return
	else:
		_stuck_timer = 0.0

	var steer := _compute_steer(flat_to_target)
	vehicle.ai_steer = steer

	var corner_slow := clampf(1.0 - absf(steer) * 0.5, 0.45, 1.0)
	var desired_spd := cruise_speed_kmh * corner_slow
	if spd < desired_spd:
		vehicle.ai_throttle = clampf((desired_spd - spd) / 22.0, 0.25, 0.72)
		vehicle.ai_brake = 0.0
	else:
		vehicle.ai_throttle = 0.0
		vehicle.ai_brake = 0.25


func _compute_steer(flat_to_target: Vector3) -> float:
	if flat_to_target.length_squared() < 0.01:
		return 0.0
	var dir := flat_to_target.normalized()
	var fwd := vehicle.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		return 0.0
	fwd = fwd.normalized()
	# Signed angle around UP: positive means target is to the left (+steer)
	var cross_y := fwd.cross(dir).y
	var dot_v := clampf(fwd.dot(dir), -1.0, 1.0)
	var angle := atan2(cross_y, dot_v)
	return clampf(angle * 1.45, -1.0, 1.0)


func _pick_next_node() -> void:
	var nbs := road_network.get_neighbors(to_node_id)
	if nbs.is_empty():
		return
	var candidates: Array[int] = []
	for n in nbs:
		if n != from_node_id:
			candidates.append(n)
	if candidates.is_empty():
		candidates.append(from_node_id)
	var chosen: int = candidates[randi() % candidates.size()]
	from_node_id = to_node_id
	to_node_id = chosen
	target_pos = road_network.get_lane_point(from_node_id, to_node_id, 1.0, 4.6)


func _update_blockers() -> void:
	_blocked_by_player = false
	_blocked_by_vehicle = false

	var fwd := vehicle.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		return
	fwd = fwd.normalized()
	var my_pos := vehicle.global_position

	# Yield for player on foot
	if GameState.play_mode == GameState.PlayMode.ON_FOOT:
		var p_off := GameState.get_player_world_position() - my_pos
		p_off.y = 0.0
		var d := p_off.length()
		if d > 0.5 and d < 12.0 and fwd.dot(p_off.normalized()) > 0.82:
			_blocked_by_player = true
			return

	# Yield for vehicles directly ahead
	for node in get_tree().get_nodes_in_group("vehicles"):
		if node == vehicle or not (node is BaseVehicle):
			continue
		var off := (node as Node3D).global_position - my_pos
		off.y = 0.0
		var d := off.length()
		if d > 0.5 and d < 14.0 and fwd.dot(off.normalized()) > 0.86:
			_blocked_by_vehicle = true
			return
