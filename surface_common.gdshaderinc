uniform sampler2D paint:source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bump:hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec4 stain:source_color;
uniform float meter=2.0;
uniform float power=1.0;
uniform float finish=0.82;
uniform float relief=0.65;
uniform bool enamel=false;
uniform bool landscape=false;
uniform bool local_rubble=false;
#ifdef ANCHORED_PAINT
instance uniform vec4 texture_x=vec4(0.);
instance uniform vec4 texture_y=vec4(0.);
instance uniform vec4 texture_z=vec4(0.);
#endif
#ifdef VESSEL_PAINT
uniform mat4 world_to_rest;
#endif
varying vec3 pos;
varying vec3 tan_world;
varying vec3 bitan_world;
varying vec2 projection;
void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	vec3 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	mat3 projection_basis=mat3(1.);
	#ifdef ANCHORED_PAINT
	if(dot(texture_x.xyz,texture_x.xyz)>0.){
		mat3 rest=transpose(mat3(texture_x.xyz,texture_y.xyz,texture_z.xyz));
		pos=rest*VERTEX+vec3(texture_x.w,texture_y.w,texture_z.w);
		n=normalize(transpose(inverse(rest))*NORMAL);
		projection_basis=mat3(MODEL_MATRIX)*inverse(rest);
	}
	#else
	if(local_rubble){
		vec3 scale=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
		scale=max(scale,vec3(.00001));
		pos=VERTEX*scale;
		n=normalize(NORMAL/scale);
		projection_basis=mat3(MODEL_MATRIX[0].xyz/scale.x,MODEL_MATRIX[1].xyz/scale.y,MODEL_MATRIX[2].xyz/scale.z);
	}
	#endif
	#ifdef VESSEL_PAINT
	// Uniform hull scale cancels in world_to_rest. Paint coordinates stay
	// fixed to the rest pose even when the ship translates and rolls.
	pos=(world_to_rest*vec4(pos,1.)).xyz;
	n=normalize(mat3(world_to_rest)*n);
	projection_basis=transpose(mat3(world_to_rest));
	#endif
	vec3 a=abs(n);
	tan_world=vec3(1.,0.,0.);
	bitan_world=vec3(0.,-1.,0.);
	if(a.y>max(a.x,a.z)){
		bitan_world=vec3(0.,0.,1.);
	}else if(a.x>a.z){
		tan_world=vec3(0.,0.,1.);
	}
	projection=vec2(dot(pos,tan_world),dot(pos,bitan_world))/meter;
	tan_world=projection_basis*tan_world;
	bitan_world=projection_basis*bitan_world;
}
void fragment(){
	vec2 uv=projection;
	vec3 pixel=texture(paint,uv).rgb;
	if(landscape){
		vec3 macro=texture(paint,vec2(-uv.y,uv.x)*.19).rgb;
		pixel=mix(pixel,macro,.30)*(.73+1.85*macro.g);
	}
	vec2 slope=(texture(bump,uv).rg*2.-1.)*relief;
	vec3 perturb=(VIEW_MATRIX*vec4(tan_world*slope.x-bitan_world*slope.y,0.)).xyz;
	NORMAL=normalize(NORMAL+perturb-NORMAL*dot(NORMAL,perturb));
	float toe=mix(.65,1.,smoothstep(0.,.65,pos.y));
	ALBEDO=pixel*stain.rgb*power*((landscape||local_rubble)?1.:toe);
	ROUGHNESS=clamp(finish+.12-pixel.g*.42,.2,1.);
	METALLIC=enamel?.45:0.;
}
