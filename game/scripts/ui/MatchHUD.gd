extends CanvasLayer

signal resume_requested()
signal rematch_requested()
signal lobby_requested()
signal menu_requested()

var _blue_score_lbl: Label
var _coral_score_lbl: Label
var _clock_lbl: Label
var _room_lbl: Label
var _charge_bar: ProgressBar
var _loft_bar: ProgressBar
var _loft_lbl: Label
var _stamina_bars: Array[ProgressBar] = []
var _speed_lbl: Label

var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_timer: float = 0.0

var _callout_lbl: Label
var _callout_timer: float = 0.0

var _pause_overlay: Control
var _gameover_overlay: Control
var _gameover_title: Label
var _gameover_score: Label


func _ready() -> void:
	_build_hud()
	_build_pause_menu()
	_build_game_over_overlay()


func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)
		if _banner_timer <= 0.0 and _banner_panel != null:
			_banner_panel.visible = false
	if _callout_timer > 0.0:
		_callout_timer = maxf(0.0, _callout_timer - delta)
		if _callout_timer <= 0.0 and _callout_lbl != null:
			_callout_lbl.visible = false


func update_hud(
	blue: int,
	coral: int,
	clock_text: String,
	charge: float,
	stamina: float,
	loft: float,
	speed_mps: float,
	code: String,
	ping_ms: int
) -> void:
	_blue_score_lbl.text = str(blue)
	_coral_score_lbl.text = str(coral)
	_clock_lbl.text = clock_text
	_room_lbl.text = ("ROOM: %s  |  %dms" % [code, ping_ms]) if NetworkManager.is_online else ("MODE: " + code)
	_charge_bar.value = charge * 100.0
	_loft_bar.value = loft * 100.0
	_loft_lbl.text = "LOFT: %s" % ("TOP SHELF" if loft > 0.65 else ("SAUCER" if loft > 0.3 else "LASER"))
	for i in range(_stamina_bars.size()):
		_stamina_bars[i].value = clampf(stamina - float(i), 0.0, 1.0) * 100.0
	_speed_lbl.text = "%d km/h" % int(round(speed_mps * 3.6))


func show_banner(title: String, subtitle: String, accent: Color, duration: float = 2.0) -> void:
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", accent)
	_banner_sub.text = subtitle
	_banner_panel.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.96), accent, 26, 5))
	_banner_panel.visible = true
	_banner_timer = duration


func show_callout(text: String, color: Color) -> void:
	_callout_lbl.text = text
	_callout_lbl.add_theme_color_override("font_color", color)
	_callout_lbl.visible = true
	_callout_timer = 1.45


func set_pause_visible(show_pause: bool) -> void:
	if _pause_overlay != null:
		_pause_overlay.visible = show_pause


func show_game_over(winner_team: int, blue: int, coral: int) -> void:
	_gameover_title.text = "%s WIN!" % GameConfig.get_team_name(winner_team)
	_gameover_title.add_theme_color_override("font_color", GameConfig.get_team_color(winner_team))
	_gameover_score.text = "FINAL SCORE:  %d  -  %d" % [blue, coral]
	_gameover_overlay.visible = true


func hide_game_over() -> void:
	_gameover_overlay.visible = false


func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# TOP-CENTER SCOREBOARD PILL
	var score_pill := PanelContainer.new()
	score_pill.anchor_left = 0.5
	score_pill.anchor_right = 0.5
	score_pill.offset_left = -210
	score_pill.offset_right = 210
	score_pill.offset_top = 14
	score_pill.offset_bottom = 78
	score_pill.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.94), Color.WHITE, 26, 4))
	root.add_child(score_pill)

	var score_hb := HBoxContainer.new()
	score_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	score_hb.add_theme_constant_override("separation", 18)
	score_pill.add_child(score_hb)

	var b_name := Label.new()
	b_name.text = "BLUE"
	b_name.add_theme_font_size_override("font_size", 18)
	b_name.add_theme_color_override("font_color", GameConfig.TEAM_COLORS[0])
	score_hb.add_child(b_name)

	_blue_score_lbl = UIStyle.make_heading("0", 34, GameConfig.TEAM_COLORS[0])
	score_hb.add_child(_blue_score_lbl)

	_clock_lbl = Label.new()
	_clock_lbl.text = "04:00"
	_clock_lbl.add_theme_font_size_override("font_size", 24)
	_clock_lbl.add_theme_color_override("font_color", Color(0.14, 0.22, 0.36))
	score_hb.add_child(_clock_lbl)

	_coral_score_lbl = UIStyle.make_heading("0", 34, GameConfig.TEAM_COLORS[1])
	score_hb.add_child(_coral_score_lbl)

	var c_name := Label.new()
	c_name.text = "PEACH"
	c_name.add_theme_font_size_override("font_size", 18)
	c_name.add_theme_color_override("font_color", GameConfig.TEAM_COLORS[1])
	score_hb.add_child(c_name)

	# TOP-RIGHT ROOM CODE & PING PILL
	var room_pill := PanelContainer.new()
	room_pill.anchor_left = 1.0
	room_pill.anchor_right = 1.0
	room_pill.offset_left = -245
	room_pill.offset_right = -18
	room_pill.offset_top = 16
	room_pill.offset_bottom = 56
	room_pill.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.88), Color(0.55, 0.86, 1.0), 16, 3))
	root.add_child(room_pill)

	_room_lbl = Label.new()
	_room_lbl.text = "MODE: SOLO"
	_room_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_lbl.add_theme_font_size_override("font_size", 15)
	_room_lbl.add_theme_color_override("font_color", Color(0.15, 0.26, 0.42))
	room_pill.add_child(_room_lbl)

	# CENTER SOFT CROSSHAIR DOT
	var dot := Panel.new()
	dot.anchor_left = 0.5
	dot.anchor_right = 0.5
	dot.anchor_top = 0.5
	dot.anchor_bottom = 0.5
	dot.offset_left = -4
	dot.offset_right = 4
	dot.offset_top = -4
	dot.offset_bottom = 4
	var dot_sb := StyleBoxFlat.new()
	dot_sb.bg_color = Color(1, 1, 1, 0.88)
	dot_sb.border_color = Color(0.12, 0.22, 0.36, 0.75)
	dot_sb.set_border_width_all(2)
	dot_sb.set_corner_radius_all(6)
	dot.add_theme_stylebox_override("panel", dot_sb)
	root.add_child(dot)

	# DYNAMIC ACTION CALLOUT (One-Timer / Bonk / Pass!)
	_callout_lbl = UIStyle.make_heading("", 28, Color(1.0, 0.86, 0.24))
	_callout_lbl.anchor_left = 0.5
	_callout_lbl.anchor_right = 0.5
	_callout_lbl.anchor_top = 0.32
	_callout_lbl.offset_left = -260
	_callout_lbl.offset_right = 260
	_callout_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_lbl.visible = false
	root.add_child(_callout_lbl)

	# BIG GOAL / COUNTDOWN BANNER
	_banner_panel = PanelContainer.new()
	_banner_panel.anchor_left = 0.5
	_banner_panel.anchor_right = 0.5
	_banner_panel.anchor_top = 0.20
	_banner_panel.offset_left = -270
	_banner_panel.offset_right = 270
	_banner_panel.offset_bottom = 110
	_banner_panel.visible = false
	root.add_child(_banner_panel)

	var bvb := VBoxContainer.new()
	bvb.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_panel.add_child(bvb)

	_banner_title = UIStyle.make_heading("GOAL!!", 44, Color(0.16, 0.72, 1.0))
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bvb.add_child(_banner_title)

	_banner_sub = Label.new()
	_banner_sub.text = ""
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 18)
	_banner_sub.add_theme_color_override("font_color", Color(0.22, 0.32, 0.48))
	bvb.add_child(_banner_sub)

	# BOTTOM-CENTER METERS (Shot Power, Dash Pips, Blade Loft, Speed)
	var meters_panel := PanelContainer.new()
	meters_panel.anchor_left = 0.5
	meters_panel.anchor_right = 0.5
	meters_panel.anchor_top = 1.0
	meters_panel.anchor_bottom = 1.0
	meters_panel.offset_left = -240
	meters_panel.offset_right = 240
	meters_panel.offset_top = -104
	meters_panel.offset_bottom = -16
	meters_panel.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.9), Color.WHITE, 22, 3))
	root.add_child(meters_panel)

	var mvb := VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 6)
	meters_panel.add_child(mvb)

	# Shot power bar
	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 10)
	mvb.add_child(p_row)

	var p_lbl := Label.new()
	p_lbl.text = "SHOT"
	p_lbl.custom_minimum_size = Vector2(56, 0)
	p_lbl.add_theme_font_size_override("font_size", 14)
	p_lbl.add_theme_color_override("font_color", Color(0.18, 0.28, 0.42))
	p_row.add_child(p_lbl)

	_charge_bar = _make_candy_bar(Color(1.0, 0.42, 0.56))
	p_row.add_child(_charge_bar)

	_speed_lbl = Label.new()
	_speed_lbl.text = "0 km/h"
	_speed_lbl.custom_minimum_size = Vector2(74, 0)
	_speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_lbl.add_theme_font_size_override("font_size", 15)
	_speed_lbl.add_theme_color_override("font_color", Color(0.14, 0.52, 0.86))
	p_row.add_child(_speed_lbl)

	# Stamina pips + Blade loft row
	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 10)
	mvb.add_child(sub_row)

	var d_lbl := Label.new()
	d_lbl.text = "DASH"
	d_lbl.custom_minimum_size = Vector2(56, 0)
	d_lbl.add_theme_font_size_override("font_size", 14)
	d_lbl.add_theme_color_override("font_color", Color(0.18, 0.28, 0.42))
	sub_row.add_child(d_lbl)

	for i in range(2):
		var bar := _make_candy_bar(Color(0.22, 0.86, 0.68))
		bar.custom_minimum_size = Vector2(72, 14)
		bar.size_flags_horizontal = Control.SIZE_FILL
		sub_row.add_child(bar)
		_stamina_bars.append(bar)

	_loft_lbl = Label.new()
	_loft_lbl.text = "LOFT: LASER"
	_loft_lbl.add_theme_font_size_override("font_size", 13)
	_loft_lbl.add_theme_color_override("font_color", Color(0.42, 0.34, 0.78))
	sub_row.add_child(_loft_lbl)

	_loft_bar = _make_candy_bar(Color(0.62, 0.48, 1.0))
	_loft_bar.custom_minimum_size = Vector2(82, 14)
	_loft_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_row.add_child(_loft_bar)

	# BOTTOM-LEFT COMPACT CONTROLS HINT
	var hint := Label.new()
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 18
	hint.offset_top = -34
	hint.offset_right = 560
	hint.text = "LMB Shoot • RMB Dangle • Q/E Loft • Shift Dash/Bonk • F Poke • C Stop • R Pass • V Cam • Esc Pause"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color.WHITE)
	hint.add_theme_color_override("font_outline_color", Color(0.08, 0.16, 0.28, 0.85))
	hint.add_theme_constant_override("outline_size", 4)
	root.add_child(hint)


func _make_candy_bar(fill_col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.max_value = 100.0
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(120, 16)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.88, 0.94, 0.99)
	bg.set_corner_radius_all(8)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(8)

	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb


func _build_pause_menu() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.color = Color(0.08, 0.16, 0.28, 0.55)
	_pause_overlay.visible = false
	add_child(_pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(380, 0)
	card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.97), Color.WHITE, 26, 5))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var hdr := UIStyle.make_heading("PAUSED", 34, Color(0.14, 0.62, 1.0))
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hdr)

	var sens_lbl := Label.new()
	sens_lbl.text = "Mouse Sensitivity"
	sens_lbl.add_theme_font_size_override("font_size", 15)
	sens_lbl.add_theme_color_override("font_color", Color(0.22, 0.32, 0.48))
	vb.add_child(sens_lbl)

	var sens_slider := HSlider.new()
	sens_slider.min_value = 0.0008
	sens_slider.max_value = 0.006
	sens_slider.step = 0.0002
	sens_slider.value = GameConfig.mouse_sensitivity
	sens_slider.value_changed.connect(func(v: float) -> void:
		GameConfig.mouse_sensitivity = v
	)
	vb.add_child(sens_slider)

	var res_btn := Button.new()
	res_btn.text = "RESUME SKATING"
	UIStyle.style_button(res_btn, Color(0.16, 0.78, 0.56))
	res_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		resume_requested.emit()
	)
	vb.add_child(res_btn)

	var lob_btn := Button.new()
	lob_btn.text = "BACK TO LOBBY"
	UIStyle.style_button(lob_btn, Color(0.24, 0.68, 1.0))
	lob_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		lobby_requested.emit()
	)
	vb.add_child(lob_btn)

	var menu_btn := Button.new()
	menu_btn.text = "MAIN MENU"
	UIStyle.style_button(menu_btn, Color(1.0, 0.42, 0.54))
	menu_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		menu_requested.emit()
	)
	vb.add_child(menu_btn)


func _build_game_over_overlay() -> void:
	_gameover_overlay = ColorRect.new()
	_gameover_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gameover_overlay.color = Color(0.08, 0.16, 0.28, 0.62)
	_gameover_overlay.visible = false
	add_child(_gameover_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gameover_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(440, 0)
	card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.98), Color(1.0, 0.86, 0.28), 28, 6))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	_gameover_title = UIStyle.make_heading("BLUE BERRIES WIN!", 38, GameConfig.TEAM_COLORS[0])
	_gameover_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_gameover_title)

	_gameover_score = Label.new()
	_gameover_score.text = "FINAL SCORE: 5 - 3"
	_gameover_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gameover_score.add_theme_font_size_override("font_size", 24)
	_gameover_score.add_theme_color_override("font_color", Color(0.18, 0.28, 0.44))
	vb.add_child(_gameover_score)

	var rematch_btn := Button.new()
	rematch_btn.text = "REMATCH!"
	UIStyle.style_button(rematch_btn, Color(0.16, 0.82, 0.56))
	rematch_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("faceoff", -2.0)
		rematch_requested.emit()
	)
	vb.add_child(rematch_btn)

	var lob_btn := Button.new()
	lob_btn.text = "RETURN TO LOBBY"
	UIStyle.style_button(lob_btn, Color(0.22, 0.72, 1.0))
	lob_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		lobby_requested.emit()
	)
	vb.add_child(lob_btn)

	var menu_btn := Button.new()
	menu_btn.text = "MAIN MENU"
	UIStyle.style_button(menu_btn, Color(1.0, 0.42, 0.54))
	menu_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		menu_requested.emit()
	)
	vb.add_child(menu_btn)
