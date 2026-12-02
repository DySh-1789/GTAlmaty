class_name PoliceAI
extends Node

const SIGHT_RANGE: float = 95.0
const ARREST_RANGE: float = 7.8
const ARREST_TIME_REQUIRED: float = 2.6
const LANE_OFFSET: float = 4.6
const LOOKAHEAD_DIST: float = 16.0

var vehicle: BaseVehicle = null
var road_network: RoadNetwork = null

var from_node_id: int = 0
var to_node_id: int = 1
var patrol_target: Vector3 = Vector3.ZERO
var path_nodes: Array[int] = []
var path_idx: int = 0

var _turn_waypoints: Array[Vector3] = []
var _repath_timer: float = 0.0
var _los_timer: float = 0.0
var _has_los: bool = false
var _stuck_timer: float = 0.0
var _reverse_timer: float = 0.0
var _reverse_steer: float = 0.75
var _arrest_progress: float = 0.0
var _was_chasing: bool = false


func setup(v: BaseVehicle, net: RoadNetwork, start_from: int, start_to: int) -> void:
	vehicle = v
	road_network = net
	from_node_id = start_from
	to_node_id = start_to
	v.has_npc_driver = true
	v.ai_controller = self
	_turn_waypoints.clear()
	patrol_target = road_network.get_lane_point(from_node_id, to_node_id, 1.0, LANE_OFFSET)


func _physics_process(delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or not vehicle.has_npc_driver:
		queue_free()
		return
	if road_network == null:
		return

	var stars := WantedManager.wanted_stars
	if stars <= 0 or GameState.play_mode == GameState.PlayMode.BUSTED:
		vehicle.siren_active = false
		_arrest_progress = 0.0
		if _was_chasing:
			_was_chasing = false
			path_nodes.clear()
			path_idx = 0
			_turn_waypoints.clear()
			_reverse_timer = 0.0
			_stuck_timer = 0.0
			_resync_patrol_to_nearest_road()
		_run_patrol(delta)
		return

	# Active pursuit ("Жол Полициясы" chase!)
	if not _was_chasing:
		_was_chasing = true
		_turn_waypoints.clear()
		_reverse_timer = 0.0
		_stuck_timer = 0.0
		_repath_timer = 0.0
		_los_timer = 0.0
	vehicle.siren_active = true
	var my_pos := vehicle.global_position
	var player_pos := GameState.get_player_world_position()
	var dist_to_player := Vector2(player_pos.x - my_pos.x, player_pos.z - my_pos.z).length()

	_los_timer -= delta
	if _los_timer <= 0.0:
		_los_timer = 0.18
		_has_los = dist_to_player < SIGHT_RANGE and _has_clear_los(my_pos, player_pos)

	if dist_to_player < SIGHT_RANGE and (_has_los or dist_to_player < 22.0):
		WantedManager.report_police_sight(player_pos)

	# Check arrest / busted condition
	var player_spd_kmh := GameState.get_player_velocity().length() * 3.6
	if dist_to_player < ARREST_RANGE and player_spd_kmh < 11.0 and _has_los:
		_arrest_progress += delta
		WantedManager.report_arrest_progress(_arrest_progress / ARREST_TIME_REQUIRED)
		if _arrest_progress >= ARREST_TIME_REQUIRED:
			_arrest_progress = 0.0
			GameState.trigger_busted("ЗАДЕРЖАН ЖОЛ ПОЛИЦИЯСЫ")
			return
	else:
		_arrest_progress = maxf(0.0, _arrest_progress - delta * 1.5)
		if _arrest_progress > 0.01:
			WantedManager.report_arrest_progress(_arrest_progress / ARREST_TIME_REQUIRED)

	# Reverse unstuck helper
	if _reverse_timer > 0.0:
		_reverse_timer -= delta
		vehicle.ai_throttle = -0.60
		vehicle.ai_brake = 0.0
		vehicle.ai_steer = _reverse_steer
		return

	if vehicle.get_speed_kmh() < 3.0 and dist_to_player > 10.0:
		_stuck_timer += delta
		if _stuck_timer > 2.4:
			_stuck_timer = 0.0
			_reverse_timer = 1.1
			_reverse_steer = 0.75 if randf() > 0.5 else -0.75
			return
	else:
		_stuck_timer = 0.0

	var chase_target := player_pos
	# Direct intercept ONLY when within 62m AND unobstructed by buildings; otherwise route via RoadNetwork A*
	if dist_to_player > 62.0 or not _has_los:
		_repath_timer -= delta
		if _repath_timer <= 0.0 or path_nodes.is_empty():
			_repath_timer = 1.4
			var goal_pos := player_pos if _has_los else WantedManager.last_known_player_pos
			path_nodes = road_network.find_path(my_pos, goal_pos)
			path_idx = 0
			# If already past the nearest intersection along the first edge, target path_nodes[1] to avoid U-turns
			if path_nodes.size() >= 2:
				var a := road_network.get_node_pos(path_nodes[0])
				var b := road_network.get_node_pos(path_nodes[1])
				var seg := Vector2(b.x - a.x, b.z - a.z)
				var to_car := Vector2(my_pos.x - a.x, my_pos.z - a.z)
				if (seg.length_squared() > 0.01 and to_car.dot(seg) > 0.0) or to_car.length() < 16.0:
					path_idx = 1
		if path_idx < path_nodes.size():
			var wp := road_network.get_node_pos(path_nodes[path_idx])
			if Vector2(wp.x - my_pos.x, wp.z - my_pos.z).length() < 16.0 and path_idx + 1 < path_nodes.size():
				path_idx += 1
				wp = road_network.get_node_pos(path_nodes[path_idx])
			chase_target = wp
	else:
		# Unobstructed direct intercept lead target
		chase_target = player_pos + GameState.get_player_velocity() * 0.45

	var flat_vec := Vector3(chase_target.x - my_pos.x, 0.0, chase_target.z - my_pos.z)
	var base_steer := _compute_steer(flat_vec)
	var avoid_steer := _compute_obstacle_avoidance_steer()
	var steer := clampf(base_steer + avoid_steer, -1.0, 1.0)
	vehicle.ai_steer = steer

	var chase_cap := lerpf(95.0, 175.0, clampf(float(stars) / 5.0, 0.0, 1.0))
	if absf(avoid_steer) > 0.35:
		chase_cap = minf(chase_cap, 60.0)
	var spd := vehicle.get_speed_kmh()
	if dist_to_player < 9.0 and player_spd_kmh < 15.0 and _has_los:
		vehicle.ai_throttle = 0.0
		vehicle.ai_brake = 0.9
	elif spd < chase_cap:
		vehicle.ai_throttle = clampf(0.85 - absf(steer) * 0.30, 0.42, 0.98)
		vehicle.ai_brake = 0.0
	else:
		vehicle.ai_throttle = 0.1
		vehicle.ai_brake = 0.2


func _has_clear_los(from_pos: Vector3, to_pos: Vector3) -> bool:
	var world_3d := vehicle.get_world_3d()
	if world_3d == null:
		return true
	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	if space == null:
		return true
	var exclude: Array[RID] = [vehicle.get_rid()]
	var query := PhysicsRayQueryParameters3D.create(
		from_pos + Vector3(0.0, 1.4, 0.0),
		to_pos + Vector3(0.0, 1.4, 0.0),
		1,
		exclude
	)
	return space.intersect_ray(query).is_empty()


func _compute_obstacle_avoidance_steer() -> float:
	var world_3d := vehicle.get_world_3d()
	if world_3d == null:
		return 0.0
	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	if space == null:
		return 0.0
	var fwd := vehicle.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		return 0.0
	fwd = fwd.normalized()

	var origin := vehicle.global_position + Vector3(0.0, 1.1, 0.0)
	var exclude: Array[RID] = [vehicle.get_rid()]
	var left_dir := fwd.rotated(Vector3.UP, deg_to_rad(24.0))
	var right_dir := fwd.rotated(Vector3.UP, deg_to_rad(-24.0))

	var hit_c := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + fwd * 13.0, 1, exclude))
	var hit_l := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + left_dir * 10.5, 1, exclude))
	var hit_r := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + right_dir * 10.5, 1, exclude))

	var dist_l := origin.distance_to(hit_l["position"]) if not hit_l.is_empty() else 10.5
	var dist_r := origin.distance_to(hit_r["position"]) if not hit_r.is_empty() else 10.5

	if not hit_c.is_empty():
		var dist_c := origin.distance_to(hit_c["position"])
		var urgency := clampf(1.0 - dist_c / 13.0, 0.35, 1.0)
		# Steer toward whichever side ray has more clearance (+steer is left)
		return urgency * 1.15 if dist_l >= dist_r else -urgency * 1.15

	var bias := 0.0
	if not hit_l.is_empty():
		bias -= clampf(1.0 - dist_l / 10.5, 0.0, 1.0) * 0.75
	if not hit_r.is_empty():
		bias += clampf(1.0 - dist_r / 10.5, 0.0, 1.0) * 0.75
	return bias


func _resync_patrol_to_nearest_road() -> void:
	var pos := vehicle.global_position
	var nearest := road_network.get_nearest_node_id(pos)
	var nbs := road_network.get_neighbors(nearest)
	if nbs.is_empty():
		return
	var fwd := vehicle.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3(0.0, 0.0, 1.0)
	var best_nb: int = nbs[0]
	var best_dot := -2.0
	var base_pt := road_network.get_node_pos(nearest)
	for nb in nbs:
		var dir := road_network.get_node_pos(nb) - base_pt
		dir.y = 0.0
		if dir.length_squared() > 0.001:
			var d := fwd.dot(dir.normalized())
			if d > best_dot:
				best_dot = d
				best_nb = nb
	from_node_id = nearest
	to_node_id = best_nb
	_turn_waypoints.clear()
	patrol_target = road_network.get_lane_point(from_node_id, to_node_id, 1.0, LANE_OFFSET)


func _run_patrol(delta: float) -> void:
	if _reverse_timer > 0.0:
		_reverse_timer -= delta
		vehicle.ai_throttle = -0.45
		vehicle.ai_brake = 0.0
		vehicle.ai_steer = _reverse_steer
		return

	var pos := vehicle.global_position
	var steer_target := _resolve_patrol_target(pos)
	var flat_to := Vector3(steer_target.x - pos.x, 0.0, steer_target.z - pos.z)

	var avoid_steer := _compute_obstacle_avoidance_steer()
	vehicle.ai_steer = clampf(_compute_steer(flat_to) + avoid_steer, -1.0, 1.0)
	var spd := vehicle.get_speed_kmh()
	var patrol_cap := 30.0 if not _turn_waypoints.is_empty() else 44.0
	if spd < patrol_cap:
		vehicle.ai_throttle = 0.45
		vehicle.ai_brake = 0.0
	else:
		vehicle.ai_throttle = 0.0
		vehicle.ai_brake = 0.15

	if spd < 2.0:
		_stuck_timer += delta
		if _stuck_timer > 4.0:
			_stuck_timer = 0.0
			_reverse_timer = 1.0
			_reverse_steer = 0.65 if randf() > 0.5 else -0.65
	else:
		_stuck_timer = 0.0


func _resolve_patrol_target(pos: Vector3) -> Vector3:
	while not _turn_waypoints.is_empty():
		var wp := _turn_waypoints[0]
		if Vector2(wp.x - pos.x, wp.z - pos.z).length() < 4.5:
			_turn_waypoints.pop_front()
		else:
			patrol_target = wp
			return wp

	var seg_start := road_network.get_lane_point(from_node_id, to_node_id, 0.0, LANE_OFFSET)
	var seg_end := road_network.get_lane_point(from_node_id, to_node_id, 1.0, LANE_OFFSET)
	var seg := Vector2(seg_end.x - seg_start.x, seg_end.z - seg_start.z)
	var seg_len := seg.length()
	if seg_len < 1.0:
		_pick_next_patrol_node()
		return patrol_target

	var seg_dir := seg / seg_len
	var rel := Vector2(pos.x - seg_start.x, pos.z - seg_start.z)
	var proj := clampf(rel.dot(seg_dir), 0.0, seg_len)
	var dist_to_end := Vector2(seg_end.x - pos.x, seg_end.z - pos.z).length()

	if seg_len - proj < 8.0 and dist_to_end < 14.0:
		_pick_next_patrol_node()
		if not _turn_waypoints.is_empty():
			patrol_target = _turn_waypoints[0]
			return patrol_target
		seg_start = road_network.get_lane_point(from_node_id, to_node_id, 0.0, LANE_OFFSET)
		seg_end = road_network.get_lane_point(from_node_id, to_node_id, 1.0, LANE_OFFSET)
		seg = Vector2(seg_end.x - seg_start.x, seg_end.z - seg_start.z)
		seg_len = maxf(seg.length(), 1.0)
		seg_dir = seg / seg_len
		rel = Vector2(pos.x - seg_start.x, pos.z - seg_start.z)
		proj = clampf(rel.dot(seg_dir), 0.0, seg_len)

	var look_dist := minf(proj + LOOKAHEAD_DIST, seg_len)
	var look_xz := Vector2(seg_start.x, seg_start.z) + seg_dir * look_dist
	patrol_target = Vector3(look_xz.x, RoadNetwork.get_elevation(look_xz.x, look_xz.y), look_xz.y)
	return patrol_target


func _pick_next_patrol_node() -> void:
	var nbs := road_network.get_neighbors(to_node_id)
	if nbs.is_empty():
		return
	var cands: Array[int] = []
	for n in nbs:
		if n != from_node_id:
			cands.append(n)
	if cands.is_empty():
		cands.append(from_node_id)
	var chosen: int = cands[randi() % cands.size()]

	var inter_pos := road_network.get_node_pos(to_node_id)
	var old_dir := inter_pos - road_network.get_node_pos(from_node_id)
	old_dir.y = 0.0
	var new_dir := road_network.get_node_pos(chosen) - inter_pos
	new_dir.y = 0.0

	_turn_waypoints.clear()
	if old_dir.length_squared() > 0.01 and new_dir.length_squared() > 0.01:
		old_dir = old_dir.normalized()
		new_dir = new_dir.normalized()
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
	patrol_target = road_network.get_lane_point(from_node_id, to_node_id, 1.0, LANE_OFFSET)


func _compute_steer(flat_vec: Vector3) -> float:
	if flat_vec.length_squared() < 0.01:
		return 0.0
	var dir := flat_vec.normalized()
	var fwd := vehicle.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		return 0.0
	fwd = fwd.normalized()
	var angle := atan2(fwd.cross(dir).y, clampf(fwd.dot(dir), -1.0, 1.0))
	return clampf(angle * 1.65, -1.0, 1.0)
