extends Node3D
class_name BubblyAvatar

var body_pivot: Node3D
var head_group: Node3D
var torso_mesh: MeshInstance3D
var name_label: Label3D
var _pupils: Array[MeshInstance3D] = []
var _squash_scale: Vector3 = Vector3.ONE
var _squash_vel: Vector3 = Vector3.ZERO
var _is_first_person: bool = false
var _is_goalie: bool = false


func setup(display_name: String, team: int, color_index: int = 0, is_goalie: bool = false) -> void:
	_is_goalie = is_goalie
	for c in get_children():
		c.queue_free()
	_pupils.clear()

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

	# Adorable rounded bean torso
	torso_mesh = MeshInstance3D.new()
	var bean := CapsuleMesh.new()
	bean.radius = 0.52 if is_goalie else 0.42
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

	# Glossy visor brim
	var visor := MeshInstance3D.new()
	var vmesh := BoxMesh.new()
	vmesh.size = Vector3(0.68, 0.18, 0.26)
	visor.mesh = vmesh
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = Color(0.55, 0.9, 1.0, 0.48)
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

	set_first_person(_is_first_person)


func set_first_person(enabled: bool) -> void:
	_is_first_person = enabled
	if body_pivot != null:
		body_pivot.visible = not enabled
	if name_label != null:
		name_label.visible = not enabled


func trigger_squash(target_scale: Vector3) -> void:
	_squash_scale = target_scale


func update_animation(delta: float, horiz_speed: float, puck_world_pos: Vector3) -> void:
	# Springy squash-and-stretch return to (1, 1, 1)
	var stiffness := 130.0
	var damping := 14.0
	var force := (Vector3.ONE - _squash_scale) * stiffness - _squash_vel * damping
	_squash_vel += force * delta
	_squash_scale += _squash_vel * delta
	if body_pivot != null:
		var t := Time.get_ticks_msec() * 0.001
		var stride_wobble := sin(t * 11.0) * clampf(horiz_speed / 12.0, 0.0, 1.0) * 0.09
		body_pivot.scale = _squash_scale
		body_pivot.rotation.z = stride_wobble

	# Pupils subtly track the puck for lively friendslop personality!
	if _pupils.size() == 2 and not _is_first_person:
		var to_puck := global_transform.basis.inverse() * (puck_world_pos - global_position)
		var look_x := clampf(to_puck.x * 0.02, -0.04, 0.04)
		var look_y := clampf((to_puck.y - 1.2) * 0.02, -0.03, 0.03)
		_pupils[0].position = Vector3(-0.15 + look_x, 0.02 + look_y, -0.43)
		_pupils[1].position = Vector3(0.15 + look_x, 0.02 + look_y, -0.43)
