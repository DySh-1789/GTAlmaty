class_name TrafficAI
extends Node

const LANE_OFFSET: float = 4.6
const LOOKAHEAD_DIST: float = 16.0

var vehicle: BaseVehicle = null
var road_network: RoadNetwork = null
var from_node_id: int = 0
var to_node_id: int = 1
var target_pos: Vector3 = Vector3.ZERO
var cruise_speed_kmh: float = 44.0

var _turn_waypoints: Array[Vector3] = []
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
	_turn_waypoints.clear()
	target_pos = road_network.get_lane_point(from_node_id, to_node_id, 1.0, LANE_OFFSET)


func _physics_process(delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or not vehicle.has_npc_driver:
		queue_free()
		return
	if road_network == null:
		return

	var pos := vehicle.global_position
	var steer_target := _resolve_steer_target(pos)
	var flat_to_target := Vector3(steer_target.x - pos.x, 0.0, steer_target.z - pos.z)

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

	var corner_slow := clampf(1.0 - absf(steer) * 0.55, 0.40, 1.0)
	if not _turn_waypoints.is_empty():
		corner_slow = minf(corner_slow, 0.62)
	var desired_spd := cruise_speed_kmh * corner_slow
	if spd < desired_spd:
		vehicle.ai_throttle = clampf((desired_spd - spd) / 22.0, 0.25, 0.72)
		vehicle.ai_brake = 0.0
	else:
		vehicle.ai_throttle = 0.0
		vehicle.ai_brake = 0.25


func _resolve_steer_target(pos: Vector3) -> Vector3:
	# Follow intersection turning waypoints first so 90-degree turns stay strictly on asphalt
	while not _turn_waypoints.is_empty():
		var wp := _turn_waypoints[0]
		if Vector2(wp.x - pos.x, wp.z - pos.z).length() < 4.5:
			_turn_waypoints.pop_front()
		else:
			target_pos = wp
			return wp

	# Pure-pursuit lookahead along the current right-hand lane
	var seg_start := road_network.get_lane_point(from_node_id, to_node_id, 0.0, LANE_OFFSET)
	var seg_end := road_network.get_lane_point(from_node_id, to_node_id, 1.0, LANE_OFFSET)
	var seg := Vector2(seg_end.x - seg_start.x, seg_end.z - seg_start.z)
	var seg_len := seg.length()
	if seg_len < 1.0:
		_pick_next_node()
		return target_pos

	var seg_dir := seg / seg_len
	var rel := Vector2(pos.x - seg_start.x, pos.z - seg_start.z)
	var proj := clampf(rel.dot(seg_dir), 0.0, seg_len)
	var dist_to_end := Vector2(seg_end.x - pos.x, seg_end.z - pos.z).length()

	if seg_len - proj < 8.0 and dist_to_end < 14.0:
		_pick_next_node()
		if not _turn_waypoints.is_empty():
			target_pos = _turn_waypoints[0]
			return target_pos
		seg_start = road_network.get_lane_point(from_node_id, to_node_id, 0.0, LANE_OFFSET)
		seg_end = road_network.get_lane_point(from_node_id, to_node_id, 1.0, LANE_OFFSET)
		seg = Vector2(seg_end.x - seg_start.x, seg_end.z - seg_start.z)
		seg_len = maxf(seg.length(), 1.0)
		seg_dir = seg / seg_len
		rel = Vector2(pos.x - seg_start.x, pos.z - seg_start.z)
		proj = clampf(rel.dot(seg_dir), 0.0, seg_len)

	var look_dist := minf(proj + LOOKAHEAD_DIST, seg_len)
	var look_xz := Vector2(seg_start.x, seg_start.z) + seg_dir * look_dist
	target_pos = Vector3(look_xz.x, RoadNetwork.get_elevation(look_xz.x, look_xz.y), look_xz.y)
	return target_pos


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

	var inter_pos := road_network.get_node_pos(to_node_id)
	var old_dir := inter_pos - road_network.get_node_pos(from_node_id)
	old_dir.y = 0.0
	var new_dir := road_network.get_node_pos(chosen) - inter_pos
	new_dir.y = 0.0

	_turn_waypoints.clear()
	if old_dir.length_squared() > 0.01 and new_dir.length_squared() > 0.01:
		old_dir = old_dir.normalized()
		new_dir = new_dir.normalized()
		# For turns, route through the exact intersection of both right-hand lanes inside the intersection box
		if old_dir.dot(new_dir) < 0.5:
			var old_right := old_dir.cross(Vector3.UP).normalized()
			var new_right := new_dir.cross(Vector3.UP).normalized()
			var corner_pt := inter_pos + old_right * LANE_OFFSET + new_right * LANE_OFFSET
			corner_pt.y = RoadNetwork.get_elevation(corner_pt.x, corner_pt.z)
			var exit_pt := inter_pos + new_right * LANE_OFFSET + new_dir * 14.0
			exit_pt.y = RoadNetwork.get_elevation(exit_pt.x, exit_pt.z)
			_turn_waypoints.append(corner_pt)
			_turn_waypoints.append(exit_pt)

	from_node_id = to_node_id
	to_node_id = chosen
	target_pos = road_network.get_lane_point(from_node_id, to_node_id, 1.0, LANE_OFFSET)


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

	# Yield for vehicles directly ahead or nearby approaching police with sirens
	for node in get_tree().get_nodes_in_group("vehicles"):
		if node == vehicle or not (node is BaseVehicle):
			continue
		var other := node as BaseVehicle
		var off := other.global_position - my_pos
		off.y = 0.0
		var d := off.length()
		if d > 0.5 and d < 14.0 and fwd.dot(off.normalized()) > 0.86:
			_blocked_by_vehicle = true
			return
		if other.is_police and other.siren_active and d < 22.0 and other.get_speed_kmh() > 25.0:
			_blocked_by_vehicle = true
			return
