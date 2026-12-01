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

		# 7. Test TimeOfDayManager day -> night transition
		TimeOfDayManager.time_of_day = 14.0
		TimeOfDayManager.advance_hours(9.0)
		if not TimeOfDayManager.is_night:
			push_error("TimeOfDayManager failed to switch to night at 23:00!")
			errors += 1
		else:
			print("[PASS] TimeOfDayManager day/night cycle verified (%s)" % TimeOfDayManager.get_time_string())

		inst.queue_free()

	rn.free()
	if errors == 0:
		print("=== ALL SMOKE TESTS PASSED ===")
		get_tree().quit(0)
	else:
		push_error("=== SMOKE TEST FAILED WITH %d ERRORS ===" % errors)
		get_tree().quit(1)
