// Soft blue rim around the globe on the map screen.
shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never;
uniform vec3 col : source_color = vec3(0.35, 0.6, 1.0);
void fragment() {
	float f = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	ALBEDO = col * f * 1.1;
}
