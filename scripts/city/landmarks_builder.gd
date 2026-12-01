class_name LandmarksBuilder
extends Node3D


func build_all() -> void:
	_build_hotel_kazakhstan(Vector3(294.0, RoadNetwork.get_elevation(294.0, -18.0), -18.0))
	_build_republic_square(Vector3(140.0, RoadNetwork.get_elevation(140.0, 196.0), 196.0))
	_build_esentai_complex(Vector3(-245.0, RoadNetwork.get_elevation(-245.0, 245.0), 245.0))
	_build_esentai_river()
	_build_trans_ili_alatau_mountains()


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

	# Vertical concrete ribs giving the iconic fluted facade silhouette
	for i in range(16):
		var ang := float(i) * TAU / 16.0
		var rx := cos(ang) * 19.2
		var rz := sin(ang) * 11.4
		_add_box(root, Vector3(1.7, tower_h + 1.5, 1.7), Vector3(rx, 8.0 + tower_h * 0.5, rz), cream_mat, false, Vector3(0.0, -rad_to_deg(ang), 0.0))

	# Horizontal floor bands
	for f in range(1, 7):
		var fy := 8.0 + float(f) * 10.2
		var band := _add_cyl(root, 13.4, 13.4, 0.9, 16, Vector3(0.0, fy, 0.0), cream_mat, false)
		band.scale = Vector3(1.47, 1.0, 0.88)

	# Upper observatory ring
	var top_y := 8.0 + tower_h
	var cap := _add_cyl(root, 14.0, 13.2, 4.2, 16, Vector3(0.0, top_y + 2.0, 0.0), cream_mat, false)
	cap.scale = Vector3(1.48, 1.0, 0.88)

	# Iconic GOLDEN CROWN (Золотая корона)
	var crown_ring := _add_cyl(root, 14.5, 14.0, 2.2, 16, Vector3(0.0, top_y + 5.0, 0.0), gold_mat, false)
	crown_ring.scale = Vector3(1.48, 1.0, 0.88)

	for i in range(14):
		var ang := float(i) * TAU / 14.0
		var px := cos(ang) * 19.8
		var pz := sin(ang) * 11.8
		var tooth := MeshInstance3D.new()
		var prism := CylinderMesh.new()
		prism.top_radius = 0.12
		prism.bottom_radius = 2.0
		prism.height = 8.5
		prism.radial_segments = 4
		tooth.mesh = prism
		tooth.material_override = gold_mat
		tooth.position = Vector3(px, top_y + 9.2, pz)
		tooth.rotation_degrees = Vector3(0.0, rad_to_deg(ang), 0.0)
		root.add_child(tooth)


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
	# Vertical modernist facade fins across Akimat
	for i in range(-8, 9):
		_add_box(root, Vector3(1.1, 18.0, 1.6), Vector3(float(i) * 4.5, 12.0, ak_z - 12.2), marble_mat, false)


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
	# Structural diagonal steel exo-ribs
	for side: float in [-1.0, 1.0]:
		_add_box(root, Vector3(1.4, 78.0, 1.4), Vector3(-16.0 + side * 14.0, 39.0, -19.2), steel_mat, false)
		_add_box(root, Vector3(1.4, 78.0, 1.4), Vector3(-16.0 + side * 14.0, 39.0, 7.2), steel_mat, false)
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

	# Split concrete embankments around every East-West avenue crossing so roads are not walled off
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
			_add_box(root, Vector3(2.2, 1.3, seg_len), Vector3(river_x - 6.8, seg_y + 0.4, seg_mid), bank_mat, true, slope_rot)
			_add_box(root, Vector3(2.2, 1.3, seg_len), Vector3(river_x + 6.8, seg_y + 0.4, seg_mid), bank_mat, true, slope_rot)
		# Bridge side guardrails along the north and south edges of the avenue crossing
		var north_y := RoadNetwork.get_elevation(river_x, gap.x)
		var south_y := RoadNetwork.get_elevation(river_x, gap.y)
		_add_box(root, Vector3(15.8, 1.1, 0.8), Vector3(river_x, north_y + 0.45, gap.x - 0.4), bank_mat, true, slope_rot)
		_add_box(root, Vector3(15.8, 1.1, 0.8), Vector3(river_x, south_y + 0.45, gap.y + 0.4), bank_mat, true, slope_rot)
		cursor_z = maxf(cursor_z, gap.y)

	if cursor_z < 460.0 - 1.0:
		var seg_len := 460.0 - cursor_z
		var seg_mid := (cursor_z + 460.0) * 0.5
		var seg_y := RoadNetwork.get_elevation(river_x, seg_mid)
		_add_box(root, Vector3(2.2, 1.3, seg_len), Vector3(river_x - 6.8, seg_y + 0.4, seg_mid), bank_mat, true, slope_rot)
		_add_box(root, Vector3(2.2, 1.3, seg_len), Vector3(river_x + 6.8, seg_y + 0.4, seg_mid), bank_mat, true, slope_rot)


## 5. Горы Заилийского Алатау на южном горизонте (+Z)
func _build_trans_ili_alatau_mountains() -> void:
	var root := Node3D.new()
	root.name = "TransIliAlatau"
	add_child(root)

	var foothill_mat := MaterialPalette.get_mat("mt_foothill", Color(0.24, 0.37, 0.24), 0.92)
	var rock_mat := MaterialPalette.get_mat("mt_rock", Color(0.32, 0.35, 0.42), 0.90)
	var snow_mat := MaterialPalette.get_mat("mt_snow", Color(0.92, 0.96, 1.0), 0.55)

	var rng := RandomNumberGenerator.new()
	rng.seed = 1991016 # Deterministic iconic skyline every run!

	# Front green foothills (Kok-Tobe / Medeu ridge silhouette)
	for i in range(18):
		var mx := lerpf(-1300.0, 1300.0, float(i) / 17.0) + rng.randf_range(-40.0, 40.0)
		var mz := rng.randf_range(620.0, 760.0)
		var mh := rng.randf_range(95.0, 175.0)
		var mr := rng.randf_range(135.0, 210.0)
		_add_mountain_peak(root, Vector3(mx, 10.0, mz), mr, mh, foothill_mat, snow_mat, false)

	# Massive rocky snow-capped Alatau main ridge (Большой Алматинский пик / Талгар)
	for i in range(22):
		var mx := lerpf(-1800.0, 1800.0, float(i) / 21.0) + rng.randf_range(-50.0, 50.0)
		var mz := rng.randf_range(860.0, 1280.0)
		var mh := rng.randf_range(240.0, 470.0)
		var mr := rng.randf_range(185.0, 310.0)
		_add_mountain_peak(root, Vector3(mx, 12.0, mz), mr, mh, rock_mat, snow_mat, true)


func _add_mountain_peak(parent: Node3D, base_pos: Vector3, radius: float, height: float, body_mat: Material, snow_mat: Material, with_snow: bool) -> void:
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 4.0
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 6
	cone.mesh = cm
	cone.material_override = body_mat
	cone.position = base_pos + Vector3(0.0, height * 0.5 - 12.0, 0.0)
	cone.rotation_degrees = Vector3(0.0, fmod(base_pos.x * 0.37, 60.0), 0.0)
	parent.add_child(cone)

	if with_snow:
		var snow_h := height * 0.44
		var snow := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 3.5
		sm.bottom_radius = radius * 0.46
		sm.height = snow_h
		sm.radial_segments = 6
		snow.mesh = sm
		snow.material_override = snow_mat
		snow.position = base_pos + Vector3(0.0, height - snow_h * 0.5 - 11.2, 0.0)
		snow.rotation_degrees = cone.rotation_degrees
		parent.add_child(snow)
