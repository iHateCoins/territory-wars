shader_type spatial;
render_mode cull_disabled;

// UV.x is a surface tag from pavement.gd. World coordinates make the
// aggregate continuous across independently imported road segments.
uniform sampler2D aggregate : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D greens : filter_linear, repeat_disable, hint_default_black;
uniform vec2 map_size = vec2(0.0);
uniform vec3 grass_tint : source_color;
varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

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

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n,VIEW) < 0.0) { n = -n; }
	vec3 base = COLOR.rgb;
	float rough = 0.88;
	float strength = 0.0;
	int surface = int(round(UV.x));
	// Sample in linear data space. These values modulate the authored
	// palette and are not used as literal RGB albedos.
	float grain = texture(aggregate,ground/9.0).g;
	vec2 rotated = vec2(ground.x+ground.y,ground.y-ground.x);
	float coarse = texture(aggregate,rotated/32.0).g;
	float grit = (grain-0.39)*2.4+(coarse-0.39)*1.15;
	float cloud = mottling(ground*0.26);
	float chips = mottling(ground*5.7);
	float relief = 0.0;
	if (surface == 1 || surface == 4) {
		// Small pockets of damp pavement, with a broader dry surround.
		float damp = smoothstep(0.62,0.82,cloud*0.61+0.39*mottling(ground*0.075)+grit*0.12);
		base *= clamp(0.76+cloud*0.42+grit*1.12,0.45,1.65)*(1.0-damp*0.30);
		rough = mix(surface == 4 ? 0.72 : 0.86,0.39,damp);
		float across = abs(UV.y)+(cloud-0.5)*0.22;
		float tracks = 1.0-smoothstep(0.06,0.86,abs(abs(across-2.12)-0.83));
		tracks *= 1.0-smoothstep(0.0,0.35,UV.x-1.0);
		base *= 1.0-tracks*(0.08+0.14*chips);
		rough -= tracks*0.10;
		strength = 0.018;
		relief = grit;
	} else if (surface == 2 || surface == 7 || surface == 9) {
		base *= clamp(0.74+cloud*0.32+grit*0.7+chips*0.13,0.58,1.38);
		if (surface == 9 && map_size.x>0.0) {
			vec2 warp = vec2(cloud-0.5,mottling(ground*0.64)-0.5)*0.78;
			float mask = texture(greens,(ground+warp)/map_size).r;
			float grass = smoothstep(0.04,0.68,mask*(0.38+0.98*cloud+0.67*grit+chips*0.49));
			vec3 soil = vec3(0.122,0.088,0.054)*(0.57+0.61*chips+0.54*grit);
			if (OUTPUT_IS_SRGB) { soil = sqrt(max(vec3(0.0),soil)); }
			base = mix(base,soil,smoothstep(0.01,0.22,mask*(0.54+chips+grit)));
			base = mix(base,grass_tint*(0.46+cloud*0.58+grit*0.52+chips*0.34),grass);
		}
		rough = 0.83;
		strength = 0.009;
		relief = grit;
	} else if (surface == 3) {
		float wear = smoothstep(0.23,0.55,chips*0.54+cloud*0.34+grit*0.55);
		base = mix(OUTPUT_IS_SRGB ? vec3(0.31,0.32,0.34) : vec3(0.078,0.083,0.094),base,0.12+0.81*wear);
		rough = 0.70;
	} else if (surface == 5) {
		rough = 0.52;
		base *= 0.87+chips*0.20;
	}
	// Screen derivatives keep the bump amplitude bounded as the camera zooms.
	vec2 slope = vec2(dFdx(relief),dFdy(relief))/max(fwidth(ground),vec2(0.03));
	NORMAL = normalize(n-vec3(slope,0.0)*strength);
	ALBEDO = base;
	EMISSION = surface == 8 ? base * (OUTPUT_IS_SRGB ? 0.7 : 2.3) : vec3(0.0);
	ROUGHNESS = rough;
	SPECULAR = surface == 5 ? 0.54 : 0.28;
}
