extends RefCounted
## Куда уходит кадр в маленьком городке и в лесу. Буквы: p - процессор по функциям, без экрана, движку нужен ключ -d (к вводу подать «yes c»);
## c - сколько всего считает главный поток, стоя и на бегу, и во что в среднем обходится каждая часть; t - то же, когда кадров тридцать и на
## каждый приходится по два шага физики, как на телефоне; u - из чего сам шаг: скрипты, тела, движок, и кто считает каждый шаг и кадр; e - сколько из этого уходит без каждой части игры и сколько чего движок ведёт;
## n - кто держит множественные сетки и во что обошлось бы слить их по участкам; f - соседи по клеткам те же, что перебором, и сколько скелетов тронуто;
## w - застывший кадр, в окне: дальние раскрытые дома моделями и деталями, толпа одной сеткой и множествами, живые тени придержанные и снятые заново;
##     с вызовами и треугольниками до и после, ещё и в городе с портом;
## d - вызовы и треугольники по видам, цена порога ступеней и подготовка кадра, в окне, и в городе с портом; s - один застывший кадр краской clean и прежней built, в окне. Разбирает tests/towncost.py.

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "c"
	seed(seed_v)
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.3
	G.sky.time = floorf(G.sky.time) + 1.42
	Engine.max_fps = 60  # как на телефоне: один шаг физики на кадр
	Engine.max_physics_steps_per_frame = 8
	print("ЭТАЛОН: %.2f мс" % Laps.gauge())
	for k: String in only:
		G.player.stick = Vector2.ZERO
		await t.put(_wood())
		await t.sec(12.0)
		await call("_" + k, "лес")
	var w := small()
	t.ok(not w.is_empty(), "маленький город есть: %s" % w.get("name", ""))
	if w.is_empty():
		return
	for k: String in only:
		var at := street(w)
		await t.put(at[0] + Vector3(0, 1.0, 0))
		await t.sec(40.0)  # дома, люди и толпа на местах, рабочие потоки кончили
		face(at[1])
		print("городок %s: дворов %d, построек %d, людей рядом %d, прохожих %d, деталей %d" % [w.name, (w.get("lots", []) as Array).size(), (w.done as Array).size(), G.folk.people.size(), G.folk.throng.walkers.size(), G.build.parts.size()])
		await call("_" + k, "городок")
	if only.contains("w") or only.contains("d"):
		var o: Dictionary = await haven()
		t.ok(not o.is_empty(), "город с портом есть: %s" % o.get("name", ""))
		if not o.is_empty():
			var at := street(o)
			await t.put(at[0] + Vector3(0, 1.0, 0))
			await t.sec(50.0)
			face(at[1])
			await t.sec(1.0)
			for k: String in only:
				if k in ["w", "d"]:
					await call("_" + k, "порт")


## Ближний город с портом: на набережной людей и домов больше всего. Порты города строят сами и не сразу, поэтому берегу, где порту есть место,
## ставим его, как в run_dockside.
func haven() -> Dictionary:
	var F := G.folk
	var near: Array = F.around(G.player.global_position, 24)
	for v: Dictionary in near:
		if v.has("port") and not v.has("empty") and not v.get("wild", false):
			Ages.hurry(v)
			return v
	for v: Dictionary in near:
		if not v.style in ["wood", "stone"] or v.has("empty") or not F._shore(v) or Harbor.water(v, 16.0) <= 1.4 or Port.scout(F._port_job(v)).is_empty():
			continue
		Ages.hurry(v)
		v.town = true
		v.city = true
		v.pop = 24
		await T.put(v.p + Vector3(5, 1.0, 5))
		await T.sec(5.0)
		(v.queue as Array).clear()
		F.force = "port"
		F._start_next(v)
		F.force = ""
		F._finish(v)
		F.built(v)
		if v.has("port"):
			return v
	return {}


## Встать в двадцати метрах от стены дома так, чтобы его ничто не заслоняло, а за ним было больше прохожих, и дождаться, пока он разложен на
## детали, но стоит моделью. Без этого сравнивать в кадре нечего. Возвращает [город, номер дома] или пусто.
func _before_house() -> Array:
	var best := []
	var most := -1
	for t: Quarter.Town in G.folk.quarter.towns.values():
		var lots: Array = t.v.get("lots", [])
		for i in lots.size():
			var l: Array = lots[i]
			if int(l[6]) != 1 or not Quarter.cooked(l[4]) or Quarter.bare(l[4]):
				continue
			var f := Quarter.xf(l)
			var s := Quarter.size_of(l[4])
			for side: float in [-1.0, 1.0]:
				var p := f * Vector3(0, 0, side * (s.y * 0.5 + 20.0))
				if G.world.water_level(p.x, p.z) > -900.0:
					continue
				p.y = G.world.top(p.x, p.z)
				if absf(p.y - float(l[1])) > 3.0 or not _open_to(lots, i, p + Vector3(0, 1.6, 0), f * Vector3(0, 1.8, 0)):
					continue
				var to := G.flat(f.origin - p).normalized()
				var n := 0
				for w: Variant in G.folk.throng.walkers:
					var d := G.flat(w.at - p)
					n += int(d.length() > 33.0 and d.length() < 90.0 and d.normalized().dot(to) > 0.8)
				if n > most:
					most = n
					best = [t, i, p, f.origin]
	if best.is_empty():
		return []
	await T.put(best[2] + Vector3(0, 1.0, 0))
	for k in 60:
		await T.sec(1.0)
		face(best[3])
		if k > 8 and _masked(best[0], best[1]):
			return best
	return []


## Не стоит ли точка у другого дома и не заслоняет ли он дорогу взгляду.
static func _open_to(lots: Array, me: int, a: Vector3, b: Vector3) -> bool:
	for i in lots.size():
		var l: Array = lots[i]
		if i == me or int(l[6]) == 0:
			continue
		var back := Quarter.xf(l).affine_inverse()
		var s := Quarter.size_of(l[4])
		var box := AABB(Vector3(-s.x * 0.5, -3.0, -s.y * 0.5), Vector3(s.x, 14.0, s.y)).grow(1.0)
		if box.has_point(back * a) or box.intersects_segment(back * a, back * b):
			return false
	return true


static func _masked(t: Quarter.Town, i: int) -> bool:
	return t.real.has(i) and t.real[i].done and not t.real[i].get("seen", false) and t.fine.has(i) and not t.rising.has(i)


## Не хутор и не портовый город: дворов от десяти до сорока, ближайший.
static func small() -> Dictionary:
	for v: Dictionary in G.folk.around(G.player.global_position, 14):
		if v.get("wild", false) or v.has("empty") or v.has("port") or not Layout.tier(v) in [1, 2] or not v.style in ["wood", "stone"]:
			continue
		Ages.hurry(v)
		if (v.get("lots", []) as Array).size() + (v.done as Array).size() >= 14:
			return v
	return {}


## Место на улице, откуда видно больше всего домов, и куда оттуда смотреть.
static func street(v: Dictionary) -> Array:
	var c: Vector3 = v.get("fire", v.p)
	var homes: Array = (v.get("lots", []) as Array).map(func(l: Array) -> Vector3: return Vector3(l[0], l[1], l[2])) + (v.plots as Array).map(func(q: Array) -> Vector3: return G.vec(q))
	var best := [c, c + Vector3(10, 0, 0)]
	var most := -1
	for i in 48:
		var p := c + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * (12.0 + 10.0 * (i / 16))
		if G.world.water_level(p.x, p.z) > -900.0 or homes.any(func(h: Vector3) -> bool: return G.flat(h).distance_to(G.flat(p)) < 7.0):
			continue
		p.y = G.world.top(p.x, p.z)
		var to := (c - p).normalized()
		var n := homes.filter(func(h: Vector3) -> bool: return G.flat(h).distance_to(G.flat(p)) < 60.0 and (h - p).normalized().dot(to) > 0.6).size()
		if n > most:
			most = n
			best = [p, c]
	return best


## Лес рядом с началом: без воды и подальше от деревень.
func _wood() -> Vector3:
	var o := G.player.global_position
	for r: float in [0.0, 120.0, 200.0, 300.0, 420.0]:
		for i in 12:
			var p := o + Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * r
			if G.world.water_level(p.x, p.z) < -900.0 and int(G.world.biome(p.x, p.z)) in [2, 3, 4] and G.folk.villages.values().all(func(v: Dictionary) -> bool: return G.flat(v.p).distance_to(G.flat(p)) > 170.0):
				return T.ground(p.x, p.z) + Vector3(0, 1.0, 0)
	return o


func face(to: Vector3) -> void:
	var d := to - G.player.global_position
	G.player.yaw = atan2(-d.x, -d.z)
	G.player.pitch = -0.05


var _jog: Jog = null


## Бежит туда и обратно сам и встаёт там же, где стоял.
func _run_on(on: bool) -> void:
	if on and _jog == null:
		_jog = Jog.start()
	elif not on and _jog != null:
		_jog.stop()
		_jog = null


## Стоя и на бегу рядом: средний и худшие кадры, расчёты со всеми шагами.
func _both(where: String, got: Dictionary) -> void:
	var a: Array = got["стоя"]
	var b: Array = got["бег"]
	if where == "лес":
		Laps.by_wood(_mean(a))
	print("ИТОГ %s: стоя средний %.2f, девять из десяти %.2f, худшие %.1f %.1f %.1f | бег средний %.2f, девять из десяти %.2f, худшие %.1f %.1f %.1f | бег дороже в %.2f раза" % [where, _mean(a), a[int(a.size() * 0.9)], a[-1], a[-2], a[-3], _mean(b), b[int(b.size() * 0.9)], b[-1], b[-2], b[-3], _mean(b) / maxf(0.01, _mean(a))])
	print("НА ТЕЛЕФОНЕ ОКОЛО, %s: стоя средний %s мс, худший %s | бег средний %s, девять из десяти %s, худший %s; только расчёты и физика, машина медленнее обычной в %.2f раза" % [where, Laps.phone(_mean(a)), Laps.phone(a[-1]), Laps.phone(_mean(b)), Laps.phone(b[int(b.size() * 0.9)]), Laps.phone(b[-1]), Laps._slow])
	if where == "городок":
		# Цель в числах обычной машины: на ней бег по городку в среднем не дольше 2.5 мс, худший кадр - 5.
		print("ЦЕЛЬ: средний на бегу %.2f из 2.50, худший %.1f из 5.0" % [_mean(b) / maxf(0.01, Laps._slow), b[-1] / maxf(0.01, Laps._slow)])


## То же по два шага физики на кадр.
func _t(where: String) -> void:
	Engine.max_fps = 30
	await T.sec(1.0)
	await _c(where + " в 30 кадров")
	Engine.max_fps = 60
	await T.sec(1.0)


## Кто живёт каждый шаг и каждый кадр, и сколько стоит шаг без них, без тел и без сглаживания.
func _u(where: String) -> void:
	var all := T.get_tree().root.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.can_process())
	for step: bool in [true, false]:
		var by := {}
		for n: Node in all:
			if n.get_script() != null and (n.is_physics_processing() if step else n.is_processing()):
				var k := (n.get_script() as Script).resource_path.get_file()
				if k == "":
					k = "внутри " + ((n.get_script() as Script).get_base_script().resource_path.get_file() if (n.get_script() as Script).get_base_script() else n.get_class())
				by[k] = int(by.get(k, 0)) + 1
		var top := by.keys()
		top.sort_custom(func(a: String, b: String) -> bool: return by[a] > by[b])
		print("ЖИВУТ %s, каждый %s: %s" % [where, "шаг" if step else "кадр", ", ".join(top.map(func(k: String) -> String: return "%s %d" % [k, by[k]]))])
	var forms := 0
	var still := 0
	for n: Node in all:
		if n is StaticBody3D:
			still += 1
			for o in (n as StaticBody3D).get_shape_owners():
				forms += (n as StaticBody3D).shape_owner_get_shape_count(o)
	print("ТЕЛА %s: стоящих %d, форм в них %d" % [where, still, forms])
	var was := await _pace()
	var quiet: Array = all.filter(func(n: Node) -> bool: return n.is_physics_processing() and n != T)
	for n: Node in quiet:
		n.set_physics_process(false)
	await T.sec(0.3)
	var bare := await _pace()
	PhysicsServer3D.set_active(false)
	await T.sec(0.3)
	var none := await _pace()
	PhysicsServer3D.set_active(true)
	T.get_tree().physics_interpolation = false
	await T.sec(0.3)
	var rough := await _pace()
	T.get_tree().physics_interpolation = true
	for n: Variant in quiet:
		if is_instance_valid(n):
			(n as Node).set_physics_process(true)
	await T.sec(0.3)
	var now := await _pace()
	print("ШАГ %s: всего %.2f; без скриптов %.2f, и без тел %.2f; без скриптов и сглаживания %.2f. Работа кадра: %.2f, без скриптов шага %.2f, без тел %.2f, без сглаживания %.2f" % [where, (was.y + now.y) * 0.5, bare.y, none.y, rough.y, (was.x + now.x) * 0.5, bare.x, none.x, rough.x])


## Последним в шаге и в кадре: где кончаются скрипты и начинается сам движок.
class Tail extends Node:
	var step := 0  # когда кончились скрипты последнего шага
	var frame := 0
	var sum := 0  # мкс скриптов во всех шагах кадра

	func _init() -> void:
		process_priority = 1 << 20
		process_physics_priority = 1 << 20

	func begin() -> void:
		step = BuiltoStructure.cpu_time()

	func _physics_process(_dt: float) -> void:
		sum += BuiltoStructure.cpu_time() - step

	func _process(_dt: float) -> void:
		frame = BuiltoStructure.cpu_time()


## Главный поток: работа кадра и шаг физики порознь, без ожидания.
func _c(where: String) -> void:
	var got := {}
	for on: bool in [false, true]:
		_run_on(on)
		await T.sec(0.6)
		var q := await _time(1200 if on else 300)  # на бегу - весь путь туда и обратно
		got["бег" if on else "стоя"] = q[3]
		var own: Array[float] = q[0]
		var step: Array[float] = q[1]
		print("КАДР %s %s: работа %.2f, шаг %.2f, вместе %.2f; девять из десяти: %.2f и %.2f; за рабочих ещё %.2f, на телефоне это не здесь" % [where, "бег" if on else "стоя", _mean(own), _mean(step), _mean(own) + _mean(step), own[int(own.size() * 0.9)], step[int(step.size() * 0.9)], q[2]])
		print("ДВИЖОК %s %s: в шаге скрипты %.2f, движок %.2f; в кадре скрипты %.2f, движок и отложенное %.2f; шагов на кадр %.2f" % [where, "бег" if on else "стоя", q[5][0], q[5][1], q[5][2], q[5][3], q[5][4]])
		Laps.mean("%s %s" % [where, "бег" if on else "стоя"], q[4])
		Laps.told("%s %s" % [where, "бег" if on else "стоя"], q[4])
	_run_on(false)
	_both(where, got)
	# На телефоне каждый такой вопрос - простой главного потока до конца кадра. Всё это спрашивают за дощечкой загрузки или в рабочем потоке.
	T.ok(Laps.stalls.is_empty(), "%s: видеосервер в игре ни о чём не спрашивали: %s" % [where, Laps.stalls])
	Laps.stalls.clear()


## Столько кадров подряд: [работа кадра без шагов физики, средний шаг, сколько в среднем главный поток делал за рабочих], мс. Последнее из
## работы вычтено: без экрана всё, что лепит, достаётся главному потоку, см. Mill._step.
func _time(n: int) -> Array:
	var c := {"n": 0, "at": 0}
	var tail := Tail.new()
	T.add_child(tail)
	var beat := func() -> void:
		if c.at == 0:
			c.at = BuiltoStructure.cpu_time()
		c.n += 1
		tail.begin()
	var split := [0.0, 0.0, 0.0, 0.0, 0.0]  # на кадр: скрипты шага, движок в шаге, скрипты кадра, движок в кадре, шагов
	var own: Array[float] = []
	var step: Array[float] = []
	var whole: Array[float] = []
	var frames := []
	await T.get_tree().process_frame
	T.get_tree().physics_frame.connect(beat)
	Laps.on = true
	Laps.take()
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var was := BuiltoStructure.cpu_time()
	var lone := Mill.lone
	var first := lone
	for i in n:
		c.n = 0
		c.at = 0
		tail.sum = 0
		await T.get_tree().process_frame
		var now := BuiltoStructure.cpu_time()
		# За рабочих главный поток лепит в начале кадра, после шагов физики: это окно между первым шагом и нынешним мигом.
		var others := Mill.lone - lone
		var ph: float = (now - int(c.at) - others) / 1000.0 if c.n > 0 else 0.0
		own.append((now - was - others) / 1000.0 - ph)
		var acts := maxf(0.0, (tail.frame - was) / 1000.0)  # этот кадр начался, когда кончился прошлый замер
		for e: Array in [[0, tail.sum / 1000.0], [1, ph - tail.sum / 1000.0], [2, acts], [3, own[-1] - acts], [4, float(c.n)]]:
			split[e[0]] += float(e[1]) / n
		whole.append((now - was - others) / 1000.0)
		if c.n > 0:
			step.append(ph / int(c.n))
		var nodes_ := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		frames.append([whole[-1], Laps.take(), "; шагов %d за %.1f мс, узлов %+d" % [c.n, ph, nodes_ - nodes]])
		nodes = nodes_
		was = BuiltoStructure.cpu_time()  # сам отчёт в счёт не идёт
		lone = Mill.lone
	T.get_tree().physics_frame.disconnect(beat)
	tail.queue_free()
	Laps.on = false
	own.sort()
	step.sort()
	whole.sort()
	return [own, step, (lone - first) / 1000.0 / n, whole, frames, split]


## Доля движка: в профиль скриптов она не попадает. Части игры останавливаем по одной, каждую сверяем с кадром до и после неё.
func _e(where: String) -> void:
	var kinds := {}
	for n: Node in T.get_tree().root.find_children("*", "", true, false):
		var k := n.get_class()
		kinds[k] = int(kinds.get(k, 0)) + 1
	var top := kinds.keys()
	top.sort_custom(func(a: String, b: String) -> bool: return kinds[a] > kinds[b])
	print("УЗЛЫ %s: всего %d; %s" % [where, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), ", ".join(top.slice(0, 14).map(func(k: String) -> String: return "%s %d" % [k, kinds[k]]))])
	print("ФИЗИКА %s: в движении %d, пар %d" % [where, Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)])
	var tree := T.get_tree()
	var parts := {"Folk": G.folk, "Fauna": G.fauna, "Build": G.build, "Hud": G.hud, "Sky": G.sky, "Flora": G.flora, "Terrain": G.terrain, "Water": G.water, "Snd": G.snd, "Fires": G.fires, "Loose": G.loose, "Player": G.player}
	for on: bool in [false, true]:
		_run_on(on)
		await T.sec(0.6)
		await _without(where + (", бег" if on else ", стоя"), tree, parts)
	_run_on(false)


## По одной без каждой части игры.
func _without(where: String, tree: SceneTree, parts: Dictionary) -> void:
	var was := await _pace()
	var ships: Array = G.game.vehicles.get_children().filter(func(n: Node) -> bool: return n is Vehicle and n.is_physics_processing())
	print("СУДА %s: всего %d, считают воду %d" % [where, G.game.vehicles.get_child_count(), ships.size()])
	for k: String in ["сглаживание движения", "счёт судов"] + parts.keys():
		if k == "счёт судов":
			ships.map(func(n: Node) -> void: n.set_physics_process(false))
		elif k in ["Terrain", "Build"]:
			(parts[k] as Node).set_process(false)  # только их самих: остановить и детей - земля и полы уйдут из физики, и все провалятся
		elif parts.has(k):
			(parts[k] as Node).process_mode = Node.PROCESS_MODE_DISABLED
		else:
			tree.physics_interpolation = false
		await T.sec(0.4)
		var q := await _pace()
		if k == "счёт судов":
			ships.filter(func(n: Variant) -> bool: return is_instance_valid(n)).map(func(n: Node) -> void: n.set_physics_process(true))
		elif k in ["Terrain", "Build"]:
			(parts[k] as Node).set_process(true)
		elif parts.has(k):
			(parts[k] as Node).process_mode = Node.PROCESS_MODE_INHERIT
		else:
			tree.physics_interpolation = true
		await T.sec(0.4)
		var now := await _pace()
		var d := (was + now) * 0.5 - q
		print("БЕЗ %s, %s: работа легче на %.2f, шаг на %.2f; сам кадр гулял на %.2f; худший %.1f, без неё %.1f" % [where, k, d.x, d.y, absf(was.x + was.y - now.x - now.y), maxf(was.z, now.z), q.z])
		was = now


## Из чего состоят сетки города: по одному имени файла не понять.
func _parts_of_towns(where: String) -> void:
	for t: Quarter.Town in G.folk.quarter.towns.values():
		var by := {}
		for m: String in t.mm:
			var k := "тень" if m.begins_with("~") else "цоколь" if m.begins_with("base") else "модель " + m.get_slice("@", 0).get_slice("#", 1)
			by[k] = int(by.get(k, 0)) + 1
		var all: Array = t.v.get("lots", [])
		print("ГОРОД %s, %s: дворов %d, вылеплено %d, до него %.0f м; %s; подробных %d, цоколей %d" % [where, t.v.get("name", ""), all.size(), all.filter(func(l: Array) -> bool: return Quarter.cooked(l[4])).size(), G.flat(t.v.p).distance_to(G.flat(G.player.global_position)), by, t.fine.size(), t.curb.size()])


## Кто держит множественные сетки, сколько из них в кадре и сколько в каждой вещей. У построек - сколько вызовов и памяти вышло бы, слей все
## сетки одной краски на участке в одну.
func _n(place: String) -> void:
	for on: bool in [false, true]:
		_run_on(on)
		await T.sec(9.0 if on else 0.1)  # у дальнего конца пути
		_nets(place + (", бег" if on else ", стоя"))
	_run_on(false)


func _nets(where: String) -> void:
	_parts_of_towns(where)
	var own := {}
	var fused := {}
	for n: MultiMeshInstance3D in T.get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := n.multimesh
		if mm == null or mm.mesh == null:
			continue
		var up: Node = n.get_parent()
		while up and up.get_script() == null:
			up = up.get_parent()
		var k: String = (up.get_script() as Script).resource_path.get_file() if up else "?"
		if not own.has(k):
			own[k] = [0, 0, 0, 0, 0]
		var count := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
		own[k][0] += 1
		own[k][1] += int(n.is_visible_in_tree())
		own[k][2] += int(count == 1)
		own[k][3] += count
	for k: Vector3i in G.build._regions:
		var r: Dictionary = G.build._regions[k]
		for m: String in r.mm:
			var n: MultiMeshInstance3D = r.mm[m]
			if not n.is_visible_in_tree() or n.multimesh.mesh == null:
				continue
			var mat := n.material_override as ShaderMaterial
			var paint := mat.shader.resource_path.get_file() if mat and mat.shader else "?"
			var verts := 0
			for s in n.multimesh.mesh.get_surface_count():
				verts += (n.multimesh.mesh as ArrayMesh).surface_get_array_len(s) if n.multimesh.mesh is ArrayMesh else 0
			var at := "%s, подробность %d" % [paint, int(r.get("lod", 0))]
			if not fused.has(at):
				fused[at] = [0, {}, 0]
			fused[at][0] += 1
			fused[at][1][k] = true
			fused[at][2] += verts * n.multimesh.instance_count
	var top := own.keys()
	top.sort_custom(func(a: String, b: String) -> bool: return own[a][0] > own[b][0])
	for k: String in top:
		print("СЕТКИ %s, %s: %d, видно %d, с одной вещью %d, вещей %d" % [where, k, own[k][0], own[k][1], own[k][2], own[k][3]])
	for at: String in fused:
		print("СЛИТЬ %s, %s: сеток %d -> %d, вершин %d тыс., это %.1f МБ" % [where, at, fused[at][0], (fused[at][1] as Dictionary).size(), int(fused[at][2]) / 1000, int(fused[at][2]) * 32.0 / 1048576.0])


## Соседи по клеткам обязаны быть те же, что перебором всех, а придержанная поза - не дальше четверти точки от настоящей.
func _f(where: String) -> void:
	var lost := 0
	var pairs := 0
	var off := 0.0
	var touched := 0
	var seen := 0
	var was := {}
	for i in 240:
		await T.get_tree().physics_frame
		for p: Person in G.folk.people:
			if not is_instance_valid(p) or not p.is_inside_tree():
				continue
			var near := Person._beside(p.global_position)
			for q: Person in G.folk.people:
				if is_instance_valid(q) and q.is_inside_tree() and absf(p.global_position.x - q.global_position.x) < Person.ROUND and absf(p.global_position.z - q.global_position.z) < Person.ROUND:
					pairs += 1
					lost += int(not q in near)
			var sk := p._sk
			var now := sk._put.duplicate()
			var id := p.get_instance_id()
			if was.has(id) and was[id][1] != p._posed:  # с прошлого шага вставал в позу
				seen += 1
				touched += int(was[id][0] != now)
			was[id] = [now, p._posed]
			for b in sk._now.size():
				if sk._fine > 0.0:
					off = maxf(off, (sk._now[b] - sk._put[b]).length() * 2.0 / maxf(sk._fine, sk._late_fine))
	T.ok(lost == 0, "%s: соседей по клеткам столько же, сколько перебором: пар %d, потеряно %d" % [where, pairs, lost])
	T.ok(off < 1.1, "%s: придержанная поза отстаёт не больше чем на четверть точки: %.2f от неё" % [where, off])
	# Вид деталей дома, сложенный заранее рабочим потоком, обязан быть тем же, что посчитал бы участок.
	var ready_ := 0
	var bad := 0
	var bare := 0
	for id: int in G.build.parts:
		var o: Build.Piece = G.build.parts[id]
		if not o.data.has("lot") or ready_ > 1500:
			continue
		if o.looks_paint != Build._tone(o) or o.looks_mesh != o.mesh or o.looks_xf != o.xf or o.looks_size != o.size:
			continue  # деталь с тех пор тронули (закоптили, покрасили): её вид участок сложит заново сам
		bare += int(o.looks.is_empty() and not (o.data.has("poly") or o.data.has("nook")))
		for kind: int in o.looks:
			if kind < 0:
				bad += int(Build._lid(o) != o.looks[kind])
				continue
			ready_ += 1
			bad += int(Build._look(o, kind / 8, kind & 2 != 0, kind & 1 != 0, kind & 4 != 0) != o.looks[kind])
	T.ok(bad == 0, "%s: вид деталей домов готов заранее и верен: %d, врут %d, без вида %d" % [where, ready_, bad, bare])
	print("СКЕЛЕТЫ %s: поз посчитано %d, скелетов тронуто %d" % [where, seen, touched])
	await _dozes(where)


## Пока у раскрытых домов делать нечего, их не обходят, но дело, что нашлось, ждёт не дольше LULL кадров: дом, который пора показать деталями,
## и обстановка, которую пора вносить.
func _dozes(where: String) -> void:
	for on: bool in [false, true]:
		_run_on(on)
		await T.sec(0.6)
		var late := {}
		var worst := 0
		var calm := 0
		var all := 0
		for f in 600 if on else 240:
			await T.get_tree().process_frame
			var me := G.player.global_position
			for t: Quarter.Town in G.folk.quarter.towns.values():
				all += 1
				calm += int(t.calm)
				for i: int in t.real:
					var r: Dictionary = t.real[i]
					var due: bool = t.calm and r.done and (not r.get("seen", false) and not r.has("asked") and Quarter._close_up(t, i, me) or Quarter._craves(t, i, me))
					var k := "%s:%d" % [t.v.id, i]
					late[k] = int(late.get(k, 0)) + 1 if due else 0
					worst = maxi(worst, late[k])
		T.ok(worst <= Quarter.LULL + 1, "%s %s: дом, до которого дошла очередь, ждёт обхода до %d кадров; без дела %d из %d" % [where, "бег" if on else "стоя", worst, calm, all])
		if not on and where != "лес":
			T.ok(calm * 2 > all, "%s: стоя раскрытые дома большей частью не обходят" % where)
	_run_on(false)


## [работа кадра, шаг, худший кадр]. На бегу - дольше: за две секунды новых участков может и не встретиться.
func _pace() -> Vector3:
	var q := await _time(120 if _jog == null else 420)
	return Vector3(_mean(q[0]), _mean(q[1]), q[3][-1])


func _mean(a: Array[float]) -> float:
	return a.reduce(func(x: float, y: float) -> float: return x + y, 0.0) / maxi(1, a.size())


func _p(where: String) -> void:
	if not EngineDebugger.is_active():
		T.ok(false, "движок запущен без ключа -d")
		return
	for on: bool in [false, true]:
		_run_on(on)
		await T.sec(0.6)
		var from := [Engine.get_process_frames(), Engine.get_physics_frames(), BuiltoStructure.cpu_time(), Mill.lone]
		EngineDebugger.profiler_enable("scripts", true)
		await T.sec(20.0 if on else 8.0)
		print("ПРОФИЛЬ %s %s: кадров %d, шагов %d, главный поток %.0f мс, из них за рабочих %.0f мс" % [where, "бег" if on else "стоя", Engine.get_process_frames() - int(from[0]), Engine.get_physics_frames() - int(from[1]), (BuiltoStructure.cpu_time() - int(from[2])) / 1000.0, (Mill.lone - int(from[3])) / 1000.0])
		EngineDebugger.profiler_enable("scripts", false)
		print("КОНЕЦ ПРОФИЛЯ")
	_run_on(false)


## Картинка обязана остаться прежней: каждую из трёх замен выключаем на одном застывшем кадре.
func _w(where: String) -> void:
	var D: RefCounted = load("res://tests/run_drawcount.gd").new()
	D.T = T
	var town := where != "лес"
	var one: Array = await _before_house() if town else []
	if town:
		T.ok(not one.is_empty(), where + ": в двадцати метрах есть дом, разложенный на детали и стоящий моделью")
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	for i in 6:
		await RenderingServer.frame_post_draw
	if not one.is_empty():
		var t: Quarter.Town = one[0]
		var sum := {"модели": 0, "обвес": 0}
		for i: int in t.real:
			if _masked(t, i):
				sum["домов"] = int(sum.get("домов", 0)) + 1
				sum["модели"] += _tris(t.fine[i])
				sum["обвес"] += _tris(t.trim.get(i))
		print("МОДЕЛИ %s: разложенные дома, что стоят моделью, треугольников без упрощения вдали: %s" % [where, sum])
	var shade: Shade = G.sky._shade
	var held := shade.get_texture().get_image()
	var now: Array = await D._pic()
	D._diff(where + " живые тени придержанные и заново", held, now[1])
	var base: Array = await D._now()
	var again: Array = await D._pic()
	D._diff(where + " сам с собой", now[0], again[0])
	print("СЧЁТ %s, как есть: вид %d вызовов %d тыс, тени %d вызовов %d тыс" % [where, base[0], base[1] / 1000, base[2], base[3] / 1000])
	T.ok(base[0] > 0 and base[1] > 0, "%s: вид сосчитан, вызовов %d" % [where, base[0]])
	var C := G.folk.throng
	if C.host != null and is_instance_valid(C.node):
		print("ТОЛПА %s: на виду %d, из них дальних в общей сетке %d" % [where, C.host.shown, C.host._far])
		if where == "порт":
			T.ok(C.host._far >= Figures.Host.FEW, "%s: дальних прохожих хватает на общую сетку: %d" % [where, C.host._far])
		for on: bool in [false, true]:
			Figures.flocks = on
			C._lay = 0.0
			C._draw(G.player.global_position)
			for i in 12:
				await RenderingServer.frame_post_draw
			if not on:
				var old: Array = await D._now()
				var pic: Array = await D._pic()
				D._diff(where + " толпа одной сеткой и множествами", now[0], pic[0])
				print("СЧЁТ %s, толпа множествами: вид %d вызовов %d тыс; было бы больше на %d" % [where, old[0], old[1] / 1000, old[0] - base[0]])
	Quarter.disguise = false
	G.folk.quarter.unmask()
	for i in 90:
		await RenderingServer.frame_post_draw  # срубы, тени и заслоны лепят рабочие потоки
	if not one.is_empty():
		T.ok((one[0] as Quarter.Town).real.get(one[1], {}).get("seen", false), where + ": дом перед глазами переключился на детали")
	var full: Array = await D._now()
	var parts: Array = await D._pic()
	D._diff(where + " дома моделями и деталями", now[0], parts[0])
	print("СЧЁТ %s, дома деталями: вид %d вызовов %d тыс, тени %d вызовов %d тыс" % [where, full[0], full[1] / 1000, full[2], full[3] / 1000])
	Quarter.disguise = true
	Engine.time_scale = 1.0
	T.get_tree().paused = false


static func _tris(n: Variant) -> int:
	if not is_instance_valid(n):
		return 0
	var m: Mesh = (n as MultiMeshInstance3D).multimesh.mesh
	var sum := 0
	for s in m.get_surface_count():
		sum += (m.surface_get_array_index_len(s) if m.surface_get_array_index_len(s) > 0 else m.surface_get_array_len(s)) / 3
	return sum


## Кирпич, камень и черепица без рисунка: clean обязан дать ту же картинку, что built.
func _s(where: String) -> void:
	var D: RefCounted = load("res://tests/run_drawcount.gd").new()
	D.T = T
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	var m := G.mat("clean")
	var own := m.shader
	var a: Array = await D._pic()
	m.shader = G.mat("built").shader
	for i in 20:
		await RenderingServer.frame_post_draw  # новая краска собирается не сразу
	var b: Array = await D._pic()
	m.shader = own
	for i in 20:
		await RenderingServer.frame_post_draw
	var c: Array = await D._pic()
	var far := G.mat("lite")
	var light := far.shader
	far.shader = G.mat("house").shader
	for i in 40:
		await RenderingServer.frame_post_draw
	var e: Array = await D._pic()
	far.shader = light
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	(a[0] as Image).save_jpg("/tmp/shots/lite_%s.jpg" % ("town" if where == "городок" else "wood"), 0.92)
	(e[0] as Image).save_jpg("/tmp/shots/house_%s.jpg" % ("town" if where == "городок" else "wood"), 0.92)
	D._diff(where + " clean и built", a[0], b[0])
	D._diff(where + " lite и house", a[0], e[0])
	D._diff(where + " сам с собой", a[0], c[0])
	Engine.time_scale = 1.0
	T.get_tree().paused = false


func _d(where: String) -> void:
	var D: RefCounted = load("res://tests/run_drawcount.gd").new()
	D.T = T
	D._letters = "vfl"
	for i in 3:
		G.player.yaw += 0.0 if i == 0 else TAU / 3.0
		await T.sec(2.0)
		await _record("%s %d" % [where, i])
		await D._still("%s %d" % [where, i], i == 0)


## Сколько процессор готовит картинку, мс: отсечение и запись команд. Рисует здесь тоже процессор, поэтому сравнивать только городок с лесом.
func _record(what: String) -> void:
	var views: Array[RID] = [T.get_viewport().get_viewport_rid(), G.sky._shade.get_viewport_rid(), G.sky._shade._still.get_viewport_rid()]
	for v in views:
		RenderingServer.viewport_set_measure_render_time(v, true)
	var sum := [0.0, 0.0, 0.0, 0.0]
	for i in 45:
		await RenderingServer.frame_post_draw
		for j in 3:
			sum[j] += RenderingServer.viewport_get_measured_render_time_cpu(views[j]) / 45.0
		sum[3] += RenderingServer.get_frame_setup_time_cpu() / 45.0
	for v in views:
		RenderingServer.viewport_set_measure_render_time(v, false)
	print("ЗАПИСЬ %s: вид %.2f, живые тени %.2f, неподвижные %.2f, подготовка %.2f; вещей в кадре %d" % ([what] + sum + [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)]))
