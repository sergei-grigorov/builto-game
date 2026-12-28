shader_type spatial;
// Край дёрна у дорог, песка и тропинок: круглая подушка травы выше голой земли, рядом с ней мягкая тень.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"
#include "lawn.gdshaderinc"

varying vec3 place;
varying mediump vec3 face;
varying mediump vec3 grassy; // оттенок травы вместе с большими пятнами
varying mediump vec3 earthy; // то же для голой земли
varying vec4 shade; // xy - место на картинке теней, z - туман, w - уровень картинки
varying mediump vec3 calm; // свет неба на ровной земле, без вмятин
varying mediump vec3 warm; // солнце на ней же
varying mediump vec3 glow; // свет огней
varying mediump float spot; // пятна на земле
varying vec4 kind; // x - сколько здесь песка, y - складка у стены, z - верить ли карте дёрна, w - сколько здесь травы

varying mediump vec3 spare; // готовый простой цвет, см. firmly

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	float spots = textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).g - 0.5;
	spot = spots;
	kind = vec4(sandy(UV, UV2), fine > 0.5 ? CUSTOM1.x : 0.0, clamp((44.0 - length(look.xz)) * 0.12, 0.0, 1.0), UV.x);
	earthy = COLOR.rgb * 2.0;
	grassy = CUSTOM0.rgb * vec3(1.84, 2.16, 1.90) * (1.0 + (textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5) * vec3(0.62, 0.45, 0.10) + spots * vec3(0.36, 0.26, 0.05));
	shade = vec4(dot(place, shade_x.xyz) + shade_x.w, dot(place, shade_y.xyz) + shade_y.w, fog_at(dist), level_at(look, dist, NORMAL, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y));
	calm = fill_at(NORMAL, 1.0);
	warm = beam_at(NORMAL);
	glow = amb_light.w > 0.5 ? fires_on(place, NORMAL, 1.0) : vec3(0.0);
	VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
	spare = plainly(mix(vec3(0.88, 0.60, 0.39) * COLOR.rgb * 2.0, CUSTOM0.rgb * vec3(0.98, 1.38, 0.60), step(0.5, UV.x)), NORMAL, shade.z);
}

void fragment() {
	vec3 bend = vec3(0.0); // куда клонится круглый бок дёрна, z - насколько
	vec2 top_at = place.xz;
	float low = 1.0; // высота на боку: у земли 0
	mediump float dark = 1.0;
	float grass = clamp((kind.w - 0.5) * 20.0 + 0.5, 0.0, 1.0);
	if (kind.z > 0.0) {
		vec2 here = textureLod(lawn_map, place.xz / 128.0, 0.0).rg;
		float sure = kind.z * clamp(here.y * 4.0 - 1.0, 0.0, 1.0);
		if (here.x < 0.004 || here.x > 0.996) {
			// До края больше полуметра: ни круглого бока, ни тени от дёрна здесь нет.
			if (sure > 0.5) grass = step(0.5, here.x);
		} else if (sure > 0.02) {
			vec3 q = turf_edge(place, CAMERA_POSITION_WORLD, here, sure, top_at, low, bend);
			grass = sure > 0.5 ? q.x : grass;
			dark = q.y;
		}
	}
	bool lawn = grass > 0.5;
	mediump float lies = lawn ? 0.0 : gritty(kind.x, place.xz, shade.w - 1.0, kind.z);
	mediump vec3 c = textureLod(ground, vec3(top_at * TILE, lawn ? 0.0 : lies > 0.5 ? 5.0 : 1.0), max(shade.w, SOFT)).rgb;
	if (lawn) {
		c *= grassy;
		mediump float autumn = season_a.w;
		if (autumn > 0.01) c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), autumn * 0.70);
	} else {
		c *= earthy * mix(LOAM * (1.0 + spot * 0.4), vec3(1.0), lies) * mix(vec3(0.42, 0.22, 0.24), vec3(1.0), dark);
		if (place.y < -0.15) c += veins(place, TIME);
	}
	c = tucked(c, kind.y);
	mediump float white = season_b.x;
	if (white > 0.01) c = mix(c, vec3(0.93, 0.96, 1.0), snow_lies(white, (textureLod(noise_map, place.xz * 0.055, 3.0).g - 0.5) * 0.7, 0.06));
	mediump float sun = shade.w > SMOOTH ? sun_far(shade.xy, place.y) : sun_on(shade.xy, place.y);
	mediump vec3 light;
	mediump vec3 wet = vec3(0.0);
	if (bend.z > 0.0) {
		mediump vec3 side = normalize(face * (1.12 - bend.z) + vec3(bend.x, 0.0, bend.y) * bend.z);
		mediump float ao = mix(0.72, 1.0, st(0.0, 0.8, low));
		light = fill_at(side, ao) + beam_at(side) * (mix(0.72, 1.0, ao) * sun) + glow * (0.35 + 0.75 * ao);
		// Блик по круглому боку, как у лепного валика.
		mediump vec3 way = sun_dir.xyz;
		mediump vec3 key = sun_light.rgb;
		mediump vec3 look = normalize(CAMERA_POSITION_WORLD - place);
		mediump float h = max(dot(side, normalize(look + way)), 0.0);
		h *= h * h;
		h *= h;
		wet = key * KEY * (h * h * 0.126 * bend.z);
	} else if (shade.w > SMOOTH) {
		light = calm + warm * sun + glow * 1.1;
	} else {
		mediump vec4 clay = dented(dents, lawn ? place.xz : place.xz * 1.15 + 3.7, face, shade.w - 8.45, lawn ? 0.55 : mix(0.85, 0.60, lies));
		light = fill_at(clay.xyz, clay.w) + beam_at(clay.xyz) * (mix(0.72, 1.0, clay.w) * sun) + glow * (0.35 + 0.75 * clay.w);
	}
	ALBEDO = firmly(shine_wet(c, light, wet, shade.z), spare);
}
