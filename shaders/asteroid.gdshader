shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.45, 0.42, 0.40, 1.0);
uniform vec4 emission_color : source_color = vec4(0.20, 0.10, 0.05, 1.0);
uniform float emission_strength : hint_range(0.0, 8.0) = 0.15;
uniform float metallic : hint_range(0.0, 1.0) = 0.05;
uniform float roughness : hint_range(0.0, 1.0) = 0.92;
uniform float rim_power : hint_range(0.1, 8.0) = 2.5;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.12;
uniform float danger_tint : hint_range(0.0, 1.0) = 0.0;
uniform vec4 danger_color : source_color = vec4(1.0, 0.25, 0.10, 1.0);

void fragment() {
	vec3 col = mix(base_color.rgb, danger_color.rgb, danger_tint);
	ALBEDO = col;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	EMISSION = emission_color.rgb * emission_strength + danger_color.rgb * rim * rim_strength * (0.3 + danger_tint);
	ALPHA = base_color.a;
}
