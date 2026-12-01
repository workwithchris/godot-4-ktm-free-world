shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 uv_scale = vec2(0.34, 0.34);

// Global "just rained" wetness control (0 = bone dry, 1 = soaked). Drive this
// from a weather system later via ShaderMaterial.set_shader_parameter("wetness", x).
uniform float wetness : hint_range(0.0, 1.0) = 0.12;
uniform vec3 wet_tint : source_color = vec3(0.02, 0.022, 0.026);
uniform float tire_wear_strength : hint_range(0.0, 1.0) = 0.4;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

#include "res://shaders/noise.gdshaderinc"

void fragment() {
	vec2 uv = v_world_pos.xz * uv_scale;
	// Authored as sRGB; convert before lighting or the road reads as pale concrete.
	vec3 tex = pow(texture(asphalt_tex, uv).rgb, vec3(2.2));
	tex = mix(vec3(0.86), tex, 0.55);

	// Freshly pitched dark charcoal asphalt with fine aggregate grain and subtle patch repairs.
	float grain = value_noise(v_world_pos.xz * 2.7);
	vec3 albedo = tex * vec3(0.068, 0.069, 0.073) * mix(0.90, 1.10, grain);

	float patch = smoothstep(0.62, 0.76, value_noise(v_world_pos.xz * 0.085));
	albedo = mix(albedo, albedo * 1.45 + vec3(0.006, 0.006, 0.007), patch * 0.30);

	// Hairline cracks / tar seams.
	float seam = 1.0 - smoothstep(0.0, 0.035, abs(value_noise(v_world_pos.xz * 0.42) - 0.5));
	albedo *= 1.0 - seam * 0.35;

	// Low-frequency blobs read as puddles; only shiny/dark where wetness is high.
	float puddle = smoothstep(0.55, 0.78, value_noise(v_world_pos.xz * 0.05)) * wetness;

	// UV.x is across the ribbon and UV.y follows the street in metres.
	float tracks = 1.0 - smoothstep(0.025, 0.11, abs(abs(UV.x - 0.5) - 0.25));
	float streak = value_noise(vec2(UV.x * 22.0, UV.y * 0.055));
	float wear = tracks * mix(0.45, 1.0, streak) * tire_wear_strength;
	float shoulder = smoothstep(0.40, 0.50, abs(UV.x - 0.5));
	albedo = mix(albedo, albedo * vec3(1.27, 1.19, 1.08), shoulder * grain);

	albedo = mix(albedo, albedo * 0.7, wear);
	albedo = mix(albedo, pow(wet_tint, vec3(2.2)), puddle * 0.7);

	ALBEDO = albedo;
	ROUGHNESS = clamp(mix(0.90, 0.10, puddle) - wear * 0.08, 0.05, 1.0);
	METALLIC = puddle * 0.15;
	SPECULAR = mix(0.3, 0.9, puddle);
}
