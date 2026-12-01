shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/noise.gdshaderinc"

void fragment() {
	vec2 p = UV / 0.3;
	float patches = smoothstep(0.18, 0.88, value_noise(p * 0.13));
	float grain = value_noise(p * 2.7);
	vec3 grass = mix(vec3(0.105, 0.153, 0.045), vec3(0.178, 0.190, 0.081), patches);
	ALBEDO = grass * mix(0.86, 1.14, grain);
	ROUGHNESS = 0.96;
}
