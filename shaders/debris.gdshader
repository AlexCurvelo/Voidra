shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.55, 0.52, 0.50, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.60, 0.20, 1.0);
uniform float glow_strength : hint_range(0.0, 8.0) = 0.3;
uniform float metallic : hint_range(0.0, 1.0) = 0.05;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	ALBEDO = base_color.rgb;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	EMISSION = glow_color.rgb * glow_strength * fade;
	ALPHA = base_color.a * fade;
}
