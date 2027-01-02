extends Node

# Procedural bubbly-crisp arcade hockey SFX synthesizer with 3D spatialization,
# ice-arena acoustic reverb/echo buses, dynamic ambient soundscapes,
# multi-variant sound pools, and anti-overlap voice throttling.

const MIX_RATE := 22050
const WORLD_SFX_TRIM_DB := -6.5
const UI_SFX_TRIM_DB := -5.5
const POOL_2D_SIZE := 8
const POOL_3D_SIZE := 18

const BUS_UI := "UI"
const BUS_ARENA_SFX := "ArenaSFX"
const BUS_ARENA_AMBIENCE := "ArenaAmbience"

const UI_ONLY_SFX := {
	"ui_pop": true,
	"cam_toggle": true,
	"countdown": true,
	"period_tick": true,
	"pass_call": true,
	"save_chime": true,
}

var _players_2d: Array[AudioStreamPlayer] = []
var _players_3d: Array[AudioStreamPlayer3D] = []
var _player_2d_tags: Array[String] = []
var _player_3d_tags: Array[String] = []
var _next_2d_idx: int = 0
var _next_3d_idx: int = 0

var _arena_reverb: AudioEffectReverb = null
var _arena_delay: AudioEffectDelay = null
var _ambience_reverb: AudioEffectReverb = null
var _amb_hum_player: AudioStreamPlayer = null
var _amb_crowd_player: AudioStreamPlayer = null
var _amb_active: bool = false
var _amb_target_energy: float = 0.35
var _amb_current_energy: float = 0.0
var _amb_is_practice: bool = false
var _amb_is_paused: bool = false
var _amb_is_ref: bool = false
var _amb_fade: float = 0.0

var _stream_variants: Dictionary = {} # sfx_name -> Array[AudioStreamWAV]
var _loop_streams: Dictionary = {}    # loop_name -> AudioStreamWAV
var _last_variant_idx: Dictionary = {}
var _last_play_ms: Dictionary = {}

const SFX_COOLDOWNS_MS := {
	"puck_cradle": 160,
	"puck_tap": 110,
	"puck_ice_land": 150,
	"puck_deflect": 110,
	"board_thud": 120,
	"board_crash": 220,
	"glass_shatter": 220,
	"pad_save": 150,
	"poke_hit": 110,
	"poke_miss": 145,
	"stick_whiff": 160,
	"stick_clatter": 230,
	"brake": 220,
	"dash": 160,
	"stamina_low": 260,
	"turbo_channel": 180,
	"skate_stride": 110,
	"post_ding": 150,
	"target_hit": 90,
	"bonk": 170,
	"heavy_hit": 220,
	"ui_pop": 55,
	"pass_call": 180,
	"cam_toggle": 100,
	"celly_pop": 140,
	"period_tick": 180,
	"crowd_cheer": 1800,
	"crowd_boo": 1800,
	"crowd_ooh": 1400,
	"organ_charge": 4500,
	"ambient_clap": 3200,
	"ambient_bench_tap": 3600,
	"ambient_fan_whoop": 3800,
	"ambient_ice_creak": 4200,
	"ambient_distant_organ": 14000,
}

const SFX_MAX_POLYPHONY := {
	"puck_cradle": 1,
	"puck_tap": 2,
	"puck_ice_land": 1,
	"puck_deflect": 2,
	"board_thud": 2,
	"pad_save": 2,
	"poke_hit": 2,
	"poke_miss": 1,
	"stick_whiff": 1,
	"stick_clatter": 2,
	"brake": 2,
	"dash": 2,
	"skate_stride": 3,
	"bonk": 2,
	"ui_pop": 2,
	"ambient_clap": 1,
	"ambient_bench_tap": 1,
	"ambient_fan_whoop": 1,
	"ambient_ice_creak": 1,
	"ambient_distant_organ": 1,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_arena_audio_buses()

	for i in range(POOL_2D_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = BUS_ARENA_SFX
		add_child(p)
		_players_2d.append(p)
		_player_2d_tags.append("")

	for i in range(POOL_3D_SIZE):
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = BUS_ARENA_SFX
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.unit_size = 5.5
		p3.max_distance = 36.0
		p3.max_db = -1.0
		p3.panning_strength = 1.75
		p3.attenuation_filter_cutoff_hz = 4000.0
		p3.attenuation_filter_db = -16.0
		add_child(p3)
		_players_3d.append(p3)
		_player_3d_tags.append("")

	_build_all_sfx()
	_setup_ambient_players()


func _setup_arena_audio_buses() -> void:
	# 1. Dry UI bus so menu & HUD pips remain crisp without arena reverb
	if AudioServer.get_bus_index(BUS_UI) == -1:
		var ui_idx := AudioServer.bus_count
		AudioServer.add_bus(ui_idx)
		AudioServer.set_bus_name(ui_idx, BUS_UI)
		AudioServer.set_bus_send(ui_idx, "Master")

	# 2. Ice Arena SFX bus with lively rink reflections + subtle rafter slapback echo!
	var arena_idx := AudioServer.get_bus_index(BUS_ARENA_SFX)
	if arena_idx == -1:
		arena_idx = AudioServer.bus_count
		AudioServer.add_bus(arena_idx)
		AudioServer.set_bus_name(arena_idx, BUS_ARENA_SFX)
		AudioServer.set_bus_send(arena_idx, "Master")

		_arena_reverb = AudioEffectReverb.new()
		_arena_reverb.room_size = 0.74
		_arena_reverb.damping = 0.36
		_arena_reverb.spread = 0.92
		_arena_reverb.hipass = 0.14
		_arena_reverb.predelay_msec = 28.0
		_arena_reverb.predelay_feedback = 0.18
		_arena_reverb.dry = 0.88
		_arena_reverb.wet = 0.34
		AudioServer.add_bus_effect(arena_idx, _arena_reverb)

		_arena_delay = AudioEffectDelay.new()
		_arena_delay.dry = 1.0
		_arena_delay.tap1_active = true
		_arena_delay.tap1_delay_ms = 115.0
		_arena_delay.tap1_level_db = -17.5
		_arena_delay.tap1_pan = -0.35
		_arena_delay.tap2_active = true
		_arena_delay.tap2_delay_ms = 185.0
		_arena_delay.tap2_level_db = -21.0
		_arena_delay.tap2_pan = 0.35
		_arena_delay.feedback_active = false
		AudioServer.add_bus_effect(arena_idx, _arena_delay)

	# 3. Dedicated Arena Ambience bus with soft warm spatial wash
	var amb_idx := AudioServer.get_bus_index(BUS_ARENA_AMBIENCE)
	if amb_idx == -1:
		amb_idx = AudioServer.bus_count
		AudioServer.add_bus(amb_idx)
		AudioServer.set_bus_name(amb_idx, BUS_ARENA_AMBIENCE)
		AudioServer.set_bus_send(amb_idx, "Master")

		_ambience_reverb = AudioEffectReverb.new()
		_ambience_reverb.room_size = 0.68
		_ambience_reverb.damping = 0.54
		_ambience_reverb.spread = 0.95
		_ambience_reverb.hipass = 0.18
		_ambience_reverb.dry = 0.92
		_ambience_reverb.wet = 0.24
		AudioServer.add_bus_effect(amb_idx, _ambience_reverb)


func _setup_ambient_players() -> void:
	_amb_hum_player = AudioStreamPlayer.new()
	_amb_hum_player.name = "ArenaRinkHumLoop"
	_amb_hum_player.bus = BUS_ARENA_AMBIENCE
	_amb_hum_player.stream = _loop_streams.get("ambient_rink_hum", null)
	_amb_hum_player.volume_db = -80.0
	add_child(_amb_hum_player)

	_amb_crowd_player = AudioStreamPlayer.new()
	_amb_crowd_player.name = "ArenaCrowdBedLoop"
	_amb_crowd_player.bus = BUS_ARENA_AMBIENCE
	_amb_crowd_player.stream = _loop_streams.get("ambient_crowd_bed", null)
	_amb_crowd_player.volume_db = -80.0
	add_child(_amb_crowd_player)


func get_arena_sfx_bus_name() -> String:
	return BUS_ARENA_SFX


func set_arena_ambience(active: bool, crowd_energy: float = 0.38, is_practice: bool = false, is_paused: bool = false, is_ref: bool = false) -> void:
	_amb_active = active
	_amb_target_energy = clampf(crowd_energy, 0.0, 1.0)
	_amb_is_practice = is_practice
	_amb_is_paused = is_paused
	_amb_is_ref = is_ref

	# Empty practice rink sounds slightly more hollow & echoey than a crowd-filled match!
	if _arena_reverb != null:
		var target_room := 0.82 if is_practice else 0.72
		var target_wet := 0.40 if is_practice else 0.33
		var target_damp := 0.28 if is_practice else 0.38
		_arena_reverb.room_size = lerpf(_arena_reverb.room_size, target_room, 0.15)
		_arena_reverb.wet = lerpf(_arena_reverb.wet, target_wet, 0.15)
		_arena_reverb.damping = lerpf(_arena_reverb.damping, target_damp, 0.15)


func stop_arena_ambience() -> void:
	_amb_active = false
	_amb_target_energy = 0.0
	_amb_is_paused = false
	if _amb_hum_player != null and _amb_hum_player.playing:
		_amb_hum_player.stop()
	if _amb_crowd_player != null and _amb_crowd_player.playing:
		_amb_crowd_player.stop()
	_amb_fade = 0.0
	_amb_current_energy = 0.0


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _amb_hum_player == null or _amb_crowd_player == null:
		return

	var target_fade := 1.0 if _amb_active else 0.0
	_amb_fade = lerpf(_amb_fade, target_fade, clampf(delta * 3.8, 0.0, 1.0))
	_amb_current_energy = lerpf(_amb_current_energy, _amb_target_energy, clampf(delta * 2.4, 0.0, 1.0))

	if _amb_fade < 0.01 and not _amb_active:
		if _amb_hum_player.playing:
			_amb_hum_player.stop()
		if _amb_crowd_player.playing:
			_amb_crowd_player.stop()
		return

	if not _amb_hum_player.playing and _amb_hum_player.stream != null:
		_amb_hum_player.play()
	if not _amb_crowd_player.playing and _amb_crowd_player.stream != null:
		_amb_crowd_player.play()

	var master_db := linear_to_db(maxf(GameConfig.master_volume, 0.001))
	var fade_db := linear_to_db(maxf(_amb_fade, 0.001))
	var pause_duck_db := -11.5 if _amb_is_paused else 0.0
	var ref_boost_db := 2.2 if _amb_is_ref else 0.0

	# Layer A: Cool ice-rink HVAC / overhead air room tone (slightly clearer in quiet practice!)
	var hum_base_db := -20.5 if _amb_is_practice else -23.5
	_amb_hum_player.volume_db = clampf(hum_base_db + master_db + fade_db + pause_duck_db * 0.65, -75.0, -6.0)

	# Layer B: Live small-arena crowd murmur (scales smoothly with match intensity; near-silent in empty practice!)
	if _amb_is_practice:
		_amb_crowd_player.volume_db = -72.0
	else:
		var crowd_base_db := lerpf(-24.5, -14.0, _amb_current_energy)
		_amb_crowd_player.volume_db = clampf(crowd_base_db + ref_boost_db + master_db + fade_db + pause_duck_db, -75.0, -4.0)
		_amb_crowd_player.pitch_scale = lerpf(0.96, 1.06, _amb_current_energy)


func _build_all_sfx() -> void:
	# Subtle woody stick-tape puck catch/cradle (3 distinct gentle ticks)
	_register_variants("puck_cradle", [
		_gen_wood_tick(0.038, 720.0, 0.22, 0.16),
		_gen_wood_tick(0.042, 810.0, 0.20, 0.18),
		_gen_wood_tick(0.035, 650.0, 0.22, 0.14),
	])

	# Soft hollow rubber landing on ice
	_register_variants("puck_ice_land", [
		_gen_rubber_land(0.062, 195.0, 0.30),
		_gen_rubber_land(0.058, 170.0, 0.28),
	])

	# Crisp saucer lob / light pass flick
	_register_variants("lob_pass", [
		_gen_lob_flick(0.075, 480.0, 740.0, 0.34),
		_gen_lob_flick(0.080, 520.0, 790.0, 0.32),
	])

	# Snappy composite wrist shot
	_register_variants("wrist_shot", [
		_gen_wrist_crack(0.105, 420.0, 175.0, 0.48),
		_gen_wrist_crack(0.112, 465.0, 190.0, 0.46),
		_gen_wrist_crack(0.098, 390.0, 160.0, 0.48),
	])

	# Backwards-compatible alias for generic puck tap
	_stream_variants["puck_tap"] = _stream_variants["wrist_shot"]

	# Deep resonant slapshot crack + ice slap
	_register_variants("slapshot", [
		_gen_slapshot(0.165, 310.0, 76.0, 0.62, false),
		_gen_slapshot(0.172, 285.0, 70.0, 0.60, false),
	])
	_register_variants("perfect_slap", [
		_gen_slapshot(0.195, 330.0, 78.0, 0.64, true),
	])
	_register_variants("one_timer", [
		_gen_one_timer(),
	])

	# Airy stick whiff (swinging without puck) & woody/composite stick-on-stick clatter during battles
	_register_variants("stick_whiff", [
		_gen_air_swish(0.115, 620.0, 290.0, 0.24),
		_gen_air_swish(0.108, 690.0, 320.0, 0.22),
	])
	_register_variants("stick_clatter", [
		_gen_stick_clatter(0.16, 860.0, 1140.0, 0.30, 2),
		_gen_stick_clatter(0.20, 740.0, 1020.0, 0.28, 3),
		_gen_stick_clatter(0.15, 920.0, 790.0, 0.29, 2),
	])

	# Poke check: distinct hit vs miss
	_register_variants("poke_hit", [
		_gen_wood_tick(0.056, 940.0, 0.42, 0.32),
		_gen_wood_tick(0.052, 860.0, 0.40, 0.30),
	])
	_register_variants("poke_miss", [
		_gen_air_swish(0.072, 920.0, 480.0, 0.18),
		_gen_air_swish(0.068, 840.0, 440.0, 0.17),
	])
	_stream_variants["poke"] = _stream_variants["poke_hit"]

	# Glancing stick/shin deflection
	_register_variants("puck_deflect", [
		_gen_wood_tick(0.064, 1080.0, 0.36, 0.24),
		_gen_wood_tick(0.058, 960.0, 0.34, 0.26),
	])

	# Soft muffled goalie pad save
	_register_variants("pad_save", [
		_gen_pad_thump(0.11, 145.0, 0.44),
		_gen_pad_thump(0.105, 130.0, 0.42),
	])

	# Dasher boards & plexiglass thud vs heavy boarding crash
	_register_variants("board_thud", [
		_gen_board_impact(0.115, 150.0, 0.40, false),
		_gen_board_impact(0.108, 132.0, 0.38, false),
		_gen_board_impact(0.122, 165.0, 0.38, false),
	])
	_register_variants("board_crash", [
		_gen_board_impact(0.22, 118.0, 0.58, true),
	])
	_register_variants("glass_shatter", [
		_gen_glass_shatter(0.55, 0.62),
		_gen_glass_shatter(0.52, 0.60),
	])

	# Goal post metallic pipe ring vs practice acrylic target knockback
	_register_variants("post_ding", [
		_gen_pipe_ring(1240.0, 0.34, 0.44),
		_gen_pipe_ring(1310.0, 0.32, 0.42),
	])
	_register_variants("target_hit", [
		_gen_target_clack(0.17, 780.0, 0.46),
		_gen_target_clack(0.16, 860.0, 0.44),
	])

	# Skate movement: stride push, hockey stop scrape, check lunge, turbo channel
	_register_variants("skate_stride", [
		_gen_ice_stride(0.13, 1850.0, 0.30),
		_gen_ice_stride(0.12, 2150.0, 0.28),
		_gen_ice_stride(0.14, 1620.0, 0.30),
	])
	_register_variants("brake", [
		_gen_ice_scrape(0.21, 2400.0, 1050.0, 0.30),
		_gen_ice_scrape(0.19, 2650.0, 1200.0, 0.28),
		_gen_ice_scrape(0.22, 2150.0, 960.0, 0.30),
	])
	_register_variants("dash", [
		_gen_air_swish(0.15, 240.0, 660.0, 0.34),
		_gen_air_swish(0.14, 270.0, 720.0, 0.32),
	])
	_register_variants("stamina_low", [
		_gen_air_swish(0.11, 220.0, 125.0, 0.24),
	])
	_register_variants("turbo_channel", [
		_gen_turbo_shimmer(0.14, 340.0, 820.0, 0.26),
	])

	# Body checks: normal cushioned check vs heavy knockdown
	_register_variants("bonk", [
		_gen_body_check(0.175, 165.0, 0.50, false),
		_gen_body_check(0.165, 185.0, 0.48, false),
	])
	_register_variants("heavy_hit", [
		_gen_body_check(0.24, 130.0, 0.60, true),
	])

	# Distinct local feedback cues (replacing reused ui_pop!)
	_register_variants("pass_call", [
		_gen_double_tap(0.15, 760.0, 0.28),
	])
	_register_variants("cam_toggle", [
		_gen_wood_tick(0.036, 1180.0, 0.18, 0.10),
	])
	_register_variants("save_chime", [
		_gen_two_note_chime(659.25, 987.77, 0.19, 0.34),
	])

	# Match & UI cues (cleaner, softer headroom)
	_register_variants("countdown", [
		_gen_marimba_pip(620.0, 0.13, 0.34),
	])
	_register_variants("faceoff", [
		_gen_two_note_chime(587.33, 880.0, 0.24, 0.42),
	])
	_register_variants("whistle", [
		_gen_whistle(0.36, 0.30),
	])
	_register_variants("goal_horn", [
		_gen_goal_fanfare(),
	])
	_register_variants("ui_pop", [
		_gen_soft_pop(0.055, 480.0, 720.0, 0.22),
	])
	_register_variants("celly_pop", [
		_gen_soft_pop(0.11, 360.0, 880.0, 0.30),
		_gen_soft_pop(0.11, 410.0, 960.0, 0.28),
	])
	_register_variants("period_tick", [
		_gen_marimba_pip(880.0, 0.11, 0.36),
	])
	_register_variants("period_buzzer", [
		_gen_period_buzzer(0.88, 0.44),
	])

	# Dynamic small-arena crowd reactions & classic hockey organ jingle!
	_register_variants("crowd_cheer", [
		_gen_crowd_swell(1.35, 0.34, false),
		_gen_crowd_swell(1.25, 0.32, false),
	])
	_register_variants("crowd_boo", [
		_gen_crowd_boo(1.15, 0.30),
	])
	_register_variants("crowd_ooh", [
		_gen_crowd_swell(0.72, 0.28, true),
	])
	_register_variants("organ_charge", [
		_gen_organ_charge(0.24),
	])

	# Layered ambient arena one-shots (stands claps, bench stick taps, fan cheers, cold rink creaks, distant PA organ)
	_register_variants("ambient_clap", [
		_gen_crowd_clap_burst(0.95, 4, 0.24),
		_gen_crowd_clap_burst(1.12, 5, 0.22),
	])
	_register_variants("ambient_bench_tap", [
		_gen_bench_stick_taps(0.68, 3, 0.26),
		_gen_bench_stick_taps(0.84, 4, 0.24),
	])
	_register_variants("ambient_fan_whoop", [
		_gen_fan_whoop(0.46, 520.0, 860.0, 0.20),
		_gen_fan_whoop(0.52, 430.0, 740.0, 0.19),
		_gen_fan_whoop(0.42, 610.0, 960.0, 0.18),
	])
	_register_variants("ambient_ice_creak", [
		_gen_ice_creak(0.42, 165.0, 0.18),
		_gen_ice_creak(0.36, 220.0, 0.16),
	])
	_register_variants("ambient_distant_organ", [
		_gen_distant_organ_vamp(1.25, 0.16, false),
		_gen_distant_organ_vamp(1.30, 0.15, true),
	])

	# Seamless looping 3D ice-skating & continuous arena ambience streams
	_loop_streams["skate_glide_loop"] = _gen_ice_glide_loop(1.25, false)
	_loop_streams["opponent_approach_loop"] = _gen_ice_glide_loop(1.25, true)
	_loop_streams["ambient_rink_hum"] = _gen_arena_rink_hum_loop(3.6)
	_loop_streams["ambient_crowd_bed"] = _gen_arena_crowd_bed_loop(4.4)


func _register_variants(sfx_name: String, list: Array[AudioStreamWAV]) -> void:
	_stream_variants[sfx_name] = list


func get_loop_stream(loop_name: String) -> AudioStreamWAV:
	return _loop_streams.get(loop_name, null) as AudioStreamWAV


func _pick_variant(sfx_name: String) -> AudioStreamWAV:
	if not _stream_variants.has(sfx_name):
		return null
	var arr: Array = _stream_variants[sfx_name]
	if arr.is_empty():
		return null
	if arr.size() == 1:
		return arr[0] as AudioStreamWAV
	var prev_idx := int(_last_variant_idx.get(sfx_name, -1))
	var idx := randi() % arr.size()
	if idx == prev_idx:
		idx = (idx + 1 + (randi() % (arr.size() - 1))) % arr.size()
	_last_variant_idx[sfx_name] = idx
	return arr[idx] as AudioStreamWAV


func _can_play(sfx_name: String) -> bool:
	var now_ms := Time.get_ticks_msec()
	var cd_ms := int(SFX_COOLDOWNS_MS.get(sfx_name, 0))
	if cd_ms > 0:
		var last_ms := int(_last_play_ms.get(sfx_name, -99999))
		if now_ms - last_ms < cd_ms:
			return false
	var max_poly := int(SFX_MAX_POLYPHONY.get(sfx_name, 0))
	if max_poly > 0:
		var active := 0
		for i in range(_players_3d.size()):
			if _player_3d_tags[i] == sfx_name and _players_3d[i].playing:
				active += 1
		for i in range(_players_2d.size()):
			if _player_2d_tags[i] == sfx_name and _players_2d[i].playing:
				active += 1
		if active >= max_poly:
			return false
	_last_play_ms[sfx_name] = now_ms
	return true


func play_sfx(sfx_name: String, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream := _pick_variant(sfx_name)
	if stream == null or not _can_play(sfx_name):
		return

	var idx := _acquire_2d_player_idx()
	var p := _players_2d[idx]
	_player_2d_tags[idx] = sfx_name
	p.bus = BUS_UI if UI_ONLY_SFX.has(sfx_name) else BUS_ARENA_SFX
	p.stream = stream
	p.volume_db = volume_db + UI_SFX_TRIM_DB + linear_to_db(maxf(GameConfig.master_volume, 0.001))
	p.pitch_scale = clampf(pitch_scale * randf_range(0.985, 1.015), 0.5, 2.2)
	p.play()


func play_sfx_3d(
	sfx_name: String,
	world_pos: Vector3,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0,
	max_dist: float = 34.0,
	unit_size: float = 5.5
) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream := _pick_variant(sfx_name)
	if stream == null or not _can_play(sfx_name):
		return

	var idx := _acquire_3d_player_idx()
	var p3 := _players_3d[idx]
	_player_3d_tags[idx] = sfx_name
	p3.global_position = world_pos
	p3.unit_size = unit_size
	p3.max_distance = max_dist
	p3.stream = stream
	p3.volume_db = volume_db + WORLD_SFX_TRIM_DB + linear_to_db(maxf(GameConfig.master_volume, 0.001))
	p3.pitch_scale = clampf(pitch_scale * randf_range(0.97, 1.03), 0.5, 2.2)
	p3.play()


func _acquire_2d_player_idx() -> int:
	for i in range(_players_2d.size()):
		var cand := (_next_2d_idx + i) % _players_2d.size()
		if not _players_2d[cand].playing:
			_next_2d_idx = (cand + 1) % _players_2d.size()
			return cand
	var stolen := _next_2d_idx
	_next_2d_idx = (_next_2d_idx + 1) % _players_2d.size()
	return stolen


func _acquire_3d_player_idx() -> int:
	for i in range(_players_3d.size()):
		var cand := (_next_3d_idx + i) % _players_3d.size()
		if not _players_3d[cand].playing:
			_next_3d_idx = (cand + 1) % _players_3d.size()
			return cand
	var stolen := _next_3d_idx
	_next_3d_idx = (_next_3d_idx + 1) % _players_3d.size()
	return stolen


func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _gen_wood_tick(duration: float, freq: float, amp: float, noise_amt: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var prev := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := minf(u * 40.0, 1.0) * pow(1.0 - u, 3.2)
		var f := lerpf(freq * 1.18, freq * 0.72, u)
		phase += TAU * f / float(MIX_RATE)
		var white := randf() * 2.0 - 1.0
		var bp := (white - prev) * 0.65
		prev = white
		var wood := sin(phase) * 0.65 + sin(phase * 2.31) * 0.25
		samples[i] = (wood + bp * noise_amt * pow(1.0 - u, 2.5)) * env * amp
	return _make_wav(samples)


func _gen_stick_clatter(duration: float, f1: float, f2: float, amp: float, taps: int) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var tap_offsets: Array[float] = [0.0, 0.052, 0.112]
	var tap_freqs: Array[float] = [f1, f2, (f1 + f2) * 0.54]
	var tap_gains: Array[float] = [1.0, 0.76, 0.58]
	for t_idx in range(mini(taps, 3)):
		var start_i := int(tap_offsets[t_idx] * float(MIX_RATE))
		var tap_len := int(0.044 * float(MIX_RATE))
		var ph := 0.0
		var prev := 0.0
		var base_f := tap_freqs[t_idx]
		var gain := tap_gains[t_idx]
		for j in range(tap_len):
			var idx := start_i + j
			if idx >= count:
				break
			var u := float(j) / float(tap_len)
			var env := minf(u * 45.0, 1.0) * pow(1.0 - u, 3.6)
			var f := lerpf(base_f * 1.16, base_f * 0.76, u)
			ph += TAU * f / float(MIX_RATE)
			var w := randf() * 2.0 - 1.0
			var clack := (w - prev) * 0.55
			prev = w
			var tone := sin(ph) * 0.56 + sin(ph * 2.48) * 0.26 + clack * 0.24
			samples[idx] = clampf(samples[idx] + tone * env * amp * gain, -1.0, 1.0)
	return _make_wav(samples)


func _gen_rubber_land(duration: float, freq: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var lp := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := minf(u * 30.0, 1.0) * pow(1.0 - u, 2.8)
		var f := lerpf(freq, freq * 0.48, pow(u, 0.7))
		phase += TAU * f / float(MIX_RATE)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.18)
		var ice_tick := (randf() * 2.0 - 1.0) * pow(1.0 - u, 10.0) * 0.25
		samples[i] = (sin(phase) * 0.72 + lp * 0.28 + ice_tick) * env * amp
	return _make_wav(samples)


func _gen_lob_flick(duration: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var lp := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := minf(u * 28.0, 1.0) * pow(1.0 - u, 2.0)
		var f := lerpf(f0, f1, pow(u, 0.65))
		phase += TAU * f / float(MIX_RATE)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.35)
		var flick := sin(phase) * 0.55 + lp * 0.30 * sin(u * PI)
		samples[i] = flick * env * amp
	return _make_wav(samples)


func _gen_wrist_crack(duration: float, f_start: float, f_end: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var hp_prev := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := minf(u * 35.0, 1.0) * pow(1.0 - u, 2.6)
		var f := lerpf(f_start, f_end, pow(u, 0.55))
		phase += TAU * f / float(MIX_RATE)
		var white := randf() * 2.0 - 1.0
		var snap := (white - hp_prev * 0.75) * pow(1.0 - u, 4.5) * 0.65
		hp_prev = white
		var flex := sin(phase) * 0.62 + sin(phase * 1.92) * 0.18
		samples[i] = (flex + snap) * env * amp
	return _make_wav(samples)


func _gen_slapshot(duration: float, f_start: float, f_end: float, amp: float, perfect_ping: bool) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var low_phase := 0.0
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var u := float(i) / float(count)
		# Crisp stick-hits-ice pre-slap in first 15ms, then booming puck launch crack
		var env := minf(u * 45.0, 1.0) * pow(1.0 - u, 2.1)
		var f := lerpf(f_start, f_end, pow(u, 0.5))
		phase += TAU * f / float(MIX_RATE)
		low_phase += TAU * lerpf(115.0, 48.0, u) / float(MIX_RATE)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.42)
		var crack := lp * pow(1.0 - u, 4.0) * 0.68
		var body := sin(phase) * 0.48 + sin(low_phase) * 0.42
		var ping := 0.0
		if perfect_ping and t > 0.015:
			var pt := t - 0.015
			ping = (sin(TAU * 987.77 * pt) * 0.22 + sin(TAU * 1479.98 * pt) * 0.12) * exp(-pt * 18.0)
		samples[i] = clampf((body + crack) * env * amp + ping * amp, -0.95, 0.95)
	return _make_wav(samples)


func _gen_one_timer() -> AudioStreamWAV:
	var duration := 0.20
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var u := float(i) / float(count)
		phase += TAU * lerpf(360.0, 95.0, pow(u, 0.5)) / float(MIX_RATE)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.45)
		var crack := (sin(phase) * 0.45 + lp * 0.55) * pow(1.0 - u, 3.0) * 0.52
		var chime_env := minf(u * 24.0, 1.0) * exp(-t * 12.0)
		var chime := (sin(TAU * 659.25 * t) + sin(TAU * 987.77 * t) * 0.75 + sin(TAU * 1318.5 * t) * 0.55) * 0.16 * chime_env
		samples[i] = clampf(crack + chime, -0.92, 0.92)
	return _make_wav(samples)


func _gen_air_swish(duration: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var bp1 := 0.0
	var bp2 := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := sin(u * PI)
		var white := randf() * 2.0 - 1.0
		var cutoff := clampf(lerpf(f0, f1, u) / (float(MIX_RATE) * 0.5), 0.04, 0.75)
		bp1 = lerpf(bp1, white, cutoff)
		bp2 = lerpf(bp2, bp1, cutoff * 0.5)
		var band := bp1 - bp2
		samples[i] = band * 1.9 * env * amp
	return _make_wav(samples)


func _gen_pad_thump(duration: float, freq: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var lp := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := minf(u * 24.0, 1.0) * pow(1.0 - u, 2.5)
		phase += TAU * lerpf(freq, freq * 0.45, u) / float(MIX_RATE)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.12)
		samples[i] = (sin(phase) * 0.75 + lp * 0.45) * env * amp
	return _make_wav(samples)


func _gen_board_impact(duration: float, freq: float, amp: float, heavy: bool) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var p1 := 0.0
	var p2 := 0.0
	var lp := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := minf(u * 35.0, 1.0) * pow(1.0 - u, 2.0 if heavy else 2.5)
		p1 += TAU * lerpf(freq, freq * 0.48, u) / float(MIX_RATE)
		p2 += TAU * lerpf(freq * 2.35, freq * 1.7, u) / float(MIX_RATE)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.30 if heavy else 0.22)
		var rattle := sin(u * TAU * (11.0 if heavy else 7.0)) * 0.35 + 0.65
		var s := sin(p1) * 0.68 + sin(p2) * 0.20 + lp * (0.45 if heavy else 0.30) * rattle
		samples[i] = clampf(s * env * amp, -0.95, 0.95)
	return _make_wav(samples)


func _gen_glass_shatter(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	# Deterministic crystalline shard pings cascading over 0.48s
	var shard_times := [0.0, 0.014, 0.032, 0.055, 0.082, 0.115, 0.155, 0.205, 0.260, 0.320, 0.385]
	var shard_freqs := [3420.0, 4810.0, 2910.0, 5620.0, 3890.0, 6140.0, 3180.0, 4520.0, 5280.0, 3670.0, 4940.0]
	var prev := 0.0
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var u := float(i) / float(count)
		var white := randf() * 2.0 - 1.0
		var hp := white - prev * 0.82
		prev = white
		# Initial sharp plexi burst + sparkling scatter hiss
		var crash := hp * (exp(-t * 28.0) * 0.72 + exp(-t * 6.5) * 0.26)
		var low_pop := sin(TAU * lerpf(210.0, 82.0, minf(t * 9.0, 1.0)) * t) * exp(-t * 26.0) * 0.32
		var tinkles := 0.0
		for k in range(shard_times.size()):
			var dt := t - float(shard_times[k])
			if dt >= 0.0 and dt < 0.14:
				var f := float(shard_freqs[k])
				tinkles += (sin(TAU * f * dt) * 0.65 + sin(TAU * f * 1.47 * dt) * 0.35) * exp(-dt * 28.0) * 0.16
		var env := minf(u * 60.0, 1.0) * (1.0 - pow(u, 3.0))
		samples[i] = clampf((crash + low_pop + tinkles) * env * amp, -0.95, 0.95)
	return _make_wav(samples)


func _gen_pipe_ring(freq: float, duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var u := float(i) / float(count)
		var atk := minf(u * 60.0, 1.0)
		var s := (
			sin(TAU * freq * t) * 0.55 * exp(-t * 9.5)
			+ sin(TAU * freq * 2.27 * t) * 0.28 * exp(-t * 14.0)
			+ sin(TAU * freq * 3.38 * t) * 0.14 * exp(-t * 22.0)
		)
		samples[i] = s * atk * amp
	return _make_wav(samples)


func _gen_target_clack(duration: float, freq: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var prev := 0.0
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var u := float(i) / float(count)
		var white := randf() * 2.0 - 1.0
		var clack := (white - prev * 0.7) * exp(-t * 42.0) * 0.55
		prev = white
		var plate := (sin(TAU * freq * t) * 0.55 + sin(TAU * freq * 1.52 * t) * 0.35) * exp(-t * 15.0)
		var env := minf(u * 50.0, 1.0)
		samples[i] = (clack + plate) * env * amp
	return _make_wav(samples)


func _gen_ice_stride(duration: float, center_hz: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp1 := 0.0
	var lp2 := 0.0
	var prev := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		# Quick blade bite followed by crisp carved push
		var env := sin(pow(u, 0.75) * PI)
		var white := randf() * 2.0 - 1.0
		var hp := white - prev * 0.6
		prev = white
		var f := lerpf(center_hz * 1.15, center_hz * 0.75, u)
		var c := clampf(f / (float(MIX_RATE) * 0.5), 0.06, 0.72)
		lp1 = lerpf(lp1, hp, c)
		lp2 = lerpf(lp2, lp1, c * 0.45)
		var grain := 0.75 + 0.25 * sin(u * TAU * 18.0)
		samples[i] = (lp1 - lp2) * 2.1 * grain * env * amp
	return _make_wav(samples)


func _gen_ice_scrape(duration: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp1 := 0.0
	var lp2 := 0.0
	var prev := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := minf(u * 14.0, 1.0) * pow(1.0 - u, 1.35)
		var white := randf() * 2.0 - 1.0
		var hp := white - prev * 0.72
		prev = white
		var c := clampf(lerpf(f0, f1, u) / (float(MIX_RATE) * 0.5), 0.06, 0.75)
		lp1 = lerpf(lp1, hp, c)
		lp2 = lerpf(lp2, lp1, c * 0.4)
		var grit := 0.8 + 0.2 * sin(u * TAU * 27.0)
		samples[i] = (lp1 - lp2) * 1.85 * grit * env * amp
	return _make_wav(samples)


func _gen_turbo_shimmer(duration: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var lp := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := sin(u * PI)
		phase += TAU * lerpf(f0, f1, pow(u, 0.8)) / float(MIX_RATE)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.25)
		samples[i] = (sin(phase) * 0.45 + sin(phase * 1.5) * 0.20 + lp * 0.35) * env * amp
	return _make_wav(samples)


func _gen_body_check(duration: float, freq: float, amp: float, heavy: bool) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var p_low := 0.0
	var p_pop := 0.0
	var lp := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := minf(u * 28.0, 1.0) * pow(1.0 - u, 1.9 if heavy else 2.2)
		p_low += TAU * lerpf(freq, freq * 0.42, pow(u, 0.65)) / float(MIX_RATE)
		p_pop += TAU * lerpf(freq * 1.4, freq * 2.25, pow(u, 0.5)) / float(MIX_RATE)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.24 if heavy else 0.16)
		var bump := sin(p_low) * 0.65 + sin(p_pop) * (0.18 if heavy else 0.28) * pow(1.0 - u, 1.5)
		var impact_noise := lp * (0.45 if heavy else 0.26) * pow(1.0 - u, 2.2)
		samples[i] = clampf((bump + impact_noise) * env * amp, -0.95, 0.95)
	return _make_wav(samples)


func _gen_double_tap(duration: float, freq: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var half := count / 2
	for i in range(count):
		var local_i := i if i < half else (i - half)
		var u := float(local_i) / float(half)
		var env := minf(u * 35.0, 1.0) * pow(1.0 - u, 4.0)
		var t := float(local_i) / float(MIX_RATE)
		var f := freq if i < half else freq * 1.12
		var tap := (sin(TAU * f * t) * 0.7 + (randf() * 2.0 - 1.0) * 0.25 * pow(1.0 - u, 3.0))
		samples[i] = tap * env * amp
	return _make_wav(samples)


func _gen_marimba_pip(freq: float, duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var u := float(i) / float(count)
		var env := minf(u * 35.0, 1.0) * exp(-t * 16.0)
		var s := sin(TAU * freq * t) * 0.8 + sin(TAU * freq * 4.0 * t) * 0.18 * exp(-t * 36.0)
		samples[i] = s * env * amp
	return _make_wav(samples)


func _gen_two_note_chime(f1: float, f2: float, duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var split := int(count * 0.36)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var s := 0.0
		var e1 := minf(float(i) / 140.0, 1.0) * exp(-t * 12.0)
		s += (sin(TAU * f1 * t) * 0.75 + sin(TAU * f1 * 2.0 * t) * 0.2) * e1
		if i >= split:
			var t2 := float(i - split) / float(MIX_RATE)
			var e2 := minf(float(i - split) / 140.0, 1.0) * exp(-t2 * 10.0)
			s += (sin(TAU * f2 * t2) * 0.78 + sin(TAU * f2 * 2.0 * t2) * 0.2) * e2
		samples[i] = clampf(s * amp * 0.65, -0.95, 0.95)
	return _make_wav(samples)


func _gen_soft_pop(duration: float, f_low: float, f_high: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var u := float(i) / float(count)
		var env := minf(u * 25.0, 1.0) * pow(1.0 - u, 2.2)
		phase += TAU * lerpf(f_low, f_high, pow(u, 0.55)) / float(MIX_RATE)
		samples[i] = sin(phase) * env * amp
	return _make_wav(samples)


func _gen_whistle(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var u := float(i) / float(count)
		var env := minf(u * 22.0, 1.0) * minf((1.0 - u) * 14.0, 1.0)
		var trill := 0.76 + 0.24 * sin(TAU * 34.0 * t)
		var freq := 2580.0 + sin(TAU * 34.0 * t) * 75.0
		phase += TAU * freq / float(MIX_RATE)
		var s := sin(phase) * 0.82 + sin(phase * 2.0) * 0.10 + (randf() * 2.0 - 1.0) * 0.04
		samples[i] = s * env * trill * amp
	return _make_wav(samples)


func _gen_period_buzzer(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	# Authentic low hockey arena end-of-period buzzer (warm rich detuned brass/reed)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var u := float(i) / float(count)
		var env := minf(u * 30.0, 1.0) * minf((1.0 - u) * 10.0, 1.0)
		var s := (
			sin(TAU * 138.0 * t) * 0.44
			+ sin(TAU * 141.5 * t) * 0.36
			+ sin(TAU * 276.0 * t) * 0.24
			+ sin(TAU * 414.0 * t) * 0.14
			+ sin(TAU * 552.0 * t) * 0.08
		)
		# Gentle soft saturation for warm arena horn bite without harshness
		samples[i] = tanh(s * 1.45) * env * amp
	return _make_wav(samples)


func _gen_goal_fanfare() -> AudioStreamWAV:
	var duration := 0.96
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var notes := [
		[0.0, 0.40, 220.0],
		[0.0, 0.40, 277.18],
		[0.0, 0.40, 329.63],
		[0.38, 0.56, 523.25],
		[0.50, 0.68, 659.25],
		[0.62, 0.95, 783.99],
		[0.62, 0.95, 1046.5],
	]
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var s := 0.0
		for n in notes:
			var t0 := float(n[0])
			var t1 := float(n[1])
			if t >= t0 and t <= t1:
				var local_u := (t - t0) / maxf(t1 - t0, 0.01)
				var env := minf(local_u * 14.0, 1.0) * pow(1.0 - local_u, 0.85)
				var f := float(n[2])
				var wave := sin(TAU * f * t) * 0.68 + sin(TAU * f * 2.0 * t) * 0.22 + sin(TAU * f * 3.0 * t) * 0.08
				s += wave * env * 0.18
		samples[i] = clampf(s, -0.90, 0.90)
	return _make_wav(samples)


func _gen_ice_glide_loop(duration: float, heavy_opponent: bool) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var xfade := int(0.12 * MIX_RATE)
	var total := count + xfade
	var raw := PackedFloat32Array()
	raw.resize(total)

	var lp1 := 0.0
	var lp2 := 0.0
	var sub_lp := 0.0
	var prev := 0.0
	for i in range(total):
		var t := float(i) / float(MIX_RATE)
		var white := randf() * 2.0 - 1.0
		var hp := white - prev * 0.65
		prev = white

		# Smooth steel-on-ice hiss for normal glide; deeper textured edge-carve + low rumble for approaching opponents
		var c1 := 0.34 if heavy_opponent else 0.42
		var c2 := 0.10 if heavy_opponent else 0.18
		lp1 = lerpf(lp1, hp, c1)
		lp2 = lerpf(lp2, lp1, c2)
		var carve := (lp1 - lp2) * 1.45

		if heavy_opponent:
			sub_lp = lerpf(sub_lp, white, 0.045)
			# Subtle rhythmic double-edge shimmer so approaching opponent skates read immediately in peripheral/rear audio
			var cadence := 0.72 + 0.28 * sin(TAU * 3.2 * t)
			raw[i] = clampf((carve * 0.72 + sub_lp * 1.25) * cadence * 0.34, -0.85, 0.85)
		else:
			raw[i] = clampf(carve * 0.24, -0.75, 0.75)

	# Seamless loop crossfade between tail and head
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		if i < xfade:
			var w := float(i) / float(xfade)
			samples[i] = raw[i] * w + raw[count + i] * (1.0 - w)
		else:
			samples[i] = raw[i]
	return _make_wav(samples, true)


func _gen_crowd_swell(duration: float, amp: float, gasp_mode: bool) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0
	for i in range(count):
		var u := float(i) / float(maxi(1, count - 1))
		var t := float(i) / float(MIX_RATE)
		var env := pow(minf(u * (8.0 if gasp_mode else 4.5), 1.0), 1.1) * pow(1.0 - u, 1.35 if gasp_mode else 0.85)
		var white := randf() * 2.0 - 1.0
		lp1 = lerpf(lp1, white, 0.24 if gasp_mode else 0.32)
		lp2 = lerpf(lp2, lp1, 0.09 if gasp_mode else 0.14)
		lp3 = lerpf(lp3, white, 0.05)
		var roar := (lp1 - lp2) * 1.45 + lp3 * 0.65
		# Warm vocal formant resonance (ooh = ~420Hz falling; cheer = ~640Hz + 1080Hz!)
		var f1 := lerpf(520.0, 320.0, u) if gasp_mode else (620.0 + sin(t * 7.0) * 35.0)
		var f2 := lerpf(860.0, 540.0, u) if gasp_mode else (1060.0 + cos(t * 5.2) * 55.0)
		var voices := (sin(TAU * f1 * t + lp3 * 3.2) * 0.22 + sin(TAU * f2 * t + lp2 * 2.8) * 0.14)
		samples[i] = clampf((roar * 0.78 + voices * 0.45) * env * amp, -0.85, 0.85)
	return _make_wav(samples)


func _gen_crowd_boo(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp := 0.0
	for i in range(count):
		var u := float(i) / float(maxi(1, count - 1))
		var t := float(i) / float(MIX_RATE)
		var env := minf(u * 5.5, 1.0) * pow(1.0 - u, 0.95)
		var white := randf() * 2.0 - 1.0
		lp = lerpf(lp, white, 0.12)
		# Chorus of low falling "boooo!" drones (145Hz, 178Hz, 215Hz) mixed with crowd murmur
		var drop := lerpf(1.0, 0.86, u)
		var boo := sin(TAU * 148.0 * drop * t) * 0.36 + sin(TAU * 182.0 * drop * t + 0.7) * 0.30 + sin(TAU * 224.0 * drop * t + 1.4) * 0.22
		samples[i] = clampf((boo * 0.65 + lp * 0.55) * env * amp, -0.85, 0.85)
	return _make_wav(samples)


func _gen_organ_charge(amp: float) -> AudioStreamWAV:
	# Classic bubbly hockey arena organ "CHARGE!" riff (G4 - C5 - E5 - G5 - E5 - G5!)
	var duration := 1.48
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var notes := [
		[0.00, 0.15, 392.00], # G4
		[0.16, 0.31, 523.25], # C5
		[0.32, 0.47, 659.25], # E5
		[0.48, 0.74, 783.99], # G5
		[0.77, 0.91, 659.25], # E5
		[0.94, 1.44, 783.99], # G5 (held!)
	]
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var s := 0.0
		for n in notes:
			var t0 := float(n[0])
			var t1 := float(n[1])
			if t >= t0 and t <= t1:
				var u := (t - t0) / maxf(t1 - t0, 0.01)
				var env := minf(u * 22.0, 1.0) * pow(1.0 - u, 0.45)
				var f := float(n[2])
				var vib := 1.0 + sin(TAU * 5.8 * t) * 0.004
				# Hammond-style arena organ drawbar harmonics (8' + 4' + 2-2/3' + 2')
				var w := sin(TAU * f * vib * t) * 0.56 + sin(TAU * f * 2.0 * vib * t) * 0.28 + sin(TAU * f * 3.0 * vib * t) * 0.12 + sin(TAU * f * 4.0 * vib * t) * 0.06
				s += w * env * amp
		samples[i] = clampf(s, -0.85, 0.85)
	return _make_wav(samples)


func _gen_arena_rink_hum_loop(duration: float) -> AudioStreamWAV:
	# Subtle cold ice-arena refrigeration hum + airy overhead ventilation room tone (seamless loop)
	var count := int(duration * MIX_RATE)
	var xfade := int(0.35 * MIX_RATE)
	var total := count + xfade
	var raw := PackedFloat32Array()
	raw.resize(total)
	var lp_air := 0.0
	var lp_air2 := 0.0
	var lp_sub := 0.0
	for i in range(total):
		var t := float(i) / float(MIX_RATE)
		var white := randf() * 2.0 - 1.0
		# Soft pink-ish band-passed overhead air flow (no harsh hiss!)
		lp_air = lerpf(lp_air, white, 0.085)
		lp_air2 = lerpf(lp_air2, lp_air, 0.025)
		var air := (lp_air - lp_air2) * 1.15
		lp_sub = lerpf(lp_sub, white, 0.014)
		# Gentle refrigeration compressor hum (60Hz + 120Hz + slow breath modulation)
		var breath := 0.84 + 0.16 * sin(TAU * t / duration)
		var hum := (sin(TAU * 60.0 * t) * 0.14 + sin(TAU * 120.0 * t + 0.6) * 0.06 + sin(TAU * 180.0 * t) * 0.025) * breath
		raw[i] = clampf((air * 0.42 + lp_sub * 0.45 + hum) * 0.34, -0.65, 0.65)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		if i < xfade:
			var w := float(i) / float(xfade)
			samples[i] = raw[i] * w + raw[count + i] * (1.0 - w)
		else:
			samples[i] = raw[i]
	return _make_wav(samples, true)


func _gen_arena_crowd_bed_loop(duration: float) -> AudioStreamWAV:
	# Cozy small-arena spectator murmur bed with natural vocal swells & breathing modulation (seamless loop)
	var count := int(duration * MIX_RATE)
	var xfade := int(0.45 * MIX_RATE)
	var total := count + xfade
	var raw := PackedFloat32Array()
	raw.resize(total)
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0
	var lp4 := 0.0
	for i in range(total):
		var t := float(i) / float(MIX_RATE)
		var white := randf() * 2.0 - 1.0
		# Warm mid-frequency vocal-band murmur (250Hz..1200Hz) + soft low arena floor rumble
		lp1 = lerpf(lp1, white, 0.16)
		lp2 = lerpf(lp2, lp1, 0.055)
		lp3 = lerpf(lp3, white, 0.09)
		lp4 = lerpf(lp4, lp3, 0.028)
		var chatter_hi := (lp1 - lp2) * 1.45
		var chatter_lo := (lp3 - lp4) * 1.35
		# Slow organic crowd swells synced to loop period so loop seam is completely invisible
		var swell_a := 0.78 + 0.22 * sin(TAU * t / duration)
		var swell_b := 0.80 + 0.20 * cos(TAU * 2.0 * t / duration + 1.1)
		var voices := (
			sin(TAU * (310.0 + sin(t * 2.3) * 18.0) * t + lp3 * 4.2) * 0.08
			+ sin(TAU * (485.0 + cos(t * 3.1) * 24.0) * t + lp1 * 3.8) * 0.06
		)
		raw[i] = clampf((chatter_hi * swell_a * 0.62 + chatter_lo * swell_b * 0.58 + voices) * 0.38, -0.70, 0.70)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		if i < xfade:
			var w := float(i) / float(xfade)
			samples[i] = raw[i] * w + raw[count + i] * (1.0 - w)
		else:
			samples[i] = raw[i]
	return _make_wav(samples, true)


func _gen_crowd_clap_burst(duration: float, claps: int, amp: float) -> AudioStreamWAV:
	# Rhythmic small-crowd clapping burst ("clap-clap-clap!") from the arena stands
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var spacing := (duration - 0.22) / float(maxi(1, claps))
	for c_idx in range(claps):
		var base_t := 0.04 + float(c_idx) * spacing
		# Each rhythmic clap is a cluster of 5 slightly staggered spectator hands!
		for h in range(5):
			var start_i := int((base_t + randf_range(-0.018, 0.022)) * float(MIX_RATE))
			var clen := int(0.052 * float(MIX_RATE))
			var lp1 := 0.0
			var lp2 := 0.0
			var hand_gain := randf_range(0.55, 1.0) * (1.0 - float(c_idx) * 0.06)
			for j in range(clen):
				var idx := start_i + j
				if idx < 0 or idx >= count:
					continue
				var u := float(j) / float(clen)
				var env := minf(u * 35.0, 1.0) * pow(1.0 - u, 3.2)
				var w := randf() * 2.0 - 1.0
				lp1 = lerpf(lp1, w, 0.42)
				lp2 = lerpf(lp2, lp1, 0.14)
				samples[idx] = clampf(samples[idx] + (lp1 - lp2) * 1.8 * env * hand_gain * amp * 0.42, -0.90, 0.90)
	return _make_wav(samples)


func _gen_bench_stick_taps(duration: float, taps: int, amp: float) -> AudioStreamWAV:
	# Classic hockey bench tapping sticks rapidly against the wooden dasher boards!
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var spacing := (duration - 0.12) / float(maxi(1, taps))
	for t_idx in range(taps):
		var start_i := int((0.02 + float(t_idx) * spacing + randf_range(-0.012, 0.012)) * float(MIX_RATE))
		var tlen := int(0.068 * float(MIX_RATE))
		var ph := 0.0
		var lp := 0.0
		var freq := randf_range(290.0, 380.0)
		for j in range(tlen):
			var idx := start_i + j
			if idx < 0 or idx >= count:
				continue
			var u := float(j) / float(tlen)
			var env := minf(u * 40.0, 1.0) * pow(1.0 - u, 3.0)
			ph += TAU * lerpf(freq * 1.2, freq * 0.72, u) / float(MIX_RATE)
			lp = lerpf(lp, randf() * 2.0 - 1.0, 0.30)
			var knock := sin(ph) * 0.58 + sin(ph * 2.15) * 0.24 + lp * 0.28
			samples[idx] = clampf(samples[idx] + knock * env * amp, -0.90, 0.90)
	return _make_wav(samples)


func _gen_fan_whoop(duration: float, f_start: float, f_peak: float, amp: float) -> AudioStreamWAV:
	# Distant bubbly spectator "woo!" cheer from the arena stands
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var lp := 0.0
	for i in range(count):
		var u := float(i) / float(maxi(1, count - 1))
		var env := sin(pow(u, 0.75) * PI)
		var arc := sin(u * PI)
		var f := lerpf(f_start, f_peak, arc)
		phase += TAU * f / float(MIX_RATE)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.14)
		var voice := sin(phase) * 0.62 + sin(phase * 2.0) * 0.20 + lp * 0.26
		samples[i] = clampf(voice * env * amp, -0.85, 0.85)
	return _make_wav(samples)


func _gen_ice_creak(duration: float, freq: float, amp: float) -> AudioStreamWAV:
	# Subtle cold arena settle / distant board creak & faint stick tap on empty ice
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var ph := 0.0
	var lp := 0.0
	for i in range(count):
		var u := float(i) / float(maxi(1, count - 1))
		var env := minf(u * 18.0, 1.0) * pow(1.0 - u, 2.2)
		ph += TAU * lerpf(freq * 1.15, freq * 0.62, pow(u, 0.7)) / float(MIX_RATE)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.16)
		var creak := sin(ph) * 0.55 + sin(ph * 2.6) * 0.18 + lp * 0.32
		samples[i] = clampf(creak * env * amp, -0.80, 0.80)
	return _make_wav(samples)


func _gen_distant_organ_vamp(duration: float, amp: float, alt_key: bool) -> AudioStreamWAV:
	# Short 3-note warm arena Hammond organ riff for stoppages & faceoff build-up
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var notes := [
		[0.00, 0.24, 349.23 if alt_key else 392.00], # F4 / G4
		[0.26, 0.52, 440.00 if alt_key else 493.88], # A4 / B4
		[0.55, 1.20, 523.25 if alt_key else 587.33], # C5 / D5
	]
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var s := 0.0
		for n in notes:
			var t0 := float(n[0])
			var t1 := float(n[1])
			if t >= t0 and t <= t1:
				var u := (t - t0) / maxf(t1 - t0, 0.01)
				var env := minf(u * 18.0, 1.0) * pow(1.0 - u, 0.55)
				var f := float(n[2])
				var vib := 1.0 + sin(TAU * 5.2 * t) * 0.0035
				var w := sin(TAU * f * vib * t) * 0.62 + sin(TAU * f * 2.0 * vib * t) * 0.24 + sin(TAU * f * 3.0 * vib * t) * 0.09
				s += w * env * amp
		samples[i] = clampf(s, -0.80, 0.80)
	return _make_wav(samples)
