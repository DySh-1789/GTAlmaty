class_name MinimapRadar
extends Control

const RADAR_RADIUS: float = 86.0
const BASE_WORLD_SCALE: float = 0.28 # pixels per meter (~305m visible radius)
const FAST_WORLD_SCALE: float = 0.19 # zoomed out smoothly at high speed (~450m visible radius)

var _flash_time: float = 0.0
var _current_scale: float = BASE_WORLD_SCALE


func _ready() -> void:
	custom_minimum_size = Vector2(RADAR_RADIUS * 2.0 + 12.0, RADAR_RADIUS * 2.0 + 12.0)
	size = custom_minimum_size


func _process(delta: float) -> void:
	_flash_time += delta * 6.5
	var spd_kmh := GameState.get_player_velocity().length() * 3.6
	var target_scale := lerpf(BASE_WORLD_SCALE, FAST_WORLD_SCALE, clampf((spd_kmh - 45.0) / 135.0, 0.0, 1.0))
	_current_scale = lerpf(_current_scale, target_scale, clampf(delta * 3.5, 0.0, 1.0))
	queue_redraw()


func _world_to_radar(world_pos: Vector3, player_pos: Vector3, cam_yaw: float) -> Vector2:
	var dx := world_pos.x - player_pos.x
	var dz := world_pos.z - player_pos.z
	# Camera looks along (-sin(yaw), -cos(yaw)); rotate so forward is -Y (up) on screen
	var forward_x := -sin(cam_yaw)
	var forward_z := -cos(cam_yaw)
	var right_x := cos(cam_yaw)
	var right_z := -sin(cam_yaw)

	var local_right := dx * right_x + dz * right_z
	var local_fwd := dx * forward_x + dz * forward_z
	return Vector2(local_right, -local_fwd) * _current_scale


func _draw() -> void:
	var center := size * 0.5
	var ppos := GameState.get_player_world_position()
	var cam_yaw := PI
	if GameState.main_camera != null and is_instance_valid(GameState.main_camera):
		cam_yaw = GameState.main_camera.yaw

	# Outer radar rim (flashes red/blue during police chase)
	var rim_color := Color(0.95, 0.78, 0.24, 0.92)
	if WantedManager.wanted_stars > 0:
		rim_color = Color(1.0, 0.2, 0.2, 0.95) if fposmod(_flash_time, 2.0) < 1.0 else Color(0.2, 0.5, 1.0, 0.95)
	draw_circle(center, RADAR_RADIUS + 4.0, rim_color)
	draw_circle(center, RADAR_RADIUS, Color(0.08, 0.11, 0.14, 0.90))

	# Draw Esentai River blue stripe
	_draw_clipped_segment(center, Vector3(-356.0, 0.0, -460.0), Vector3(-356.0, 0.0, 460.0), ppos, cam_yaw, Color(0.18, 0.52, 0.74, 0.75), 4.0)

	# Draw East-West Avenues
	for ew in RoadNetwork.EW_AVENUES:
		var z: float = ew["z"]
		var col := Color(0.55, 0.50, 0.34, 0.95) if ew["id"] == "al_farabi" else Color(0.36, 0.40, 0.45, 0.92)
		var lw := 6.5 if ew["id"] == "al_farabi" else 4.5
		_draw_clipped_segment(center, Vector3(-460.0, 0.0, z), Vector3(460.0, 0.0, z), ppos, cam_yaw, col, lw)

	# Draw North-South Avenues
	for ns in RoadNetwork.NS_AVENUES:
		var x: float = ns["x"]
		var col := Color(0.44, 0.46, 0.50, 0.95) if ns["id"] == "dostyk" else Color(0.36, 0.40, 0.45, 0.92)
		var lw := 5.5 if ns["id"] == "dostyk" else 4.5
		_draw_clipped_segment(center, Vector3(x, 0.0, -460.0), Vector3(x, 0.0, 460.0), ppos, cam_yaw, col, lw)

	# Draw nearby vehicles & police blips
	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("vehicles"):
			if not (node is BaseVehicle):
				continue
			var v := node as BaseVehicle
			if v == GameState.current_vehicle:
				continue
			var rel := _world_to_radar(v.global_position, ppos, cam_yaw)
			if rel.length() > RADAR_RADIUS - 5.0:
				if v.is_police and WantedManager.wanted_stars > 0:
					rel = rel.normalized() * (RADAR_RADIUS - 6.0)
				else:
					continue
			if v.is_police:
				var pcol := Color(0.25, 0.60, 1.0)
				if WantedManager.wanted_stars > 0:
					pcol = Color(1.0, 0.2, 0.2) if fposmod(_flash_time, 2.0) < 1.0 else Color(0.2, 0.55, 1.0)
				draw_circle(center + rel, 4.5, pcol)
			else:
				draw_circle(center + rel, 2.5, Color(0.75, 0.78, 0.82, 0.75))

	var font := ThemeDB.fallback_font

	# Draw Landmark markers (clamped to rim so player can always navigate to them!)
	for lm in RoadNetwork.LANDMARKS:
		var rel := _world_to_radar(lm["pos"], ppos, cam_yaw)
		if rel.length() > RADAR_RADIUS - 9.0:
			rel = rel.normalized() * (RADAR_RADIUS - 9.0)
		var pt := center + rel
		draw_circle(pt, 7.0, lm["color"])
		if font != null:
			draw_string(font, pt + Vector2(-6.5, 3.5), lm["short"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.05, 0.06, 0.08))

	# Draw СТО (Pay'n'Spray) service bays (clamped when wanted or damaged!)
	var clamp_sto := WantedManager.wanted_stars > 0
	if GameState.current_vehicle is BaseVehicle and (GameState.current_vehicle as BaseVehicle).vehicle_health < 60.0:
		clamp_sto = true
	for sto in ActivityManager.SERVICE_BAYS:
		var rel := _world_to_radar(sto["pos"], ppos, cam_yaw)
		if rel.length() > RADAR_RADIUS - 9.0:
			if clamp_sto:
				rel = rel.normalized() * (RADAR_RADIUS - 9.0)
			else:
				continue
		var pt := center + rel
		draw_rect(Rect2(pt - Vector2(8.0, 6.0), Vector2(16.0, 12.0)), Color(0.96, 0.66, 0.16, 0.95))
		if font != null:
			draw_string(font, pt + Vector2(-7.0, 3.0), "СТО", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.08, 0.06, 0.04))

	# Draw Activity markers (Medkits when injured, Mission starts when idle, or Active Mission Target!)
	var act := GameState.activity_manager as ActivityManager
	if act != null and is_instance_valid(act):
		if GameState.health < GameState.max_health:
			for mpos in act.get_active_medkit_positions():
				var mrel := _world_to_radar(mpos, ppos, cam_yaw)
				if mrel.length() <= RADAR_RADIUS - 8.0:
					var mpt := center + mrel
					draw_circle(mpt, 5.2, Color(0.18, 0.88, 0.42, 0.95))
					if font != null:
						draw_string(font, mpt + Vector2(-3.0, 3.5), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

		if act.active_mission == ActivityManager.MissionType.NONE:
			var trel := _world_to_radar(ActivityManager.TAXI_START_POS, ppos, cam_yaw)
			if trel.length() <= RADAR_RADIUS - 8.0:
				var tpt := center + trel
				draw_circle(tpt, 6.0, Color(0.24, 0.92, 0.50, 0.92))
				if font != null:
					draw_string(font, tpt + Vector2(-3.0, 3.2), "Т", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.05, 0.08, 0.05))
			var rrel := _world_to_radar(ActivityManager.RACE_START_POS, ppos, cam_yaw)
			if rrel.length() > RADAR_RADIUS - 9.0:
				rrel = rrel.normalized() * (RADAR_RADIUS - 9.0)
			var rpt := center + rrel
			draw_circle(rpt, 6.5, Color(0.26, 0.84, 1.0, 0.92))
			if font != null:
				draw_string(font, rpt + Vector2(-5.5, 3.2), "ГН", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.04, 0.08, 0.12))
		else:
			var m_info := act.get_mission_info()
			var m_col: Color = m_info.get("color", Color(0.28, 0.95, 0.54))
			var wrel := _world_to_radar(act.active_target_pos, ppos, cam_yaw)
			if wrel.length() > RADAR_RADIUS - 8.0:
				wrel = wrel.normalized() * (RADAR_RADIUS - 8.0)
			var wpt := center + wrel
			var pulse_r := 6.5 + 2.6 * absf(sin(_flash_time * 0.9))
			draw_arc(wpt, pulse_r, 0.0, TAU, 16, m_col, 2.2, true)
			draw_circle(wpt, 4.4, m_col)

	# Draw South (Mountains / "Вверх") compass indicator on rim
	var south_dir := _world_to_radar(ppos + Vector3(0.0, 0.0, 100.0), ppos, cam_yaw)
	if south_dir.length_squared() > 0.01:
		var m_pt := center + south_dir.normalized() * (RADAR_RADIUS - 10.0)
		draw_circle(m_pt, 6.5, Color(0.92, 0.96, 1.0, 0.9))
		if font != null:
			draw_string(font, m_pt + Vector2(-3.5, 3.5), "Г", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.10, 0.16, 0.26))

	# Player chevron dead center pointing upward
	var arrow := PackedVector2Array([
		center + Vector2(0.0, -7.5),
		center + Vector2(5.5, 6.0),
		center + Vector2(0.0, 2.5),
		center + Vector2(-5.5, 6.0),
	])
	draw_colored_polygon(arrow, Color(0.98, 0.98, 0.98))


func _draw_clipped_segment(center: Vector2, a_world: Vector3, b_world: Vector3, ppos: Vector3, cam_yaw: float, col: Color, width: float) -> void:
	# Subdivide into small chunks and draw those inside radar circle
	var steps := 16
	var prev := _world_to_radar(a_world, ppos, cam_yaw)
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var cur := _world_to_radar(a_world.lerp(b_world, t), ppos, cam_yaw)
		if prev.length() <= RADAR_RADIUS - 3.0 or cur.length() <= RADAR_RADIUS - 3.0:
			var p1 := prev.limit_length(RADAR_RADIUS - 3.0)
			var p2 := cur.limit_length(RADAR_RADIUS - 3.0)
			draw_line(center + p1, center + p2, col, width, true)
		prev = cur
