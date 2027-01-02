shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 ice_base_color : source_color = vec4(0.62, 0.76, 0.86, 1.0);
uniform vec4 ice_edge_tint : source_color = vec4(0.48, 0.66, 0.79, 1.0);
uniform vec4 red_line_color : source_color = vec4(0.86, 0.24, 0.36, 1.0);
uniform vec4 blue_line_color : source_color = vec4(0.14, 0.48, 0.84, 1.0);
uniform vec4 crease_color : source_color = vec4(0.36, 0.66, 0.86, 0.85);
uniform float rink_half_length = 33.0;
uniform float rink_half_width = 17.5;
uniform float goal_line_z = 28.0;
uniform sampler2D wear_map : filter_linear, repeat_disable;
uniform float wear_enabled = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	// UV maps X in [0..1] across width, Y in [0..1] across length
	vec2 world_p = vec2((UV.x - 0.5) * rink_half_width * 2.0, (UV.y - 0.5) * rink_half_length * 2.0);
	float dist_center = length(world_p);

	// Soft icy gradient + subtle skate-scrape micro variation
	float edge_mix = clamp(length(world_p / vec2(rink_half_width, rink_half_length)), 0.0, 1.0);
	vec3 col = mix(ice_base_color.rgb, ice_edge_tint.rgb, edge_mix * 0.45);

	float scuff = hash21(floor(world_p * 12.0)) * 0.022 + sin(world_p.x * 4.2 + world_p.y * 2.2) * 0.007;
	col += vec3(scuff);

	// Center red line
	if (abs(world_p.y) < 0.26) {
		col = mix(col, red_line_color.rgb, 0.85);
	}

	// Blue lines (dividing rink into true thirds)
	float blue_line_z = rink_half_length * 0.30;
	if (abs(abs(world_p.y) - blue_line_z) < 0.24) {
		col = mix(col, blue_line_color.rgb, 0.84);
	}

	// Goal lines
	if (abs(abs(world_p.y) - goal_line_z) < 0.13) {
		col = mix(col, red_line_color.rgb, 0.78);
	}

	// Center faceoff circle + playful dot
	if (abs(dist_center - 4.5) < 0.13) {
		col = mix(col, blue_line_color.rgb, 0.85);
	}
	if (dist_center < 0.56) {
		col = mix(col, red_line_color.rgb, 0.9);
	}

	// Four zone faceoff circles (scaled with rink size)
	vec2 zone_dot = vec2(rink_half_width * 0.45, goal_line_z - 7.5);
	vec2 abs_p = abs(world_p);
	float d_zone = length(abs_p - zone_dot);
	if (abs(d_zone - 3.4) < 0.11) {
		col = mix(col, red_line_color.rgb, 0.80);
	}
	if (d_zone < 0.40) {
		col = mix(col, red_line_color.rgb, 0.88);
	}

	// Goal creases (cool blue half-circles in front of each goal line)
	vec2 crease_center = vec2(0.0, goal_line_z);
	float d_crease = length(abs_p - crease_center);
	if (d_crease < 2.65 && abs_p.y < goal_line_z) {
		col = mix(col, crease_color.rgb, 0.52);
	}
	if (abs(d_crease - 2.65) < 0.11 && abs_p.y < goal_line_z) {
		col = mix(col, red_line_color.rgb, 0.85);
	}

	// Dynamic ice wear: R = crisp fresh skate blade grooves, G = blended powdery snow scuff!
	float skate_cut = 0.0;
	float snow_blend = 0.0;
	if (wear_enabled > 0.5) {
		vec2 wear = texture(wear_map, UV).rg;
		skate_cut = wear.r;
		snow_blend = wear.g;
		// Subtle powdery snow frosts over ice & painted lines underneath as areas get skated over
		float snow_grain = 0.88 + 0.12 * hash21(floor(world_p * 26.0));
		col = mix(col, vec3(0.89, 0.94, 0.99), clamp(snow_blend * 0.52 * snow_grain, 0.0, 0.62));
		// Crisp silvery-white skate blade tracks stand out cleanly on top of fresh & frosted ice
		col = mix(col, vec3(0.95, 0.98, 1.0), clamp(skate_cut * 0.58, 0.0, 0.68));
	}

	// Controlled glossy sheen (smooth untouched ice stays shiny; snow & skate cuts turn frosted matte!)
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.2);
	float gloss_keep = clamp(1.0 - snow_blend * 0.55 - skate_cut * 0.30, 0.25, 1.0);
	col = mix(col, vec3(0.86, 0.93, 0.98), fresnel * 0.10 * gloss_keep);

	ALBEDO = col;
	ROUGHNESS = clamp(0.22 + scuff * 1.4 + snow_blend * 0.44 + skate_cut * 0.32, 0.18, 0.92);
	METALLIC = 0.03;
	SPECULAR = clamp(0.42 - snow_blend * 0.20, 0.14, 0.45);
}
