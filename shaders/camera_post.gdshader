shader_type compositoreffect;

uniform float vignette_strength : hint_range(0.0, 1.0) = 0.4;
uniform float vignette_size : hint_range(0.0, 1.0) = 0.6;
uniform float vignette_smoothness : hint_range(0.0, 1.0) = 0.4;

uniform float chromatic_aberration : hint_range(0.0, 0.05) = 0.015;
uniform float chromatic_center : hint_range(0.0, 1.0) = 0.5;

uniform float film_grain_strength : hint_range(0.0, 1.0) = 0.08;
uniform float film_grain_size : hint_range(1.0, 8.0) = 3.0;

uniform float motion_blur_strength : hint_range(0.0, 1.0) = 0.0;
uniform float motion_blur_samples : hint_range(4.0, 32.0) = 16.0;

uniform float contrast : hint_range(0.5, 2.0) = 1.05;
uniform float saturation : hint_range(0.0, 2.0) = 1.1;

uniform vec3 lift : source_color = vec3(0.0);
uniform vec3 gamma : source_color = vec3(1.0);
uniform vec3 gain : source_color = vec3(1.0);

varying vec2 uv;

void vertex() {
	uv = VERTEX.xy * 0.5 + 0.5;
}

float vignette(vec2 uv) {
	vec2 center = vec2(0.5);
	float dist = length(uv - center) / length(center);
	float v = smoothstep(vignette_size, vignette_size + vignette_smoothness, dist);
	return 1.0 - v * vignette_strength;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
	           mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec4 color = texture(SCREEN_TEXTURE, uv);
	
	// Chromatic aberration
	vec2 center = vec2(chromatic_center);
	vec2 dir = uv - center;
	float dist = length(dir);
	float ca_factor = dist * chromatic_aberration;
	
	float r = texture(SCREEN_TEXTURE, uv + dir * ca_factor * 1.0).r;
	float g = texture(SCREEN_TEXTURE, uv + dir * ca_factor * 0.5).g;
	float b = texture(SCREEN_TEXTURE, uv + dir * ca_factor * 0.0).b;
	color.rgb = vec3(r, g, b);
	
	// Film grain
	float grain = noise(uv * film_grain_size + TIME * 10.0) - 0.5;
	color.rgb += grain * film_grain_strength;
	
	// Color grading (lift/gamma/gain)
	color.rgb = (color.rgb + lift) * gain;
	color.rgb = pow(max(color.rgb, vec3(0.0)), vec3(1.0 / gamma));
	color.rgb = color.rgb * contrast;
	
	// Saturation
	float l = dot(color.rgb, vec3(0.299, 0.587, 0.114));
	color.rgb = mix(vec3(l), color.rgb, saturation);
	
	// Vignette
	color.rgb *= vignette(uv);
	
	COLOR = color;
}