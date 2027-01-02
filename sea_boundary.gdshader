shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://sea_boundary.gdshaderinc"

// Interior-facing exit faces. Depth testing against the real hull, patches,
// cargo and debris restricts this pass to visible openings. No screen copy.
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float depth = sea_height(world_pos.xz) - world_pos.y;
	// The transparent pass never writes depth. Avoid discard so opaque hull
	// pixels can be rejected by the GPU before evaluating the waves.
	if (depth <= -0.035) {
		ALBEDO = vec3(0.0);
		ALPHA = 0.0;
	} else {
		vec3 ray = normalize(world_pos - CAMERA_POSITION_WORLD);
		float water_path = max(0.0, depth) / max(ray.y, 0.045);
		float clear = exp(-0.18 * min(water_path, 24.0));
		float deep = smoothstep(0.0, 12.0, depth);
		vec3 ocean = mix(vec3(0.010,0.118,0.235),vec3(0.003,0.040,0.084),deep);
		ALBEDO = ocean * (1.0 - 0.25 * storm_mix) + clear * vec3(0.007,0.047,0.075);
		ALPHA = (0.92 - 0.39 * clear) * smoothstep(-0.035,0.035,depth);
	}
}
