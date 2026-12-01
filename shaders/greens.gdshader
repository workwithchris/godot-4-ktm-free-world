shader_type spatial;

uniform sampler2D land_cover_tex : filter_linear, repeat_disable;
uniform bool land_cover_enabled = false;
uniform vec2 terrain_origin;
uniform vec2 terrain_size = vec2(1.0);

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// Legacy green polygons can sit above the coarse DEM inside river corridors.
	if (land_cover_enabled && texture(land_cover_tex, (world_xz - terrain_origin) / terrain_size).a > 0.4) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
