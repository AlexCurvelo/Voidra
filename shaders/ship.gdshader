shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.08, 0.09, 0.12, 1.0);
uniform vec4 emission_color : source_color = vec4(0.20, 0.70, 1.0, 1.0);
uniform float emission_strength : hint_range(0.0, 8.0) = 0.4;
uniform float metallic : hint_range(0.0, 1.0) = 0.2;
uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform float fresnel_power : hint_range(0.1, 8.0) = 3.0;
uniform float fresnel_strength : hint_range(0.0, 2.0) = 0.4;

void fragment() {
	ALBEDO = base_color.rgb;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), fresnel_power);
	EMISSION = emission_color.rgb * (emission_strength + fresnel * fresnel_strength);
	ALPHA = base_color.a;
}
