extends RefCounted
## Рывки от падений: дерево рубят и валят, свод рушится на глыбы в 10, 25 и 50 м от игрока. Против покоя на том же месте: средний кадр, девять
## из десяти, худшие, и сколько в них долгих. Буквы: t - дерево, c - свод, r - дерево и свод в 25 м, пока игрок бежит туда и обратно, h - россыпь (Spill): каждая вещь легла на землю, не в неё и не над ней, попала в запись, а подошли - стала настоящей на том же месте; с ключом -d (к вводу «yes c») ещё и кто сколько съел, по
## функциям: разбирает tests/towncost.py. Мерить без экрана: считаем время самого главного потока, без работы за рабочих, см. Mill._step.
## Телефон медленнее в 3-5 раз, поэтому порог здесь - 3 мс сверх обычного кадра.

const MOST := 3.0  # мс сверх девяти из десяти в покое
const FAR: Array[float] = [10.0, 25.0, 50.0]

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "tcrh"
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.3
	G.sky.time = floorf(G.sky.time) + 1.45
	Engine.max_fps = 60
	Engine.max_physics_steps_per_frame = 8
	await t.sec(12.0)
	for k: String in only:
		await call("_" + k)


## Стоит первым или последним в шаге физики или последним в кадре и отмечает, чем главный поток занят между скриптами.
class Edge:
	extends Node
	var beat: Beat
	var what := ""

	func _physics_process(_dt: float) -> void:
		beat.mark("скрипты шага" if what == "конец шага" else "тела движка" if beat.stepped else "между кадрами: удары, таймеры, удаление, отрисовка")
		beat.stepped = true
		if what == "конец шага":
			beat.mark.call_deferred("отложенное шага")  # очередь отложенного движок разбирает до тел, и эта отметка в ней последняя

	func _process(_dt: float) -> void:
		beat.mark("скрипты кадра")


## Кадры подряд, пока идёт событие: мс каждого.
class Beat:
	extends Node
	var ms: Array[float] = []
	var did: Array[String] = []  # что случилось за этот кадр
	var _had := {}
	var _was := 0
	var _lone := 0
	var parts: Array = []  # части каждого кадра, см. Laps
	var where: Array = []  # на что ушёл кадр, считая и движок: {где -> мкс}
	var stepped := false  # в этом кадре уже был шаг физики
	var _now := {}
	var _at := 0
	var _at_lone := 0

	## Работа за рабочих сюда не идёт: на телефоне её в главном потоке нет, см. Mill._step.
	func mark(name: String) -> void:
		var c := BuiltoStructure.cpu_time()
		_now[name] = int(_now.get(name, 0)) + c - _at - (Mill.lone - _at_lone)
		_at = c
		_at_lone = Mill.lone

	## Шаг кончился, скрипты кадра ещё не начались: отложенное кадра разбирают сразу после этого.
	func _begun() -> void:
		mark("тела движка" if stepped else "между кадрами: удары, таймеры, удаление, отрисовка")

	func _edge(name: String, last: bool, phys: bool) -> void:
		var e := Edge.new()
		e.beat = self
		e.what = name
		add_child(e)
		e.process_priority = 100000 if last else -100000
		e.process_physics_priority = 100000 if last else -100000
		e.set_physics_process(phys)
		e.set_process(not phys)

	func _ready() -> void:
		process_priority = -100000
		_at = BuiltoStructure.cpu_time()
		_edge("начало шага", false, true)
		_edge("конец шага", true, true)
		_edge("конец кадра", true, false)
		get_tree().process_frame.connect(_begun)
		_was = BuiltoStructure.cpu_time()
		_lone = Mill.lone
		_at_lone = _lone

	func _process(_dt: float) -> void:
		mark("отложенное кадра")
		where.append(_now)
		_now = {}
		stepped = false
		var now := BuiltoStructure.cpu_time()
		ms.append((now - _was - (Mill.lone - _lone)) / 1000.0)
		_was = now
		_lone = Mill.lone
		did.append(_news())
		parts.append(Laps.take())
		_was = BuiltoStructure.cpu_time()  # сам осмотр в счёт не идёт
		_at = _was
		_at_lone = Mill.lone

	## Чем этот кадр отличается от прошлого.
	func _news() -> String:
		var now := {"вещей": G.loose.get_child_count(), "очередь вещей": G.loose._soon.size(), "россыпь": G.loose.spill._bits.size(), "дел после обвала": G.terrain._after.size(), "земля в работе": G.terrain._running, "частиц": G.game.get_child_count(), "вещей в движении": G.loose.get_children().filter(func(c: Node) -> bool: return c is LooseItem and not (c as LooseItem).freeze and not (c as LooseItem).sleeping).size(), "шагов": Engine.get_physics_frames() - int(_had.get("шаг", 0))}
		var out: Array[String] = []
		for k: String in now:
			if k == "шагов":
				out.append("шагов %d" % now[k])
			elif k == "вещей в движении":
				out.append("%s %d" % [k, now[k]])
			elif now[k] != _had.get(k, now[k]):
				out.append("%s %d -> %d" % [k, _had[k], now[k]])
		_had = now
		_had["шаг"] = Engine.get_physics_frames()
		return ", ".join(out)


## Снять кадры, пока идёт what. Отдаёт [средний, девять из десяти, худшие три].
func _watch(name: String, what: Callable) -> Array:
	var dbg := EngineDebugger.is_active()
	var from := [Engine.get_process_frames(), Engine.get_physics_frames(), BuiltoStructure.cpu_time(), Mill.lone]
	if dbg:
		EngineDebugger.profiler_enable("scripts", true)
	var b := Beat.new()
	var laps := Laps.on
	Laps.on = true  # и в покое, и в деле: цена засечек с обеих сторон одна
	Laps.take()
	T.add_child(b)
	await what.call()
	Laps.on = laps
	var ms := b.ms.slice(1)
	var did := b.did.slice(1)
	var order := range(ms.size())
	order.sort_custom(func(x: int, y: int) -> bool: return ms[x] > ms[y])
	for i: int in order.slice(0, 4):
		var of: Dictionary = b.parts[i + 1][0]
		var most := of.keys().filter(func(k: StringName) -> bool: return of[k] >= 200)
		most.sort_custom(func(x: StringName, y: StringName) -> bool: return of[x] > of[y])
		var made_: Dictionary = b.parts[i + 1][1]
		var spots: Dictionary = b.where[i + 1]
		print("    долгий кадр %s: %d-й, %.1f мс; %s; где: %s; завели: %s; части: %s" % [name, i, ms[i], did[i], ", ".join(spots.keys().map(func(k: String) -> String: return "%s %.1f" % [k, spots[k] / 1000.0])), made_, ", ".join(most.slice(0, 8).map(func(k: StringName) -> String: return "%s %.1f" % [k, of[k] / 1000.0]))])
	b.queue_free()
	if dbg:
		print("ПРОФИЛЬ %s: кадров %d, шагов %d, главный поток %.0f мс, из них за рабочих %.0f мс" % [name, Engine.get_process_frames() - int(from[0]), Engine.get_physics_frames() - int(from[1]), (BuiltoStructure.cpu_time() - int(from[2])) / 1000.0, (Mill.lone - int(from[3])) / 1000.0])
		EngineDebugger.profiler_enable("scripts", false)
		print("КОНЕЦ ПРОФИЛЯ")
	var sum := {}
	for w: Dictionary in b.where.slice(1):
		for k: String in w:
			sum[k] = float(sum.get(k, 0.0)) + w[k] / 1000.0 / maxi(1, ms.size())
	print("ГДЕ %s, в среднем мс: %s" % [name, ", ".join(sum.keys().map(func(k: String) -> String: return "%s %.2f" % [k, sum[k]]))])
	ms.sort()
	var mean: float = ms.reduce(func(x: float, y: float) -> float: return x + y, 0.0) / maxi(1, ms.size())
	var out := [mean, ms[int(ms.size() * 0.9)], ms[-1], ms[-2], ms[-3]]
	print("КАДРЫ %s: %d, средний %.2f, девять из десяти %.2f, худшие %.1f %.1f %.1f" % ([name, ms.size()] + out))
	return out


var _on_run := false


## Обвал и дерево, пока игрок бежит мимо, туда и обратно. Покой здесь - тот же бег без них.
func _r() -> void:
	_on_run = true
	var j := Jog.start()
	await _t()
	await _c()
	j.stop()
	_on_run = false


func _fars() -> Array[float]:
	var one: Array[float] = [25.0]
	return one if _on_run else FAR


func _judge(name: String, calm: Array, got: Array) -> void:
	T.ok(got[2] < maxf(calm[1], calm[2]) + MOST or EngineDebugger.is_active(), "%s: худший кадр %.1f мс, в покое худший %.1f" % [name, got[2], calm[2]])
	T.ok(got[0] < calm[0] * 1.35 + 0.3 or EngineDebugger.is_active(), "%s: в среднем %.2f мс против %.2f" % [name, got[0], calm[0]])


## Ближайшее к нужному расстоянию большое дерево.
func _tree(far: float) -> Dictionary:
	var me := G.player.global_position
	var best := {}
	var bd := 8.0
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t != "tree" or float(d.len) <= 0.0 or it.get("young", false) or G.flora.gone.has(it.id):
				continue
			var off := absf(G.flat(it.p).distance_to(G.flat(me)) - far)
			if off < bd:
				bd = off
				best = it
	return best


func _t() -> void:
	for far in _fars():
		var it := _tree(far)
		if it.is_empty():
			T.ok(false, "дерево в %.0f м нашлось" % far)
			continue
		var d := (it.p as Vector3) - G.player.global_position
		if not _on_run:
			G.player.yaw = atan2(-d.x, -d.z)
		await T.sec(3.0)
		var name := ("на бегу, " if _on_run else "") + "дерево %.0f м" % far
		var calm := await _watch(name + ", покой", func() -> void: await T.sec(20.0 if _on_run else 4.0))
		var from: Vector3 = it.p + Vector3(1.2, 0, 0.3)
		var chop := await _watch(name + ", рубят", func() -> void:
			for i in 60:
				if G.flora.chop(it, from, 2.3, true) <= 0.0:
					break
				await T.sec(0.3))
		T.ok(G.flora.falling(), name + ": пошло")
		var fall := await _watch(name + ", падает", func() -> void:
			await T.till(func() -> bool: return not G.flora.falling(), 12.0)
			await T.sec(1.5))
		T.ok(G.flora.gone.has(it.id) or not G.flora.planted.has(it.id), name + ": упало")
		T.ok(G.flora.stumps.has(it.id) and G.flora.stumps[it.id].has("mesh"), name + ": пень со срезом")
		_judge(name + ", рубят", calm, chop)
		_judge(name + ", падает", calm, fall)


func _c() -> void:
	var m := 0
	while m < 40 and BuiltoWorld.material_hardness(m) < 0.35:
		m += 1
	var o := G.player.global_position
	for i in _fars().size():
		var far := _fars()[i]
		var a := 0.9 + i * 2.1
		var p := o + Vector3(cos(a), 0, sin(a)) * far
		var y := G.world.top(p.x, p.z) - 11.0
		for j in 6:
			G.terrain.dig(Vector3(p.x + (j - 2.5) * 0.9, y, p.z), 2.0, 0.98)
		await T.sec(6.0)
		var name := ("на бегу, " if _on_run else "") + "свод %.0f м" % far
		var calm := await _watch(name + ", покой", func() -> void: await T.sec(20.0 if _on_run else 4.0))
		var had := {}
		for b: Node in _rocks():
			had[b.get_instance_id()] = true
		var seen := {}
		var got := await _watch(name + ", рушится", func() -> void:
			G.player.collapse(Vector3(p.x, y + 1.9, p.z), 5.0, y - 1.9, m)
			for s in 8:
				await T.sec(0.5)
				for b: Node in _rocks():
					if not had.has(b.get_instance_id()):
						seen[b.get_instance_id()] = true
				_state(s))
		T.ok(seen.size() >= 3 or far > Loose.FAR - 8.0, "%s: глыб %d" % [name, seen.size()])
		_judge(name + ", рушится", calm, got)


func _h() -> void:
	var S: Spill = G.loose.spill
	var o := G.player.global_position
	var p: Vector3 = T.ground(o.x + 20.0, o.z)
	var ids := ["stone", "stick", "bark", "firewood"]
	# От прежних обвалов за двадцать пять метров отсюда осталась своя россыпь: к ней здесь не подходят, и вещами она не станет.
	var old := S._bits.duplicate()
	var before := S.count()
	for i in 60:
		G.loose.later({"id": ids[i % 4], "n": 1}, p + Vector3(G.rng.randf_range(-1.2, 1.2), 2.0 + i * 0.03, G.rng.randf_range(-1.2, 1.2)), Vector3.ZERO, i % 4 == 1, true)
	var mine := func() -> Array: return S._bits.filter(func(b: Spill.Bit) -> bool: return not b in old)
	var taken := S.count() - before  # и те, что ещё ждут своего полёта в очереди
	print("    взято в россыпь %d из 60" % (taken.x + taken.y))
	T.ok(taken.x + taken.y >= 45, "мелочь поодаль летит россыпью: %d" % (taken.x + taken.y))
	var most := 0.0
	var was := {}
	for i in 600:
		await T.get_tree().process_frame
		for b: Spill.Bit in S._bits:
			var at := S._pose(b).origin
			if was.has(b):
				# Под съёмкой кадр длится десятую долю секунды, и пролетает она за него честный метр: скачок - то, что быстрее падения.
				most = maxf(most, at.distance_to(was[b][0]) - 9.0 * (b.gone - float(was[b][1])))
			was[b] = [at, b.gone]
		if S.count().x == 0:
			break  # легли: дальше они по одной становятся вещами, и считать станет нечего
	was.clear()
	T.ok(S.count().x == 0, "все легли: летит ещё %d" % S.count().x)
	T.ok(most < 0.25, "без скачков: быстрее падения за кадр не дальше чем на %.2f м" % most)
	var sunk := 0
	var hung := 0
	var spots := []
	for b: Spill.Bit in mine.call():
		var q := b.rest.origin
		var y := G.world.surface(q.x, q.z, q.y + 1.0)
		sunk += int(q.y < y - 0.12)
		hung += int(q.y > y + 1.2)
		spots.append(q)
	T.ok(sunk == 0 and hung == 0, "в земле %d, висит %d" % [sunk, hung])
	T.ok(S.save().size() == S._bits.size() and not spots.is_empty(), "в записи %d из %d" % [S.save().size(), spots.size()])
	await T.put(p + Vector3(0, 0.5, 4.0))
	await T.till(func() -> bool: return (mine.call() as Array).is_empty(), 40.0)  # по две за кадр: под съёмкой кадров мало
	var real := G.loose.get_children().filter(func(b: Node) -> bool: return b is LooseItem and spots.any(func(q: Vector3) -> bool: return q.distance_to((b as LooseItem).global_position) < 0.35))
	T.ok((mine.call() as Array).is_empty() and real.size() >= spots.size() * 0.9, "подошли - настоящие и на том же месте: %d из %d, ещё россыпью %d" % [real.size(), spots.size(), mine.call().size()])


func _rocks() -> Array:
	return G.loose.get_children().filter(func(b: Node) -> bool: return b is LooseItem and b.st.id == "boulder")


## Что ещё не улеглось: раз в полсекунды, чтобы видеть, чем заняты кадры после обвала.
func _state(s: int) -> void:
	var awake := G.loose.get_children().filter(func(b: Node) -> bool: return b is LooseItem and not (b as LooseItem).freeze)
	var lost := awake.filter(func(b: LooseItem) -> bool: return not G.terrain.loaded(b.global_position))
	var wet := awake.filter(func(b: LooseItem) -> bool: return b._wet)
	var bits: Vector2i = G.loose.spill.count()
	print("    %.1f с: россыпь летит %d, лежит %d; вещей %d, не лежит %d (без земли %d, в воде %d), касаний %d, тел в движении %d; земля: в работе %d, ждут %d, копают %d, заслонов %d; лес: ждут %d" % [(s + 1) * 0.5, bits.x, bits.y, G.loose.get_child_count(), awake.size(), lost.size(), wet.size(), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), G.terrain._running, G.terrain._want.size(), G.terrain._digs.size(), G.terrain._bare.size(), G.flora._held.size()])
