shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D heights : filter_linear, repeat_disable;
uniform sampler2D water : filter_linear, repeat_disable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
varying vec3 pos;
void vertex(){
	vec2 xz=(MODEL_MATRIX * vec4(VERTEX,1.)).xz;
	vec2 uv=(xz*0.512+512.5)/1025.;
	float body=textureLod(water,uv,0.0).r;
	float sand=textureLod(heights,uv,0.).r;
	float swell=sin(xz.x*.39+xz.y*.18+TIME*.88)*.044+sin(xz.y*.55-xz.x*.15-TIME*1.1)*.069;
	VERTEX.y+=body+.032+swell*smoothstep(.05,2.,body-sand);
	pos=vec3(xz.x,VERTEX.y,xz.y);
}
void fragment(){
	vec2 uv=(pos.xz*.512+512.5)/1025.;
	float floor_y=texture(heights,uv).r;
	float depth=max(0.,pos.y-floor_y);
	vec2 a=pos.xz*vec2(.031,.12);
	vec2 b=pos.zx*vec2(.068,.025);
	float n=texture(noise_map,a+vec2(TIME*.02,-TIME*.036)).r;
	float m=texture(noise_map,b+vec2(-TIME*.018,TIME*.014)).r;
	vec3 surf=normalize(vec3((n-.5)*.42,1.,(m-.5)*.33));
	NORMAL=normalize(mat3(VIEW_MATRIX)*surf);
	float fresnel=pow(1.0-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	vec3 col=mix(vec3(.076,.395,.36),vec3(.012,.105,.161),smoothstep(.08,7.,depth));
	col=mix(col,vec3(.29,.5,.62),.54*fresnel);
	float foam=1.0-smoothstep(.03,.31,depth+.39*(m-.45)+.17*sin(TIME*1.3+pos.z*.3));
	col=mix(col,vec3(.66,.8,.77),foam*.65);
	ALBEDO=col*(.84+.30*n);
	ROUGHNESS=.24;
	SPECULAR=.8;
}
