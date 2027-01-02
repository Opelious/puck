extends Node3D
class_name ArenaBuilder

signal goal_entered(scoring_team: int)
signal glass_shattered(pane_id: int, impact_pos: Vector3)

const BOARD_HEIGHT := 1.18
const GLASS_HEIGHT := 2.40
const BLUE_BENCH_Z_MIN := -11.5
const BLUE_BENCH_Z_MAX := -1.0
const CORAL_BENCH_Z_MIN := 1.0
const CORAL_BENCH_Z_MAX := 11.5
const BLUE_DOOR_Z := -4.2
const CORAL_DOOR_Z := 4.2
const REF_DOOR_Z := 0.0
const DOOR_HALF_WIDTH := 0.85
const ICE_WEAR_W := 320
const ICE_WEAR_H := 600

var jumbotron_score_label: Label3D
var jumbotron_clock_label: Label3D
var goal_lights: Array[MeshInstance3D] = []
var spectator_nodes: Array[Node3D] = []
var _spectator_base_y: PackedFloat32Array = PackedFloat32Array()
var _shared_spectator_mesh: CapsuleMesh = null
var _scoreboard_boards: Array[Dictionary] = []
var _last_blue_score: int = -1
var _last_coral_score: int = -1
var _last_clock_text: String = ""
var glass_panes: Dictionary = {} # pane_id -> Dictionary
var _bench_doors: Dictionary = {} # team_id -> {"pivot": Node3D, "col": CollisionShape3D, "open_sign": float, "open": float}
var _perimeter_segments: Array[Dictionary] = []
var _goal_flash_timer: float = 0.0
var _flashing_goal_idx: int = -1
var _confetti_burst: GPUParticles3D
var _celebration_timer: float = 0.0

var _ice_shader_mat: ShaderMaterial = null
var _wear_bytes: PackedByteArray = PackedByteArray()
var _wear_image: Image = null
var _wear_texture: ImageTexture = null
var _wear_dirty: bool = false
var _wear_upload_accum: float = 0.0
var _wear_blend_accum: float = 0.0
var _wear_blend_row: int = 0


func _ready() -> void:
	add_to_group("arena")
	_build_arena_lighting()
	_build_ice_floor()
	_build_arena_shell()
	_build_rounded_boards()
	_build_player_benches()
	_build_goal(0, -GameConfig.GOAL_LINE_Z, 1.0) # Blue defends -Z, Coral scores here!
	_build_goal(1, GameConfig.GOAL_LINE_Z, -1.0) # Coral defends +Z, Blue scores here!
	_build_stands_and_spectators()
	_build_wooden_scoreboards()
	_build_confetti_emitter()


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001

	# Animate wooden scoreboard flip-cards smoothly when a score changes!
	for sb in _scoreboard_boards:
		var b_flip: float = float(sb["blue_flip"])
		if b_flip > 0.0:
			b_flip = maxf(0.0, b_flip - delta * 2.8)
			sb["blue_flip"] = b_flip
			var bf: Node3D = sb["blue_flipper"]
			if bf != null and is_instance_valid(bf):
				bf.rotation.x = -(1.0 - b_flip) * PI
				bf.visible = b_flip > 0.02
		var c_flip: float = float(sb["coral_flip"])
		if c_flip > 0.0:
			c_flip = maxf(0.0, c_flip - delta * 2.8)
			sb["coral_flip"] = c_flip
			var cf: Node3D = sb["coral_flipper"]
			if cf != null and is_instance_valid(cf):
				cf.rotation.x = -(1.0 - c_flip) * PI
				cf.visible = c_flip > 0.02

	# Bobbing bubbly bean spectators (extra excited during goal celebrations!)
	var excited := _celebration_timer > 0.0
	if _celebration_timer > 0.0:
		_celebration_timer = maxf(0.0, _celebration_timer - delta)
	var spec_freq := 10.5 if excited else 2.6
	var spec_amp := 0.42 if excited else 0.09
	var spec_t := t * spec_freq
	for i in range(spectator_nodes.size()):
		spectator_nodes[i].position.y = _spectator_base_y[i] + absf(sin(spec_t + float(i) * 0.85)) * spec_amp

	# Goal beacon strobe
	if _goal_flash_timer > 0.0:
		_goal_flash_timer = maxf(0.0, _goal_flash_timer - delta)
		if _flashing_goal_idx >= 0 and _flashing_goal_idx < goal_lights.size():
			var mat := goal_lights[_flashing_goal_idx].material_override as ShaderMaterial
			if mat != null:
				var pulse := 1.6 if int(t * 14.0) % 2 == 0 else 0.2
				mat.set_shader_parameter("emission_boost", pulse)
	elif _flashing_goal_idx >= 0 and _flashing_goal_idx < goal_lights.size():
		var mat := goal_lights[_flashing_goal_idx].material_override as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("emission_boost", 0.0)
		_flashing_goal_idx = -1

	_step_ice_wear_blend(delta)


func update_jumbotron(blue_score: int, coral_score: int, clock_text: String) -> void:
	if blue_score == _last_blue_score and coral_score == _last_coral_score and clock_text == _last_clock_text:
		return
	var blue_changed := (_last_blue_score >= 0 and blue_score != _last_blue_score)
	var coral_changed := (_last_coral_score >= 0 and coral_score != _last_coral_score)
	var clock_changed := (clock_text != _last_clock_text)
	var prev_blue := _last_blue_score
	var prev_coral := _last_coral_score
	_last_blue_score = blue_score
	_last_coral_score = coral_score
	_last_clock_text = clock_text

	for sb in _scoreboard_boards:
		if blue_changed or prev_blue < 0:
			var b_lbl: Label3D = sb["blue_lbl"]
			if b_lbl != null:
				b_lbl.text = str(blue_score)
		if coral_changed or prev_coral < 0:
			var c_lbl: Label3D = sb["coral_lbl"]
			if c_lbl != null:
				c_lbl.text = str(coral_score)
		if clock_changed:
			var clk_lbl: Label3D = sb["clock_lbl"]
			if clk_lbl != null:
				clk_lbl.text = clock_text

		if blue_changed:
			var bf_lbl: Label3D = sb["blue_flip_lbl"]
			var bf_node: Node3D = sb["blue_flipper"]
			if bf_lbl != null:
				bf_lbl.text = str(prev_blue)
			if bf_node != null:
				bf_node.visible = true
				bf_node.rotation.x = 0.0
			sb["blue_flip"] = 1.0
		if coral_changed:
			var cf_lbl: Label3D = sb["coral_flip_lbl"]
			var cf_node: Node3D = sb["coral_flipper"]
			if cf_lbl != null:
				cf_lbl.text = str(prev_coral)
			if cf_node != null:
				cf_node.visible = true
				cf_node.rotation.x = 0.0
			sb["coral_flip"] = 1.0

	if (blue_changed or prev_blue < 0) and jumbotron_score_label != null:
		jumbotron_score_label.text = str(blue_score)
	if clock_changed and jumbotron_clock_label != null:
		jumbotron_clock_label.text = clock_text


func trigger_goal_celebration(scoring_team: int, goal_pos: Vector3) -> void:
	_goal_flash_timer = 3.2
	_celebration_timer = 3.4
	_flashing_goal_idx = 1 if scoring_team == GameConfig.TEAM_BLUE else 0
	if _confetti_burst != null:
		_confetti_burst.global_position = goal_pos + Vector3(0.0, 2.2, 0.0)
		_confetti_burst.restart()
		_confetti_burst.emitting = true


func trigger_crowd_react(duration: float = 1.6) -> void:
	_celebration_timer = maxf(_celebration_timer, duration)


func _init_ice_wear_canvas() -> void:
	_wear_bytes.resize(ICE_WEAR_W * ICE_WEAR_H * 2)
	_wear_bytes.fill(0)
	_wear_image = Image.create_from_data(ICE_WEAR_W, ICE_WEAR_H, false, Image.FORMAT_RG8, _wear_bytes)
	if DisplayServer.get_name() != "headless":
		_wear_texture = ImageTexture.create_from_image(_wear_image)
		if _ice_shader_mat != null:
			_ice_shader_mat.set_shader_parameter("wear_map", _wear_texture)
			_ice_shader_mat.set_shader_parameter("wear_enabled", 1.0)
	seed_pregame_ice_wear()


func seed_pregame_ice_wear() -> void:
	# Light, lived-in pre-game warmup wear (warmup loops, subtle crease shuffles, light faceoff scuffs)
	# Intentionally restrained so the rink starts clean and fresh skate tracks stand out clearly!
	if _wear_bytes.is_empty():
		return
	_wear_bytes.fill(0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4072027

	# 1. Gentle curved warmup skating loops in both zones
	for side_z: float in [-1.0, 1.0]:
		var cx := rng.randf_range(-1.8, 1.8)
		var cz := side_z * 11.5
		var rx := 8.8
		var rz := 6.6
		var prev := Vector3.ZERO
		for step in range(42):
			var ang := float(step) / 41.0 * TAU
			var p := Vector3(
				cx + cos(ang) * rx + sin(ang * 2.0) * 0.9,
				0.0,
				cz + sin(ang) * rz
			)
			if step > 0:
				stamp_skate_trail(prev, p, 7.5, false, 0.18, 0.34)
			prev = p

		# Secondary tighter warmup arc near the slot
		var prev2 := Vector3.ZERO
		for step2 in range(24):
			var ang2 := lerpf(-0.9, 2.5, float(step2) / 23.0)
			var p2 := Vector3(
				cos(ang2) * 5.2 - side_z * 1.4,
				0.0,
				side_z * 18.5 + sin(ang2) * 3.8
			)
			if step2 > 0:
				stamp_skate_trail(prev2, p2, 6.8, step2 > 18, 0.25, 0.30)
			prev2 = p2

	# 2. Subtle goalie crease warm-up shuffles & light snow inside both blue creases
	for side_z: float in [-1.0, 1.0]:
		var gz := side_z * (GameConfig.GOAL_LINE_Z - 1.35)
		for arc_idx in range(5):
			var a0 := lerpf(-1.6, 0.2, float(arc_idx) / 4.0)
			var a1 := a0 + rng.randf_range(0.8, 1.4)
			var z_off := rng.randf_range(-0.55, 0.55)
			stamp_skate_trail(
				Vector3(a0, 0.0, gz + z_off),
				Vector3(a1, 0.0, gz + z_off * 0.6),
				5.5,
				true,
				0.35,
				0.36
			)

	# 3. Light center-ice circle scuffs from pre-game stretch & stick-taps
	for k in range(4):
		var a := float(k) * 1.55 + 0.3
		var p_a := Vector3(cos(a) * 3.8, 0.0, sin(a) * 3.8)
		var p_b := Vector3(cos(a + 0.72) * 2.6, 0.0, sin(a + 0.72) * 2.6)
		stamp_skate_trail(p_a, p_b, 6.2, k % 2 == 0, 0.22, 0.28)

	_wear_dirty = true
	_upload_ice_wear_now()


func _add_wear_pixel(px: int, py: int, add_cut: int, add_snow: int) -> void:
	if px < 0 or px >= ICE_WEAR_W or py < 0 or py >= ICE_WEAR_H:
		return
	var idx := (py * ICE_WEAR_W + px) * 2
	var cur_r := _wear_bytes[idx]
	var cur_g := _wear_bytes[idx + 1]
	# Crossing over existing blade grooves shaves extra powdery snow!
	var overlap_snow := 5 if (cur_r > 72 and add_cut > 14) else 0
	_wear_bytes[idx] = mini(255, cur_r + add_cut)
	_wear_bytes[idx + 1] = mini(230, cur_g + add_snow + overlap_snow)


func stamp_skate_trail(
	from_pos: Vector3,
	to_pos: Vector3,
	speed: float,
	braking: bool = false,
	carving: float = 0.0,
	intensity_scale: float = 1.0
) -> void:
	if _wear_bytes.is_empty():
		return
	var p0 := Vector2(from_pos.x, from_pos.z)
	var p1 := Vector2(to_pos.x, to_pos.z)
	var delta_v := p1 - p0
	var dist := delta_v.length()
	if dist < 0.035 or dist > 3.6:
		return

	var dir := delta_v / dist
	var side := Vector2(-dir.y, dir.x)
	var spd_factor := clampf((speed - 1.1) / 11.5, 0.18, 1.0)
	var carve_factor := clampf(carving, 0.0, 1.0)
	var cut_core := int(round((24.0 + spd_factor * 26.0 + (26.0 if braking else 0.0) + carve_factor * 20.0) * intensity_scale))
	var cut_edge := int(round(float(cut_core) * 0.42))
	var snow_core := int(round((4.0 + spd_factor * 6.0 + (26.0 if braking else 0.0) + carve_factor * 14.0) * intensity_scale))
	var snow_halo := int(round(float(snow_core) * 0.52))

	var inv_w := 1.0 / (GameConfig.RINK_HALF_WIDTH * 2.0)
	var inv_h := 1.0 / (GameConfig.RINK_HALF_LENGTH * 2.0)
	var steps := clampi(int(ceil(dist / 0.11)), 1, 24)
	var blade_half_sep := 0.21 if not braking else 0.25

	for b_sign: float in [-1.0, 1.0]:
		var off: Vector2 = side * (blade_half_sep * b_sign)
		for s in range(steps + 1):
			var t := float(s) / float(steps)
			var wp := p0.lerp(p1, t) + off
			var u := wp.x * inv_w + 0.5
			var v := wp.y * inv_h + 0.5
			if u < 0.01 or u > 0.99 or v < 0.01 or v > 0.99:
				continue
			var px := int(u * float(ICE_WEAR_W - 1))
			var py := int(v * float(ICE_WEAR_H - 1))
			_add_wear_pixel(px, py, cut_core, snow_core)
			_add_wear_pixel(px + 1, py, cut_edge, snow_halo)
			_add_wear_pixel(px - 1, py, cut_edge, snow_halo)
			if braking or carve_factor > 0.45:
				# Hockey stop / hard edge carve kicks up a wider snowy fan across the ice
				_add_wear_pixel(px, py + 1, cut_edge, snow_core)
				_add_wear_pixel(px, py - 1, cut_edge, snow_core)
				_add_wear_pixel(px + 2, py, 0, snow_halo)
				_add_wear_pixel(px - 2, py, 0, snow_halo)

	_wear_dirty = true


func _step_ice_wear_blend(delta: float) -> void:
	if _wear_bytes.is_empty():
		return
	# Progressive rolling diffusion: older sharp blade cuts slowly soften & blend into frosty snow!
	_wear_blend_accum += delta
	if _wear_blend_accum >= 0.14:
		_wear_blend_accum = 0.0
		var rows_per_step := 20
		var y_start := _wear_blend_row
		var y_end := mini(ICE_WEAR_H, y_start + rows_per_step)
		var modified := false
		for y in range(y_start, y_end):
			var row_base := y * ICE_WEAR_W * 2
			for x in range(1, ICE_WEAR_W - 1):
				var idx := row_base + x * 2
				var r := _wear_bytes[idx]
				var g := _wear_bytes[idx + 1]
				if r > 14:
					var relax := 2 if r > 80 else 1
					_wear_bytes[idx] = r - relax
					# Softened blade cuts feed into the blended snow layer
					if g < 210:
						_wear_bytes[idx + 1] = mini(210, g + 1)
					modified = true
				elif g > 28:
					# Very subtle horizontal snow smoothing so neighboring tracks blend naturally
					var avg_g := (int(_wear_bytes[idx - 1]) + g * 2 + int(_wear_bytes[idx + 3])) >> 2
					if avg_g != g:
						_wear_bytes[idx + 1] = avg_g
						modified = true
		_wear_blend_row = 0 if y_end >= ICE_WEAR_H else y_end
		if modified:
			_wear_dirty = true

	if _wear_dirty:
		_wear_upload_accum += delta
		if _wear_upload_accum >= 0.06:
			_wear_upload_accum = 0.0
			_upload_ice_wear_now()


func _upload_ice_wear_now() -> void:
	if not _wear_dirty or _wear_image == null:
		return
	_wear_dirty = false
	_wear_image.set_data(ICE_WEAR_W, ICE_WEAR_H, false, Image.FORMAT_RG8, _wear_bytes)
	if _wear_texture != null and DisplayServer.get_name() != "headless":
		_wear_texture.update(_wear_image)


func get_ice_wear_summary() -> Dictionary:
	var cut_px := 0
	var snow_px := 0
	var sum_cut := 0
	var sum_snow := 0
	var total := ICE_WEAR_W * ICE_WEAR_H
	for i in range(total):
		var r := _wear_bytes[i * 2]
		var g := _wear_bytes[i * 2 + 1]
		if r > 10:
			cut_px += 1
			sum_cut += r
		if g > 6:
			snow_px += 1
			sum_snow += g
	return {
		"cut_pixels": cut_px,
		"snow_pixels": snow_px,
		"cut_coverage": float(cut_px) / float(maxi(1, total)),
		"snow_coverage": float(snow_px) / float(maxi(1, total)),
		"avg_cut_intensity": float(sum_cut) / float(maxi(1, cut_px)),
		"avg_snow_intensity": float(sum_snow) / float(maxi(1, snow_px)),
	}


func _build_arena_lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.24, 0.28, 0.34)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.82, 0.90)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.glow_enabled = false

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	# Warm overhead rink lighting streaming down from the ceiling fixtures
	var sun := DirectionalLight3D.new()
	sun.name = "ArenaOverheadLight"
	sun.light_color = Color(1.0, 0.96, 0.90)
	sun.light_energy = 0.78
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.rotation_degrees = Vector3(-68.0, 26.0, 0.0)
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "ArenaBounceFill"
	fill.light_color = Color(0.72, 0.84, 0.98)
	fill.light_energy = 0.28
	fill.rotation_degrees = Vector3(-36.0, -148.0, 0.0)
	add_child(fill)


func _build_ice_floor() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.name = "IceFloor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 7
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.012
	pmat.bounce = 0.12
	floor_body.physics_material_override = pmat
	add_child(floor_body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(76.0, 1.0, 96.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(GameConfig.RINK_HALF_WIDTH * 2.0, GameConfig.RINK_HALF_LENGTH * 2.0)
	mesh_inst.mesh = plane
	var shader_mat := ShaderMaterial.new()
	shader_mat.shader = preload("res://assets/shaders/glossy_ice.gdshader")
	shader_mat.set_shader_parameter("rink_half_length", GameConfig.RINK_HALF_LENGTH)
	shader_mat.set_shader_parameter("rink_half_width", GameConfig.RINK_HALF_WIDTH)
	shader_mat.set_shader_parameter("goal_line_z", GameConfig.GOAL_LINE_Z)
	_ice_shader_mat = shader_mat
	_init_ice_wear_canvas()
	mesh_inst.material_override = shader_mat
	floor_body.add_child(mesh_inst)

	# Indoor arena concourse concrete & rubber-mat surround floor
	var apron := MeshInstance3D.new()
	var apron_mesh := PlaneMesh.new()
	apron_mesh.size = Vector2(76.0, 96.0)
	apron.mesh = apron_mesh
	apron.position = Vector3(0.0, -0.04, 0.0)
	apron.material_override = GameConfig.make_bubbly_material(Color(0.34, 0.38, 0.44), 0.10, 0.72)
	add_child(apron)


func _build_arena_shell() -> void:
	# Cozy small-town community indoor hockey arena enclosure (timber trusses, wainscot walls, warm clerestory windows, hanging rink lamps & pennant banners)
	var shell := Node3D.new()
	shell.name = "SmallArenaBuilding"
	add_child(shell)

	var half_w := 30.0
	var half_l := 41.0
	var wall_h := 11.2
	var roof_peak_y := 16.0

	var mat_upper_wall := GameConfig.make_bubbly_material(Color(0.84, 0.82, 0.77), 0.10, 0.78)
	var mat_wainscot := GameConfig.make_bubbly_material(Color(0.48, 0.33, 0.22), 0.16, 0.62)
	var mat_trim := GameConfig.make_bubbly_material(Color(0.20, 0.42, 0.62), 0.22, 0.45)
	var mat_wood_beam := GameConfig.make_bubbly_material(Color(0.52, 0.34, 0.20), 0.18, 0.58)
	var mat_steel := GameConfig.make_bubbly_material(Color(0.24, 0.28, 0.34), 0.25, 0.42)
	var mat_roof_deck := GameConfig.make_bubbly_material(Color(0.76, 0.68, 0.56), 0.08, 0.82)
	var mat_window := GameConfig.make_bubbly_material(Color(0.82, 0.92, 1.0), 0.45, 0.12, 0.55)
	var mat_lamp_bulb := GameConfig.make_bubbly_material(Color(1.0, 0.96, 0.84), 0.5, 0.1, 1.35)
	var mat_lamp_shade := GameConfig.make_bubbly_material(Color(0.32, 0.38, 0.46), 0.3, 0.35)

	# 1. Side walls (X = ±half_w) with warm timber wainscoting, painted stripe, and high clerestory windows
	for sx in [-1.0, 1.0]:
		var wall := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(0.5, wall_h, half_l * 2.0 + 1.0)
		wall.mesh = wm
		wall.material_override = mat_upper_wall
		wall.position = Vector3(sx * half_w, wall_h * 0.5, 0.0)
		shell.add_child(wall)

		var dado := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(0.58, 3.4, half_l * 2.0 + 0.6)
		dado.mesh = dm
		dado.material_override = mat_wainscot
		dado.position = Vector3(sx * (half_w - 0.04), 1.7, 0.0)
		shell.add_child(dado)

		var stripe := MeshInstance3D.new()
		var stm := BoxMesh.new()
		stm.size = Vector3(0.62, 0.38, half_l * 2.0 + 0.4)
		stripe.mesh = stm
		stripe.material_override = mat_trim
		stripe.position = Vector3(sx * (half_w - 0.06), 3.55, 0.0)
		shell.add_child(stripe)

		# High glowing arena windows along upper wall
		for w_idx in range(6):
			var wz := lerpf(-30.0, 30.0, float(w_idx) / 5.0)
			var frame := MeshInstance3D.new()
			var fm := BoxMesh.new()
			fm.size = Vector3(0.62, 2.3, 6.4)
			frame.mesh = fm
			frame.material_override = mat_steel
			frame.position = Vector3(sx * (half_w - 0.06), 8.2, wz)
			shell.add_child(frame)

			var pane := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.68, 1.95, 6.0)
			pane.mesh = pm
			pane.material_override = mat_window
			pane.position = Vector3(sx * (half_w - 0.08), 8.2, wz)
			shell.add_child(pane)

	# 2. End walls (Z = ±half_l) with gabled upper fascia
	for sz in [-1.0, 1.0]:
		var ewall := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(half_w * 2.0 + 1.0, roof_peak_y + 0.6, 0.5)
		ewall.mesh = em
		ewall.material_override = mat_upper_wall
		ewall.position = Vector3(0.0, (roof_peak_y + 0.6) * 0.5, sz * half_l)
		shell.add_child(ewall)

		var edado := MeshInstance3D.new()
		var edm := BoxMesh.new()
		edm.size = Vector3(half_w * 2.0 + 0.6, 3.4, 0.58)
		edado.mesh = edm
		edado.material_override = mat_wainscot
		edado.position = Vector3(0.0, 1.7, sz * (half_l - 0.04))
		shell.add_child(edado)

		var estripe := MeshInstance3D.new()
		var estm := BoxMesh.new()
		estm.size = Vector3(half_w * 2.0 + 0.4, 0.38, 0.62)
		estripe.mesh = estm
		estripe.material_override = mat_trim
		estripe.position = Vector3(0.0, 3.55, sz * (half_l - 0.06))
		shell.add_child(estripe)

		# Cozy town-league championship pennant banners hanging on each end wall
		var banner_cols := [
			GameConfig.TEAM_COLORS[0],
			Color(1.0, 0.80, 0.24),
			Color(0.24, 0.82, 0.64),
			GameConfig.TEAM_COLORS[1],
		]
		var banner_xs := [-16.5, -11.5, 11.5, 16.5]
		for b_i in range(banner_xs.size()):
			var bmesh := BoxMesh.new()
			bmesh.size = Vector3(2.4, 3.8, 0.08)
			var ban := MeshInstance3D.new()
			ban.mesh = bmesh
			ban.material_override = GameConfig.make_bubbly_material(banner_cols[b_i], 0.25, 0.55)
			ban.position = Vector3(banner_xs[b_i], 8.8, sz * (half_l - 0.36))
			shell.add_child(ban)

			var bbar := MeshInstance3D.new()
			var bbm := BoxMesh.new()
			bbm.size = Vector3(2.7, 0.14, 0.14)
			bbar.mesh = bbm
			bbar.material_override = mat_wood_beam
			bbar.position = Vector3(banner_xs[b_i], 10.75, sz * (half_l - 0.36))
			shell.add_child(bbar)

	# Zamboni corner garage door on -Z / +X end wall for authentic small-rink charm!
	var zdoor := MeshInstance3D.new()
	var zdm := BoxMesh.new()
	zdm.size = Vector3(4.2, 3.2, 0.22)
	zdoor.mesh = zdm
	zdoor.material_override = GameConfig.make_bubbly_material(Color(0.42, 0.48, 0.56), 0.18, 0.45)
	zdoor.position = Vector3(22.0, 1.65, -(half_l - 0.26))
	shell.add_child(zdoor)

	# 3. Pitched wooden-deck roof panels + physical arena enclosure colliders (so out-of-play pucks bounce inside the building and never disappear!)
	var shell_col_body := StaticBody3D.new()
	shell_col_body.name = "ArenaShellColliders"
	shell_col_body.collision_layer = 1
	shell_col_body.collision_mask = 7
	var shell_pmat := PhysicsMaterial.new()
	shell_pmat.friction = 0.28
	shell_pmat.bounce = 0.42
	shell_col_body.physics_material_override = shell_pmat
	shell.add_child(shell_col_body)

	for sx in [-1.0, 1.0]:
		var sw_col := CollisionShape3D.new()
		var sw_box := BoxShape3D.new()
		sw_box.size = Vector3(0.8, roof_peak_y + 2.0, half_l * 2.0 + 1.4)
		sw_col.shape = sw_box
		sw_col.position = Vector3(sx * half_w, (roof_peak_y + 2.0) * 0.5, 0.0)
		shell_col_body.add_child(sw_col)

	for sz in [-1.0, 1.0]:
		var ew_col := CollisionShape3D.new()
		var ew_box := BoxShape3D.new()
		ew_box.size = Vector3(half_w * 2.0 + 1.4, roof_peak_y + 2.0, 0.8)
		ew_col.shape = ew_box
		ew_col.position = Vector3(0.0, (roof_peak_y + 2.0) * 0.5, sz * half_l)
		shell_col_body.add_child(ew_col)

	var slope_dx := half_w
	var slope_dy := roof_peak_y - wall_h
	var slope_len := sqrt(slope_dx * slope_dx + slope_dy * slope_dy) + 1.0
	var slope_angle := atan2(slope_dy, slope_dx)
	for sx in [-1.0, 1.0]:
		var roof := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(slope_len, 0.45, half_l * 2.0 + 1.2)
		roof.mesh = rm
		roof.material_override = mat_roof_deck
		roof.position = Vector3(sx * (half_w * 0.5), (wall_h + roof_peak_y) * 0.5 + 0.15, 0.0)
		roof.rotation.z = -sx * slope_angle
		shell.add_child(roof)

		var rf_col := CollisionShape3D.new()
		var rf_box := BoxShape3D.new()
		rf_box.size = Vector3(slope_len, 0.65, half_l * 2.0 + 1.2)
		rf_col.shape = rf_box
		rf_col.position = roof.position
		rf_col.rotation.z = roof.rotation.z
		shell_col_body.add_child(rf_col)

	# 4. Exposed timber roof trusses, wall pilasters, and overhead hanging rink lights
	var truss_zs := [-36.0, -24.0, -12.0, 0.0, 12.0, 24.0, 36.0]
	for tz in truss_zs:
		# Left & right vertical timber columns along walls
		for sx in [-1.0, 1.0]:
			var col_beam := MeshInstance3D.new()
			var cbm := BoxMesh.new()
			cbm.size = Vector3(0.7, wall_h, 0.7)
			col_beam.mesh = cbm
			col_beam.material_override = mat_wood_beam
			col_beam.position = Vector3(sx * (half_w - 0.25), wall_h * 0.5, tz)
			shell.add_child(col_beam)

			# Sloped roof rafter beam
			var rafter := MeshInstance3D.new()
			var rfm := BoxMesh.new()
			rfm.size = Vector3(slope_len - 0.4, 0.55, 0.45)
			rafter.mesh = rfm
			rafter.material_override = mat_wood_beam
			rafter.position = Vector3(sx * (half_w * 0.5), (wall_h + roof_peak_y) * 0.5 - 0.22, tz)
			rafter.rotation.z = -sx * slope_angle
			shell.add_child(rafter)

		# Horizontal steel tie beam across the arena
		var tie := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(half_w * 2.0 - 0.4, 0.24, 0.24)
		tie.mesh = tm
		tie.material_override = mat_steel
		tie.position = Vector3(0.0, wall_h - 0.1, tz)
		shell.add_child(tie)

		# Hanging industrial arena light fixtures over the ice!
		if absf(tz) <= 25.0:
			for lx in [-10.0, 0.0, 10.0]:
				var lamp := Node3D.new()
				lamp.position = Vector3(lx, wall_h - 0.45, tz)
				var shade := MeshInstance3D.new()
				var shm := CylinderMesh.new()
				shm.top_radius = 0.28
				shm.bottom_radius = 0.68
				shm.height = 0.42
				shade.mesh = shm
				shade.material_override = mat_lamp_shade
				lamp.add_child(shade)

				var bulb := MeshInstance3D.new()
				var blm := SphereMesh.new()
				blm.radius = 0.42
				blm.height = 0.34
				bulb.mesh = blm
				bulb.material_override = mat_lamp_bulb
				bulb.position = Vector3(0.0, -0.22, 0.0)
				lamp.add_child(bulb)
				shell.add_child(lamp)


func _build_rounded_boards() -> void:
	glass_panes.clear()
	_bench_doors.clear()
	_perimeter_segments.clear()

	var boards_root := StaticBody3D.new()
	boards_root.name = "RinkBoards"
	boards_root.add_to_group("rink_boards")
	boards_root.collision_layer = 1
	boards_root.collision_mask = 7
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.08
	pmat.bounce = 0.64
	boards_root.physics_material_override = pmat
	add_child(boards_root)

	var glass_pmat := PhysicsMaterial.new()
	glass_pmat.friction = 0.06
	glass_pmat.bounce = 0.56

	# Generate smooth rounded rectangle perimeter points (clockwise) and subdivide straight walls into realistic glass panes
	var hw := GameConfig.RINK_HALF_WIDTH
	var hl := GameConfig.RINK_HALF_LENGTH
	var r := GameConfig.RINK_CORNER_RADIUS
	var raw_pts: Array[Vector2] = []
	var arc_steps := 6

	var corners := [
		[Vector2(hw - r, hl - r), 0.0, PI * 0.5],
		[Vector2(-hw + r, hl - r), PI * 0.5, PI],
		[Vector2(-hw + r, -hl + r), PI, PI * 1.5],
		[Vector2(hw - r, -hl + r), PI * 1.5, TAU],
	]

	for c in corners:
		var center: Vector2 = c[0]
		var a0: float = c[1]
		var a1: float = c[2]
		for i in range(arc_steps + 1):
			var a := lerpf(a0, a1, float(i) / float(arc_steps))
			raw_pts.append(center + Vector2(cos(a), sin(a)) * r)

	# Subdivide long straight stretches into ~3.5m panes (aligned cleanly with bench openings on the -X side!)
	var seg_pairs: Array[Array] = []
	for i in range(raw_pts.size()):
		var p0 := raw_pts[i]
		var p1 := raw_pts[(i + 1) % raw_pts.size()]
		var edge_len := (p1 - p0).length()
		if edge_len < 0.05:
			continue
		if absf(p0.x + hw) < 0.25 and absf(p1.x + hw) < 0.25 and edge_len > 10.0:
			# Bench sideline (-X): explicitly align pane splits with Blue & Peach benches and their hinged doors!
			var splits: Array[float] = [
				hl - r,
				CORAL_BENCH_Z_MAX,
				CORAL_DOOR_Z + DOOR_HALF_WIDTH,
				CORAL_DOOR_Z - DOOR_HALF_WIDTH,
				CORAL_BENCH_Z_MIN,
				BLUE_BENCH_Z_MAX,
				BLUE_DOOR_Z + DOOR_HALF_WIDTH,
				BLUE_DOOR_Z - DOOR_HALF_WIDTH,
				BLUE_BENCH_Z_MIN,
				-(hl - r),
			]
			var dir_sign := 1.0 if p1.y > p0.y else -1.0
			if dir_sign > 0.0:
				splits.reverse()
			for s_idx in range(splits.size() - 1):
				var za := splits[s_idx]
				var zb := splits[s_idx + 1]
				var span := absf(zb - za)
				var mid_z := (za + zb) * 0.5
				var is_door_span := (absf(mid_z - BLUE_DOOR_Z) < 0.25 or absf(mid_z - CORAL_DOOR_Z) < 0.25) and span < 2.2
				var sub_n := 1 if is_door_span else maxi(1, int(round(span / 3.5)))
				for k in range(sub_n):
					var t0 := float(k) / float(sub_n)
					var t1 := float(k + 1) / float(sub_n)
					seg_pairs.append([Vector2(-hw, lerpf(za, zb, t0)), Vector2(-hw, lerpf(za, zb, t1))])
		elif absf(p0.x - hw) < 0.25 and absf(p1.x - hw) < 0.25 and edge_len > 10.0:
			# Officials / Penalty Box sideline (+X): align splits with the center Officials' Gate!
			var splits_r: Array[float] = [
				-(hl - r),
				REF_DOOR_Z - DOOR_HALF_WIDTH,
				REF_DOOR_Z + DOOR_HALF_WIDTH,
				hl - r,
			]
			var dir_sign_r := 1.0 if p1.y > p0.y else -1.0
			if dir_sign_r < 0.0:
				splits_r.reverse()
			for s_idx in range(splits_r.size() - 1):
				var za := splits_r[s_idx]
				var zb := splits_r[s_idx + 1]
				var span := absf(zb - za)
				var mid_z := (za + zb) * 0.5
				var is_ref_gate := absf(mid_z - REF_DOOR_Z) < 0.25 and span < 2.2
				var sub_n := 1 if is_ref_gate else maxi(1, int(round(span / 3.5)))
				for k in range(sub_n):
					var t0 := float(k) / float(sub_n)
					var t1 := float(k + 1) / float(sub_n)
					seg_pairs.append([Vector2(hw, lerpf(za, zb, t0)), Vector2(hw, lerpf(za, zb, t1))])
		elif edge_len > 4.2:
			var sub_n := maxi(2, int(round(edge_len / 3.6)))
			for k in range(sub_n):
				var t0 := float(k) / float(sub_n)
				var t1 := float(k + 1) / float(sub_n)
				seg_pairs.append([p0.lerp(p1, t0), p0.lerp(p1, t1)])
		else:
			seg_pairs.append([p0, p1])

	var mat_white := GameConfig.make_bubbly_material(Color(0.76, 0.81, 0.86), 0.22, 0.34)
	var mat_yellow := GameConfig.make_bubbly_material(Color(0.86, 0.70, 0.20), 0.28, 0.30)
	var mat_rail := GameConfig.make_bubbly_material(Color(0.18, 0.56, 0.82), 0.35, 0.26)
	var mat_stanchion := GameConfig.make_bubbly_material(Color(0.62, 0.72, 0.82), 0.3, 0.3)
	var mat_glass := StandardMaterial3D.new()
	mat_glass.albedo_color = Color(0.74, 0.88, 0.96, 0.16)
	mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_glass.roughness = 0.08
	mat_glass.metallic = 0.1

	var board_h := BOARD_HEIGHT
	var glass_h := GLASS_HEIGHT
	var wall_thick := 0.42
	var next_pane_id := 0

	for pair in seg_pairs:
		var p0: Vector2 = pair[0]
		var p1: Vector2 = pair[1]
		var seg := p1 - p0
		var seg_len := seg.length()
		if seg_len < 0.05:
			continue
		var mid := (p0 + p1) * 0.5
		var tangent := seg / seg_len
		var normal := Vector2(tangent.y, -tangent.x).normalized()
		if normal.dot(mid) < 0.0:
			normal = -normal

		var yaw := atan2(tangent.x, tangent.y)
		var seg_pos := Vector3(mid.x + normal.x * (wall_thick * 0.5), 0.0, mid.y + normal.y * (wall_thick * 0.5))

		# Detect hinged entrance door segments (Blue Bench, Peach Bench, and Officials' Gate)
		var door_team := -1
		if absf(mid.x + hw) < 0.35 and seg_len < 2.2:
			if absf(mid.y - BLUE_DOOR_Z) < 0.35:
				door_team = GameConfig.TEAM_BLUE
			elif absf(mid.y - CORAL_DOOR_Z) < 0.35:
				door_team = GameConfig.TEAM_CORAL
		elif absf(mid.x - hw) < 0.35 and seg_len < 2.2 and absf(mid.y - REF_DOOR_Z) < 0.35:
			door_team = GameConfig.TEAM_REFEREE

		# Lower dasher board collider (height = BOARD_HEIGHT so pucks/players can pass over when glass is missing!)
		var col_thick := 1.15
		var col_pos := Vector3(mid.x + normal.x * (col_thick * 0.5), board_h * 0.5, mid.y + normal.y * (col_thick * 0.5))
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(col_thick, board_h + 0.08, seg_len + 0.25)
		col.shape = box
		col.position = col_pos
		col.rotation = Vector3(0.0, yaw, 0.0)
		boards_root.add_child(col)

		if door_team >= 0:
			# Hinged animated dasher door leaf that swings open during the pre-match intro!
			var hinge_z := mid.y - seg_len * 0.5
			var pivot := Node3D.new()
			pivot.name = "BenchDoorPivot_%d" % door_team
			pivot.position = Vector3(seg_pos.x, 0.0, hinge_z)
			boards_root.add_child(pivot)

			var leaf_offset := Vector3(0.0, 0.0, seg_len * 0.5)
			var d_dasher := MeshInstance3D.new()
			var dmesh := BoxMesh.new()
			dmesh.size = Vector3(wall_thick, board_h, seg_len - 0.04)
			d_dasher.mesh = dmesh
			d_dasher.material_override = mat_white
			d_dasher.position = leaf_offset + Vector3(0.0, board_h * 0.5, 0.0)
			pivot.add_child(d_dasher)

			var d_kick := MeshInstance3D.new()
			var kmesh := BoxMesh.new()
			kmesh.size = Vector3(wall_thick + 0.04, 0.22, seg_len - 0.04)
			d_kick.mesh = kmesh
			d_kick.material_override = mat_yellow
			d_kick.position = leaf_offset + Vector3(0.0, 0.11, 0.0)
			pivot.add_child(d_kick)

			var d_rail := MeshInstance3D.new()
			var rmesh := BoxMesh.new()
			rmesh.size = Vector3(wall_thick + 0.10, 0.14, seg_len - 0.02)
			d_rail.mesh = rmesh
			var door_rail_col := Color(0.95, 0.78, 0.22) if door_team == GameConfig.TEAM_REFEREE else GameConfig.get_team_color(door_team)
			d_rail.material_override = GameConfig.make_bubbly_material(door_rail_col, 0.35, 0.25)
			d_rail.position = leaf_offset + Vector3(0.0, board_h + 0.05, 0.0)
			pivot.add_child(d_rail)

			# Small silver door latch handle near the swinging edge
			var latch := MeshInstance3D.new()
			var lmesh := BoxMesh.new()
			lmesh.size = Vector3(wall_thick + 0.16, 0.12, 0.18)
			latch.mesh = lmesh
			latch.material_override = mat_stanchion
			latch.position = Vector3(0.0, board_h * 0.84, seg_len - 0.22)
			pivot.add_child(latch)

			# Swing outward into the bench / officials' tunnel so the ice opening stays clear!
			var open_sign := -1.0 if door_team == GameConfig.TEAM_REFEREE else 1.0
			_bench_doors[door_team] = {
				"pivot": pivot,
				"col": col,
				"open_sign": open_sign,
				"open": 0.0,
			}
		else:
			# White dasher body
			var dasher := MeshInstance3D.new()
			var dmesh := BoxMesh.new()
			dmesh.size = Vector3(wall_thick, board_h, seg_len + 0.05)
			dasher.mesh = dmesh
			dasher.material_override = mat_white
			dasher.position = seg_pos + Vector3(0.0, board_h * 0.5, 0.0)
			dasher.rotation = Vector3(0.0, yaw, 0.0)
			boards_root.add_child(dasher)

			# Yellow bubbly kickplate
			var kick := MeshInstance3D.new()
			var kmesh := BoxMesh.new()
			kmesh.size = Vector3(wall_thick + 0.04, 0.22, seg_len + 0.05)
			kick.mesh = kmesh
			kick.material_override = mat_yellow
			kick.position = seg_pos + Vector3(0.0, 0.11, 0.0)
			kick.rotation = Vector3(0.0, yaw, 0.0)
			boards_root.add_child(kick)

			# Sky-blue glossy top rail
			var rail := MeshInstance3D.new()
			var rmesh := BoxMesh.new()
			rmesh.size = Vector3(wall_thick + 0.10, 0.14, seg_len + 0.06)
			rail.mesh = rmesh
			rail.material_override = mat_rail
			rail.position = seg_pos + Vector3(0.0, board_h + 0.05, 0.0)
			rail.rotation = Vector3(0.0, yaw, 0.0)
			boards_root.add_child(rail)

		# Check if this segment is an open Player Bench front or Officials' Gate (no glass above dasher boards!)
		var is_bench_open := (
			(
				absf(mid.x + hw) < 0.35
				and ((mid.y > BLUE_BENCH_Z_MIN and mid.y < BLUE_BENCH_Z_MAX) or (mid.y > CORAL_BENCH_Z_MIN and mid.y < CORAL_BENCH_Z_MAX))
			)
			or (door_team == GameConfig.TEAM_REFEREE)
		)

		var seg_info := {
			"pane_id": -1,
			"center": Vector3(mid.x, board_h, mid.y),
			"normal": Vector3(normal.x, 0.0, normal.y).normalized(),
			"is_bench": is_bench_open,
		}

		if not is_bench_open:
			var pane_id := next_pane_id
			next_pane_id += 1
			seg_info["pane_id"] = pane_id

			var glass_body := StaticBody3D.new()
			glass_body.name = "GlassPane_%d" % pane_id
			glass_body.add_to_group("rink_glass")
			glass_body.set_meta("glass_pane_id", pane_id)
			glass_body.collision_layer = 1
			glass_body.collision_mask = 7
			glass_body.physics_material_override = glass_pmat
			glass_body.position = Vector3(mid.x + normal.x * 0.18, board_h + glass_h * 0.5 + 0.08, mid.y + normal.y * 0.18)
			glass_body.rotation = Vector3(0.0, yaw, 0.0)
			add_child(glass_body)

			var gcol := CollisionShape3D.new()
			var gbox := BoxShape3D.new()
			gbox.size = Vector3(0.65, glass_h, seg_len + 0.12)
			gcol.shape = gbox
			gcol.position = Vector3(0.28, 0.0, 0.0) if (normal.dot(Vector2(cos(yaw), -sin(yaw))) >= 0.0) else Vector3(-0.28, 0.0, 0.0)
			# Offset collider outward in local space cleanly via direct world-aligned center instead:
			gcol.position = Vector3.ZERO
			glass_body.add_child(gcol)

			var glass_mesh := MeshInstance3D.new()
			var gmesh := BoxMesh.new()
			gmesh.size = Vector3(0.06, glass_h, seg_len - 0.03)
			glass_mesh.mesh = gmesh
			glass_mesh.material_override = mat_glass
			glass_body.add_child(glass_mesh)

			# Subtle vertical seam stanchion at pane edge so individual glass panes read cleanly
			var post := MeshInstance3D.new()
			var pbox := BoxMesh.new()
			pbox.size = Vector3(0.08, glass_h, 0.05)
			post.mesh = pbox
			post.material_override = mat_stanchion
			post.position = Vector3(p0.x + normal.x * 0.18, board_h + glass_h * 0.5 + 0.08, p0.y + normal.y * 0.18)
			post.rotation = Vector3(0.0, yaw, 0.0)
			boards_root.add_child(post)

			glass_panes[pane_id] = {
				"id": pane_id,
				"body": glass_body,
				"col": gcol,
				"mesh": glass_mesh,
				"center": glass_body.position,
				"normal": Vector3(normal.x, 0.0, normal.y).normalized(),
				"broken": false,
			}

		_perimeter_segments.append(seg_info)


func _build_player_benches() -> void:
	var benches_root := Node3D.new()
	benches_root.name = "PlayerBenches"
	add_child(benches_root)

	var bench_col_body := StaticBody3D.new()
	bench_col_body.name = "BenchesColliders"
	bench_col_body.collision_layer = 1
	bench_col_body.collision_mask = 7
	var bench_pmat := PhysicsMaterial.new()
	bench_pmat.friction = 0.25
	bench_pmat.bounce = 0.40
	bench_col_body.physics_material_override = bench_pmat
	benches_root.add_child(bench_col_body)

	var hw := GameConfig.RINK_HALF_WIDTH
	var bench_depth := 2.7
	var floor_mat := GameConfig.make_bubbly_material(Color(0.24, 0.30, 0.40), 0.18, 0.55)
	var wall_mat := GameConfig.make_bubbly_material(Color(0.74, 0.80, 0.86), 0.22, 0.35)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.74, 0.88, 0.96, 0.20)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.08

	var specs := [
		{"team": GameConfig.TEAM_BLUE, "z0": BLUE_BENCH_Z_MIN, "z1": BLUE_BENCH_Z_MAX},
		{"team": GameConfig.TEAM_CORAL, "z0": CORAL_BENCH_Z_MIN, "z1": CORAL_BENCH_Z_MAX},
	]

	for sp in specs:
		var team: int = int(sp["team"])
		var z0: float = float(sp["z0"])
		var z1: float = float(sp["z1"])
		var z_mid := (z0 + z1) * 0.5
		var z_len := z1 - z0
		var team_col := GameConfig.get_team_color(team)
		var seat_mat := GameConfig.make_bubbly_material(team_col, 0.35, 0.30)

		# Bench floor deck
		var deck := MeshInstance3D.new()
		var dbox := BoxMesh.new()
		dbox.size = Vector3(bench_depth, 0.18, z_len)
		deck.mesh = dbox
		deck.material_override = floor_mat
		deck.position = Vector3(-hw - 0.35 - bench_depth * 0.5, 0.09, z_mid)
		benches_root.add_child(deck)

		# Team-colored player bench seat
		var seat := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(0.68, 0.48, z_len - 0.6)
		seat.mesh = sbox
		seat.material_override = seat_mat
		seat.position = Vector3(-hw - 2.15, 0.42, z_mid)
		benches_root.add_child(seat)

		# Back wall + protective glass behind bench, split around a central Player Tunnel doorway!
		var tunnel_half_w := 1.15
		var back_x := -hw - 0.35 - bench_depth
		var wall_spans := [
			[z0, z_mid - tunnel_half_w],
			[z_mid + tunnel_half_w, z1],
		]
		for wspan in wall_spans:
			var wz0: float = float(wspan[0])
			var wz1: float = float(wspan[1])
			var wlen := wz1 - wz0
			var wmid := (wz0 + wz1) * 0.5
			var back_wall := MeshInstance3D.new()
			var bwbox := BoxMesh.new()
			bwbox.size = Vector3(0.24, 1.35, wlen)
			back_wall.mesh = bwbox
			back_wall.material_override = wall_mat
			back_wall.position = Vector3(back_x, 0.68, wmid)
			benches_root.add_child(back_wall)

			var back_glass := MeshInstance3D.new()
			var bgbox := BoxMesh.new()
			bgbox.size = Vector3(0.06, 1.85, wlen)
			back_glass.mesh = bgbox
			back_glass.material_override = glass_mat
			back_glass.position = Vector3(back_x, 2.28, wmid)
			benches_root.add_child(back_glass)

			var bw_col := CollisionShape3D.new()
			var bw_cbox := BoxShape3D.new()
			bw_cbox.size = Vector3(0.32, 3.25, wlen)
			bw_col.shape = bw_cbox
			bw_col.position = Vector3(back_x, 1.62, wmid)
			bench_col_body.add_child(bw_col)

		# Team Entrance Tunnel extending behind the bench!
		var tunnel_depth := 4.4
		var tunnel_h := 2.65
		var tunnel_mat := GameConfig.make_bubbly_material(Color(0.10, 0.14, 0.22), 0.12, 0.65)
		var trim_mat := GameConfig.make_bubbly_material(team_col, 0.42, 0.26, 0.22)
		var tunnel_cx := back_x - tunnel_depth * 0.5

		var t_floor := MeshInstance3D.new()
		var tf_box := BoxMesh.new()
		tf_box.size = Vector3(tunnel_depth, 0.18, tunnel_half_w * 2.0 + 0.3)
		t_floor.mesh = tf_box
		t_floor.material_override = floor_mat
		t_floor.position = Vector3(tunnel_cx, 0.09, z_mid)
		benches_root.add_child(t_floor)

		var t_ceil := MeshInstance3D.new()
		var tc_box := BoxMesh.new()
		tc_box.size = Vector3(tunnel_depth, 0.24, tunnel_half_w * 2.0 + 0.5)
		t_ceil.mesh = tc_box
		t_ceil.material_override = tunnel_mat
		t_ceil.position = Vector3(tunnel_cx, tunnel_h + 0.12, z_mid)
		benches_root.add_child(t_ceil)

		for sz in [-1.0, 1.0]:
			var t_side := MeshInstance3D.new()
			var ts_box := BoxMesh.new()
			ts_box.size = Vector3(tunnel_depth, tunnel_h, 0.22)
			t_side.mesh = ts_box
			t_side.material_override = tunnel_mat
			t_side.position = Vector3(tunnel_cx, tunnel_h * 0.5, z_mid + sz * (tunnel_half_w + 0.11))
			benches_root.add_child(t_side)

		# Dark tunnel back backdrop + glowing team-colored archway lintel
		var t_back := MeshInstance3D.new()
		var tb_box := BoxMesh.new()
		tb_box.size = Vector3(0.22, tunnel_h, tunnel_half_w * 2.0 + 0.4)
		t_back.mesh = tb_box
		t_back.material_override = tunnel_mat
		t_back.position = Vector3(back_x - tunnel_depth, tunnel_h * 0.5, z_mid)
		benches_root.add_child(t_back)

		var t_arch := MeshInstance3D.new()
		var ta_box := BoxMesh.new()
		ta_box.size = Vector3(0.32, 0.34, tunnel_half_w * 2.0 + 0.5)
		t_arch.mesh = ta_box
		t_arch.material_override = trim_mat
		t_arch.position = Vector3(back_x - 0.04, tunnel_h + 0.16, z_mid)
		benches_root.add_child(t_arch)

		var t_sign := Label3D.new()
		t_sign.text = "BLUE BERRIES" if team == GameConfig.TEAM_BLUE else "PEACH POPS"
		t_sign.font_size = 38
		t_sign.modulate = Color.WHITE
		t_sign.outline_size = 8
		t_sign.outline_modulate = team_col.darkened(0.45)
		t_sign.position = Vector3(back_x + 0.18, tunnel_h + 0.16, z_mid)
		t_sign.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		benches_root.add_child(t_sign)

		# End partition walls
		for z_end in [z0, z1]:
			var side_w := MeshInstance3D.new()
			var swbox := BoxMesh.new()
			swbox.size = Vector3(bench_depth, 1.25, 0.20)
			side_w.mesh = swbox
			side_w.material_override = wall_mat
			side_w.position = Vector3(-hw - 0.35 - bench_depth * 0.5, 0.62, z_end)
			benches_root.add_child(side_w)

			var sw_col := CollisionShape3D.new()
			var sw_cbox := BoxShape3D.new()
			sw_cbox.size = Vector3(bench_depth, 1.25, 0.22)
			sw_col.shape = sw_cbox
			sw_col.position = side_w.position
			bench_col_body.add_child(sw_col)

		# Cute backup bean teammates watching from the bench!
		if _shared_spectator_mesh == null:
			_shared_spectator_mesh = CapsuleMesh.new()
			_shared_spectator_mesh.radius = 0.34
			_shared_spectator_mesh.height = 0.92
		for b_idx in range(3):
			var sub := Node3D.new()
			var bz := lerpf(z0 + 1.8, z1 - 1.8, float(b_idx) / 2.0)
			var base_y := 1.05
			sub.position = Vector3(-hw - 2.12, base_y, bz)
			var body := MeshInstance3D.new()
			body.mesh = _shared_spectator_mesh
			body.material_override = seat_mat
			sub.add_child(body)
			benches_root.add_child(sub)
			spectator_nodes.append(sub)
			_spectator_base_y.append(base_y)

	# Penalty Boxes across the ice on the +X side (Blue at z=-3.2, Peach at z=+3.2)
	var pbox_root := Node3D.new()
	pbox_root.name = "PenaltyBoxes"
	add_child(pbox_root)
	var pbox_depth := 2.4
	var pbox_specs := [
		{"team": GameConfig.TEAM_BLUE, "z0": -5.4, "z1": -1.0},
		{"team": GameConfig.TEAM_CORAL, "z0": 1.0, "z1": 5.4},
	]
	for psp in pbox_specs:
		var pteam: int = int(psp["team"])
		var pz0: float = float(psp["z0"])
		var pz1: float = float(psp["z1"])
		var pz_mid := (pz0 + pz1) * 0.5
		var pz_len := pz1 - pz0
		var pseat_mat := GameConfig.make_bubbly_material(GameConfig.get_team_color(pteam), 0.35, 0.30)

		var pdeck := MeshInstance3D.new()
		var pdbox := BoxMesh.new()
		pdbox.size = Vector3(pbox_depth, 0.18, pz_len)
		pdeck.mesh = pdbox
		pdeck.material_override = floor_mat
		pdeck.position = Vector3(hw + 0.35 + pbox_depth * 0.5, 0.09, pz_mid)
		pbox_root.add_child(pdeck)

		var pseat := MeshInstance3D.new()
		var psbox := BoxMesh.new()
		psbox.size = Vector3(0.55, 0.22, pz_len - 0.5)
		pseat.mesh = psbox
		pseat.material_override = pseat_mat
		pseat.position = Vector3(hw + 0.35 + pbox_depth - 0.45, 0.52, pz_mid)
		pbox_root.add_child(pseat)

		var pback := MeshInstance3D.new()
		var pbbox := BoxMesh.new()
		pbbox.size = Vector3(0.22, 1.35, pz_len)
		pback.mesh = pbbox
		pback.material_override = wall_mat
		pback.position = Vector3(hw + 0.35 + pbox_depth, 0.68, pz_mid)
		pbox_root.add_child(pback)

		var pglass := MeshInstance3D.new()
		var pgbox := BoxMesh.new()
		pgbox.size = Vector3(0.06, 1.75, pz_len)
		pglass.mesh = pgbox
		pglass.material_override = glass_mat
		pglass.position = Vector3(hw + 0.35 + pbox_depth, 2.22, pz_mid)
		pbox_root.add_child(pglass)

		for pz_end in [pz0, pz1]:
			var pside := MeshInstance3D.new()
			var pswbox := BoxMesh.new()
			pswbox.size = Vector3(pbox_depth, 1.25, 0.18)
			pside.mesh = pswbox
			pside.material_override = wall_mat
			pside.position = Vector3(hw + 0.35 + pbox_depth * 0.5, 0.62, pz_end)
			pbox_root.add_child(pside)

	var pbox_sign := Label3D.new()
	pbox_sign.text = "PENALTY BOX"
	pbox_sign.font_size = 46
	pbox_sign.modulate = Color(1.0, 0.84, 0.24)
	pbox_sign.outline_size = 10
	pbox_sign.outline_modulate = Color(0.10, 0.14, 0.22)
	pbox_sign.position = Vector3(hw + 2.55, 3.35, 0.0)
	pbox_sign.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	pbox_root.add_child(pbox_sign)

	# Officials' Tunnel cleanly tucked between the two Penalty Boxes (+X side, z = -1.0..+1.0)!
	var ref_t_depth := 4.4
	var ref_t_h := 2.55
	var ref_t_hw := 0.92
	var ref_t_x0 := hw + 0.35
	var ref_t_cx := ref_t_x0 + ref_t_depth * 0.5
	var ref_tunnel_mat := GameConfig.make_bubbly_material(Color(0.11, 0.14, 0.20), 0.14, 0.60)
	var ref_trim_mat := GameConfig.make_bubbly_material(Color(0.96, 0.80, 0.22), 0.42, 0.25, 0.20)

	var rt_floor := MeshInstance3D.new()
	var rtf_box := BoxMesh.new()
	rtf_box.size = Vector3(ref_t_depth, 0.18, ref_t_hw * 2.0)
	rt_floor.mesh = rtf_box
	rt_floor.material_override = floor_mat
	rt_floor.position = Vector3(ref_t_cx, 0.09, REF_DOOR_Z)
	pbox_root.add_child(rt_floor)

	var rt_ceil := MeshInstance3D.new()
	var rtc_box := BoxMesh.new()
	rtc_box.size = Vector3(ref_t_depth, 0.22, ref_t_hw * 2.0 + 0.3)
	rt_ceil.mesh = rtc_box
	rt_ceil.material_override = ref_tunnel_mat
	rt_ceil.position = Vector3(ref_t_cx, ref_t_h + 0.11, REF_DOOR_Z)
	pbox_root.add_child(rt_ceil)

	var rt_back := MeshInstance3D.new()
	var rtb_box := BoxMesh.new()
	rtb_box.size = Vector3(0.22, ref_t_h, ref_t_hw * 2.0 + 0.3)
	rt_back.mesh = rtb_box
	rt_back.material_override = ref_tunnel_mat
	rt_back.position = Vector3(ref_t_x0 + ref_t_depth, ref_t_h * 0.5, REF_DOOR_Z)
	pbox_root.add_child(rt_back)

	var rt_arch := MeshInstance3D.new()
	var rta_box := BoxMesh.new()
	rta_box.size = Vector3(0.28, 0.30, ref_t_hw * 2.0 + 0.3)
	rt_arch.mesh = rta_box
	rt_arch.material_override = ref_trim_mat
	rt_arch.position = Vector3(ref_t_x0 + 0.14, ref_t_h + 0.14, REF_DOOR_Z)
	pbox_root.add_child(rt_arch)


func set_door_open(team_id: int, open_amount: float) -> void:
	if not _bench_doors.has(team_id):
		return
	var d: Dictionary = _bench_doors[team_id]
	var a := clampf(open_amount, 0.0, 1.0)
	d["open"] = a
	var pivot: Node3D = d.get("pivot", null) as Node3D
	if pivot != null and is_instance_valid(pivot):
		pivot.rotation.y = float(d.get("open_sign", 1.0)) * deg_to_rad(94.0) * a
	var col: CollisionShape3D = d.get("col", null) as CollisionShape3D
	if col != null and is_instance_valid(col):
		col.disabled = a > 0.20


func get_intro_waypoints(team_id: int) -> Dictionary:
	var hw := GameConfig.RINK_HALF_WIDTH
	if team_id == GameConfig.TEAM_REFEREE:
		return {
			"tunnel": Vector3(hw + 3.6, 0.1, REF_DOOR_Z),
			"bench": Vector3(hw + 1.5, 0.1, REF_DOOR_Z),
			"door": Vector3(hw + 0.15, 0.1, REF_DOOR_Z),
			"ice": Vector3(hw - 1.7, 0.1, REF_DOOR_Z),
		}
	if team_id == GameConfig.TEAM_CORAL:
		var z_mid := (CORAL_BENCH_Z_MIN + CORAL_BENCH_Z_MAX) * 0.5
		return {
			"tunnel": Vector3(-hw - 5.2, 0.1, z_mid),
			"bench": Vector3(-hw - 1.55, 0.1, lerpf(z_mid, CORAL_DOOR_Z, 0.6)),
			"door": Vector3(-hw - 0.20, 0.1, CORAL_DOOR_Z),
			"ice": Vector3(-hw + 1.75, 0.1, CORAL_DOOR_Z),
		}
	var b_mid := (BLUE_BENCH_Z_MIN + BLUE_BENCH_Z_MAX) * 0.5
	return {
		"tunnel": Vector3(-hw - 5.2, 0.1, b_mid),
		"bench": Vector3(-hw - 1.55, 0.1, lerpf(b_mid, BLUE_DOOR_Z, 0.6)),
		"door": Vector3(-hw - 0.20, 0.1, BLUE_DOOR_Z),
		"ice": Vector3(-hw + 1.75, 0.1, BLUE_DOOR_Z),
	}


func is_point_in_bench(pos: Vector3) -> bool:
	if pos.x >= -GameConfig.RINK_HALF_WIDTH or pos.x < -GameConfig.RINK_HALF_WIDTH - 4.2:
		return false
	return (pos.z >= BLUE_BENCH_Z_MIN - 0.3 and pos.z <= BLUE_BENCH_Z_MAX + 0.3) or (pos.z >= CORAL_BENCH_Z_MIN - 0.3 and pos.z <= CORAL_BENCH_Z_MAX + 0.3)


func get_perimeter_status(world_pos: Vector3) -> Dictionary:
	var best_seg: Dictionary = {}
	var best_d2 := INF
	for seg in _perimeter_segments:
		var c: Vector3 = seg["center"]
		var dx := world_pos.x - c.x
		var dz := world_pos.z - c.z
		var d2 := dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_seg = seg
	if best_seg.is_empty():
		return {"pane_id": -1, "has_glass": true, "is_bench": false, "broken": false, "normal": Vector3.RIGHT, "board_point": world_pos, "dist": 99.0}

	var pane_id: int = int(best_seg["pane_id"])
	var is_bench: bool = bool(best_seg["is_bench"])
	var broken := false
	var has_glass := false
	if pane_id >= 0 and glass_panes.has(pane_id):
		var pane: Dictionary = glass_panes[pane_id]
		broken = bool(pane["broken"])
		has_glass = not broken
	return {
		"pane_id": pane_id,
		"has_glass": has_glass,
		"is_bench": is_bench,
		"broken": broken,
		"normal": best_seg["normal"],
		"board_point": best_seg["center"],
		"dist": sqrt(best_d2),
	}


func shatter_glass_pane(pane_id: int, impact_pos: Vector3 = Vector3.ZERO, impact_dir: Vector3 = Vector3.ZERO) -> bool:
	if not glass_panes.has(pane_id):
		return false
	var pane: Dictionary = glass_panes[pane_id]
	if bool(pane["broken"]):
		return false
	pane["broken"] = true

	var body: StaticBody3D = pane["body"]
	var col: CollisionShape3D = pane["col"]
	var mesh: MeshInstance3D = pane["mesh"]
	if mesh != null and is_instance_valid(mesh):
		mesh.visible = false
	if body != null and is_instance_valid(body):
		body.collision_layer = 0
	if col != null and is_instance_valid(col):
		col.set_deferred("disabled", true)

	var fx_pos := impact_pos if impact_pos != Vector3.ZERO else (pane["center"] as Vector3)
	var fx_dir := impact_dir.normalized() if impact_dir.length_squared() > 0.01 else (pane["normal"] as Vector3)
	_spawn_glass_shards(fx_pos, fx_dir)
	SoundSynth.play_sfx_3d("glass_shatter", fx_pos, 1.5, randf_range(0.94, 1.08), 44.0, 9.0)
	glass_shattered.emit(pane_id, fx_pos)
	return true


func restore_all_glass() -> int:
	var restored := 0
	for pane_id in glass_panes.keys():
		var pane: Dictionary = glass_panes[pane_id]
		if bool(pane["broken"]):
			pane["broken"] = false
			var body: StaticBody3D = pane["body"]
			var col: CollisionShape3D = pane["col"]
			var mesh: MeshInstance3D = pane["mesh"]
			if mesh != null and is_instance_valid(mesh):
				mesh.visible = true
			if body != null and is_instance_valid(body):
				body.collision_layer = 1
			if col != null and is_instance_valid(col):
				col.set_deferred("disabled", false)
			restored += 1
	return restored


func _spawn_glass_shards(pos: Vector3, dir: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var shards := GPUParticles3D.new()
	shards.one_shot = true
	shards.emitting = true
	shards.amount = 42
	shards.lifetime = 1.35
	shards.explosiveness = 0.96
	shards.position = pos

	var pm := ParticleProcessMaterial.new()
	pm.direction = (dir + Vector3(0.0, 0.35, 0.0)).normalized()
	pm.spread = 58.0
	pm.initial_velocity_min = 4.5
	pm.initial_velocity_max = 11.5
	pm.gravity = Vector3(0.0, -16.0, 0.0)
	pm.angular_velocity_min = -10.0
	pm.angular_velocity_max = 10.0
	pm.scale_min = 0.5
	pm.scale_max = 1.25
	shards.process_material = pm

	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.18, 0.14, 0.03)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.82, 0.95, 1.0, 0.72)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.roughness = 0.08
	smat.metallic = 0.2
	smesh.material = smat
	shards.draw_pass_1 = smesh
	add_child(shards)

	var cleanup := get_tree().create_timer(1.6)
	cleanup.timeout.connect(func() -> void:
		if is_instance_valid(shards):
			shards.queue_free()
	)


func _build_goal(defending_team: int, z_pos: float, face_dir_z: float) -> void:
	# face_dir_z = +1 means goal opens toward +Z (net extends into -Z)
	var goal_root := Node3D.new()
	goal_root.name = "Goal_%d" % defending_team
	goal_root.position = Vector3(0.0, 0.0, z_pos)
	add_child(goal_root)

	var gw := GameConfig.GOAL_HALF_WIDTH
	var gh := GameConfig.GOAL_HEIGHT
	var gd := GameConfig.GOAL_DEPTH
	var back_z := -face_dir_z * gd
	var post_r := 0.075

	var post_color := Color(1.0, 0.28, 0.42) if defending_team == 1 else Color(0.16, 0.68, 1.0)
	var post_mat := GameConfig.make_bubbly_material(post_color, 0.55, 0.16)
	var net_mat := StandardMaterial3D.new()
	net_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.42)
	net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	net_mat.roughness = 0.6

	# Metallic posts StaticBody3D (tagged "goal_post" for sweet DING SFX!)
	var posts_body := StaticBody3D.new()
	posts_body.name = "GoalPosts"
	posts_body.add_to_group("goal_post")
	posts_body.collision_layer = 1
	posts_body.collision_mask = 7
	var post_pmat := PhysicsMaterial.new()
	post_pmat.bounce = 0.85
	post_pmat.friction = 0.05
	posts_body.physics_material_override = post_pmat
	goal_root.add_child(posts_body)

	# Left & Right vertical posts
	for sx in [-1.0, 1.0]:
		var p_mesh := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = post_r
		cyl.bottom_radius = post_r
		cyl.height = gh
		p_mesh.mesh = cyl
		p_mesh.material_override = post_mat
		p_mesh.position = Vector3(sx * gw, gh * 0.5, 0.0)
		posts_body.add_child(p_mesh)

		var p_col := CollisionShape3D.new()
		var cshape := CylinderShape3D.new()
		cshape.radius = post_r
		cshape.height = gh
		p_col.shape = cshape
		p_col.position = Vector3(sx * gw, gh * 0.5, 0.0)
		posts_body.add_child(p_col)

	# Crossbar
	var bar_mesh := MeshInstance3D.new()
	var bar_cyl := CylinderMesh.new()
	bar_cyl.top_radius = post_r
	bar_cyl.bottom_radius = post_r
	bar_cyl.height = gw * 2.0 + post_r * 2.0
	bar_mesh.mesh = bar_cyl
	bar_mesh.material_override = post_mat
	bar_mesh.position = Vector3(0.0, gh, 0.0)
	bar_mesh.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	posts_body.add_child(bar_mesh)

	var bar_col := CollisionShape3D.new()
	var bshape := CylinderShape3D.new()
	bshape.radius = post_r
	bshape.height = gw * 2.0 + post_r * 2.0
	bar_col.shape = bshape
	bar_col.position = Vector3(0.0, gh, 0.0)
	bar_col.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	posts_body.add_child(bar_col)

	# Soft damped net enclosure (low bounce so pucks nestle into the net, thick outward colliders to stop tunneling!)
	var net_body := StaticBody3D.new()
	net_body.name = "GoalNet"
	net_body.collision_layer = 1
	net_body.collision_mask = 7
	var net_pmat := PhysicsMaterial.new()
	net_pmat.bounce = 0.12
	net_pmat.friction = 0.6
	net_body.physics_material_override = net_pmat
	goal_root.add_child(net_body)

	var net_col_thick := 0.55
	var back_out_z := back_z - face_dir_z * (net_col_thick * 0.5 - 0.06)
	var panels := [
		# [visual_size, visual_pos, col_size, col_pos]
		[Vector3(gw * 2.0, gh, 0.10), Vector3(0.0, gh * 0.5, back_z), Vector3(gw * 2.0 + net_col_thick, gh + net_col_thick * 0.5, net_col_thick), Vector3(0.0, gh * 0.5, back_out_z)],
		[Vector3(0.10, gh, gd), Vector3(-gw, gh * 0.5, back_z * 0.5), Vector3(net_col_thick, gh + net_col_thick * 0.5, gd + net_col_thick * 0.5), Vector3(-gw - (net_col_thick * 0.5 - 0.05), gh * 0.5, back_z * 0.5)],
		[Vector3(0.10, gh, gd), Vector3(gw, gh * 0.5, back_z * 0.5), Vector3(net_col_thick, gh + net_col_thick * 0.5, gd + net_col_thick * 0.5), Vector3(gw + (net_col_thick * 0.5 - 0.05), gh * 0.5, back_z * 0.5)],
		[Vector3(gw * 2.0, 0.10, gd), Vector3(0.0, gh, back_z * 0.5), Vector3(gw * 2.0 + net_col_thick, net_col_thick, gd + net_col_thick * 0.5), Vector3(0.0, gh + (net_col_thick * 0.5 - 0.05), back_z * 0.5)],
	]
	for panel in panels:
		var vis_sz: Vector3 = panel[0]
		var vis_pos: Vector3 = panel[1]
		var col_sz: Vector3 = panel[2]
		var col_pos: Vector3 = panel[3]
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = col_sz
		col.shape = bs
		col.position = col_pos
		net_body.add_child(col)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = vis_sz
		mi.mesh = bm
		mi.material_override = net_mat
		mi.position = vis_pos
		net_body.add_child(mi)

	# Bubbly Goal Beacon Light above crossbar
	var light_mesh := MeshInstance3D.new()
	var lsphere := SphereMesh.new()
	lsphere.radius = 0.24
	lsphere.height = 0.42
	light_mesh.mesh = lsphere
	light_mesh.material_override = GameConfig.make_bubbly_material(Color(1.0, 0.22, 0.34), 0.7, 0.15, 0.0)
	light_mesh.position = Vector3(0.0, gh + 0.34, back_z * 0.35)
	goal_root.add_child(light_mesh)
	goal_lights.append(light_mesh)

	# Goal Detection Area3D (strictly inside the goal mouth behind the goal line)
	var area := Area3D.new()
	area.name = "GoalTrigger_%d" % defending_team
	area.collision_layer = 0
	area.collision_mask = 4 # Puck layer = 4 (bit 3)
	area.monitoring = true
	var acol := CollisionShape3D.new()
	var abox := BoxShape3D.new()
	abox.size = Vector3(gw * 1.84, gh * 0.9, gd * 0.75)
	acol.shape = abox
	acol.position = Vector3(0.0, gh * 0.45, back_z * 0.56)
	area.add_child(acol)
	var scoring_team := GameConfig.TEAM_CORAL if defending_team == GameConfig.TEAM_BLUE else GameConfig.TEAM_BLUE
	area.body_entered.connect(func(body: Node3D) -> void:
		if body.is_in_group("puck"):
			goal_entered.emit(scoring_team)
	)
	goal_root.add_child(area)


func _build_stands_and_spectators() -> void:
	var stands := Node3D.new()
	stands.name = "PastelStands"
	add_child(stands)

	var tier_colors := [
		Color(0.80, 0.68, 0.46),
		Color(0.52, 0.70, 0.84),
		Color(0.82, 0.58, 0.68),
	]

	var stand_len := GameConfig.RINK_HALF_LENGTH * 1.6
	var spec_count := 12
	var spec_span := GameConfig.RINK_HALF_LENGTH * 0.72

	# Share meshes & materials across all 72 stand spectators and tier benches to cut allocations & state switches!
	if _shared_spectator_mesh == null:
		_shared_spectator_mesh = CapsuleMesh.new()
		_shared_spectator_mesh.radius = 0.34
		_shared_spectator_mesh.height = 0.92
	var shared_bench_mesh := BoxMesh.new()
	shared_bench_mesh.size = Vector3(2.4, 0.85, stand_len)
	var tier_mats: Array[Material] = []
	for tc in tier_colors:
		tier_mats.append(GameConfig.make_bubbly_material(tc, 0.2, 0.55))
	var spec_palette_mats: Array[Material] = []
	for pc in GameConfig.AVATAR_ACCESSORY_PALETTE:
		spec_palette_mats.append(GameConfig.make_bubbly_material(pc, 0.35, 0.35))
	var spec_blue_mat := GameConfig.make_bubbly_material(GameConfig.TEAM_COLORS[0], 0.35, 0.35)
	var spec_coral_mat := GameConfig.make_bubbly_material(GameConfig.TEAM_COLORS[1], 0.35, 0.35)

	var stands_col_body := StaticBody3D.new()
	stands_col_body.name = "StandsColliders"
	stands_col_body.collision_layer = 1
	stands_col_body.collision_mask = 7
	var stands_pmat := PhysicsMaterial.new()
	stands_pmat.friction = 0.30
	stands_pmat.bounce = 0.38
	stands_col_body.physics_material_override = stands_pmat
	stands.add_child(stands_col_body)

	for side in [-1.0, 1.0]:
		var bench_offset := 2.6 if side < 0.0 else 0.0
		var team_fan_mat := spec_blue_mat if side < 0.0 else spec_coral_mat
		for tier in range(3):
			var bench := MeshInstance3D.new()
			bench.mesh = shared_bench_mesh
			bench.material_override = tier_mats[tier]
			bench.position = Vector3(side * (GameConfig.RINK_HALF_WIDTH + 3.4 + bench_offset + float(tier) * 2.2), 0.5 + float(tier) * 0.95, 0.0)
			stands.add_child(bench)

			var b_col := CollisionShape3D.new()
			var b_cbox := BoxShape3D.new()
			b_cbox.size = Vector3(2.4, 0.85, stand_len)
			b_col.shape = b_cbox
			b_col.position = bench.position
			stands_col_body.add_child(b_col)

			# Cute cheering bean spectators along each tier
			for k in range(spec_count):
				var spec := Node3D.new()
				var z := lerpf(-spec_span, spec_span, float(k) / float(spec_count - 1)) + randf_range(-0.6, 0.6)
				var base_y := 1.45 + float(tier) * 0.95
				spec.position = Vector3(bench.position.x - side * 0.1, base_y, z)
				var body := MeshInstance3D.new()
				body.mesh = _shared_spectator_mesh
				body.material_override = team_fan_mat if (k % 3 == 0) else spec_palette_mats[(k + tier * 2) % spec_palette_mats.size()]
				spec.add_child(body)
				stands.add_child(spec)
				spectator_nodes.append(spec)
				_spectator_base_y.append(base_y)


func _build_wooden_scoreboards() -> void:
	# Vintage handcrafted wooden scoreboards with flip-cards mounted on BOTH end walls above the glass!
	_scoreboard_boards.clear()

	var mat_oak := GameConfig.make_bubbly_material(Color(0.50, 0.32, 0.18), 0.18, 0.52)
	var mat_walnut := GameConfig.make_bubbly_material(Color(0.32, 0.19, 0.10), 0.20, 0.46)
	var mat_card := GameConfig.make_bubbly_material(Color(0.97, 0.95, 0.88), 0.18, 0.40)
	var mat_card_stack := GameConfig.make_bubbly_material(Color(0.84, 0.80, 0.72), 0.12, 0.55)
	var mat_ring := GameConfig.make_bubbly_material(Color(0.76, 0.80, 0.86), 0.65, 0.20)
	var mat_clock_bg := GameConfig.make_bubbly_material(Color(0.14, 0.16, 0.20), 0.18, 0.38)
	var mat_blue_plate := GameConfig.make_bubbly_material(GameConfig.TEAM_COLORS[0].darkened(0.08), 0.28, 0.36)
	var mat_coral_plate := GameConfig.make_bubbly_material(GameConfig.TEAM_COLORS[1].darkened(0.08), 0.28, 0.36)

	var end_z := 40.35
	for side_z in [-1.0, 1.0]:
		var board := Node3D.new()
		board.name = "WoodenScoreboard_%s" % ("North" if side_z < 0.0 else "South")
		board.position = Vector3(0.0, 7.1, side_z * end_z)
		# Face inward toward center ice (+Z on -Z wall, -Z on +Z wall)
		board.rotation.y = 0.0 if side_z < 0.0 else PI
		add_child(board)

		# Main wooden backboard
		var back := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(9.4, 3.8, 0.32)
		back.mesh = bm
		back.material_override = mat_oak
		board.add_child(back)

		# Raised dark walnut border rails around wooden scoreboard
		for sy in [-1.0, 1.0]:
			var htrim := MeshInstance3D.new()
			var htm := BoxMesh.new()
			htm.size = Vector3(9.75, 0.26, 0.44)
			htrim.mesh = htm
			htrim.material_override = mat_walnut
			htrim.position = Vector3(0.0, sy * 1.88, 0.04)
			board.add_child(htrim)
		for sx in [-1.0, 1.0]:
			var vtrim := MeshInstance3D.new()
			var vtm := BoxMesh.new()
			vtm.size = Vector3(0.26, 3.95, 0.44)
			vtrim.mesh = vtm
			vtrim.material_override = mat_walnut
			vtrim.position = Vector3(sx * 4.74, 0.0, 0.04)
			board.add_child(vtrim)

		# Top wooden arch plaque ("PUCK POP ARENA")
		var header_bar := MeshInstance3D.new()
		var hbm := BoxMesh.new()
		hbm.size = Vector3(5.2, 0.62, 0.36)
		header_bar.mesh = hbm
		header_bar.material_override = mat_walnut
		header_bar.position = Vector3(0.0, 2.26, 0.02)
		board.add_child(header_bar)

		var arena_title := Label3D.new()
		arena_title.text = "PUCK POP ARENA"
		arena_title.font_size = 56
		arena_title.modulate = Color(0.98, 0.90, 0.68)
		arena_title.outline_size = 6
		arena_title.outline_modulate = Color(0.18, 0.10, 0.05)
		arena_title.position = Vector3(0.0, 2.26, 0.24)
		board.add_child(arena_title)

		# Center clock window
		var clk_box := MeshInstance3D.new()
		var cbm := BoxMesh.new()
		cbm.size = Vector3(2.8, 1.25, 0.14)
		clk_box.mesh = cbm
		clk_box.material_override = mat_clock_bg
		clk_box.position = Vector3(0.0, 0.15, 0.18)
		board.add_child(clk_box)

		var clk_hdr := Label3D.new()
		clk_hdr.text = "TIME"
		clk_hdr.font_size = 38
		clk_hdr.modulate = Color(0.92, 0.84, 0.68)
		clk_hdr.outline_size = 4
		clk_hdr.outline_modulate = Color(0.20, 0.12, 0.06)
		clk_hdr.position = Vector3(0.0, 1.12, 0.22)
		board.add_child(clk_hdr)

		var clock_lbl := Label3D.new()
		clock_lbl.text = "04:00"
		clock_lbl.font_size = 86
		clock_lbl.modulate = Color(1.0, 0.86, 0.36)
		clock_lbl.outline_size = 8
		clock_lbl.outline_modulate = Color(0.10, 0.08, 0.05)
		clock_lbl.position = Vector3(0.0, 0.15, 0.28)
		board.add_child(clock_lbl)

		# Build left (Blue) and right (Peach) flip-card score assemblies!
		var blue_slot := _build_flipcard_slot(board, -3.0, "BLUE", mat_blue_plate, mat_card, mat_card_stack, mat_ring, Color(0.10, 0.42, 0.72))
		var coral_slot := _build_flipcard_slot(board, 3.0, "PEACH", mat_coral_plate, mat_card, mat_card_stack, mat_ring, Color(0.76, 0.20, 0.32))

		_scoreboard_boards.append({
			"node": board,
			"blue_lbl": blue_slot["score_lbl"],
			"blue_flipper": blue_slot["flipper"],
			"blue_flip_lbl": blue_slot["flip_lbl"],
			"blue_flip": 0.0,
			"coral_lbl": coral_slot["score_lbl"],
			"coral_flipper": coral_slot["flipper"],
			"coral_flip_lbl": coral_slot["flip_lbl"],
			"coral_flip": 0.0,
			"clock_lbl": clock_lbl,
		})

		if side_z > 0.0:
			jumbotron_score_label = blue_slot["score_lbl"]
			jumbotron_clock_label = clock_lbl


func _build_flipcard_slot(
	parent: Node3D,
	x_pos: float,
	team_label: String,
	plate_mat: Material,
	card_mat: Material,
	stack_mat: Material,
	ring_mat: Material,
	ink_col: Color
) -> Dictionary:
	# Painted wooden team nameplate above the flip-card
	var plate := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(2.25, 0.56, 0.12)
	plate.mesh = pm
	plate.material_override = plate_mat
	plate.position = Vector3(x_pos, 1.26, 0.18)
	parent.add_child(plate)

	var t_lbl := Label3D.new()
	t_lbl.text = team_label
	t_lbl.font_size = 54
	t_lbl.modulate = Color.WHITE
	t_lbl.outline_size = 6
	t_lbl.outline_modulate = Color(0.10, 0.14, 0.22)
	t_lbl.position = Vector3(x_pos, 1.26, 0.27)
	parent.add_child(t_lbl)

	# Stack of remaining flip-cards behind the current front card
	var stack := MeshInstance3D.new()
	var stm := BoxMesh.new()
	stm.size = Vector3(1.92, 2.18, 0.14)
	stack.mesh = stm
	stack.material_override = stack_mat
	stack.position = Vector3(x_pos, -0.32, 0.19)
	parent.add_child(stack)

	# Current front cream flip-card
	var front_card := MeshInstance3D.new()
	var fcm := BoxMesh.new()
	fcm.size = Vector3(1.88, 2.14, 0.04)
	front_card.mesh = fcm
	front_card.material_override = card_mat
	front_card.position = Vector3(x_pos, -0.32, 0.28)
	parent.add_child(front_card)

	var score_lbl := Label3D.new()
	score_lbl.text = "0"
	score_lbl.font_size = 210
	score_lbl.modulate = ink_col
	score_lbl.outline_size = 8
	score_lbl.outline_modulate = Color(0.95, 0.92, 0.85)
	score_lbl.position = Vector3(x_pos, -0.34, 0.33)
	parent.add_child(score_lbl)

	# Two shiny metal binder rings holding the flip-card at top edge
	var ring_y := 0.78
	for rx in [-0.52, 0.52]:
		var ring := MeshInstance3D.new()
		var rm := TorusMesh.new()
		rm.inner_radius = 0.075
		rm.outer_radius = 0.115
		ring.mesh = rm
		ring.material_override = ring_mat
		ring.position = Vector3(x_pos + rx, ring_y, 0.26)
		ring.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		parent.add_child(ring)

	# Animated top flipping card pivoted right at the top binder rings!
	var flipper := Node3D.new()
	flipper.position = Vector3(x_pos, ring_y, 0.31)
	flipper.visible = false
	parent.add_child(flipper)

	var flip_card := MeshInstance3D.new()
	var flm := BoxMesh.new()
	flm.size = Vector3(1.88, 2.14, 0.03)
	flip_card.mesh = flm
	flip_card.material_override = card_mat
	flip_card.position = Vector3(0.0, -1.10, 0.0)
	flipper.add_child(flip_card)

	var flip_lbl := Label3D.new()
	flip_lbl.text = "0"
	flip_lbl.font_size = 210
	flip_lbl.modulate = ink_col
	flip_lbl.outline_size = 8
	flip_lbl.outline_modulate = Color(0.95, 0.92, 0.85)
	flip_lbl.position = Vector3(0.0, -1.12, 0.03)
	flipper.add_child(flip_lbl)

	return {
		"score_lbl": score_lbl,
		"flipper": flipper,
		"flip_lbl": flip_lbl,
	}


func _build_confetti_emitter() -> void:
	_confetti_burst = GPUParticles3D.new()
	_confetti_burst.name = "GoalConfetti"
	_confetti_burst.emitting = false
	_confetti_burst.one_shot = true
	_confetti_burst.amount = 90
	_confetti_burst.lifetime = 2.2
	_confetti_burst.explosiveness = 0.92

	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0.0, 1.0, 0.0)
	pmat.spread = 65.0
	pmat.initial_velocity_min = 6.5
	pmat.initial_velocity_max = 13.5
	pmat.gravity = Vector3(0.0, -9.8, 0.0)
	pmat.scale_min = 0.6
	pmat.scale_max = 1.3
	pmat.color = Color(1.0, 0.88, 0.32)
	_confetti_burst.process_material = pmat

	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.22, 0.22, 0.06)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.82, 0.28)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.65, 0.3)
	m.emission_energy_multiplier = 0.7
	mesh.material = m
	_confetti_burst.draw_pass_1 = mesh
	add_child(_confetti_burst)
