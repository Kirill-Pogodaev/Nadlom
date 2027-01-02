shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never, specular_schlick_ggx;
#include "res://sea_boundary.gdshaderinc"

// 0 air, 1 submerged in the hold, 2 looking from the surrounding sea.
uniform int camera_mode = 0;
varying vec2 world_xz;
varying float depth_or_y;
void vertex() {
	vec3 pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = pos.xz;
	// The long waves only tint the fine Surface Nets triangles in air/the hold.
	// Keep the narrow ocean connection exact, even on a crest.
	depth_or_y = camera_mode == 2 ? pos.y : sea_height(pos.xz) - pos.y;
}
void fragment() {
	float below = depth_or_y;
	if (camera_mode == 2) {
		below = sea_height(world_xz) - depth_or_y;
	}
	// The existing blend already reaches zero at +0.18 m. With depth
	// writes disabled no discard is needed, allowing early depth tests.
	float depth = smoothstep(0.0, 6.0, below);
	float connected = camera_mode == 2 ? smoothstep(-0.06, 0.18, below) : 0.0;
	float w = sin(dot(world_xz, vec2(1.7,1.3)) + sea_time * 2.2);
	float q = cos(dot(world_xz, vec2(-1.3,2.1)) + sea_time * 2.7);
	vec3 n = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(w,0.0,q)*0.036);
	float fresnel = pow(1.0 - clamp(dot(n,VIEW),0.0,1.0),3.0);
	vec3 shallow = mix(vec3(0.014,0.21,0.50),vec3(0.016,0.086,0.16),storm_mix);
	vec3 base = mix(shallow,vec3(0.006,0.084,0.164),depth);
	NORMAL = n;
	ALBEDO = base;
	EMISSION = base * (0.17 + 0.12 * fresnel);
	ALPHA = mix(0.47,0.68,fresnel) * (1.0-connected);
	ROUGHNESS = 0.22 + 0.12 * depth;
	SPECULAR = 0.46;
}
