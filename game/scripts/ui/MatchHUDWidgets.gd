class_name MatchHUDWidgets
extends RefCounted

# Custom CanvasItem / Control widgets used by MatchHUD:
# AimReticle, TurboFireDial, ScreenIndicators, PenaltyWheel, and AuthorityDeltaOverlay.

const PENALTY_WHEEL_OPTIONS := [
	{"id": "TRIPPING", "label": "TRIPPING", "sub": "Hand strikes knee", "cost": 0.65, "color": Color(1.0, 0.72, 0.20)},
	{"id": "INTERFERENCE", "label": "INTERFERENCE", "sub": "Crossed arms", "cost": 0.60, "color": Color(1.0, 0.46, 0.34)},
	{"id": "BOARDING", "label": "BOARDING", "sub": "Fist into palm", "cost": 0.75, "color": Color(1.0, 0.34, 0.48)},
	{"id": "GOALIE INTERFERENCE", "label": "GOALIE INTERF.", "sub": "Crease sweep", "cost": 0.80, "color": Color(0.74, 0.46, 1.0)},
	{"id": "ABUSE OF OFFICIAL", "label": "ABUSE OF REF", "sub": "Hands on hips", "cost": 0.55, "color": Color(1.0, 0.26, 0.26)},
	{"id": "REF'S DISCRETION", "label": "DISCRETION", "sub": "Raised point", "cost": 0.95, "color": Color(0.28, 0.88, 1.0)},
]


class AimReticle extends Control:
	var _aim_high: bool = false
	var _ref_call_active: bool = false
	var _ref_call_kind: String = "none"
	var _ref_call_ratio: float = 0.0
	var _ref_call_locked: bool = false
	var _inner_timer_active: bool = false
	var _inner_timer_ratio: float = 0.0
	var _inner_timer_color: Color = Color(0.45, 0.94, 1.0)
	var _whistle_hold: float = 0.0
	var _spin_angle: float = 0.0
	var _pulse_timer: float = 0.0
	var _pulse_duration: float = 0.34
	var _pulse_color: Color = Color(1.0, 0.86, 0.24)
	var _pulse_kind: String = ""

	func trigger_action_pulse(color: Color, kind: String = "success") -> void:
		_pulse_color = color
		_pulse_kind = kind
		_pulse_duration = 0.42 if kind == "perfect" else (0.30 if kind == "wild" or kind == "denied" else 0.34)
		_pulse_timer = _pulse_duration
		queue_redraw()

	func set_aim_high(enabled: bool) -> void:
		if _aim_high != enabled:
			_aim_high = enabled
			queue_redraw()

	func set_whistle_hold(ratio: float) -> void:
		var clamped := clampf(ratio, 0.0, 1.0)
		if absf(_whistle_hold - clamped) > 0.004 or (clamped == 0.0 and _whistle_hold != 0.0):
			_whistle_hold = clamped
			queue_redraw()

	func set_inner_timer(active: bool, ratio: float, color: Color) -> void:
		var clamped := clampf(ratio, 0.0, 1.0)
		var changed := (_inner_timer_active != active) or (absf(_inner_timer_ratio - clamped) > 0.006) or (_inner_timer_color != color)
		_inner_timer_active = active
		_inner_timer_ratio = clamped
		_inner_timer_color = color
		if changed:
			queue_redraw()

	func _draw_inner_timer_circle(c: Vector2) -> void:
		if not _inner_timer_active or _inner_timer_ratio <= 0.005:
			return
		var r_in := 13.5
		draw_arc(c, r_in, 0.0, TAU, 36, Color(0.06, 0.10, 0.18, 0.62), 3.8, true)
		var a0 := -PI * 0.5
		var a1 := a0 + _inner_timer_ratio * TAU
		var col := _inner_timer_color
		if _inner_timer_ratio < 0.25:
			col = col.lerp(Color(1.0, 0.34, 0.24), clampf((0.25 - _inner_timer_ratio) / 0.25, 0.0, 0.75))
		draw_arc(c, r_in, a0, a1, maxi(8, int(ceil(_inner_timer_ratio * 36.0))), col, 2.4, true)

	func set_ref_call_target(active: bool, kind: String, ratio: float, locked: bool) -> void:
		var changed := (_ref_call_active != active) or (_ref_call_kind != kind) or (_ref_call_locked != locked) or (absf(_ref_call_ratio - ratio) > 0.008)
		_ref_call_active = active
		_ref_call_kind = kind
		_ref_call_ratio = clampf(ratio, 0.0, 1.0)
		_ref_call_locked = locked
		if changed:
			queue_redraw()

	func _process(delta: float) -> void:
		var dirty := false
		if _ref_call_active:
			var speed := 5.6 if _ref_call_kind == "blind_guess" else 3.4
			_spin_angle = fmod(_spin_angle + delta * speed, TAU)
			dirty = true
		if _pulse_timer > 0.0:
			_pulse_timer = maxf(0.0, _pulse_timer - delta)
			dirty = true
		if dirty:
			queue_redraw()

	func _draw_action_pulse(c: Vector2) -> void:
		if _pulse_timer <= 0.001 or _pulse_duration <= 0.001:
			return
		var t := 1.0 - clampf(_pulse_timer / _pulse_duration, 0.0, 1.0)
		var alpha := clampf((1.0 - t) * (1.0 - t * 0.35), 0.0, 1.0)
		var col := Color(_pulse_color.r, _pulse_color.g, _pulse_color.b, alpha * 0.95)
		var outline := Color(0.05, 0.10, 0.18, alpha * 0.72)
		if _pulse_kind == "perfect":
			var r_outer := lerpf(10.0, 34.0, t)
			var r_inner := lerpf(6.0, 22.0, t)
			draw_arc(c, r_outer, 0.0, TAU, 36, outline, 4.4, true)
			draw_arc(c, r_outer, 0.0, TAU, 36, col, 2.4, true)
			draw_arc(c, r_inner, 0.0, TAU, 28, Color(1.0, 0.96, 0.65, alpha * 0.75), 1.8, true)
			for i in range(4):
				var ang := float(i) * (PI * 0.5) + PI * 0.25
				var dir := Vector2(cos(ang), sin(ang))
				draw_line(c + dir * (r_outer - 3.0), c + dir * (r_outer + 7.5), outline, 3.8, true)
				draw_line(c + dir * (r_outer - 2.5), c + dir * (r_outer + 7.0), col, 2.0, true)
		elif _pulse_kind == "wild" or _pulse_kind == "denied":
			var r_err := lerpf(13.0, 24.0, t)
			var jitter := Vector2(sin(t * 34.0) * (1.0 - t) * 3.2, 0.0)
			var ce := c + jitter
			draw_arc(ce, r_err, 0.0, TAU, 28, outline, 4.0, true)
			draw_arc(ce, r_err, 0.0, TAU, 28, col, 2.2, true)
			for i in range(4):
				var ang := float(i) * (PI * 0.5) + PI * 0.25
				var dir := Vector2(cos(ang), sin(ang))
				draw_line(ce + dir * 6.0, ce + dir * 13.0, col, 2.0, true)
		elif _pulse_kind == "pass":
			var r_p := lerpf(9.0, 24.0, t)
			draw_arc(c, r_p, 0.0, TAU, 32, outline, 3.8, true)
			draw_arc(c, r_p, 0.0, TAU, 32, col, 2.1, true)
		else:
			var r_s := lerpf(11.0, 29.0, t)
			draw_arc(c, r_s, 0.0, TAU, 32, outline, 4.0, true)
			draw_arc(c, r_s, 0.0, TAU, 32, col, 2.3, true)

	func _get_ref_target_color() -> Color:
		if _ref_call_kind == "blind_guess":
			return Color(1.0, 0.22, 0.20, 0.98) if _ref_call_locked else Color(0.96, 0.26, 0.24, 0.88)
		if _ref_call_kind == "clean_seen":
			return Color(1.0, 0.88, 0.24, 0.96)
		if _ref_call_kind == "stoppage":
			return Color(1.0, 0.64, 0.18, 0.95)
		if _ref_call_kind == "faceoff_drop":
			return Color(0.28, 0.96, 0.68, 0.95)
		return Color(1.0, 1.0, 1.0, 0.85)

	func _draw() -> void:
		var c := size * 0.5
		_draw_action_pulse(c)
		if _whistle_hold > 0.005:
			# Closing radial wheel shrinking smoothly around the reticle while holding F to blow manual whistle!
			var h := clampf(_whistle_hold, 0.0, 1.0)
			var r_close := lerpf(46.0, 15.0, h)
			var col_w := Color(1.0, 0.84, 0.24, 0.96).lerp(Color(0.32, 0.98, 1.0, 1.0), clampf((h - 0.55) / 0.45, 0.0, 1.0))
			draw_arc(c, r_close, 0.0, TAU, 44, Color(0.05, 0.10, 0.18, 0.68), 5.6, true)
			draw_arc(c, r_close, -PI * 0.5, -PI * 0.5 + h * TAU, maxi(10, int(ceil(h * 44.0))), col_w, 3.6, true)
			# 4 closing calipers squeezing inward toward the center reticle
			for i in range(4):
				var ang := float(i) * (PI * 0.5) + h * 0.65
				var dir := Vector2(cos(ang), sin(ang))
				draw_line(c + dir * (r_close - 4.0), c + dir * (r_close + 7.0), Color(0.05, 0.10, 0.18, 0.78), 4.2, true)
				draw_line(c + dir * (r_close - 3.5), c + dir * (r_close + 6.5), col_w, 2.2, true)
			var font := ThemeDB.fallback_font
			var lbl := "BLOWING!" if h >= 0.92 else "WHISTLE"
			var lsz := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
			var lpos := c + Vector2(-lsz.x * 0.5, r_close + 15.0)
			draw_string_outline(font, lpos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0.04, 0.08, 0.16, 0.92))
			draw_string(font, lpos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col_w)

		if _ref_call_active:
			var col := _get_ref_target_color()
			var r := 21.0 if (_ref_call_kind == "blind_guess" and _ref_call_locked) else 25.0
			# Subtle translucent dark backing ring
			draw_arc(c, r, 0.0, TAU, 40, Color(0.06, 0.10, 0.18, 0.58), 4.6, true)
			# Draining remaining-time dropoff arc (clockwise from 12 o'clock)
			if _ref_call_ratio > 0.01:
				var a0 := -PI * 0.5
				var a1 := a0 + _ref_call_ratio * TAU
				draw_arc(c, r, a0, a1, maxi(8, int(ceil(_ref_call_ratio * 36.0))), col, 3.0, true)
			# 4 spinning precision target brackets rotating around the reticle!
			for i in range(4):
				var ang := _spin_angle + float(i) * (PI * 0.5)
				var dir := Vector2(cos(ang), sin(ang))
				var p_in := c + dir * (r - 6.5)
				var p_out := c + dir * (r + 5.5)
				draw_line(p_in, p_out, Color(0.06, 0.10, 0.18, 0.72), 4.2, true)
				draw_line(p_in, p_out, col, 2.2, true)
				# Small curved arc segment spinning along the ring
				draw_arc(c, r - 4.0, ang - 0.20, ang + 0.20, 8, col, 2.0, true)
			# Inner cycling-down countdown circle inside the spinning reticle!
			_draw_inner_timer_circle(c)
			# Center target dot
			draw_circle(c, 4.4, Color(0.06, 0.10, 0.18, 0.80))
			draw_circle(c, 2.7, col)
			return

		# Inner cycling-down countdown circle when a non-call ref timer is active (e.g. lineup grace / recovery / drop window)
		_draw_inner_timer_circle(c)

		if not _aim_high:
			# On-Ice Aim: compact center dot + subtle flat horizontal ice ticks
			draw_line(c + Vector2(-13.0, 0.0), c + Vector2(-8.0, 0.0), Color(0.08, 0.16, 0.28, 0.75), 3.2, true)
			draw_line(c + Vector2(8.0, 0.0), c + Vector2(13.0, 0.0), Color(0.08, 0.16, 0.28, 0.75), 3.2, true)
			draw_line(c + Vector2(-12.5, 0.0), c + Vector2(-8.5, 0.0), Color(1.0, 1.0, 1.0, 0.85), 1.6, true)
			draw_line(c + Vector2(8.5, 0.0), c + Vector2(12.5, 0.0), Color(1.0, 1.0, 1.0, 0.85), 1.6, true)
			draw_circle(c, 4.8, Color(0.08, 0.16, 0.28, 0.82))
			draw_circle(c, 3.1, Color(1.0, 1.0, 1.0, 0.94))
		else:
			# Elevated Target Aim: glowing golden-orange precision ring + 4 cardinal ticks
			draw_circle(c, 12.0, Color(1.0, 0.84, 0.22, 0.16))
			draw_arc(c, 12.0, 0.0, TAU, 36, Color(0.08, 0.14, 0.24, 0.72), 4.2, true)
			draw_arc(c, 12.0, 0.0, TAU, 36, Color(1.0, 0.48, 0.20, 0.96), 2.4, true)
			for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(c + dir * 9.5, c + dir * 17.5, Color(0.08, 0.14, 0.24, 0.72), 3.8, true)
				draw_line(c + dir * 10.0, c + dir * 17.0, Color(1.0, 0.86, 0.24, 0.96), 2.0, true)
			draw_circle(c, 3.8, Color(0.08, 0.14, 0.24, 0.80))
			draw_circle(c, 2.4, Color(1.0, 0.92, 0.34, 1.0))


class TurboFireDial extends Control:
	var _ratio: float = 1.0
	var _active: bool = false
	var _usable: bool = true
	var _goalie_stamina: bool = false
	var _threshold_ratio: float = 0.25
	var _pulse_t: float = 0.0
	var _denied_flash_t: float = 0.0

	func set_state(ratio: float, active: bool, usable: bool, goalie_stamina: bool = false, threshold_ratio: float = 0.25) -> void:
		var clamped_r := clampf(ratio, 0.0, 1.0)
		var clamped_th := clampf(threshold_ratio, 0.05, 0.90)
		var changed := (not is_equal_approx(_ratio, clamped_r)) or (_active != active) or (_usable != usable) or (_goalie_stamina != goalie_stamina) or (not is_equal_approx(_threshold_ratio, clamped_th))
		_ratio = clamped_r
		_active = active
		_usable = usable
		_goalie_stamina = goalie_stamina
		_threshold_ratio = clamped_th
		if changed:
			queue_redraw()

	func trigger_denied_flash() -> void:
		_denied_flash_t = 0.30
		queue_redraw()

	func _process(delta: float) -> void:
		var redraw := false
		if _active:
			_pulse_t += delta * 10.0
			redraw = true
		if _denied_flash_t > 0.0:
			_denied_flash_t = maxf(0.0, _denied_flash_t - delta)
			redraw = true
		if redraw:
			queue_redraw()

	func get_dial_color() -> Color:
		if _denied_flash_t > 0.0:
			return Color(1.0, 0.22, 0.22) # Bright red flash: action blocked by low stamina
		if not _usable:
			return Color(0.94, 0.26, 0.24) # Red: exhausted (below minimum usable threshold)
		if _active:
			return Color(1.0, 0.62, 0.16) # Amber-orange: actively spending Stamina
		if _ratio >= 0.995:
			return Color(0.22, 0.88, 0.44) # Green: full Stamina
		return Color(1.0, 0.86, 0.20) # Yellow: recharging Stamina

	func _draw() -> void:
		var shake_x := sin(_denied_flash_t * 68.0) * 4.5 * (_denied_flash_t / 0.30) if _denied_flash_t > 0.0 else 0.0
		var c := size * 0.5 + Vector2(shake_x, 0.0)
		var radius := minf(size.x, size.y) * 0.41
		var dial_col := get_dial_color()

		# Frosted dark circular badge backing
		draw_circle(c, radius + 5.5, Color(0.06, 0.12, 0.22, 0.76))
		var ring_col := Color(1.0, 0.34, 0.34, 0.85) if _denied_flash_t > 0.0 else Color(1.0, 1.0, 1.0, 0.28)
		draw_arc(c, radius + 5.5, 0.0, TAU, 40, ring_col, 2.2 if _denied_flash_t > 0.0 else 2.0, true)

		# Dial background track
		draw_arc(c, radius, 0.0, TAU, 44, Color(0.20, 0.28, 0.40, 0.85), 6.5, true)

		# Radial Stamina fill arc (fills & drains clockwise from 12 o'clock)
		if _ratio > 0.005:
			var start_a := -PI * 0.5
			var end_a := start_a + _ratio * TAU
			var pts := maxi(8, int(ceil(_ratio * 48.0)))
			draw_arc(c, radius, start_a, end_a, pts, dial_col, 7.0, true)

		# Minimum usable threshold notch
		var notch_a := -PI * 0.5 + _threshold_ratio * TAU
		var notch_dir := Vector2(cos(notch_a), sin(notch_a))
		draw_line(c + notch_dir * (radius - 4.2), c + notch_dir * (radius + 4.2), Color(1.0, 1.0, 1.0, 0.75), 2.0, true)

		# Center icon: goalie shield emblem when in Goalie Stamina mode, crisp lightning bolt for Skaters/Refs!
		var pulse := 1.0 + (sin(_pulse_t) * 0.06 if _active else 0.0)
		var sc := radius * 0.56 * pulse
		if _goalie_stamina:
			var shield_pts := PackedVector2Array([
				Vector2(0.0, -0.95),
				Vector2(0.76, -0.62),
				Vector2(0.68, 0.16),
				Vector2(0.0, 0.96),
				Vector2(-0.68, 0.16),
				Vector2(-0.76, -0.62),
			])
			var xform_s := PackedVector2Array()
			xform_s.resize(shield_pts.size())
			for i in range(shield_pts.size()):
				xform_s[i] = c + shield_pts[i] * sc
			var s_col := dial_col if _ratio > 0.02 else Color(0.45, 0.52, 0.62, 0.65)
			draw_colored_polygon(xform_s, s_col)
			var inner_s := PackedVector2Array()
			inner_s.resize(shield_pts.size())
			for i in range(shield_pts.size()):
				inner_s[i] = c + shield_pts[i] * (sc * 0.56)
			var si_col := s_col.lightened(0.42)
			si_col.a = 0.90 if _ratio > 0.02 else 0.35
			draw_colored_polygon(inner_s, si_col)
			return

		# Crisp stamina lightning bolt icon
		var bolt_pts := PackedVector2Array([
			Vector2(0.16, -0.96),
			Vector2(-0.56, 0.08),
			Vector2(-0.04, 0.08),
			Vector2(-0.20, 0.96),
			Vector2(0.58, -0.10),
			Vector2(0.06, -0.10),
		])
		var xform_bolt := PackedVector2Array()
		xform_bolt.resize(bolt_pts.size())
		for i in range(bolt_pts.size()):
			xform_bolt[i] = c + bolt_pts[i] * sc
		var bolt_col := dial_col if _ratio > 0.02 else Color(0.45, 0.52, 0.62, 0.65)
		draw_colored_polygon(xform_bolt, bolt_col)
		var inner_bolt := PackedVector2Array()
		inner_bolt.resize(bolt_pts.size())
		for i in range(bolt_pts.size()):
			inner_bolt[i] = c + bolt_pts[i] * (sc * 0.55)
		var inner_col := bolt_col.lightened(0.42)
		inner_col.a = 0.88 if _ratio > 0.02 else 0.35
		draw_colored_polygon(inner_bolt, inner_col)


class ScreenIndicators extends Control:
	var _puck_data: Dictionary = {}
	var _teammates_data: Array = []
	var _pulse_t: float = 0.0
	var _had_visible: bool = false

	func set_indicator_data(puck_data: Dictionary, teammates_data: Array) -> void:
		var has_vis := bool(puck_data.get("visible", false)) or not teammates_data.is_empty()
		_puck_data = puck_data
		_teammates_data = teammates_data
		if has_vis or _had_visible:
			_had_visible = has_vis
			queue_redraw()

	func _process(delta: float) -> void:
		if bool(_puck_data.get("visible", false)):
			_pulse_t += delta * 6.0

	func _edge_pos(dir: Vector2, pad_x: float, pad_y: float) -> Vector2:
		var c := size * 0.5
		var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.DOWN
		var max_x := maxf(40.0, c.x - pad_x)
		var max_y := maxf(40.0, c.y - pad_y)
		# Smooth superellipse-clamped edge position so arrows glide smoothly around corners
		var sx := absf(d.x) / max_x
		var sy := absf(d.y) / max_y
		var t := 1.0 / maxf(pow(pow(sx, 3.0) + pow(sy, 3.0), 1.0 / 3.0), 0.0001)
		return c + d * t

	func _draw() -> void:
		if size.x < 10.0 or size.y < 10.0:
			return
		var font := ThemeDB.fallback_font

		# 1. Teammate indicators (subtle overhead chevron on-screen, directional edge pointer off-screen)
		for mate in _teammates_data:
			var in_view := bool(mate.get("in_view", false))
			var col: Color = mate.get("color", Color(0.24, 0.84, 1.0))
			var mname := str(mate.get("name", "TEAM")).replace("[BOT] ", "").to_upper()
			var dist_m := int(round(float(mate.get("dist", 0.0))))
			var is_g := bool(mate.get("is_goalie", false))

			if in_view:
				var sp: Vector2 = mate.get("screen_pos", Vector2.ZERO)
				if sp.x < 12.0 or sp.x > size.x - 12.0 or sp.y < 12.0 or sp.y > size.y - 12.0:
					continue
				# Compact downward chevron above teammate's head
				var tip := sp + Vector2(0.0, -4.0)
				var chev := PackedVector2Array([
					tip,
					tip + Vector2(-7.5, -10.5),
					tip + Vector2(7.5, -10.5),
				])
				var chev_bg := PackedVector2Array([
					tip + Vector2(0.0, 2.0),
					tip + Vector2(-9.5, -12.0),
					tip + Vector2(9.5, -12.0),
				])
				draw_colored_polygon(chev_bg, Color(0.06, 0.12, 0.22, 0.78))
				draw_colored_polygon(chev, col.lightened(0.15))
				var tag := "G" if is_g else ("%s %dm" % [mname, dist_m])
				var fsize := 11
				var tsize := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
				var tpos := Vector2(sp.x - tsize.x * 0.5, tip.y - 15.0)
				draw_string_outline(font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 4, Color(0.06, 0.12, 0.22, 0.88))
				draw_string(font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col.lightened(0.32))
			elif not is_g:
				# Off-screen skater teammate edge pointer (super helpful for Drop Passes & One-Timers!)
				var dir: Vector2 = mate.get("dir", Vector2.LEFT)
				var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.LEFT
				var perp := Vector2(-d.y, d.x)
				var pos := _edge_pos(d, 54.0, 62.0)

				var arrow_tip := pos + d * 21.0
				var arrow_pts := PackedVector2Array([
					arrow_tip,
					pos + d * 8.0 + perp * 8.0,
					pos + d * 8.0 - perp * 8.0,
				])
				draw_colored_polygon(arrow_pts, col.lightened(0.18))
				draw_circle(pos, 13.0, Color(0.06, 0.12, 0.22, 0.80))
				draw_arc(pos, 13.0, 0.0, TAU, 24, col.lightened(0.12), 2.2, true)

				var initial := mname.substr(0, 1) if not mname.is_empty() else "T"
				var isz := font.get_string_size(initial, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
				draw_string(font, pos + Vector2(-isz.x * 0.5, 4.5), initial, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

				var lbl := "%s %dm" % [mname, dist_m]
				var lsz := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
				var lpos := pos - d * 22.0 + Vector2(-lsz.x * 0.5, 4.0)
				lpos.x = clampf(lpos.x, 12.0, size.x - lsz.x - 12.0)
				lpos.y = clampf(lpos.y, 20.0, size.y - 12.0)
				draw_string_outline(font, lpos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0.06, 0.12, 0.22, 0.88))
				draw_string(font, lpos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col.lightened(0.28))

		# 2. Puck indicator: on-screen Ref sight reticle (Red -> Yellow -> Green scale + Too-Close pulse) OR off-screen edge arrow!
		if bool(_puck_data.get("visible", false)):
			var dist_m := int(round(float(_puck_data.get("dist", 0.0))))
			var is_power := bool(_puck_data.get("is_power", false))
			var is_ref_hl := bool(_puck_data.get("ref_highlight", false))
			var sight_q := clampf(float(_puck_data.get("sight_quality", 1.0)), 0.0, 1.0)
			var sight_blocked := bool(_puck_data.get("sight_blocked", false))
			var too_close := is_ref_hl and bool(_puck_data.get("too_close", false))
			var sight_col: Color
			if sight_q < 0.5:
				sight_col = Color(1.0, 0.24, 0.24).lerp(Color(1.0, 0.86, 0.20), sight_q * 2.0)
			else:
				sight_col = Color(1.0, 0.86, 0.20).lerp(Color(0.22, 0.95, 0.54), (sight_q - 0.5) * 2.0)
			# When the ref is in the middle of play / too close, shift color toward warning amber-orange (unless already red/no-sight)
			var ind_col := Color(1.0, 0.56, 0.14) if (too_close and sight_q >= 0.28) else sight_col

			if bool(_puck_data.get("in_view", false)) and is_ref_hl:
				var sp: Vector2 = _puck_data.get("screen_pos", Vector2.ZERO)
				if sp.x >= 10.0 and sp.x <= size.x - 10.0 and sp.y >= 10.0 and sp.y <= size.y - 10.0:
					var no_sight := sight_q < 0.28
					var pulse_spd := 1.45 if (no_sight or too_close) else 1.0
					var pulse_amp := 0.12 if (no_sight or too_close) else 0.07
					var pulse := 1.0 + sin(_pulse_t * pulse_spd) * pulse_amp
					var hr := clampf(lerpf(22.0, 12.0, clampf(float(dist_m) / 28.0, 0.0, 1.0)), 12.0, 22.0) * pulse
					var col := Color(ind_col.r, ind_col.g, ind_col.b, 0.95)
					var diamond := PackedVector2Array([
						sp + Vector2(0.0, -hr),
						sp + Vector2(hr, 0.0),
						sp + Vector2(0.0, hr),
						sp + Vector2(-hr, 0.0),
						sp + Vector2(0.0, -hr),
					])
					draw_polyline(diamond, Color(0.06, 0.10, 0.18, 0.78), 4.4, true)
					draw_polyline(diamond, col, 2.4, true)
					if too_close:
						# Radiating outer push-back pulse ring + outward corner chevrons indicating ref is too close to play!
						var wave := fposmod(_pulse_t * 0.42, 1.0)
						var r_out := hr + 4.0 + wave * 11.0
						var wave_a := (1.0 - wave) * 0.78
						var outer_d := PackedVector2Array([
							sp + Vector2(0.0, -r_out),
							sp + Vector2(r_out, 0.0),
							sp + Vector2(0.0, r_out),
							sp + Vector2(-r_out, 0.0),
							sp + Vector2(0.0, -r_out),
						])
						draw_polyline(outer_d, Color(ind_col.r, ind_col.g, ind_col.b, wave_a), 2.0, true)
						var ch_off := hr + 5.0
						var ch_sz := 4.5
						for dir_v in [Vector2(0.0, -1.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(-1.0, 0.0)]:
							var dv: Vector2 = dir_v
							var pv := Vector2(-dv.y, dv.x)
							var tip := sp + dv * (ch_off + ch_sz)
							var chev := PackedVector2Array([
								sp + dv * ch_off - pv * ch_sz,
								tip,
								sp + dv * ch_off + pv * ch_sz,
							])
							draw_polyline(chev, Color(0.06, 0.10, 0.18, 0.72), 3.4, true)
							draw_polyline(chev, col, 1.8, true)
					if no_sight:
						# Diagonal slash across the red reticle when line of sight is blocked/lost!
						var sl := hr * 0.62
						draw_line(sp + Vector2(-sl, sl), sp + Vector2(sl, -sl), Color(0.06, 0.10, 0.18, 0.85), 4.0, true)
						draw_line(sp + Vector2(-sl, sl), sp + Vector2(sl, -sl), col, 2.2, true)
					var tag := ""
					if no_sight:
						tag = ("BLOCKED %dm" % dist_m) if (sight_blocked and dist_m >= 10) else ("BLOCKED" if sight_blocked else (("NO SIGHT %dm" % dist_m) if dist_m >= 10 else "NO SIGHT"))
					elif too_close:
						tag = "TOO CLOSE"
					elif dist_m >= 10:
						tag = "PUCK %dm" % dist_m
					if not tag.is_empty():
						var tsz := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
						var tag_pad := 15.0 if too_close else 6.0
						var tpos := Vector2(sp.x - tsz.x * 0.5, sp.y - hr - tag_pad)
						draw_string_outline(font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0.06, 0.10, 0.18, 0.88))
						draw_string(font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
			else:
				var dir: Vector2 = _puck_data.get("dir", Vector2.DOWN)
				var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.DOWN
				var perp := Vector2(-d.y, d.x)
				var accent := ind_col if is_ref_hl else (Color(1.0, 0.88, 0.22) if is_power else Color(0.26, 0.96, 1.0))
				var pulse := 1.0 + (sin(_pulse_t * (1.35 if is_ref_hl else 1.0)) * (0.11 if is_ref_hl else 0.08) if (dist_m < 10 or is_power or is_ref_hl) else 0.0)
				var pos := _edge_pos(d, 58.0, 66.0)

				# Outer directional arrowhead pointing toward the puck
				var tip := pos + d * (28.0 * pulse)
				var base := pos + d * (13.0 * pulse)
				var arrow_bg := PackedVector2Array([
					tip + d * 2.5,
					base - d * 1.5 + perp * (12.0 * pulse),
					base - d * 1.5 - perp * (12.0 * pulse),
				])
				var arrow_fg := PackedVector2Array([
					tip,
					base + perp * (9.5 * pulse),
					base - perp * (9.5 * pulse),
				])
				draw_colored_polygon(arrow_bg, Color(0.06, 0.12, 0.22, 0.85))
				draw_colored_polygon(arrow_fg, accent)

				# Circular badge with stylized mini puck icon inside
				var r := 17.0 * pulse
				draw_circle(pos, r, Color(0.06, 0.12, 0.22, 0.88))
				draw_arc(pos, r, 0.0, TAU, 28, accent, 2.6, true)
				if too_close:
					var wave := fposmod(_pulse_t * 0.42, 1.0)
					draw_arc(pos, r + 3.0 + wave * 10.0, 0.0, TAU, 28, Color(accent.r, accent.g, accent.b, (1.0 - wave) * 0.78), 2.0, true)

				# Stylized navy puck disc + glowing rim
				var puck_pts := PackedVector2Array()
				for i in range(16):
					var a := float(i) * TAU / 16.0
					puck_pts.append(pos + Vector2(cos(a) * 9.5, sin(a) * 5.2))
				draw_colored_polygon(puck_pts, Color(0.16, 0.22, 0.34))
				draw_polyline(puck_pts + PackedVector2Array([puck_pts[0]]), accent, 2.0, true)

				if is_ref_hl and sight_q < 0.30:
					draw_line(pos + Vector2(-9.5, 9.5), pos + Vector2(9.5, -9.5), Color(0.06, 0.12, 0.22, 0.90), 4.0, true)
					draw_line(pos + Vector2(-9.5, 9.5), pos + Vector2(9.5, -9.5), accent, 2.2, true)

				var p_lbl := ("NO SIGHT %dm" % dist_m) if (is_ref_hl and sight_q < 0.30) else (("TOO CLOSE %dm" % dist_m) if too_close else ("%dm" % dist_m))
				var psz := font.get_string_size(p_lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
				var ppos := pos - d * 25.0 + Vector2(-psz.x * 0.5, 4.0)
				ppos.x = clampf(ppos.x, 12.0, size.x - psz.x - 12.0)
				ppos.y = clampf(ppos.y, 20.0, size.y - 12.0)
				draw_string_outline(font, ppos, p_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0.06, 0.12, 0.22, 0.90))
				draw_string(font, ppos, p_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, accent)


class PenaltyWheel extends Control:
	var selected_idx: int = -1
	var target_name: String = ""
	var cursor_vec: Vector2 = Vector2.ZERO
	var current_auth: float = 1.0
	var center_penalty_text: String = "FLICK TO PICK"
	var _anim_t: float = 0.0

	func set_wheel_state(idx: int, tgt_name: String, cvec: Vector2, auth: float = 1.0) -> void:
		selected_idx = idx
		target_name = tgt_name
		cursor_vec = cvec
		current_auth = auth
		if idx >= 0 and idx < PENALTY_WHEEL_OPTIONS.size():
			center_penalty_text = str(PENALTY_WHEEL_OPTIONS[idx]["label"])
		else:
			center_penalty_text = "FLICK TO PICK"
		queue_redraw()

	func _process(delta: float) -> void:
		if visible:
			_anim_t += delta
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var n := PENALTY_WHEEL_OPTIONS.size()
		var inner_r := 76.0
		var outer_r := 178.0
		var icon_r := (inner_r + outer_r) * 0.52
		var seg_a := TAU / float(n)
		var font := ThemeDB.fallback_font

		# Outer subtle backdrop ring
		draw_circle(c, outer_r + 8.0, Color(0.04, 0.08, 0.15, 0.72))

		for i in range(n):
			var opt: Dictionary = PENALTY_WHEEL_OPTIONS[i]
			var a0 := -PI * 0.5 - seg_a * 0.5 + float(i) * seg_a
			var a1 := a0 + seg_a
			var amid := (a0 + a1) * 0.5
			var is_sel := (i == selected_idx)
			var cost := float(opt.get("cost", 0.75))
			var can_afford := current_auth >= cost - 0.005
			var accent: Color = opt["color"] if can_afford else Color(0.52, 0.56, 0.64)
			var fill_col := Color(accent.r * 0.34, accent.g * 0.34, accent.b * 0.34, 0.94) if is_sel else (Color(0.09, 0.15, 0.25, 0.88) if can_afford else Color(0.07, 0.10, 0.16, 0.76))
			var border_col := accent if is_sel else (Color(0.45, 0.62, 0.82, 0.38) if can_afford else Color(0.35, 0.38, 0.45, 0.28))
			var r_out := outer_r + (9.0 if is_sel else 0.0)

			# Build wedge polygon
			var pts := PackedVector2Array()
			var steps := 14
			for s in range(steps + 1):
				var a := lerpf(a0 + 0.025, a1 - 0.025, float(s) / float(steps))
				pts.append(c + Vector2(cos(a), sin(a)) * r_out)
			for s in range(steps, -1, -1):
				var a := lerpf(a0 + 0.025, a1 - 0.025, float(s) / float(steps))
				pts.append(c + Vector2(cos(a), sin(a)) * (inner_r + 3.0))
			draw_colored_polygon(pts, fill_col)
			draw_polyline(pts + PackedVector2Array([pts[0]]), border_col, 3.2 if is_sel else 1.5, true)

			# Draw authentic Ref Hand-Signal silhouette inside the wedge!
			var ic := c + Vector2(cos(amid), sin(amid)) * (icon_r + (5.0 if is_sel else 0.0))
			var icon_col := (Color.WHITE if is_sel else Color(0.84, 0.90, 0.98, 0.88)) if can_afford else Color(0.55, 0.58, 0.64, 0.58)
			_draw_hand_signal_icon(ic, i, icon_col, accent if is_sel else (Color(0.55, 0.72, 0.92, 0.75) if can_afford else Color(0.48, 0.50, 0.56, 0.45)))

			# Small cost & key badge near outer rim of wedge
			var kpos := c + Vector2(cos(amid), sin(amid)) * (r_out - 15.0)
			var kstr := "%d%%" % int(round(cost * 100.0))
			var ksz := font.get_string_size(kstr, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
			draw_string(font, kpos + Vector2(-ksz.x * 0.5, 4.0), kstr, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, accent if (is_sel and can_afford) else (Color(0.76, 0.86, 0.98, 0.82) if can_afford else Color(0.88, 0.42, 0.40, 0.78)))

		# Center hub showing highlighted penalty text & authority cost right in the middle!
		var hub_col := Color(0.06, 0.10, 0.18, 0.96)
		var sel_cost := float(PENALTY_WHEEL_OPTIONS[selected_idx].get("cost", 0.75)) if (selected_idx >= 0 and selected_idx < n) else 0.0
		var sel_afford := selected_idx < 0 or current_auth >= sel_cost - 0.005
		var hub_border := (PENALTY_WHEEL_OPTIONS[selected_idx]["color"] as Color if sel_afford else Color(1.0, 0.34, 0.32)) if (selected_idx >= 0 and selected_idx < n) else Color(0.55, 0.74, 0.92, 0.75)
		draw_circle(c, inner_r, hub_col)
		draw_arc(c, inner_r, 0.0, TAU, 48, hub_border, 3.5, true)

		# Subtle cursor direction indicator dot on hub rim
		if cursor_vec.length() > 8.0:
			var cdir := cursor_vec.normalized()
			draw_circle(c + cdir * (inner_r - 2.0), 6.0, hub_border)

		# Target skater header above center text
		var hdr_str := ("ON: %s" % target_name.to_upper()) if not target_name.is_empty() else "MANUAL PENALTY"
		var hsz := font.get_string_size(hdr_str, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
		draw_string(font, c + Vector2(-hsz.x * 0.5, -24.0), hdr_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.78, 0.88, 1.0, 0.92))

		# Big bold highlighted penalty name right in the center!
		var main_sz := font.get_string_size(center_penalty_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 15)
		draw_string_outline(font, c + Vector2(-main_sz.x * 0.5, 4.0), center_penalty_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0.02, 0.05, 0.10, 0.95))
		draw_string(font, c + Vector2(-main_sz.x * 0.5, 4.0), center_penalty_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, hub_border if selected_idx >= 0 else Color.WHITE)

		# Subtitle (signal cue)
		var sub_str := str(PENALTY_WHEEL_OPTIONS[selected_idx]["sub"]) if (selected_idx >= 0 and selected_idx < n) else "RELEASE TO CANCEL"
		var ssz := font.get_string_size(sub_str, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
		draw_string(font, c + Vector2(-ssz.x * 0.5, 22.0), sub_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.84, 0.92, 1.0, 0.88))

		var act_str := ("COST: %d%% AUTH" % int(round(sel_cost * 100.0)) if sel_afford else "NEED %d%% AUTH!" % int(round(sel_cost * 100.0))) if selected_idx >= 0 else "MOVE MOUSE / [1-6]"
		var asz := font.get_string_size(act_str, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
		draw_string(font, c + Vector2(-asz.x * 0.5, 40.0), act_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.36, 0.96, 0.72) if (selected_idx >= 0 and sel_afford) else (Color(1.0, 0.36, 0.34) if selected_idx >= 0 else Color(1.0, 0.88, 0.36, 0.88)))

	func _draw_hand_signal_icon(pos: Vector2, idx: int, fg: Color, accent: Color) -> void:
		# Stylized ref head + striped chest silhouette + authentic NHL arm signal pose!
		var head := pos + Vector2(0.0, -17.0)
		draw_circle(head, 5.5, fg)
		# Torso
		draw_line(pos + Vector2(0.0, -10.5), pos + Vector2(0.0, 9.0), fg, 4.5, true)
		# Legs (subtle)
		draw_line(pos + Vector2(0.0, 8.5), pos + Vector2(-5.5, 20.0), fg, 2.8, true)
		draw_line(pos + Vector2(0.0, 8.5), pos + Vector2(5.5, 20.0), fg, 2.8, true)

		var sh_l := pos + Vector2(-5.0, -8.5)
		var sh_r := pos + Vector2(5.0, -8.5)
		match idx:
			0: # TRIPPING — side of right hand striking leg below knee
				draw_line(sh_l, pos + Vector2(-13.0, 2.0), fg, 2.6, true)
				draw_line(sh_r, pos + Vector2(15.0, 3.0), accent, 3.2, true)
				draw_line(pos + Vector2(15.0, 3.0), pos + Vector2(7.0, 14.0), accent, 3.2, true)
				draw_line(pos + Vector2(11.0, 11.0), pos + Vector2(18.0, 13.0), accent, 1.8, true)
				draw_line(pos + Vector2(10.0, 16.0), pos + Vector2(16.0, 19.0), accent, 1.8, true)
			1: # INTERFERENCE — crossed arms (bold X across chest)
				draw_line(sh_l, pos + Vector2(12.0, 5.0), accent, 3.4, true)
				draw_line(sh_r, pos + Vector2(-12.0, 5.0), accent, 3.4, true)
			2: # BOARDING — clenched fist striking flat opposite palm
				draw_line(sh_l, pos + Vector2(-13.0, -1.0), fg, 2.8, true)
				draw_line(pos + Vector2(-13.0, -1.0), pos + Vector2(-3.0, -3.0), accent, 3.2, true)
				draw_line(sh_r, pos + Vector2(14.0, -1.0), fg, 2.8, true)
				draw_line(pos + Vector2(14.0, -1.0), pos + Vector2(4.0, -3.0), accent, 3.2, true)
				draw_circle(pos + Vector2(4.0, -3.0), 3.6, accent)
				draw_line(pos + Vector2(-4.0, -9.0), pos + Vector2(-4.0, 3.0), fg, 2.4, true)
			3: # GOALIE INTERFERENCE — sweeping both hands out over crease arc
				draw_arc(pos + Vector2(0.0, 12.0), 14.0, PI + 0.35, TAU - 0.35, 16, Color(0.35, 0.82, 1.0, 0.85), 2.2, true)
				draw_line(sh_l, pos + Vector2(-17.0, -4.0), accent, 3.2, true)
				draw_line(sh_r, pos + Vector2(17.0, -4.0), accent, 3.2, true)
			4: # ABUSE OF OFFICIAL / MISCONDUCT — stern hands on hips
				draw_line(sh_l, pos + Vector2(-15.0, -1.0), accent, 3.2, true)
				draw_line(pos + Vector2(-15.0, -1.0), pos + Vector2(-4.0, 7.0), accent, 3.2, true)
				draw_line(sh_r, pos + Vector2(15.0, -1.0), accent, 3.2, true)
				draw_line(pos + Vector2(15.0, -1.0), pos + Vector2(4.0, 7.0), accent, 3.2, true)
			_: # REF'S DISCRETION — right arm raised high + left arm pointing
				draw_line(sh_r, pos + Vector2(10.0, -24.0), accent, 3.4, true)
				draw_circle(pos + Vector2(10.0, -24.0), 2.8, accent)
				draw_line(sh_l, pos + Vector2(-18.0, -9.0), accent, 3.2, true)


class AuthorityDeltaOverlay extends Control:
	var _tokens: Array[Dictionary] = []

	func spawn_delta(delta_ratio: float, current_ratio: float) -> void:
		var is_gain := delta_ratio > 0.0
		var mag := absf(delta_ratio)
		var count := 3 if mag >= 0.24 else (2 if mag >= 0.12 else 1)
		var clamped_level := clampf(current_ratio, 0.0, 1.0)
		for i in range(count):
			_tokens.append({
				"gain": is_gain,
				"level": clamped_level,
				"age": -float(i) * 0.09,
				"dur": 1.15,
				"x_off": -18.0 - float(i) * 14.0,
				"y_jitter": (float(i) - float(count - 1) * 0.5) * 6.0,
			})
		while _tokens.size() > 14:
			_tokens.pop_front()
		queue_redraw()

	func _process(delta: float) -> void:
		if _tokens.is_empty():
			return
		var any_alive := false
		for i in range(_tokens.size() - 1, -1, -1):
			var tok: Dictionary = _tokens[i]
			var age: float = float(tok["age"]) + delta
			tok["age"] = age
			if age >= float(tok["dur"]):
				_tokens.remove_at(i)
			else:
				any_alive = true
		if any_alive or _tokens.is_empty():
			queue_redraw()

	func _draw() -> void:
		if _tokens.is_empty():
			return
		var bar_h := maxf(size.y, 200.0)
		var font := ThemeDB.fallback_font
		for tok in _tokens:
			var age := float(tok["age"])
			if age < 0.0:
				continue
			var t := clampf(age / float(tok["dur"]), 0.0, 1.0)
			var is_gain := bool(tok["gain"])
			var base_y := bar_h * (1.0 - float(tok["level"])) + float(tok["y_jitter"])
			var drift := (-28.0 if is_gain else 28.0) * (1.0 - pow(1.0 - t, 2.0))
			var pop_scale := lerpf(1.32, 1.0, clampf(t / 0.18, 0.0, 1.0))
			var alpha := 1.0 if t < 0.55 else clampf(1.0 - (t - 0.55) / 0.45, 0.0, 1.0)
			var sym := "+" if is_gain else "−"
			var col := Color(0.22, 0.98, 0.54, alpha) if is_gain else Color(1.0, 0.28, 0.26, alpha)
			var outline_col := Color(0.04, 0.10, 0.18, alpha * 0.95)
			var fsz := int(round(22.0 * pop_scale))
			var pos := Vector2(float(tok["x_off"]), clampf(base_y + drift, 8.0, bar_h - 4.0) + 7.0)
			draw_string_outline(font, pos, sym, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, 5, outline_col)
			draw_string(font, pos, sym, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, col)
