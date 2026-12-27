extends RefCounted
## Рывки от падений: дерево рубят и валят, свод рушится на глыбы в 10, 25 и 50 м от игрока. Против покоя на том же месте: средний кадр, девять
## из десяти, худшие, и сколько в них долгих. Буквы: t - дерево, c - свод; с ключом -d (к вводу «yes c») ещё и кто сколько съел, по
## функциям: разбирает tests/towncost.py. Мерить без экрана: считаем время самого главного потока, без работы за рабочих, см. Mill._step.
## Телефон медленнее в 3-5 раз, поэтому порог здесь - 3 мс сверх обычного кадра.

const MOST := 3.0  # мс сверх девяти из десяти в покое
const FAR: Array[float] = [10.0, 25.0, 50.0]

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "tc"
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


## Кадры подряд, пока идёт событие: мс каждого.
class Beat:
	extends Node
	var ms: Array[float] = []
	var _was := 0
	var _lone := 0

	func _ready() -> void:
		process_priority = -100000
		_was = BuiltoStructure.cpu_time()
		_lone = Mill.lone

	func _process(_dt: float) -> void:
		var now := BuiltoStructure.cpu_time()
		ms.append((now - _was - (Mill.lone - _lone)) / 1000.0)
		_was = now
		_lone = Mill.lone


## Снять кадры, пока идёт what. Отдаёт [средний, девять из десяти, худшие три].
func _watch(name: String, what: Callable) -> Array:
	var dbg := EngineDebugger.is_active()
	var from := [Engine.get_process_frames(), Engine.get_physics_frames(), BuiltoStructure.cpu_time(), Mill.lone]
	if dbg:
		EngineDebugger.profiler_enable("scripts", true)
	var b := Beat.new()
	T.add_child(b)
	await what.call()
	var ms := b.ms.slice(1)
	b.queue_free()
	if dbg:
		print("ПРОФИЛЬ %s: кадров %d, шагов %d, главный поток %.0f мс, из них за рабочих %.0f мс" % [name, Engine.get_process_frames() - int(from[0]), Engine.get_physics_frames() - int(from[1]), (BuiltoStructure.cpu_time() - int(from[2])) / 1000.0, (Mill.lone - int(from[3])) / 1000.0])
		EngineDebugger.profiler_enable("scripts", false)
		print("КОНЕЦ ПРОФИЛЯ")
	ms.sort()
	var mean: float = ms.reduce(func(x: float, y: float) -> float: return x + y, 0.0) / maxi(1, ms.size())
	var out := [mean, ms[int(ms.size() * 0.9)], ms[-1], ms[-2], ms[-3]]
	print("КАДРЫ %s: %d, средний %.2f, девять из десяти %.2f, худшие %.1f %.1f %.1f" % ([name, ms.size()] + out))
	return out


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
	for far in FAR:
		var it := _tree(far)
		if it.is_empty():
			T.ok(false, "дерево в %.0f м нашлось" % far)
			continue
		var d := (it.p as Vector3) - G.player.global_position
		G.player.yaw = atan2(-d.x, -d.z)
		await T.sec(3.0)
		var name := "дерево %.0f м" % far
		var calm := await _watch(name + ", покой", func() -> void: await T.sec(4.0))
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
	for i in FAR.size():
		var far := FAR[i]
		var a := 0.9 + i * 2.1
		var p := o + Vector3(cos(a), 0, sin(a)) * far
		var y := G.world.top(p.x, p.z) - 11.0
		for j in 6:
			G.terrain.dig(Vector3(p.x + (j - 2.5) * 0.9, y, p.z), 2.0, 0.98)
		await T.sec(6.0)
		var name := "свод %.0f м" % far
		var calm := await _watch(name + ", покой", func() -> void: await T.sec(4.0))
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


func _rocks() -> Array:
	return G.loose.get_children().filter(func(b: Node) -> bool: return b is LooseItem and b.st.id == "boulder")


## Что ещё не улеглось: раз в полсекунды, чтобы видеть, чем заняты кадры после обвала.
func _state(s: int) -> void:
	var awake := G.loose.get_children().filter(func(b: Node) -> bool: return b is LooseItem and not (b as LooseItem).freeze)
	var lost := awake.filter(func(b: LooseItem) -> bool: return not G.terrain.loaded(b.global_position))
	var wet := awake.filter(func(b: LooseItem) -> bool: return b._wet)
	print("    %.1f с: вещей не лежит %d (без земли %d, в воде %d), касаний %d, тел в движении %d; земля: в работе %d, ждут %d, копают %d, заслонов %d; лес: ждут %d" % [(s + 1) * 0.5, awake.size(), lost.size(), wet.size(), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), G.terrain._running, G.terrain._want.size(), G.terrain._digs.size(), G.terrain._bare.size(), G.flora._held.size()])
