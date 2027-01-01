shader_type canvas_item;
uniform sampler2D view : hint_screen_texture, filter_linear_mipmap, repeat_disable;
void fragment(){
	vec3 bg=textureLod(view,SCREEN_UV,2.35).rgb;
	COLOR=vec4(bg*.66+vec3(.018,.015,.012),1.);
}
