extends CanvasLayer
class_name TrainingGuideWindow

const TrainingCatalogScript := preload("res://scripts/game/TrainingCatalog.gd")

signal start_drill_requested()
signal select_lesson_requested(lesson_idx: int)
signal next_lesson_requested()
signal switch_track_requested(track_id: String)
signal exit_training_requested()

var _guide_overlay: Control
var _track_badge_lbl: Label
var _diff_badge_lbl: Label
var _title_lbl: Label
var _summary_lbl: Label
var _controls_lbl: Label
var _steps_lbl: Label
var _goal_lbl: Label
var _video_holder: PanelContainer
var _demo_player: SkillDemoCanvas
var _ext_video_player: VideoStreamPlayer
var _video_play_btn: Button
var _video_time_lbl: Label
var _video_bar: ProgressBar
var _lesson_jump_box: HBoxContainer
var _start_btn: Button
var _next_btn: Button

# Compact live objective HUD card while practicing
var _obj_card: PanelContainer
var _obj_track_lbl: Label
var _obj_title_lbl: Label
var _obj_goal_lbl: Label
var _obj_bar: ProgressBar
var _obj_hint_lbl: Label

# Track Complete celebration modal
var _complete_overlay: Control
var _complete_title_lbl: Label
var _complete_sub_lbl: Label

var is_guide_open: bool = false
var _cur_track_id: String = "general"
var _cur_lesson_idx: int = 0
var _cur_lesson: Dictionary = {}


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_objective_hud()
	_build_guide_modal()
	_build_track_complete_modal()
	if not GameConfig.input_mode_changed.is_connected(_on_input_glyphs_changed):
		GameConfig.input_mode_changed.connect(_on_input_glyphs_changed)
	if not GameConfig.controller_type_changed.is_connected(_on_controller_type_changed):
		GameConfig.controller_type_changed.connect(_on_controller_type_changed)
	_refresh_glyph_hints()


func _exit_tree() -> void:
	if GameConfig.input_mode_changed.is_connected(_on_input_glyphs_changed):
		GameConfig.input_mode_changed.disconnect(_on_input_glyphs_changed)
	if GameConfig.controller_type_changed.is_connected(_on_controller_type_changed):
		GameConfig.controller_type_changed.disconnect(_on_controller_type_changed)


func _on_input_glyphs_changed(_is_ctrl: bool) -> void:
	_refresh_glyph_hints()


func _on_controller_type_changed(_fam: String) -> void:
	_refresh_glyph_hints()


func _refresh_glyph_hints() -> void:
	if _obj_hint_lbl != null:
		_obj_hint_lbl.text = "[%s] Skill Guide & Video  •  [%s] Reset  •  [%s] Next" % [
			GameConfig.get_glyph("guide"),
			GameConfig.get_glyph("reset_lesson"),
			GameConfig.get_glyph("next_lesson"),
		]
	if _controls_lbl != null and not _cur_lesson.is_empty():
		var raw_ctrl := str(_cur_lesson.get("controls", ""))
		if GameConfig.using_controller:
			_controls_lbl.text = "CONTROLS (%s):  %s" % [GameConfig.get_controller_family_label().to_upper(), _adapt_controls_text(raw_ctrl)]
		else:
			_controls_lbl.text = "CONTROLS:  " + raw_ctrl


func _adapt_controls_text(text: String) -> String:
	var out := text
	out = out.replace("WASD / Left Stick", GameConfig.get_glyph("move"))
	out = out.replace("Mouse / Right Stick", GameConfig.get_glyph("look"))
	out = out.replace("LMB / RT", GameConfig.get_glyph("shoot"))
	out = out.replace("RMB / LT", GameConfig.get_glyph("free_stick"))
	out = out.replace("Space / E / LB", GameConfig.get_glyph("aim_high"))
	out = out.replace("Space / LB", GameConfig.get_glyph("aim_high"))
	out = out.replace("Shift / A / L3", GameConfig.get_glyph("dash"))
	out = out.replace("Shift / L3 / A", GameConfig.get_glyph("dash"))
	out = out.replace("Shift / A", GameConfig.get_glyph("dash"))
	out = out.replace("F / RB / X", GameConfig.get_glyph("poke_check"))
	out = out.replace("F / RB", GameConfig.get_glyph("poke_check"))
	out = out.replace("F / Q / X", GameConfig.get_glyph("poke_check"))
	out = out.replace("Q / R / Y", GameConfig.get_glyph("warn"))
	out = out.replace("Q / Y", GameConfig.get_glyph("drop_pass"))
	out = out.replace("R / Y", GameConfig.get_glyph("call_pass"))
	out = out.replace("V / R3", GameConfig.get_glyph("toggle_camera"))
	out = out.replace("LMB / Space", GameConfig.get_glyph("ref_drop"))
	out = out.replace("LMB / F", GameConfig.get_glyph("ref_whistle"))
	out = out.replace("Hold RMB", GameConfig.get_glyph("ref_wheel"))
	out = out.replace("LMB", GameConfig.get_glyph("shoot"))
	out = out.replace("RMB", GameConfig.get_glyph("free_stick"))
	return out


func _process(delta: float) -> void:
	if _guide_overlay != null and _guide_overlay.visible and _demo_player != null:
		_demo_player.step_demo(delta)
		if _video_bar != null:
			_video_bar.value = _demo_player.get_progress() * 100.0
		if _video_time_lbl != null:
			_video_time_lbl.text = "0:%02d / 0:%02d" % [int(floor(_demo_player.elapsed)), int(round(_demo_player.duration))]


func show_lesson_guide(track_id: String, lesson_idx: int, lesson: Dictionary, open_modal: bool = true) -> void:
	_cur_track_id = track_id
	_cur_lesson_idx = lesson_idx
	_cur_lesson = lesson
	var track_info: Dictionary = TrainingCatalogScript.get_track_info(track_id)
	var lessons: Array = TrainingCatalogScript.get_lessons(track_id)
	var accent: Color = track_info.get("color", Color(0.20, 0.80, 1.0))

	if _complete_overlay != null:
		_complete_overlay.visible = false

	_track_badge_lbl.text = "%s  •  LESSON %d OF %d" % [str(track_info.get("name", "TRAINING")), lesson_idx + 1, lessons.size()]
	_track_badge_lbl.add_theme_color_override("font_color", accent)
	var diff := str(lesson.get("difficulty", "BASIC"))
	_diff_badge_lbl.text = diff
	var dcol := Color(0.20, 0.82, 0.56) if diff == "BASIC" else (Color(0.95, 0.68, 0.16) if diff == "INTERMEDIATE" else Color(0.95, 0.34, 0.46))
	_diff_badge_lbl.add_theme_color_override("font_color", dcol)

	_title_lbl.text = str(lesson.get("title", "Tutorial"))
	_summary_lbl.text = str(lesson.get("summary", ""))
	_refresh_glyph_hints()
	var steps_arr: Array = lesson.get("steps", [])
	var lines: Array[String] = []
	for i in range(steps_arr.size()):
		lines.append("%d.  %s" % [i + 1, str(steps_arr[i])])
	_steps_lbl.text = "\n".join(lines)
	_goal_lbl.text = "TASK TO ADVANCE:  " + str(lesson.get("goal_text", ""))

	# Configure brief demo video (external .ogv if present, otherwise built-in animated rink demonstration!)
	var has_vid := bool(lesson.get("has_video", true))
	_video_holder.visible = has_vid
	if has_vid:
		var ogv_path := "res://assets/training_videos/%s.ogv" % str(lesson.get("id", ""))
		if ResourceLoader.exists(ogv_path):
			_ext_video_player.stream = load(ogv_path)
			_ext_video_player.visible = true
			_demo_player.visible = false
			_ext_video_player.play()
		else:
			_ext_video_player.visible = false
			_demo_player.visible = true
			_demo_player.set_demo(str(lesson.get("demo_type", "skate_look")), accent)
		if _video_play_btn != null:
			_video_play_btn.text = "PAUSE"

	# Rebuild lesson jump strip so player can jump directly to any tutorial in the track
	for ch in _lesson_jump_box.get_children():
		ch.queue_free()
	for i in range(lessons.size()):
		var l_dict: Dictionary = lessons[i]
		var lid := str(l_dict.get("id", ""))
		var done := GameConfig.is_tutorial_completed(lid)
		var is_cur := (i == lesson_idx)
		var jbtn := Button.new()
		jbtn.text = "%d%s" % [i + 1, (" ✓" if done else "")]
		jbtn.tooltip_text = str(l_dict.get("title", "Lesson"))
		jbtn.custom_minimum_size = Vector2(44, 30)
		var bcol := accent if is_cur else (Color(0.20, 0.74, 0.56) if done else Color(0.84, 0.90, 0.96))
		var tcol := Color.WHITE if (is_cur or done) else Color(0.18, 0.28, 0.42)
		UIStyle.style_button(jbtn, bcol, tcol, 12)
		var idx_cap := i
		jbtn.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop")
			select_lesson_requested.emit(idx_cap)
		)
		_lesson_jump_box.add_child(jbtn)

	if _next_btn != null:
		_next_btn.visible = (lesson_idx + 1 < lessons.size())

	# Sync compact live objective HUD card
	_obj_track_lbl.text = "%s  (%d/%d)" % [str(track_info.get("short", "TRAIN")), lesson_idx + 1, lessons.size()]
	_obj_track_lbl.add_theme_color_override("font_color", accent.lightened(0.22))
	_obj_title_lbl.text = str(lesson.get("title", "Tutorial"))
	update_objective_progress(0, int(lesson.get("target_count", 1)), str(lesson.get("goal_text", "")))

	set_guide_open(open_modal)


func set_guide_open(open: bool) -> void:
	is_guide_open = open
	if _guide_overlay != null:
		_guide_overlay.visible = open
	if _obj_card != null:
		_obj_card.visible = (not open) and (_complete_overlay == null or not _complete_overlay.visible)
	if open and _start_btn != null:
		_start_btn.grab_focus()


func update_objective_progress(current: int, target: int, status_override: String = "") -> void:
	var tgt := maxi(1, target)
	var cur := clampi(current, 0, tgt)
	if _obj_goal_lbl != null:
		var base := status_override if not status_override.is_empty() else str(_cur_lesson.get("goal_text", ""))
		_obj_goal_lbl.text = "%s  (%d / %d)" % [base, cur, tgt]
	if _obj_bar != null:
		_obj_bar.value = (float(cur) / float(tgt)) * 100.0


func show_track_complete(track_id: String) -> void:
	set_guide_open(false)
	var tinfo: Dictionary = TrainingCatalogScript.get_track_info(track_id)
	if _complete_title_lbl != null:
		_complete_title_lbl.text = "%s COMPLETE!" % str(tinfo.get("name", "TRAINING"))
	if _complete_sub_lbl != null:
		_complete_sub_lbl.text = "You mastered every lesson in %s. Jump into another training track or hit the ice in a live match!" % str(tinfo.get("name", "Training"))
	if _complete_overlay != null:
		_complete_overlay.visible = true
	if _obj_card != null:
		_obj_card.visible = false


func _build_objective_hud() -> void:
	_obj_card = PanelContainer.new()
	_obj_card.name = "TrainingObjectiveCard"
	_obj_card.anchor_left = 1.0
	_obj_card.anchor_right = 1.0
	_obj_card.anchor_top = 0.0
	_obj_card.anchor_bottom = 0.0
	_obj_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_obj_card.offset_left = -332
	_obj_card.offset_right = -14
	_obj_card.offset_top = 48
	_obj_card.offset_bottom = 152
	_obj_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UIStyle.make_panel(Color(0.06, 0.11, 0.20, 0.88), Color(0.26, 0.86, 1.0), 14, 2)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_obj_card.add_theme_stylebox_override("panel", sb)
	_obj_card.visible = false
	add_child(_obj_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_card.add_child(vb)

	_obj_track_lbl = Label.new()
	_obj_track_lbl.text = "TRAINING (1/4)"
	_obj_track_lbl.add_theme_font_size_override("font_size", 11)
	_obj_track_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_obj_track_lbl)

	_obj_title_lbl = Label.new()
	_obj_title_lbl.text = "Lesson Title"
	_obj_title_lbl.add_theme_font_size_override("font_size", 15)
	_obj_title_lbl.add_theme_color_override("font_color", Color.WHITE)
	_obj_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_obj_title_lbl)

	_obj_goal_lbl = Label.new()
	_obj_goal_lbl.text = "Objective (0 / 1)"
	_obj_goal_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_obj_goal_lbl.add_theme_font_size_override("font_size", 12)
	_obj_goal_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.36))
	_obj_goal_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_obj_goal_lbl)

	_obj_bar = ProgressBar.new()
	_obj_bar.max_value = 100.0
	_obj_bar.value = 0.0
	_obj_bar.show_percentage = false
	_obj_bar.custom_minimum_size = Vector2(0, 8)
	_obj_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color(0.16, 0.24, 0.36, 0.85)
	pbg.set_corner_radius_all(4)
	var pfg := StyleBoxFlat.new()
	pfg.bg_color = Color(0.24, 0.94, 0.68)
	pfg.set_corner_radius_all(4)
	_obj_bar.add_theme_stylebox_override("background", pbg)
	_obj_bar.add_theme_stylebox_override("fill", pfg)
	vb.add_child(_obj_bar)

	_obj_hint_lbl = Label.new()
	_obj_hint_lbl.text = "[G] Skill Guide & Video  •  [R] Reset  •  [N] Next"
	_obj_hint_lbl.add_theme_font_size_override("font_size", 10)
	_obj_hint_lbl.add_theme_color_override("font_color", Color(0.72, 0.84, 0.96))
	_obj_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_obj_hint_lbl)


func _build_guide_modal() -> void:
	_guide_overlay = ColorRect.new()
	_guide_overlay.name = "TrainingGuideModal"
	_guide_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guide_overlay.color = Color(0.04, 0.09, 0.17, 0.72)
	_guide_overlay.visible = false
	add_child(_guide_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guide_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(880, 0)
	var csb := UIStyle.make_panel(Color(0.98, 0.99, 1.0, 0.98), Color(0.22, 0.76, 1.0), 24, 4)
	csb.content_margin_left = 24
	csb.content_margin_right = 24
	csb.content_margin_top = 18
	csb.content_margin_bottom = 18
	card.add_theme_stylebox_override("panel", csb)
	center.add_child(card)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 12)
	card.add_child(root_vb)

	# Header Row
	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 12)
	root_vb.add_child(hdr_hb)

	_track_badge_lbl = Label.new()
	_track_badge_lbl.text = "TRAINING  •  LESSON 1 OF 4"
	_track_badge_lbl.add_theme_font_size_override("font_size", 13)
	hdr_hb.add_child(_track_badge_lbl)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_hb.add_child(sp)

	_diff_badge_lbl = Label.new()
	_diff_badge_lbl.text = "BASIC"
	_diff_badge_lbl.add_theme_font_size_override("font_size", 13)
	hdr_hb.add_child(_diff_badge_lbl)

	_title_lbl = UIStyle.make_heading("Skill Title", 30, Color(0.12, 0.22, 0.36))
	root_vb.add_child(_title_lbl)

	# Two-column content: Left = How to perform skill | Right = Brief Demo Video Clip!
	var body_hb := HBoxContainer.new()
	body_hb.add_theme_constant_override("separation", 18)
	root_vb.add_child(body_hb)

	var left_vb := VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.custom_minimum_size = Vector2(400, 0)
	left_vb.add_theme_constant_override("separation", 10)
	body_hb.add_child(left_vb)

	_summary_lbl = Label.new()
	_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_summary_lbl.add_theme_font_size_override("font_size", 14)
	_summary_lbl.add_theme_color_override("font_color", Color(0.20, 0.30, 0.44))
	left_vb.add_child(_summary_lbl)

	var ctrl_panel := PanelContainer.new()
	var ctrl_sb := UIStyle.make_panel(Color(0.91, 0.96, 1.0), Color(0.24, 0.72, 1.0), 12, 2)
	ctrl_sb.content_margin_left = 10
	ctrl_sb.content_margin_right = 10
	ctrl_sb.content_margin_top = 6
	ctrl_sb.content_margin_bottom = 6
	ctrl_panel.add_theme_stylebox_override("panel", ctrl_sb)
	left_vb.add_child(ctrl_panel)

	_controls_lbl = Label.new()
	_controls_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_controls_lbl.add_theme_font_size_override("font_size", 13)
	_controls_lbl.add_theme_color_override("font_color", Color(0.10, 0.38, 0.68))
	ctrl_panel.add_child(_controls_lbl)

	var steps_hdr := Label.new()
	steps_hdr.text = "HOW TO PERFORM THIS SKILL"
	steps_hdr.add_theme_font_size_override("font_size", 12)
	steps_hdr.add_theme_color_override("font_color", Color(0.42, 0.52, 0.66))
	left_vb.add_child(steps_hdr)

	_steps_lbl = Label.new()
	_steps_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_steps_lbl.add_theme_font_size_override("font_size", 14)
	_steps_lbl.add_theme_color_override("font_color", Color(0.14, 0.22, 0.34))
	left_vb.add_child(_steps_lbl)

	var goal_panel := PanelContainer.new()
	var goal_sb := UIStyle.make_panel(Color(0.92, 0.99, 0.95), Color(0.18, 0.80, 0.54), 12, 2)
	goal_sb.content_margin_left = 10
	goal_sb.content_margin_right = 10
	goal_sb.content_margin_top = 6
	goal_sb.content_margin_bottom = 6
	goal_panel.add_theme_stylebox_override("panel", goal_sb)
	left_vb.add_child(goal_panel)

	_goal_lbl = Label.new()
	_goal_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_goal_lbl.add_theme_font_size_override("font_size", 13)
	_goal_lbl.add_theme_color_override("font_color", Color(0.08, 0.52, 0.34))
	goal_panel.add_child(_goal_lbl)

	# Right Column: Brief Video Demonstration Player!
	_video_holder = PanelContainer.new()
	_video_holder.name = "SkillDemoVideoPanel"
	_video_holder.custom_minimum_size = Vector2(390, 290)
	var vsb := UIStyle.make_panel(Color(0.06, 0.11, 0.19, 0.98), Color(0.24, 0.78, 1.0), 16, 3)
	vsb.content_margin_left = 10
	vsb.content_margin_right = 10
	vsb.content_margin_top = 8
	vsb.content_margin_bottom = 8
	_video_holder.add_theme_stylebox_override("panel", vsb)
	body_hb.add_child(_video_holder)

	var v_vb := VBoxContainer.new()
	v_vb.add_theme_constant_override("separation", 6)
	_video_holder.add_child(v_vb)

	var v_top := HBoxContainer.new()
	v_vb.add_child(v_top)
	var v_badge := Label.new()
	v_badge.text = "▶  DEMO CLIP"
	v_badge.add_theme_font_size_override("font_size", 11)
	v_badge.add_theme_color_override("font_color", Color(0.32, 0.94, 1.0))
	v_top.add_child(v_badge)
	var v_sp := Control.new()
	v_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_top.add_child(v_sp)
	_video_time_lbl = Label.new()
	_video_time_lbl.text = "0:00 / 0:04"
	_video_time_lbl.add_theme_font_size_override("font_size", 11)
	_video_time_lbl.add_theme_color_override("font_color", Color(0.76, 0.86, 0.98))
	v_top.add_child(_video_time_lbl)

	var stage := Control.new()
	stage.custom_minimum_size = Vector2(364, 210)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	v_vb.add_child(stage)

	_demo_player = SkillDemoCanvas.new()
	_demo_player.name = "SkillDemoCanvas"
	_demo_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(_demo_player)

	_ext_video_player = VideoStreamPlayer.new()
	_ext_video_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ext_video_player.expand = true
	_ext_video_player.loop = true
	_ext_video_player.visible = false
	stage.add_child(_ext_video_player)

	_video_bar = ProgressBar.new()
	_video_bar.max_value = 100.0
	_video_bar.show_percentage = false
	_video_bar.custom_minimum_size = Vector2(0, 6)
	var vbg := StyleBoxFlat.new()
	vbg.bg_color = Color(0.16, 0.24, 0.36)
	vbg.set_corner_radius_all(3)
	var vfg := StyleBoxFlat.new()
	vfg.bg_color = Color(0.28, 0.92, 1.0)
	vfg.set_corner_radius_all(3)
	_video_bar.add_theme_stylebox_override("background", vbg)
	_video_bar.add_theme_stylebox_override("fill", vfg)
	v_vb.add_child(_video_bar)

	var v_ctrl := HBoxContainer.new()
	v_ctrl.add_theme_constant_override("separation", 8)
	v_vb.add_child(v_ctrl)

	_video_play_btn = Button.new()
	_video_play_btn.text = "PAUSE"
	UIStyle.style_button(_video_play_btn, Color(0.18, 0.52, 0.78), Color.WHITE, 11)
	_video_play_btn.pressed.connect(func() -> void:
		_demo_player.paused = not _demo_player.paused
		_video_play_btn.text = "PLAY" if _demo_player.paused else "PAUSE"
		if _ext_video_player.visible:
			_ext_video_player.paused = _demo_player.paused
	)
	v_ctrl.add_child(_video_play_btn)

	var replay_btn := Button.new()
	replay_btn.text = "REPLAY"
	UIStyle.style_button(replay_btn, Color(0.24, 0.32, 0.44), Color.WHITE, 11)
	replay_btn.pressed.connect(func() -> void:
		_demo_player.elapsed = 0.0
		_demo_player.paused = false
		_video_play_btn.text = "PAUSE"
		if _ext_video_player.visible:
			_ext_video_player.stop()
			_ext_video_player.play()
	)
	v_ctrl.add_child(replay_btn)

	# Lesson Jump Row
	var jump_hb := HBoxContainer.new()
	jump_hb.add_theme_constant_override("separation", 8)
	root_vb.add_child(jump_hb)
	var jlbl := Label.new()
	jlbl.text = "JUMP TO LESSON:"
	jlbl.add_theme_font_size_override("font_size", 12)
	jlbl.add_theme_color_override("font_color", Color(0.42, 0.52, 0.66))
	jump_hb.add_child(jlbl)

	_lesson_jump_box = HBoxContainer.new()
	_lesson_jump_box.add_theme_constant_override("separation", 6)
	jump_hb.add_child(_lesson_jump_box)

	# Action Buttons Row
	var act_hb := HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 10)
	root_vb.add_child(act_hb)

	_start_btn = Button.new()
	_start_btn.name = "StartDrillButton"
	_start_btn.text = "START DRILL  [SPACE / ENTER]"
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(_start_btn, Color(0.14, 0.80, 0.54), Color.WHITE, 16)
	_start_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		set_guide_open(false)
		start_drill_requested.emit()
	)
	act_hb.add_child(_start_btn)

	_next_btn = Button.new()
	_next_btn.name = "SkipNextLessonButton"
	_next_btn.text = "NEXT LESSON →"
	UIStyle.style_button(_next_btn, Color(0.22, 0.66, 0.96), Color.WHITE, 14)
	_next_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		next_lesson_requested.emit()
	)
	act_hb.add_child(_next_btn)

	var exit_btn := Button.new()
	exit_btn.text = "MAIN MENU"
	UIStyle.style_button(exit_btn, Color(0.88, 0.36, 0.46), Color.WHITE, 14)
	exit_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		exit_training_requested.emit()
	)
	act_hb.add_child(exit_btn)


func _build_track_complete_modal() -> void:
	_complete_overlay = ColorRect.new()
	_complete_overlay.name = "TrainingCompleteModal"
	_complete_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_complete_overlay.color = Color(0.04, 0.09, 0.17, 0.78)
	_complete_overlay.visible = false
	add_child(_complete_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_complete_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(520, 0)
	card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.98, 0.99, 1.0, 0.98), Color(1.0, 0.84, 0.24), 24, 5))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_complete_title_lbl = UIStyle.make_heading("TRACK COMPLETE!", 32, Color(0.14, 0.74, 0.52))
	_complete_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_complete_title_lbl)

	_complete_sub_lbl = Label.new()
	_complete_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_complete_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_complete_sub_lbl.add_theme_font_size_override("font_size", 15)
	_complete_sub_lbl.add_theme_color_override("font_color", Color(0.24, 0.34, 0.48))
	vb.add_child(_complete_sub_lbl)

	var track_row := HBoxContainer.new()
	track_row.add_theme_constant_override("separation", 8)
	vb.add_child(track_row)
	for t in TrainingCatalogScript.get_tracks():
		var tid := str(t["id"])
		var tbtn := Button.new()
		tbtn.text = str(t["short"])
		tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIStyle.style_button(tbtn, t["color"], Color.WHITE, 13)
		tbtn.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop")
			switch_track_requested.emit(tid)
		)
		track_row.add_child(tbtn)

	var menu_btn := Button.new()
	menu_btn.text = "RETURN TO MAIN MENU"
	UIStyle.style_button(menu_btn, Color(0.16, 0.68, 1.0), Color.WHITE, 16)
	menu_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		exit_training_requested.emit()
	)
	vb.add_child(menu_btn)


# ==============================================================================
# BUILT-IN ANIMATED TACTICAL RINK DEMO VIDEO PLAYER
# ==============================================================================

class SkillDemoCanvas extends Control:
	var demo_type: String = "skate_look"
	var accent: Color = Color(0.22, 0.84, 1.0)
	var elapsed: float = 0.0
	var duration: float = 4.4
	var paused: bool = false

	func set_demo(dtype: String, col: Color) -> void:
		demo_type = dtype
		accent = col
		elapsed = 0.0
		paused = false
		duration = 5.4 if dtype == "ref_two_ref" else (4.8 if dtype in ["ref_manual_wheel", "ref_stoppage", "onetimer"] else 4.2)
		queue_redraw()

	func get_progress() -> float:
		return clampf(elapsed / maxf(0.1, duration), 0.0, 1.0)

	func step_demo(delta: float) -> void:
		if paused or not visible:
			return
		elapsed = fmod(elapsed + delta, maxf(0.5, duration))
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 20.0 or h < 20.0:
			return
		var t := get_progress()
		var font := ThemeDB.fallback_font

		# Ice rink backdrop
		draw_rect(Rect2(0, 0, w, h), Color(0.86, 0.94, 0.99))
		draw_rect(Rect2(6, 6, w - 12, h - 12), Color(0.16, 0.34, 0.56), false, 3.0)
		# Center red line + blue lines + faceoff circle
		draw_line(Vector2(w * 0.5, 6), Vector2(w * 0.5, h - 6), Color(0.86, 0.24, 0.30, 0.55), 3.0)
		draw_line(Vector2(w * 0.28, 6), Vector2(w * 0.28, h - 6), Color(0.20, 0.48, 0.88, 0.45), 2.5)
		draw_line(Vector2(w * 0.72, 6), Vector2(w * 0.72, h - 6), Color(0.20, 0.48, 0.88, 0.45), 2.5)
		draw_arc(Vector2(w * 0.5, h * 0.5), 26.0, 0.0, TAU, 28, Color(0.20, 0.50, 0.90, 0.42), 2.0, true)
		# Right goal crease & net
		draw_arc(Vector2(w - 28, h * 0.5), 22.0, PI * 0.5, PI * 1.5, 20, Color(0.22, 0.68, 1.0, 0.55), 2.2, true)
		draw_rect(Rect2(w - 26, h * 0.5 - 16, 14, 32), Color(0.92, 0.24, 0.30), false, 2.5)

		match demo_type:
			"ref_two_ref":
				_draw_demo_two_ref(w, h, t, font)
			"ref_manual_wheel":
				_draw_demo_manual_wheel(w, h, t, font)
			"ref_vantage", "ref_sightline":
				_draw_demo_ref_sight(w, h, t, font)
			"ref_faceoff", "faceoff_rps":
				_draw_demo_faceoff(w, h, t, font)
			"ref_stoppage":
				_draw_demo_ref_stoppage(w, h, t, font)
			"goalie_angle", "goalie_dive", "goalie_cover", "goalie_stamina", "goalie_save":
				_draw_demo_goalie(w, h, t, font)
			"charged_shot", "elevate_shot", "onetimer":
				_draw_demo_shooting(w, h, t, font)
			"hockey_stop", "turbo_dial":
				_draw_demo_skating_fx(w, h, t, font)
			_:
				_draw_demo_skater_play(w, h, t, font)

	func _draw_badge(pos: Vector2, text: String, col: Color, font: Font) -> void:
		var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		var rect := Rect2(pos.x - sz.x * 0.5 - 7, pos.y - 10, sz.x + 14, 20)
		draw_rect(rect, Color(0.06, 0.11, 0.20, 0.88))
		draw_rect(rect, col, false, 1.8)
		draw_string(font, Vector2(pos.x - sz.x * 0.5, pos.y + 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)

	func _draw_actor(pos: Vector2, col: Color, label: String, font: Font, radius: float = 11.0) -> void:
		draw_circle(pos, radius, col)
		draw_arc(pos, radius, 0.0, TAU, 20, Color(0.08, 0.12, 0.20), 2.0, true)
		var sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, 9)
		draw_string(font, pos + Vector2(-sz.x * 0.5, 3.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color.WHITE)

	func _draw_demo_two_ref(w: float, h: float, t: float, font: Font) -> void:
		# Highlight Top Zone (+X Lead Ref) vs Bottom Zone (-X Back Ref)
		draw_rect(Rect2(10, 10, w - 20, h * 0.44), Color(1.0, 0.82, 0.18, 0.12))
		draw_rect(Rect2(10, h * 0.52, w - 20, h * 0.42), Color(0.24, 0.86, 1.0, 0.12))
		var px := lerpf(w * 0.25, w * 0.78, 0.5 - 0.5 * cos(t * TAU))
		var py := h * 0.5 + sin(t * TAU * 1.5) * 24.0
		var r1 := Vector2(clampf(px + 10.0, w * 0.20, w * 0.82), 34.0)
		var r2 := Vector2(clampf(px * 0.55 + w * 0.12, w * 0.16, w * 0.65), h - 34.0)
		# Shared Unit Link Line
		var r2_calling := t > 0.35 and t < 0.70
		draw_dashed_line(r1, r2, Color(1.0, 0.78, 0.24, 0.75) if not r2_calling else Color(1.0, 0.42, 0.28, 0.90), 2.2, 6.0)
		draw_circle(Vector2(px, py), 5.0, Color(0.10, 0.14, 0.22))
		_draw_actor(r1, Color(0.18, 0.22, 0.30), "R1", font, 12.0)
		_draw_actor(r2, Color(0.18, 0.22, 0.30), "R2", font, 12.0)
		if r2_calling:
			draw_arc(r2, 20.0 + sin(t * 25.0) * 3.0, 0.0, TAU, 24, Color(1.0, 0.82, 0.22), 3.0, true)
			_draw_badge(Vector2(w * 0.5, h * 0.5), "REF 2 CALLING — REF 1 STANDS BY (NO INTERFERENCE!)", Color(1.0, 0.84, 0.28), font)
		else:
			_draw_badge(Vector2(w * 0.5, 18.0), "LEAD REF 1 (+X DEEP)  •  HALVED 0.5x REGEN", Color(1.0, 0.86, 0.28), font)
			_draw_badge(Vector2(w * 0.5, h - 16.0), "BACK REF 2 (-X TRAIL)  •  SHARED UNIT CREDIBILITY", Color(0.32, 0.92, 1.0), font)

	func _draw_demo_manual_wheel(w: float, h: float, t: float, font: Font) -> void:
		var c := Vector2(w * 0.5, h * 0.52)
		if t < 0.48:
			var u := t / 0.48
			var r_close := lerpf(56.0, 18.0, u)
			draw_arc(c, r_close, -PI * 0.5, -PI * 0.5 + TAU * u, 32, Color(1.0, 0.86, 0.24), 4.0, true)
			draw_circle(c, 5.0, Color(0.24, 0.94, 1.0))
			_draw_badge(Vector2(w * 0.5, 22.0), "HOLD [F] 1.0s — WHISTLE RISES & WHEEL CLOSES!", Color(1.0, 0.86, 0.24), font)
		else:
			var sk_a := Vector2(w * 0.34, h * 0.56)
			var sk_b := Vector2(w * 0.68, h * 0.52)
			_draw_actor(sk_a, Color(0.18, 0.72, 1.0), "A", font, 12.0)
			_draw_actor(sk_b, Color(1.0, 0.42, 0.56), "B", font, 12.0)
			var pick_b := t > 0.72
			var tgt := sk_b if pick_b else sk_a
			draw_arc(tgt, 20.0, 0.0, TAU, 24, Color(0.28, 0.96, 0.72) if pick_b else Color(1.0, 0.56, 0.28), 3.0, true)
			_draw_badge(Vector2(w * 0.5, 22.0), "FIND OFFENDER B -> [LMB / RMB] PENALTY WHEEL!" if pick_b else "DEAD PLAY — AVOID WRONG PLAYER A!", Color(0.30, 0.96, 0.72) if pick_b else Color(1.0, 0.76, 0.28), font)

	func _draw_demo_ref_sight(w: float, h: float, t: float, font: Font) -> void:
		var ref_p := Vector2(w * 0.24, h * 0.24)
		var play_p := Vector2(w * 0.62, h * 0.56)
		var cone := PackedVector2Array([ref_p, play_p + Vector2(-24, 34), play_p + Vector2(34, -24)])
		draw_colored_polygon(cone, Color(1.0, 0.88, 0.28, 0.22))
		_draw_actor(ref_p, Color(0.18, 0.22, 0.30), "REF", font, 12.0)
		_draw_actor(play_p + Vector2(-12, 0), Color(0.18, 0.72, 1.0), "B", font, 10.0)
		_draw_actor(play_p + Vector2(12, 6), Color(1.0, 0.42, 0.56), "P", font, 10.0)
		if t > 0.50:
			draw_arc(play_p, 24.0, t * 8.0, t * 8.0 + PI * 1.4, 24, Color(1.0, 0.86, 0.22), 3.2, true)
			_draw_badge(Vector2(w * 0.5, h - 20.0), "STEADY SIGHTLINE! [LMB] PENALTY  •  [Q/R] LIVE WARN" if demo_type == "ref_sightline" else "9m-27m CLEAR VANTAGE -> FASTEST AUTHORITY!", Color(0.28, 0.96, 0.72), font)
		else:
			_draw_badge(Vector2(w * 0.5, h - 20.0), "KEEP PLAY CLEARLY IN FRONT — NO CAMERA SHAKING!", Color(1.0, 0.86, 0.28), font)

	func _draw_demo_faceoff(w: float, h: float, t: float, font: Font) -> void:
		var dot := Vector2(w * 0.5, h * 0.54)
		_draw_actor(dot + Vector2(-22, 0), Color(0.18, 0.72, 1.0), "C", font, 11.0)
		_draw_actor(dot + Vector2(22, 0), Color(1.0, 0.42, 0.56), "C", font, 11.0)
		_draw_actor(dot + Vector2(0, -28), Color(0.18, 0.22, 0.30), "REF", font, 11.0)
		var drop_y := dot.y - 16.0 if t < 0.55 else lerpf(dot.y - 16.0, dot.y, minf((t - 0.55) / 0.20, 1.0))
		var puck_x := dot.x if t < 0.75 else lerpf(dot.x, dot.x - 62.0, (t - 0.75) / 0.25)
		draw_circle(Vector2(puck_x, drop_y), 5.0, Color(0.10, 0.14, 0.22))
		var msg := "WATCH THE REF'S HAND — [RMB] FAKEOUT!" if t < 0.55 else ("PUCK DROPPED! [S/W/SHIFT] RPS COUNTER!" if demo_type == "faceoff_rps" else "DROP WITH [LMB / SPACE] (+12% AUTH)!")
		_draw_badge(Vector2(w * 0.5, 22.0), msg, Color(0.30, 0.96, 0.72) if t >= 0.55 else Color(1.0, 0.86, 0.28), font)

	func _draw_demo_ref_stoppage(w: float, h: float, t: float, font: Font) -> void:
		var p_pos := Vector2(w * 0.28, h * 0.68)
		var dot_pos := Vector2(w * 0.68, h * 0.38)
		draw_arc(dot_pos, 18.0, 0.0, TAU, 24, Color(0.28, 0.96, 0.72), 2.5, true)
		var r_pos := Vector2(w * 0.24, h * 0.28).lerp(p_pos, clampf(t / 0.45, 0.0, 1.0)) if t < 0.45 else p_pos.lerp(dot_pos, clampf((t - 0.45) / 0.45, 0.0, 1.0))
		_draw_actor(r_pos, Color(0.18, 0.22, 0.30), "REF", font, 11.0)
		draw_circle(p_pos if t < 0.45 else r_pos + Vector2(10, 0), 5.0, Color(0.10, 0.14, 0.22))
		var msg := "1. TAP [F / LMB] WHISTLE & RETRIEVE PUCK" if t < 0.45 else "2. CARRY TO CORRECT DOT -> [LMB / SPACE] (+18%)"
		_draw_badge(Vector2(w * 0.5, 20.0), msg, Color(0.32, 0.96, 0.72), font)

	func _draw_demo_goalie(w: float, h: float, t: float, font: Font) -> void:
		var gx := w - 42.0
		var gy := h * 0.5 + sin(t * TAU) * 26.0
		if demo_type == "goalie_dive":
			gy = lerpf(h * 0.32, h * 0.70, clampf(t * 1.4, 0.0, 1.0))
		_draw_actor(Vector2(gx, gy), Color(0.24, 0.58, 1.0), "G", font, 13.0)
		var sx := w * 0.36
		var sy := h * 0.5 + sin(t * TAU) * 32.0
		_draw_actor(Vector2(sx, sy), Color(1.0, 0.42, 0.56), "S", font, 11.0)
		var px := lerpf(sx + 12, gx - 12, fmod(t * 2.0, 1.0))
		draw_circle(Vector2(px, lerpf(sy, gy, fmod(t * 2.0, 1.0))), 5.0, Color(0.10, 0.14, 0.22))
		var lbl := "HOLD DIRECTION + [SHIFT] TO DIVE ACROSS CREASE!" if demo_type == "goalie_dive" else ("PRESS [F / Q] NEAR PUCK TO COVER & FREEZE!" if demo_type == "goalie_cover" else ("STAY ABOVE 25% STAMINA TO AVOID SWEATING!" if demo_type == "goalie_stamina" else "STAY SQUARE IN CREASE -> [LMB] CLEAR REBOUNDS!"))
		_draw_badge(Vector2(w * 0.5, 20.0), lbl, Color(0.32, 0.92, 1.0), font)

	func _draw_demo_shooting(w: float, h: float, t: float, font: Font) -> void:
		var sk := Vector2(w * 0.34, h * 0.58)
		_draw_actor(sk, Color(0.18, 0.72, 1.0), "YOU", font, 12.0)
		if demo_type == "onetimer":
			var mate := Vector2(w * 0.34, h * 0.24)
			_draw_actor(mate, Color(0.28, 0.88, 0.96), "M", font, 10.0)
			if t < 0.45:
				var pp := mate.lerp(sk, t / 0.45)
				draw_circle(pp, 5.0, Color(0.10, 0.14, 0.22))
			else:
				var sp := sk.lerp(Vector2(w - 22, h * 0.48), clampf((t - 0.45) / 0.45, 0.0, 1.0))
				draw_line(sk, sp, Color(1.0, 0.84, 0.20, 0.75), 3.0)
				draw_circle(sp, 5.5, Color(1.0, 0.84, 0.20))
			_draw_badge(Vector2(w * 0.5, 20.0), "CALL [R] -> HOLD [LMB] EARLY -> GOLDEN ONE-TIMER!", Color(1.0, 0.86, 0.24), font)
		else:
			if t < 0.55:
				var ch := t / 0.55
				draw_rect(Rect2(sk.x + 22, sk.y - 38, 10, 48), Color(0.12, 0.18, 0.28))
				draw_rect(Rect2(sk.x + 22, sk.y + 10 - 48 * ch, 10, 48 * ch), Color(1.0, 0.86, 0.22))
				draw_circle(sk + Vector2(14, 0), 5.0, Color(0.10, 0.14, 0.22))
			else:
				var sp := (sk + Vector2(14, 0)).lerp(Vector2(w - 20, h * (0.34 if demo_type == "elevate_shot" else 0.50)), clampf((t - 0.55) / 0.38, 0.0, 1.0))
				draw_line(sk + Vector2(14, 0), sp, Color(1.0, 0.80, 0.24, 0.75), 3.0)
				draw_circle(sp, 5.5, Color(0.10, 0.14, 0.22))
			var msg := "HOLD [SPACE/E] AIM HIGH + [LMB] TOP-SHELF!" if demo_type == "elevate_shot" else "HOLD [LMB] -> RELEASE IN GOLD BAND! ([RMB] CANCEL)"
			_draw_badge(Vector2(w * 0.5, 20.0), msg, Color(1.0, 0.86, 0.24), font)

	func _draw_demo_skating_fx(w: float, h: float, t: float, font: Font) -> void:
		var x := lerpf(w * 0.18, w * 0.76, sin(t * PI))
		var p := Vector2(x, h * 0.54)
		_draw_actor(p, Color(0.18, 0.72, 1.0), "YOU", font, 12.0)
		if demo_type == "hockey_stop" and absf(t - 0.5) < 0.18:
			for i in range(6):
				draw_circle(p + Vector2(14 + i * 3, -10 + i * 4), 3.0, Color.WHITE)
			_draw_badge(Vector2(w * 0.5, 22.0), "SNAP OPPOSITE DIRECTION -> HOCKEY STOP SNOW SPRAY!", Color(0.32, 0.96, 1.0), font)
		else:
			var msg := "HOLD [SHIFT] ABOVE 25% — GREEN READY / YELLOW RECHARGE" if demo_type == "turbo_dial" else "CARVE & REVERSE TO DIG EDGES INTO THE ICE"
			_draw_badge(Vector2(w * 0.5, 22.0), msg, Color(0.32, 0.96, 0.72), font)

	func _draw_demo_skater_play(w: float, h: float, t: float, font: Font) -> void:
		var p := Vector2(lerpf(w * 0.22, w * 0.72, t), h * 0.54 + sin(t * TAU * 2.0) * (18.0 if demo_type == "dangle" else 6.0))
		_draw_actor(p, Color(0.18, 0.72, 1.0), "YOU", font, 12.0)
		draw_circle(p + Vector2(16, sin(t * TAU * 3.0) * 8.0), 5.0, Color(0.10, 0.14, 0.22))
		var msg := "HOLD [RMB] + MOVE MOUSE FOR FREE-STICK DANGLE!" if demo_type == "dangle" else ("TAP [F] OR QUICK [LMB] TO POKE PUCK CLEANLY!" if demo_type == "poke_check" else ("SKATE + [SHIFT] FOR BODY CHECK LUNGE!" if demo_type == "body_check" else "FOLLOW THE RING & USE [WASD] + MOUSE LOOK!"))
		_draw_badge(Vector2(w * 0.5, 22.0), msg, Color(0.32, 0.94, 1.0), font)
