class_name GameHUD
extends CanvasLayer

var _money_label: Label = null
var _money_delta_label: Label = null
var _money_delta_timer: float = 0.0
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
var _nitro_bar: ProgressBar = null
var _veh_hp_bar: ProgressBar = null
var _veh_hp_fill: StyleBoxFlat = null
var _radio_mini_label: Label = null

var _mission_panel: PanelContainer = null
var _mission_title_label: Label = null
var _mission_target_label: Label = null
var _mission_meta_label: Label = null

var _arrest_panel: PanelContainer = null
var _arrest_bar: ProgressBar = null

var _damage_vignette: ColorRect = null
var _damage_flash: float = 0.0

var _radio_toast: PanelContainer = null
var _radio_toast_title: Label = null
var _radio_toast_sub: Label = null
var _radio_toast_timer: float = 0.0

var _banner_panel: PanelContainer = null
var _banner_title: Label = null
var _banner_sub: Label = null
var _banner_timer: float = 0.0

var _pause_overlay: ColorRect = null
var _pause_stats_label: Label = null
var _mute_btn: Button = null
var _busted_overlay: ColorRect = null
var _busted_title: Label = null

var _blink_time: float = 0.0
var _wanted_stars: int = 0
var _wanted_cooling: bool = false
var _drift_display_score: int = 0
var _drift_display_mult: int = 1
var _drift_display_active: bool = false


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
	GameState.money_delta.connect(_on_money_delta)
	GameState.health_changed.connect(_refresh_health)
	GameState.damage_taken.connect(_on_damage_taken)
	GameState.district_changed.connect(_refresh_location)
	GameState.interact_prompt_changed.connect(_refresh_prompt)
	GameState.status_banner.connect(_show_banner)
	GameState.drift_updated.connect(_on_drift_updated)
	GameState.mission_updated.connect(_on_mission_updated)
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

	# 0. DAMAGE FLASH VIGNETTE (subtle red full-screen flash on impact)
	_damage_vignette = ColorRect.new()
	_damage_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_vignette.color = Color(0.88, 0.10, 0.10, 0.0)
	root.add_child(_damage_vignette)

	# 1. TOP-LEFT ACTIVE MISSION CARD
	_mission_panel = PanelContainer.new()
	_mission_panel.offset_left = 18
	_mission_panel.offset_right = 315
	_mission_panel.offset_top = 16
	_mission_panel.offset_bottom = 104
	_mission_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.09, 0.12, 0.84), Color(0.28, 0.92, 0.56, 0.85)))
	_mission_panel.visible = false
	root.add_child(_mission_panel)

	var m_vbox := VBoxContainer.new()
	m_vbox.add_theme_constant_override("separation", 3)
	_mission_panel.add_child(m_vbox)

	_mission_title_label = Label.new()
	_mission_title_label.add_theme_font_size_override("font_size", 14)
	_mission_title_label.add_theme_color_override("font_color", Color(0.32, 0.95, 0.58))
	m_vbox.add_child(_mission_title_label)

	_mission_target_label = Label.new()
	_mission_target_label.add_theme_font_size_override("font_size", 15)
	_mission_target_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	m_vbox.add_child(_mission_target_label)

	_mission_meta_label = Label.new()
	_mission_meta_label.add_theme_font_size_override("font_size", 13)
	_mission_meta_label.add_theme_color_override("font_color", Color(0.95, 0.84, 0.36))
	m_vbox.add_child(_mission_meta_label)

	# 2. TOP-RIGHT CLASSIC GTA STATUS PANEL (Clock, Tenge, Health, Wanted Stars)
	var top_right := PanelContainer.new()
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.offset_left = -285
	top_right.offset_right = -18
	top_right.offset_top = 16
	top_right.offset_bottom = 162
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

	_money_delta_label = Label.new()
	_money_delta_label.text = ""
	_money_delta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money_delta_label.add_theme_font_size_override("font_size", 12)
	_money_delta_label.visible = false
	tr_vbox.add_child(_money_delta_label)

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

	# 3. BOTTOM-LEFT RADAR & STREET BADGE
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

	# 4. BOTTOM-RIGHT DRIVING SPEEDOMETER, NITRO, DRIFT & VEHICLE CONDITION PANEL
	_vehicle_panel = PanelContainer.new()
	_vehicle_panel.anchor_left = 1.0
	_vehicle_panel.anchor_right = 1.0
	_vehicle_panel.anchor_top = 1.0
	_vehicle_panel.anchor_bottom = 1.0
	_vehicle_panel.offset_left = -296
	_vehicle_panel.offset_right = -18
	_vehicle_panel.offset_top = -176
	_vehicle_panel.offset_bottom = -18
	_vehicle_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.08, 0.11, 0.82), Color(0.32, 0.72, 0.98, 0.75)))
	_vehicle_panel.visible = false
	root.add_child(_vehicle_panel)

	var vp_vbox := VBoxContainer.new()
	vp_vbox.add_theme_constant_override("separation", 4)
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
	_drift_label.add_theme_color_override("font_color", Color(1.0, 0.56, 0.22))
	_drift_label.visible = false
	spd_row.add_child(_drift_label)

	_speed_label = Label.new()
	_speed_label.text = "0 км/ч"
	_speed_label.add_theme_font_size_override("font_size", 30)
	_speed_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	spd_row.add_child(_speed_label)

	# Nitro bar row
	var nitro_row := HBoxContainer.new()
	nitro_row.add_theme_constant_override("separation", 6)
	vp_vbox.add_child(nitro_row)
	var nitro_lbl := Label.new()
	nitro_lbl.text = "НИТРО"
	nitro_lbl.add_theme_font_size_override("font_size", 10)
	nitro_lbl.add_theme_color_override("font_color", Color(0.45, 0.86, 1.0))
	nitro_lbl.custom_minimum_size = Vector2(46, 0)
	nitro_row.add_child(nitro_lbl)

	_nitro_bar = ProgressBar.new()
	_nitro_bar.min_value = 0.0
	_nitro_bar.max_value = 100.0
	_nitro_bar.value = 100.0
	_nitro_bar.show_percentage = false
	_nitro_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nitro_bar.custom_minimum_size = Vector2(0, 9)
	var nb_bg := StyleBoxFlat.new()
	nb_bg.bg_color = Color(0.08, 0.14, 0.22, 0.9)
	nb_bg.set_corner_radius_all(3)
	var nb_fill := StyleBoxFlat.new()
	nb_fill.bg_color = Color(0.24, 0.78, 1.0, 1.0)
	nb_fill.set_corner_radius_all(3)
	_nitro_bar.add_theme_stylebox_override("background", nb_bg)
	_nitro_bar.add_theme_stylebox_override("fill", nb_fill)
	nitro_row.add_child(_nitro_bar)

	# Vehicle durability bar row
	var vhp_row := HBoxContainer.new()
	vhp_row.add_theme_constant_override("separation", 6)
	vp_vbox.add_child(vhp_row)
	var vhp_lbl := Label.new()
	vhp_lbl.text = "КУЗОВ"
	vhp_lbl.add_theme_font_size_override("font_size", 10)
	vhp_lbl.add_theme_color_override("font_color", Color(0.76, 0.84, 0.88))
	vhp_lbl.custom_minimum_size = Vector2(46, 0)
	vhp_row.add_child(vhp_lbl)

	_veh_hp_bar = ProgressBar.new()
	_veh_hp_bar.min_value = 0.0
	_veh_hp_bar.max_value = 100.0
	_veh_hp_bar.value = 100.0
	_veh_hp_bar.show_percentage = false
	_veh_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_veh_hp_bar.custom_minimum_size = Vector2(0, 9)
	var vbg := StyleBoxFlat.new()
	vbg.bg_color = Color(0.14, 0.16, 0.18, 0.9)
	vbg.set_corner_radius_all(3)
	_veh_hp_fill = StyleBoxFlat.new()
	_veh_hp_fill.bg_color = Color(0.32, 0.88, 0.48, 1.0)
	_veh_hp_fill.set_corner_radius_all(3)
	_veh_hp_bar.add_theme_stylebox_override("background", vbg)
	_veh_hp_bar.add_theme_stylebox_override("fill", _veh_hp_fill)
	vhp_row.add_child(_veh_hp_bar)

	_radio_mini_label = Label.new()
	_radio_mini_label.text = "[R] ALMATY RETRO FM 101.4"
	_radio_mini_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_radio_mini_label.add_theme_font_size_override("font_size", 11)
	_radio_mini_label.add_theme_color_override("font_color", Color(0.62, 0.82, 0.98))
	vp_vbox.add_child(_radio_mini_label)

	# 5. TOP-CENTER RADIO TOAST, STATUS BANNER & ARREST WARNING BAR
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
	_banner_panel.offset_left = -245
	_banner_panel.offset_right = 245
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

	_arrest_panel = PanelContainer.new()
	_arrest_panel.anchor_left = 0.5
	_arrest_panel.anchor_right = 0.5
	_arrest_panel.offset_left = -160
	_arrest_panel.offset_right = 160
	_arrest_panel.offset_top = 162
	_arrest_panel.offset_bottom = 212
	_arrest_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.18, 0.04, 0.05, 0.90), Color(1.0, 0.24, 0.24, 0.95)))
	_arrest_panel.visible = false
	root.add_child(_arrest_panel)

	var ap_vbox := VBoxContainer.new()
	ap_vbox.add_theme_constant_override("separation", 4)
	_arrest_panel.add_child(ap_vbox)
	var ap_lbl := Label.new()
	ap_lbl.text = "ЗАДЕРЖАНИЕ! УХОДИ!"
	ap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ap_lbl.add_theme_font_size_override("font_size", 13)
	ap_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.28))
	ap_vbox.add_child(ap_lbl)
	_arrest_bar = ProgressBar.new()
	_arrest_bar.min_value = 0.0
	_arrest_bar.max_value = 100.0
	_arrest_bar.show_percentage = false
	_arrest_bar.custom_minimum_size = Vector2(0, 10)
	var ab_bg := StyleBoxFlat.new()
	ab_bg.bg_color = Color(0.12, 0.05, 0.05, 0.95)
	ab_bg.set_corner_radius_all(3)
	var ab_fill := StyleBoxFlat.new()
	ab_fill.bg_color = Color(1.0, 0.22, 0.22, 1.0)
	ab_fill.set_corner_radius_all(3)
	_arrest_bar.add_theme_stylebox_override("background", ab_bg)
	_arrest_bar.add_theme_stylebox_override("fill", ab_fill)
	ap_vbox.add_child(_arrest_bar)

	# 6. BOTTOM-CENTER INTERACT PROMPT & CONTROLS HINT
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
	hint_lbl.offset_left = -355
	hint_lbl.offset_right = 355
	hint_lbl.offset_top = -34
	hint_lbl.offset_bottom = -10
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.text = "WASD: езда | F: авто | Shift: нитро | Space: дрифт | J: такси | R: радио | B/ПКМ: назад | T: +3ч | Esc: пауза"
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
	card.custom_minimum_size = Vector2(490, 440)
	card.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.10, 0.14, 0.96), Color(0.95, 0.78, 0.24, 0.9), 12))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	card.add_child(vbox)

	var h := Label.new()
	h.text = "GTALMATY — ПАУЗА"
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 24)
	h.add_theme_color_override("font_color", Color(0.98, 0.82, 0.28))
	vbox.add_child(h)

	var info := Label.new()
	info.text = "Ориентиры на радаре:\n• КЗ — Гостиница «Казахстан»  |  ПР — Площадь Республики\n• ET — Esentai Tower  |  Г — Горы Заилийского Алатау (Юг)\n• СТО — Ремонт, покраска и снятие розыска (-500 ₸)\n• Т — Алматы Такси [J]  |  ГН — Спринт по Аль-Фараби"
	info.add_theme_font_size_override("font_size", 12)
	info.add_theme_color_override("font_color", Color(0.86, 0.90, 0.95))
	vbox.add_child(info)

	_pause_stats_label = Label.new()
	_pause_stats_label.text = ""
	_pause_stats_label.add_theme_font_size_override("font_size", 12)
	_pause_stats_label.add_theme_color_override("font_color", Color(0.55, 0.92, 0.68))
	vbox.add_child(_pause_stats_label)

	var btn_resume := Button.new()
	btn_resume.text = "Продолжить игру"
	btn_resume.pressed.connect(_toggle_pause)
	vbox.add_child(btn_resume)

	_mute_btn = Button.new()
	_mute_btn.text = "Звук: ВКЛ"
	_mute_btn.pressed.connect(_toggle_audio_mute)
	vbox.add_child(_mute_btn)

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

	# Fade damage red vignette smoothly
	if _damage_flash > 0.0:
		_damage_flash = maxf(0.0, _damage_flash - delta * 2.4)
		_damage_vignette.color = Color(0.88, 0.10, 0.10, _damage_flash * 0.36)

	# Fade money delta notification
	if _money_delta_timer > 0.0:
		_money_delta_timer -= delta
		_money_delta_label.modulate.a = clampf(_money_delta_timer / 0.6, 0.0, 1.0)
		if _money_delta_timer <= 0.0:
			_money_delta_label.visible = false

	# Arrest progress bar
	var arrest_p := WantedManager.arrest_progress
	_arrest_panel.visible = arrest_p > 0.02 and GameState.play_mode != GameState.PlayMode.BUSTED
	if _arrest_panel.visible:
		_arrest_bar.value = arrest_p * 100.0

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

	# Update speedometer, nitro, drift & vehicle durability when driving
	var driving := (GameState.play_mode == GameState.PlayMode.DRIVING and GameState.current_vehicle != null and is_instance_valid(GameState.current_vehicle))
	_vehicle_panel.visible = driving
	if driving:
		var v := GameState.current_vehicle as BaseVehicle
		_car_name_label.text = v.display_name
		_speed_label.text = "%d км/ч" % int(round(v.get_speed_kmh()))
		if _drift_display_active and _drift_display_score >= 20:
			_drift_label.visible = true
			_drift_label.text = "DRIFT ×%d · +%d " % [_drift_display_mult, _drift_display_score]
		elif v.is_handbraking and v.get_speed_kmh() > 18.0:
			_drift_label.visible = true
			_drift_label.text = "DRIFT "
		else:
			_drift_label.visible = false
		_nitro_bar.value = v.nitro_amount
		_veh_hp_bar.value = v.vehicle_health
		if v.vehicle_health > 55.0:
			_veh_hp_fill.bg_color = Color(0.32, 0.88, 0.48, 1.0)
		elif v.vehicle_health > 28.0:
			_veh_hp_fill.bg_color = Color(0.96, 0.74, 0.20, 1.0)
		else:
			_veh_hp_fill.bg_color = Color(0.95, 0.24, 0.22, 1.0)
		var st := RadioManager.get_current_station()
		_radio_mini_label.text = "[R] %s" % st["name"]


func _toggle_pause() -> void:
	var new_paused := not get_tree().paused
	get_tree().paused = new_paused
	_pause_overlay.visible = new_paused
	if new_paused:
		_refresh_pause_stats()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if new_paused else Input.MOUSE_MODE_CAPTURED)


func _toggle_audio_mute() -> void:
	var muted := not AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, muted)
	if _mute_btn != null:
		_mute_btn.text = "Звук: ВЫКЛ" if muted else "Звук: ВКЛ"


func _refresh_pause_stats() -> void:
	if _pause_stats_label == null:
		return
	var race_str := ("%.1f с" % GameState.best_race_time) if GameState.best_race_time > 0.0 else "—"
	_pause_stats_label.text = "Статистика сессии:\n• Заработано: %s ₸  |  Заданий: %d\n• Рекорд дрифта: %d  |  Прыжков: %d\n• Макс. скорость: %d км/ч  |  Лучший спринт: %s" % [
		GameState.format_tenge(GameState.total_earned),
		GameState.missions_completed,
		GameState.best_drift_score,
		GameState.stunt_jumps_completed,
		int(round(GameState.max_speed_kmh)),
		race_str,
	]


func _refresh_money(val: int) -> void:
	_money_label.text = "₸ %s" % GameState.format_tenge(val)


func _on_money_delta(amount: int, reason: String) -> void:
	if _money_delta_label == null or amount == 0:
		return
	var prefix := "+" if amount > 0 else ""
	var suffix := (" · " + reason) if not reason.is_empty() else ""
	_money_delta_label.text = "%s%s ₸%s" % [prefix, GameState.format_tenge(amount), suffix]
	_money_delta_label.add_theme_color_override("font_color", Color(0.45, 0.96, 0.52) if amount > 0 else Color(1.0, 0.42, 0.36))
	_money_delta_label.modulate.a = 1.0
	_money_delta_label.visible = true
	_money_delta_timer = 2.4


func _refresh_health(val: float) -> void:
	_health_bar.value = val


func _on_damage_taken(_amount: float) -> void:
	_damage_flash = 1.0


func _on_drift_updated(score: int, mult: int, active: bool) -> void:
	_drift_display_score = score
	_drift_display_mult = mult
	_drift_display_active = active


func _on_mission_updated(info: Dictionary) -> void:
	if _mission_panel == null:
		return
	var is_active: bool = info.get("active", false)
	_mission_panel.visible = is_active
	if not is_active:
		return
	var col: Color = info.get("color", Color(0.32, 0.95, 0.58))
	_mission_title_label.text = info.get("title", "")
	_mission_title_label.add_theme_color_override("font_color", col)
	_mission_target_label.text = "→ " + str(info.get("target_name", ""))
	var tleft: float = info.get("time_left", 0.0)
	var dist: float = info.get("distance", 0.0)
	_mission_meta_label.text = "⏱ %02d:%02d   ·   %d м" % [int(tleft) / 60, int(tleft) % 60, int(round(dist))]
	_mission_meta_label.add_theme_color_override("font_color", Color(1.0, 0.34, 0.28) if tleft < 10.0 else Color(0.95, 0.84, 0.36))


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
