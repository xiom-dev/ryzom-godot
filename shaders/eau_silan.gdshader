shader_type spatial;
render_mode cull_disabled;
void fragment() {
	float onde = sin(UV.x*8.0+TIME*0.8)*cos(UV.y*7.0-TIME*0.65);
	ALBEDO = mix(vec3(0.035,0.19,0.19),vec3(0.12,0.36,0.31),onde*0.5+0.5);
	ROUGHNESS = 0.2;
	METALLIC = 0.25;
	ALPHA = 0.82;
}
