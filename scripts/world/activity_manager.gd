class_name ActivityManager
extends Node3D

enum MissionType {
	NONE,
	TAXI,
	RACE,
}

const SERVICE_BAYS: Array[Dictionary] = [
	{"id": "sto_dostyk", "name": "СТО «Достык Сервис»", "pos": Vector3(274.0, 0.0, -252.0)},
	{"id": "sto_seifullin", "name": "СТО «Сейфуллин Авто»", "pos": Vector3(-128.0, 0.0, 92.0)},
]

const TAXI_START_POS := Vector3(262.0, 0.0, -30.0)
const RACE_START_POS := Vector3(-200.0, 0.0, 294.0)

const TAXI_DESTINATIONS: Array[Dictionary] = [
	{"name": "Гостиница «Казахстан»", "pos": Vector3(254.0, 0.0, -48.0)},
	{"name": "Площадь Республики", "pos": Vector3(140.0, 0.0, 148.0)},
	{"name": "Esentai Tower", "pos": Vector3(-214.0, 0.0, 294.0)},
	{"name": "пр. Абая × пр. Сейфуллина", "pos": Vector3(-160.0, 0.0, -80.0)},
	{"name": "ул. Толе би × пр. Назарбаева", "pos": Vector3(40.0, 0.0, -280.0)},
	{"name": "ул. Толе би × пр. Достык", "pos": Vector3(240.0, 0.0, -280.0)},
	{"name": "пр. Аль-Фараби × пр. Назарбаева", "pos": Vector3(40.0, 0.0, 320.0)},
	{"name": "пр. Аль-Фараби × пр. Достык", "pos": Vector3(240.0, 0.0, 320.0)},
	{"name": "ул. Сатпаева × ул. Жарокова", "pos": Vector3(-320.0, 0.0, 120.0)},
	{"name": "ул. Толе би × пр. Сейфуллина", "pos": Vector3(-160.0, 0.0, -280.0)},
]

const RACE_CHECKPOINTS: Array[Dictionary] = [
	{"name": "Аль-Фараби × Назарбаева", "pos": Vector3(40.0, 0.0, 320.0)},
	{"name": "Аль-Фараби × Достык", "pos": Vector3(240.0, 0.0, 320.0)},
	{"name": "Достык × Сатпаева", "pos": Vector3(240.0, 0.0, 120.0)},
	{"name": "Достык × Абая", "pos": Vector3(240.0, 0.0, -80.0)},
	{"name": "Абая × Назарбаева", "pos": Vector3(40.0, 0.0, -80.0)},
	{"name": "Финиш: Площадь Республики", "pos": Vector3(140.0, 0.0, 148.0)},
]

const MEDKIT_SPOTS: Array[Vector3] = [
	Vector3(272.0, 0.0, -44.0),
	Vector3(122.0, 0.0, 152.0),
	Vector3(-236.0, 0.0, 286.0),
]

const RAMP_SPECS: Array[Dictionary] = [
	{"pos": Vector3(198.0, 0.0, 178.0), "yaw_deg": 0.0},
	{"pos": Vector3(-60.0, 0.0, -180.0), "yaw_deg": 180.0},
	{"pos": Vector3(325.0, 0.0, 210.0), "yaw_deg": 90.0},
]

var active_mission: int = MissionType.NONE
var active_target_pos: Vector3 = Vector3.ZERO
var active_target_name: String = ""
var mission_time_left: float = 0.0
var race_elapsed: float = 0.0
var race_checkpoint_idx: int = 0
var taxi_streak: int = 0
var _last_taxi_dest_idx: int = -1

var _target_beacon: Node3D = null
var _target_beacon_mat: StandardMaterial3D = null
var _taxi_start_beacon: Node3D = null
var _race_start_beacon: Node3D = null
var _medkits: Array[Dictionary] = []
var _sto_cooldowns: Dictionary = {}
var _anim_time: float = 0.0
var _hud_emit_timer: float = 0.0


func _ready() -> void:
	name = "ActivityManager"
	GameState.activity_manager = self
	_build_service_bays()
	_build_start_beacons()
	_build_active_target_beacon()
	_build_medkits()
	_build_stunt_ramps()
	_emit_mission_state()


func _process(delta: float) -> void:
	_anim_time += delta

	# Press J while driving to start or end Almaty Taxi / Delivery shift
	if Input.is_action_just_pressed("mission_toggle") and GameState.play_mode == GameState.PlayMode.DRIVING:
		if active_mission == MissionType.NONE:
			start_taxi_mission()
		else:
			cancel_active_mission(true)

	# Animate beacons & medkits
	_animate_visuals(delta)

	if GameState.play_mode == GameState.PlayMode.BUSTED:
		return

	var ppos := GameState.get_player_world_position()
	var is_driving := (GameState.play_mode == GameState.PlayMode.DRIVING and GameState.current_vehicle != null and is_instance_valid(GameState.current_vehicle))

	# Update STO Pay'n'Spray service bays
	for sto in SERVICE_BAYS:
		var sid: String = sto["id"]
		if _sto_cooldowns.has(sid) and _sto_cooldowns[sid] > 0.0:
			_sto_cooldowns[sid] = maxf(0.0, float(_sto_cooldowns[sid]) - delta)
			continue
		if is_driving:
			var spos: Vector3 = sto["pos"]
			if Vector2(ppos.x - spos.x, ppos.z - spos.z).length() < 9.5:
				trigger_service_bay(sid)

	# Update medkits (works on foot or slowly walking by)
	for mk in _medkits:
		var cd: float = mk["cooldown"]
		var node: Node3D = mk["node"]
		if cd > 0.0:
			cd -= delta
			mk["cooldown"] = cd
			if cd <= 0.0 and is_instance_valid(node):
				node.visible = true
		elif GameState.health < GameState.max_health:
			var mpos: Vector3 = mk["pos"]
			if Vector2(ppos.x - mpos.x, ppos.z - mpos.z).length() < 3.4:
				GameState.heal_player(50.0)
				mk["cooldown"] = 25.0
				if is_instance_valid(node):
					node.visible = false
				GameState.status_banner.emit("АПТЕЧКА", "Здоровье восстановлено (+50 HP)", Color(0.36, 0.94, 0.56))

	# Check world start beacons when idle and driving
	if active_mission == MissionType.NONE and is_driving:
		if Vector2(ppos.x - TAXI_START_POS.x, ppos.z - TAXI_START_POS.z).length() < 9.0:
			start_taxi_mission()
		elif Vector2(ppos.x - RACE_START_POS.x, ppos.z - RACE_START_POS.z).length() < 11.0:
			start_race_mission()

	# Process active mission countdown & checkpoint triggers
	if active_mission != MissionType.NONE:
		mission_time_left -= delta
		if active_mission == MissionType.RACE:
			race_elapsed += delta
		if mission_time_left <= 0.0:
			var fail_title := "ЗАКАЗ ОТМЕНЁН" if active_mission == MissionType.TAXI else "ВРЕМЯ ВЫШЛО"
			cancel_active_mission(false)
			GameState.status_banner.emit(fail_title, "Время истекло · Попробуй снова!", Color(1.0, 0.42, 0.30))
			return

		var trigger_r := 13.0 if active_mission == MissionType.TAXI else 17.5
		if Vector2(ppos.x - active_target_pos.x, ppos.z - active_target_pos.z).length() <= trigger_r:
			if active_mission == MissionType.TAXI:
				complete_taxi_fare()
			elif active_mission == MissionType.RACE:
				advance_race_checkpoint()

		_hud_emit_timer += delta
		if _hud_emit_timer >= 0.12:
			_hud_emit_timer = 0.0
			_emit_mission_state()


func trigger_service_bay(bay_id: String) -> bool:
	var v := GameState.current_vehicle as BaseVehicle
	if v == null or not is_instance_valid(v):
		return false
	_sto_cooldowns[bay_id] = 7.0
	var cost := 500 if GameState.money >= 500 else 0
	if cost > 0:
		GameState.add_money(-cost, "СТО Ремонт и покраска")
	v.repair_full()
	v.repaint_random_color()
	GameState.heal_player(100.0)
	var cleared_stars := WantedManager.wanted_stars
	if cleared_stars > 0:
		WantedManager.clear_wanted()
	var sub := "Авто отремонтировано и перекрашено"
	if cleared_stars > 0:
		sub += " · Розыск (%d★) снят!" % cleared_stars
	if cost == 0:
		sub += " (в долг, брат!)"
	else:
		sub += " (-500 ₸)"
	GameState.status_banner.emit("СТО · КАК НОВАЯ!", sub, Color(0.98, 0.80, 0.24))
	return true


func start_taxi_mission() -> void:
	active_mission = MissionType.TAXI
	taxi_streak = 0
	_pick_next_taxi_destination()
	_set_start_beacons_visible(false)
	GameState.status_banner.emit(
		"АЛМАТЫ ТАКСИ · СМЕНА НАЧАТА",
		"Довези клиента: %s · [J] завершить смену" % active_target_name,
		Color(0.32, 0.95, 0.56)
	)
	_emit_mission_state()


func complete_taxi_fare() -> void:
	if active_mission != MissionType.TAXI:
		return
	taxi_streak += 1
	GameState.missions_completed += 1
	var time_bonus := int(clampf(mission_time_left * 35.0, 0.0, 1400.0))
	var streak_bonus := mini(taxi_streak - 1, 5) * 450
	var total_pay := 1800 + time_bonus + streak_bonus
	GameState.add_money(total_pay, "Алматы Такси")
	_pick_next_taxi_destination()
	GameState.status_banner.emit(
		"КЛИЕНТ ДОСТАВЛЕН! +%s ₸" % GameState.format_tenge(total_pay),
		"Серия ×%d · Следующий заказ: %s" % [taxi_streak, active_target_name],
		Color(0.36, 0.96, 0.56)
	)
	_emit_mission_state()


func start_race_mission() -> void:
	active_mission = MissionType.RACE
	race_checkpoint_idx = 0
	race_elapsed = 0.0
	mission_time_left = 75.0
	_apply_race_checkpoint()
	_set_start_beacons_visible(false)
	GameState.status_banner.emit(
		"СПРИНТ ПО АЛЬ-ФАРАБИ!",
		"Пройди все %d чекпоинтов за 75 сек · Приз: 8 000 ₸" % RACE_CHECKPOINTS.size(),
		Color(0.32, 0.86, 1.0)
	)
	_emit_mission_state()


func advance_race_checkpoint() -> void:
	if active_mission != MissionType.RACE:
		return
	race_checkpoint_idx += 1
	if race_checkpoint_idx >= RACE_CHECKPOINTS.size():
		var finish_time := race_elapsed
		var is_record := (GameState.best_race_time <= 0.0 or finish_time < GameState.best_race_time)
		if is_record:
			GameState.best_race_time = finish_time
		GameState.missions_completed += 1
		var prize := 8000 + int(clampf(mission_time_left * 60.0, 0.0, 3000.0))
		GameState.add_money(prize, "Гонка по Аль-Фараби")
		cancel_active_mission(false)
		var rec_str := " · НОВЫЙ РЕКОРД!" if is_record else ""
		GameState.status_banner.emit(
			"ФИНИШ! +%s ₸" % GameState.format_tenge(prize),
			"Время: %.1f сек%s" % [finish_time, rec_str],
			Color(0.38, 0.94, 1.0)
		)
	else:
		mission_time_left += 10.0 # Bonus time per checkpoint!
		_apply_race_checkpoint()
		_emit_mission_state()


func cancel_active_mission(show_banner: bool = true) -> void:
	var was_active := active_mission != MissionType.NONE
	active_mission = MissionType.NONE
	active_target_pos = Vector3.ZERO
	active_target_name = ""
	mission_time_left = 0.0
	taxi_streak = 0
	if _target_beacon != null:
		_target_beacon.visible = false
	_set_start_beacons_visible(true)
	if was_active and show_banner:
		GameState.status_banner.emit("ЗАДАНИЕ ЗАВЕРШЕНО", "Свободная езда по Алматы", Color(0.84, 0.88, 0.96))
	_emit_mission_state()


func get_mission_info() -> Dictionary:
	if active_mission == MissionType.NONE:
		return {"active": false}
	var ppos := GameState.get_player_world_position()
	var dist := Vector2(active_target_pos.x - ppos.x, active_target_pos.z - ppos.z).length()
	if active_mission == MissionType.TAXI:
		return {
			"active": true,
			"type": "taxi",
			"title": "АЛМАТЫ ТАКСИ (Серия ×%d)" % maxi(taxi_streak + 1, 1),
			"target_name": active_target_name,
			"target_pos": active_target_pos,
			"time_left": mission_time_left,
			"distance": dist,
			"color": Color(0.28, 0.95, 0.54),
		}
	return {
		"active": true,
		"type": "race",
		"title": "СПРИНТ · Чекпоинт %d/%d" % [race_checkpoint_idx + 1, RACE_CHECKPOINTS.size()],
		"target_name": active_target_name,
		"target_pos": active_target_pos,
		"time_left": mission_time_left,
		"distance": dist,
		"color": Color(0.30, 0.86, 1.0),
	}


func get_active_medkit_positions() -> Array[Vector3]:
	var res: Array[Vector3] = []
	for mk in _medkits:
		if float(mk["cooldown"]) <= 0.0:
			res.append(mk["pos"])
	return res


func _pick_next_taxi_destination() -> void:
	var ppos := GameState.get_player_world_position()
	var candidates: Array[int] = []
	for i in range(TAXI_DESTINATIONS.size()):
		if i == _last_taxi_dest_idx:
			continue
		var dpos: Vector3 = TAXI_DESTINATIONS[i]["pos"]
		var d := Vector2(dpos.x - ppos.x, dpos.z - ppos.z).length()
		if d >= 140.0:
			candidates.append(i)
	if candidates.is_empty():
		candidates.append((_last_taxi_dest_idx + 1) % TAXI_DESTINATIONS.size())
	var idx: int = candidates[randi() % candidates.size()]
	_last_taxi_dest_idx = idx
	var dest: Dictionary = TAXI_DESTINATIONS[idx]
	active_target_name = dest["name"]
	var dp: Vector3 = dest["pos"]
	active_target_pos = Vector3(dp.x, RoadNetwork.get_elevation(dp.x, dp.z), dp.z)
	var dist := Vector2(dp.x - ppos.x, dp.z - ppos.z).length()
	mission_time_left = clampf(26.0 + dist / 14.0, 32.0, 68.0)
	_place_target_beacon(active_target_pos, Color(0.24, 0.96, 0.52))


func _apply_race_checkpoint() -> void:
	var cp: Dictionary = RACE_CHECKPOINTS[race_checkpoint_idx]
	active_target_name = cp["name"]
	var dp: Vector3 = cp["pos"]
	active_target_pos = Vector3(dp.x, RoadNetwork.get_elevation(dp.x, dp.z), dp.z)
	_place_target_beacon(active_target_pos, Color(0.28, 0.86, 1.0))


func _place_target_beacon(pos: Vector3, col: Color) -> void:
	if _target_beacon == null:
		return
	_target_beacon.position = pos
	_target_beacon.visible = true
	if _target_beacon_mat != null:
		_target_beacon_mat.albedo_color = Color(col.r, col.g, col.b, 0.42)
		_target_beacon_mat.emission = col


func _set_start_beacons_visible(vis: bool) -> void:
	if _taxi_start_beacon != null:
		_taxi_start_beacon.visible = vis
	if _race_start_beacon != null:
		_race_start_beacon.visible = vis


func _emit_mission_state() -> void:
	GameState.mission_updated.emit(get_mission_info())


func _animate_visuals(delta: float) -> void:
	var pulse := 1.0 + 0.14 * sin(_anim_time * 4.5)
	if _target_beacon != null and _target_beacon.visible:
		_target_beacon.rotation.y += delta * 1.4
		_target_beacon.scale = Vector3(pulse, 1.0, pulse)
	if _taxi_start_beacon != null and _taxi_start_beacon.visible:
		_taxi_start_beacon.rotation.y += delta * 1.1
	if _race_start_beacon != null and _race_start_beacon.visible:
		_race_start_beacon.rotation.y -= delta * 1.2
	for mk in _medkits:
		var node: Node3D = mk["node"]
		if is_instance_valid(node) and node.visible:
			node.rotation.y += delta * 2.2
			var base_y: float = mk["base_y"]
			node.position.y = base_y + 0.22 * sin(_anim_time * 3.0)


func _create_beacon_node(pos: Vector3, col: Color, radius: float, height: float) -> Dictionary:
	var root := Node3D.new()
	root.position = Vector3(pos.x, RoadNetwork.get_elevation(pos.x, pos.z), pos.z)
	add_child(root)

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.36)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Vertical translucent beacon pillar
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.45
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 16
	beam.mesh = cyl
	beam.material_override = mat
	beam.position = Vector3(0.0, height * 0.5, 0.0)
	root.add_child(beam)

	# Solid glowing ground ring
	var ring := MeshInstance3D.new()
	var rcyl := CylinderMesh.new()
	rcyl.top_radius = radius * 1.12
	rcyl.bottom_radius = radius * 1.12
	rcyl.height = 0.28
	rcyl.radial_segments = 16
	ring.mesh = rcyl
	ring.material_override = mat
	ring.position = Vector3(0.0, 0.16, 0.0)
	root.add_child(ring)

	return {"node": root, "mat": mat}


func _build_active_target_beacon() -> void:
	var built := _create_beacon_node(Vector3.ZERO, Color(0.24, 0.96, 0.52), 5.2, 28.0)
	_target_beacon = built["node"]
	_target_beacon_mat = built["mat"]
	_target_beacon.visible = false


func _build_start_beacons() -> void:
	_taxi_start_beacon = _create_beacon_node(TAXI_START_POS, Color(0.28, 0.94, 0.52), 3.6, 12.0)["node"]
	_race_start_beacon = _create_beacon_node(RACE_START_POS, Color(0.28, 0.84, 1.0), 4.0, 14.0)["node"]


func _build_service_bays() -> void:
	var pillar_mat := MaterialPalette.get_mat("sto_pillar", Color(0.24, 0.26, 0.30), 0.7)
	var roof_mat := MaterialPalette.get_mat("sto_roof", Color(0.92, 0.66, 0.14), 0.45)
	var sign_mat := MaterialPalette.get_always_emissive_mat("sto_sign", Color(1.0, 0.78, 0.20), 2.2)

	for sto in SERVICE_BAYS:
		var spos: Vector3 = sto["pos"]
		var sy := RoadNetwork.get_elevation(spos.x, spos.z)
		var root := Node3D.new()
		root.name = sto["id"]
		root.position = Vector3(spos.x, sy, spos.z)
		add_child(root)

		# Open-air drive-through canopy (4 outer corner pillars, 12m wide x 10m deep clearance)
		for sx: float in [-5.8, 5.8]:
			for sz: float in [-4.8, 4.8]:
				_add_simple_box(root, Vector3(0.65, 5.2, 0.65), Vector3(sx, 2.6, sz), pillar_mat, true)
		# Roof canopy + glowing amber fascia band
		_add_simple_box(root, Vector3(13.2, 0.7, 11.2), Vector3(0.0, 5.4, 0.0), roof_mat, false)
		_add_simple_box(root, Vector3(13.5, 0.42, 11.5), Vector3(0.0, 5.45, 0.0), sign_mat, false)
		# Soft ground beacon inside bay
		_create_beacon_node(spos, Color(1.0, 0.76, 0.18), 3.6, 4.8)


func _build_medkits() -> void:
	var white_mat := MaterialPalette.get_always_emissive_mat("medkit_white", Color(0.96, 0.98, 0.98), 1.2)
	var green_mat := MaterialPalette.get_always_emissive_mat("medkit_green", Color(0.18, 0.88, 0.42), 2.2)

	for spot in MEDKIT_SPOTS:
		var y := RoadNetwork.get_elevation(spot.x, spot.z) + 1.05
		var root := Node3D.new()
		root.position = Vector3(spot.x, y, spot.z)
		add_child(root)
		_add_simple_box(root, Vector3(0.85, 0.62, 0.36), Vector3.ZERO, white_mat, false)
		_add_simple_box(root, Vector3(0.46, 0.14, 0.42), Vector3.ZERO, green_mat, false)
		_add_simple_box(root, Vector3(0.14, 0.46, 0.42), Vector3.ZERO, green_mat, false)
		_medkits.append({
			"pos": Vector3(spot.x, y, spot.z),
			"base_y": y,
			"node": root,
			"cooldown": 0.0,
		})


func _build_stunt_ramps() -> void:
	var ramp_mat := MaterialPalette.get_mat("stunt_ramp", Color(0.28, 0.30, 0.34), 0.78)
	var stripe_mat := MaterialPalette.get_always_emissive_mat("stunt_stripe", Color(1.0, 0.78, 0.14), 1.5)

	for spec in RAMP_SPECS:
		var rpos: Vector3 = spec["pos"]
		var yaw: float = spec["yaw_deg"]
		var ry := RoadNetwork.get_elevation(rpos.x, rpos.z)
		var root := Node3D.new()
		root.position = Vector3(rpos.x, ry, rpos.z)
		root.rotation_degrees = Vector3(0.0, yaw, 0.0)
		add_child(root)

		# Smooth 15-degree wedge ramp (embedded slightly into ground for seamless wheel entry)
		_add_simple_box(root, Vector3(7.6, 1.4, 15.0), Vector3(0.0, 0.75, 0.0), ramp_mat, true, Vector3(-15.0, 0.0, 0.0))
		# Bright yellow edge rails so ramps stand out clearly
		for side: float in [-3.65, 3.65]:
			_add_simple_box(root, Vector3(0.32, 0.25, 14.8), Vector3(side, 1.50, 0.0), stripe_mat, false, Vector3(-15.0, 0.0, 0.0))


func _add_simple_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, with_col: bool, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	if with_col:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos
		body.rotation_degrees = rot_deg
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
		parent.add_child(body)
	return mi
