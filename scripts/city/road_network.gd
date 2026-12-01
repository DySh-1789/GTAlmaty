class_name RoadNetwork
extends Node

## Playable urban core bounds (meters)
const CITY_HALF_SIZE: float = 460.0
## Signature Almaty slope: south (+Z, toward mountains) rises smoothly at 1.5% grade.
const SLOPE_Z: float = 0.015
const SLOPE_BASE_Z: float = -460.0

## Horizontal (East-West) avenues along Z
const EW_AVENUES: Array[Dictionary] = [
	{"id": "tole_bi", "name": "ул. Толе би", "z": -280.0, "width": 18.0, "speed": 60.0},
	{"id": "abay", "name": "пр. Абая", "z": -80.0, "width": 24.0, "speed": 65.0},
	{"id": "satpayev", "name": "ул. Сатпаева", "z": 120.0, "width": 18.0, "speed": 60.0},
	{"id": "al_farabi", "name": "пр. Аль-Фараби", "z": 320.0, "width": 28.0, "speed": 105.0},
]

## Vertical (North-South) avenues along X
const NS_AVENUES: Array[Dictionary] = [
	{"id": "esentai_rd", "name": "ул. Жарокова / Есентай", "x": -320.0, "width": 18.0, "speed": 60.0},
	{"id": "seifullin", "name": "пр. Сейфуллина", "x": -160.0, "width": 18.0, "speed": 65.0},
	{"id": "nazarbayev", "name": "пр. Назарбаева", "x": 40.0, "width": 20.0, "speed": 65.0},
	{"id": "dostyk", "name": "пр. Достык", "x": 240.0, "width": 24.0, "speed": 70.0},
]

const LANDMARKS: Array[Dictionary] = [
	{
		"id": "hotel_kz",
		"name": "Гостиница «Казахстан»",
		"short": "КЗ",
		"pos": Vector3(294.0, 0.0, -18.0),
		"color": Color(0.98, 0.80, 0.22),
	},
	{
		"id": "republic_sq",
		"name": "Площадь Республики",
		"short": "ПР",
		"pos": Vector3(140.0, 0.0, 196.0),
		"color": Color(0.35, 0.82, 0.98),
	},
	{
		"id": "esentai",
		"name": "Esentai Tower",
		"short": "ET",
		"pos": Vector3(-245.0, 0.0, 245.0),
		"color": Color(0.50, 0.72, 1.0),
	},
]

## Graph data: intersections (id -> Vector3), adjacency (id -> Array[int])
var nodes: Array[Vector3] = []
var adjacency: Dictionary = {}
var _grid_index: Dictionary = {} # Vector2i(ix, iz) -> node_id


func _ready() -> void:
	build_graph()


func build_graph() -> void:
	nodes.clear()
	adjacency.clear()
	_grid_index.clear()

	# Create 4x4 intersection grid (16 nodes)
	for iz in range(EW_AVENUES.size()):
		for ix in range(NS_AVENUES.size()):
			var x: float = NS_AVENUES[ix]["x"]
			var z: float = EW_AVENUES[iz]["z"]
			var y: float = get_elevation(x, z)
			var idx := nodes.size()
			nodes.append(Vector3(x, y, z))
			adjacency[idx] = []
			_grid_index[Vector2i(ix, iz)] = idx

	# Connect orthogonal neighbors
	for iz in range(EW_AVENUES.size()):
		for ix in range(NS_AVENUES.size()):
			var a: int = _grid_index[Vector2i(ix, iz)]
			if ix + 1 < NS_AVENUES.size():
				var b: int = _grid_index[Vector2i(ix + 1, iz)]
				_add_edge(a, b)
			if iz + 1 < EW_AVENUES.size():
				var c: int = _grid_index[Vector2i(ix, iz + 1)]
				_add_edge(a, c)


func _add_edge(a: int, b: int) -> void:
	if not (adjacency[a] as Array).has(b):
		(adjacency[a] as Array).append(b)
	if not (adjacency[b] as Array).has(a):
		(adjacency[b] as Array).append(a)


static func get_elevation(x: float, z: float) -> float:
	var clamped_z := clampf(z, -520.0, 520.0)
	var base := (clamped_z - SLOPE_BASE_Z) * SLOPE_Z
	# Subtle east-west natural variation near river channel is kept 0 on roads for silky driving
	return base + 0.0 * x


static func get_slope_angle_x() -> float:
	# Ground rises as +Z increases -> pitch rotation around +X is -atan(SLOPE_Z)
	return -atan(SLOPE_Z)


func get_nearest_node_id(pos: Vector3) -> int:
	var best_id := 0
	var best_dist := INF
	for i in range(nodes.size()):
		var d := Vector2(nodes[i].x - pos.x, nodes[i].z - pos.z).length_squared()
		if d < best_dist:
			best_dist = d
			best_id = i
	return best_id


func get_neighbors(node_id: int) -> Array:
	return adjacency.get(node_id, [])


func get_node_pos(node_id: int) -> Vector3:
	if node_id >= 0 and node_id < nodes.size():
		return nodes[node_id]
	return Vector3.ZERO


## Compute right-hand lane offset position when traveling from node A toward node B.
func get_lane_point(from_id: int, to_id: int, t: float = 1.0, lane_offset: float = 4.6) -> Vector3:
	var a := nodes[from_id]
	var b := nodes[to_id]
	var dir := (b - a)
	dir.y = 0.0
	if dir.length_squared() < 0.001:
		return b
	dir = dir.normalized()
	# Right-hand vector in XZ (Y up): cross(dir, UP) points right of travel!
	var right := dir.cross(Vector3.UP).normalized()
	var pt := a.lerp(b, t) + right * lane_offset
	pt.y = get_elevation(pt.x, pt.z)
	return pt


## A* pathfinding across Almaty intersections for Police pursuit AI.
func find_path(from_pos: Vector3, to_pos: Vector3) -> Array[int]:
	if nodes.is_empty():
		return []
	var start_id := get_nearest_node_id(from_pos)
	var goal_id := get_nearest_node_id(to_pos)
	if start_id == goal_id:
		return [goal_id]

	var open_set: Array[int] = [start_id]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start_id: 0.0}
	var f_score: Dictionary = {start_id: nodes[start_id].distance_to(nodes[goal_id])}

	while not open_set.is_empty():
		var current := open_set[0]
		var best_f: float = f_score.get(current, INF)
		for candidate in open_set:
			var cf: float = f_score.get(candidate, INF)
			if cf < best_f:
				best_f = cf
				current = candidate

		if current == goal_id:
			var path: Array[int] = [current]
			while came_from.has(current):
				current = came_from[current]
				path.push_front(current)
			return path

		open_set.erase(current)
		for nb in get_neighbors(current):
			var tentative_g: float = g_score.get(current, INF) + nodes[current].distance_to(nodes[nb])
			if tentative_g < g_score.get(nb, INF):
				came_from[nb] = current
				g_score[nb] = tentative_g
				f_score[nb] = tentative_g + nodes[nb].distance_to(nodes[goal_id])
				if not open_set.has(nb):
					open_set.append(nb)

	return [goal_id]


func is_on_road(x: float, z: float, margin: float = 4.0) -> bool:
	for ew in EW_AVENUES:
		if absf(z - float(ew["z"])) <= float(ew["width"]) * 0.5 + margin:
			return true
	for ns in NS_AVENUES:
		if absf(x - float(ns["x"])) <= float(ns["width"]) * 0.5 + margin:
			return true
	return false


func get_location_info(pos: Vector3) -> Dictionary:
	# Check landmarks first
	for lm in LANDMARKS:
		var lpos: Vector3 = lm["pos"]
		if Vector2(pos.x - lpos.x, pos.z - lpos.z).length() < 72.0:
			return {
				"street": _nearest_avenue_name(pos),
				"district": lm["name"],
			}

	var street := _nearest_avenue_name(pos)
	var district := "Центр Алматы"
	if pos.z > 220.0 and pos.x < -120.0:
		district = "Деловой район · Esentai"
	elif pos.z > 240.0:
		district = "Предгорье · Аль-Фараби"
	elif pos.x > 160.0:
		district = "Медеуский район · Достык"
	elif pos.z < -180.0:
		district = "Алмалинский район"
	elif absf(pos.x - 140.0) < 95.0 and pos.z > 120.0 and pos.z < 290.0:
		district = "Площадь Республики"

	return {"street": street, "district": district}


func _nearest_avenue_name(pos: Vector3) -> String:
	var best_name := "пр. Достык"
	var best_dist := INF
	for ew in EW_AVENUES:
		var d := absf(pos.z - float(ew["z"]))
		if d < best_dist:
			best_dist = d
			best_name = ew["name"]
	for ns in NS_AVENUES:
		var d := absf(pos.x - float(ns["x"]))
		if d < best_dist:
			best_dist = d
			best_name = ns["name"]
	return best_name


func get_segment_half_width(from_id: int, to_id: int) -> float:
	if from_id < 0 or from_id >= nodes.size() or to_id < 0 or to_id >= nodes.size():
		return 10.0
	var a := nodes[from_id]
	var b := nodes[to_id]
	if absf(a.z - b.z) < 1.0:
		for ew in EW_AVENUES:
			if absf(a.z - float(ew["z"])) < 1.0:
				return float(ew["width"]) * 0.5
	else:
		for ns in NS_AVENUES:
			if absf(a.x - float(ns["x"])) < 1.0:
				return float(ns["width"]) * 0.5
	return 10.0


func get_random_road_spawn(around_pos: Vector3, min_dist: float, max_dist: float) -> Dictionary:
	if nodes.is_empty():
		return {}
	for _attempt in range(28):
		var a := randi() % nodes.size()
		var nbs := get_neighbors(a)
		if nbs.is_empty():
			continue
		var b: int = nbs[randi() % nbs.size()]
		var t := randf_range(0.18, 0.82)
		var pt := get_lane_point(a, b, t, 4.6)
		var dist := Vector2(pt.x - around_pos.x, pt.z - around_pos.z).length()
		if dist >= min_dist and dist <= max_dist:
			var dir := (nodes[b] - nodes[a])
			dir.y = 0.0
			return {
				"pos": pt,
				"dir": dir.normalized(),
				"from_id": a,
				"to_id": b,
			}
	return {}
