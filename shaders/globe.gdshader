// The planet on the map screen. The explored continent (the world map image) is wrapped
// onto the front cap of the sphere with an orthographic projection, so seen head-on it
// matches the flat map. The rest of the planet is ocean with fogged, uncharted lands.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform sampler2D map_tex : source_color, filter_linear;
uniform float aspect = 1.0;     // map height / width
uniform float cap = 0.8;            // half-width of the explored square on the unit sphere
uniform vec3 ocean : source_color = vec3(0.11, 0.24, 0.44);
varying vec3 lp;

float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float n3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
	           mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { float a = 0.5, s = 0.0; for (int k = 0; k < 5; k++) { s += a * n3(p); p *= 2.03; a *= 0.5; } return s; }

void vertex() { lp = VERTEX; }

void fragment() {
	vec3 n = normalize(lp);
	vec3 col;
	float wet = 1.0;
	// uncharted lands elsewhere on the planet (muted, as if seen through haze)
	float e = fbm(n * 3.2 + vec3(7.0));
	float land = smoothstep(0.56, 0.58, e);
	float lat = abs(n.y);
	vec3 far_land = mix(vec3(0.33, 0.42, 0.28), vec3(0.55, 0.48, 0.34), fbm(n * 9.0));
	far_land = mix(far_land, vec3(0.86, 0.9, 0.95), smoothstep(0.72, 0.82, lat));
	vec3 sea = mix(ocean * 0.8, ocean * 1.15, fbm(n * 14.0));
	sea = mix(sea, vec3(0.8, 0.88, 0.95), smoothstep(0.86, 0.92, lat));
	col = mix(sea, far_land, land);
	wet = 1.0 - land;
	// keep the far lands away from the explored region
	vec2 uv = vec2(n.x / (2.0 * cap) + 0.5, -n.y / (2.0 * cap * aspect) + 0.5);
	float inside = step(0.0, n.z) * step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	float near = step(0.0, n.z) * (1.0 - smoothstep(0.0, 0.25, -min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y))));
	col = mix(col, sea, near * land);
	wet = mix(wet, 1.0, near * land);
	if (inside > 0.5) {
		vec3 m = texture(map_tex, uv).rgb;
		float blend = smoothstep(0.0, 0.03, edge);
		col = mix(sea, m, blend);
		float water = step(m.r + 0.08, m.b);
		wet = mix(1.0, water, blend);
	}
	ALBEDO = col;
	ROUGHNESS = mix(0.9, 0.35, wet);
	SPECULAR = 0.3 * wet;
}
