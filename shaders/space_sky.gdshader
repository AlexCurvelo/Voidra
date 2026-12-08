shader_type sky;

uniform vec3 sky_color : source_color = vec3(0.005, 0.008, 0.02);
uniform float star_density : hint_range(0.01, 1.0) = 0.5;
uniform float star_brightness : hint_range(0.1, 5.0) = 1.4;
uniform float star_threshold : hint_range(0.90, 0.999) = 0.985;
uniform float star_size : hint_range(0.01, 0.5) = 0.08;
uniform float speed_lines : hint_range(0.0, 1.0) = 0.0;
uniform float speed_line_stretch : hint_range(0.0, 1.0) = 0.0;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	COLOR = sky_color;

	// Speed lines: stretch star field radially with speed (driven by camera_follow.gd)
	vec2 centered = vec2(dir.x, dir.y);
	float dist = max(length(centered), 0.001);
	float stretch = 1.0 + speed_line_stretch * 2.0;
	vec3 sample_dir = normalize(vec3(centered.x * (1.0 - speed_lines * 0.3), centered.y * (1.0 - speed_lines * 0.3), dir.z * stretch));

	vec3 grid = sample_dir * 200.0 * star_density;
	vec3 cell = floor(grid);
	vec3 local = fract(grid) - 0.5;
	// elongate points slightly when fast
	local.y *= 1.0 + speed_lines * 1.5;
	float star_noise = hash(cell);
	if (star_noise > star_threshold) {
		float d = length(local);
		float s = star_size * (1.0 + speed_lines * 0.5);
		float star = smoothstep(s, 0.0, d);
		float intensity = pow(hash(cell + 0.5), 10.0) * star_brightness * (1.0 + speed_lines * 0.8);
		COLOR += vec3(star * intensity);
	}
}
