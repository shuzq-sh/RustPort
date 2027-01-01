shader_type canvas_item;
varying vec4 ink;
void vertex(){ink=COLOR;}
void fragment(){
	COLOR=vec4(ink.rgb,ink.a*texture(TEXTURE,UV).a);
}
