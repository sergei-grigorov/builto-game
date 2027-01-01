class_name BoatOrder
## Приказ отряду построить шлюпку. На сухом берегу кладут два бревна под киль, потом с кучи носят доски и ставят по детали: киль,
## шпангоуты, пояса обшивки, банки. Готовую толкают в воду сами, см. Haulers. Недостроенное хранит Squad.skiff.
## Приказ один: чего в запасе нет, добывают по ходу дела, материал лежит штабелем у киля, см. Front.

const NEED := {"plank": 24, "log": 2, "rope": 2}
const KIND := "dinghy"
const HANDS := 5  # больше вокруг шлюпки не встанет


## Приказ. Пусто - взялись, иначе почему нельзя.
static func lay(s: Squad, near: Vector3) -> String:
	if not s.skiff.is_empty():
		return ""
	var w := Squad.bank_of(near, 45.0)
	if w == Vector3.INF:
		return Lang.t("Шлюпку строят у воды: подойди к берегу")
	var at := _spot(w)
	if at.origin == Vector3.INF:
		return Lang.t("Здесь тесно или круто: найди берег поровнее")
	s.skiff = {"at": at, "on": 0, "key": Rig.fresh(), "busy": {}, "pay": true}
	if s.depot == Vector3.INF or s.depot.distance_to(at.origin) > 60.0:
		s.lodge(at.origin, Squad._ground(at.origin + at.basis.x * 5.0))
	var who := (s.mates if s.only.is_empty() else s.only).filter(func(m: Dictionary) -> bool: return m.job != "guard")
	for m: Dictionary in who:
		m.job = "boats"
	s.agenda.told("boats", who, not s.only.is_empty())
	return ""


## Ровное сухое место у этой воды, носом к ней.
static func _spot(w: Vector3) -> Transform3D:
	var best := Transform3D(Basis.IDENTITY, Vector3.INF)
	var bc := 1e9
	for i in 24:
		var d := Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0))
		for r: float in [4.5, 6.0, 8.0, 10.0, 13.0]:
			var c := w + d * r
			var lo := 1e9
			var hi := -1e9
			var dry := true
			for z: float in [-2.8, 0.0, 2.8]:
				for x: float in [-1.0, 1.0]:
					var p := c + d * z + d.cross(Vector3.UP) * x
					var h := G.world.top(p.x, p.z)
					dry = dry and G.world.water_level(p.x, p.z) < -900.0
					lo = minf(lo, h)
					hi = maxf(hi, h)
			var cost := r + (hi - lo) * 12.0
			if not dry or hi - lo > 1.3 or cost >= bc or not G.build.structure.near(c + Vector3(0, 0.8, 0), 3.4).is_empty() or Squad._hot(c, 2.8) or not G.ray(c + Vector3(0, 1.0, 0) + d * 2.6, c + Vector3(0, 1.0, 0) - d * 2.6, G.LAYER_TREE | G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty():
				continue
			bc = cost
			best = Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), Vector3(c.x, hi + 0.42, c.z))
	return best


static var _made := {}  # ключ -> детали: чертёж один на всю стройку


## Все детали по порядку: [вещь, место, размер, данные, шаг]. Первые две - брёвна под килем.
static func parts(o: Dictionary) -> Array:
	if _made.get("key", -1) == int(o.key):
		return _made.list
	var out := []
	var base: Transform3D = o.at
	for z: float in [-1.5, 1.5]:
		var p := base * Vector3(0, 0, z)
		var y := G.world.top(p.x, p.z)
		var h := maxf(0.16, p.y - y - 0.05)
		out.append(["log", Transform3D(Basis(Vector3.UP, base.basis.get_euler().y), Vector3(p.x, p.y - 0.05 - h * 0.5, p.z)), Vector3(1.7, h, 0.24), {"prop": 1}, 0])
	var turn := Dinghy.TURN
	turn.origin.y = Shaped.KEEL.x * 0.5 - 0.03
	for q: Array in Dinghy.fresh(KIND, int(o.key)):
		out.append([q[0], base * turn * (q[1] as Transform3D), q[2], q[3], 1 + int(q[4])])
	for i in out.size():
		(out[i][3] as Dictionary).merge({"folk": 1, "nail": true, "trek": 1, "skf": i + 1}, true)
	_made = {"key": int(o.key), "list": out}
	return out


## Сколько материала уходит на первые i деталей: два бревна под киль, доски поровну на всё остальное, верёвка под конец.
static func used(o: Dictionary, i: int) -> Dictionary:
	var all := parts(o).size()
	return {"log": mini(i, 2), "plank": int(NEED.plank) * maxi(0, i - 2) / maxi(1, all - 2), "rope": int(NEED.rope) if i >= all - 1 else 0}


## И на эти детали.
static func cost(o: Dictionary, pick: Array) -> Dictionary:
	var out := {}
	for i: int in pick:
		var a := used(o, i)
		var b := used(o, i + 1)
		for id: String in b:
			if int(b[id]) > int(a[id]):
				out[id] = int(out.get(id, 0)) + int(b[id]) - int(a[id])
	return out


## Чего и сколько ещё нужно до спуска: непоставленное и то, что не в руках.
static func rest(o: Dictionary, up: Dictionary) -> Dictionary:
	var left := []
	for i in parts(o).size():
		if not up.has(i) and not (o.busy as Dictionary).has(i):
			left.append(i)
	return cost(o, left)


static func _standing(o: Dictionary) -> Dictionary:
	var out := {}
	for id in G.build.structure.near((o.at as Transform3D).origin + Vector3(0, 0.6, 0), 4.5):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.has("skf"):
			out[int(p.data.skf) - 1] = p
	return out


static func _put(e: Array) -> void:
	G.build.add(e[0], e[1], e[2], (e[3] as Dictionary).duplicate(true), true)


static func note(s: Squad) -> String:
	return Lang.t("шлюпка: сделано %d из %d") % [int(s.skiff.on), parts(s.skiff).size()] if not s.skiff.is_empty() else ""


## Дело для этого человека.
static func work(s: Squad, q: Person) -> Array:
	var o := s.skiff
	var c: Vector3 = (o.at as Transform3D).origin
	if not G.terrain.loaded(c):
		return []
	var all := parts(o)
	var busy: Dictionary = o.busy
	if not o.has("live"):
		# Открыли запись: поставленное до неё встаёт на место, пока игрок ещё ничего не видел.
		o.live = true
		var up := _standing(o)
		for i in int(o.on):
			if not up.has(i):
				_put(all[i])
	if o.get("done", false):
		return []
	var up := _standing(o)
	var pay: bool = o.get("pay", false)
	var need := rest(o, up) if pay else {}
	if pay:
		# Штабели - со стороны берега, в стороне от того, где её потащат к воде.
		var way := s.front.supply(q, "skiff%d" % int(o.key), c + (o.at as Transform3D).basis.x * 4.6, need)
		if not way.is_empty():
			return way
	# Считают людей, а не детали: их каждый берёт по четыре, и вместо пятерых строили двое, а прочие стояли.
	var hands := {}
	for i: int in busy:
		hands[busy[i]] = true
	if hands.size() >= HANDS:
		return _fetch(s, q, need)
	var pick := []
	var step := -1
	for i in all.size():
		if up.has(i) or busy.has(i):
			continue
		if step >= 0 and int(all[i][4]) != step or pick.size() >= 4:
			break
		step = int(all[i][4])
		pick.append(i)
	if pick.is_empty():
		if busy.is_empty():
			o.done = true
			_launch(s, up)
		return _fetch(s, q, need)
	# Обшивку и палубу не начнут, пока ставят киль: каждый шаг опирается на прежний.
	if not busy.is_empty() and step > 0 and busy.keys().any(func(i: int) -> bool: return int(all[i][4]) < step and int(all[i][4]) < 2):
		return []
	var due := cost(o, pick) if pay else {}
	if not s.spend(due):
		return _fetch(s, q, due)
	for i: int in pick:
		busy[i] = q.get_instance_id()
	var held := [true]  # отменяют все шаги разом, а материал вернуть надо один раз
	var free := func() -> void:
		for i: int in pick:
			busy.erase(i)
		if held[0]:
			held[0] = false
			for id: String in due:
				s.add(id, int(due[id]))
	var to: Vector3 = (all[pick[0]][1] as Transform3D).origin
	var x: Vector3 = (o.at as Transform3D).basis.x
	var e := signf((to - c).dot(x)) if absf((to - c).dot(x)) > 0.1 else (1.0 if q.seed_v % 2 else -1.0)
	var z: Vector3 = (o.at as Transform3D).basis.z
	var by := c + x * e * 1.55 + z * clampf((to - c).dot(z), -2.6, 2.6)
	by.y = G.world.top(by.x, by.z)
	var item := str(all[pick[0]][0])
	var what := "log" if item == "log" or step == 1 else "plank"
	var lift := s.front.lift(q, due if not due.is_empty() else {what: 0}, 0.9, free)
	lift.due = due
	return [lift, {"go": by, "r": 1.3, "do": "build", "t": 2.6 + pick.size() * 0.8, "face": to, "carry": what, "wait": 60.0, "undo": free, "due": due, "fn": func() -> void:
			held[0] = false
			free.call()
			if not is_same(s.skiff, o):
				return
			var have := _standing(o)
			for i: int in pick:
				if not have.has(i):
					_put(all[i])
			o.on = maxi(int(o.on), pick.max() + 1)
			G.snd.at("nail", to, -3.0)}]


## Чего не хватает на складе, то добывают, пока другие строят.
static func _fetch(s: Squad, q: Person, need: Dictionary) -> Array:
	for id: String in ["plank", "log", "rope"]:
		if s.count(id) < int(need.get(id, 0)):
			return s._craft(q, id)
	return []


## Всё на месте: выбивают брёвна из-под киля и толкают в воду.
static func _launch(s: Squad, up: Dictionary) -> void:
	var hull: Array[int] = []
	var shores := []
	for i: int in up:
		var p: Build.Piece = up[i]
		p.data.erase("skf")
		p.data.erase("trek")
		if p.data.has("prop"):
			shores.append(p.id)
			continue
		p.folk = 0
		p.data.erase("folk")
		hull.append(p.id)
	s.skiff = {}
	_made = {}
	var v := Vehicle.from_pieces(hull, null)
	if v == null:
		return
	v.set_meta("tie", true)
	v.go_water(true, shores)
	G.say(Lang.t("%s: шлюпка готова, сталкиваем в воду") % s.word(), "ok")
	if s.mates.all(func(m: Dictionary) -> bool: return m.job != "boats") or not s.wants_boats:
		s._advance("boats", s._after())


## Отменили: из брошенного материал возвращается в запас по доле недоделанного, а что прибито, разбирают на дрова.
static func drop(s: Squad) -> void:
	if s.skiff.is_empty():
		return
	var k := 1.0 - float(s.skiff.on) / maxf(1.0, parts(s.skiff).size())
	for id: String in NEED if not s.skiff.get("pay", false) else {}:
		if floori(int(NEED[id]) * k) > 0:
			s.add(id, floori(int(NEED[id]) * k))
	for p: Build.Piece in _standing(s.skiff).values():
		p.data.erase("skf")
		p.data.erase("trek")
		p.data.erase("folk")
		p.folk = 0  # остаётся стоять, как бросили
	s.skiff = {}


static func save(s: Squad) -> Dictionary:
	return {"at": G.xf_arr(s.skiff.at), "on": s.skiff.on, "key": s.skiff.key, "pay": s.skiff.get("pay", false)} if not s.skiff.is_empty() else {}


static func load_(d: Dictionary) -> Dictionary:
	return {"at": G.arr_xf(d.at), "on": int(d.on), "key": int(d.key), "busy": {}, "pay": d.get("pay", false)} if not d.is_empty() else {}
