extends VBoxContainer
class_name CustomizationStudio

signal appearance_changed(appearance: Dictionary)
signal close_requested()

const AvatarPreviewStageScript := preload("res://scripts/ui/AvatarPreviewStage.gd")

var preview_stage: PanelContainer
var _active_tab: String = "identity" # "identity", "gear", "goalie", "referee"
var _tab_btns: Dictionary = {}
var _tab_pages: Dictionary = {}

var _name_input: LineEdit
var _career_lbl: Label
var _num_lbl: Label
var _value_labels: Dictionary = {}
var _swatch_buttons: Dictionary = {}
var _done_btn: Button


func _ready() -> void:
	name = "CustomizationStudio"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	_build_ui()
	refresh_all()


func open_for_context(initial_role: String = "skater", initial_team: int = GameConfig.TEAM_BLUE) -> void:
	var clean_role := initial_role if (initial_role in ["skater", "goalie", "referee"]) else "skater"
	if preview_stage != null:
		preview_stage.set_preview_team(initial_team, false)
		preview_stage.set_preview_role(clean_role, false)
		preview_stage.set_camera_angles(0.22, 0.14, 3.25)
	if clean_role == "goalie":
		_select_tab("goalie")
	elif clean_role == "referee":
		_select_tab("referee")
	else:
		_select_tab("identity")
	refresh_all()


func focus_default() -> void:
	if _name_input != null and _name_input.is_visible_in_tree():
		_name_input.call_deferred("grab_focus")
	elif _done_btn != null:
		_done_btn.call_deferred("grab_focus")


func _build_ui() -> void:
	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 10)
	add_child(hdr_hb)

	var hdr := UIStyle.make_heading("CUSTOMIZE YOUR SKATER, GOALIE & REF", 22, Color(0.12, 0.56, 0.86))
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_hb.add_child(hdr)

	_career_lbl = Label.new()
	_career_lbl.name = "StudioCareerLabel"
	_career_lbl.add_theme_font_size_override("font_size", 12)
	_career_lbl.add_theme_color_override("font_color", Color(0.28, 0.42, 0.58))
	hdr_hb.add_child(_career_lbl)

	# Split Pane: Left 3D Turntable Stage | Right Tabbed Customization Controls
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	add_child(split)

	preview_stage = AvatarPreviewStageScript.new()
	preview_stage.size_flags_stretch_ratio = 1.05
	preview_stage.preview_role_changed.connect(_on_stage_role_changed)
	split.add_child(preview_stage)

	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_stretch_ratio = 1.0
	right_vb.custom_minimum_size = Vector2(410, 0)
	right_vb.add_theme_constant_override("separation", 8)
	split.add_child(right_vb)

	# Category Tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	right_vb.add_child(tab_row)

	_tab_btns.clear()
	for t_info in [
		{"id": "identity", "label": "IDENTITY"},
		{"id": "gear", "label": "SKATER GEAR"},
		{"id": "goalie", "label": "GOALIE"},
		{"id": "referee", "label": "REFEREE"},
	]:
		var tid := str(t_info["id"])
		var tb := Button.new()
		tb.name = "CustomizeTab_%s" % tid
		tb.text = str(t_info["label"])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tid_cap := tid
		tb.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop")
			_select_tab(tid_cap)
		)
		tab_row.add_child(tb)
		_tab_btns[tid] = tb

	# Scrollable options container
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	right_vb.add_child(scroll)

	var pages_holder := VBoxContainer.new()
	pages_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pages_holder)

	_tab_pages.clear()
	_build_identity_page(pages_holder)
	_build_gear_page(pages_holder)
	_build_goalie_page(pages_holder)
	_build_referee_page(pages_holder)

	# Footer Actions: Randomize, Reset, Done
	var foot_hb := HBoxContainer.new()
	foot_hb.add_theme_constant_override("separation", 8)
	right_vb.add_child(foot_hb)

	var rand_btn := Button.new()
	rand_btn.name = "RandomizeLookButton"
	rand_btn.text = "RANDOMIZE"
	rand_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(rand_btn, Color(0.62, 0.44, 0.96), Color.WHITE, 13)
	rand_btn.pressed.connect(_on_randomize_pressed)
	foot_hb.add_child(rand_btn)

	var reset_btn := Button.new()
	reset_btn.name = "ResetLookButton"
	reset_btn.text = "RESET"
	UIStyle.style_button(reset_btn, Color(0.76, 0.82, 0.90), Color(0.18, 0.28, 0.42), 13)
	reset_btn.pressed.connect(_on_reset_pressed)
	foot_hb.add_child(reset_btn)

	_done_btn = Button.new()
	_done_btn.name = "CustomizeBackButton"
	_done_btn.text = "DONE"
	_done_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(_done_btn, Color(0.16, 0.78, 0.56), Color.WHITE, 14)
	_done_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop", -3.0, 0.95)
		close_requested.emit()
	)
	foot_hb.add_child(_done_btn)

	_select_tab("identity")


func _make_page(parent: Control, id: String) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.name = "Page_%s" % id
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	vb.visible = false
	parent.add_child(vb)
	_tab_pages[id] = vb
	return vb


func _build_identity_page(parent: Control) -> void:
	var page := _make_page(parent, "identity")

	var name_row := HBoxContainer.new()
	name_row.name = "SkaterNameRow"
	name_row.add_theme_constant_override("separation", 8)
	page.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = "Skater Name:"
	name_lbl.custom_minimum_size = Vector2(115, 0)
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", Color(0.16, 0.26, 0.40))
	name_row.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.name = "SkaterNameInput"
	_name_input.text = GameConfig.player_name
	_name_input.max_length = 18
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_input(_name_input)
	_name_input.text_changed.connect(func(t: String) -> void:
		GameConfig.player_name = t.strip_edges() if not t.strip_edges().is_empty() else "Skater"
		_commit_change()
	)
	name_row.add_child(_name_input)

	# Jersey Number (- / #19 / +)
	var num_row := HBoxContainer.new()
	num_row.add_theme_constant_override("separation", 6)
	page.add_child(num_row)

	var num_title := Label.new()
	num_title.text = "Jersey Number:"
	num_title.custom_minimum_size = Vector2(115, 0)
	num_title.add_theme_font_size_override("font_size", 14)
	num_title.add_theme_color_override("font_color", Color(0.16, 0.26, 0.40))
	num_row.add_child(num_title)

	var num_minus := Button.new()
	num_minus.name = "JerseyNumMinus"
	num_minus.text = " ◀ "
	UIStyle.style_button(num_minus, Color(0.76, 0.82, 0.90), Color(0.16, 0.24, 0.36), 14)
	num_minus.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.jersey_number = 99 if GameConfig.jersey_number <= 1 else (GameConfig.jersey_number - 1)
		_commit_change()
	)
	num_row.add_child(num_minus)

	_num_lbl = Label.new()
	_num_lbl.name = "JerseyNumLabel"
	_num_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_num_lbl.add_theme_font_size_override("font_size", 17)
	_num_lbl.add_theme_color_override("font_color", Color(0.12, 0.24, 0.42))
	num_row.add_child(_num_lbl)

	var num_plus := Button.new()
	num_plus.name = "JerseyNumPlus"
	num_plus.text = " ▶ "
	UIStyle.style_button(num_plus, Color(0.76, 0.82, 0.90), Color(0.16, 0.24, 0.36), 14)
	num_plus.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		GameConfig.jersey_number = 1 if GameConfig.jersey_number >= 99 else (GameConfig.jersey_number + 1)
		_commit_change()
	)
	num_row.add_child(num_plus)

	_add_cycle_row(page, "eye_style", "Eye Style", func(dir: int) -> void:
		GameConfig.eye_style = posmod(GameConfig.eye_style + dir, GameConfig.EYE_STYLES.size())
		_commit_change()
	)
	_add_cycle_row(page, "body_build", "Body Build", func(dir: int) -> void:
		GameConfig.body_build = posmod(GameConfig.body_build + dir, GameConfig.BODY_BUILD_STYLES.size())
		_commit_change()
	)
	_add_cycle_row(page, "skate_accent", "Skate Blades", func(dir: int) -> void:
		GameConfig.skate_accent_index = posmod(GameConfig.skate_accent_index + dir, GameConfig.SKATE_ACCENT_COLORS.size())
		_commit_change()
	)
	_add_cycle_row(page, "handedness", "Shot Hand", func(_dir: int) -> void:
		GameConfig.left_handed = not GameConfig.left_handed
		_commit_change()
	)


func _build_gear_page(parent: Control) -> void:
	var page := _make_page(parent, "gear")
	_add_cycle_row(page, "helmet_color", "Helmet Color", func(dir: int) -> void:
		GameConfig.helmet_color_index = posmod(GameConfig.helmet_color_index + dir, GameConfig.AVATAR_ACCESSORY_PALETTE.size())
		_commit_change()
	, "HelmetColorButton")
	_add_cycle_row(page, "accessory", "Headgear", func(dir: int) -> void:
		GameConfig.accessory_style = posmod(GameConfig.accessory_style + dir, GameConfig.ACCESSORY_STYLES.size())
		_commit_change()
	, "AccessoryStyleButton")
	_add_cycle_row(page, "stick_tape", "Stick Tape", func(dir: int) -> void:
		GameConfig.stick_tape_index = posmod(GameConfig.stick_tape_index + dir, GameConfig.STICK_TAPE_COLORS.size())
		_commit_change()
	, "StickTapeButton")
	_add_cycle_row(page, "stick_shaft", "Stick Shaft", func(dir: int) -> void:
		GameConfig.stick_shaft_style = posmod(GameConfig.stick_shaft_style + dir, GameConfig.STICK_SHAFT_STYLES.size())
		_commit_change()
	)
	_add_cycle_row(page, "glove_style", "Gloves", func(dir: int) -> void:
		GameConfig.glove_style = posmod(GameConfig.glove_style + dir, GameConfig.GLOVE_STYLES.size())
		_commit_change()
	)


func _build_goalie_page(parent: Control) -> void:
	var page := _make_page(parent, "goalie")
	var note := Label.new()
	note.text = "Goalie gear is shown whenever you guard the crease!"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", Color(0.28, 0.42, 0.58))
	page.add_child(note)

	_add_cycle_row(page, "goalie_mask", "Goalie Mask", func(dir: int) -> void:
		GameConfig.goalie_mask_style = posmod(GameConfig.goalie_mask_style + dir, GameConfig.GOALIE_MASK_STYLES.size())
		_commit_change()
	)
	_add_cycle_row(page, "goalie_pads", "Leg Pads", func(dir: int) -> void:
		GameConfig.goalie_pad_style = posmod(GameConfig.goalie_pad_style + dir, GameConfig.GOALIE_PAD_STYLES.size())
		_commit_change()
	)
	_add_cycle_row(page, "goalie_tape", "Stick Tape", func(dir: int) -> void:
		GameConfig.stick_tape_index = posmod(GameConfig.stick_tape_index + dir, GameConfig.STICK_TAPE_COLORS.size())
		_commit_change()
	)
	_add_cycle_row(page, "goalie_gloves", "Goalie Gloves", func(dir: int) -> void:
		GameConfig.glove_style = posmod(GameConfig.glove_style + dir, GameConfig.GLOVE_STYLES.size())
		_commit_change()
	)
	_add_cycle_row(page, "goalie_hand", "Catch / Stick", func(_dir: int) -> void:
		GameConfig.left_handed = not GameConfig.left_handed
		_commit_change()
	)


func _build_referee_page(parent: Control) -> void:
	var page := _make_page(parent, "referee")
	var note := Label.new()
	note.text = "Customize your official stripes, headgear, armbands & whistle!"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", Color(0.28, 0.42, 0.58))
	page.add_child(note)

	_add_cycle_row(page, "ref_helmet", "Ref Headgear", func(dir: int) -> void:
		GameConfig.ref_helmet_style = posmod(GameConfig.ref_helmet_style + dir, GameConfig.REF_HELMET_STYLES.size())
		_commit_change()
	)
	_add_cycle_row(page, "ref_armband", "Armbands", func(dir: int) -> void:
		GameConfig.ref_armband_index = posmod(GameConfig.ref_armband_index + dir, GameConfig.REF_ARMBAND_COLORS.size())
		_commit_change()
	)
	_add_cycle_row(page, "ref_whistle", "Whistle", func(dir: int) -> void:
		GameConfig.ref_whistle_style = posmod(GameConfig.ref_whistle_style + dir, GameConfig.REF_WHISTLE_STYLES.size())
		_commit_change()
	)
	_add_cycle_row(page, "ref_eyes", "Expression", func(dir: int) -> void:
		GameConfig.eye_style = posmod(GameConfig.eye_style + dir, GameConfig.EYE_STYLES.size())
		_commit_change()
	)
	_add_cycle_row(page, "ref_skates", "Skate Blades", func(dir: int) -> void:
		GameConfig.skate_accent_index = posmod(GameConfig.skate_accent_index + dir, GameConfig.SKATE_ACCENT_COLORS.size())
		_commit_change()
	)


func _add_cycle_row(parent: Control, key: String, label_text: String, on_step: Callable, center_btn_name: String = "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text + ":"
	lbl.custom_minimum_size = Vector2(115, 0)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.16, 0.26, 0.40))
	row.add_child(lbl)

	var prev_btn := Button.new()
	prev_btn.text = " ◀ "
	UIStyle.style_button(prev_btn, Color(0.80, 0.86, 0.94), Color(0.16, 0.24, 0.36), 13)
	prev_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop", -2.0, 0.95)
		on_step.call(-1)
	)
	row.add_child(prev_btn)

	var val_btn := Button.new()
	if not center_btn_name.is_empty():
		val_btn.name = center_btn_name
	val_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_btn.clip_text = true
	val_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		on_step.call(1)
	)
	row.add_child(val_btn)

	var next_btn := Button.new()
	next_btn.text = " ▶ "
	UIStyle.style_button(next_btn, Color(0.80, 0.86, 0.94), Color(0.16, 0.24, 0.36), 13)
	next_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop", -2.0, 1.05)
		on_step.call(1)
	)
	row.add_child(next_btn)

	_swatch_buttons[key] = val_btn


func _select_tab(tab_id: String) -> void:
	_active_tab = tab_id
	for tid in _tab_pages.keys():
		(_tab_pages[tid] as Control).visible = (tid == tab_id)
	for tid in _tab_btns.keys():
		var b: Button = _tab_btns[tid]
		var on: bool = (str(tid) == tab_id)
		var col := Color(0.20, 0.24, 0.34) if tid == "referee" else (Color(0.14, 0.62, 0.86) if tid == "goalie" else Color(0.16, 0.72, 1.0))
		var txt := Color(1.0, 0.88, 0.30) if (tid == "referee" and on) else (Color.WHITE if on else Color(0.20, 0.30, 0.44))
		UIStyle.style_button(b, col if on else Color(0.86, 0.91, 0.97), txt, 12)

	# Auto-sync the 3D preview stage role when switching to role-specific tabs!
	if preview_stage != null:
		if tab_id == "goalie":
			preview_stage.call("set_preview_role", "goalie", false)
		elif tab_id == "referee":
			preview_stage.call("set_preview_role", "referee", false)
		elif tab_id == "gear" and str(preview_stage.get("preview_role")) == "referee":
			preview_stage.call("set_preview_role", "skater", false)


func _on_stage_role_changed(new_role: String) -> void:
	if new_role == "goalie" and _active_tab != "goalie" and _active_tab != "identity":
		_select_tab("goalie")
	elif new_role == "referee" and _active_tab != "referee" and _active_tab != "identity":
		_select_tab("referee")
	elif new_role == "skater" and (_active_tab == "goalie" or _active_tab == "referee"):
		_select_tab("gear")


func _commit_change() -> void:
	GameConfig.save_settings()
	refresh_all()
	appearance_changed.emit(GameConfig.get_local_appearance_dict())


func _on_randomize_pressed() -> void:
	SoundSynth.play_sfx("ui_pop", -1.0, 1.15)
	GameConfig.jersey_number = randi_range(1, 99)
	GameConfig.helmet_color_index = randi() % GameConfig.AVATAR_ACCESSORY_PALETTE.size()
	GameConfig.accessory_style = randi() % GameConfig.ACCESSORY_STYLES.size()
	GameConfig.eye_style = randi() % GameConfig.EYE_STYLES.size()
	GameConfig.body_build = randi() % GameConfig.BODY_BUILD_STYLES.size()
	GameConfig.stick_tape_index = randi() % GameConfig.STICK_TAPE_COLORS.size()
	GameConfig.stick_shaft_style = randi() % GameConfig.STICK_SHAFT_STYLES.size()
	GameConfig.glove_style = randi() % GameConfig.GLOVE_STYLES.size()
	GameConfig.skate_accent_index = randi() % GameConfig.SKATE_ACCENT_COLORS.size()
	GameConfig.goalie_pad_style = randi() % GameConfig.GOALIE_PAD_STYLES.size()
	GameConfig.goalie_mask_style = randi() % GameConfig.GOALIE_MASK_STYLES.size()
	GameConfig.ref_helmet_style = randi() % GameConfig.REF_HELMET_STYLES.size()
	GameConfig.ref_armband_index = randi() % GameConfig.REF_ARMBAND_COLORS.size()
	GameConfig.ref_whistle_style = randi() % GameConfig.REF_WHISTLE_STYLES.size()
	_commit_change()
	if preview_stage != null:
		preview_stage.trigger_pose_preview()


func _on_reset_pressed() -> void:
	SoundSynth.play_sfx("ui_pop", -3.0, 0.88)
	GameConfig.reset_customization_defaults()
	refresh_all()
	appearance_changed.emit(GameConfig.get_local_appearance_dict())


func refresh_all() -> void:
	if _name_input != null and _name_input.text != GameConfig.player_name and not _name_input.has_focus():
		_name_input.text = GameConfig.player_name
	if _career_lbl != null:
		var ps: Dictionary = GameConfig.profile_stats
		var gp := int(ps.get("matches_played", 0))
		if gp > 0:
			var ref_str := ("  •  Ref: %s" % str(ps["best_ref_grade"])) if not str(ps.get("best_ref_grade", "")).is_empty() else ""
			_career_lbl.text = "%d GP • %d W • %d G • %d A • %d SV%s" % [
				gp, int(ps.get("matches_won", 0)), int(ps.get("career_goals", 0)),
				int(ps.get("career_assists", 0)), int(ps.get("career_saves", 0)), ref_str
			]
		else:
			_career_lbl.text = "Auto-saves locally & syncs in lobbies"
	if _num_lbl != null:
		_num_lbl.text = "#%d" % GameConfig.jersey_number

	var team_for_col: int = int(preview_stage.get("preview_team")) if preview_stage != null else GameConfig.TEAM_BLUE

	_style_val_btn("eye_style", str(GameConfig.EYE_STYLES[GameConfig.eye_style % GameConfig.EYE_STYLES.size()]).to_upper(), Color(0.24, 0.66, 0.94))
	_style_val_btn("ref_eyes", str(GameConfig.EYE_STYLES[GameConfig.eye_style % GameConfig.EYE_STYLES.size()]).to_upper(), Color(0.24, 0.66, 0.94))
	_style_val_btn("body_build", str(GameConfig.BODY_BUILD_STYLES[GameConfig.body_build % GameConfig.BODY_BUILD_STYLES.size()]["name"]).to_upper(), Color(0.32, 0.56, 0.88))

	var sk_ent: Dictionary = GameConfig.SKATE_ACCENT_COLORS[GameConfig.skate_accent_index % GameConfig.SKATE_ACCENT_COLORS.size()]
	_style_val_btn("skate_accent", str(sk_ent["name"]).to_upper(), sk_ent["color"])
	_style_val_btn("ref_skates", str(sk_ent["name"]).to_upper(), sk_ent["color"])

	var hand_txt := "LEFT SHOT" if GameConfig.left_handed else "RIGHT SHOT"
	_style_val_btn("handedness", hand_txt, Color(0.54, 0.46, 0.92))
	_style_val_btn("goalie_hand", "FULL RIGHT (L)" if GameConfig.left_handed else "REGULAR (R)", Color(0.54, 0.46, 0.92))

	var hi := GameConfig.helmet_color_index % GameConfig.AVATAR_ACCESSORY_PALETTE.size()
	var hcol := GameConfig.resolve_helmet_color(hi, team_for_col)
	_style_val_btn("helmet_color", str(GameConfig.HELMET_COLOR_NAMES[hi % GameConfig.HELMET_COLOR_NAMES.size()]).to_upper(), hcol)

	var ai := GameConfig.accessory_style % GameConfig.ACCESSORY_STYLES.size()
	_style_val_btn("accessory", str(GameConfig.ACCESSORY_STYLES[ai]).to_upper(), Color(0.24, 0.68, 0.96))

	var ti := GameConfig.stick_tape_index % GameConfig.STICK_TAPE_COLORS.size()
	var tent: Dictionary = GameConfig.STICK_TAPE_COLORS[ti]
	_style_val_btn("stick_tape", str(tent["name"]).to_upper(), tent["color"])
	_style_val_btn("goalie_tape", str(tent["name"]).to_upper(), tent["color"])

	var shi := GameConfig.stick_shaft_style % GameConfig.STICK_SHAFT_STYLES.size()
	var shent: Dictionary = GameConfig.STICK_SHAFT_STYLES[shi]
	var shcol: Color = GameConfig.get_team_color(team_for_col) if (shent["color"] as Color).r < 0.0 else (shent["color"] as Color)
	_style_val_btn("stick_shaft", str(shent["name"]).to_upper(), shcol)

	var gli := GameConfig.glove_style % GameConfig.GLOVE_STYLES.size()
	var glent: Dictionary = GameConfig.GLOVE_STYLES[gli]
	var glcol: Color = GameConfig.get_team_color(team_for_col) if (glent["color"] as Color).r < 0.0 else (glent["color"] as Color)
	_style_val_btn("glove_style", str(glent["name"]).to_upper(), glcol)
	_style_val_btn("goalie_gloves", str(glent["name"]).to_upper(), glcol)

	var gmi := GameConfig.goalie_mask_style % GameConfig.GOALIE_MASK_STYLES.size()
	_style_val_btn("goalie_mask", str(GameConfig.GOALIE_MASK_STYLES[gmi]["name"]).to_upper(), GameConfig.resolve_goalie_mask_color(gmi, hi, team_for_col))

	var gpi := GameConfig.goalie_pad_style % GameConfig.GOALIE_PAD_STYLES.size()
	_style_val_btn("goalie_pads", str(GameConfig.GOALIE_PAD_STYLES[gpi]["name"]).to_upper(), GameConfig.resolve_goalie_pad_color(gpi, team_for_col))

	var rhi := GameConfig.ref_helmet_style % GameConfig.REF_HELMET_STYLES.size()
	_style_val_btn("ref_helmet", str(GameConfig.REF_HELMET_STYLES[rhi]).to_upper(), Color(0.20, 0.24, 0.34))

	var rai := GameConfig.ref_armband_index % GameConfig.REF_ARMBAND_COLORS.size()
	var raent: Dictionary = GameConfig.REF_ARMBAND_COLORS[rai]
	_style_val_btn("ref_armband", str(raent["name"]).to_upper(), raent["color"])

	var rwi := GameConfig.ref_whistle_style % GameConfig.REF_WHISTLE_STYLES.size()
	var rwent: Dictionary = GameConfig.REF_WHISTLE_STYLES[rwi]
	_style_val_btn("ref_whistle", str(rwent["name"]).to_upper(), rwent["color"])

	if preview_stage != null:
		preview_stage.rebuild_preview()


func _style_val_btn(key: String, text: String, bg: Color) -> void:
	if not _swatch_buttons.has(key):
		return
	var btn: Button = _swatch_buttons[key]
	btn.text = text
	var is_dark := bg.get_luminance() < 0.45
	UIStyle.style_button(btn, bg, Color.WHITE if is_dark else Color(0.12, 0.20, 0.32), 13)
