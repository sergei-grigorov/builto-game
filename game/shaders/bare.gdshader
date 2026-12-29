shader_type spatial;
// Голая земля и песок вдали от травы: дороги, пустыня, пляж, дно. На экране их бывает во весь кадр, поэтому здесь только нужное.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"
#include "clods.gdshaderinc"

varying vec3 place;
varying vec4 shade; // место на карте теней, см. shade_of; w - уровень рисунка
varying mediump vec4 bright; // готовый цвет земли на солнце, вместе с туманом; w - сколько здесь песка
varying mediump vec4 dusk; // он же в тени, w - верить ли карте песка
varying mediump vec3 sandy_; // во сколько раз песок светлее этой земли: у стыка их делит точка
varying mediump vec4 lean; // вмятины, см. kneaded
varying mediump vec4 icy; // готовый цвет снега на солнце, w - сколько воды над дном: по нему бегут прожилки
varying mediump vec3 frore; // он же в тени

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	float fog = fog_at(dist);
	// Сквозь толщу воды дно едва видно: бликов и вмятин на нём уже не разглядеть.
	float murk = CAMERA_POSITION_WORLD.y > 0.0 ? st(-6.0, -9.0, place.y) : 0.0;
	float level = max(level_at(look, dist, NORMAL, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y), murk * (SMOOTH + 0.1));
	shade = vec4(shade_of(place), level);
	float sand = sandy(UV, UV2);
	vec3 dye = COLOR.rgb * 2.0;
	vec3 fold = fine > 0.5 ? mix(vec3(1.0), NOOK, max(CUSTOM1.x, 0.0)) : vec3(1.0);
	VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
	vec3 low = fill_at(NORMAL, 1.0);
	if (amb_light.w > 0.5) low += fires_on(place, NORMAL, 1.0) * 1.1;
	vec3 beam = beam_at(NORMAL);
	vec3 earth = SOIL * LOAM * (1.0 + (textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).g - 0.5) * 0.4);
	Clay k = clay_of(earth * dye * fold, NORMAL, low, beam, vec3(0.0), fog);
	Clay q = clay_of(DUNE * dye * fold, NORMAL, low, beam, vec3(0.0), fog);
	bright = vec4(k.bright, sand);
	dusk = vec4(k.dusk, clamp((44.0 - length(look.xz)) * 0.12, 0.0, 1.0));
	sandy_ = q.bright / max(k.bright, vec3(0.001));
	lean = vec4(k.lean, dent_of(level, mix(0.85, 0.60, clamp(sand, 0.0, 1.0))));
	icy = vec4(0.0, 0.0, 0.0, place.y < -0.05 ? 1.0 - murk : 0.0);
	frore = vec3(0.0);
	if (season_b.x > 0.01) {
		k = clay_of(vec3(0.93, 0.96, 1.0) * fold, NORMAL, low, beam, vec3(0.0), fog);
		icy.rgb = k.bright;
		frore = k.dusk;
	}
}

void fragment() {
	mediump float s = open_on(shade.xyz, shade.w);
	mediump vec3 c = kneaded(dusk.rgb, bright.rgb, s, place.xz * 1.15 + 3.7, lean);
	bool sand = gritty(bright.w, place.xz, shade.w - 1.0, dusk.w) > 0.5;
	if (sand) c *= sandy_;
	c = over(c, textureLod(ground, vec3(place.xz * TILE, sand ? 5.0 : 1.0), max(shade.w, SOFT)).rgb, sand ? DUNE : SOIL);
	if (icy.w > 0.0 && place.y < -0.15) c += c * veins(place, TIME) * (1.8 * icy.w);
	if (season_b.x > 0.01) c = mix(c, kneaded(frore, icy.rgb, s, place.xz * 1.15 + 3.7, lean), snow_lies(season_b.x, (textureLod(noise_map, place.xz * 0.055, 3.0).g - 0.5) * 0.7, 0.06));
	ALBEDO = c;
}
