shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 ice_base_color : source_color = vec4(0.84, 0.95, 1.0, 1.0);
uniform vec4 ice_edge_tint : source_color = vec4(0.68, 0.89, 1.0, 1.0);
uniform vec4 red_line_color : source_color = vec4(1.0, 0.36, 0.49, 1.0);
uniform vec4 blue_line_color : source_color = vec4(0.18, 0.67, 1.0, 1.0);
uniform vec4 crease_color : source_color = vec4(0.55, 0.88, 1.0, 0.85);
uniform float rink_half_length = 22.0;
uniform float rink_half_width = 12.0;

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
	vec3 col = mix(ice_base_color.rgb, ice_edge_tint.rgb, edge_mix * 0.42);

	float scuff = hash21(floor(world_p * 14.0)) * 0.025 + sin(world_p.x * 5.0 + world_p.y * 2.5) * 0.008;
	col += vec3(scuff);

	// Center red line
	if (abs(world_p.y) < 0.22) {
		col = mix(col, red_line_color.rgb, 0.85);
	}

	// Blue lines
	if (abs(abs(world_p.y) - 6.8) < 0.20) {
		col = mix(col, blue_line_color.rgb, 0.82);
	}

	// Goal lines
	float goal_line_z = rink_half_length - 3.6;
	if (abs(abs(world_p.y) - goal_line_z) < 0.11) {
		col = mix(col, red_line_color.rgb, 0.75);
	}

	// Center faceoff circle + playful dot
	if (abs(dist_center - 3.4) < 0.11) {
		col = mix(col, blue_line_color.rgb, 0.85);
	}
	if (dist_center < 0.48) {
		col = mix(col, red_line_color.rgb, 0.9);
	}

	// Four zone faceoff circles
	vec2 zone_dot = vec2(5.4, 12.2);
	vec2 abs_p = abs(world_p);
	float d_zone = length(abs_p - zone_dot);
	if (abs(d_zone - 2.6) < 0.09) {
		col = mix(col, red_line_color.rgb, 0.78);
	}
	if (d_zone < 0.34) {
		col = mix(col, red_line_color.rgb, 0.88);
	}

	// Goal creases (bright pastel half-circles in front of each goal line)
	vec2 crease_center = vec2(0.0, goal_line_z);
	float d_crease = length(abs_p - crease_center);
	if (d_crease < 2.25 && abs_p.y < goal_line_z) {
		col = mix(col, crease_color.rgb, 0.55);
	}
	if (abs(d_crease - 2.25) < 0.09 && abs_p.y < goal_line_z) {
		col = mix(col, red_line_color.rgb, 0.85);
	}

	// Glossy Fresnel sheen for bubbly toy-ice shine
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	col = mix(col, vec3(1.0, 1.0, 1.0), fresnel * 0.28);

	ALBEDO = col;
	ROUGHNESS = 0.13 + scuff * 1.4;
	METALLIC = 0.04;
	SPECULAR = 0.75;
}
