shader_type spatial;
// Вода в трюме, обрезанная по обводам корпуса. Сетка лежит в осях корпуса, а высота каждой её точки - что выше: лужи на настиле,
// они едут вместе с ним, или настоящая ровная гладь. Поэтому вода сперва стоит лужами, при крене прибывает у низкого борта
// и без скачка становится сплошной. Одна сетка на отсек, в точке - до трёх выборок шума.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#include "toon.gdshaderinc"
#include "dry.gdshaderinc"

global uniform vec4 sea;
uniform vec2 part = vec2(-10000.0, 10000.0); // отсек: границы вдоль киля
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec3 lay = vec3(0.0); // ровная гладь в осях корпуса: высота у начала осей и уклон вдоль x и z
uniform vec3 pool = vec3(-1000000.0, 0.0, 1.0); // верх настила, насколько над ним лужи, какая доля настила мокрая
uniform vec2 run = vec2(0.0); // куда лужи стекли
uniform int spots = 0; // сколько течей на виду
uniform vec4 leak[3]; // xy - где бьёт, z - сила

varying vec3 w;
varying vec3 berth; // место в осях корпуса
varying float deep; // сколько воды над досками
varying mediump vec3 lit; // краска общего света: ночь и шторм уже учтены в самих красках

void vertex() {
	float flat_ = pool.x + pool.y;
	VERTEX.y = max(flat_, lay.x + lay.y * VERTEX.x + lay.z * VERTEX.z);
	berth = VERTEX;
	deep = min(VERTEX.y - pool.x, 10.0);
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lit = mix((amb_light.rgb + sun_light.rgb) / vec3(1.03, 1.0, 0.96), vec3(1.0), sea.z);
}

void fragment() {
	if (berth.x < part.x || berth.x > part.y || !hold(0, berth)) discard;
	mediump float foam = 0.0;
	float near = 0.0; // у самой течи вода стоит всегда
	for (int i = 0; i < spots; i++) {
		vec2 e = berth.xz - leak[i].xy;
		float q = length(e);
		float k = leak[i].z;
		near = max(near, k * (1.0 - st(0.25, 0.9 + 0.5 * k, q)));
		// Кипит белым и гонит от себя кольца.
		float rag = texture(noise_map, e * 0.9 + vec2(0.0, sea.y * 0.35)).g - 0.5;
		float big = 0.10 + 0.20 * k;
		mediump float show = min(k * 3.0, 1.0);
		foam = max(foam, show * (1.0 - st(big * 0.75, big, q + rag * 0.20)));
		foam = max(foam, show * 0.55 * st(0.55, 0.95, sin(q * 24.0 - sea.y * 9.0 + rag * 5.0)) * (1.0 - st(big, big * 2.6, q)));
	}
	mediump float rim = 1.0; // 0 у самой кромки лужи
	mediump float wet = 1.0;
	if (pool.z < 0.999 && deep < 0.2) {
		float n = texture(noise_map, berth.xz * vec2(0.16, 0.34) + vec2(0.0, sea.y * 0.003)).g;
		float low = clamp((run.x * berth.x + run.y * berth.z) * 3.0, -0.35, 0.35) * min(pool.z * 2.5, 1.0);
		float d = mix(0.02, 1.08, pool.z) - n + low + near * 0.9 + (deep - pool.y) * 9.0;
		d += 0.012 * sin(sea.y * 1.7 + berth.x * 5.0 + berth.z * 3.0); // края дышат
		// Вокруг лужи доски намокли и потемнели.
		if (d < -0.13) discard;
		rim = st(0.0, 0.16, d);
		wet = st(0.0, 0.025, d);
		if (wet < 0.01) {
			ALBEDO = vec3(0.010, 0.006, 0.004);
			ALPHA = 0.34 * st(-0.13, -0.03, d);
		}
	}
	if (wet >= 0.01) {
		vec2 q = w.xz * 0.30;
		float a = texture(noise_map, q + vec2(sea.y * 0.05, sea.y * 0.03)).g - texture(noise_map, q * 0.8 - vec2(sea.y * 0.04, 0.0)).g;
		mediump float body = rim * st(0.0, 0.22, deep + 0.06); // тонкий слой прозрачен, под ним видны мокрые доски
		mediump vec3 c = mix(vec3(0.150, 0.560, 0.640), vec3(0.06, 0.18, 0.36), sea.z);
		c = mix(c * vec3(0.90, 0.80, 0.82), c, body);
		c += vec3(0.16, 0.24, 0.20) * (1.0 - sea.z * 0.7) * st(1.0, 0.0, abs(a) * 9.0) * mix(0.45, 1.0, body);
		c += vec3(0.30, 0.34, 0.32) * (1.0 - sea.z * 0.8) * (1.0 - st(0.0, 0.5, rim)) * wet * 0.6; // светлая кромка
		c = mix(c, vec3(0.93, 0.98, 0.98) * (1.0 - sea.z * 0.6), foam);
		ALBEDO = mix(lin(c) * lit, fog_tint.rgb, fog_at(length(w - CAMERA_POSITION_WORLD)));
		ALPHA = max(mix(0.38, mix(0.68, 0.88, body), rim), foam * 0.95);
	}
}
