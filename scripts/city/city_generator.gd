class_name CityGenerator
extends Node3D

var _rng := RandomNumberGenerator.new()
var _unit_box_mesh: BoxMesh = null
var _poplar_crown_mesh: CylinderMesh = null


func build_city() -> void:
	_rng.seed = 20260727
	_unit_box_mesh = BoxMesh.new()
	_unit_box_mesh.size = Vector3.ONE

	_poplar_crown_mesh = CylinderMesh.new()
	_poplar_crown_mesh.top_radius = 0.45
	_poplar_crown_mesh.bottom_radius = 2.1
	_poplar_crown_mesh.height = 1.0
	_poplar_crown_mesh.radial_segments = 6

	_build_ground_and_perimeter()
	_build_roads_and_markings()

	var props_root := Node3D.new()
	props_root.name = "AlmatyStreetProps"
	add_child(props_root)
	var prop_batches: Dictionary = {}
	var poplar_crowns: Array[Transform3D] = []

	_build_aryks_and_streetlamps(prop_batches, poplar_crowns)
	_build_city_blocks(prop_batches, poplar_crowns)

	# Flush all batched street props, avenue trees, and park trees in minimal draw calls
	_flush_box_batches(props_root, prop_batches)
	var leaf_mat := MaterialPalette.get_mat("poplar_leaf", Color(0.20, 0.48, 0.23), 0.88)
	_flush_multimesh(props_root, "PoplarCrowns", _poplar_crown_mesh, leaf_mat, poplar_crowns)


func _make_box_xform(size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Transform3D:
	var rot_rad := Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))
	return Transform3D(Basis.from_euler(rot_rad) * Basis.from_scale(size), pos)


func _queue_box(batches: Dictionary, key: String, mat: Material, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	if not batches.has(key):
		var arr: Array[Transform3D] = []
		batches[key] = {"mat": mat, "xforms": arr}
	(batches[key]["xforms"] as Array[Transform3D]).append(_make_box_xform(size, pos, rot_deg))


func _add_box_collider(body: StaticBody3D, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	cs.rotation_degrees = rot_deg
	body.add_child(cs)


func _flush_multimesh(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, xforms: Array[Transform3D]) -> MultiMeshInstance3D:
	if xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	parent.add_child(mmi)
	return mmi


func _flush_box_batches(parent: Node3D, batches: Dictionary) -> void:
	for key: String in batches:
		var entry: Dictionary = batches[key]
		var mat: Material = entry["mat"]
		var xforms: Array[Transform3D] = entry["xforms"]
		_flush_multimesh(parent, "Batch_" + key, _unit_box_mesh, mat, xforms)


func _build_ground_and_perimeter() -> void:
	var slope_deg := rad_to_deg(RoadNetwork.get_slope_angle_x())
	var slope_rot := Vector3(slope_deg, 0.0, 0.0)
	var center_y := RoadNetwork.get_elevation(0.0, 0.0)

	var batches: Dictionary = {}
	var col_body := StaticBody3D.new()
	col_body.name = "GroundAndPerimeterCollider"
	col_body.collision_layer = 1
	col_body.collision_mask = 0
	add_child(col_body)

	# Main tilted Almaty ground plane (exact slope matches RoadNetwork.get_elevation!)
	var ground_mat := MaterialPalette.get_mat("ground_concrete", Color(0.56, 0.57, 0.55), 0.92)
	var ground_size := Vector3(1100.0, 4.0, 1100.0)
	var ground_pos := Vector3(0.0, center_y - 2.0, 0.0)
	_queue_box(batches, "ground_concrete", ground_mat, ground_size, ground_pos, slope_rot)
	_add_box_collider(col_body, ground_size, ground_pos, slope_rot)

	# Green surrounding foothills skirt outside playable boundary
	var grass_mat := MaterialPalette.get_mat("outer_grass", Color(0.32, 0.46, 0.27), 0.95)
	_queue_box(batches, "outer_grass", grass_mat, Vector3(3400.0, 2.0, 3400.0), Vector3(0.0, center_y - 3.6, 200.0), slope_rot)

	# Low perimeter guardrails at edges of playable city (+/- 468m) so cars don't fall off
	var wall_mat := MaterialPalette.get_mat("perimeter_wall", Color(0.45, 0.47, 0.50), 0.85)
	var limit := RoadNetwork.CITY_HALF_SIZE + 8.0
	var walls := [
		{"size": Vector3(limit * 2.0, 3.0, 2.0), "pos": Vector3(0.0, RoadNetwork.get_elevation(0.0, -limit) + 1.0, -limit), "rot": Vector3.ZERO},
		{"size": Vector3(limit * 2.0, 3.0, 2.0), "pos": Vector3(0.0, RoadNetwork.get_elevation(0.0, limit) + 1.0, limit), "rot": Vector3.ZERO},
		{"size": Vector3(2.0, 3.0, limit * 2.0), "pos": Vector3(-limit, center_y + 1.0, 0.0), "rot": slope_rot},
		{"size": Vector3(2.0, 3.0, limit * 2.0), "pos": Vector3(limit, center_y + 1.0, 0.0), "rot": slope_rot},
	]
	for wspec in walls:
		_queue_box(batches, "perimeter_wall", wall_mat, wspec["size"], wspec["pos"], wspec["rot"])
		_add_box_collider(col_body, wspec["size"], wspec["pos"], wspec["rot"])

	_flush_box_batches(self, batches)


func _build_roads_and_markings() -> void:
	var roads_root := Node3D.new()
	roads_root.name = "Roads"
	add_child(roads_root)

	var asphalt_mat := MaterialPalette.get_mat("asphalt", Color(0.17, 0.18, 0.20), 0.90)
	var line_yellow := MaterialPalette.get_mat("line_yellow", Color(0.95, 0.78, 0.20), 0.65)
	var line_white := MaterialPalette.get_mat("line_white", Color(0.90, 0.90, 0.90), 0.65)
	var median_mat := MaterialPalette.get_mat("median_green", Color(0.24, 0.50, 0.26), 0.88)

	var slope_deg := rad_to_deg(RoadNetwork.get_slope_angle_x())
	var slope_rot := Vector3(slope_deg, 0.0, 0.0)
	var half_span := RoadNetwork.CITY_HALF_SIZE
	var span := half_span * 2.0
	var batches: Dictionary = {}

	# Precompute sorted North-South intersection gaps for Al-Farabi median & lane markings
	var ns_gaps: Array[Vector2] = []
	for ns in RoadNetwork.NS_AVENUES:
		var nx: float = ns["x"]
		var hw: float = float(ns["width"]) * 0.5 + 4.5
		ns_gaps.append(Vector2(nx - hw, nx + hw))
	ns_gaps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)

	# East-West Avenues (tilted along mountain slope so southern lanes never sink below ground)
	for ew in RoadNetwork.EW_AVENUES:
		var z: float = ew["z"]
		var w: float = ew["width"]
		var y := RoadNetwork.get_elevation(0.0, z)
		_queue_box(batches, "asphalt", asphalt_mat, Vector3(span, 0.08, w), Vector3(0.0, y + 0.02, z), slope_rot)
		# Double yellow centerline
		var y_c_north := RoadNetwork.get_elevation(0.0, z - 0.22)
		var y_c_south := RoadNetwork.get_elevation(0.0, z + 0.22)
		_queue_box(batches, "line_yellow", line_yellow, Vector3(span, 0.09, 0.24), Vector3(0.0, y_c_north + 0.03, z - 0.22), slope_rot)
		_queue_box(batches, "line_yellow", line_yellow, Vector3(span, 0.09, 0.24), Vector3(0.0, y_c_south + 0.03, z + 0.22), slope_rot)

		# Al-Farabi signature wide boulevard divider, segmented with clean gaps at every intersection
		if ew["id"] == "al_farabi":
			var cursor_x := -half_span
			for gap in ns_gaps:
				if gap.x > cursor_x + 1.0:
					var seg_len := gap.x - cursor_x
					var seg_mid := (cursor_x + gap.x) * 0.5
					_queue_box(batches, "median_green", median_mat, Vector3(seg_len, 0.30, 2.0), Vector3(seg_mid, y + 0.14, z), slope_rot)
				cursor_x = maxf(cursor_x, gap.y)
			if cursor_x < half_span - 1.0:
				var seg_len := half_span - cursor_x
				var seg_mid := (cursor_x + half_span) * 0.5
				_queue_box(batches, "median_green", median_mat, Vector3(seg_len, 0.30, 2.0), Vector3(seg_mid, y + 0.14, z), slope_rot)

		# Dashed white lane lines (skipping intersections)
		var z_lane_n := z - w * 0.25
		var z_lane_s := z + w * 0.25
		var y_lane_n := RoadNetwork.get_elevation(0.0, z_lane_n)
		var y_lane_s := RoadNetwork.get_elevation(0.0, z_lane_s)
		for dx in range(-440, 441, 22):
			var dxf := float(dx)
			if _near_ns_road(dxf, 5.0):
				continue
			_queue_box(batches, "line_white", line_white, Vector3(7.0, 0.09, 0.18), Vector3(dxf, y_lane_n + 0.03, z_lane_n), slope_rot)
			_queue_box(batches, "line_white", line_white, Vector3(7.0, 0.09, 0.18), Vector3(dxf, y_lane_s + 0.03, z_lane_s), slope_rot)

	# North-South Avenues (tilted along mountain slope)
	var center_y := RoadNetwork.get_elevation(0.0, 0.0)
	for ns in RoadNetwork.NS_AVENUES:
		var x: float = ns["x"]
		var w: float = ns["width"]
		_queue_box(batches, "asphalt", asphalt_mat, Vector3(w, 0.08, span), Vector3(x, center_y + 0.03, 0.0), slope_rot)
		_queue_box(batches, "line_yellow", line_yellow, Vector3(0.24, 0.09, span), Vector3(x - 0.22, center_y + 0.04, 0.0), slope_rot)
		_queue_box(batches, "line_yellow", line_yellow, Vector3(0.24, 0.09, span), Vector3(x + 0.22, center_y + 0.04, 0.0), slope_rot)

	# Crosswalk zebra stripes at every intersection (batched into the same line_white MultiMesh)
	for ew in RoadNetwork.EW_AVENUES:
		for ns in RoadNetwork.NS_AVENUES:
			var ix: float = ns["x"]
			var iz: float = ew["z"]
			var ns_w: float = ns["width"]
			for s in range(-3, 4):
				var sz := iz + float(s) * 2.2
				var sy := RoadNetwork.get_elevation(ix, sz)
				_queue_box(batches, "line_white", line_white, Vector3(3.2, 0.09, 0.85), Vector3(ix - ns_w * 0.5 - 2.4, sy + 0.05, sz), slope_rot)
				_queue_box(batches, "line_white", line_white, Vector3(3.2, 0.09, 0.85), Vector3(ix + ns_w * 0.5 + 2.4, sy + 0.05, sz), slope_rot)

	_flush_box_batches(roads_root, batches)


func _build_aryks_and_streetlamps(batches: Dictionary, poplar_crowns: Array[Transform3D]) -> void:
	var aryk_concrete := MaterialPalette.get_mat("aryk_concrete", Color(0.62, 0.64, 0.65), 0.85)
	var aryk_water := MaterialPalette.get_mat("aryk_water", Color(0.22, 0.58, 0.72), 0.2)
	var pole_mat := MaterialPalette.get_mat("lamp_pole", Color(0.24, 0.26, 0.30), 0.6, 0.4)
	var bulb_mat := MaterialPalette.get_night_emissive_mat("lamp_bulb", Color(0.95, 0.92, 0.82), Color(1.0, 0.85, 0.52), 2.8, 0.2)
	var trunk_mat := MaterialPalette.get_mat("poplar_trunk", Color(0.38, 0.29, 0.22), 0.95)

	# Iconic Almaty арыки (concrete irrigation channels) along Dostyk, gapped cleanly at every EW avenue
	var slope_deg := rad_to_deg(RoadNetwork.get_slope_angle_x())
	var slope_rot := Vector3(slope_deg, 0.0, 0.0)
	var ew_gaps: Array[Vector2] = []
	for ew in RoadNetwork.EW_AVENUES:
		var ez: float = ew["z"]
		var hw: float = float(ew["width"]) * 0.5 + 1.5
		ew_gaps.append(Vector2(ez - hw, ez + hw))
	ew_gaps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)

	for side: float in [-1.0, 1.0]:
		var ax := 240.0 + side * 13.8
		var cursor_z := -430.0
		for gap in ew_gaps:
			if gap.x > cursor_z + 1.0:
				var seg_len := gap.x - cursor_z
				var seg_mid := (cursor_z + gap.x) * 0.5
				var seg_y := RoadNetwork.get_elevation(ax, seg_mid)
				_queue_box(batches, "aryk_concrete", aryk_concrete, Vector3(1.1, 0.22, seg_len), Vector3(ax, seg_y + 0.05, seg_mid), slope_rot)
				_queue_box(batches, "aryk_water", aryk_water, Vector3(0.55, 0.24, seg_len), Vector3(ax, seg_y + 0.06, seg_mid), slope_rot)
			cursor_z = maxf(cursor_z, gap.y)
		if cursor_z < 430.0 - 1.0:
			var seg_len := 430.0 - cursor_z
			var seg_mid := (cursor_z + 430.0) * 0.5
			var seg_y := RoadNetwork.get_elevation(ax, seg_mid)
			_queue_box(batches, "aryk_concrete", aryk_concrete, Vector3(1.1, 0.22, seg_len), Vector3(ax, seg_y + 0.05, seg_mid), slope_rot)
			_queue_box(batches, "aryk_water", aryk_water, Vector3(0.55, 0.24, seg_len), Vector3(ax, seg_y + 0.06, seg_mid), slope_rot)

	# Streetlamps & tall Almaty poplars (тополя) along main avenues
	for ns in RoadNetwork.NS_AVENUES:
		var nx: float = ns["x"]
		var hw: float = float(ns["width"]) * 0.5 + 3.2
		for z_step in range(-420, 421, 48):
			var zf := float(z_step)
			if _near_ew_road(zf, 22.0):
				continue
			for side: float in [-1.0, 1.0]:
				var px := nx + side * hw
				var py := RoadNetwork.get_elevation(px, zf)
				if (z_step / 48) % 2 == 0:
					_place_streetlamp(batches, Vector3(px, py, zf), -side, pole_mat, bulb_mat)
				else:
					_place_poplar_tree(batches, poplar_crowns, Vector3(px + side * 1.4, py, zf), trunk_mat)

	for ew in RoadNetwork.EW_AVENUES:
		var ez: float = ew["z"]
		var hw: float = float(ew["width"]) * 0.5 + 3.2
		for x_step in range(-420, 421, 56):
			var xf := float(x_step)
			if _near_ns_road(xf, 22.0):
				continue
			for side: float in [-1.0, 1.0]:
				var pz := ez + side * hw
				var py := RoadNetwork.get_elevation(xf, pz)
				if (x_step / 56) % 2 == 0:
					_place_streetlamp(batches, Vector3(xf, py, pz), 0.0, pole_mat, bulb_mat)
				else:
					_place_poplar_tree(batches, poplar_crowns, Vector3(xf, py, pz + side * 1.5), trunk_mat)

	# Batched intersection traffic lights (all 16 Almaty crossroads in 2 extra draw calls!)
	var tl_red := MaterialPalette.get_always_emissive_mat("tl_red", Color(1.0, 0.16, 0.12), 2.4)
	var tl_green := MaterialPalette.get_always_emissive_mat("tl_green", Color(0.18, 0.96, 0.36), 2.4)
	for ew in RoadNetwork.EW_AVENUES:
		for ns in RoadNetwork.NS_AVENUES:
			var ix: float = ns["x"]
			var iz: float = ew["z"]
			var off_x: float = float(ns["width"]) * 0.5 + 2.2
			var off_z: float = float(ew["width"]) * 0.5 + 2.2
			# Place diagonal traffic light posts at NE and SW sidewalk corners
			for corner_sign: float in [-1.0, 1.0]:
				var tx := ix + corner_sign * off_x
				var tz := iz + corner_sign * off_z
				var ty := RoadNetwork.get_elevation(tx, tz)
				_queue_box(batches, "lamp_pole", pole_mat, Vector3(0.24, 6.2, 0.24), Vector3(tx, ty + 3.1, tz))
				_queue_box(batches, "lamp_pole", pole_mat, Vector3(0.55, 1.45, 0.55), Vector3(tx, ty + 5.7, tz))
				# Green on EW axis, Red on NS axis (alternating crisp visual cue)
				_queue_box(batches, "tl_green", tl_green, Vector3(0.62, 0.30, 0.28), Vector3(tx, ty + 5.35, tz))
				_queue_box(batches, "tl_red", tl_red, Vector3(0.28, 0.30, 0.62), Vector3(tx, ty + 6.05, tz))

	# Batched modern Almaty bus shelters ("Аялдама") along Abay, Dostyk & Al-Farabi
	var shelter_glass := MaterialPalette.get_mat("bus_stop_glass", Color(0.24, 0.56, 0.78), 0.22, 0.35)
	var shelter_spots: Array[Dictionary] = [
		{"pos": Vector3(140.0, 0.0, -80.0 - 15.8), "rot_y": 0.0},
		{"pos": Vector3(-60.0, 0.0, -80.0 + 15.8), "rot_y": 0.0},
		{"pos": Vector3(140.0, 0.0, 320.0 - 17.8), "rot_y": 0.0},
		{"pos": Vector3(-60.0, 0.0, 320.0 + 17.8), "rot_y": 0.0},
		{"pos": Vector3(240.0 - 16.0, 0.0, 20.0), "rot_y": 90.0},
		{"pos": Vector3(240.0 + 16.0, 0.0, 220.0), "rot_y": 90.0},
		{"pos": Vector3(40.0 - 14.0, 0.0, 20.0), "rot_y": 90.0},
		{"pos": Vector3(-160.0 + 13.0, 0.0, 20.0), "rot_y": 90.0},
	]
	for sp in shelter_spots:
		var p: Vector3 = sp["pos"]
		var ry: float = sp["rot_y"]
		var py := RoadNetwork.get_elevation(p.x, p.z)
		var rot := Vector3(0.0, ry, 0.0)
		_queue_box(batches, "lamp_pole", pole_mat, Vector3(6.2, 0.22, 2.2), Vector3(p.x, py + 2.85, p.z), rot)
		_queue_box(batches, "bus_stop_glass", shelter_glass, Vector3(5.8, 2.5, 0.16), Vector3(p.x, py + 1.45, p.z), rot)
		_queue_box(batches, "lamp_bulb", bulb_mat, Vector3(1.4, 0.45, 0.24), Vector3(p.x, py + 3.15, p.z), rot)


func _place_streetlamp(batches: Dictionary, pos: Vector3, arm_dir_x: float, pole_mat: Material, bulb_mat: Material) -> void:
	_queue_box(batches, "lamp_pole", pole_mat, Vector3(0.28, 8.2, 0.28), pos + Vector3(0.0, 4.1, 0.0))
	_queue_box(batches, "lamp_pole", pole_mat, Vector3(1.8 if arm_dir_x != 0.0 else 0.5, 0.22, 0.5 if arm_dir_x != 0.0 else 1.8), pos + Vector3(arm_dir_x * 0.8, 8.2, 0.0))
	_queue_box(batches, "lamp_bulb", bulb_mat, Vector3(0.55, 0.22, 0.55), pos + Vector3(arm_dir_x * 1.5, 8.05, 0.0))


func _place_poplar_tree(batches: Dictionary, poplar_crowns: Array[Transform3D], pos: Vector3, trunk_mat: Material) -> void:
	var h := _rng.randf_range(8.5, 13.5)
	_queue_box(batches, "poplar_trunk", trunk_mat, Vector3(0.55, 3.2, 0.55), pos + Vector3(0.0, 1.6, 0.0))
	poplar_crowns.append(Transform3D(Basis.from_scale(Vector3(1.0, h, 1.0)), pos + Vector3(0.0, 3.0 + h * 0.5, 0.0)))


func _build_city_blocks(prop_batches: Dictionary, poplar_crowns: Array[Transform3D]) -> void:
	var buildings_root := Node3D.new()
	buildings_root.name = "CityBlocks"
	add_child(buildings_root)

	var col_body := StaticBody3D.new()
	col_body.name = "CityBlocksCollider"
	col_body.collision_layer = 1
	col_body.collision_mask = 0
	buildings_root.add_child(col_body)

	var facade_colors: Array[Color] = [
		Color(0.84, 0.76, 0.62), # Warm Soviet ochre
		Color(0.78, 0.62, 0.54), # Almaty terracotta
		Color(0.75, 0.78, 0.74), # Pale sage modernist
		Color(0.82, 0.82, 0.80), # White/grey concrete
		Color(0.68, 0.74, 0.78), # Cool Soviet panel
		Color(0.32, 0.44, 0.56), # Modern business glass
	]
	var roof_mat := MaterialPalette.get_mat("roof_dark", Color(0.28, 0.29, 0.31), 0.90)
	var win_warm := MaterialPalette.get_night_emissive_mat("win_warm", Color(0.22, 0.29, 0.36), Color(1.0, 0.86, 0.55), 1.35, 0.3, 0.2)
	var win_cool := MaterialPalette.get_night_emissive_mat("win_cool", Color(0.18, 0.32, 0.44), Color(0.62, 0.84, 1.0), 1.30, 0.2, 0.45)
	var park_mat := MaterialPalette.get_mat("park_lawn", Color(0.26, 0.52, 0.28), 0.92)
	var trunk_mat := MaterialPalette.get_mat("poplar_trunk", Color(0.38, 0.29, 0.22), 0.95)
	var batches: Dictionary = {}

	# Define grid intervals between roads (including outer rings)
	var x_edges: Array[float] = [-445.0, -320.0, -160.0, 40.0, 240.0, 445.0]
	var z_edges: Array[float] = [-445.0, -280.0, -80.0, 120.0, 320.0, 445.0]

	for bx in range(x_edges.size() - 1):
		for bz in range(z_edges.size() - 1):
			var min_x := x_edges[bx] + 19.0
			var max_x := x_edges[bx + 1] - 19.0
			var min_z := z_edges[bz] + 19.0
			var max_z := z_edges[bz + 1] - 19.0
			var cx := (min_x + max_x) * 0.5
			var cz := (min_z + max_z) * 0.5
			var bw := max_x - min_x
			var bd := max_z - min_z
			if bw < 28.0 or bd < 28.0:
				continue

			# Skip blocks occupied by signature landmarks or Esentai river
			if _overlaps_landmark(cx, cz):
				continue
			if cx < -330.0:
				# West of Esentai river -> scenic green belt & villas
				_build_park_block(batches, prop_batches, poplar_crowns, cx, cz, bw * 0.75, bd * 0.75, park_mat, trunk_mat)
				continue

			# Make a couple of central blocks leafy Almaty parks
			if (bx == 2 and bz == 1) or (bx == 4 and bz == 3):
				_build_park_block(batches, prop_batches, poplar_crowns, cx, cz, bw * 0.88, bd * 0.88, park_mat, trunk_mat)
				continue

			# Populate block with 2x2 or 3x2 stylized Low-Poly Almaty buildings
			var cols := 2 if bw < 140.0 else 3
			var rows := 2
			var cell_w := bw / float(cols)
			var cell_d := bd / float(rows)
			var is_business := (cz > 180.0 and cx < 0.0) or (cx > 240.0 and absf(cz) < 120.0)

			for ix in range(cols):
				for iz in range(rows):
					var px := min_x + (float(ix) + 0.5) * cell_w + _rng.randf_range(-4.0, 4.0)
					var pz := min_z + (float(iz) + 0.5) * cell_d + _rng.randf_range(-4.0, 4.0)
					if _overlaps_landmark(px, pz):
						continue

					var w := clampf(cell_w * _rng.randf_range(0.56, 0.74), 14.0, 42.0)
					var d := clampf(cell_d * _rng.randf_range(0.56, 0.74), 14.0, 38.0)
					var h := _rng.randf_range(24.0, 54.0) if is_business else _rng.randf_range(12.0, 28.0)
					var col_idx := 5 if is_business else (_rng.randi() % 5)
					var f_key := "facade_%d" % col_idx
					var b_mat := MaterialPalette.get_mat(f_key, facade_colors[col_idx], 0.80)
					var w_key := "win_cool" if is_business else "win_warm"
					var w_mat := win_cool if is_business else win_warm
					var py := RoadNetwork.get_elevation(px, pz)

					# Building body embedded 2m into slope so zero floating corners
					var body_size := Vector3(w, h + 2.0, d)
					var body_pos := Vector3(px, py + h * 0.5 - 1.0, pz)
					_queue_box(batches, f_key, b_mat, body_size, body_pos)
					_add_box_collider(col_body, body_size, body_pos)
					# Glowing window strip band (emissive at night)
					var strip_h := h * 0.68
					_queue_box(batches, w_key, w_mat, Vector3(w + 0.25, strip_h, d * 0.76), Vector3(px, py + h * 0.55, pz))
					_queue_box(batches, w_key, w_mat, Vector3(w * 0.76, strip_h, d + 0.25), Vector3(px, py + h * 0.55, pz))
					# Roof cornice
					_queue_box(batches, "roof_dark", roof_mat, Vector3(w + 0.7, 0.9, d + 0.7), Vector3(px, py + h + 0.35, pz))

	_flush_box_batches(buildings_root, batches)


func _build_park_block(block_batches: Dictionary, prop_batches: Dictionary, poplar_crowns: Array[Transform3D], cx: float, cz: float, w: float, d: float, park_mat: Material, trunk_mat: Material) -> void:
	var py := RoadNetwork.get_elevation(cx, cz)
	var slope_deg := rad_to_deg(RoadNetwork.get_slope_angle_x())
	_queue_box(block_batches, "park_lawn", park_mat, Vector3(w, 0.25, d), Vector3(cx, py + 0.08, cz), Vector3(slope_deg, 0.0, 0.0))
	for _i in range(10):
		var tx := cx + _rng.randf_range(-w * 0.42, w * 0.42)
		var tz := cz + _rng.randf_range(-d * 0.42, d * 0.42)
		var ty := RoadNetwork.get_elevation(tx, tz)
		_place_poplar_tree(prop_batches, poplar_crowns, Vector3(tx, ty, tz), trunk_mat)


func _overlaps_landmark(x: float, z: float) -> bool:
	# Hotel Kazakhstan zone
	if Vector2(x - 294.0, z + 18.0).length() < 66.0:
		return true
	# Republic Square zone (between Nazarbayev Ave & Dostyk Ave, south of Satpayev)
	if absf(x - 140.0) < 88.0 and absf(z - 196.0) < 82.0:
		return true
	# Esentai Tower & Mall zone
	if Vector2(x + 245.0, z - 245.0).length() < 76.0:
		return true
	# Player spawn plaza near Hotel Kazakhstan
	if Vector2(x - 262.0, z + 52.0).length() < 34.0:
		return true
	# СТО Pay'n'Spray service bays
	if Vector2(x - 274.0, z + 252.0).length() < 26.0:
		return true
	if Vector2(x + 128.0, z - 92.0).length() < 26.0:
		return true
	return false


func _near_ew_road(z: float, margin: float) -> bool:
	for ew in RoadNetwork.EW_AVENUES:
		if absf(z - float(ew["z"])) < float(ew["width"]) * 0.5 + margin:
			return true
	return false


func _near_ns_road(x: float, margin: float) -> bool:
	for ns in RoadNetwork.NS_AVENUES:
		if absf(x - float(ns["x"])) < float(ns["width"]) * 0.5 + margin:
			return true
	return false
