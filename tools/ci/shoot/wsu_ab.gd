extends RefCounted
const OLD := '''shader_type spatial;
// Мягкая вода: светлая бирюза у берега плавно густеет в синеву, волны пухлые - гребень светлее, ложбина гуще,
// у кромки белый валик пены. Глубина и расстояние до берега лежат в вершинах (UV, метры): буфер глубины телефону читать
// дорого. Свет на волне считается в вершинах, в точке - две выборки шума, у самого берега три.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#include "res://shaders/toon.gdshaderinc"
// Где вода не рисуется: внутри корпусов ближайших судов. Обводы запечены в картинку (src/build/bilge.gd).
uniform int hulls = 0;
uniform mat4 hull_inv[3];
uniform vec4 hull_box[3]; // начало по двум осям и единица, делённая на размах
uniform vec4 hull_kind = vec4(0.0); // 1 - судно на киле: полуширина по длине и высоте; 0 - дно и борт по плану
uniform sampler2D hull0 : repeat_disable, filter_linear, hint_default_black;
uniform sampler2D hull1 : repeat_disable, filter_linear, hint_default_black;
uniform sampler2D hull2 : repeat_disable, filter_linear, hint_default_black;

bool hold(int i, vec3 at) {
	vec3 q = (hull_inv[i] * vec4(at, 1.0)).xyz;
	bool keel = hull_kind[i] > 0.5;
	vec2 m = (vec2(q.x, keel ? q.y : q.z) - hull_box[i].xy) * hull_box[i].zw;
	if (m.x < 0.0 || m.y < 0.0 || m.x > 1.0 || m.y > 1.0) return false;
	if (keel) {
		// Обводы замерены в серединах точек, от первой до последней: без поправки низ корпуса выходил уже борта, и море виднелось изнутри.
		const vec2 n = vec2(96.0, 40.0); // Bilge.W и Bilge.H: картинки судов на киле одного размера
		m = (m * (n - 1.0) + 0.5) / n;
	}
	vec4 d = i == 0 ? textureLod(hull0, m, 0.0) : i == 1 ? textureLod(hull1, m, 0.0) : textureLod(hull2, m, 0.0);
	if (keel) return abs(q.z) < d.r + 0.045 && q.y < d.g;
	return d.b > 0.42 && q.y > d.r / max(d.b, 0.01) - 0.45 && q.y < d.g / max(d.b, 0.01) + 0.1;
}


global uniform vec4 sea; // x - высота волн, y - время, z - сумрак 0..1, w - лёд
global uniform vec4 sky_low : source_color;
global uniform vec4 lamp;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec4 hole = vec4(0.0);
uniform float near_tile = 0.0;
uniform float under = 0.0; // 1 - глаза под водой, см. Dive
uniform vec4 cut = vec4(0.0); // где уже лежит ближняя вода: дальняя там не рисуется, даже если даль ещё грузится

varying vec3 w;
varying vec4 way; // глубина, метров до кромки, расстояние до глаз, туман
varying float gone; // больше нуля - здесь уже рисует ближняя плитка
varying float swell; // свет на склоне волны: больше единицы - гребень к солнцу
varying flat vec3 shoal; // краски воды в этот час: мель, глубже, глубина, кромка, пена
varying flat vec3 middle;
varying flat vec3 deep;
varying flat vec3 brink;
varying flat vec3 froth;
varying vec2 surf; // дыхание двух валиков пены у кромки
varying float rim; // край ближней воды: здесь она становится такой же, как дальняя

float wave(vec2 p, float t) {
	return sin(p.x * 0.18 + t * 1.1) * 0.5 + sin(p.y * 0.23 - t * 0.9 + p.x * 0.07) * 0.35 + sin((p.x + p.y) * 0.41 + t * 1.7) * 0.15;
}

/// Наклон той же волны, усиленный для глаза: сама она пологая.
vec2 lean(vec2 p, float t) {
	float b = cos(p.y * 0.23 - t * 0.9 + p.x * 0.07) * 0.35;
	float c = cos((p.x + p.y) * 0.41 + t * 1.7) * 0.0615;
	return vec2(cos(p.x * 0.18 + t * 1.1) * 0.09 + b * 0.07 + c, b * 0.23 + c);
}

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	gone = 0.0;
	swell = 1.0;
	rim = 0.0;
	if (near_tile > 0.5) {
		float edge = clamp(min(min(w.x - hole.x, hole.z - w.x), min(w.z - hole.y, hole.w - w.z)) / 14.0, 0.0, 1.0);
		rim = 1.0 - edge;
		VERTEX.y += wave(w.xz, sea.y) * sea.x * edge * clamp(UV.x * 0.55, 0.03, 1.0) * COLOR.g;
		// Склон к солнцу светлее, от солнца гуще; гребень чуть просвечивает.
		swell += (0.16 * wave(w.xz, sea.y) - dot(lean(w.xz, sea.y), sun_dir.xz) * 1.25) * edge * clamp(UV.x * 0.4, 0.0, 1.0) * COLOR.g * min(sea.x * 5.0, 1.0);
	} else if (w.x > hole.x + 0.5 && w.z > hole.y + 0.5 && w.x < hole.z - 0.5 && w.z < hole.w - 0.5) {
		VERTEX.y -= 80.0;
		gone = 1.0;
	}
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	way = vec4(UV.x, UV.y, 0.0, 0.0);
	shoal = mix(vec3(0.440, 0.755, 0.765), vec3(0.14, 0.32, 0.52), sea.z);
	middle = mix(vec3(0.275, 0.590, 0.690), vec3(0.08, 0.21, 0.43), sea.z);
	deep = mix(vec3(0.185, 0.420, 0.610), vec3(0.04, 0.12, 0.34), sea.z);
	brink = lin(mix(vec3(0.660, 0.840, 0.700), vec3(0.22, 0.34, 0.44), sea.z));
	froth = lin(vec3(0.985, 0.985, 0.960)) * max(lamp.rgb, vec3(0.12));
	surf = vec2(0.07 * sin(sea.y * 0.7 + (w.x - w.z) * 0.22), 0.12 * sin(sea.y * 0.45 + w.x * 0.15));
}

void fragment() {
	for (int i = 0; i < hulls; i++) {
		if (hold(i, w)) discard;
	}
	if (w.x > cut.x && w.z > cut.y && w.x < cut.z && w.z < cut.w) discard;
	vec3 e = w - CAMERA_POSITION_WORLD;
	float dist = length(e);
	vec3 v = e / dist;
	float t = sea.y;
	float depth = way.x;
	float shore = way.y;
	bool below = under > 0.5; // не по высоте точки: волна вдали бывает выше глаз, а видим мы её сверху
	float day = 1.0 - sea.z * 0.70;
	vec4 slow = texture(noise_map, vec2(dot(w.xz, vec2(0.0040, 0.0025)) + t * 0.0012, dot(w.xz, vec2(-0.014, 0.022)) - t * 0.0030), 1.0);
	vec3 c;
	float al;
	if (below) {
		// Снизу: светлое окно над головой и бегущие блики, к краям - густая синева.
		vec2 q = w.xz * 0.16;
		float a = texture(noise_map, q + vec2(t * 0.020, t * 0.013)).g;
		float b = texture(noise_map, q * 0.83 - vec2(t * 0.016, -t * 0.018)).g;
		float up = clamp(v.y * 1.7 - 0.35, 0.0, 1.0);
		c = mix(vec3(0.10, 0.50, 0.60), vec3(0.62, 0.93, 0.88), up) * day;
		c += vec3(0.30, 0.30, 0.22) * day * clamp(1.0 - abs(a - b) * 12.0, 0.0, 1.0) * (0.35 + up);
		al = 0.94;
		c = lin(c);
	} else {
		// Глубина красит плавно: мель - бирюза, дальше гуще, вдали и на глубине - чистая синева.
		float far = clamp(dist * 0.0125 - 0.10, 0.0, 1.0);
		c = mix(shoal, middle, st(0.1, 2.6, depth));
		c = mix(c, deep, max(far * 0.85, st(1.5, 9.0, depth) * 0.72));
		c *= 1.0 + (slow.r - 0.5) * 0.30;
		// Сквозь воду видно дно, рыб и борт судна: чем глубже, тем гуще, но рядом и сверху не глухо даже на глубине.
		al = mix(0.36 + 0.58 * (1.0 - exp(-max(depth, 0.0) * 0.30)), 0.97, st(20.0, 70.0, dist));
		al = mix(al, 1.0, max(rim, step(near_tile, 0.7)) * st(0.1, 0.8, depth)); // вдали дно другое: сквозь воду его не видно
		// Широкие пухлые валы: гребень бирюзовый и светлый, ложбина гуще. Форму даёт сама волна, без выборок.
		float top = (swell - 1.0) * 3.6 + (slow.g - 0.5) * 0.7;
		float open = clamp((shore - 0.9) * 0.35, 0.0, 1.0);
		c = mix(c, shoal * vec3(0.86, 1.0, 1.0), 0.38 * st(0.05, 0.75, top) * open * (1.0 - far * 0.6));
		c *= 1.0 - 0.15 * st(0.0, -0.8, top) * open;
		if (dist < 60.0 && open > 0.0) {
			// Редкие короткие мазки пены на гребнях, вытянутые вдоль вала.
			vec2 q = vec2(dot(w.xz, vec2(0.62, 0.78)) * 0.150, dot(w.xz, vec2(-0.78, 0.62)) * 0.40) + vec2(t * 0.006, t * 0.015) + (slow.rg - 0.5) * 1.3; // сдвиг, чтобы мазки не шли строем
			vec2 n = textureLod(noise_map, q, max(log2(dist * 0.13), 0.0)).rg;
			c *= 1.0 + (n.g - 0.5) * 0.17 * open * clamp((60.0 - dist) * 0.03, 0.0, 1.0); // мелкая рябь
			float cap = st(0.945, 0.985, n.r) * st(0.40, 0.58, slow.b) * st(-0.15, 0.45, top) * open * clamp((60.0 - dist) * 0.04, 0.0, 1.0);
			c = mix(c, vec3(0.95, 0.98, 0.98) * day, cap * 0.72);
			al = max(al, cap * 0.8);
		}
		c *= swell;
		c = lin(c);
		// Днём вода берёт краску общего света: на закате теплеет, в пасмурный день сереет. Ночь уже учтена в самих красках.
		c *= mix((sun_light.rgb + amb_light.rgb) / vec3(1.03, 1.0, 0.96), vec3(1.0), sea.z);
		float gold = (1.0 - st(0.18, 0.42, sun_dir.y)) * (1.0 - sea.z);
		c = mix(c, vec3(1.0, 0.49, 0.46) * dot(c, vec3(0.45, 0.90, 0.45)) * 0.66, gold * 0.80); // закат: та же волна, но сиреневая с медью
		// Небо отражается под острым углом.
		float fr = clamp(1.0 + v.y, 0.0, 1.0);
		fr *= fr;
		fr *= fr;
		float dusk = 1.0 - st(0.28, 0.75, sun_dir.y);
		c = mix(c, sky_low.rgb * mix(vec3(0.66, 0.94, 1.12), vec3(0.96, 0.92, 0.98), dusk), fr * (0.44 + 0.26 * dusk));
		al = max(al, fr * 0.92);
		// Дорожка солнца на закате.
		if (sun_dir.y < 0.74) {
			float low = (1.0 - st(0.28, 0.75, sun_dir.y)) * sun_dir.w;
			float gl = clamp((dot(v.xz, sun_dir.xz) - 0.86 * length(sun_dir.xz)) * 9.0, 0.0, 1.0) * st(0.36, 0.72, slow.r) * low;
			c = mix(c, vec3(1.0, 0.86, 0.55), gl * 0.75);
		}
		if (near_tile > 0.1 && shore < 2.2) {
			// Берег: вода сходит на нет над песком, по кромке бежит белый валик пены, за ним второй, тающий.
			float n = textureLod(noise_map, w.xz * 0.055 + 0.3 + vec2(t * 0.002, 0.0), 2.4).r - 0.5;
			float m = shore + (surf.x + n * 0.55) * clamp((shore + 0.2) * 1.7, 0.0, 1.0);
			float dw = max(fwidth(m), 0.002);
			float strip = clamp((1.15 - m) / (dw + 0.75), 0.0, 1.0) * (1.0 - sea.w);
			float thick = 0.105 + n * 0.16;
			float foam = clamp((thick - abs(m - 0.13)) / (dw + 0.02) + 0.5, 0.0, 1.0);
			foam = max(foam, 0.62 * clamp((thick * 0.55 - abs(m - 0.62 - surf.y)) / (dw + 0.03) + 0.5, 0.0, 1.0));
			foam *= (1.0 - sea.w) * clamp((130.0 - dist) * 0.014, 0.0, 1.0) * step(-0.05, m);
			c = mix(c, brink, strip * 0.55);
			al = mix(al, mix(0.26, 0.66, st(0.0, 0.9, m)), strip);
			c = mix(c, froth, foam);
			al = max(al, foam);
		}
	}
	if (sea.w > 0.0) c = mix(c, vec3(0.580, 0.761, 0.894) * day, sea.w);
	ALBEDO = mix(c, fog_tint.rgb, fog_at(dist));
	ALPHA = mix(al, 1.0, max(sea.w, step(near_tile, 0.1))) * step(-0.022, depth) * step(gone, 0.001);
}
'''
## Вода до и после: одни и те же виды, волна и свет застыли на одном мгновении. Кадры wat_<old|new>_<вид>, и сколько стоит кадр на этой машине.
var T: Node
var tag := "old"
var pins := {}  # судно -> где оно должно стоять
var under := -1000.0
func look(p: Vector3, to: Vector3) -> void:
	var P := G.player
	P.eye_water = under
	for b: Vehicle in pins:
		b.freeze = true
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
		b.global_transform = pins[b]
		b.reset_physics_interpolation()
	P.set_physics_process(false)
	P.global_position = p - Vector3(0, P._eye, 0)
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	var d := to - p
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
var sky := {"time": 3.45, "rain": 0.0, "fog": 0.0, "weather": "clear", "ice": 0.0, "snow_cover": 0.0}
func air(q := {}) -> void:
	var s := G.sky
	var d := sky.duplicate()
	d.merge(q, true)
	s.weather = d.weather
	s._next_weather = d.time + 9.0
	s.time = d.time
	s.rain = d.rain
	s.fog = d.fog
	s.wind = 0.3
	s.ice = d.ice
	s.snow_cover = d.snow_cover
	s._flash = 0.0
	s._drift = 3.0
	G.water.amp = 0.33
	G.water.clock = 100.0
var _new := {}
var _made: Shader = null
## Прежняя вода на тех же сетках: один тяжёлый шейдер на всё, прозрачная и вдали. Возврат - прежний набор.
func water(old: bool) -> void:
	if _made == null:
		_made = Shader.new()
		_made.code = OLD
		print("прежняя вода собирается: ", not _made.get_shader_uniform_list().is_empty())
	for n: String in Water.PAINTS:
		var m := G.mat(n)
		if not _new.has(n):
			_new[n] = m.shader
		m.shader = _made if old else _new[n]
		if old:
			m.set_shader_parameter("near_tile", 1.0 if n in ["water", "water_hull"] else 0.0 if n in ["water_far:early", "water_far_thick:sea"] else 0.5)
			for k: String in ["hulls", "hull_inv", "hull_box", "hull_kind", "hull0", "hull1", "hull2"]:
				var v: Variant = G.mat("water_hull").get_shader_parameter(k)
				if v != null and not n.begins_with("water_far"):
					m.set_shader_parameter(k, v)
		elif not n.ends_with("hull"):
			m.set_shader_parameter("hulls", 0)
func order(old: bool) -> void:
	for n: String in G._mats:
		var m: ShaderMaterial = G._mats[n]
		var base := n.get_slice(":", 0)
		if n.ends_with(":hand"):
			m.render_priority = 10 if old else -10
		elif base in ["turf", "bare", "edge", "rock", "terrain"]:
			m.render_priority = -20 if old else 20
		elif base == "terrain_far":
			m.render_priority = -30 if old else 40
func pic() -> Image:
	for i in 4:
		await RenderingServer.frame_post_draw
	var im := T.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im
func cost() -> float:
	var vp := T.get_viewport().get_viewport_rid()
	var g: Array[float] = []
	for i in 13:
		await RenderingServer.frame_post_draw
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	g.sort()
	return g[6]
func differ(a: Image, b: Image) -> String:
	var x := a.get_data()
	var y := b.get_data()
	var n := 0
	var many := 0
	var top := 0
	for i in x.size():
		var d := absi(x[i] - y[i])
		n += int(d > 3)
		many += int(d > 10)
		top = maxi(top, d)
	return "больше 3: %.3f%%, больше 10: %.3f%%, наибольшая %d" % [100.0 * n / x.size(), 100.0 * many / x.size(), top]
func snap(n: String, p: Vector3, to: Vector3, q := {}, wait := 4.0) -> void:
	look(p, to)
	air(q)
	await T.sec(wait)
	look(p, to)
	air(q)
	await T.sec(0.4)
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	look(p, to)
	for i in 3:
		await T.get_tree().process_frame
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	air(q)
	G.sky._apply()
	RenderingServer.global_shader_parameter_set("sea", Vector4(G.water.amp, 100.0, G.sky.gloom, G.sky.ice))
	RenderingServer.viewport_set_measure_render_time(T.get_viewport().get_viewport_rid(), true)
	if _made == null:
		water(true)
		await T.get_tree().create_timer(6.0, true, false, true).timeout  # прежняя краска собирается
		water(false)
	await pic()
	var b: Image = await pic()
	var tb: float = await cost()
	water(true)
	var m: Image = await pic()
	var tm: float = await cost()
	order(true)
	var a: Image = await pic()
	var ta: float = await cost()
	order(false)
	water(false)
	var c: Image = await pic()
	var tc: float = await cost()
	print("ВОДА %s: видеочип %.1f (прежняя вода, прежний порядок) -> %.1f (новый порядок) -> %.1f и %.1f (новая вода); картинка новая-прежняя %s; новая-новая %s" % [n, ta, tm, tb, tc, differ(b, a), differ(b, c)])
	var two := Image.create_empty(b.get_width(), b.get_height() * 2, false, Image.FORMAT_RGB8)
	two.blit_rect(a, Rect2i(Vector2i.ZERO, a.get_size()), Vector2i.ZERO)
	two.blit_rect(b, Rect2i(Vector2i.ZERO, b.get_size()), Vector2i(0, b.get_height()))
	two.save_jpg("/tmp/shots/wab_%s.jpg" % n, 0.92)
	Engine.time_scale = 1.0
	T.get_tree().paused = false
func deep(p: Vector3) -> float:
	return -G.world.height(p.x, p.z)
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	tag = "new" if ResourceLoader.exists("res://shaders/water_mid.gdshader") else "old"
	print("МЕТКА ", tag)
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 1
	Options.smooth(1)
	G.sky.apply_quality()
	G.hud.visible = false
	G.rng.seed = 5
	var s := G.player.global_position
	# Берег: рядом суша, в шестидесяти метрах - глубина.
	var coast := Vector3.INF
	var out := Vector3.ZERO
	var r := 60.0
	while r < 4000.0 and coast == Vector3.INF:
		for i in 32:
			var d := Vector3(cos(i * TAU / 32.0), 0, sin(i * TAU / 32.0))
			var p := s + d * r
			if absf(deep(p)) > 0.35 or G.world.water_level(p.x, p.z) < -900.0:
				continue
			for k in 16:
				var e := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
				if deep(p + e * 40.0) > 2.5 and deep(p + e * 120.0) > 7.0 and deep(p + e * 300.0) > 9.0 and deep(p - e * 20.0) < -0.5:
					coast = Vector3(p.x, 0, p.z)
					out = e
					break
			if coast != Vector3.INF:
				break
		r += 30.0
	if coast == Vector3.INF:
		print("НЕТ БЕРЕГА")
		return
	print("БЕРЕГ ", coast, " в море ", out)
	var side := out.cross(Vector3.UP)
	var back := coast - out * 6.0
	back.y = maxf(G.world.top(back.x, back.z), 0.0) + 1.7
	look(back, coast + out * 40.0)
	await t.sec(30.0)
	await snap("beach", back, coast + out * 40.0)
	await snap("beach_down", back + Vector3(0, 1.0, 0), coast + out * 3.0)
	await snap("beach_side", coast + out * 1.0 + Vector3(0, 1.6, 0), coast + side * 40.0 + out * 6.0)
	await snap("beach_eve", back, coast + out * 40.0, {"time": 3.74})
	await snap("beach_sun", back, coast + Vector3(-60, 0, -10), {"time": 3.74})
	await snap("beach_night", back, coast + out * 40.0, {"time": 3.95})
	await snap("beach_grey", back, coast + out * 40.0, {"weather": "rain", "rain": 0.6, "fog": 0.2})
	await snap("beach_ice", back, coast + out * 40.0, {"ice": 1.0, "snow_cover": 1.0})
	await snap("shoal", coast + out * 14.0 + Vector3(0, 1.2, 0), coast + out * 24.0 - Vector3(0, 1.5, 0))
	await snap("back", coast + out * 90.0 + Vector3(0, 3.0, 0), coast - out * 30.0 + Vector3(0, 4.0, 0), {}, 14.0)
	await snap("hill", coast - out * 60.0 + Vector3(0, 60.0, 0), coast + out * 90.0, {}, 14.0)
	await snap("hill_eve", coast - out * 60.0 + Vector3(0, 60.0, 0), coast + out * 90.0, {"time": 3.74})
	await snap("high", coast - out * 60.0 + Vector3(0, 160.0, 0), coast + out * 260.0)
	under = 0.0
	await snap("dive", coast + out * 40.0 + Vector3(0, -1.2, 0), coast + out * 60.0 + Vector3(0, -2.0, 0), {}, 10.0)
	await snap("dive_up", coast + out * 40.0 + Vector3(0, -1.6, 0), coast + out * 52.0 + Vector3(0, 4.0, 0))
	await snap("dive_edge", coast + out * 40.0 + Vector3(0, -0.02, 0), coast + out * 60.0 + Vector3(0, 0.0, 0))
	await snap("dive_edge2", coast + out * 40.0 + Vector3(0, 0.10, 0), coast + out * 44.0 + Vector3(0, -1.2, 0))
	await snap("dive_sea", coast + out * 120.0 + Vector3(0, -3.0, 0), coast + out * 150.0 + Vector3(0, 4.0, 0), {}, 12.0)
	under = -1000.0
	# Открытое море и суда: бриг рядом, шлюпки поодаль - внутри них моря быть не должно.
	var c := coast + out * 300.0
	look(c + Vector3(0, 8, 0), c + out * 50.0)
	await t.sec(14.0)
	await snap("sea", c + Vector3(0, 3.0, 0), c + out * 50.0 + Vector3(0, 2.0, 0))
	await snap("sea_deck", c + Vector3(0, 8.0, 0), c + out * 40.0)
	await snap("sea_down", c + Vector3(0, 9.0, 0), c + out * 9.0)
	await snap("sea_eve", c + Vector3(0, 8.0, 0), c + Vector3(-60, 6, -10), {"time": 3.74})
	await snap("sea_night", c + Vector3(0, 8.0, 0), c + out * 40.0, {"time": 3.95})
	await snap("sea_grey", c + Vector3(0, 8.0, 0), c + out * 40.0, {"weather": "storm", "rain": 1.0, "fog": 0.35})
	var brig := Shipwright.spawn("brig", Transform3D(Basis.IDENTITY, c + Vector3(0, float(Dockside.LINE.get("brig", 0.5)), 0)), 3)
	pins[brig] = brig.global_transform
	var boats: Array = []
	for i in 5:
		var q := c + out * (30.0 + i * 16.0) + side * ((i % 3) * 7.0 - 7.0)
		var b := Shipwright.spawn("dinghy" if i != 2 else "sloop", Transform3D(Basis(Vector3.UP, i * 0.8), q + Vector3(0, float(Dockside.LINE.get("dinghy", -0.15)), 0)), 3)
		pins[b] = b.global_transform
		boats.append(b)
	look(c + Vector3(0, 14.0, 4.0), c)
	await t.sec(12.0)
	look(c + Vector3(0, 14.0, 4.0), c)
	var tops: Array = Shipwright.PLANS["brig"].decks
	var top := float(tops[tops.size() - 1])
	var x := brig.global_transform
	await snap("ship_deck", x * Vector3(0.9, top + 1.7, 3.0), x * Vector3(0, top + 1.0, -8.0))
	await snap("ship_boats", x * Vector3(0.0, top + 6.0, 0.0), c + out * 50.0)
	await snap("ship_side", c + out * 14.0 + side * 9.0 + Vector3(0, 2.0, 0), c + Vector3(0, 1.0, 0))
	await snap("ship_hold", x * Vector3(0.6, float(tops[0]) + 1.6, 3.0), x * Vector3(0, float(tops[0]) + 1.0, -6.0))
	await snap("ship_far", c - out * 70.0 + Vector3(0, 14.0, 0), c)
	brig.flood(0.35)
	await snap("ship_wet", x * Vector3(0.6, float(tops[0]) + 1.8, 3.0), x * Vector3(0, float(tops[0]) - 0.2, -4.0))
	brig.flood(0.0)
	var near: Vehicle = boats[0]
	await snap("boat_in", near.global_transform * Vector3(0, 1.0, 1.2), near.global_transform * Vector3(0, 0.3, -2.0))
	print("ГОТОВО")
