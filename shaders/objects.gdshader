// World objects through a MultiMesh, Y-billboarded towards the camera.
// INSTANCE_CUSTOM = atlas region. COLOR.r = tint, COLOR.g = flip, COLOR.a = wind sway.
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, specular_disabled;
#include "res://shaders/reveal.gdshaderinc"

global uniform float card_stretch;
uniform sampler2D atlas : source_color, filter_nearest;
varying vec4 reg;
varying float tintv;
varying float flipv;

void vertex() {
	reg = INSTANCE_CUSTOM;
	tintv = COLOR.r;
	flipv = COLOR.g;
	float h = clamp(VERTEX.y, 0.0, 1.0);
	vec3 wp = MODEL_MATRIX[3].xyz;
	float s = sin(TIME * 1.7 + wp.x * 0.6 + wp.z * 0.4) + 0.4 * sin(TIME * 3.1 + wp.x);
	VERTEX.x += s * COLOR.a * h * h * 0.05;
	VERTEX.y *= card_stretch;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	reveal_clip(SCREEN_UV, FRAGCOORD.xy, -VERTEX.z, PROJECTION_MATRIX);
	vec2 uv = UV;
	if (flipv > 0.5) { uv.x = 1.0 - uv.x; }
	vec4 c = texture(atlas, reg.xy + uv * reg.zw);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = c.rgb * tintv;
	ROUGHNESS = 1.0;
	vec3 back = normalize(vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z));
	NORMAL = normalize((VIEW_MATRIX * vec4(back * 0.6 + vec3(0.0, 0.8, 0.0), 0.0)).xyz);
}
