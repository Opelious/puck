extends Node

# Default live Cloud Run WebSocket relay URL (works out of the box with room codes!)
const DEFAULT_RELAY_URL := "wss://puck-hockey-relay.cloud.run/ws"
const TEAM_BLUE := 0
const TEAM_CORAL := 1
const TEAM_SPECTATOR := 2

const RINK_HALF_WIDTH := 12.0
const RINK_HALF_LENGTH := 22.0
const RINK_CORNER_RADIUS := 6.0
const GOAL_LINE_Z := 18.4
const GOAL_HALF_WIDTH := 1.85
const GOAL_HEIGHT := 1.45
const GOAL_DEPTH := 1.55

const TEAM_COLORS := [
	Color(0.18, 0.72, 1.0),  # Team Blue Berries
	Color(1.0, 0.42, 0.56),  # Team Peach Pops
	Color(0.76, 0.84, 0.94), # Spectators
]

const TEAM_ACCENT_COLORS := [
	Color(0.54, 0.95, 1.0),
	Color(1.0, 0.85, 0.45),
	Color(1.0, 1.0, 1.0),
]

const TEAM_NAMES := [
	"BLUE BERRIES",
	"PEACH POPS",
	"SPECTATORS",
]

const AVATAR_ACCESSORY_PALETTE := [
	Color(1.0, 0.88, 0.28),
	Color(0.32, 0.92, 0.68),
	Color(0.78, 0.56, 1.0),
	Color(1.0, 0.62, 0.26),
	Color(0.36, 0.94, 0.98),
	Color(1.0, 0.56, 0.88),
]

# User preferences
var player_name: String = "Skater"
var relay_url: String = DEFAULT_RELAY_URL
var mouse_sensitivity: float = 0.0024
var fov: float = 82.0
var master_volume: float = 0.85
var third_person_camera: bool = false

# Match rules (synced by host in multiplayer)
var match_settings: Dictionary = {
	"score_limit": 5,
	"match_minutes": 4,
	"bots_per_team": 1,
	"goalie_bots": true,
	"bot_difficulty": 1, # 0 = Chill, 1 = Pro, 2 = Sweaty
	"mode": "quick",     # "quick", "online", "free_skate"
}


func _ready() -> void:
	randomize()
	var suffixes := ["Pop", "Zip", "Ice", "Deke", "Bonk", "Swoosh", "Flip", "Fizz"]
	player_name = "Bean" + suffixes[randi() % suffixes.size()] + str(randi_range(10, 99))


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


func make_bubbly_material(color: Color, rim_strength: float = 0.45, roughness: float = 0.24, emission: float = 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/bubbly_toon.gdshader")
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("rim_strength", rim_strength)
	mat.set_shader_parameter("roughness_val", roughness)
	mat.set_shader_parameter("emission_boost", emission)
	return mat
