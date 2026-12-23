shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 w;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 q = w.xz * 0.45 + vec2(TIME * 0.05, TIME * 0.03);
	float a = n(q + n(q * 1.7 + TIME * 0.06) * 1.3);
	vec3 c = mix(vec3(0.13, 0.03, 0.02), vec3(1.0, 0.22, 0.03), smoothstep(0.35, 0.6, a));
	ALBEDO = mix(c, vec3(1.6, 0.95, 0.30), smoothstep(0.62, 0.85, a)) * 1.6;
}
