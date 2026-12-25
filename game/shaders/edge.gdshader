shader_type spatial;
// Край дёрна у дорог, песка и тропинок: круглая подушка травы выше голой земли, рядом с ней мягкая тень.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"
#include "lawn.gdshaderinc"

varying vec3 place;
varying vec3 face;
varying vec3 grassy; // оттенок травы вместе с большими пятнами
varying vec3 earthy; // то же для голой земли
varying vec4 shade; // xy - место на картинке теней, z - туман, w - уровень картинки
varying vec3 glow; // свет огней
varying float spot; // пятна на земле
varying vec4 kind; // x - сколько здесь песка, y - складка у стены, z - верить ли карте дёрна, w - сколько здесь травы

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
	glow = amb_light.w > 0.5 ? fires_on(place, NORMAL, 1.0) : vec3(0.0);
	VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
}

void fragment() {
	vec3 bend = vec3(0.0); // куда клонится круглый бок дёрна, z - насколько
	vec2 top_at = place.xz;
	float low = 1.0; // высота на боку: у земли 0
	float dark = 1.0;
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
	float lies = lawn ? 0.0 : gritty(kind.x, place.xz, shade.w - 1.0, kind.z);
	vec3 c = textureLod(ground, vec3(top_at * TILE, lawn ? 0.0 : lies > 0.5 ? 5.0 : 1.0), max(shade.w, 5.2)).rgb;
	if (lawn) {
		c *= grassy;
		if (season_a.w > 0.01) c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), season_a.w * 0.70);
	} else {
		c *= earthy * mix(LOAM * (1.0 + spot * 0.4), vec3(1.0), lies) * mix(vec3(0.42, 0.22, 0.24), vec3(1.0), dark);
		if (place.y < -0.15) c += veins(place, TIME);
	}
	if (kind.y > 0.0) c *= mix(vec3(1.0), vec3(0.42, 0.30, 0.34), kind.y);
	if (season_b.x > 0.01) c = mix(c, vec3(0.93, 0.96, 1.0), snow_lies(season_b.x, (textureLod(noise_map, place.xz * 0.055, 3.0).g - 0.5) * 0.7, 0.06));
	vec4 clay = dented(lumps, lawn ? place.xz : place.xz * 1.15 + 3.7, normalize(face), shade.w - 8.45, lawn ? 0.55 : mix(0.85, 0.60, lies));
	if (bend.z > 0.0) clay = vec4(normalize(face * (1.12 - bend.z) + vec3(bend.x, 0.0, bend.y) * bend.z), mix(0.72, 1.0, st(0.0, 0.8, low)));
	vec3 light = fill_at(clay.xyz, clay.w) + beam_at(clay.xyz) * (mix(0.72, 1.0, clay.w) * sun_on(shade.xy, place.y)) + glow * (0.35 + 0.75 * clay.w);
	vec3 wet = vec3(0.0);
	if (bend.z > 0.0) {
		// Блик по круглому боку, как у лепного валика.
		float h = max(dot(clay.xyz, normalize(normalize(CAMERA_POSITION_WORLD - place) + sun_dir.xyz)), 0.0);
		h *= h * h;
		h *= h;
		wet = sun_light.rgb * KEY * (h * h * 0.126 * bend.z);
	}
	ALBEDO = shine_wet(c, light, wet, shade.z);
}
