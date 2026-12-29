shader_type spatial;
render_mode cull_disabled;

uniform bool architecture = false;
uniform sampler2D fade_map : filter_nearest, repeat_disable;
varying vec3 world_pos;
varying float horizontal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	horizontal = abs(NORMAL.y);
	// Send only obstructing buildings to the transparent material.
	if (architecture && texelFetch(fade_map, ivec2(int(round(UV.x)), 0), 0).r > 0.0) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n,VIEW) < 0.0) {
		n = -n;
	}
	NORMAL = n;
	vec3 paint = COLOR.rgb;
	if (architecture && horizontal > 0.99 && world_pos.y > 5.0) {
		vec2 tile = fract(world_pos.xz / vec2(5.0,3.0));
		float seam = min(tile.x,tile.y);
		paint *= mix(0.88,1.0,smoothstep(0.0,0.036,seam));
	} else if (architecture && horizontal < 0.1 && UV.y < 0.5) {
		float course = floor(world_pos.y * 3.0);
		vec2 cell = vec2(floor((world_pos.x+world_pos.z)*1.3+mod(course,2.0)*0.5),course);
		float grain = fract(sin(dot(cell,vec2(12.9898,78.233)))*43758.5453);
		paint *= 0.93+grain*0.1;
	}
	ALBEDO = paint;
	ROUGHNESS = 0.92;
	SPECULAR = 0.18;
	if (architecture && UV.y > 1.5) {
		ROUGHNESS = 0.26;
		SPECULAR = 0.6;
		if (UV.y > 2.5) {
			EMISSION = paint * (OUTPUT_IS_SRGB ? 0.45 : 1.55);
		}
	}
}
