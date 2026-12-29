shader_type spatial;
// Голая земля и песок вдали от травы: дороги, пустыня, пляж, дно. На экране их бывает во весь кадр, поэтому здесь только нужное.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"
#include "clods.gdshaderinc"

varying vec3 place;
varying mediump vec3 face;
varying mediump vec3 dye; // оттенок породы вместе с пятнами
varying vec4 shade; // xy - место на картинке теней, z - туман, w - уровень картинки
varying vec4 kind; // x - сколько здесь песка, y - складка у стены, z - пятна, w - верить ли карте песка
varying mediump vec3 bright; // готовый цвет ровной земли на солнце, вместе с туманом: дальше семи метров точка кладёт на него рисунок и тень
varying mediump vec3 dusk; // он же в тени
varying mediump vec3 icy_bright; // то же под снегом
varying mediump vec3 icy_dusk;
varying mediump float murk; // сквозь толщу воды дно едва видно: бликов и вмятин на нём уже не разглядеть
varying mediump vec3 glow; // свет огней: считается в вершинах, в точке он вдвое замедлял бы весь кадр и днём

varying mediump vec3 spare; // готовый простой цвет, см. firmly

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	float spots = textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).g - 0.5;
	kind = vec4(sandy(UV, UV2), fine > 0.5 ? CUSTOM1.x : 0.0, spots, clamp((44.0 - length(look.xz)) * 0.12, 0.0, 1.0));
	dye = COLOR.rgb * 2.0;
	shade = vec4(dot(place, shade_x.xyz) + shade_x.w, dot(place, shade_y.xyz) + shade_y.w, fog_at(dist), level_at(look, dist, NORMAL, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y));
	murk = CAMERA_POSITION_WORLD.y > 0.0 ? st(-6.0, -9.0, place.y) : 0.0;
	shade.w = max(shade.w, murk * (SMOOTH + 0.1));
	glow = amb_light.w > 0.5 ? fires_on(place, NORMAL, 1.0) : vec3(0.0);
	vec3 calm = fill_at(NORMAL, 1.0) + glow * 1.1;
	vec3 warm = beam_at(NORMAL);
	vec3 fold = mix(vec3(1.0), NOOK, max(kind.y, 0.0));
	vec3 flat_ = (kind.x > 0.5 ? DUNE : SOIL * LOAM * (1.0 + spots * 0.4)) * dye * fold;
	bright = shine(flat_, calm + warm, shade.z);
	dusk = shine(flat_, calm + warm * 0.14, shade.z);
	bool winter = season_b.x > 0.01;
	icy_bright = winter ? shine(vec3(0.93, 0.96, 1.0) * fold, calm + warm, shade.z) : vec3(0.0);
	icy_dusk = winter ? shine(vec3(0.93, 0.96, 1.0) * fold, calm + warm * 0.14, shade.z) : vec3(0.0);
	VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
	spare = plainly(mix(vec3(0.88, 0.60, 0.39), vec3(0.91, 0.81, 0.58), clamp(UV2.x, 0.0, 1.0)) * COLOR.rgb * 2.0, NORMAL, shade.z);
}

void fragment() {
	if (shade.w > SMOOTH && abs(kind.x - 0.5) > 0.48 && (place.y >= -0.15 || murk >= 1.0)) {
		// Вмятин отсюда уже не видно: свет, туман и оттенок готовы в вершинах. Стык песка с землёй и мелководье - ниже, по-прежнему.
		bool sand = kind.x > 0.5;
		mediump float open_ = open_far(shade.xy, place.y);
		mediump vec3 c = over(mix(dusk, bright, open_), textureLod(ground, vec3(place.xz * TILE, sand ? 5.0 : 1.0), max(shade.w, SOFT)).rgb, sand ? DUNE : SOIL);
		mediump float white = season_b.x;
		if (white > 0.01) c = mix(c, mix(icy_dusk, icy_bright, open_), snow_lies(white, (textureLod(noise_map, place.xz * 0.055, 3.0).g - 0.5) * 0.7, 0.06));
		ALBEDO = firmly(c, spare);
	} else {
	mediump float lies = gritty(kind.x, place.xz, shade.w - 1.0, kind.w);
	mediump vec3 c = textureLod(ground, vec3(place.xz * TILE, lies > 0.5 ? 5.0 : 1.0), max(shade.w, SOFT)).rgb;
	mediump float spots = kind.z;
	c *= dye * mix(LOAM * (1.0 + spots * 0.4), vec3(1.0), lies);
	if (place.y < -0.15 && murk < 1.0) c += veins(place, TIME) * (1.0 - murk);
	c = tucked(c, kind.y);
	mediump float white = season_b.x;
	if (white > 0.01) c = mix(c, vec3(0.93, 0.96, 1.0), snow_lies(white, (textureLod(noise_map, place.xz * 0.055, 3.0).g - 0.5) * 0.7, 0.06));
	mediump float sun = shade.w > SMOOTH ? sun_far(shade.xy, place.y) : sun_on(shade.xy, place.y);
		mediump vec4 clay = dented(dents, place.xz * 1.15 + 3.7, face, shade.w - 8.45, mix(0.85, 0.60, lies));
		mediump vec3 light = fill_at(clay.xyz, clay.w) + beam_at(clay.xyz) * (mix(0.75, 1.0, clay.w) * sun) + glow * (0.35 + 0.75 * clay.w);
	ALBEDO = firmly(shine(c, light, shade.z), spare);
	}
}
