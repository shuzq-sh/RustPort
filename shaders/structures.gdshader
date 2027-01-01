shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D supplement : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
varying flat vec2 data;
varying flat vec3 tone;
uniform sampler2D architecture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 rectangles[256];
uniform bool trade_tiles=false;
uniform bool enhanced = false;
varying flat vec3 region;
void vertex(){
	data=UV2;
	tone=COLOR.rgb;
	region = enhanced ? rectangles[int(round(UV2.x)) % 256] : vec3(0.);
}
void fragment(){
	float id=mod(round(data.x),256.);
	vec2 offset=vec2(mod(id,16.),floor(id/16.));
	bool use_hd = region.z > 0. && data.y < .5;
	vec3 tile = use_hd ? region : vec3(offset*256.+8.,240.);
	if(data.y>.5 && !trade_tiles){ tile=vec3(vec2(mod(id,8.),floor(id/8.))*512.+16.,480.); }
	vec2 uv=(tile.xy+fract(UV)*tile.z)/4096.;
	float bound = use_hd && tile.z>512. ? .0033 : .00165;
	vec2 a=clamp(dFdx(UV)*tile.z/4096.,vec2(-bound),vec2(bound));
	vec2 b=clamp(dFdy(UV)*tile.z/4096.,vec2(-bound),vec2(bound));
	vec4 diffuse=data.y>.5 ? textureGrad(supplement,uv,a,b) : use_hd ? textureGrad(architecture,uv,a,b) : textureGrad(atlas,uv,a,b);
	if(data.x>255.5 && diffuse.a<.372){ discard; }
	vec3 tint=clamp(tone,vec3(.085),vec3(1.));
	vec3 n=normalize(NORMAL);
	NORMAL=dot(n,VIEW)<0.?-n:n;
	float access=clamp(.88+.22*dot(NORMAL,mat3(VIEW_MATRIX)*vec3(0,1,0)),.72,1.04);
	vec3 color=diffuse.rgb*mix(vec3(.75),tint,.87);
	ALBEDO=mix(color,vec3(dot(color,vec3(.28,.6,.12))),.28)*access;
	ROUGHNESS=.89;
}
