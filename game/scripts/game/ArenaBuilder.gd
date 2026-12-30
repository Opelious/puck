extends Node3D
class_name ArenaBuilder

signal goal_entered(scoring_team: int)

var jumbotron_score_label: Label3D
var jumbotron_clock_label: Label3D
var goal_lights: Array[MeshInstance3D] = []
var spectator_nodes: Array[Node3D] = []
var cloud_nodes: Array[Node3D] = []
var _goal_flash_timer: float = 0.0
var _flashing_goal_idx: int = -1
var _confetti_burst: GPUParticles3D
var _celebration_timer: float = 0.0


func _ready() -> void:
	_build_sky_and_lights()
	_build_ice_floor()
	_build_rounded_boards()
	_build_goal(0, -GameConfig.GOAL_LINE_Z, 1.0) # Blue defends -Z, Coral scores here!
	_build_goal(1, GameConfig.GOAL_LINE_Z, -1.0) # Coral defends +Z, Blue scores here!
	_build_stands_and_spectators()
	_build_jumbotron()
	_build_clouds()
	_build_confetti_emitter()


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001

	# Drift fluffy pastel clouds
	for i in range(cloud_nodes.size()):
		var c := cloud_nodes[i]
		c.position.x += delta * (0.45 + float(i % 3) * 0.18)
		if c.position.x > 55.0:
			c.position.x = -55.0

	# Bobbing bubbly bean spectators (extra excited during goal celebrations!)
	var excited := _celebration_timer > 0.0
	if _celebration_timer > 0.0:
		_celebration_timer = maxf(0.0, _celebration_timer - delta)
	for i in range(spectator_nodes.size()):
		var s := spectator_nodes[i]
		var base_y: float = float(s.get_meta("base_y", s.position.y))
		var freq := 10.5 if excited else 2.6
		var amp := 0.42 if excited else 0.09
		s.position.y = base_y + absf(sin(t * freq + float(i) * 0.85)) * amp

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


func update_jumbotron(blue_score: int, coral_score: int, clock_text: String) -> void:
	if jumbotron_score_label != null:
		jumbotron_score_label.text = "%d   -   %d" % [blue_score, coral_score]
	if jumbotron_clock_label != null:
		jumbotron_clock_label.text = clock_text


func trigger_goal_celebration(scoring_team: int, goal_pos: Vector3) -> void:
	_goal_flash_timer = 3.2
	_celebration_timer = 3.4
	_flashing_goal_idx = 1 if scoring_team == GameConfig.TEAM_BLUE else 0
	if _confetti_burst != null:
		_confetti_burst.global_position = goal_pos + Vector3(0.0, 2.2, 0.0)
		_confetti_burst.restart()
		_confetti_burst.emitting = true


func _build_sky_and_lights() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.68, 1.0)
	sky_mat.sky_horizon_color = Color(0.76, 0.94, 1.0)
	sky_mat.ground_bottom_color = Color(0.62, 0.88, 0.98)
	sky_mat.ground_horizon_color = Color(0.84, 0.96, 1.0)
	sky_mat.sun_angle_max = 26.0
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.12

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(1.0, 0.98, 0.92)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	sun.rotation_degrees = Vector3(-52.0, 32.0, 0.0)
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "BounceFill"
	fill.light_color = Color(0.66, 0.88, 1.0)
	fill.light_energy = 0.42
	fill.rotation_degrees = Vector3(-28.0, -145.0, 0.0)
	add_child(fill)


func _build_ice_floor() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.name = "IceFloor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 7
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.04
	pmat.bounce = 0.12
	floor_body.physics_material_override = pmat
	add_child(floor_body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(GameConfig.RINK_HALF_WIDTH * 2.0 + 4.0, 1.0, GameConfig.RINK_HALF_LENGTH * 2.0 + 4.0)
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
	mesh_inst.material_override = shader_mat
	floor_body.add_child(mesh_inst)

	# Outer colourful candy apron surround outside the rink
	var apron := MeshInstance3D.new()
	var apron_mesh := PlaneMesh.new()
	apron_mesh.size = Vector2(120.0, 120.0)
	apron.mesh = apron_mesh
	apron.position = Vector3(0.0, -0.06, 0.0)
	apron.material_override = GameConfig.make_bubbly_material(Color(0.36, 0.86, 0.72), 0.2, 0.55)
	add_child(apron)


func _build_rounded_boards() -> void:
	var boards_root := StaticBody3D.new()
	boards_root.name = "RinkBoards"
	boards_root.add_to_group("rink_boards")
	boards_root.collision_layer = 1
	boards_root.collision_mask = 7
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.08
	pmat.bounce = 0.74
	boards_root.physics_material_override = pmat
	add_child(boards_root)

	# Generate smooth rounded rectangle perimeter points (clockwise)
	var hw := GameConfig.RINK_HALF_WIDTH
	var hl := GameConfig.RINK_HALF_LENGTH
	var r := GameConfig.RINK_CORNER_RADIUS
	var pts: Array[Vector2] = []
	var arc_steps := 10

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
			pts.append(center + Vector2(cos(a), sin(a)) * r)

	var mat_white := GameConfig.make_bubbly_material(Color(0.97, 0.99, 1.0), 0.35, 0.25)
	var mat_yellow := GameConfig.make_bubbly_material(Color(1.0, 0.86, 0.24), 0.45, 0.22)
	var mat_rail := GameConfig.make_bubbly_material(Color(0.24, 0.76, 1.0), 0.55, 0.18)
	var mat_glass := StandardMaterial3D.new()
	mat_glass.albedo_color = Color(0.84, 0.96, 1.0, 0.17)
	mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_glass.roughness = 0.08
	mat_glass.metallic = 0.1

	var board_h := 1.18
	var glass_h := 2.4
	var wall_thick := 0.42

	for i in range(pts.size()):
		var p0 := pts[i]
		var p1 := pts[(i + 1) % pts.size()]
		var seg := p1 - p0
		var seg_len := seg.length()
		if seg_len < 0.05:
			continue
		var mid := (p0 + p1) * 0.5
		var tangent := seg / seg_len
		# Outward normal for clockwise loop
		var normal := Vector2(tangent.y, -tangent.x).normalized()
		# Ensure normal points outward from center
		if normal.dot(mid) < 0.0:
			normal = -normal

		var yaw := atan2(tangent.x, tangent.y)
		var seg_pos := Vector3(mid.x + normal.x * (wall_thick * 0.5), 0.0, mid.y + normal.y * (wall_thick * 0.5))

		# Tall physics collider (board + glass + high invisible safety barrier)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(wall_thick, 7.5, seg_len + 0.14)
		col.shape = box
		col.position = seg_pos + Vector3(0.0, 3.75, 0.0)
		col.rotation = Vector3(0.0, yaw, 0.0)
		boards_root.add_child(col)

		# White dasher body
		var dasher := MeshInstance3D.new()
		var dmesh := BoxMesh.new()
		dmesh.size = Vector3(wall_thick, board_h, seg_len + 0.06)
		dasher.mesh = dmesh
		dasher.material_override = mat_white
		dasher.position = seg_pos + Vector3(0.0, board_h * 0.5, 0.0)
		dasher.rotation = Vector3(0.0, yaw, 0.0)
		boards_root.add_child(dasher)

		# Yellow bubbly kickplate
		var kick := MeshInstance3D.new()
		var kmesh := BoxMesh.new()
		kmesh.size = Vector3(wall_thick + 0.04, 0.22, seg_len + 0.06)
		kick.mesh = kmesh
		kick.material_override = mat_yellow
		kick.position = seg_pos + Vector3(0.0, 0.11, 0.0)
		kick.rotation = Vector3(0.0, yaw, 0.0)
		boards_root.add_child(kick)

		# Sky-blue glossy top rail
		var rail := MeshInstance3D.new()
		var rmesh := BoxMesh.new()
		rmesh.size = Vector3(wall_thick + 0.10, 0.14, seg_len + 0.08)
		rail.mesh = rmesh
		rail.material_override = mat_rail
		rail.position = seg_pos + Vector3(0.0, board_h + 0.05, 0.0)
		rail.rotation = Vector3(0.0, yaw, 0.0)
		boards_root.add_child(rail)

		# Translucent plexiglass
		var glass := MeshInstance3D.new()
		var gmesh := BoxMesh.new()
		gmesh.size = Vector3(0.06, glass_h, seg_len + 0.04)
		glass.mesh = gmesh
		glass.material_override = mat_glass
		glass.position = Vector3(mid.x + normal.x * 0.18, board_h + glass_h * 0.5 + 0.1, mid.y + normal.y * 0.18)
		glass.rotation = Vector3(0.0, yaw, 0.0)
		boards_root.add_child(glass)

	# Invisible ceiling lid so ultra-lofted pucks bounce back down cleanly
	var ceil_col := CollisionShape3D.new()
	var ceil_box := BoxShape3D.new()
	ceil_box.size = Vector3(hw * 2.2, 0.5, hl * 2.2)
	ceil_col.shape = ceil_box
	ceil_col.position = Vector3(0.0, 7.6, 0.0)
	boards_root.add_child(ceil_col)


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

	# Soft damped net enclosure (low bounce so pucks nestle into the net!)
	var net_body := StaticBody3D.new()
	net_body.name = "GoalNet"
	net_body.collision_layer = 1
	net_body.collision_mask = 7
	var net_pmat := PhysicsMaterial.new()
	net_pmat.bounce = 0.12
	net_pmat.friction = 0.6
	net_body.physics_material_override = net_pmat
	goal_root.add_child(net_body)

	var panels := [
		# [size, pos]
		[Vector3(gw * 2.0, gh, 0.12), Vector3(0.0, gh * 0.5, back_z)], # Back
		[Vector3(0.12, gh, gd), Vector3(-gw, gh * 0.5, back_z * 0.5)], # Left side
		[Vector3(0.12, gh, gd), Vector3(gw, gh * 0.5, back_z * 0.5)],  # Right side
		[Vector3(gw * 2.0, 0.12, gd), Vector3(0.0, gh, back_z * 0.5)], # Top roof
	]
	for panel in panels:
		var sz: Vector3 = panel[0]
		var pos: Vector3 = panel[1]
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		col.shape = bs
		col.position = pos
		net_body.add_child(col)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		mi.material_override = net_mat
		mi.position = pos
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
		Color(0.99, 0.88, 0.62),
		Color(0.75, 0.92, 1.0),
		Color(1.0, 0.78, 0.88),
	]

	for side in [-1.0, 1.0]:
		for tier in range(3):
			var bench := MeshInstance3D.new()
			var bmesh := BoxMesh.new()
			bmesh.size = Vector3(2.2, 0.85, 34.0)
			bench.mesh = bmesh
			bench.material_override = GameConfig.make_bubbly_material(tier_colors[tier], 0.3, 0.45)
			bench.position = Vector3(side * (GameConfig.RINK_HALF_WIDTH + 3.2 + float(tier) * 2.1), 0.5 + float(tier) * 0.95, 0.0)
			stands.add_child(bench)

			# Cute cheering bean spectators along each tier
			for k in range(8):
				var spec := Node3D.new()
				var z := lerpf(-14.0, 14.0, float(k) / 7.0) + randf_range(-0.6, 0.6)
				var base_y := 1.45 + float(tier) * 0.95
				spec.position = Vector3(bench.position.x - side * 0.1, base_y, z)
				spec.set_meta("base_y", base_y)
				var body := MeshInstance3D.new()
				var cap := CapsuleMesh.new()
				cap.radius = 0.34
				cap.height = 0.92
				body.mesh = cap
				var col: Color = GameConfig.AVATAR_ACCESSORY_PALETTE[(k + tier * 2) % GameConfig.AVATAR_ACCESSORY_PALETTE.size()]
				if k % 3 == 0:
					col = GameConfig.TEAM_COLORS[0] if side < 0.0 else GameConfig.TEAM_COLORS[1]
				body.material_override = GameConfig.make_bubbly_material(col, 0.55, 0.25)
				spec.add_child(body)
				stands.add_child(spec)
				spectator_nodes.append(spec)


func _build_jumbotron() -> void:
	var jumbo := Node3D.new()
	jumbo.name = "Jumbotron"
	jumbo.position = Vector3(0.0, 9.8, 0.0)
	add_child(jumbo)

	var frame := MeshInstance3D.new()
	var fbox := BoxMesh.new()
	fbox.size = Vector3(7.2, 2.8, 3.8)
	frame.mesh = fbox
	frame.material_override = GameConfig.make_bubbly_material(Color(0.14, 0.2, 0.34), 0.4, 0.22)
	jumbo.add_child(frame)

	for side in [-1.0, 1.0]:
		var score_lbl := Label3D.new()
		score_lbl.text = "0   -   0"
		score_lbl.font_size = 128
		score_lbl.modulate = Color(1.0, 0.96, 0.48)
		score_lbl.outline_size = 14
		score_lbl.outline_modulate = Color(0.08, 0.14, 0.24)
		score_lbl.position = Vector3(0.0, 0.32, side * 1.96)
		score_lbl.rotation_degrees = Vector3(0.0, 0.0 if side > 0.0 else 180.0, 0.0)
		jumbo.add_child(score_lbl)
		if side > 0.0:
			jumbotron_score_label = score_lbl

		var clock_lbl := Label3D.new()
		clock_lbl.text = "04:00"
		clock_lbl.font_size = 76
		clock_lbl.modulate = Color(0.64, 0.96, 1.0)
		clock_lbl.outline_size = 10
		clock_lbl.outline_modulate = Color(0.08, 0.14, 0.24)
		clock_lbl.position = Vector3(0.0, -0.68, side * 1.96)
		clock_lbl.rotation_degrees = Vector3(0.0, 0.0 if side > 0.0 else 180.0, 0.0)
		jumbo.add_child(clock_lbl)
		if side > 0.0:
			jumbotron_clock_label = clock_lbl


func _build_clouds() -> void:
	var cloud_mat := GameConfig.make_bubbly_material(Color(1.0, 1.0, 1.0), 0.25, 0.75)
	for i in range(10):
		var cloud := Node3D.new()
		cloud.position = Vector3(randf_range(-48.0, 48.0), randf_range(15.0, 24.0), randf_range(-42.0, 42.0))
		for puff in range(3):
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = randf_range(1.8, 3.0)
			sm.height = sm.radius * 1.3
			mi.mesh = sm
			mi.material_override = cloud_mat
			mi.position = Vector3(float(puff - 1) * 2.2, randf_range(-0.3, 0.4), randf_range(-0.6, 0.6))
			cloud.add_child(mi)
		add_child(cloud)
		cloud_nodes.append(cloud)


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
