shader_type spatial;
render_mode specular_schlick_ggx, cull_back, blend_mix, depth_draw_never;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float t = TIME;
	float w1 = sin(local_pos.x * 3.1 + local_pos.z * 2.4 + t * 2.2);
	float w2 = cos(local_pos.x * -2.3 + local_pos.z * 3.7 + t * 2.7);
	vec3 ripple = vec3(w1 * 0.04, 0.0, w2 * 0.04);

	vec3 n = normalize(NORMAL + ripple * (FRONT_FACING ? 1.0 : 0.0));
	float depth_t = clamp((local_pos.y + 1.5) / 3.4, 0.0, 1.0);

	vec3 deep_col = vec3(0.01, 0.14, 0.52);
	vec3 mid_col = vec3(0.04, 0.34, 0.82);
	vec3 base = mix(deep_col, mid_col, depth_t);

	if (!FRONT_FACING) {
		ALBEDO = vec3(0.01, 0.12, 0.42);
		EMISSION = vec3(0.01, 0.08, 0.24);
		ALPHA = 0.42;
		ROUGHNESS = 0.35;
		SPECULAR = 0.3;
	} else {
		float fresnel = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
		NORMAL = n;
		ALBEDO = mix(base, vec3(0.16, 0.55, 0.98), fresnel * 0.45);
		EMISSION = base * 0.24;
		ALPHA = mix(0.46, 0.72, fresnel);
		ROUGHNESS = 0.12;
		SPECULAR = 0.85;
	}
}
