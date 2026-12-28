extends RefCounted
## Игрока перенесли внутрь дома, а кадр долгий, по 300 мс: что он видит в первые шесть кадров. В каждом проёме с самого первого кадра обязаны
## быть рама или дверь, хоть простой моделью; пока дом стоит моделью - её же изнанкой. Из соседнего двора дом за эти шесть кадров обязан
## ещё и смениться на настоящий. Дома двух родов: дворы города (Quarter) и свои дома деревни (Horizon). Экран не нужен.

const LONG := 300  # мс
const FRAMES := 6
const REACH := 7.0  # м: проёмы этого дома

var T: Node
var P: Player


class Drag:
	extends Node
	func _process(_dt: float) -> void:
		OS.delay_msec(LONG)


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 60.0)
	G.sky.time = floorf(G.sky.time) + 1.42
	var v: Dictionary = load("res://tests/run_towncost.gd").small()
	t.ok(not v.is_empty(), "городок есть")
	if v.is_empty():
		return
	P.set_physics_process(false)
	_at(v.p + Vector3(6, 0, 8))
	await t.sec(25.0)
	var own: Array = []
	for i in mini((v.plots as Array).size(), (v.done as Array).size()):
		if v.done[i] in ["house", "rich"] and G.folk.stands(v, i):
			own.append(G.vec(v.plots[i]))
	var lots: Array = (v.get("lots", []) as Array).filter(func(l: Array) -> bool: return int(l[6]) == 1 and not Publics.is_key(l[4]) and not Quarter.bare(l[4]))
	t.ok(not own.is_empty(), "свои дома у деревни есть: %d" % own.size())
	for i in mini(3, own.size()):
		await _enter("свой %d" % i, own[i * own.size() / 3], func() -> bool: return G.build.gaps(REACH).is_empty() and _real(own[i * own.size() / 3]))
	for i in mini(3, lots.size()):
		var l: Array = lots[i * lots.size() / 3]
		await _enter("двор %s" % l[4], Vector3(l[0], float(l[1]), l[2]), func() -> bool: return _yard(l), func() -> bool: return _yard(l))
	P.set_physics_process(true)


func _at(p: Vector3) -> void:
	P.global_position = Vector3(p.x, maxf(G.world.surface(p.x, p.z, 200.0), G.world.water_level(p.x, p.z)) + 0.3, p.z)
	P.reset_physics_interpolation()


## Показан ли дом в этом месте деталями: все его проёмы - на показанных участках.
func _real(at: Vector3) -> bool:
	var n := 0
	for id in G.build.structure.near(at + Vector3(0, 1.4, 0), 5.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and p.data.has("poly") and G.flat(p.xf.origin - at).length() < 4.5:
			n += 1
			if not G.build._regions[p.den].get("seen", false):
				return false
	return n > 0


## Чем сейчас стоит двор в этом месте.
func _state(at: Vector3) -> String:
	for id: String in G.folk.quarter.towns:
		var t: Quarter.Town = G.folk.quarter.towns[id]
		for i in (t.v.lots as Array).size():
			var l: Array = t.v.lots[i]
			if G.flat(Vector3(l[0], 0, l[2]) - at).length() < 1.0:
				var r: Dictionary = t.real.get(i, {})
				return ": простая модель %s, раскрыт %s, разложен %s, просили показать %s, показан %s, деталей видно %d из 2, сворачивается %s" % [t.plain.has(i), not r.is_empty(), r.get("done", false), r.has("asked"), r.get("seen", false), G.build.sight(r.get("ids", [])), t.going.has(i)]
	return ""


## Стоит ли здесь модель.
func _model(at: Vector3) -> bool:
	if not G.terrain.horizon.model_at(at).is_empty():
		return true
	for id: String in G.folk.quarter.towns:
		var t: Quarter.Town = G.folk.quarter.towns[id]
		for i: int in t.fine:
			var l: Array = t.v.lots[i]
			if G.flat(Vector3(l[0], 0, l[2]) - at).length() < 1.0:
				return true
	return false


## Показан ли деталями этот двор города. Соседний стоит к нему вплотную и бывает ещё моделью: его окна - не наши.
func _yard(l: Array) -> bool:
	for id: String in G.folk.quarter.towns:
		var t: Quarter.Town = G.folk.quarter.towns[id]
		for i: int in t.real:
			if is_same(t.v.lots[i], l):
				return t.real[i].get("seen", false) and G.build.sight(t.real[i].ids.slice(0, int(t.real[i].get("core", 0)))) == 2
	return false


func _enter(what: String, at: Vector3, done: Callable, real := Callable()) -> void:
	for far: float in [28.0, 150.0]:
		_at(at + Vector3(far, 0, 0))
		await T.sec(12.0)
		var drag := Drag.new()
		T.add_child(drag)
		P.global_position = Vector3(at.x, at.y + 0.6, at.z)
		P.velocity = Vector3.ZERO
		P.reset_physics_interpolation()
		await T.get_tree().process_frame
		var bad: Array[String] = []
		var turned := 0
		for f in FRAMES:
			await T.get_tree().process_frame  # к началу следующего кадра прежний уже показан
			for s in G.build.gaps(REACH) + G.build.hollow_models(REACH):
				bad.append("кадр %d: %s" % [f + 1, s])
			if done.call():
				turned = f + 1
				break
			if not _model(at) and not (real.call() if real.is_valid() else _real(at)):
				bad.append("кадр %d: ни модели, ни деталей%s" % [f + 1, _state(at)])
		drag.queue_free()
		print("ВНУТРЬ %s с %d м: настоящим стал в кадре %s, пустых проёмов %d" % [what, int(far), str(turned) if turned > 0 else "после %d" % FRAMES, bad.size()])
		T.ok(bad.is_empty(), "%s с %d м: в проёмах сразу рамы и двери %s" % [what, int(far), str(bad.slice(0, 5))])
		if far < 100.0:
			T.ok(turned > 0, "%s: за %d кадров стал настоящим" % [what, FRAMES])
