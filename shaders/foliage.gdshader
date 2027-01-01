shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_enable;
uniform int category=0;
uniform float radius=29.;
uniform vec3 tint=vec3(1.);
varying float occlusion;
void vertex(){
	vec3 center=MODEL_MATRIX[3].xyz;
	float h=max(VERTEX.y,0.);
	if(category==2){
		vec3 view_dir=normalize(vec3(INV_VIEW_MATRIX[3].x-center.x,0.,INV_VIEW_MATRIX[3].z-center.z));
		vec3 side=normalize(cross(vec3(0.,1.,0.),view_dir));
		float s=length(MODEL_MATRIX[1].xyz);
		mat4 faces=mat4(vec4(side*s,0.),MODEL_MATRIX[1],vec4(view_dir*s,0.),MODEL_MATRIX[3]);
		MODELVIEW_MATRIX=VIEW_MATRIX*faces;
		NORMAL=vec3(0.,1.,0.);
		occlusion=.86;
	}else if(category==1){
		float dist=length(center-INV_VIEW_MATRIX[3].xyz);
		VERTEX.y*=1.-smoothstep(radius*.66,radius,dist);
		VERTEX.x+=h*sin(TIME*1.93+center.x*.48+center.z*.75)*.094;
		NORMAL=normalize(mix(NORMAL,vec3(0,1,0),.8));
		occlusion=.71+.33*smoothstep(.0,1.15,h);
	}else{
		VERTEX.x+=smoothstep(2.,12.,h)*sin(TIME*1.25+center.x+VERTEX.z*.22)*.059;
		occlusion=.77+.24*smoothstep(.0,11.,h);
	}
}
void fragment(){
	vec4 c=texture(leaves,UV);
	// Averaged mips lower the alpha, so distant leaves dissolve and flicker. Restore coverage by mip level.
	vec2 texel=UV*vec2(textureSize(leaves,0));
	vec2 tx=dFdx(texel);
	vec2 ty=dFdy(texel);
	float mip=clamp(.5*log2(max(max(dot(tx,tx),dot(ty,ty)),1e-6)),0.,5.);
	if(c.a*(1.+mip*.08)<((category==2)?.245:.345)){ discard; }
	vec3 normal=normalize(NORMAL);
	// cull_disabled already turns the normal on back faces. A second flip darkened them.
	NORMAL=normalize(mix(normal,mat3(VIEW_MATRIX)*vec3(0,1,0),category==2?.85:.24));
	ALBEDO=c.rgb*tint*occlusion;
	ROUGHNESS=.86;
}
