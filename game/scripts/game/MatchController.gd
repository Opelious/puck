extends Node3D
class_name MatchController

signal return_to_lobby_requested()
signal return_to_menu_requested()

enum Phase { COUNTDOWN, PLAYING, GOAL_CELEBRATION, GAME_OVER, STOPPAGE, INTRO }
enum FaceoffMove { NONE = 0, DRAW_BACK = 1, QUICK_WIN = 2, TIE_UP = 3 }
enum StoppageStage { NONE = 0, RETRIEVE_PUCK = 1, BRING_TO_DOT = 2, LINEUP_WAIT = 3, MANUAL_CALL_SELECT = 4 }
enum SpectatorView { BROADCAST = 0, FREE_CAM = 1, PLAYER_THIRD = 2, PLAYER_FIRST = 3, TOP_DOWN = 4 }

const INTRO_ESTABLISH_END := 2.8
const INTRO_REF_END := 5.8
const INTRO_AWAY_END := 9.0
const INTRO_HOME_END := 12.4

const FACEOFF_MOVE_NAMES := ["NONE", "DRAW BACK", "QUICK WIN", "TIE-UP"]
const PENALTY_DURATION := 18.0
const REF_DROP_DEADLINE := 4.5
const REF_DROP_MIN_HOLD := 0.35
const REF_STOPPAGE_DEADLINE := 3.0
const REF_SEEN_CALL_DEADLINE := 3.5
const REF_BLIND_GUESS_DEADLINE := 1.85
const REF_BAD_CALL_SLOW_DURATION := 12.0
const REF_BAD_CALL_GAIN_MULT := 0.25
const REF_CONFIDENCE_BOOST_COST := 0.12
const REF_CONFIDENCE_BOOST_BONUS := 0.35
const MANUAL_PENALTY_IDS := ["TRIPPING", "INTERFERENCE", "BOARDING", "GOALIE INTERFERENCE", "ABUSE OF OFFICIAL", "REF'S DISCRETION"]
const MANUAL_PENALTY_COSTS := [0.65, 0.60, 0.75, 0.80, 0.55, 0.95]
const MANUAL_PENALTY_MIN_COST := 0.55
const REF_FAST_REGEN_DURATION := 12.0
const REF_FAST_REGEN_MULT := 2.6
const REF_MANUAL_WHISTLE_HOLD := 1.0 # Hold F for 1 second to raise whistle to mouth & prevent misclicks!
const REF_TWO_REF_REGEN_MULT := 0.50 # Halved authority regen in 2-Ref 5v5 games — both refs must stay sharp!
const TEAM_PRESSURE_MAX_TURBO_BONUS := 0.35 # Up to 1.35x faster turbo regen at full sustained team pressure (relieved on goal!)
const TEAM_PRESSURE_PASS_GAIN := 0.14
const TEAM_PRESSURE_SHOT_GAIN := 0.12
const TEAM_PRESSURE_OZONE_RATE := 0.048
const TEAM_PRESSURE_FACEOFF_GAIN := 0.10
const TEAM_PRESSURE_CHECK_GAIN := 0.08
const TEAM_PRESSURE_DECAY_IDLE := 0.025
const TEAM_PRESSURE_DECAY_OPPONENT := 0.060
const FACEOFF_FALL_DURATION := 0.34
const REPLAY_SAMPLE_INTERVAL := 0.033 # 30 Hz ring buffer
const REPLAY_MAX_FRAMES := 96 # ~3.2s of history
const REPLAY_CELEB_LEAD := 2.6 # Live celebration before broadcast replay cuts in (spectators only!)
const GOAL_CELEB_DURATION := 4.4 # Dedicated team + scorer goal celebration window
const STOPPAGE_REF_RETRIEVE_TIMEOUT := 9.5
const STOPPAGE_REF_SETUP_TIMEOUT := 10.5
const STOPPAGE_MANUAL_CALL_TIMEOUT := 9.0 # Post-manual-whistle window for the ref to find & confirm the exact player to penalize!
const STOPPAGE_AI_TIMEOUT := 7.0
const STOPPAGE_LINEUP_GRACE := 4.5
const FACEOFF_CIRCLE_RADIUS := 4.5 # Matches painted faceoff circles (non-centermen must stay outside!)
const REF_AUTH_FACEOFF_WARN := 0.35 # 35% Authority: Official Faceoff Warning / Wave-Out (NHL Rule 76.4)
const REF_AUTH_FACEOFF_MINOR_WARNED := 0.65 # 65% Authority: 2-Min Minor on a warned team's 2nd violation (Rule 76.6)
const REF_AUTH_FACEOFF_MINOR_BLATANT := 0.85 # 85% Authority: Immediate 2-Min Minor on blatant offside / circle encroachment
const REF_AUTH_FACEOFF_MINOR_COST := 0.45 # Keeps high-authority refs commanding the game without draining to 0%
const FACEOFF_DELAY_AUTH_RATE := 0.24 # Authority climb/sec while skaters violate faceoff alignment
const FACEOFF_DELAY_AI_WARNING := 2.4 # Brief warning window before AI ref escalates
const FACEOFF_DELAY_REF_SAFETY_CAP := 14.0 # Prevents stalling forever if ref takes no action
const REF_TIMEOUT_FADE_OUT := 0.55
const REF_TIMEOUT_FADE_HOLD := 0.24
const REF_TIMEOUT_FADE_IN := 0.55
const FACEOFF_SLOT_OFFSETS := [
	Vector2(0.0, 1.7),   # Slot 0: Centerman (takes the faceoff!)
	Vector2(-4.4, 3.8),  # Slot 1: Left Wing
	Vector2(4.4, 3.8),   # Slot 2: Right Wing
	Vector2(-3.2, 6.8),  # Slot 3: Left Defense
	Vector2(3.2, 6.8),   # Slot 4: Right Defense
]

const RefereeScript := preload("res://scripts/game/RefereeController.gd")
const VRRigScript := preload("res://scripts/game/VRRig.gd")
const TrainingGuideWindowScript := preload("res://scripts/ui/TrainingGuideWindow.gd")
const TrainingManagerScript := preload("res://scripts/game/TrainingManager.gd")
const MatchPracticeControllerScript := preload("res://scripts/game/MatchPracticeController.gd")
const MatchOfficiatingControllerScript := preload("res://scripts/game/MatchOfficiatingController.gd")
const MatchRefModeControllerScript := preload("res://scripts/game/MatchRefModeController.gd")
const MatchReplayControllerScript := preload("res://scripts/game/MatchReplayController.gd")
const MatchStoppageControllerScript := preload("res://scripts/game/MatchStoppageController.gd")
const MatchIntroControllerScript := preload("res://scripts/game/MatchIntroController.gd")
const MatchSpectatorControllerScript := preload("res://scripts/game/MatchSpectatorController.gd")

var _practice_ctrl: RefCounted
var _officiating_ctrl: RefCounted
var _ref_mode_ctrl: RefCounted
var _replay_ctrl: RefCounted
var _stoppage_ctrl: RefCounted
var _intro_ctrl: RefCounted
var _spectator_ctrl: RefCounted

var arena: ArenaBuilder
var puck: PuckController
var referee: Node3D = null
var partner_referee: Node3D = null # Second referee in 5v5 2-Ref games!
var referees: Array[Node3D] = [] # [Lead Ref] or [Lead Ref, Back Ref]
var hud: Node = null
var practice_targets: PracticeTargets = null
var skaters: Dictionary = {} # player_id -> PlayerController
var _skaters_cache: Array = [] # Cached skater array rebuilt on roster spawn (avoids per-frame .values() allocs)
var local_player: PlayerController = null
var spectator_camera: Camera3D = null
var _spectator_listener: AudioListener3D = null
var replay_camera: Camera3D = null
var intro_camera: Camera3D = null
var vr_rig: Node3D = null
var _vr_prev_dom_trig: bool = false
var _vr_prev_off_grip: bool = false
var _vr_ref_trig_just: bool = false
var _vr_ref_whistle_just: bool = false
var _vr_ref_whistle_held: bool = false
var _vr_ref_grip_just: bool = false

var is_spectator: bool = false
var spectator_view: int = SpectatorView.BROADCAST
var _spec_target_idx: int = 0
var _spec_free_pos: Vector3 = Vector3(14.0, 7.5, 16.0)
var _spec_free_yaw: float = 0.65
var _spec_free_pitch: float = -0.32
var _spec_broadcast_look: Vector3 = Vector3.ZERO
var _spec_topdown_focus: Vector3 = Vector3.ZERO
var _spec_fp_hidden_node: Node3D = null

var _intro_active: bool = false
var _intro_elapsed: float = 0.0
var _intro_stage: int = -1
var _intro_targets: Dictionary = {} # node_id -> {"start": Vector3, "end": Vector3, "team": int, "yaw": float, "hopped": bool, "node": Node3D}
var _last_skate_pos: Dictionary = {} # node_id -> Vector3

var match_stats: Dictionary = {} # player_id -> stats dict (G, A, SOG, HIT, SV, FO, PIM)
var ref_stats: Dictionary = {} # Ref Mode report card counters
var _save_stat_cd: Dictionary = {} # goalie_id -> cooldown timestamp (ms)

# Lightweight ring-buffer Instant Goal Replay (slow-mo final shot camera!)
var _replay_frames: Array[Dictionary] = []
var _replay_sample_accum: float = 0.0
var _replay_active: bool = false
var _replay_pending: bool = false
var _replay_clip: Array[Dictionary] = []
var _replay_cursor: float = 0.0
var _replay_goal_pos: Vector3 = Vector3.ZERO
var _replay_scorer_text: String = ""
var _replay_saved_puck_pos: Vector3 = Vector3.ZERO
var _replay_orbit_angle: float = 0.0

var phase: int = Phase.COUNTDOWN
var blue_score: int = 0
var coral_score: int = 0
var time_remaining: float = 240.0
var is_overtime: bool = false
var is_free_skate: bool = false
var is_training_mode: bool = false
var training_manager: Node = null
var training_guide: CanvasLayer = null
var is_ref_mode: bool = false
var ref_enabled: bool = true
var penalties_enabled: bool = true
var active_team_size: int = 3 # Default 3v3 skaters per team (1..5; 5v5 unlocks 2-ref crew & 14 active players!)
var is_two_ref_mode: bool = false
var local_ref_idx: int = 0
var active_ref_behavior: String = "balanced"
var active_ref_profile: Dictionary = {}
var solo_role: String = "skater" # "skater", "goalie", "referee"
var practice_drill: String = "target_sniping"
var practice_as_goalie: bool = false
var practice_shooter_bot: bool = false

var penalty_box_timers: Dictionary = {} # player_id -> {"timer": float, "team": int, "reason": String, "name": String}
var ref_manual_meter: float = 0.0 # Starts at 0; fills via good calls, live warnings & good vantage positioning!
var ref_bad_call_timer: float = 0.0 # > 0 slows authority charge & gains after bad calls
var ref_in_traffic: bool = false # True when ref is standing in the middle of play (slows authority charge)
var ref_warn_heat: float = 0.0 # Rises when issuing live warnings too frequently; decays over live play
var ref_pen_heat: float = 0.0 # Rises when calling penalties too frequently (whistle-happy); decays over live play
var ref_consec_warns: int = 0 # Consecutive warnings without a penalty (reduces warning punch)
var ref_consec_pens: int = 0 # Consecutive penalties without a warning/flow (reduces penalty punch)
var _skater_live_warnings: Dictionary = {} # player_id -> remaining seconds of recent warning memory
var _ref_check_burst_team: int = -1 # Collusion tracking: team that checked the ref and triggered an authority burst
var _ref_check_burst_amount: float = 0.0
var _ref_check_burst_timer: float = 0.0
var _ref_check_team_hits: Dictionary = {} # team_id -> {"count": int, "timer": float} diminishing returns against ref-hit farming
var ref_collusion_strikes: int = 0 # 1 = authority stunted until 3 clean calls; 2+ = authority permanently revoked!
var ref_collusion_stunted: bool = false
var ref_collusion_recover_calls: int = 0
var ref_authority_revoked: bool = false
var ref_team_penalties_called: Dictionary = {0: 0, 1: 0}
var ref_team_infractions_ignored: Dictionary = {0: 0, 1: 0}
var ref_bias_score: float = 0.0 # Climbs when calling penalties on one team while letting the other team's infractions slide!
var ref_favored_team: int = -1
var ref_fast_regen_timer: float = 0.0 # Brief fast authority regen after a VALID manual Penalty Wheel call!
# 2-Referee Crew Non-Interference Call Lock & Individual + Shared Unit Authority System
var active_call_ref_idx: int = -1 # -1 = none; 0 or 1 = ref currently making a call (other ref CANNOT interfere!)
var active_call_kind: String = ""
var active_call_lock_timer: float = 0.0
var ref_authority_states: Dictionary = {} # ref_idx (0/1) -> {"meter", "regen_mult", "decay_rate", "bad_call_timer", "fast_regen_timer", "in_traffic", "good_calls", "bad_calls", "peak_authority"}
var ref_unit_credibility: float = 1.0 # Shared officiating unit credibility (0.30..1.25) — bad calls by EITHER ref hurt BOTH!
var ref_unit_regen_mult: float = 1.0
var ref_unit_decay_rate: float = 0.0
var _ai_partner_call_cd: float = 0.0
var _ai_ref_recent_call_cd: float = 0.0 # Game-management cooldown so AI refs don't spam back-to-back marginal calls
# Behind-the-scenes Per-Team Sustained Pressure (good passes/shots/O-zone play -> slightly faster turbo regen; relieved on goal!)
var team_pressure: Dictionary = {GameConfig.TEAM_BLUE: 0.0, GameConfig.TEAM_CORAL: 0.0}
var _recent_unseen_infractions: Array[Dictionary] = [] # Hidden ground-truth buffer to validate manual wheel calls (invisible to ref!)
var _seen_infraction_kd_extended: bool = false
var _ref_whistle_hold_timer: float = 0.0
var _ref_whistle_holding: bool = false
var _penalty_wheel_open: bool = false
var _penalty_wheel_click_mode: bool = false # True when opened via LMB in MANUAL_CALL_SELECT (LMB confirms, RMB/Esc cancels!)
var _penalty_wheel_target: PlayerController = null
var _penalty_wheel_vec: Vector2 = Vector2.ZERO
var _penalty_wheel_idx: int = -1
var _manual_whistle_puck_pos: Vector3 = Vector3.ZERO
var _seen_infraction: Dictionary = {} # {"type", "offender", "victim_name", "timer", "max_timer", "clean_seen", "boosted"}
var _ref_stoppage_pending: bool = false
var _ref_stoppage_reason: String = ""
var _ref_stoppage_pos: Vector3 = Vector3.ZERO
var _ref_stoppage_timer: float = 0.0

var _phase_timer: float = 2.2
var _faceoff_dropping: bool = false
var _faceoff_drop_timer: float = 0.0
var _faceoff_drop_elapsed: float = 0.0
var _ref_drop_elapsed: float = 0.0
var _last_period_tick_sec: int = 99
var _last_scoring_team: int = -1
var _last_scorer_id: int = -1
var _last_goal_pos: Vector3 = Vector3.ZERO
var _bot_celly_timer: float = 0.0
var _bot_scorer_celly_done: bool = false
var _live_faceoff_continuous: bool = false
var _ref_fade_active: bool = false
var _ref_fade_stage: int = 0 # 0 = none, 1 = fade_out, 2 = hold_black, 3 = fade_in
var _ref_fade_timer: float = 0.0
var _ref_fade_spot: Vector3 = Vector3.ZERO
var _ref_fade_label: String = "CENTER ICE"
var _ref_fade_caption: String = ""
var _ref_puck_sight_quality: float = 1.0
var _ref_puck_sight_blocked: bool = false
var _net_send_accum: float = 0.0
var _returning_to_lobby: bool = false
var _is_paused: bool = false
var _world_paused: bool = false
var _window_focused: bool = true
var _current_faceoff_spot: Vector3 = Vector3.ZERO
var _current_faceoff_label: String = "CENTER ICE"
var _pending_faceoff_spot: Vector3 = Vector3.ZERO
var _pending_faceoff_label: String = "CENTER ICE"
var stoppage_stage: int = StoppageStage.NONE
var _stoppage_puck_pos: Vector3 = Vector3.ZERO
var _stoppage_puck_frozen: bool = false
var _stoppage_timer: float = 0.0
var _stoppage_lineup_timer: float = 0.0
var _faceoff_delay_active: bool = false
var _faceoff_delay_timer: float = 0.0
var _faceoff_unready_skaters: Array = []
var _faceoff_cherry_pickers: Array = []
var _faceoff_violations: Dictionary = {} # player_id -> {"kind", "label", "severe"}
var _faceoff_warnings: Dictionary = {0: 0, 1: 0} # Per-team faceoff warnings for current draw (NHL Rule 76.6)
var _bot_faceoff_slot_cache: Dictionary = {} # player_id -> assigned faceoff slot index (prevents per-frame slot thrashing!)
var _faceoff_slot_cache_spot: Vector3 = Vector3(9999.0, 0.0, 9999.0)
var _faceoff_ready_count: int = 0
var _faceoff_total_count: int = 0
var _stoppage_chosen_spot: Vector3 = Vector3.ZERO
var _stoppage_chosen_label: String = "CENTER ICE"
var _stoppage_local_slot: int = 0 # 0 = Center (taking draw), > 0 = Wing/D
var _setup_ring_mesh: MeshInstance3D = null
var _dot_ring_meshes: Array[MeshInstance3D] = []
var _faceoff_blue_center: PlayerController = null
var _faceoff_coral_center: PlayerController = null
var _faceoff_picks: Dictionary = {0: FaceoffMove.NONE, 1: FaceoffMove.NONE}
var _faceoff_pick_times: Dictionary = {0: 99.0, 1: 99.0}
var _faceoff_pick_on_drop: Dictionary = {0: false, 1: false}
var _local_faceoff_move: int = FaceoffMove.NONE
var _stuck_net_timer: float = 0.0
var _stick_clatter_cd: float = 0.0
var _ambient_oneshot_timer: float = 3.6
var _ambient_organ_timer: float = 16.0
var _shooter_bot: PlayerController = null
var _feeder_bot: PlayerController = null
var _drill_shot_live: bool = false
var _drill_shot_timer: float = 0.0
var _faceoff_lab_reset_timer: float = -1.0
var _faceoff_lab_spot_idx: int = 0
var _breakaway_reset_timer: float = -1.0
var _breakaway_save_counted: bool = false

const BOT_NAMES := [
	"Bloop", "Ziggy", "Mochi", "Fizz", "Pebble", "Waffle", "Pip", "Noodle", "Doodle", "Gummy",
	"Spike", "Tank", "Dash", "Breeze", "Slick", "Spark"
]

const BOT_ARCHETYPE_NAMES := {
	BotAI.Archetype.AGGRESSIVE: ["Spike", "Bruiser", "Chomp", "Banger", "Rumble"],
	BotAI.Archetype.DEFENSIVE: ["Tank", "Wall", "Anchor", "Bumper", "Pebble"],
	BotAI.Archetype.PASSIVE: ["Mochi", "Breeze", "Noodle", "Puff", "Gummy"],
	BotAI.Archetype.PLAYMAKER: ["Ziggy", "Slick", "Doodle", "Waffle", "Pip"],
	BotAI.Archetype.SNIPER: ["Fizz", "Spark", "Zip", "Laser", "Snipe"],
	BotAI.Archetype.TWO_WAY: ["Bloop", "Dash", "Flip", "Scout", "Chip"],
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_practice_ctrl = MatchPracticeControllerScript.new(self)
	_officiating_ctrl = MatchOfficiatingControllerScript.new(self)
	_ref_mode_ctrl = MatchRefModeControllerScript.new(self)
	_replay_ctrl = MatchReplayControllerScript.new(self)
	_stoppage_ctrl = MatchStoppageControllerScript.new(self)
	_intro_ctrl = MatchIntroControllerScript.new(self)
	_spectator_ctrl = MatchSpectatorControllerScript.new(self)

	arena = ArenaBuilder.new()
	arena.name = "Arena"
	arena.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(arena)
	arena.goal_entered.connect(_on_goal_entered)
	arena.glass_shattered.connect(_on_glass_shattered)

	puck = PuckController.new()
	puck.name = "Puck"
	puck.process_mode = Node.PROCESS_MODE_PAUSABLE
	puck.is_authoritative = NetworkManager.is_host
	add_child(puck)
	puck.referee_hit_by_puck.connect(_on_referee_hit_by_puck)
	puck.pass_completed.connect(_on_puck_pass_completed)

	spectator_camera = Camera3D.new()
	spectator_camera.name = "SpectatorCamera"
	spectator_camera.fov = 58.0
	add_child(spectator_camera)
	spectator_camera.look_at_from_position(Vector3(18.8, 11.8, 0.0), Vector3(0.0, 1.0, 0.0), Vector3.UP)

	_spectator_listener = AudioListener3D.new()
	_spectator_listener.name = "SpectatorAudioListener3D"
	spectator_camera.add_child(_spectator_listener)

	replay_camera = Camera3D.new()
	replay_camera.name = "ReplayCamera"
	replay_camera.fov = 58.0
	add_child(replay_camera)

	intro_camera = Camera3D.new()
	intro_camera.name = "IntroCamera"
	intro_camera.fov = 56.0
	add_child(intro_camera)

	_build_stoppage_setup_markers()

	var hud_script: GDScript = load("res://scripts/ui/MatchHUD.gd")
	hud = hud_script.new()
	hud.name = "MatchHUD"
	add_child(hud)
	hud.resume_requested.connect(_resume_game)
	hud.rematch_requested.connect(_request_rematch)
	hud.lobby_requested.connect(func() -> void:
		if NetworkManager.is_online and not NetworkManager.is_host:
			return
		if _returning_to_lobby:
			return
		_returning_to_lobby = true
		_set_mouse_captured(false)
		return_to_lobby_requested.emit()
	)
	hud.menu_requested.connect(func() -> void:
		_set_mouse_captured(false)
		return_to_menu_requested.emit()
	)
	hud.toggle_practice_goalie_requested.connect(toggle_practice_goalie)
	hud.toggle_practice_shooter_requested.connect(toggle_practice_shooter_bot)
	hud.select_practice_drill_requested.connect(set_practice_drill)
	hud.reset_practice_rep_requested.connect(reset_practice_rep)
	hud.toggle_global_pause_requested.connect(_toggle_global_pause)
	hud.switch_role_requested.connect(_on_hud_switch_role_requested)
	hud.host_assign_ref_requested.connect(_on_hud_host_assign_ref_requested)
	hud.host_toggle_midgame_join_requested.connect(_on_hud_host_toggle_midgame_join)
	hud.host_toggle_open_ref_requested.connect(_on_hud_host_toggle_open_ref)

	NetworkManager.relay_message.connect(_on_relay_message)
	NetworkManager.room_updated.connect(_on_room_updated)

	var mode_str := str(GameConfig.match_settings.get("mode", "quick"))
	is_training_mode = (mode_str == "training")
	is_free_skate = (mode_str == "free_skate" or mode_str == "practice")
	solo_role = str(GameConfig.match_settings.get("solo_role", "skater"))
	practice_drill = str(GameConfig.match_settings.get("practice_drill", "target_sniping"))
	if is_free_skate:
		practice_as_goalie = (practice_drill == "goalie_drill")
		practice_shooter_bot = (practice_drill == "goalie_drill")
	else:
		practice_as_goalie = false
		practice_shooter_bot = false

	var local_entry := NetworkManager.get_local_player_entry()
	is_ref_mode = (mode_str == "ref_mode") \
		or (is_free_skate and practice_drill == "ref_practice") \
		or (not is_free_skate and not NetworkManager.is_online and solo_role == "referee") \
		or (int(local_entry.get("team", -1)) == GameConfig.TEAM_REFEREE)
	is_spectator = (not is_free_skate) and (not is_ref_mode) and (
		mode_str == "spectate"
		or (not NetworkManager.is_online and solo_role == "spectator")
		or int(local_entry.get("team", -1)) == GameConfig.TEAM_SPECTATOR
	)
	if is_free_skate:
		ref_enabled = (practice_drill == "faceoff_lab" or practice_drill == "ref_practice")
		penalties_enabled = (practice_drill == "ref_practice")
	else:
		# Referee is ALWAYS present in every match to call stoppages & run faceoffs; host toggles whether Rules/Penalties are enforced!
		ref_enabled = true
		penalties_enabled = is_ref_mode or bool(GameConfig.match_settings.get("penalties", true))
	_resolve_active_ref_behavior()
	time_remaining = float(GameConfig.match_settings.get("match_minutes", 4)) * 60.0
	_last_period_tick_sec = 99
	_last_scorer_id = -1
	_live_faceoff_continuous = false
	_ref_fade_active = false
	_ref_fade_stage = 0
	if hud != null:
		hud.set_screen_fade(0.0)
	penalty_box_timers.clear()
	ref_manual_meter = 0.0
	ref_bad_call_timer = 0.0
	ref_warn_heat = 0.0
	ref_pen_heat = 0.0
	ref_consec_warns = 0
	ref_consec_pens = 0
	_skater_live_warnings.clear()
	_ref_check_burst_team = -1
	_ref_check_burst_amount = 0.0
	_ref_check_burst_timer = 0.0
	_ref_check_team_hits.clear()
	ref_collusion_strikes = 0
	ref_collusion_stunted = false
	ref_collusion_recover_calls = 0
	ref_authority_revoked = false
	ref_team_penalties_called = {GameConfig.TEAM_BLUE: 0, GameConfig.TEAM_CORAL: 0}
	ref_team_infractions_ignored = {GameConfig.TEAM_BLUE: 0, GameConfig.TEAM_CORAL: 0}
	ref_bias_score = 0.0
	ref_favored_team = -1
	ref_fast_regen_timer = 0.0
	_init_ref_authority_states()
	relieve_all_team_pressure()
	_recent_unseen_infractions.clear()
	_seen_infraction_kd_extended = false
	_ref_whistle_hold_timer = 0.0
	_ref_whistle_holding = false
	close_manual_penalty_wheel()
	_seen_infraction.clear()
	_ref_stoppage_pending = false
	_faceoff_lab_reset_timer = -1.0
	_faceoff_lab_spot_idx = 0
	_breakaway_reset_timer = -1.0
	_reset_match_stats()
	_replay_frames.clear()
	_replay_active = false
	_replay_pending = false
	_sync_practice_scene_nodes()
	if is_training_mode:
		_mount_training_mode()
	else:
		_spawn_roster()
		if XRManager.is_vr_active():
			_setup_vr_match_rig()
		var late_joining_client := NetworkManager.is_online and NetworkManager.room_in_match and not NetworkManager.is_host
		var play_intro := (not is_free_skate) and (not late_joining_client) and (DisplayServer.get_name() != "headless") and (not bool(GameConfig.match_settings.get("skip_intro", false)))
		if play_intro:
			start_match_intro()
		else:
			_start_faceoff()
	if hud != null:
		hud.set_free_skate_options(is_free_skate, practice_as_goalie, practice_shooter_bot, practice_drill)
		hud.refresh_live_session_panel()
	if is_free_skate:
		_show_practice_drill_banner()
	_sync_pause_state()
	_window_focused = DisplayServer.get_name() == "headless" or DisplayServer.window_is_focused()
	var win := get_window()
	if win != null:
		if not win.focus_entered.is_connected(_on_window_focus_entered):
			win.focus_entered.connect(_on_window_focus_entered)
		if not win.focus_exited.is_connected(_on_window_focus_exited):
			win.focus_exited.connect(_on_window_focus_exited)
	if not is_training_mode:
		_set_mouse_captured(true)
		call_deferred("_set_mouse_captured", true)
	if not is_free_skate and not is_training_mode:
		VoiceChatManager.register_world_context(
			Callable(self, "_resolve_voice_peer_position"),
			is_spectator,
			phase == Phase.PLAYING
		)
	else:
		VoiceChatManager.clear_world_context()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_on_window_focus_exited()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_on_window_focus_entered()


func _on_window_focus_exited() -> void:
	_window_focused = false
	GameConfig.release_held_actions()
	_set_mouse_captured(false)


func _on_window_focus_entered() -> void:
	_window_focused = true
	if not _is_paused and phase != Phase.GAME_OVER and not GameConfig.using_controller:
		call_deferred("_set_mouse_captured", true)


func _exit_tree() -> void:
	if NetworkManager.relay_message.is_connected(_on_relay_message):
		NetworkManager.relay_message.disconnect(_on_relay_message)
	if NetworkManager.room_updated.is_connected(_on_room_updated):
		NetworkManager.room_updated.disconnect(_on_room_updated)
	VoiceChatManager.clear_world_context()
	SoundSynth.stop_arena_ambience()
	if get_tree() != null:
		get_tree().paused = false
	var win := get_window()
	if win != null:
		if win.focus_entered.is_connected(_on_window_focus_entered):
			win.focus_entered.disconnect(_on_window_focus_entered)
		if win.focus_exited.is_connected(_on_window_focus_exited):
			win.focus_exited.disconnect(_on_window_focus_exited)
	_set_mouse_captured(false)


func is_simulation_paused() -> bool:
	return (_is_paused and not NetworkManager.is_online) or _world_paused


func _sync_voice_match_state() -> void:
	if is_free_skate or is_training_mode:
		return
	var spatial_on := (phase != Phase.GAME_OVER)
	var live_play := (phase == Phase.PLAYING)
	VoiceChatManager.set_match_voice_state(spatial_on, is_spectator, live_play)


func _resolve_voice_peer_position(peer_id: int) -> Variant:
	if skaters.has(peer_id):
		var s: Node3D = skaters[peer_id] as Node3D
		if s != null and is_instance_valid(s):
			return s.global_position + Vector3(0.0, 1.55, 0.0)
	for r in referees:
		if r != null and is_instance_valid(r) and int(r.get("ref_peer_id")) == peer_id:
			return r.global_position + Vector3(0.0, 1.55, 0.0)
	return null


func _sync_pause_state() -> void:
	var freeze_world := is_simulation_paused()
	if get_tree() != null:
		get_tree().paused = freeze_world
	if freeze_world:
		for s in skaters.values():
			if is_instance_valid(s) and s.get("_skate_audio") != null:
				(s.get("_skate_audio") as AudioStreamPlayer3D).stop()
		if referee != null and is_instance_valid(referee) and referee.get("_skate_audio") != null:
			(referee.get("_skate_audio") as AudioStreamPlayer3D).stop()
	if hud != null:
		hud.set_host_pause_state(NetworkManager.is_online and NetworkManager.is_host, _world_paused)


func _toggle_global_pause() -> void:
	if not NetworkManager.is_online or not NetworkManager.is_host or phase == Phase.GAME_OVER:
		return
	_world_paused = not _world_paused
	_sync_pause_state()
	_broadcast_event("match_pause", {"paused": _world_paused})


func _input(event: InputEvent) -> void:
	# Allow skipping the pre-game broadcast introduction at any moment (after a brief 0.25s guard)
	if _intro_active and phase == Phase.INTRO:
		var wants_skip := false
		if _intro_elapsed >= 0.25:
			if event.is_action_pressed("aim_high") or event.is_action_pressed("ui_accept") or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
				wants_skip = true
			elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				wants_skip = true
			elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
				var jbtn := (event as InputEventJoypadButton).button_index
				if jbtn == JOY_BUTTON_A or jbtn == JOY_BUTTON_START or jbtn == JOY_BUTTON_B:
					wants_skip = true
		if wants_skip:
			request_intro_skip_vote()
			get_viewport().set_input_as_handled()
		return

	if _penalty_wheel_open:
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			close_manual_penalty_wheel()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			update_penalty_wheel_selection(mm.relative)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey:
			var ek := event as InputEventKey
			if ek.pressed and not ek.echo:
				if ek.physical_keycode >= KEY_1 and ek.physical_keycode <= KEY_6:
					select_penalty_wheel_index(int(ek.physical_keycode - KEY_1))
					get_viewport().set_input_as_handled()
					return
		elif event is InputEventJoypadButton:
			var ejp := event as InputEventJoypadButton
			if ejp.pressed and ejp.button_index == JOY_BUTTON_A:
				confirm_manual_penalty_wheel()
				get_viewport().set_input_as_handled()
				return

	var wants_pause_toggle := event.is_action_pressed("pause") or (_is_paused and event.is_action_pressed("ui_cancel"))
	if wants_pause_toggle:
		if phase == Phase.GAME_OVER:
			return
		if hud != null and hud.has_method("is_vr_settings_visible") and hud.is_vr_settings_visible():
			hud.set_vr_settings_visible(false)
			get_viewport().set_input_as_handled()
			return
		if hud != null and hud.is_help_visible():
			hud.set_help_visible(false)
			get_viewport().set_input_as_handled()
			return
		_is_paused = not _is_paused
		if _is_paused:
			GameConfig.release_held_actions()
		if not _is_paused and NetworkManager.is_online and NetworkManager.is_host and _world_paused:
			_world_paused = false
			_broadcast_event("match_pause", {"paused": false})
		_set_mouse_captured(not _is_paused)
		if hud != null:
			hud.set_pause_visible(_is_paused)
		_sync_pause_state()
		get_viewport().set_input_as_handled()
	elif ((event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).physical_keycode == KEY_H) \
		or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_DPAD_DOWN)) and phase != Phase.GAME_OVER:
		if hud != null:
			var active_role := "spectator" if is_spectator else ("referee" if is_ref_mode else ("goalie" if (local_player != null and local_player.is_goalie) else "skater"))
			hud.toggle_help_overlay(active_role)
			get_viewport().set_input_as_handled()
	elif is_training_mode and training_guide != null and not _is_paused:
		if training_guide.is_guide_open:
			if event.is_action_pressed("aim_high") or event.is_action_pressed("ui_accept"):
				SoundSynth.play_sfx("ui_pop")
				training_guide.set_guide_open(false)
				_set_mouse_captured(true)
				get_viewport().set_input_as_handled()
				return
			return
		if event is InputEventKey:
			var ek := event as InputEventKey
			if ek.pressed and not ek.echo:
				if ek.physical_keycode == KEY_G:
					SoundSynth.play_sfx("ui_pop")
					training_guide.set_guide_open(true)
					_set_mouse_captured(false)
					get_viewport().set_input_as_handled()
					return
				elif ek.physical_keycode == KEY_N and training_manager != null:
					SoundSynth.play_sfx("ui_pop")
					training_manager.advance_to_next_lesson(true)
					get_viewport().set_input_as_handled()
					return
				elif ek.physical_keycode == KEY_R and training_manager != null and not is_ref_mode:
					training_manager.reset_current_lesson()
					get_viewport().set_input_as_handled()
					return
		elif event is InputEventJoypadButton:
			var ejt := event as InputEventJoypadButton
			if ejt.pressed:
				if ejt.button_index == JOY_BUTTON_DPAD_UP:
					SoundSynth.play_sfx("ui_pop")
					training_guide.set_guide_open(true)
					_set_mouse_captured(false)
					get_viewport().set_input_as_handled()
					return
				elif ejt.button_index == JOY_BUTTON_DPAD_RIGHT and training_manager != null:
					SoundSynth.play_sfx("ui_pop")
					training_manager.advance_to_next_lesson(true)
					get_viewport().set_input_as_handled()
					return
				elif ejt.button_index == JOY_BUTTON_DPAD_LEFT and training_manager != null and not is_ref_mode:
					training_manager.reset_current_lesson()
					get_viewport().set_input_as_handled()
					return
	elif _intro_active and phase == Phase.INTRO and not _is_paused and _intro_ctrl.handle_intro_input(event):
		get_viewport().set_input_as_handled()
	elif _replay_active and not _is_paused:
		if event.is_action_pressed("aim_high") or event.is_action_pressed("ui_accept"):
			_end_goal_replay()
			_finish_goal_celebration_transition()
			get_viewport().set_input_as_handled()
	elif is_spectator and not _is_paused and phase != Phase.GAME_OVER and _handle_spectator_input(event):
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and not _is_paused and phase != Phase.GAME_OVER:
		if DisplayServer.get_name() != "headless" and DisplayServer.window_is_focused():
			_window_focused = true
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				_set_mouse_captured(true)
	elif is_free_skate and not _is_paused and phase != Phase.GAME_OVER:
		if event is InputEventKey:
			var ek := event as InputEventKey
			if ek.pressed and not ek.echo:
				if ek.physical_keycode == KEY_G:
					toggle_practice_goalie()
					get_viewport().set_input_as_handled()
				elif ek.physical_keycode == KEY_T:
					toggle_practice_shooter_bot()
					get_viewport().set_input_as_handled()
		elif event is InputEventJoypadButton:
			var ej := event as InputEventJoypadButton
			if ej.pressed:
				if ej.button_index == JOY_BUTTON_DPAD_LEFT:
					toggle_practice_goalie()
					get_viewport().set_input_as_handled()
				elif ej.button_index == JOY_BUTTON_DPAD_RIGHT:
					toggle_practice_shooter_bot()
					get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not _has_window_focus():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_step_arena_ambience(delta)
	_sync_voice_match_state()
	if vr_rig != null and XRManager.is_vr_active():
		_step_vr_match_rig(delta)

	if is_simulation_paused():
		return

	if is_training_mode:
		time_remaining = 240.0
		if training_guide != null and training_guide.is_guide_open:
			return
		if training_manager != null:
			training_manager.step_training(delta)

	if _intro_active and phase == Phase.INTRO:
		_step_match_intro(delta)
		return
	elif _intro_ctrl != null:
		_intro_ctrl.step_post_intro_fade(delta)

	if _replay_active:
		_step_goal_replay(delta)
		return

	if phase == Phase.COUNTDOWN and _uses_faceoff_duel():
		_poll_local_faceoff_pick()

	if _skaters_cache.size() != skaters.size():
		_skaters_cache = skaters.values()
	var skater_list := _skaters_cache

	if _ref_fade_active:
		_step_ref_timeout_fade(delta)

	if NetworkManager.is_host:
		_step_match_flow(delta)

	if phase == Phase.PLAYING and not _ref_stoppage_pending and puck != null and puck.held_for_faceoff:
		puck.held_for_faceoff = false
		puck.freeze = false

	var audio_listener: Node3D = spectator_camera if is_spectator else (referee if (is_ref_mode and referee != null and is_instance_valid(referee)) else local_player)
	var live_setup_active := (phase == Phase.STOPPAGE and stoppage_stage != StoppageStage.NONE)
	var scorer_world_pos := _last_goal_pos
	if phase == Phase.GOAL_CELEBRATION and skaters.has(_last_scorer_id) and is_instance_valid(skaters[_last_scorer_id]):
		scorer_world_pos = (skaters[_last_scorer_id] as PlayerController).global_position
	for s in skater_list:
		if is_instance_valid(s):
			s.look_locked = _is_paused or phase == Phase.GAME_OVER
			# Keep players continuously moving in 1st person: during live continuous faceoffs, only hold the two centermen at the dot!
			var lock_for_countdown := false
			if phase == Phase.COUNTDOWN:
				if _live_faceoff_continuous:
					var is_center: bool = (s == _faceoff_blue_center or s == _faceoff_coral_center)
					var d_dot: float = Vector2(s.global_position.x - _current_faceoff_spot.x, s.global_position.z - _current_faceoff_spot.z).length()
					lock_for_countdown = is_center and d_dot <= 3.6
				else:
					lock_for_countdown = true
			s.controls_locked = _is_paused or lock_for_countdown or phase == Phase.GAME_OVER
			s.in_goal_celebration = (phase == Phase.GOAL_CELEBRATION)
			s.celebration_team = _last_scoring_team if phase == Phase.GOAL_CELEBRATION else -1
			s.is_goal_scorer = (phase == Phase.GOAL_CELEBRATION and s.player_id == _last_scorer_id)
			s.celebration_scorer_pos = scorer_world_pos
			s.in_stoppage_setup = live_setup_active
			s.step_simulation(delta, puck, skater_list)
			s.update_spatial_audio(delta, audio_listener)

	if phase == Phase.PLAYING and not is_free_skate:
		_step_team_pressure(delta, skater_list)
	else:
		_sync_skater_stamina_mults(skater_list)

	_step_ambient_stick_clatter(delta, skater_list, audio_listener)
	_step_skate_trails(skater_list)

	if active_call_lock_timer > 0.0:
		var hold_lock := _ref_whistle_holding or _penalty_wheel_open or (phase == Phase.STOPPAGE and stoppage_stage == StoppageStage.MANUAL_CALL_SELECT)
		if not hold_lock:
			active_call_lock_timer = maxf(0.0, active_call_lock_timer - delta)
			if active_call_lock_timer <= 0.0:
				active_call_ref_idx = -1
				active_call_kind = ""
	if _ai_ref_recent_call_cd > 0.0 and phase == Phase.PLAYING:
		_ai_ref_recent_call_cd = maxf(0.0, _ai_ref_recent_call_cd - delta)

	if referee != null and is_instance_valid(referee):
		if is_ref_mode:
			var wheel_phase_ok := (phase == Phase.PLAYING) or (phase == Phase.STOPPAGE and stoppage_stage == StoppageStage.MANUAL_CALL_SELECT)
			if _penalty_wheel_open and (not wheel_phase_ok or _penalty_wheel_target == null or not is_instance_valid(_penalty_wheel_target) or _penalty_wheel_target.in_penalty_box):
				close_manual_penalty_wheel()
			referee.set("look_locked", _is_paused or phase == Phase.GAME_OVER or (_ref_fade_active and _ref_fade_stage < 3) or _penalty_wheel_open)
			# Lock the ref's skating position at the faceoff spot during LINEUP_WAIT, COUNTDOWN, or timeout fade relocation
			var is_lead_ref := (local_ref_idx == 0)
			var ref_pos_locked := (is_lead_ref and phase == Phase.COUNTDOWN and not _faceoff_dropping) or (is_lead_ref and phase == Phase.STOPPAGE and stoppage_stage == StoppageStage.LINEUP_WAIT) or (_ref_fade_active and _ref_fade_stage < 3)
			referee.set("controls_locked", _is_paused or phase == Phase.GAME_OVER or ref_pos_locked)
			_step_ref_mode_logic(delta, skater_list)
		elif is_two_ref_mode and phase == Phase.PLAYING:
			step_two_ref_authority(delta, skater_list)
		for r_node in referees:
			if r_node != null and is_instance_valid(r_node):
				r_node.step_referee(delta, puck, skater_list)
		# Keep the held puck seated cleanly inside the Lead Referee's right hand (carrying to dot, lining up, or waiting for drop!)
		var lead_r := _get_lead_referee()
		var ref_holding := (phase == Phase.COUNTDOWN and not _faceoff_dropping) \
			or (phase == Phase.STOPPAGE and (stoppage_stage == StoppageStage.BRING_TO_DOT or stoppage_stage == StoppageStage.LINEUP_WAIT))
		if ref_holding and lead_r != null and puck != null and puck.held_for_faceoff:
			var hand_pos: Vector3 = lead_r.call("get_puck_hand_world_pos")
			puck.set_faceoff_hold_position(hand_pos)

	# Record lightweight 30Hz ring-buffer frames for Instant Goal Replays during live matches
	if phase == Phase.PLAYING and not is_free_skate:
		_record_replay_frame(delta, skater_list)

	# Network sync (30 Hz, plus immediate flush on one-shot client actions like shots/pokes/checks!)
	if NetworkManager.is_online:
		_net_send_accum += delta
		var urgent_client_send := (not NetworkManager.is_host) and local_player != null and is_instance_valid(local_player) and local_player.has_pending_network_action()
		if _net_send_accum >= 0.033 or urgent_client_send:
			if _net_send_accum >= 0.033:
				_net_send_accum = 0.0
			if NetworkManager.is_host:
				_broadcast_snapshot()
			elif is_ref_mode and referee != null and is_instance_valid(referee):
				NetworkManager.send_relay({
					"kind": "ref_state",
					"idx": local_ref_idx,
					"d": referee.call("serialize_ref_state"),
				}, NetworkManager.host_peer_id)
			elif local_player != null and is_instance_valid(local_player):
				NetworkManager.send_relay({
					"kind": "inp",
					"d": local_player.serialize_input_packet(),
				}, NetworkManager.host_peer_id)

	if is_spectator:
		_step_spectator_camera(delta)

	_update_hud_and_jumbotron()


func _step_arena_ambience(delta: float) -> void:
	var paused := is_simulation_paused()
	var energy := 0.36
	if is_free_skate:
		energy = 0.05
	elif _intro_active and phase == Phase.INTRO:
		energy = 0.94 if _intro_stage == 2 else (0.58 if _intro_stage == 3 else 0.48)
	elif phase == Phase.GOAL_CELEBRATION or _replay_active:
		energy = 0.94
	elif phase == Phase.GAME_OVER:
		energy = 0.28
	elif phase == Phase.STOPPAGE or phase == Phase.COUNTDOWN:
		energy = 0.42
	else:
		if puck != null and is_instance_valid(puck):
			var oz := absf(puck.global_position.z)
			if oz > 14.0:
				energy += 0.20 * clampf((oz - 14.0) / 14.0, 0.0, 1.0)
		if not penalty_box_timers.is_empty():
			energy += 0.16
		if is_overtime or (time_remaining <= 30.0 and absi(blue_score - coral_score) <= 1):
			energy += 0.22
	SoundSynth.set_arena_ambience(true, energy, is_free_skate, paused, is_ref_mode)

	if paused or phase == Phase.GAME_OVER or _replay_active:
		return

	# Organic intermittent 3D ambient sounds from the stands, player benches, and cold rink structure
	_ambient_oneshot_timer -= delta
	if _ambient_oneshot_timer <= 0.0:
		if is_free_skate:
			_ambient_oneshot_timer = randf_range(6.5, 11.5)
			var side := -1.0 if randf() < 0.5 else 1.0
			var creak_pos := Vector3(side * (GameConfig.RINK_HALF_WIDTH - 0.5), 0.7, randf_range(-22.0, 22.0))
			SoundSynth.play_sfx_3d("ambient_ice_creak", creak_pos, -10.5, randf_range(0.92, 1.08), 46.0, 9.0)
		else:
			_ambient_oneshot_timer = randf_range(3.8, 7.6) * lerpf(1.12, 0.72, clampf(energy, 0.0, 1.0))
			var roll := randf()
			if roll < 0.40:
				# Rhythmic clapping burst from a section of the stands
				var stand_side := -1.0 if randf() < 0.5 else 1.0
				var clap_pos := Vector3(stand_side * (GameConfig.RINK_HALF_WIDTH + 2.2), 3.6, randf_range(-21.0, 21.0))
				var clap_db := lerpf(-8.5, -4.5, energy)
				SoundSynth.play_sfx_3d("ambient_clap", clap_pos, clap_db, randf_range(0.94, 1.07), 52.0, 12.0)
			elif roll < 0.70:
				# Bench players tapping sticks on the dasher boards in encouragement!
				var bench_z := randf_range(-10.0, -2.0) if randf() < 0.5 else randf_range(2.0, 10.0)
				var bench_pos := Vector3(-(GameConfig.RINK_HALF_WIDTH + 0.4), 1.35, bench_z)
				SoundSynth.play_sfx_3d("ambient_bench_tap", bench_pos, -6.5, randf_range(0.94, 1.08), 46.0, 10.0)
			elif roll < 0.92:
				# Enthusiastic single fan cheer / whoop from the stands
				var fan_side := -1.0 if randf() < 0.5 else 1.0
				var fan_pos := Vector3(fan_side * (GameConfig.RINK_HALF_WIDTH + 2.6), 4.0, randf_range(-23.0, 23.0))
				var fan_db := lerpf(-9.5, -5.5, energy)
				SoundSynth.play_sfx_3d("ambient_fan_whoop", fan_pos, fan_db, randf_range(0.92, 1.12), 52.0, 12.0)
			else:
				var board_side := -1.0 if randf() < 0.5 else 1.0
				var creak_pos := Vector3(board_side * (GameConfig.RINK_HALF_WIDTH - 0.5), 0.7, randf_range(-22.0, 22.0))
				SoundSynth.play_sfx_3d("ambient_ice_creak", creak_pos, -12.0, randf_range(0.90, 1.08), 44.0, 9.0)

	# Occasional warm distant arena PA organ vamp during stoppages, faceoffs, or calm stretches
	if not is_free_skate:
		_ambient_organ_timer -= delta
		if _ambient_organ_timer <= 0.0:
			if phase == Phase.STOPPAGE or phase == Phase.COUNTDOWN or (phase == Phase.PLAYING and energy < 0.58):
				_ambient_organ_timer = randf_range(24.0, 36.0)
				SoundSynth.play_sfx("ambient_distant_organ", -9.5, randf_range(0.98, 1.02))
			else:
				_ambient_organ_timer = 4.0


func _step_ambient_stick_clatter(delta: float, skater_list: Array, listener: Node3D) -> void:
	if phase != Phase.PLAYING or listener == null or not is_instance_valid(listener):
		return
	if _stick_clatter_cd > 0.0:
		_stick_clatter_cd = maxf(0.0, _stick_clatter_cd - delta)
		return

	var battle_pos := Vector3.ZERO
	var found_battle := false
	var n := skater_list.size()
	for i in range(n):
		var a := skater_list[i] as PlayerController
		if a == null or not is_instance_valid(a) or a.is_goalie or a.in_penalty_box or a.stun_timer > 0.0:
			continue
		for j in range(i + 1, n):
			var b := skater_list[j] as PlayerController
			if b == null or not is_instance_valid(b) or b.is_goalie or b.in_penalty_box or b.stun_timer > 0.0:
				continue
			if a.team == b.team:
				continue
			var d := Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()
			if d < 2.45:
				var mid := (a.global_position + b.global_position) * 0.5
				var near_puck := puck != null and is_instance_valid(puck) and mid.distance_to(puck.global_position) < 4.5
				if near_puck or d < 1.85:
					battle_pos = mid + Vector3(0.0, 0.22, 0.0)
					found_battle = true
					break
		if found_battle:
			break

	if found_battle:
		var dist := Vector2(battle_pos.x - listener.global_position.x, battle_pos.z - listener.global_position.z).length()
		if dist < 24.0:
			var prox := clampf(1.0 - (dist - 2.0) / 22.0, 0.0, 1.0)
			# Balanced mixed-in stick clatter (slightly richer in Ref Mode, subtle ambiance on a team)
			var vol_db := lerpf(-13.5, -6.0, prox) if is_ref_mode else lerpf(-17.5, -10.5, prox)
			SoundSynth.play_sfx_3d("stick_clatter", battle_pos, vol_db, randf_range(0.90, 1.12), 24.0, 5.8)
			_stick_clatter_cd = randf_range(0.45, 0.95)


func _step_match_flow(delta: float) -> void:
	match phase:
		Phase.COUNTDOWN:
			if not _faceoff_dropping:
				_stoppage_ctrl.check_countdown_faceoff_line_violations(_skaters_cache)
				if phase != Phase.COUNTDOWN:
					return
				_phase_timer -= delta
				_ref_drop_elapsed += delta
				# Subtle visual arm telegraph right before AI ref drops the puck (puck rides cleanly in the ref's hand!)
				if not is_ref_mode and referee != null and is_instance_valid(referee) and _phase_timer <= 0.38:
					var tele := clampf(1.0 - (_phase_timer / 0.38), 0.0, 1.0)
					referee.set("faceoff_telegraph", tele)
				if _phase_timer <= 0.0:
					if is_ref_mode:
						ref_stats["missed_calls"] = int(ref_stats.get("missed_calls", 0)) + 1
						_begin_faceoff_drop(false)
						_notify_ref_authority_delta(-0.08)
						push_ref_cue("AUTO-DROP", Color(1.0, 0.56, 0.28))
					else:
						_begin_faceoff_drop(false)
			else:
				_faceoff_drop_timer -= delta
				_faceoff_drop_elapsed += delta
				var puck_landed := (puck != null and is_instance_valid(puck) and puck.global_position.y <= 0.18)
				if puck_landed or _faceoff_drop_timer <= 0.0:
					_faceoff_dropping = false
					phase = Phase.PLAYING
					_faceoff_warnings = {GameConfig.TEAM_BLUE: 0, GameConfig.TEAM_CORAL: 0}
					_resolve_and_execute_faceoff()

		Phase.PLAYING:
			_step_penalties(delta)
			_check_puck_inaccessible(delta)
			if phase != Phase.PLAYING:
				return
			# Track human goalie saves against the Practice shooter bot!
			if is_free_skate and practice_as_goalie and _drill_shot_live:
				_drill_shot_timer -= delta
				if local_player != null and puck != null and puck.last_touch_id == local_player.player_id:
					_drill_shot_live = false
					blue_score += 1
					if hud != null:
						hud.add_kill_feed_entry("GOALIE", GameConfig.TEAM_BLUE, "#%d" % blue_score, GameConfig.TEAM_SPECTATOR, "SAVE")
					SoundSynth.play_sfx("save_chime", -2.0, 1.05)
					GameConfig.rumble(0.4, 0.55, 0.18)
				elif _drill_shot_timer <= 0.0:
					_drill_shot_live = false

			# Track Breakaway vs Goalie saves & auto-reset!
			if is_free_skate and practice_drill == "breakaway":
				if not _breakaway_save_counted and puck != null and puck.last_touch_id == 901:
					_breakaway_save_counted = true
					coral_score += 1
					_breakaway_reset_timer = 2.35
					if hud != null:
						hud.add_kill_feed_entry("GOALIE", GameConfig.TEAM_CORAL, "BREAKAWAY", GameConfig.TEAM_SPECTATOR, "SAVE")
					SoundSynth.play_sfx("save_chime", -3.0, 0.94)
				if _breakaway_reset_timer > 0.0:
					_breakaway_reset_timer -= delta
					if _breakaway_reset_timer <= 0.0:
						_start_practice_breakaway_rep()

			# Auto-advance Faceoff Lab to the next rink dot after each draw!
			if is_free_skate and practice_drill == "faceoff_lab" and _faceoff_lab_reset_timer > 0.0:
				_faceoff_lab_reset_timer -= delta
				if _faceoff_lab_reset_timer <= 0.0:
					_start_next_faceoff_lab_rep()
			if not is_free_skate and is_overtime and blue_score != coral_score:
				_end_match()
				return
			if not is_free_skate and not is_overtime:
				time_remaining = maxf(0.0, time_remaining - delta)
				var sec_left := int(ceil(time_remaining))
				if sec_left <= 10 and sec_left >= 1 and sec_left != _last_period_tick_sec:
					_last_period_tick_sec = sec_left
					var tick_db := -3.5 if sec_left > 5 else -0.8
					var tick_pitch := 0.94 + float(10 - sec_left) * 0.045
					SoundSynth.play_sfx("period_tick", tick_db, tick_pitch)
					_broadcast_event("period_tick", {"s": sec_left})
				if time_remaining <= 0.0:
					SoundSynth.play_sfx("period_buzzer", 0.5)
					_broadcast_event("period_buzzer", {})
					if blue_score == coral_score:
						is_overtime = true
						if referee != null and is_instance_valid(referee):
							referee.trigger_whistle(Vector3.ZERO, "OVERTIME!", false)
							_enter_live_stoppage_setup("OVERTIME!", puck.global_position if puck != null else Vector3.ZERO, Vector3.ZERO, "CENTER ICE")
						else:
							_pending_faceoff_spot = Vector3.ZERO
							_pending_faceoff_label = "OVERTIME FACEOFF"
							phase = Phase.STOPPAGE
							stoppage_stage = StoppageStage.NONE
							_phase_timer = 2.65
							SoundSynth.play_sfx("whistle", -1.0, 1.05)
						if hud != null:
							hud.add_kill_feed_entry("OVERTIME", GameConfig.TEAM_REFEREE, "NEXT GOAL WINS!", GameConfig.TEAM_SPECTATOR, "SUDDEN DEATH")
						_broadcast_event("overtime", {})
					else:
						_end_match()

		Phase.GOAL_CELEBRATION:
			_phase_timer -= delta
			# Let an AI bot goal scorer bust out an over-the-top signature celebration right away!
			if not _bot_scorer_celly_done and _phase_timer <= (GOAL_CELEB_DURATION - 0.35):
				_bot_scorer_celly_done = true
				if skaters.has(_last_scorer_id) and is_instance_valid(skaters[_last_scorer_id]):
					var sc := skaters[_last_scorer_id] as PlayerController
					if sc != null and sc.is_bot and sc.active_celly == PlayerController.CellyType.NONE:
						var ott_moves := [
							PlayerController.CellyType.KNEE_SLIDE,
							PlayerController.CellyType.TORNADO_SPIN,
							PlayerController.CellyType.SUPERMAN_SLIDE,
						]
						sc.trigger_celebration(int(ott_moves[randi() % ott_moves.size()]), true)
			# Let scoring-team AI bots huddle over to fist-bump or join in celebrating alongside the scorer!
			_bot_celly_timer -= delta
			if _bot_celly_timer <= 0.0:
				_bot_celly_timer = 0.65
				var sc_node: PlayerController = skaters.get(_last_scorer_id, null) as PlayerController
				for s in _skaters_cache:
					var sp := s as PlayerController
					if sp == null or not is_instance_valid(sp) or not sp.is_bot or sp.is_goalie or sp.team != _last_scoring_team or sp.in_penalty_box:
						continue
					if sp.active_celly != PlayerController.CellyType.NONE or sp._celly_cd > 0.0:
						continue
					if sp.player_id == _last_scorer_id:
						continue
					var near_scorer := sc_node != null and is_instance_valid(sc_node) and sp.global_position.distance_to(sc_node.global_position) <= 3.2
					if near_scorer and randf() < 0.78:
						sp.trigger_celebration(PlayerController.CellyType.FIST_BUMP, true)
					elif randf() < 0.58:
						sp.trigger_celebration(PlayerController.CellyType.VICTORY_HOP if randf() < 0.55 else PlayerController.CellyType.STICK_SALUTE, true)
			if is_spectator and _replay_pending and _phase_timer <= (GOAL_CELEB_DURATION - REPLAY_CELEB_LEAD) and not _replay_active:
				_replay_pending = false
				if _begin_goal_replay():
					return
			if _phase_timer <= 0.0:
				_finish_goal_celebration_transition()

		Phase.STOPPAGE:
			if stoppage_stage != StoppageStage.NONE:
				_step_stoppage_setup(delta, _skaters_cache)
			else:
				_phase_timer -= delta
				if _phase_timer <= 0.0:
					_start_faceoff(_pending_faceoff_spot, _pending_faceoff_label, true, {}, true)

		Phase.GAME_OVER:
			pass


func _check_puck_inaccessible(delta: float) -> void:
	if puck == null or not is_instance_valid(puck):
		return
	var pos := puck.global_position

	# 1. Puck escaped outside the rounded rink boards (over glass, through shattered glass, or into a player bench!)
	if not GameConfig.is_point_inside_rink(pos, 0.35) or pos.y < -0.45 or pos.y > 14.0:
		if not ref_enabled:
			# No Referee -> no traditional whistle stoppage; toss puck smoothly back into play!
			_toss_puck_back_in(pos)
			return
		var reason := "PUCK IN THE BENCH!" if (arena != null and arena.is_point_in_bench(pos)) else "PUCK OUT OF PLAY!"
		if is_ref_mode and not _ref_stoppage_pending:
			_ref_stoppage_pending = true
			_ref_stoppage_reason = reason
			_ref_stoppage_pos = pos
			_ref_stoppage_timer = REF_STOPPAGE_DEADLINE
			SoundSynth.play_sfx("countdown", -4.0, 1.25)
			return
		elif is_ref_mode and _ref_stoppage_pending:
			return
		_trigger_stoppage(reason, pos)
		return

	# 2. Puck stuck on top of a goal net roof or wedged inside inaccessible net mesh
	var spd := puck.linear_velocity.length()
	var on_net_roof := (
		absf(pos.x) <= GameConfig.GOAL_HALF_WIDTH + 0.35
		and absf(pos.z) >= GameConfig.GOAL_LINE_Z - 0.15
		and absf(pos.z) <= GameConfig.GOAL_LINE_Z + GameConfig.GOAL_DEPTH + 0.30
		and pos.y >= GameConfig.GOAL_HEIGHT - 0.12
		and spd < 1.5
	)
	var wedged_in_net := (
		absf(pos.x) <= GameConfig.GOAL_HALF_WIDTH + 0.15
		and absf(pos.z) >= GameConfig.GOAL_LINE_Z + 0.08
		and absf(pos.z) <= GameConfig.GOAL_LINE_Z + GameConfig.GOAL_DEPTH + 0.12
		and spd < 0.45
	)
	if on_net_roof or wedged_in_net:
		_stuck_net_timer += delta
		var limit_time := 1.0 if on_net_roof else 1.7
		if _stuck_net_timer >= limit_time:
			_stuck_net_timer = 0.0
			if not ref_enabled:
				_toss_puck_back_in(pos)
				return
			if is_ref_mode and not _ref_stoppage_pending:
				_ref_stoppage_pending = true
				_ref_stoppage_reason = "PUCK INACCESSIBLE!"
				_ref_stoppage_pos = pos
				_ref_stoppage_timer = REF_STOPPAGE_DEADLINE
				SoundSynth.play_sfx("countdown", -4.0, 1.25)
				return
			elif is_ref_mode and _ref_stoppage_pending:
				return
			_trigger_stoppage("PUCK INACCESSIBLE!", pos)
			return
	else:
		_stuck_net_timer = maxf(0.0, _stuck_net_timer - delta * 2.0)


func _toss_puck_back_in(last_pos: Vector3) -> void:
	if puck == null or not is_instance_valid(puck):
		return
	var safe_spot := GameConfig.clamp_point_inside_rink(Vector3(last_pos.x, 0.35, last_pos.z), 2.4)
	# If stuck around a goal net, nudge cleanly in front of the crease
	if absf(safe_spot.x) < GameConfig.GOAL_HALF_WIDTH + 1.0 and absf(safe_spot.z) > GameConfig.GOAL_LINE_Z - 1.2:
		safe_spot.z = signf(safe_spot.z) * (GameConfig.GOAL_LINE_Z - 3.2)
	var inward := Vector3(-safe_spot.x, 0.0, -safe_spot.z).normalized()
	puck.reset_for_faceoff(safe_spot)
	puck.linear_velocity = inward * 6.5 + Vector3(0.0, 1.8, 0.0)
	SoundSynth.play_sfx_3d("lob_pass", safe_spot, -1.0, 1.08, 34.0, 7.0)
	if hud != null:
		hud.add_kill_feed_entry("PUCK", GameConfig.TEAM_SPECTATOR, "TOSSED BACK IN", GameConfig.TEAM_SPECTATOR, "PLAY ON")


func _trigger_stoppage(reason: String, last_puck_pos: Vector3) -> void:
	_ref_stoppage_pending = false
	_ref_stoppage_timer = 0.0
	var spot_info := GameConfig.get_nearest_faceoff_spot(last_puck_pos)
	var spot_pos: Vector3 = spot_info["pos"]
	var spot_lbl: String = str(spot_info["name"])
	if referee != null and is_instance_valid(referee):
		referee.trigger_whistle(last_puck_pos, reason, false)
		_enter_live_stoppage_setup(reason, last_puck_pos, spot_pos, spot_lbl)
	else:
		_pending_faceoff_spot = spot_pos
		_pending_faceoff_label = spot_lbl
		_stuck_net_timer = 0.0
		phase = Phase.STOPPAGE
		stoppage_stage = StoppageStage.NONE
		_phase_timer = 2.65
		SoundSynth.play_sfx("whistle", -0.5, 1.0)
	if hud != null:
		hud.add_kill_feed_entry(reason.trim_suffix("!"), GameConfig.TEAM_REFEREE, spot_lbl, GameConfig.TEAM_SPECTATOR, "WHISTLE")
	_broadcast_event("stoppage", {"reason": reason, "label": spot_lbl})


func _spawn_roster() -> void:
	for s in skaters.values():
		if is_instance_valid(s):
			remove_child(s)
			s.queue_free()
	skaters.clear()
	_skaters_cache.clear()
	local_player = null
	_shooter_bot = null
	_feeder_bot = null
	_drill_shot_live = false

	var blue_list: Array = []
	var coral_list: Array = []

	# 1. Human players from NetworkManager.room_players (supports up to 5 skaters + 1 goalie per team + 2 refs = 14 active!)
	var max_team_sk := clampi(int(GameConfig.match_settings.get("team_size", 3)), 1, GameConfig.MAX_TEAM_SKATERS)
	active_team_size = max_team_sk
	var blue_human_sk := 0
	var coral_human_sk := 0
	var blue_human_g := 0
	var coral_human_g := 0
	for p_entry in NetworkManager.room_players:
		var pid := int(p_entry.get("peerId", 1))
		var pname := str(p_entry.get("name", "Skater"))
		var pteam := int(p_entry.get("team", GameConfig.TEAM_BLUE))
		var pcol := int(p_entry.get("colorIndex", 0))
		if pteam == GameConfig.TEAM_SPECTATOR or pteam == GameConfig.TEAM_REFEREE:
			continue
		if is_ref_mode and pid == NetworkManager.local_peer_id:
			continue
		var human_as_goalie := bool(p_entry.get("isGoalie", false)) or ((pid == NetworkManager.local_peer_id) and (
			(is_free_skate and practice_as_goalie)
			or (not is_free_skate and not NetworkManager.is_online and solo_role == "goalie")
		))
		var eff_team := GameConfig.TEAM_BLUE if (human_as_goalie and not NetworkManager.is_online and pteam != GameConfig.TEAM_CORAL) else pteam
		if eff_team == GameConfig.TEAM_BLUE:
			if human_as_goalie:
				if blue_human_g >= 1:
					continue
				blue_human_g += 1
			else:
				if blue_human_sk >= max_team_sk:
					continue
				blue_human_sk += 1
		else:
			if human_as_goalie:
				if coral_human_g >= 1:
					continue
				coral_human_g += 1
			else:
				if coral_human_sk >= max_team_sk:
					continue
				coral_human_sk += 1
		var entry := {"id": pid, "name": pname, "team": eff_team, "color": pcol, "bot": false, "goalie": human_as_goalie, "appearance": p_entry.get("appearance", {})}
		if eff_team == GameConfig.TEAM_BLUE:
			blue_list.append(entry)
		else:
			coral_list.append(entry)

	# 2. Fill AI bots per team from match_settings (default 3v3; custom/MP scales 1v1 up to 5v5 + goalies!)
	var bots_per_team := int(GameConfig.match_settings.get("bots_per_team", 2))
	var fill_bots := bool(GameConfig.match_settings.get("fill_bots", true))
	var use_goalies := bool(GameConfig.match_settings.get("goalie_bots", true))
	var next_bot_id := 100
	var name_idx := 0

	if is_free_skate:
		bots_per_team = 0
		fill_bots = false
	elif blue_list.is_empty() and coral_list.is_empty() and bots_per_team == 0:
		# Bot-only / all-spectator match always populates a lively match at active_team_size (default 3v3)!
		bots_per_team = active_team_size
		fill_bots = true

	var should_spawn_bots := (bots_per_team > 0) or (fill_bots and not is_free_skate and (blue_human_sk < active_team_size or coral_human_sk < active_team_size) and bots_per_team != 0)
	if should_spawn_bots:
		var blue_skater_cnt := 0
		for e in blue_list:
			if not bool(e.get("goalie", false)):
				blue_skater_cnt += 1
		var coral_skater_cnt := 0
		for e in coral_list:
			if not bool(e.get("goalie", false)):
				coral_skater_cnt += 1
		var target_skaters: int
		if GameConfig.match_settings.has("team_size"):
			target_skaters = clampi(maxi(active_team_size, maxi(blue_skater_cnt, coral_skater_cnt)), 1, GameConfig.MAX_TEAM_SKATERS)
		else:
			target_skaters = clampi(maxi(blue_skater_cnt, coral_skater_cnt) + bots_per_team, 1, GameConfig.MAX_TEAM_SKATERS)
		active_team_size = target_skaters
		var blue_bots := maxi(0, target_skaters - blue_skater_cnt)
		var coral_bots := maxi(0, target_skaters - coral_skater_cnt)
		var blue_archs := _pick_team_bot_archetypes(blue_bots)
		var coral_archs := _pick_team_bot_archetypes(coral_bots)
		for b in range(blue_bots):
			var arch: int = blue_archs[b]
			var bname: String = _make_bot_name(arch, name_idx)
			blue_list.append({"id": next_bot_id, "name": bname, "team": GameConfig.TEAM_BLUE, "color": b % 6, "bot": true, "goalie": false, "archetype": arch})
			next_bot_id += 1
			name_idx += 1
		for b in range(coral_bots):
			var arch: int = coral_archs[b]
			var cname: String = _make_bot_name(arch, name_idx)
			coral_list.append({"id": next_bot_id, "name": cname, "team": GameConfig.TEAM_CORAL, "color": (b + 3) % 6, "bot": true, "goalie": false, "archetype": arch})
			next_bot_id += 1
			name_idx += 1

	# Practice Drill specialized AI rosters!
	if is_free_skate:
		match practice_drill:
			"one_timer":
				blue_list.append({"id": 201, "name": "[BOT] Feeder", "team": GameConfig.TEAM_BLUE, "color": 2, "bot": true, "goalie": false, "practice_feeder": true})
			"faceoff_lab":
				# Human Blue Centerman + 1 Blue Winger (for Draw Back pass!) vs 2 Coral skaters
				blue_list.append({"id": 100, "name": "[BOT] Wing", "team": GameConfig.TEAM_BLUE, "color": 2, "bot": true, "goalie": false})
				coral_list.append({"id": 101, "name": "[BOT] Center", "team": GameConfig.TEAM_CORAL, "color": 3, "bot": true, "goalie": false})
				coral_list.append({"id": 102, "name": "[BOT] Rival", "team": GameConfig.TEAM_CORAL, "color": 4, "bot": true, "goalie": false})
			"goalie_drill":
				if practice_shooter_bot:
					coral_list.append({"id": 200, "name": "[BOT] Shooter", "team": GameConfig.TEAM_CORAL, "color": 3, "bot": true, "goalie": false, "practice_shooter": true})
			"ref_practice":
				var rp_blue := _pick_team_bot_archetypes(3)
				var rp_coral := _pick_team_bot_archetypes(3)
				for b in range(3):
					var arch: int = rp_blue[b]
					blue_list.append({"id": next_bot_id, "name": _make_bot_name(arch, name_idx), "team": GameConfig.TEAM_BLUE, "color": b % 6, "bot": true, "goalie": false, "archetype": arch})
					next_bot_id += 1
					name_idx += 1
				for b in range(3):
					var arch: int = rp_coral[b]
					coral_list.append({"id": next_bot_id, "name": _make_bot_name(arch, name_idx), "team": GameConfig.TEAM_CORAL, "color": (b + 3) % 6, "bot": true, "goalie": false, "archetype": arch})
					next_bot_id += 1
					name_idx += 1

	# 3. Goalie Bots (skip AI goalie for any team that already has a human goalie; leave target net open in Target Sniping / One-Timer!)
	var has_human_blue_goalie := false
	var has_human_coral_goalie := false
	for e in blue_list:
		if bool(e.get("goalie", false)):
			has_human_blue_goalie = true
			break
	for e in coral_list:
		if bool(e.get("goalie", false)):
			has_human_coral_goalie = true
			break
	if use_goalies:
		var spawn_blue_goalie := (not has_human_blue_goalie) and (
			(not is_free_skate)
			or practice_drill in ["target_sniping", "faceoff_lab", "ref_practice"]
		)
		var spawn_coral_goalie := (not has_human_coral_goalie) and ((not is_free_skate) or practice_drill in ["breakaway", "faceoff_lab", "ref_practice"])
		if spawn_blue_goalie:
			var gstyle_b := _pick_goalie_style()
			blue_list.append({"id": 900, "name": "Goalie Berry (%s)" % BotAI.get_goalie_style_label(gstyle_b), "team": GameConfig.TEAM_BLUE, "color": 0, "bot": true, "goalie": true, "goalie_style": gstyle_b})
		if spawn_coral_goalie:
			var gstyle_c := _pick_goalie_style()
			coral_list.append({"id": 901, "name": "Goalie Peach (%s)" % BotAI.get_goalie_style_label(gstyle_c), "team": GameConfig.TEAM_CORAL, "color": 1, "bot": true, "goalie": true, "goalie_style": gstyle_c})

	for entry in blue_list + coral_list:
		_spawn_skater_from_entry(entry)

	_skaters_cache = skaters.values()

	if local_player == null and not is_ref_mode:
		is_spectator = true
		if spectator_camera != null:
			spectator_camera.current = true
		if _spectator_listener != null and DisplayServer.get_name() != "headless":
			_spectator_listener.make_current()


func _spawn_skater_from_entry(entry: Dictionary) -> PlayerController:
	var pc := PlayerController.new()
	pc.name = "Skater_%d" % int(entry["id"])
	pc.process_mode = Node.PROCESS_MODE_PAUSABLE
	pc.is_authoritative = NetworkManager.is_host
	add_child(pc)
	var is_local := (not bool(entry["bot"])) and (int(entry["id"]) == NetworkManager.local_peer_id)
	var style_opts: Dictionary = {}
	if bool(entry["bot"]):
		if bool(entry["goalie"]):
			style_opts = {"jersey_num": 30 if int(entry["team"]) == GameConfig.TEAM_BLUE else 31, "accessory": 5}
		else:
			var arch := int(entry.get("archetype", BotAI.Archetype.TWO_WAY))
			style_opts = _build_bot_visual_style(arch, int(entry["id"]))
	elif not is_local and typeof(entry.get("appearance", null)) == TYPE_DICTIONARY and not (entry["appearance"] as Dictionary).is_empty():
		style_opts = GameConfig.appearance_to_style_opts(entry["appearance"], int(entry["color"]))
	pc.configure(
		int(entry["id"]),
		str(entry["name"]),
		int(entry["team"]),
		int(entry["color"]),
		is_local,
		bool(entry["bot"]),
		bool(entry["goalie"]),
		style_opts
	)
	if bool(entry["bot"]):
		var ai_node := pc.get_node_or_null("BotAI") as BotAI
		if ai_node != null:
			if bool(entry["goalie"]):
				ai_node.set_goalie_style(int(entry.get("goalie_style", BotAI.GoalieStyle.HYBRID)))
			else:
				ai_node.set_archetype(int(entry.get("archetype", BotAI.Archetype.TWO_WAY)))
	if bool(entry.get("practice_shooter", false)):
		_shooter_bot = pc
		var ai_bot := pc.get_node_or_null("BotAI") as BotAI
		if ai_bot != null:
			ai_bot.practice_shooter_mode = true
			ai_bot.practice_shot_fired.connect(_on_practice_bot_shot)
	elif bool(entry.get("practice_feeder", false)):
		_feeder_bot = pc
		var ai_feed := pc.get_node_or_null("BotAI") as BotAI
		if ai_feed != null:
			ai_feed.practice_feeder_mode = true
			ai_feed.practice_pass_fed.connect(_on_practice_feeder_pass)
	pc.body_check_landed.connect(_on_body_check)
	pc.infraction_committed.connect(_on_infraction_committed)
	pc.puck_covered.connect(_on_goalie_puck_covered)
	pc.goalie_save_made.connect(_on_goalie_save_made)
	pc.call_for_pass.connect(_on_call_for_pass)
	pc.celebration_triggered.connect(_on_skater_celebration_triggered)
	pc.stamina_action_denied.connect(_on_skater_stamina_denied.bind(pc))
	if pc.stick != null:
		var shooter_ref: PlayerController = pc
		pc.stick.shot_fired.connect(func(power: float, is_one_timer: bool) -> void:
			if power > 0.24 and not is_free_skate and phase == Phase.PLAYING:
				_inc_player_stat(shooter_ref, "shots", 1)
				var in_oz := (shooter_ref.global_position.z > 0.0) if shooter_ref.team == GameConfig.TEAM_BLUE else (shooter_ref.global_position.z < 0.0)
				if in_oz or is_one_timer:
					add_team_pressure(shooter_ref.team, 0.18 if is_one_timer else TEAM_PRESSURE_SHOT_GAIN)
			if is_one_timer:
				if shooter_ref == local_player and hud != null:
					hud.trigger_reticle_pulse(Color(1.0, 0.86, 0.22), "perfect")
				SoundSynth.play_sfx("crowd_cheer", -4.5, 1.04)
				if arena != null:
					arena.trigger_crowd_react(1.5)
		)
		pc.stick.action_feedback.connect(func(kind: String, col: Color) -> void:
			if shooter_ref == local_player and hud != null:
				hud.trigger_reticle_pulse(col, kind)
		)
		pc.stick.shot_blocked.connect(_on_shot_blocked)
	skaters[int(entry["id"])] = pc
	_ensure_player_stat(pc)
	if is_local:
		local_player = pc
	return pc


func _start_faceoff(spot: Vector3 = Vector3.ZERO, spot_label: String = "CENTER ICE", force_countdown: bool = false, custom_orders: Dictionary = {}, preserve_positions: bool = false) -> void:
	_current_faceoff_spot = Vector3(spot.x, 0.0, spot.z)
	_current_faceoff_label = spot_label
	_live_faceoff_continuous = preserve_positions
	_faceoff_delay_active = false
	_faceoff_delay_timer = 0.0
	_faceoff_unready_skaters.clear()
	_faceoff_cherry_pickers.clear()
	_faceoff_violations.clear()
	_faceoff_warnings = {GameConfig.TEAM_BLUE: 0, GameConfig.TEAM_CORAL: 0}
	_bot_faceoff_slot_cache.clear()
	_stuck_net_timer = 0.0
	stoppage_stage = StoppageStage.NONE
	_hide_stoppage_markers()
	if hud != null:
		hud.set_stoppage_setup_ui(false)

	# Replace any shattered glass panes at the whistle / faceoff reset
	if arena != null:
		arena.restore_all_glass()

	var run_countdown := _uses_faceoff_duel() or force_countdown
	phase = Phase.COUNTDOWN if run_countdown else Phase.PLAYING
	_faceoff_dropping = false
	_faceoff_drop_timer = 0.0
	_faceoff_drop_elapsed = 0.0
	_ref_drop_elapsed = 0.0
	_faceoff_lab_reset_timer = -1.0
	if is_ref_mode:
		_phase_timer = REF_DROP_DEADLINE
	elif is_free_skate and force_countdown and not _uses_faceoff_duel():
		_phase_timer = 1.0
	elif referee != null and is_instance_valid(referee):
		# Unpredictable realistic ref hold — players watch the ref's hand instead of counting 3-2-1!
		_phase_timer = randf_range(1.15, 2.35) if (is_free_skate and practice_drill == "faceoff_lab") else randf_range(1.45, 3.05)
	else:
		_phase_timer = randf_range(1.25, 2.05)

	var lead_ref := _get_lead_referee()
	if lead_ref != null and is_instance_valid(lead_ref):
		lead_ref.prepare_faceoff(_current_faceoff_spot, preserve_positions)
	if partner_referee != null and is_instance_valid(partner_referee):
		partner_referee.call("prepare_partner_faceoff_watch", _current_faceoff_spot)

	if run_countdown:
		var hold_pos := _current_faceoff_spot + Vector3(0.0, 1.24, 0.0)
		if lead_ref != null and is_instance_valid(lead_ref):
			hold_pos = lead_ref.call("get_puck_hand_world_pos")
		puck.hold_for_faceoff(hold_pos)
	else:
		puck.reset_for_faceoff(_current_faceoff_spot + Vector3(0.0, 0.42, 0.0))

	var blue_skaters: Array = []
	var coral_skaters: Array = []
	if not custom_orders.is_empty():
		for s in skaters.values():
			if not is_instance_valid(s):
				continue
			s.in_stoppage_setup = false
			if penalty_box_timers.has(s.player_id):
				if not preserve_positions or s.in_penalty_box:
					_place_in_penalty_box(s)
				continue
			if s.is_goalie and not preserve_positions:
				var gz := -GameConfig.GOAL_LINE_Z + 1.4 if s.team == GameConfig.TEAM_BLUE else GameConfig.GOAL_LINE_Z - 1.4
				var gyaw := PI if s.team == GameConfig.TEAM_BLUE else 0.0
				s.set_spawn(Vector3(0.0, 0.1, gz), gyaw)
		for bs in custom_orders.get(GameConfig.TEAM_BLUE, []):
			if is_instance_valid(bs) and not penalty_box_timers.has(bs.player_id):
				blue_skaters.append(bs)
		for cs in custom_orders.get(GameConfig.TEAM_CORAL, []):
			if is_instance_valid(cs) and not penalty_box_timers.has(cs.player_id):
				coral_skaters.append(cs)
	else:
		for s in skaters.values():
			if not is_instance_valid(s):
				continue
			s.in_stoppage_setup = false
			if penalty_box_timers.has(s.player_id):
				if not preserve_positions or s.in_penalty_box:
					_place_in_penalty_box(s)
				continue
			if s.is_goalie:
				if not preserve_positions:
					var gz := -GameConfig.GOAL_LINE_Z + 1.4 if s.team == GameConfig.TEAM_BLUE else GameConfig.GOAL_LINE_Z - 1.4
					var gyaw := PI if s.team == GameConfig.TEAM_BLUE else 0.0
					s.set_spawn(Vector3(0.0, 0.1, gz), gyaw)
			elif s.team == GameConfig.TEAM_BLUE:
				if not s.is_bot:
					blue_skaters.push_front(s) # Put human player at center faceoff dot!
				else:
					blue_skaters.append(s)
			else:
				if not s.is_bot:
					coral_skaters.push_front(s)
				else:
					coral_skaters.append(s)

	if preserve_positions:
		# Continuous live faceoff: pick whichever skater actually skated closest to the dot as Centerman — NEVER teleport players!
		blue_skaters.sort_custom(func(a: PlayerController, b: PlayerController) -> bool:
			var da := Vector2(a.global_position.x - _current_faceoff_spot.x, a.global_position.z - _current_faceoff_spot.z).length()
			var db := Vector2(b.global_position.x - _current_faceoff_spot.x, b.global_position.z - _current_faceoff_spot.z).length()
			return da < db
		)
		coral_skaters.sort_custom(func(a: PlayerController, b: PlayerController) -> bool:
			var da := Vector2(a.global_position.x - _current_faceoff_spot.x, a.global_position.z - _current_faceoff_spot.z).length()
			var db := Vector2(b.global_position.x - _current_faceoff_spot.x, b.global_position.z - _current_faceoff_spot.z).length()
			return da < db
		)

	# Index 0 = Centerman lined up toe-to-toe across the faceoff dot; others form wing/defense ring outside circle
	_faceoff_blue_center = blue_skaters[0] if not blue_skaters.is_empty() else null
	_faceoff_coral_center = coral_skaters[0] if not coral_skaters.is_empty() else null
	_faceoff_picks = {GameConfig.TEAM_BLUE: FaceoffMove.NONE, GameConfig.TEAM_CORAL: FaceoffMove.NONE}
	_faceoff_pick_times = {GameConfig.TEAM_BLUE: 99.0, GameConfig.TEAM_CORAL: 99.0}
	_faceoff_pick_on_drop = {GameConfig.TEAM_BLUE: false, GameConfig.TEAM_CORAL: false}
	_local_faceoff_move = FaceoffMove.NONE

	if not preserve_positions:
		var offsets := FACEOFF_SLOT_OFFSETS
		for i in range(blue_skaters.size()):
			var off: Vector2 = offsets[i % offsets.size()]
			var raw_pos := Vector3(_current_faceoff_spot.x + off.x, 0.1, _current_faceoff_spot.z - off.y)
			blue_skaters[i].set_spawn(GameConfig.clamp_point_inside_rink(raw_pos, 1.8), PI) # Facing +Z toward Coral goal
		for i in range(coral_skaters.size()):
			var off: Vector2 = offsets[i % offsets.size()]
			var raw_pos := Vector3(_current_faceoff_spot.x - off.x, 0.1, _current_faceoff_spot.z + off.y)
			coral_skaters[i].set_spawn(GameConfig.clamp_point_inside_rink(raw_pos, 1.8), 0.0) # Facing -Z toward Blue goal

	if is_free_skate and not run_countdown:
		if practice_drill == "goalie_drill":
			_start_practice_goalie_rep()
		elif practice_drill == "breakaway":
			_start_practice_breakaway_rep()
		elif practice_drill == "one_timer":
			if local_player != null and is_instance_valid(local_player):
				local_player.set_spawn(Vector3(4.2, 0.1, 14.5), PI)
			_start_practice_feeder_rep()


func _on_goal_entered(scoring_team: int) -> void:
	if not NetworkManager.is_host:
		return
	if phase != Phase.PLAYING:
		return
	# In Free Skate Practice, the +Z net holds the 5 knock-back targets — don't interrupt drills with a faceoff reset!
	if is_free_skate and scoring_team == GameConfig.TEAM_BLUE and practice_targets != null:
		return

	if scoring_team == GameConfig.TEAM_BLUE:
		blue_score += 1
	else:
		coral_score += 1

	# Relieve sustained team pressure immediately after a goal to prevent steamrolling!
	relieve_all_team_pressure()

	# Power-play goal releases one penalized skater from the shorthanded team!
	var defending_team := GameConfig.TEAM_CORAL if scoring_team == GameConfig.TEAM_BLUE else GameConfig.TEAM_BLUE
	for pid in penalty_box_timers.keys():
		if int(penalty_box_timers[pid]["team"]) == defending_team:
			_release_from_penalty_box(int(pid), true)
			break

	var scorer := puck.last_touch_name if puck.last_touch_team == scoring_team and not puck.last_touch_name.is_empty() else GameConfig.get_team_name(scoring_team)
	var assist := ""
	if not puck.prev_touch_name.is_empty() and puck.prev_touch_name != scorer and puck.last_touch_team == scoring_team:
		assist = "Assist: " + puck.prev_touch_name

	# Record Goal & Assist in Post-Game Box Score!
	if not is_free_skate and puck.last_touch_team == scoring_team:
		if skaters.has(puck.last_touch_id):
			_inc_player_stat(skaters[puck.last_touch_id], "goals", 1)
		if puck.prev_touch_id >= 0 and puck.prev_touch_id != puck.last_touch_id and skaters.has(puck.prev_touch_id):
			var a_pc: PlayerController = skaters[puck.prev_touch_id]
			if is_instance_valid(a_pc) and a_pc.team == scoring_team:
				_inc_player_stat(a_pc, "assists", 1)

	var goal_z := GameConfig.GOAL_LINE_Z if scoring_team == GameConfig.TEAM_BLUE else -GameConfig.GOAL_LINE_Z
	var goal_pos := Vector3(0.0, 0.0, goal_z)
	_last_goal_pos = goal_pos

	# Resolve the actual goal scorer ID so they unlock exclusive over-the-top celebrations & teammates huddle to them!
	_last_scorer_id = -1
	if puck.last_touch_team == scoring_team and skaters.has(puck.last_touch_id) and is_instance_valid(skaters[puck.last_touch_id]):
		_last_scorer_id = puck.last_touch_id
	else:
		var best_d := INF
		for s in _skaters_cache:
			var sp := s as PlayerController
			if sp == null or not is_instance_valid(sp) or sp.team != scoring_team or sp.is_goalie or sp.in_penalty_box:
				continue
			var d := sp.global_position.distance_to(goal_pos)
			if d < best_d:
				best_d = d
				_last_scorer_id = sp.player_id

	phase = Phase.GOAL_CELEBRATION
	_ref_stoppage_pending = false
	_ref_stoppage_timer = 0.0
	_seen_infraction.clear()
	_seen_infraction_kd_extended = false
	_last_scoring_team = scoring_team
	_bot_scorer_celly_done = false
	_bot_celly_timer = 0.42
	_drill_shot_live = false
	# Give players a rich live team celebration window in continuous 1st person before skating to Center Ice!
	var quick_drill_reset := is_free_skate and (practice_as_goalie or practice_drill == "breakaway" or practice_drill == "faceoff_lab")
	_phase_timer = 1.85 if quick_drill_reset else GOAL_CELEB_DURATION
	if is_spectator and not is_free_skate and _replay_frames.size() >= 12:
		# Broadcast Instant Goal Replay for Spectators only (keeps standard players & refs continuously in 1st person!)
		_record_replay_frame(REPLAY_SAMPLE_INTERVAL, _skaters_cache)
		_replay_clip = _replay_frames.duplicate(true)
		_replay_goal_pos = goal_pos
		_replay_scorer_text = "SCORED BY %s" % scorer.to_upper()
		if not assist.is_empty():
			_replay_scorer_text += " (%s)" % assist
		_replay_pending = true
	else:
		_replay_pending = false
	_play_goal_fx(scoring_team, scorer, assist, goal_pos)
	_broadcast_event("goal", {
		"team": scoring_team,
		"scorer": scorer,
		"sid": _last_scorer_id,
		"assist": assist,
		"bs": blue_score,
		"cs": coral_score,
	})


func _play_goal_fx(scoring_team: int, scorer: String, assist: String, goal_pos: Vector3) -> void:
	SoundSynth.play_sfx("goal_horn", 0.5)
	SoundSynth.play_sfx("crowd_cheer", -2.5, 1.0)
	GameConfig.rumble(0.5, 0.7, 0.35)
	arena.trigger_goal_celebration(scoring_team, goal_pos)
	for r_node in referees:
		if r_node != null and is_instance_valid(r_node):
			r_node.trigger_goal_signal(goal_pos)
	for s in skaters.values():
		if is_instance_valid(s) and s.team == scoring_team and s.avatar != null:
			s.avatar.trigger_squash(Vector3(0.75, 1.38, 0.75))
	if hud != null:
		hud.add_kill_feed_entry(scorer, scoring_team, assist, scoring_team if not assist.is_empty() else GameConfig.TEAM_SPECTATOR, "GOAL!")


func _on_skater_celebration_triggered(skater: PlayerController, celly_type: int) -> void:
	if skater == null or not is_instance_valid(skater):
		return
	if celly_type == PlayerController.CellyType.FIST_BUMP:
		# Find nearest teammate within 3.2m for a synchronized Fist Bump with sparks & crowd pop!
		var partner: PlayerController = null
		var best_d := 3.2
		for s in _skaters_cache:
			var other := s as PlayerController
			if other == null or other == skater or not is_instance_valid(other):
				continue
			if other.team != skater.team or other.in_penalty_box:
				continue
			var d := skater.global_position.distance_to(other.global_position)
			if d <= best_d:
				best_d = d
				partner = other
		if partner != null:
			if partner.active_celly == PlayerController.CellyType.NONE:
				partner.trigger_celebration(PlayerController.CellyType.FIST_BUMP, false)
			elif partner.avatar != null:
				partner.avatar.trigger_celly_sparks(Vector3(0.18, 1.24, -0.78))
			if skater.avatar != null:
				skater.avatar.trigger_celly_sparks(Vector3(0.18, 1.24, -0.78))
			SoundSynth.play_sfx("crowd_cheer", -4.0, randf_range(1.02, 1.12))
			if arena != null:
				arena.trigger_crowd_react(1.4)
	elif celly_type >= PlayerController.CellyType.KNEE_SLIDE:
		SoundSynth.play_sfx("crowd_cheer", -3.5, randf_range(0.98, 1.10))
		if arena != null:
			arena.trigger_crowd_react(2.0)

	if NetworkManager.is_online:
		_broadcast_event("celly", {"pid": skater.player_id, "ct": celly_type})


func _end_match() -> void:
	if _replay_active:
		_end_goal_replay()
	_replay_pending = false
	phase = Phase.GAME_OVER
	_set_mouse_captured(false)
	var winner_team := GameConfig.TEAM_BLUE if blue_score >= coral_score else GameConfig.TEAM_CORAL
	var summary := build_postgame_summary()
	if not is_free_skate and not is_spectator:
		var local_row: Dictionary = {}
		var local_won := false
		if local_player != null and is_instance_valid(local_player):
			local_row = match_stats.get(local_player.player_id, {})
			local_won = (local_player.team == winner_team)
		GameConfig.record_match_result(local_won, local_row, summary.get("ref_report", {}))
	SoundSynth.play_sfx("goal_horn", 0.0, 1.08)
	if hud != null:
		hud.show_game_over(winner_team, blue_score, coral_score, summary)
	_broadcast_event("gameover", {"winner": winner_team, "bs": blue_score, "cs": coral_score, "summary": summary})


func _request_rematch() -> void:
	if not NetworkManager.is_host:
		return
	if _replay_active:
		_end_goal_replay()
	_replay_pending = false
	_replay_frames.clear()
	blue_score = 0
	coral_score = 0
	is_overtime = false
	_last_period_tick_sec = 99
	_last_scorer_id = -1
	_live_faceoff_continuous = false
	_ref_fade_active = false
	_ref_fade_stage = 0
	if hud != null:
		hud.set_screen_fade(0.0)
	penalty_box_timers.clear()
	_seen_infraction.clear()
	_ref_stoppage_pending = false
	_faceoff_warnings = {GameConfig.TEAM_BLUE: 0, GameConfig.TEAM_CORAL: 0}
	_resolve_active_ref_behavior()
	if referee != null and is_instance_valid(referee):
		referee.call("set_bot_behavior", active_ref_behavior)
	ref_manual_meter = 0.0
	ref_bad_call_timer = 0.0
	_init_ref_authority_states()
	relieve_all_team_pressure()
	_reset_match_stats()
	_last_skate_pos.clear()
	if arena != null:
		arena.seed_pregame_ice_wear()
	for s in skaters.values():
		if is_instance_valid(s):
			_ensure_player_stat(s)
	time_remaining = float(GameConfig.match_settings.get("match_minutes", 4)) * 60.0
	if hud != null:
		hud.hide_game_over()
	_start_faceoff()
	_set_mouse_captured(true)
	_broadcast_event("rematch", {})


func _on_glass_shattered(pane_id: int, impact_pos: Vector3) -> void:
	SoundSynth.play_sfx("crowd_ooh", -2.5, 1.0)
	if arena != null:
		arena.trigger_crowd_react(2.0)
	if NetworkManager.is_host:
		_broadcast_event("glass_break", {
			"id": pane_id,
			"x": snappedf(impact_pos.x, 0.05),
			"y": snappedf(impact_pos.y, 0.05),
			"z": snappedf(impact_pos.z, 0.05),
		})


func _on_body_check(checker_name: String, checker_team: int, victim_name: String, victim_team: int, hit_type: String) -> void:
	# Skip light checks in the kill feed — keep only important stats (knockdowns, boarding, glass, trips, ref/goalie hits, faceoffs, penalties)!
	if hit_type == "CHECKED" or hit_type == "FRIENDLY BONK":
		return
	if hit_type == "LAID OUT" or hit_type == "BOARDED" or hit_type == "OVER THE BOARDS" or hit_type == "INTO THE BENCH":
		SoundSynth.play_sfx("crowd_ooh", -4.0, randf_range(0.95, 1.06))
		if arena != null:
			arena.trigger_crowd_react(1.4)
	if not is_free_skate and checker_team != victim_team:
		for s in skaters.values():
			var sp := s as PlayerController
			if sp != null and is_instance_valid(sp) and sp.display_name == checker_name and sp.team == checker_team:
				_inc_player_stat(sp, "hits", 1)
				break
		if hit_type in ["LAID OUT", "BOARDED", "OVER THE BOARDS", "INTO THE BENCH"]:
			add_team_pressure(checker_team, TEAM_PRESSURE_CHECK_GAIN)
	if hud != null:
		hud.add_kill_feed_entry(checker_name, checker_team, victim_name, victim_team, hit_type)
	_broadcast_event("check", {
		"cn": checker_name,
		"ct": checker_team,
		"vn": victim_name,
		"vt": victim_team,
		"ht": hit_type,
	})


func _on_shot_blocked(blocker: Node, shooter_name: String, shooter_team: int, block_kind: String) -> void:
	if blocker == null or not is_instance_valid(blocker):
		return
	var blocker_name := str(blocker.get("display_name"))
	var blocker_team := int(blocker.get("team"))
	var target_name := shooter_name if not shooter_name.is_empty() else "SHOT"
	if hud != null:
		hud.add_kill_feed_entry(blocker_name, blocker_team, target_name, shooter_team, block_kind)
	_broadcast_event("check", {
		"cn": blocker_name,
		"ct": blocker_team,
		"vn": target_name,
		"vt": shooter_team,
		"ht": block_kind,
	})


func _on_call_for_pass(requester: PlayerController) -> void:
	if is_free_skate and puck != null and is_instance_valid(requester):
		match practice_drill:
			"goalie_drill":
				if _shooter_bot != null and is_instance_valid(_shooter_bot):
					_start_practice_goalie_rep()
				else:
					puck.reset_for_faceoff(Vector3(0.0, 0.14, -GameConfig.GOAL_LINE_Z + 3.2))
				return
			"one_timer":
				if _feeder_bot != null and is_instance_valid(_feeder_bot):
					var ai_feed := _feeder_bot.get_node_or_null("BotAI") as BotAI
					if ai_feed != null:
						ai_feed.request_immediate_feed()
						return
			"breakaway":
				_start_practice_breakaway_rep()
				return
			"faceoff_lab":
				_start_next_faceoff_lab_rep()
				return
			"target_sniping":
				var fwd := -requester.global_transform.basis.z
				puck.reset_for_faceoff(requester.global_position + fwd * 1.25 + Vector3(0.0, 0.14, 0.0))
				puck.register_touch(requester.player_id, requester.display_name, requester.team, false)
				return
	for s in skaters.values():
		var s_pc := s as PlayerController
		if s_pc != null and is_instance_valid(s_pc) and s_pc.is_bot and s_pc.team == requester.team:
			var ai_bot := s_pc.get_node_or_null("BotAI") as BotAI
			if ai_bot != null:
				ai_bot.notify_pass_request(requester)


func _uses_faceoff_duel() -> bool:
	return _practice_ctrl.uses_faceoff_duel()

func _sync_practice_scene_nodes() -> void:
	_practice_ctrl.sync_practice_scene_nodes()

func _mount_training_mode() -> void:
	_practice_ctrl.mount_training_mode()

func configure_for_training_lesson(lesson: Dictionary) -> void:
	_practice_ctrl.configure_for_training_lesson(lesson)

func set_practice_drill(drill_id: String, enable_shooter_bot: bool = true) -> void:
	_practice_ctrl.set_practice_drill(drill_id, enable_shooter_bot)

func reset_practice_rep() -> void:
	_practice_ctrl.reset_practice_rep()

func _show_practice_drill_banner() -> void:
	_practice_ctrl.show_practice_drill_banner()

func toggle_practice_goalie() -> void:
	_practice_ctrl.toggle_practice_goalie()

func toggle_practice_shooter_bot() -> void:
	_practice_ctrl.toggle_practice_shooter_bot()

func _rebuild_free_skate_session() -> void:
	_practice_ctrl.rebuild_free_skate_session()

func _start_practice_goalie_rep() -> void:
	_practice_ctrl.start_practice_goalie_rep()

func _start_practice_feeder_rep() -> void:
	_practice_ctrl.start_practice_feeder_rep()

func _on_practice_feeder_pass() -> void:
	_practice_ctrl.on_practice_feeder_pass()

func _start_practice_breakaway_rep() -> void:
	_practice_ctrl.start_practice_breakaway_rep()

func _start_next_faceoff_lab_rep() -> void:
	_practice_ctrl.start_next_faceoff_lab_rep()

func _on_practice_bot_shot() -> void:
	_practice_ctrl.on_practice_bot_shot()

func _mount_practice_targets() -> void:
	_practice_ctrl.mount_practice_targets()

func push_ref_cue(tag: String, color: Color, duration: float = 1.2) -> void:
	if _ref_mode_ctrl != null:
		_ref_mode_ctrl.push_ref_cue(tag, color, duration)
	if hud != null:
		hud.trigger_reticle_pulse(color, "denied")


func trigger_ref_success_pulse() -> void:
	if hud != null and is_ref_mode:
		hud.trigger_reticle_pulse(Color(0.28, 0.96, 0.72), "success")


func trigger_ref_denied(auth_short: bool = false) -> void:
	SoundSynth.play_sfx("ui_pop", -5.0, 0.72)
	if hud != null and is_ref_mode:
		if auth_short:
			hud.trigger_ref_auth_denied()
		else:
			hud.trigger_reticle_pulse(Color(1.0, 0.56, 0.30), "denied")


func _broadcast_snapshot() -> void:
	var sk_arr := []
	for pid in skaters.keys():
		var s: PlayerController = skaters[pid]
		if not is_instance_valid(s):
			continue
		sk_arr.append([
			int(pid),
			snappedf(s.global_position.x, 0.02),
			snappedf(s.global_position.y, 0.02),
			snappedf(s.global_position.z, 0.02),
			snappedf(s.look_yaw, 0.01),
			snappedf(s.stick.stick_offset.x if s.stick else 0.0, 0.02),
			snappedf(s.stick.stick_offset.y if s.stick else 0.0, 0.02),
			snappedf(s.stick.charge_amount if s.stick else 0.0, 0.02),
			s.is_goalie_exhausted(),
			snappedf(s.stamina, 0.02),
			s.turbo_active,
			s.is_crouching,
		])
	var ref_arr := []
	for r_i in range(referees.size()):
		var rn := referees[r_i]
		if rn == null or not is_instance_valid(rn):
			continue
		var rvel: Vector3 = (rn as CharacterBody3D).velocity if rn is CharacterBody3D else Vector3.ZERO
		ref_arr.append([
			r_i,
			snappedf(rn.global_position.x, 0.02),
			snappedf(rn.global_position.y, 0.02),
			snappedf(rn.global_position.z, 0.02),
			snappedf(float(rn.get("look_yaw")), 0.01),
			snappedf(float(rn.get("look_pitch")), 0.01),
			snappedf(rvel.x, 0.05),
			snappedf(rvel.z, 0.05),
			int(rn.get("active_signal")),
		])
	NetworkManager.send_relay({
		"kind": "snap",
		"p": [
			snappedf(puck.global_position.x, 0.02),
			snappedf(puck.global_position.y, 0.02),
			snappedf(puck.global_position.z, 0.02),
			snappedf(puck.linear_velocity.x, 0.05),
			snappedf(puck.linear_velocity.y, 0.05),
			snappedf(puck.linear_velocity.z, 0.05),
			puck.is_power_shot,
			puck.last_touch_team,
		],
		"s": sk_arr,
		"r": ref_arr,
		"bs": blue_score,
		"cs": coral_score,
		"t": snappedf(time_remaining, 0.1),
		"ot": is_overtime,
		"ph": phase,
	}, 0)


func _broadcast_event(ev_name: String, data: Dictionary) -> void:
	if not NetworkManager.is_online or not NetworkManager.is_host:
		return
	NetworkManager.send_relay({"kind": "ev", "ev": ev_name, "d": data}, 0)


func _on_relay_message(from_peer: int, payload: Dictionary) -> void:
	var kind := str(payload.get("kind", ""))
	if kind == "inp" and NetworkManager.is_host:
		if skaters.has(from_peer):
			skaters[from_peer].apply_remote_input(payload.get("d", {}))
	elif kind == "ref_state" and NetworkManager.is_host:
		var rd: Dictionary = payload.get("d", {})
		for rn in referees:
			if rn != null and is_instance_valid(rn) and int(rn.get("ref_peer_id")) == from_peer and not bool(rn.get("is_local_human")):
				rn.call(
					"apply_network_pose",
					Vector3(float(rd.get("x", rn.global_position.x)), float(rd.get("y", rn.global_position.y)), float(rd.get("z", rn.global_position.z))),
					float(rd.get("yw", float(rn.get("look_yaw")))),
					float(rd.get("pt", float(rn.get("look_pitch")))),
					Vector3(float(rd.get("vx", 0.0)), 0.0, float(rd.get("vz", 0.0))),
					int(rd.get("sg", -1))
				)
				break
	elif kind == "fo" and NetworkManager.is_host:
		if skaters.has(from_peer) and phase == Phase.COUNTDOWN:
			var sc: PlayerController = skaters[from_peer]
			if sc == _faceoff_blue_center or sc == _faceoff_coral_center:
				var mv := clampi(int(payload.get("m", 0)), FaceoffMove.NONE, FaceoffMove.TIE_UP)
				if mv != FaceoffMove.NONE:
					var pick_time := _faceoff_drop_elapsed if _faceoff_dropping else (10.0 + _phase_timer)
					set_faceoff_pick(sc.team, mv, pick_time, _faceoff_dropping)
	elif kind == "snap" and not NetworkManager.is_host:
		var p_arr: Array = payload.get("p", [])
		if p_arr.size() >= 8:
			puck.apply_network_state(
				Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2])),
				Vector3(float(p_arr[3]), float(p_arr[4]), float(p_arr[5])),
				bool(p_arr[6]),
				int(p_arr[7])
			)
		for row in payload.get("s", []):
			if typeof(row) == TYPE_ARRAY and row.size() >= 8:
				var pid := int(row[0])
				if skaters.has(pid):
					skaters[pid].apply_network_snapshot(
						Vector3(float(row[1]), float(row[2]), float(row[3])),
						float(row[4]),
						Vector2(float(row[5]), float(row[6])),
						float(row[7]),
						bool(row[8]) if row.size() >= 9 else false,
						float(row[9]) if row.size() >= 10 else -1.0,
						bool(row[10]) if row.size() >= 11 else false,
						bool(row[11]) if row.size() >= 12 else false
					)
		for rrow in payload.get("r", []):
			if typeof(rrow) == TYPE_ARRAY and rrow.size() >= 9:
				var r_i := int(rrow[0])
				if r_i >= 0 and r_i < referees.size():
					var rn := referees[r_i]
					if rn != null and is_instance_valid(rn) and not bool(rn.get("is_local_human")):
						rn.call(
							"apply_network_pose",
							Vector3(float(rrow[1]), float(rrow[2]), float(rrow[3])),
							float(rrow[4]),
							float(rrow[5]),
							Vector3(float(rrow[6]), 0.0, float(rrow[7])),
							int(rrow[8])
						)
		blue_score = int(payload.get("bs", blue_score))
		coral_score = int(payload.get("cs", coral_score))
		time_remaining = float(payload.get("t", time_remaining))
		is_overtime = bool(payload.get("ot", is_overtime))
		phase = int(payload.get("ph", phase))
	elif kind == "ev" and not NetworkManager.is_host:
		var ev := str(payload.get("ev", ""))
		var d: Dictionary = payload.get("d", {})
		if ev == "goal":
			blue_score = int(d.get("bs", blue_score))
			coral_score = int(d.get("cs", coral_score))
			var st := int(d.get("team", 0))
			_last_scoring_team = st
			_last_scorer_id = int(d.get("sid", -1))
			var gz := GameConfig.GOAL_LINE_Z if st == GameConfig.TEAM_BLUE else -GameConfig.GOAL_LINE_Z
			_last_goal_pos = Vector3(0.0, 0.0, gz)
			_play_goal_fx(st, str(d.get("scorer", "")), str(d.get("assist", "")), _last_goal_pos)
		elif ev == "celly":
			var c_pid := int(d.get("pid", -1))
			var c_type := int(d.get("ct", 0))
			if skaters.has(c_pid) and is_instance_valid(skaters[c_pid]):
				var sp := skaters[c_pid] as PlayerController
				if sp != null and not sp.is_local_human:
					sp.trigger_celebration(c_type, false)
		elif ev == "gameover":
			if _replay_active:
				_end_goal_replay()
			_replay_pending = false
			blue_score = int(d.get("bs", blue_score))
			coral_score = int(d.get("cs", coral_score))
			phase = Phase.GAME_OVER
			_set_mouse_captured(false)
			if hud != null:
				hud.show_game_over(int(d.get("winner", 0)), blue_score, coral_score, d.get("summary", {}))
		elif ev == "rematch":
			if arena != null:
				arena.restore_all_glass()
			if hud != null:
				hud.hide_game_over()
			_set_mouse_captured(true)
		elif ev == "faceoff_drop":
			_faceoff_dropping = true
			_faceoff_drop_timer = FACEOFF_FALL_DURATION
			_faceoff_drop_elapsed = 0.0
			var drop_pos := Vector3(float(d.get("dx", _current_faceoff_spot.x)), float(d.get("dy", 1.24)), float(d.get("dz", _current_faceoff_spot.z)))
			if referee != null and is_instance_valid(referee):
				referee.trigger_puck_drop()
			if puck != null and is_instance_valid(puck):
				puck.drop_for_faceoff(drop_pos)
			SoundSynth.play_sfx_3d("ui_pop", drop_pos, -5.0, 1.35, 28.0, 6.0)
		elif ev == "faceoff":
			_faceoff_dropping = false
			if arena != null:
				arena.restore_all_glass()
			if referee != null and is_instance_valid(referee) and int(referee.get("state")) == 0:
				referee.trigger_puck_drop()
			SoundSynth.play_sfx("faceoff", -1.0)
			if hud != null and d.has("ft"):
				hud.add_kill_feed_entry(str(d.get("wn", "FACEOFF")), int(d.get("wt", GameConfig.TEAM_SPECTATOR)), str(d.get("ln", "")), int(d.get("lt", GameConfig.TEAM_SPECTATOR)), str(d.get("ft", "WON FACEOFF")))
		elif ev == "match_pause":
			_world_paused = bool(d.get("paused", false))
			_sync_pause_state()
		elif ev == "period_tick":
			var sl := int(d.get("s", 5))
			SoundSynth.play_sfx("period_tick", -3.5 if sl > 5 else -0.8, 0.94 + float(10 - sl) * 0.045)
		elif ev == "period_buzzer":
			SoundSynth.play_sfx("period_buzzer", 0.5)
		elif ev == "glass_break":
			if arena != null:
				arena.shatter_glass_pane(int(d.get("id", -1)), Vector3(float(d.get("x", 0.0)), float(d.get("y", 2.0)), float(d.get("z", 0.0))))
		elif ev == "stoppage":
			var stop_reason := str(d.get("reason", "OUT OF PLAY!"))
			if referee != null and is_instance_valid(referee):
				referee.trigger_whistle(puck.global_position if puck != null else Vector3.ZERO, stop_reason, bool(d.get("pen", false)))
			else:
				SoundSynth.play_sfx("whistle", -0.5, 1.0)
			if hud != null:
				hud.add_kill_feed_entry(stop_reason.trim_suffix("!"), GameConfig.TEAM_REFEREE, str(d.get("label", "CENTER ICE")), GameConfig.TEAM_SPECTATOR, "WHISTLE")
		elif ev == "check":
			if hud != null:
				hud.add_kill_feed_entry(str(d.get("cn", "")), int(d.get("ct", 0)), str(d.get("vn", "")), int(d.get("vt", 1)), str(d.get("ht", "CHECKED")))
		elif ev == "overtime":
			if referee != null and is_instance_valid(referee):
				referee.trigger_whistle(Vector3.ZERO, "OVERTIME!", false)
			else:
				SoundSynth.play_sfx("whistle", -1.0, 1.05)
			if hud != null:
				hud.add_kill_feed_entry("OVERTIME", GameConfig.TEAM_REFEREE, "NEXT GOAL WINS!", GameConfig.TEAM_SPECTATOR, "SUDDEN DEATH")
		elif ev == "skip_intro":
			if _intro_active:
				skip_match_intro(false)
		elif ev == "intro_skip_vote":
			if _intro_active and NetworkManager.is_host:
				_intro_ctrl.register_skip_vote(from_peer)
		elif ev == "intro_skip_tally":
			if _intro_active and not NetworkManager.is_host:
				_intro_ctrl.apply_skip_tally(
					int(d.get("votes", 0)),
					int(d.get("needed", 1)),
					int(d.get("total", 1)),
					d.get("voters", [])
				)
		elif ev == "ref_call_lock":
			var lock_ref := int(d.get("ref", -1))
			if lock_ref < 0:
				active_call_ref_idx = -1
				active_call_kind = ""
				active_call_lock_timer = 0.0
			else:
				active_call_ref_idx = lock_ref
				active_call_kind = str(d.get("ck", "call"))
				active_call_lock_timer = float(d.get("dur", 2.4))
		elif ev == "ref_unit_sync":
			ref_unit_credibility = clampf(float(d.get("cred", ref_unit_credibility)), 0.30, 1.25)
			_recompute_ref_unit_rates()


func _on_room_updated(_players: Array, _settings: Dictionary, in_match: bool) -> void:
	if not in_match and NetworkManager.is_online:
		if _returning_to_lobby:
			return
		_returning_to_lobby = true
		_set_mouse_captured(false)
		return_to_lobby_requested.emit()
		return
	if not is_free_skate and not is_training_mode:
		sync_live_roster_from_room()
	if _intro_active and phase == Phase.INTRO and _intro_ctrl != null:
		_intro_ctrl.on_roster_changed()
	if hud != null:
		hud.refresh_live_session_panel()
		if phase == Phase.GAME_OVER:
			hud.refresh_game_over_controls()


func _on_hud_switch_role_requested(team: int, is_goalie: bool) -> void:
	if not NetworkManager.can_peer_take_role(NetworkManager.local_peer_id, team, is_goalie, NetworkManager.is_host):
		if hud != null:
			if team == GameConfig.TEAM_REFEREE:
				hud.add_kill_feed_entry("ROOM", GameConfig.TEAM_SPECTATOR, "REF HOST-ASSIGNED ONLY", GameConfig.TEAM_SPECTATOR, "DENIED")
			elif team == GameConfig.TEAM_BLUE or team == GameConfig.TEAM_CORAL:
				hud.add_kill_feed_entry("ROOM", GameConfig.TEAM_SPECTATOR, "TEAM SLOT UNAVAILABLE", GameConfig.TEAM_SPECTATOR, "DENIED")
		return
	NetworkManager.set_local_meta(team, true, GameConfig.helmet_color_index, is_goalie)


func _on_hud_host_assign_ref_requested(target_peer_id: int, assign_as_ref: bool) -> void:
	if not NetworkManager.is_host:
		return
	if not NetworkManager.host_assign_ref(target_peer_id, assign_as_ref):
		if hud != null:
			hud.add_kill_feed_entry("ROOM", GameConfig.TEAM_SPECTATOR, "REF SLOTS FULL (MAX %d)" % NetworkManager.get_room_max_refs(), GameConfig.TEAM_SPECTATOR, "DENIED")


func _on_hud_host_toggle_midgame_join() -> void:
	if not NetworkManager.is_host:
		return
	var next_v := not bool(GameConfig.match_settings.get("allow_midgame_join_teams", true))
	GameConfig.match_settings["allow_midgame_join_teams"] = next_v
	GameConfig.save_settings()
	NetworkManager.update_room_settings(GameConfig.match_settings, NetworkManager.room_in_match)
	if hud != null:
		hud.add_kill_feed_entry("HOST", GameConfig.TEAM_SPECTATOR, "MID-GAME JOIN: %s" % ("ON" if next_v else "WATCHERS ONLY"), GameConfig.TEAM_SPECTATOR, "ROOM")


func _on_hud_host_toggle_open_ref() -> void:
	if not NetworkManager.is_host:
		return
	var next_v := not bool(GameConfig.match_settings.get("allow_open_ref", false))
	GameConfig.match_settings["allow_open_ref"] = next_v
	GameConfig.save_settings()
	NetworkManager.update_room_settings(GameConfig.match_settings, NetworkManager.room_in_match)
	if hud != null:
		hud.add_kill_feed_entry("HOST", GameConfig.TEAM_SPECTATOR, "REF ACCESS: %s" % ("OPEN" if next_v else "HOST ONLY"), GameConfig.TEAM_SPECTATOR, "ROOM")


func _despawn_skater(pid: int) -> void:
	if not skaters.has(pid):
		return
	var pc: PlayerController = skaters[pid] as PlayerController
	skaters.erase(pid)
	penalty_box_timers.erase(pid)
	if pc != null and is_instance_valid(pc):
		if pc == local_player:
			local_player = null
		if pc == _faceoff_blue_center:
			_faceoff_blue_center = null
		if pc == _faceoff_coral_center:
			_faceoff_coral_center = null
		remove_child(pc)
		pc.queue_free()


func _pick_next_bot_id() -> int:
	var bid := 100
	while skaters.has(bid):
		bid += 1
	return bid


func sync_live_roster_from_room() -> void:
	# Hot-syncs players joining on the fly as watchers, switching into Blue/Coral skater or goalie slots,
	# or being promoted/demoted as Referee by the Host — without ever resetting the live match!
	if is_free_skate or is_training_mode:
		return
	# Keep simulation authority in sync if host migrated on disconnect so the match never freezes!
	if puck != null and is_instance_valid(puck):
		puck.is_authoritative = NetworkManager.is_host
		if NetworkManager.is_host and not puck.held_for_faceoff:
			puck.freeze = false
	for s in skaters.values():
		if is_instance_valid(s):
			s.is_authoritative = NetworkManager.is_host
	active_team_size = clampi(int(GameConfig.match_settings.get("team_size", 3)), 1, GameConfig.MAX_TEAM_SKATERS)
	var fill_bots := bool(GameConfig.match_settings.get("fill_bots", true))
	var use_goalies := bool(GameConfig.match_settings.get("goalie_bots", true))

	var desired_humans: Dictionary = {} # peerId -> room_player dict (team 0 or 1)
	var desired_ref_peers: Array[int] = []
	var desired_ref_names: Dictionary = {}
	var desired_ref_apps: Dictionary = {}
	for p in NetworkManager.room_players:
		var pid := int(p.get("peerId", -1))
		var tm := int(p.get("team", GameConfig.TEAM_SPECTATOR))
		if tm == GameConfig.TEAM_BLUE or tm == GameConfig.TEAM_CORAL:
			desired_humans[pid] = p
		elif tm == GameConfig.TEAM_REFEREE:
			desired_ref_peers.append(pid)
			desired_ref_names[pid] = str(p.get("name", "Referee"))
			desired_ref_apps[pid] = p.get("appearance", {})

	# 1. Remove any human skater whose peer left, became Spectator/Ref, or switched team/goalie role
	var remove_ids: Array[int] = []
	for pid in skaters.keys():
		var pc: PlayerController = skaters[pid] as PlayerController
		if pc == null or not is_instance_valid(pc) or pc.is_bot:
			continue
		if not desired_humans.has(int(pid)):
			remove_ids.append(int(pid))
		else:
			var want: Dictionary = desired_humans[int(pid)]
			if pc.team != int(want.get("team", 0)) or pc.is_goalie != bool(want.get("isGoalie", false)):
				remove_ids.append(int(pid))
	for rid in remove_ids:
		_despawn_skater(rid)

	# 2. Spawn newly joined / role-switched human skaters or goalies (replacing a bot slot cleanly if full!)
	for pid in desired_humans.keys():
		if skaters.has(int(pid)):
			continue
		var p: Dictionary = desired_humans[pid]
		var tm := int(p.get("team", GameConfig.TEAM_BLUE))
		var want_g := bool(p.get("isGoalie", false))
		var spawn_pos := Vector3(0.0, 0.1, (-GameConfig.GOAL_LINE_Z + 1.4) if tm == GameConfig.TEAM_BLUE else (GameConfig.GOAL_LINE_Z - 1.4)) if want_g else Vector3(-(GameConfig.RINK_HALF_WIDTH - 2.0), 0.1, -5.0 if tm == GameConfig.TEAM_BLUE else 5.0)
		var spawn_yaw := PI if tm == GameConfig.TEAM_BLUE else 0.0
		if want_g:
			# Swap out existing AI goalie on this team if present!
			for spid in skaters.keys():
				var spc: PlayerController = skaters[spid] as PlayerController
				if spc != null and is_instance_valid(spc) and spc.is_bot and spc.is_goalie and spc.team == tm:
					spawn_pos = spc.global_position
					spawn_yaw = spc.look_yaw
					_despawn_skater(int(spid))
					break
		else:
			# If team already has >= active_team_size skaters, swap out one AI skater cleanly!
			var team_sk_count := 0
			var bot_swap_id := -1
			for spid in skaters.keys():
				var spc: PlayerController = skaters[spid] as PlayerController
				if spc != null and is_instance_valid(spc) and not spc.is_goalie and spc.team == tm:
					team_sk_count += 1
					if spc.is_bot and bot_swap_id < 0:
						bot_swap_id = int(spid)
			if team_sk_count >= active_team_size and bot_swap_id >= 0:
				var old_bot: PlayerController = skaters[bot_swap_id] as PlayerController
				if old_bot != null and is_instance_valid(old_bot):
					spawn_pos = old_bot.global_position
					spawn_yaw = old_bot.look_yaw
				_despawn_skater(bot_swap_id)
		var entry := {
			"id": int(pid),
			"name": str(p.get("name", "Skater")),
			"team": tm,
			"color": int(p.get("colorIndex", 0)),
			"bot": false,
			"goalie": want_g,
			"appearance": p.get("appearance", {}),
		}
		var new_pc := _spawn_skater_from_entry(entry)
		new_pc.set_spawn(spawn_pos, spawn_yaw)

	# 3. Refill vacated bot slots if fill_bots / goalie_bots are ON
	for tm in [GameConfig.TEAM_BLUE, GameConfig.TEAM_CORAL]:
		var sk_cnt := 0
		var has_g := false
		for s in skaters.values():
			var pc := s as PlayerController
			if pc != null and is_instance_valid(pc) and pc.team == tm:
				if pc.is_goalie:
					has_g = true
				else:
					sk_cnt += 1
		if fill_bots and int(GameConfig.match_settings.get("bots_per_team", 2)) > 0:
			var need := maxi(0, active_team_size - sk_cnt)
			var archs := _pick_team_bot_archetypes(need)
			for i in range(need):
				var bid := _pick_next_bot_id()
				var arch: int = archs[i]
				var b_entry := {"id": bid, "name": _make_bot_name(arch, bid), "team": tm, "color": bid % 6, "bot": true, "goalie": false, "archetype": arch}
				var b_pc := _spawn_skater_from_entry(b_entry)
				b_pc.set_spawn(Vector3(-(GameConfig.RINK_HALF_WIDTH - 2.2), 0.1, (-4.5 - float(i) * 1.5) if tm == GameConfig.TEAM_BLUE else (4.5 + float(i) * 1.5)), PI if tm == GameConfig.TEAM_BLUE else 0.0)
		if use_goalies and not has_g:
			var gid := 900 if tm == GameConfig.TEAM_BLUE else 901
			if skaters.has(gid):
				gid = _pick_next_bot_id()
			var gstyle := _pick_goalie_style()
			var g_entry := {
				"id": gid,
				"name": ("Goalie Berry (%s)" if tm == GameConfig.TEAM_BLUE else "Goalie Peach (%s)") % BotAI.get_goalie_style_label(gstyle),
				"team": tm,
				"color": tm,
				"bot": true,
				"goalie": true,
				"goalie_style": gstyle,
			}
			var g_pc := _spawn_skater_from_entry(g_entry)
			g_pc.set_spawn(Vector3(0.0, 0.1, (-GameConfig.GOAL_LINE_Z + 1.4) if tm == GameConfig.TEAM_BLUE else (GameConfig.GOAL_LINE_Z - 1.4)), PI if tm == GameConfig.TEAM_BLUE else 0.0)

	_skaters_cache = skaters.values()

	# 4. Sync Referee human assignments & local player / ref / spectator camera seamlessly!
	var local_entry := NetworkManager.get_local_player_entry()
	var local_team := int(local_entry.get("team", GameConfig.TEAM_SPECTATOR)) if not local_entry.is_empty() else GameConfig.TEAM_SPECTATOR
	var was_ref := is_ref_mode
	is_ref_mode = (local_team == GameConfig.TEAM_REFEREE)
	is_spectator = (not is_ref_mode) and (local_player == null or not is_instance_valid(local_player))

	if not referees.is_empty():
		var new_local_ref_idx := 0
		for r_i in range(referees.size()):
			var r_node := referees[r_i]
			if r_node == null or not is_instance_valid(r_node):
				continue
			var other_r: Node3D = referees[1 - r_i] if referees.size() == 2 else null
			var peer_for_slot := desired_ref_peers[r_i] if r_i < desired_ref_peers.size() else -1
			var name_for_slot: String = str(desired_ref_names.get(peer_for_slot, "")) if peer_for_slot > 0 else ""
			var is_local_slot := is_ref_mode and ((peer_for_slot == NetworkManager.local_peer_id) or (desired_ref_peers.is_empty() and r_i == 0))
			if is_local_slot:
				new_local_ref_idx = r_i
			r_node.call("configure_ref_role", r_i, is_two_ref_mode, other_r, peer_for_slot, name_for_slot)
			if r_node.has_method("apply_ref_appearance"):
				if is_local_slot:
					r_node.call("apply_ref_appearance", GameConfig.appearance_to_style_opts(GameConfig.get_local_appearance_dict()))
				elif peer_for_slot > 0 and typeof(desired_ref_apps.get(peer_for_slot, null)) == TYPE_DICTIONARY and not (desired_ref_apps[peer_for_slot] as Dictionary).is_empty():
					r_node.call("apply_ref_appearance", GameConfig.appearance_to_style_opts(desired_ref_apps[peer_for_slot]))
				else:
					r_node.call("apply_ref_appearance", {})
			if is_local_slot:
				r_node.call("enable_player_control", true)
			else:
				r_node.set("is_player_controlled", peer_for_slot > 0)
				r_node.set("is_local_human", false)
				var rcam := r_node.get("camera") as Camera3D
				if rcam != null:
					rcam.current = false
				if r_node.has_method("_set_first_person_visuals"):
					r_node.call("_set_first_person_visuals", false)
		local_ref_idx = new_local_ref_idx
		referee = referees[local_ref_idx] if local_ref_idx < referees.size() else referees[0]
		partner_referee = referees[1 - local_ref_idx] if referees.size() == 2 else null

	if puck != null and is_instance_valid(puck):
		puck.set_ref_highlight(is_ref_mode)

	if is_ref_mode != was_ref:
		GameConfig.release_held_actions()

	if is_ref_mode and referee != null and is_instance_valid(referee):
		_clear_spectator_fp_hide()
		if not was_ref and hud != null:
			hud.add_kill_feed_entry("YOU", GameConfig.TEAM_REFEREE, "REFEREE", GameConfig.TEAM_REFEREE, "ROLE")
	elif local_player != null and is_instance_valid(local_player):
		_clear_spectator_fp_hide()
		if local_player.camera != null:
			local_player.camera.current = true
		if local_player.avatar != null:
			local_player.avatar.set_first_person(not GameConfig.third_person_camera)
		if was_ref:
			close_manual_penalty_wheel()
			if hud != null:
				hud.add_kill_feed_entry("YOU", local_player.team, GameConfig.get_team_name(local_player.team), local_player.team, "ROLE")
	else:
		is_spectator = true
		if was_ref:
			close_manual_penalty_wheel()
			if hud != null:
				hud.add_kill_feed_entry("YOU", GameConfig.TEAM_SPECTATOR, "WATCHER", GameConfig.TEAM_SPECTATOR, "ROLE")
		if spectator_camera != null:
			spectator_camera.current = true
		if _spectator_listener != null and DisplayServer.get_name() != "headless":
			_spectator_listener.make_current()


func _update_hud_and_jumbotron() -> void:
	var clock_str := _format_clock(time_remaining)
	if is_training_mode and training_manager != null:
		clock_str = "TRAINING"
	elif is_free_skate:
		match practice_drill:
			"goalie_drill":
				clock_str = "GOALIE DRILL" if practice_shooter_bot else "GOALIE FREE"
			"one_timer":
				clock_str = "ONE-TIMERS %d/%d" % [practice_targets.get_hit_count(), practice_targets.get_total_count()] if practice_targets != null else "ONE-TIMERS"
			"breakaway":
				clock_str = "BREAKAWAY"
			"faceoff_lab":
				clock_str = "FACEOFF LAB"
			"ref_practice":
				clock_str = "REF PRACTICE"
			_:
				clock_str = ("TARGETS %d/%d" % [practice_targets.get_hit_count(), practice_targets.get_total_count()]) if practice_targets != null else "PRACTICE"
	elif is_overtime:
		clock_str = "OT!"
	if arena != null:
		arena.update_jumbotron(blue_score, coral_score, clock_str)
	if hud != null:
		var active_actor: Node3D = referee if (is_ref_mode and referee != null) else local_player
		var charge := local_player.stick.charge_amount if (not is_ref_mode and local_player != null and local_player.stick != null) else 0.0
		var stamina_ratio := 1.0
		if active_actor != null:
			if active_actor.has_method("get_stamina_ratio"):
				stamina_ratio = float(active_actor.call("get_stamina_ratio"))
			else:
				stamina_ratio = float(active_actor.get("stamina")) / PlayerController.MAX_STAMINA
		var stamina_active := false
		if is_ref_mode and referee != null:
			stamina_active = bool(referee.get("turbo_active"))
		elif local_player != null:
			stamina_active = local_player.dash_timer > 0.0
		var stamina_usable := true
		if active_actor != null:
			if active_actor.has_method("is_stamina_usable"):
				stamina_usable = bool(active_actor.call("is_stamina_usable"))
			elif active_actor.has_method("is_turbo_usable"):
				stamina_usable = bool(active_actor.call("is_turbo_usable"))
		var aim_high := local_player.input_aim_high if (not is_ref_mode and local_player != null) else false
		var actor_vel: Vector3 = active_actor.velocity if (active_actor is CharacterBody3D) else Vector3.ZERO
		var speed := Vector2(actor_vel.x, actor_vel.z).length()
		var is_goalie_hud := (not is_ref_mode) and local_player != null and local_player.is_goalie
		var min_threshold := 0.25 if (is_ref_mode or is_goalie_hud) else (PlayerController.SHOT_MIN_STAMINA / PlayerController.MAX_STAMINA)
		hud.update_hud(blue_score, coral_score, clock_str, charge, stamina_ratio, stamina_active, stamina_usable, aim_high, speed, NetworkManager.room_code, NetworkManager.ping_ms, is_goalie_hud, min_threshold)
		var taking_faceoff := (not is_ref_mode) and (not is_spectator) and _is_local_centerman()
		hud.set_faceoff_ui(phase == Phase.COUNTDOWN and _uses_faceoff_duel() and taking_faceoff, _local_faceoff_move, taking_faceoff, _faceoff_dropping, referee != null)
		var show_celly_ui := (
			phase == Phase.GOAL_CELEBRATION
			and not _replay_active
			and not is_spectator
			and not is_ref_mode
			and local_player != null
			and is_instance_valid(local_player)
			and local_player.team == _last_scoring_team
		)
		var is_local_scorer := show_celly_ui and local_player.player_id == _last_scorer_id
		var team_col := GameConfig.get_team_color(_last_scoring_team) if _last_scoring_team >= 0 else Color(0.24, 0.88, 1.0)
		hud.set_celebration_ui(show_celly_ui, is_local_scorer, team_col)
		_update_penalty_and_ref_hud()
		_update_spectator_hud()
		_update_screen_indicators()


func _evaluate_local_ref_puck_sight(cam: Camera3D, p_world: Vector3, in_view: bool, dist_p: float) -> Dictionary:
	# Returns {"quality": 0.0..1.0 (Red -> Yellow -> Green), "blocked": bool}
	if not in_view:
		return {"quality": 0.0, "blocked": false}

	var eye := cam.global_position
	var to_p := p_world - eye
	var ray_len := to_p.length()
	if ray_len < 0.05:
		return {"quality": 1.0, "blocked": false}
	var ray_dir := to_p / ray_len
	var cam_fwd := -cam.global_transform.basis.z
	var dot_val := cam_fwd.dot(ray_dir)

	# 1. View-angle centering: dead-center (<= ~28 deg) = 1.0 (green), mid-screen = yellow, screen edges = orange/red
	var view_score := 1.0
	if dot_val >= 0.88:
		view_score = 1.0
	elif dot_val >= 0.62:
		view_score = lerpf(0.48, 1.0, (dot_val - 0.62) / 0.26)
	else:
		view_score = lerpf(0.14, 0.48, clampf((dot_val - 0.35) / 0.27, 0.0, 1.0))

	# 2. Distance falloff: close/mid rink = 1.0 (green), far end of rink eases toward yellow
	var dist_score := lerpf(1.0, 0.56, clampf((dist_p - 21.0) / 23.0, 0.0, 1.0))

	# 3. Line-of-sight occlusion: static boards/nets (physics raycast on layer 1) + skater/goalie bodies
	var occ_score := 1.0
	var blocked := false

	var world_3d := get_world_3d()
	if world_3d != null and world_3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(eye, p_world, 1)
		q.collide_with_areas = false
		q.collide_with_bodies = true
		if puck != null and is_instance_valid(puck):
			q.exclude = [puck.get_rid()]
		var hit := world_3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hit_col: Object = hit.get("collider", null)
			if hit_col is Node and (hit_col as Node).is_in_group("rink_glass"):
				occ_score *= 0.82
			else:
				occ_score = 0.06
				blocked = true

	if occ_score > 0.10:
		var flat_dir := Vector3(ray_dir.x, 0.0, ray_dir.z)
		var flat_len := flat_dir.length()
		var total_flat := Vector2(p_world.x - eye.x, p_world.z - eye.z).length()
		if flat_len >= 0.001 and total_flat >= 0.05:
			var flat_n := flat_dir / flat_len
			for s in _skaters_cache:
				var pc := s as PlayerController
				if pc == null or not is_instance_valid(pc) or pc.in_penalty_box:
					continue
				var spos := pc.global_position
				var t_flat := (spos.x - eye.x) * flat_n.x + (spos.z - eye.z) * flat_n.z
				if t_flat <= 0.65 or t_flat >= total_flat - 0.40:
					continue
				var frac := clampf(t_flat / total_flat, 0.0, 1.0)
				var ray_y := lerpf(eye.y, p_world.y, frac)
				var top_y := 1.55 if pc.is_goalie else 1.80
				if ray_y > spos.y + top_y:
					continue
				var dx := spos.x - (eye.x + flat_n.x * t_flat)
				var dz := spos.z - (eye.z + flat_n.z * t_flat)
				var perp := sqrt(dx * dx + dz * dz)
				var core_r := 0.72 if pc.is_goalie else 0.54
				var graze_r := 1.18 if pc.is_goalie else 0.96
				if perp <= core_r:
					occ_score *= 0.16
					blocked = true
				elif perp < graze_r:
					occ_score *= lerpf(0.28, 1.0, (perp - core_r) / (graze_r - core_r))

	return {
		"quality": clampf(view_score * dist_score * occ_score, 0.0, 1.0),
		"blocked": blocked,
	}


func _update_screen_indicators() -> void:
	if hud == null:
		return
	if is_spectator:
		hud.update_screen_indicators({"visible": false}, [])
		return
	var viewer: Node3D = referee if (is_ref_mode and referee != null) else local_player
	if viewer == null or not is_instance_valid(viewer):
		return
	var cam: Camera3D = viewer.get("camera") as Camera3D
	if cam == null or not is_instance_valid(cam):
		return
	var vp := get_viewport()
	if vp == null:
		return
	var vp_size := vp.get_visible_rect().size
	if vp_size.x < 10.0 or vp_size.y < 10.0:
		return

	var cam_inv := cam.global_transform.affine_inverse()
	var margin := 24.0
	var dt := maxf(0.001, get_process_delta_time())

	# 1. Puck indicator: off-screen directional arrow for everyone, PLUS live Red/Yellow/Green sightline reticle in Ref Mode!
	var puck_data: Dictionary = {"visible": false}
	if puck != null and is_instance_valid(puck) and phase != Phase.GAME_OVER:
		var p_world := puck.global_position + Vector3(0.0, 0.22, 0.0)
		var behind := cam.is_position_behind(p_world)
		var sp := cam.unproject_position(p_world)
		var in_view := (not behind) and sp.x >= margin and sp.x <= vp_size.x - margin and sp.y >= margin and sp.y <= vp_size.y - margin
		var dist_p := viewer.global_position.distance_to(puck.global_position)

		var ref_too_close := is_ref_mode and phase == Phase.PLAYING and ref_in_traffic
		if is_ref_mode:
			var sight_target := 1.0
			var sight_blocked := false
			if not puck.held_for_faceoff:
				var s_eval := _evaluate_local_ref_puck_sight(cam, p_world, in_view, dist_p)
				sight_target = float(s_eval["quality"])
				sight_blocked = bool(s_eval["blocked"])
			var smooth_k := 13.0 if sight_target < _ref_puck_sight_quality else 8.0
			_ref_puck_sight_quality = lerpf(_ref_puck_sight_quality, sight_target, clampf(dt * smooth_k, 0.0, 1.0))
			_ref_puck_sight_blocked = sight_blocked

		if not in_view:
			var local_p := cam_inv * p_world
			var dir_2d := Vector2(local_p.x, -local_p.y)
			if dir_2d.length_squared() < 0.0001:
				dir_2d = Vector2.DOWN
			puck_data = {
				"visible": true,
				"in_view": false,
				"ref_highlight": is_ref_mode,
				"sight_quality": _ref_puck_sight_quality,
				"sight_blocked": _ref_puck_sight_blocked,
				"too_close": ref_too_close,
				"dir": dir_2d.normalized(),
				"dist": dist_p,
				"is_power": puck.is_power_shot,
			}
		elif is_ref_mode and not puck.held_for_faceoff:
			puck_data = {
				"visible": true,
				"in_view": true,
				"ref_highlight": true,
				"sight_quality": _ref_puck_sight_quality,
				"sight_blocked": _ref_puck_sight_blocked,
				"too_close": ref_too_close,
				"screen_pos": sp,
				"dist": dist_p,
				"is_power": puck.is_power_shot,
			}

	# 2. Teammate indicators (shown for skater players; skipped in Ref Mode)
	var teammates_data: Array = []
	if phase != Phase.GAME_OVER and not is_ref_mode and local_player != null and is_instance_valid(local_player):
		var team_col := GameConfig.get_team_color(local_player.team)
		for s in _skaters_cache:
			var mate := s as PlayerController
			if mate == null or mate == local_player or not is_instance_valid(mate):
				continue
			if mate.team != local_player.team or mate.in_penalty_box:
				continue
			var head_world := mate.global_position + Vector3(0.0, 2.25, 0.0)
			var behind := cam.is_position_behind(head_world)
			var sp := cam.unproject_position(head_world)
			var in_view := (not behind) and sp.x >= margin and sp.x <= vp_size.x - margin and sp.y >= margin and sp.y <= vp_size.y - margin
			var local_m := cam_inv * (mate.global_position + Vector3(0.0, 1.1, 0.0))
			var dir_2d := Vector2(local_m.x, -local_m.y)
			if dir_2d.length_squared() < 0.0001:
				dir_2d = Vector2.LEFT
			teammates_data.append({
				"name": mate.display_name,
				"is_goalie": mate.is_goalie,
				"in_view": in_view,
				"screen_pos": sp,
				"dir": dir_2d.normalized(),
				"dist": local_player.global_position.distance_to(mate.global_position),
				"color": team_col,
			})

	hud.update_screen_indicators(puck_data, teammates_data)


func _on_infraction_committed(infraction_type: String, offender: Node, victim: Node, world_pos: Vector3) -> void:
	_officiating_ctrl.on_infraction_committed(infraction_type, offender, victim, world_pos)

func _get_ai_ref_base_call_chance(infraction_type: String) -> float:
	return _officiating_ctrl.get_ai_ref_base_call_chance(infraction_type)

func _evaluate_ai_ref_sightline(ref_node: Node3D, world_pos: Vector3, offender: Node, victim: Node) -> float:
	return _officiating_ctrl.evaluate_ai_ref_sightline(ref_node, world_pos, offender, victim)

func _on_goalie_puck_covered(goalie: PlayerController, world_pos: Vector3) -> void:
	_officiating_ctrl.on_goalie_puck_covered(goalie, world_pos)

func call_penalty(infraction_type: String, offender: PlayerController, is_manual: bool = false, is_auto_missed: bool = false, keep_current_faceoff: bool = false) -> bool:
	return _officiating_ctrl.call_penalty(infraction_type, offender, is_manual, is_auto_missed, keep_current_faceoff)

func _place_in_penalty_box(skater: PlayerController) -> void:
	_officiating_ctrl.place_in_penalty_box(skater)

func _release_from_penalty_box(pid: int, power_play_goal: bool = false) -> void:
	_officiating_ctrl.release_from_penalty_box(pid, power_play_goal)

func _step_penalties(delta: float) -> void:
	_officiating_ctrl.step_penalties(delta)

func _on_referee_hit_by_puck(impact_speed: float, _world_pos: Vector3) -> void:
	_officiating_ctrl.on_referee_hit_by_puck(impact_speed, _world_pos)

func _grant_ref_checked_authority_burst(offender: PlayerController) -> float:
	return _officiating_ctrl.grant_ref_checked_authority_burst(offender)

func is_penalty_collusion_suspect(target_team: int) -> bool:
	return _officiating_ctrl.is_penalty_collusion_suspect(target_team)

func _register_ref_clean_control_call() -> void:
	_officiating_ctrl.register_ref_clean_control_call()

func _handle_ref_collusion_check(target: PlayerController) -> bool:
	return _officiating_ctrl.handle_ref_collusion_check(target)

func get_manual_penalty_cost(idx: int) -> float:
	return _officiating_ctrl.get_manual_penalty_cost(idx)

func _consume_matching_ground_truth_infraction(target: PlayerController, pen_type: String) -> bool:
	return _officiating_ctrl.consume_matching_ground_truth_infraction(target, pen_type)

func open_manual_penalty_wheel(target: PlayerController, click_mode: bool = false) -> bool:
	return _officiating_ctrl.open_manual_penalty_wheel(target, click_mode)

func update_penalty_wheel_selection(delta_vec: Vector2) -> int:
	return _officiating_ctrl.update_penalty_wheel_selection(delta_vec)

func select_penalty_wheel_index(idx: int) -> int:
	return _officiating_ctrl.select_penalty_wheel_index(idx)

func close_manual_penalty_wheel() -> void:
	_officiating_ctrl.close_manual_penalty_wheel()

func confirm_manual_penalty_wheel() -> bool:
	return _officiating_ctrl.confirm_manual_penalty_wheel()

func get_ref_fairness_multiplier() -> float:
	return _officiating_ctrl.get_ref_fairness_multiplier()

func _record_ref_infraction_ignored(offender_team: int, clean_seen: bool) -> void:
	_officiating_ctrl.record_ref_infraction_ignored(offender_team, clean_seen)

func get_ref_warning_effectiveness() -> float:
	return _officiating_ctrl.get_ref_warning_effectiveness()

func get_ref_penalty_effectiveness() -> float:
	return _officiating_ctrl.get_ref_penalty_effectiveness()

func _record_ref_penalty_called(penalized_team: int = -1) -> void:
	_officiating_ctrl.record_ref_penalty_called(penalized_team)

func _is_skater_in_rough_play(target: PlayerController, skater_list: Array) -> bool:
	return _officiating_ctrl.is_skater_in_rough_play(target, skater_list)

func try_ref_issue_live_warning(skater_list: Array) -> bool:
	return _officiating_ctrl.try_ref_issue_live_warning(skater_list)

func get_ref_call_confidence(clean_seen: bool, boosted: bool = false) -> float:
	return _officiating_ctrl.get_ref_call_confidence(clean_seen, boosted)

func try_boost_ref_call_confidence() -> bool:
	return _officiating_ctrl.try_boost_ref_call_confidence()

func _notify_ref_authority_delta(delta_amount: float) -> void:
	_officiating_ctrl.notify_ref_authority_delta(delta_amount)

func _add_ref_authority(base_amount: float, counts_as_clean_control: bool = true) -> float:
	return _officiating_ctrl.add_ref_authority(base_amount, counts_as_clean_control)

func _apply_ref_bad_call(message: String) -> void:
	_officiating_ctrl.apply_ref_bad_call(message)

func _get_lead_referee() -> Node3D:
	return _officiating_ctrl.get_lead_referee()

func _init_ref_authority_states() -> void:
	_officiating_ctrl.init_ref_authority_states()

func _sync_local_meter_to_ref_state() -> void:
	_officiating_ctrl.sync_local_meter_to_ref_state()

func get_ref_authority_state(ref_idx: int) -> Dictionary:
	return _officiating_ctrl.get_ref_authority_state(ref_idx)

func get_ref_unit_state() -> Dictionary:
	return _officiating_ctrl.get_ref_unit_state()

func _recompute_ref_unit_rates() -> void:
	_officiating_ctrl.recompute_ref_unit_rates()

func can_ref_initiate_call(ref_idx: int) -> bool:
	return _officiating_ctrl.can_ref_initiate_call(ref_idx)

func claim_ref_call(ref_idx: int, kind: String, duration: float = 2.4) -> bool:
	return _officiating_ctrl.claim_ref_call(ref_idx, kind, duration)

func release_ref_call(ref_idx: int = -1) -> void:
	_officiating_ctrl.release_ref_call(ref_idx)

func record_ref_unit_good_call(ref_idx: int, indiv_gain: float = 0.0) -> void:
	_officiating_ctrl.record_ref_unit_good_call(ref_idx, indiv_gain)

func record_ref_unit_bad_call(ref_idx: int, severity: float = 1.0, apply_meter_drop: bool = true) -> void:
	_officiating_ctrl.record_ref_unit_bad_call(ref_idx, severity, apply_meter_drop)

func step_two_ref_authority(delta: float, skater_list: Array) -> void:
	_officiating_ctrl.step_two_ref_authority(delta, skater_list)

# ==============================================================================
# ==============================================================================
# TEAM SUSTAINED PRESSURE (BEHIND-THE-SCENES -> FASTER STAMINA REGEN, GOAL RELIEF)
# ==============================================================================

func _on_skater_stamina_denied(_action_name: String, skater: PlayerController) -> void:
	if skater == local_player and hud != null and hud.has_method("trigger_stamina_denied"):
		hud.trigger_stamina_denied()


func add_team_pressure(team_id: int, amount: float) -> void:
	if team_id != GameConfig.TEAM_BLUE and team_id != GameConfig.TEAM_CORAL:
		return
	var cur := float(team_pressure.get(team_id, 0.0))
	team_pressure[team_id] = clampf(cur + amount, 0.0, 1.0)


func relieve_all_team_pressure() -> void:
	team_pressure[GameConfig.TEAM_BLUE] = 0.0
	team_pressure[GameConfig.TEAM_CORAL] = 0.0
	_sync_skater_stamina_mults(_skaters_cache)


func get_team_pressure(team_id: int) -> float:
	return clampf(float(team_pressure.get(team_id, 0.0)), 0.0, 1.0)


func get_team_stamina_regen_mult(team_id: int) -> float:
	return 1.0 + get_team_pressure(team_id) * TEAM_PRESSURE_MAX_TURBO_BONUS


func get_team_turbo_regen_mult(team_id: int) -> float:
	return get_team_stamina_regen_mult(team_id)


func _on_puck_pass_completed(team_id: int, _passer_id: int, _receiver_id: int, world_pos: Vector3) -> void:
	if phase != Phase.PLAYING or is_free_skate:
		return
	var in_oz := (world_pos.z > 0.0) if team_id == GameConfig.TEAM_BLUE else (world_pos.z < 0.0)
	add_team_pressure(team_id, TEAM_PRESSURE_PASS_GAIN + (0.05 if in_oz else 0.0))


func _step_team_pressure(delta: float, skater_list: Array) -> void:
	if puck != null and is_instance_valid(puck) and not puck.held_for_faceoff:
		var poss_team := puck.last_touch_team
		var pz := puck.global_position.z
		for tid in [GameConfig.TEAM_BLUE, GameConfig.TEAM_CORAL]:
			var in_oz := (pz > 4.0) if tid == GameConfig.TEAM_BLUE else (pz < -4.0)
			if poss_team == tid and in_oz:
				add_team_pressure(tid, TEAM_PRESSURE_OZONE_RATE * delta)
			elif poss_team >= 0 and poss_team != tid:
				add_team_pressure(tid, -TEAM_PRESSURE_DECAY_OPPONENT * delta)
			else:
				add_team_pressure(tid, -TEAM_PRESSURE_DECAY_IDLE * delta)
	_sync_skater_stamina_mults(skater_list)


func _sync_skater_stamina_mults(skater_list: Array) -> void:
	var blue_mult := get_team_stamina_regen_mult(GameConfig.TEAM_BLUE)
	var coral_mult := get_team_stamina_regen_mult(GameConfig.TEAM_CORAL)
	var blue_p := get_team_pressure(GameConfig.TEAM_BLUE)
	var coral_p := get_team_pressure(GameConfig.TEAM_CORAL)
	for s in skater_list:
		var pc := s as PlayerController
		if pc == null or not is_instance_valid(pc):
			continue
		if pc.team == GameConfig.TEAM_BLUE:
			pc.team_stamina_regen_mult = blue_mult
			pc.opp_pressure_level = coral_p
		elif pc.team == GameConfig.TEAM_CORAL:
			pc.team_stamina_regen_mult = coral_mult
			pc.opp_pressure_level = blue_p
		else:
			pc.team_stamina_regen_mult = 1.0
			pc.opp_pressure_level = 0.0


func step_manual_whistle_hold(delta: float, held: bool, just_pressed: bool = false) -> bool:
	return _ref_mode_ctrl.step_manual_whistle_hold(delta, held, just_pressed)

func _enter_manual_whistle_select(last_puck_pos: Vector3) -> void:
	_ref_mode_ctrl.enter_manual_whistle_select(last_puck_pos)

func finish_manual_whistle_no_penalty(timed_out: bool = false) -> void:
	_ref_mode_ctrl.finish_manual_whistle_no_penalty(timed_out)

func _step_ref_mode_logic(delta: float, skater_list: Array) -> void:
	_ref_mode_ctrl.step_ref_mode_logic(delta, skater_list)

func _begin_faceoff_drop(_by_ref_player: bool = false) -> void:
	_ref_mode_ctrl.begin_faceoff_drop(_by_ref_player)

func _update_penalty_and_ref_hud() -> void:
	_ref_mode_ctrl.update_penalty_and_ref_hud()

func _is_local_centerman() -> bool:
	if local_player == null or not is_instance_valid(local_player):
		return false
	return local_player == _faceoff_blue_center or local_player == _faceoff_coral_center


func _poll_local_faceoff_pick() -> void:
	if _is_paused or not _is_local_centerman():
		return
	var chosen := FaceoffMove.NONE
	if Input.is_action_just_pressed("move_back") or Input.is_action_just_pressed("call_pass"):
		chosen = FaceoffMove.DRAW_BACK
	elif Input.is_action_just_pressed("shoot") or Input.is_action_just_pressed("move_forward"):
		chosen = FaceoffMove.QUICK_WIN
	elif Input.is_action_just_pressed("dash") or Input.is_action_just_pressed("poke_check"):
		chosen = FaceoffMove.TIE_UP
	elif _local_faceoff_move == FaceoffMove.NONE:
		if Input.is_action_pressed("move_back") or Input.is_action_pressed("call_pass"):
			chosen = FaceoffMove.DRAW_BACK
		elif Input.is_action_pressed("shoot") or Input.is_action_pressed("move_forward"):
			chosen = FaceoffMove.QUICK_WIN
		elif Input.is_action_pressed("dash") or Input.is_action_pressed("poke_check"):
			chosen = FaceoffMove.TIE_UP

	if chosen != FaceoffMove.NONE:
		var pick_time := _faceoff_drop_elapsed if _faceoff_dropping else (10.0 + _phase_timer)
		set_faceoff_pick(local_player.team, chosen, pick_time, _faceoff_dropping)
		if chosen != _local_faceoff_move or _faceoff_dropping:
			SoundSynth.play_sfx("ui_pop", -4.0, 1.02 + float(chosen) * 0.12)
		_local_faceoff_move = chosen
		if NetworkManager.is_online and not NetworkManager.is_host:
			NetworkManager.send_relay({"kind": "fo", "m": chosen}, NetworkManager.host_peer_id)


func set_faceoff_pick(team: int, move: int, time_rem: float = 0.0, on_drop: bool = false) -> void:
	_faceoff_picks[team] = clampi(move, FaceoffMove.NONE, FaceoffMove.TIE_UP)
	_faceoff_pick_times[team] = time_rem
	_faceoff_pick_on_drop[team] = on_drop


func _pick_team_bot_archetypes(count: int) -> Array[int]:
	var result: Array[int] = []
	if count <= 0:
		return result
	var style_mode := str(GameConfig.match_settings.get("bot_style_mode", "mixed"))
	var forced_map := {
		"aggressive": BotAI.Archetype.AGGRESSIVE,
		"defensive": BotAI.Archetype.DEFENSIVE,
		"passive": BotAI.Archetype.PASSIVE,
		"playmaker": BotAI.Archetype.PLAYMAKER,
		"sniper": BotAI.Archetype.SNIPER,
		"two_way": BotAI.Archetype.TWO_WAY,
	}
	if forced_map.has(style_mode):
		var forced_arch: int = int(forced_map[style_mode])
		for _i in range(count):
			result.append(forced_arch)
		return result

	# Mixed varied roster: deal distinct, complementary personalities per team!
	var pool: Array[int] = [
		BotAI.Archetype.AGGRESSIVE,
		BotAI.Archetype.DEFENSIVE,
		BotAI.Archetype.PLAYMAKER,
		BotAI.Archetype.SNIPER,
		BotAI.Archetype.PASSIVE,
		BotAI.Archetype.TWO_WAY,
	]
	pool.shuffle()
	for i in range(count):
		result.append(pool[i % pool.size()])
	return result


func _pick_goalie_style() -> int:
	var style_mode := str(GameConfig.match_settings.get("bot_style_mode", "mixed"))
	if style_mode == "aggressive":
		return BotAI.GoalieStyle.CHALLENGER
	elif style_mode == "defensive" or style_mode == "passive":
		return BotAI.GoalieStyle.STAY_AT_HOME
	return [BotAI.GoalieStyle.HYBRID, BotAI.GoalieStyle.CHALLENGER, BotAI.GoalieStyle.STAY_AT_HOME][randi() % 3]


func _make_bot_name(arch: int, idx: int) -> String:
	var pool: Array = BOT_ARCHETYPE_NAMES.get(arch, BOT_NAMES)
	var base_name := str(pool[idx % pool.size()])
	var tag := BotAI.get_archetype_tag(arch)
	return "[%s] %s" % [tag, base_name]


func _choose_bot_faceoff_move(bot_team: int) -> int:
	var opp_team := GameConfig.TEAM_CORAL if bot_team == GameConfig.TEAM_BLUE else GameConfig.TEAM_BLUE
	var opp_move := int(_faceoff_picks.get(opp_team, FaceoffMove.NONE))
	var opp_time := float(_faceoff_pick_times.get(opp_team, 99.0))
	var diff_idx := int(GameConfig.match_settings.get("bot_difficulty", 1))
	# Sweaty bots occasionally read super-early telegraphing; otherwise archetype-weighted rock-paper-scissors!
	if diff_idx >= 2 and opp_move != FaceoffMove.NONE and opp_time > 1.2 and randf() < 0.25:
		if opp_move == FaceoffMove.DRAW_BACK:
			return FaceoffMove.QUICK_WIN
		elif opp_move == FaceoffMove.QUICK_WIN:
			return FaceoffMove.TIE_UP
		return FaceoffMove.DRAW_BACK
	var center_bot: PlayerController = _faceoff_blue_center if bot_team == GameConfig.TEAM_BLUE else _faceoff_coral_center
	var ai_bot := center_bot.get_node_or_null("BotAI") as BotAI if (center_bot != null and is_instance_valid(center_bot)) else null
	if ai_bot != null:
		var r := randf()
		match ai_bot.archetype:
			BotAI.Archetype.AGGRESSIVE:
				return FaceoffMove.TIE_UP if r < 0.55 else (FaceoffMove.QUICK_WIN if r < 0.88 else FaceoffMove.DRAW_BACK)
			BotAI.Archetype.DEFENSIVE, BotAI.Archetype.PLAYMAKER:
				return FaceoffMove.DRAW_BACK if r < 0.62 else (FaceoffMove.TIE_UP if r < 0.84 else FaceoffMove.QUICK_WIN)
			BotAI.Archetype.SNIPER:
				return FaceoffMove.QUICK_WIN if r < 0.64 else (FaceoffMove.DRAW_BACK if r < 0.84 else FaceoffMove.TIE_UP)
			BotAI.Archetype.PASSIVE:
				return FaceoffMove.DRAW_BACK if r < 0.50 else (FaceoffMove.QUICK_WIN if r < 0.82 else FaceoffMove.TIE_UP)
	return [FaceoffMove.DRAW_BACK, FaceoffMove.QUICK_WIN, FaceoffMove.TIE_UP][randi() % 3]


func _resolve_rps_winner(blue_move: int, coral_move: int) -> int:
	if blue_move == FaceoffMove.NONE and coral_move == FaceoffMove.NONE:
		return -1
	if blue_move != FaceoffMove.NONE and coral_move == FaceoffMove.NONE:
		return GameConfig.TEAM_BLUE
	if coral_move != FaceoffMove.NONE and blue_move == FaceoffMove.NONE:
		return GameConfig.TEAM_CORAL
	if blue_move == coral_move:
		# Same move: reacting live to the ref's puck drop beats early pre-picking, and faster reaction wins!
		var b_on := bool(_faceoff_pick_on_drop.get(GameConfig.TEAM_BLUE, false))
		var c_on := bool(_faceoff_pick_on_drop.get(GameConfig.TEAM_CORAL, false))
		if b_on != c_on:
			return GameConfig.TEAM_BLUE if b_on else GameConfig.TEAM_CORAL
		var bt := float(_faceoff_pick_times.get(GameConfig.TEAM_BLUE, 99.0))
		var ct := float(_faceoff_pick_times.get(GameConfig.TEAM_CORAL, 99.0))
		if absf(bt - ct) >= 0.06:
			return GameConfig.TEAM_BLUE if bt < ct else GameConfig.TEAM_CORAL
		return -1
	# Rock-Paper-Scissors triangle:
	# DRAW_BACK beats TIE_UP | QUICK_WIN beats DRAW_BACK | TIE_UP beats QUICK_WIN
	if (blue_move == FaceoffMove.DRAW_BACK and coral_move == FaceoffMove.TIE_UP) \
		or (blue_move == FaceoffMove.QUICK_WIN and coral_move == FaceoffMove.DRAW_BACK) \
		or (blue_move == FaceoffMove.TIE_UP and coral_move == FaceoffMove.QUICK_WIN):
		return GameConfig.TEAM_BLUE
	return GameConfig.TEAM_CORAL


func _find_faceoff_teammate(winner: PlayerController) -> PlayerController:
	var best: PlayerController = null
	var best_d := INF
	for s in _skaters_cache:
		var pc := s as PlayerController
		if pc == null or pc == winner or not is_instance_valid(pc):
			continue
		if pc.team != winner.team or pc.is_goalie:
			continue
		var d := pc.global_position.distance_to(winner.global_position)
		if d < best_d:
			best_d = d
			best = pc
	return best


func _resolve_and_execute_faceoff() -> void:
	if referee != null and is_instance_valid(referee) and int(referee.get("state")) == 0:
		referee.trigger_puck_drop()
	var has_duel := _uses_faceoff_duel() and _faceoff_blue_center != null and is_instance_valid(_faceoff_blue_center) and _faceoff_coral_center != null and is_instance_valid(_faceoff_coral_center)
	if not has_duel:
		if puck != null and puck.held_for_faceoff:
			puck.drop_for_faceoff(_current_faceoff_spot + Vector3(0.0, 1.28, 0.0))
		for s in _skaters_cache:
			if is_instance_valid(s):
				(s as PlayerController).faceoff_check_grace_timer = 1.0
		SoundSynth.play_sfx("faceoff", -1.0)
		_broadcast_event("faceoff", {"label": _current_faceoff_label})
		return

	var diff_idx := int(GameConfig.match_settings.get("bot_difficulty", 1))
	var bot_react_min := 0.24 if diff_idx == 0 else (0.17 if diff_idx == 1 else 0.11)
	var bot_react_max := 0.34 if diff_idx == 0 else (0.29 if diff_idx == 1 else 0.22)
	if _faceoff_blue_center.is_bot and int(_faceoff_picks.get(GameConfig.TEAM_BLUE, FaceoffMove.NONE)) == FaceoffMove.NONE:
		_faceoff_picks[GameConfig.TEAM_BLUE] = _choose_bot_faceoff_move(GameConfig.TEAM_BLUE)
		_faceoff_pick_on_drop[GameConfig.TEAM_BLUE] = randf() < (0.45 + float(diff_idx) * 0.22)
		_faceoff_pick_times[GameConfig.TEAM_BLUE] = randf_range(bot_react_min, bot_react_max) if bool(_faceoff_pick_on_drop[GameConfig.TEAM_BLUE]) else 10.5
	if _faceoff_coral_center.is_bot and int(_faceoff_picks.get(GameConfig.TEAM_CORAL, FaceoffMove.NONE)) == FaceoffMove.NONE:
		_faceoff_picks[GameConfig.TEAM_CORAL] = _choose_bot_faceoff_move(GameConfig.TEAM_CORAL)
		_faceoff_pick_on_drop[GameConfig.TEAM_CORAL] = randf() < (0.45 + float(diff_idx) * 0.22)
		_faceoff_pick_times[GameConfig.TEAM_CORAL] = randf_range(bot_react_min, bot_react_max) if bool(_faceoff_pick_on_drop[GameConfig.TEAM_CORAL]) else 10.5

	var blue_move := int(_faceoff_picks.get(GameConfig.TEAM_BLUE, FaceoffMove.NONE))
	var coral_move := int(_faceoff_picks.get(GameConfig.TEAM_CORAL, FaceoffMove.NONE))
	var winner_team := _resolve_rps_winner(blue_move, coral_move)

	# Settle puck onto the ice where it dropped (ref's chosen drop spot in Ref Mode, or faceoff dot!)
	if puck != null:
		var land_spot := Vector3(puck.global_position.x, 0.14, puck.global_position.z) if is_ref_mode else (_current_faceoff_spot + Vector3(0.0, 0.14, 0.0))
		puck.reset_for_faceoff(GameConfig.clamp_point_inside_rink(land_spot, 1.0))

	# Animate both centermen's sticks
	for c_skater in [_faceoff_blue_center, _faceoff_coral_center]:
		if c_skater.stick != null:
			c_skater.stick.set("_swing_anim", 0.75)

	var feed_winner := "FACEOFF"
	var feed_winner_team := GameConfig.TEAM_SPECTATOR
	var feed_loser := _current_faceoff_label
	var feed_loser_team := GameConfig.TEAM_SPECTATOR
	var feed_tag := "FACEOFF SCRAMBLE"

	if winner_team >= 0:
		var winner: PlayerController = _faceoff_blue_center if winner_team == GameConfig.TEAM_BLUE else _faceoff_coral_center
		var loser: PlayerController = _faceoff_coral_center if winner_team == GameConfig.TEAM_BLUE else _faceoff_blue_center
		var win_move := blue_move if winner_team == GameConfig.TEAM_BLUE else coral_move
		var win_fwd := Vector3(-sin(winner.look_yaw), 0.0, -cos(winner.look_yaw)).normalized()
		var win_right := Vector3(cos(winner.look_yaw), 0.0, -sin(winner.look_yaw)).normalized()

		feed_winner = winner.display_name
		feed_winner_team = winner_team
		feed_loser = loser.display_name
		feed_loser_team = loser.team
		feed_tag = "WON FACEOFF • %s" % FACEOFF_MOVE_NAMES[win_move]

		if win_move == FaceoffMove.DRAW_BACK:
			# Pass directly back to trailing teammate!
			var mate := _find_faceoff_teammate(winner)
			if mate != null and puck != null:
				var to_mate := Vector3(mate.global_position.x - puck.global_position.x, 0.0, mate.global_position.z - puck.global_position.z)
				var pass_dir := to_mate.normalized() if to_mate.length() > 0.2 else -win_fwd
				puck.apply_hockey_hit(pass_dir * 12.2 + Vector3(0.0, 0.16, 0.0), 0.0, winner.player_id, winner.display_name, winner.team, false)
			elif puck != null:
				puck.apply_hockey_hit(-win_fwd * 7.5 + Vector3(0.0, 0.14, 0.0), 0.0, winner.player_id, winner.display_name, winner.team, false)
			SoundSynth.play_sfx_3d("lob_pass", _current_faceoff_spot, 0.0, 1.04, 34.0, 7.0)
		elif win_move == FaceoffMove.QUICK_WIN:
			# Snap forward onto winner's own stick blade!
			if puck != null:
				puck.apply_hockey_hit((win_fwd * 0.88 + win_right * 0.24).normalized() * 4.8 + Vector3(0.0, 0.12, 0.0), 0.0, winner.player_id, winner.display_name, winner.team, false)
			SoundSynth.play_sfx_3d("poke_hit", _current_faceoff_spot, 0.0, 1.06, 34.0, 7.0)
		elif win_move == FaceoffMove.TIE_UP:
			# Tie up and bump opposing centerman off the dot!
			var push_dir := Vector3(loser.global_position.x - winner.global_position.x, 0.0, loser.global_position.z - winner.global_position.z).normalized()
			if push_dir.length_squared() < 0.01:
				push_dir = win_fwd
			loser.velocity = push_dir * 6.5 + Vector3(0.0, 1.4, 0.0)
			loser.stun_timer = 0.55
			if loser.avatar != null:
				loser.avatar.trigger_squash(Vector3(1.26, 0.76, 1.26))
			if winner.avatar != null:
				winner.avatar.trigger_squash(Vector3(0.84, 1.20, 0.84))
			if puck != null:
				puck.apply_hockey_hit((win_right * 0.78 - win_fwd * 0.35).normalized() * 3.8 + Vector3(0.0, 0.12, 0.0), 0.0, winner.player_id, winner.display_name, winner.team, false)
			SoundSynth.play_sfx_3d("bonk", _current_faceoff_spot, -1.0, 1.04, 34.0, 7.0)
	else:
		# Tie / Scramble -> loose puck battle on the dot!
		if puck != null:
			puck.linear_velocity = Vector3(randf_range(-1.6, 1.6), 0.4, randf_range(-1.6, 1.6))

	# Prevent immediate poke-checks and body-checks right after the draw so the faceoff winner keeps clean possession!
	for s in _skaters_cache:
		var sp := s as PlayerController
		if sp == null or not is_instance_valid(sp):
			continue
		if winner_team >= 0:
			sp.faceoff_check_grace_timer = 0.75 if sp.team == winner_team else 1.25
		else:
			sp.faceoff_check_grace_timer = 1.0

	SoundSynth.play_sfx("faceoff", -1.0)
	if not is_free_skate:
		_inc_player_stat(_faceoff_blue_center, "fo_total", 1)
		_inc_player_stat(_faceoff_coral_center, "fo_total", 1)
		if winner_team == GameConfig.TEAM_BLUE:
			_inc_player_stat(_faceoff_blue_center, "fo_wins", 1)
			add_team_pressure(GameConfig.TEAM_BLUE, TEAM_PRESSURE_FACEOFF_GAIN)
		elif winner_team == GameConfig.TEAM_CORAL:
			_inc_player_stat(_faceoff_coral_center, "fo_wins", 1)
			add_team_pressure(GameConfig.TEAM_CORAL, TEAM_PRESSURE_FACEOFF_GAIN)
	if is_free_skate and practice_drill == "faceoff_lab":
		if winner_team == GameConfig.TEAM_BLUE:
			blue_score += 1
		elif winner_team == GameConfig.TEAM_CORAL:
			coral_score += 1
		_faceoff_lab_reset_timer = 3.0
	if hud != null:
		hud.add_kill_feed_entry(feed_winner, feed_winner_team, feed_loser, feed_loser_team, feed_tag)
	_broadcast_event("faceoff", {
		"label": _current_faceoff_label,
		"wn": feed_winner,
		"wt": feed_winner_team,
		"ln": feed_loser,
		"lt": feed_loser_team,
		"ft": feed_tag,
	})


func _format_clock(secs: float) -> String:
	var total := maxi(0, int(ceil(secs)))
	return "%02d:%02d" % [total / 60, total % 60]


func _resume_game() -> void:
	_is_paused = false
	if NetworkManager.is_online and NetworkManager.is_host and _world_paused:
		_world_paused = false
		_broadcast_event("match_pause", {"paused": false})
	if hud != null:
		hud.set_pause_visible(false)
	_sync_pause_state()
	_set_mouse_captured(true)


func _has_window_focus() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return _window_focused and DisplayServer.window_is_focused()


func _set_mouse_captured(captured: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var should_capture := captured and _has_window_focus()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if should_capture else Input.MOUSE_MODE_VISIBLE


# ==============================================================================
# POST-GAME BOX SCORE STATS & REFEREE REPORT CARD
# ==============================================================================

func _reset_match_stats() -> void:
	match_stats.clear()
	_save_stat_cd.clear()
	ref_stats = {
		"good_calls": 0,
		"blind_guesses_won": 0,
		"warnings_issued": 0,
		"bad_calls": 0,
		"missed_calls": 0,
		"boosts_used": 0,
		"puck_hits": 0,
		"peak_authority": 0.0,
	}


func _ensure_player_stat(pc: PlayerController) -> Dictionary:
	if pc == null or not is_instance_valid(pc):
		return {}
	if not match_stats.has(pc.player_id):
		match_stats[pc.player_id] = {
			"id": pc.player_id,
			"name": pc.display_name,
			"team": pc.team,
			"goalie": pc.is_goalie,
			"is_local": pc.is_local_human,
			"goals": 0,
			"assists": 0,
			"shots": 0,
			"hits": 0,
			"saves": 0,
			"fo_wins": 0,
			"fo_total": 0,
			"pim": 0,
		}
	return match_stats[pc.player_id]


func _inc_player_stat(pc: PlayerController, key: String, amount: int = 1) -> void:
	if pc == null or not is_instance_valid(pc):
		return
	var st := _ensure_player_stat(pc)
	if not st.is_empty():
		st[key] = int(st.get(key, 0)) + amount


func _on_goalie_save_made(goalie: PlayerController) -> void:
	if is_free_skate or phase != Phase.PLAYING or goalie == null or not is_instance_valid(goalie):
		return
	var now_ms := Time.get_ticks_msec()
	var prev_ms := int(_save_stat_cd.get(goalie.player_id, 0))
	if now_ms - prev_ms < 350:
		return
	_save_stat_cd[goalie.player_id] = now_ms
	_inc_player_stat(goalie, "saves", 1)
	SoundSynth.play_sfx("crowd_cheer", -6.0, randf_range(0.98, 1.08))
	if arena != null:
		arena.trigger_crowd_react(1.2)


func build_postgame_summary() -> Dictionary:
	var blue_rows: Array = []
	var coral_rows: Array = []
	for s in skaters.values():
		if is_instance_valid(s):
			_ensure_player_stat(s)
	for st in match_stats.values():
		var row: Dictionary = st.duplicate()
		if int(row.get("team", 0)) == GameConfig.TEAM_BLUE:
			blue_rows.append(row)
		elif int(row.get("team", 0)) == GameConfig.TEAM_CORAL:
			coral_rows.append(row)
	var sort_fn := func(a: Dictionary, b: Dictionary) -> bool:
		var ag := 1 if bool(a.get("goalie", false)) else 0
		var bg := 1 if bool(b.get("goalie", false)) else 0
		if ag != bg:
			return ag < bg # Skaters first, goalie at bottom
		var ap := int(a.get("goals", 0)) * 2 + int(a.get("assists", 0))
		var bp := int(b.get("goals", 0)) * 2 + int(b.get("assists", 0))
		if ap != bp:
			return ap > bp
		return int(a.get("shots", 0)) > int(b.get("shots", 0))
	blue_rows.sort_custom(sort_fn)
	coral_rows.sort_custom(sort_fn)

	var good := int(ref_stats.get("good_calls", 0))
	var bad := int(ref_stats.get("bad_calls", 0))
	var missed := int(ref_stats.get("missed_calls", 0))
	var total_decisions := good + bad + missed
	var acc_pct := int(round((float(good) / float(total_decisions)) * 100.0)) if total_decisions > 0 else 100
	var peak_pct := int(round(maxf(ref_manual_meter, float(ref_stats.get("peak_authority", 0.0))) * 100.0))
	var p_hits := int(ref_stats.get("puck_hits", 0))
	var score_pts := float(acc_pct) * 0.72 + float(peak_pct) * 0.28 - float(bad) * 6.0 - float(p_hits) * 4.0
	var grade := "S" if (score_pts >= 90.0 and bad == 0 and good >= 2) else ("A" if score_pts >= 80.0 else ("B" if score_pts >= 65.0 else ("C" if score_pts >= 48.0 else "D")))
	if ref_authority_revoked:
		grade = "D"

	return {
		"blue": blue_rows,
		"coral": coral_rows,
		"ref_report": {
			"enabled": is_ref_mode,
			"grade": grade,
			"accuracy_pct": acc_pct,
			"good_calls": good,
			"blind_guesses_won": int(ref_stats.get("blind_guesses_won", 0)),
			"warnings_issued": int(ref_stats.get("warnings_issued", 0)),
			"bad_calls": bad,
			"missed_calls": missed,
			"boosts_used": int(ref_stats.get("boosts_used", 0)),
			"puck_hits": p_hits,
			"peak_authority_pct": peak_pct,
			"fairness_pct": int(round(get_ref_fairness_multiplier() * 100.0)),
			"authority_revoked": ref_authority_revoked,
		},
	}


# ==============================================================================
# INSTANT GOAL REPLAY / SLOW-MO FINAL SHOT CAMERA
# ==============================================================================

func _record_replay_frame(delta: float, skater_list: Array) -> void:
	_replay_ctrl.record_replay_frame(delta, skater_list)

func _begin_goal_replay() -> bool:
	return _replay_ctrl.begin_goal_replay()

func _step_goal_replay(delta: float) -> void:
	_replay_ctrl.step_goal_replay(delta)

func _end_goal_replay() -> void:
	_replay_ctrl.end_goal_replay()

func _finish_goal_celebration_transition() -> void:
	_replay_ctrl.finish_goal_celebration_transition()

# ==============================================================================
# ==============================================================================
# LIVE STOPPAGE FACEOFF SETUP (REF PUCK RETRIEVAL + DYNAMIC SKATER LINEUP)
# ==============================================================================

func _build_stoppage_setup_markers() -> void:
	_stoppage_ctrl.build_stoppage_setup_markers()

func _hide_stoppage_markers() -> void:
	_stoppage_ctrl.hide_stoppage_markers()

func _is_puck_reachable_on_ice() -> bool:
	return _stoppage_ctrl.is_puck_reachable_on_ice()

func _update_stoppage_markers() -> void:
	_stoppage_ctrl.update_stoppage_markers()

func _get_nearest_faceoff_dot_to(world_pos: Vector3) -> Dictionary:
	return _stoppage_ctrl.get_nearest_faceoff_dot_to(world_pos)

func _get_live_stoppage_puck_target(fallback_pos: Vector3) -> Vector3:
	return _stoppage_ctrl.get_live_stoppage_puck_target(fallback_pos)

func _enter_live_stoppage_setup(_reason: String, puck_spot: Vector3, correct_spot: Vector3, correct_label: String) -> void:
	_stoppage_ctrl.enter_live_stoppage_setup(_reason, puck_spot, correct_spot, correct_label)

func _build_bot_visual_style(arch: int, bot_id: int) -> Dictionary:
	var nums := [7, 11, 14, 21, 24, 27, 44, 55, 71, 77, 88, 91]
	var jnum: int = nums[bot_id % nums.size()]
	var left_shot := (bot_id % 3 == 0)
	match arch:
		BotAI.Archetype.AGGRESSIVE:
			return {"jersey_num": jnum, "body_width": 1.12, "accessory": 4, "angry_brows": true, "tape_color": Color(0.95, 0.24, 0.24), "left_handed": left_shot}
		BotAI.Archetype.DEFENSIVE:
			return {"jersey_num": jnum, "body_width": 1.07, "accessory": 5, "angry_brows": false, "tape_color": Color(0.24, 0.36, 0.62), "left_handed": left_shot}
		BotAI.Archetype.PASSIVE:
			return {"jersey_num": jnum, "body_width": 1.0, "accessory": 3, "angry_brows": false, "tape_color": Color(0.42, 0.94, 0.72), "left_handed": left_shot}
		BotAI.Archetype.PLAYMAKER:
			return {"jersey_num": jnum, "body_width": 0.98, "accessory": 1, "angry_brows": false, "tape_color": Color(0.22, 0.94, 1.0), "left_handed": left_shot}
		BotAI.Archetype.SNIPER:
			return {"jersey_num": jnum, "body_width": 0.94, "accessory": 2, "angry_brows": false, "tape_color": Color(1.0, 0.84, 0.20), "left_handed": left_shot}
		_:
			return {"jersey_num": jnum, "body_width": 1.0, "accessory": 1, "angry_brows": false, "tape_color": Color(0.95, 0.97, 1.0), "left_handed": left_shot}

func try_ref_pickup_puck() -> bool:
	return _stoppage_ctrl.try_ref_pickup_puck()

func try_ref_set_faceoff_at_current_dot(auto_entered: bool = false) -> bool:
	return _stoppage_ctrl.try_ref_set_faceoff_at_current_dot(auto_entered)

func _begin_ref_timeout_fade(spot: Vector3, spot_label: String, caption: String) -> void:
	_stoppage_ctrl.begin_ref_timeout_fade(spot, spot_label, caption)

func _step_ref_timeout_fade(delta: float) -> void:
	_stoppage_ctrl.step_ref_timeout_fade(delta)

func _resolve_active_ref_behavior() -> void:
	if is_ref_mode or is_free_skate:
		active_ref_behavior = "balanced"
	else:
		var mode := str(GameConfig.match_settings.get("ref_behavior_mode", "balanced"))
		active_ref_behavior = GameConfig.resolve_ref_bot_behavior(mode)
	active_ref_profile = GameConfig.get_ref_bot_profile(active_ref_behavior)


func get_ai_ref_team_bias_mult(team_id: int) -> float:
	var favored := int(active_ref_profile.get("favored_team", -1))
	if favored < 0:
		return 1.0
	return float(active_ref_profile.get("favored_mult", 0.48)) if team_id == favored else float(active_ref_profile.get("disfavored_mult", 1.48))


func compute_ai_ref_call_chance(base_chance: float, offender_team: int) -> float:
	var inf_mult := float(active_ref_profile.get("infraction_mult", 1.0))
	var bias_mult := get_ai_ref_team_bias_mult(offender_team)
	return clampf(base_chance * inf_mult * bias_mult, 0.08, 1.0)

func _get_effective_lineup_grace() -> float:
	return _stoppage_ctrl.get_effective_lineup_grace()

func is_skater_cherry_picking(pc: PlayerController, spot: Vector3) -> bool:
	return _stoppage_ctrl.is_skater_cherry_picking(pc, spot)

func get_faceoff_violation_for_skater(pc: PlayerController, spot: Vector3, is_center_slot: bool) -> Dictionary:
	return _stoppage_ctrl.get_faceoff_violation_for_skater(pc, spot, is_center_slot)

func _evaluate_faceoff_readiness(skater_list: Array, spot: Vector3, team_orders: Dictionary = {}) -> bool:
	return _stoppage_ctrl.evaluate_faceoff_readiness(skater_list, spot, team_orders)

func _pick_faceoff_violation_target() -> Dictionary:
	return _stoppage_ctrl.pick_faceoff_violation_target()

func _can_ref_call_faceoff_minor(offender: PlayerController, violation: Dictionary) -> bool:
	return _stoppage_ctrl.can_ref_call_faceoff_minor(offender, violation)

func _issue_faceoff_warning(offender: PlayerController, violation: Dictionary, by_player_ref: bool) -> void:
	_stoppage_ctrl.issue_faceoff_warning(offender, violation, by_player_ref)

func try_ref_start_faceoff_as_is() -> bool:
	return _stoppage_ctrl.try_ref_start_faceoff_as_is()

func try_ref_enforce_faceoff_rule() -> String:
	return _stoppage_ctrl.try_ref_enforce_faceoff_rule()

func try_ref_penalize_unready_skater() -> bool:
	return _stoppage_ctrl.try_ref_penalize_unready_skater()

func _step_stoppage_setup(delta: float, skater_list: Array) -> void:
	_stoppage_ctrl.step_stoppage_setup(delta, skater_list)

func _sanitize_faceoff_slot_pos(raw_pos: Vector3, spot: Vector3, team_id: int, is_center: bool) -> Vector3:
	return _stoppage_ctrl.sanitize_faceoff_slot_pos(raw_pos, spot, team_id, is_center)

func _assign_dynamic_faceoff_slots(spot: Vector3) -> Dictionary:
	return _stoppage_ctrl.assign_dynamic_faceoff_slots(spot)

func _commit_live_faceoff(spot: Vector3, spot_label: String, team_orders: Dictionary) -> void:
	_stoppage_ctrl.commit_live_faceoff(spot, spot_label, team_orders)

func _step_skate_trails(skater_list: Array) -> void:
	if arena == null or not is_instance_valid(arena):
		return
	for s in skater_list:
		var pc := s as PlayerController
		if pc == null or not is_instance_valid(pc):
			continue
		var sid := pc.get_instance_id()
		var pos := pc.global_position
		if pc.in_penalty_box or pc.over_boards_phase != 0 or pos.y > 0.42:
			_last_skate_pos.erase(sid)
			continue
		if _last_skate_pos.has(sid):
			var prev: Vector3 = _last_skate_pos[sid]
			var vel := Vector2(pc.velocity.x, pc.velocity.z)
			var spd := vel.length()
			if spd < 0.5:
				spd = Vector2(pos.x - prev.x, pos.z - prev.z).length() * 60.0
			if spd >= 1.15:
				var fwd := Vector2(-sin(pc.rotation.y), -cos(pc.rotation.y))
				var vdir := vel / maxf(spd, 0.01) if vel.length() > 0.3 else Vector2(pos.x - prev.x, pos.z - prev.z).normalized()
				var lateral_carve := clampf(1.0 - absf(fwd.dot(vdir)), 0.0, 1.0)
				var is_braking := pc.snow_particles != null and pc.snow_particles.emitting
				var scale := 1.15 if pc.is_goalie else 1.0
				arena.stamp_skate_trail(prev, pos, spd, is_braking, lateral_carve, scale)
		_last_skate_pos[sid] = pos

	for r_node in referees:
		if r_node != null and is_instance_valid(r_node):
			var rid := r_node.get_instance_id()
			var rpos := r_node.global_position
			if _last_skate_pos.has(rid):
				var rprev: Vector3 = _last_skate_pos[rid]
				var rspd := Vector2(rpos.x - rprev.x, rpos.z - rprev.z).length() * 60.0
				if rspd >= 1.15:
					arena.stamp_skate_trail(rprev, rpos, rspd, false, 0.16, 0.85)
			_last_skate_pos[rid] = rpos


func start_match_intro() -> void:
	_intro_ctrl.start_match_intro()

func skip_match_intro(broadcast: bool = true, immediate: bool = false) -> void:
	_intro_ctrl.skip_match_intro(broadcast, immediate)

func request_intro_skip_vote() -> bool:
	return _intro_ctrl.request_local_skip_vote()

func _format_team_roster_line(team_id: int) -> String:
	return _intro_ctrl.format_team_roster_line(team_id)

func _enter_intro_stage(stage: int) -> void:
	_intro_ctrl.enter_intro_stage(stage)

func _step_match_intro(delta: float) -> void:
	_intro_ctrl.step_match_intro(delta)

# ==============================================================================
# ==============================================================================
# SPECTATOR MODE — 5 CAMERA VIEWS + ARENA-BOUNDED FREE CAM
# ==============================================================================

func clamp_spectator_free_pos(pos: Vector3) -> Vector3:
	return _spectator_ctrl.clamp_spectator_free_pos(pos)

func _get_spectator_targets() -> Array[Node3D]:
	return _spectator_ctrl.get_spectator_targets()

func _get_current_spectator_target() -> Node3D:
	return _spectator_ctrl.get_current_spectator_target()

func _clear_spectator_fp_hide() -> void:
	_spectator_ctrl.clear_spectator_fp_hide()

func _apply_spectator_fp_hide(target: Node3D) -> void:
	_spectator_ctrl.apply_spectator_fp_hide(target)

func set_spectator_view(view_idx: int) -> void:
	_spectator_ctrl.set_spectator_view(view_idx)

func cycle_spectator_view(dir: int = 1) -> void:
	_spectator_ctrl.cycle_spectator_view(dir)

func cycle_spectator_target(dir: int = 1) -> void:
	_spectator_ctrl.cycle_spectator_target(dir)

func _handle_spectator_input(event: InputEvent) -> bool:
	return _spectator_ctrl.handle_spectator_input(event)

func _step_spectator_camera(delta: float) -> void:
	_spectator_ctrl.step_spectator_camera(delta)

func _update_spectator_hud() -> void:
	_spectator_ctrl.update_spectator_hud()

# ==============================================================================
# ==============================================================================
# OPENXR VR MATCH INTEGRATION (SKATER, GOALIE, REFEREE & SPECTATOR)
# ==============================================================================

func _setup_vr_match_rig() -> void:
	if vr_rig != null and is_instance_valid(vr_rig):
		return
	vr_rig = VRRigScript.new()
	vr_rig.name = "VRRig"
	add_child(vr_rig)
	if hud != null:
		vr_rig.call("attach_hud_layer", hud)
	if is_ref_mode and referee != null and is_instance_valid(referee):
		vr_rig.call("configure_role", GameConfig.TEAM_REFEREE, false, true)
		referee.call("set_vr_rig", vr_rig)
	elif local_player != null and is_instance_valid(local_player):
		vr_rig.call("configure_role", local_player.team, local_player.is_goalie, false)
		local_player.call("set_vr_rig", vr_rig)
	else:
		vr_rig.call("configure_role", GameConfig.TEAM_SPECTATOR, false, false)
	vr_rig.call("activate_camera")


func _step_vr_match_rig(delta: float) -> void:
	_vr_ref_trig_just = false
	_vr_ref_whistle_just = false
	_vr_ref_whistle_held = false
	_vr_ref_grip_just = false
	if vr_rig == null or not is_instance_valid(vr_rig):
		return
	var dom := vr_rig.call("get_dominant_controller") as XRController3D
	var off := vr_rig.call("get_off_controller") as XRController3D

	# VR Pause toggle via Menu button on either controller
	var menu_just := bool(vr_rig.call("is_action_just_pressed", dom, "menu_button")) or bool(vr_rig.call("is_action_just_pressed", off, "menu_button"))
	if menu_just and phase != Phase.GAME_OVER and phase != Phase.INTRO:
		_is_paused = not _is_paused
		if hud != null:
			hud.set_pause_visible(_is_paused)
		_sync_pause_state()

	# VR Skip Pre-Game Intro via Trigger or A/B button
	if _intro_active and phase == Phase.INTRO and _intro_elapsed >= 0.35:
		var skip_vr := bool(vr_rig.call("is_action_just_pressed", dom, "trigger_click")) \
			or bool(vr_rig.call("is_action_just_pressed", dom, "ax_button")) \
			or bool(vr_rig.call("is_action_just_pressed", off, "ax_button")) \
			or bool(vr_rig.call("is_action_just_pressed", dom, "by_button"))
		if skip_vr:
			skip_match_intro()

	var ui_open: bool = _is_paused or phase == Phase.GAME_OVER or (hud != null and (bool(hud.call("is_help_visible")) or (hud.has_method("is_vr_settings_visible") and bool(hud.call("is_vr_settings_visible")))))
	vr_rig.call("set_ui_interaction_mode", ui_open, is_ref_mode and not ui_open)
	vr_rig.call("step_vr_hud", delta)

	var xcam := vr_rig.get("xr_camera") as Camera3D
	if xcam != null and not xcam.current:
		vr_rig.call("activate_camera")

	# VR Comfort Positioning: steady broadcast booth vantage during Intro & Instant Replay!
	if (_intro_active and phase == Phase.INTRO) or _replay_active:
		vr_rig.set("world_scale", 1.0)
		vr_rig.global_position = Vector3(16.5, 7.6, 0.0)
		vr_rig.rotation = Vector3(0.0, PI * 0.5, 0.0)
		vr_rig.call("update_comfort_vignette", 0.0, false, delta)
		return

	if is_ref_mode and referee != null and is_instance_valid(referee):
		vr_rig.set("world_scale", 1.0)
		vr_rig.call("sync_origin_to_actor", referee.global_position, float(referee.get("look_yaw")))
		if not ui_open and not _is_paused:
			var trig_now := dom != null and (dom.get_float("trigger") > 0.65 or dom.is_button_pressed("trigger_click"))
			var trig_just := trig_now and not _vr_prev_dom_trig
			_vr_prev_dom_trig = trig_now
			var grip_now := off != null and (off.get_float("grip") > 0.60 or off.is_button_pressed("grip_click"))
			var grip_just := grip_now and not _vr_prev_off_grip
			_vr_prev_off_grip = grip_now
			_vr_ref_trig_just = trig_just
			_vr_ref_grip_just = grip_just
			_vr_ref_whistle_just = bool(vr_rig.call("is_action_just_pressed", dom, "ax_button")) or bool(vr_rig.call("is_action_just_pressed", off, "ax_button"))
			_vr_ref_whistle_held = (dom != null and dom.is_button_pressed("ax_button")) or (off != null and off.is_button_pressed("ax_button"))
			if trig_just:
				if phase == Phase.STOPPAGE and stoppage_stage == StoppageStage.RETRIEVE_PUCK:
					try_ref_pickup_puck()
				elif phase == Phase.STOPPAGE and stoppage_stage == StoppageStage.BRING_TO_DOT:
					try_ref_set_faceoff_at_current_dot()
	elif local_player != null and is_instance_valid(local_player):
		vr_rig.set("world_scale", 1.0)
		vr_rig.call("sync_origin_to_actor", local_player.global_position, local_player.look_yaw)
	elif is_spectator and spectator_camera != null:
		var spec_moving := 0.0
		var spec_fast := false
		if not ui_open and not _is_paused:
			if bool(vr_rig.call("is_action_just_pressed", dom, "by_button")) or bool(vr_rig.call("is_action_just_pressed", off, "by_button")):
				cycle_spectator_view(1)
			if spectator_view == SpectatorView.PLAYER_THIRD or spectator_view == SpectatorView.PLAYER_FIRST:
				if bool(vr_rig.call("is_action_just_pressed", dom, "trigger_click")):
					cycle_spectator_target(1)
				elif bool(vr_rig.call("is_action_just_pressed", off, "trigger_click")):
					cycle_spectator_target(-1)
			elif spectator_view == SpectatorView.FREE_CAM:
				var turn_d: float = float(vr_rig.call("poll_turn_yaw_delta", delta))
				_spec_free_yaw += turn_d
				var mv: Vector2 = vr_rig.call("get_locomotion_vector")
				var tv: Vector2 = vr_rig.call("get_turn_stick")
				spec_fast = off != null and off.get_float("grip") > 0.55
				var spd := 20.0 if spec_fast else 11.0
				var yaw_b := Basis(Vector3.UP, _spec_free_yaw)
				var move_v := (yaw_b.x * mv.x + yaw_b.z * mv.y + Vector3.UP * tv.y)
				if move_v.length_squared() > 0.001:
					spec_moving = clampf(move_v.length(), 0.0, 1.0)
					_spec_free_pos = clamp_spectator_free_pos(_spec_free_pos + move_v.normalized() * spd * delta)
		vr_rig.call("update_comfort_vignette", spec_moving, spec_fast, delta)
		var h_off: float = float(vr_rig.call("get_effective_height_offset"))
		if spectator_view == SpectatorView.TOP_DOWN:
			vr_rig.set("world_scale", 7.5)
			vr_rig.global_position = Vector3(0.0, 2.0, 26.0)
			vr_rig.rotation = Vector3.ZERO
		elif spectator_view == SpectatorView.FREE_CAM:
			vr_rig.set("world_scale", 1.0)
			vr_rig.global_position = _spec_free_pos - Vector3(0.0, 1.54 - h_off, 0.0)
			vr_rig.rotation = Vector3(0.0, _spec_free_yaw, 0.0)
		else:
			vr_rig.set("world_scale", 1.0)
			vr_rig.global_position = spectator_camera.global_position - Vector3(0.0, 1.54 - h_off, 0.0)
			var sfwd := -spectator_camera.global_transform.basis.z
			vr_rig.rotation = Vector3(0.0, atan2(-sfwd.x, -sfwd.z), 0.0)
