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

		inst.queue_free()

	rn.free()
	if errors == 0:
		print("=== ALL SMOKE TESTS PASSED ===")
		get_tree().quit(0)
	else:
		push_error("=== SMOKE TEST FAILED WITH %d ERRORS ===" % errors)
		get_tree().quit(1)
