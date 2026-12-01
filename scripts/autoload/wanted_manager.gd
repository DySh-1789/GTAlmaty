extends Node

signal wanted_changed(stars: int, is_cooling: bool)
signal crime_committed(reason: String, stars: int)

const MAX_STARS: int = 5
const HEAT_PER_STAR: float = 100.0
const COOL_DELAY: float = 12.0
const COOL_RATE: float = 22.0

var heat: float = 0.0
var wanted_stars: int = 0
var time_since_seen: float = 0.0
var is_cooling_down: bool = false
var last_known_player_pos: Vector3 = Vector3.ZERO
var _police_sight_active: bool = false


func _process(delta: float) -> void:
	if wanted_stars <= 0:
		_police_sight_active = false
		return

	if _police_sight_active:
		time_since_seen = 0.0
		last_known_player_pos = GameState.get_player_world_position()
		if is_cooling_down:
			is_cooling_down = false
			wanted_changed.emit(wanted_stars, false)
	else:
		time_since_seen += delta
		var required_hide := COOL_DELAY + float(wanted_stars) * 2.5
		if time_since_seen >= required_hide:
			if not is_cooling_down:
				is_cooling_down = true
				wanted_changed.emit(wanted_stars, true)
			heat = maxf(0.0, heat - COOL_RATE * delta)
			var new_stars := _compute_stars(heat)
			if new_stars != wanted_stars:
				wanted_stars = new_stars
				if wanted_stars == 0:
					heat = 0.0
					is_cooling_down = false
					GameState.status_banner.emit("РОЗЫСК СНЯТ", "Вы оторвались от Жол Полициясы", Color(0.45, 0.92, 0.55))
				wanted_changed.emit(wanted_stars, is_cooling_down)

	# Reset per-frame sight flag; PoliceAI calls report_police_sight() each physics tick when seeing player.
	_police_sight_active = false


func add_heat(amount: float, reason: String = "Нарушение") -> void:
	if GameState.play_mode == GameState.PlayMode.BUSTED:
		return
	var prev_stars := wanted_stars
	heat = clampf(heat + amount, 0.0, float(MAX_STARS) * HEAT_PER_STAR)
	wanted_stars = _compute_stars(heat)
	time_since_seen = 0.0
	is_cooling_down = false
	last_known_player_pos = GameState.get_player_world_position()
	if wanted_stars > prev_stars:
		crime_committed.emit(reason, wanted_stars)
		GameState.status_banner.emit("РОЗЫСК: %d ★" % wanted_stars, reason + " · Жол Полициясы в пути!", Color(1.0, 0.35, 0.3))
	wanted_changed.emit(wanted_stars, false)


func report_police_sight(pos: Vector3) -> void:
	_police_sight_active = true
	last_known_player_pos = pos
	time_since_seen = 0.0


func clear_wanted() -> void:
	heat = 0.0
	wanted_stars = 0
	time_since_seen = 0.0
	is_cooling_down = false
	_police_sight_active = false
	wanted_changed.emit(0, false)


func get_desired_police_count() -> int:
	match wanted_stars:
		0:
			return 1
		1:
			return 2
		2:
			return 3
		3:
			return 4
		4:
			return 5
		_:
			return 6


func _compute_stars(value: float) -> int:
	if value < 35.0:
		return 0
	return clampi(int(ceil(value / HEAT_PER_STAR)), 1, MAX_STARS)
