shader_type spatial;
uniform float roll = 0.0;
uniform float steering = 0.0;
uniform bool braking = false;

vec3 wheel_transform(vec3 p, float yaw) {
	float s = sin(roll), c = cos(roll);
	p.yz = vec2(c*p.y-s*p.z,s*p.y+c*p.z);
	s = sin(yaw);
	c = cos(yaw);
	p.xz = vec2(c*p.x+s*p.z,-s*p.x+c*p.z);
	return p;
}

void vertex() {
	if (UV.y>0.1) {
		vec3 pivot = vec3(UV2.x,UV.y+0.04,UV2.y);
		float yaw = UV2.y<0.0 ? steering : 0.0;
		VERTEX = pivot+wheel_transform(VERTEX-pivot,yaw);
		NORMAL = wheel_transform(NORMAL,yaw);
	}
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb+0.055)/1.055,vec3(2.4)),COLOR.rgb/12.92,lessThanEqual(COLOR.rgb,vec3(0.04045)));
	}
}

void fragment() {
	int finish = int(round(UV.x));
	vec3 tint = COLOR.rgb;
	float rim = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
	ROUGHNESS = 0.76;
	METALLIC = 0.0;
	EMISSION = vec3(0.0);
	if (finish==1) {
		ROUGHNESS = 0.29;
		METALLIC = 0.38;
		tint = mix(tint,vec3(0.53,0.64,0.76),rim*0.22);
	} else if (finish==2) {
		ROUGHNESS = 0.14;
		tint = mix(tint,vec3(0.41,0.64,0.79),rim*0.66);
	} else if (finish==3) {
		METALLIC = 0.57;
		ROUGHNESS = 0.31;
	} else if (finish>=4) {
		float glow = finish==4 ? 2.2 : (finish==5 ? (braking ? 5.6 : 0.44) : 1.36);
		EMISSION = tint*glow*(OUTPUT_IS_SRGB ? 0.46 : 1.0);
	}
	ALBEDO = tint;
}
