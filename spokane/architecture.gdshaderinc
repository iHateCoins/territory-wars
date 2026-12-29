uniform sampler2D fade_map : filter_nearest, repeat_disable;
uniform sampler2D envelope : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D windows : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 world_pos;
varying float wall_run;

#ifdef FADED
varying float opacity;
#endif

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	// Project onto the original edge tangent, even for angled OSM walls.
	wall_run = dot(VERTEX.xz,vec2(NORMAL.z,-NORMAL.x));
#ifdef FADED
	float fade = texelFetch(fade_map, ivec2(int(round(UV.x)), 0), 0).r;
	if (fade == 0.0) { VERTEX = vec3(0.0); }
	float residual = UV.y > 0.5 ? 0.0 : 0.14;
	opacity = mix(1.0, residual, smoothstep(0.0, 1.0, fade));
#else
	if (texelFetch(fade_map, ivec2(int(round(UV.x)), 0), 0).r > 0.0) {
		VERTEX = vec3(0.0);
	}
#endif
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n,VIEW) < 0.0) { n = -n; }
	NORMAL = n;
	vec3 paint = COLOR.rgb;
	int surface = int(round(UV.y));
	float rough = 0.84;
	float shine = 0.21;
	EMISSION = vec3(0.0);
	if (surface == 0) {
		int tile = int(round(UV2.x));
		if (tile < 4) {
			bool roof = tile >= 2;
			vec2 p = roof ? world_pos.xz/13.0 : vec2(wall_run,-world_pos.y)/4.5;
			if (roof && mod(round(UV.x),2.0)>0.5) { p = p.yx; }
			p += fract(vec2(0.218,0.633)*round(UV.x));
			// Mirror at the swatch boundaries. Sample with smooth derivatives
			// and an inset so distant mips don't pick up adjacent materials.
			vec2 repeat_uv = 1.0-abs(mod(p,2.0)-1.0);
			vec2 quadrant = vec2(float(tile%2),float(tile/2));
			vec2 uv = (quadrant+0.018+repeat_uv*0.964)*0.5;
			vec3 texel = textureGrad(envelope,uv,dFdx(p)*0.482,dFdy(p)*0.482).rgb;
			if (roof) {
				float luma = dot(texel,vec3(0.3,0.58,0.12));
				float reference = tile == 2 ? 0.11 : 0.26;
				if (OUTPUT_IS_SRGB) { reference = tile == 2 ? 0.36 : 0.55; }
				paint *= clamp(luma/reference,0.28,2.2);
				rough = tile == 2 ? 0.88 : 0.48;
			} else {
				paint *= texel;
				paint *= 0.58+0.42*smoothstep(0.0,1.5,world_pos.y);
			}
		}
	} else if (surface>=2 && surface<=9) {
		int slot = surface-2;
		vec2 cell = vec2(float(slot%4),float(slot/4));
		vec2 uv = (cell+0.024+UV2*0.952)/vec2(4.0,2.0);
		vec3 glass = texture(windows,uv).rgb;
		bool lit = slot==3 || slot==4 || slot==5 || slot==7;
		paint = glass*0.74;
		EMISSION = glass*(lit ? 1.45 : 0.28)*(OUTPUT_IS_SRGB ? 0.52 : 1.0);
		rough = slot==6 ? 0.61 : 0.29;
		shine = 0.53;
	} else if (surface==10) {
		EMISSION = paint*(OUTPUT_IS_SRGB ? 0.65 : 2.25);
	} else if (surface==11 || surface==12) {
		vec2 segments = UV2*vec2(4.0,2.0);
		vec2 edge = abs(fract(segments)-0.5);
		float frame = smoothstep(0.43,0.49,max(edge.x,edge.y));
		if (surface==11) {
			paint *= 0.72+0.27*step(0.075,fract(segments.y*5.0));
		} else {
			paint *= 0.7+0.52*UV2.y;
		}
		paint = mix(paint,vec3(0.36),frame);
		rough = 0.32;
		shine = 0.64;
	} else if (surface==13) {
		rough = 0.55;
	} else if (surface==14) {
		vec2 xy = UV2*2.0-1.0;
		float r = length(xy);
		float aa = clamp(fwidth(r),0.012,0.15);
		float rim = smoothstep(0.86-aa,0.86+aa,r);
		float hub = 1.0-smoothstep(0.17-aa,0.17+aa,r);
		float rings = smoothstep(0.65,0.95,cos(37.7*r));
		float spokes = 1.0-smoothstep(0.02,0.02+aa,min(abs(xy.x),abs(xy.y)));
		float grille = max(hub,max(spokes,0.59*rings));
		paint *= mix(0.08+0.77*grille,1.0,rim);
		rough = 0.52;
	}
	ALBEDO = paint;
	ROUGHNESS = rough;
	SPECULAR = shine;
#ifdef FADED
	// Keep the original collision boundary visible while hiding decorations.
	float edge = (1.0 - smoothstep(0.10, 0.28, world_pos.y)) * (1.0 - step(0.5, UV.y));
	ALPHA = mix(opacity, 1.0, 0.55 * edge);
#endif
}
