shader_type spatial;
render_mode cull_disabled;
#include "weather.gdshaderinc"
uniform sampler2D artwork : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D territory : source_color, filter_nearest, repeat_disable;
uniform sampler2D fade_map : filter_nearest, repeat_disable;
varying vec3 point;

void vertex() {
	point = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	int row = int(round(UV.x));
	int index = int(round(UV.y));
	vec4 mark = texture(artwork,vec2(UV2.x,(float(row)+0.03+UV2.y*0.94)/6.0));
	if (row==0) {
		vec4 team = texelFetch(territory,ivec2(index,0),0);
		if (team.a<0.5) { discard; }
		mark.rgb *= team.rgb;
	}
	if (row>=4 && texelFetch(fade_map,ivec2(index,0),0).r>0.0) { discard; }
	vec2 plane = point.xz+point.y*vec2(0.39,1.0);
	float wear = mottling(plane*3.0)*0.64+mottling(plane*19.0)*0.36;
	if (mark.a<0.42 || wear<degradation*(row>=4 ? 0.36 : 0.30)) { discard; }
	ALBEDO = mark.rgb*(0.69+0.39*wear);
	ROUGHNESS = 0.96;
	SPECULAR = 0.08;
}
