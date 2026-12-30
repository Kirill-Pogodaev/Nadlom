shader_type spatial;
uniform vec3 paint_tone : source_color = vec3(1.);
uniform bool patterned;
uniform bool baked;
uniform vec3 pivot;
uniform mat3 panel_basis;
varying vec3 local;
void vertex(){
	local = pivot + panel_basis * VERTEX;
}
void fragment(){
	vec3 p = local;
	vec3 albedo = baked ? COLOR.rgb : paint_tone;
	float weather = sin(17.*p.x+sin(11.*p.z))+sin(21.*p.z+9.*p.y)+sin(29.*p.z+28.*p.x);
	float grit = fract(sin(dot(floor(p*115.),vec3(3.127,9.155,12.58)))*834.549);
	float band = sin(5.3*p.x+2.7*p.y+sin(6.*p.z))+sin(5.*p.z-3.8*p.y+sin(6.*p.x))+.15*weather;
	if(patterned && p.y>1.3){
		albedo *= mix(vec3(1.),vec3(.39,.54,.35),smoothstep(.42,.59,band));
		albedo *= mix(vec3(.54,.40,.34),vec3(1.),smoothstep(-1.06,-.91,band));
	}
	float mud = 1.-smoothstep(.14,.99,p.y+.093*weather);
	ALBEDO = mix(albedo,vec3(.105,.068,.035),mud*.45)*(.89+.048*weather+.17*grit);
	ROUGHNESS = .53+.26*grit;
	METALLIC = .29;
}
