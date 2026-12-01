extends Node

signal station_changed(station_name: String, subtitle: String)

const STATIONS: Array[Dictionary] = [
	{
		"id": "almaty_retro",
		"name": "ALMATY RETRO FM 101.4",
		"subtitle": "Синт-классика проспекта Абая",
		"bpm": 108.0,
		"bass_notes": [110.0, 110.0, 130.81, 146.83, 130.81, 98.0, 110.0, 82.41],
		"lead_notes": [440.0, 523.25, 587.33, 659.25, 587.33, 523.25, 440.0, 392.0],
		"style": "retro",
	},
	{
		"id": "dostyk_lofi",
		"name": "DOSTYK LO-FI 94.8",
		"subtitle": "Вечерний чилл у подножия гор",
		"bpm": 82.0,
		"bass_notes": [87.31, 87.31, 98.0, 98.0, 110.0, 110.0, 98.0, 82.41],
		"lead_notes": [349.23, 440.0, 523.25, 493.88, 440.0, 392.0, 349.23, 329.63],
		"style": "lofi",
	},
	{
		"id": "alfarabi_phonk",
		"name": "AL-FARABI PHONK 107.0",
		"subtitle": "Ночной дрифт по Аль-Фараби",
		"bpm": 132.0,
		"bass_notes": [65.41, 65.41, 77.78, 65.41, 87.31, 77.78, 65.41, 58.27],
		"lead_notes": [523.25, 622.25, 523.25, 783.99, 698.46, 622.25, 523.25, 466.16],
		"style": "phonk",
	},
	{
		"id": "off",
		"name": "РАДИО ВЫКЛ.",
		"subtitle": "Шум города и двигателя",
		"bpm": 0.0,
		"bass_notes": [],
		"lead_notes": [],
		"style": "off",
	},
]

var current_station_index: int = 0
var is_in_vehicle: bool = false

var _synth_player: AudioStreamPlayer = null
var _file_player: AudioStreamPlayer = null
var _playback: AudioStreamGeneratorPlayback = null
var _sample_rate: float = 22050.0
var _phase_bass: float = 0.0
var _phase_lead: float = 0.0
var _beat_time: float = 0.0
var _custom_tracks: Dictionary = {}
var _using_custom_track: bool = false


func _ready() -> void:
	_scan_custom_tracks()

	_file_player = AudioStreamPlayer.new()
	_file_player.volume_db = -10.0
	add_child(_file_player)
	_file_player.finished.connect(_on_custom_track_finished)

	_synth_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = _sample_rate
	gen.buffer_length = 0.15
	_synth_player.stream = gen
	_synth_player.volume_db = -16.0
	add_child(_synth_player)

	GameState.mode_changed.connect(_on_mode_changed)


func _exit_tree() -> void:
	_stop_all()


func _process(delta: float) -> void:
	if not is_in_vehicle:
		return

	if Input.is_action_just_pressed("radio_next"):
		next_station()

	var station := STATIONS[current_station_index]
	if station["style"] == "off" or _using_custom_track:
		return

	if not _synth_player.playing:
		_synth_player.play()
		_playback = _synth_player.get_stream_playback() as AudioStreamGeneratorPlayback

	if _playback == null:
		return

	_fill_synth_buffer(station, delta)


func next_station() -> void:
	current_station_index = (current_station_index + 1) % STATIONS.size()
	var st := STATIONS[current_station_index]
	station_changed.emit(st["name"], st["subtitle"])
	_apply_station_playback()


func get_current_station() -> Dictionary:
	return STATIONS[current_station_index]


func _on_mode_changed(new_mode: int) -> void:
	is_in_vehicle = (new_mode == GameState.PlayMode.DRIVING)
	if is_in_vehicle:
		var st := STATIONS[current_station_index]
		station_changed.emit(st["name"], st["subtitle"])
		_apply_station_playback()
	else:
		_stop_all()


func _apply_station_playback() -> void:
	_stop_all()
	if not is_in_vehicle:
		return
	var st := STATIONS[current_station_index]
	if st["style"] == "off":
		return
	var sid: String = st["id"]
	if _custom_tracks.has(sid) and (_custom_tracks[sid] as Array).size() > 0:
		var tracks: Array = _custom_tracks[sid]
		var chosen: AudioStream = tracks[randi() % tracks.size()]
		_file_player.stream = chosen
		_file_player.play()
		_using_custom_track = true
	else:
		_using_custom_track = false
		_beat_time = 0.0
		_synth_player.play()
		_playback = _synth_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _stop_all() -> void:
	_using_custom_track = false
	if _file_player != null and _file_player.playing:
		_file_player.stop()
	if _synth_player != null and _synth_player.playing:
		_synth_player.stop()
	_playback = null


func _on_custom_track_finished() -> void:
	if is_in_vehicle and _using_custom_track:
		_apply_station_playback()


func _scan_custom_tracks() -> void:
	var exe_dir := OS.get_executable_path().get_base_dir()
	for st in STATIONS:
		var sid: String = st["id"]
		if sid == "off":
			continue
		var list: Array = []
		var seen: Dictionary = {}

		# 1. Bundled res:// tracks (handles both editor files and exported .import entries)
		var res_dir_path := "res://assets/audio/radio/%s" % sid
		var res_dir := DirAccess.open(res_dir_path)
		if res_dir != null:
			res_dir.list_dir_begin()
			var fname := res_dir.get_next()
			while fname != "":
				if not res_dir.current_is_dir():
					var clean_name := fname.trim_suffix(".import") if fname.ends_with(".import") else fname
					var key := clean_name.to_lower()
					if not seen.has(key) and (key.ends_with(".ogg") or key.ends_with(".mp3") or key.ends_with(".wav")):
						seen[key] = true
						var res := load(res_dir_path + "/" + clean_name)
						if res is AudioStream:
							list.append(res)
				fname = res_dir.get_next()
			res_dir.list_dir_end()

		# 2. External folders usable with exported builds (next to executable & user://)
		var ext_dirs: Array[String] = [
			exe_dir.path_join("assets/audio/radio/" + sid),
			ProjectSettings.globalize_path("user://radio/" + sid),
		]
		for ext_path in ext_dirs:
			var ext_dir := DirAccess.open(ext_path)
			if ext_dir == null:
				continue
			ext_dir.list_dir_begin()
			var efname := ext_dir.get_next()
			while efname != "":
				if not ext_dir.current_is_dir():
					var ekey := efname.to_lower()
					if not seen.has(ekey):
						var full_path := ext_path.path_join(efname)
						var stream := _load_external_audio(full_path)
						if stream != null:
							seen[ekey] = true
							list.append(stream)
				efname = ext_dir.get_next()
			ext_dir.list_dir_end()

		if list.size() > 0:
			_custom_tracks[sid] = list


func _load_external_audio(full_path: String) -> AudioStream:
	var lower := full_path.to_lower()
	if lower.ends_with(".ogg"):
		return AudioStreamOggVorbis.load_from_file(full_path)
	if lower.ends_with(".mp3"):
		var bytes := FileAccess.get_file_as_bytes(full_path)
		if bytes.size() > 0:
			var mp3 := AudioStreamMP3.new()
			mp3.data = bytes
			return mp3
	return null


func _fill_synth_buffer(station: Dictionary, _delta: float) -> void:
	var frames_available := _playback.get_frames_available()
	if frames_available <= 0:
		return

	var bpm: float = station["bpm"]
	var step_sec := 60.0 / bpm / 2.0
	var bass_notes: Array = station["bass_notes"]
	var lead_notes: Array = station["lead_notes"]
	var style: String = station["style"]
	var dt := 1.0 / _sample_rate

	for _i in range(frames_available):
		_beat_time += dt
		var step_idx := int(floor(_beat_time / step_sec))
		var step_pos := fposmod(_beat_time, step_sec) / step_sec

		var bass_freq: float = bass_notes[step_idx % bass_notes.size()]
		var lead_freq: float = lead_notes[(step_idx / 2) % lead_notes.size()]

		_phase_bass = fposmod(_phase_bass + bass_freq * dt, 1.0)
		_phase_lead = fposmod(_phase_lead + lead_freq * dt, 1.0)

		var bass_wave := sin(_phase_bass * TAU)
		var lead_wave := 0.0
		var kick := 0.0

		if style == "phonk":
			# Punchy bass + cowbell-like metallic lead
			bass_wave = clampf(bass_wave * 1.8, -1.0, 1.0) * (1.0 - step_pos * 0.45)
			if step_idx % 2 == 0:
				lead_wave = (1.0 if _phase_lead < 0.5 else -1.0) * exp(-step_pos * 7.0) * 0.35
			if step_idx % 2 == 0:
				kick = sin(step_pos * 28.0) * exp(-step_pos * 10.0) * 0.55
		elif style == "lofi":
			# Warm sine chords
			bass_wave = sin(_phase_bass * TAU) * 0.45
			lead_wave = (sin(_phase_lead * TAU) + 0.35 * sin(_phase_lead * 1.5 * TAU)) * exp(-step_pos * 2.2) * 0.32
			if step_idx % 4 == 0:
				kick = sin(step_pos * 22.0) * exp(-step_pos * 11.0) * 0.35
		else:
			# Almaty Retro FM synth-pop
			bass_wave = (2.0 * _phase_bass - 1.0) * 0.32 * (1.0 - step_pos * 0.35)
			lead_wave = sin(_phase_lead * TAU) * (0.42 if (step_idx % 2 == 0) else 0.22) * (1.0 - step_pos * 0.4)
			if step_idx % 2 == 0:
				kick = sin(step_pos * 25.0) * exp(-step_pos * 12.0) * 0.42

		var sample := clampf((bass_wave * 0.48 + lead_wave * 0.38 + kick * 0.42) * 0.65, -0.9, 0.9)
		_playback.push_frame(Vector2(sample, sample))
