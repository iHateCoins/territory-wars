// Both material passes use map metres, including the ghosted buildings.
uniform float degradation : hint_range(0.0,1.0) = 0.0;
uniform vec2 weather_offset = vec2(0.0);

float hash21(vec2 p) {
	vec3 p3 = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float mottling(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash21(cell),hash21(cell+vec2(1,0)),f.x),
	           mix(hash21(cell+vec2(0,1)),hash21(cell+vec2(1,1)),f.x),f.y);
}

// Slow variations in maintenance keep groups of nearby lots related.
float exposure_at(vec2 p) {
	float district = mottling((p+weather_offset)*0.026);
	return degradation * mix(0.37,1.25,smoothstep(0.21,0.78,district));
}

vec3 oxide(vec3 base, float amount, float grain) {
	vec3 rust = OUTPUT_IS_SRGB ? vec3(0.443,0.243,0.123) : vec3(0.165,0.048,0.014);
	return mix(base,rust*(0.56+grain*0.91),clamp(amount,0.0,0.91));
}
