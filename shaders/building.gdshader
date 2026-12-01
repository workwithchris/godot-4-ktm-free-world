shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Surface scans (CC0 brick & lime plaster). Windows and shopfronts are real 3D
// MultiMesh geometry placed cleanly per wall edge by HouseDressing.
uniform sampler2D window_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D brick_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform float grime_strength : hint_range(0.0, 1.0) = 0.25;
uniform vec3 grime_color : source_color = vec3(0.11, 0.10, 0.09);

uniform float lit_window_chance : hint_range(0.0, 1.0) = 0.0;
uniform vec3 lit_window_color : source_color = vec3(1.0, 0.74, 0.38);
uniform float lit_window_energy = 0.85;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_height_frac;
varying float v_local_y;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_local_y = v_world_pos.y - CUSTOM0.r;
	v_height_frac = clamp(v_local_y / max(CUSTOM0.g, 0.001), 0.0, 1.0);
}

#include "res://shaders/noise.gdshaderinc"

void fragment() {
	vec2 wall_axis = normalize(vec2(v_world_normal.z, -v_world_normal.x));
	vec2 wall_coords = vec2(dot(v_world_pos.xz, wall_axis), v_local_y);

	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	float b_id = hash21(floor(v_world_pos.xz * 0.025) + 3.7);

	// Brick texture on warm red/earth tones, neutral plaster grain on pale walls
	vec3 brick_col = pow(texture(brick_tex, wall_coords * 0.60).rgb, vec3(2.2));
	vec3 plaster_col = pow(texture(plaster_tex, wall_coords * 0.35).rgb, vec3(2.2));
	float brick_luma = dot(brick_col, vec3(0.2126, 0.7152, 0.0722));
	float plaster_luma = dot(plaster_col, vec3(0.2126, 0.7152, 0.0722));
	float warmth = clamp((tint.r - tint.b) * 3.2, 0.0, 1.0);
	float is_brick = smoothstep(0.28, 0.62, warmth);

	vec3 plaster_mod = vec3(plaster_luma / max(0.001, mix(plaster_luma, 0.45, 0.35)));
	vec3 brick_mod = brick_col / max(brick_luma, 0.001);
	vec3 detail = mix(plaster_mod, brick_mod, is_brick);
	detail = 1.0 + (detail - 1.0) * 0.78;

	vec3 wall_base = tint * mix(vec3(1.0), detail, 0.52) * 0.88;
	wall_base *= mix(0.93, 1.07, fract(b_id * 7.31));

	// Subtle horizontal storey cornice line every 3.0 m + top parapet trim
	float floor_mod = fract(v_local_y / 3.0);
	float cornice = smoothstep(0.94, 0.965, floor_mod) * (1.0 - smoothstep(0.99, 1.0, floor_mod));
	float top_band = smoothstep(0.96, 0.985, v_height_frac);
	vec3 trim_col = mix(tint * 1.15, vec3(0.26, 0.17, 0.12), is_brick * 0.65);
	wall_base = mix(wall_base, trim_col, max(cornice * 0.65, top_band * 0.45));

	// Subtle damp plinth & upper rain blotch weathering (weatherWalls style)
	float plinth = 1.0 - smoothstep(0.15, 1.15, v_local_y);
	float streak = 0.5 + 0.5 * sin(wall_coords.x * 2.3 + sin(wall_coords.x * 0.71) * 3.0);
	float stain = streak * smoothstep(0.45, 1.0, fract(v_local_y * 0.31 + sin(wall_coords.x * 0.13))) * 0.10;
	wall_base *= (1.0 - plinth * 0.26) * (1.0 - stain);

	// Distance-fallback: beyond ~180 m where 3D window detail fades, hint faint storeys
	float dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	float far_mix = smoothstep(140.0, 240.0, dist);
	vec4 tex = texture(window_tex, wall_coords * vec2(0.104, 0.0833));
	float far_mask = smoothstep(0.25, 0.55, tex.a) * step(2.8, v_local_y) * far_mix;
	vec3 albedo = mix(wall_base, pow(tex.rgb, vec3(2.2)), far_mask);
	float lit = far_mask * smoothstep(0.75, 0.9, tex.a) * step(hash21(floor(wall_coords * 0.35)), lit_window_chance);

	ALBEDO = albedo;
	ROUGHNESS = 0.90;
	METALLIC = 0.0;
	SPECULAR = 0.28;
	EMISSION = lit_window_color * lit_window_energy * lit;
	AO = clamp(0.70 + 0.30 * v_height_frac, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.55;
}
