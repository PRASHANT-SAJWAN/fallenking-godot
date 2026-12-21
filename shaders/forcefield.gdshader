// The knight's forcefield bubble: bright rim, faint scrolling bands, flashes on impact.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec3 color : source_color = vec3(0.45, 0.7, 1.0);
uniform float strength = 1.0;     // fades the whole bubble in and out
uniform float hit = 0.0;          // impact flash, decays in script
varying vec3 lp;

void vertex() { lp = VERTEX; }

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float bands = 0.5 + 0.5 * sin(lp.y * 22.0 - TIME * 6.0);
	bands = step(0.82, bands) * 0.35;
	float hexish = step(0.93, fract(atan(lp.z, lp.x) * 2.5 + TIME * 0.2)) * 0.25;
	float a = rim * 0.75 + bands * 0.5 + hexish * 0.6 + 0.015 + hit * rim * 0.8;
	ALBEDO = mix(color, vec3(1.0), hit * 0.4) * a * strength * 0.8;
}
