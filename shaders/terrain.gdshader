shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Stone-slab scan used for the city floor. Real CC0 Poly Haven paving.
uniform sampler2D paving_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float paving_scale = 0.30;
uniform float urban_paving : hint_range(0.0, 1.0) = 1.0;

uniform sampler2D land_cover_tex : filter_linear, repeat_disable;
uniform bool land_cover_enabled = false;
uniform vec2 terrain_origin;
uniform vec2 terrain_size = vec2(1.0);

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

#include "res://shaders/noise.gdshaderinc"

void fragment() {
	vec2 p = v_world_pos.xz;
	// COLOR is authored sRGB: rgb = ground tint, a = urban-ness (1 = paved city).
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	float urban = COLOR.a * urban_paving;

	float n1 = value_noise(p * 0.02);
	float n2 = value_noise(p * 0.11);
	float n3 = value_noise(p * 0.75);

	vec3 pave = pow(texture(paving_tex, p * paving_scale).rgb, vec3(2.2));
	// Normalise the scan to a consistent stone brightness, keeping its hue.
	pave /= max(dot(pave, vec3(0.2126, 0.7152, 0.0722)), 0.001);
	float joint = smoothstep(0.30, 0.58, value_noise(p * 0.85));
	vec3 paved = pave * mix(0.36, 0.44, joint) * vec3(1.04, 0.99, 0.91);

	// Crisp slab joints in world space so the paving still reads as laid stone
	// up close instead of blurring into the texture's mipmaps.
	vec2 slab = fract(p / 0.60);
	float edge = min(min(slab.x, 1.0 - slab.x), min(slab.y, 1.0 - slab.y));
	float slab_joint = smoothstep(0.0, 0.04, edge);
	float slab_id = hash21(floor(p / 0.60) + 11.0);
	paved *= mix(0.74, 1.0, slab_joint) * mix(0.90, 1.08, slab_id);

	vec3 dirt = tint * mix(0.45, 1.0, n2) * mix(0.85, 1.12, n3);

	vec3 albedo = mix(dirt, paved, urban);
	// Dust / gravel drifts over the paving so the floor isn't a uniform slab field.
	albedo = mix(albedo, dirt * 1.3, smoothstep(0.68, 0.88, n2) * urban * 0.22);

	if (land_cover_enabled) {
		vec4 cover = texture(land_cover_tex, (p - terrain_origin) / terrain_size);
		float field = mix(0.72, 1.15, value_noise(p * vec2(0.12, 0.035)));
		float foliage = mix(0.62, 1.18, n1) * mix(0.82, 1.12, n2);
		albedo = mix(albedo, vec3(0.15, 0.17, 0.075) * field, cover.r);
		albedo = mix(albedo, vec3(0.048, 0.094, 0.032) * foliage, cover.g);
		albedo = mix(albedo, vec3(0.10, 0.17, 0.062) * foliage, cover.b);
		albedo = mix(albedo, vec3(0.05, 0.083, 0.071), cover.a);
		urban *= 1.0 - max(cover.r, max(cover.g, cover.b));
	}
	ALBEDO = albedo;
	ROUGHNESS = mix(0.97, 0.82, urban * joint);
	SPECULAR = 0.25;
}
