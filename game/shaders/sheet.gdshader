shader_type canvas_item;
// Готовая картинка мира на весь экран, см. Lens. Она сплошная и лежит ниже всего: смешивать её с тем, что под ней, незачем.
render_mode unshaded, blend_disabled;

void fragment() {
	COLOR = vec4(textureLod(TEXTURE, UV, 0.0).rgb, 1.0);
}
