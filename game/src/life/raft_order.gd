class_name RaftOrder
## Приказ отряду связать плот у берега, простой или с пушкой. Брёвна и верёвку берут из запаса, а чего нет - добывают; плот вяжут
## на глазах: бревно за бревном, потом верёвка, потом вкатывают пушку. Недоделанное хранит Squad.plot.

const PLAIN := 6
const ARMED := 9  # под пушку связка шире
const PITCH := 0.33


## Приказ. Пусто - взялись, иначе почему нельзя.
static func lay(s: Squad, gun: bool) -> String:
	if s.mates.is_empty():
		return Lang.t("Отряда нет")
	if gun and _gun(s) == "":
		return Lang.t("Пушки нет: закажи её («Сделать любую вещь») или принеси в запас")
	var w := Squad.bank_of(G.player.global_position, 45.0)
	if w == Vector3.INF:
		return Lang.t("Плот вяжут у воды: подойди к берегу")
	if not s.plot.is_empty() and s.plot.gun == gun and w.distance_to(s.plot.at) < 40.0:
		return ""  # начатый доделывают
	drop(s)
	var dry := _dry(w)
	w += ((w - dry) * Vector3(1, 0, 1)).normalized() * 0.9  # плот длинный: корма у самой кромки, нос на глубине
	var yaw := atan2(-(w - dry).x, -(w - dry).z)
	w = LogRaft.off(w, yaw, w - dry)
	s.plot = {"at": w, "dry": dry, "gun": gun, "logs": [], "tie": 0, "armed": false, "yaw": yaw}
	if s.depot == Vector3.INF or s.depot.distance_to(dry) > 60.0:
		s.lodge(dry, _aside(dry, w))
	return ""


static func _aside(dry: Vector3, w: Vector3) -> Vector3:
	var p := dry + ((dry - w) * Vector3(1, 0, 1)).normalized() * 4.0
	p.y = G.world.top(p.x, p.z)
	return p


## Берег у этой воды.
static func _dry(w: Vector3) -> Vector3:
	var best := G.player.global_position
	var bd := 1e9
	for i in 24:
		var d := Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0))
		for k in range(1, 14):
			var p := w + d * k * 0.7
			if G.world.water_level(p.x, p.z) < -900.0:
				if k < bd:
					bd = k
					best = p + d * 0.6
				break
	best.y = G.world.top(best.x, best.z)
	return best


## Где пушка: в запасе или у игрока в рюкзаке.
static func _gun(s: Squad) -> String:
	return "store" if s.count("cannon") > 0 else "bag" if G.player.bag.count("cannon") > 0 else ""


static func size(s: Squad) -> int:
	return ARMED if s.plot.get("gun", false) else PLAIN


static func note(s: Squad) -> String:
	if s.plot.is_empty():
		return ""
	return Lang.t("брёвен %d из %d") % [(s.plot.logs as Array).size(), size(s)]


## Дело для этого человека.
static func work(s: Squad, q: Person) -> Array:
	var o := s.plot
	if o.is_empty():
		s._advance("raft", s._after())
		return []
	_draw(s)
	var at: Vector3 = o.at
	var dry: Vector3 = o.dry
	var v := o.get("v") as Vehicle if is_instance_valid(o.get("v")) else null
	if o.has("v") and v == null:
		drop(s)
		return []
	if v == null:
		var way := s.front.supply(q, "raft", dry + (dry - at).normalized() * 3.4, {"log": maxi(0, size(s) - (o.logs as Array).size() - int(o.get("busy", 0)))})
		if not way.is_empty():
			return way
	var by := dry.lerp(at, 0.35) + Vector3(G.rng.randf_range(-0.8, 0.8), 0, G.rng.randf_range(-0.8, 0.8))
	by.y = G.world.top(by.x, by.z)
	if v == null and (o.logs as Array).size() + int(o.get("busy", 0)) < size(s):
		if s.count("log") < 1:
			return s._craft(q, "log")
		s.spend({"log": 1})
		o.busy = int(o.get("busy", 0)) + 1
		var due := {"log": 1}
		var back := func() -> void:
			o.busy = maxi(0, int(o.busy) - 1)
			s.add("log", 1)
		return [s.front.lift(q, due, 0.9, back).merged({"due": due}),
			{"go": by, "r": 1.7, "do": "drop", "t": 0.9, "face": at, "carry": "log", "wait": 60.0, "undo": back, "due": due, "fn": func() -> void:
				o.busy = maxi(0, int(o.busy) - 1)
				(o.logs as Array).append({"id": "log", "n": 1})
				_draw(s)
				G.snd.at("place_wood", at, -3.0)
				G.snd.any("splash", 3, at, -12.0)}]
	if v == null and (o.logs as Array).size() < size(s) or o.get("lock", false):
		return [{"go": dry, "r": 3.0, "do": "wait", "t": 2.0, "carry": "", "fn": Callable()}]
	if v == null:
		if s.count("rope") < 1:
			return s._craft(q, "rope")
		s.spend({"rope": 1})
		o.lock = true
		return [{"go": by, "r": 1.6, "do": "tie", "t": 6.0, "face": at, "carry": "", "due": {"rope": 1}, "undo": func() -> void:
			o.erase("lock")
			s.add("rope", 1), "fn": func() -> void:
			o.erase("lock")
			_tied(s)}]
	# Пушку вкатывают последней.
	var from := _gun(s)
	if from == "":
		_done(s, Lang.t("плот связан, а пушки в запасе уже нет"))
		return []
	if from == "store":
		s.add("cannon", -1)
	else:
		G.player.bag.take("cannon", 1)
	o.lock = true
	var gun := {"cannon": 1}
	var undo := func() -> void:
		o.erase("lock")
		s.add("cannon", 1)
	return [{"go": s._by_depot(q), "r": 1.8, "do": "lift", "t": 1.5, "face": s.depot, "carry": "", "undo": undo, "due": gun, "fn": func() -> void: G.snd.at("metal", s.depot, -6.0)},
		{"go": by, "r": 1.8, "do": "build", "t": 6.0, "face": at, "carry": "cannon", "wait": 90.0, "undo": undo, "due": gun, "fn": func() -> void:
			o.erase("lock")
			if is_instance_valid(v) and not v.lost:
				RaftGun.mount(v, Vector3(0, top(v), 0), 0.0)
				G.snd.at("metal", at, -2.0)
				_done(s, Lang.t("плот с пушкой готов, стоит у берега"))
			else:
				s.add("cannon", 1)
				_done(s, Lang.t("плот уплыл, пушка в запасе"))}]


## Верх настила связки в её осях.
static func top(v: Vehicle) -> float:
	var y := 0.0
	for p in v.parts:
		if p.data.has("raft"):
			y = maxf(y, p.xf.origin.y + p.size.y * 0.5)
	return y - 0.02


static func _tied(s: Squad) -> void:
	var o := s.plot
	_hide(o)
	var t := Transform3D(Basis(Vector3.UP, float(o.yaw)), (o.at as Vector3) + Vector3(0, 0.05, 0))
	var v := Rafting.launch(o.logs, t)
	v.moored = true
	G.snd.any("creak", 3, t.origin, -4.0)
	if o.gun:
		o.v = v
	else:
		_done(s, Lang.t("плот готов, стоит у берега"))


static func _done(s: Squad, what: String) -> void:
	G.say("%s: %s" % [s.word(), what], "ok")
	s.plot = {}
	if not s.wants_boats:
		s._advance("boats", s._after())
	s._advance("raft", s._after())


## Отменили или начали другой: брёвна обратно в запас.
static func drop(s: Squad) -> void:
	if s.plot.is_empty():
		return
	_hide(s.plot)
	if not s.plot.has("v") and not (s.plot.logs as Array).is_empty():
		s.add("log", (s.plot.logs as Array).size())
	s.plot = {}


## Уложенные, но ещё не связанные брёвна у кромки воды.
static func _draw(s: Squad) -> void:
	var o := s.plot
	var n := o.get("node") as Node3D if is_instance_valid(o.get("node")) else null
	var k: int = (o.logs as Array).size()
	if k < 1 or o.has("v"):
		return
	if n and int(n.get_meta("k", 0)) == k:
		return
	_hide(o)
	n = Node3D.new()
	n.set_meta("k", k)
	G.folk.add_child(n)
	for i in k:
		var m := G.item_model(o.logs[i], n)
		m.rotation.y = PI * 0.5
		m.position = Vector3((i - (size(s) - 1) * 0.5) * PITCH, 0, 0)
	n.global_transform = Transform3D(Basis(Vector3.UP, float(o.yaw)), o.at)
	o.node = n


static func _hide(o: Dictionary) -> void:
	if is_instance_valid(o.get("node")):
		(o.node as Node).queue_free()
	o.erase("node")


# --- запись


static func save(s: Squad) -> Dictionary:
	var o := s.plot
	if o.is_empty() or o.has("v"):
		return {}
	return {"at": G.arr(o.at), "dry": G.arr(o.dry), "yaw": o.yaw, "gun": o.gun, "logs": (o.logs as Array).duplicate(true)}


static func load_(d: Dictionary) -> Dictionary:
	if d.is_empty():
		return {}
	return {"at": G.vec(d.at), "dry": G.vec(d.dry), "yaw": float(d.yaw), "gun": bool(d.gun), "logs": d.logs, "tie": 0}
