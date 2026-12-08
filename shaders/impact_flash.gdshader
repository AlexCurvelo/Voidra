shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

uniform vec4 flash_color : source_color = vec4(1.0, 0.85, 0.45, 1.0);
uniform float intensity : hint_range(0.0, 10.0) = 3.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	ALBEDO = flash_color.rgb * intensity;
	EMISSION = flash_color.rgb * intensity;
	ALPHA = flash_color.a * fade;
}
