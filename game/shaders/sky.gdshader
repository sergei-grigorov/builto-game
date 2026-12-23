shader_type sky;
// Облака считаются в половинном размере: глазу всё равно, а телефону легче.
render_mode use_half_res_pass;
uniform float drift = 0.0;
uniform vec3 zen : source_color; uniform vec3 mid : source_color; uniform vec3 hor : source_color; uniform vec3 cl_lit : source_color; uniform vec3 cl_dark : source_color; uniform vec3 sun_col : source_color; uniform vec3 sun_dir; uniform float stars = 0.0; uniform float cover = 0.50; uniform float moon = 0.0;
float h(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*f*(f*(f*6.0-15.0)+10.0); return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
// Шум, замкнутый по кругу горизонта: иначе в небе виден шов.
float nw(vec2 p, float w){ vec2 i = floor(p), f = fract(p); f = f*f*f*(f*(f*6.0-15.0)+10.0); float x0 = mod(i.x, w), x1 = mod(i.x + 1.0, w); return mix(mix(h(vec2(x0, i.y)), h(vec2(x1, i.y)), f.x), mix(h(vec2(x0, i.y + 1.0)), h(vec2(x1, i.y + 1.0)), f.x), f.y); }
float fb(vec2 p){ float a = 0.5, s = 0.0, w = 13.0; for (int i = 0; i < 5; i++){ s += a * nw(p, w); p *= 2.0; p.y += 3.1; w *= 2.0; a *= 0.5; } return s; }
void sky(){
	float y = max(EYEDIR.y, 0.0);
	if (AT_HALF_RES_PASS) {
		vec2 p = vec2(atan(EYEDIR.x, -EYEDIR.z) * 2.0690142 + drift, y * 6.2 - 0.6); float base = fb(p * vec2(1.0, 1.35) + 11.0); float dn = smoothstep(cover, cover + 0.10, base + 0.10 * smoothstep(0.75, 0.2, y) - 0.13 * smoothstep(0.10, 0.0, y));
		float up = fb(p * vec2(1.0, 1.35) + 11.0 + vec2(-0.10 * sign(sun_dir.x), 0.17)); float lit = smoothstep(-0.05, 0.11, base - up); vec3 cc = mix(cl_dark, cl_lit, lit); cc = mix(cc, hor, smoothstep(0.24, 0.03, y) * 0.6);
		COLOR = cc;
		ALPHA = dn;
	} else {
	vec3 c = mix(hor, mid, smoothstep(0.0, 0.22, y)); c = mix(c, zen, smoothstep(0.16, 0.75, y));
	float s = max(0.0, dot(EYEDIR, sun_dir)); c += sun_col * (pow(s, 6.0) * 0.16 + pow(s, 60.0) * 0.30);
	if (moon > 0.5) c += vec3(0.95, 0.96, 0.88) * smoothstep(0.9990, 0.9993, s) * (0.85 + 0.15 * n(EYEDIR.xy * 60.0)); else c += sun_col * smoothstep(0.9988, 0.9994, s) * 1.6;
	if (stars > 0.0){ vec2 g = vec2(atan(EYEDIR.x, -EYEDIR.z), asin(EYEDIR.y)) * 60.0; vec2 i = floor(g); vec2 f = fract(g) - 0.5 - (vec2(h(i), h(i + 7.0)) - 0.5) * 0.7; float r = h(i + 3.0); c += vec3(1.0, 0.97, 0.9) * step(0.80, r) * smoothstep(0.05 + 0.06 * (r - 0.8) * 5.0, 0.0, length(f)) * stars; }
	COLOR = mix(c, HALF_RES_COLOR.rgb, HALF_RES_COLOR.a * 0.93);
	}
}
