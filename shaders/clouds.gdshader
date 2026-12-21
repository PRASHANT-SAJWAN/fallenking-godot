// Slowly drifting cloud shell over the globe.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;
varying vec3 lp;
float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float n3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
	           mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { lp = VERTEX; }
void fragment() {
	vec3 p = normalize(lp) * 4.0 + vec3(TIME * 0.02, 0.0, TIME * 0.01);
	float c = 0.5 * n3(p) + 0.25 * n3(p * 2.1) + 0.125 * n3(p * 4.3);
	ALBEDO = vec3(1.0);
	ALPHA = smoothstep(0.55, 0.75, c) * 0.55;
}
