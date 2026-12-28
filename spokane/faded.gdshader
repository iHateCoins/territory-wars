shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;

uniform sampler2D fade_map : filter_nearest, repeat_disable;
varying float opacity;
varying float elevation;

void vertex() {
	elevation = VERTEX.y;
	float fade = texelFetch(fade_map, ivec2(int(round(UV.x)), 0), 0).r;
	// Collapse opaque triangles in this pass. Fade decorative details away
	// completely so overlapping windows and equipment don't obscure actors.
	if (fade == 0.0) {
		VERTEX = vec3(0.0);
	}
	float residual = UV.y > 0.5 ? 0.0 : 0.14;
	opacity = mix(1.0, residual, smoothstep(0.0, 1.0, fade));
}

void fragment() {
	if (dot(NORMAL,VIEW) < 0.0) {
		NORMAL = -NORMAL;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.92;
	// Keep a thin contact edge so the collision boundary stays legible.
	float edge = (1.0 - smoothstep(0.10, 0.28, elevation)) * (1.0 - UV.y);
	ALPHA = mix(opacity, 1.0, 0.55 * edge);
}
