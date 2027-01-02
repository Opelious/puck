extends VBoxContainer
class_name VRSettingsPanel

# Reusable scrollable OpenXR VR Settings panel used in BOTH Main Menu & Pause Menu!
# Live-applies & persists all VR locomotion, turning, comfort vignette, foveated rendering,
# display scaling, MSAA, refresh rate, posture/height, stick ergonomics, HUD, and haptics settings.

signal back_requested()

var embedded: bool = false

var _status_lbl: Label
var _turn_mode_btn: Button
var _snap_angle_btn: Button
var _smooth_spd_lbl: Label
var _smooth_spd_slider: HSlider
var _turn_head_btn: Button
var _move_dir_btn: Button

var _vig_mode_btn: Button
var _vig_str_lbl: Label
var _vig_str_slider: HSlider
var _vig_ap_lbl: Label
var _vig_ap_slider: HSlider

var _fov_btn: Button
var _dyn_fov_btn: Button
var _res_lbl: Label
var _res_slider: HSlider
var _msaa_btn: Button
var _hz_btn: Button

var _seated_btn: Button
var _height_lbl: Label
var _height_slider: HSlider
var _stick_ang_lbl: Label
var _stick_ang_slider: HSlider
var _hud_dist_lbl: Label
var _hud_dist_slider: HSlider
var _hud_follow_btn: Button
var _haptics_lbl: Label
var _haptics_slider: HSlider

const SNAP_ANGLES := [15.0, 30.0, 35.0, 45.0, 60.0, 90.0]
const TURN_MODES := ["snap", "smooth", "off"]
const MOVE_DIRS := ["head", "hand", "body"]
const VIG_MODES := ["off", "moving", "turning", "moving_and_turning", "turbo_turn", "always"]
const FOV_LABELS := ["OFF", "LOW", "MEDIUM", "HIGH"]
const MSAA_LABELS := ["OFF", "2x MSAA", "4x MSAA"]


func _ready() -> void:
	name = "VRSettingsPanel"
	add_theme_constant_override("separation", 8)
	_build_ui()
	refresh()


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
	if not embedded:
		var hdr := Label.new()
		hdr.text = "VR SETTINGS  •  OPENXR"
		hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hdr.add_theme_font_size_override("font_size", 16)
		hdr.add_theme_color_override("font_color", Color(0.12, 0.52, 0.88))
		add_child(hdr)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	add_child(top_row)

	_status_lbl = Label.new()
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status_lbl.add_theme_font_size_override("font_size", 11)
	top_row.add_child(_status_lbl)

	var recenter_btn := Button.new()
	recenter_btn.name = "VRRecenterButton"
	recenter_btn.text = "RECENTER"
	UIStyle.style_button(recenter_btn, Color(0.22, 0.62, 0.88), Color.WHITE, 12)
	recenter_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		XRManager.recenter_playspace()
	)
	top_row.add_child(recenter_btn)

	# Scrollable settings list so all VR sections fit cleanly at 1280x720 in flat & VR SubViewport!
	var scroll := ScrollContainer.new()
	scroll.name = "VRSettingsScroll"
	scroll.custom_minimum_size = Vector2(0, 310 if embedded else 340)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)

	# ---- 1. TURNING & LOCOMOTION ----
	list.add_child(_make_section_hdr("TURNING & LOCOMOTION"))

	var turn_row := HBoxContainer.new()
	turn_row.add_theme_constant_override("separation", 6)
	list.add_child(turn_row)

	_turn_mode_btn = Button.new()
	_turn_mode_btn.name = "VRTurnModeButton"
	_turn_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_turn_mode_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		var idx := TURN_MODES.find(GameConfig.vr_turn_mode)
		GameConfig.vr_turn_mode = TURN_MODES[(idx + 1) % TURN_MODES.size()]
		GameConfig.vr_snap_turn = (GameConfig.vr_turn_mode == "snap")
		GameConfig.save_settings()
		refresh()
	)
	turn_row.add_child(_turn_mode_btn)

	_snap_angle_btn = Button.new()
	_snap_angle_btn.name = "VRSnapAngleButton"
	_snap_angle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_snap_angle_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		var cur := GameConfig.vr_snap_angle
		var next_a: float = SNAP_ANGLES[0]
		for a: float in SNAP_ANGLES:
			if a > cur + 0.5:
				next_a = a
				break
		GameConfig.vr_snap_angle = next_a
		GameConfig.save_settings()
		refresh()
	)
	turn_row.add_child(_snap_angle_btn)

	_smooth_spd_lbl = _make_slider_lbl()
	list.add_child(_smooth_spd_lbl)
	_smooth_spd_slider = HSlider.new()
	_smooth_spd_slider.name = "VRSmoothSpeedSlider"
	_smooth_spd_slider.min_value = 45.0
	_smooth_spd_slider.max_value = 270.0
	_smooth_spd_slider.step = 5.0
	_smooth_spd_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.vr_smooth_turn_speed = v
		GameConfig.save_settings()
		_update_slider_labels()
	)
	list.add_child(_smooth_spd_slider)

	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 6)
	list.add_child(head_row)

	_turn_head_btn = Button.new()
	_turn_head_btn.name = "VRTurnFollowsHeadButton"
	_turn_head_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_turn_head_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.vr_turn_follows_head = not GameConfig.vr_turn_follows_head
		GameConfig.save_settings()
		refresh()
	)
	head_row.add_child(_turn_head_btn)

	_move_dir_btn = Button.new()
	_move_dir_btn.name = "VRMoveDirButton"
	_move_dir_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_move_dir_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		var idx := MOVE_DIRS.find(GameConfig.vr_move_direction)
		GameConfig.vr_move_direction = MOVE_DIRS[(idx + 1) % MOVE_DIRS.size()]
		GameConfig.save_settings()
		refresh()
	)
	head_row.add_child(_move_dir_btn)

	# ---- 2. COMFORT VIGNETTE ----
	list.add_child(_make_section_hdr("COMFORT VIGNETTE"))

	_vig_mode_btn = Button.new()
	_vig_mode_btn.name = "VRVignetteModeButton"
	_vig_mode_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		var idx := VIG_MODES.find(GameConfig.vr_vignette_mode)
		GameConfig.vr_vignette_mode = VIG_MODES[(idx + 1) % VIG_MODES.size()]
		GameConfig.vr_comfort_vignette = (GameConfig.vr_vignette_mode != "off")
		GameConfig.save_settings()
		refresh()
	)
	list.add_child(_vig_mode_btn)

	_vig_str_lbl = _make_slider_lbl()
	list.add_child(_vig_str_lbl)
	_vig_str_slider = HSlider.new()
	_vig_str_slider.name = "VRVignetteStrengthSlider"
	_vig_str_slider.min_value = 0.15
	_vig_str_slider.max_value = 0.90
	_vig_str_slider.step = 0.05
	_vig_str_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.vr_vignette_strength = v
		GameConfig.save_settings()
		_update_slider_labels()
	)
	list.add_child(_vig_str_slider)

	_vig_ap_lbl = _make_slider_lbl()
	list.add_child(_vig_ap_lbl)
	_vig_ap_slider = HSlider.new()
	_vig_ap_slider.name = "VRVignetteApertureSlider"
	_vig_ap_slider.min_value = 0.28
	_vig_ap_slider.max_value = 0.74
	_vig_ap_slider.step = 0.02
	_vig_ap_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.vr_vignette_aperture = v
		GameConfig.save_settings()
		_update_slider_labels()
	)
	list.add_child(_vig_ap_slider)

	# ---- 3. GRAPHICS & DISPLAY (OPENXR / STEAM FRAME) ----
	list.add_child(_make_section_hdr("VR GRAPHICS & DISPLAY"))

	var fov_row := HBoxContainer.new()
	fov_row.add_theme_constant_override("separation", 6)
	list.add_child(fov_row)

	_fov_btn = Button.new()
	_fov_btn.name = "VRFoveationButton"
	_fov_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fov_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.vr_foveated_rendering = (GameConfig.vr_foveated_rendering + 1) % 4
		XRManager.apply_vr_graphics_settings()
		GameConfig.save_settings()
		refresh()
	)
	fov_row.add_child(_fov_btn)

	_dyn_fov_btn = Button.new()
	_dyn_fov_btn.name = "VRDynamicFoveationButton"
	_dyn_fov_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dyn_fov_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.vr_foveation_dynamic = not GameConfig.vr_foveation_dynamic
		XRManager.apply_vr_graphics_settings()
		GameConfig.save_settings()
		refresh()
	)
	fov_row.add_child(_dyn_fov_btn)

	_res_lbl = _make_slider_lbl()
	list.add_child(_res_lbl)
	_res_slider = HSlider.new()
	_res_slider.name = "VRRenderScaleSlider"
	_res_slider.min_value = 0.70
	_res_slider.max_value = 1.40
	_res_slider.step = 0.05
	_res_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.vr_render_scale = v
		XRManager.apply_vr_graphics_settings()
		GameConfig.save_settings()
		_update_slider_labels()
	)
	list.add_child(_res_slider)

	var disp_row := HBoxContainer.new()
	disp_row.add_theme_constant_override("separation", 6)
	list.add_child(disp_row)

	_msaa_btn = Button.new()
	_msaa_btn.name = "VRMsaaButton"
	_msaa_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msaa_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.vr_msaa = (GameConfig.vr_msaa + 1) % 3
		XRManager.apply_vr_graphics_settings()
		GameConfig.save_settings()
		refresh()
	)
	disp_row.add_child(_msaa_btn)

	_hz_btn = Button.new()
	_hz_btn.name = "VRRefreshRateButton"
	_hz_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hz_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		var opts: Array[float] = [0.0]
		for r in XRManager.get_supported_refresh_rates():
			opts.append(r)
		var cur_idx := 0
		for i in range(opts.size()):
			if absf(opts[i] - GameConfig.vr_refresh_rate) < 1.0:
				cur_idx = i
				break
		GameConfig.vr_refresh_rate = opts[(cur_idx + 1) % opts.size()]
		XRManager.apply_vr_graphics_settings()
		GameConfig.save_settings()
		refresh()
	)
	disp_row.add_child(_hz_btn)

	# ---- 4. ERGONOMICS, HUD & HAPTICS ----
	list.add_child(_make_section_hdr("ERGONOMICS, HUD & HAPTICS"))

	var post_row := HBoxContainer.new()
	post_row.add_theme_constant_override("separation", 6)
	list.add_child(post_row)

	_seated_btn = Button.new()
	_seated_btn.name = "VRSeatedButton"
	_seated_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seated_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.vr_seated_mode = not GameConfig.vr_seated_mode
		GameConfig.save_settings()
		refresh()
	)
	post_row.add_child(_seated_btn)

	_hud_follow_btn = Button.new()
	_hud_follow_btn.name = "VRHudFollowButton"
	_hud_follow_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_follow_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.vr_hud_follow = not GameConfig.vr_hud_follow
		GameConfig.save_settings()
		refresh()
	)
	post_row.add_child(_hud_follow_btn)

	_height_lbl = _make_slider_lbl()
	list.add_child(_height_lbl)
	_height_slider = HSlider.new()
	_height_slider.name = "VRHeightSlider"
	_height_slider.min_value = -0.40
	_height_slider.max_value = 0.40
	_height_slider.step = 0.02
	_height_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.vr_height_offset = v
		GameConfig.save_settings()
		_update_slider_labels()
	)
	list.add_child(_height_slider)

	_stick_ang_lbl = _make_slider_lbl()
	list.add_child(_stick_ang_lbl)
	_stick_ang_slider = HSlider.new()
	_stick_ang_slider.name = "VRStickAngleSlider"
	_stick_ang_slider.min_value = -25.0
	_stick_ang_slider.max_value = 25.0
	_stick_ang_slider.step = 1.0
	_stick_ang_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.vr_stick_angle_offset = v
		GameConfig.save_settings()
		_update_slider_labels()
	)
	list.add_child(_stick_ang_slider)

	_hud_dist_lbl = _make_slider_lbl()
	list.add_child(_hud_dist_lbl)
	_hud_dist_slider = HSlider.new()
	_hud_dist_slider.name = "VRHudDistSlider"
	_hud_dist_slider.min_value = 1.30
	_hud_dist_slider.max_value = 3.00
	_hud_dist_slider.step = 0.10
	_hud_dist_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.vr_hud_distance = v
		GameConfig.save_settings()
		_update_slider_labels()
	)
	list.add_child(_hud_dist_slider)

	_haptics_lbl = _make_slider_lbl()
	list.add_child(_haptics_lbl)
	_haptics_slider = HSlider.new()
	_haptics_slider.name = "VRHapticsSlider"
	_haptics_slider.min_value = 0.0
	_haptics_slider.max_value = 1.0
	_haptics_slider.step = 0.05
	_haptics_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.vr_haptics_strength = v
		GameConfig.save_settings()
		_update_slider_labels()
	)
	list.add_child(_haptics_slider)

	# Bottom bar: Reset Defaults + Back/Done
	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 8)
	add_child(bot_row)

	var reset_btn := Button.new()
	reset_btn.name = "VRResetDefaultsButton"
	reset_btn.text = "RESET VR DEFAULTS"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(reset_btn, Color(0.84, 0.42, 0.34), Color.WHITE, 13)
	reset_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_reset_defaults()
	)
	bot_row.add_child(reset_btn)

	if not embedded:
		var back_btn := Button.new()
		back_btn.name = "VRSettingsBackButton"
		back_btn.text = "← BACK / DONE"
		back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIStyle.style_button(back_btn, Color(0.16, 0.76, 0.56), Color.WHITE, 13)
		back_btn.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop", -3.0, 0.94)
			back_requested.emit()
		)
		bot_row.add_child(back_btn)


func _reset_defaults() -> void:
	GameConfig.vr_turn_mode = "snap"
	GameConfig.vr_snap_turn = true
	GameConfig.vr_snap_angle = 35.0
	GameConfig.vr_smooth_turn_speed = 135.0
	GameConfig.vr_move_direction = "head"
	GameConfig.vr_turn_follows_head = true
	GameConfig.vr_vignette_mode = "turbo_turn"
	GameConfig.vr_comfort_vignette = true
	GameConfig.vr_vignette_strength = 0.55
	GameConfig.vr_vignette_aperture = 0.52
	GameConfig.vr_foveated_rendering = 2
	GameConfig.vr_foveation_dynamic = true
	GameConfig.vr_render_scale = 1.0
	GameConfig.vr_msaa = 1
	GameConfig.vr_refresh_rate = 0.0
	GameConfig.vr_seated_mode = false
	GameConfig.vr_height_offset = 0.0
	GameConfig.vr_hud_distance = 2.0
	GameConfig.vr_hud_follow = true
	GameConfig.vr_haptics_strength = 1.0
	GameConfig.vr_stick_angle_offset = 0.0
	XRManager.apply_vr_graphics_settings()
	GameConfig.save_settings()
	refresh()


func refresh() -> void:
	if _status_lbl != null:
		if XRManager.is_vr_active():
			_status_lbl.text = "OPENXR ACTIVE: %s" % XRManager.runtime_name
			_status_lbl.add_theme_color_override("font_color", Color(0.10, 0.64, 0.42))
		else:
			_status_lbl.text = "OPENXR READY (%s) • Changes auto-save for your headset" % XRManager.runtime_name
			_status_lbl.add_theme_color_override("font_color", Color(0.32, 0.44, 0.58))

	var t_lbl := "SNAP TURN" if GameConfig.vr_turn_mode == "snap" else ("SMOOTH TURN" if GameConfig.vr_turn_mode == "smooth" else "OFF (360°)")
	_turn_mode_btn.text = "Turn: %s" % t_lbl
	UIStyle.style_button(_turn_mode_btn, Color(0.16, 0.66, 0.94), Color.WHITE, 12)

	_snap_angle_btn.text = "Snap Angle: %d°" % int(round(GameConfig.vr_snap_angle))
	UIStyle.style_button(_snap_angle_btn, Color(0.24, 0.58, 0.86) if GameConfig.vr_turn_mode == "snap" else Color(0.72, 0.78, 0.86), Color.WHITE, 12)

	_turn_head_btn.text = "Turn Follows Head: %s" % ("ON" if GameConfig.vr_turn_follows_head else "OFF")
	UIStyle.style_button(_turn_head_btn, Color(0.18, 0.74, 0.60) if GameConfig.vr_turn_follows_head else Color(0.62, 0.70, 0.80), Color.WHITE, 12)

	var m_lbl := "HEAD" if GameConfig.vr_move_direction == "head" else ("LEFT HAND" if GameConfig.vr_move_direction == "hand" else "BODY")
	_move_dir_btn.text = "Move Dir: %s" % m_lbl
	UIStyle.style_button(_move_dir_btn, Color(0.36, 0.54, 0.92), Color.WHITE, 12)

	var v_names := {
		"off": "OFF",
		"moving": "WHEN MOVING",
		"turning": "WHEN TURNING",
		"moving_and_turning": "MOVING & TURNING",
		"turbo_turn": "TURBO, CHECKS & TURNING",
		"always": "ALWAYS ON",
	}
	_vig_mode_btn.text = "Comfort Vignette: %s" % str(v_names.get(GameConfig.vr_vignette_mode, "TURBO & TURNING"))
	UIStyle.style_button(_vig_mode_btn, Color(0.54, 0.44, 0.92) if GameConfig.vr_vignette_mode != "off" else Color(0.64, 0.70, 0.78), Color.WHITE, 12)

	var fl := clampi(GameConfig.vr_foveated_rendering, 0, 3)
	_fov_btn.text = "Foveated Rendering: %s" % FOV_LABELS[fl]
	UIStyle.style_button(_fov_btn, Color(0.16, 0.72, 0.68) if fl > 0 else Color(0.62, 0.70, 0.78), Color.WHITE, 12)

	_dyn_fov_btn.text = "Dynamic / Eye Foveation: %s" % ("ON" if GameConfig.vr_foveation_dynamic else "OFF")
	UIStyle.style_button(_dyn_fov_btn, Color(0.14, 0.66, 0.82) if (GameConfig.vr_foveation_dynamic and fl > 0) else Color(0.62, 0.70, 0.78), Color.WHITE, 12)

	_msaa_btn.text = "VR MSAA: %s" % MSAA_LABELS[clampi(GameConfig.vr_msaa, 0, 2)]
	UIStyle.style_button(_msaa_btn, Color(0.32, 0.56, 0.88), Color.WHITE, 12)

	_hz_btn.text = "Refresh: %s" % ("AUTO" if GameConfig.vr_refresh_rate <= 0.0 else ("%d Hz" % int(round(GameConfig.vr_refresh_rate))))
	UIStyle.style_button(_hz_btn, Color(0.46, 0.52, 0.90), Color.WHITE, 12)

	_seated_btn.text = "Posture: %s" % ("SEATED" if GameConfig.vr_seated_mode else "STANDING")
	UIStyle.style_button(_seated_btn, Color(0.92, 0.56, 0.22) if GameConfig.vr_seated_mode else Color(0.22, 0.68, 0.86), Color.WHITE, 12)

	_hud_follow_btn.text = "HUD Follows Head: %s" % ("ON" if GameConfig.vr_hud_follow else "FIXED")
	UIStyle.style_button(_hud_follow_btn, Color(0.20, 0.72, 0.62) if GameConfig.vr_hud_follow else Color(0.56, 0.64, 0.74), Color.WHITE, 12)

	_smooth_spd_slider.set_value_no_signal(GameConfig.vr_smooth_turn_speed)
	_vig_str_slider.set_value_no_signal(GameConfig.vr_vignette_strength)
	_vig_ap_slider.set_value_no_signal(GameConfig.vr_vignette_aperture)
	_res_slider.set_value_no_signal(GameConfig.vr_render_scale)
	_height_slider.set_value_no_signal(GameConfig.vr_height_offset)
	_stick_ang_slider.set_value_no_signal(GameConfig.vr_stick_angle_offset)
	_hud_dist_slider.set_value_no_signal(GameConfig.vr_hud_distance)
	_haptics_slider.set_value_no_signal(GameConfig.vr_haptics_strength)
	_update_slider_labels()


func _update_slider_labels() -> void:
	_smooth_spd_lbl.text = "Smooth Turn Speed: %d°/s" % int(round(GameConfig.vr_smooth_turn_speed))
	_vig_str_lbl.text = "Vignette Intensity: %d%%" % int(round(GameConfig.vr_vignette_strength * 100.0))
	_vig_ap_lbl.text = "Vignette Opening (Aperture): %d%%" % int(round(GameConfig.vr_vignette_aperture * 100.0))
	_res_lbl.text = "VR Render Resolution Scale: %d%%" % int(round(GameConfig.vr_render_scale * 100.0))
	_height_lbl.text = "Eye Height Offset: %+.2fm" % GameConfig.vr_height_offset
	_stick_ang_lbl.text = "Hockey Stick Pitch Offset: %+d°" % int(round(GameConfig.vr_stick_angle_offset))
	_hud_dist_lbl.text = "Floating HUD Distance: %.1fm" % GameConfig.vr_hud_distance
	_haptics_lbl.text = "VR Haptics Strength: %d%%" % int(round(GameConfig.vr_haptics_strength * 100.0))
