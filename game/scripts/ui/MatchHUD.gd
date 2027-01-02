extends CanvasLayer

signal resume_requested()
signal rematch_requested()
signal lobby_requested()
signal menu_requested()
signal toggle_practice_goalie_requested()
signal toggle_practice_shooter_requested()
signal select_practice_drill_requested(drill_id: String)
signal reset_practice_rep_requested()
signal toggle_global_pause_requested()
signal switch_role_requested(team: int, is_goalie: bool)
signal host_assign_ref_requested(target_peer_id: int, assign_as_ref: bool)
signal host_toggle_midgame_join_requested()
signal host_toggle_open_ref_requested()

const SettingsPanelScript := preload("res://scripts/ui/SettingsPanel.gd")
const MatchHUDWidgetsScript := preload("res://scripts/ui/MatchHUDWidgets.gd")
const MatchHUDOverlaysScript := preload("res://scripts/ui/MatchHUDOverlays.gd")
const AimReticle := MatchHUDWidgetsScript.AimReticle
const TurboFireDial := MatchHUDWidgetsScript.TurboFireDial
const ScreenIndicators := MatchHUDWidgetsScript.ScreenIndicators
const PenaltyWheel := MatchHUDWidgetsScript.PenaltyWheel
const AuthorityDeltaOverlay := MatchHUDWidgetsScript.AuthorityDeltaOverlay
const PENALTY_WHEEL_OPTIONS := MatchHUDWidgetsScript.PENALTY_WHEEL_OPTIONS

var _overlays: RefCounted

var _blue_name_lbl: Label
var _coral_name_lbl: Label
var _blue_score_lbl: Label
var _coral_score_lbl: Label
var _clock_lbl: Label
var _room_pill: PanelContainer
var _room_lbl: Label
var _shot_meter_holder: Control
var _charge_bar: ProgressBar
var _charge_fill_sb: StyleBoxFlat
var _shot_phase_lbl: Label
var _shot_meter_fade: float = 0.0
var _prev_charge: float = 0.0
var _last_aim_high: int = -1
var _last_blue_hud: int = -1
var _last_coral_hud: int = -1
var _last_clock_hud: String = ""
var _last_room_hud: String = ""
var _last_speed_kmh: int = -1
var _last_speed_turbo: int = -1
var _last_shot_phase: int = -1
var _last_penalty_text: String = ""
var _last_ref_lbl: String = ""
var _last_ref_state_key: int = -1
var _last_ref_prompt: String = ""
var _last_ref_prompt_col: Color = Color(-1, -1, -1)
var _last_faceoff_hdr: String = ""
var _reticle: AimReticle
var _turbo_dial: TurboFireDial
var _indicators: ScreenIndicators
var _speed_box: Control
var _speed_lbl: Label
var _hud_root: Control
var _spec_bar: PanelContainer
var _spec_bar_sb: StyleBoxFlat
var _spec_mode_lbl: Label
var _spec_hint_lbl: Label
var _last_spec_title: String = ""
var _last_spec_hint: String = ""
var _is_spectator_hud: bool = false

var _kill_feed_box: VBoxContainer
var _kill_feed_entries: Array[Dictionary] = []
var _ref_auth_denied_timer: float = 0.0

var _pause_overlay: Control
var _resume_btn: Button
var _host_pause_btn: Button
var _pause_lobby_btn: Button
var _host_paused_badge: PanelContainer
var _live_session_card: PanelContainer
var _live_role_status_lbl: Label
var _live_join_blue_sk_btn: Button
var _live_join_blue_g_btn: Button
var _live_join_coral_sk_btn: Button
var _live_join_coral_g_btn: Button
var _live_join_ref_btn: Button
var _live_watch_btn: Button
var _live_voice_channel_btn: Button
var _live_host_box: VBoxContainer
var _live_host_midgame_btn: Button
var _live_host_open_ref_btn: Button
var _live_host_roster_list: VBoxContainer
var _penalty_pill: PanelContainer
var _penalty_lbl: Label
var _ref_meter_holder: Control
var _ref_meter_bar: ProgressBar
var _ref_meter_fill_sb: StyleBoxFlat
var _ref_meter_lbl: Label
var _ref_prompt_lbl: Label
var _ref_auth_delta_fx: AuthorityDeltaOverlay
var _faceoff_panel: PanelContainer
var _faceoff_header: Label
var _faceoff_cards: Array[PanelContainer] = []
var _faceoff_card_sbs: Array[StyleBoxFlat] = []
var _faceoff_key_lbls: Array[Label] = []
var _faceoff_status_lbls: Array[Label] = []
var _last_faceoff_move: int = -1
var _last_faceoff_ctrl: String = ""
var _practice_box: VBoxContainer
var _practice_drill_btns: Dictionary = {} # drill_id -> Button
var _practice_shooter_btn: Button
var _practice_reset_btn: Button
var _practice_drill_hud: String = "target_sniping"
var _is_free_skate_hud: bool = false
var _practice_goalie_hud: bool = false
var _practice_shooter_hud: bool = false
var _gameover_overlay: Control
var _gameover_title: Label
var _gameover_score: Label
var _gameover_stats_box: VBoxContainer
var _gameover_ref_card: PanelContainer
var _gameover_ref_lbl: Label
var _rematch_btn: Button
var _gameover_lobby_btn: Button
var _replay_pill: PanelContainer
var _replay_title_lbl: Label
var _replay_sub_lbl: Label
var _setup_pill: PanelContainer
var _setup_lbl: Label
var _last_setup_txt: String = ""
var _celly_bar: PanelContainer
var _celly_bar_sb: StyleBoxFlat
var _celly_hdr_lbl: Label
var _celly_opts_lbl: Label
var _last_celly_key: String = ""
var _practice_tip_pill: PanelContainer
var _practice_tip_lbl: Label

var _help_overlay: Control
var _help_body_lbl: Label
var _help_tab_btns: Dictionary = {}
var _help_active_role: String = "skater"
var _settings_overlay: Control
var _settings_panel: VBoxContainer
var _intro_overlay: Control
var _intro_card: PanelContainer
var _intro_card_sb: StyleBoxFlat
var _intro_kicker_lbl: Label
var _intro_title_lbl: Label
var _intro_roster_lbl: Label
var _intro_skip_lbl: Label

var _fade_curtain: ColorRect
var _fade_lbl: Label
var _penalty_wheel: PenaltyWheel
var _voice_hud_box: VBoxContainer
var _voice_mic_pill: PanelContainer
var _voice_mic_pill_sb: StyleBoxFlat
var _voice_mic_lbl: Label
var _voice_speakers_box: VBoxContainer
var _last_voice_mic_key: String = ""
var _last_voice_speakers_key: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_overlays = MatchHUDOverlaysScript.new(self)
	_build_hud()
	_build_voice_hud()
	_build_penalty_wheel()
	_build_intro_overlay()
	_build_pause_menu()
	_build_settings_overlay()
	_build_help_overlay()
	_build_game_over_overlay()
	_build_screen_fade_overlay()
	if not GameConfig.input_mode_changed.is_connected(_on_input_glyphs_changed):
		GameConfig.input_mode_changed.connect(_on_input_glyphs_changed)
	if not GameConfig.controller_type_changed.is_connected(_on_controller_type_changed):
		GameConfig.controller_type_changed.connect(_on_controller_type_changed)


func _exit_tree() -> void:
	if GameConfig.input_mode_changed.is_connected(_on_input_glyphs_changed):
		GameConfig.input_mode_changed.disconnect(_on_input_glyphs_changed)
	if GameConfig.controller_type_changed.is_connected(_on_controller_type_changed):
		GameConfig.controller_type_changed.disconnect(_on_controller_type_changed)


func _on_input_glyphs_changed(_is_ctrl: bool) -> void:
	_refresh_dynamic_glyph_labels()


func _on_controller_type_changed(_fam: String) -> void:
	_refresh_dynamic_glyph_labels()


func _refresh_dynamic_glyph_labels() -> void:
	if _help_overlay != null and _help_overlay.visible:
		_select_help_tab(_help_active_role)
	if _intro_skip_lbl != null and _intro_overlay != null and _intro_overlay.visible:
		_intro_skip_lbl.text = "[%s] SKIP INTRO" % GameConfig.get_glyph("skip")
	if _is_free_skate_hud and _practice_tip_pill != null and _practice_tip_pill.visible:
		set_free_skate_options(true, _practice_goalie_hud, _practice_shooter_hud, _practice_drill_hud)


func _process(delta: float) -> void:
	if _ref_auth_denied_timer > 0.0:
		_ref_auth_denied_timer = maxf(0.0, _ref_auth_denied_timer - delta)
		if _ref_meter_holder != null:
			if _ref_auth_denied_timer > 0.0:
				var f := clampf(_ref_auth_denied_timer / 0.35, 0.0, 1.0)
				_ref_meter_holder.modulate = Color(1.0, 1.0 - 0.55 * f, 1.0 - 0.62 * f, 1.0)
			else:
				_ref_meter_holder.modulate = Color.WHITE
	if _shot_meter_fade > 0.0 and _shot_meter_holder != null:
		_shot_meter_fade = maxf(0.0, _shot_meter_fade - delta)
		_shot_meter_holder.modulate.a = clampf(_shot_meter_fade / 0.24, 0.0, 1.0)
		if _shot_meter_fade <= 0.0:
			_shot_meter_holder.visible = false
	for i in range(_kill_feed_entries.size() - 1, -1, -1):
		var entry: Dictionary = _kill_feed_entries[i]
		var rem: float = float(entry["timer"]) - delta
		entry["timer"] = rem
		var node: Control = entry["node"]
		if rem <= 0.0 or node == null or not is_instance_valid(node):
			if node != null and is_instance_valid(node):
				node.queue_free()
			_kill_feed_entries.remove_at(i)
		elif rem < 0.7:
			node.modulate.a = clampf(rem / 0.7, 0.0, 1.0)
	_refresh_voice_hud()


func _build_voice_hud() -> void:
	_voice_hud_box = VBoxContainer.new()
	_voice_hud_box.name = "VoiceHUDContainer"
	_voice_hud_box.anchor_left = 0.0
	_voice_hud_box.anchor_right = 0.0
	_voice_hud_box.anchor_top = 1.0
	_voice_hud_box.anchor_bottom = 1.0
	_voice_hud_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_voice_hud_box.offset_left = 20
	_voice_hud_box.offset_right = 270
	_voice_hud_box.offset_top = -150
	_voice_hud_box.offset_bottom = -20
	_voice_hud_box.alignment = BoxContainer.ALIGNMENT_END
	_voice_hud_box.add_theme_constant_override("separation", 6)
	_voice_hud_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voice_hud_box.visible = false
	add_child(_voice_hud_box)

	_voice_speakers_box = VBoxContainer.new()
	_voice_speakers_box.name = "VoiceSpeakersBox"
	_voice_speakers_box.add_theme_constant_override("separation", 4)
	_voice_speakers_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voice_hud_box.add_child(_voice_speakers_box)

	_voice_mic_pill = PanelContainer.new()
	_voice_mic_pill.name = "VoiceMicPill"
	_voice_mic_pill_sb = UIStyle.make_panel(Color(0.08, 0.14, 0.24, 0.78), Color(0.32, 0.78, 0.96, 0.85), 14, 2)
	_voice_mic_pill_sb.content_margin_left = 12
	_voice_mic_pill_sb.content_margin_right = 12
	_voice_mic_pill_sb.content_margin_top = 6
	_voice_mic_pill_sb.content_margin_bottom = 6
	_voice_mic_pill.add_theme_stylebox_override("panel", _voice_mic_pill_sb)
	_voice_mic_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voice_hud_box.add_child(_voice_mic_pill)

	_voice_mic_lbl = Label.new()
	_voice_mic_lbl.name = "VoiceMicLabel"
	_voice_mic_lbl.text = "[T] VOICE: ALL"
	_voice_mic_lbl.add_theme_font_size_override("font_size", 12)
	_voice_mic_lbl.add_theme_color_override("font_color", Color.WHITE)
	_voice_mic_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voice_mic_pill.add_child(_voice_mic_lbl)


func _refresh_voice_hud() -> void:
	if _voice_hud_box == null:
		return
	var show_voice := NetworkManager.is_online and GameConfig.voice_enabled
	_voice_hud_box.visible = show_voice
	if not show_voice:
		return

	var tx := VoiceChatManager.is_local_transmitting()
	var chan_tag := "TEAM" if GameConfig.voice_team_only else ("ALL • STOPPAGE" if (VoiceChatManager.is_spatial_active and not VoiceChatManager.is_live_play) else "ALL")
	var mic_txt := ""
	var border_col := Color(0.32, 0.78, 0.96, 0.80)
	var bg_col := Color(0.08, 0.14, 0.24, 0.74)
	if VoiceChatManager.is_spatial_active and VoiceChatManager.is_local_spectator:
		mic_txt = "VOICE: SPECTATOR (LISTEN ONLY)"
		border_col = Color(0.62, 0.72, 0.86, 0.75)
	elif GameConfig.voice_mic_muted:
		mic_txt = "MIC MUTED  [%s]" % GameConfig.get_glyph("voice_mute")
		border_col = Color(0.92, 0.34, 0.38, 0.90)
	elif tx:
		mic_txt = "((•)) TALKING  •  %s" % chan_tag
		border_col = Color(0.24, 0.96, 0.68, 1.0)
		bg_col = Color(0.08, 0.28, 0.26, 0.88)
	elif GameConfig.voice_mode == "open":
		mic_txt = "OPEN MIC  •  %s  [%s MUTE]" % [chan_tag, GameConfig.get_glyph("voice_mute")]
	else:
		mic_txt = "[%s] PTT  •  %s" % [GameConfig.get_glyph("voice_ptt"), chan_tag]

	var mic_key := "%s|%d" % [mic_txt, 1 if tx else 0]
	if mic_key != _last_voice_mic_key:
		_last_voice_mic_key = mic_key
		_voice_mic_lbl.text = mic_txt
		_voice_mic_pill_sb.border_color = border_col
		_voice_mic_pill_sb.bg_color = bg_col

	var speakers := VoiceChatManager.get_speaking_peers()
	var spk_key := ""
	for sid in speakers:
		spk_key += "%d," % sid
	if spk_key != _last_voice_speakers_key:
		_last_voice_speakers_key = spk_key
		for c in _voice_speakers_box.get_children():
			c.queue_free()
		for sid in speakers:
			var pname := "Player"
			var pteam := GameConfig.TEAM_SPECTATOR
			for rp in NetworkManager.room_players:
				if int(rp.get("peerId", -1)) == sid:
					pname = str(rp.get("name", "Player"))
					pteam = int(rp.get("team", GameConfig.TEAM_SPECTATOR))
					break
			var tag_col := GameConfig.get_team_color(pteam)
			var sp := PanelContainer.new()
			var sbs := UIStyle.make_panel(Color(0.06, 0.12, 0.22, 0.82), tag_col, 10, 2)
			sbs.content_margin_left = 10
			sbs.content_margin_right = 10
			sbs.content_margin_top = 4
			sbs.content_margin_bottom = 4
			sp.add_theme_stylebox_override("panel", sbs)
			sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sl := Label.new()
			sl.text = "((•))  %s" % pname
			sl.add_theme_font_size_override("font_size", 12)
			sl.add_theme_color_override("font_color", tag_col.lightened(0.35))
			sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sp.add_child(sl)
			_voice_speakers_box.add_child(sp)


func update_hud(
	blue: int,
	coral: int,
	clock_text: String,
	charge: float,
	turbo_ratio: float,
	turbo_active: bool,
	turbo_usable: bool,
	aim_high: bool,
	speed_mps: float,
	code: String,
	ping_ms: int,
	is_goalie_stamina: bool = false,
	min_threshold: float = 0.25
) -> void:
	if blue != _last_blue_hud:
		_last_blue_hud = blue
		_blue_score_lbl.text = str(blue)
	if coral != _last_coral_hud:
		_last_coral_hud = coral
		_coral_score_lbl.text = str(coral)
	if clock_text != _last_clock_hud:
		_last_clock_hud = clock_text
		_clock_lbl.text = clock_text
	if _room_pill != null:
		_room_pill.visible = NetworkManager.is_online
	if NetworkManager.is_online:
		var room_prefix := "LAN" if NetworkManager.is_lan else "ROOM"
		var room_str := "%s: %s  |  %dms" % [room_prefix, code, ping_ms]
		if room_str != _last_room_hud:
			_last_room_hud = room_str
			_room_lbl.text = room_str

	# Reticle-side vertical shot meter: appears while charging and briefly fades on release to show timing
	var is_charging_now := charge > 0.01
	if is_charging_now:
		_shot_meter_fade = 0.0
		if _shot_meter_holder != null:
			_shot_meter_holder.visible = true
			_shot_meter_holder.modulate.a = 1.0
		_charge_bar.value = charge * 100.0
		var phase_key := 0
		if charge > StickController.SLAP_TARGET_MAX:
			phase_key = 4
		elif charge >= StickController.SLAP_TARGET_MIN:
			phase_key = 3
		elif charge >= StickController.SLAP_ZONE_START:
			phase_key = 2
		elif charge >= StickController.LOB_MAX:
			phase_key = 1
		if phase_key != _last_shot_phase:
			_last_shot_phase = phase_key
			if _shot_phase_lbl != null:
				if charge < StickController.LOB_MAX:
					_shot_phase_lbl.text = "LOB"
					_shot_phase_lbl.add_theme_color_override("font_color", Color(0.55, 0.94, 1.0))
				elif charge < StickController.SLAP_ZONE_START:
					_shot_phase_lbl.text = "WRIST"
					_shot_phase_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.80))
				elif charge >= StickController.SLAP_TARGET_MIN and charge <= StickController.SLAP_TARGET_MAX:
					_shot_phase_lbl.text = "SLAP ★"
					_shot_phase_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.26))
				else:
					_shot_phase_lbl.text = "SLAP!"
					_shot_phase_lbl.add_theme_color_override("font_color", Color(1.0, 0.42, 0.30))
			if _charge_fill_sb != null:
				if charge > StickController.SLAP_TARGET_MAX:
					_charge_fill_sb.bg_color = Color(0.96, 0.22, 0.18) # Redline overpower / wild slapshot!
				elif charge >= StickController.SLAP_TARGET_MIN:
					_charge_fill_sb.bg_color = Color(1.0, 0.84, 0.16) # Perfect slapshot golf target!
				elif charge >= StickController.SLAP_ZONE_START:
					_charge_fill_sb.bg_color = Color(1.0, 0.54, 0.20)
				elif charge < StickController.LOB_MAX:
					_charge_fill_sb.bg_color = Color(0.24, 0.82, 0.96) # Lob phase
				else:
					_charge_fill_sb.bg_color = Color(1.0, 0.44, 0.58) # Wristshot phase
	elif _prev_charge > 0.01:
		# Shot just released — hold final position briefly and fade out
		_shot_meter_fade = 0.24
		_last_shot_phase = -1
	_prev_charge = charge
	var aim_state := 1 if aim_high else 0
	if aim_state != _last_aim_high:
		_last_aim_high = aim_state
		if _reticle != null:
			_reticle.set_aim_high(aim_high)
	if _turbo_dial != null:
		_turbo_dial.set_state(clampf(turbo_ratio, 0.0, 1.0), turbo_active, turbo_usable, is_goalie_stamina, min_threshold)
	if _speed_lbl != null:
		var kmh := int(round(speed_mps * 3.6))
		if kmh != _last_speed_kmh:
			_last_speed_kmh = kmh
			_speed_lbl.text = "%d" % kmh
		var spd_t := 1 if turbo_active else 0
		if spd_t != _last_speed_turbo:
			_last_speed_turbo = spd_t
			_speed_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.34) if turbo_active else Color.WHITE)


func trigger_stamina_denied() -> void:
	if _turbo_dial != null:
		_turbo_dial.trigger_denied_flash()


func update_screen_indicators(puck_data: Dictionary, teammates_data: Array) -> void:
	if _indicators != null:
		_indicators.set_indicator_data(puck_data, teammates_data)


func trigger_reticle_pulse(color: Color, kind: String = "success") -> void:
	if _reticle != null:
		_reticle.trigger_action_pulse(color, kind)


func trigger_ref_auth_denied() -> void:
	_ref_auth_denied_timer = 0.35
	if _ref_meter_holder != null:
		_ref_meter_holder.modulate = Color(1.0, 0.45, 0.38, 1.0)


func add_kill_feed_entry(checker_name: String, checker_team: int, victim_name: String, victim_team: int, hit_type: String = "CHECKED") -> void:
	if _kill_feed_box == null:
		return
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var accent := Color(0.72, 0.86, 0.98)
	if hit_type == "GOAL!":
		accent = GameConfig.get_team_color(checker_team).lightened(0.15)
	elif hit_type.begins_with("WON FACEOFF") or hit_type == "FACEOFF SCRAMBLE":
		accent = Color(0.28, 0.94, 0.74)
	elif hit_type == "PENALTY OVER" or hit_type == "ALL 5 HIT!":
		accent = Color(0.32, 0.94, 0.72)
	elif hit_type == "SAVE" or hit_type == "TRAP & CLEAR":
		accent = Color(0.28, 0.94, 1.0)
	elif hit_type == "PLAY ON" or hit_type == "WARNING" or hit_type == "FACEOFF WARN":
		accent = Color(0.32, 0.96, 0.80)
	elif hit_type.begins_with("HIT "):
		accent = Color(1.0, 0.86, 0.24)
	elif hit_type == "ROLE" or hit_type == "ROOM":
		accent = Color(0.50, 0.88, 1.0)
	elif hit_type == "DENIED":
		accent = Color(1.0, 0.54, 0.30)
	elif hit_type == "PP RELEASED":
		accent = Color(1.0, 0.86, 0.24)
	elif hit_type == "CREDIBILITY LOST":
		accent = Color(1.0, 0.26, 0.26)
	elif hit_type == "SUDDEN DEATH":
		accent = Color(1.0, 0.62, 0.22)
	elif hit_type == "TRIPPED" or hit_type.contains("PENALTY") or hit_type == "GOALIE INTERFERENCE" or hit_type == "WHISTLE" or hit_type == "MANUAL WHISTLE":
		accent = Color(1.0, 0.72, 0.18)
	elif hit_type.begins_with("REF") or hit_type.contains("REF"):
		accent = Color(1.0, 0.88, 0.24)
	elif hit_type.begins_with("FRIENDLY"):
		accent = Color(1.0, 0.54, 0.88)
	elif hit_type == "SHATTERED GLASS":
		accent = Color(0.45, 0.94, 1.0)
	elif hit_type == "OVER THE BOARDS" or hit_type == "INTO THE BENCH":
		accent = Color(1.0, 0.34, 0.44)
	elif hit_type == "BOARDED":
		accent = Color(1.0, 0.42, 0.22)
	elif hit_type == "LAID OUT":
		accent = Color(1.0, 0.80, 0.22)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.14, 0.24, 0.82)
	sb.border_color = accent
	sb.border_width_left = 4
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 8
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	pill.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	pill.add_child(hb)

	var c_lbl := Label.new()
	c_lbl.text = checker_name
	c_lbl.add_theme_font_size_override("font_size", 12)
	c_lbl.add_theme_color_override("font_color", GameConfig.get_team_color(checker_team).lightened(0.18))
	hb.add_child(c_lbl)

	var tag_lbl := Label.new()
	tag_lbl.text = ("[%s]" % hit_type)
	tag_lbl.add_theme_font_size_override("font_size", 11)
	tag_lbl.add_theme_color_override("font_color", accent)
	hb.add_child(tag_lbl)

	if not victim_name.is_empty():
		var v_lbl := Label.new()
		v_lbl.text = victim_name
		v_lbl.add_theme_font_size_override("font_size", 12)
		v_lbl.add_theme_color_override("font_color", GameConfig.get_team_color(victim_team).lightened(0.18))
		hb.add_child(v_lbl)

	_set_mouse_ignore_recursive(pill)
	_kill_feed_box.add_child(pill)
	_kill_feed_entries.append({"node": pill, "timer": 4.4})

	# Keep at most 5 recent entries in the top-left feed
	while _kill_feed_entries.size() > 5:
		var oldest: Dictionary = _kill_feed_entries.pop_front()
		var old_node: Control = oldest["node"]
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()


func set_pause_visible(show_pause: bool) -> void:
	if _pause_overlay != null:
		_pause_overlay.visible = show_pause
		if show_pause:
			refresh_live_session_panel()
			_refresh_pause_lobby_button()
			if _resume_btn != null:
				_resume_btn.grab_focus()
		else:
			set_settings_visible(false)


func _refresh_pause_lobby_button() -> void:
	if _pause_lobby_btn == null:
		return
	var is_guest_online := NetworkManager.is_online and not NetworkManager.is_host
	_pause_lobby_btn.disabled = is_guest_online
	_pause_lobby_btn.text = "BACK TO LOBBY (HOST ONLY)" if is_guest_online else "BACK TO LOBBY"


func refresh_live_session_panel() -> void:
	_overlays.refresh_live_session_panel()
	_refresh_pause_lobby_button()

func set_host_pause_state(is_online_host: bool, world_paused: bool) -> void:
	if _host_pause_btn != null:
		_host_pause_btn.visible = is_online_host
		_host_pause_btn.text = "RESUME MATCH FOR EVERYONE" if world_paused else "PAUSE MATCH FOR EVERYONE"
		UIStyle.style_button(_host_pause_btn, Color(0.16, 0.78, 0.56) if world_paused else Color(0.95, 0.54, 0.18), Color.WHITE, 14)
	if _host_paused_badge != null:
		_host_paused_badge.visible = world_paused and NetworkManager.is_online and (_pause_overlay == null or not _pause_overlay.visible)


func set_penalty_status(text: String, accent: Color = Color(1.0, 0.78, 0.20)) -> void:
	if _penalty_pill == null or _penalty_lbl == null:
		return
	var show := not text.is_empty()
	if _penalty_pill.visible != show:
		_penalty_pill.visible = show
	if show and text != _last_penalty_text:
		_last_penalty_text = text
		_penalty_lbl.text = text
		_penalty_lbl.add_theme_color_override("font_color", accent)
	elif not show:
		_last_penalty_text = ""


func spawn_ref_authority_delta(delta_ratio: float, current_ratio: float) -> void:
	if _ref_auth_delta_fx != null and absf(delta_ratio) > 0.001:
		_ref_auth_delta_fx.spawn_delta(delta_ratio, current_ratio)


func set_ref_mode_ui(show_ref: bool, meter_ratio: float, prompt_text: String, highlight_col: Color, target_state: Dictionary = {}) -> void:
	if _ref_meter_holder != null:
		_ref_meter_holder.visible = show_ref
	if _ref_prompt_lbl != null:
		_ref_prompt_lbl.visible = show_ref
	if _reticle != null:
		if show_ref and not target_state.is_empty():
			_reticle.set_ref_call_target(
				bool(target_state.get("active", false)),
				str(target_state.get("kind", "none")),
				float(target_state.get("ratio", 0.0)),
				bool(target_state.get("locked", false))
			)
			_reticle.set_inner_timer(
				bool(target_state.get("inner_timer_active", false)),
				float(target_state.get("inner_timer_ratio", 0.0)),
				target_state.get("inner_timer_color", Color(0.45, 0.94, 1.0))
			)
			_reticle.set_whistle_hold(float(target_state.get("whistle_hold", 0.0)))
		else:
			_reticle.set_ref_call_target(false, "none", 0.0, false)
			_reticle.set_inner_timer(false, 0.0, Color(0.45, 0.94, 1.0))
			_reticle.set_whistle_hold(0.0)
	if not show_ref:
		return
	var clamped := clampf(meter_ratio, 0.0, 1.0)
	var is_slowed := bool(target_state.get("slowed", false))
	if _ref_meter_bar != null:
		_ref_meter_bar.value = clamped * 100.0
	var state_key := 2 if is_slowed else (1 if clamped >= 0.995 else 0)
	if state_key != _last_ref_state_key:
		_last_ref_state_key = state_key
		if _ref_meter_fill_sb != null:
			if is_slowed:
				_ref_meter_fill_sb.bg_color = Color(0.96, 0.30, 0.26, 0.82)
			elif clamped >= 0.995:
				_ref_meter_fill_sb.bg_color = Color(1.0, 0.84, 0.20, 0.84)
			else:
				_ref_meter_fill_sb.bg_color = Color(0.34, 0.72, 1.0, 0.78)
		if _ref_meter_lbl != null:
			if is_slowed:
				_ref_meter_lbl.add_theme_color_override("font_color", Color(1.0, 0.44, 0.36))
			elif clamped >= 0.995:
				_ref_meter_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.28))
			else:
				_ref_meter_lbl.add_theme_color_override("font_color", Color(0.84, 0.94, 1.0))
	if _ref_meter_lbl != null:
		var pct := int(round(clamped * 100.0))
		var lbl_txt := ("SLOWED\n%d%%" % pct) if is_slowed else ("MAX ★\n100%" if clamped >= 0.995 else ("AUTH\n%d%%" % pct))
		if lbl_txt != _last_ref_lbl:
			_last_ref_lbl = lbl_txt
			_ref_meter_lbl.text = lbl_txt
	if _ref_prompt_lbl != null:
		if prompt_text != _last_ref_prompt:
			_last_ref_prompt = prompt_text
			_ref_prompt_lbl.text = prompt_text
		if highlight_col != _last_ref_prompt_col:
			_last_ref_prompt_col = highlight_col
			_ref_prompt_lbl.add_theme_color_override("font_color", highlight_col)


func set_faceoff_ui(show_duel: bool, selected_move: int, is_centerman: bool, is_dropping: bool = false, has_ref: bool = true) -> void:
	if _faceoff_panel == null:
		return
	_faceoff_panel.visible = show_duel
	if not show_duel:
		return

	var ctrl_key := ("ctrl:" + GameConfig.controller_family) if GameConfig.using_controller else "kbm"
	if ctrl_key != _last_faceoff_ctrl:
		_last_faceoff_ctrl = ctrl_key
		var keys := [GameConfig.get_glyph("fo_draw"), GameConfig.get_glyph("fo_quick"), GameConfig.get_glyph("fo_tie")]
		for i in range(mini(_faceoff_key_lbls.size(), keys.size())):
			_faceoff_key_lbls[i].text = "[ %s ]" % keys[i]

	if _faceoff_header != null:
		var hdr_txt: String
		var hdr_col: Color
		if is_dropping:
			hdr_txt = "PUCK DROPPED — REACT NOW!" if is_centerman else "PUCK DROPPED!"
			hdr_col = Color(0.30, 0.98, 0.72)
		elif is_centerman:
			hdr_txt = "WATCH THE REF — TIME YOUR MOVE ON THE DROP!" if has_ref else "WATCH THE PUCK — PICK YOUR MOVE!"
			hdr_col = Color(1.0, 0.90, 0.34)
		else:
			hdr_txt = "WATCH THE REF — GET READY FOR THE PASS!" if has_ref else "FACEOFF — GET READY FOR THE PASS!"
			hdr_col = Color(1.0, 0.90, 0.34)
		if hdr_txt != _last_faceoff_hdr:
			_last_faceoff_hdr = hdr_txt
			_faceoff_header.text = hdr_txt
			_faceoff_header.add_theme_color_override("font_color", hdr_col)

	if selected_move != _last_faceoff_move:
		_last_faceoff_move = selected_move
		var accents := [
			Color(0.24, 0.86, 1.0),
			Color(0.24, 0.90, 0.62),
			Color(1.0, 0.44, 0.54),
		]
		for i in range(_faceoff_card_sbs.size()):
			var move_id := i + 1
			var is_sel := (selected_move == move_id) and is_centerman
			var sb := _faceoff_card_sbs[i]
			if is_sel:
				sb.bg_color = Color(0.14, 0.24, 0.38, 0.96)
				sb.border_color = Color(1.0, 0.88, 0.24)
				sb.set_border_width_all(3)
			else:
				sb.bg_color = Color(0.08, 0.14, 0.24, 0.84)
				sb.border_color = accents[i].darkened(0.25)
				sb.set_border_width_all(2)
			if i < _faceoff_status_lbls.size():
				_faceoff_status_lbls[i].text = "LOCKED IN ✓" if is_sel else ""


func is_help_visible() -> bool:
	return _help_overlay != null and _help_overlay.visible


func is_settings_visible() -> bool:
	return _settings_overlay != null and _settings_overlay.visible


func set_settings_visible(vis: bool) -> void:
	if _settings_overlay == null:
		return
	_settings_overlay.visible = vis
	if vis and _settings_panel != null:
		_settings_panel.call("refresh")
		_settings_panel.call_deferred("focus_default")


func is_vr_settings_visible() -> bool:
	return is_settings_visible()


func set_vr_settings_visible(vis: bool) -> void:
	set_settings_visible(vis)


func set_help_visible(vis: bool, role: String = "") -> void:
	if _help_overlay == null:
		return
	if not role.is_empty():
		_select_help_tab(role)
	_help_overlay.visible = vis


func toggle_help_overlay(role: String = "skater") -> void:
	if _help_overlay == null:
		return
	set_help_visible(not _help_overlay.visible, role)


func _select_help_tab(role: String) -> void:
	_overlays.select_help_tab(role)

func set_spectator_ui(active: bool, mode_title: String = "", hint_text: String = "", accent: Color = Color(0.28, 0.88, 1.0)) -> void:
	_is_spectator_hud = active
	if _spec_bar != null:
		_spec_bar.visible = active
	if _reticle != null:
		_reticle.visible = not active
	if _turbo_dial != null:
		_turbo_dial.visible = not active
	if _speed_box != null:
		_speed_box.visible = not active
	if _resume_btn != null:
		_resume_btn.text = "RESUME SPECTATING" if active else "RESUME SKATING"
	if not active:
		return
	if _shot_meter_holder != null:
		_shot_meter_holder.visible = false
	if _ref_meter_holder != null:
		_ref_meter_holder.visible = false
	if _spec_mode_lbl != null and mode_title != _last_spec_title:
		_last_spec_title = mode_title
		_spec_mode_lbl.text = mode_title
		_spec_mode_lbl.add_theme_color_override("font_color", accent)
		if _spec_bar_sb != null:
			_spec_bar_sb.border_color = accent
	if _spec_hint_lbl != null and hint_text != _last_spec_hint:
		_last_spec_hint = hint_text
		_spec_hint_lbl.text = hint_text


func set_stoppage_setup_ui(active: bool, text: String = "", accent: Color = Color(0.28, 0.92, 1.0)) -> void:
	if _setup_pill == null or _setup_lbl == null:
		return
	_setup_pill.visible = active
	if not active:
		return
	if text != _last_setup_txt:
		_last_setup_txt = text
		_setup_lbl.text = text
		_setup_lbl.add_theme_color_override("font_color", accent)


func set_celebration_ui(active: bool, is_scorer: bool = false, team_color: Color = Color(0.24, 0.88, 1.0)) -> void:
	if _celly_bar == null:
		return
	_celly_bar.visible = active
	if not active:
		_last_celly_key = ""
		return
	var state_key := "%d:%s" % [(2 if is_scorer else 1), (GameConfig.controller_family if GameConfig.using_controller else "kbm")]
	if state_key == _last_celly_key:
		return
	_last_celly_key = state_key
	var border_col := Color(1.0, 0.84, 0.24) if is_scorer else team_color
	if _celly_bar_sb != null:
		_celly_bar_sb.border_color = border_col
	if _celly_hdr_lbl != null:
		_celly_hdr_lbl.text = "★  GOAL SCORER CELEBRATIONS UNLOCKED!  ★" if is_scorer else "JOIN THE CELEBRATION!  •  SKATE OVER FOR A FIST BUMP!"
		_celly_hdr_lbl.add_theme_color_override("font_color", border_col)
	if _celly_opts_lbl != null:
		if GameConfig.using_controller:
			if is_scorer:
				_celly_opts_lbl.text = "[%s] Knee Slide   •   [%s] 720° Tornado   •   [%s] Superman Dive   |   [%s] Fist Bump   •   [%s] Hop   •   [%s] Salute" % [
					GameConfig.get_glyph("east"), GameConfig.get_glyph("lt"), GameConfig.get_glyph("dash"),
					GameConfig.get_glyph("poke_check"), GameConfig.get_glyph("aim_high"), GameConfig.get_glyph("call_pass")
				]
			else:
				_celly_opts_lbl.text = "[%s] Fist Bump (Teammate Sync!)   •   [%s] Victory Hop   •   [%s] Stick Salute" % [
					GameConfig.get_glyph("poke_check"), GameConfig.get_glyph("aim_high"), GameConfig.get_glyph("call_pass")
				]
		else:
			if is_scorer:
				_celly_opts_lbl.text = "[4] Knee Slide   •   [5 / Q] 720° Tornado   •   [6 / Shift] Superman Dive   |   [1 / F] Fist Bump   •   [2 / Space] Hop   •   [3 / R] Salute"
			else:
				_celly_opts_lbl.text = "[1 / F] Fist Bump (Teammate Sync!)   •   [2 / Space] Victory Hop   •   [3 / R] Stick Salute"


func _build_penalty_wheel() -> void:
	_penalty_wheel = PenaltyWheel.new()
	_penalty_wheel.name = "ManualPenaltyWheel"
	_penalty_wheel.anchor_left = 0.5
	_penalty_wheel.anchor_right = 0.5
	_penalty_wheel.anchor_top = 0.5
	_penalty_wheel.anchor_bottom = 0.5
	_penalty_wheel.offset_left = -210
	_penalty_wheel.offset_right = 210
	_penalty_wheel.offset_top = -210
	_penalty_wheel.offset_bottom = 210
	_penalty_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_penalty_wheel.visible = false
	add_child(_penalty_wheel)


func set_penalty_wheel_ui(active: bool, selected_idx: int = -1, target_name: String = "", cursor_vec: Vector2 = Vector2.ZERO, current_auth: float = 1.0) -> void:
	if _penalty_wheel == null:
		return
	_penalty_wheel.visible = active
	if not active:
		return
	_penalty_wheel.set_wheel_state(selected_idx, target_name, cursor_vec, current_auth)


func get_penalty_wheel_center_text() -> String:
	if _penalty_wheel == null:
		return ""
	return _penalty_wheel.center_penalty_text


func set_screen_fade(alpha: float, caption: String = "") -> void:
	if _fade_curtain == null:
		return
	var a := clampf(alpha, 0.0, 1.0)
	_fade_curtain.visible = a > 0.005
	_fade_curtain.color = Color(0.02, 0.03, 0.06, a)
	if _fade_lbl != null:
		_fade_lbl.text = caption
		_fade_lbl.visible = a > 0.20 and not caption.is_empty()
		_fade_lbl.modulate.a = clampf((a - 0.15) / 0.65, 0.0, 1.0)


func _build_screen_fade_overlay() -> void:
	_fade_curtain = ColorRect.new()
	_fade_curtain.name = "ScreenFadeCurtain"
	_fade_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_curtain.color = Color(0.02, 0.03, 0.06, 0.0)
	_fade_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_curtain.visible = false
	add_child(_fade_curtain)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_curtain.add_child(center)

	_fade_lbl = Label.new()
	_fade_lbl.name = "ScreenFadeLabel"
	_fade_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade_lbl.add_theme_font_size_override("font_size", 22)
	_fade_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
	_fade_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_lbl.visible = false
	center.add_child(_fade_lbl)


func set_replay_ui(active: bool, scorer_text: String = "", slowmo: bool = false) -> void:
	if _replay_pill == null:
		return
	_replay_pill.visible = active
	if not active:
		return
	if _replay_title_lbl != null:
		_replay_title_lbl.text = "●  INSTANT REPLAY  •  SLOW-MO" if slowmo else "●  INSTANT REPLAY"
	if _replay_sub_lbl != null:
		_replay_sub_lbl.text = "%s   •   [%s] SKIP" % [scorer_text, GameConfig.get_glyph("replay_skip")]


func set_intro_overlay(
	active: bool,
	kicker: String = "",
	title: String = "",
	roster_text: String = "",
	accent: Color = Color(0.28, 0.88, 1.0)
) -> void:
	if _intro_overlay == null:
		return
	_intro_overlay.visible = active
	if _hud_root != null:
		_hud_root.visible = not active
	if not active:
		return
	if _intro_kicker_lbl != null:
		_intro_kicker_lbl.text = kicker
		_intro_kicker_lbl.add_theme_color_override("font_color", accent)
	if _intro_title_lbl != null:
		_intro_title_lbl.text = title
	if _intro_roster_lbl != null:
		_intro_roster_lbl.text = roster_text
		_intro_roster_lbl.visible = not roster_text.is_empty()
	if _intro_card_sb != null:
		_intro_card_sb.border_color = accent
	if _intro_skip_lbl != null:
		_intro_skip_lbl.text = "[%s] SKIP INTRO" % GameConfig.get_glyph("skip")
		_intro_skip_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))


func set_intro_skip_vote_status(votes: int, needed: int, total: int, local_voted: bool, is_spectator_view: bool) -> void:
	if _intro_skip_lbl == null:
		return
	var g_skip := GameConfig.get_glyph("skip")
	if not NetworkManager.is_online or total <= 1:
		_intro_skip_lbl.text = "[%s] SKIP INTRO" % g_skip
		_intro_skip_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
	elif is_spectator_view:
		_intro_skip_lbl.text = "INTRO SKIP VOTE: %d/%d NEEDED (SPECTATORS CANNOT VOTE)" % [votes, needed]
		_intro_skip_lbl.add_theme_color_override("font_color", Color(0.76, 0.84, 0.94))
	elif local_voted:
		_intro_skip_lbl.text = "✓ VOTED TO SKIP INTRO  (%d/%d NEEDED)" % [votes, needed]
		_intro_skip_lbl.add_theme_color_override("font_color", Color(0.28, 0.94, 0.68))
	else:
		_intro_skip_lbl.text = "[%s] VOTE TO SKIP INTRO  (%d/%d NEEDED)" % [g_skip, votes, needed]
		_intro_skip_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))


func show_game_over(winner_team: int, blue: int, coral: int, summary: Dictionary = {}) -> void:
	_gameover_title.text = "%s WIN!" % GameConfig.get_team_name(winner_team)
	_gameover_title.add_theme_color_override("font_color", GameConfig.get_team_color(winner_team))
	_gameover_score.text = "FINAL SCORE:  %d  -  %d" % [blue, coral]
	_populate_postgame_stats(summary)
	refresh_game_over_controls()
	_gameover_overlay.visible = true
	if _rematch_btn != null and not _rematch_btn.disabled:
		_rematch_btn.grab_focus()


func refresh_game_over_controls() -> void:
	var is_guest_online := NetworkManager.is_online and not NetworkManager.is_host
	if _rematch_btn != null:
		_rematch_btn.disabled = is_guest_online
		_rematch_btn.text = "WAITING FOR HOST..." if is_guest_online else "REMATCH!"
	if _gameover_lobby_btn != null:
		_gameover_lobby_btn.disabled = is_guest_online
		_gameover_lobby_btn.text = "HOST RETURNS TO LOBBY" if is_guest_online else "RETURN TO LOBBY"


func _populate_postgame_stats(summary: Dictionary) -> void:
	_overlays.populate_postgame_stats(summary)

func _build_team_stats_card(team_title: String, accent: Color, rows: Array) -> PanelContainer:
	return _overlays.build_team_stats_card(team_title, accent, rows)

func set_free_skate_options(is_free_skate: bool, as_goalie: bool, shooter_bot: bool, drill_id: String = "target_sniping") -> void:
	_is_free_skate_hud = is_free_skate
	_practice_goalie_hud = as_goalie
	_practice_shooter_hud = shooter_bot
	_practice_drill_hud = drill_id
	if _practice_box != null:
		_practice_box.visible = is_free_skate
	for d in GameConfig.PRACTICE_DRILLS:
		var did := str(d["id"])
		if _practice_drill_btns.has(did):
			var btn: Button = _practice_drill_btns[did]
			var is_active := (did == drill_id)
			var base_col: Color = d["color"]
			var txt_col := Color(1.0, 0.90, 0.28) if (did == "ref_practice" and is_active) else (Color.WHITE if is_active else Color(0.18, 0.28, 0.42))
			UIStyle.style_button(btn, base_col if is_active else Color(0.84, 0.89, 0.95), txt_col, 12)
	if _practice_shooter_btn != null:
		_practice_shooter_btn.visible = is_free_skate and (drill_id == "goalie_drill")
		_practice_shooter_btn.text = "SHOOTER BOT: ON" if shooter_bot else "SHOOTER BOT: OFF"
		UIStyle.style_button(_practice_shooter_btn, Color(0.95, 0.52, 0.24) if shooter_bot else Color(0.48, 0.58, 0.72), Color.WHITE, 13)
	if _practice_tip_pill != null and _practice_tip_lbl != null:
		_practice_tip_pill.visible = is_free_skate
		if is_free_skate:
			var g_pause := GameConfig.get_glyph("pause")
			var g_help := GameConfig.get_glyph("help")
			var tip_txt := "PRACTICE  •  [%s] Switch Drills  •  [%s] Controls" % [g_pause, g_help]
			for d in GameConfig.PRACTICE_DRILLS:
				if str(d["id"]) == drill_id:
					tip_txt = "%s:  %s   |   [%s] Drills  •  [%s] Controls" % [str(d["short"]), str(d["desc"]), g_pause, g_help]
					break
			_practice_tip_lbl.text = tip_txt
	if _blue_name_lbl != null and _coral_name_lbl != null:
		if is_free_skate:
			match drill_id:
				"goalie_drill":
					_blue_name_lbl.text = "SAVES"
					_coral_name_lbl.text = "GOALS"
				"breakaway":
					_blue_name_lbl.text = "GOALS"
					_coral_name_lbl.text = "SAVES"
				"faceoff_lab":
					_blue_name_lbl.text = "WINS"
					_coral_name_lbl.text = "LOSS"
				"target_sniping", "one_timer":
					_blue_name_lbl.text = "HITS"
					_coral_name_lbl.text = "PEACH"
				_:
					_blue_name_lbl.text = "BLUE"
					_coral_name_lbl.text = "PEACH"
		else:
			_blue_name_lbl.text = "BLUE"
			_coral_name_lbl.text = "PEACH"


func _set_mouse_ignore_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_set_mouse_ignore_recursive(child)


func hide_game_over() -> void:
	_gameover_overlay.visible = false


func _build_hud() -> void:
	_hud_root = Control.new()
	var root := _hud_root
	root.name = "HudRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# FULL-RECT OFF-SCREEN PUCK & TEAMMATE INDICATORS LAYER (underneath top pills/banners)
	_indicators = ScreenIndicators.new()
	_indicators.name = "ScreenIndicators"
	_indicators.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_indicators)

	# TOP-LEFT KILL FEED (compact, slightly tighter top HUD footprint)
	_kill_feed_box = VBoxContainer.new()
	_kill_feed_box.name = "KillFeed"
	_kill_feed_box.anchor_left = 0.0
	_kill_feed_box.anchor_top = 0.0
	_kill_feed_box.offset_left = 14
	_kill_feed_box.offset_top = 10
	_kill_feed_box.offset_right = 410
	_kill_feed_box.offset_bottom = 170
	_kill_feed_box.add_theme_constant_override("separation", 4)
	root.add_child(_kill_feed_box)

	# TOP-CENTER SCOREBOARD PILL (compact & dead-center!)
	var score_pill := PanelContainer.new()
	score_pill.name = "ScoreboardPill"
	score_pill.anchor_left = 0.5
	score_pill.anchor_right = 0.5
	score_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	score_pill.offset_left = -168
	score_pill.offset_right = 168
	score_pill.offset_top = 10
	score_pill.offset_bottom = 56
	var score_sb := UIStyle.make_panel(Color(1, 1, 1, 0.94), Color.WHITE, 20, 3)
	score_sb.content_margin_left = 16
	score_sb.content_margin_right = 16
	score_sb.content_margin_top = 4
	score_sb.content_margin_bottom = 4
	score_pill.add_theme_stylebox_override("panel", score_sb)
	root.add_child(score_pill)

	var score_hb := HBoxContainer.new()
	score_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	score_hb.add_theme_constant_override("separation", 14)
	score_pill.add_child(score_hb)

	_blue_name_lbl = Label.new()
	_blue_name_lbl.text = "BLUE"
	_blue_name_lbl.add_theme_font_size_override("font_size", 15)
	_blue_name_lbl.add_theme_color_override("font_color", GameConfig.TEAM_COLORS[0])
	score_hb.add_child(_blue_name_lbl)

	_blue_score_lbl = UIStyle.make_heading("0", 27, GameConfig.TEAM_COLORS[0])
	score_hb.add_child(_blue_score_lbl)

	_clock_lbl = Label.new()
	_clock_lbl.text = "04:00"
	_clock_lbl.add_theme_font_size_override("font_size", 20)
	_clock_lbl.add_theme_color_override("font_color", Color(0.14, 0.22, 0.36))
	score_hb.add_child(_clock_lbl)

	_coral_score_lbl = UIStyle.make_heading("0", 27, GameConfig.TEAM_COLORS[1])
	score_hb.add_child(_coral_score_lbl)

	_coral_name_lbl = Label.new()
	_coral_name_lbl.text = "PEACH"
	_coral_name_lbl.add_theme_font_size_override("font_size", 15)
	_coral_name_lbl.add_theme_color_override("font_color", GameConfig.TEAM_COLORS[1])
	score_hb.add_child(_coral_name_lbl)

	# POWER PLAY / PENALTY BOX STATUS PILL (strictly centered below scoreboard regardless of text length!)
	_penalty_pill = PanelContainer.new()
	_penalty_pill.name = "PenaltyStatusPill"
	_penalty_pill.anchor_left = 0.5
	_penalty_pill.anchor_right = 0.5
	_penalty_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_penalty_pill.offset_left = 0
	_penalty_pill.offset_right = 0
	_penalty_pill.offset_top = 62
	_penalty_pill.offset_bottom = 86
	_penalty_pill.custom_minimum_size = Vector2(220, 0)
	var pen_sb := UIStyle.make_panel(Color(0.08, 0.14, 0.24, 0.90), Color(1.0, 0.78, 0.22), 12, 2)
	pen_sb.content_margin_left = 14
	pen_sb.content_margin_right = 14
	pen_sb.content_margin_top = 3
	pen_sb.content_margin_bottom = 3
	_penalty_pill.add_theme_stylebox_override("panel", pen_sb)
	_penalty_pill.visible = false
	root.add_child(_penalty_pill)

	_penalty_lbl = Label.new()
	_penalty_lbl.text = ""
	_penalty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_penalty_lbl.add_theme_font_size_override("font_size", 12)
	_penalty_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
	_penalty_pill.add_child(_penalty_lbl)

	# TOP-RIGHT ROOM CODE & PING PILL (only shown in Online / LAN multiplayer — hidden offline!)
	_room_pill = PanelContainer.new()
	_room_pill.name = "RoomStatusPill"
	_room_pill.anchor_left = 1.0
	_room_pill.anchor_right = 1.0
	_room_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_room_pill.offset_left = -190
	_room_pill.offset_right = -14
	_room_pill.offset_top = 10
	_room_pill.offset_bottom = 40
	var room_sb := UIStyle.make_panel(Color(1, 1, 1, 0.88), Color(0.55, 0.86, 1.0), 12, 2)
	room_sb.content_margin_left = 12
	room_sb.content_margin_right = 12
	room_sb.content_margin_top = 3
	room_sb.content_margin_bottom = 3
	_room_pill.add_theme_stylebox_override("panel", room_sb)
	_room_pill.visible = NetworkManager.is_online
	root.add_child(_room_pill)

	_room_lbl = Label.new()
	_room_lbl.text = ""
	_room_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_lbl.add_theme_font_size_override("font_size", 13)
	_room_lbl.add_theme_color_override("font_color", Color(0.15, 0.26, 0.42))
	_room_pill.add_child(_room_lbl)

	# CENTER DYNAMIC RETICLE (changes cleanly between On-Ice Aim, Elevated Aim, and Spinning Ref Call Target!)
	_reticle = AimReticle.new()
	_reticle.name = "AimReticle"
	_reticle.anchor_left = 0.5
	_reticle.anchor_right = 0.5
	_reticle.anchor_top = 0.5
	_reticle.anchor_bottom = 0.5
	_reticle.offset_left = -62
	_reticle.offset_right = 62
	_reticle.offset_top = -62
	_reticle.offset_bottom = 62
	root.add_child(_reticle)

	# RETICLE-SIDE VERTICAL SHOT CHARGE METER (appears right of crosshair while charging a shot!)
	_shot_meter_holder = HBoxContainer.new()
	_shot_meter_holder.name = "ReticleShotMeter"
	_shot_meter_holder.anchor_left = 0.5
	_shot_meter_holder.anchor_right = 0.5
	_shot_meter_holder.anchor_top = 0.5
	_shot_meter_holder.anchor_bottom = 0.5
	_shot_meter_holder.offset_left = 26
	_shot_meter_holder.offset_right = 128
	_shot_meter_holder.offset_top = -60
	_shot_meter_holder.offset_bottom = 60
	_shot_meter_holder.add_theme_constant_override("separation", 8)
	_shot_meter_holder.visible = false
	root.add_child(_shot_meter_holder)

	var bar_frame := PanelContainer.new()
	bar_frame.custom_minimum_size = Vector2(20, 120)
	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = Color(0.08, 0.14, 0.24, 0.78)
	frame_sb.border_color = Color(1.0, 1.0, 1.0, 0.85)
	frame_sb.set_border_width_all(2)
	frame_sb.set_corner_radius_all(8)
	frame_sb.content_margin_left = 2
	frame_sb.content_margin_right = 2
	frame_sb.content_margin_top = 2
	frame_sb.content_margin_bottom = 2
	bar_frame.add_theme_stylebox_override("panel", frame_sb)
	_shot_meter_holder.add_child(bar_frame)

	_charge_bar = ProgressBar.new()
	_charge_bar.max_value = 100.0
	_charge_bar.show_percentage = false
	_charge_bar.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	_charge_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_charge_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ch_bg := StyleBoxFlat.new()
	ch_bg.bg_color = Color(0.14, 0.22, 0.34, 0.65)
	ch_bg.set_corner_radius_all(5)
	_charge_fill_sb = StyleBoxFlat.new()
	_charge_fill_sb.bg_color = Color(1.0, 0.44, 0.58)
	_charge_fill_sb.set_corner_radius_all(5)
	_charge_bar.add_theme_stylebox_override("background", ch_bg)
	_charge_bar.add_theme_stylebox_override("fill", _charge_fill_sb)
	bar_frame.add_child(_charge_bar)

	# Subtle phase boundary dividers (Lob -> Wrist at 30%, Wrist -> Slap at 70%)
	for boundary: float in [StickController.LOB_MAX, StickController.SLAP_ZONE_START]:
		var div := ColorRect.new()
		div.color = Color(1.0, 1.0, 1.0, 0.32)
		div.anchor_left = 0.0
		div.anchor_right = 1.0
		div.anchor_top = 1.0 - boundary
		div.anchor_bottom = 1.0 - boundary
		div.offset_top = -1
		div.offset_bottom = 0
		_charge_bar.add_child(div)

	# Golf-style sweet-spot target window on the vertical bar (76%..88%, center 82%)
	var target_band := Panel.new()
	target_band.anchor_left = 0.0
	target_band.anchor_right = 1.0
	target_band.anchor_top = 1.0 - StickController.SLAP_TARGET_MAX
	target_band.anchor_bottom = 1.0 - StickController.SLAP_TARGET_MIN
	var tb_sb := StyleBoxFlat.new()
	tb_sb.bg_color = Color(1.0, 0.96, 0.55, 0.36)
	tb_sb.border_color = Color(1.0, 0.92, 0.28, 0.96)
	tb_sb.border_width_top = 2
	tb_sb.border_width_bottom = 2
	tb_sb.border_width_left = 1
	tb_sb.border_width_right = 1
	tb_sb.set_corner_radius_all(2)
	target_band.add_theme_stylebox_override("panel", tb_sb)
	_charge_bar.add_child(target_band)

	var target_center := ColorRect.new()
	target_center.color = Color(1.0, 1.0, 1.0, 0.95)
	target_center.anchor_left = 0.0
	target_center.anchor_right = 1.0
	target_center.anchor_top = 1.0 - StickController.SLAP_TARGET_CENTER
	target_center.anchor_bottom = 1.0 - StickController.SLAP_TARGET_CENTER
	target_center.offset_top = -1
	target_center.offset_bottom = 1
	_charge_bar.add_child(target_center)

	_shot_phase_lbl = Label.new()
	_shot_phase_lbl.text = "LOB"
	_shot_phase_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_shot_phase_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_shot_phase_lbl.add_theme_font_size_override("font_size", 14)
	_shot_phase_lbl.add_theme_color_override("font_color", Color.WHITE)
	_shot_phase_lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.12, 0.22, 0.92))
	_shot_phase_lbl.add_theme_constant_override("outline_size", 4)
	_shot_meter_holder.add_child(_shot_phase_lbl)

	# HOST GLOBAL PAUSE INDICATOR (shown to online players when host pauses match)
	_host_paused_badge = PanelContainer.new()
	_host_paused_badge.name = "HostPausedBadge"
	_host_paused_badge.anchor_left = 0.5
	_host_paused_badge.anchor_right = 0.5
	_host_paused_badge.anchor_top = 0.42
	_host_paused_badge.offset_left = -220
	_host_paused_badge.offset_right = 220
	_host_paused_badge.offset_bottom = 64
	_host_paused_badge.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.08, 0.14, 0.26, 0.94), Color(1.0, 0.72, 0.22), 20, 4))
	_host_paused_badge.visible = false
	root.add_child(_host_paused_badge)

	var hp_lbl := UIStyle.make_heading("MATCH PAUSED BY HOST", 24, Color(1.0, 0.86, 0.30))
	hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host_paused_badge.add_child(hp_lbl)

	# FACEOFF ROCK-PAPER-SCISSORS DUEL PANEL (shown during countdown!)
	_faceoff_panel = PanelContainer.new()
	_faceoff_panel.name = "FaceoffDuelPanel"
	_faceoff_panel.anchor_left = 0.5
	_faceoff_panel.anchor_right = 0.5
	_faceoff_panel.anchor_top = 0.54
	_faceoff_panel.offset_left = -335
	_faceoff_panel.offset_right = 335
	_faceoff_panel.offset_bottom = 148
	_faceoff_panel.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.06, 0.11, 0.20, 0.86), Color(0.45, 0.84, 1.0, 0.85), 20, 3))
	_faceoff_panel.visible = false
	root.add_child(_faceoff_panel)

	var fo_vb := VBoxContainer.new()
	fo_vb.add_theme_constant_override("separation", 8)
	_faceoff_panel.add_child(fo_vb)

	_faceoff_header = Label.new()
	_faceoff_header.text = "FACEOFF DUEL — PICK YOUR MOVE!"
	_faceoff_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_faceoff_header.add_theme_font_size_override("font_size", 15)
	_faceoff_header.add_theme_color_override("font_color", Color(1.0, 0.90, 0.34))
	fo_vb.add_child(_faceoff_header)

	var fo_row := HBoxContainer.new()
	fo_row.add_theme_constant_override("separation", 10)
	fo_row.alignment = BoxContainer.ALIGNMENT_CENTER
	fo_vb.add_child(fo_row)

	var fo_specs := [
		{"title": "DRAW BACK", "desc": "Pass to Teammate", "beats": "Beats TIE-UP", "col": Color(0.24, 0.86, 1.0)},
		{"title": "QUICK WIN", "desc": "Snap Forward", "beats": "Beats DRAW BACK", "col": Color(0.24, 0.90, 0.62)},
		{"title": "TIE-UP", "desc": "Bump & Free Puck", "beats": "Beats QUICK WIN", "col": Color(1.0, 0.44, 0.54)},
	]
	_faceoff_cards.clear()
	_faceoff_card_sbs.clear()
	_faceoff_key_lbls.clear()
	_faceoff_status_lbls.clear()
	for sp in fo_specs:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(0.08, 0.14, 0.24, 0.84)
		csb.border_color = (sp["col"] as Color).darkened(0.25)
		csb.set_border_width_all(2)
		csb.set_corner_radius_all(12)
		csb.content_margin_left = 10
		csb.content_margin_right = 10
		csb.content_margin_top = 6
		csb.content_margin_bottom = 6
		card.add_theme_stylebox_override("panel", csb)
		fo_row.add_child(card)
		_faceoff_cards.append(card)
		_faceoff_card_sbs.append(csb)

		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 2)
		card.add_child(cvb)

		var k_lbl := Label.new()
		k_lbl.text = "[ KEY ]"
		k_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		k_lbl.add_theme_font_size_override("font_size", 12)
		k_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
		cvb.add_child(k_lbl)
		_faceoff_key_lbls.append(k_lbl)

		var t_lbl := Label.new()
		t_lbl.text = str(sp["title"])
		t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t_lbl.add_theme_font_size_override("font_size", 16)
		t_lbl.add_theme_color_override("font_color", sp["col"] as Color)
		cvb.add_child(t_lbl)

		var d_lbl := Label.new()
		d_lbl.text = str(sp["desc"])
		d_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d_lbl.add_theme_font_size_override("font_size", 12)
		d_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98))
		cvb.add_child(d_lbl)

		var b_lbl := Label.new()
		b_lbl.text = str(sp["beats"])
		b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b_lbl.add_theme_font_size_override("font_size", 11)
		b_lbl.add_theme_color_override("font_color", Color(0.62, 0.74, 0.88))
		cvb.add_child(b_lbl)

		var st_lbl := Label.new()
		st_lbl.text = ""
		st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.28))
		cvb.add_child(st_lbl)
		_faceoff_status_lbls.append(st_lbl)

	# BOTTOM-LEFT SPEED INDICATOR
	_speed_box = HBoxContainer.new()
	_speed_box.name = "SpeedIndicator"
	_speed_box.anchor_left = 0.0
	_speed_box.anchor_top = 1.0
	_speed_box.anchor_bottom = 1.0
	_speed_box.offset_left = 24
	_speed_box.offset_top = -64
	_speed_box.offset_right = 210
	_speed_box.offset_bottom = -18
	_speed_box.add_theme_constant_override("separation", 6)
	root.add_child(_speed_box)
	var speed_box := _speed_box

	_speed_lbl = Label.new()
	_speed_lbl.text = "0"
	_speed_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_speed_lbl.add_theme_font_size_override("font_size", 32)
	_speed_lbl.add_theme_color_override("font_color", Color.WHITE)
	_speed_lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.14, 0.26, 0.90))
	_speed_lbl.add_theme_constant_override("outline_size", 6)
	speed_box.add_child(_speed_lbl)

	var speed_unit := Label.new()
	speed_unit.text = "KM/H"
	speed_unit.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	speed_unit.size_flags_vertical = Control.SIZE_SHRINK_END
	speed_unit.add_theme_font_size_override("font_size", 13)
	speed_unit.add_theme_color_override("font_color", Color(0.84, 0.94, 1.0))
	speed_unit.add_theme_color_override("font_outline_color", Color(0.06, 0.14, 0.26, 0.88))
	speed_unit.add_theme_constant_override("outline_size", 4)
	speed_box.add_child(speed_unit)

	# BOTTOM-RIGHT TURBO FIRE DIAL
	_turbo_dial = TurboFireDial.new()
	_turbo_dial.name = "TurboFireDial"
	_turbo_dial.anchor_left = 1.0
	_turbo_dial.anchor_right = 1.0
	_turbo_dial.anchor_top = 1.0
	_turbo_dial.anchor_bottom = 1.0
	_turbo_dial.offset_left = -102
	_turbo_dial.offset_right = -20
	_turbo_dial.offset_top = -102
	_turbo_dial.offset_bottom = -20
	root.add_child(_turbo_dial)

	# REF MODE TRANSPARENT VERTICAL AUTHORITY METER (right side above Turbo dial, tall & out of center view!)
	_ref_meter_holder = VBoxContainer.new()
	_ref_meter_holder.name = "RefAuthorityMeter"
	_ref_meter_holder.anchor_left = 1.0
	_ref_meter_holder.anchor_right = 1.0
	_ref_meter_holder.anchor_top = 1.0
	_ref_meter_holder.anchor_bottom = 1.0
	_ref_meter_holder.offset_left = -106
	_ref_meter_holder.offset_right = -16
	_ref_meter_holder.offset_top = -388
	_ref_meter_holder.offset_bottom = -114
	_ref_meter_holder.add_theme_constant_override("separation", 6)
	_ref_meter_holder.alignment = BoxContainer.ALIGNMENT_END
	_ref_meter_holder.visible = false
	root.add_child(_ref_meter_holder)

	_ref_meter_lbl = Label.new()
	_ref_meter_lbl.text = "AUTH\n0%"
	_ref_meter_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ref_meter_lbl.add_theme_font_size_override("font_size", 12)
	_ref_meter_lbl.add_theme_color_override("font_color", Color(0.84, 0.94, 1.0))
	_ref_meter_lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.12, 0.22, 0.90))
	_ref_meter_lbl.add_theme_constant_override("outline_size", 4)
	_ref_meter_holder.add_child(_ref_meter_lbl)

	var ref_frame := PanelContainer.new()
	ref_frame.name = "RefAuthorityFrame"
	ref_frame.custom_minimum_size = Vector2(22, 224)
	ref_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var ref_frame_sb := StyleBoxFlat.new()
	ref_frame_sb.bg_color = Color(0.08, 0.14, 0.24, 0.36)
	ref_frame_sb.border_color = Color(1.0, 1.0, 1.0, 0.48)
	ref_frame_sb.set_border_width_all(2)
	ref_frame_sb.set_corner_radius_all(8)
	ref_frame_sb.content_margin_left = 2
	ref_frame_sb.content_margin_right = 2
	ref_frame_sb.content_margin_top = 2
	ref_frame_sb.content_margin_bottom = 2
	ref_frame.add_theme_stylebox_override("panel", ref_frame_sb)
	_ref_meter_holder.add_child(ref_frame)

	_ref_meter_bar = ProgressBar.new()
	_ref_meter_bar.name = "RefAuthorityBar"
	_ref_meter_bar.max_value = 100.0
	_ref_meter_bar.value = 0.0
	_ref_meter_bar.show_percentage = false
	_ref_meter_bar.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	_ref_meter_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ref_meter_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rbg := StyleBoxFlat.new()
	rbg.bg_color = Color(0.14, 0.22, 0.34, 0.28)
	rbg.set_corner_radius_all(5)
	_ref_meter_fill_sb = StyleBoxFlat.new()
	_ref_meter_fill_sb.bg_color = Color(0.34, 0.72, 1.0, 0.78)
	_ref_meter_fill_sb.set_corner_radius_all(5)
	_ref_meter_bar.add_theme_stylebox_override("background", rbg)
	_ref_meter_bar.add_theme_stylebox_override("fill", _ref_meter_fill_sb)
	ref_frame.add_child(_ref_meter_bar)

	# 50% manual whistle threshold tick mark
	var whistle_tick := ColorRect.new()
	whistle_tick.color = Color(1.0, 1.0, 1.0, 0.55)
	whistle_tick.anchor_left = 0.0
	whistle_tick.anchor_right = 1.0
	whistle_tick.anchor_top = 0.5
	whistle_tick.anchor_bottom = 0.5
	whistle_tick.offset_top = -1
	whistle_tick.offset_bottom = 1
	_ref_meter_bar.add_child(whistle_tick)

	# Golden cap line at 100% (manual penalty ready)
	var manual_cap := ColorRect.new()
	manual_cap.color = Color(1.0, 0.88, 0.26, 0.85)
	manual_cap.anchor_left = 0.0
	manual_cap.anchor_right = 1.0
	manual_cap.anchor_top = 0.0
	manual_cap.anchor_bottom = 0.0
	manual_cap.offset_top = 0
	manual_cap.offset_bottom = 2
	_ref_meter_bar.add_child(manual_cap)

	# Floating green '+' / red '-' authority delta indicators spawned at the ref's current meter level!
	_ref_auth_delta_fx = AuthorityDeltaOverlay.new()
	_ref_auth_delta_fx.name = "RefAuthorityDeltaOverlay"
	_ref_auth_delta_fx.anchor_left = 0.0
	_ref_auth_delta_fx.anchor_right = 1.0
	_ref_auth_delta_fx.anchor_top = 0.0
	_ref_auth_delta_fx.anchor_bottom = 1.0
	_ref_auth_delta_fx.clip_contents = false
	_ref_auth_delta_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ref_meter_bar.add_child(_ref_auth_delta_fx)

	# Transparent floating ref action prompt (borderless outlined text, no opaque panel box!)
	_ref_prompt_lbl = Label.new()
	_ref_prompt_lbl.name = "RefActionPrompt"
	_ref_prompt_lbl.anchor_left = 0.5
	_ref_prompt_lbl.anchor_right = 0.5
	_ref_prompt_lbl.anchor_top = 1.0
	_ref_prompt_lbl.anchor_bottom = 1.0
	_ref_prompt_lbl.offset_left = -360
	_ref_prompt_lbl.offset_right = 360
	_ref_prompt_lbl.offset_top = -54
	_ref_prompt_lbl.offset_bottom = -22
	_ref_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ref_prompt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ref_prompt_lbl.text = "LMB: Call Seen Penalty / Drop Puck  •  F: Whistle  •  RMB: Manual Penalty (100%)"
	_ref_prompt_lbl.add_theme_font_size_override("font_size", 15)
	_ref_prompt_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	_ref_prompt_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.10, 0.18, 0.92))
	_ref_prompt_lbl.add_theme_constant_override("outline_size", 5)
	_ref_prompt_lbl.visible = false
	root.add_child(_ref_prompt_lbl)

	# INSTANT REPLAY BROADCAST PILL (bottom-center during goal slow-mo replay)
	_replay_pill = PanelContainer.new()
	_replay_pill.name = "InstantReplayPill"
	_replay_pill.anchor_left = 0.5
	_replay_pill.anchor_right = 0.5
	_replay_pill.anchor_top = 1.0
	_replay_pill.anchor_bottom = 1.0
	_replay_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_replay_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_replay_pill.offset_left = 0
	_replay_pill.offset_right = 0
	_replay_pill.offset_top = -84
	_replay_pill.offset_bottom = -24
	var rep_sb := UIStyle.make_panel(Color(0.08, 0.12, 0.22, 0.92), Color(1.0, 0.32, 0.34), 16, 3)
	rep_sb.content_margin_left = 22
	rep_sb.content_margin_right = 22
	rep_sb.content_margin_top = 8
	rep_sb.content_margin_bottom = 8
	_replay_pill.add_theme_stylebox_override("panel", rep_sb)
	_replay_pill.visible = false
	root.add_child(_replay_pill)

	var rep_vb := VBoxContainer.new()
	rep_vb.add_theme_constant_override("separation", 2)
	_replay_pill.add_child(rep_vb)

	_replay_title_lbl = Label.new()
	_replay_title_lbl.text = "●  INSTANT REPLAY"
	_replay_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_replay_title_lbl.add_theme_font_size_override("font_size", 18)
	_replay_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.36, 0.38))
	rep_vb.add_child(_replay_title_lbl)

	_replay_sub_lbl = Label.new()
	_replay_sub_lbl.text = "[SPACE / ENTER] SKIP"
	_replay_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_replay_sub_lbl.add_theme_font_size_override("font_size", 12)
	_replay_sub_lbl.add_theme_color_override("font_color", Color(0.86, 0.94, 1.0))
	rep_vb.add_child(_replay_sub_lbl)

	# LIVE STOPPAGE FACEOFF SETUP PILL (shows target faceoff spot & claimed position for skaters!)
	_setup_pill = PanelContainer.new()
	_setup_pill.name = "StoppageSetupPill"
	_setup_pill.anchor_left = 0.5
	_setup_pill.anchor_right = 0.5
	_setup_pill.anchor_top = 1.0
	_setup_pill.anchor_bottom = 1.0
	_setup_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_setup_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_setup_pill.offset_left = 0
	_setup_pill.offset_right = 0
	_setup_pill.offset_top = -104
	_setup_pill.offset_bottom = -64
	var set_sb := UIStyle.make_panel(Color(0.08, 0.14, 0.24, 0.90), Color(0.30, 0.90, 1.0), 14, 2)
	set_sb.content_margin_left = 18
	set_sb.content_margin_right = 18
	set_sb.content_margin_top = 6
	set_sb.content_margin_bottom = 6
	_setup_pill.add_theme_stylebox_override("panel", set_sb)
	_setup_pill.visible = false
	root.add_child(_setup_pill)

	_setup_lbl = Label.new()
	_setup_lbl.name = "StoppageSetupLabel"
	_setup_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_setup_lbl.add_theme_font_size_override("font_size", 14)
	_setup_lbl.add_theme_color_override("font_color", Color(0.30, 0.94, 1.0))
	_setup_pill.add_child(_setup_lbl)

	# GOAL CELEBRATION OPTIONS BAR (basic team cellies + over-the-top scorer exclusives!)
	_celly_bar = PanelContainer.new()
	_celly_bar.name = "CelebrationActionBar"
	_celly_bar.anchor_left = 0.5
	_celly_bar.anchor_right = 0.5
	_celly_bar.anchor_top = 1.0
	_celly_bar.anchor_bottom = 1.0
	_celly_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_celly_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_celly_bar.offset_left = 0
	_celly_bar.offset_right = 0
	_celly_bar.offset_top = -94
	_celly_bar.offset_bottom = -20
	_celly_bar_sb = UIStyle.make_panel(Color(0.06, 0.11, 0.20, 0.90), Color(1.0, 0.84, 0.24), 16, 3)
	_celly_bar_sb.content_margin_left = 22
	_celly_bar_sb.content_margin_right = 22
	_celly_bar_sb.content_margin_top = 8
	_celly_bar_sb.content_margin_bottom = 8
	_celly_bar.add_theme_stylebox_override("panel", _celly_bar_sb)
	_celly_bar.visible = false
	root.add_child(_celly_bar)

	var celly_vb := VBoxContainer.new()
	celly_vb.add_theme_constant_override("separation", 3)
	_celly_bar.add_child(celly_vb)

	_celly_hdr_lbl = Label.new()
	_celly_hdr_lbl.name = "CelebrationHeaderLabel"
	_celly_hdr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_celly_hdr_lbl.add_theme_font_size_override("font_size", 14)
	celly_vb.add_child(_celly_hdr_lbl)

	_celly_opts_lbl = Label.new()
	_celly_opts_lbl.name = "CelebrationOptionsLabel"
	_celly_opts_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_celly_opts_lbl.add_theme_font_size_override("font_size", 12)
	_celly_opts_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	celly_vb.add_child(_celly_opts_lbl)

	# PRACTICE DRILL ON-SCREEN TIP PILL (shown subtly below top scoreboard during Practice drills!)
	_practice_tip_pill = PanelContainer.new()
	_practice_tip_pill.name = "PracticeTipPill"
	_practice_tip_pill.anchor_left = 0.5
	_practice_tip_pill.anchor_right = 0.5
	_practice_tip_pill.anchor_top = 0.0
	_practice_tip_pill.anchor_bottom = 0.0
	_practice_tip_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_practice_tip_pill.offset_left = 0
	_practice_tip_pill.offset_right = 0
	_practice_tip_pill.offset_top = 62
	_practice_tip_pill.offset_bottom = 86
	var ptip_sb := UIStyle.make_panel(Color(0.08, 0.14, 0.24, 0.80), Color(1.0, 0.78, 0.24, 0.75), 12, 2)
	ptip_sb.content_margin_left = 14
	ptip_sb.content_margin_right = 14
	ptip_sb.content_margin_top = 3
	ptip_sb.content_margin_bottom = 3
	_practice_tip_pill.add_theme_stylebox_override("panel", ptip_sb)
	_practice_tip_pill.visible = false
	root.add_child(_practice_tip_pill)

	_practice_tip_lbl = Label.new()
	_practice_tip_lbl.name = "PracticeTipLabel"
	_practice_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_practice_tip_lbl.add_theme_font_size_override("font_size", 12)
	_practice_tip_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	_practice_tip_pill.add_child(_practice_tip_lbl)

	# SPECTATOR CAMERA MODE DOCK (bottom-center broadcast strip when spectating!)
	_spec_bar = PanelContainer.new()
	_spec_bar.name = "SpectatorCameraDock"
	_spec_bar.anchor_left = 0.5
	_spec_bar.anchor_right = 0.5
	_spec_bar.anchor_top = 1.0
	_spec_bar.anchor_bottom = 1.0
	_spec_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_spec_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_spec_bar.offset_left = 0
	_spec_bar.offset_right = 0
	_spec_bar.offset_top = -82
	_spec_bar.offset_bottom = -16
	_spec_bar_sb = UIStyle.make_panel(Color(0.06, 0.11, 0.20, 0.88), Color(0.28, 0.88, 1.0), 16, 3)
	_spec_bar_sb.content_margin_left = 22
	_spec_bar_sb.content_margin_right = 22
	_spec_bar_sb.content_margin_top = 8
	_spec_bar_sb.content_margin_bottom = 8
	_spec_bar.add_theme_stylebox_override("panel", _spec_bar_sb)
	_spec_bar.visible = false
	root.add_child(_spec_bar)

	var spec_vb := VBoxContainer.new()
	spec_vb.add_theme_constant_override("separation", 3)
	_spec_bar.add_child(spec_vb)

	_spec_mode_lbl = Label.new()
	_spec_mode_lbl.name = "SpectatorModeLabel"
	_spec_mode_lbl.text = "SPECTATOR  •  BROADCAST VIEW"
	_spec_mode_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spec_mode_lbl.add_theme_font_size_override("font_size", 16)
	_spec_mode_lbl.add_theme_color_override("font_color", Color(0.28, 0.92, 1.0))
	spec_vb.add_child(_spec_mode_lbl)

	_spec_hint_lbl = Label.new()
	_spec_hint_lbl.name = "SpectatorHintLabel"
	_spec_hint_lbl.text = "[1] Broadcast  [2] Free Cam  [3] 3rd Person  [4] 1st Person  [5] Top-Down  •  [C] Cycle"
	_spec_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spec_hint_lbl.add_theme_font_size_override("font_size", 12)
	_spec_hint_lbl.add_theme_color_override("font_color", Color(0.86, 0.93, 1.0))
	spec_vb.add_child(_spec_hint_lbl)

	# Ensure NO non-interactive HUD widget (especially the center crosshair!) intercepts captured mouse events
	_set_mouse_ignore_recursive(root)


func _build_intro_overlay() -> void:
	_overlays.build_intro_overlay()

func _build_pause_menu() -> void:
	_overlays.build_pause_menu()

func _build_settings_overlay() -> void:
	_overlays.build_settings_overlay()

func _build_help_overlay() -> void:
	_overlays.build_help_overlay()

func _build_game_over_overlay() -> void:
	_overlays.build_game_over_overlay()