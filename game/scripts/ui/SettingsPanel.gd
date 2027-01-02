extends VBoxContainer
class_name SettingsPanel

# Consolidated tabbed Settings panel for the Main Menu:
# Tabs: Display | Graphics | Audio | Controls | VR (OpenXR)

signal back_requested()

const VRSettingsPanelScript := preload("res://scripts/ui/VRSettingsPanel.gd")
const MSAA_LABELS := ["OFF", "2x MSAA", "4x MSAA"]
const SHADOW_LABELS := ["LOW", "MEDIUM", "HIGH"]
const TABS := [
	{"id": "display", "label": "DISPLAY"},
	{"id": "graphics", "label": "GRAPHICS"},
	{"id": "audio", "label": "AUDIO"},
	{"id": "controls", "label": "CONTROLS"},
	{"id": "vr", "label": "VR"},
]

var _active_tab: String = "display"
var _tab_btns: Dictionary = {}
var _tab_pages: Dictionary = {}

# Display controls
var _fullscreen_btn: Button
var _vsync_btn: Button
var _camera_view_btn: Button
var _fov_lbl: Label
var _fov_slider: HSlider

# Graphics controls
var _msaa_btn: Button
var _shadows_btn: Button
var _res_scale_lbl: Label
var _res_scale_slider: HSlider

# Audio controls
var _vol_lbl: Label
var _vol_slider: HSlider
var _voice_enable_btn: Button
var _voice_channel_btn: Button
var _voice_mode_btn: Button
var _voice_vol_lbl: Label
var _voice_vol_slider: HSlider
var _voice_device_opt: OptionButton
var _voice_vad_lbl: Label
var _voice_vad_slider: HSlider
var _voice_meter_bar: ProgressBar

# Controls controls
var _ctrl_status_lbl: Label
var _mouse_sens_lbl: Label
var _mouse_sens_slider: HSlider
var _ctrl_sens_lbl: Label
var _ctrl_sens_slider: HSlider
var _deadzone_lbl: Label
var _deadzone_slider: HSlider
var _invert_y_btn: Button
var _rumble_btn: Button
var _handed_btn: Button

# Embedded VR Settings tab
var _vr_panel: VBoxContainer


func _ready() -> void:
	name = "SettingsPanel"
	add_theme_constant_override("separation", 10)
	_build_ui()
	if not GameConfig.input_mode_changed.is_connected(_on_controller_state_changed):
		GameConfig.input_mode_changed.connect(_on_controller_state_changed)
	if not GameConfig.controller_type_changed.is_connected(_on_controller_type_changed):
		GameConfig.controller_type_changed.connect(_on_controller_type_changed)
	select_tab("display")
	refresh()


func _exit_tree() -> void:
	if GameConfig.input_mode_changed.is_connected(_on_controller_state_changed):
		GameConfig.input_mode_changed.disconnect(_on_controller_state_changed)
	if GameConfig.controller_type_changed.is_connected(_on_controller_type_changed):
		GameConfig.controller_type_changed.disconnect(_on_controller_type_changed)


func _on_controller_state_changed(_using_ctrl: bool) -> void:
	_update_controller_status_label()


func _on_controller_type_changed(_fam: String) -> void:
	_update_controller_status_label()


func focus_default() -> void:
	if _tab_btns.has(_active_tab):
		(_tab_btns[_active_tab] as Button).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed and (jb.button_index == JOY_BUTTON_LEFT_SHOULDER or jb.button_index == JOY_BUTTON_RIGHT_SHOULDER):
			var cur_i := 0
			for i in range(TABS.size()):
				if str(TABS[i]["id"]) == _active_tab:
					cur_i = i
					break
			var step := -1 if jb.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
			var next_i := (cur_i + step + TABS.size()) % TABS.size()
			SoundSynth.play_sfx("ui_pop")
			select_tab(str(TABS[next_i]["id"]))
			focus_default()
			get_viewport().set_input_as_handled()


func _make_section_hdr(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.12, 0.50, 0.84))
	return l


func _make_slider_lbl() -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(0.20, 0.30, 0.44))
	return l


func _build_ui() -> void:
	var hdr := Label.new()
	hdr.name = "SettingsHeader"
	hdr.text = "SETTINGS"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 18)
	hdr.add_theme_color_override("font_color", Color(0.12, 0.52, 0.88))
	add_child(hdr)

	# Category tab bar
	var tab_row := HBoxContainer.new()
	tab_row.name = "SettingsTabBar"
	tab_row.add_theme_constant_override("separation", 6)
	add_child(tab_row)

	_tab_btns.clear()
	for t in TABS:
		var tid := str(t["id"])
		var tb := Button.new()
		tb.name = "SettingsTab_%s" % tid
		tb.text = str(t["label"])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tid_cap := tid
		tb.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop")
			select_tab(tid_cap)
		)
		tab_row.add_child(tb)
		_tab_btns[tid] = tb

	# Content host holding one page per category
	var content_host := VBoxContainer.new()
	content_host.name = "SettingsPagesHost"
	content_host.custom_minimum_size = Vector2(0, 390)
	content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_host.add_theme_constant_override("separation", 8)
	add_child(content_host)

	_tab_pages.clear()
	_tab_pages["display"] = _build_display_page()
	_tab_pages["graphics"] = _build_graphics_page()
	_tab_pages["audio"] = _build_audio_page()
	_tab_pages["controls"] = _build_controls_page()
	_tab_pages["vr"] = _build_vr_page()

	for k in _tab_pages.keys():
		var page: Control = _tab_pages[k]
		page.visible = false
		content_host.add_child(page)

	# Back button
	var back_btn := Button.new()
	back_btn.name = "SettingsBackButton"
	back_btn.text = "← BACK"
	UIStyle.style_button(back_btn, Color(0.76, 0.82, 0.90), Color(0.18, 0.28, 0.42), 14)
	back_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop", -3.0, 0.92)
		back_requested.emit()
	)
	add_child(back_btn)


func _build_display_page() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "DisplaySettingsPage"
	page.add_theme_constant_override("separation", 10)

	page.add_child(_make_section_hdr("WINDOW & CAMERA"))

	var win_row := HBoxContainer.new()
	win_row.add_theme_constant_override("separation", 8)
	page.add_child(win_row)

	_fullscreen_btn = Button.new()
	_fullscreen_btn.name = "SettingsFullscreenButton"
	_fullscreen_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fullscreen_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.toggle_fullscreen()
		refresh()
	)
	win_row.add_child(_fullscreen_btn)

	_vsync_btn = Button.new()
	_vsync_btn.name = "SettingsVsyncButton"
	_vsync_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vsync_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.vsync_enabled = not GameConfig.vsync_enabled
		GameConfig.apply_display_graphics_settings()
		GameConfig.save_settings()
		refresh()
	)
	win_row.add_child(_vsync_btn)

	_camera_view_btn = Button.new()
	_camera_view_btn.name = "SettingsCameraViewButton"
	_camera_view_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.third_person_camera = not GameConfig.third_person_camera
		GameConfig.save_settings()
		refresh()
	)
	page.add_child(_camera_view_btn)

	_fov_lbl = _make_slider_lbl()
	page.add_child(_fov_lbl)

	_fov_slider = HSlider.new()
	_fov_slider.name = "SettingsFovSlider"
	_fov_slider.min_value = 70.0
	_fov_slider.max_value = 105.0
	_fov_slider.step = 1.0
	_fov_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.fov = v
		GameConfig.save_settings()
		_update_slider_labels()
	)
	page.add_child(_fov_slider)

	return page


func _build_graphics_page() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "GraphicsSettingsPage"
	page.add_theme_constant_override("separation", 10)

	page.add_child(_make_section_hdr("3D QUALITY & PERFORMANCE"))

	var qual_row := HBoxContainer.new()
	qual_row.add_theme_constant_override("separation", 8)
	page.add_child(qual_row)

	_msaa_btn = Button.new()
	_msaa_btn.name = "SettingsMsaaButton"
	_msaa_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msaa_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.graphics_msaa = (GameConfig.graphics_msaa + 1) % 3
		GameConfig.apply_display_graphics_settings()
		GameConfig.save_settings()
		refresh()
	)
	qual_row.add_child(_msaa_btn)

	_shadows_btn = Button.new()
	_shadows_btn.name = "SettingsShadowsButton"
	_shadows_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shadows_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.graphics_shadows = (GameConfig.graphics_shadows + 1) % 3
		GameConfig.apply_display_graphics_settings()
		GameConfig.save_settings()
		refresh()
	)
	qual_row.add_child(_shadows_btn)

	_res_scale_lbl = _make_slider_lbl()
	page.add_child(_res_scale_lbl)

	_res_scale_slider = HSlider.new()
	_res_scale_slider.name = "SettingsRenderScaleSlider"
	_res_scale_slider.min_value = 0.70
	_res_scale_slider.max_value = 1.00
	_res_scale_slider.step = 0.05
	_res_scale_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.graphics_render_scale = v
		GameConfig.apply_display_graphics_settings()
		GameConfig.save_settings()
		_update_slider_labels()
	)
	page.add_child(_res_scale_slider)

	return page


func _build_audio_page() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "AudioSettingsPage"
	page.add_theme_constant_override("separation", 10)

	page.add_child(_make_section_hdr("SOUND & VOLUME"))

	_vol_lbl = _make_slider_lbl()
	page.add_child(_vol_lbl)

	_vol_slider = HSlider.new()
	_vol_slider.name = "SettingsMasterVolumeSlider"
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 1.0
	_vol_slider.step = 0.05
	_vol_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.master_volume = v
		GameConfig.apply_master_volume()
		GameConfig.save_settings()
		_update_slider_labels()
	)
	page.add_child(_vol_slider)

	var test_sfx_btn := Button.new()
	test_sfx_btn.name = "SettingsTestAudioButton"
	test_sfx_btn.text = "TEST SOUND"
	UIStyle.style_button(test_sfx_btn, Color(0.18, 0.74, 0.62), Color.WHITE, 13)
	test_sfx_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("goal_horn", -5.0, 1.05)
	)
	page.add_child(test_sfx_btn)

	page.add_child(_make_section_hdr("PROXIMITY VOICE CHAT"))

	var v_row := HBoxContainer.new()
	v_row.add_theme_constant_override("separation", 8)
	page.add_child(v_row)

	_voice_enable_btn = Button.new()
	_voice_enable_btn.name = "SettingsVoiceEnableButton"
	_voice_enable_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voice_enable_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.voice_enabled = not GameConfig.voice_enabled
		VoiceChatManager.apply_voice_volume()
		GameConfig.save_settings()
		refresh()
	)
	v_row.add_child(_voice_enable_btn)

	_voice_channel_btn = Button.new()
	_voice_channel_btn.name = "SettingsVoiceChannelButton"
	_voice_channel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voice_channel_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		VoiceChatManager.set_team_only(not GameConfig.voice_team_only)
		refresh()
	)
	v_row.add_child(_voice_channel_btn)

	_voice_mode_btn = Button.new()
	_voice_mode_btn.name = "SettingsVoiceModeButton"
	_voice_mode_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.voice_mode = "open" if GameConfig.voice_mode == "ptt" else "ptt"
		GameConfig.save_settings()
		VoiceChatManager.mic_state_changed.emit()
		refresh()
	)
	page.add_child(_voice_mode_btn)

	_voice_vol_lbl = _make_slider_lbl()
	page.add_child(_voice_vol_lbl)

	_voice_vol_slider = HSlider.new()
	_voice_vol_slider.name = "SettingsVoiceVolumeSlider"
	_voice_vol_slider.min_value = 0.0
	_voice_vol_slider.max_value = 1.5
	_voice_vol_slider.step = 0.05
	_voice_vol_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.voice_volume = v
		VoiceChatManager.apply_voice_volume()
		GameConfig.save_settings()
		_update_slider_labels()
	)
	page.add_child(_voice_vol_slider)

	var dev_row := HBoxContainer.new()
	dev_row.add_theme_constant_override("separation", 8)
	page.add_child(dev_row)

	var dev_lbl := _make_slider_lbl()
	dev_lbl.text = "Microphone:"
	dev_row.add_child(dev_lbl)

	_voice_device_opt = OptionButton.new()
	_voice_device_opt.name = "SettingsVoiceDeviceOption"
	_voice_device_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voice_device_opt.clip_text = true
	_voice_device_opt.item_selected.connect(func(idx: int) -> void:
		var dname := _voice_device_opt.get_item_text(idx)
		VoiceChatManager.set_input_device(dname)
		GameConfig.save_settings()
	)
	dev_row.add_child(_voice_device_opt)

	_voice_vad_lbl = _make_slider_lbl()
	page.add_child(_voice_vad_lbl)

	_voice_vad_slider = HSlider.new()
	_voice_vad_slider.name = "SettingsVoiceThresholdSlider"
	_voice_vad_slider.min_value = 0.005
	_voice_vad_slider.max_value = 0.12
	_voice_vad_slider.step = 0.005
	_voice_vad_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.voice_vad_threshold = v
		GameConfig.save_settings()
		_update_slider_labels()
	)
	page.add_child(_voice_vad_slider)

	var meter_row := HBoxContainer.new()
	meter_row.add_theme_constant_override("separation", 8)
	page.add_child(meter_row)

	var meter_lbl := _make_slider_lbl()
	meter_lbl.text = "Mic Level:"
	meter_row.add_child(meter_lbl)

	_voice_meter_bar = ProgressBar.new()
	_voice_meter_bar.name = "SettingsMicLevelBar"
	_voice_meter_bar.min_value = 0.0
	_voice_meter_bar.max_value = 100.0
	_voice_meter_bar.show_percentage = false
	_voice_meter_bar.custom_minimum_size = Vector2(0, 14)
	_voice_meter_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter_row.add_child(_voice_meter_bar)

	return page


func _process(_delta: float) -> void:
	if _voice_meter_bar != null and _active_tab == "audio" and is_visible_in_tree():
		_voice_meter_bar.value = clampf(VoiceChatManager.local_mic_level * 100.0, 0.0, 100.0)


func _build_controls_page() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "ControlsSettingsPage"
	page.add_theme_constant_override("separation", 9)

	page.add_child(_make_section_hdr("MOUSE & CONTROLLER"))

	_ctrl_status_lbl = Label.new()
	_ctrl_status_lbl.name = "DetectedControllerLabel"
	_ctrl_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_ctrl_status_lbl.add_theme_font_size_override("font_size", 12)
	_ctrl_status_lbl.add_theme_color_override("font_color", Color(0.10, 0.56, 0.42))
	page.add_child(_ctrl_status_lbl)

	_mouse_sens_lbl = _make_slider_lbl()
	page.add_child(_mouse_sens_lbl)

	_mouse_sens_slider = HSlider.new()
	_mouse_sens_slider.name = "SettingsMouseSensSlider"
	_mouse_sens_slider.min_value = 0.0008
	_mouse_sens_slider.max_value = 0.0060
	_mouse_sens_slider.step = 0.0002
	_mouse_sens_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.mouse_sensitivity = v
		GameConfig.save_settings()
		_update_slider_labels()
	)
	page.add_child(_mouse_sens_slider)

	_ctrl_sens_lbl = _make_slider_lbl()
	page.add_child(_ctrl_sens_lbl)

	_ctrl_sens_slider = HSlider.new()
	_ctrl_sens_slider.name = "SettingsControllerSensSlider"
	_ctrl_sens_slider.min_value = 0.8
	_ctrl_sens_slider.max_value = 6.0
	_ctrl_sens_slider.step = 0.2
	_ctrl_sens_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.controller_sensitivity = v
		GameConfig.save_settings()
		_update_slider_labels()
	)
	page.add_child(_ctrl_sens_slider)

	_deadzone_lbl = _make_slider_lbl()
	page.add_child(_deadzone_lbl)

	_deadzone_slider = HSlider.new()
	_deadzone_slider.name = "SettingsDeadzoneSlider"
	_deadzone_slider.min_value = 0.05
	_deadzone_slider.max_value = 0.35
	_deadzone_slider.step = 0.01
	_deadzone_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.controller_deadzone = v
		GameConfig.apply_controller_deadzone()
		GameConfig.save_settings()
		_update_slider_labels()
	)
	page.add_child(_deadzone_slider)

	var toggle_row := HBoxContainer.new()
	toggle_row.add_theme_constant_override("separation", 8)
	page.add_child(toggle_row)

	_invert_y_btn = Button.new()
	_invert_y_btn.name = "SettingsInvertYButton"
	_invert_y_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_invert_y_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.invert_y = not GameConfig.invert_y
		GameConfig.save_settings()
		refresh()
	)
	toggle_row.add_child(_invert_y_btn)

	_rumble_btn = Button.new()
	_rumble_btn.name = "SettingsRumbleButton"
	_rumble_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rumble_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.controller_vibration = not GameConfig.controller_vibration
		GameConfig.save_settings()
		refresh()
	)
	toggle_row.add_child(_rumble_btn)

	_handed_btn = Button.new()
	_handed_btn.name = "SettingsHandednessButton"
	_handed_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.left_handed = not GameConfig.left_handed
		GameConfig.save_settings()
		refresh()
	)
	page.add_child(_handed_btn)

	return page


func _build_vr_page() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "VRSettingsPage"
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vr_panel = VRSettingsPanelScript.new()
	_vr_panel.set("embedded", true)
	page.add_child(_vr_panel)
	return page


func select_tab(tab_id: String) -> void:
	if not _tab_pages.has(tab_id):
		tab_id = "display"
	_active_tab = tab_id
	for tid in _tab_pages.keys():
		var page: Control = _tab_pages[tid]
		page.visible = (tid == tab_id)
	for tid in _tab_btns.keys():
		var btn: Button = _tab_btns[tid]
		var active: bool = (tid == tab_id)
		var bg := Color(0.16, 0.70, 0.98) if active else Color(0.80, 0.86, 0.93)
		var fg := Color.WHITE if active else Color(0.20, 0.30, 0.44)
		UIStyle.style_button(btn, bg, fg, 12)
	if tab_id == "vr" and _vr_panel != null:
		_vr_panel.call("refresh")


func refresh() -> void:
	if _fullscreen_btn != null:
		_fullscreen_btn.text = "Display: %s" % ("FULLSCREEN" if GameConfig.is_fullscreen() else "WINDOWED")
		UIStyle.style_button(_fullscreen_btn, Color(0.24, 0.60, 0.92), Color.WHITE, 13)
	if _vsync_btn != null:
		_vsync_btn.text = "VSync: %s" % ("ON" if GameConfig.vsync_enabled else "OFF")
		UIStyle.style_button(_vsync_btn, Color(0.16, 0.74, 0.60) if GameConfig.vsync_enabled else Color(0.62, 0.70, 0.78), Color.WHITE, 13)
	if _camera_view_btn != null:
		_camera_view_btn.text = "Default Camera: %s" % ("THIRD-PERSON" if GameConfig.third_person_camera else "FIRST-PERSON")
		UIStyle.style_button(_camera_view_btn, Color(0.38, 0.54, 0.92), Color.WHITE, 13)

	if _msaa_btn != null:
		_msaa_btn.text = "Anti-Aliasing: %s" % MSAA_LABELS[clampi(GameConfig.graphics_msaa, 0, 2)]
		UIStyle.style_button(_msaa_btn, Color(0.28, 0.56, 0.90), Color.WHITE, 13)
	if _shadows_btn != null:
		_shadows_btn.text = "Shadows: %s" % SHADOW_LABELS[clampi(GameConfig.graphics_shadows, 0, 2)]
		UIStyle.style_button(_shadows_btn, Color(0.34, 0.52, 0.86), Color.WHITE, 13)

	if _invert_y_btn != null:
		_invert_y_btn.text = "Invert Y: %s" % ("ON" if GameConfig.invert_y else "OFF")
		UIStyle.style_button(_invert_y_btn, Color(0.56, 0.48, 0.96) if GameConfig.invert_y else Color(0.62, 0.70, 0.78), Color.WHITE, 13)
	if _rumble_btn != null:
		_rumble_btn.text = "Rumble: %s" % ("ON" if GameConfig.controller_vibration else "OFF")
		UIStyle.style_button(_rumble_btn, Color(0.46, 0.56, 0.92) if GameConfig.controller_vibration else Color(0.62, 0.70, 0.78), Color.WHITE, 13)
	if _handed_btn != null:
		_handed_btn.text = "Stick Handedness: %s" % ("LEFT-HANDED" if GameConfig.left_handed else "RIGHT-HANDED")
		UIStyle.style_button(_handed_btn, Color(0.22, 0.64, 0.86), Color.WHITE, 13)

	if _fov_slider != null:
		_fov_slider.set_value_no_signal(GameConfig.fov)
	if _res_scale_slider != null:
		_res_scale_slider.set_value_no_signal(GameConfig.graphics_render_scale)
	if _vol_slider != null:
		_vol_slider.set_value_no_signal(GameConfig.master_volume)
	if _voice_enable_btn != null:
		_voice_enable_btn.text = "Voice Chat: %s" % ("ON" if GameConfig.voice_enabled else "OFF")
		UIStyle.style_button(_voice_enable_btn, Color(0.16, 0.74, 0.60) if GameConfig.voice_enabled else Color(0.62, 0.70, 0.78), Color.WHITE, 12)
	if _voice_channel_btn != null:
		_voice_channel_btn.text = "Channel: %s" % ("TEAM ONLY" if GameConfig.voice_team_only else "ALL PROXIMITY")
		UIStyle.style_button(_voice_channel_btn, Color(0.24, 0.56, 0.94) if GameConfig.voice_team_only else Color(0.22, 0.68, 0.78), Color.WHITE, 12)
	if _voice_mode_btn != null:
		var is_ptt := (GameConfig.voice_mode != "open")
		_voice_mode_btn.text = "Mic Mode: %s  (M = Mute)" % ("PUSH-TO-TALK (%s)" % GameConfig.get_glyph("voice_ptt") if is_ptt else "OPEN MIC (VAD)")
		UIStyle.style_button(_voice_mode_btn, Color(0.32, 0.54, 0.90) if is_ptt else Color(0.92, 0.56, 0.22), Color.WHITE, 12)
	if _voice_vol_slider != null:
		_voice_vol_slider.set_value_no_signal(GameConfig.voice_volume)
	if _voice_vad_slider != null:
		_voice_vad_slider.set_value_no_signal(GameConfig.voice_vad_threshold)
	if _voice_device_opt != null:
		_voice_device_opt.clear()
		var devs := VoiceChatManager.get_available_input_devices()
		var sel_idx := 0
		for i in range(devs.size()):
			_voice_device_opt.add_item(devs[i], i)
			if devs[i] == GameConfig.voice_input_device:
				sel_idx = i
		if devs.size() > 0:
			_voice_device_opt.select(sel_idx)
	if _mouse_sens_slider != null:
		_mouse_sens_slider.set_value_no_signal(GameConfig.mouse_sensitivity)
	if _ctrl_sens_slider != null:
		_ctrl_sens_slider.set_value_no_signal(GameConfig.controller_sensitivity)
	if _deadzone_slider != null:
		_deadzone_slider.set_value_no_signal(GameConfig.controller_deadzone)
	_update_slider_labels()
	_update_controller_status_label()

	if _vr_panel != null:
		_vr_panel.call("refresh")


func _update_controller_status_label() -> void:
	if _ctrl_status_lbl == null:
		return
	var dev := GameConfig.get_active_joy_device()
	if dev >= 0:
		var mode_tag := "ACTIVE" if GameConfig.using_controller else "CONNECTED"
		_ctrl_status_lbl.text = "Controller [%s]: %s  •  Glyphs: %s" % [
			mode_tag, GameConfig.get_controller_display_name(), GameConfig.get_controller_family_label()
		]
		_ctrl_status_lbl.add_theme_color_override("font_color", Color(0.08, 0.56, 0.40))
	else:
		_ctrl_status_lbl.text = "Controller: None detected  •  Using Keyboard & Mouse"
		_ctrl_status_lbl.add_theme_color_override("font_color", Color(0.42, 0.52, 0.66))


func _update_slider_labels() -> void:
	if _fov_lbl != null:
		_fov_lbl.text = "Field of View: %d°" % int(round(GameConfig.fov))
	if _res_scale_lbl != null:
		_res_scale_lbl.text = "3D Render Scale: %d%%" % int(round(GameConfig.graphics_render_scale * 100.0))
	if _vol_lbl != null:
		_vol_lbl.text = "Master Volume: %d%%" % int(round(GameConfig.master_volume * 100.0))
	if _voice_vol_lbl != null:
		_voice_vol_lbl.text = "Voice Chat Volume: %d%%" % int(round(GameConfig.voice_volume * 100.0))
	if _voice_vad_lbl != null:
		_voice_vad_lbl.text = "Open Mic Sensitivity Threshold: %d%%" % int(round((GameConfig.voice_vad_threshold / 0.12) * 100.0))
	if _mouse_sens_lbl != null:
		_mouse_sens_lbl.text = "Mouse Sensitivity: %.1fx" % (GameConfig.mouse_sensitivity / 0.0024)
	if _ctrl_sens_lbl != null:
		_ctrl_sens_lbl.text = "Controller Look Sensitivity: %.1f" % GameConfig.controller_sensitivity
	if _deadzone_lbl != null:
		_deadzone_lbl.text = "Controller Stick Deadzone: %d%%" % int(round(GameConfig.controller_deadzone * 100.0))
