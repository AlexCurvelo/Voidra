shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx, depth_draw_opaque;

// Curvatura visual do cinturão (relativa à câmera). A física/jogabilidade
// permanece reta no eixo Z; apenas os vértices decorativos são dobrados.
global uniform float belt_curve_x = 0.0;
global uniform float belt_curve_start = 40.0;

uniform vec4 albedo : source_color = vec4(0.42, 0.42, 0.45, 1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.18;
uniform vec4 rim_color : source_color = vec4(0.55, 0.65, 0.85, 1.0);
uniform float emission_strength : hint_range(0.0, 2.0) = 0.0;
uniform vec4 emission_color : source_color = vec4(0.2, 0.25, 0.35, 1.0);
uniform bool enable_tumble = true;
uniform float tumble_strength : hint_range(0.0, 4.0) = 1.0;
uniform float fade_end = 520.0;
// Suaviza a saída das pedras do cinturão perto da câmera (mistura com a cor do fundo).
uniform float fade_near = 0.0;
uniform float fade_band = 0.0;
// Faixa de surgimento no horizonte (u): a pedra aparece aos poucos, sem "pulo".
uniform float fade_far_band : hint_range(0.0, 2000.0) = 400.0;
uniform vec4 fade_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// LOD: longe = ponto pequeno; perto = asteroide completo com material.
uniform float detail_distance : hint_range(100.0, 4000.0) = 900.0;
// Deriva decorativa calculada no GPU: amplitude em unidades de mundo.
// Antes cada pedra era reescrita na CPU a cada frame (custo alto com 15k instâncias).
uniform float drift_x_amp = 0.0;
uniform float drift_y_amp = 0.0;
// Máscara em vesica piscis alongada (lente): minúscula longe, abre até a grade perto.
uniform bool lens_enabled = true;
uniform float lens_center_y = 0.0;
uniform float lens_r_min : hint_range(5.0, 500.0) = 45.0;
uniform float lens_r_full : hint_range(100.0, 4000.0) = 1123.0;
uniform float lens_d_ratio_far : hint_range(0.1, 0.95) = 0.80;
uniform float lens_d_ratio_near : hint_range(0.1, 0.95) = 0.385;
uniform float lens_soft : hint_range(1.0, 200.0) = 50.0;

varying float v_depth;
varying float v_detail;
varying vec2 v_local_xy;

mat3 rot_x(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, -s), vec3(0.0, s, c));
}

mat3 rot_y(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(c, 0.0, s), vec3(0.0, 1.0, 0.0), vec3(-s, 0.0, c));
}

mat3 rot_z(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(c, -s, 0.0), vec3(s, c, 0.0), vec3(0.0, 0.0, 1.0));
}

void vertex() {
	vec3 v = VERTEX;
	vec3 n = NORMAL;

	if (enable_tumble) {
		// INSTANCE_CUSTOM: x=phase, y=rot_speed_x, z=rot_speed_y, w=rot_speed_z
		vec4 ic = INSTANCE_CUSTOM;
		float t = TIME * tumble_strength;
		mat3 r = rot_y(t * ic.z + ic.x * 1.7) * rot_x(t * ic.y + ic.x) * rot_z(t * ic.w + ic.x * 0.7);
		v = r * v;
		n = r * n;
	}

	// LOD por distância: longe vira um ponto pequeno; perto vira asteroide completo.
	vec4 center_vp = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float depth = -center_vp.z;
	v_detail = clamp(1.0 - (depth - 120.0) / max(detail_distance, 1.0), 0.0, 1.0);
	float point_scale = mix(0.06, 1.0, smoothstep(0.0, 0.45, v_detail));
	v *= point_scale;

	vec4 vp = MODELVIEW_MATRIX * vec4(v, 1.0);
	// Deriva no GPU: oscilação lenta por instância (fase e ritmo vêm do INSTANCE_CUSTOM).
	if (abs(drift_x_amp) + abs(drift_y_amp) > 0.001) {
		vec4 ic = INSTANCE_CUSTOM;
		float ph = ic.x * 6.2831853;
		float dy = sin(TIME * (0.11 + ic.y * 0.07) + ph) * drift_y_amp;
		float dx = sin(TIME * (0.07 + ic.z * 0.05) + ph * 1.7) * drift_x_amp;
		vp.xyz += (VIEW_MATRIX * vec4(dx, dy, 0.0, 0.0)).xyz;
	}
	float dz = max(-vp.z - belt_curve_start, 0.0);
	// Curva quadrática horizontal: visual apenas, sem alterar física.
	vp.x += dz * dz * belt_curve_x;
	// Leve queda no horizonte para dar profundidade.
	vp.y -= dz * dz * abs(belt_curve_x) * 0.15;

	mat4 inv_modelview = inverse(MODELVIEW_MATRIX);
	VERTEX = (inv_modelview * vp).xyz;
	NORMAL = normalize(mat3(inv_modelview) * (mat3(MODELVIEW_MATRIX) * n));
	v_depth = -vp.z;
	vec4 world_p = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_local_xy = world_p.xy;
}

void fragment() {
	// Fade suave perto da câmera e no horizonte: dissolve na cor do fundo (sem transparência).
	float near_f = 1.0;
	if (fade_band > 0.0) {
		near_f = clamp((v_depth - fade_near) / fade_band, 0.0, 1.0);
	}
	float far_f = 1.0;
	if (fade_far_band > 0.0) {
		far_f = clamp((fade_end - v_depth) / fade_far_band, 0.0, 1.0);
	}
	float vis = near_f * far_f;
	// Máscara vesica piscis alongada: minúscula no horizonte, abre até a grade perto.
	if (lens_enabled) {
		float inicio = max(fade_near + fade_band, 50.0);
		float fim = max(fade_end - 100.0, inicio + 1.0);
		float t = clamp(1.0 - (v_depth - inicio) / (fim - inicio), 0.0, 1.0);
		float R = mix(lens_r_min, lens_r_full, smoothstep(0.0, 1.0, t));
		float dr = mix(lens_d_ratio_far, lens_d_ratio_near, smoothstep(0.0, 1.0, t));
		float d = dr * R;
		vec2 p = vec2(v_local_xy.x, v_local_xy.y - lens_center_y);
		float lens = min(R - length(p - vec2(0.0, d)), R - length(p - vec2(0.0, -d)));
		float lens_f = smoothstep(-lens_soft, lens_soft, lens);
		vis *= lens_f;
	}
	// Longe: ponto simples e mais claro. Perto: material completo do asteroide.
	float detail = smoothstep(0.0, 0.45, v_detail);
	vec3 base_col = albedo.rgb;
	if (use_texture) {
		base_col = texture(albedo_texture, UV).rgb;
	}
	vec3 cor_longe = mix(fade_color.rgb, base_col, 0.65);
	ALBEDO = mix(mix(fade_color.rgb, cor_longe, vis), base_col, detail);
	ROUGHNESS = mix(1.0, roughness, detail);
	METALLIC = metallic * detail;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	EMISSION = (emission_color.rgb * emission_strength + rim_color.rgb * rim * rim_strength) * vis * detail;
	// Corte distante barato; fog do ambiente faz o resto.
	if (v_depth > fade_end) {
		discard;
	}
}
