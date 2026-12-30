shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec3 focus_point;
uniform vec3 eye_point;
varying vec3 location;

void vertex() {
	location = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	// Stipple only the part between the camera and the controlled actor.
	vec3 ray = normalize(eye_point-focus_point);
	vec3 v = location-focus_point;
	float along = dot(v,ray);
	float clearance = length(v-ray*along);
	if (along>0.38 && clearance<1.95) {
		float noise = fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(0.06711,0.00584))));
		if (noise>0.08+0.92*smoothstep(0.84,1.95,clearance)) { discard; }
	}
	float leaf = sin(19.0*location.x+7.0*location.y)*sin(16.0*location.z-13.0*location.x);
	ALBEDO = COLOR.rgb*(0.95+leaf*0.14);
	ROUGHNESS = 0.96;
	if (dot(NORMAL,VIEW)<0.0) { NORMAL = -NORMAL; }
}
