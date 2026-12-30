shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec3 bg = textureLod(screen, SCREEN_UV, 3.6).rgb;
	COLOR = vec4(mix(bg,vec3(.015,.043,.063),.72),1.);
}
