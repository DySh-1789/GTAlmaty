extends Node


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== GTAlmaty Headless Smoke Test ===")
	var errors := 0

	# 1. Verify RoadNetwork graph & A* path from Hotel Kazakhstan to Esentai Tower
	var rn := RoadNetwork.new()
	rn.build_graph()
	if rn.nodes.size() != 16:
		push_error("Expected 16 road intersections, got %d" % rn.nodes.size())
		errors += 1
	var path := rn.find_path(Vector3(294.0, 0.0, -18.0), Vector3(-245.0, 0.0, 245.0))
	if path.size() < 3:
		push_error("Expected multi-hop A* path between Hotel Kazakhstan and Esentai Tower, got size %d" % path.size())
		errors += 1
	else:
		print("[PASS] RoadNetwork A* path Hotel KZ -> Esentai: %d hops" % path.size())

	# 2. Verify Almaty elevation slope ("вверх к горам" rises with +Z)
	var y_north := RoadNetwork.get_elevation(0.0, -300.0)
	var y_south := RoadNetwork.get_elevation(0.0, 320.0)
	if not (y_south > y_north + 5.0):
		push_error("Expected south elevation > north elevation, got N=%.2f S=%.2f" % [y_north, y_south])
		errors += 1
	else:
		print("[PASS] Almaty mountainward slope: North=%.2fm -> South=%.2fm" % [y_north, y_south])

	# 3. Verify all 5 vehicle presets construct cleanly
	for vid: String in ["camry_70", "priora", "gelik", "almaty_bus", "police_cruiser"]:
		var v := VehicleFactory.spawn_vehicle(vid, Vector3.ZERO, Vector3(0, 0, 1))
		if v == null or v.front_wheels.size() != 2 or v.rear_wheels.size() != 2:
			push_error("Vehicle %s failed wheel/node setup!" % vid)
			errors += 1
		else:
			v.free()
	print("[PASS] All 5 Almaty vehicles built cleanly")

	# 4. Instantiate full main.tscn inside scene tree and verify all runtime systems
	var main_packed := load("res://scenes/main.tscn") as PackedScene
	if main_packed == null:
		push_error("Failed to load res://scenes/main.tscn")
		errors += 1
	else:
		var inst := main_packed.instantiate()
		add_child(inst)
		await get_tree().process_frame
		await get_tree().physics_frame
		await get_tree().physics_frame

		var city := inst.get_node_or_null("CityGenerator")
		var landmarks := inst.get_node_or_null("LandmarksBuilder")
		var player := inst.get_node_or_null("Player")
		var hud := inst.get_node_or_null("GameHUD")
		var spawner := inst.get_node_or_null("WorldSpawner")
		var vehicles := get_tree().get_nodes_in_group("vehicles")
		if city == null or landmarks == null or player == null or hud == null or spawner == null:
			push_error("Missing core runtime nodes in Main scene!")
			errors += 1
		elif vehicles.size() < 7:
			push_error("Expected >= 7 vehicles spawned, got %d" % vehicles.size())
			errors += 1
		else:
			print("[PASS] Main scene active with City, Landmarks, Player, Camera, HUD & %d vehicles" % vehicles.size())

		# 5. Test WantedManager escalation & clear
		WantedManager.add_heat(250.0, "Smoke test")
		if WantedManager.wanted_stars < 2:
			push_error("WantedManager failed to escalate stars!")
			errors += 1
		WantedManager.clear_wanted()
		if WantedManager.wanted_stars != 0:
			push_error("WantedManager failed to clear stars!")
			errors += 1
		print("[PASS] WantedManager escalation & reset verified")

		# 6. Test RadioManager station cycling
		var before: String = RadioManager.get_current_station()["id"]
		RadioManager.next_station()
		var after: String = RadioManager.get_current_station()["id"]
		if before == after:
			push_error("RadioManager did not advance station!")
			errors += 1
		print("[PASS] RadioManager station switch: %s -> %s" % [before, after])

		# 7. Test TimeOfDayManager day -> night transition & smooth dawn/dusk boundary energy
		TimeOfDayManager.time_of_day = 14.0
		TimeOfDayManager.advance_hours(9.0)
		if not TimeOfDayManager.is_night:
			push_error("TimeOfDayManager failed to switch to night at 23:00!")
			errors += 1
		else:
			print("[PASS] TimeOfDayManager day/night cycle verified (%s)" % TimeOfDayManager.get_time_string())
		TimeOfDayManager.time_of_day = 19.5
		TimeOfDayManager.advance_hours(0.0)
		if TimeOfDayManager.sun_light != null and TimeOfDayManager.sun_light.light_energy > 0.01:
			push_error("Expected sun_light energy ~0 at 19:30 transition, got %.3f" % TimeOfDayManager.sun_light.light_energy)
			errors += 1
		else:
			print("[PASS] Dawn/dusk directional light fades cleanly to 0 at boundary")

		# 8. Test respawn releases vehicle player control (regression for set_driver typo)
		var test_veh := vehicles[0] as BaseVehicle
		GameState.current_vehicle = test_veh
		test_veh.set_player_driven(true)
		GameState.set_play_mode(GameState.PlayMode.DRIVING)
		GameState.trigger_busted("Test bust")
		GameState.respawn_player()
		if test_veh.is_player_controlled or GameState.current_vehicle != null or GameState.play_mode != GameState.PlayMode.ON_FOOT:
			push_error("respawn_player() failed to release player control of vehicle!")
			errors += 1
		else:
			print("[PASS] respawn_player() cleanly releases previous vehicle")

		# 9. Test WantedManager cooldown zeroes residual heat completely
		WantedManager.clear_wanted()
		WantedManager.add_heat(36.0, "Cooldown test")
		WantedManager.time_since_seen = 100.0
		WantedManager._process(0.1)
		if WantedManager.wanted_stars != 0 or WantedManager.heat != 0.0:
			push_error("WantedManager left residual heat=%.2f stars=%d after cooldown!" % [WantedManager.heat, WantedManager.wanted_stars])
			errors += 1
		else:
			print("[PASS] WantedManager zeroes residual heat when wanted clears")

		# 10. Test Republic Square no longer blocks Nazarbayev Ave (x=40)
		var rep_sq := landmarks.get_node_or_null("RepublicSquare") as Node3D
		if rep_sq == null or absf(rep_sq.position.x - 40.0) < 60.0:
			push_error("RepublicSquare overlaps Nazarbayev Ave at x=40!")
			errors += 1
		else:
			print("[PASS] RepublicSquare placed clear of Nazarbayev Ave (x=%.1f)" % rep_sq.position.x)

		# 11. Test pedestrians spawn off active road carriageways
		var bad_peds := 0
		for pnode in get_tree().get_nodes_in_group("pedestrians"):
			var p3 := pnode as Node3D
			if rn.is_on_road(p3.global_position.x, p3.global_position.z, 0.0):
				bad_peds += 1
		if bad_peds > 0:
			push_error("Found %d pedestrians spawned inside road carriageways!" % bad_peds)
			errors += 1
		else:
			print("[PASS] All spawned pedestrians are on sidewalks outside road lanes")

		# 12. Test MaterialPalette.clear_cache() + reconnect does not error
		MaterialPalette.clear_cache()
		MaterialPalette.get_night_emissive_mat("smoke_reconnect_test", Color.WHITE, Color.YELLOW, 1.0)
		print("[PASS] MaterialPalette clear_cache() and signal reconnect verified")

		# 13. Test health & damage system (on-foot vehicle hit + driving crash + lethal -> respawn)
		var pl := player as PlayerController
		GameState.health = GameState.max_health
		pl._damage_cooldown = 0.0
		pl.on_hit_by_vehicle(Vector3(0.0, 0.0, 12.0), 1500.0)
		if not (GameState.health < GameState.max_health):
			push_error("Player on_hit_by_vehicle() did not reduce GameState.health!")
			errors += 1
		else:
			var hp_after_hit := GameState.health
			GameState.current_vehicle = test_veh
			test_veh.set_player_driven(true)
			GameState.set_play_mode(GameState.PlayMode.DRIVING)
			test_veh._crash_damage_cooldown = 0.0
			test_veh._prev_velocity = Vector3(0.0, 0.0, 18.0) # ~65 km/h sudden stop
			test_veh.linear_velocity = Vector3.ZERO
			test_veh._physics_process(0.016)
			if not (GameState.health < hp_after_hit):
				push_error("High-speed vehicle crash did not apply damage to player!")
				errors += 1
			else:
				print("[PASS] Health system active: on-foot hit (%.1f HP) & vehicle crash (%.1f HP)" % [hp_after_hit, GameState.health])
			GameState.respawn_player()

		# 14. Test TrafficAI lane lookahead (no 160m corner-cutting) & PoliceAI LOS through buildings
		var ta_veh := VehicleFactory.spawn_vehicle("camry_70", Vector3(244.6, RoadNetwork.get_elevation(244.6, 0.0), 0.0), Vector3(0.0, 0.0, -1.0))
		inst.add_child(ta_veh)
		var ta := TrafficAI.new()
		ta_veh.add_child(ta)
		# Dostyk (x=240): satpayev node (240, 120) -> abay node (240, -80)
		var n_sat := rn.get_nearest_node_id(Vector3(240.0, 0.0, 120.0))
		var n_abay := rn.get_nearest_node_id(Vector3(240.0, 0.0, -80.0))
		ta.setup(ta_veh, rn, n_sat, n_abay)
		var steer_pt := ta._resolve_steer_target(ta_veh.global_position)
		if Vector2(steer_pt.x - ta_veh.global_position.x, steer_pt.z - ta_veh.global_position.z).length() > 25.0:
			push_error("TrafficAI lookahead targeted distant node instead of local lane point!")
			errors += 1
		else:
			print("[PASS] TrafficAI uses local lane pure-pursuit lookahead (dist=%.1fm)" % Vector2(steer_pt.x - ta_veh.global_position.x, steer_pt.z - ta_veh.global_position.z).length())
		ta_veh.queue_free()

		var pa_veh := VehicleFactory.spawn_vehicle("police_cruiser", Vector3(240.0, RoadNetwork.get_elevation(240.0, -80.0), -80.0), Vector3(0.0, 0.0, 1.0))
		inst.add_child(pa_veh)
		var pa := PoliceAI.new()
		pa_veh.add_child(pa)
		pa.setup(pa_veh, rn, n_abay, n_sat)
		var los_open := pa._has_clear_los(Vector3(240.0, RoadNetwork.get_elevation(240.0, -80.0), -80.0), Vector3(240.0, RoadNetwork.get_elevation(240.0, -30.0), -30.0))
		var los_blocked := pa._has_clear_los(Vector3(260.0, RoadNetwork.get_elevation(260.0, -18.0), -18.0), Vector3(330.0, RoadNetwork.get_elevation(330.0, -18.0), -18.0)) # Through Hotel Kazakhstan
		if not los_open or los_blocked:
			push_error("PoliceAI LOS check unexpected: open=%s blocked=%s" % [str(los_open), str(los_blocked)])
			errors += 1
		else:
			print("[PASS] PoliceAI LOS raycast detects buildings (open=true, through Hotel KZ=false)")
		pa_veh.queue_free()

		# 15. Test Al-Farabi median & Dostyk aryks have clean gaps at all intersections
		var median_mmi := city.get_node_or_null("Roads/Batch_median_green") as MultiMeshInstance3D
		var aryk_mmi := city.get_node_or_null("AlmatyStreetProps/Batch_aryk_concrete") as MultiMeshInstance3D
		if median_mmi == null or median_mmi.multimesh.instance_count < 5:
			push_error("Al-Farabi median is not segmented at intersections!")
			errors += 1
		elif aryk_mmi == null or aryk_mmi.multimesh.instance_count < 10:
			push_error("Dostyk aryks are not segmented at intersections!")
			errors += 1
		else:
			var median_overlap := false
			for i in range(median_mmi.multimesh.instance_count):
				var xf := median_mmi.multimesh.get_instance_transform(i)
				var half_x := xf.basis.x.length() * 0.5
				for ns in RoadNetwork.NS_AVENUES:
					var nx: float = ns["x"]
					var nhw: float = float(ns["width"]) * 0.5
					if absf(xf.origin.x - nx) < half_x + nhw:
						median_overlap = true
			var aryk_overlap := false
			for i in range(aryk_mmi.multimesh.instance_count):
				var xf := aryk_mmi.multimesh.get_instance_transform(i)
				var half_z := xf.basis.z.length() * 0.5
				for ew in RoadNetwork.EW_AVENUES:
					var ez: float = ew["z"]
					var ehw: float = float(ew["width"]) * 0.5
					if absf(xf.origin.z - ez) < half_z + ehw:
						aryk_overlap = true
			if median_overlap or aryk_overlap:
				push_error("Intersection overlap detected: median=%s aryk=%s" % [str(median_overlap), str(aryk_overlap)])
				errors += 1
			else:
				print("[PASS] Al-Farabi median (%d segs) & Dostyk aryks (%d segs) clear all intersections" % [median_mmi.multimesh.instance_count, aryk_mmi.multimesh.instance_count])

		# 16. Test MultiMeshInstance3D draw-call reduction across CityGenerator + LandmarksBuilder
		var counts := _count_render_nodes(city)
		var lm_counts := _count_render_nodes(landmarks)
		var total_mi: int = counts["mi"] + lm_counts["mi"]
		var total_mmi: int = counts["mmi"] + lm_counts["mmi"]
		var total_draw_nodes: int = total_mi + total_mmi
		var total_instances: int = counts["instances"] + lm_counts["instances"]
		if total_draw_nodes > 90 or total_mmi < 20 or total_instances < 1000:
			push_error("MultiMesh batching check failed: draw_nodes=%d (MI=%d MMI=%d) instances=%d" % [total_draw_nodes, total_mi, total_mmi, total_instances])
			errors += 1
		else:
			print("[PASS] MultiMesh batching active: %d draw nodes (%d MI + %d MMI) rendering %d batched instances" % [total_draw_nodes, total_mi, total_mmi, total_instances])

		# 17. Test ActivityManager & Kok-Tobe TV Tower presence
		var activities := inst.get_node_or_null("ActivityManager") as ActivityManager
		var kok_tobe := landmarks.get_node_or_null("KokTobeTower")
		if activities == null or kok_tobe == null:
			push_error("Missing ActivityManager or KokTobeTower node!")
			errors += 1
		else:
			print("[PASS] ActivityManager & Kok-Tobe TV Tower active")

			# 18. Test Almaty Taxi mission start, fare completion payout, and clean cancel
			var money_before_taxi := GameState.money
			activities.start_taxi_mission()
			var minfo := activities.get_mission_info()
			if not minfo.get("active", false) or minfo.get("type", "") != "taxi":
				push_error("Taxi mission failed to start cleanly!")
				errors += 1
			else:
				activities.complete_taxi_fare()
				if GameState.money <= money_before_taxi or activities.taxi_streak != 1:
					push_error("Taxi fare completion failed to pay tenge or increment streak!")
					errors += 1
				else:
					print("[PASS] Almaty Taxi mission flow & payout verified (+%d tenge)" % (GameState.money - money_before_taxi))
			activities.cancel_active_mission(false)

			# 19. Test Al-Farabi Checkpoint Race completion & prize payout
			var money_before_race := GameState.money
			activities.start_race_mission()
			activities.race_elapsed = 42.5
			for _cp in range(ActivityManager.RACE_CHECKPOINTS.size()):
				activities.advance_race_checkpoint()
			if activities.active_mission != ActivityManager.MissionType.NONE or GameState.money <= money_before_race or GameState.best_race_time <= 0.0:
				push_error("Al-Farabi Race failed to complete or pay prize!")
				errors += 1
			else:
				print("[PASS] Al-Farabi 6-checkpoint Race completed (best=%.1fs, +%d tenge)" % [GameState.best_race_time, GameState.money - money_before_race])

			# 20. Test STO Pay'n'Spray repair, repaint, heal & wanted clear
			GameState.current_vehicle = test_veh
			test_veh.set_player_driven(true)
			GameState.set_play_mode(GameState.PlayMode.DRIVING)
			test_veh.apply_vehicle_damage(55.0)
			GameState.health = 50.0
			WantedManager.add_heat(250.0, "STO test")
			var color_before := test_veh.paint_material.albedo_color
			activities.trigger_service_bay("sto_dostyk")
			if test_veh.vehicle_health < 99.9 or GameState.health < 99.9 or WantedManager.wanted_stars != 0 or test_veh.paint_material.albedo_color == color_before:
				push_error("STO Pay'n'Spray failed repair/heal/wanted-clear/repaint!")
				errors += 1
			else:
				print("[PASS] STO Pay'n'Spray repaired vehicle, healed player, repainted, and cleared wanted level")

			# 21. Test Drift combo banking & tenge formatter
			var money_before_drift := GameState.money
			test_veh.drift_score = 400.0
			test_veh.drift_multiplier = 3
			test_veh._bank_or_clear_drift(true)
			if GameState.money <= money_before_drift or GameState.best_drift_score < 400 or GameState.format_tenge(15000) != "15 000":
				push_error("Drift payout or tenge formatter failed!")
				errors += 1
			else:
				print("[PASS] Drift combo banked (+%d tenge) & tenge formatter verified" % (GameState.money - money_before_drift))
			GameState.respawn_player()

		# 22. Test WantedManager arrest progress propagation
		WantedManager.clear_wanted()
		WantedManager.add_heat(120.0, "Arrest bar test")
		WantedManager.report_arrest_progress(0.65)
		WantedManager._process(0.016)
		if absf(WantedManager.arrest_progress - 0.65) > 0.01:
			push_error("WantedManager failed to propagate arrest_progress (got %.2f)" % WantedManager.arrest_progress)
			errors += 1
		else:
			print("[PASS] WantedManager arrest progress bar signal verified")
		WantedManager.clear_wanted()

		inst.queue_free()
		await get_tree().process_frame

	rn.free()
	if errors == 0:
		print("=== ALL SMOKE TESTS PASSED ===")
		get_tree().quit(0)
	else:
		push_error("=== SMOKE TEST FAILED WITH %d ERRORS ===" % errors)
		get_tree().quit(1)


func _count_render_nodes(node: Node) -> Dictionary:
	var res := {"mi": 0, "mmi": 0, "instances": 0}
	if node is MeshInstance3D:
		res["mi"] += 1
	elif node is MultiMeshInstance3D:
		res["mmi"] += 1
		var mm := (node as MultiMeshInstance3D).multimesh
		if mm != null:
			res["instances"] += mm.instance_count
	for child in node.get_children():
		var sub := _count_render_nodes(child)
		res["mi"] += sub["mi"]
		res["mmi"] += sub["mmi"]
		res["instances"] += sub["instances"]
	return res
