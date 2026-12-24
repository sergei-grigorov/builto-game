class_name Snd
extends Node
## Звуки: точечные в мире, интерфейс, фоновые петли и музыка.

var _cache: Dictionary = {}
var _loops: Dictionary = {}
var _music: AudioStreamPlayer
var _music_wait := 25.0
var _tick := 0.0
var _bird := 6.0


func _ready() -> void:
	for b: String in ["Music", "World"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	apply_volume()
	_warm(get_instance_id())


## Читаем звуки загодя в рабочем потоке: первый удар топора или крик чайки иначе стоил бы рывка.
static func _warm(id: int) -> void:
	var names := ResourceLoader.list_directory("res://assets/audio/")
	G.job(func() -> void:
		var got := {}
		for f in names:
			if f.ends_with(".ogg"):
				got[f.get_basename()] = load("res://assets/audio/" + f)
		(func() -> void:
			var s: Variant = instance_from_id(id)
			if s != null:
				(s as Snd)._cache.merge(got)).call_deferred(), true)


func apply_volume() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, G.opt.get("music", 0.6))))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("World"), linear_to_db(maxf(0.0001, G.opt.get("sound", 0.9))))


func stream(n: String) -> AudioStream:
	if not _cache.has(n):
		var p := "res://assets/audio/%s.ogg" % n
		_cache[n] = load(p) if ResourceLoader.exists(p) else null
	return _cache[n]


## Звук в точке мира.
func at(n: String, p: Vector3, db := 0.0, pitch := 0.0, delay := 0.0) -> void:
	var s := stream(n)
	if s == null or G.player == null or G.player.global_position.distance_to(p) > 70.0:
		return
	var a := AudioStreamPlayer3D.new()
	a.stream = s
	a.volume_db = db
	a.unit_size = 7.0
	a.max_distance = 75.0
	a.pitch_scale = maxf(0.3, 1.0 + pitch + randf_range(-0.07, 0.07))
	a.bus = "World"
	add_child(a)
	a.global_position = p
	a.finished.connect(a.queue_free)
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(a.play)
	else:
		a.play()


func any(base: String, count: int, p: Vector3, db := 0.0, pitch := 0.0) -> void:
	at(base + str(1 + randi() % count), p, db, pitch)


func ui(n: String, db := 0.0, delay := 0.0, pitch := 1.0) -> void:
	var s := stream(n)
	if s == null:
		return
	var a := AudioStreamPlayer.new()
	a.stream = s
	a.volume_db = db
	a.pitch_scale = pitch
	a.bus = "World"
	add_child(a)
	a.finished.connect(a.queue_free)
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(a.play)
	else:
		a.play()


## Фоновая петля с плавной громкостью 0..1.
func loop(n: String, vol: float) -> void:
	if not _loops.has(n):
		if vol <= 0.01:
			return
		var s := stream("loop_" + n)
		if s == null:
			return
		(s as AudioStreamOggVorbis).loop = true
		var a := AudioStreamPlayer.new()
		a.stream = s
		a.volume_db = -60.0
		a.bus = "World"
		add_child(a)
		a.play()
		_loops[n] = [a, 0.0, vol]
	_loops[n][2] = vol


func _process(dt: float) -> void:
	for n: String in _loops.keys():
		var q: Array = _loops[n]
		q[1] = move_toward(q[1], q[2], dt * 0.6)
		(q[0] as AudioStreamPlayer).volume_db = linear_to_db(maxf(0.0005, q[1]))
		if q[1] <= 0.001 and q[2] <= 0.01:
			q[0].queue_free()
			_loops.erase(n)
	if G.player == null or not G.player.active or G.sky == null:
		return
	_tick -= dt
	if _tick < 0.0:
		_tick = 0.5
		_ambient()
	_bird -= dt
	if _bird < 0.0:
		_bird = randf_range(4.0, 14.0)
		var night := G.sky.is_night()
		if G.player.deep < 3.0 and G.sky.rain < 0.3 and not night and G.sky.season() != 3:
			var p := G.player.global_position + Vector3(randf_range(-22, 22), 7, randf_range(-22, 22))
			var b := G.world.biome(p.x, p.z)
			if b in [2, 3, 4, 8, 10]:
				at("bird%d" % (1 + randi() % 4), p, -8.0)
			elif b in [0, 1]:
				at("gull", p, -9.0)
	_music_wait -= dt
	if _music_wait < 0.0 and not _music.playing:
		_music_wait = randf_range(70.0, 170.0)
		play_music("music_night" if G.sky.is_night() else "music_sea" if G.player.vehicle or G.world.biome(G.player.global_position.x, G.player.global_position.z) < 2 else ["music_day", "music_calm"][randi() % 2])


func play_music(n: String) -> void:
	_music.stream = stream(n)
	_music.volume_db = -9.0
	_music.play()


func _ambient() -> void:
	var p := G.player.global_position
	var under := clampf(G.player.deep / 5.0, 0.0, 1.0)
	var house := 0.45 if G.sky.sheltered() else 1.0
	var b := G.world.biome(p.x, p.z)
	var open := (1.0 - under) * house
	var night := G.sky.is_night()
	loop("forest", (0.42 if b in [3, 4, 8, 10] and not night and G.sky.season() != 3 else 0.0) * open * (1.0 - G.sky.rain))
	loop("crickets", (0.30 if night and G.sky.air() > 8.0 else 0.0) * open * (1.0 - G.sky.rain))
	loop("rain", G.sky.rain * 0.7 * (1.0 - under) * (0.6 if house < 1.0 else 1.0) * (0.0 if G.sky.air() < 0.5 else 1.0))
	loop("wind", clampf(0.06 + G.sky.wind * 0.20 + clampf((p.y - 40.0) / 120.0, 0.0, 0.4), 0.0, 0.8) * open)
	loop("storm", clampf(G.sky.wind - 1.2, 0.0, 1.0) * 0.7 * open)
	var sea := 0.0
	var river := 0.0
	for i in 8:
		var q := p + Vector3(cos(i * PI / 4), 0, sin(i * PI / 4)) * 14.0
		var l := G.world.water_level(q.x, q.z)
		if l > -900.0:
			if G.world.column(q.x, q.z).river > 0.25:
				river += 0.125
			else:
				sea += 0.125
	loop("sea", minf(0.7, sea * (0.7 + G.water.amp * 0.4)) * open)
	loop("river", minf(0.5, river * 0.9) * open)
