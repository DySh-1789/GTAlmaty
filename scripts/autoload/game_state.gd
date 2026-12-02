extends Node

enum PlayMode {
	ON_FOOT,
	DRIVING,
	BUSTED,
}

signal mode_changed(new_mode: int)
signal money_changed(new_money: int)
signal money_delta(delta_amount: int, reason: String)
signal health_changed(new_health: float)
signal damage_taken(amount: float)
signal district_changed(street_name: String, district_name: String)
signal player_busted(reason: String)
signal player_respawned()
signal interact_prompt_changed(text: String)
signal status_banner(title: String, subtitle: String, color: Color)
signal drift_updated(score: int, multiplier: int, active: bool)
signal mission_updated(info: Dictionary)

var play_mode: int = PlayMode.ON_FOOT
var money: int = 15000
var health: float = 100.0
var max_health: float = 100.0

var player: Node3D = null
var current_vehicle: Node3D = null
var road_network: Node = null
var world_spawner: Node = null
var main_camera: Node3D = null
var activity_manager: Node = null

var current_street: String = "пр. Достык"
var current_district: String = "Центр · Гостиница «Казахстан»"
var spawn_point: Vector3 = Vector3(260.0, 2.0, -52.0)

## Session statistics
var total_earned: int = 0
var missions_completed: int = 0
var best_drift_score: int = 0
var stunt_jumps_completed: int = 0
var max_speed_kmh: float = 0.0
var best_race_time: float = 0.0

var _district_timer: float = 0.0


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if play_mode == PlayMode.DRIVING and current_vehicle != null and is_instance_valid(current_vehicle):
		if current_vehicle.has_method("get_speed_kmh"):
			var spd: float = current_vehicle.get_speed_kmh()
			if spd > max_speed_kmh:
				max_speed_kmh = spd
	_district_timer += delta
	if _district_timer >= 0.35:
		_district_timer = 0.0
		_update_location_names()


static func format_tenge(val: int) -> String:
	var neg := val < 0
	var s := str(absi(val))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = " " + out
		out = s[i] + out
		count += 1
	return ("-" + out) if neg else out


func get_player_world_position() -> Vector3:
	if play_mode == PlayMode.DRIVING and current_vehicle != null and is_instance_valid(current_vehicle):
		return current_vehicle.global_position
	if player != null and is_instance_valid(player):
		return player.global_position
	return spawn_point


func get_player_velocity() -> Vector3:
	if play_mode == PlayMode.DRIVING and current_vehicle != null and is_instance_valid(current_vehicle):
		if current_vehicle is RigidBody3D:
			return (current_vehicle as RigidBody3D).linear_velocity
	if player != null and is_instance_valid(player) and player is CharacterBody3D:
		return (player as CharacterBody3D).velocity
	return Vector3.ZERO


func set_play_mode(new_mode: int) -> void:
	if play_mode == new_mode:
		return
	play_mode = new_mode
	mode_changed.emit(play_mode)


func add_money(amount: int, reason: String = "") -> void:
	var prev := money
	money = maxi(0, money + amount)
	if amount > 0:
		total_earned += amount
	money_changed.emit(money)
	if money != prev or amount != 0:
		money_delta.emit(amount, reason)


func heal_player(amount: float) -> void:
	if play_mode == PlayMode.BUSTED or amount <= 0.0:
		return
	health = clampf(health + amount, 0.0, max_health)
	health_changed.emit(health)


func request_camera_shake(intensity: float) -> void:
	if main_camera != null and is_instance_valid(main_camera) and main_camera.has_method("add_shake"):
		main_camera.add_shake(intensity)


func apply_damage(amount: float, reason: String = "ПОТРАЧЕНО") -> void:
	if play_mode == PlayMode.BUSTED or amount <= 0.0:
		return
	health = clampf(health - amount, 0.0, max_health)
	health_changed.emit(health)
	damage_taken.emit(amount)
	request_camera_shake(clampf(amount * 0.018, 0.12, 0.65))
	if health <= 0.0:
		trigger_busted(reason)


func trigger_busted(reason: String = "ЗАДЕРЖАН ПОЛИЦИЕЙ") -> void:
	if play_mode == PlayMode.BUSTED:
		return
	set_play_mode(PlayMode.BUSTED)
	add_money(-1000, "Штраф")
	player_busted.emit(reason)


func respawn_player() -> void:
	health = max_health
	health_changed.emit(health)
	WantedManager.clear_wanted()
	if activity_manager != null and is_instance_valid(activity_manager) and activity_manager.has_method("cancel_active_mission"):
		activity_manager.cancel_active_mission(false)
	if current_vehicle != null and is_instance_valid(current_vehicle):
		if current_vehicle.has_method("set_player_driven"):
			current_vehicle.set_player_driven(false)
	current_vehicle = null
	set_play_mode(PlayMode.ON_FOOT)

	var respawn_pos := Vector3(140.0, 2.0, 138.0) # Площадь Республики
	if road_network != null and road_network.has_method("get_elevation"):
		respawn_pos.y = road_network.get_elevation(respawn_pos.x, respawn_pos.z) + 1.2
	if player != null and is_instance_valid(player):
		if player.has_method("teleport_on_foot"):
			player.teleport_on_foot(respawn_pos)
		else:
			player.global_position = respawn_pos
			player.visible = true
	player_respawned.emit()
	status_banner.emit("ПЛОЩАДЬ РЕСПУБЛИКИ", "Штраф оплачен · -1 000 ₸", Color(0.95, 0.82, 0.35))


func set_interact_prompt(text: String) -> void:
	interact_prompt_changed.emit(text)


func _update_location_names() -> void:
	if road_network == null or not road_network.has_method("get_location_info"):
		return
	var pos := get_player_world_position()
	var info: Dictionary = road_network.get_location_info(pos)
	var street: String = info.get("street", current_street)
	var district: String = info.get("district", current_district)
	if street != current_street or district != current_district:
		current_street = street
		current_district = district
		district_changed.emit(current_street, current_district)
