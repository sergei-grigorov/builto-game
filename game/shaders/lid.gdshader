shader_type spatial;
// Невидимая крышка по кромке борта: рисуется раньше воды и оставляет одну глубину, поэтому море под ней не видно.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_always;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
