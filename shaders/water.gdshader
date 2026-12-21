// Pixel-snapped animated water. COLOR.r = depth (0 shallow..1 deep), COLOR.g = shore foam.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

uniform vec3 shallow : source_color = vec3(0.12, 0.52, 0.68);
uniform vec3 deep : source_color = vec3(0.04, 0.2, 0.4);
uniform vec3 foam : source_color = vec3(0.92, 0.97, 1.0);
uniform bool lava = false;
varying vec3 wpos;
varying vec4 vcol;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vcol = COLOR;
}

void fragment() {
	vec2 p = floor(wpos.xz * 16.0) / 16.0;
	float t = TIME;
	if (lava) {
		float n = noise(p * 0.9 + vec2(t * 0.05, t * 0.03)) * 0.6 + noise(p * 2.7 - vec2(t * 0.1, 0.0)) * 0.4;
		float crack = smoothstep(0.42, 0.5, n) * (1.0 - smoothstep(0.5, 0.58, n));
		vec3 c = mix(vec3(0.35, 0.05, 0.02), vec3(1.0, 0.45, 0.08), n);
		c = mix(c, vec3(1.0, 0.9, 0.4), crack);
		ALBEDO = c * 0.4;
		EMISSION = c * 2.2;
		ALPHA = 1.0;
		ROUGHNESS = 0.6;
	} else {
		float n = noise(p * 1.1 + vec2(t * 0.22, t * 0.15)) * 0.6 + noise(p * 2.9 - vec2(t * 0.27, -t * 0.19)) * 0.4;
		float d = vcol.r;
		vec3 c = mix(shallow, deep, d);
		c += smoothstep(0.64, 0.68, n) * 0.14;
		c -= smoothstep(0.32, 0.28, n) * 0.04;
		float f = step(0.78, vcol.g * 0.9 + (noise(p * 3.0 + vec2(t * 0.7, t * 0.4)) - 0.5) * 0.6);
		c = mix(c, foam, f * 0.7);
		ALBEDO = c;
		ALPHA = mix(0.86, 0.96, d) + f * 0.1;
		ROUGHNESS = 0.08;
		SPECULAR = 0.35;
	}
}
