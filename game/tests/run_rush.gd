extends RefCounted
## Бег по городу с портом без остановок: подход, улицы, причал, судно, дома, запись, полночь, прочь и обратно. Каждый кадр дольше порога
## печатается с местом. Телефон в 4-6 раз медленнее: 40 мс здесь - пятая часть секунды там.
## Буквы: a - подход, s - улицы, p - причал и суда, h - дома, w - запись, n - полночь, b - прочь и обратно.
## Запускать без картинки и без других игр рядом, часы настоящие: рабочим потокам нужно их время.

const LONG := 25.0  # мс: такие кадры печатаем
const LIMIT := 60.0  # мс: дольше - провал

var T: Node
var P: Player
var now := ""
var slow: Array = []
var all := {}


## Кадр от начала до начала следующего за вычетом сна: сколько главный поток считал и сколько ждал.
class Tick:
	extends Node
	var host: RefCounted
	var _cpu := 0
	var _wall := 0
	var steps := 0  # сколько шагов физики легло в кадр

	func _physics_process(_dt: float) -> void:
		steps += 1

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = -100000
		_cpu = BuiltoStructure.cpu_time()
		_wall = Time.get_ticks_usec()

	func _process(_dt: float) -> void:
		var c := BuiltoStructure.cpu_time()
		var w := Time.get_ticks_usec()
		host.frame((c - _cpu) / 1000.0, (w - _wall) / 1000.0, steps)
		steps = 0
		_cpu = BuiltoStructure.cpu_time()
		_wall = Time.get_ticks_usec()


func frame(cpu: float, wall: float, steps: int) -> void:
	if now == "":
		return
	if not all.has(now):
		all[now] = []
	# Ограничитель частоты спит до 16.7 мс, это не остановка. Дольше - главный поток чего-то ждал.
	var ms := maxf(cpu, wall if wall > 34.0 else 0.0)
	all[now].append(ms)
	if ms > LONG:
		slow.append([ms, cpu, now, Engine.get_process_frames()])
		print("ДОЛГО %.0f мс (считал %.0f, шагов физики %d) %s, у игрока %s" % [ms, cpu, steps, now, P.global_position.round()])


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "asphwnb"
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
	slow.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	t.ok(slow.is_empty() or slow[0][0] < LIMIT, "самый долгий кадр %.0f мс, дольше 40: %d, дольше %d: %d" % [slow[0][0] if not slow.is_empty() else 0.0, slow.filter(func(e: Array) -> bool: return e[0] > 40.0).size(), int(LONG), slow.size()])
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
		P.yaw = lerp_angle(P.yaw, atan2(-d.x, -d.z), 0.1)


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
