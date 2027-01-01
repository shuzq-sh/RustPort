shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_back;
uniform sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D normals : filter_linear, repeat_disable;
uniform sampler2D ground : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D weights : filter_linear_mipmap, repeat_disable;
uniform sampler2D cover : filter_linear_mipmap, repeat_disable;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clouds : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 surface;
varying vec3 slope;
uniform bool hd=false;
void vertex(){
	vec2 xz = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
	vec2 coord=xz/2000.0+0.5;
	float y = textureLod(heights,(coord*1024.0+0.5)/1025.0,0.0).r;
	VERTEX.y += y;
	surface = vec3(xz.x,VERTEX.y,xz.y);
	NORMAL = normalize(textureLod(normals,coord+vec2(0.5/1024.0),0.0).rgb*2.-1.);
	slope = NORMAL;
}
float lum(vec3 rgb){return dot(rgb,vec3(0.25,0.61,0.14));}
void fragment(){
	vec2 p=surface.xz;
	vec2 uv=p/2000.0+0.5;
	vec4 layer=texture(weights,uv);
	vec4 mask=texture(cover,uv);
	vec3 base=texture(ground,uv).rgb;
	float g=clamp(layer.g*1.3,0.0,1.0);
	float cliff=max(smoothstep(0.08,0.46,1.0-slope.y),layer.b);
	// Derivatives must be taken outside branches. Inside them the mip level is undefined
	// and shows up as blocks along cliff edges.
	vec3 sx=dFdx(surface);
	vec3 sy=dFdy(surface);
	vec2 rough_uv=p*0.177+vec2(0.054,-0.047)*surface.y;
	vec3 meadow=texture(grass,mat2(vec2(.87,.492),vec2(-.492,.87))*p*.313).rgb;
	vec3 grit=texture(soil,p*0.273).rgb;
	vec3 beach=texture(sand,p*0.235).rgb;
	vec3 stone=texture(rock,rough_uv).rgb;
	float steep=smoothstep(.1,.24,cliff)*(1.-smoothstep(.86,.92,slope.y));
	if (steep>.001) {
		vec3 w=pow(max(abs(slope),vec3(.0001)),vec3(4.0));
		w/=max(dot(w,vec3(1.)),.001);
		vec3 sides=w.y*stone+w.x*textureGrad(rock,surface.zy*.177,sx.zy*.177,sy.zy*.177).rgb+w.z*textureGrad(rock,surface.xy*.177,sx.xy*.177,sy.xy*.177).rgb;
		stone=mix(stone,sides,steep);
	}
	float variation=texture(clouds,p*.012).r;
	float fine=texture(clouds,p*.079).r;
	if(hd){
		grit=mix(grit,texture(soil,p.yx*.126+vec2(.492,.28)).rgb,.26+variation*.18);
		meadow=mix(meadow,texture(grass,p.yx*.179).rgb,.24+variation*.17);
	}
	float detail=mix(lum(grit)*6.5,lum(beach)*5.35,layer.r);
	detail=mix(detail,lum(meadow)*7.1,g);
	detail=mix(detail,lum(stone)*5.3,cliff);
	base=mix(base,vec3(.248,.224,.196),cliff*.39*(1.-layer.a));
	base=mix(base,vec3(.099,.132,.046),g*.38*(1.-cliff));
	base=mix(base,vec3(.69,.76,.84),layer.a*.65);
	float close=1.0-smoothstep(23.0,155.0,length(VERTEX));
	detail=clamp(detail,0.38,1.8);
	if(hd){
		vec3 diffuse=mix(mix(mix(grit,beach,layer.r),meadow,g),stone,cliff);
		base=mix(base*detail, diffuse*mix(vec3(.91,.95,.85),vec3(1.),max(cliff,layer.r)),.52*close*(1.-layer.a));
	}else base*=mix(1.,mix(1.,detail,.78),close);
	base*=clamp(.69+variation*.43+fine*.19,.61,1.2);
	base=mix(base,vec3(lum(base)),.13);
	float lane = smoothstep(.15,.90,mask.b+(fine-.5)*.35);
	if(lane>.001){
		vec3 pavement=textureGrad(asphalt,p*.152,sx.xz*.152,sy.xz*.152).rgb*.82;
		base=mix(base,pavement*vec3(1.03,.98,.91),lane);
	}
	base*=1.0-mask.a*.34;
	ALBEDO=base;
	ROUGHNESS=mix(.92,.54,mask.a);
}
