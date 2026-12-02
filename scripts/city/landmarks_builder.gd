class_name LandmarksBuilder
extends Node3D

var _unit_box_mesh: BoxMesh = null


func build_all() -> void:
	_unit_box_mesh = BoxMesh.new()
	_unit_box_mesh.size = Vector3.ONE
	_build_hotel_kazakhstan(Vector3(294.0, RoadNetwork.get_elevation(294.0, -18.0), -18.0))
	_build_republic_square(Vector3(140.0, RoadNetwork.get_elevation(140.0, 196.0), 196.0))
	_build_esentai_complex(Vector3(-245.0, RoadNetwork.get_elevation(-245.0, 245.0), 245.0))
	_build_esentai_river()
	_build_trans_ili_alatau_mountains()
	_build_kok_tobe_tower()


func _make_xform(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scale_vec: Vector3 = Vector3.ONE) -> Transform3D:
	var rot_rad := Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))
	return Transform3D(Basis.from_euler(rot_rad) * Basis.from_scale(scale_vec), pos)


func _add_multimesh(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, xforms: Array[Transform3D]) -> MultiMeshInstance3D:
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


func _add_box_collider(body: StaticBody3D, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = pos
	col.rotation_degrees = rot_deg
	body.add_child(col)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, with_collision: bool = true, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)

	if with_collision:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos
		body.rotation_degrees = rot_deg
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		parent.add_child(body)
	return mi


func _add_cyl(parent: Node3D, top_r: float, bot_r: float, height: float, radial_segs: int, pos: Vector3, mat: Material, with_collision: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bot_r
	cyl.height = height
	cyl.radial_segments = radial_segs
	mi.mesh = cyl
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)

	if with_collision:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = maxf(top_r, bot_r)
		shape.height = height
		col.shape = shape
		body.add_child(col)
		parent.add_child(body)
	return mi


## 1. Гостиница «Казахстан» — культовый овальный небоскрёб с золотой короной (Достык × Абая)
func _build_hotel_kazakhstan(origin: Vector3) -> void:
	var root := Node3D.new()
	root.name = "HotelKazakhstan"
	root.position = origin
	add_child(root)

	var cream_mat := MaterialPalette.get_mat("kz_cream", Color(0.88, 0.83, 0.72), 0.72)
	var dark_stone := MaterialPalette.get_mat("kz_base", Color(0.32, 0.31, 0.30), 0.85)
	var win_mat := MaterialPalette.get_night_emissive_mat("kz_windows", Color(0.24, 0.34, 0.44), Color(1.0, 0.86, 0.52), 1.4, 0.25, 0.35)
	var gold_mat := MaterialPalette.get_night_emissive_mat("kz_gold_crown", Color(0.95, 0.76, 0.18), Color(1.0, 0.78, 0.22), 2.2, 0.25, 0.75)

	# Stylized entrance podium & granite terrace
	_add_box(root, Vector3(44.0, 7.0, 32.0), Vector3(0.0, 1.5, 0.0), dark_stone, true)
	_add_box(root, Vector3(36.0, 4.0, 24.0), Vector3(0.0, 6.5, 0.0), cream_mat, true)

	# Oval core tower (26 stylized floors, ~66m tall)
	var tower_h := 66.0
	var core_mi := _add_cyl(root, 13.0, 13.0, tower_h, 16, Vector3(0.0, 8.0 + tower_h * 0.5, 0.0), win_mat, false)
	core_mi.scale = Vector3(1.45, 1.0, 0.85)
	var oval_body := StaticBody3D.new()
	oval_body.collision_layer = 1
	oval_body.collision_mask = 0
	oval_body.position = Vector3(0.0, 8.0 + tower_h * 0.5, 0.0)
	var oval_col := CollisionShape3D.new()
	var oval_poly := ConvexPolygonShape3D.new()
	var oval_pts := PackedVector3Array()
	for i in range(16):
		var ang := float(i) * TAU / 16.0
		var ox := cos(ang) * (13.0 * 1.45)
		var oz := sin(ang) * (13.0 * 0.85)
		oval_pts.append(Vector3(ox, -tower_h * 0.5, oz))
		oval_pts.append(Vector3(ox, tower_h * 0.5, oz))
	oval_poly.points = oval_pts
	oval_col.shape = oval_poly
	oval_body.add_child(oval_col)
	root.add_child(oval_body)

	# Vertical concrete ribs giving the iconic fluted facade silhouette (batched)
	var rib_mesh := BoxMesh.new()
	rib_mesh.size = Vector3(1.7, tower_h + 1.5, 1.7)
	var rib_xforms: Array[Transform3D] = []
	for i in range(16):
		var ang := float(i) * TAU / 16.0
		var rx := cos(ang) * 19.2
		var rz := sin(ang) * 11.4
		rib_xforms.append(_make_xform(Vector3(rx, 8.0 + tower_h * 0.5, rz), Vector3(0.0, -rad_to_deg(ang), 0.0)))
	_add_multimesh(root, "HotelRibs", rib_mesh, cream_mat, rib_xforms)

	# Horizontal floor bands (batched)
	var band_mesh := CylinderMesh.new()
	band_mesh.top_radius = 13.4
	band_mesh.bottom_radius = 13.4
	band_mesh.height = 0.9
	band_mesh.radial_segments = 16
	var band_xforms: Array[Transform3D] = []
	for f in range(1, 7):
		var fy := 8.0 + float(f) * 10.2
		band_xforms.append(_make_xform(Vector3(0.0, fy, 0.0), Vector3.ZERO, Vector3(1.47, 1.0, 0.88)))
	_add_multimesh(root, "HotelBands", band_mesh, cream_mat, band_xforms)

	# Upper observatory ring
	var top_y := 8.0 + tower_h
	var cap := _add_cyl(root, 14.0, 13.2, 4.2, 16, Vector3(0.0, top_y + 2.0, 0.0), cream_mat, false)
	cap.scale = Vector3(1.48, 1.0, 0.88)

	# Iconic GOLDEN CROWN (Золотая корона, teeth batched)
	var crown_ring := _add_cyl(root, 14.5, 14.0, 2.2, 16, Vector3(0.0, top_y + 5.0, 0.0), gold_mat, false)
	crown_ring.scale = Vector3(1.48, 1.0, 0.88)

	var tooth_mesh := CylinderMesh.new()
	tooth_mesh.top_radius = 0.12
	tooth_mesh.bottom_radius = 2.0
	tooth_mesh.height = 8.5
	tooth_mesh.radial_segments = 4
	var tooth_xforms: Array[Transform3D] = []
	for i in range(14):
		var ang := float(i) * TAU / 14.0
		var px := cos(ang) * 19.8
		var pz := sin(ang) * 11.8
		tooth_xforms.append(_make_xform(Vector3(px, top_y + 9.2, pz), Vector3(0.0, rad_to_deg(ang), 0.0)))
	_add_multimesh(root, "GoldenCrownTeeth", tooth_mesh, gold_mat, tooth_xforms)


## 2. Площадь Республики, Монумент Независимости и Акимат Алматы
func _build_republic_square(origin: Vector3) -> void:
	var root := Node3D.new()
	root.name = "RepublicSquare"
	root.position = origin
	add_child(root)

	var granite_mat := MaterialPalette.get_mat("rep_granite", Color(0.74, 0.66, 0.60), 0.85)
	var marble_mat := MaterialPalette.get_mat("rep_marble", Color(0.92, 0.90, 0.86), 0.65)
	var water_mat := MaterialPalette.get_mat("rep_water", Color(0.20, 0.66, 0.80), 0.15, 0.1)
	var gold_mat := MaterialPalette.get_night_emissive_mat("rep_gold", Color(0.98, 0.82, 0.24), Color(1.0, 0.85, 0.30), 2.0, 0.22, 0.8)
	var akimat_win := MaterialPalette.get_night_emissive_mat("akimat_win", Color(0.20, 0.30, 0.42), Color(0.95, 0.90, 0.72), 1.3, 0.25, 0.3)

	# Expansive granite plaza deck (sits slightly above slope, angled with slope)
	_add_box(root, Vector3(132.0, 2.4, 96.0), Vector3(0.0, -1.0, 0.0), granite_mat, true, Vector3(rad_to_deg(RoadNetwork.get_slope_angle_x()), 0.0, 0.0))

	# Монумент Независимости (Independence Monument) at north center of plaza
	var mon_z := -22.0
	_add_cyl(root, 10.5, 12.0, 2.0, 12, Vector3(0.0, 1.0, mon_z), granite_mat, true)
	_add_cyl(root, 4.5, 5.2, 3.2, 8, Vector3(0.0, 3.2, mon_z), marble_mat, true)
	# Tall cream stele (28m)
	_add_cyl(root, 1.2, 2.1, 28.0, 8, Vector3(0.0, 18.0, mon_z), marble_mat, true)
	# Golden Man (Алтын Адам) stylized crown/figure atop stele
	_add_cyl(root, 0.55, 0.95, 4.2, 8, Vector3(0.0, 33.8, mon_z), gold_mat, false)
	_add_box(root, Vector3(3.4, 0.9, 1.1), Vector3(0.0, 32.0, mon_z), gold_mat, false)

	# Semi-circular colonnade walls flanking monument
	for side: float in [-1.0, 1.0]:
		_add_box(root, Vector3(22.0, 4.5, 2.0), Vector3(side * 24.0, 2.2, mon_z + 6.0), marble_mat, true, Vector3(0.0, side * 14.0, 0.0))

	# Twin turquoise fountains
	for side: float in [-1.0, 1.0]:
		_add_box(root, Vector3(24.0, 0.9, 12.0), Vector3(side * 34.0, 0.5, 6.0), marble_mat, true)
		_add_box(root, Vector3(22.0, 0.5, 10.0), Vector3(side * 34.0, 0.85, 6.0), water_mat, false)

	# Grand Almaty Akimat building at southern edge of square (+Z)
	var ak_z := 34.0
	_add_box(root, Vector3(88.0, 22.0, 24.0), Vector3(0.0, 11.0, ak_z), marble_mat, true)
	_add_box(root, Vector3(78.0, 14.0, 24.6), Vector3(0.0, 12.0, ak_z), akimat_win, false)
	# Vertical modernist facade fins across Akimat (batched)
	var fin_mesh := BoxMesh.new()
	fin_mesh.size = Vector3(1.1, 18.0, 1.6)
	var fin_xforms: Array[Transform3D] = []
	for i in range(-8, 9):
		fin_xforms.append(_make_xform(Vector3(float(i) * 4.5, 12.0, ak_z - 12.2)))
	_add_multimesh(root, "AkimatFins", fin_mesh, marble_mat, fin_xforms)


## 3. Esentai Tower & Esentai Mall (Деловой центр на пр. Аль-Фараби)
func _build_esentai_complex(origin: Vector3) -> void:
	var root := Node3D.new()
	root.name = "EsentaiComplex"
	root.position = origin
	add_child(root)

	var glass_blue := MaterialPalette.get_night_emissive_mat("es_glass", Color(0.18, 0.36, 0.54), Color(0.55, 0.80, 1.0), 1.35, 0.15, 0.6)
	var steel_mat := MaterialPalette.get_mat("es_steel", Color(0.55, 0.60, 0.66), 0.35, 0.65)
	var plaza_mat := MaterialPalette.get_mat("es_plaza", Color(0.68, 0.70, 0.72), 0.80)
	var accent_light := MaterialPalette.get_always_emissive_mat("es_beacon", Color(0.45, 0.85, 1.0), 2.5)

	# Business promenade deck
	_add_box(root, Vector3(96.0, 2.2, 86.0), Vector3(0.0, -0.9, 0.0), plaza_mat, true, Vector3(rad_to_deg(RoadNetwork.get_slope_angle_x()), 0.0, 0.0))

	# Main Esentai Tower (tall stepped glass skyscraper, ~92m)
	_add_box(root, Vector3(28.0, 62.0, 26.0), Vector3(-16.0, 31.0, -6.0), glass_blue, true)
	# Iconic angled upper crown slices
	_add_box(root, Vector3(24.0, 18.0, 22.0), Vector3(-16.0, 70.0, -6.0), glass_blue, true)
	_add_box(root, Vector3(18.0, 16.0, 16.0), Vector3(-18.0, 82.0, -6.0), glass_blue, false, Vector3(0.0, 0.0, -14.0))
	# Structural steel exo-ribs (batched)
	var exo_mesh := BoxMesh.new()
	exo_mesh.size = Vector3(1.4, 78.0, 1.4)
	var exo_xforms: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		exo_xforms.append(_make_xform(Vector3(-16.0 + side * 14.0, 39.0, -19.2)))
		exo_xforms.append(_make_xform(Vector3(-16.0 + side * 14.0, 39.0, 7.2)))
	_add_multimesh(root, "EsentaiExoRibs", exo_mesh, steel_mat, exo_xforms)
	# Rooflight strips
	_add_box(root, Vector3(20.0, 1.0, 1.2), Vector3(-17.0, 89.0, -6.0), accent_light, false, Vector3(0.0, 0.0, -14.0))

	# Adjacent Esentai Mall (wide glossy shopping mall)
	_add_box(root, Vector3(44.0, 18.0, 36.0), Vector3(24.0, 9.0, 12.0), steel_mat, true)
	_add_box(root, Vector3(38.0, 12.0, 36.8), Vector3(24.0, 9.5, 12.0), glass_blue, false)


## 4. Русло реки Есентай вдоль западной границы делового центра
func _build_esentai_river() -> void:
	var root := Node3D.new()
	root.name = "EsentaiRiver"
	add_child(root)

	var river_x := -356.0
	var length := 920.0
	var center_y := RoadNetwork.get_elevation(river_x, 0.0)
	var slope_deg := rad_to_deg(RoadNetwork.get_slope_angle_x())

	var water_mat := MaterialPalette.get_mat("river_water", Color(0.18, 0.56, 0.72), 0.18, 0.15)
	var bank_mat := MaterialPalette.get_mat("river_bank", Color(0.56, 0.58, 0.60), 0.88)
	var slope_rot := Vector3(slope_deg, 0.0, 0.0)

	# Water surface sits 4cm above ground (below the 6cm EW bridge asphalt)
	_add_box(root, Vector3(12.0, 0.4, length), Vector3(river_x, center_y - 0.16, 0.0), water_mat, false, slope_rot)

	# Split concrete embankments around every East-West avenue crossing (batched visual + single StaticBody3D)
	var bank_body := StaticBody3D.new()
	bank_body.name = "RiverBanksCollider"
	bank_body.collision_layer = 1
	bank_body.collision_mask = 0
	root.add_child(bank_body)
	var bank_xforms: Array[Transform3D] = []

	var gaps: Array[Vector2] = []
	for ew in RoadNetwork.EW_AVENUES:
		var ez: float = ew["z"]
		var hw: float = float(ew["width"]) * 0.5 + 1.5
		gaps.append(Vector2(ez - hw, ez + hw))
	gaps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)

	var cursor_z := -460.0
	for gap in gaps:
		if gap.x > cursor_z + 1.0:
			var seg_len := gap.x - cursor_z
			var seg_mid := (cursor_z + gap.x) * 0.5
			var seg_y := RoadNetwork.get_elevation(river_x, seg_mid)
			var seg_size := Vector3(2.2, 1.3, seg_len)
			var pos_l := Vector3(river_x - 6.8, seg_y + 0.4, seg_mid)
			var pos_r := Vector3(river_x + 6.8, seg_y + 0.4, seg_mid)
			bank_xforms.append(_make_xform(pos_l, slope_rot, seg_size))
			bank_xforms.append(_make_xform(pos_r, slope_rot, seg_size))
			_add_box_collider(bank_body, seg_size, pos_l, slope_rot)
			_add_box_collider(bank_body, seg_size, pos_r, slope_rot)
		# Bridge side guardrails along the north and south edges of the avenue crossing
		var north_y := RoadNetwork.get_elevation(river_x, gap.x)
		var south_y := RoadNetwork.get_elevation(river_x, gap.y)
		var rail_size := Vector3(15.8, 1.1, 0.8)
		var pos_n := Vector3(river_x, north_y + 0.45, gap.x - 0.4)
		var pos_s := Vector3(river_x, south_y + 0.45, gap.y + 0.4)
		bank_xforms.append(_make_xform(pos_n, slope_rot, rail_size))
		bank_xforms.append(_make_xform(pos_s, slope_rot, rail_size))
		_add_box_collider(bank_body, rail_size, pos_n, slope_rot)
		_add_box_collider(bank_body, rail_size, pos_s, slope_rot)
		cursor_z = maxf(cursor_z, gap.y)

	if cursor_z < 460.0 - 1.0:
		var seg_len := 460.0 - cursor_z
		var seg_mid := (cursor_z + 460.0) * 0.5
		var seg_y := RoadNetwork.get_elevation(river_x, seg_mid)
		var seg_size := Vector3(2.2, 1.3, seg_len)
		var pos_l := Vector3(river_x - 6.8, seg_y + 0.4, seg_mid)
		var pos_r := Vector3(river_x + 6.8, seg_y + 0.4, seg_mid)
		bank_xforms.append(_make_xform(pos_l, slope_rot, seg_size))
		bank_xforms.append(_make_xform(pos_r, slope_rot, seg_size))
		_add_box_collider(bank_body, seg_size, pos_l, slope_rot)
		_add_box_collider(bank_body, seg_size, pos_r, slope_rot)

	_add_multimesh(root, "RiverBanks", _unit_box_mesh, bank_mat, bank_xforms)


## 5. Горы Заилийского Алатау на южном горизонте (+Z)
func _build_trans_ili_alatau_mountains() -> void:
	var root := Node3D.new()
	root.name = "TransIliAlatau"
	add_child(root)

	var foothill_mat := MaterialPalette.get_mat("mt_foothill", Color(0.24, 0.37, 0.24), 0.92)
	var rock_mat := MaterialPalette.get_mat("mt_rock", Color(0.32, 0.35, 0.42), 0.90)
	var snow_mat := MaterialPalette.get_mat("mt_snow", Color(0.92, 0.96, 1.0), 0.55)

	var unit_peak := CylinderMesh.new()
	unit_peak.top_radius = 0.02
	unit_peak.bottom_radius = 1.0
	unit_peak.height = 1.0
	unit_peak.radial_segments = 6

	var rng := RandomNumberGenerator.new()
	rng.seed = 1991016 # Deterministic iconic skyline every run!

	# Front green foothills (Kok-Tobe / Medeu ridge silhouette, batched into 1 draw call)
	var foothill_xforms: Array[Transform3D] = []
	for i in range(18):
		var mx := lerpf(-1300.0, 1300.0, float(i) / 17.0) + rng.randf_range(-40.0, 40.0)
		var mz := rng.randf_range(620.0, 760.0)
		var mh := rng.randf_range(95.0, 175.0)
		var mr := rng.randf_range(135.0, 210.0)
		var rot := Vector3(0.0, fmod(mx * 0.37, 60.0), 0.0)
		foothill_xforms.append(_make_xform(Vector3(mx, 10.0 + mh * 0.5 - 12.0, mz), rot, Vector3(mr, mh, mr)))
	_add_multimesh(root, "FoothillPeaks", unit_peak, foothill_mat, foothill_xforms)

	# Massive rocky snow-capped Alatau main ridge (Большой Алматинский пик / Талгар, 2 draw calls)
	var rock_xforms: Array[Transform3D] = []
	var snow_xforms: Array[Transform3D] = []
	for i in range(22):
		var mx := lerpf(-1800.0, 1800.0, float(i) / 21.0) + rng.randf_range(-50.0, 50.0)
		var mz := rng.randf_range(860.0, 1280.0)
		var mh := rng.randf_range(240.0, 470.0)
		var mr := rng.randf_range(185.0, 310.0)
		var rot := Vector3(0.0, fmod(mx * 0.37, 60.0), 0.0)
		rock_xforms.append(_make_xform(Vector3(mx, 12.0 + mh * 0.5 - 12.0, mz), rot, Vector3(mr, mh, mr)))
		var snow_h := mh * 0.44
		var snow_r := mr * 0.46
		snow_xforms.append(_make_xform(Vector3(mx, 12.0 + mh - snow_h * 0.5 - 11.2, mz), rot, Vector3(snow_r, snow_h, snow_r)))
	_add_multimesh(root, "AlatauRockPeaks", unit_peak, rock_mat, rock_xforms)
	_add_multimesh(root, "AlatauSnowCaps", unit_peak, snow_mat, snow_xforms)


## 6. Телебашня «Кок-Тобе» на восточном предгорье Алматы (знаковый силуэт города)
func _build_kok_tobe_tower() -> void:
	var root := Node3D.new()
	root.name = "KokTobeTower"
	root.position = Vector3(440.0, 128.0, 665.0)
	add_child(root)

	var white_mat := MaterialPalette.get_mat("kt_white", Color(0.93, 0.94, 0.96), 0.55, 0.25)
	var red_mat := MaterialPalette.get_mat("kt_red", Color(0.86, 0.20, 0.18), 0.50, 0.20)
	var deck_mat := MaterialPalette.get_night_emissive_mat("kt_deck", Color(0.80, 0.85, 0.90), Color(0.95, 0.88, 0.65), 1.6, 0.3, 0.4)
	var beacon_mat := MaterialPalette.get_always_emissive_mat("kt_beacon", Color(1.0, 0.14, 0.12), 4.5)

	# Concrete pedestal base + iconic tapered white & red TV tower shaft (~185m tall)
	_add_cyl(root, 12.0, 18.0, 26.0, 8, Vector3(0.0, 13.0, 0.0), white_mat, false)
	_add_cyl(root, 5.2, 10.5, 92.0, 8, Vector3(0.0, 72.0, 0.0), white_mat, false)
	# Twin observation decks (iconic Almaty Kok-Tobe profile)
	_add_cyl(root, 14.5, 12.5, 11.0, 12, Vector3(0.0, 118.0, 0.0), deck_mat, false)
	_add_cyl(root, 11.0, 10.0, 8.5, 12, Vector3(0.0, 132.0, 0.0), red_mat, false)
	# Red/white upper antenna needle + bright glowing aviation beacon
	_add_cyl(root, 1.0, 4.2, 62.0, 8, Vector3(0.0, 166.0, 0.0), red_mat, false)
	_add_cyl(root, 2.2, 2.2, 4.2, 8, Vector3(0.0, 199.0, 0.0), beacon_mat, false)

