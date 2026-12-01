class_name WorldSpawner
extends Node3D

const MAX_TRAFFIC: int = 12
const MAX_PEDESTRIANS: int = 20
const MIN_SPAWN_DIST: float = 55.0
const MAX_SPAWN_DIST: float = 215.0
const DESPAWN_DIST: float = 275.0

var road_network: RoadNetwork = null
var _spawn_timer: float = 0.0
var _traffic_nodes: Array[BaseVehicle] = []
var _police_nodes: Array[BaseVehicle] = []
var _ped_nodes: Array[PedestrianAI] = []


func setup(net: RoadNetwork) -> void:
	road_network = net
	GameState.world_spawner = self
	_spawn_signature_parked_cars()
	# Initial burst of ambient life
	for _i in range(6):
		_try_spawn_traffic()
	for _i in range(10):
		_try_spawn_pedestrian()
	_try_spawn_police()


func _process(delta: float) -> void:
	if road_network == null:
		return
	_spawn_timer += delta
	if _spawn_timer < 1.1:
		return
	_spawn_timer = 0.0

	_cleanup_far_entities()

	if _traffic_nodes.size() < MAX_TRAFFIC:
		_try_spawn_traffic()
	if _ped_nodes.size() < MAX_PEDESTRIANS:
		_try_spawn_pedestrian()

	var desired_police := WantedManager.get_desired_police_count()
	var active_police := 0
	for pv in _police_nodes:
		if is_instance_valid(pv) and pv != GameState.current_vehicle and not pv.is_player_controlled:
			active_police += 1
	if active_police < desired_police:
		_try_spawn_police()


func _spawn_signature_parked_cars() -> void:
	# Parked iconic Almaty vehicles ready for instant driving near Hotel Kazakhstan, Republic Square & Esentai!
	var specs := [
		{"id": "camry_70", "x": 256.0, "z": -42.0, "dir": Vector3(0.0, 0.0, 1.0)},
		{"id": "priora", "x": 264.0, "z": -42.0, "dir": Vector3(0.0, 0.0, 1.0)},
		{"id": "gelik", "x": 256.0, "z": -60.0, "dir": Vector3(-1.0, 0.0, 0.0)},
		{"id": "almaty_bus", "x": 205.0, "z": -65.5, "dir": Vector3(1.0, 0.0, 0.0)},
		{"id": "police_cruiser", "x": 126.0, "z": 135.0, "dir": Vector3(1.0, 0.0, 0.0)},
		{"id": "gelik", "x": -220.0, "z": 292.0, "dir": Vector3(1.0, 0.0, 0.0)},
		{"id": "camry_70", "x": -212.0, "z": 292.0, "dir": Vector3(1.0, 0.0, 0.0)},
	]
	for sp in specs:
		var pos := Vector3(sp["x"], RoadNetwork.get_elevation(sp["x"], sp["z"]), sp["z"])
		var v := VehicleFactory.spawn_vehicle(sp["id"], pos, sp["dir"])
		add_child(v)


func _try_spawn_traffic() -> void:
	var ppos := GameState.get_player_world_position()
	var info := road_network.get_random_road_spawn(ppos, MIN_SPAWN_DIST, MAX_SPAWN_DIST)
	if info.is_empty():
		return
	var pos: Vector3 = info["pos"]
	if _is_crowded(pos, 14.0):
		return
	var preset := VehicleConfig.get_random_civilian_id()
	var v := VehicleFactory.spawn_vehicle(preset, pos, info["dir"])
	add_child(v)
	var ai := TrafficAI.new()
	v.add_child(ai)
	ai.setup(v, road_network, info["from_id"], info["to_id"])
	_traffic_nodes.append(v)


func _try_spawn_police() -> void:
	var ppos := GameState.get_player_world_position()
	var min_d := 50.0 if WantedManager.wanted_stars > 0 else 70.0
	var max_d := 160.0 if WantedManager.wanted_stars > 0 else MAX_SPAWN_DIST
	var info := road_network.get_random_road_spawn(ppos, min_d, max_d)
	if info.is_empty():
		return
	var pos: Vector3 = info["pos"]
	if _is_crowded(pos, 14.0):
		return
	var v := VehicleFactory.spawn_vehicle("police_cruiser", pos, info["dir"])
	add_child(v)
	var ai := PoliceAI.new()
	v.add_child(ai)
	ai.setup(v, road_network, info["from_id"], info["to_id"])
	_police_nodes.append(v)


func _try_spawn_pedestrian() -> void:
	var ppos := GameState.get_player_world_position()
	var info := road_network.get_random_road_spawn(ppos, 28.0, 155.0)
	if info.is_empty():
		return
	var base_pos: Vector3 = info["pos"]
	var dir: Vector3 = info["dir"]
	var right := dir.cross(Vector3.UP).normalized()
	# Undo the +4.6m driving-lane offset so sidewalk placement is symmetric around road centerline
	var center_pos := base_pos - right * 4.6
	var half_w := road_network.get_segment_half_width(info["from_id"], info["to_id"])
	var sidewalk_offset := half_w + randf_range(2.2, 4.0)
	var side := 1.0 if randf() > 0.5 else -1.0
	var ped_pos := center_pos + right * (side * sidewalk_offset)
	ped_pos.y = RoadNetwork.get_elevation(ped_pos.x, ped_pos.z) + 0.15

	var ped := PedestrianAI.new()
	ped.setup(ped_pos, dir * (1.0 if randf() > 0.5 else -1.0))
	add_child(ped)
	_ped_nodes.append(ped)


func _cleanup_far_entities() -> void:
	var ppos := GameState.get_player_world_position()

	var keep_traffic: Array[BaseVehicle] = []
	for v in _traffic_nodes:
		if not is_instance_valid(v):
			continue
		if v == GameState.current_vehicle or v.is_player_controlled:
			keep_traffic.append(v)
			continue
		if v.global_position.distance_to(ppos) > DESPAWN_DIST:
			v.queue_free()
		else:
			keep_traffic.append(v)
	_traffic_nodes = keep_traffic

	var keep_police: Array[BaseVehicle] = []
	for v in _police_nodes:
		if not is_instance_valid(v):
			continue
		if v == GameState.current_vehicle or v.is_player_controlled:
			keep_police.append(v)
			continue
		var limit := DESPAWN_DIST if WantedManager.wanted_stars == 0 else DESPAWN_DIST + 85.0
		if v.global_position.distance_to(ppos) > limit:
			v.queue_free()
		else:
			keep_police.append(v)
	_police_nodes = keep_police

	var keep_peds: Array[PedestrianAI] = []
	for p in _ped_nodes:
		if not is_instance_valid(p):
			continue
		if p.global_position.distance_to(ppos) > 195.0:
			p.queue_free()
		else:
			keep_peds.append(p)
	_ped_nodes = keep_peds


func _is_crowded(pos: Vector3, radius: float) -> bool:
	for node in get_tree().get_nodes_in_group("vehicles"):
		if node is Node3D and (node as Node3D).global_position.distance_to(pos) < radius:
			return true
	return false
