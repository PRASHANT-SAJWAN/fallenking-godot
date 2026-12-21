// Veil walls: a full-screen pass that fogs every pixel by where it is in the world.
// Ground in the knight's own region thickens into its veil towards the border; anything
// in another region is hidden behind it, so you only see across after crossing.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D veil_n : filter_nearest;     // R region id * 32
uniform sampler2D veil_l : filter_linear;      // G tiles to the border
uniform sampler2D wisp : repeat_enable, filter_linear;
uniform vec2 world_size = vec2(1536.0, 1024.0);
uniform float band = 18.0;
uniform int region = 1;                         // the knight's region
uniform vec3 color : source_color = vec3(0.8);
uniform vec2 player = vec2(0.0);
uniform vec2 wind = vec2(1.6, 0.7);
uniform float strength = 1.0;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	v.xyz /= v.w;
	float a = 0.0;
	vec3 wp = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
	if (-v.z < 400.0) {
		vec2 uv = wp.xz / world_size;
		if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
			// wall strength per coarse cell, blended between the four nearest cells so the
			// border is a soft blur, never a hard edge
			vec2 ts = vec2(textureSize(veil_n, 0));
			vec2 tc = uv * ts - 0.5;
			ivec2 i0 = ivec2(floor(tc));
			vec2 f = fract(tc);
			float c[4];
			for (int k = 0; k < 4; k++) {
				ivec2 p = clamp(i0 + ivec2(k & 1, k >> 1), ivec2(0), ivec2(ts) - 1);
				vec2 t = texelFetch(veil_n, p, 0).rg * 255.0;
				int b = int(t.r / 32.0 + 0.5);
				float e = t.g;
				float wall = 0.93;
				c[k] = b == region ? wall * pow(clamp(1.0 - e / band, 0.0, 1.0), 1.6) : wall + (1.0 - wall) * clamp(e / 6.0, 0.0, 1.0);
			}
			a = mix(mix(c[0], c[1], f.x), mix(c[2], c[3], f.x), f.y);
			// keep the knight's own surroundings readable
			a *= mix(0.4, 1.0, smoothstep(2.5, 9.0, distance(wp.xz, player)));
			// drifting wisps break up the wall
			float n = texture(wisp, wp.xz * 0.025 + TIME * wind * 0.012).r;
			float n2 = texture(wisp, wp.xz * 0.06 - TIME * wind * 0.02).r;
			a *= mix(0.82, 1.0, n * n2 * 1.6);
		}
	}
	ALBEDO = color * mix(0.92, 1.06, texture(wisp, wp.xz * 0.04 + TIME * 0.01).r);
	ALPHA = clamp(a * strength, 0.0, 1.0);
}
