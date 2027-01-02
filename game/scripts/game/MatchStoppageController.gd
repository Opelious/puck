class_name MatchStoppageController
extends RefCounted

# Live stoppage setup markers, referee puck retrieval/dot placement, faceoff alignment/violations, and dynamic slots.

var mc


func _init(controller) -> void:
	mc = controller


func build_stoppage_setup_markers() -> void:
	mc._setup_ring_mesh = MeshInstance3D.new()
	mc._setup_ring_mesh.name = "StoppageSetupRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.12
	mc._setup_ring_mesh.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.84, 0.22, 0.82)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mc._setup_ring_mesh.material_override = mat
	mc._setup_ring_mesh.visible = false
	mc.add_child(mc._setup_ring_mesh)

	# 5 neutral faceoff-dot rings shown in Ref Mode while carrying the puck so the ref chooses the dot!
	mc._dot_ring_meshes.clear()
	var spots := GameConfig.get_faceoff_spots()
	for i in range(spots.size()):
		var ring := MeshInstance3D.new()
		ring.name = "FaceoffDotRing_%d" % i
		var dm := TorusMesh.new()
		dm.inner_radius = 1.10
		dm.outer_radius = 1.34
		ring.mesh = dm
		var dmat := StandardMaterial3D.new()
		dmat.albedo_color = Color(0.86, 0.94, 1.0, 0.55)
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring.material_override = dmat
		var p: Vector3 = spots[i]["pos"]
		ring.position = Vector3(p.x, 0.05, p.z)
		ring.visible = false
		mc.add_child(ring)
		mc._dot_ring_meshes.append(ring)


func hide_stoppage_markers() -> void:
	if mc._setup_ring_mesh != null:
		mc._setup_ring_mesh.visible = false
	for r in mc._dot_ring_meshes:
		if r != null and is_instance_valid(r):
			r.visible = false


func is_puck_reachable_on_ice() -> bool:
	if mc.puck == null or not is_instance_valid(mc.puck):
		return false
	var pp: Vector3 = mc.puck.global_position
	if pp.y < -0.25 or pp.y > 3.5:
		return false
	if not GameConfig.is_point_inside_rink(pp, 0.20):
		return false
	# Deep inside either goal net isn't cleanly reachable to skate over
	if absf(pp.x) < GameConfig.GOAL_HALF_WIDTH + 0.50 and absf(pp.z) > GameConfig.GOAL_LINE_Z - 0.08:
		return false
	return true


func update_stoppage_markers() -> void:
	if mc.phase != mc.Phase.STOPPAGE or mc.stoppage_stage == mc.StoppageStage.NONE:
		hide_stoppage_markers()
		return
	var pulse := 1.0 + sin(Time.get_ticks_msec() * 0.008) * 0.10
	if mc.is_ref_mode:
		if mc.stoppage_stage == mc.StoppageStage.MANUAL_CALL_SELECT:
			for r in mc._dot_ring_meshes:
				r.visible = false
			var aimed_sel: Node3D = mc.referee.call("get_aimed_skater", mc._skaters_cache, 36.0) as Node3D if (mc.referee != null and is_instance_valid(mc.referee)) else null
			if mc._setup_ring_mesh != null:
				if aimed_sel != null and is_instance_valid(aimed_sel):
					mc._setup_ring_mesh.visible = true
					mc._setup_ring_mesh.position = Vector3(aimed_sel.global_position.x, 0.06, aimed_sel.global_position.z)
					mc._setup_ring_mesh.scale = Vector3(pulse * 0.92, 1.0, pulse * 0.92)
					var tcol: Color = GameConfig.get_team_color(int(aimed_sel.get("team"))).lightened(0.22)
					tcol.a = 0.92
					(mc._setup_ring_mesh.material_override as StandardMaterial3D).albedo_color = tcol
				else:
					mc._setup_ring_mesh.visible = false
		elif mc.stoppage_stage == mc.StoppageStage.RETRIEVE_PUCK:
			if mc._setup_ring_mesh != null:
				var ring_pos := Vector3(mc.puck.global_position.x, 0.05, mc.puck.global_position.z) if is_puck_reachable_on_ice() else Vector3(mc._stoppage_puck_pos.x, 0.05, mc._stoppage_puck_pos.z)
				mc._setup_ring_mesh.visible = true
				mc._setup_ring_mesh.position = ring_pos
				mc._setup_ring_mesh.scale = Vector3(pulse, 1.0, pulse)
				(mc._setup_ring_mesh.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.84, 0.22, 0.85)
			for r in mc._dot_ring_meshes:
				r.visible = false
		elif mc.stoppage_stage == mc.StoppageStage.BRING_TO_DOT:
			if mc._setup_ring_mesh != null:
				mc._setup_ring_mesh.visible = false
			var ref_pos: Vector3 = mc.referee.global_position if (mc.referee != null and is_instance_valid(mc.referee)) else Vector3.ZERO
			var spots := GameConfig.get_faceoff_spots()
			for i in range(mini(mc._dot_ring_meshes.size(), spots.size())):
				var r: MeshInstance3D = mc._dot_ring_meshes[i]
				var sp: Vector3 = spots[i]["pos"]
				var near := Vector2(ref_pos.x - sp.x, ref_pos.z - sp.z).length() <= 3.45
				r.visible = true
				r.scale = Vector3(pulse, 1.0, pulse) if near else Vector3.ONE
				(r.material_override as StandardMaterial3D).albedo_color = Color(0.28, 0.96, 0.72, 0.88) if near else Color(0.86, 0.94, 1.0, 0.45)
		else:
			hide_stoppage_markers()
	else:
		# For skaters: highlight the active faceoff dot in bright cyan so players can skate right into position!
		for r in mc._dot_ring_meshes:
			r.visible = false
		if mc._setup_ring_mesh != null:
			mc._setup_ring_mesh.visible = true
			mc._setup_ring_mesh.position = Vector3(mc._stoppage_chosen_spot.x, 0.05, mc._stoppage_chosen_spot.z)
			mc._setup_ring_mesh.scale = Vector3(pulse * 1.15, 1.0, pulse * 1.15)
			(mc._setup_ring_mesh.material_override as StandardMaterial3D).albedo_color = Color(0.24, 0.92, 1.0, 0.80)


func get_nearest_faceoff_dot_to(world_pos: Vector3) -> Dictionary:
	var spots := GameConfig.get_faceoff_spots()
	var best_spot: Dictionary = spots[0]
	var best_d := INF
	for sp in spots:
		var p: Vector3 = sp["pos"]
		var d := Vector2(world_pos.x - p.x, world_pos.z - p.z).length()
		if d < best_d:
			best_d = d
			best_spot = sp
	return {"pos": best_spot["pos"], "name": str(best_spot["name"]), "dist": best_d}


func get_live_stoppage_puck_target(fallback_pos: Vector3) -> Vector3:
	var src: Vector3 = mc.puck.global_position if (mc.puck != null and is_instance_valid(mc.puck)) else fallback_pos
	var safe_puck := GameConfig.clamp_point_inside_rink(Vector3(src.x, 0.14, src.z), 1.65)
	if absf(safe_puck.x) < GameConfig.GOAL_HALF_WIDTH + 0.9 and absf(safe_puck.z) > GameConfig.GOAL_LINE_Z - 1.1:
		safe_puck.z = signf(safe_puck.z) * (GameConfig.GOAL_LINE_Z - 2.2)
	return Vector3(safe_puck.x, 0.14, safe_puck.z)


func enter_live_stoppage_setup(_reason: String, puck_spot: Vector3, correct_spot: Vector3, correct_label: String) -> void:
	mc._pending_faceoff_spot = Vector3(correct_spot.x, 0.0, correct_spot.z)
	mc._pending_faceoff_label = correct_label
	mc._stoppage_chosen_spot = mc._pending_faceoff_spot
	mc._stoppage_chosen_label = correct_label
	mc._faceoff_delay_active = false
	mc._faceoff_delay_timer = 0.0
	mc._faceoff_unready_skaters.clear()
	mc._faceoff_cherry_pickers.clear()
	mc._faceoff_violations.clear()
	mc._faceoff_warnings = {GameConfig.TEAM_BLUE: 0, GameConfig.TEAM_CORAL: 0}
	mc._bot_faceoff_slot_cache.clear()
	mc._stuck_net_timer = 0.0
	mc.phase = mc.Phase.STOPPAGE
	mc.stoppage_stage = mc.StoppageStage.RETRIEVE_PUCK

	# Track a reachable retrieval point inside the rink while letting an on-ice puck continue with its real momentum!
	# Park a playable puck cleanly inside the ring if covered, out of bounds, fallen under the ice, or tucked inside the goal net.
	var keep_frozen: bool = _reason.begins_with("PUCK COVERED") or (mc.puck != null and is_instance_valid(mc.puck) and mc.puck.held_for_faceoff)
	var needs_ice_placement: bool = keep_frozen or (not is_puck_reachable_on_ice())
	mc._stoppage_puck_frozen = needs_ice_placement
	mc._stoppage_puck_pos = get_live_stoppage_puck_target(puck_spot)
	if mc.puck != null and is_instance_valid(mc.puck):
		if needs_ice_placement:
			mc.puck.hold_for_faceoff(mc._stoppage_puck_pos)
		else:
			mc.puck.is_power_shot = false

	if mc.referee != null and is_instance_valid(mc.referee):
		if mc.is_ref_mode:
			mc._stoppage_timer = mc.STOPPAGE_REF_RETRIEVE_TIMEOUT
			mc.referee.set("carrying_puck", false)
		else:
			mc._stoppage_timer = mc.STOPPAGE_AI_TIMEOUT
			mc.referee.call("begin_retrieve_puck", mc._stoppage_puck_pos)

	assign_dynamic_faceoff_slots(mc._stoppage_chosen_spot)
	update_stoppage_markers()
	if not mc.is_free_skate:
		SoundSynth.play_sfx("organ_charge", -5.5, 1.0)


func try_ref_pickup_puck() -> bool:
	if mc.phase != mc.Phase.STOPPAGE or mc.stoppage_stage != mc.StoppageStage.RETRIEVE_PUCK or mc.referee == null or not is_instance_valid(mc.referee):
		return false
	var d := Vector2(mc.referee.global_position.x - mc._stoppage_puck_pos.x, mc.referee.global_position.z - mc._stoppage_puck_pos.z).length()
	if mc.puck != null and is_instance_valid(mc.puck) and GameConfig.is_point_inside_rink(mc.puck.global_position, 0.25):
		var d_live := Vector2(mc.referee.global_position.x - mc.puck.global_position.x, mc.referee.global_position.z - mc.puck.global_position.z).length()
		d = minf(d, d_live)
	if d > 2.85:
		return false
	mc._stoppage_puck_frozen = true
	mc.referee.set("carrying_puck", true)
	if mc.puck != null and is_instance_valid(mc.puck):
		mc.puck.hold_for_faceoff(mc.referee.call("get_puck_hand_world_pos"))
	mc.stoppage_stage = mc.StoppageStage.BRING_TO_DOT
	if mc.is_ref_mode:
		mc._stoppage_timer = mc.STOPPAGE_REF_SETUP_TIMEOUT
		SoundSynth.play_sfx("ui_pop", -3.0, 1.18)
		mc._show_callout("PUCK RETRIEVED! SKATE INTO THE CORRECT FACEOFF CIRCLE!", Color(0.32, 0.94, 0.72))
	else:
		mc.referee.call("begin_carry_to_faceoff", mc._pending_faceoff_spot)
	return true


func try_ref_set_faceoff_at_current_dot(auto_entered: bool = false) -> bool:
	if mc.phase != mc.Phase.STOPPAGE or mc.stoppage_stage != mc.StoppageStage.BRING_TO_DOT or mc.referee == null or not is_instance_valid(mc.referee):
		return false
	var near_dot := get_nearest_faceoff_dot_to(mc.referee.global_position)
	var max_dist := 3.45 if auto_entered else 2.85
	if float(near_dot["dist"]) > max_dist:
		if not auto_entered:
			mc._show_callout("SKATE INTO A FACEOFF CIRCLE TO SET THE DRAW!", Color(1.0, 0.78, 0.28))
		return false

	var chosen_pos: Vector3 = near_dot["pos"]
	var chosen_label: String = str(near_dot["name"])
	var is_correct := Vector2(chosen_pos.x - mc._pending_faceoff_spot.x, chosen_pos.z - mc._pending_faceoff_spot.z).length() < 1.2
	if is_correct:
		mc.ref_stats["good_calls"] = int(mc.ref_stats.get("good_calls", 0)) + 1
		mc._add_ref_authority(0.18)
		SoundSynth.play_sfx("ui_pop", -2.0, 1.25)
		mc._show_callout("CORRECT FACEOFF SPOT: %s!" % chosen_label, Color(0.28, 0.96, 0.68))
	else:
		mc._apply_ref_bad_call("WRONG FACEOFF SPOT! SHOULD BE %s!" % mc._pending_faceoff_label)

	mc._stoppage_chosen_spot = chosen_pos
	mc._stoppage_chosen_label = chosen_label
	mc.referee.prepare_faceoff(mc._stoppage_chosen_spot, true)
	mc.stoppage_stage = mc.StoppageStage.LINEUP_WAIT
	mc._stoppage_lineup_timer = mc.STOPPAGE_LINEUP_GRACE
	mc._faceoff_delay_active = false
	mc._faceoff_delay_timer = 0.0
	assign_dynamic_faceoff_slots(mc._stoppage_chosen_spot)
	return true


func begin_ref_timeout_fade(spot: Vector3, spot_label: String, caption: String) -> void:
	if mc._ref_fade_active:
		return
	mc._ref_fade_active = true
	mc._ref_fade_stage = 1
	mc._ref_fade_timer = 0.0
	mc._ref_fade_spot = Vector3(spot.x, 0.0, spot.z)
	mc._ref_fade_label = spot_label
	mc._ref_fade_caption = caption
	mc.ref_stats["missed_calls"] = int(mc.ref_stats.get("missed_calls", 0)) + 1
	mc._show_callout(caption, Color(1.0, 0.56, 0.28))


func step_ref_timeout_fade(delta: float) -> void:
	if not mc._ref_fade_active:
		return
	mc._ref_fade_timer += delta
	match mc._ref_fade_stage:
		1: # Fade to black
			var a := clampf(mc._ref_fade_timer / mc.REF_TIMEOUT_FADE_OUT, 0.0, 1.0)
			if mc.hud != null and mc.is_ref_mode:
				mc.hud.set_screen_fade(a, mc._ref_fade_caption)
			if mc._ref_fade_timer >= mc.REF_TIMEOUT_FADE_OUT:
				mc._ref_fade_stage = 2
				mc._ref_fade_timer = 0.0
				# While black, place ONLY the Referee cleanly into the correct faceoff circle holding the puck!
				mc._stoppage_chosen_spot = mc._ref_fade_spot
				mc._stoppage_chosen_label = mc._ref_fade_label
				if mc.referee != null and is_instance_valid(mc.referee):
					mc.referee.set("carrying_puck", true)
					mc.referee.prepare_faceoff(mc._ref_fade_spot)
					if mc.puck != null and is_instance_valid(mc.puck):
						mc.puck.hold_for_faceoff(mc.referee.call("get_puck_hand_world_pos"))
				assign_dynamic_faceoff_slots(mc._ref_fade_spot)
				mc.stoppage_stage = mc.StoppageStage.LINEUP_WAIT
				mc._stoppage_lineup_timer = minf(mc.STOPPAGE_LINEUP_GRACE, 2.2)
				mc._faceoff_delay_active = false
				mc._faceoff_delay_timer = 0.0
				if mc.hud != null and mc.is_ref_mode:
					mc.hud.set_screen_fade(1.0, mc._ref_fade_caption)
		2: # Brief black hold at the correct faceoff circle
			if mc.hud != null and mc.is_ref_mode:
				mc.hud.set_screen_fade(1.0, mc._ref_fade_caption)
			if mc._ref_fade_timer >= mc.REF_TIMEOUT_FADE_HOLD:
				mc._ref_fade_stage = 3
				mc._ref_fade_timer = 0.0
		3: # Smooth fade back in at the correct faceoff circle!
			var a := 1.0 - clampf(mc._ref_fade_timer / mc.REF_TIMEOUT_FADE_IN, 0.0, 1.0)
			if mc.hud != null and mc.is_ref_mode:
				mc.hud.set_screen_fade(a, mc._ref_fade_caption if a > 0.35 else "")
			if mc._ref_fade_timer >= mc.REF_TIMEOUT_FADE_IN:
				mc._ref_fade_active = false
				mc._ref_fade_stage = 0
				mc._ref_fade_timer = 0.0
				if mc.hud != null:
					mc.hud.set_screen_fade(0.0)


func get_effective_lineup_grace() -> float:
	var grace_mult := 1.0 if mc.is_ref_mode else float(mc.active_ref_profile.get("lineup_grace_mult", 1.0))
	return mc.STOPPAGE_LINEUP_GRACE * grace_mult


func is_skater_cherry_picking(pc: PlayerController, spot: Vector3) -> bool:
	if pc == null or not is_instance_valid(pc) or pc.is_goalie or pc.in_penalty_box or pc.penalty_state == 1:
		return false
	# Real Hockey Rule 76: No skater may cross the faceoff line onto the opponent's offensive side before the drop!
	if pc.team == GameConfig.TEAM_BLUE:
		return pc.global_position.z > spot.z + 0.25
	return pc.global_position.z < spot.z - 0.25


func check_countdown_faceoff_line_violations(skater_list: Array) -> void:
	if mc.phase != mc.Phase.COUNTDOWN or mc._faceoff_dropping or mc.is_free_skate or mc.is_training_mode:
		return
	var spot: Vector3 = mc._current_faceoff_spot
	for s in skater_list:
		var pc := s as PlayerController
		if pc == null or not is_instance_valid(pc) or pc.is_goalie or pc.in_penalty_box or pc.penalty_state == 1:
			continue
		if pc == mc._faceoff_blue_center or pc == mc._faceoff_coral_center:
			continue
		if not is_skater_cherry_picking(pc, spot):
			continue
		# Pull encroaching skater cleanly back behind the faceoff line so they cannot jump the draw!
		var legal_z := spot.z - 1.35 if pc.team == GameConfig.TEAM_BLUE else spot.z + 1.35
		pc.global_position.z = legal_z
		pc.velocity.z = -3.0 if pc.team == GameConfig.TEAM_BLUE else 3.0
		pc.reset_physics_interpolation()
		if not mc.penalties_enabled:
			continue
		var viol := {"kind": "OFFSIDE_LINE", "label": "FACEOFF LINE VIOLATION", "severe": true}
		var team_warns := int(mc._faceoff_warnings.get(pc.team, 0))
		if team_warns >= 1:
			mc.call_penalty("FACEOFF VIOLATION", pc, false, false, false)
			return
		issue_faceoff_warning(pc, viol, false)
		mc._phase_timer = maxf(mc._phase_timer, 1.35)
		return


func get_faceoff_violation_for_skater(pc: PlayerController, spot: Vector3, is_center_slot: bool) -> Dictionary:
	if pc == null or not is_instance_valid(pc) or pc.in_penalty_box or pc.penalty_state == 1:
		return {}
	if pc.is_goalie:
		var dg := Vector2(pc.global_position.x - pc.faceoff_setup_target.x, pc.global_position.z - pc.faceoff_setup_target.z).length()
		if dg > 3.2:
			return {"kind": "DELAY", "label": "DELAY OF GAME", "severe": false}
		return {}

	# 1. NHL Rule 76.4 — Crossing the faceoff line onto opponent's side (offside encroachment / cherry-picking!)
	if is_skater_cherry_picking(pc, spot):
		return {"kind": "OFFSIDE_LINE", "label": "FACEOFF ENCROACHMENT (OFFSIDE)", "severe": true}

	var dist_dot := Vector2(pc.global_position.x - spot.x, pc.global_position.z - spot.z).length()
	# 2. NHL Rule 76.4 — Non-centermen MUST stay outside the 4.5m faceoff circle until the puck drops!
	if not is_center_slot and dist_dot < (mc.FACEOFF_CIRCLE_RADIUS - 0.35):
		return {"kind": "CIRCLE_ENCROACH", "label": "CIRCLE ENCROACHMENT", "severe": true}

	# 3. Centerman crowding directly on top of the faceoff dot
	if is_center_slot and dist_dot < 0.82:
		return {"kind": "DOT_CROWD", "label": "FACEOFF ENCROACHMENT", "severe": false}

	# 4. Out of position / stalling the faceoff (Delay of Game)
	var dist_slot := Vector2(pc.global_position.x - pc.faceoff_setup_target.x, pc.global_position.z - pc.faceoff_setup_target.z).length()
	var tol := 2.75 if not pc.is_bot else 2.20
	if dist_slot > tol:
		return {"kind": "DELAY", "label": "DELAY OF GAME", "severe": false}
	return {}


func evaluate_faceoff_readiness(skater_list: Array, spot: Vector3, team_orders: Dictionary = {}) -> bool:
	mc._faceoff_unready_skaters.clear()
	mc._faceoff_cherry_pickers.clear()
	mc._faceoff_violations.clear()
	mc._faceoff_ready_count = 0
	mc._faceoff_total_count = 0
	var blue_ord: Array = team_orders.get(GameConfig.TEAM_BLUE, [])
	var coral_ord: Array = team_orders.get(GameConfig.TEAM_CORAL, [])
	var blue_center: PlayerController = blue_ord[0] if not blue_ord.is_empty() else null
	var coral_center: PlayerController = coral_ord[0] if not coral_ord.is_empty() else null
	for s in skater_list:
		var pc := s as PlayerController
		if pc == null or not is_instance_valid(pc) or pc.in_penalty_box or pc.penalty_state == 1:
			continue
		mc._faceoff_total_count += 1
		var is_center := (pc == blue_center or pc == coral_center)
		var viol := get_faceoff_violation_for_skater(pc, spot, is_center)
		if viol.is_empty():
			mc._faceoff_ready_count += 1
		else:
			mc._faceoff_unready_skaters.append(pc)
			mc._faceoff_violations[pc.player_id] = viol
			if str(viol.get("kind", "")) in ["OFFSIDE_LINE", "CIRCLE_ENCROACH"]:
				mc._faceoff_cherry_pickers.append(pc)
	return mc._faceoff_unready_skaters.is_empty()


func pick_faceoff_violation_target() -> Dictionary:
	# Priority: aimed violating skater -> severe encroachment (offside/circle) -> farthest out-of-position skater
	var aimed: PlayerController = mc.referee.call("get_aimed_skater", mc._skaters_cache, 42.0) as PlayerController if (mc.is_ref_mode and mc.referee != null and is_instance_valid(mc.referee)) else null
	if aimed != null and not aimed.is_goalie and mc._faceoff_violations.has(aimed.player_id):
		return {"skater": aimed, "violation": mc._faceoff_violations[aimed.player_id]}
	for cp in mc._faceoff_cherry_pickers:
		var cpc := cp as PlayerController
		if cpc != null and is_instance_valid(cpc) and not cpc.is_goalie and mc._faceoff_violations.has(cpc.player_id):
			return {"skater": cpc, "violation": mc._faceoff_violations[cpc.player_id]}
	var worst_pc: PlayerController = null
	var worst_d := -1.0
	for up in mc._faceoff_unready_skaters:
		var upc := up as PlayerController
		if upc == null or not is_instance_valid(upc) or upc.is_goalie:
			continue
		var d := Vector2(upc.global_position.x - upc.faceoff_setup_target.x, upc.global_position.z - upc.faceoff_setup_target.z).length()
		if d > worst_d:
			worst_d = d
			worst_pc = upc
	if worst_pc != null:
		return {"skater": worst_pc, "violation": mc._faceoff_violations.get(worst_pc.player_id, {"kind": "DELAY", "label": "DELAY OF GAME", "severe": false})}
	return {}


func can_ref_call_faceoff_minor(offender: PlayerController, violation: Dictionary) -> bool:
	if offender == null or not is_instance_valid(offender) or offender.is_goalie:
		return false
	var team_warns := int(mc._faceoff_warnings.get(offender.team, 0))
	var severe := bool(violation.get("severe", false))
	if team_warns >= 1 and mc.ref_manual_meter >= mc.REF_AUTH_FACEOFF_MINOR_WARNED:
		return true
	if severe and mc.ref_manual_meter >= mc.REF_AUTH_FACEOFF_MINOR_BLATANT:
		return true
	return mc.ref_manual_meter >= 0.995


func issue_faceoff_warning(offender: PlayerController, violation: Dictionary, by_player_ref: bool) -> void:
	var prev_w := int(mc._faceoff_warnings.get(offender.team, 0))
	mc._faceoff_warnings[offender.team] = prev_w + 1
	if mc.referee != null and is_instance_valid(mc.referee):
		mc.referee.call("trigger_faceoff_wave_out", offender.global_position)
	# Wave encroaching skater gently back toward legal side (bots immediately obey & reposition!)
	if offender.is_bot:
		var back_dir := Vector3(offender.faceoff_setup_target.x - offender.global_position.x, 0.0, offender.faceoff_setup_target.z - offender.global_position.z)
		if back_dir.length() > 0.2:
			offender.velocity = back_dir.normalized() * 7.2
	mc._faceoff_delay_timer = 0.0
	mc._stoppage_lineup_timer = 1.85
	mc._faceoff_delay_active = false
	var vlabel := str(violation.get("label", "FACEOFF VIOLATION"))
	if by_player_ref:
		mc.ref_stats["good_calls"] = int(mc.ref_stats.get("good_calls", 0)) + 1
		mc._add_ref_authority(0.12)
		mc._show_callout("FACEOFF WARNING (%s): %s WAVED OUT!" % [vlabel, offender.display_name.to_upper()], Color(0.32, 0.96, 0.80))
	else:
		mc._show_callout("⚠ FACEOFF WARNING (%s): %s — NEXT VIOLATION IS A 2-MIN MINOR!" % [vlabel, offender.display_name.to_upper()], Color(1.0, 0.72, 0.22))


func try_ref_start_faceoff_as_is() -> bool:
	if mc.phase != mc.Phase.STOPPAGE or mc.stoppage_stage != mc.StoppageStage.LINEUP_WAIT:
		return false
	if not mc._faceoff_delay_active:
		# Still inside players' lineup opportunity window -> prevent premature puck drop!
		mc._show_callout("WAIT FOR PLAYERS TO LINE UP! (%d/%d READY — %.1fs)" % [mc._faceoff_ready_count, mc._faceoff_total_count, maxf(0.0, mc._stoppage_lineup_timer)], Color(0.45, 0.94, 1.0))
		return false
	var unready_n: int = mc._faceoff_unready_skaters.size()
	var orders := assign_dynamic_faceoff_slots(mc._stoppage_chosen_spot)
	commit_live_faceoff(mc._stoppage_chosen_spot, mc._stoppage_chosen_label, orders)
	mc._begin_faceoff_drop(true)
	if unready_n > 0:
		mc._show_callout("PLAY STARTED AS-IS! (%d NOT IN POSITION!)" % unready_n, Color(1.0, 0.80, 0.24))
	return true


func try_ref_enforce_faceoff_rule() -> String:
	# Returns "", "warning", or "penalty" depending on Ref Authority tier & hockey rule escalation!
	if mc.phase != mc.Phase.STOPPAGE or mc.stoppage_stage != mc.StoppageStage.LINEUP_WAIT or not mc._faceoff_delay_active:
		return ""
	if not mc.can_ref_initiate_call(mc.local_ref_idx):
		mc._show_callout("PARTNER REF MAKING CALL — STAND BY (NO INTERFERENCE)!", Color(1.0, 0.72, 0.24))
		return ""
	if not mc.penalties_enabled or mc._faceoff_unready_skaters.is_empty():
		return ""
	if mc.ref_manual_meter < mc.REF_AUTH_FACEOFF_WARN:
		mc._show_callout("NEED 35%% AUTHORITY FOR FACEOFF WARNING (65%%/85%% FOR 2-MIN MINOR) — CLIMBING (%d%%)!" % int(round(mc.ref_manual_meter * 100.0)), Color(1.0, 0.62, 0.28))
		return ""

	# If ref aims directly at a skater who IS legally in position -> Bad Call!
	var aimed: PlayerController = mc.referee.call("get_aimed_skater", mc._skaters_cache, 42.0) as PlayerController if (mc.referee != null and is_instance_valid(mc.referee)) else null
	if aimed != null and not aimed.is_goalie and not mc._faceoff_violations.has(aimed.player_id):
		mc._apply_ref_bad_call("BAD CALL — %s WAS LEGALLY IN POSITION!" % aimed.display_name.to_upper())
		return ""

	var target_info := pick_faceoff_violation_target()
	var offender: PlayerController = target_info.get("skater", null)
	var viol: Dictionary = target_info.get("violation", {})
	if offender == null or not is_instance_valid(offender):
		return ""

	if can_ref_call_faceoff_minor(offender, viol):
		var vkind := str(viol.get("kind", "DELAY"))
		var reason := "FACEOFF VIOLATION" if vkind in ["OFFSIDE_LINE", "CIRCLE_ENCROACH", "DOT_CROWD"] else "DELAY OF GAME"
		mc.ref_manual_meter = maxf(0.0, mc.ref_manual_meter - mc.REF_AUTH_FACEOFF_MINOR_COST)
		mc._sync_local_meter_to_ref_state()
		mc._notify_ref_authority_delta(-mc.REF_AUTH_FACEOFF_MINOR_COST)
		if mc.call_penalty(reason, offender, false, false, true):
			mc._record_ref_penalty_called(offender.team)
			mc.ref_stats["good_calls"] = int(mc.ref_stats.get("good_calls", 0)) + 1
			mc._show_callout("%s (2-MIN MINOR) CALLED ON %s!" % [reason, offender.display_name.to_upper()], Color(0.28, 0.96, 0.68))
			return "penalty"
		return ""

	# Authority in [35%..threshold): Issue Official NHL Rule 76.4 Faceoff Warning / Wave-Out!
	issue_faceoff_warning(offender, viol, true)
	return "warning"


func try_ref_penalize_unready_skater() -> bool:
	return try_ref_enforce_faceoff_rule() == "penalty"


func step_stoppage_setup(delta: float, skater_list: Array) -> void:
	if mc.referee == null or not is_instance_valid(mc.referee):
		mc._start_faceoff(mc._pending_faceoff_spot, mc._pending_faceoff_label, true, {}, true)
		return

	# Keep assigning dynamic faceoff positions in real time so bots fill whatever spots human players don't take!
	var team_orders := assign_dynamic_faceoff_slots(mc._stoppage_chosen_spot)
	update_stoppage_markers()

	# While the ref is fading to black into the correct faceoff circle, pause stoppage timeouts cleanly
	if mc._ref_fade_active and mc._ref_fade_stage < 3:
		return

	match mc.stoppage_stage:
		mc.StoppageStage.MANUAL_CALL_SELECT:
			if mc.puck != null and is_instance_valid(mc.puck) and not mc._stoppage_puck_frozen:
				if mc.puck.global_position.y < -0.35 or (not is_puck_reachable_on_ice() and mc.puck.linear_velocity.length() < 2.5):
					mc.puck.hold_for_faceoff(mc._stoppage_puck_pos)
					mc._stoppage_puck_frozen = true
				else:
					mc._stoppage_puck_pos = get_live_stoppage_puck_target(mc._stoppage_puck_pos)
					mc._manual_whistle_puck_pos = mc._stoppage_puck_pos
			if not mc._penalty_wheel_open:
				mc._stoppage_timer -= delta
			if mc._stoppage_timer <= 0.0:
				mc.finish_manual_whistle_no_penalty(true)
				return

		mc.StoppageStage.RETRIEVE_PUCK:
			mc._stoppage_timer -= delta
			if mc.puck != null and is_instance_valid(mc.puck) and not mc._stoppage_puck_frozen:
				if mc.puck.global_position.y < -0.35 or (not is_puck_reachable_on_ice() and mc.puck.linear_velocity.length() < 2.5):
					# Puck slid out of play / into net / below ice — place a playable puck cleanly inside the yellow ring!
					mc.puck.hold_for_faceoff(mc._stoppage_puck_pos)
					mc._stoppage_puck_frozen = true
				else:
					mc._stoppage_puck_pos = get_live_stoppage_puck_target(mc._stoppage_puck_pos)
					if not mc.is_ref_mode:
						mc.referee.call("begin_retrieve_puck", mc._stoppage_puck_pos)
			var d_puck := Vector2(mc.referee.global_position.x - mc._stoppage_puck_pos.x, mc.referee.global_position.z - mc._stoppage_puck_pos.z).length()
			if mc.puck != null and is_instance_valid(mc.puck) and GameConfig.is_point_inside_rink(mc.puck.global_position, 0.25):
				var d_live := Vector2(mc.referee.global_position.x - mc.puck.global_position.x, mc.referee.global_position.z - mc.puck.global_position.z).length()
				d_puck = minf(d_puck, d_live)
			if mc.is_ref_mode:
				var manual_grab := d_puck <= 2.85 and (Input.is_action_just_pressed("shoot") or Input.is_action_just_pressed("aim_high"))
				if d_puck <= 2.10 or manual_grab:
					try_ref_pickup_puck()
					return
				if mc._stoppage_timer <= 0.0:
					begin_ref_timeout_fade(mc._pending_faceoff_spot, mc._pending_faceoff_label, "TOO SLOW! MOVING TO %s..." % mc._pending_faceoff_label)
					return
			else:
				if d_puck <= 1.95:
					try_ref_pickup_puck()
					return
				if mc._stoppage_timer <= 0.0:
					commit_live_faceoff(mc._pending_faceoff_spot, mc._pending_faceoff_label, team_orders)
					return

		mc.StoppageStage.BRING_TO_DOT:
			mc._stoppage_timer -= delta
			if mc.is_ref_mode:
				var near_dot := get_nearest_faceoff_dot_to(mc.referee.global_position)
				var near_pos: Vector3 = near_dot["pos"]
				var near_dist := float(near_dot["dist"])
				var is_correct_dot := Vector2(near_pos.x - mc._pending_faceoff_spot.x, near_pos.z - mc._pending_faceoff_spot.z).length() < 1.2
				# Skating into the correct faceoff circle (or right onto another dot) initiates the draw automatically — no click needed!
				var entered_circle := (is_correct_dot and near_dist <= 3.35) or (not is_correct_dot and near_dist <= 1.95)
				if entered_circle:
					try_ref_set_faceoff_at_current_dot(true)
					return
				if Input.is_action_just_pressed("shoot") or Input.is_action_just_pressed("aim_high"):
					try_ref_set_faceoff_at_current_dot(false)
					return
				if mc._stoppage_timer <= 0.0:
					begin_ref_timeout_fade(mc._pending_faceoff_spot, mc._pending_faceoff_label, "TOO SLOW! MOVING TO %s..." % mc._pending_faceoff_label)
					return
			else:
				var stand_pos: Vector3 = mc.referee.call("get_carry_stand_pos")
				var d_dot := Vector2(mc.referee.global_position.x - stand_pos.x, mc.referee.global_position.z - stand_pos.z).length()
				if d_dot <= 1.55 or mc._stoppage_timer <= 0.0:
					mc.referee.prepare_faceoff(mc._pending_faceoff_spot, true)
					mc.stoppage_stage = mc.StoppageStage.LINEUP_WAIT
					mc._stoppage_lineup_timer = get_effective_lineup_grace()
					mc._faceoff_delay_active = false
					mc._faceoff_delay_timer = 0.0

		mc.StoppageStage.LINEUP_WAIT:
			var everyone_ready := evaluate_faceoff_readiness(skater_list, mc._stoppage_chosen_spot, team_orders)
			if everyone_ready:
				mc._faceoff_delay_active = false
				mc._faceoff_delay_timer = 0.0
				commit_live_faceoff(mc._stoppage_chosen_spot, mc._stoppage_chosen_label, team_orders)
				return

			if mc._stoppage_lineup_timer > 0.0:
				# Grace opportunity window: BOTH teams get a fair chance to line up legally, preventing early puck drop!
				mc._stoppage_lineup_timer = maxf(0.0, mc._stoppage_lineup_timer - delta)
				if mc.is_ref_mode and (Input.is_action_just_pressed("shoot") or Input.is_action_just_pressed("aim_high") or mc._vr_ref_trig_just):
					mc._show_callout("WAIT FOR FAIR FACEOFF LINEUP! (%d/%d READY — %.1fs)" % [mc._faceoff_ready_count, mc._faceoff_total_count, mc._stoppage_lineup_timer], Color(0.45, 0.94, 1.0))
				return

			# Grace expired while one or more players are violating faceoff alignment (encroaching / offside / delaying)!
			if not mc._faceoff_delay_active:
				mc._faceoff_delay_active = true
				mc._faceoff_delay_timer = 0.0
				if mc.is_ref_mode:
					mc._show_callout("FACEOFF VIOLATION! AUTHORITY CLIMBING — [%s] WARN (35%%) / MINOR (65%%/85%%)  •  [%s] START AS-IS" % [GameConfig.get_glyph("free_stick"), GameConfig.get_glyph("shoot")], Color(1.0, 0.80, 0.24))
				else:
					var has_encroach: bool = not mc._faceoff_cherry_pickers.is_empty()
					mc._show_callout("⚠ FACEOFF ENCROACHMENT! GET OUTSIDE CIRCLE & ONSIDE!" if has_encroach else "GET IN POSITION! REF ABOUT TO START PLAY AS-IS!", Color(1.0, 0.42, 0.30) if has_encroach else Color(1.0, 0.78, 0.24))

			mc._faceoff_delay_timer += delta
			if mc.is_ref_mode:
				# Ref authority climbs continuously while skaters violate fair faceoff rules (stunted on Strike 1, ZERO if revoked!)
				if mc.ref_authority_revoked:
					mc.ref_manual_meter = 0.0
				else:
					var climb_rate: float = mc.FACEOFF_DELAY_AUTH_RATE + (0.10 if not mc._faceoff_cherry_pickers.is_empty() else 0.0) + minf(0.08, float(maxi(0, mc._faceoff_unready_skaters.size() - 1)) * 0.04)
					if mc.ref_collusion_stunted:
						climb_rate *= 0.22
					climb_rate *= mc.get_ref_fairness_multiplier()
					mc.ref_manual_meter = minf(1.0, mc.ref_manual_meter + climb_rate * delta)
					if mc.ref_manual_meter > float(mc.ref_stats.get("peak_authority", 0.0)):
						mc.ref_stats["peak_authority"] = mc.ref_manual_meter

				# Ref Option 1: Start play as-is (drop puck with unready skaters caught out of position!)
				if Input.is_action_just_pressed("shoot") or Input.is_action_just_pressed("aim_high") or mc._vr_ref_trig_just:
					try_ref_start_faceoff_as_is()
					return
				# Ref Option 2: Enforce Rule 76 (35% Wave-Out Warning -> 65%/85% 2-Min Faceoff Violation Minor!)
				if Input.is_action_just_pressed("free_stick") or mc._vr_ref_grip_just:
					try_ref_enforce_faceoff_rule()
					return
				# Safety cap so play never deadlocks indefinitely
				if mc._faceoff_delay_timer >= mc.FACEOFF_DELAY_REF_SAFETY_CAP:
					try_ref_start_faceoff_as_is()
					return
			else:
				# AI Ref: Rule 76 escalation tuned by active Ref Bot Behavior (Balanced / Passive / Strict / Home or Away Bias)!
				var warn_delay: float = mc.FACEOFF_DELAY_AI_WARNING / maxf(0.5, float(mc.active_ref_profile.get("faceoff_strictness", 1.0)))
				if mc._faceoff_delay_timer >= warn_delay:
					var tinfo := pick_faceoff_violation_target()
					var off_pc: PlayerController = tinfo.get("skater", null)
					var viol: Dictionary = tinfo.get("violation", {})
					if mc.penalties_enabled and off_pc != null and is_instance_valid(off_pc) and not off_pc.is_goalie:
						var eff_strict: float = float(mc.active_ref_profile.get("faceoff_strictness", 1.0)) * mc.get_ai_ref_team_bias_mult(off_pc.team)
						var team_warns := int(mc._faceoff_warnings.get(off_pc.team, 0))
						var severe := bool(viol.get("severe", false))
						if severe or eff_strict >= 1.15:
							if team_warns >= 1 and eff_strict >= 0.65:
								# 2nd violation on warned team -> NHL Rule 76.6 2-Min Faceoff Violation Minor!
								var reason := "FACEOFF VIOLATION" if str(viol.get("kind", "")) != "DELAY" else "DELAY OF GAME"
								if mc.call_penalty(reason, off_pc, false, false, true):
									return
							elif team_warns == 0 and eff_strict >= 0.55:
								# 1st violation -> Official Faceoff Warning / Wave-Out!
								issue_faceoff_warning(off_pc, viol, false)
								return
					# Passive / lenient ref or minor delay -> drop the puck as-is!
					commit_live_faceoff(mc._stoppage_chosen_spot, mc._stoppage_chosen_label, team_orders)


func sanitize_faceoff_slot_pos(raw_pos: Vector3, spot: Vector3, team_id: int, is_center: bool) -> Vector3:
	var p := GameConfig.clamp_point_inside_rink(Vector3(raw_pos.x, 0.1, raw_pos.z), 1.85)
	# 1. Keep out of both goal nets & immediate goalposts
	if absf(p.x) < GameConfig.GOAL_HALF_WIDTH + 1.25 and absf(p.z) > GameConfig.GOAL_LINE_Z - 1.55:
		var push_side := 1.0 if (p.x >= 0.0 if absf(p.x) > 0.15 else spot.x >= 0.0) else -1.0
		p.x = push_side * (GameConfig.GOAL_HALF_WIDTH + 1.55)
		p = GameConfig.clamp_point_inside_rink(p, 1.85)
	# 2. Enforce legal side of the faceoff line (Rule 76.4)
	if team_id == GameConfig.TEAM_BLUE:
		p.z = minf(p.z, spot.z - (1.45 if is_center else 1.55))
	else:
		p.z = maxf(p.z, spot.z + (1.45 if is_center else 1.55))
	# 3. Ensure non-centermen sit cleanly outside the 4.5m faceoff circle (even near corners/boards!)
	if not is_center:
		var min_r: float = mc.FACEOFF_CIRCLE_RADIUS + 0.55
		var d2 := Vector2(p.x - spot.x, p.z - spot.z)
		var len2 := d2.length()
		if len2 < min_r:
			var dir2 := d2 / len2 if len2 > 0.05 else Vector2(0.0, -1.0 if team_id == GameConfig.TEAM_BLUE else 1.0)
			# Bias toward own defensive side so pushing outside the circle never crosses offside!
			var own_z := -1.0 if team_id == GameConfig.TEAM_BLUE else 1.0
			dir2.y = own_z * maxf(absf(dir2.y), 0.42)
			dir2 = dir2.normalized()
			p.x = spot.x + dir2.x * min_r
			p.z = spot.z + dir2.y * min_r
			p = GameConfig.clamp_point_inside_rink(p, 1.85)
			# If corner boards still pushed it too close to the dot, swing toward center-ice side of the circle
			var d_after := Vector2(p.x - spot.x, p.z - spot.z).length()
			if d_after < min_r - 0.15:
				var inward_x := -signf(spot.x) if absf(spot.x) > 1.0 else 1.0
				var alt_dir := Vector2(inward_x * 0.82, own_z * 0.58).normalized()
				p = GameConfig.clamp_point_inside_rink(Vector3(spot.x + alt_dir.x * min_r, 0.1, spot.z + alt_dir.y * min_r), 1.85)
	return Vector3(p.x, 0.1, p.z)


func assign_dynamic_faceoff_slots(spot: Vector3) -> Dictionary:
	if Vector2(spot.x - mc._faceoff_slot_cache_spot.x, spot.z - mc._faceoff_slot_cache_spot.z).length() > 0.5:
		mc._bot_faceoff_slot_cache.clear()
		mc._faceoff_slot_cache_spot = Vector3(spot.x, 0.0, spot.z)

	var result := {GameConfig.TEAM_BLUE: [], GameConfig.TEAM_CORAL: []}
	for team_id in [GameConfig.TEAM_BLUE, GameConfig.TEAM_CORAL]:
		var humans: Array = []
		var bots: Array = []
		for s in mc._skaters_cache:
			var pc := s as PlayerController
			if pc == null or not is_instance_valid(pc) or pc.team != team_id:
				continue
			if mc.penalty_box_timers.has(pc.player_id) or pc.in_penalty_box or pc.penalty_state == 1:
				continue
			if pc.is_goalie:
				var gz := -GameConfig.GOAL_LINE_Z + 1.4 if team_id == GameConfig.TEAM_BLUE else GameConfig.GOAL_LINE_Z - 1.4
				pc.faceoff_setup_target = Vector3(0.0, 0.1, gz)
				pc.faceoff_setup_look = spot
				continue
			if not pc.is_bot:
				humans.append(pc)
			else:
				bots.append(pc)

		var total_sk := humans.size() + bots.size()
		if total_sk == 0:
			continue

		var slot_positions: Array[Vector3] = []
		for i in range(total_sk):
			var off: Vector2 = mc.FACEOFF_SLOT_OFFSETS[i % mc.FACEOFF_SLOT_OFFSETS.size()]
			var raw := Vector3(spot.x + off.x, 0.1, spot.z - off.y) if team_id == GameConfig.TEAM_BLUE else Vector3(spot.x - off.x, 0.1, spot.z + off.y)
			slot_positions.append(sanitize_faceoff_slot_pos(raw, spot, team_id, i == 0))

		var slot_owner: Array = []
		slot_owner.resize(total_sk)
		for i in range(total_sk):
			slot_owner[i] = null

		# 1. Human skaters claim whichever open slot they skate closest to (Center OR Wing — letting another player or bot take the draw!)
		while not humans.is_empty():
			var best_h: PlayerController = null
			var best_slot := -1
			var best_d := INF
			for h in humans:
				var hp: PlayerController = h
				for si in range(total_sk):
					if slot_owner[si] != null:
						continue
					var d := Vector2(hp.global_position.x - slot_positions[si].x, hp.global_position.z - slot_positions[si].z).length()
					if d < best_d:
						best_d = d
						best_h = hp
						best_slot = si
			if best_h == null or best_slot < 0:
				break
			slot_owner[best_slot] = best_h
			best_h.faceoff_setup_target = slot_positions[best_slot]
			best_h.faceoff_setup_look = spot
			if best_h == mc.local_player:
				mc._stoppage_local_slot = best_slot
			humans.erase(best_h)

		# 2. Sticky Bot Assignment: keep bots in their previously assigned open slot so they NEVER swap mid-skate!
		var remaining_bots: Array = []
		for b in bots:
			var bp: PlayerController = b
			var prev_si := int(mc._bot_faceoff_slot_cache.get(bp.player_id, -1))
			if prev_si >= 0 and prev_si < total_sk and slot_owner[prev_si] == null:
				slot_owner[prev_si] = bp
			else:
				remaining_bots.append(bp)

		# 3. Assign newly unassigned bots by global shortest (bot, open_slot) pair distance!
		while not remaining_bots.is_empty():
			var best_b: PlayerController = null
			var best_si := -1
			var best_d := INF
			for b in remaining_bots:
				var bp: PlayerController = b
				for si in range(total_sk):
					if slot_owner[si] != null:
						continue
					var d := Vector2(bp.global_position.x - slot_positions[si].x, bp.global_position.z - slot_positions[si].z).length()
					if d < best_d:
						best_d = d
						best_b = bp
						best_si = si
			if best_b == null or best_si < 0:
				break
			slot_owner[best_si] = best_b
			remaining_bots.erase(best_b)

		# 4. 2-opt uncrossing pass on newly-cached bots (only swaps if it saves a large > 3.2m total distance!)
		for a_si in range(total_sk):
			var ba := slot_owner[a_si] as PlayerController
			if ba == null or not ba.is_bot:
				continue
			for b_si in range(a_si + 1, total_sk):
				var bb := slot_owner[b_si] as PlayerController
				if bb == null or not bb.is_bot:
					continue
				var cur_cost := Vector2(ba.global_position.x - slot_positions[a_si].x, ba.global_position.z - slot_positions[a_si].z).length() \
					+ Vector2(bb.global_position.x - slot_positions[b_si].x, bb.global_position.z - slot_positions[b_si].z).length()
				var swap_cost := Vector2(ba.global_position.x - slot_positions[b_si].x, ba.global_position.z - slot_positions[b_si].z).length() \
					+ Vector2(bb.global_position.x - slot_positions[a_si].x, bb.global_position.z - slot_positions[a_si].z).length()
				var margin := 0.35 if (not mc._bot_faceoff_slot_cache.has(ba.player_id) or not mc._bot_faceoff_slot_cache.has(bb.player_id)) else 3.8
				if swap_cost + margin < cur_cost:
					slot_owner[a_si] = bb
					slot_owner[b_si] = ba
					ba = bb

		for si in range(total_sk):
			var owner := slot_owner[si] as PlayerController
			if owner != null and owner.is_bot:
				owner.faceoff_setup_target = slot_positions[si]
				owner.faceoff_setup_look = spot
				mc._bot_faceoff_slot_cache[owner.player_id] = si

		var ordered: Array = []
		for owner in slot_owner:
			if owner != null:
				ordered.append(owner)
		result[team_id] = ordered
	return result


func commit_live_faceoff(spot: Vector3, spot_label: String, team_orders: Dictionary) -> void:
	mc.stoppage_stage = mc.StoppageStage.NONE
	hide_stoppage_markers()
	mc._last_skate_pos.clear()
	mc._start_faceoff(spot, spot_label, true, team_orders, true)
