shader_type spatial;
render_mode cull_disabled;
#include "weather.gdshaderinc"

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
	if (degradation>0.0 && surface!=8 && surface!=6) {
		vec2 q = ground+weather_offset;
		bool slab = surface==2 || surface==9 || surface==7;
		if (slab) { q += vec2(19.31,37.71); }
		float age = exposure_at(ground);
		float stain = mottling(q*0.43)*0.64+(slab ? mottling(q*0.23) : cloud)*0.36;
		float pits = smoothstep(0.57,0.78,stain+grit*0.21+chips*0.12);
		if (surface==1 || surface==2 || surface==4 || surface==9) {
			// Fragment two narrow contours into fissures and secondary branches.
			vec2 warped = q+vec2(chips-0.5,cloud-0.5)*0.32;
			float fault = mottling(warped*0.49);
			float branch = mottling(warped*1.24);
			float seam = abs(fault-0.48);
			float fracture = 1.0-smoothstep(0.006,0.032,seam);
			fracture += (1.0-smoothstep(0.001,0.026,abs(branch-0.52)))*(1.0-smoothstep(0.0,0.17,seam));
			float line = min(1.0,fracture)*smoothstep(0.42,0.66,stain+grit*0.13);
			float breakage = smoothstep(0.66,0.77,stain+0.18*grit+0.12*chips);
			float wear = age*(surface==4 ? 0.29 : (slab ? 0.64 : 0.87));
			base *= 1.0-wear*min(0.76,0.53*breakage+0.71*line+0.14*pits);
			base *= mix(vec3(1.0),vec3(1.08,0.88,0.65),wear*pits);
			relief -= wear*(0.72*breakage+0.5*line);
			rough = mix(rough,0.93,clamp(wear*breakage,0.0,1.0));
		} else if (surface==3) {
			// Leave a readable stripe even on the worst crossings.
			base *= 1.0-0.51*age*smoothstep(0.57,0.73,stain+chips*0.28+grit*0.31);
		} else if (surface==7) {
			base *= 1.0-age*(0.13+pits*0.49);
			base = mix(base,base*vec3(0.46,0.68,0.31),age*smoothstep(0.59,0.82,stain+grit*0.12));
		} else if (surface==5 || surface==0) {
			base = oxide(base,age*pits*(surface==5 ? 1.0 : 0.36),chips);
		}
	}
	// Screen derivatives keep the bump amplitude bounded as the camera zooms.
	vec2 slope = vec2(dFdx(relief),dFdy(relief))/max(fwidth(ground),vec2(0.03));
	NORMAL = normalize(n-vec3(slope,0.0)*strength);
	ALBEDO = base;
	EMISSION = surface == 8 ? base * (OUTPUT_IS_SRGB ? 0.7 : 2.3) : vec3(0.0);
	ROUGHNESS = rough;
	SPECULAR = surface == 5 ? 0.54 : 0.28;
}
