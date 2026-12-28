shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform bool architecture = false;
uniform vec3 focus;
varying vec3 world_pos;
varying float horizontal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	horizontal = abs(NORMAL.y);
}

void fragment() {
	// Cut only elevated surfaces between the camera and the player.
	// The physical building still blocks movement and gunfire.
	if (architecture && world_pos.y > 0.38) {
		vec3 sight = normalize(CAMERA_POSITION_WORLD - focus);
		vec3 offset = world_pos - focus;
		float along = dot(offset,sight);
		float radius = 3.1 + world_pos.y * 0.12;
		if (along > 0.0 && length(offset - along*sight) < radius) {
			discard;
		}
	}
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
	} else if (architecture && horizontal < 0.1 && paint.r > 0.32 && paint.b < 0.72) {
		float course = floor(world_pos.y * 3.0);
		vec2 cell = vec2(floor((world_pos.x+world_pos.z)*1.3+mod(course,2.0)*0.5),course);
		float grain = fract(sin(dot(cell,vec2(12.9898,78.233)))*43758.5453);
		paint *= 0.93+grain*0.1;
	}
	ALBEDO = paint;
	ROUGHNESS = 0.92;
}
