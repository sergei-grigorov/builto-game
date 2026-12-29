shader_type spatial;
// Сплошная трава рядом с игроком: её на экране больше всего, поэтому здесь только то, что нужно траве.
// Края дёрна рисует edge.gdshader, камень - rock.gdshader, песок и дороги - bare.gdshader. Валики дёрна над ямой - тоже здесь.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"

varying vec3 place;
varying vec4 shade; // место на карте теней, см. shade_of; w - уровень рисунка
varying mediump vec3 bright; // готовый цвет травы на солнце, вместе с туманом
varying mediump vec3 dusk; // он же в тени
varying mediump vec4 lean; // вмятины, см. kneaded
varying mediump vec4 icy; // готовый цвет снега на солнце, w - сколько его
varying mediump vec4 frore; // он же в тени, w - крутизна и большие пятна: где снег ляжет позже

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	float fog = fog_at(dist);
	float level = level_at(look, dist, NORMAL, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y);
	shade = vec4(shade_of(place), level);
	float big = textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5;
	vec3 dye = tinted(CUSTOM0.rgb) * vec3(1.84, 2.16, 1.90) * (1.0 + big * vec3(0.62, 0.45, 0.10) + (textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).g - 0.5) * vec3(0.36, 0.26, 0.05));
	// Валик дёрна у ямы: насколько он открыт и как блестит. Мелкая сетка знает ещё складку у стены дома.
	float open = COLOR.a > 0.9 ? COLOR.r : 1.0;
	vec3 wet = COLOR.a > 0.9 ? sun_light.rgb * KEY * dot(gleam_at(NORMAL, look / dist, COLOR.r, 0.35), vec3(0.33)) * COLOR.b : vec3(0.0);
	vec3 fold = vec3(1.0);
	float snowy = max(season_b.x, -UV2.y);
	if (fine > 0.5) {
		fold = mix(vec3(1.0), NOOK, max(CUSTOM1.x, 0.0));
		VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
	}
	vec3 low = fill_at(NORMAL, open);
	if (amb_light.w > 0.5) low += fires_on(place, NORMAL, 1.0) * (0.35 + 0.75 * open);
	vec3 beam = beam_at(NORMAL) * mix(0.5, 1.0, open);
	Clay k = clay_of(MEADOW * faded(dye) * fold, NORMAL, low, beam, wet, fog);
	bright = k.bright;
	dusk = k.dusk;
	lean = vec4(k.lean, dent_of(level, mix(0.55, 0.75, min(snowy, 1.0))));
	icy = vec4(0.0);
	frore = vec4(0.0);
	if (snowy > 0.0) {
		vec3 white = SNOW * mix(vec3(0.80, 0.87, 1.02), vec3(1.0), clamp(dot(NORMAL, sun_dir.xyz) * 3.0 + 0.1, 0.0, 1.0)) * (1.0 + big * vec3(0.10, 0.07, 0.02)) * fold;
		k = clay_of(white, NORMAL, low, beam, wet, fog);
		icy = vec4(k.bright, snowy);
		frore = vec4(k.dusk, big * 0.6 + min(NORMAL.y * 2.0 - 1.45, 0.0) * 3.0 * (1.0 - clamp(-UV2.y * 12.0, 0.0, 1.0)));
	}
}

void fragment() {
	mediump float s = open_on(shade.xyz, shade.w);
	mediump vec3 c = over(kneaded(dusk, bright, s, place.xz, lean), textureLod(ground, vec3(place.xz * TILE, 0.0), max(shade.w, SOFT)).rgb, MEADOW);
	if (icy.w > 0.01) {
		mediump float rag = textureLod(noise_map, place.xz * 0.11 + place.y * 0.07, max(shade.w - 4.0, 0.0)).g - 0.5;
		c = mix(c, kneaded(frore.rgb, icy.rgb, s, place.xz, lean), snow_lies(icy.w, rag * 0.7 + frore.w, 0.05));
	}
	ALBEDO = c;
}
