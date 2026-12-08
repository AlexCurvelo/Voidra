shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.35, 0.20, 0.12, 1.0);
uniform vec4 heat_color : source_color = vec4(1.0, 0.45, 0.10, 1.0);
uniform float heat_strength : hint_range(0.0, 10.0) = 2.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.1;
uniform float roughness : hint_range(0.0, 1.0) = 0.75;
uniform float fresnel_power : hint_range(0.1, 8.0) = 2.0;
uniform float pulse_speed : hint_range(0.0, 10.0) = 2.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.15;

void fragment() {
	float pulse = 1.0 + sin(TIME * pulse_speed) * pulse_amount;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), fresnel_power);
	ALBEDO = base_color.rgb;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	EMISSION = heat_color.rgb * heat_strength * pulse * (0.4 + fresnel);
	ALPHA = base_color.a;
}
