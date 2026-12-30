shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.24, 0.74, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float rim_strength : hint_range(0.0, 1.5) = 0.48;
uniform float rim_power : hint_range(1.0, 6.0) = 2.6;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.24;
uniform float emission_boost : hint_range(0.0, 2.0) = 0.0;

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	ALBEDO = mix(base_color.rgb, rim_color.rgb, fresnel * rim_strength * 0.65);
	ROUGHNESS = roughness_val;
	METALLIC = 0.05;
	SPECULAR = 0.65;
	EMISSION = base_color.rgb * emission_boost + rim_color.rgb * fresnel * rim_strength * 0.22;
}
