extends Control

signal quick_play_requested(bots_per_team: int, goalies: bool)
signal free_skate_requested()
signal solo_lobby_requested()

var _name_input: LineEdit
var _code_input: LineEdit
var _relay_input: LineEdit
var _status_label: Label
var _bg_cam: Camera3D
var _bg_angle: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_3d_backdrop()
	_build_ui()
	NetworkManager.connection_error.connect(_on_connection_error)


func _process(delta: float) -> void:
	if _bg_cam != null:
		_bg_angle += delta * 0.16
		_bg_cam.position = Vector3(sin(_bg_angle) * 26.0, 12.5, cos(_bg_angle) * 28.0)
		_bg_cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)


func set_status(msg: String, color: Color = Color(0.12, 0.45, 0.72)) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override("font_color", color)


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
	_bg_cam.look_at_from_position(Vector3(20.0, 12.5, 22.0), Vector3.ZERO, Vector3.UP)

	# Soft pastel vignette wash so UI pops clearly
	var wash := ColorRect.new()
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash.color = Color(0.84, 0.96, 1.0, 0.24)
	add_child(wash)


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var root_hbox := HBoxContainer.new()
	root_hbox.add_theme_constant_override("separation", 28)
	root_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(root_hbox)

	# LEFT COLUMN: Title + Play Modes
	var left_card := PanelContainer.new()
	left_card.custom_minimum_size = Vector2(460, 0)
	left_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left_card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1.0, 1.0, 1.0, 0.94), Color.WHITE, 28, 5))
	root_hbox.add_child(left_card)

	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 12)
	left_card.add_child(left_vb)

	var badge := Label.new()
	badge.text = "FIRST-PERSON PHYSICS HOCKEY"
	badge.add_theme_font_size_override("font_size", 13)
	badge.add_theme_color_override("font_color", Color(0.14, 0.56, 0.88))
	left_vb.add_child(badge)

	var title := UIStyle.make_heading("PUCK POP!", 52, Color(0.12, 0.62, 1.0))
	left_vb.add_child(title)

	var tagline := Label.new()
	tagline.text = "Easy to pick up, hard to master. Skate, dangle, snipe top-shelf, and bonk your friends!"
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD
	tagline.add_theme_font_size_override("font_size", 15)
	tagline.add_theme_color_override("font_color", Color(0.32, 0.42, 0.56))
	left_vb.add_child(tagline)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	left_vb.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = "Skater Name:"
	name_lbl.add_theme_font_size_override("font_size", 16)
	name_lbl.add_theme_color_override("font_color", Color(0.16, 0.25, 0.4))
	name_row.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.text = GameConfig.player_name
	_name_input.max_length = 18
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_input(_name_input)
	_name_input.text_changed.connect(func(t: String) -> void:
		GameConfig.player_name = t.strip_edges() if not t.strip_edges().is_empty() else "Skater"
	)
	name_row.add_child(_name_input)

	var quick_btn := Button.new()
	quick_btn.text = "QUICK MATCH (2v2 + GOALIES)"
	UIStyle.style_button(quick_btn, Color(0.16, 0.72, 1.0))
	quick_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		quick_play_requested.emit(1, true)
	)
	left_vb.add_child(quick_btn)

	var custom_solo_btn := Button.new()
	custom_solo_btn.text = "CUSTOM BOT MATCH LOBBY"
	UIStyle.style_button(custom_solo_btn, Color(0.22, 0.84, 0.64))
	custom_solo_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		solo_lobby_requested.emit()
	)
	left_vb.add_child(custom_solo_btn)

	var practice_btn := Button.new()
	practice_btn.text = "FREE SKATE PRACTICE"
	UIStyle.style_button(practice_btn, Color(1.0, 0.72, 0.22))
	practice_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		free_skate_requested.emit()
	)
	left_vb.add_child(practice_btn)

	# RIGHT COLUMN: Online Multiplayer + Controls Cheat Sheet
	var right_vb := VBoxContainer.new()
	right_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_vb.add_theme_constant_override("separation", 18)
	root_hbox.add_child(right_vb)

	var online_card := PanelContainer.new()
	online_card.custom_minimum_size = Vector2(440, 0)
	online_card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1.0, 1.0, 1.0, 0.94), Color.WHITE, 26, 5))
	right_vb.add_child(online_card)

	var online_vb := VBoxContainer.new()
	online_vb.add_theme_constant_override("separation", 11)
	online_card.add_child(online_vb)

	var online_hdr := UIStyle.make_heading("PLAY WITH FRIENDS", 26, Color(1.0, 0.38, 0.54))
	online_vb.add_child(online_hdr)

	var host_btn := Button.new()
	host_btn.text = "HOST ONLINE ROOM (GET CODE)"
	UIStyle.style_button(host_btn, Color(1.0, 0.42, 0.56))
	host_btn.pressed.connect(_on_host_pressed)
	online_vb.add_child(host_btn)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 10)
	online_vb.add_child(join_row)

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
	relay_lbl.text = "Relay Server (Cloud Run default or LAN ws://):"
	relay_lbl.add_theme_font_size_override("font_size", 13)
	relay_lbl.add_theme_color_override("font_color", Color(0.38, 0.48, 0.62))
	online_vb.add_child(relay_lbl)

	_relay_input = LineEdit.new()
	_relay_input.text = GameConfig.relay_url
	UIStyle.style_input(_relay_input)
	_relay_input.add_theme_font_size_override("font_size", 13)
	_relay_input.text_changed.connect(func(t: String) -> void:
		GameConfig.relay_url = t.strip_edges()
	)
	online_vb.add_child(_relay_input)

	_status_label = Label.new()
	_status_label.text = "Cloud relay ready — host a room to share a 4-letter code!"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", Color(0.12, 0.62, 0.48))
	online_vb.add_child(_status_label)

	# Controls Card
	var ctrl_card := PanelContainer.new()
	ctrl_card.custom_minimum_size = Vector2(440, 0)
	ctrl_card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.95, 0.99, 1.0, 0.94), Color(0.58, 0.88, 1.0), 22, 4))
	right_vb.add_child(ctrl_card)

	var ctrl_lbl := Label.new()
	ctrl_lbl.text = "HOW TO PLAY:\n" \
		+ "• WASD: Skate  |  C: Hockey Stop (+edge boost)\n" \
		+ "• Left Click (Hold/Release): Wrist / Slapshot (+One-Timer!)\n" \
		+ "• Right Click (Hold): Free-Stick Dangle Mode\n" \
		+ "• Q / E or Scroll: Blade Loft (Flat Laser ↔ Top Shelf)\n" \
		+ "• Shift: Dash / Bouncy Body Check  |  Space: Hop\n" \
		+ "• F: Poke Check  |  R: Call Bot Pass  |  V: 1st/3rd Cam"
	ctrl_lbl.add_theme_font_size_override("font_size", 14)
	ctrl_lbl.add_theme_color_override("font_color", Color(0.16, 0.28, 0.44))
	ctrl_card.add_child(ctrl_lbl)


func _on_host_pressed() -> void:
	SoundSynth.play_sfx("ui_pop")
	GameConfig.relay_url = _relay_input.text.strip_edges()
	GameConfig.match_settings["mode"] = "online"
	set_status("Connecting to relay & creating room...", Color(0.14, 0.56, 0.88))
	NetworkManager.host_online_room(GameConfig.player_name, GameConfig.match_settings)


func _on_join_pressed() -> void:
	SoundSynth.play_sfx("ui_pop")
	GameConfig.relay_url = _relay_input.text.strip_edges()
	var code := _code_input.text.strip_edges().to_upper()
	if code.is_empty():
		set_status("Type a 4-letter room code from your friend first!", Color(1.0, 0.36, 0.48))
		return
	set_status("Joining room %s..." % code, Color(0.14, 0.56, 0.88))
	NetworkManager.join_online_room(code, GameConfig.player_name)


func _on_connection_error(msg: String) -> void:
	set_status(msg, Color(0.95, 0.25, 0.38))
