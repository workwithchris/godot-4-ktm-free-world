shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float ripples = sin(dot(world_xz, vec2(1.4, 0.7)) + TIME * 0.9)
		* sin(dot(world_xz, vec2(0.4, -1.1)) - TIME * 0.6);
	ALBEDO = mix(vec3(0.045, 0.085, 0.075), vec3(0.063, 0.115, 0.101), ripples * 0.5 + 0.5);
	ROUGHNESS = 0.25 + ripples * 0.09;
	SPECULAR = 0.55;
}
