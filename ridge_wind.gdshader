shader_type spatial;
uniform float breeze;
void vertex() {
	float t = breeze * 1.65 + MODEL_MATRIX[3].x * 0.18 + MODEL_MATRIX[3].z * 0.095;
	float weight = max(VERTEX.y, 0.0);
	VERTEX.x += (sin(t) + sin(2.1*t)*0.27) * min(weight*0.055, 0.21);
	VERTEX.z += cos(t*1.24) * min(weight*0.04, 0.12);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.83;
}
