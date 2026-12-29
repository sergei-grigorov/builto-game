extends RefCounted
## Бег по городу с портом без остановок: подход, улицы, причал, судно, дома, запись, полночь, прочь и обратно. Каждый кадр дольше порога
## печатается с местом. Телефон в 4-6 раз медленнее: 40 мс здесь - пятая часть секунды там.
## Буквы: t - высокие дома, f - у костра, a - подход, s - улицы, p - причал и суда, h - дома, w - запись, n - полночь, b - прочь и обратно.
## i - внутрь дома сразу, переносом: окна и двери обязаны быть нарисованы и изнутри. Идёт и вслед за g, отдельно её звать не нужно.
## g - пожар: занимается дом в середине города, стоим рядом и бежим мимо.
## m - дома вблизи: на бегу и после прыжка через полмира; ближе CLOSE до стены дом обязан быть настоящим и нарисованным.
## Запускать без картинки и без других игр рядом, часы настоящие: рабочим потокам нужно их время.

const LONG := 25.0  # мс: такие кадры печатаем
const LIMIT := 60.0  # мс: дольше - провал
const CLOSE := 12.0  # м до стены: ближе - только настоящие дома

var T: Node
var P: Player
var now := ""
var slow: Array = []
var all := {}
var homes := {}  # деревня:участок -> {when, plan, open, done, seen - мс, best - до стены, пока стоял моделью}
var told: Array = []  # уже готовые записи


## Кадр от начала до начала следующего за вычетом сна: сколько главный поток считал и сколько ждал.
class Tick:
	extends Node
	var host: RefCounted
	var _cpu := 0
	var _wall := 0
	var _lone := 0  # без экрана главный поток лепит и за рабочих, см. Mill._step: это не кадр игры
	var steps := 0  # сколько шагов физики легло в кадр
	var _first := 0  # когда начался первый из них

	var end: End
	var cut := [0, 0, 0, 0]  # мкс: узлы в кадре, после них до физики, узлы в физике, за ними движок и отложенное

	func _physics_process(_dt: float) -> void:
		var c := BuiltoStructure.cpu_time()
		if steps == 0:
			_first = c
			cut[1] += c - end.at
		else:
			cut[3] += c - end.at
		end.from = c
		steps += 1

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = -100000
		process_physics_priority = -100000
		_cpu = BuiltoStructure.cpu_time()
		_wall = Time.get_ticks_usec()
		_lone = Mill.lone
		end = End.new()
		end.host = self
		end.process_mode = Node.PROCESS_MODE_ALWAYS
		end.process_priority = 100000
		end.process_physics_priority = 100000
		add_child(end)

	func _process(_dt: float) -> void:
		var c := BuiltoStructure.cpu_time()
		cut[3 if steps > 0 else 1] += c - end.at - (Mill.lone - _lone)
		var w := Time.get_ticks_usec()
		var other := Mill.lone - _lone
		_lone = Mill.lone
		host.cut = cut
		host.frame((c - _cpu - other) / 1000.0, (w - _wall - other) / 1000.0, steps)
		cut = [0, 0, 0, 0]
		host.step_us += c - _first - other if steps > 0 else 0
		host.step_n += steps
		steps = 0
		host.watch_homes()
		host.watch_swaps()
		host.watch_gaps()
		host.watch_parts()
		_cpu = BuiltoStructure.cpu_time()
		_wall = Time.get_ticks_usec()
		end.from = _cpu


## Последний в очереди: здесь кончаются узлы и начинается движок.
class End:
	extends Node
	var host: Tick
	var from := 0
	var at := 0

	func _process(_dt: float) -> void:
		at = BuiltoStructure.cpu_time()
		host.cut[0] += at - from

	func _physics_process(_dt: float) -> void:
		at = BuiltoStructure.cpu_time()
		host.cut[2] += at - from


var cut := [0, 0, 0, 0]
var _nodes := 0
var _objects := 0
var step_us := 0  # счёт всех шагов физики вместе с движком
var step_n := 0
var step_of := {}  # часть шага людей -> мкс


var marks := {}  # место -> кадры с засечками частей, см. Laps


func frame(cpu: float, wall: float, steps: int) -> void:
	var took := Laps.take()
	for k: StringName in took[0]:
		if String(k).begins_with("шаг людей"):
			step_of[k] = int(step_of.get(k, 0)) + int(took[0][k])
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var objects := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var more := "узлов %+d, объектов %+d" % [nodes - _nodes, objects - _objects]
	_nodes = nodes
	_objects = objects
	if now == "":
		return
	if not all.has(now):
		all[now] = []
	# Ограничитель частоты спит до 16.7 мс, это не остановка. Дольше - главный поток чего-то ждал.
	var ms := maxf(cpu, wall if wall > 34.0 else 0.0)
	all[now].append(ms)
	(marks.get_or_add(now, []) as Array).append([cpu, took, "; ждал %.0f, шагов %d, %s; узлы %.1f, после них %.1f, узлы физики %.1f, движок физики %.1f" % [maxf(wall - cpu, 0.0), steps, more, cut[0] / 1000.0, cut[1] / 1000.0, cut[2] / 1000.0, cut[3] / 1000.0]])
	if (marks[now] as Array).size() > 64:
		# Держим только худшие: прогон долгий.
		(marks[now] as Array).sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
		(marks[now] as Array).resize(8)
	if ms > LONG:
		slow.append([ms, cpu, now, Engine.get_process_frames()])
		print("ДОЛГО %.0f мс (считал %.0f, шагов физики %d за %.0f мс, %s) %s, у игрока %s" % [ms, cpu, steps, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, more, now, P.global_position.round()])


## Как далеко до стены дома.
func _edge(l: Array) -> float:
	var o := Quarter.xf(l).affine_inverse() * P.global_position
	var h := Quarter.size_of(l[4]) * 0.5
	return Vector2(maxf(absf(o.x) - h.x, 0.0), maxf(absf(o.z) - h.y, 0.0)).length()


## Каждый кадр: на каком шагу каждый дом рядом.
func watch_homes() -> void:
	if now == "" or now.begins_with("!"):
		return
	var ms := Time.get_ticks_msec()
	for id: String in G.folk.quarter.towns:
		var t: Quarter.Town = G.folk.quarter.towns[id]
		var lots: Array = t.v.get("lots", [])
		for i in lots.size():
			var l: Array = lots[i]
			if int(l[6]) != 1:
				continue
			var k := "%s:%d" % [id, i]
			var d := G.flat(P.global_position).distance_to(Vector2(l[0], l[2]))
			if d > Quarter.NEAR + 6.0:
				if homes.has(k):
					told.append(homes[k])
					homes.erase(k)
				continue
			if d > Quarter.NEAR and not homes.has(k):
				continue
			var r: Dictionary = t.real.get(i, {})
			if not homes.has(k):
				homes[k] = {"now": now, "key": l[4], "when": ms, "best": 999.0, "last": 0}
			var h: Dictionary = homes[k]
			if not h.has("plan") and not (Quarter._plans.get(Quarter._plan_key(l[4], i), []) as Array).is_empty():
				h.plan = ms - h.when
			if not h.has("open") and not r.is_empty():
				h.open = ms - h.when
				h.many = (r.todo as Array).size() + (r.ids as Array).size()
				h.rest = (r.rest as Array).size()
			if h.has("open") and not h.has("cut") and not r.is_empty() and not r.has("plan"):
				h.cut = ms - h.when
			if not h.has("asked") and r.has("asked"):
				h.asked = ms - h.when
			# Пока дом в тридцати метрах и ещё моделью: сколько кадров чего ждал. Сворачивали и раскрывали заново - видно по числу жизней.
			if r.is_empty() != bool(h.get("shut", true)):
				h.shut = r.is_empty()
				h.lives = int(h.get("lives", 0)) + int(not r.is_empty())
			if not r.is_empty() and not r.get("seen", false) and _edge(l) < 30.0:
				var why: String = "показа, ждёт " + G.build.pending(r.ids) if r.has("asked") else "просьбы: далеко" if r.done else "раскладки: " + G.folk.quarter.behind(t, i, P.global_position)
				var w: Dictionary = h.get_or_add("waits", {})
				w[why] = int(w.get(why, 0)) + 1
			if not h.has("done") and r.get("done", false):
				h.done = ms - h.when
			if not h.has("full") and h.has("seen") and (r.get("rest", []) as Array).is_empty():
				h.full = _edge(l)
			if _edge(l) < 2.0 and not h.has("full"):
				h.empty = int(h.get("empty", 0)) + 1
			if r.get("seen", false):
				if not h.has("seen"):
					h.seen = ms - h.when
			else:
				var e := _edge(l)
				h.best = minf(h.best, e)
				if e < CLOSE * 2.0 and r.is_empty():
					h.why = G.folk.quarter.why(t, i)  # отчего его ещё не начали, а он уже рядом
				if e < CLOSE:
					h.last = int(h.last) + 1


## Что стоит на месте каждого дома в шестидесяти метрах в кадре, который только что показали: либо модель, либо все его детали.
const EYE := 60.0
var swaps := {}  # что не так -> [кадров, {дом: первый раз}]
var looked := 0
var known := {}  # дома, которые уже видели
var young := {}  # а этих ещё ни разу: дом -> кадров

func watch_swaps() -> void:
	if not peep and (now == "" or now.begins_with("!") or now == "прыжок"):
		return
	var me := G.flat(P.global_position)
	for id: String in G.folk.quarter.towns:
		var t: Quarter.Town = G.folk.quarter.towns[id]
		var lots: Array = t.v.get("lots", [])
		for i in lots.size():
			var l: Array = lots[i]
			if int(l[6]) != 1 and not t.stay.has(i) or me.distance_to(Vector2(l[0], l[2])) > EYE or not Quarter.cooked(l[4]):
				continue
			var r: Dictionary = t.real.get(i, t.going.get(i, t.stay.get(i, {})))
			var ids: Array = r.get("ids", [])
			ids = ids.slice(0, int(r.get("core", ids.size())))
			var who := "%s:%d %s" % [id, i, l[4]]
			var model := Quarter.modelled(t, i)
			var part := G.build.sight(ids)
			if not model and part == 0 and not known.has(who):
				young[who] = int(young.get(who, 0)) + 1  # модель только что слеплена, в город её ещё не поставили
				continue
			known[who] = true
			_judge(who, model, part, ids)
	var far := G.terrain.horizon
	for id: String in far._homes:
		var h: Dictionary = far._homes[id]
		if not (h.v.get("queue", []) as Array).is_empty():
			continue  # строят: только что положенная деталь ещё не нарисована
		for i in (h.spots as Array).size():
			if me.distance_to(G.flat(h.spots[i])) > EYE or G.build.opened(h.names[i]) < 0:
				continue
			var keys: Array = G.build._guards[h.names[i]].keys
			var on := keys.filter(G.build._seen).size()
			_judge("%s %s" % [h.names[i], h.books[i]], h.seen.has(i), 0 if on == 0 else 2 if on == keys.size() else 1)


## Проём без окна или двери в показанном доме ближе пятнадцати метров: ни одного кадра.
var holes := {}  # что -> [кадров, где впервые]
var peep := false  # игрока перенесли сразу внутрь дома: смотрим и на проёмы, и на то, чем он стоит
var peeped := 0


## Перенестись сразу внутрь дома и смотреть на окна и двери изнутри, пока вокруг собирают подробный вид. По трём домам из разных концов города.
func _i(v: Dictionary, out: Vector3) -> void:
	var lots: Array = (v.lots as Array).filter(func(l: Array) -> bool: return int(l[6]) == 1 and not Publics.is_key(l[4]) and not Quarter.bare(l[4]))
	var rooms := 0
	for i in mini(3, lots.size()):
		now = ""  # перенос - не бег: в счёт кадров не идёт
		_at(out)
		await T.sec(6.0)  # прежний дом успел свернуться
		var l: Array = lots[i * lots.size() / 3]
		var was := peeped
		peep = true
		P.global_position = Quarter.xf(l) * Vector3(0, 0.6, 0)
		P.velocity = Vector3.ZERO
		P.reset_physics_interpolation()
		await T.sec(8.0)
		peep = false
		rooms += int(peeped > was)
	T.ok(rooms > 0, "на проёмы смотрели изнутри: домов %d" % rooms)

func watch_gaps() -> void:
	if not peep and (now == "" or now.begins_with("!") or now == "прыжок"):
		return
	peeped += int(peep)
	for s in G.build.gaps(15.0):
		# Тот же проём в другом состоянии - тот же проём: хвост строки о состоянии храним первый.
		var q: Array = holes.get_or_add(s.get_slice("; ", 0), [0, "в избе" if peep else now, s.trim_prefix(s.get_slice("; ", 0))])
		q[0] += 1


func _judge(who: String, model: bool, parts: int, ids := []) -> void:
	looked += 1
	var bad := "двойной" if model and parts > 0 else "пусто" if not model and parts == 0 else "кусок" if not model and parts == 1 else ""
	if bad == "":
		return
	var q: Array = swaps.get_or_add(bad, [0, {}])
	q[0] += 1
	if not (q[1] as Dictionary).has(who):
		q[1][who] = "%s%s" % ["в избе" if peep else now, "; нет: " + G.build.missing(ids) if bad == "кусок" and not ids.is_empty() else ""]


func tell_swaps() -> void:
	for q: Array in G.fires.tales.slice(0, 5):
		print("ЗАНЯЛОСЬ %s %s: %s" % [q[0], q[1], q[2]])
	if not young.is_empty():
		print("после прыжка модели ещё лепили: домов %d, дольше всех кадров %d" % [young.size(), young.values().max()])
	for bad: String in swaps:
		print("подмена, %s: кадров %d, домов %d: %s" % [bad, swaps[bad][0], swaps[bad][1].size(), str(swaps[bad][1]).left(700)])
	T.ok(holes.is_empty(), "проёмов без окна или двери ближе 15 м нет: %d, кадров %d %s" % [holes.size(), holes.values().reduce(func(a: int, q: Array) -> int: return a + int(q[0]), 0), str(holes).left(1200)])
	T.ok(looked > 0 and swaps.is_empty(), "каждый кадр у каждого дома в %d м либо модель, либо все детали: осмотрено %d, не так %d" % [int(EYE), looked, swaps.values().reduce(func(a: int, q: Array) -> int: return a + int(q[0]), 0)])


## Участки из деталей рядом (дома деревень, раскрытые дома города): сколько мс подряд они стоят не нарисованными, проще, чем надо, или без утвари.
var late := {}
var worst := {"не нарисован": [0, ""], "проще, чем надо": [0, ""], "без утвари": [0, ""]}

func watch_parts() -> void:
	if now == "" or now == "прыжок":
		return
	var B := G.build
	var ms := Time.get_ticks_msec()
	var c := Build.region_of(P.global_position)
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var k := c + Vector3i(x, y, z)
				var r: Dictionary = B._regions.get(k, {})
				var gap := 1e9 if r.is_empty() or (r.ids as Array).is_empty() or B._towns_only(r) and not r.get("seen", false) else B._region_gap(k)
				var is_ := {"не нарисован": gap < CLOSE and not r.get("seen", false), "проще, чем надо": gap < 7.0 and r.get("seen", false) and int(r.get("look", 0)) / 2 > 1, "без утвари": gap < 7.0 and r.get("seen", false) and int(r.get("room_key", 0)) != 0 and r.get("room") == null}
				for w: String in is_:
					var id := [k, w]
					if not is_[w]:
						late.erase(id)
						continue
					if not late.has(id):
						late[id] = ms
					if ms - int(late[id]) > int(worst[w][0]):
						worst[w] = [ms - int(late[id]), "%s %s" % [now, k]]


## Самое долгое из ожиданий.
func _most(w: Dictionary) -> String:
	var keys := w.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return w[a] > w[b])
	return ", ".join(keys.slice(0, 5).map(func(k: String) -> String: return "%s - %d" % [k, w[k]]))


func tell_homes() -> void:
	print("участки из деталей рядом, худшее, мс: ", worst)
	told.append_array(homes.values())
	homes.clear()
	var by := {}
	for h: Dictionary in told:
		(by.get_or_add(h.now, []) as Array).append(h)
	for k: String in by:
		var list: Array = by[k]
		var got := list.filter(func(h: Dictionary) -> bool: return h.has("seen"))
		var mid := func(what: String) -> String:
			var a := got.filter(func(h: Dictionary) -> bool: return h.has(what)).map(func(h: Dictionary) -> int: return int(h[what]))
			a.sort()
			return "%d/%d" % [a[a.size() / 2], a[-1]] if not a.is_empty() else "-"
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.best < b.best)
		print("дома, %s: рядом %d, настоящими стали %d; мс середина/худший: чертёж %s, начали %s, разложен %s, нарисован %s; ближе %d м моделью %d" % [k, list.size(), got.size(), mid.call("plan"), mid.call("open"), mid.call("done"), mid.call("seen"), int(CLOSE), list.filter(func(h: Dictionary) -> bool: return h.best < CLOSE).size()])
		for h: Dictionary in list.slice(0, 5):
			print("    %s до стены %.1f м, кадров %d: чертёж %s, начали %s (деталей %s и %s внутри), скроен %s, разложен %s, просили показать %s, нарисован %s%s%s" % [h.key, h.best, h.last, h.get("plan", "-"), h.get("open", "-"), h.get("many", "-"), h.get("rest", "-"), h.get("cut", "-"), h.get("done", "-"), h.get("asked", "-"), h.get("seen", "-"), "; раскрыт раз %d, кадров ждал %s" % [int(h.get("lives", 0)), _most(h.waits)] if h.has("waits") else "", "; " + str(h.why) if h.has("why") else ""])
	print("у стены (2 м) без обстановки: домов %d, кадров %d" % [told.filter(func(h: Dictionary) -> bool: return h.has("empty")).size(), told.reduce(func(a: int, h: Dictionary) -> int: return a + int(h.get("empty", 0)), 0)])
	var bad := told.filter(func(h: Dictionary) -> bool: return h.best < CLOSE and h.now != "прыжок")
	T.ok(bad.is_empty(), "ближе %d м до стены на бегу упрощённых домов нет: %d" % [int(CLOSE), bad.size()])


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "asphwnbg"
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 60.0)
	G.sky.time = 3.38
	Engine.max_fps = 60
	Engine.max_physics_steps_per_frame = int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame"))  # как в игре: прогоны догоняют часы сотней шагов, и один долгий кадр тянул за собой десяток
	var F := G.folk
	F.era = {"brick": true, "iron": true, "tiles": true, "ship": true, "hull1": true, "hull2": true, "hull3": true, "hull4": true, "sail": true}
	var got: Dictionary = load("res://tests/run_towns.gd").make(3)
	var v: Dictionary = got.v
	if not v.has("port"):
		await _haven(v)
	var out: Vector3 = v.p + ((P.global_position - (v.p as Vector3)) * Vector3(1, 0, 1)).normalized() * (float(got.r) + 330.0)
	P.set_physics_process(false)
	_at(out)
	await t.sec(12.0)
	Laps.on = true
	var tick := Tick.new()
	tick.host = self
	t.add_child(tick)
	print("город %s: домов %d, порт %s, радиус %.0f" % [v.name, (v.get("lots", []) as Array).size(), v.has("port"), got.r])
	for k: String in only:
		await call("_" + k, v, out)
	now = ""
	print("людей %d, узлов %d, судов %d" % [F.people.size(), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), G.game.vehicles.get_child_count()])
	for k: String in all:
		var q: Array = all[k].duplicate()
		q.sort()
		print("  %-22s кадров %5d, середина %.1f, p99 %.1f, худшие %s" % [k, q.size(), q[q.size() / 2], q[int(q.size() * 0.99)], str(q.slice(-4).map(func(e: float) -> int: return roundi(e)))])
	Laps.on = false
	for k: String in marks:
		Laps.told(k, marks[k])
	slow.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	t.ok(slow.is_empty() or slow[0][0] < LIMIT, "самый долгий кадр %.0f мс, дольше 40: %d, дольше %d: %d" % [slow[0][0] if not slow.is_empty() else 0.0, slow.filter(func(e: Array) -> bool: return e[0] > 40.0).size(), int(LONG), slow.size()])
	tell_homes()
	tell_swaps()
	tick.queue_free()
	P.set_physics_process(true)


## Городу без порта ставим порт, как это делает сама деревня.
func _haven(v: Dictionary) -> void:
	var F := G.folk
	Ages.hurry(v)
	if F._shore(v):
		F.force = "port"
		F._start_next(v)
		F.force = ""
		F._finish(v)
		F.built(v)
	print("порт поставлен: ", v.has("port"))


func _at(p: Vector3) -> void:
	P.global_position = Vector3(p.x, maxf(G.world.surface(p.x, p.z, 200.0), G.world.water_level(p.x, p.z)) + 0.3, p.z)


func _go(what: String, to: Vector3, sp := 5.6) -> void:
	now = what
	var u := Time.get_ticks_usec()
	while G.flat(to - P.global_position).length() > 0.5:
		await T.get_tree().process_frame
		var dt := minf((Time.get_ticks_usec() - u) / 1e6, 0.1)
		u = Time.get_ticks_usec()
		var d := (to - P.global_position) * Vector3(1, 0, 1)
		_at(P.global_position + d.limit_length(sp * dt))
		P.velocity = d.normalized() * sp
		P.yaw = lerp_angle(P.yaw, atan2(-d.x, -d.z), 0.1)
	P.velocity = Vector3.ZERO


func _stay(what: String, sec: float) -> void:
	now = what
	await T.sec(sec)


func _a(v: Dictionary, _out: Vector3) -> void:
	await _go("подход", v.p)


func _s(v: Dictionary, _out: Vector3) -> void:
	var lots: Array = (v.lots as Array).filter(func(l: Array) -> bool: return int(l[6]) == 1)
	for i in 8:
		var l: Array = lots[(i * 7) % lots.size()]
		await _go("улицы", Quarter.xf(l) * Vector3(0, 0, -Quarter.size_of(l[4]).y * 0.5 - 2.5))


func _p(v: Dictionary, _out: Vector3) -> void:
	if not v.has("port"):
		print("порта нет")
		return
	var f := G.arr_xf(v.port.xf)
	await _go("к причалу", f * Vector3(0, 0, 4))
	await _stay("у причала", 25.0)
	var ships: Array = G.game.vehicles.get_children().filter(func(n: Node) -> bool: return n is Vehicle and (n as Vehicle)._len > 9.0)
	print("судов у причала ", ships.size())
	if not ships.is_empty():
		ships.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.global_position.distance_to(P.global_position) < b.global_position.distance_to(P.global_position))
		var s: Vehicle = ships[0]
		now = "на судне"
		for i in 480:
			await T.get_tree().process_frame
			if is_instance_valid(s):
				P.global_position = s.global_transform * Vector3(0, s.floor_at(Vector3(0, 9, 0)) + 0.1, lerpf(-0.3, 0.3, i / 480.0) * s._len)


func _h(v: Dictionary, _out: Vector3) -> void:
	var lots: Array = (v.lots as Array).filter(func(l: Array) -> bool: return int(l[6]) == 1)
	for i in 3:
		var l: Array = lots[(i * 11 + 3) % lots.size()]
		var f := Quarter.xf(l)
		var d := Quarter.size_of(l[4]).y
		await _go("к дому", f * Vector3(0, 0, -d * 0.5 - 2.0))
		now = "в доме"
		for k in 150:
			await T.get_tree().process_frame
			P.global_position = f * Vector3(0, 0.4, lerpf(-d * 0.5 - 2.0, 0.0, minf(k / 60.0, 1.0)))
		await _go("из дома", f * Vector3(0, 0, -d * 0.5 - 4.0))


func _w(_v: Dictionary, _out: Vector3) -> void:
	G.saver.path = OS.get_user_data_dir() + "/rush"
	DirAccess.make_dir_recursive_absolute(G.saver.path)
	now = ""
	for q: Array in [["build", G.build.save], ["folk", G.folk.save], ["game", G.game.save], ["flora", G.flora.save], ["loose", G.loose.save], ["fauna", G.fauna.save], ["trails", G.trails.save], ["water", G.world.save_water], ["ores", Ores.store], ["player", G.player.save]]:
		var u := BuiltoStructure.cpu_time()
		var part: Variant = (q[1] as Callable).call()
		var a := BuiltoStructure.cpu_time()
		var raw := var_to_bytes(part)
		print("  часть %s: собрать %.1f мс, в байты %.1f мс, %d КБ" % [q[0], (a - u) / 1000.0, (BuiltoStructure.cpu_time() - a) / 1000.0, raw.size() / 1024])
	var bare := 0
	for id: int in G.build.parts:
		bare += int(G.build.parts[id].data.is_empty())
	for i in 3:
		var u := BuiltoStructure.cpu_time()
		var part := Saver._take()
		print("  снимок целиком: %.1f мс, деталей %d, из них голых %d" % [(BuiltoStructure.cpu_time() - u) / 1000.0, part.build[0], bare])
		var st: Dictionary = bytes_to_var(Saver.pack(part))
		T.ok(var_to_bytes(st.build) == var_to_bytes(G.build.save()) and st.size() == 16 and var_to_bytes(st.player) == var_to_bytes(G.player.save()), "байты записи те же, что у словаря")
	await T.sec(1.0)
	for i in 3:
		await _stay("запись", 1.0)
		G.saver.soon()
	await _stay("запись", 3.0)
	print("запись: %d КБ" % (FileAccess.get_file_as_bytes(G.saver.path + "/world.bin").size() / 1024))
	G.saver.path = ""


func _n(_v: Dictionary, _out: Vector3) -> void:
	now = "полночь"
	G.sky.time = floorf(G.sky.time) + 0.995
	await T.sec(12.0)
	G.sky.time = floorf(G.sky.time) + 0.24
	await _stay("утро", 12.0)
	G.sky.time = floorf(G.sky.time) + 0.4


func _b(v: Dictionary, out: Vector3) -> void:
	await _go("прочь", out)
	await _go("обратно", v.p)


## Бег по улицам и появление посреди города, как после загрузки или долгой дороги.
func _m(v: Dictionary, out: Vector3) -> void:
	var lots: Array = (v.lots as Array).filter(func(l: Array) -> bool: return int(l[6]) == 1)
	now = ""
	_at(out + Vector3(600, 0, 600))
	await T.sec(6.0)
	for i in 2:
		var l: Array = lots[(i * 17 + 9) % lots.size()]
		now = "прыжок"
		_at(Quarter.xf(l) * Vector3(0, 0, -Quarter.size_of(l[4]).y * 0.5 - 2.5))
		var u := Time.get_ticks_msec()
		await T.till(func() -> bool: return Time.get_ticks_msec() - u > 500 and homes.values().all(func(h: Dictionary) -> bool: return h.has("seen") or h.best >= CLOSE), 30.0)
		print("прыжок: ближние дома настоящие через %d мс" % (Time.get_ticks_msec() - u))
		now = ""
		_at(out + Vector3(600, 0, 600))
		await T.sec(6.0)
	_at(Quarter.xf(lots[5 % lots.size()]) * Vector3(0, 0, -9))
	await T.sec(8.0)
	for i in range(1, 5):
		var l: Array = lots[(i * 13 + 5) % lots.size()]
		await _go("бег", Quarter.xf(l) * Vector3(0, 0, -Quarter.size_of(l[4]).y * 0.5 - 2.5))


## Бег по кварталу высоких домов: три-четыре этажа, у каждого по три-четыре сотни деталей.
func _t(v: Dictionary, out: Vector3) -> void:
	now = ""
	_at(out + Vector3(600, 0, 600))
	await T.sec(4.0)
	var tall := ["burgher", "guild", "dutch", "brick", "rent", "trade"]
	var lots: Array = (v.lots as Array).filter(func(l: Array) -> bool: return int(l[6]) == 1 and Houses.has(l[4]) and Ruins.stage(l[4]) < 0)
	for i in lots.size():
		lots[i][4] = Houses.key_of(tall[i % tall.size()], i / tall.size())
	_at(Quarter.xf(lots[5 % lots.size()]) * Vector3(0, 0, -9))
	await T.sec(12.0)
	for i in range(1, 8):
		var l: Array = lots[(i * 13 + 5) % lots.size()]
		await _go("высокие дома", Quarter.xf(l) * Vector3(0, 0, -Quarter.size_of(l[4]).y * 0.5 - 2.5))


## Пожар нарочно: дом квартала и дом с участка деревни, по дюжине деталей в каждом.
func _g(v: Dictionary, out: Vector3) -> void:
	now = ""
	var lots: Array = (v.lots as Array).filter(func(l: Array) -> bool: return int(l[6]) == 1)
	lots.sort_custom(func(x: Array, y: Array) -> bool: return G.flat(v.p).distance_to(Vector2(x[0], x[2])) < G.flat(v.p).distance_to(Vector2(y[0], y[2])))
	var l: Array = lots[0]
	var at := Vector3(l[0], l[1], l[2])
	_at(Quarter.xf(l) * Vector3(0, 0, -Quarter.size_of(l[4]).y * 0.5 - 12.0))
	G.sky.set_weather("clear", 60.0)
	await T.sec(12.0)
	var spots := [at]
	var homes_: Array = G.folk.dwellings(v)
	homes_.sort_custom(func(x: Vector3, y: Vector3) -> bool: return x.distance_to(at) < y.distance_to(at))
	if not homes_.is_empty():
		spots.append(homes_[0])
	now = "пожар, занялся"
	for c: Vector3 in spots:
		var n := 0
		for id in G.build.structure.near(c + Vector3(0, 2.0, 0), 5.0):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.v == null and p.folk > 0 and Items.STUFF[p.stuff].burn and n < 12:
				G.fires.ignite_part(p)
				n += 1
	var lit: int = G.fires.burning.size()
	await _stay("пожар, занялся", 15.0)
	await _stay("пожар, тушат", 30.0)
	await _go("бег у пожара", at + Vector3(45, 0, 0))
	await _go("бег у пожара", at + Vector3(0, 0, 14))
	await _stay("пожар, рушится", 30.0)
	print("пожар: занялось %d, горит %d, тушат деревень %d" % [lit, G.fires.burning.size(), G.folk.brigade.ops.size()])
	T.ok(lit > 5, "пожар нарочно занялся: деталей %d" % lit)
	now = ""
	await _i(v, out)


## Во что обходится шаг физики, мкс: скрипты и движок вместе, считал только главный поток.
func _steps_of(what: String, sec: float) -> float:
	step_us = 0
	step_n = 0
	step_of = {}
	await _stay(what, sec)
	return float(step_us) / maxi(1, step_n)


## Во что обходится поза, без единой засечки: одно и то же зовут много раз подряд. Кости в таком счёте отдаются скелету каждый раз, в игре - реже.
func _poses() -> void:
	const TIMES := 60
	var sums := {}  # что -> [мкс, человек]
	var add := func(what: String, from: int) -> void:
		var q: Array = sums.get_or_add(what, [0.0, 0])
		q[0] += float(BuiltoStructure.cpu_time() - from) / TIMES
		q[1] += 1
	for q: Person in G.folk.people:
		if not is_instance_valid(q) or not q.visible or q._lying:
			continue
		var d := q.global_position.distance_to(P.global_position)
		if d > 60.0:
			continue
		var sp := maxf(q._gait, 0.0)
		var who := ("за спиной" if Creature.unseen(q) else "закрыт" if q._covered else "одним вызовом" if q._strolls(sp) and q.state in ["walk", "idle"] and q._swim <= 0.0 and q._duck <= 0.02 else "по костям: " + q.state)
		var u := BuiltoStructure.cpu_time()
		for i in TIMES:
			q._act(sp, d)
		add.call("вся, " + who, u)
		u = BuiltoStructure.cpu_time()
		for i in TIMES:
			q._look_out(1.0 / 60.0, d)
		add.call("часть: взгляд сквозь стены", u)
		u = BuiltoStructure.cpu_time()
		for i in TIMES:
			q._sk.near(d, 11.0)
		add.call("часть: близко ли", u)
		u = BuiltoStructure.cpu_time()
		for i in TIMES:
			q._want_tool()
		add.call("часть: что в руках", u)
		u = BuiltoStructure.cpu_time()
		for i in TIMES:
			q._stoop(1.0 / 60.0)
		add.call("часть: не под скатом ли", u)
		u = BuiltoStructure.cpu_time()
		for i in 6:
			G.snd.step(q.global_position, -21.0)
		add.call("часть: шесть звуков шага на %d поз" % TIMES, u)
		u = BuiltoStructure.cpu_time()
		for i in TIMES:
			q._sk.walk(0.2, 0.08, sin(i * 0.3), 0.6, 1.0, 0.0, 0.65, Person.SOLE, 0.1, i * 0.016, 0)
		add.call("часть: кости одним вызовом", u)
	print("ПОЗА, мкс за раз (людей): ", ", ".join(sums.keys().map(func(k: String) -> String: return "%s %.1f (%d)" % [k, float(sums[k][0]) / int(sums[k][1]), sums[k][1]])))


## Во что обходится каждый вопрос из шага человека, без засечек: одно и то же зовут много раз подряд, сам вызов вычтен. Место, скорость и
## сроки возвращают, как были. Повтор на одном месте показывает цену с памятью ядра; «новое место» - цену первого вопроса.
func _parts() -> void:
	const TIMES := 40
	var sums := {}
	var dt := 1.0 / 30.0
	var walks := {}
	var far_ := Vector3(0.61, 0, 0.37)  # другой столбец каждый раз
	for q: Person in G.folk.people:
		if not is_instance_valid(q) or q._lying or q.boarding != null or not q._way.is_empty():
			continue
		var d := q.global_position.distance_to(P.global_position)
		if d > 70.0:
			continue
		var at := q.global_position
		var dir := Vector3(-sin(q._yaw), 0, -cos(q._yaw))
		var ask := {
			"пусто": func(_i: int) -> void: pass,
			"луч вниз": func(_i: int) -> void: G.ray(at + Vector3(0, 0.8, 0), at - Vector3(0, 0.6, 0), G.LAYER_BUILD | G.LAYER_TERRAIN),
			"земля готова ли": func(_i: int) -> void: G.terrain.loaded(at),
			"вода, то же место": func(_i: int) -> void: G.water.level(at),
			"вода, новое место": func(i: int) -> void: G.water.level(at + far_ * i),
			"верх земли, то же место": func(_i: int) -> void: G.world.top(at.x, at.z),
			"верх земли, новое место": func(i: int) -> void: G.world.top(at.x + far_.x * i, at.z + far_.z * i),
			"плотность, то же место": func(_i: int) -> void: G.world.density(at),
			"мостовая": func(_i: int) -> void: Dockside.pave(at),
			"виден ли": func(_i: int) -> void: Creature.unseen(q),
			"соседи": func(_i: int) -> void:
				q._crowd_t = 0.0
				q._elbow(dt, 0.18, true),
			"обход игрока": func(_i: int) -> void: q._give_way(dir, 1.4),
			"вещи под ногами": func(_i: int) -> void:
				q._low_t = 0.0
				q._over(dt, 1.4, d),
		}
		if d < Creature.FAR_OFF:
			ask["ход телом"] = func(_i: int) -> void:
				q.velocity = dir * 1.4 + Vector3(0, -0.4, 0)
				Creature.slide(q, dt)
				q.global_position = at
			ask["ход телом без падения"] = func(_i: int) -> void:
				q.velocity = dir * 1.4
				Creature.slide(q, dt)
				q.global_position = at
			ask["проба вдоль пола"] = func(_i: int) -> void:
				q._tilt = Vector3.UP
				q.velocity = dir * 1.4
				q._walk_level(dt)
				q.global_position = at
		else:
			ask["опора вдали"] = func(_i: int) -> void:
				q._stand_up(dt, d, q._rise)
				q.global_position = at
			ask["обход вдали"] = func(_i: int) -> void:
				q._veer_t = 0.0
				q._feel(dir, dt)
			ask["ход вдали"] = func(_i: int) -> void:
				Creature.glide(q, dir, 1.4, q._yaw, dt)
				q.global_position = at
		if d < Creature.FAR_OFF:
			# Чем занят ход телом: сколько касаний, на полу ли, у стены ли и на чём стоит. И годится ли здесь проба вместо него.
			var had := q.velocity
			q.velocity = dir * 1.4 + Vector3(0, -0.4, 0)
			Creature.slide(q, dt)
			var on := "касаний %d%s%s, на %s" % [q.get_slide_collision_count(), "" if q.is_on_floor() else ", без пола", ", у стены" if q.is_on_wall() else "", (q.get_slide_collision(0).get_collider(0) as Node).get_class() if q.get_slide_collision_count() > 0 and q.get_slide_collision(0).get_collider(0) else "воздухе"]
			q.global_position = at
			q._tilt = q.get_floor_normal()
			q.velocity = dir * 1.4
			on += ", проба %s" % ("годится" if q._walk_level(dt) else "нет")
			q.global_position = at
			q._tilt = Vector3.ZERO
			q.velocity = had
			walks[on] = int(walks.get(on, 0)) + 1
		var keep := [q.velocity, q._rise, q._rise_to, q._rise_t, q._rose_at, q._veer, q._veer_t, q._hand, q.rotation.y, q._round, q._aside, q._yaw]
		var empty := 0.0
		for k: String in ask:
			var fn: Callable = ask[k]
			var u := BuiltoStructure.cpu_time()
			for i in TIMES:
				fn.call(i)
			var us := float(BuiltoStructure.cpu_time() - u) / TIMES
			if k == "пусто":
				empty = us
			var s: Array = sums.get_or_add(("ближе: " if d < Creature.FAR_OFF else "дальше: ") + k, [0.0, 0])
			s[0] += us - (empty if k != "пусто" else 0.0)
			s[1] += 1
		q.velocity = keep[0]
		q._rise = keep[1]
		q._rise_to = keep[2]
		q._rise_t = keep[3]
		q._rose_at = keep[4]
		q._veer = keep[5]
		q._veer_t = keep[6]
		q._hand = keep[7]
		q.rotation.y = keep[8]
		q._round = keep[9]
		q._aside = keep[10]
		q._yaw = keep[11]
		q._tilt = Vector3.ZERO
		q._plain = false
	print("ХОД телом у людей рядом: ", walks)
	var names := sums.keys()
	names.sort()
	print("ВОПРОСЫ шага, мкс за раз (людей): ", ", ".join(names.map(func(k: String) -> String: return "%s %.1f (%d)" % [k, float(sums[k][0]) / int(sums[k][1]), sums[k][1]])))


## То же, что _steps_of, но кадры в счёт долгих не идут: части игры здесь снимает и ставит сама проверка, и рывок от этого - её, а не игры.
func _quiet_steps(_what: String, sec: float) -> float:
	now = ""
	step_us = 0
	step_n = 0
	step_of = {}
	await T.sec(sec)
	return float(step_us) / maxi(1, step_n)


## Из чего сложен шаг: части снимают одну за другой и назад не возвращают, поэтому их цены в сумме дают весь шаг. Засечки на это время
## выключены: они стоят сотни мкс за шаг и все записаны на людей. Под конец не остаётся ни скриптов, ни самой физики.
func _layers(off: Callable) -> void:
	var root := T.get_tree().root
	var kinds := {}  # файл скрипта -> узлы, что считают шаг
	for n: Node in root.find_children("*", "", true, false):
		if n.is_physics_processing() and n.get_script() != null and not n is Tick:
			var file := (n.get_script() as Script).resource_path.get_file()
			if n is Person:
				# Вблизи и вдали человек живёт по-разному: тело и лучи против высот рельефа. Стоящих от идущих отделяем тоже.
				file = "люди %s, %s" % ["дальше 22 м" if (n as Person).global_position.distance_to(P.global_position) > Creature.FAR_OFF else "ближе 22 м", "идут" if (n as Person).state == "walk" else "на месте"]
			(kinds.get_or_add("сторож проверки, не игра" if file == "guard.gd" or file == "" and n.get_parent() and n.get_parent().get_script() and (n.get_parent().get_script() as Script).resource_path.get_file() == "guard.gd" else file, []) as Array).append(n)
	var laps := Laps.on
	Laps.on = false
	var whole := await _quiet_steps("слои: всё", 8.0)
	var left := whole
	var told_: Array[String] = []
	var order := kinds.keys()
	order.sort_custom(func(x: String, y: String) -> bool: return (kinds[x] as Array).size() > (kinds[y] as Array).size())
	for k: String in order:
		off.call(kinds[k], false)
		var got := await _quiet_steps("слои: без " + k, 5.0)
		told_.append("%s (%d) %.0f" % [k, (kinds[k] as Array).size(), left - got])
		left = got
	print("СЛОИ шага, мкс: всего %.0f без засечек; скрипты: %s; без скриптов осталось %.0f" % [whole, ", ".join(told_), left])
	var count := {}
	for n: Node in root.find_children("*", "CollisionObject3D", true, false):
		var k := n.get_class()
		var q: Array = count.get_or_add(k, [0, 0, 0])
		q[0] += 1
		q[1] += (n as CollisionObject3D).get_shape_owners().size()
		q[2] += int(n is RigidBody3D and not (n as RigidBody3D).freeze and not (n as RigidBody3D).sleeping)
	print("СЛОИ тела в дереве, вид: штук / форм / не спит: ", count, "; активных %d, пар %d, островов %d" % [int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)), int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)), int(Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT))])
	var still := left
	var areas := root.find_children("*", "Area3D", true, false).filter(func(n: Area3D) -> bool: return n.monitoring)
	for n: Area3D in areas:
		n.monitoring = false
	var got := await _quiet_steps("слои: без областей", 5.0)
	var bare: Array[String] = ["области (%d) %.0f" % [areas.size(), left - got]]
	left = got
	for far: bool in [true, false]:
		var shapes: Array[CollisionShape3D] = []
		for q: Variant in G.folk.people:
			if is_instance_valid(q) and ((q as Person).global_position.distance_to(P.global_position) > Creature.FAR_OFF) == far:
				for c: Node in (q as Node).get_children():
					if c is CollisionShape3D and not (c as CollisionShape3D).disabled:
						shapes.append(c)
						(c as CollisionShape3D).disabled = true
		got = await _quiet_steps("слои: без тел людей", 5.0)
		bare.append("тела людей %s 22 м (%d) %.0f" % ["дальше" if far else "ближе", shapes.size(), left - got])
		for c: CollisionShape3D in shapes:
			if is_instance_valid(c):
				c.disabled = false
	PhysicsServer3D.set_active(false)
	got = await _quiet_steps("слои: без физики", 5.0)
	PhysicsServer3D.set_active(true)
	bare.append("вся физика движка %.0f" % (still - got))
	print("СЛОИ без скриптов: ", ", ".join(bare), "; прочее в шаге (узлы, сообщения, часы) %.0f" % got)
	for n: Area3D in areas:
		if is_instance_valid(n):
			n.monitoring = true
	for k: String in kinds:
		off.call(kinds[k], true)
	_poses()
	_parts()
	print("СЛОИ проверка: всё снова на месте, шаг %.0f мкс против %.0f в начале" % [await _quiet_steps("слои: снова всё", 8.0), whole])
	Laps.on = laps


## Стоим у костра, вокруг жители: во что обходится сама деревня и кто в ней дороже всех.
func _f(v: Dictionary, _out: Vector3) -> void:
	now = ""
	var at: Vector3 = v.fire if v.fire is Vector3 else G.vec(v.fire)
	_at(at + Vector3(3, 0, 0))
	G.sky.time = floorf(G.sky.time) + 0.5
	await T.sec(15.0)
	var whole := await _steps_of("у костра", 15.0)
	var F := G.folk
	var men := maxi(1, F.people.size())
	var parts := step_of.duplicate()
	var steps := maxi(1, step_n)
	# Сама засечка тоже стоит времени, и вся она записана на человека.
	var tick := Laps.open()
	for i in 2000:
		Laps.shut(&"проба", Laps.open())
	var toll := (Laps.open() - tick) / 2000.0
	var bare := float(parts.get(&"шаг людей", 0))
	for k: StringName in parts:
		bare -= float(parts[k]) if String(k).count(":") == 1 else 0.0
	print("ФИЗИКА человека: вне всех частей %.1f мкс за шаг; одна засечка стоит %.2f мкс" % [bare / steps / men, toll])
	var kinds_ := {}
	for q: Variant in F.people:
		if is_instance_valid(q):
			var k := "%s %s" % [q.state, "дальше 22 м" if q.global_position.distance_to(P.global_position) > 22.0 else "рядом"]
			kinds_[k] = int(kinds_.get(k, 0)) + 1
	print("ФИЗИКА человека, мкс за шаг: всего %.1f, из них %s; кто чем занят: %s" % [float(parts.get(&"шаг людей", 0)) / steps / men, ", ".join(parts.keys().filter(func(k: StringName) -> bool: return k != &"шаг людей").map(func(k: StringName) -> String: return "%s %.1f" % [String(k).trim_prefix("шаг людей: "), float(parts[k]) / steps / men])), kinds_])
	var near := F.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.global_position.distance_to(P.global_position) < 22.0).size()
	var kinds := {}
	for n: Node in T.get_tree().root.find_children("*", "", true, false):
		if n.is_physics_processing() and n.get_script():
			var k: String = (n.get_script() as Script).resource_path.get_file()
			kinds[k] = int(kinds.get(k, 0)) + 1
	var bodies := T.get_tree().root.find_children("*", "RigidBody3D", true, false)
	print("ФИЗИКА у костра: шаг %.0f мкс; людей %d, ближе 22 м %d; считают шаг: %s; твёрдых тел %d, не спят %d, активных %d, пар %d" % [whole, F.people.size(), near, kinds, bodies.size(), bodies.filter(func(b: RigidBody3D) -> bool: return not b.sleeping and not b.freeze).size(), int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)), int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS))])
	var off := func(list: Array, on: bool) -> void:
		for n: Variant in list:
			if is_instance_valid(n):
				(n as Node).set_physics_process(on)
	await _layers(off)
