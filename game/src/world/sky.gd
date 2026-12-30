class_name Sky3D
extends Node3D
## Время, свет, погода и сезоны. Сутки - 20 минут, сезон - 7 дней.

const DAY := 1200.0
const SEASON_DAYS := 7
static var SEASONS: Array[String] = Lang.list(["Весна", "Лето", "Осень", "Зима"])

var time := 0.33  # в сутках от начала мира
var speed := 1.0
var weather := "clear"
var rain := 0.0
var wind := 0.35
var _wide := Vector2(20.0, 12.0)  # дальность травы и час
var fog := 0.0
var gloom := 0.0
var ice := 0.0
var night := 0.0
var snow_cover := 0.0
var _next_weather := 0.25
var _dry_till := 1.2  # раньше этого дождя не будет
var sun_from := Vector3.UP  # откуда светит
var _shade: Shade
var dive: Dive
var _dive_was := 0.0
var _room := 0.0  # сколько света ещё может добавить костёр
var _amb := Vector4(0.5, 0.5, 0.5, 0.0)
var _dome: MeshInstance3D
var _mat: ShaderMaterial
var _drops: CPUParticles3D
var _flakes: CPUParticles3D
var _flash := 0.0
var _drift := 0.0
var gale := 0.0  # сколько в небе бури: тучи свинцовые, море темнеет
var _cave := 0.0
var haze := Vector2.ZERO  # где дымка начинается и где закрывает всё, м
var _env: Environment
var _shut := 0.0  # насколько над головой закрыто
var _tick := 0.0
var _temp_col := {}
var _shelter := false
var _local_temp := 0.0


func _ready() -> void:
	_shade = Shade.new()
	add_child(_shade)
	dive = Dive.new()
	add_child(dive)
	_mat = G.mat("sky")
	_mat.render_priority = Material.RENDER_PRIORITY_MIN  # после всего плотного, но под водой и облачками дыма
	_dome = MeshInstance3D.new()
	_dome.mesh = _ball()
	_dome.material_override = _mat
	Shade.cast(_dome, false)
	_dome.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
	add_child(_dome)
	_env = Environment.new()
	var env := _env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9fc6cf")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# Свет, туман и огни считают шейдеры игры (toon.gdshaderinc), движок цвета не трогает.
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_drops = _rainfall(false)
	_flakes = _rainfall(true)
	apply_quality()
	_apply()


## Купол неба: у горизонта, где цвет меняется быстро, кольца чаще. Развёртка: доля круга.
static func _ball() -> ArrayMesh:
	const N := 48
	var ys: Array[float] = [-1.0, -0.6, -0.2, 0.0]
	for i in 12:
		ys.append(0.02 * (i + 1))
	for i in 18:
		ys.append(0.27 + 0.034 * i)
	ys.append_array([0.91, 0.96, 1.0])
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in ys.size():
		var r := sqrt(maxf(0.0, 1.0 - ys[j] * ys[j]))
		for i in N + 1:
			var a := TAU * i / N
			v.append(Vector3(sin(a) * r, ys[j], cos(a) * r))
			uv.append(Vector2(float(i) / N, 0.0))
			if i < N and j + 1 < ys.size():
				var k := j * (N + 1) + i
				idx.append_array([k, k + N + 1, k + 1, k + 1, k + N + 1, k + N + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func apply_quality() -> void:
	var q: int = clampi(G.opt.get("quality", 1), 0, 2)
	_shade.setup(G.opt.get("shadows", true) and Options.shadows_fit, [576, 768, 1152][q])


func _rainfall(snow: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 190 if snow else 300
	p.lifetime = 4.0 if snow else 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(10, 0.5, 10)
	p.direction = Vector3.DOWN
	p.spread = 6.0 if not snow else 25.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 2.0 if snow else 13.0
	p.initial_velocity_max = 3.0 if snow else 16.0
	p.local_coords = false
	p.emitting = false
	Shade.cast(p, false)
	var m: PrimitiveMesh = null
	if snow:
		var ball := SphereMesh.new()
		ball.radius = 0.018
		ball.height = 0.034
		ball.radial_segments = 6
		ball.rings = 2
		m = ball
	else:
		var streak := BoxMesh.new()
		streak.size = Vector3(0.006, 0.30, 0.006)
		m = streak
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.95, 0.97, 1.0) if snow else Color(0.80, 0.87, 0.94, 0.42)
	if not snow:
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = sm
	p.mesh = m
	add_child(p)
	return p


# --- календарь


func hour() -> float:
	return fposmod(time, 1.0) * 24.0


## Высота солнца над краем земли в этот час, градусы. Встаёт в 5:30, садится в 20:30; зимой день короче.
func _sun(h: float) -> float:
	var s := (h - 13.0) / float([7.2, 8.0, 6.8, 5.6][season()])  # -1 рассвет, 1 закат
	return -(absf(s) - 1.0) * 60.0 if absf(s) > 1.0 else cos(s * PI * 0.5) * 58.0


## Вечер, и через полтора часа стемнеет: пора зажигать огни, что зажигают руками.
func dusk() -> bool:
	return hour() > 13.0 and smoothstep(4.0, -9.0, _sun(hour() + 1.5)) > 0.12


## Солнце село, и уже темно: зимой в семь, летом в половине десятого.
func dark() -> bool:
	return _sun(hour()) < -4.0


func day() -> int:
	return floori(time)


func season() -> int:
	return (day() / SEASON_DAYS) % 4


func season_part() -> float:
	return fposmod(time, SEASON_DAYS) / SEASON_DAYS


func year() -> int:
	return day() / (SEASON_DAYS * 4) + 1


func date_text() -> String:
	return Lang.t("%s, день %d, год %d") % [SEASONS[season()], day() % SEASON_DAYS + 1, year()]


func clock_text() -> String:
	var m := int(hour() * 60.0)
	return "%02d:%02d" % [m / 60, m % 60 / 5 * 5]


func is_night() -> bool:
	return hour() < 5.2 or hour() > 20.8


## Осень 0..1 и листопад 0..1 по дню года.
func autumn() -> float:
	var y := fposmod(time, SEASON_DAYS * 4.0) / SEASON_DAYS
	return clampf((y - 1.8) * 2.2, 0.0, 1.0) if y > 1.5 else clampf(1.0 - y * 6.0, 0.0, 1.0) * 0.0


func bare() -> float:
	var y := fposmod(time, SEASON_DAYS * 4.0) / SEASON_DAYS
	if y > 2.45:
		return clampf((y - 2.45) * 2.6, 0.0, 1.0)
	return clampf(1.0 - y * 4.0, 0.0, 1.0)


## Температура воздуха в точке, градусы.
func temperature(p: Vector3) -> float:
	var k := Vector2i(roundi(p.x / 24.0), roundi(p.z / 24.0))
	if not _temp_col.has(k):
		if _temp_col.size() > 400:
			_temp_col.clear()
		_temp_col[k] = G.world.column(p.x, p.z)
	var c: Dictionary = _temp_col[k]
	var t := 13.0 + float(c.temp) * 26.0
	var y := fposmod(time, SEASON_DAYS * 4.0) / SEASON_DAYS
	var swing := 13.0 * (1.0 - 0.7 * smoothstep(0.2, 0.6, float(c.temp)))
	t += sin((y - 0.5) * PI * 0.5) * swing
	t += cos((hour() - 15.0) / 24.0 * TAU) * (6.0 if c.biome != 6 else 13.0)
	t -= rain * 4.0
	if p.y < float(c.height) - 5.0:
		t = lerpf(t, 11.0 + clampf(-p.y - 20.0, 0.0, 30.0) * 0.9, 0.85)
	return t


# --- погода


## Дождь идёт два-четыре часа, гроза и того меньше, потом не меньше суток сухо; где влажно - чаще. Перед дождём затягивает облаками.
func _pick_weather() -> void:
	var c: Dictionary = G.world.column(G.player.global_position.x, G.player.global_position.z) if G.player else {"moist": 0.5}
	var from := maxf(_next_weather, time - 3.0)
	if weather in ["rain", "storm"]:
		if weather == "storm" and G.flora:
			G.flora.tide_in()
		_dry_till = from + G.rng.randf_range(1.0, 2.8) * lerpf(1.35, 0.85, clampf(float(c.moist), 0.0, 1.0)) * [1.0, 1.15, 0.85, 1.0][season()]
		weather = "clouds"
		_next_weather = from + G.rng.randf_range(0.04, 0.10)
		return
	if from >= _dry_till:
		if weather != "clouds":
			weather = "clouds"
			_next_weather = from + G.rng.randf_range(0.04, 0.08)
		elif G.rng.randf() < 0.22:
			weather = "storm"
			_next_weather = from + G.rng.randf_range(0.04, 0.09)
		else:
			weather = "rain"
			_next_weather = from + G.rng.randf_range(0.083, 0.167)
		return
	var r := G.rng.randf()
	weather = "fog" if r < 0.08 else "clouds" if r < 0.30 else "clear"
	_next_weather = minf(from + G.rng.randf_range(0.12, 0.40), maxf(_dry_till, from + 0.05))


func set_weather(w: String, days := 0.3) -> void:
	weather = w
	_next_weather = time + days


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"небо и тени", since)


func _each_frame(dt: float) -> void:
	if G.world == null or G.player == null:
		return
	if G.player.active:
		time += dt / DAY * speed
	if time > _next_weather:
		_pick_weather()
	var want_wind: float = {"clear": 0.3, "clouds": 0.5, "rain": 0.8, "storm": 2.2, "fog": 0.1}[weather]
	rain = move_toward(rain, _want_rain(), dt * 0.05 * speed)
	wind = move_toward(wind, want_wind, dt * 0.08 * speed)
	fog = move_toward(fog, 1.0 if weather == "fog" else 0.35 * rain, dt * 0.04 * speed)
	G.water.amp = move_toward(G.water.amp, 0.14 + wind * 0.62, dt * 0.05 * speed)
	gale = move_toward(gale, rain if weather == "storm" else 0.0, dt * 0.10 * speed)
	_flash = maxf(0.0, _flash - dt * 3.0)
	_drift += dt * (0.004 + wind * 0.006)
	_mat.set_shader_parameter("drift", fmod(_drift * 0.022, 1.0))
	if weather == "storm" and rain > 0.7 and G.rng.randf() < dt * 0.07:
		_lightning()
	_tick -= dt
	if _tick < 0.0:
		_tick = 0.2
		_local_temp = temperature(G.player.global_position)
		var cold := _local_temp < 0.5
		snow_cover = move_toward(snow_cover, 1.0 if cold and (rain > 0.1 or season() == 3 or _local_temp < -4.0) else (0.0 if _local_temp > 1.5 else snow_cover), 0.2 * 0.02 * speed)
		ice = move_toward(ice, 1.0 if _local_temp < -7.0 else 0.0, 0.2 * 0.012 * speed)
		var head := G.player.global_position + Vector3(0, 0.7, 0)  # в низком шалаше тоже сухо
		_shelter = not G.ray(head, head + Vector3(0, 14, 0), G.LAYER_BUILD | G.LAYER_TERRAIN | G.LAYER_VEHICLE).is_empty()
		_drops.emitting = rain > 0.08 and not cold and not _shelter
		_flakes.emitting = rain > 0.08 and cold and not _shelter
		var since := Laps.open()
		_apply()
		Laps.shut(&"небо и тени: краски", since)
	var cam := G.player.camera.global_position
	dive.follow(dt, cam, G.player.eye_water)
	if dive.amount != _dive_was:
		_dive_was = dive.amount
		_apply()
	_dome.global_position = cam
	var c := Laps.open()
	Cover.watch(cam)
	c = Laps.cut(&"небо и тени: заслоны", c)
	_shade.follow(cam, sun_from)
	c = Laps.cut(&"небо и тени: тени", c)
	_amb.w = Glow.push(cam, _room, dt)
	Laps.shut(&"небо и тени: огни", c)
	RenderingServer.global_shader_parameter_set("amb_light", _amb)
	# Каждый кадр: по этому месту растения вдали растут и сменяют друг друга, пять раз в секунду вышло бы дёргано.
	var at := G.player.global_position
	RenderingServer.global_shader_parameter_set("wide", Vector4(at.x, _wide.x, at.z, _wide.y))
	_drops.global_position = cam + Vector3(0, 8, 0)
	_flakes.global_position = cam + Vector3(0, 6, 0)


func sheltered() -> bool:
	return _shelter


func air() -> float:
	return _local_temp


func _lightning() -> void:
	_flash = 1.0
	var p := G.player.global_position
	var a := G.rng.randf() * TAU
	var d := G.rng.randf_range(40.0, 260.0)
	G.snd.ui("thunder", lerpf(2.0, -12.0, d / 260.0), clampf(d / 150.0, 0.05, 1.8))
	if d < 60.0:
		G.fires.strike(p + Vector3(cos(a) * d, 0, sin(a) * d))


static func _mix3(a: Color, b: Color, c: Color, t: float) -> Color:
	return a.lerp(b, t * 2.0) if t < 0.5 else b.lerp(c, t * 2.0 - 1.0)


const MOON := 0.55  # с этой темноты на небе луна вместо солнца


func _apply() -> void:
	var h := hour()
	# Солнце встаёт в 5:30, садится в 20:30; зимой день короче.
	var half: float = [7.2, 8.0, 6.8, 5.6][season()]
	var s := (h - 13.0) / half  # -1 рассвет, 1 закат
	var elev := cos(clampf(s, -1.25, 1.25) * PI * 0.5) * 58.0
	if absf(s) > 1.0:
		elev = -(absf(s) - 1.0) * 60.0
	night = smoothstep(4.0, -9.0, elev)
	var az := deg_to_rad(90.0 - s * 96.0)
	var el := deg_to_rad(maxf(elev, 7.0))
	var dir := Vector3(cos(az), 0, -0.45).normalized() * cos(el) + Vector3(0, sin(el), 0)
	var moon := night > MOON
	if moon:
		var ms := fposmod(h - 13.0 - 12.0 + 12.0, 24.0) - 12.0
		dir = Vector3(sin(ms * 0.2), 0.75, -0.55).normalized()
	dir = dir.normalized()
	sun_from = dir
	var low := clampf(1.0 - elev / 26.0, 0.0, 1.0)  # золотой час
	var over := clampf(rain * 1.35 + (0.45 if weather == "clouds" else 0.0) + fog * 0.4, 0.0, 1.0)
	var up := smoothstep(-3.0, 7.0, elev)  # сколько солнца над краем земли
	# Тень и свет складываются в единицу: белое на солнце остаётся белым. Числа линейные.
	var shade := Vector3(0.475, 0.425, 0.575).lerp(Vector3(0.330, 0.270, 0.330), low * 0.75).lerp(Vector3(0.500, 0.550, 0.600), over * 0.8)
	var sun := (Vector3(1.03, 1.00, 0.96) - shade).lerp(Vector3(0.86, 0.52, 0.26), low * 0.85) * (1.0 - over * 0.78)
	shade = shade.lerp(Vector3(0.050, 0.070, 0.150), night)
	shade = shade.lerp(shade * Vector3(0.72, 0.75, 0.78), gale * (1.0 - night))
	# Луна сменяет солнце на той же темноте, но светить начинает понемногу: разом на закате синели бы и стены, и трюм.
	sun = Vector3(0.060, 0.085, 0.150) * (1.0 - over * 0.6) * smoothstep(MOON, 0.85, night) if moon else sun * up
	if season() == 3 and not moon:
		sun *= 0.94
	shade += Vector3.ONE * _flash * 0.8
	var cam_low := 0.0
	var hor := Color("dcebef").lerp(Color("ffd08a"), low * 0.9).lerp(Color("b9c6d0"), over * 0.85).lerp(Color("3d4d86"), night)
	var mid := Color("a9d2ea").lerp(Color("deb09a"), low * 0.85).lerp(Color("9fb0bd"), over * 0.85).lerp(Color("22305f"), night)
	var zen := Color("4f9bd6").lerp(Color("a488bc"), low * 0.90).lerp(Color("7f92a2"), over * 0.85).lerp(Color("101a40"), night)
	# В бурю небо свинцовое: просвет остаётся только у самого горизонта.
	var lead := gale * (1.0 - night)
	hor = hor.lerp(Color("8f9ba3"), lead * 0.9)
	mid = mid.lerp(Color("66737e"), lead * 0.9)
	zen = zen.lerp(Color("465360"), lead * 0.9)
	var fog_c := hor.lerp(mid, 0.50)
	var begin := lerpf(40.0, 3.0, fog)  # чуть раньше, чем прежде: сразу за последними моделями. Ближе нельзя, даль бледнеет
	var end := lerpf([330.0, 460.0, 620.0][clampi(G.opt.get("quality", 1), 0, 2)], 80.0, fog)
	var thick := lerpf(0.90, 1.0, maxf(fog, over * 0.6))
	if dive.amount > 0.0:
		var sunk := clampf((dive.level - G.player.camera.global_position.y) / 16.0, 0.0, 1.0)
		var sea_c := Color("48aeb4").lerp(Color("1f6488"), sunk).lerp(Color("0c2440"), night)
		fog_c = fog_c.lerp(sea_c, dive.amount)
		begin = lerpf(begin, 0.5, dive.amount)
		end = lerpf(end, 34.0, sqrt(dive.amount))
		thick = lerpf(thick, 1.0, dive.amount)
		sun *= Vector3.ONE.lerp(Vector3(0.62, 0.92, 0.94) * (1.0 - 0.45 * sunk), dive.amount)
		cam_low = dive.amount
	elif G.player and G.player.deep > 3.0:
		var k := clampf((G.player.deep - 3.0) / 6.0, 0.0, 1.0)
		_cave = lerpf(_cave, k * G.player.closed_in, 0.25)
		_shut = lerpf(_shut, G.player.closed_in, 0.25)
		k *= _shut * (0.45 + 0.55 * _cave)  # темнеет от свода над головой, а не от глубины: в открытую яму светит небо
		shade = shade.lerp(Vector3(0.050, 0.052, 0.064), k)
		fog_c = fog_c.lerp(Color("121018"), _cave)
		# Темнота сгущается раньше, чем кончается загруженная земля (32 м): иначе дальний свод обрывается ровным пятном.
		# Мешают доли, а не метры: пещера почти никогда не закрыта наглухо, и от дневных сотен метров осталось бы полсотни.
		var shut := clampf(_cave / 0.85, 0.0, 1.0)
		begin = lerpf(begin, 14.0, shut)  # дальше света факела
		end = 1.0 / lerpf(1.0 / end, 1.0 / 28.0, shut)
		thick = lerpf(thick, 1.0, shut)
		sun *= 1.0 - _cave
		cam_low = _cave
	else:
		_cave = 0.0
		_shut = 0.0
	_amb = Vector4(shade.x, shade.y, shade.z, _amb.w)
	_room = clampf(1.06 - (shade.y + sun.y * 0.7) * 1.15, 0.18, 1.0)
	sun += Vector3.ONE * _flash * 1.5
	RenderingServer.global_shader_parameter_set("sun_light", Vector4(sun.x, sun.y, sun.z, 0.0))
	# То же, уже умноженное на краски образца: одно на весь кадр незачем перемножать каждой вершине, см. fill_at и beam_at в toon.
	RenderingServer.global_shader_parameter_set("low_a", Vector4(shade.x * 0.342, shade.y * 0.243, shade.z * 0.111, 0.0))
	RenderingServer.global_shader_parameter_set("low_d", Vector4(shade.x * 0.135, shade.y * 0.482, shade.z * 0.631, 0.0))
	RenderingServer.global_shader_parameter_set("day_key", Vector4(sun.x * 1.58, sun.y * 1.32, sun.z * 1.50, 0.0))
	var fl := fog_c.srgb_to_linear()
	haze = Vector2(begin, end)
	RenderingServer.global_shader_parameter_set("fog_tint", Vector4(fl.r, fl.g, fl.b, begin))
	RenderingServer.global_shader_parameter_set("fog_span", Vector4(1.0 / maxf(end - begin, 1.0), thick, 0.0, 0.0))
	_mat.set_shader_parameter("hor", hor)
	_mat.set_shader_parameter("mid", mid)
	_mat.set_shader_parameter("zen", zen)
	_mat.set_shader_parameter("cl_lit", Color("ffffff").lerp(Color("ffe0b4"), low * 0.8).lerp(Color("c4ced6"), over * 0.8).lerp(Color("7d8891"), lead * 0.95).lerp(Color("5a6b9c"), night))
	_mat.set_shader_parameter("cl_dark", Color("c6c2ea").lerp(Color("e39a86"), low * 0.7).lerp(Color("8898a6"), over * 0.8).lerp(Color("48545f"), lead * 0.95).lerp(Color("2a386c"), night))
	_mat.set_shader_parameter("sun_col", (Color("7088c0") if moon else Color("ffd68a").lerp(Color("ff9a50"), low)) * (1.0 - over * 0.8))
	_mat.set_shader_parameter("disc_dir", dir)
	# Звёзды - когда солнца на небе уже нет: его диск держим над краем земли до самой смены луной, и при нём они горели на закате.
	_mat.set_shader_parameter("stars", smoothstep(MOON, 0.97, night) * (1.0 - over))
	_mat.set_shader_parameter("moon", 1.0 if moon else 0.0)
	_mat.set_shader_parameter("cover", lerpf(0.42, 1.05, over))
	_mat.set_shader_parameter("hide", cam_low)
	var void_c := Color("9fc6cf").lerp(fog_c, maxf(maxf(cam_low, night), clampf(_cave / 0.85, 0.0, 1.0)))  # за краем нарисованного - дымка этого часа: в пещере и ночью щель на стыке не светится днём
	if not _env.background_color.is_equal_approx(void_c):
		_env.background_color = void_c
	_mat.set_shader_parameter("fog_col", fog_c)
	gloom = clampf(night * 0.9 + over * 0.3, 0.0, 1.0)
	var lamp := shade * 1.3 + sun * 0.5
	RenderingServer.global_shader_parameter_set("lamp", Vector4(minf(1.0, lamp.x), minf(1.0, lamp.y), minf(1.0, lamp.z), 1.0))
	var au := autumn()
	RenderingServer.global_shader_parameter_set("season_a", Vector4(1.0 if season() in [1, 2] else 0.0, 0.42, 0.14, au))  # x - поспели ли яблоки, см. FloraDefs
	G.snow(snow_cover >= 0.01)
	RenderingServer.global_shader_parameter_set("season_b", Vector4(snow_cover, bare(), wind, night))
	Fx.light(1.0 - night, _cave)
	RenderingServer.global_shader_parameter_set("sun_dir", Vector4(dir.x, dir.y, dir.z, (1.0 - over) * (0.35 if moon else 1.0)))
	RenderingServer.global_shader_parameter_set("sky_low", hor.lerp(mid, 0.4))
	G.water.tint(sun, shade, Vector4(dir.x, dir.y, dir.z, (1.0 - over) * (0.35 if moon else 1.0)), hor.lerp(mid, 0.4), Vector4(fl.r, fl.g, fl.b, begin), Vector2(1.0 / maxf(end - begin, 1.0), thick), Vector3(lamp.x, lamp.y, lamp.z).min(Vector3.ONE))
	var gr: float = [0.0, 20.0, 30.0, 38.0][clampi(G.opt.get("grass", 1), 0, 3)] * Options.grass_fit
	_wide = Vector2(gr, h)


## Промотать время (сон): погода за это время сменяется сколько положено, и просыпаешься уже в новой.
func skip(hours: float) -> void:
	var d := hours / 24.0
	var was := season()
	time += d
	for i in 40:
		if time <= _next_weather:
			break
		_pick_weather()
	rain = _want_rain()
	fog = 1.0 if weather == "fog" else 0.35 * rain
	if season() != was:
		G.flora.refresh_season()
	snow_cover = 1.0 if temperature(G.player.global_position) < -1.0 else minf(snow_cover, 0.3)


func _want_rain() -> float:
	return {"rain": 0.6, "storm": 1.0}.get(weather, 0.0)


func save() -> Dictionary:
	return {"time": time, "weather": weather, "next": _next_weather, "dry": _dry_till, "snow": snow_cover, "ice": ice}


func restore(d: Dictionary) -> void:
	time = d.time
	weather = d.weather
	_next_weather = d.next
	_dry_till = d.get("dry", time)
	if not d.has("dry") and weather in ["rain", "storm"]:
		_next_weather = minf(_next_weather, time + 0.04)  # в прежних мирах дожди тянулись сутками
	snow_cover = d.snow
	ice = d.ice
	rain = _want_rain()
