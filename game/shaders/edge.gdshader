shader_type spatial;
// Край дёрна у дорог, песка и тропинок: круглая подушка травы выше голой земли, рядом с ней мягкая тень.
// Полей от вершины к точке не больше двенадцати: видеочип телефона берёт 28, а пятнадцать занимает сам движок. С лишними он молча
// отказывается от краски, и край луга стоит чёрным. За этим следит tools/ci/fields.py.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"
#include "lawn.gdshaderinc"

varying vec3 place;
varying vec4 shade; // место на карте теней, см. shade_of; w - уровень рисунка
varying mediump vec4 bright; // готовый цвет травы на солнце, вместе с туманом; w - сколько здесь травы
varying mediump vec4 dusk; // он же в тени, w - верить ли карте дёрна
varying mediump vec4 dry_bright; // то же у голой земли; w - сколько здесь песка
varying mediump vec3 dry_dusk;
varying mediump vec3 sandy_; // во сколько раз песок светлее этой земли
varying mediump vec4 lean; // вмятины, см. kneaded
varying mediump vec3 icy; // готовый цвет снега на солнце
varying mediump vec3 frore; // он же в тени

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	float fog = fog_at(dist);
	float level = level_at(look, dist, NORMAL, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y);
	shade = vec4(shade_of(place), level);
	float spots = textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).g - 0.5;
	vec3 fold = fine > 0.5 ? mix(vec3(1.0), NOOK, max(CUSTOM1.x, 0.0)) : vec3(1.0);
	vec3 grassy = faded(tinted(CUSTOM0.rgb) * vec3(1.84, 2.16, 1.90) * (1.0 + (textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5) * vec3(0.62, 0.45, 0.10) + spots * vec3(0.36, 0.26, 0.05)));
	vec3 earthy = COLOR.rgb * 2.0 * fold;
	VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
	vec3 low = fill_at(NORMAL, 1.0);
	if (amb_light.w > 0.5) low += fires_on(place, NORMAL, 1.0) * 1.1;
	vec3 beam = beam_at(NORMAL);
	Clay k = clay_of(MEADOW * grassy * fold, NORMAL, low, beam, vec3(0.0), fog);
	bright = vec4(k.bright, UV.x);
	dusk = vec4(k.dusk, clamp((44.0 - length(look.xz)) * 0.12, 0.0, 1.0));
	lean = vec4(k.lean, dent_of(level, 1.0));
	k = clay_of(SOIL * LOAM * (1.0 + spots * 0.4) * earthy, NORMAL, low, beam, vec3(0.0), fog);
	dry_bright = vec4(k.bright, sandy(UV, UV2));
	dry_dusk = k.dusk;
	sandy_ = clay_of(DUNE * earthy, NORMAL, low, beam, vec3(0.0), fog).bright / max(k.bright, vec3(0.001));
	icy = vec3(0.0);
	frore = vec3(0.0);
	if (season_b.x > 0.01) {
		k = clay_of(vec3(0.93, 0.96, 1.0) * fold, NORMAL, low, beam, vec3(0.0), fog);
		icy = k.bright;
		frore = k.dusk;
	}
}

/// Круглый бок, как у лепного валика. В вершинах свет готов для ровного места, а бок клонится почти отвесно: солнца на нём больше или
/// меньше, неба меньше всегда, у самой земли темнее. Отдаёт то же, что pressed; spark - блик.
vec2 banked(vec3 bend, float low, float s, vec3 look, inout mediump vec3 spark) {
	mediump vec3 n = normalize(vec3(bend.x * bend.z, 1.12 - bend.z, bend.y * bend.z));
	mediump float ao = mix(0.72, 1.0, st(0.0, 0.8, low));
	mediump float flat_ = clamp(sun_dir.y * 0.76923 + 0.23077, 0.05, 1.0);
	flat_ *= flat_ * (3.0 - 2.0 * flat_);
	mediump float d = clamp(dot(n, sun_dir.xyz) * 0.76923 + 0.23077, 0.0, 1.0);
	d *= d * (3.0 - 2.0 * d);
	mediump float sun = (0.14 + 0.86 * s) * mix(0.72, 1.0, ao) * d / flat_;
	mediump float up = n.y * 0.5 + 0.5;
	mediump float sky = low_a.g + low_d.g;
	mediump float less = (low_a.g + low_d.g * (up * up * (3.0 - 2.0 * up))) * (0.051 + 0.949 * (ao * ao * (3.0 - 2.0 * ao))) * (0.42 + 0.58 * ao);
	mediump float beam = day_key.g * flat_ * sun;
	mediump float deep = pow((less + beam + 0.0001) / (sky + beam + 0.0001), 0.8); // кривая света гасит разницу: степень снята с неё
	mediump float h = max(dot(n, sun_dir.xyz) + dot(n, look), 0.0);
	h *= h / (2.0 * dot(look, sun_dir.xyz) + 2.0002);
	h *= h * h;
	spark = day_key.rgb * (h * h * 0.10 * bend.z * s);
	return vec2((sun - 0.14) * 1.16279, deep);
}

void fragment() {
	vec3 bend = vec3(0.0); // куда клонится круглый бок дёрна, z - насколько
	vec2 top_at = place.xz;
	float low = 1.0; // высота на боку: у земли 0
	mediump float dark = 1.0;
	bool lawn = bright.w > 0.5;
	if (dusk.w > 0.0) {
		vec2 here = textureLod(lawn_map, place.xz / 128.0, 0.0).rg;
		float sure = dusk.w * clamp(here.y * 4.0 - 1.0, 0.0, 1.0);
		if (here.x < 0.004 || here.x > 0.996) {
			// До края больше полуметра: ни круглого бока, ни тени от дёрна здесь нет.
			if (sure > 0.5) lawn = here.x > 0.5;
		} else if (sure > 0.02) {
			vec3 q = turf_edge(place, CAMERA_POSITION_WORLD, here, sure, top_at, low, bend);
			lawn = sure > 0.5 ? q.x > 0.5 : lawn;
			dark = q.y;
		}
	}
	mediump float s = open_on(shade.xyz, shade.w);
	bool sand = !lawn && gritty(dry_bright.w, place.xz, shade.w - 1.0, dusk.w) > 0.5;
	mediump vec3 sun_ = lawn ? bright.rgb : sand ? dry_bright.rgb * sandy_ : dry_bright.rgb;
	mediump vec3 dim = lawn ? dusk.rgb : sand ? dry_dusk * sandy_ : dry_dusk;
	vec2 at = lawn ? place.xz : place.xz * 1.15 + 3.7;
	mediump vec4 way = vec4(lean.xyz, lean.w * (lawn ? 0.55 : sand ? 0.60 : 0.85));
	mediump vec3 spark = vec3(0.0);
	mediump vec2 lit;
	if (bend.z > 0.0) lit = banked(bend, low, s, normalize(CAMERA_POSITION_WORLD - place), spark);
	else lit = pressed(s, at, way);
	mediump vec3 c = mix(dim, sun_, lit.x) * lit.y;
	c = over(c, textureLod(ground, vec3(top_at * TILE, lawn ? 0.0 : sand ? 5.0 : 1.0), max(shade.w, SOFT)).rgb, lawn ? MEADOW : sand ? DUNE : SOIL);
	if (!lawn) {
		c *= mix(vec3(0.42, 0.22, 0.24), vec3(1.0), dark);
		if (place.y < -0.15) c += c * veins(place, TIME) * 1.8;
	}
	if (season_b.x > 0.01) c = mix(c, mix(frore, icy, lit.x) * lit.y, snow_lies(season_b.x, (textureLod(noise_map, place.xz * 0.055, 3.0).g - 0.5) * 0.7, 0.06));
	ALBEDO = c + spark;
}
