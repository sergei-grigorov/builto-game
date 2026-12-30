class_name Snd
extends Node
## Звуки: точечные в мире, интерфейс, голоса жителей, фоновые петли и музыка.
## У большинства звуков несколько записей - step_wood1, step_wood2… Просят звук без номера, а запись каждый раз другая.

const MOST := 30  # больше голосов сразу ухо не разберёт, а телефон тратит на них кадр
const VOICES: Dictionary = {"man": ["m1", "m2", "m3", "m4"], "woman": ["f1", "f2", "f3"], "kid": ["k1", "k2"]}
## Кто поёт днём и кто подаёт голос ночью в этих землях: [звук, как часто среди прочих, громкость].
const DAY: Dictionary = {
	0: [["gull", 1, -7.0]], 1: [["gull", 1, -7.0]],
	2: [["bird", 6, -8.0], ["dove", 1, -10.0]],
	3: [["bird", 7, -8.0], ["wings", 1, -13.0], ["woodpecker", 1, -11.0], ["cuckoo", 1, -11.0], ["dove", 1, -10.0], ["crow", 1, -11.0]],
	4: [["bird", 4, -9.0], ["woodpecker", 2, -10.0], ["crow", 2, -10.0]],
	7: [["bird", 2, -11.0], ["dove", 1, -10.0]],
	8: [["bird", 5, -8.0], ["monkey", 1, -14.0]],
	9: [["crow", 1, -12.0]],
	10: [["bird", 3, -10.0], ["duck", 2, -11.0], ["frog", 2, -11.0]],
}
const NIGHT: Dictionary = {
	3: [["owl", 3, -10.0], ["howl", 1, -17.0]], 4: [["owl", 2, -10.0], ["howl", 2, -15.0]], 5: [["howl", 1, -15.0]],
	2: [["owl", 1, -12.0]], 8: [["frog", 3, -10.0], ["owl", 1, -12.0]], 10: [["frog", 6, -8.0], ["owl", 1, -12.0]],
}

var _cache: Dictionary = {}
var _many: Dictionary = {}  # имя без номера -> все его записи
var _last: Dictionary = {}
var _live := 0
var _side := 0
var _wet := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])  # вода вокруг: 1 - стоячая и море, 2 - река
var _loops: Dictionary = {}
var _music: AudioStreamPlayer
var _music_wait := 25.0
var _tick := 0.0
var _bird := 6.0
var _folk := 4.0
var _cock := 0.0


func _ready() -> void:
	# Шины Music и World лежат в default_bus_layout.tres: движок берёт их под своим замком ещё до первого кадра. Заводить их здесь нельзя:
	# add_bus дописывает общий список без замка, пока звуковой поток по нему идёт, и тот писал бы в уже отпущенную память.
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	apply_volume()
	for f in ResourceLoader.list_directory("res://assets/audio/"):
		if f.ends_with(".ogg"):
			var n := f.get_basename()
			var base := n.rstrip("0123456789")
			_many[base] = _many.get(base, []) + [n]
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


## Громкость из настроек. Шины общие и для меню: там щёлкают кнопки, а самого узла звуков ещё нет.
static func apply_volume() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, G.opt.get("music", 0.6))))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("World"), linear_to_db(maxf(0.0001, G.opt.get("sound", 0.9))))


## Запись по имени. Имя без номера - любая из записей, но не та же, что в прошлый раз.
func stream(n: String) -> AudioStream:
	if _many.has(n):
		var all: Array = _many[n]
		var i := randi() % all.size()
		if all.size() > 1 and i == _last.get(n, -1):
			i = (i + 1) % all.size()
		_last[n] = i
		n = all[i]
	if not _cache.has(n):
		var p := "res://assets/audio/%s.ogg" % n
		var since := Laps.open()
		_cache[n] = load(p) if ResourceLoader.exists(p) else null
		Laps.shut(&"звук: чтение записи", since)
	return _cache[n]


## Звук в точке мира.
func at(n: String, p: Vector3, db := 0.0, pitch := 0.0, delay := 0.0) -> void:
	_put(n, p, db, 1.0 + pitch + randf_range(-0.06, 0.06), delay)


func _put(n: String, p: Vector3, db: float, pitch: float, delay := 0.0) -> void:
	if G.player == null:
		return
	var d := G.player.global_position.distance_to(p)
	# Чего всё равно не услышать, того и не заводим; в большом шуме первыми пропадают тихие.
	var heard := db - 20.0 * log(maxf(1.0, d / 7.0)) / log(10.0)
	if d > 70.0 or heard < -38.0 or _live >= MOST or _live > MOST - 10 and heard < -20.0:
		return
	var s := stream(n)
	if s == null:
		return
	var again := delay <= 0.0
	var a: AudioStreamPlayer3D = _idle.pop_back() if again and not _idle.is_empty() else AudioStreamPlayer3D.new()
	a.stream = s
	a.volume_db = db
	a.unit_size = 7.0
	a.max_distance = 75.0
	a.pitch_scale = maxf(0.3, pitch)
	a.bus = "World"
	if again:
		_reuse(a)
	else:
		_start(a, delay)
	a.global_position = p
	if again:
		a.reset_physics_interpolation()


var _idle: Array[AudioStreamPlayer3D] = []  # отзвучавшие: шаги, стук глыб и щепки идут по многу раз в секунду, и заводить узел на каждый звук дорого


func _reuse(a: AudioStreamPlayer3D) -> void:
	_live += 1
	if a.get_parent() == null:
		add_child(a)
		a.finished.connect(func() -> void:
			_live -= 1
			_idle.append(a))
	a.play.call_deferred()


## Завести голос и убрать, когда отзвучит.
func _start(a: Node, delay: float) -> void:
	_live += 1
	add_child(a)
	a.finished.connect(func() -> void:
		_live -= 1
		a.queue_free())
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(a.play)
	else:
		a.play.call_deferred()


func any(base: String, _count: int, p: Vector3, db := 0.0, pitch := 0.0) -> void:
	at(base, p, db, pitch)


func ui(n: String, db := 0.0, delay := 0.0, pitch := 1.0) -> void:
	var s := stream(n)
	if s == null:
		return
	var a := AudioStreamPlayer.new()
	a.stream = s
	a.volume_db = db
	a.pitch_scale = pitch
	a.bus = "World"
	_start(a, delay)


# --- голоса и шаги


## Голос жителя: hi - окликнул, talk - рассказывает, ask - спрашивает, mm - поддакнул, laugh, sigh, cough, hurt, snore.
## Голос и его высота у каждого свои и навсегда. Слов в речи нет: это перемешанные слоги живых голосов.
func say(q: Person, what := "talk", db := 0.0, delay := 0.0) -> void:
	var s := q.seed_v
	var kind := "kid" if q.kid else "woman" if q.woman else "man"
	var tone := 0.91 + 0.18 * float((s / 7) % 100) / 100.0
	var n := what
	match what:
		"hi", "talk", "ask", "mm":
			var all: Array = VOICES[kind]
			n = "say_%s_%s" % [all[(s / 3) % all.size()], what]
		"laugh":
			n = {"kid": "laugh_k", "woman": "laugh_f", "man": "laugh_m"}[kind]
		"hurt", "sigh", "cough":
			n = what + ("_m" if kind == "man" else "_f")
			tone *= 1.25 if q.kid else 1.0
		"snore":
			tone *= 1.12 if q.woman else 1.0
	_put(n, q.global_position + Vector3(0, 1.4, 0), db, tone, delay)


## Что под ногами в этом месте: по этому слову и звучит шаг.
static func ground(p: Vector3) -> String:
	var r := G.ray(p + Vector3(0, 0.3, 0), p - Vector3(0, 0.4, 0), G.LAYER_BUILD | G.LAYER_TERRAIN)
	if not r.is_empty() and r.collider.collision_layer == G.LAYER_BUILD:
		var q := G.build.piece_at(r.collider, r.shape)
		return "wood" if q and q.stuff in ["wood", "thatch", "cloth"] else "stone"
	var l := G.world.water_level(p.x, p.z)
	if l > p.y + 0.04:
		return "water"
	var m := G.world.material(p - Vector3(0, 0.35, 0))
	match m:
		1:
			if G.sky.snow_cover > 0.5:
				return "snow"
			# В лесу и осенью под ногой прошлогодняя листва.
			var b := G.world.biome(p.x, p.z)
			return "leaves" if b == 8 or b == 3 and (G.sky.season() == 2 or fposmod(p.x * 0.13 + sin(p.z * 0.21) * 1.7, 2.0) < 0.7) else "grass"
		3:
			return "sand"
		5:
			return "gravel"
		7, 17:
			return "snow"
		19:
			return "mud"
		2, 4, 18, 21, 23:
			return "dirt"
	return "stone"


## Шаг жителя или зверя. Слышно только рядом; heavy - насколько тяжелее человека.
func step(p: Vector3, db := -20.0, heavy := 0.0) -> void:
	if G.player == null or G.player.global_position.distance_squared_to(p) > 200.0:
		return
	_put("step_" + ground(p), p, db, 1.0 - heavy + randf_range(-0.06, 0.06))


## Фоновая петля с плавной громкостью 0..1.
const FIRST: Array[String] = ["loop_forest", "loop_jungle", "loop_crickets", "loop_rain", "loop_wind", "loop_leaves", "loop_storm", "loop_cave", "loop_under", "loop_sea", "loop_river", "loop_frogs", "loop_tavern", "loop_market", "loop_harbour", "music_day", "music_calm", "music_night", "music_sea"]
var _warmed := 0


## Долгие записи читаем за дощечкой, по одной за кадр: на бегу первый шум реки или рынка стоил кадру чтения с диска.
func warm() -> void:
	if _warmed < FIRST.size():
		stream(FIRST[_warmed])
		_warmed += 1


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
		a.play(randf() * s.get_length())
		_loops[n] = [a, 0.0, vol]
	_loops[n][2] = vol


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"звук", since)


func _each_frame(dt: float) -> void:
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
	# Восемь сторон щупаем по одной за кадр: каждая - это разрез земли до дна.
	_side = (_side + 1) % 8
	var q := G.player.global_position + Vector3(cos(_side * PI / 4), 0, sin(_side * PI / 4)) * 14.0
	_wet[_side] = 0 if G.world.water_level(q.x, q.z) < -900.0 else 2 if G.world.column(q.x, q.z).river > 0.25 else 1
	if _tick < 0.0:
		_tick = 0.5
		var since := Laps.open()
		_ambient()
		Laps.shut(&"звук: петли", since)
	_bird -= dt
	if _bird < 0.0:
		_bird = randf_range(3.5, 11.0)
		_wild()
	_folk -= dt
	if _folk < 0.0:
		_folk = randf_range(1.6, 4.5)
		_people()
	_music_wait -= dt
	if _music_wait < 0.0 and not _music.playing:
		_music_wait = randf_range(70.0, 170.0)
		play_music("music_night" if G.sky.is_night() else "music_sea" if G.player.vehicle or G.world.biome(G.player.global_position.x, G.player.global_position.z) < 2 else ["music_day", "music_calm"][randi() % 2])


func play_music(n: String) -> void:
	_music.stream = stream(n)
	_music.volume_db = -9.0
	_music.play()


## Кто-то подал голос поодаль: птица днём, сова и волк ночью, капля в пещере.
func _wild() -> void:
	var o := G.player.global_position
	var p := o + Vector3(randf_range(-24, 24), 7, randf_range(-24, 24))
	if G.player.deep > 3.0:
		if not G.player.underwater:
			at("drip", o + Vector3(randf_range(-9, 9), 1.0, randf_range(-9, 9)), -10.0, -0.1)
			_bird = randf_range(1.5, 6.0)
		return
	if G.sky.rain > 0.3:
		return
	var h := G.sky.hour()
	var night := G.sky.is_night()
	var b := G.world.biome(p.x, p.z)
	if night and b in [3, 4, 5]:
		_bird *= 2.5
	if not night and G.sky.season() == 3 and b in [2, 3, 4, 7]:
		at("crow", p, -11.0)  # зимой певчих птиц нет
		_bird *= 2.0
		return
	var all: Array = (NIGHT if night else DAY).get(b, [])
	var sum := 0
	for q: Array in all:
		sum += int(q[1])
	var k := randi() % maxi(1, sum)
	for q: Array in all:
		k -= int(q[1])
		if k < 0:
			at(q[0], p, q[2] - (4.0 if h > 11.0 and h < 16.0 and q[0] == "bird" else 0.0))
			break


## Жизнь деревни: соседи переговариваются, смеются и вздыхают, спящие храпят, на рассвете кричит петух.
func _people() -> void:
	if G.folk == null:
		return
	var o := G.player.global_position
	var up: Array[Person] = []
	var down: Array[Person] = []
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and not q.is_queued_for_deletion() and (q as Person).global_position.distance_squared_to(o) < 400.0:
			(down if q.state == "sleep" else up).append(q)
	if not down.is_empty() and randf() < 0.7:
		say(down[randi() % down.size()], "snore", -15.0)
	if up.is_empty():
		return
	var h := G.sky.hour()
	if h > 4.6 and h < 8.0 and Time.get_ticks_msec() * 0.001 > _cock:
		_cock = Time.get_ticks_msec() * 0.001 + randf_range(14.0, 40.0)
		at("rooster", up[0].home + Vector3(randf_range(-12, 12), 1.0, randf_range(-12, 12)), -5.0)
	var a := up[randi() % up.size()]
	var near := up.filter(func(q: Person) -> bool: return q != a and q.global_position.distance_squared_to(a.global_position) < 14.0)
	if near.is_empty() or a._talk > 0.0:
		if randf() < 0.12:
			say(a, ["cough", "sigh"][randi() % 2], -12.0)
		return
	var b: Person = near[randi() % near.size()]
	if a.kid and b.kid:
		say(a, "laugh" if randf() < 0.5 else "talk", -6.0)
		say(b, "laugh" if randf() < 0.5 else "hi", -6.0, 0.9)
		return
	say(a, "ask" if randf() < 0.35 else "talk", -7.0)
	say(b, ["mm", "mm", "hi", "talk", "laugh"][randi() % 5], -8.0, randf_range(1.5, 2.2))


func _ambient() -> void:
	var o := G.player
	var p := o.global_position
	var sky := G.sky
	var under := clampf(o.deep / 5.0, 0.0, 1.0)
	var dive := 0.12 if o.underwater else 1.0
	var house := 0.45 if sky.sheltered() else 1.0
	var b := G.world.biome(p.x, p.z)
	var open := (1.0 - under) * house * dive
	var night := sky.is_night()
	var dry := 1.0 - sky.rain
	var warm := sky.air() > 8.0
	loop("forest", (0.36 if b in [3, 4, 9, 10] and not night and sky.season() != 3 else 0.0) * open * dry)
	loop("jungle", (0.42 if b == 8 else 0.0) * open * dry)
	loop("crickets", (0.24 if night and warm and b != 10 else 0.0) * open * dry)
	loop("rain", sky.rain * 0.7 * (1.0 - under) * dive * (0.6 if house < 1.0 else 1.0) * (0.0 if sky.air() < 0.5 else 1.0))
	loop("wind", clampf(0.06 + sky.wind * 0.20 + clampf((p.y - 40.0) / 120.0, 0.0, 0.4), 0.0, 0.8) * open)
	loop("leaves", (clampf(sky.wind * 0.30, 0.0, 0.5) if b in [3, 4, 8] else 0.0) * open)
	loop("storm", clampf(sky.wind - 1.2, 0.0, 1.0) * 0.8 * open)
	loop("cave", under * 0.42 * dive)
	loop("under", 0.7 if o.underwater else 0.0)
	var sea := 0.0
	var river := 0.0
	for i in 8:
		river += 0.125 if _wet[i] == 2 else 0.0
		sea += 0.125 if _wet[i] == 1 else 0.0
	loop("sea", minf(0.7, sea * (0.7 + G.water.amp * 0.4)) * open)
	loop("river", minf(0.5, river * 0.9) * open)
	# Лягушки поют тёплой ночью у стоячей воды, а в болоте и вечером.
	loop("frogs", (0.34 if warm and (night and (river > 0.1 or b == 10) or b == 10 and sky.hour() > 18.5) else 0.0) * open * dry)
	var pub := 0.0
	var crowd := 0.0
	var dock := 0.0
	if G.folk != null and under < 0.5:
		for q: Variant in G.folk.people:
			if not is_instance_valid(q) or q.state == "sleep":
				continue
			var d := (q as Person).global_position.distance_to(p)
			if d < 16.0:
				if q.brain is Tavern.Guest and q.state == "sit":
					pub += 1.0 - d / 16.0
				else:
					crowd += 1.0 - d / 16.0
		for v: Dictionary in G.folk.villages.values():
			if v.has("port") and v.port is Dictionary and v.port.has("root"):
				dock = maxf(dock, 1.0 - G.vec(v.port.root).distance_to(p) / 60.0)
	loop("tavern", clampf(pub * 0.10, 0.0, 0.45) * dive)
	loop("market", clampf((crowd - 3.0) * 0.05, 0.0, 0.30) * open)
	loop("harbour", clampf(maxf(dock, 0.6 if o.deck and o.deck.has_method("keeps_dry") and not o.underwater else 0.0) * 0.4, 0.0, 0.4) * open)
