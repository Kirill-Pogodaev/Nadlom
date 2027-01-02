shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Seamless height and slope maps generated once for the whole bay.
uniform sampler2D swell : repeat_enable, filter_linear_mipmap;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;
// Rows of the vessel's inverse global transform. Updated only on this map.
uniform vec4 ship_inverse_x = vec4(0.0);
uniform vec4 ship_inverse_y = vec4(0.0);
uniform vec4 ship_inverse_z = vec4(0.0);
uniform float ship_mask = 0.0;
uniform vec2 ship_span = vec2(-22.0,22.0);
uniform vec2 quay_center = vec2(0.0, 14.0);
uniform vec2 quay_half = vec2(24.0, 8.0);
uniform float quay_enabled = 1.0;
uniform float wave_amp = 1.0;
uniform float storm_mix = 0.0;
uniform float sea_time = 0.0;
varying vec3 surface;
varying vec2 slope;
varying vec3 hull_pos;

void vertex() {
	vec3 base = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = ship_mask > 0.5 ? sea_time : TIME;
	float a = dot(base.xz, vec2(0.11, 0.16)) + t * 0.85;
	float b = dot(base.xz, vec2(-0.18, 0.12)) + t * 1.15;
	float c = dot(base.xz, vec2(0.49, 0.37)) + t * 1.55;
	float s_h = 0.0;
	vec2 s_sl = vec2(0.0);
	if (storm_mix > 0.001) {
		float sw = dot(base.xz, vec2(0.065, 0.095)) + t * 0.92;
		float s_amp = 0.55 * storm_mix;
		s_h = s_amp * sin(sw);
		s_sl = vec2(0.065, 0.095) * (s_amp * cos(sw));
	}
	VERTEX.y += (0.22 * sin(a) + 0.14 * sin(b) + 0.05 * sin(c)) * wave_amp + s_h;
	slope = (vec2(0.11, 0.16) * (0.22 * cos(a))
		+ vec2(-0.18, 0.12) * (0.14 * cos(b))
		+ vec2(0.49, 0.37) * (0.05 * cos(c))) * wave_amp + s_sl;
	surface = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Affine transform commutes with perspective-correct interpolation.
	hull_pos = vec3(dot(ship_inverse_x.xyz, surface) + ship_inverse_x.w,
		dot(ship_inverse_y.xyz, surface) + ship_inverse_y.w,
		dot(ship_inverse_z.xyz, surface) + ship_inverse_z.w);
}

void fragment() {
	vec2 at = surface.xz;
	float wake = 0.0;
	vec3 local = hull_pos;
	// Outside this expanded box both the hull mask and its wake are zero.
	if (ship_mask > 0.5 && local.y > -1.78 && local.y < 2.13 && abs(local.z) < 5.85
			&& local.x > ship_span.x - 0.85 && local.x < ship_span.y + 0.85) {
		// Match the cargo ship hull curve (x = -22..22, beam = 5.0).
		float beam = 5.0;
		if (local.x > 10.0) {
			float tb = clamp((local.x - 10.0) / 12.0, 0.0, 1.0);
			beam = max(0.35, 5.0 * pow(max(0.0, 1.0 - tb * tb), 0.78));
		} else if (local.x < -12.0) {
			float ts = clamp((-local.x - 12.0) / 10.0, 0.0, 1.0);
			beam = max(1.85, 5.0 * (1.0 - 0.58 * ts * ts));
		}
		if (local.y < -0.82) {
			float arc = clamp((-0.82-local.y)/0.96,0.0,1.0);
			float keel_width = max(0.14,beam-min(beam*0.44,2.05));
			beam = mix(keel_width,beam,sqrt(max(0.0,1.0-arc*arc)));
		}
		float end_edge = max(ship_span.x-local.x,local.x-ship_span.y);
		float signed_edge = max(end_edge + 0.08, abs(local.z) - beam + 0.04);
		// Water can pass above a submerged deck. While it lies between the
		// keel and the deck, the moving hull conceals the surface completely.
		if (signed_edge < 0.0 && local.y > -1.78 && local.y < 2.0) {
			discard;
		}
		wake = (1.0 - smoothstep(0.0, 0.85, signed_edge))
			* smoothstep(-1.70, -0.65, local.y)
			* (1.0 - smoothstep(1.0, 2.13, local.y));
	}
	float t = ship_mask > 0.5 ? sea_time : TIME;
	vec2 long_wave = at * vec2(0.063, 0.118) + vec2(0.018, 0.025) * t;
	vec2 short_wave = at.yx * vec2(0.32, 0.18) - vec2(0.052, 0.026) * t;
	vec2 ripples = texture(detail, long_wave).rg * 2.0 - 1.0;
	ripples += (texture(detail, short_wave).gr * 2.0 - 1.0) * 0.67;
	float height = texture(swell, long_wave).r;
	vec2 tilt = slope + ripples * 0.53;
	vec3 normal = normalize(vec3(-tilt.x, 1.0, -tilt.y));
	NORMAL = mat3(VIEW_MATRIX) * (FRONT_FACING ? normal : -normal);

	// Fluctuating foam collects at the concrete apron and breaks into flecks.
	vec2 edge = max(abs(at - quay_center) - quay_half, vec2(0.0));
	float distance_to_wall = length(edge);
	float flecks = texture(swell, short_wave * 1.8 + ripples * 0.051).r;
	float foam = (1.0 - smoothstep(0.06, 0.42, distance_to_wall - (height - 0.42) * 1.3)) * quay_enabled;
	foam *= smoothstep(0.31, 0.62, flecks + 0.25 * surface.y);
	foam = max(foam, wake * smoothstep(0.30, 0.67, flecks));
	if (storm_mix > 0.001) {
		float crest = smoothstep(0.55, 1.35, surface.y) * smoothstep(0.32, 0.68, flecks);
		foam = max(foam, crest * 0.78 * storm_mix);
	}
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 calm_water = mix(vec3(0.008, 0.10, 0.36), vec3(0.02, 0.32, 0.68), height);
	vec3 storm_water = mix(vec3(0.008, 0.045, 0.11), vec3(0.025, 0.12, 0.20), height);
	vec3 water = mix(calm_water, storm_water, storm_mix);
	ALBEDO = mix(water, vec3(0.72, 0.86, 0.95), foam);
	EMISSION = FRONT_FACING ? vec3(0.03, 0.14, 0.32) * (1.0 - 0.55 * storm_mix) * fresnel : vec3(0.02, 0.16, 0.40);
	SPECULAR = 0.72;
	ROUGHNESS = mix(0.10 + 0.05 * height, 0.73, foam);
}
