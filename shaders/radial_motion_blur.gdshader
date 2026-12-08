shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture;
uniform vec2 center = vec2(0.5);
uniform float strength : hint_range(0.0, 0.05) = 0.0;
uniform int samples = 8;
uniform float sharp_radius : hint_range(0.0, 0.4) = 0.12;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec4 base = texture(screen_texture, uv);
	vec2 dir = uv - center;
	float dist = length(dir);
	float mask = smoothstep(sharp_radius, sharp_radius + 0.12, dist);
	float st = strength * mask;
	vec4 result = base;
	if (st > 0.0001) {
		vec4 acc = base;
		float total = 1.0;
		for (int i = 1; i < samples; i++) {
			float t = float(i) / float(samples - 1);
			vec2 s_uv = uv - dir * st * t;
			acc += texture(screen_texture, s_uv);
			total += 1.0;
		}
		vec4 blurred = acc / total;
		result = mix(base, blurred, mask);
	}
	COLOR = result;
}
