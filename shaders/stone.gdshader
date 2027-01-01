shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint=vec3(1.);
uniform float roughness=.86;
uniform float weight=.5;
varying vec3 pos;
varying vec3 slope;
uniform bool hd=false;
void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec3 n=MODEL_NORMAL_MATRIX*NORMAL;
	slope=length(n)>.0001?normalize(n):vec3(0.,1.,0.);
}
void fragment(){
	vec3 c=texture(base_map,UV).rgb;
	vec3 n=abs(slope)/max(length(slope),.001);
	vec3 plane=n*n*n*n;
	plane/=max(.001,dot(plane,vec3(1.)));
	vec3 q=pos*.224;
	vec3 b=texture(detail,q.yz).rgb*plane.x+texture(detail,q.xz).rgb*plane.y+texture(detail,q.xy).rgb*plane.z;
	float light=clamp(dot(b,vec3(1.22,2.44,1.22)),.49,1.58);
	float ambient=.82+clamp(slope.y,-.9,.9)*.18;
	if(weight>.7){
		vec3 mineral=mix(c,vec3(.205,.191,.166),hd?.32:.62);
		vec3 low=pos*.054;
		vec3 pattern=texture(detail,low.yz).rgb*plane.x+texture(detail,low.xz).rgb*plane.y+texture(detail,low.xy).rgb*plane.z;
		c=mix(mineral,b,hd?.29:.1)*clamp(.62+pattern*1.45,.63,1.22);
	}
	ALBEDO=clamp(c*tint*mix(1.,light,weight)*ambient,vec3(.015),vec3(.85));
	ROUGHNESS=roughness;
	SPECULAR=.24;
}
