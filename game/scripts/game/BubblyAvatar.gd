extends Node3D
class_name BubblyAvatar

var body_pivot: Node3D
var head_group: Node3D
var torso_mesh: MeshInstance3D
var name_label: Label3D
var penalty_label: Label3D
var sweat_particles: GPUParticles3D = null
var _pupils: Array[MeshInstance3D] = []
var _angry_brows: Array[MeshInstance3D] = []
var _squash_scale: Vector3 = Vector3.ONE
var _squash_vel: Vector3 = Vector3.ZERO
var _is_first_person: bool = false
var _is_goalie: bool = false
var _base_angry_brows: bool = false
var _last_penalty_text: String = ""
var _last_penalty_angry: bool = false
var _celly_fist_mesh: MeshInstance3D = null
var _celly_sparks: GPUParticles3D = null


func setup(display_name: String, team: int, color_index: int = 0, is_goalie: bool = false, style_opts: Dictionary = {}) -> void:
	_is_goalie = is_goalie
	_base_angry_brows = bool(style_opts.get("angry_brows", false))
	var jersey_num := int(style_opts.get("jersey_num", 0))
	var accessory := int(style_opts.get("accessory", 1))
	var width_scale := clampf(float(style_opts.get("body_width", 1.0)), 0.88, 1.18)
	for c in get_children():
		c.queue_free()
	_pupils.clear()
	_angry_brows.clear()

	body_pivot = Node3D.new()
	body_pivot.name = "BodyPivot"
	add_child(body_pivot)

	var team_col := GameConfig.get_team_color(team)
	var accent_col := GameConfig.get_team_accent(team)
	var helmet_col: Color = GameConfig.AVATAR_ACCESSORY_PALETTE[color_index % GameConfig.AVATAR_ACCESSORY_PALETTE.size()]
	if is_goalie:
		helmet_col = Color(1.0, 0.96, 0.98)

	var body_mat := GameConfig.make_bubbly_material(team_col, 0.55, 0.22)
	var stripe_mat := GameConfig.make_bubbly_material(accent_col, 0.5, 0.2)
	var helmet_mat := GameConfig.make_bubbly_material(helmet_col, 0.65, 0.16)
	var white_mat := GameConfig.make_bubbly_material(Color(1.0, 1.0, 1.0), 0.35, 0.18)
	var dark_mat := GameConfig.make_bubbly_material(Color(0.1, 0.14, 0.22), 0.4, 0.12)
	var skate_mat := GameConfig.make_bubbly_material(Color(0.84, 0.92, 1.0), 0.7, 0.12)

	# Adorable rounded bean torso (subtle silhouette width flair per bot archetype!)
	torso_mesh = MeshInstance3D.new()
	var bean := CapsuleMesh.new()
	bean.radius = (0.52 if is_goalie else 0.42) * width_scale
	bean.height = 1.48 if is_goalie else 1.42
	torso_mesh.mesh = bean
	torso_mesh.material_override = body_mat
	torso_mesh.position = Vector3(0.0, 0.92, 0.0)
	body_pivot.add_child(torso_mesh)

	# Jersey stripe ring
	var stripe := MeshInstance3D.new()
	var scyl := CylinderMesh.new()
	scyl.top_radius = bean.radius + 0.018
	scyl.bottom_radius = bean.radius + 0.018
	scyl.height = 0.24
	stripe.mesh = scyl
	stripe.material_override = stripe_mat
	stripe.position = Vector3(0.0, 0.88, 0.0)
	body_pivot.add_child(stripe)

	# Front & Back Jersey Number!
	if jersey_num > 0:
		for side_z in [-1.0, 1.0]:
			var num_lbl := Label3D.new()
			num_lbl.name = "JerseyNum_%s" % ("Front" if side_z < 0.0 else "Back")
			num_lbl.text = str(jersey_num)
			num_lbl.font_size = 54
			num_lbl.modulate = Color.WHITE
			num_lbl.outline_size = 12
			num_lbl.outline_modulate = team_col.darkened(0.55)
			num_lbl.position = Vector3(0.0, 0.92, side_z * (bean.radius + 0.032))
			if side_z < 0.0:
				num_lbl.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			body_pivot.add_child(num_lbl)

	# Chunky goalie leg pads for goalie bots!
	if is_goalie:
		for sx in [-1.0, 1.0]:
			var pad := MeshInstance3D.new()
			var pbox := BoxMesh.new()
			pbox.size = Vector3(0.32, 0.68, 0.26)
			pad.mesh = pbox
			pad.material_override = white_mat
			pad.position = Vector3(sx * 0.34, 0.36, -0.28)
			body_pivot.add_child(pad)

	# Little skate boots & blades
	for sx in [-1.0, 1.0]:
		var boot := MeshInstance3D.new()
		var bmesh := CapsuleMesh.new()
		bmesh.radius = 0.12
		bmesh.height = 0.34
		boot.mesh = bmesh
		boot.material_override = dark_mat
		boot.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		boot.position = Vector3(sx * 0.22, 0.14, -0.06)
		body_pivot.add_child(boot)

		var blade := MeshInstance3D.new()
		var blmesh := BoxMesh.new()
		blmesh.size = Vector3(0.04, 0.06, 0.42)
		blade.mesh = blmesh
		blade.material_override = skate_mat
		blade.position = Vector3(sx * 0.22, 0.04, -0.06)
		body_pivot.add_child(blade)

	# Head group (hidden in first-person view for the local player)
	head_group = Node3D.new()
	head_group.name = "HeadGroup"
	head_group.position = Vector3(0.0, 1.48, 0.0)
	body_pivot.add_child(head_group)

	# Chunky rounded hockey helmet dome
	var helmet := MeshInstance3D.new()
	var hsphere := SphereMesh.new()
	hsphere.radius = 0.45 if is_goalie else 0.41
	hsphere.height = 0.68
	helmet.mesh = hsphere
	helmet.material_override = helmet_mat
	helmet.position = Vector3(0.0, 0.15, 0.02)
	head_group.add_child(helmet)

	# Headgear Accessory (0=Classic, 1=Clear Visor, 2=Gold Sniper Visor, 3=Cozy Beanie, 4=Dark-Red Enforcer Visor, 5=Defensive Cage)
	if accessory == 3 and not is_goalie:
		# Cozy knit beanie puffball on top of helmet dome!
		var beanie_rim := MeshInstance3D.new()
		var br_mesh := TorusMesh.new()
		br_mesh.inner_radius = 0.34
		br_mesh.outer_radius = 0.45
		beanie_rim.mesh = br_mesh
		beanie_rim.material_override = stripe_mat
		beanie_rim.position = Vector3(0.0, 0.24, 0.02)
		head_group.add_child(beanie_rim)

		var pom := MeshInstance3D.new()
		pom.name = "BeaniePom"
		var pm := SphereMesh.new()
		pm.radius = 0.14
		pm.height = 0.28
		pom.mesh = pm
		pom.material_override = white_mat
		pom.position = Vector3(0.0, 0.56, 0.04)
		head_group.add_child(pom)
	elif accessory == 5 or is_goalie:
		# Protective dark metallic goalie / defensive cage bars
		var cage := MeshInstance3D.new()
		cage.name = "ProtectiveCage"
		var cmesh := BoxMesh.new()
		cmesh.size = Vector3(0.66, 0.28, 0.22)
		cage.mesh = cmesh
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.24, 0.30, 0.40, 0.62)
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cmat.metallic = 0.72
		cmat.roughness = 0.22
		cage.material_override = cmat
		cage.position = Vector3(0.0, -0.02, -0.35)
		head_group.add_child(cage)
	elif accessory != 0:
		var visor := MeshInstance3D.new()
		visor.name = "HelmetVisor"
		var vmesh := BoxMesh.new()
		vmesh.size = Vector3(0.68, 0.18, 0.26)
		visor.mesh = vmesh
		var vmat := StandardMaterial3D.new()
		if accessory == 2:
			vmat.albedo_color = Color(1.0, 0.80, 0.22, 0.72) # Gold sniper visor!
			vmat.metallic = 0.65
		elif accessory == 4:
			vmat.albedo_color = Color(0.62, 0.10, 0.14, 0.74) # Dark-red enforcer visor!
			vmat.metallic = 0.35
		else:
			vmat.albedo_color = Color(0.55, 0.9, 1.0, 0.48) # Classic clear cyan visor
		vmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		vmat.roughness = 0.06
		visor.material_override = vmat
		visor.position = Vector3(0.0, 0.03, -0.34)
		head_group.add_child(visor)

	# Expressive cartoon pill eyes
	for sx in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var emesh := SphereMesh.new()
		emesh.radius = 0.105
		emesh.height = 0.24
		eye.mesh = emesh
		eye.material_override = white_mat
		eye.position = Vector3(sx * 0.15, 0.02, -0.34)
		head_group.add_child(eye)

		var pupil := MeshInstance3D.new()
		var pmesh := SphereMesh.new()
		pmesh.radius = 0.055
		pmesh.height = 0.12
		pupil.mesh = pmesh
		pupil.material_override = dark_mat
		pupil.position = Vector3(sx * 0.15, 0.02, -0.43)
		head_group.add_child(pupil)
		_pupils.append(pupil)

		# Furrowed angry cartoon eyebrows (shown when penalized / skating angrily to the box!)
		var brow := MeshInstance3D.new()
		var brmesh := BoxMesh.new()
		brmesh.size = Vector3(0.20, 0.055, 0.06)
		brow.mesh = brmesh
		brow.material_override = dark_mat
		brow.position = Vector3(sx * 0.15, 0.15, -0.43)
		brow.rotation_degrees = Vector3(0.0, 0.0, sx * 24.0)
		brow.visible = _base_angry_brows
		head_group.add_child(brow)
		_angry_brows.append(brow)

	# Profuse cartoon sweat-drop emitter for exhausted goalies (clearly visible to opposing attackers!)
	sweat_particles = null
	if is_goalie:
		sweat_particles = GPUParticles3D.new()
		sweat_particles.name = "SweatParticles"
		sweat_particles.amount = 30
		sweat_particles.lifetime = 0.62
		sweat_particles.explosiveness = 0.10
		sweat_particles.emitting = false
		sweat_particles.position = Vector3(0.0, 0.16, 0.0)

		var spm := ParticleProcessMaterial.new()
		spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		spm.emission_ring_axis = Vector3.UP
		spm.emission_ring_radius = 0.46
		spm.emission_ring_inner_radius = 0.36
		spm.emission_ring_height = 0.18
		spm.direction = Vector3(0.0, 0.55, 0.0)
		spm.spread = 115.0
		spm.radial_velocity_min = 1.15
		spm.radial_velocity_max = 2.45
		spm.initial_velocity_min = 1.10
		spm.initial_velocity_max = 2.35
		spm.gravity = Vector3(0.0, -9.8, 0.0)
		spm.scale_min = 0.85
		spm.scale_max = 1.35
		sweat_particles.process_material = spm

		var drop_mesh := SphereMesh.new()
		drop_mesh.radius = 0.052
		drop_mesh.height = 0.125
		var drop_mat := StandardMaterial3D.new()
		drop_mat.albedo_color = Color(0.54, 0.92, 1.0, 0.92)
		drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		drop_mat.roughness = 0.08
		drop_mat.emission_enabled = true
		drop_mat.emission = Color(0.45, 0.88, 1.0)
		drop_mat.emission_energy_multiplier = 0.70
		drop_mesh.material = drop_mat
		sweat_particles.draw_pass_1 = drop_mesh
		head_group.add_child(sweat_particles)

	# Floating playful nametag
	name_label = Label3D.new()
	name_label.text = display_name
	name_label.font_size = 42
	name_label.modulate = Color(1.0, 1.0, 1.0)
	name_label.outline_size = 10
	name_label.outline_modulate = team_col.darkened(0.45)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.position = Vector3(0.0, 2.28, 0.0)
	add_child(name_label)

	# Overhead penalty indicator badge (clearly shows who was called for a penalty!)
	penalty_label = Label3D.new()
	penalty_label.name = "PenaltyOverheadBadge"
	penalty_label.text = ""
	penalty_label.font_size = 44
	penalty_label.modulate = Color(1.0, 0.34, 0.22)
	penalty_label.outline_size = 12
	penalty_label.outline_modulate = Color(0.08, 0.06, 0.06)
	penalty_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	penalty_label.position = Vector3(0.0, 2.74, 0.0)
	penalty_label.visible = false
	add_child(penalty_label)

	# Expressive gloved fist used for 3rd-person Teammate Fist Bumps!
	_celly_fist_mesh = MeshInstance3D.new()
	_celly_fist_mesh.name = "CellyFistGlove"
	var fm := SphereMesh.new()
	fm.radius = 0.145
	fm.height = 0.28
	_celly_fist_mesh.mesh = fm
	_celly_fist_mesh.material_override = GameConfig.make_bubbly_material(team_col.lightened(0.12), 0.55, 0.22)
	_celly_fist_mesh.position = Vector3(0.32, 1.18, -0.52)
	_celly_fist_mesh.visible = false
	body_pivot.add_child(_celly_fist_mesh)

	# Celebratory golden spark burst for Fist Bumps & Over-The-Top Scorer Cellies!
	_celly_sparks = GPUParticles3D.new()
	_celly_sparks.name = "CellySparks"
	_celly_sparks.one_shot = true
	_celly_sparks.explosiveness = 0.92
	_celly_sparks.amount = 26
	_celly_sparks.lifetime = 0.65
	_celly_sparks.emitting = false
	_celly_sparks.position = Vector3(0.0, 1.35, -0.45)
	var spm := ParticleProcessMaterial.new()
	spm.direction = Vector3(0.0, 1.0, -0.4)
	spm.spread = 85.0
	spm.initial_velocity_min = 3.0
	spm.initial_velocity_max = 7.2
	spm.gravity = Vector3(0.0, -10.5, 0.0)
	spm.scale_min = 0.5
	spm.scale_max = 1.25
	_celly_sparks.process_material = spm
	var s_mesh := SphereMesh.new()
	s_mesh.radius = 0.07
	s_mesh.height = 0.14
	var s_mat := StandardMaterial3D.new()
	s_mat.albedo_color = Color(1.0, 0.90, 0.28)
	s_mat.emission_enabled = true
	s_mat.emission = Color(1.0, 0.82, 0.22)
	s_mat.emission_energy_multiplier = 1.6
	s_mesh.material = s_mat
	_celly_sparks.draw_pass_1 = s_mesh
	add_child(_celly_sparks)

	set_first_person(_is_first_person)


func set_first_person(enabled: bool) -> void:
	_is_first_person = enabled
	if body_pivot != null:
		body_pivot.visible = not enabled
	if name_label != null:
		name_label.visible = not enabled
	if penalty_label != null:
		penalty_label.visible = (not enabled) and (not _last_penalty_text.is_empty())


func set_penalty_indicator(text: String, angry: bool = false) -> void:
	if text == _last_penalty_text and angry == _last_penalty_angry:
		return
	_last_penalty_text = text
	_last_penalty_angry = angry
	if penalty_label != null:
		penalty_label.text = text
		penalty_label.visible = (not text.is_empty()) and (not _is_first_person)
	for b in _angry_brows:
		if b != null and is_instance_valid(b):
			b.visible = angry or _base_angry_brows


func trigger_squash(target_scale: Vector3) -> void:
	_squash_scale = target_scale


func trigger_celly_sparks(world_offset: Vector3 = Vector3(0.0, 1.35, -0.45)) -> void:
	if _celly_sparks != null and DisplayServer.get_name() != "headless":
		_celly_sparks.position = world_offset
		_celly_sparks.restart()
		_celly_sparks.emitting = true


func update_animation(
	delta: float,
	horiz_speed: float,
	puck_world_pos: Vector3,
	is_knocked_down: bool = false,
	charge_amount: float = 0.0,
	charge_side: float = 1.0,
	dive_roll: float = 0.0,
	is_exhausted: bool = false,
	is_angry: bool = false,
	celly_type: int = 0,
	celly_progress: float = 0.0
) -> void:
	if sweat_particles != null:
		sweat_particles.emitting = is_exhausted and not _is_first_person
	if penalty_label != null and penalty_label.visible:
		var pt := Time.get_ticks_msec() * 0.008
		penalty_label.position.y = 2.74 + sin(pt) * 0.08
	if head_group != null:
		var head_shake := sin(Time.get_ticks_msec() * 0.024) * 0.24 if is_angry else 0.0
		head_group.rotation.y = lerpf(head_group.rotation.y, head_shake, clampf(delta * 16.0, 0.0, 1.0))

	# Springy squash-and-stretch return to (1, 1, 1)
	var stiffness := 130.0
	var damping := 14.0
	var force := (Vector3.ONE - _squash_scale) * stiffness - _squash_vel * damping
	_squash_vel += force * delta
	_squash_scale += _squash_vel * delta
	if body_pivot != null:
		var t := Time.get_ticks_msec() * 0.001
		var ch := clampf(charge_amount, 0.0, 1.0)
		var stride_wobble := 0.0 if (is_knocked_down or absf(dive_roll) > 0.05) else (sin(t * 11.0) * clampf(horiz_speed / 12.0, 0.0, 1.0) * 0.09)
		# Visibly coil body & crouch slightly during shot windup so everyone on the ice can read the shot!
		var coil_scale := Vector3(1.0 + ch * 0.08, 1.0 - ch * 0.11, 1.0 + ch * 0.06) if not is_knocked_down else Vector3.ONE
		if is_exhausted and not is_knocked_down:
			# Visible heavy laboured breathing heave when goalie is exhausted!
			var heave := sin(t * 5.4) * 0.048
			coil_scale *= Vector3(1.0 + heave, 1.0 - heave * 0.75, 1.0 + heave)
		body_pivot.scale = _squash_scale * coil_scale
		var target_z := dive_roll if absf(dive_roll) > 0.05 else (stride_wobble - ch * 0.16 * charge_side)
		var target_y_rot := 0.0 if is_knocked_down else (-ch * 0.56 * charge_side)
		var target_tilt := 1.42 if is_knocked_down else (-ch * 0.22)
		var target_y := 0.34 if is_knocked_down else (-ch * 0.06)

		# Expressive Team & Over-The-Top Scorer Goal Celebrations!
		if _celly_fist_mesh != null:
			_celly_fist_mesh.visible = false
		if not is_knocked_down and celly_type > 0:
			var p := clampf(celly_progress, 0.0, 1.0)
			match celly_type:
				1: # FIST_BUMP: lean forward + punch gloved fist out!
					var punch := sin(p * PI)
					target_tilt = -0.24 * punch
					if _celly_fist_mesh != null and not _is_first_person:
						_celly_fist_mesh.visible = true
						_celly_fist_mesh.position = Vector3(0.28 * (1.0 - punch * 0.45), 1.18 + punch * 0.12, lerpf(-0.46, -1.08, punch))
						_celly_fist_mesh.scale = Vector3.ONE * (1.0 + punch * 0.28)
				2: # VICTORY_HOP: buoyant happy stretch!
					target_tilt = -0.14 * sin(p * PI)
				3: # STICK_SALUTE: cheerful rhythmic sway to the crowd!
					target_z = sin(p * TAU * 2.5) * 0.26
					target_tilt = -0.12 * sin(p * TAU * 1.25)
				4: # KNEE_SLIDE (Scorer Exclusive): iconic dramatic low-ice knee slide!
					var slide_k := sin(minf(p * 1.15, 1.0) * PI)
					target_tilt = -0.68 * slide_k
					target_y = -0.34 * slide_k
					body_pivot.scale = _squash_scale * Vector3(1.0 + slide_k * 0.10, 1.0 - slide_k * 0.18, 1.0 + slide_k * 0.10)
				5: # TORNADO_SPIN (Scorer Exclusive): over-the-top 720-degree helicopter spin!
					body_pivot.rotation.y = p * TAU * 2.0
					target_y_rot = body_pivot.rotation.y
					var stretch := sin(p * PI)
					body_pivot.scale = _squash_scale * Vector3(1.0 - stretch * 0.18, 1.0 + stretch * 0.28, 1.0 - stretch * 0.18)
				6: # SUPERMAN_SLIDE (Scorer Exclusive): horizontal belly-dive flight across the ice!
					var dive_k := sin(minf(p * 1.1, 1.0) * PI)
					target_tilt = 1.38 * dive_k
					target_y = 0.36 * dive_k
					target_z = sin(p * TAU * 2.0) * 0.14

		body_pivot.rotation.z = lerpf(body_pivot.rotation.z, target_z, clampf(delta * 14.0, 0.0, 1.0))
		if celly_type != 5:
			body_pivot.rotation.y = lerpf(body_pivot.rotation.y, target_y_rot, clampf(delta * 14.0, 0.0, 1.0))
		body_pivot.rotation.x = lerpf(body_pivot.rotation.x, target_tilt, clampf(delta * 12.0, 0.0, 1.0))
		body_pivot.position.y = lerpf(body_pivot.position.y, target_y, clampf(delta * 12.0, 0.0, 1.0))

	# Pupils subtly track the puck for lively friendslop personality!
	if _pupils.size() == 2 and not _is_first_person:
		var to_puck := global_transform.basis.inverse() * (puck_world_pos - global_position)
		var look_x := clampf(to_puck.x * 0.02, -0.04, 0.04)
		var look_y := clampf((to_puck.y - 1.2) * 0.02, -0.03, 0.03)
		_pupils[0].position = Vector3(-0.15 + look_x, 0.02 + look_y, -0.43)
		_pupils[1].position = Vector3(0.15 + look_x, 0.02 + look_y, -0.43)
