extends Node

# Default live Cloud Run WebSocket relay URL (works out of the box with room codes!)
const DEFAULT_RELAY_URL := "wss://puck-hockey-relay.cloud.run/ws"
const TEAM_BLUE := 0
const TEAM_CORAL := 1
const TEAM_SPECTATOR := 2
const TEAM_REFEREE := 3

const RINK_HALF_WIDTH := 17.5
const RINK_HALF_LENGTH := 33.0
const RINK_CORNER_RADIUS := 8.5
const GOAL_LINE_Z := 28.0
const GOAL_HALF_WIDTH := 2.30
const GOAL_HEIGHT := 1.90
const GOAL_DEPTH := 1.75
const FACEOFF_ZONE_X := RINK_HALF_WIDTH * 0.45
const FACEOFF_ZONE_Z := GOAL_LINE_Z - 7.5

const TEAM_COLORS := [
	Color(0.18, 0.72, 1.0),  # Team Blue Berries
	Color(1.0, 0.42, 0.56),  # Team Peach Pops
	Color(0.76, 0.84, 0.94), # Spectators
	Color(1.0, 0.82, 0.20),  # Referee
]

const TEAM_ACCENT_COLORS := [
	Color(0.54, 0.95, 1.0),
	Color(1.0, 0.85, 0.45),
	Color(1.0, 1.0, 1.0),
	Color(0.14, 0.16, 0.20),
]

const TEAM_NAMES := [
	"BLUE BERRIES",
	"PEACH POPS",
	"SPECTATORS",
	"REFEREE",
]

const AVATAR_ACCESSORY_PALETTE := [
	Color(1.0, 0.88, 0.28),  # 0: Gold
	Color(0.32, 0.92, 0.68), # 1: Mint
	Color(0.78, 0.56, 1.0),  # 2: Lavender
	Color(1.0, 0.62, 0.26),  # 3: Tangerine
	Color(0.36, 0.94, 0.98), # 4: Cyan
	Color(1.0, 0.56, 0.88),  # 5: Pink
	Color(0.14, 0.17, 0.24), # 6: Obsidian
	Color(0.96, 0.98, 1.0),  # 7: Snow White
	Color(-1.0, -1.0, -1.0), # 8: Team Match (resolves to team color!)
]

const HELMET_COLOR_NAMES := [
	"Gold", "Mint", "Lavender", "Tangerine", "Cyan", "Pink", "Obsidian", "Snow White", "Team Match"
]

const STICK_TAPE_COLORS := [
	{"name": "White", "color": Color(0.96, 0.98, 1.0)},
	{"name": "Black", "color": Color(0.14, 0.16, 0.22)},
	{"name": "Cyan", "color": Color(0.24, 0.92, 1.0)},
	{"name": "Gold", "color": Color(1.0, 0.84, 0.22)},
	{"name": "Coral", "color": Color(1.0, 0.42, 0.54)},
	{"name": "Mint", "color": Color(0.28, 0.92, 0.66)},
	{"name": "Magenta", "color": Color(0.96, 0.30, 0.84)},
	{"name": "Neon Lime", "color": Color(0.64, 1.0, 0.22)},
]

const ACCESSORY_STYLES := [
	"Classic",
	"Clear Visor",
	"Gold Visor",
	"Beanie",
	"Crimson Visor",
	"Pro Cage",
	"Retro Headband",
	"Champion Crown",
]

const EYE_STYLES := [
	"Classic",
	"Determined",
	"Happy",
	"Cool Shades",
	"Starry",
]

const BODY_BUILD_STYLES := [
	{"name": "Lean", "width": 0.92},
	{"name": "Standard", "width": 1.00},
	{"name": "Broad", "width": 1.12},
]

const STICK_SHAFT_STYLES := [
	{"name": "Carbon Dark", "color": Color(0.18, 0.24, 0.36)},
	{"name": "Classic Wood", "color": Color(0.76, 0.56, 0.32)},
	{"name": "Pro White", "color": Color(0.94, 0.96, 0.99)},
	{"name": "Team Match", "color": Color(-1.0, -1.0, -1.0)},
	{"name": "Gold Chrome", "color": Color(0.98, 0.80, 0.24)},
]

const GLOVE_STYLES := [
	{"name": "Team Color", "color": Color(-1.0, -1.0, -1.0)},
	{"name": "Pro Black", "color": Color(0.14, 0.17, 0.24)},
	{"name": "Classic White", "color": Color(0.96, 0.97, 1.0)},
	{"name": "Gold Trim", "color": Color(0.98, 0.82, 0.26)},
]

const SKATE_ACCENT_COLORS := [
	{"name": "Ice Chrome", "color": Color(0.84, 0.92, 1.0)},
	{"name": "Gold", "color": Color(1.0, 0.84, 0.24)},
	{"name": "Cyan", "color": Color(0.24, 0.92, 1.0)},
	{"name": "Coral", "color": Color(1.0, 0.42, 0.56)},
	{"name": "Mint", "color": Color(0.28, 0.92, 0.66)},
	{"name": "Obsidian", "color": Color(0.18, 0.22, 0.30)},
]

const GOALIE_PAD_STYLES := [
	{"name": "Classic White", "color": Color(0.97, 0.98, 1.0)},
	{"name": "Team Primary", "color": Color(-1.0, -1.0, -1.0)},
	{"name": "Team Accent", "color": Color(-2.0, -2.0, -2.0)},
	{"name": "Midnight Black", "color": Color(0.14, 0.17, 0.24)},
	{"name": "Vintage Tan", "color": Color(0.76, 0.54, 0.30)},
]

const GOALIE_MASK_STYLES := [
	{"name": "Classic White", "color": Color(1.0, 0.96, 0.98)},
	{"name": "Helmet Match", "color": Color(-3.0, -3.0, -3.0)},
	{"name": "Team Primary", "color": Color(-1.0, -1.0, -1.0)},
	{"name": "Obsidian", "color": Color(0.14, 0.17, 0.24)},
	{"name": "Gold", "color": Color(1.0, 0.84, 0.24)},
]

const REF_HELMET_STYLES := [
	"Classic Black",
	"Clear Visor",
	"Tinted Visor",
	"Retro Cap",
]

const REF_ARMBAND_COLORS := [
	{"name": "Classic Orange", "color": Color(1.0, 0.42, 0.12)},
	{"name": "Gold", "color": Color(1.0, 0.82, 0.20)},
	{"name": "Crimson", "color": Color(0.92, 0.20, 0.28)},
	{"name": "Ice Cyan", "color": Color(0.22, 0.88, 1.0)},
]

const REF_WHISTLE_STYLES := [
	{"name": "Silver Chrome", "color": Color(0.84, 0.88, 0.94)},
	{"name": "Gold Brass", "color": Color(1.0, 0.82, 0.26)},
	{"name": "Matte Black", "color": Color(0.16, 0.18, 0.24)},
]

const REF_BOT_BEHAVIORS := {
	"balanced": {
		"id": "balanced",
		"label": "Balanced",
		"intro_tag": "BALANCED  •  BY THE BOOK",
		"infraction_mult": 1.0,
		"lineup_grace_mult": 1.0,
		"faceoff_strictness": 1.0,
		"favored_team": -1,
		"favored_mult": 1.0,
		"disfavored_mult": 1.0,
		"skate_speed_mult": 1.0,
	},
	"passive": {
		"id": "passive",
		"label": "Let 'Em Play (Passive)",
		"intro_tag": "PASSIVE  •  LET 'EM PLAY",
		"infraction_mult": 0.45,
		"lineup_grace_mult": 1.35,
		"faceoff_strictness": 0.40,
		"favored_team": -1,
		"favored_mult": 1.0,
		"disfavored_mult": 1.0,
		"skate_speed_mult": 0.94,
	},
	"strict": {
		"id": "strict",
		"label": "Strict (Zero Tolerance)",
		"intro_tag": "STRICT  •  ZERO TOLERANCE",
		"infraction_mult": 1.42,
		"lineup_grace_mult": 0.78,
		"faceoff_strictness": 1.50,
		"favored_team": -1,
		"favored_mult": 1.0,
		"disfavored_mult": 1.0,
		"skate_speed_mult": 1.12,
	},
	"home_bias": {
		"id": "home_bias",
		"label": "Home Bias (Blue Berries)",
		"intro_tag": "HOMETOWN FAVORITE  •  BLUE BIAS",
		"infraction_mult": 1.0,
		"lineup_grace_mult": 0.95,
		"faceoff_strictness": 1.05,
		"favored_team": TEAM_BLUE,
		"favored_mult": 0.48,
		"disfavored_mult": 1.48,
		"skate_speed_mult": 1.02,
	},
	"away_bias": {
		"id": "away_bias",
		"label": "Away Bias (Peach Pops)",
		"intro_tag": "ROAD OFFICIAL  •  PEACH BIAS",
		"infraction_mult": 1.0,
		"lineup_grace_mult": 0.95,
		"faceoff_strictness": 1.05,
		"favored_team": TEAM_CORAL,
		"favored_mult": 0.48,
		"disfavored_mult": 1.48,
		"skate_speed_mult": 1.02,
	},
}

const PRACTICE_DRILLS := [
	{
		"id": "target_sniping",
		"name": "TARGET SNIPING",
		"short": "SNIPING",
		"desc": "5 knock-back accuracy targets  •  R resets puck",
		"color": Color(1.0, 0.68, 0.18),
	},
	{
		"id": "one_timer",
		"name": "ONE-TIMER FEEDER",
		"short": "ONE-TIMERS",
		"desc": "Teammate feeds cross-ice passes — hold LMB to rip Golden One-Timers!",
		"color": Color(0.96, 0.48, 0.22),
	},
	{
		"id": "breakaway",
		"name": "BREAKAWAY vs GOALIE",
		"short": "BREAKAWAY",
		"desc": "1-on-1 vs AI Goalie — deke, aim high, and drain goalie stamina!",
		"color": Color(0.18, 0.76, 0.96),
	},
	{
		"id": "faceoff_lab",
		"name": "FACEOFF LAB",
		"short": "FACEOFFS",
		"desc": "Rapid Watch-the-Ref draws & RPS counters across every dot",
		"color": Color(0.20, 0.80, 0.58),
	},
	{
		"id": "goalie_drill",
		"name": "GOALIE CREASE DRILL",
		"short": "GOALIE",
		"desc": "Play Goalie vs 8-lane Shooter Bot — master saves & stamina!",
		"color": Color(0.46, 0.54, 0.96),
	},
	{
		"id": "ref_practice",
		"name": "REFEREE PRACTICE",
		"short": "REF DRILL",
		"desc": "Live 3v3 scrimmage — practice faceoff drops, calls & positioning",
		"color": Color(0.22, 0.26, 0.36),
	},
]

signal input_mode_changed(is_controller: bool)
signal controller_type_changed(family: String)

const SETTINGS_PATH := "user://settings.cfg"

# User preferences
var player_name: String = "Skater"
var relay_url: String = DEFAULT_RELAY_URL
var last_lan_ip: String = ""
var mouse_sensitivity: float = 0.0024
var controller_sensitivity: float = 2.8
var controller_deadzone: float = 0.16
var invert_y: bool = false
var controller_vibration: bool = true
var using_controller: bool = false
var active_joy_device: int = -1
var controller_family: String = "xbox" # "xbox", "playstation", "nintendo", "steam"
var _joy_axis_prev: Dictionary = {} # "dev:axis" -> float (filters static/stuck virtual axes from hijacking KBM mode)
var fov: float = 82.0
var master_volume: float = 0.85
var voice_enabled: bool = true
var voice_volume: float = 0.90 # 0.0..1.5
var voice_mode: String = "ptt" # "ptt" or "open"
var voice_team_only: bool = false # false = All Proximity (teammate clarity in live play), true = Team Chat Only
var voice_mic_muted: bool = false
var voice_vad_threshold: float = 0.025 # 0.005..0.15
var voice_input_device: String = "Default"
var third_person_camera: bool = false
var fullscreen_pref: bool = true
var vsync_enabled: bool = true
var graphics_msaa: int = 1 # 0=Off, 1=2x, 2=4x
var graphics_render_scale: float = 1.0 # 0.70..1.00
var graphics_shadows: int = 2 # 0=Low, 1=Medium, 2=High
var jersey_number: int = 19
var helmet_color_index: int = 0
var accessory_style: int = 1 # 0..7 (ACCESSORY_STYLES)
var eye_style: int = 0 # 0..4 (EYE_STYLES)
var body_build: int = 1 # 0=Lean, 1=Standard, 2=Broad
var stick_tape_index: int = 2
var stick_shaft_style: int = 0
var glove_style: int = 0
var skate_accent_index: int = 0
var left_handed: bool = false
var goalie_pad_style: int = 0
var goalie_mask_style: int = 0
var ref_helmet_style: int = 0
var ref_armband_index: int = 0
var ref_whistle_style: int = 0
var vr_snap_turn: bool = true
var vr_turn_mode: String = "snap" # "snap", "smooth", "off"
var vr_snap_angle: float = 35.0
var vr_smooth_turn_speed: float = 135.0 # deg/s
var vr_move_direction: String = "head" # "head", "hand", "body"
var vr_turn_follows_head: bool = true
var vr_comfort_vignette: bool = true
var vr_vignette_mode: String = "turbo_turn" # "off", "moving", "turning", "moving_and_turning", "turbo_turn", "always"
var vr_vignette_strength: float = 0.55
var vr_vignette_aperture: float = 0.52
var vr_foveated_rendering: int = 2 # 0=Off, 1=Low, 2=Medium, 3=High
var vr_foveation_dynamic: bool = true
var vr_render_scale: float = 1.0
var vr_msaa: int = 1 # 0=Off, 1=2x, 2=4x
var vr_refresh_rate: float = 0.0 # 0.0 = Auto (headset default)
var vr_seated_mode: bool = false
var vr_height_offset: float = 0.0 # -0.40..+0.40 m
var vr_hud_distance: float = 2.0 # 1.3..3.0 m
var vr_hud_follow: bool = true
var vr_haptics_strength: float = 1.0 # 0.0..1.0
var vr_stick_angle_offset: float = 0.0 # -25..+25 deg
var build_version_label: String = "v0.2.0-dev"

# Persistent player career profile stats (saved in user://settings.cfg)
var profile_stats: Dictionary = {
	"matches_played": 0,
	"matches_won": 0,
	"career_goals": 0,
	"career_assists": 0,
	"career_saves": 0,
	"career_hits": 0,
	"ref_matches": 0,
	"best_ref_grade": "",
}
var completed_tutorials: Array[String] = []

# Match rules (synced by host in multiplayer)
const MAX_TEAM_SKATERS := 5 # Up to 5v5 skaters + 2 goalies + 2 refs = 14 active players (+ unlimited spectators!)
const MAX_ACTIVE_PLAYERS := 14

var match_settings: Dictionary = {
	"score_limit": 5,
	"match_minutes": 4,
	"team_size": 3, # Default 3v3 skaters per team (custom/multiplayer supports 1v1 up to 5v5 + goalies!)
	"bots_per_team": 2, # Default Solo Skater fills to 3v3; 0 = humans only in custom/MP
	"fill_bots": true, # Fill open skater slots up to team_size with AI bots
	"goalie_bots": true,
	"bot_difficulty": 1, # 0 = Chill, 1 = Pro, 2 = Sweaty
	"bot_style_mode": "mixed", # "mixed", "aggressive", "defensive", "passive", "playmaker", "sniper"
	"ref_enabled": true, # Referee is always on the ice for stoppages & faceoffs!
	"two_refs": true, # Allows a 2-referee crew in 5v5 games!
	"allow_midgame_join_teams": true, # Host toggle: allow watchers/late-joiners to jump into an open team slot mid-game
	"allow_open_ref": false, # Host toggle (default OFF to prevent griefing!): when OFF, ONLY the host manually assigns refs!
	"ref_behavior_mode": "balanced", # "balanced" (default) or "random" (picks from Balanced/Passive/Strict/Home/Away Bias)
	"penalties": true,   # Host Rules Enforced toggle: ON = full penalties & collision; OFF = stoppages & faceoffs only!
	"mode": "quick",     # "quick", "online", "practice", "free_skate", "ref_mode"
	"solo_role": "skater", # "skater", "goalie", "referee"
	"practice_drill": "target_sniping",
	"training_track": "general",
	"training_lesson_idx": 0,
}


func mark_tutorial_completed(lesson_id: String) -> void:
	if lesson_id.is_empty():
		return
	if not completed_tutorials.has(lesson_id):
		completed_tutorials.append(lesson_id)
		save_settings()


func is_tutorial_completed(lesson_id: String) -> bool:
	return completed_tutorials.has(lesson_id)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	var suffixes := ["Pop", "Zip", "Ice", "Deke", "Bonk", "Swoosh", "Flip", "Fizz"]
	player_name = "Bean" + suffixes[randi() % suffixes.size()] + str(randi_range(10, 99))
	load_settings()
	apply_master_volume()
	if DisplayServer.get_name() != "headless":
		set_fullscreen(fullscreen_pref)
		call_deferred("apply_display_graphics_settings")
	build_version_label = _compute_build_version()
	_setup_controller_input_map()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_refresh_connected_joypads(true)


func apply_master_volume() -> void:
	var bus_idx := AudioServer.get_bus_index("Master")
	if bus_idx < 0:
		return
	var v := clampf(master_volume, 0.0, 1.0)
	AudioServer.set_bus_mute(bus_idx, v <= 0.005)
	AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(0.001, v)))


func apply_display_graphics_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
	)
	var vp := get_viewport()
	if vp != null and not vp.use_xr:
		var msaa_modes := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
		vp.msaa_3d = msaa_modes[clampi(graphics_msaa, 0, 2)]
		vp.scaling_3d_scale = clampf(graphics_render_scale, 0.70, 1.0)
	var atlas_sizes := [1024, 2048, 4096]
	RenderingServer.directional_shadow_atlas_set_size(atlas_sizes[clampi(graphics_shadows, 0, 2)], true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_settings()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_held_actions()


func record_match_result(won: bool, player_row: Dictionary, ref_report: Dictionary = {}) -> void:
	profile_stats["matches_played"] = int(profile_stats.get("matches_played", 0)) + 1
	if not ref_report.is_empty() and bool(ref_report.get("enabled", false)):
		profile_stats["ref_matches"] = int(profile_stats.get("ref_matches", 0)) + 1
		var new_grade := str(ref_report.get("grade", ""))
		var rank := {"S": 5, "A": 4, "B": 3, "C": 2, "D": 1}
		var prev_grade := str(profile_stats.get("best_ref_grade", ""))
		if int(rank.get(new_grade, 0)) > int(rank.get(prev_grade, 0)):
			profile_stats["best_ref_grade"] = new_grade
	else:
		if won:
			profile_stats["matches_won"] = int(profile_stats.get("matches_won", 0)) + 1
		profile_stats["career_goals"] = int(profile_stats.get("career_goals", 0)) + int(player_row.get("goals", 0))
		profile_stats["career_assists"] = int(profile_stats.get("career_assists", 0)) + int(player_row.get("assists", 0))
		profile_stats["career_saves"] = int(profile_stats.get("career_saves", 0)) + int(player_row.get("saves", 0))
		profile_stats["career_hits"] = int(profile_stats.get("career_hits", 0)) + int(player_row.get("hits", 0))
	save_settings()


func save_settings(path: String = SETTINGS_PATH) -> Error:
	var cf := ConfigFile.new()
	cf.set_value("profile", "player_name", player_name)
	cf.set_value("profile", "relay_url", relay_url)
	cf.set_value("profile", "last_lan_ip", last_lan_ip)
	cf.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cf.set_value("controls", "controller_sensitivity", controller_sensitivity)
	cf.set_value("controls", "controller_deadzone", controller_deadzone)
	cf.set_value("controls", "invert_y", invert_y)
	cf.set_value("controls", "controller_vibration", controller_vibration)
	cf.set_value("video_audio", "fov", fov)
	cf.set_value("video_audio", "master_volume", master_volume)
	cf.set_value("voice", "enabled", voice_enabled)
	cf.set_value("voice", "volume", voice_volume)
	cf.set_value("voice", "mode", voice_mode)
	cf.set_value("voice", "team_only", voice_team_only)
	cf.set_value("voice", "mic_muted", voice_mic_muted)
	cf.set_value("voice", "vad_threshold", voice_vad_threshold)
	cf.set_value("voice", "input_device", voice_input_device)
	cf.set_value("video_audio", "third_person_camera", third_person_camera)
	cf.set_value("video_audio", "fullscreen", fullscreen_pref)
	cf.set_value("video_audio", "vsync", vsync_enabled)
	cf.set_value("video_audio", "graphics_msaa", graphics_msaa)
	cf.set_value("video_audio", "graphics_render_scale", graphics_render_scale)
	cf.set_value("video_audio", "graphics_shadows", graphics_shadows)
	cf.set_value("customization", "jersey_number", jersey_number)
	cf.set_value("customization", "helmet_color_index", helmet_color_index)
	cf.set_value("customization", "accessory_style", accessory_style)
	cf.set_value("customization", "eye_style", eye_style)
	cf.set_value("customization", "body_build", body_build)
	cf.set_value("customization", "stick_tape_index", stick_tape_index)
	cf.set_value("customization", "stick_shaft_style", stick_shaft_style)
	cf.set_value("customization", "glove_style", glove_style)
	cf.set_value("customization", "skate_accent_index", skate_accent_index)
	cf.set_value("customization", "left_handed", left_handed)
	cf.set_value("customization", "goalie_pad_style", goalie_pad_style)
	cf.set_value("customization", "goalie_mask_style", goalie_mask_style)
	cf.set_value("customization", "ref_helmet_style", ref_helmet_style)
	cf.set_value("customization", "ref_armband_index", ref_armband_index)
	cf.set_value("customization", "ref_whistle_style", ref_whistle_style)
	cf.set_value("vr", "snap_turn", vr_turn_mode == "snap")
	cf.set_value("vr", "turn_mode", vr_turn_mode)
	cf.set_value("vr", "snap_angle", vr_snap_angle)
	cf.set_value("vr", "smooth_turn_speed", vr_smooth_turn_speed)
	cf.set_value("vr", "move_direction", vr_move_direction)
	cf.set_value("vr", "turn_follows_head", vr_turn_follows_head)
	cf.set_value("vr", "comfort_vignette", vr_vignette_mode != "off")
	cf.set_value("vr", "vignette_mode", vr_vignette_mode)
	cf.set_value("vr", "vignette_strength", vr_vignette_strength)
	cf.set_value("vr", "vignette_aperture", vr_vignette_aperture)
	cf.set_value("vr", "foveated_rendering", vr_foveated_rendering)
	cf.set_value("vr", "foveation_dynamic", vr_foveation_dynamic)
	cf.set_value("vr", "render_scale", vr_render_scale)
	cf.set_value("vr", "msaa", vr_msaa)
	cf.set_value("vr", "refresh_rate", vr_refresh_rate)
	cf.set_value("vr", "seated_mode", vr_seated_mode)
	cf.set_value("vr", "height_offset", vr_height_offset)
	cf.set_value("vr", "hud_distance", vr_hud_distance)
	cf.set_value("vr", "hud_follow", vr_hud_follow)
	cf.set_value("vr", "haptics_strength", vr_haptics_strength)
	cf.set_value("vr", "stick_angle_offset", vr_stick_angle_offset)
	cf.set_value("match", "score_limit", int(match_settings.get("score_limit", 5)))
	cf.set_value("match", "match_minutes", int(match_settings.get("match_minutes", 4)))
	cf.set_value("match", "team_size", int(match_settings.get("team_size", 3)))
	cf.set_value("match", "bots_per_team", int(match_settings.get("bots_per_team", 2)))
	cf.set_value("match", "fill_bots", bool(match_settings.get("fill_bots", true)))
	cf.set_value("match", "goalie_bots", bool(match_settings.get("goalie_bots", true)))
	cf.set_value("match", "bot_difficulty", int(match_settings.get("bot_difficulty", 1)))
	cf.set_value("match", "bot_style_mode", str(match_settings.get("bot_style_mode", "mixed")))
	cf.set_value("match", "ref_enabled", true)
	cf.set_value("match", "two_refs", bool(match_settings.get("two_refs", true)))
	cf.set_value("match", "allow_midgame_join_teams", bool(match_settings.get("allow_midgame_join_teams", true)))
	cf.set_value("match", "allow_open_ref", bool(match_settings.get("allow_open_ref", false)))
	cf.set_value("match", "penalties", bool(match_settings.get("penalties", true)))
	cf.set_value("match", "ref_behavior_mode", str(match_settings.get("ref_behavior_mode", "balanced")))
	for k in profile_stats.keys():
		cf.set_value("profile_stats", k, profile_stats[k])
	cf.set_value("training", "completed_tutorials", completed_tutorials)
	return cf.save(path)


func load_settings(path: String = SETTINGS_PATH) -> bool:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return false
	var saved_name := str(cf.get_value("profile", "player_name", "")).strip_edges()
	if not saved_name.is_empty():
		player_name = saved_name.substr(0, 18)
	var saved_relay := str(cf.get_value("profile", "relay_url", "")).strip_edges()
	if not saved_relay.is_empty():
		relay_url = saved_relay
	last_lan_ip = str(cf.get_value("profile", "last_lan_ip", last_lan_ip)).strip_edges()
	mouse_sensitivity = clampf(float(cf.get_value("controls", "mouse_sensitivity", mouse_sensitivity)), 0.0005, 0.01)
	controller_sensitivity = clampf(float(cf.get_value("controls", "controller_sensitivity", controller_sensitivity)), 0.5, 8.0)
	controller_deadzone = clampf(float(cf.get_value("controls", "controller_deadzone", controller_deadzone)), 0.05, 0.35)
	invert_y = bool(cf.get_value("controls", "invert_y", invert_y))
	controller_vibration = bool(cf.get_value("controls", "controller_vibration", controller_vibration))
	fov = clampf(float(cf.get_value("video_audio", "fov", fov)), 65.0, 110.0)
	master_volume = clampf(float(cf.get_value("video_audio", "master_volume", master_volume)), 0.0, 1.0)
	voice_enabled = bool(cf.get_value("voice", "enabled", voice_enabled))
	voice_volume = clampf(float(cf.get_value("voice", "volume", voice_volume)), 0.0, 1.5)
	voice_mode = str(cf.get_value("voice", "mode", voice_mode))
	if not (voice_mode in ["ptt", "open"]):
		voice_mode = "ptt"
	voice_team_only = bool(cf.get_value("voice", "team_only", voice_team_only))
	voice_mic_muted = bool(cf.get_value("voice", "mic_muted", voice_mic_muted))
	voice_vad_threshold = clampf(float(cf.get_value("voice", "vad_threshold", voice_vad_threshold)), 0.005, 0.15)
	voice_input_device = str(cf.get_value("voice", "input_device", voice_input_device))
	third_person_camera = bool(cf.get_value("video_audio", "third_person_camera", third_person_camera))
	fullscreen_pref = bool(cf.get_value("video_audio", "fullscreen", true))
	vsync_enabled = bool(cf.get_value("video_audio", "vsync", true))
	graphics_msaa = clampi(int(cf.get_value("video_audio", "graphics_msaa", 1)), 0, 2)
	graphics_render_scale = clampf(float(cf.get_value("video_audio", "graphics_render_scale", 1.0)), 0.70, 1.0)
	graphics_shadows = clampi(int(cf.get_value("video_audio", "graphics_shadows", 2)), 0, 2)
	jersey_number = clampi(int(cf.get_value("customization", "jersey_number", jersey_number)), 1, 99)
	helmet_color_index = clampi(int(cf.get_value("customization", "helmet_color_index", helmet_color_index)), 0, AVATAR_ACCESSORY_PALETTE.size() - 1)
	accessory_style = clampi(int(cf.get_value("customization", "accessory_style", accessory_style)), 0, ACCESSORY_STYLES.size() - 1)
	eye_style = clampi(int(cf.get_value("customization", "eye_style", eye_style)), 0, EYE_STYLES.size() - 1)
	body_build = clampi(int(cf.get_value("customization", "body_build", body_build)), 0, BODY_BUILD_STYLES.size() - 1)
	stick_tape_index = clampi(int(cf.get_value("customization", "stick_tape_index", stick_tape_index)), 0, STICK_TAPE_COLORS.size() - 1)
	stick_shaft_style = clampi(int(cf.get_value("customization", "stick_shaft_style", stick_shaft_style)), 0, STICK_SHAFT_STYLES.size() - 1)
	glove_style = clampi(int(cf.get_value("customization", "glove_style", glove_style)), 0, GLOVE_STYLES.size() - 1)
	skate_accent_index = clampi(int(cf.get_value("customization", "skate_accent_index", skate_accent_index)), 0, SKATE_ACCENT_COLORS.size() - 1)
	left_handed = bool(cf.get_value("customization", "left_handed", left_handed))
	goalie_pad_style = clampi(int(cf.get_value("customization", "goalie_pad_style", goalie_pad_style)), 0, GOALIE_PAD_STYLES.size() - 1)
	goalie_mask_style = clampi(int(cf.get_value("customization", "goalie_mask_style", goalie_mask_style)), 0, GOALIE_MASK_STYLES.size() - 1)
	ref_helmet_style = clampi(int(cf.get_value("customization", "ref_helmet_style", ref_helmet_style)), 0, REF_HELMET_STYLES.size() - 1)
	ref_armband_index = clampi(int(cf.get_value("customization", "ref_armband_index", ref_armband_index)), 0, REF_ARMBAND_COLORS.size() - 1)
	ref_whistle_style = clampi(int(cf.get_value("customization", "ref_whistle_style", ref_whistle_style)), 0, REF_WHISTLE_STYLES.size() - 1)
	vr_turn_mode = str(cf.get_value("vr", "turn_mode", "snap" if bool(cf.get_value("vr", "snap_turn", true)) else "smooth"))
	if not (vr_turn_mode in ["snap", "smooth", "off"]):
		vr_turn_mode = "snap"
	vr_snap_turn = (vr_turn_mode == "snap")
	vr_snap_angle = clampf(float(cf.get_value("vr", "snap_angle", vr_snap_angle)), 15.0, 90.0)
	vr_smooth_turn_speed = clampf(float(cf.get_value("vr", "smooth_turn_speed", vr_smooth_turn_speed)), 45.0, 270.0)
	vr_move_direction = str(cf.get_value("vr", "move_direction", vr_move_direction))
	if not (vr_move_direction in ["head", "hand", "body"]):
		vr_move_direction = "head"
	vr_turn_follows_head = bool(cf.get_value("vr", "turn_follows_head", vr_turn_follows_head))
	vr_vignette_mode = str(cf.get_value("vr", "vignette_mode", "turbo_turn" if bool(cf.get_value("vr", "comfort_vignette", true)) else "off"))
	if not (vr_vignette_mode in ["off", "moving", "turning", "moving_and_turning", "turbo_turn", "always"]):
		vr_vignette_mode = "turbo_turn"
	vr_comfort_vignette = (vr_vignette_mode != "off")
	vr_vignette_strength = clampf(float(cf.get_value("vr", "vignette_strength", vr_vignette_strength)), 0.15, 0.90)
	vr_vignette_aperture = clampf(float(cf.get_value("vr", "vignette_aperture", vr_vignette_aperture)), 0.28, 0.74)
	vr_foveated_rendering = clampi(int(cf.get_value("vr", "foveated_rendering", vr_foveated_rendering)), 0, 3)
	vr_foveation_dynamic = bool(cf.get_value("vr", "foveation_dynamic", vr_foveation_dynamic))
	vr_render_scale = clampf(float(cf.get_value("vr", "render_scale", vr_render_scale)), 0.70, 1.40)
	vr_msaa = clampi(int(cf.get_value("vr", "msaa", vr_msaa)), 0, 2)
	vr_refresh_rate = maxf(0.0, float(cf.get_value("vr", "refresh_rate", vr_refresh_rate)))
	vr_seated_mode = bool(cf.get_value("vr", "seated_mode", vr_seated_mode))
	vr_height_offset = clampf(float(cf.get_value("vr", "height_offset", vr_height_offset)), -0.40, 0.40)
	vr_hud_distance = clampf(float(cf.get_value("vr", "hud_distance", vr_hud_distance)), 1.30, 3.00)
	vr_hud_follow = bool(cf.get_value("vr", "hud_follow", vr_hud_follow))
	vr_haptics_strength = clampf(float(cf.get_value("vr", "haptics_strength", vr_haptics_strength)), 0.0, 1.0)
	vr_stick_angle_offset = clampf(float(cf.get_value("vr", "stick_angle_offset", vr_stick_angle_offset)), -25.0, 25.0)
	match_settings["score_limit"] = clampi(int(cf.get_value("match", "score_limit", 5)), 1, 20)
	match_settings["match_minutes"] = clampi(int(cf.get_value("match", "match_minutes", 4)), 1, 20)
	match_settings["team_size"] = clampi(int(cf.get_value("match", "team_size", 3)), 1, MAX_TEAM_SKATERS)
	match_settings["bots_per_team"] = clampi(int(cf.get_value("match", "bots_per_team", 2)), 0, MAX_TEAM_SKATERS)
	match_settings["fill_bots"] = bool(cf.get_value("match", "fill_bots", true))
	match_settings["goalie_bots"] = bool(cf.get_value("match", "goalie_bots", true))
	match_settings["bot_difficulty"] = clampi(int(cf.get_value("match", "bot_difficulty", 1)), 0, 2)
	match_settings["bot_style_mode"] = str(cf.get_value("match", "bot_style_mode", "mixed"))
	match_settings["ref_enabled"] = true
	match_settings["two_refs"] = bool(cf.get_value("match", "two_refs", true))
	match_settings["allow_midgame_join_teams"] = bool(cf.get_value("match", "allow_midgame_join_teams", true))
	match_settings["allow_open_ref"] = bool(cf.get_value("match", "allow_open_ref", false))
	match_settings["penalties"] = bool(cf.get_value("match", "penalties", bool(cf.get_value("match", "ref_enabled", true))))
	var rbm := str(cf.get_value("match", "ref_behavior_mode", "balanced"))
	match_settings["ref_behavior_mode"] = rbm if (rbm in ["balanced", "random"] or REF_BOT_BEHAVIORS.has(rbm)) else "balanced"
	profile_stats["matches_played"] = maxi(0, int(cf.get_value("profile_stats", "matches_played", 0)))
	profile_stats["matches_won"] = maxi(0, int(cf.get_value("profile_stats", "matches_won", 0)))
	profile_stats["career_goals"] = maxi(0, int(cf.get_value("profile_stats", "career_goals", 0)))
	profile_stats["career_assists"] = maxi(0, int(cf.get_value("profile_stats", "career_assists", 0)))
	profile_stats["career_saves"] = maxi(0, int(cf.get_value("profile_stats", "career_saves", 0)))
	profile_stats["career_hits"] = maxi(0, int(cf.get_value("profile_stats", "career_hits", 0)))
	profile_stats["ref_matches"] = maxi(0, int(cf.get_value("profile_stats", "ref_matches", 0)))
	profile_stats["best_ref_grade"] = str(cf.get_value("profile_stats", "best_ref_grade", ""))
	completed_tutorials.clear()
	var saved_tuts: Variant = cf.get_value("training", "completed_tutorials", [])
	if typeof(saved_tuts) == TYPE_ARRAY:
		for tid in saved_tuts:
			var s_id := str(tid)
			if not s_id.is_empty() and not completed_tutorials.has(s_id):
				completed_tutorials.append(s_id)
	return true


const NET_PROTOCOL_VERSION := "0.2.1"

func get_version_string() -> String:
	return build_version_label


func get_network_version() -> String:
	# Canonical version token used for online & LAN room compatibility checks.
	if FileAccess.file_exists("res://build_info.cfg"):
		var cf := ConfigFile.new()
		if cf.load("res://build_info.cfg") == OK:
			var tag := str(cf.get_value("build", "tag", "")).strip_edges()
			if not tag.is_empty():
				return tag
	var base_ver := str(ProjectSettings.get_setting("application/config/version", "0.2.0-dev")).strip_edges()
	return "%s+p%s" % [base_ver, NET_PROTOCOL_VERSION]


func _compute_build_version() -> String:
	# 1. Packaged beta / production builds include a baked res://build_info.cfg
	if FileAccess.file_exists("res://build_info.cfg"):
		var cf := ConfigFile.new()
		if cf.load("res://build_info.cfg") == OK:
			var tag := str(cf.get_value("build", "tag", "")).strip_edges()
			var chan := str(cf.get_value("build", "channel", "")).strip_edges()
			var built_unix := int(cf.get_value("build", "built_unix", 0))
			var built := str(cf.get_value("build", "built_at", "")).strip_edges()
			if not tag.is_empty():
				var parts: Array[String] = [tag]
				if not chan.is_empty():
					parts.append(chan)
				if built_unix > 0:
					parts.append("built %s" % _format_local_datetime(built_unix, false))
				elif not built.is_empty():
					var parsed_unix := _try_parse_utc_build_string(built)
					if parsed_unix > 0:
						parts.append("built %s" % _format_local_datetime(parsed_unix, false))
					else:
						parts.append(built)
				return "  •  ".join(parts)

	# 2. Development / local builds: base version + live git branch/SHA + latest modified script timestamp (device local time)
	var base_ver := str(ProjectSettings.get_setting("application/config/version", "0.2.0-dev"))
	if not base_ver.begins_with("v"):
		base_ver = "v" + base_ver

	var git_info := _read_git_head_info()
	var latest := _scan_latest_script_mtime("res://scripts")
	var parts: Array[String] = [base_ver]
	if not git_info.is_empty():
		parts.append(git_info)
	if int(latest["mtime"]) > 0:
		var dt := _format_local_datetime(int(latest["mtime"]), true)
		var fname := str(latest["file"])
		parts.append("modified %s (%s)" % [dt, fname])
	return "  •  ".join(parts)


func _format_local_datetime(unix_ts: int, include_seconds: bool = true) -> String:
	var tz := Time.get_time_zone_from_system()
	var bias_min := int(tz.get("bias", 0))
	var local_unix := unix_ts + bias_min * 60
	var dt := Time.get_datetime_string_from_unix_time(local_unix, true)
	if not include_seconds and dt.length() >= 16:
		dt = dt.substr(0, 16)
	return dt


func _try_parse_utc_build_string(s: String) -> int:
	var cleaned := s.strip_edges()
	if cleaned.begins_with("built "):
		cleaned = cleaned.substr(6).strip_edges()
	if cleaned.ends_with(" UTC"):
		cleaned = cleaned.substr(0, cleaned.length() - 4).strip_edges()
	if cleaned.length() == 16 and cleaned[10] == " ":
		cleaned = cleaned.replace(" ", "T") + ":00"
	elif cleaned.length() == 19 and cleaned[10] == " ":
		cleaned = cleaned.replace(" ", "T")
	if cleaned.length() >= 19 and cleaned[10] == "T":
		var u := Time.get_unix_time_from_datetime_string(cleaned)
		if u > 0:
			return u
	return 0


func _read_git_head_info() -> String:
	var git_dir := ProjectSettings.globalize_path("res://").path_join("../.git").simplify_path()
	var head_path := git_dir.path_join("HEAD")
	if not FileAccess.file_exists(head_path):
		return ""
	var head_txt := FileAccess.get_file_as_string(head_path).strip_edges()
	if head_txt.begins_with("ref:"):
		var ref_rel := head_txt.substr(4).strip_edges()
		var branch := ref_rel.get_file()
		var sha := ""
		var ref_path := git_dir.path_join(ref_rel)
		if FileAccess.file_exists(ref_path):
			sha = FileAccess.get_file_as_string(ref_path).strip_edges()
		else:
			var packed := git_dir.path_join("packed-refs")
			if FileAccess.file_exists(packed):
				for line in FileAccess.get_file_as_string(packed).split("\n"):
					var trimmed := line.strip_edges()
					if trimmed.ends_with(" " + ref_rel):
						sha = trimmed.split(" ")[0]
						break
		if sha.length() >= 7:
			return "%s@%s" % [branch, sha.substr(0, 7)]
		return branch
	elif head_txt.length() >= 7:
		return head_txt.substr(0, 7)
	return ""


func _scan_latest_script_mtime(dir_path: String) -> Dictionary:
	var best_mtime := 0
	var best_file := ""
	var stack: Array[String] = [dir_path]
	while not stack.is_empty():
		var cur: String = stack.pop_back()
		var da := DirAccess.open(cur)
		if da == null:
			continue
		da.list_dir_begin()
		var name := da.get_next()
		while not name.is_empty():
			if not name.begins_with("."):
				var full := cur.path_join(name)
				if da.current_is_dir():
					stack.append(full)
				elif name.ends_with(".gd"):
					var mt := FileAccess.get_modified_time(full)
					if mt > best_mtime:
						best_mtime = mt
						best_file = name
			name = da.get_next()
		da.list_dir_end()
	return {"mtime": best_mtime, "file": best_file}


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed:
			_on_joy_input_activity(jb.device)
	elif event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		var axis_key := "%d:%d" % [jm.device, int(jm.axis)]
		var prev_val := float(_joy_axis_prev.get(axis_key, 0.0))
		var had_prev := _joy_axis_prev.has(axis_key)
		_joy_axis_prev[axis_key] = jm.axis_value
		var thresh := maxf(0.28, controller_deadzone + 0.10)
		var moved_meaningfully := (not had_prev and absf(jm.axis_value) < 0.95) or absf(jm.axis_value - prev_val) > 0.04
		if absf(jm.axis_value) > thresh and moved_meaningfully:
			_on_joy_input_activity(jm.device)
	elif event is InputEventKey:
		if DisplayServer.get_name() != "headless" and not DisplayServer.window_is_focused():
			return
		var ek := event as InputEventKey
		if ek.pressed:
			_set_using_controller(false)
			if not ek.echo and (ek.keycode == KEY_F11 or (ek.keycode == KEY_ENTER and ek.alt_pressed)):
				toggle_fullscreen()
	elif event is InputEventMouseButton:
		if DisplayServer.get_name() != "headless" and not DisplayServer.window_is_focused():
			return
		if (event as InputEventMouseButton).pressed:
			_set_using_controller(false)
	elif event is InputEventMouseMotion:
		if DisplayServer.get_name() != "headless" and not DisplayServer.window_is_focused():
			return
		if (event as InputEventMouseMotion).relative.length() > 4.0:
			_set_using_controller(false)


func _on_joy_input_activity(device_id: int) -> void:
	var prev_dev := active_joy_device
	active_joy_device = device_id
	if prev_dev != device_id:
		_set_controller_family(detect_controller_family(device_id))
	_set_using_controller(true)


func _on_joy_connection_changed(device_id: int, connected: bool) -> void:
	if connected:
		active_joy_device = device_id
		_set_controller_family(detect_controller_family(device_id))
		_set_using_controller(true)
	else:
		_refresh_connected_joypads(false)


func _refresh_connected_joypads(activate_if_present: bool) -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		active_joy_device = -1
		_set_using_controller(false)
		return
	if not pads.has(active_joy_device):
		active_joy_device = pads[0]
	_set_controller_family(detect_controller_family(active_joy_device))
	if activate_if_present:
		_set_using_controller(true)


func get_active_joy_device() -> int:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return -1
	if pads.has(active_joy_device):
		return active_joy_device
	active_joy_device = pads[0]
	_set_controller_family(detect_controller_family(active_joy_device))
	return active_joy_device


func classify_controller_family(joy_name: String, raw_name: String = "", vendor_id: String = "") -> String:
	var combined := ("%s %s" % [joy_name, raw_name]).to_lower()
	var vid := vendor_id.strip_edges().to_lower()
	if vid == "1356" or vid == "054c" or vid == "0x054c" \
		or combined.contains("playstation") or combined.contains("dualsense") \
		or combined.contains("dualshock") or combined.contains("ps5") \
		or combined.contains("ps4") or combined.contains("ps3") \
		or combined.contains("sony"):
		return "playstation"
	if vid == "1406" or vid == "057e" or vid == "0x057e" \
		or combined.contains("nintendo") or combined.contains("switch") \
		or combined.contains("joy-con") or combined.contains("joycon") \
		or combined.contains("pro controller") or combined.contains("wii"):
		return "nintendo"
	if vid == "10462" or vid == "28de" or vid == "0x28de" \
		or combined.contains("steam") or combined.contains("deck") \
		or combined.contains("neptune"):
		return "steam"
	return "xbox"


func detect_controller_family(device_id: int = -1) -> String:
	var dev := device_id if device_id >= 0 else get_active_joy_device()
	if dev < 0:
		return controller_family
	var jname := Input.get_joy_name(dev)
	var jinfo := Input.get_joy_info(dev)
	var raw_name := str(jinfo.get("raw_name", ""))
	var vid := str(jinfo.get("vendor_id", ""))
	return classify_controller_family(jname, raw_name, vid)


func get_controller_family_label(family: String = "") -> String:
	var fam := family if not family.is_empty() else controller_family
	match fam:
		"playstation":
			return "PlayStation"
		"nintendo":
			return "Nintendo"
		"steam":
			return "Steam Deck"
		_:
			return "Xbox / XInput"


func get_controller_display_name() -> String:
	var dev := get_active_joy_device()
	if dev < 0:
		return "None detected (Keyboard & Mouse)"
	var jinfo := Input.get_joy_info(dev)
	var raw_name := str(jinfo.get("raw_name", "")).strip_edges()
	var jname := Input.get_joy_name(dev).strip_edges()
	var label := raw_name if not raw_name.is_empty() else (jname if not jname.is_empty() else "Gamepad")
	var fam_lbl := get_controller_family_label(controller_family)
	if label.to_lower().contains("xinput") or label.to_lower().contains("xbox"):
		return "%s (%s)" % [label, fam_lbl]
	return "%s (%s)" % [label, fam_lbl]


func get_glyph(control_id: String, force_controller: bool = false, family_override: String = "") -> String:
	var use_ctrl := force_controller or using_controller or (not family_override.is_empty())
	if not use_ctrl:
		match control_id:
			"move": return "WASD"
			"look": return "Mouse"
			"shoot": return "LMB"
			"free_stick": return "RMB"
			"aim_high": return "Space"
			"aim_high_alt": return "Space / E"
			"poke_check": return "F"
			"crouch": return "Ctrl / C"
			"dash": return "Shift"
			"call_pass": return "R"
			"drop_pass": return "Q"
			"warn": return "Q / R"
			"toggle_camera": return "V"
			"pause": return "Esc"
			"confirm": return "Enter"
			"cancel": return "Esc"
			"help": return "H"
			"guide": return "G"
			"next_lesson": return "N"
			"reset_lesson": return "R"
			"skip": return "Space / Enter / Click"
			"replay_skip": return "Space / Enter"
			"spec_cycle": return "C / V"
			"spec_prev": return "RMB / Left"
			"spec_next": return "LMB / Right"
			"spec_up": return "Space / E"
			"spec_down": return "Ctrl / Q"
			"fo_draw": return "S  or  R"
			"fo_quick": return "LMB  or  W"
			"fo_tie": return "SHIFT  or  F"
			"ref_drop": return "LMB / Space"
			"ref_whistle": return "LMB / F"
			"ref_no_pen": return "F / Space"
			"ref_wheel": return "Hold RMB"
			"ref_wheel_open": return "LMB / Hold RMB"
			"voice_ptt": return "T"
			"voice_mute": return "M"
			_: return control_id.to_upper()

	var fam := family_override if not family_override.is_empty() else controller_family
	match fam:
		"playstation":
			match control_id:
				"move": return "L"
				"look": return "R"
				"shoot": return "R2"
				"free_stick": return "L2"
				"aim_high", "aim_high_alt": return "L1"
				"poke_check": return "R1 / □"
				"crouch": return "○"
				"dash": return "L3 / ✕"
				"call_pass", "drop_pass", "warn": return "△"
				"toggle_camera": return "R3"
				"pause": return "Options"
				"confirm": return "✕"
				"cancel": return "○"
				"help": return "D-Pad ↓"
				"guide": return "D-Pad ↑"
				"next_lesson": return "D-Pad →"
				"reset_lesson": return "D-Pad ←"
				"skip": return "✕ / Options"
				"replay_skip": return "✕ / L1"
				"spec_cycle": return "△ / R3"
				"spec_prev": return "L1"
				"spec_next": return "R1"
				"spec_up": return "R1"
				"spec_down": return "L1"
				"fo_draw": return "L↓ / △"
				"fo_quick": return "R2 / L↑"
				"fo_tie": return "L3 / R1"
				"ref_drop": return "R2 / L1"
				"ref_whistle": return "R2 / R1"
				"ref_no_pen": return "R1 / L1"
				"ref_wheel": return "Hold L2"
				"ref_wheel_open": return "R2 / Hold L2"
				"south": return "✕"
				"east": return "○"
				"west": return "□"
				"north": return "△"
				"lb": return "L1"
				"rb": return "R1"
				"lt": return "L2"
				"rt": return "R2"
				"l3": return "L3"
				"r3": return "R3"
		"nintendo":
			match control_id:
				"move": return "LS"
				"look": return "RS"
				"shoot": return "ZR"
				"free_stick": return "ZL"
				"aim_high", "aim_high_alt": return "L"
				"poke_check": return "R / Y"
				"crouch": return "A"
				"dash": return "L3 / B"
				"call_pass", "drop_pass", "warn": return "X"
				"toggle_camera": return "R3"
				"pause": return "+"
				"confirm": return "B"
				"cancel": return "A"
				"help": return "D-Pad ↓"
				"guide": return "D-Pad ↑"
				"next_lesson": return "D-Pad →"
				"reset_lesson": return "D-Pad ←"
				"skip": return "B / +"
				"replay_skip": return "B / L"
				"spec_cycle": return "X / R3"
				"spec_prev": return "L"
				"spec_next": return "R"
				"spec_up": return "R"
				"spec_down": return "L"
				"fo_draw": return "LS↓ / X"
				"fo_quick": return "ZR / LS↑"
				"fo_tie": return "L3 / R"
				"ref_drop": return "ZR / L"
				"ref_whistle": return "ZR / R"
				"ref_no_pen": return "R / L"
				"ref_wheel": return "Hold ZL"
				"ref_wheel_open": return "ZR / Hold ZL"
				"south": return "B"
				"east": return "A"
				"west": return "Y"
				"north": return "X"
				"lb": return "L"
				"rb": return "R"
				"lt": return "ZL"
				"rt": return "ZR"
				"l3": return "L3"
				"r3": return "R3"
		"steam":
			match control_id:
				"move": return "L"
				"look": return "R"
				"shoot": return "R2"
				"free_stick": return "L2"
				"aim_high", "aim_high_alt": return "L1"
				"poke_check": return "R1 / X"
				"crouch": return "B"
				"dash": return "L3 / A"
				"call_pass", "drop_pass", "warn": return "Y"
				"toggle_camera": return "R3"
				"pause": return "Menu"
				"confirm": return "A"
				"cancel": return "B"
				"help": return "D-Pad ↓"
				"guide": return "D-Pad ↑"
				"next_lesson": return "D-Pad →"
				"reset_lesson": return "D-Pad ←"
				"skip": return "A / Menu"
				"replay_skip": return "A / L1"
				"spec_cycle": return "Y / R3"
				"spec_prev": return "L1"
				"spec_next": return "R1"
				"spec_up": return "R1"
				"spec_down": return "L1"
				"fo_draw": return "L↓ / Y"
				"fo_quick": return "R2 / L↑"
				"fo_tie": return "L3 / R1"
				"ref_drop": return "R2 / L1"
				"ref_whistle": return "R2 / R1"
				"ref_no_pen": return "R1 / L1"
				"ref_wheel": return "Hold L2"
				"ref_wheel_open": return "R2 / Hold L2"
				"south": return "A"
				"east": return "B"
				"west": return "X"
				"north": return "Y"
				"lb": return "L1"
				"rb": return "R1"
				"lt": return "L2"
				"rt": return "R2"
				"l3": return "L3"
				"r3": return "R3"
		_:
			# Xbox / XInput standard glyphs
			match control_id:
				"move": return "LS"
				"look": return "RS"
				"shoot": return "RT"
				"free_stick": return "LT"
				"aim_high", "aim_high_alt": return "LB"
				"poke_check": return "RB / X"
				"crouch": return "B"
				"dash": return "L3 / A"
				"call_pass", "drop_pass", "warn": return "Y"
				"toggle_camera": return "R3"
				"pause": return "Menu"
				"confirm": return "A"
				"cancel": return "B"
				"help": return "D-Pad ↓"
				"guide": return "D-Pad ↑"
				"next_lesson": return "D-Pad →"
				"reset_lesson": return "D-Pad ←"
				"skip": return "A / Menu"
				"replay_skip": return "A / LB"
				"spec_cycle": return "Y / R3"
				"spec_prev": return "LB"
				"spec_next": return "RB"
				"spec_up": return "RB"
				"spec_down": return "LB"
				"fo_draw": return "LS↓ / Y"
				"fo_quick": return "RT / LS↑"
				"fo_tie": return "L3 / RB"
				"ref_drop": return "RT / LB"
				"ref_whistle": return "RT / RB"
				"ref_no_pen": return "RB / LB"
				"ref_wheel": return "Hold LT"
				"ref_wheel_open": return "RT / Hold LT"
				"south": return "A"
				"east": return "B"
				"west": return "X"
				"north": return "Y"
				"lb": return "LB"
				"rb": return "RB"
				"lt": return "LT"
				"rt": return "RT"
				"l3": return "L3"
				"r3": return "R3"
	return control_id.to_upper()


func _set_controller_family(fam: String) -> void:
	if controller_family != fam:
		controller_family = fam
		controller_type_changed.emit(fam)


func _set_using_controller(val: bool) -> void:
	if using_controller != val:
		using_controller = val
		input_mode_changed.emit(val)


func is_fullscreen() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func set_fullscreen(enabled: bool) -> void:
	fullscreen_pref = enabled
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED)


func toggle_fullscreen() -> void:
	set_fullscreen(not is_fullscreen())
	save_settings()


func rumble(weak: float, strong: float, duration: float) -> void:
	if not controller_vibration:
		return
	if DisplayServer.get_name() == "headless":
		return
	if XRManager.is_vr_active():
		var amp := clampf(maxf(weak, strong), 0.0, 1.0)
		var freq := lerpf(65.0, 145.0, clampf(strong, 0.0, 1.0))
		XRManager.trigger_haptic("both", freq, amp, duration)
		return
	if not using_controller:
		return
	var dev := get_active_joy_device()
	if dev < 0:
		return
	Input.start_joy_vibration(dev, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), duration)


const HELD_GAMEPLAY_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"dash", &"shoot", &"free_stick", &"aim_high", &"poke_check",
	&"crouch", &"drop_pass", &"call_pass",
]


func is_gameplay_input_focused() -> bool:
	return DisplayServer.get_name() == "headless" or DisplayServer.window_is_focused()


func release_held_actions() -> void:
	for act in HELD_GAMEPLAY_ACTIONS:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			Input.action_release(act)


func _is_action_key_physically_pressed(action: StringName) -> bool:
	if not InputMap.has_action(action):
		return false
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var ek := ev as InputEventKey
			if ek.physical_keycode != KEY_NONE and Input.is_physical_key_pressed(ek.physical_keycode):
				return true
			if ek.keycode != KEY_NONE and Input.is_key_pressed(ek.keycode):
				return true
	return false


func compute_movement_input(is_ctrl: bool, kb_move: Vector2, joy_raw: Vector2, deadzone: float = -1.0) -> Vector2:
	# Strictly isolate keyboard movement from joypad/virtual-gamepad axes when in KBM mode,
	# and apply a clean radial deadzone to the active controller's left stick in controller mode!
	if not is_ctrl:
		return kb_move.normalized() if kb_move.length() > 1.0 else kb_move
	var dz := clampf(deadzone if deadzone >= 0.0 else controller_deadzone, 0.05, 0.35)
	var mag := joy_raw.length()
	if mag > dz:
		var norm := clampf((mag - dz) / maxf(0.05, 1.0 - dz), 0.0, 1.0)
		return (joy_raw / mag) * norm
	return kb_move.normalized() if kb_move.length() > 1.0 else kb_move


func get_movement_input() -> Vector2:
	var is_headless := DisplayServer.get_name() == "headless"
	if not is_headless and not DisplayServer.window_is_focused():
		return Vector2.ZERO
	var kb_move := Vector2.ZERO
	if is_headless:
		kb_move = Vector2(
			Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
			Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
		)
	else:
		var r := 1.0 if _is_action_key_physically_pressed(&"move_right") else 0.0
		var l := 1.0 if _is_action_key_physically_pressed(&"move_left") else 0.0
		var b := 1.0 if _is_action_key_physically_pressed(&"move_back") else 0.0
		var f := 1.0 if _is_action_key_physically_pressed(&"move_forward") else 0.0
		kb_move = Vector2(r - l, b - f)
	var joy_raw := Vector2.ZERO
	if using_controller:
		var dev := get_active_joy_device()
		if dev >= 0:
			joy_raw = Vector2(
				Input.get_joy_axis(dev, JOY_AXIS_LEFT_X),
				Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
			)
	return compute_movement_input(using_controller, kb_move, joy_raw, controller_deadzone)


func apply_controller_deadzone() -> void:
	var dz := clampf(controller_deadzone, 0.05, 0.35)
	for act in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		if InputMap.has_action(act):
			InputMap.action_set_deadzone(act, dz)
	for act in [&"shoot", &"free_stick"]:
		if InputMap.has_action(act):
			InputMap.action_set_deadzone(act, 0.15)


func _setup_controller_input_map() -> void:
	# Ensure Godot UI navigation & confirmation work cleanly with XInput & standard gamepads!
	# (Godot 4's default ui_accept / ui_cancel do NOT include JOY_BUTTON_A / JOY_BUTTON_B!)
	_ensure_joy_button("ui_accept", JOY_BUTTON_A)
	_ensure_joy_button("ui_cancel", JOY_BUTTON_B)
	_ensure_joy_button("ui_up", JOY_BUTTON_DPAD_UP)
	_ensure_joy_button("ui_down", JOY_BUTTON_DPAD_DOWN)
	_ensure_joy_button("ui_left", JOY_BUTTON_DPAD_LEFT)
	_ensure_joy_button("ui_right", JOY_BUTTON_DPAD_RIGHT)
	_ensure_joy_axis("ui_up", JOY_AXIS_LEFT_Y, -1.0)
	_ensure_joy_axis("ui_down", JOY_AXIS_LEFT_Y, 1.0)
	_ensure_joy_axis("ui_left", JOY_AXIS_LEFT_X, -1.0)
	_ensure_joy_axis("ui_right", JOY_AXIS_LEFT_X, 1.0)

	# Dedicated pause action so controller B (ui_cancel) doesn't accidentally pause gameplay
	if not InputMap.has_action("pause"):
		InputMap.add_action("pause", 0.2)
	_ensure_key_action("pause", KEY_ESCAPE)
	_ensure_joy_button("pause", JOY_BUTTON_START)

	# Left Stick -> Skate / Carve
	_ensure_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_ensure_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_ensure_joy_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_ensure_joy_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)

	# Triggers -> Shoot (RT/R2/ZR) & Free-Stick Dangle (LT/L2/ZL)
	_ensure_joy_axis("shoot", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_ensure_joy_axis("free_stick", JOY_AXIS_TRIGGER_LEFT, 1.0)

	# Hold to Aim High / Target Shot (Space / E on keyboard, LB/L1/L on controller)
	_ensure_key_action("aim_high", KEY_SPACE)
	_ensure_key_action("aim_high", KEY_E)
	_ensure_joy_button("aim_high", JOY_BUTTON_LEFT_SHOULDER)

	# Crouch / Stick-on-Ice / Goalie Butterfly (Ctrl / C on keyboard, B/○/A on controller)
	_ensure_key_action("crouch", KEY_CTRL)
	_ensure_key_action("crouch", KEY_C)
	_ensure_joy_button("crouch", JOY_BUTTON_B)

	# Drop Pass (Q on keyboard; R / Y/△/X also drop-passes when carrying the puck)
	_ensure_key_action("drop_pass", KEY_Q)

	# Proximity Voice Chat (T = Push-to-Talk, M = Mute Mic Toggle)
	_ensure_key_action("voice_ptt", KEY_T)
	_ensure_key_action("voice_mute", KEY_M)

	# Bumpers, Stick Clicks, Face Buttons
	_ensure_joy_button("dash", JOY_BUTTON_LEFT_STICK)
	_ensure_joy_button("dash", JOY_BUTTON_A)
	_ensure_joy_button("poke_check", JOY_BUTTON_RIGHT_SHOULDER)
	_ensure_joy_button("poke_check", JOY_BUTTON_X)
	_ensure_joy_button("call_pass", JOY_BUTTON_Y)
	_ensure_joy_button("toggle_camera", JOY_BUTTON_RIGHT_STICK)
	_ensure_joy_button("toggle_camera", JOY_BUTTON_BACK)

	apply_controller_deadzone()


func _ensure_key_action(action: StringName, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and (ev.physical_keycode == keycode or ev.keycode == keycode):
			return
	var k := InputEventKey.new()
	k.physical_keycode = keycode
	InputMap.action_add_event(action, k)


func _ensure_joy_button(action: StringName, btn: JoyButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and ev.button_index == btn:
			return
	var jb := InputEventJoypadButton.new()
	jb.button_index = btn
	jb.device = -1
	InputMap.action_add_event(action, jb)


func _ensure_joy_axis(action: StringName, axis: JoyAxis, axis_val: float) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadMotion and ev.axis == axis and signf(ev.axis_value) == signf(axis_val):
			return
	var jm := InputEventJoypadMotion.new()
	jm.axis = axis
	jm.axis_value = axis_val
	jm.device = -1
	InputMap.action_add_event(action, jm)


func resolve_ref_bot_behavior(mode: String = "balanced") -> String:
	if mode == "random":
		var keys := ["balanced", "passive", "strict", "home_bias", "away_bias"]
		return str(keys[randi() % keys.size()])
	if REF_BOT_BEHAVIORS.has(mode):
		return mode
	return "balanced"


func get_ref_bot_profile(behavior_id: String) -> Dictionary:
	return REF_BOT_BEHAVIORS.get(behavior_id, REF_BOT_BEHAVIORS["balanced"])


func get_team_color(team: int) -> Color:
	if team >= 0 and team < TEAM_COLORS.size():
		return TEAM_COLORS[team]
	return TEAM_COLORS[0]


func get_team_accent(team: int) -> Color:
	if team >= 0 and team < TEAM_ACCENT_COLORS.size():
		return TEAM_ACCENT_COLORS[team]
	return TEAM_ACCENT_COLORS[0]


func get_team_name(team: int) -> String:
	if team >= 0 and team < TEAM_NAMES.size():
		return TEAM_NAMES[team]
	return "TEAM"


func resolve_helmet_color(color_idx: int, team: int) -> Color:
	var idx := posmod(color_idx, AVATAR_ACCESSORY_PALETTE.size())
	var col: Color = AVATAR_ACCESSORY_PALETTE[idx]
	if col.r < 0.0:
		return get_team_color(team)
	return col


func resolve_goalie_mask_color(mask_style: int, helmet_idx: int, team: int) -> Color:
	var idx := clampi(mask_style, 0, GOALIE_MASK_STYLES.size() - 1)
	var col: Color = GOALIE_MASK_STYLES[idx]["color"]
	if col.r <= -2.5:
		return resolve_helmet_color(helmet_idx, team)
	if col.r <= -0.5:
		return get_team_color(team)
	return col


func resolve_goalie_pad_color(pad_style: int, team: int) -> Color:
	var idx := clampi(pad_style, 0, GOALIE_PAD_STYLES.size() - 1)
	var col: Color = GOALIE_PAD_STYLES[idx]["color"]
	if col.r <= -1.5:
		return get_team_accent(team)
	if col.r <= -0.5:
		return get_team_color(team)
	return col


func get_local_appearance_dict() -> Dictionary:
	return {
		"jn": clampi(jersey_number, 1, 99),
		"hc": clampi(helmet_color_index, 0, AVATAR_ACCESSORY_PALETTE.size() - 1),
		"ac": clampi(accessory_style, 0, ACCESSORY_STYLES.size() - 1),
		"ey": clampi(eye_style, 0, EYE_STYLES.size() - 1),
		"bd": clampi(body_build, 0, BODY_BUILD_STYLES.size() - 1),
		"tp": clampi(stick_tape_index, 0, STICK_TAPE_COLORS.size() - 1),
		"sh": clampi(stick_shaft_style, 0, STICK_SHAFT_STYLES.size() - 1),
		"gl": clampi(glove_style, 0, GLOVE_STYLES.size() - 1),
		"sk": clampi(skate_accent_index, 0, SKATE_ACCENT_COLORS.size() - 1),
		"lh": left_handed,
		"gp": clampi(goalie_pad_style, 0, GOALIE_PAD_STYLES.size() - 1),
		"gm": clampi(goalie_mask_style, 0, GOALIE_MASK_STYLES.size() - 1),
		"rh": clampi(ref_helmet_style, 0, REF_HELMET_STYLES.size() - 1),
		"ra": clampi(ref_armband_index, 0, REF_ARMBAND_COLORS.size() - 1),
		"rw": clampi(ref_whistle_style, 0, REF_WHISTLE_STYLES.size() - 1),
	}


func sanitize_appearance_dict(raw: Variant, fallback_color_idx: int = 0) -> Dictionary:
	var src: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	return {
		"jn": clampi(int(src.get("jn", 19)), 1, 99),
		"hc": clampi(int(src.get("hc", fallback_color_idx)), 0, AVATAR_ACCESSORY_PALETTE.size() - 1),
		"ac": clampi(int(src.get("ac", 1)), 0, ACCESSORY_STYLES.size() - 1),
		"ey": clampi(int(src.get("ey", 0)), 0, EYE_STYLES.size() - 1),
		"bd": clampi(int(src.get("bd", 1)), 0, BODY_BUILD_STYLES.size() - 1),
		"tp": clampi(int(src.get("tp", 2)), 0, STICK_TAPE_COLORS.size() - 1),
		"sh": clampi(int(src.get("sh", 0)), 0, STICK_SHAFT_STYLES.size() - 1),
		"gl": clampi(int(src.get("gl", 0)), 0, GLOVE_STYLES.size() - 1),
		"sk": clampi(int(src.get("sk", 0)), 0, SKATE_ACCENT_COLORS.size() - 1),
		"lh": bool(src.get("lh", false)),
		"gp": clampi(int(src.get("gp", 0)), 0, GOALIE_PAD_STYLES.size() - 1),
		"gm": clampi(int(src.get("gm", 0)), 0, GOALIE_MASK_STYLES.size() - 1),
		"rh": clampi(int(src.get("rh", 0)), 0, REF_HELMET_STYLES.size() - 1),
		"ra": clampi(int(src.get("ra", 0)), 0, REF_ARMBAND_COLORS.size() - 1),
		"rw": clampi(int(src.get("rw", 0)), 0, REF_WHISTLE_STYLES.size() - 1),
	}


func appearance_to_style_opts(raw: Variant, fallback_color_idx: int = 0) -> Dictionary:
	var app := sanitize_appearance_dict(raw, fallback_color_idx)
	var bd_idx := int(app["bd"])
	var tp_idx := int(app["tp"])
	return {
		"jersey_num": int(app["jn"]),
		"helmet_color_index": int(app["hc"]),
		"accessory": int(app["ac"]),
		"eye_style": int(app["ey"]),
		"angry_brows": int(app["ey"]) == 1,
		"body_width": float(BODY_BUILD_STYLES[bd_idx]["width"]),
		"tape_color": STICK_TAPE_COLORS[tp_idx]["color"],
		"stick_shaft_style": int(app["sh"]),
		"glove_style": int(app["gl"]),
		"skate_accent_index": int(app["sk"]),
		"left_handed": bool(app["lh"]),
		"goalie_pad_style": int(app["gp"]),
		"goalie_mask_style": int(app["gm"]),
		"ref_helmet_style": int(app["rh"]),
		"ref_armband_index": int(app["ra"]),
		"ref_whistle_style": int(app["rw"]),
	}


func reset_customization_defaults() -> void:
	jersey_number = 19
	helmet_color_index = 0
	accessory_style = 1
	eye_style = 0
	body_build = 1
	stick_tape_index = 2
	stick_shaft_style = 0
	glove_style = 0
	skate_accent_index = 0
	left_handed = false
	goalie_pad_style = 0
	goalie_mask_style = 0
	ref_helmet_style = 0
	ref_armband_index = 0
	ref_whistle_style = 0
	save_settings()


var _faceoff_spots_cache: Array[Dictionary] = []


func get_faceoff_spots() -> Array[Dictionary]:
	if _faceoff_spots_cache.is_empty():
		_faceoff_spots_cache = [
			{"name": "CENTER ICE", "pos": Vector3(0.0, 0.0, 0.0)},
			{"name": "BLUE ZONE LEFT", "pos": Vector3(-FACEOFF_ZONE_X, 0.0, -FACEOFF_ZONE_Z)},
			{"name": "BLUE ZONE RIGHT", "pos": Vector3(FACEOFF_ZONE_X, 0.0, -FACEOFF_ZONE_Z)},
			{"name": "PEACH ZONE LEFT", "pos": Vector3(-FACEOFF_ZONE_X, 0.0, FACEOFF_ZONE_Z)},
			{"name": "PEACH ZONE RIGHT", "pos": Vector3(FACEOFF_ZONE_X, 0.0, FACEOFF_ZONE_Z)},
		]
	return _faceoff_spots_cache


func get_nearest_faceoff_spot(pos: Vector3) -> Dictionary:
	var spots := get_faceoff_spots()
	var blue_line_z := RINK_HALF_LENGTH * 0.30
	if pos.z < -blue_line_z:
		return spots[1] if pos.x < 0.0 else spots[2]
	elif pos.z > blue_line_z:
		return spots[3] if pos.x < 0.0 else spots[4]
	return spots[0]


func rink_signed_distance(pos: Vector3) -> float:
	var hw := RINK_HALF_WIDTH
	var hl := RINK_HALF_LENGTH
	var r := RINK_CORNER_RADIUS
	var q := Vector2(absf(pos.x) - (hw - r), absf(pos.z) - (hl - r))
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r


func is_point_inside_rink(pos: Vector3, tolerance: float = 0.0) -> bool:
	return rink_signed_distance(pos) <= tolerance


func clamp_point_inside_rink(pos: Vector3, margin: float = 1.8) -> Vector3:
	var hw := RINK_HALF_WIDTH - margin
	var hl := RINK_HALF_LENGTH - margin
	var r := maxf(1.0, RINK_CORNER_RADIUS - margin)
	var x := clampf(pos.x, -hw, hw)
	var z := clampf(pos.z, -hl, hl)
	var cx := hw - r
	var cz := hl - r
	if absf(x) > cx and absf(z) > cz:
		var corner := Vector2(signf(x) * cx, signf(z) * cz)
		var delta := Vector2(x, z) - corner
		if delta.length() > r:
			var clamped := corner + delta.normalized() * r
			x = clamped.x
			z = clamped.y
	return Vector3(x, pos.y, z)


func make_bubbly_material(color: Color, rim_strength: float = 0.45, roughness: float = 0.24, emission: float = 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/bubbly_toon.gdshader")
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("rim_strength", rim_strength)
	mat.set_shader_parameter("roughness_val", roughness)
	mat.set_shader_parameter("emission_boost", emission)
	return mat


# ==============================================================================
# AI-CREATED ASSET PROVENANCE & ARTIST DROP-IN SWAP LOADER
# Every AI-created asset is cataloged in res://assets/AI_ASSETS_MANIFEST.md and
# res://assets/ai_assets.json. Dropping an artist file at artist_path swaps it
# automatically and clears the AI-asset indicator.
# ==============================================================================

const AI_ASSETS_MANIFEST_JSON := "res://assets/ai_assets.json"


func _load_texture_any(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if ResourceLoader.exists(res_path):
		var loaded := ResourceLoader.load(res_path)
		if loaded is Texture2D:
			return loaded as Texture2D
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.new()
		if img.load(abs_path) == OK and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func load_swappable_texture(asset_id: String, artist_path: String, ai_fallback_path: String) -> Dictionary:
	var artist_tex := _load_texture_any(artist_path)
	if artist_tex != null:
		return {
			"asset_id": asset_id,
			"texture": artist_tex,
			"is_ai": false,
			"path": artist_path,
			"artist_replacement_path": artist_path,
		}
	var ai_tex := _load_texture_any(ai_fallback_path)
	return {
		"asset_id": asset_id,
		"texture": ai_tex,
		"is_ai": ai_tex != null,
		"path": ai_fallback_path if ai_tex != null else "",
		"artist_replacement_path": artist_path,
	}
