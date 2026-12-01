class_name MaterialPalette
extends RefCounted

static var _cache: Dictionary = {}
static var _night_emissive_mats: Array[StandardMaterial3D] = []
static var _night_connected: bool = false


static func clear_cache() -> void:
	if _night_connected and Engine.get_main_loop() is SceneTree:
		var tod := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("TimeOfDayManager")
		if tod != null and tod.has_signal("night_mode_changed") and tod.night_mode_changed.is_connected(_on_night_mode_changed):
			tod.night_mode_changed.disconnect(_on_night_mode_changed)
	_cache.clear()
	_night_emissive_mats.clear()
	_night_connected = false


static func ensure_night_hook() -> void:
	if _night_connected:
		return
	if Engine.get_main_loop() is SceneTree:
		var tree := Engine.get_main_loop() as SceneTree
		var tod := tree.root.get_node_or_null("TimeOfDayManager")
		if tod != null and tod.has_signal("night_mode_changed"):
			if not tod.night_mode_changed.is_connected(_on_night_mode_changed):
				tod.night_mode_changed.connect(_on_night_mode_changed)
			_night_connected = true
			_on_night_mode_changed(tod.is_night)


static func get_mat(key: String, color: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	_cache[key] = mat
	return mat


static func get_night_emissive_mat(key: String, day_color: Color, emit_color: Color, energy: float = 1.6, roughness: float = 0.35, metallic: float = 0.2) -> StandardMaterial3D:
	ensure_night_hook()
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = day_color
	mat.roughness = roughness
	mat.metallic = metallic
	mat.emission_enabled = false
	mat.emission = emit_color
	mat.emission_energy_multiplier = energy
	mat.set_meta("night_energy", energy)
	_cache[key] = mat
	_night_emissive_mats.append(mat)
	if Engine.get_main_loop() is SceneTree:
		var tod := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("TimeOfDayManager")
		if tod != null and tod.is_night:
			mat.emission_enabled = true
	return mat


static func get_always_emissive_mat(key: String, color: Color, energy: float = 2.0) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.25
	_cache[key] = mat
	return mat


static func _on_night_mode_changed(is_night: bool) -> void:
	var valid: Array[StandardMaterial3D] = []
	for mat in _night_emissive_mats:
		if is_instance_valid(mat):
			mat.emission_enabled = is_night
			valid.append(mat)
	_night_emissive_mats = valid
