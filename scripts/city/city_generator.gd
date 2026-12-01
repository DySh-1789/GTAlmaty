class_name CityGenerator
extends Node3D

var _rng := RandomNumberGenerator.new()


func build_city() -> void:
	_rng.seed = 20260727
	_build_ground_and_perimeter()
	_build_roads_and_markings()
	_build_aryks_and_streetlamps()
	_build_city_blocks()


func _add_mesh_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, add_collider: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)

	if add_collider:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = pos
		sb.rotation_degrees = rot_deg
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		sb.add_child(cs)
		parent.add_child(sb)
	return mi


func _build_ground_and_perimeter() -> void:
	var slope_deg := rad_to_deg(RoadNetwork.get_slope_angle_x())
	var center_y := RoadNetwork.get_elevation(0.0, 0.0)

	# Main tilted Almaty ground plane (exact slope matches RoadNetwork.get_elevation!)
	var ground_mat := MaterialPalette.get_mat("ground_concrete", Color(0.56, 0.57, 0.55), 0.92)
	var ground_size := Vector3(1100.0, 4.0, 1100.0)
	_add_mesh_box(self, ground_size, Vector3(0.0, center_y - 2.0, 0.0), ground_mat, Vector3(slope_deg, 0.0, 0.0), true)

	# Green surrounding foothills skirt outside playable boundary
	var grass_mat := MaterialPalette.get_mat("outer_grass", Color(0.32, 0.46, 0.27), 0.95)
	_add_mesh_box(self, Vector3(3400.0, 2.0, 3400.0), Vector3(0.0, center_y - 3.6, 200.0), grass_mat, Vector3(slope_deg, 0.0, 0.0), false)

	# Low perimeter guardrails at edges of playable city (+/- 465m) so cars don't fall off
	var wall_mat := MaterialPalette.get_mat("perimeter_wall", Color(0.45, 0.47, 0.50), 0.85)
	var limit := RoadNetwork.CITY_HALF_SIZE + 8.0
	_add_mesh_box(self, Vector3(limit * 2.0, 3.0, 2.0), Vector3(0.0, RoadNetwork.get_elevation(0.0, -limit) + 1.0, -limit), wall_mat, Vector3.ZERO, true)
	_add_mesh_box(self, Vector3(limit * 2.0, 3.0, 2.0), Vector3(0.0, RoadNetwork.get_elevation(0.0, limit) + 1.0, limit), wall_mat, Vector3.ZERO, true)
	_add_mesh_box(self, Vector3(2.0, 3.0, limit * 2.0), Vector3(-limit, center_y + 1.0, 0.0), wall_mat, Vector3(slope_deg, 0.0, 0.0), true)
	_add_mesh_box(self, Vector3(2.0, 3.0, limit * 2.0), Vector3(limit, center_y + 1.0, 0.0), wall_mat, Vector3(slope_deg, 0.0, 0.0), true)


func _build_roads_and_markings() -> void:
	var roads_root := Node3D.new()
	roads_root.name = "Roads"
	add_child(roads_root)

	var asphalt_mat := MaterialPalette.get_mat("asphalt", Color(0.17, 0.18, 0.20), 0.90)
	var line_yellow := MaterialPalette.get_mat("line_yellow", Color(0.95, 0.78, 0.20), 0.65)
	var line_white := MaterialPalette.get_mat("line_white", Color(0.90, 0.90, 0.90), 0.65)
	var median_mat := MaterialPalette.get_mat("median_green", Color(0.24, 0.50, 0.26), 0.88)

	var slope_deg := rad_to_deg(RoadNetwork.get_slope_angle_x())
	var span := RoadNetwork.CITY_HALF_SIZE * 2.0

	# East-West Avenues (tilted along mountain slope so southern lanes never sink below ground)
	var slope_rot := Vector3(slope_deg, 0.0, 0.0)
	for ew in RoadNetwork.EW_AVENUES:
		var z: float = ew["z"]
		var w: float = ew["width"]
		var y := RoadNetwork.get_elevation(0.0, z)
		_add_mesh_box(roads_root, Vector3(span, 0.08, w), Vector3(0.0, y + 0.02, z), asphalt_mat, slope_rot)
		# Double yellow centerline
		var y_c_north := RoadNetwork.get_elevation(0.0, z - 0.22)
		var y_c_south := RoadNetwork.get_elevation(0.0, z + 0.22)
		_add_mesh_box(roads_root, Vector3(span, 0.09, 0.24), Vector3(0.0, y_c_north + 0.03, z - 0.22), line_yellow, slope_rot)
		_add_mesh_box(roads_root, Vector3(span, 0.09, 0.24), Vector3(0.0, y_c_south + 0.03, z + 0.22), line_yellow, slope_rot)
		# Al-Farabi signature wide boulevard divider
		if ew["id"] == "al_farabi":
			_add_mesh_box(roads_root, Vector3(span, 0.30, 2.0), Vector3(0.0, y + 0.14, z), median_mat, slope_rot)

		# Dashed white lane lines
		var z_lane_n := z - w * 0.25
		var z_lane_s := z + w * 0.25
		var y_lane_n := RoadNetwork.get_elevation(0.0, z_lane_n)
		var y_lane_s := RoadNetwork.get_elevation(0.0, z_lane_s)
		for dx in range(-440, 441, 22):
			_add_mesh_box(roads_root, Vector3(7.0, 0.09, 0.18), Vector3(float(dx), y_lane_n + 0.03, z_lane_n), line_white, slope_rot)
			_add_mesh_box(roads_root, Vector3(7.0, 0.09, 0.18), Vector3(float(dx), y_lane_s + 0.03, z_lane_s), line_white, slope_rot)

	# North-South Avenues (tilted along mountain slope)
	var center_y := RoadNetwork.get_elevation(0.0, 0.0)
	for ns in RoadNetwork.NS_AVENUES:
		var x: float = ns["x"]
		var w: float = ns["width"]
		_add_mesh_box(roads_root, Vector3(w, 0.08, span), Vector3(x, center_y + 0.03, 0.0), asphalt_mat, slope_rot)
		_add_mesh_box(roads_root, Vector3(0.24, 0.09, span), Vector3(x - 0.22, center_y + 0.04, 0.0), line_yellow, slope_rot)
		_add_mesh_box(roads_root, Vector3(0.24, 0.09, span), Vector3(x + 0.22, center_y + 0.04, 0.0), line_yellow, slope_rot)

	# Crosswalk zebra stripes at every intersection
	for ew in RoadNetwork.EW_AVENUES:
		for ns in RoadNetwork.NS_AVENUES:
			var ix: float = ns["x"]
			var iz: float = ew["z"]
			var ns_w: float = ns["width"]
			for s in range(-3, 4):
				var sz := iz + float(s) * 2.2
				var sy := RoadNetwork.get_elevation(ix, sz)
				_add_mesh_box(roads_root, Vector3(3.2, 0.09, 0.85), Vector3(ix - ns_w * 0.5 - 2.4, sy + 0.05, sz), line_white, slope_rot)
				_add_mesh_box(roads_root, Vector3(3.2, 0.09, 0.85), Vector3(ix + ns_w * 0.5 + 2.4, sy + 0.05, sz), line_white, slope_rot)


func _build_aryks_and_streetlamps() -> void:
	var props_root := Node3D.new()
	props_root.name = "AlmatyStreetProps"
	add_child(props_root)

	var aryk_concrete := MaterialPalette.get_mat("aryk_concrete", Color(0.62, 0.64, 0.65), 0.85)
	var aryk_water := MaterialPalette.get_mat("aryk_water", Color(0.22, 0.58, 0.72), 0.2)
	var pole_mat := MaterialPalette.get_mat("lamp_pole", Color(0.24, 0.26, 0.30), 0.6, 0.4)
	var bulb_mat := MaterialPalette.get_night_emissive_mat("lamp_bulb", Color(0.95, 0.92, 0.82), Color(1.0, 0.85, 0.52), 2.8, 0.2)
	var trunk_mat := MaterialPalette.get_mat("poplar_trunk", Color(0.38, 0.29, 0.22), 0.95)
	var leaf_mat := MaterialPalette.get_mat("poplar_leaf", Color(0.20, 0.48, 0.23), 0.88)

	# Iconic Almaty арыки (concrete irrigation channels) + poplar trees + lamps along Dostyk & Abay
	var slope_deg := rad_to_deg(RoadNetwork.get_slope_angle_x())
	var center_y := RoadNetwork.get_elevation(0.0, 0.0)
	for side: float in [-1.0, 1.0]:
		var ax := 240.0 + side * 13.8
		_add_mesh_box(props_root, Vector3(1.1, 0.22, 860.0), Vector3(ax, center_y + 0.05, 0.0), aryk_concrete, Vector3(slope_deg, 0.0, 0.0))
		_add_mesh_box(props_root, Vector3(0.55, 0.24, 860.0), Vector3(ax, center_y + 0.06, 0.0), aryk_water, Vector3(slope_deg, 0.0, 0.0))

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
					_place_streetlamp(props_root, Vector3(px, py, zf), -side, pole_mat, bulb_mat)
				else:
					_place_poplar_tree(props_root, Vector3(px + side * 1.4, py, zf), trunk_mat, leaf_mat)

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
					_place_streetlamp(props_root, Vector3(xf, py, pz), 0.0, pole_mat, bulb_mat)
				else:
					_place_poplar_tree(props_root, Vector3(xf, py, pz + side * 1.5), trunk_mat, leaf_mat)


func _place_streetlamp(parent: Node3D, pos: Vector3, arm_dir_x: float, pole_mat: Material, bulb_mat: Material) -> void:
	_add_mesh_box(parent, Vector3(0.28, 8.2, 0.28), pos + Vector3(0.0, 4.1, 0.0), pole_mat)
	_add_mesh_box(parent, Vector3(1.8 if arm_dir_x != 0.0 else 0.5, 0.22, 0.5 if arm_dir_x != 0.0 else 1.8), pos + Vector3(arm_dir_x * 0.8, 8.2, 0.0), pole_mat)
	_add_mesh_box(parent, Vector3(0.55, 0.22, 0.55), pos + Vector3(arm_dir_x * 1.5, 8.05, 0.0), bulb_mat)


func _place_poplar_tree(parent: Node3D, pos: Vector3, trunk_mat: Material, leaf_mat: Material) -> void:
	var h := _rng.randf_range(8.5, 13.5)
	_add_mesh_box(parent, Vector3(0.55, 3.2, 0.55), pos + Vector3(0.0, 1.6, 0.0), trunk_mat)
	var crown := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.45
	cyl.bottom_radius = 2.1
	cyl.height = h
	cyl.radial_segments = 6
	crown.mesh = cyl
	crown.material_override = leaf_mat
	crown.position = pos + Vector3(0.0, 3.0 + h * 0.5, 0.0)
	parent.add_child(crown)


func _build_city_blocks() -> void:
	var buildings_root := Node3D.new()
	buildings_root.name = "CityBlocks"
	add_child(buildings_root)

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
	var leaf_mat := MaterialPalette.get_mat("poplar_leaf", Color(0.20, 0.48, 0.23), 0.88)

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
				_build_park_block(buildings_root, cx, cz, bw * 0.75, bd * 0.75, park_mat, trunk_mat, leaf_mat)
				continue

			# Make a couple of central blocks leafy Almaty parks
			if (bx == 2 and bz == 1) or (bx == 4 and bz == 3):
				_build_park_block(buildings_root, cx, cz, bw * 0.88, bd * 0.88, park_mat, trunk_mat, leaf_mat)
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
					var b_mat := MaterialPalette.get_mat("facade_%d" % col_idx, facade_colors[col_idx], 0.80)
					var w_mat := win_cool if is_business else win_warm
					var py := RoadNetwork.get_elevation(px, pz)

					# Building body embedded 2m into slope so zero floating corners
					_add_mesh_box(buildings_root, Vector3(w, h + 2.0, d), Vector3(px, py + h * 0.5 - 1.0, pz), b_mat, Vector3.ZERO, true)
					# Glowing window strip band (emissive at night)
					var strip_h := h * 0.68
					_add_mesh_box(buildings_root, Vector3(w + 0.25, strip_h, d * 0.76), Vector3(px, py + h * 0.55, pz), w_mat)
					_add_mesh_box(buildings_root, Vector3(w * 0.76, strip_h, d + 0.25), Vector3(px, py + h * 0.55, pz), w_mat)
					# Roof cornice
					_add_mesh_box(buildings_root, Vector3(w + 0.7, 0.9, d + 0.7), Vector3(px, py + h + 0.35, pz), roof_mat)


func _build_park_block(parent: Node3D, cx: float, cz: float, w: float, d: float, park_mat: Material, trunk_mat: Material, leaf_mat: Material) -> void:
	var py := RoadNetwork.get_elevation(cx, cz)
	var slope_deg := rad_to_deg(RoadNetwork.get_slope_angle_x())
	_add_mesh_box(parent, Vector3(w, 0.25, d), Vector3(cx, py + 0.08, cz), park_mat, Vector3(slope_deg, 0.0, 0.0))
	for _i in range(10):
		var tx := cx + _rng.randf_range(-w * 0.42, w * 0.42)
		var tz := cz + _rng.randf_range(-d * 0.42, d * 0.42)
		var ty := RoadNetwork.get_elevation(tx, tz)
		_place_poplar_tree(parent, Vector3(tx, ty, tz), trunk_mat, leaf_mat)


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
