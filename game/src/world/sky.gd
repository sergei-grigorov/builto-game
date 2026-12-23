class_name Sky3D
extends Node3D
## Время, свет, погода и сезоны. Сутки - 20 минут, сезон - 7 дней.

const DAY := 1200.0
const SEASON_DAYS := 7
const SEASONS: Array[String] = ["Весна", "Лето", "Осень", "Зима"]

var time := 0.33  # в сутках от начала мира
var speed := 1.0
var weather := "clear"
var rain := 0.0
var wind := 0.35
var fog := 0.0
var gloom := 0.0
var ice := 0.0
var night := 0.0
var snow_cover := 0.0
var _next_weather := 0.25
var _sun: DirectionalLight3D
var _env: Environment
var _mat: ShaderMaterial
var _drops: CPUParticles3D
var _flakes: CPUParticles3D
var _flash := 0.0
var _drift := 0.0
var _cave := 0.0
var _tick := 0.0
var _temp_col := {}
var _shelter := false
var _local_temp := 0.0


func _ready() -> void:
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 46.0
	_sun.directional_shadow_split_1 = 0.28
	_sun.directional_shadow_fade_start = 0.8
	_sun.shadow_bias = 0.05
	_sun.shadow_normal_bias = 1.4
	_sun.shadow_blur = 1.2
	add_child(_sun)
	_mat = G.mat("sky")
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = Sky.new()
	_env.sky.sky_material = _mat
	_env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_sky_affect = 0.0
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_white = 4.5
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.08
	_env.adjustment_contrast = 1.03
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_drops = _rainfall(false)
	_flakes = _rainfall(true)
	apply_quality()
	_apply()


func apply_quality() -> void:
	var q: int = G.opt.get("quality", 1)
	_env.glow_enabled = q > 0
	_env.glow_intensity = 0.55
	_env.glow_bloom = 0.02
	_env.glow_hdr_threshold = 1.05
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_sun.shadow_enabled = G.opt.get("shadows", true)
	_sun.directional_shadow_max_distance = [30.0, 46.0, 70.0][clampi(q, 0, 2)]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 3072][clampi(q, 0, 2)], true)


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
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := BoxMesh.new()
	m.size = Vector3(0.03, 0.03, 0.03) if snow else Vector3(0.006, 0.30, 0.006)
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


func day() -> int:
	return floori(time)


func season() -> int:
	return (day() / SEASON_DAYS) % 4


func season_part() -> float:
	return fposmod(time, SEASON_DAYS) / SEASON_DAYS


func year() -> int:
	return day() / (SEASON_DAYS * 4) + 1


func date_text() -> String:
	return "%s, день %d, год %d" % [SEASONS[season()], day() % SEASON_DAYS + 1, year()]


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


func _pick_weather() -> void:
	var c: Dictionary = G.world.column(G.player.global_position.x, G.player.global_position.z) if G.player else {"moist": 0.0, "temp": 0.0}
	var wet := 0.30 + float(c.moist) * 0.28 + (0.10 if season() == 2 else 0.0)
	var r := G.rng.randf()
	if r < wet * 0.30:
		weather = "storm"
	elif r < wet:
		weather = "rain"
	elif r < wet + 0.10:
		weather = "fog"
	elif r < wet + 0.32:
		weather = "clouds"
	else:
		weather = "clear"
	_next_weather = time + G.rng.randf_range(0.12, 0.40)


func set_weather(w: String, days := 0.3) -> void:
	weather = w
	_next_weather = time + days


func _process(dt: float) -> void:
	if G.world == null or G.player == null:
		return
	if G.player.active:
		time += dt / DAY * speed
	if time > _next_weather:
		_pick_weather()
	var want_rain: float = {"rain": 0.6, "storm": 1.0}.get(weather, 0.0)
	var want_wind: float = {"clear": 0.3, "clouds": 0.5, "rain": 0.8, "storm": 2.2, "fog": 0.1}[weather]
	rain = move_toward(rain, want_rain, dt * 0.05 * speed)
	wind = move_toward(wind, want_wind, dt * 0.08 * speed)
	fog = move_toward(fog, 1.0 if weather == "fog" else 0.35 * rain, dt * 0.04 * speed)
	G.water.amp = move_toward(G.water.amp, 0.14 + wind * 0.62, dt * 0.05 * speed)
	_flash = maxf(0.0, _flash - dt * 3.0)
	_drift += dt * (0.004 + wind * 0.006)
	_mat.set_shader_parameter("drift", fmod(_drift, 13.0))
	if weather == "storm" and rain > 0.7 and G.rng.randf() < dt * 0.07:
		_lightning()
	_tick -= dt
	if _tick < 0.0:
		_tick = 0.2
		_local_temp = temperature(G.player.global_position)
		var cold := _local_temp < 0.5
		snow_cover = move_toward(snow_cover, 1.0 if cold and (rain > 0.1 or season() == 3 or _local_temp < -4.0) else (0.0 if _local_temp > 1.5 else snow_cover), 0.2 * 0.02 * speed)
		ice = move_toward(ice, 1.0 if _local_temp < -7.0 else 0.0, 0.2 * 0.012 * speed)
		var head := G.player.global_position + Vector3(0, 1.8, 0)
		_shelter = not G.ray(head, head + Vector3(0, 14, 0), G.LAYER_BUILD | G.LAYER_TERRAIN | G.LAYER_VEHICLE).is_empty()
		_drops.emitting = rain > 0.08 and not cold and not _shelter
		_flakes.emitting = rain > 0.08 and cold and not _shelter
		_apply()
	var cam := G.player.camera.global_position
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
	var moon := night > 0.55
	if moon:
		var ms := fposmod(h - 13.0 - 12.0 + 12.0, 24.0) - 12.0
		dir = Vector3(sin(ms * 0.2), 0.75, -0.55).normalized()
	dir = dir.normalized()
	_sun.look_at_from_position(dir, Vector3.ZERO, Vector3.UP)
	var low := clampf(1.0 - elev / 26.0, 0.0, 1.0)  # золотой час
	var over := clampf(rain * 0.9 + (0.55 if weather == "clouds" else 0.0) + fog * 0.4, 0.0, 1.0)
	var sun_c := Color("fff0d2").lerp(Color("ff9e58"), low)
	var w := 1.0 if season() == 3 else 0.0
	if moon:
		_sun.light_color = Color("9fb8ff")
		_sun.light_energy = 0.42 * (1.0 - over * 0.7)
	else:
		_sun.light_color = sun_c.lerp(Color("dfe6ee"), over * 0.7)
		_sun.light_energy = lerpf(2.5 - w * 0.55, 0.0, smoothstep(6.0, -3.0, elev)) * (1.0 - over * 0.72)
	_sun.light_energy += _flash * 3.0
	var amb := Color("b4c4d0").lerp(Color("f0b48a"), low * 0.35).lerp(Color("8a97a4"), over * 0.5).lerp(Color("5872a8"), night)
	_env.ambient_light_color = amb
	_env.ambient_light_energy = lerpf(0.72, 0.36, night) + _flash
	var hor := Color("cfe2ea").lerp(Color("f7c890"), low * 0.9).lerp(Color("a3adb5"), over * 0.85).lerp(Color("33426a"), night)
	var mid := Color("7db6dc").lerp(Color("a9b8d0"), low * 0.5).lerp(Color("8b98a3"), over * 0.85).lerp(Color("172647"), night)
	var zen := Color("2f78b8").lerp(Color("456fa8"), low * 0.6).lerp(Color("6f7d89"), over * 0.85).lerp(Color("0a1230"), night)
	_mat.set_shader_parameter("hor", hor)
	_mat.set_shader_parameter("mid", mid)
	_mat.set_shader_parameter("zen", zen)
	_mat.set_shader_parameter("cl_lit", Color("fff6e4").lerp(Color("ffc79a"), low * 0.8).lerp(Color("aab2ba"), over * 0.8).lerp(Color("4a597f"), night))
	_mat.set_shader_parameter("cl_dark", Color("aab8cc").lerp(Color("c08a86"), low * 0.6).lerp(Color("6e7780"), over * 0.8).lerp(Color("222f54"), night))
	_mat.set_shader_parameter("sun_col", _sun.light_color)
	_mat.set_shader_parameter("sun_dir", dir)
	_mat.set_shader_parameter("stars", night * (1.0 - over))
	_mat.set_shader_parameter("moon", 1.0 if moon else 0.0)
	_mat.set_shader_parameter("cover", lerpf(0.55, 0.30, over))
	gloom = clampf(night * 0.9 + over * 0.3, 0.0, 1.0)
	_env.fog_light_color = hor.lerp(mid, 0.35)
	_env.fog_depth_begin = lerpf(14.0, 2.0, fog)
	var far: float = [330.0, 460.0, 620.0][clampi(G.opt.get("quality", 1), 0, 2)]
	_env.fog_depth_end = lerpf(far, 80.0, fog)
	_env.fog_depth_curve = 0.75
	_env.fog_density = lerpf(0.86, 1.0, maxf(fog, over * 0.6))
	_env.fog_sun_scatter = 0.12 * (1.0 - night)
	if G.player and G.player.underwater:
		_env.fog_light_color = Color("2a6a78").lerp(Color("081a28"), night)
		_env.fog_depth_begin = 0.5
		_env.fog_depth_end = 26.0
		_env.fog_density = 1.0
	elif G.player and G.player.deep > 3.0:
		var k := clampf((G.player.deep - 3.0) / 6.0, 0.0, 1.0)
		_cave = lerpf(_cave, k * G.player.closed_in, 0.25)
		k *= 0.45 + 0.55 * _cave
		_env.ambient_light_energy = lerpf(_env.ambient_light_energy, 0.07, k)
		_env.ambient_light_color = amb.lerp(Color("8f98a8"), k)
		_env.fog_light_color = _env.fog_light_color.lerp(Color("0b0b0e"), _cave)
		_env.fog_depth_end = lerpf(_env.fog_depth_end, 30.0, _cave)
		_env.fog_sky_affect = _cave
		_env.fog_density = lerpf(_env.fog_density, 1.0, _cave)
		_sun.light_energy *= 1.0 - _cave
	else:
		_cave = 0.0
		_env.fog_sky_affect = 0.0
	var au := autumn()
	RenderingServer.global_shader_parameter_set("season_a", Vector4(0.80, 0.42, 0.14, au))
	RenderingServer.global_shader_parameter_set("season_b", Vector4(snow_cover, bare(), wind, night))
	RenderingServer.global_shader_parameter_set("sun_dir", Vector4(dir.x, dir.y, dir.z, (1.0 - over) * (0.35 if moon else 1.0)))
	RenderingServer.global_shader_parameter_set("sky_low", hor.lerp(mid, 0.4))
	var gr: float = [0.0, 20.0, 34.0, 38.0][clampi(G.opt.get("grass", 1), 0, 3)]
	if G.player:
		var pp := G.player.global_position
		RenderingServer.global_shader_parameter_set("wide", Vector4(pp.x, gr, pp.z, h))


## Промотать время (сон).
func skip(hours: float) -> void:
	var d := hours / 24.0
	var was := season()
	time += d
	if time > _next_weather:
		_pick_weather()
	if season() != was:
		G.flora.refresh_season()
	snow_cover = 1.0 if temperature(G.player.global_position) < -1.0 else minf(snow_cover, 0.3)


func save() -> Dictionary:
	return {"time": time, "weather": weather, "next": _next_weather, "snow": snow_cover, "ice": ice}


func restore(d: Dictionary) -> void:
	time = d.time
	weather = d.weather
	_next_weather = d.next
	snow_cover = d.snow
	ice = d.ice
	rain = 0.6 if weather == "rain" else 1.0 if weather == "storm" else 0.0
