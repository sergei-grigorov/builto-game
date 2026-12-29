shader_type spatial;
// Сплошная трава рядом с игроком: её на экране больше всего, поэтому здесь только то, что нужно траве.
// Края дёрна рисует edge.gdshader, камень - rock.gdshader, песок и дороги - bare.gdshader. Валики дёрна над ямой - тоже здесь.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"

varying vec3 place;
varying mediump vec3 dye; // оттенок травы вместе с большими пятнами
varying mediump vec3 up_n;
varying vec4 shade; // xy - место на картинке теней, z - туман, w - уровень картинки
varying mediump vec3 glow; // свет огней
varying mediump vec3 bright; // готовый цвет ровной травы на солнце, вместе с туманом: дальше семи метров точка кладёт на него рисунок и тень
varying mediump vec3 dusk; // он же в тени
varying mediump vec3 icy_bright; // то же под снегом
varying mediump vec3 icy_dusk;
varying mediump vec3 open; // x - насколько точка открыта, y - блик на валике дёрна у ямы, z - складка у стены дома
varying mediump vec3 spare; // готовый простой цвет, см. firmly: без него испорченная точка чернела, а с ней весь луг
varying mediump vec4 snow; // x - сколько снега, y - крутизна, z - большие пятна, w - к солнцу или от него

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	float big = textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5;
	vec3 tint = CUSTOM0.r + CUSTOM0.g > 0.05 ? CUSTOM0.rgb : vec3(0.5); // оттенок до видеочипа не дошёл - трава обычная, а не чёрная
	dye = tint * vec3(1.84, 2.16, 1.90) * (1.0 + big * vec3(0.62, 0.45, 0.10) + (textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).g - 0.5) * vec3(0.36, 0.26, 0.05));
	up_n = NORMAL;
	open = COLOR.a > 0.9 ? vec3(COLOR.r, dot(gleam_at(NORMAL, look / dist, COLOR.r, 0.35), vec3(0.33)) * COLOR.b, 0.0) : vec3(1.0, 0.0, 0.0);
	if (fine > 0.5) {
		open.z = CUSTOM1.x;
		VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
	}
	snow = vec4(max(season_b.x, -UV2.y), min(NORMAL.y * 2.0 - 1.45, 0.0) * 3.0 * (1.0 - clamp(-UV2.y * 12.0, 0.0, 1.0)), big, dot(NORMAL, sun_dir.xyz) * 3.0 + 0.1);
	shade = vec4(dot(place, shade_x.xyz) + shade_x.w, dot(place, shade_y.xyz) + shade_y.w, fog_at(dist), level_at(look, dist, NORMAL, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y));
	glow = amb_light.w > 0.5 ? fires_on(place, NORMAL, 1.0) : vec3(0.0);
	dye = faded(dye);
	vec3 calm = fill_at(NORMAL, open.x) + glow * (0.35 + 0.75 * open.x);
	vec3 warm = beam_at(NORMAL) * mix(0.5, 1.0, open.x);
	vec3 shiny = sun_light.rgb * KEY * open.y;
	vec3 fold = mix(vec3(1.0), NOOK, max(open.z, 0.0));
	bright = shine_wet(MEADOW * dye * fold, calm + warm, shiny, shade.z);
	dusk = shine_wet(MEADOW * dye * fold, calm + warm * 0.14, shiny * 0.14, shade.z);
	vec3 white = SNOW * mix(vec3(0.80, 0.87, 1.02), vec3(1.0), clamp(snow.w, 0.0, 1.0)) * (1.0 + big * vec3(0.10, 0.07, 0.02)) * fold;
	icy_bright = shine_wet(white, calm + warm, shiny, shade.z);
	icy_dusk = shine_wet(white, calm + warm * 0.14, shiny * 0.14, shade.z);
	spare = firmly(plainly(mix(tint * vec3(0.98, 1.38, 0.60), SNOW, clamp(snow.x, 0.0, 1.0)), NORMAL, shade.z), MEADOW * MEADOW);
}

void fragment() {
	mediump vec3 c = textureLod(ground, vec3(place.xz * TILE, 0.0), max(shade.w, SOFT)).rgb;
	if (shade.w > SMOOTH) {
		// Вмятин отсюда уже не видно: свет, туман и оттенок готовы в вершинах.
		mediump float open_ = open_far(shade.xy, place.y);
		c = over(mix(dusk, bright, open_), c, MEADOW);
		if (snow.x > 0.01) {
			mediump float rag = textureLod(noise_map, place.xz * 0.11 + place.y * 0.07, max(shade.w - 4.0, 0.0)).g - 0.5;
			c = mix(c, mix(icy_dusk, icy_bright, open_), snow_lies(snow.x, rag * 0.7 + snow.z * 0.6 + snow.y, 0.05));
		}
		ALBEDO = firmly(c, spare);
	} else {
	c *= dye;
	if (snow.x > 0.01) {
		mediump float rag = textureLod(noise_map, place.xz * 0.11 + place.y * 0.07, max(shade.w - 4.0, 0.0)).g - 0.5;
		mediump float lies = snow_lies(snow.x, rag * 0.7 + snow.z * 0.6 + snow.y, 0.05);
		if (lies > 0.0) c = mix(c, snow_look(ground, place.xz * TILE, shade.w, snow.z, snow.w), lies);
	}
	c = tucked(c, open.z);
	mediump float sun = sun_on(shade.xy, place.y);
		mediump vec4 clay = dented(dents, place.xz, up_n, shade.w - 8.45, mix(0.55, 0.75, min(snow.x, 1.0)));
		mediump float ao = clay.w * open.x;
		mediump vec3 light = fill_at(clay.xyz, ao) + beam_at(clay.xyz) * (mix(0.5, 1.0, open.x) * sun) + glow * (0.35 + 0.75 * ao);
	mediump vec3 key = sun_light.rgb;
	ALBEDO = firmly(shine_wet(c, light, key * KEY * (open.y * sun), shade.z), spare);
	}
}
