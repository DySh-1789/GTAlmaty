class_name GameHUD
extends CanvasLayer

var _money_label: Label = null
var _clock_label: Label = null
var _stars_label: Label = null
var _health_bar: ProgressBar = null
var _location_label: Label = null
var _district_label: Label = null
var _prompt_label: Label = null

var _vehicle_panel: PanelContainer = null
var _speed_label: Label = null
var _car_name_label: Label = null
var _drift_label: Label = null
var _radio_mini_label: Label = null

var _radio_toast: PanelContainer = null
var _radio_toast_title: Label = null
var _radio_toast_sub: Label = null
var _radio_toast_timer: float = 0.0

var _banner_panel: PanelContainer = null
var _banner_title: Label = null
var _banner_sub: Label = null
var _banner_timer: float = 0.0

var _pause_overlay: ColorRect = null
var _busted_overlay: ColorRect = null
var _busted_title: Label = null

var _blink_time: float = 0.0
var _wanted_stars: int = 0
var _wanted_cooling: bool = false


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_connect_signals()
	_refresh_money(GameState.money)
	_refresh_health(GameState.health)
	_refresh_wanted(WantedManager.wanted_stars, WantedManager.is_cooling_down)
	_refresh_location(GameState.current_street, GameState.current_district)


func _connect_signals() -> void:
	GameState.money_changed.connect(_refresh_money)
	GameState.health_changed.connect(_refresh_health)
	GameState.district_changed.connect(_refresh_location)
	GameState.interact_prompt_changed.connect(_refresh_prompt)
	GameState.status_banner.connect(_show_banner)
	GameState.player_busted.connect(_on_busted)
	GameState.player_respawned.connect(_on_respawned)
	WantedManager.wanted_changed.connect(_refresh_wanted)
	RadioManager.station_changed.connect(_on_radio_changed)


func _make_box_style(bg: Color, border: Color, radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 1. TOP-RIGHT CLASSIC GTA STATUS PANEL (Clock, Tenge, Health, Wanted Stars)
	var top_right := PanelContainer.new()
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.offset_left = -285
	top_right.offset_right = -18
	top_right.offset_top = 16
	top_right.offset_bottom = 148
	top_right.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.08, 0.11, 0.80), Color(0.95, 0.78, 0.24, 0.75)))
	root.add_child(top_right)

	var tr_vbox := VBoxContainer.new()
	tr_vbox.add_theme_constant_override("separation", 4)
	top_right.add_child(tr_vbox)

	var top_row := HBoxContainer.new()
	tr_vbox.add_child(top_row)

	var title_lbl := Label.new()
	title_lbl.text = "GTALMATY"
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.28))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(title_lbl)

	_clock_label = Label.new()
	_clock_label.text = "15:30"
	_clock_label.add_theme_font_size_override("font_size", 16)
	_clock_label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	top_row.add_child(_clock_label)

	_money_label = Label.new()
	_money_label.text = "₸ 15 000"
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money_label.add_theme_font_size_override("font_size", 24)
	_money_label.add_theme_color_override("font_color", Color(0.42, 0.92, 0.48))
	tr_vbox.add_child(_money_label)

	_health_bar = ProgressBar.new()
	_health_bar.min_value = 0.0
	_health_bar.max_value = 100.0
	_health_bar.value = 100.0
	_health_bar.show_percentage = false
	_health_bar.custom_minimum_size = Vector2(0, 12)
	var hb_bg := StyleBoxFlat.new()
	hb_bg.bg_color = Color(0.22, 0.08, 0.08, 0.9)
	hb_bg.set_corner_radius_all(4)
	var hb_fill := StyleBoxFlat.new()
	hb_fill.bg_color = Color(0.92, 0.24, 0.26, 1.0)
	hb_fill.set_corner_radius_all(4)
	_health_bar.add_theme_stylebox_override("background", hb_bg)
	_health_bar.add_theme_stylebox_override("fill", hb_fill)
	tr_vbox.add_child(_health_bar)

	_stars_label = Label.new()
	_stars_label.text = "☆ ☆ ☆ ☆ ☆"
	_stars_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stars_label.add_theme_font_size_override("font_size", 22)
	_stars_label.add_theme_color_override("font_color", Color(0.55, 0.58, 0.62))
	tr_vbox.add_child(_stars_label)

	# 2. BOTTOM-LEFT RADAR & STREET BADGE
	var bl_vbox := VBoxContainer.new()
	bl_vbox.anchor_top = 1.0
	bl_vbox.anchor_bottom = 1.0
	bl_vbox.offset_left = 18
	bl_vbox.offset_right = 240
	bl_vbox.offset_top = -256
	bl_vbox.offset_bottom = -16
	bl_vbox.add_theme_constant_override("separation", 6)
	root.add_child(bl_vbox)

	var radar := MinimapRadar.new()
	bl_vbox.add_child(radar)

	var loc_panel := PanelContainer.new()
	loc_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.08, 0.11, 0.82), Color(0.45, 0.52, 0.62, 0.6), 6))
	bl_vbox.add_child(loc_panel)

	var loc_vbox := VBoxContainer.new()
	loc_vbox.add_theme_constant_override("separation", 1)
	loc_panel.add_child(loc_vbox)

	_location_label = Label.new()
	_location_label.text = "пр. Достык"
	_location_label.add_theme_font_size_override("font_size", 15)
	_location_label.add_theme_color_override("font_color", Color(0.98, 0.85, 0.35))
	loc_vbox.add_child(_location_label)

	_district_label = Label.new()
	_district_label.text = "Гостиница «Казахстан»"
	_district_label.add_theme_font_size_override("font_size", 12)
	_district_label.add_theme_color_override("font_color", Color(0.80, 0.85, 0.92))
	loc_vbox.add_child(_district_label)

	# 3. BOTTOM-RIGHT DRIVING SPEEDOMETER PANEL
	_vehicle_panel = PanelContainer.new()
	_vehicle_panel.anchor_left = 1.0
	_vehicle_panel.anchor_right = 1.0
	_vehicle_panel.anchor_top = 1.0
	_vehicle_panel.anchor_bottom = 1.0
	_vehicle_panel.offset_left = -280
	_vehicle_panel.offset_right = -18
	_vehicle_panel.offset_top = -142
	_vehicle_panel.offset_bottom = -18
	_vehicle_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.08, 0.11, 0.82), Color(0.32, 0.72, 0.98, 0.75)))
	_vehicle_panel.visible = false
	root.add_child(_vehicle_panel)

	var vp_vbox := VBoxContainer.new()
	vp_vbox.add_theme_constant_override("separation", 2)
	_vehicle_panel.add_child(vp_vbox)

	_car_name_label = Label.new()
	_car_name_label.text = "Toyota Camry 70"
	_car_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_car_name_label.add_theme_font_size_override("font_size", 15)
	_car_name_label.add_theme_color_override("font_color", Color(0.98, 0.84, 0.32))
	vp_vbox.add_child(_car_name_label)

	var spd_row := HBoxContainer.new()
	spd_row.alignment = BoxContainer.ALIGNMENT_END
	vp_vbox.add_child(spd_row)

	_drift_label = Label.new()
	_drift_label.text = "DRIFT "
	_drift_label.add_theme_font_size_override("font_size", 14)
	_drift_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.22))
	_drift_label.visible = false
	spd_row.add_child(_drift_label)

	_speed_label = Label.new()
	_speed_label.text = "0 км/ч"
	_speed_label.add_theme_font_size_override("font_size", 32)
	_speed_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	spd_row.add_child(_speed_label)

	_radio_mini_label = Label.new()
	_radio_mini_label.text = "[R] ALMATY RETRO FM 101.4"
	_radio_mini_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_radio_mini_label.add_theme_font_size_override("font_size", 11)
	_radio_mini_label.add_theme_color_override("font_color", Color(0.62, 0.82, 0.98))
	vp_vbox.add_child(_radio_mini_label)

	# 4. TOP-CENTER RADIO TOAST & STATUS BANNER
	_radio_toast = PanelContainer.new()
	_radio_toast.anchor_left = 0.5
	_radio_toast.anchor_right = 0.5
	_radio_toast.offset_left = -180
	_radio_toast.offset_right = 180
	_radio_toast.offset_top = 18
	_radio_toast.offset_bottom = 78
	_radio_toast.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.10, 0.16, 0.88), Color(0.38, 0.78, 1.0, 0.85)))
	_radio_toast.visible = false
	root.add_child(_radio_toast)

	var rt_vbox := VBoxContainer.new()
	_radio_toast.add_child(rt_vbox)
	_radio_toast_title = Label.new()
	_radio_toast_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radio_toast_title.add_theme_font_size_override("font_size", 16)
	_radio_toast_title.add_theme_color_override("font_color", Color(0.45, 0.88, 1.0))
	rt_vbox.add_child(_radio_toast_title)
	_radio_toast_sub = Label.new()
	_radio_toast_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radio_toast_sub.add_theme_font_size_override("font_size", 12)
	_radio_toast_sub.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
	rt_vbox.add_child(_radio_toast_sub)

	_banner_panel = PanelContainer.new()
	_banner_panel.anchor_left = 0.5
	_banner_panel.anchor_right = 0.5
	_banner_panel.offset_left = -220
	_banner_panel.offset_right = 220
	_banner_panel.offset_top = 88
	_banner_panel.offset_bottom = 152
	_banner_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.10, 0.08, 0.08, 0.88), Color(1.0, 0.40, 0.30, 0.90)))
	_banner_panel.visible = false
	root.add_child(_banner_panel)

	var bp_vbox := VBoxContainer.new()
	_banner_panel.add_child(bp_vbox)
	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 19)
	bp_vbox.add_child(_banner_title)
	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 12)
	_banner_sub.add_theme_color_override("font_color", Color(0.90, 0.90, 0.92))
	bp_vbox.add_child(_banner_sub)

	# 5. BOTTOM-CENTER INTERACT PROMPT & CONTROLS HINT
	_prompt_label = Label.new()
	_prompt_label.anchor_left = 0.5
	_prompt_label.anchor_right = 0.5
	_prompt_label.anchor_top = 1.0
	_prompt_label.anchor_bottom = 1.0
	_prompt_label.offset_left = -220
	_prompt_label.offset_right = 220
	_prompt_label.offset_top = -78
	_prompt_label.offset_bottom = -44
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 18)
	_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
	root.add_child(_prompt_label)

	var hint_lbl := Label.new()
	hint_lbl.anchor_left = 0.5
	hint_lbl.anchor_right = 0.5
	hint_lbl.anchor_top = 1.0
	hint_lbl.anchor_bottom = 1.0
	hint_lbl.offset_left = -360
	hint_lbl.offset_right = 360
	hint_lbl.offset_top = -34
	hint_lbl.offset_bottom = -10
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.text = "WASD: движение/езда  |  F: сесть/выйти  |  Space: прыжок/дрифт  |  R: радио  |  V: камера  |  T: время +3ч  |  Esc: пауза"
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94, 0.78))
	root.add_child(hint_lbl)

	_build_pause_overlay(root)
	_build_busted_overlay(root)


func _build_pause_overlay(root: Control) -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.color = Color(0.03, 0.04, 0.07, 0.78)
	_pause_overlay.visible = false
	root.add_child(_pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(440, 360)
	card.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.10, 0.14, 0.96), Color(0.95, 0.78, 0.24, 0.9), 12))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var h := Label.new()
	h.text = "GTALMATY — ПАУЗА"
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 24)
	h.add_theme_color_override("font_color", Color(0.98, 0.82, 0.28))
	vbox.add_child(h)

	var info := Label.new()
	info.text = "Ориентиры на радаре:\n• КЗ — Гостиница «Казахстан» (Достык × Абая)\n• ПР — Площадь Республики (Сатпаева × Назарбаева)\n• ET — Esentai Tower (пр. Аль-Фараби)\n• Г — Горы Заилийского Алатау (Юг / «Вверх»)"
	info.add_theme_font_size_override("font_size", 13)
	info.add_theme_color_override("font_color", Color(0.86, 0.90, 0.95))
	vbox.add_child(info)

	var btn_resume := Button.new()
	btn_resume.text = "Продолжить игру"
	btn_resume.pressed.connect(_toggle_pause)
	vbox.add_child(btn_resume)

	var btn_time := Button.new()
	btn_time.text = "Прокрутить время суток (+3 ч)"
	btn_time.pressed.connect(func(): TimeOfDayManager.advance_hours(3.0))
	vbox.add_child(btn_time)

	var btn_clear := Button.new()
	btn_clear.text = "Сбросить розыск (Чит-код)"
	btn_clear.pressed.connect(func(): WantedManager.clear_wanted())
	vbox.add_child(btn_clear)

	var btn_quit := Button.new()
	btn_quit.text = "Выйти на рабочий стол"
	btn_quit.pressed.connect(func(): get_tree().quit())
	vbox.add_child(btn_quit)


func _build_busted_overlay(root: Control) -> void:
	_busted_overlay = ColorRect.new()
	_busted_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_busted_overlay.color = Color(0.08, 0.02, 0.03, 0.72)
	_busted_overlay.visible = false
	root.add_child(_busted_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_busted_overlay.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	center.add_child(vbox)

	_busted_title = Label.new()
	_busted_title.text = "ЗАДЕРЖАН ЖОЛ ПОЛИЦИЯСЫ"
	_busted_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_busted_title.add_theme_font_size_override("font_size", 42)
	_busted_title.add_theme_color_override("font_color", Color(1.0, 0.30, 0.25))
	vbox.add_child(_busted_title)

	var btn_respawn := Button.new()
	btn_respawn.text = "Возродиться на Площади Республики (-1 000 ₸) [Enter]"
	btn_respawn.custom_minimum_size = Vector2(360, 46)
	btn_respawn.pressed.connect(func(): GameState.respawn_player())
	vbox.add_child(btn_respawn)


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("pause") and GameState.play_mode != GameState.PlayMode.BUSTED:
		_toggle_pause()

	if GameState.play_mode == GameState.PlayMode.BUSTED and Input.is_action_just_pressed("ui_accept"):
		GameState.respawn_player()

	_clock_label.text = TimeOfDayManager.get_time_string()

	if _wanted_stars > 0:
		_blink_time += delta * 6.0
		if _wanted_cooling:
			_stars_label.modulate.a = 0.35 + 0.65 * absf(sin(_blink_time))
		else:
			_stars_label.modulate.a = 1.0
			var red := fposmod(_blink_time, 2.0) < 1.0
			_stars_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.20) if red else Color(0.45, 0.75, 1.0))
	else:
		_stars_label.modulate.a = 1.0

	if _radio_toast_timer > 0.0:
		_radio_toast_timer -= delta
		if _radio_toast_timer <= 0.0:
			_radio_toast.visible = false

	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_banner_panel.visible = false

	# Update speedometer when driving
	var driving := (GameState.play_mode == GameState.PlayMode.DRIVING and GameState.current_vehicle != null and is_instance_valid(GameState.current_vehicle))
	_vehicle_panel.visible = driving
	if driving:
		var v := GameState.current_vehicle as BaseVehicle
		_car_name_label.text = v.display_name
		_speed_label.text = "%d км/ч" % int(round(v.get_speed_kmh()))
		_drift_label.visible = v.is_handbraking and v.get_speed_kmh() > 18.0
		var st := RadioManager.get_current_station()
		_radio_mini_label.text = "[R] %s" % st["name"]


func _toggle_pause() -> void:
	var new_paused := not get_tree().paused
	get_tree().paused = new_paused
	_pause_overlay.visible = new_paused
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if new_paused else Input.MOUSE_MODE_CAPTURED)


func _refresh_money(val: int) -> void:
	_money_label.text = "₸ %d" % val


func _refresh_health(val: float) -> void:
	_health_bar.value = val


func _refresh_wanted(stars: int, cooling: bool) -> void:
	_wanted_stars = stars
	_wanted_cooling = cooling
	var s := ""
	for i in range(5):
		s += ("★ " if i < stars else "☆ ")
	_stars_label.text = s.strip_edges()
	if stars == 0:
		_stars_label.add_theme_color_override("font_color", Color(0.45, 0.48, 0.54))


func _refresh_location(street: String, district: String) -> void:
	_location_label.text = street
	_district_label.text = district


func _refresh_prompt(text: String) -> void:
	_prompt_label.text = text


func _on_radio_changed(st_name: String, st_sub: String) -> void:
	_radio_toast_title.text = "📻  " + st_name
	_radio_toast_sub.text = st_sub
	_radio_toast.visible = true
	_radio_toast_timer = 3.2


func _show_banner(title: String, subtitle: String, color: Color) -> void:
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", color)
	_banner_sub.text = subtitle
	_banner_panel.visible = true
	_banner_timer = 3.8


func _on_busted(reason: String) -> void:
	_busted_title.text = reason
	_busted_overlay.visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _on_respawned() -> void:
	_busted_overlay.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
