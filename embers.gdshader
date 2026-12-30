shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform bool fire=false;
uniform vec4 shade : source_color;
varying float phase;
void vertex(){
	phase=dot(MODEL_MATRIX[3].xyz,vec3(1.09,.32,.18));
	vec2 s=vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0]*s.x,INV_VIEW_MATRIX[1]*s.y,INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
	vec2 p=UV*2.-1.;
	float tick=TIME*(fire?9.:2.)+phase;
	p.x+=.13*sin(p.y*5.+tick)+.08*cos(p.y*8.+1.3*tick);
	float turbulence=sin(p.x*8.+tick)*sin(p.y*6.-tick)*.15;
	float d=length(p*vec2(fire?1.15-.34*p.y:1.,1.))+turbulence;
	if(fire){
		ALBEDO=mix(vec3(3.6,1.54,.21),shade.rgb*2.1,smoothstep(.0,.59,d));
		ALPHA=(1.-smoothstep(.21,.95,d))*.93;
	}else{
		ALBEDO=shade.rgb*(1.+turbulence);
		ALPHA=(1.-smoothstep(.1,.96,d))*.59;
	}
}
