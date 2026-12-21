// Pixel-art sprite card. Billboards around Y towards the camera (so the world can be
// orbited), stretched vertically by the global card_stretch so pixels read square from
// the tilted camera. billboard = 0 keeps the node's own orientation (held weapons, slashes).
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, specular_disabled;
#include "res://shaders/reveal.gdshaderinc"

global uniform float card_stretch;
uniform sampler2D atlas : source_color, filter_nearest;
instance uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
instance uniform float flip = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float flash = 0.0;
instance uniform vec4 flash_color : source_color = vec4(1.0);
instance uniform float glow = 0.0;
instance uniform float roll = 0.0;
instance uniform float billboard = 0.0;

void vertex() {
	if (billboard > 0.5) {
		float c = cos(roll), s = sin(roll);
		VERTEX.xy = vec2(c * VERTEX.x - s * VERTEX.y, s * VERTEX.x + c * VERTEX.y);
		VERTEX.y *= card_stretch;
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	reveal_clip(SCREEN_UV, FRAGCOORD.xy, -VERTEX.z, PROJECTION_MATRIX);
	vec2 uv = UV;
	if (flip > 0.5) { uv.x = 1.0 - uv.x; }
	vec4 c = texture(atlas, region.xy + uv * region.zw);
	ALPHA = c.a * tint.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec3 col = mix(c.rgb * tint.rgb, flash_color.rgb, flash);
	ALBEDO = col;
	EMISSION = col * glow + flash_color.rgb * flash * 0.6;
	ROUGHNESS = 1.0;
	if (billboard > 0.5) {
		vec3 back = normalize(vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z));
		NORMAL = normalize((VIEW_MATRIX * vec4(back * 0.6 + vec3(0.0, 0.8, 0.0), 0.0)).xyz);
	}
}
