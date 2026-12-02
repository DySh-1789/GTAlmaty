extends Node3D


func _ready() -> void:
	_setup_lighting_and_sky()

	var road_network := RoadNetwork.new()
	road_network.name = "RoadNetwork"
	add_child(road_network)
	GameState.road_network = road_network

	var city := CityGenerator.new()
	city.name = "CityGenerator"
	add_child(city)
	city.build_city()

	var landmarks := LandmarksBuilder.new()
	landmarks.name = "LandmarksBuilder"
	add_child(landmarks)
	landmarks.build_all()

	var player := PlayerController.new()
	var start_pos := Vector3(260.0, RoadNetwork.get_elevation(260.0, -52.0) + 1.1, -52.0)
	GameState.spawn_point = start_pos
	player.position = start_pos
	add_child(player)

	var cam := GTACamera.new()
	cam.position = start_pos + Vector3(0.0, 2.0, 0.0)
	add_child(cam)

	var spawner := WorldSpawner.new()
	spawner.name = "WorldSpawner"
	add_child(spawner)
	spawner.setup(road_network)

	var activities := ActivityManager.new()
	activities.name = "ActivityManager"
	add_child(activities)

	var hud := GameHUD.new()
	hud.name = "GameHUD"
	add_child(hud)

	GameState.status_banner.emit(
		"ДОБРО ПОЖАЛОВАТЬ В GTALMATY",
		"Авто рядом [F] · Нитро [Shift] · Такси [J] · СТО и Гонка на радаре!",
		Color(0.98, 0.84, 0.30)
	)


func _setup_lighting_and_sky() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	add_child(sun)

	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.48, 0.86)
	sky_mat.sky_horizon_color = Color(0.68, 0.83, 0.96)
	sky_mat.ground_horizon_color = Color(0.50, 0.60, 0.70)
	sky_mat.ground_bottom_color = Color(0.10, 0.11, 0.13)
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.84, 0.92)
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.00055
	env.fog_light_color = Color(0.72, 0.84, 0.96)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.42
	env.glow_bloom = 0.10
	env.glow_hdr_threshold = 1.18

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	TimeOfDayManager.register_environment(sun, world_env)
