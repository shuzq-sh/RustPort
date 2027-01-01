shader_type sky;
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir=vec3(0.5,0.83,-0.24);
void sky(){
	vec3 dir=EYEDIR;
	float height=max(.0,dir.y);
	float mu=max(dot(dir,normalize(sun_dir)),0.);
	vec3 low=vec3(.66,.791,.85);
	vec3 blue=vec3(.067,.235,.447);
	vec3 col=mix(low,blue,pow(smoothstep(-.025,.76,height),.42));
	col+=vec3(.82,.65,.36)*pow(mu,14.)*.56;
	if(dir.y>0.001){
		vec2 uv=dir.xz/(dir.y+.04)*.123;
		float small=texture(clouds,uv*1.85+vec2(.28,.71)).r;
		float thick=texture(clouds,uv).r*.75+small*.25;
		float edge=texture(clouds,uv+sun_dir.xz*.035).r;
		float shade=smoothstep(-.15,.19,edge-thick);
		vec3 white=mix(vec3(.57,.661,.736),vec3(1.22,1.22,1.16),shade);
		float amount=smoothstep(.508,.645,thick)*smoothstep(.01,.16,dir.y);
		col=mix(col,white,amount*.94);
		col+=vec3(6.0,5.4,4.65)*smoothstep(.99972,.99992,mu);
	}
	COLOR=col;
}
