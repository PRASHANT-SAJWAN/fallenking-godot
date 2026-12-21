// See-through circles. Anything nearer the camera than the knight (reveal_a) or the aim
// point (reveal_b) is stippled away inside a small screen circle, so the knight and
// whatever is close to them stay visible behind trees and walls.
// Each vec4 is (screen uv x, uv y, radius in screen heights, view depth); radius 0 = off.
global uniform vec4 reveal_a;
global uniform vec4 reveal_b;
global uniform float reveal_aspect;

float reveal_bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	const float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[y * 4 + x] + 0.5) / 16.0;
}

float reveal_one(vec4 r, vec2 uv, float depth) {
	if (r.z <= 0.0 || depth > r.w) {
		return 0.0;
	}
	vec2 d = (uv - r.xy) * vec2(reveal_aspect, 1.0);
	return 1.0 - smoothstep(r.z * 0.55, r.z, length(d));
}

// Call from fragment(): reveal_clip(SCREEN_UV, FRAGCOORD.xy, -VERTEX.z, PROJECTION_MATRIX);
void reveal_clip(vec2 uv, vec2 frag, float depth, mat4 proj) {
	if (proj[3][3] > 0.5) {
		return; // orthographic = the sun's shadow pass: keep full shadows
	}
	float f = max(reveal_one(reveal_a, uv, depth), reveal_one(reveal_b, uv, depth)) * 0.8;
	if (f > 0.0 && reveal_bayer4(frag) < f) {
		discard;
	}
}
