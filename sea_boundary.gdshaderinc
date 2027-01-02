// Same wave components, world-space units and simulation clock as ship.wave_height.
uniform float wave_amp = 1.0;
uniform float storm_mix = 0.0;
uniform float sea_time = 0.0;

float sea_height(vec2 at) {
	float h = 0.22 * sin(dot(at, vec2(0.11, 0.16)) + sea_time * 0.85)
		+ 0.14 * sin(dot(at, vec2(-0.18, 0.12)) + sea_time * 1.15)
		+ 0.05 * sin(dot(at, vec2(0.49, 0.37)) + sea_time * 1.55);
	h *= wave_amp;
	if (storm_mix > 0.001) {
		h += 0.55 * storm_mix * sin(dot(at, vec2(0.065, 0.095)) + sea_time * 0.92);
	}
	return h;
}
