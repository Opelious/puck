extends Control

signal solo_play_requested(role: String)
signal solo_lobby_requested()
signal practice_requested(drill_id: String)
signal training_requested(track_id: String, lesson_idx: int)

const SettingsPanelScript := preload("res://scripts/ui/SettingsPanel.gd")
const TrainingCatalogScript := preload("res://scripts/game/TrainingCatalog.gd")

const LOGO_ARTIST_PATH := "res://assets/art/puck_pop_logo.png"
const LOGO_AI_FALLBACK_PATH := "res://assets/ai_generated/puck_pop_logo_ai.png"

var _name_input: LineEdit
var _main_modes_box: VBoxContainer
var _solo_picker_box: VBoxContainer
var _friends_picker_box: VBoxContainer
var _practice_picker_box: VBoxContainer
var _training_picker_box: VBoxContainer
var _training_track_btns: Dictionary = {}
var _training_desc_lbl: Label
var _training_lessons_list: VBoxContainer
var _training_start_btn: Button
var _training_active_track: String = "general"
var _title_banner: Control
var _left_card: PanelContainer
var _customize_box: VBoxContainer
var _settings_panel: VBoxContainer
var _practice_desc_lbl: Label
var _solo_open_btn: Button
var _friends_open_btn: Button
var _practice_open_btn: Button
var _cust_career_lbl: Label
var _cust_num_lbl: Label
var _cust_helmet_btn: Button
var _cust_acc_btn: Button
var _cust_tape_btn: Button
var _cust_hand_btn: Button
var _code_input: LineEdit
var _relay_input: LineEdit
var _lan_ip_input: LineEdit
var _lan_games_list: VBoxContainer
var _lan_tab_btn: Button
var _online_tab_btn: Button
var _lan_section: VBoxContainer
var _online_section: VBoxContainer
var _status_label: Label
var _hint_lbl: Label
var _bg_cam: Camera3D
var _bg_angle: float = 0.0
var _menu_ambient_timer: float = 2.6
var _menu_organ_timer: float = 4.2


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_3d_backdrop()
	_build_ui()
	NetworkManager.connection_error.connect(_on_connection_error)
	NetworkManager.lan_games_updated.connect(_on_lan_games_updated)
	if not GameConfig.input_mode_changed.is_connected(_on_input_glyphs_changed):
		GameConfig.input_mode_changed.connect(_on_input_glyphs_changed)
	if not GameConfig.controller_type_changed.is_connected(_on_controller_type_changed):
		GameConfig.controller_type_changed.connect(_on_controller_type_changed)
	_refresh_controls_hint()
	NetworkManager.start_lan_discovery()
	_on_lan_games_updated(NetworkManager.get_discovered_lan_games())
	# Warm pre-game arena ambience (cool ice-rink air hum + cozy crowd murmur behind the live 3D rink!)
	SoundSynth.set_arena_ambience(true, 0.24, false, false, false)


func _exit_tree() -> void:
	if GameConfig.input_mode_changed.is_connected(_on_input_glyphs_changed):
		GameConfig.input_mode_changed.disconnect(_on_input_glyphs_changed)
	if GameConfig.controller_type_changed.is_connected(_on_controller_type_changed):
		GameConfig.controller_type_changed.disconnect(_on_controller_type_changed)
	NetworkManager.stop_lan_discovery()
	SoundSynth.set_arena_ambience(false, 0.0)


func _on_input_glyphs_changed(_is_ctrl: bool) -> void:
	_refresh_controls_hint()


func _on_controller_type_changed(_fam: String) -> void:
	_refresh_controls_hint()


func _refresh_controls_hint() -> void:
	if _hint_lbl == null:
		return
	if GameConfig.using_controller:
		var fam_tag := GameConfig.get_controller_family_label()
		_hint_lbl.text = "%s  •  [%s] Select  •  [%s] Back  •  %s: Skate  •  %s: Shoot/Poke  •  %s: Dangle  •  %s: Turbo  •  %s: Guide" % [
			fam_tag,
			GameConfig.get_glyph("confirm"),
			GameConfig.get_glyph("cancel"),
			GameConfig.get_glyph("move"),
			GameConfig.get_glyph("shoot"),
			GameConfig.get_glyph("free_stick"),
			GameConfig.get_glyph("dash"),
			GameConfig.get_glyph("help"),
		]
	else:
		_hint_lbl.text = "WASD: Skate  •  LMB: Shoot/Poke  •  RMB: Dangle/Cancel  •  Shift: Turbo/Check  •  H (in-game): Controls Guide"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if (_solo_picker_box != null and _solo_picker_box.visible) \
			or (_friends_picker_box != null and _friends_picker_box.visible) \
			or (_practice_picker_box != null and _practice_picker_box.visible) \
			or (_training_picker_box != null and _training_picker_box.visible) \
			or (_customize_box != null and _customize_box.visible) \
			or (_settings_panel != null and _settings_panel.visible):
			SoundSynth.play_sfx("ui_pop", -3.0, 0.92)
			_show_left_panel("main")
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _bg_cam != null:
		_bg_angle += delta * 0.12
		_bg_cam.position = Vector3(sin(_bg_angle) * 20.0, 8.8, cos(_bg_angle) * 26.0)
		_bg_cam.look_at(Vector3(0.0, 1.5, 0.0), Vector3.UP)
	if DisplayServer.get_name() != "headless":
		_step_menu_ambience(delta)


func _step_menu_ambience(delta: float) -> void:
	_menu_ambient_timer -= delta
	if _menu_ambient_timer <= 0.0:
		_menu_ambient_timer = randf_range(4.8, 9.2)
		var roll := randf()
		if roll < 0.34:
			SoundSynth.play_sfx("ambient_ice_creak", -12.5, randf_range(0.92, 1.08))
		elif roll < 0.60:
			SoundSynth.play_sfx("ambient_bench_tap", -14.5, randf_range(0.93, 1.07))
		elif roll < 0.82:
			SoundSynth.play_sfx("ambient_clap", -14.0, randf_range(0.94, 1.06))
		else:
			SoundSynth.play_sfx("skate_stride", -16.0, randf_range(0.90, 1.08))

	_menu_organ_timer -= delta
	if _menu_organ_timer <= 0.0:
		_menu_organ_timer = randf_range(16.0, 24.0)
		SoundSynth.play_sfx("ambient_distant_organ", -10.5, randf_range(0.97, 1.03))


func set_status(msg: String, color: Color = Color(0.12, 0.45, 0.72)) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override("font_color", color)
		_status_label.visible = not msg.is_empty()


func _build_3d_backdrop() -> void:
	# Live sunny bubbly rink slowly orbiting behind the menu!
	var svc := SubViewportContainer.new()
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	add_child(svc)

	var sv := SubViewport.new()
	sv.handle_input_locally = false
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(sv)

	var arena := ArenaBuilder.new()
	sv.add_child(arena)

	_bg_cam = Camera3D.new()
	_bg_cam.fov = 62.0
	sv.add_child(_bg_cam)
	_bg_cam.look_at_from_position(Vector3(18.0, 8.8, 24.0), Vector3(0.0, 1.5, 0.0), Vector3.UP)

	# Subtle dark-tint vignette wash so UI pops comfortably without glare
	var wash := ColorRect.new()
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash.color = Color(0.10, 0.18, 0.28, 0.14)
	add_child(wash)


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.name = "MainMenuRootStack"
	root_vbox.add_theme_constant_override("separation", 14)
	root_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(root_vbox)

	# TRANSPARENT FLOATING TITLE LOGO (no pill/background card — floats directly over the live 3D rink!)
	_title_banner = Control.new()
	_title_banner.name = "MainMenuTitleBanner"
	_title_banner.custom_minimum_size = Vector2(360, 212)
	_title_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(_title_banner)

	var logo_info: Dictionary = GameConfig.load_swappable_texture(
		"main_menu_logo",
		LOGO_ARTIST_PATH,
		LOGO_AI_FALLBACK_PATH
	)
	var logo_tex: Texture2D = logo_info.get("texture", null) as Texture2D
	var logo_is_ai: bool = bool(logo_info.get("is_ai", false))
	var logo_path: String = str(logo_info.get("path", ""))

	_title_banner.set_meta("ai_generated_asset", logo_is_ai)
	_title_banner.set_meta("ai_asset_id", "main_menu_logo")
	_title_banner.set_meta("asset_path", logo_path)
	_title_banner.set_meta("artist_replacement_path", LOGO_ARTIST_PATH)

	if logo_tex != null:
		var logo_rect := TextureRect.new()
		logo_rect.name = "MenuLogoRect"
		logo_rect.texture = logo_tex
		logo_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo_rect.set_meta("ai_generated_asset", logo_is_ai)
		logo_rect.set_meta("ai_asset_id", "main_menu_logo")
		logo_rect.set_meta("asset_path", logo_path)
		logo_rect.set_meta("artist_replacement_path", LOGO_ARTIST_PATH)
		_title_banner.add_child(logo_rect)
	else:
		var fallback_title := UIStyle.make_heading("PUCK POP!", 54, Color(0.24, 0.78, 1.0))
		fallback_title.name = "MenuLogoFallback"
		fallback_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fallback_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_title_banner.add_child(fallback_title)

	var root_hbox := HBoxContainer.new()
	root_hbox.add_theme_constant_override("separation", 28)
	root_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(root_hbox)

	# CENTERED HERO MENU CARD (directly beneath the title logo over the live 3D rink!)
	_left_card = PanelContainer.new()
	_left_card.name = "MainMenuCard"
	_left_card.custom_minimum_size = Vector2(500, 0)
	_left_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_left_card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1.0, 1.0, 1.0, 0.95), Color.WHITE, 28, 5))
	root_hbox.add_child(_left_card)

	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 10)
	_left_card.add_child(left_vb)

	# 1. TOP-LEVEL MODE BUTTONS (Solo, Play With Friends, Practice, Customize Skater, Quit)
	_main_modes_box = VBoxContainer.new()
	_main_modes_box.name = "MainModesBox"
	_main_modes_box.add_theme_constant_override("separation", 10)
	left_vb.add_child(_main_modes_box)

	_solo_open_btn = Button.new()
	_solo_open_btn.name = "SoloButton"
	_solo_open_btn.text = "SOLO"
	UIStyle.style_button(_solo_open_btn, Color(0.16, 0.72, 1.0), Color.WHITE, 20)
	_solo_open_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_show_left_panel("solo")
	)
	_main_modes_box.add_child(_solo_open_btn)
	_solo_open_btn.call_deferred("grab_focus")

	_friends_open_btn = Button.new()
	_friends_open_btn.name = "PlayWithFriendsButton"
	_friends_open_btn.text = "PLAY WITH FRIENDS"
	UIStyle.style_button(_friends_open_btn, Color(1.0, 0.40, 0.56), Color.WHITE, 20)
	_friends_open_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_show_left_panel("friends")
	)
	_main_modes_box.add_child(_friends_open_btn)

	_practice_open_btn = Button.new()
	_practice_open_btn.name = "PracticeButton"
	_practice_open_btn.text = "PRACTICE"
	UIStyle.style_button(_practice_open_btn, Color(1.0, 0.68, 0.18), Color.WHITE, 20)
	_practice_open_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_show_left_panel("practice")
	)
	_main_modes_box.add_child(_practice_open_btn)

	var train_open_btn := Button.new()
	train_open_btn.name = "TrainingButton"
	train_open_btn.text = "TRAINING  (TUTORIALS)"
	UIStyle.style_button(train_open_btn, Color(0.20, 0.78, 0.56), Color.WHITE, 19)
	train_open_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_show_left_panel("training")
	)
	_main_modes_box.add_child(train_open_btn)

	var cust_btn := Button.new()
	cust_btn.name = "CustomizeButton"
	cust_btn.text = "CUSTOMIZE SKATER"
	UIStyle.style_button(cust_btn, Color(0.18, 0.78, 0.60), Color.WHITE, 16)
	cust_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_show_left_panel("customize")
	)
	_main_modes_box.add_child(cust_btn)

	var settings_btn := Button.new()
	settings_btn.name = "SettingsButton"
	settings_btn.text = "SETTINGS"
	UIStyle.style_button(settings_btn, Color(0.32, 0.50, 0.88), Color.WHITE, 16)
	settings_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_show_left_panel("settings")
	)
	_main_modes_box.add_child(settings_btn)

	var quit_btn := Button.new()
	quit_btn.name = "QuitButton"
	quit_btn.text = "QUIT GAME"
	UIStyle.style_button(quit_btn, Color(0.82, 0.30, 0.42))
	quit_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		get_tree().quit()
	)
	_main_modes_box.add_child(quit_btn)

	# 2. INLINE SOLO POSITION / ROLE PICKER
	_solo_picker_box = VBoxContainer.new()
	_solo_picker_box.name = "SoloPickerBox"
	_solo_picker_box.add_theme_constant_override("separation", 10)
	_solo_picker_box.visible = false
	left_vb.add_child(_solo_picker_box)

	var solo_hdr := Label.new()
	solo_hdr.text = "SOLO  —  CHOOSE YOUR POSITION"
	solo_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	solo_hdr.add_theme_font_size_override("font_size", 14)
	solo_hdr.add_theme_color_override("font_color", Color(0.12, 0.54, 0.88))
	_solo_picker_box.add_child(solo_hdr)

	var skater_btn := Button.new()
	skater_btn.name = "SoloSkaterButton"
	skater_btn.text = "SKATER  •  3v3 + GOALIES"
	UIStyle.style_button(skater_btn, Color(0.16, 0.72, 1.0))
	skater_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		solo_play_requested.emit("skater")
	)
	_solo_picker_box.add_child(skater_btn)

	var goalie_btn := Button.new()
	goalie_btn.name = "SoloGoalieButton"
	goalie_btn.text = "GOALIE  •  GUARD THE CREASE (3v3)"
	UIStyle.style_button(goalie_btn, Color(0.14, 0.62, 0.82))
	goalie_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		solo_play_requested.emit("goalie")
	)
	_solo_picker_box.add_child(goalie_btn)

	var ref_btn := Button.new()
	ref_btn.name = "SoloRefereeButton"
	ref_btn.text = "REFEREE  •  OFFICIATE MATCH (3v3 REF MODE)"
	UIStyle.style_button(ref_btn, Color(0.20, 0.24, 0.32), Color(1.0, 0.88, 0.28))
	ref_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("whistle", -4.0, 1.08)
		solo_play_requested.emit("referee")
	)
	_solo_picker_box.add_child(ref_btn)

	var spec_solo_btn := Button.new()
	spec_solo_btn.name = "SoloSpectateButton"
	spec_solo_btn.text = "SPECTATE  •  WATCH BOT MATCH (3v3 + GOALIES)"
	UIStyle.style_button(spec_solo_btn, Color(0.42, 0.50, 0.68), Color.WHITE, 14)
	spec_solo_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		solo_play_requested.emit("spectator")
	)
	_solo_picker_box.add_child(spec_solo_btn)

	var solo_ref_style_btn := Button.new()
	solo_ref_style_btn.name = "SoloBotRefBehaviorButton"
	var _refresh_solo_ref_btn := func() -> void:
		var rbm := str(GameConfig.match_settings.get("ref_behavior_mode", "balanced"))
		solo_ref_style_btn.text = "BOT REF STYLE: %s" % ("RANDOMIZED (5 STYLES)" if rbm == "random" else "BALANCED (DEFAULT)")
	_refresh_solo_ref_btn.call()
	UIStyle.style_button(solo_ref_style_btn, Color(0.24, 0.30, 0.42), Color(1.0, 0.90, 0.40), 13)
	solo_ref_style_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		var cur := str(GameConfig.match_settings.get("ref_behavior_mode", "balanced"))
		GameConfig.match_settings["ref_behavior_mode"] = "random" if cur == "balanced" else "balanced"
		GameConfig.save_settings()
		_refresh_solo_ref_btn.call()
	)
	_solo_picker_box.add_child(solo_ref_style_btn)

	var custom_solo_btn := Button.new()
	custom_solo_btn.name = "SoloCustomLobbyButton"
	custom_solo_btn.text = "CUSTOM SOLO LOBBY (BOTS, CLOCK & RULES)"
	UIStyle.style_button(custom_solo_btn, Color(0.22, 0.82, 0.62), Color.WHITE, 14)
	custom_solo_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		solo_lobby_requested.emit()
	)
	_solo_picker_box.add_child(custom_solo_btn)

	var solo_back_btn := Button.new()
	solo_back_btn.name = "SoloBackButton"
	solo_back_btn.text = "← BACK"
	UIStyle.style_button(solo_back_btn, Color(0.76, 0.82, 0.90), Color(0.18, 0.28, 0.42), 14)
	solo_back_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop", -3.0, 0.92)
		_show_left_panel("main")
	)
	_solo_picker_box.add_child(solo_back_btn)

	# 3. INLINE PRACTICE DRILL PICKER (6 skill-building drills!)
	_practice_picker_box = VBoxContainer.new()
	_practice_picker_box.name = "PracticePickerBox"
	_practice_picker_box.add_theme_constant_override("separation", 10)
	_practice_picker_box.visible = false
	left_vb.add_child(_practice_picker_box)

	# 3B. INLINE STRUCTURED TRAINING PICKER (General, Skater, Goalie & Referee + Jump-to-Lesson!)
	_training_picker_box = VBoxContainer.new()
	_training_picker_box.name = "TrainingPickerBox"
	_training_picker_box.add_theme_constant_override("separation", 8)
	_training_picker_box.visible = false
	left_vb.add_child(_training_picker_box)

	var tr_hdr := Label.new()
	tr_hdr.text = "TRAINING  —  CHOOSE A TRACK OR JUMP TO ANY LESSON"
	tr_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tr_hdr.add_theme_font_size_override("font_size", 13)
	tr_hdr.add_theme_color_override("font_color", Color(0.12, 0.62, 0.44))
	_training_picker_box.add_child(tr_hdr)

	var tr_tabs := HBoxContainer.new()
	tr_tabs.add_theme_constant_override("separation", 6)
	_training_picker_box.add_child(tr_tabs)
	_training_track_btns.clear()
	for t in TrainingCatalogScript.get_tracks():
		var tid := str(t["id"])
		var tb := Button.new()
		tb.name = "TrainingTab_%s" % tid
		tb.text = str(t["short"])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tid_cap := tid
		tb.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop")
			_select_training_track(tid_cap)
		)
		tr_tabs.add_child(tb)
		_training_track_btns[tid] = tb

	_training_desc_lbl = Label.new()
	_training_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_training_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_training_desc_lbl.add_theme_font_size_override("font_size", 12)
	_training_desc_lbl.add_theme_color_override("font_color", Color(0.28, 0.38, 0.52))
	_training_picker_box.add_child(_training_desc_lbl)

	_training_start_btn = Button.new()
	_training_start_btn.name = "StartTrainingTrackButton"
	_training_start_btn.text = "START / CONTINUE TRACK"
	UIStyle.style_button(_training_start_btn, Color(0.14, 0.78, 0.54), Color.WHITE, 15)
	_training_start_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		var lessons: Array = TrainingCatalogScript.get_lessons(_training_active_track)
		var first_todo := 0
		for i in range(lessons.size()):
			if not GameConfig.is_tutorial_completed(str(lessons[i].get("id", ""))):
				first_todo = i
				break
		training_requested.emit(_training_active_track, first_todo)
	)
	_training_picker_box.add_child(_training_start_btn)

	var tr_scroll := ScrollContainer.new()
	tr_scroll.custom_minimum_size = Vector2(0, 195)
	_training_picker_box.add_child(tr_scroll)

	_training_lessons_list = VBoxContainer.new()
	_training_lessons_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_training_lessons_list.add_theme_constant_override("separation", 5)
	tr_scroll.add_child(_training_lessons_list)

	var tr_back_btn := Button.new()
	tr_back_btn.text = "← BACK"
	UIStyle.style_button(tr_back_btn, Color(0.76, 0.82, 0.90), Color(0.18, 0.28, 0.42), 14)
	tr_back_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop", -3.0, 0.92)
		_show_left_panel("main")
	)
	_training_picker_box.add_child(tr_back_btn)

	var prac_hdr := Label.new()
	prac_hdr.text = "PRACTICE  —  PICK A DRILL"
	prac_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prac_hdr.add_theme_font_size_override("font_size", 14)
	prac_hdr.add_theme_color_override("font_color", Color(0.88, 0.50, 0.10))
	_practice_picker_box.add_child(prac_hdr)

	var prac_grid := GridContainer.new()
	prac_grid.columns = 2
	prac_grid.add_theme_constant_override("h_separation", 8)
	prac_grid.add_theme_constant_override("v_separation", 8)
	_practice_picker_box.add_child(prac_grid)

	_practice_desc_lbl = Label.new()
	_practice_desc_lbl.text = str(GameConfig.PRACTICE_DRILLS[0]["desc"])
	_practice_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_practice_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_practice_desc_lbl.custom_minimum_size = Vector2(0, 34)
	_practice_desc_lbl.add_theme_font_size_override("font_size", 13)
	_practice_desc_lbl.add_theme_color_override("font_color", Color(0.22, 0.34, 0.48))

	for d in GameConfig.PRACTICE_DRILLS:
		var did := str(d["id"])
		var ddesc := str(d["desc"])
		var dbtn := Button.new()
		dbtn.name = "PracticeDrill_%s" % did
		dbtn.text = str(d["name"])
		dbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var txt_col := Color(1.0, 0.88, 0.28) if did == "ref_practice" else Color.WHITE
		UIStyle.style_button(dbtn, d["color"], txt_col, 13)
		dbtn.mouse_entered.connect(func() -> void:
			_practice_desc_lbl.text = ddesc
		)
		dbtn.focus_entered.connect(func() -> void:
			_practice_desc_lbl.text = ddesc
		)
		dbtn.pressed.connect(func() -> void:
			if did == "ref_practice":
				SoundSynth.play_sfx("whistle", -4.0, 1.08)
			else:
				SoundSynth.play_sfx("ui_pop")
			practice_requested.emit(did)
		)
		prac_grid.add_child(dbtn)

	_practice_picker_box.add_child(_practice_desc_lbl)

	var prac_back_btn := Button.new()
	prac_back_btn.name = "PracticeBackButton"
	prac_back_btn.text = "← BACK"
	UIStyle.style_button(prac_back_btn, Color(0.76, 0.82, 0.90), Color(0.18, 0.28, 0.42), 14)
	prac_back_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop", -3.0, 0.92)
		_show_left_panel("main")
	)
	_practice_picker_box.add_child(prac_back_btn)

	# 4. INLINE SKATER CUSTOMIZATION PANEL (Skater Name, Career Profile, Jersey #, Helmet, Headgear, Tape, Handedness)
	_customize_box = VBoxContainer.new()
	_customize_box.name = "CustomizeBox"
	_customize_box.add_theme_constant_override("separation", 9)
	_customize_box.visible = false
	left_vb.add_child(_customize_box)

	var cust_hdr := Label.new()
	cust_hdr.text = "CUSTOMIZE YOUR SKATER & PROFILE"
	cust_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cust_hdr.add_theme_font_size_override("font_size", 14)
	cust_hdr.add_theme_color_override("font_color", Color(0.14, 0.64, 0.50))
	_customize_box.add_child(cust_hdr)

	var name_row := HBoxContainer.new()
	name_row.name = "SkaterNameRow"
	name_row.add_theme_constant_override("separation", 10)
	_customize_box.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = "Skater Name:"
	name_lbl.add_theme_font_size_override("font_size", 15)
	name_lbl.add_theme_color_override("font_color", Color(0.16, 0.25, 0.4))
	name_row.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.name = "SkaterNameInput"
	_name_input.text = GameConfig.player_name
	_name_input.max_length = 18
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_input(_name_input)
	_name_input.text_changed.connect(func(t: String) -> void:
		GameConfig.player_name = t.strip_edges() if not t.strip_edges().is_empty() else "Skater"
		GameConfig.save_settings()
		_refresh_customize_ui()
	)
	name_row.add_child(_name_input)

	_cust_career_lbl = Label.new()
	_cust_career_lbl.name = "CareerProfileLabel"
	_cust_career_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cust_career_lbl.add_theme_font_size_override("font_size", 12)
	_cust_career_lbl.add_theme_color_override("font_color", Color(0.28, 0.42, 0.58))
	_customize_box.add_child(_cust_career_lbl)

	var num_row := HBoxContainer.new()
	num_row.add_theme_constant_override("separation", 8)
	_customize_box.add_child(num_row)

	var num_minus := Button.new()
	num_minus.name = "JerseyNumMinus"
	num_minus.text = " - "
	UIStyle.style_button(num_minus, Color(0.76, 0.82, 0.90), Color(0.16, 0.24, 0.36), 16)
	num_minus.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.jersey_number = 99 if GameConfig.jersey_number <= 1 else (GameConfig.jersey_number - 1)
		GameConfig.save_settings()
		_refresh_customize_ui()
	)
	num_row.add_child(num_minus)

	_cust_num_lbl = Label.new()
	_cust_num_lbl.name = "JerseyNumLabel"
	_cust_num_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cust_num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cust_num_lbl.add_theme_font_size_override("font_size", 18)
	_cust_num_lbl.add_theme_color_override("font_color", Color(0.14, 0.26, 0.42))
	num_row.add_child(_cust_num_lbl)

	var num_plus := Button.new()
	num_plus.name = "JerseyNumPlus"
	num_plus.text = " + "
	UIStyle.style_button(num_plus, Color(0.76, 0.82, 0.90), Color(0.16, 0.24, 0.36), 16)
	num_plus.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.jersey_number = 1 if GameConfig.jersey_number >= 99 else (GameConfig.jersey_number + 1)
		GameConfig.save_settings()
		_refresh_customize_ui()
	)
	num_row.add_child(num_plus)

	_cust_helmet_btn = Button.new()
	_cust_helmet_btn.name = "HelmetColorButton"
	_cust_helmet_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.helmet_color_index = (GameConfig.helmet_color_index + 1) % GameConfig.AVATAR_ACCESSORY_PALETTE.size()
		GameConfig.save_settings()
		_refresh_customize_ui()
	)
	_customize_box.add_child(_cust_helmet_btn)

	_cust_acc_btn = Button.new()
	_cust_acc_btn.name = "AccessoryStyleButton"
	_cust_acc_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.accessory_style = (GameConfig.accessory_style + 1) % GameConfig.ACCESSORY_STYLES.size()
		GameConfig.save_settings()
		_refresh_customize_ui()
	)
	_customize_box.add_child(_cust_acc_btn)

	_cust_tape_btn = Button.new()
	_cust_tape_btn.name = "StickTapeButton"
	_cust_tape_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.stick_tape_index = (GameConfig.stick_tape_index + 1) % GameConfig.STICK_TAPE_COLORS.size()
		GameConfig.save_settings()
		_refresh_customize_ui()
	)
	_customize_box.add_child(_cust_tape_btn)

	_cust_hand_btn = Button.new()
	_cust_hand_btn.name = "HandednessButton"
	_cust_hand_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.left_handed = not GameConfig.left_handed
		GameConfig.save_settings()
		_refresh_customize_ui()
	)
	_customize_box.add_child(_cust_hand_btn)

	var cust_back_btn := Button.new()
	cust_back_btn.name = "CustomizeBackButton"
	cust_back_btn.text = "← BACK"
	UIStyle.style_button(cust_back_btn, Color(0.76, 0.82, 0.90), Color(0.18, 0.28, 0.42), 14)
	cust_back_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop", -3.0, 0.92)
		_show_left_panel("main")
	)
	_customize_box.add_child(cust_back_btn)

	# 5. INLINE TABBED SETTINGS PANEL (Display, Graphics, Audio, Controls, VR)
	_settings_panel = SettingsPanelScript.new()
	_settings_panel.visible = false
	_settings_panel.connect("back_requested", func() -> void:
		_show_left_panel("main")
	)
	left_vb.add_child(_settings_panel)
	_refresh_customize_ui()

	# 5. INLINE PLAY WITH FRIENDS PANEL (LAN / Wi-Fi Local + Online Cloud Relay!)
	_friends_picker_box = VBoxContainer.new()
	_friends_picker_box.name = "PlayWithFriendsBox"
	_friends_picker_box.add_theme_constant_override("separation", 10)
	_friends_picker_box.visible = false
	left_vb.add_child(_friends_picker_box)

	var online_hdr := Label.new()
	online_hdr.text = "PLAY WITH FRIENDS  —  LAN / WI-FI OR ONLINE"
	online_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	online_hdr.add_theme_font_size_override("font_size", 14)
	online_hdr.add_theme_color_override("font_color", Color(0.95, 0.34, 0.50))
	_friends_picker_box.add_child(online_hdr)

	# Mode switcher: direct LAN / Wi-Fi (zero cloud!) vs Online Cloud Relay
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	_friends_picker_box.add_child(tab_row)

	_lan_tab_btn = Button.new()
	_lan_tab_btn.name = "LanTabButton"
	_lan_tab_btn.text = "LAN / WI-FI (LOCAL)"
	_lan_tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_tab_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_select_mp_tab(true)
	)
	tab_row.add_child(_lan_tab_btn)

	_online_tab_btn = Button.new()
	_online_tab_btn.name = "OnlineTabButton"
	_online_tab_btn.text = "ONLINE (CLOUD)"
	_online_tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_online_tab_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_select_mp_tab(false)
	)
	tab_row.add_child(_online_tab_btn)

	# --- LAN / WI-FI SECTION (Direct local play, no internet or cloud server needed!) ---
	_lan_section = VBoxContainer.new()
	_lan_section.name = "LanSection"
	_lan_section.add_theme_constant_override("separation", 9)
	_friends_picker_box.add_child(_lan_section)

	var my_ip_lbl := Label.new()
	my_ip_lbl.text = "Your Wi-Fi / LAN IP:  %s" % NetworkManager.get_local_lan_ip()
	my_ip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	my_ip_lbl.add_theme_font_size_override("font_size", 13)
	my_ip_lbl.add_theme_color_override("font_color", Color(0.16, 0.44, 0.68))
	_lan_section.add_child(my_ip_lbl)

	var lan_host_btn := Button.new()
	lan_host_btn.name = "HostLanButton"
	lan_host_btn.text = "HOST LAN / WI-FI ROOM"
	UIStyle.style_button(lan_host_btn, Color(0.14, 0.78, 0.56))
	lan_host_btn.pressed.connect(_on_host_lan_pressed)
	_lan_section.add_child(lan_host_btn)

	var lan_join_row := HBoxContainer.new()
	lan_join_row.add_theme_constant_override("separation", 10)
	_lan_section.add_child(lan_join_row)

	_lan_ip_input = LineEdit.new()
	_lan_ip_input.name = "LanIpInput"
	_lan_ip_input.text = GameConfig.last_lan_ip
	_lan_ip_input.placeholder_text = "Host IP (e.g. %s)" % NetworkManager.get_local_lan_ip()
	_lan_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_input(_lan_ip_input)
	lan_join_row.add_child(_lan_ip_input)

	var lan_join_btn := Button.new()
	lan_join_btn.name = "JoinLanButton"
	lan_join_btn.text = "JOIN IP"
	UIStyle.style_button(lan_join_btn, Color(0.22, 0.66, 1.0))
	lan_join_btn.pressed.connect(_on_join_lan_pressed)
	lan_join_row.add_child(lan_join_btn)

	_lan_games_list = VBoxContainer.new()
	_lan_games_list.name = "LanGamesList"
	_lan_games_list.add_theme_constant_override("separation", 6)
	_lan_section.add_child(_lan_games_list)

	# --- ONLINE CLOUD RELAY SECTION ---
	_online_section = VBoxContainer.new()
	_online_section.name = "OnlineSection"
	_online_section.add_theme_constant_override("separation", 10)
	_friends_picker_box.add_child(_online_section)

	var host_btn := Button.new()
	host_btn.text = "HOST ONLINE ROOM (GET CODE)"
	UIStyle.style_button(host_btn, Color(1.0, 0.42, 0.56))
	host_btn.pressed.connect(_on_host_pressed)
	_online_section.add_child(host_btn)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 10)
	_online_section.add_child(join_row)

	_code_input = LineEdit.new()
	_code_input.placeholder_text = "CODE (e.g. PUCK)"
	_code_input.max_length = 6
	_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_input(_code_input)
	join_row.add_child(_code_input)

	var join_btn := Button.new()
	join_btn.text = "JOIN ROOM"
	UIStyle.style_button(join_btn, Color(0.54, 0.46, 1.0))
	join_btn.pressed.connect(_on_join_pressed)
	join_row.add_child(join_btn)

	var relay_lbl := Label.new()
	relay_lbl.text = "Relay Server (Cloud Run default or custom ws://):"
	relay_lbl.add_theme_font_size_override("font_size", 13)
	relay_lbl.add_theme_color_override("font_color", Color(0.38, 0.48, 0.62))
	_online_section.add_child(relay_lbl)

	_relay_input = LineEdit.new()
	_relay_input.text = GameConfig.relay_url
	UIStyle.style_input(_relay_input)
	_relay_input.add_theme_font_size_override("font_size", 13)
	_relay_input.text_changed.connect(func(t: String) -> void:
		GameConfig.relay_url = t.strip_edges()
		GameConfig.save_settings()
	)
	_online_section.add_child(_relay_input)

	var friends_back_btn := Button.new()
	friends_back_btn.name = "FriendsBackButton"
	friends_back_btn.text = "← BACK"
	UIStyle.style_button(friends_back_btn, Color(0.76, 0.82, 0.90), Color(0.18, 0.28, 0.42), 14)
	friends_back_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop", -3.0, 0.92)
		_show_left_panel("main")
	)
	_friends_picker_box.add_child(friends_back_btn)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", Color(0.12, 0.62, 0.48))
	_status_label.visible = false
	left_vb.add_child(_status_label)

	_select_mp_tab(true)
	_status_label.visible = false

	# Compact bottom-left quick controls hint pill (press H in-game for full role-aware guide!)
	var hint_pill := PanelContainer.new()
	hint_pill.name = "ControlsHintBadge"
	hint_pill.anchor_left = 0.0
	hint_pill.anchor_right = 0.0
	hint_pill.anchor_top = 1.0
	hint_pill.anchor_bottom = 1.0
	hint_pill.grow_horizontal = Control.GROW_DIRECTION_END
	hint_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint_pill.offset_left = 18
	hint_pill.offset_right = 20
	hint_pill.offset_top = -18
	hint_pill.offset_bottom = -14
	var hint_sb := StyleBoxFlat.new()
	hint_sb.bg_color = Color(0.06, 0.11, 0.20, 0.76)
	hint_sb.border_color = Color(0.58, 0.86, 1.0, 0.45)
	hint_sb.set_border_width_all(2)
	hint_sb.set_corner_radius_all(12)
	hint_sb.content_margin_left = 12
	hint_sb.content_margin_right = 12
	hint_sb.content_margin_top = 5
	hint_sb.content_margin_bottom = 5
	hint_pill.add_theme_stylebox_override("panel", hint_sb)
	hint_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint_pill)

	_hint_lbl = Label.new()
	_hint_lbl.name = "ControlsHintLabel"
	_hint_lbl.add_theme_font_size_override("font_size", 12)
	_hint_lbl.add_theme_color_override("font_color", Color(0.86, 0.94, 1.0))
	_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_pill.add_child(_hint_lbl)
	_refresh_controls_hint()

	# Bottom-right version / dev-build indicator badge so players & testers can confirm exact build/changes
	var ver_pill := PanelContainer.new()
	ver_pill.name = "VersionBadge"
	ver_pill.anchor_left = 1.0
	ver_pill.anchor_right = 1.0
	ver_pill.anchor_top = 1.0
	ver_pill.anchor_bottom = 1.0
	ver_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver_pill.offset_left = -20
	ver_pill.offset_right = -18
	ver_pill.offset_top = -18
	ver_pill.offset_bottom = -14
	var ver_sb := StyleBoxFlat.new()
	ver_sb.bg_color = Color(0.06, 0.11, 0.20, 0.78)
	ver_sb.border_color = Color(0.58, 0.86, 1.0, 0.55)
	ver_sb.set_border_width_all(2)
	ver_sb.set_corner_radius_all(12)
	ver_sb.content_margin_left = 12
	ver_sb.content_margin_right = 12
	ver_sb.content_margin_top = 5
	ver_sb.content_margin_bottom = 5
	ver_pill.add_theme_stylebox_override("panel", ver_sb)
	ver_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ver_pill)

	var ver_lbl := Label.new()
	ver_lbl.name = "VersionLabel"
	ver_lbl.text = GameConfig.get_version_string()
	ver_lbl.add_theme_font_size_override("font_size", 12)
	ver_lbl.add_theme_color_override("font_color", Color(0.86, 0.94, 1.0))
	ver_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ver_pill.add_child(ver_lbl)


func _show_left_panel(panel_name: String) -> void:
	if _title_banner != null:
		_title_banner.visible = (panel_name != "settings")
	if _left_card != null:
		_left_card.custom_minimum_size = Vector2(580 if panel_name == "settings" else 500, 0)
	if _main_modes_box != null:
		_main_modes_box.visible = (panel_name == "main")
	if _solo_picker_box != null:
		_solo_picker_box.visible = (panel_name == "solo")
	if _friends_picker_box != null:
		_friends_picker_box.visible = (panel_name == "friends")
	if _practice_picker_box != null:
		_practice_picker_box.visible = (panel_name == "practice")
	if _training_picker_box != null:
		_training_picker_box.visible = (panel_name == "training")
		if panel_name == "training":
			_select_training_track(_training_active_track)
	if _customize_box != null:
		_customize_box.visible = (panel_name == "customize")
	if _settings_panel != null:
		_settings_panel.visible = (panel_name == "settings")
		if panel_name == "settings":
			_settings_panel.call("refresh")
	if _status_label != null and panel_name != "friends":
		_status_label.visible = false
	if panel_name == "main":
		_refresh_customize_ui()
		if _solo_open_btn != null:
			_solo_open_btn.call_deferred("grab_focus")
	elif panel_name == "solo" and _solo_picker_box != null:
		var first_btn := _solo_picker_box.get_node_or_null("SoloSkaterButton") as Button
		if first_btn != null:
			first_btn.call_deferred("grab_focus")
	elif panel_name == "friends":
		_select_mp_tab(_lan_section == null or _lan_section.visible)
		if _friends_picker_box != null:
			var host_lan := _friends_picker_box.find_child("HostLanButton", true, false) as Button
			if host_lan != null:
				host_lan.call_deferred("grab_focus")
	elif panel_name == "practice" and _practice_picker_box != null:
		var first_drill := _practice_picker_box.find_child("PracticeDrill_target_sniping", true, false) as Button
		if first_drill != null:
			first_drill.call_deferred("grab_focus")
	elif panel_name == "training" and _training_start_btn != null:
		_training_start_btn.call_deferred("grab_focus")
	elif panel_name == "settings" and _settings_panel != null:
		_settings_panel.call_deferred("focus_default")
	elif panel_name == "customize":
		_refresh_customize_ui()
		if _name_input != null:
			_name_input.call_deferred("grab_focus")


func _select_training_track(track_id: String) -> void:
	_training_active_track = track_id
	var tinfo: Dictionary = TrainingCatalogScript.get_track_info(track_id)
	var lessons: Array = TrainingCatalogScript.get_lessons(track_id)
	var accent: Color = tinfo.get("color", Color(0.18, 0.78, 0.56))

	var done_cnt := 0
	for l in lessons:
		if GameConfig.is_tutorial_completed(str(l.get("id", ""))):
			done_cnt += 1

	for tid in _training_track_btns.keys():
		var b: Button = _training_track_btns[tid]
		var on: bool = (tid == track_id)
		var ti: Dictionary = TrainingCatalogScript.get_track_info(tid)
		var col: Color = ti.get("color", Color(0.20, 0.70, 0.90))
		UIStyle.style_button(b, col if on else Color(0.84, 0.90, 0.96), Color.WHITE if on else Color(0.20, 0.30, 0.44), 12)

	if _training_desc_lbl != null:
		_training_desc_lbl.text = "%s  (%d / %d completed)" % [str(tinfo.get("desc", "")), done_cnt, lessons.size()]
	if _training_start_btn != null:
		_training_start_btn.text = ("REPLAY %s" if done_cnt >= lessons.size() else "START / CONTINUE %s") % str(tinfo.get("name", "TRACK"))
		UIStyle.style_button(_training_start_btn, accent, Color.WHITE, 14)

	if _training_lessons_list != null:
		for ch in _training_lessons_list.get_children():
			ch.queue_free()
		for i in range(lessons.size()):
			var l: Dictionary = lessons[i]
			var lid := str(l.get("id", ""))
			var done := GameConfig.is_tutorial_completed(lid)
			var diff := str(l.get("difficulty", "BASIC"))
			var lbtn := Button.new()
			lbtn.name = "TrainingLesson_%s" % lid
			lbtn.text = "%s%d. %s  [%s]" % [("✓ " if done else ""), i + 1, str(l.get("title", "Lesson")), diff]
			lbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			UIStyle.style_button(lbtn, Color(0.88, 0.97, 0.92) if done else Color(0.92, 0.96, 1.0), Color(0.08, 0.48, 0.32) if done else Color(0.14, 0.24, 0.38), 12)
			var idx_cap := i
			lbtn.pressed.connect(func() -> void:
				SoundSynth.play_sfx("ui_pop")
				training_requested.emit(track_id, idx_cap)
			)
			_training_lessons_list.add_child(lbtn)


func _refresh_customize_ui() -> void:
	if _cust_career_lbl != null:
		var ps: Dictionary = GameConfig.profile_stats
		var gp := int(ps.get("matches_played", 0))
		if gp > 0:
			var ref_str := ("  •  Best Ref: %s" % str(ps["best_ref_grade"])) if not str(ps.get("best_ref_grade", "")).is_empty() else ""
			_cust_career_lbl.text = "Career: %d GP  •  %d W  •  %d G  •  %d A  •  %d SV  •  %d HIT%s" % [
				gp, int(ps.get("matches_won", 0)), int(ps.get("career_goals", 0)),
				int(ps.get("career_assists", 0)), int(ps.get("career_saves", 0)), int(ps.get("career_hits", 0)), ref_str
			]
		else:
			_cust_career_lbl.text = "Profile & settings auto-save to this device!"
	if _cust_num_lbl != null:
		_cust_num_lbl.text = "JERSEY NUMBER:  #%d" % GameConfig.jersey_number
	if _cust_helmet_btn != null:
		var hnames := ["Gold", "Mint", "Lavender", "Tangerine", "Cyan", "Pink"]
		var hi := GameConfig.helmet_color_index % GameConfig.AVATAR_ACCESSORY_PALETTE.size()
		var hcol: Color = GameConfig.AVATAR_ACCESSORY_PALETTE[hi]
		_cust_helmet_btn.text = "HELMET COLOR:  %s" % hnames[hi % hnames.size()].to_upper()
		UIStyle.style_button(_cust_helmet_btn, hcol, Color(0.12, 0.18, 0.28), 14)
	if _cust_acc_btn != null:
		var ai := GameConfig.accessory_style % GameConfig.ACCESSORY_STYLES.size()
		_cust_acc_btn.text = "HEADGEAR:  %s" % str(GameConfig.ACCESSORY_STYLES[ai]).to_upper()
		UIStyle.style_button(_cust_acc_btn, Color(0.24, 0.68, 0.96), Color.WHITE, 14)
	if _cust_tape_btn != null:
		var ti := GameConfig.stick_tape_index % GameConfig.STICK_TAPE_COLORS.size()
		var tent: Dictionary = GameConfig.STICK_TAPE_COLORS[ti]
		var tcol: Color = tent["color"]
		var is_dark := tcol.get_luminance() < 0.45
		_cust_tape_btn.text = "STICK TAPE:  %s" % str(tent["name"]).to_upper()
		UIStyle.style_button(_cust_tape_btn, tcol, Color.WHITE if is_dark else Color(0.14, 0.22, 0.34), 14)
	if _cust_hand_btn != null:
		_cust_hand_btn.text = "SHOT HANDEDNESS:  %s" % ("LEFT SHOT" if GameConfig.left_handed else "RIGHT SHOT")
		UIStyle.style_button(_cust_hand_btn, Color(0.54, 0.46, 0.92), Color.WHITE, 14)
	if _main_modes_box != null:
		var cbtn := _main_modes_box.get_node_or_null("CustomizeButton") as Button
		if cbtn != null:
			cbtn.text = "CUSTOMIZE SKATER  (%s • #%d)" % [GameConfig.player_name, GameConfig.jersey_number]


func _select_mp_tab(show_lan: bool) -> void:
	if _lan_section != null:
		_lan_section.visible = show_lan
	if _online_section != null:
		_online_section.visible = not show_lan
	if _lan_tab_btn != null:
		UIStyle.style_button(_lan_tab_btn, Color(0.14, 0.72, 0.54) if show_lan else Color(0.76, 0.82, 0.90), Color.WHITE if show_lan else Color(0.24, 0.34, 0.48), 13)
	if _online_tab_btn != null:
		UIStyle.style_button(_online_tab_btn, Color(1.0, 0.42, 0.56) if not show_lan else Color(0.76, 0.82, 0.90), Color.WHITE if not show_lan else Color(0.24, 0.34, 0.48), 13)
	if show_lan:
		set_status("Play directly on local Wi-Fi / LAN — no cloud or internet needed!", Color(0.12, 0.62, 0.48))
	else:
		set_status("Cloud relay ready — host a room to share a 4-letter code!", Color(0.12, 0.62, 0.48))


func _on_host_lan_pressed() -> void:
	SoundSynth.play_sfx("ui_pop")
	GameConfig.match_settings["mode"] = "online"
	set_status("Starting local LAN / Wi-Fi room...", Color(0.14, 0.56, 0.88))
	NetworkManager.host_lan_room(GameConfig.player_name, GameConfig.match_settings)


func _on_join_lan_pressed() -> void:
	SoundSynth.play_sfx("ui_pop")
	var ip_str := _lan_ip_input.text.strip_edges()
	if ip_str.is_empty():
		set_status("Type the host's LAN / Wi-Fi IP or click a discovered game below!", Color(1.0, 0.36, 0.48))
		return
	GameConfig.last_lan_ip = ip_str
	GameConfig.save_settings()
	GameConfig.match_settings["mode"] = "online"
	set_status("Connecting to LAN host %s..." % ip_str, Color(0.14, 0.56, 0.88))
	NetworkManager.join_lan_room(ip_str, GameConfig.player_name)


func _on_lan_games_updated(games: Array) -> void:
	if _lan_games_list == null:
		return
	for c in _lan_games_list.get_children():
		c.queue_free()
	if games.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Scanning local Wi-Fi / LAN for open games..."
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", Color(0.42, 0.52, 0.66))
		_lan_games_list.add_child(empty_lbl)
		return
	for g in games:
		var g_ip := str(g.get("ip", "127.0.0.1"))
		var g_port := int(g.get("port", NetworkManager.DEFAULT_LAN_PORT))
		var g_host := str(g.get("host", "Host"))
		var g_cnt := int(g.get("players", 1))
		var g_live := bool(g.get("inMatch", false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_lan_games_list.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s (%d) • %s%s" % [g_host, g_cnt, g_ip, " [IN MATCH]" if g_live else ""]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", Color(0.14, 0.24, 0.38))
		row.add_child(lbl)

		var btn := Button.new()
		btn.text = "JOIN"
		UIStyle.style_button(btn, Color(0.16, 0.78, 0.56), Color.WHITE, 12)
		btn.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop")
			GameConfig.match_settings["mode"] = "online"
			set_status("Joining %s (%s)..." % [g_host, g_ip], Color(0.14, 0.56, 0.88))
			NetworkManager.join_lan_room(g_ip, GameConfig.player_name, g_port)
		)
		row.add_child(btn)


func _on_host_pressed() -> void:
	SoundSynth.play_sfx("ui_pop")
	GameConfig.relay_url = _relay_input.text.strip_edges()
	GameConfig.save_settings()
	GameConfig.match_settings["mode"] = "online"
	set_status("Connecting to relay & creating room...", Color(0.14, 0.56, 0.88))
	NetworkManager.host_online_room(GameConfig.player_name, GameConfig.match_settings)


func _on_join_pressed() -> void:
	SoundSynth.play_sfx("ui_pop")
	GameConfig.relay_url = _relay_input.text.strip_edges()
	GameConfig.save_settings()
	var code := _code_input.text.strip_edges().to_upper()
	if code.is_empty():
		set_status("Type a 4-letter room code from your friend first!", Color(1.0, 0.36, 0.48))
		return
	set_status("Joining room %s..." % code, Color(0.14, 0.56, 0.88))
	NetworkManager.join_online_room(code, GameConfig.player_name)


func _on_connection_error(msg: String) -> void:
	set_status(msg, Color(0.95, 0.25, 0.38))
