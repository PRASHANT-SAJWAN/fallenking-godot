// Structure surfaces: pixel textures projected in world space (16 px per metre) for
// walls and roofs, or plain UVs for doors and windows. Windows glow at night.
shader_type spatial;
#include "res://shaders/reveal.gdshaderinc"

uniform sampler2D tex : source_color, filter_nearest;
uniform bool triplanar = true;
uniform float tri_scale = 0.5;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	reveal_clip(SCREEN_UV, FRAGCOORD.xy, -VERTEX.z, PROJECTION_MATRIX);
	vec4 c;
	if (triplanar) {
		vec3 b = pow(abs(wnrm), vec3(8.0));
		b /= (b.x + b.y + b.z);
		vec3 p = wpos * tri_scale;
		c = texture(tex, vec2(p.z, -p.y)) * b.x + texture(tex, vec2(p.x, p.z)) * b.y + texture(tex, vec2(p.x, -p.y)) * b.z;
	} else {
		c = texture(tex, UV);
	}
	ALBEDO = c.rgb;
	ROUGHNESS = 0.9;
	EMISSION = emission_color * emission_energy * c.rgb;
}
