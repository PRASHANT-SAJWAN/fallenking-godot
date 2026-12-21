// Soft drifting cloud wisp, drawn below the camera. It thins out near the knight
// (reveal_a centre) so clouds never hide the action.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://shaders/reveal.gdshaderinc"
uniform sampler2D tex : filter_linear;
uniform float opacity = 0.35;
instance uniform float fade = 1.0;

void fragment() {
	float a = texture(tex, UV).a * opacity * fade;
	vec2 d = (SCREEN_UV - reveal_a.xy) * vec2(reveal_aspect, 1.0);
	a *= smoothstep(0.06, 0.2, length(d));
	ALBEDO = vec3(1.0, 1.0, 1.0);
	ALPHA = a;
}
