class_name Knock
## Прийти к игроку, где бы он на судне ни сидел: по палубам, трапам и через двери, а не сквозь переборки. В каюту стучат и ждут,
## потом входят. Когда судно тонет, запертую или заставленную дверь вышибают, и чинить её придётся. В бунт не стучат вовсе.
## Зовут кадр за кадром: come(...) вернёт true, когда человек дошёл; где он сейчас, помнит Mate.visit. Для доклада - call_on.

const WAIT := 12.0  # сколько стоят под дверью тонущего судна, прежде чем войти, с
const SMASH := 5.0  # сколько ломают дверь, с
const PACE := 2.2

enum { STORM, CALL, POLITE }  # вломиться; постучать, подождать и войти, а заперто - выбить; постучать, а заперто - стоять снаружи

static var _busy: Dictionary = {}  # дверь -> [кто у неё, когда]


# --- двери


## Двери переборок между двумя местами одного настила, по порядку: {x, y0 - какая переборка, i - которая дверь, from, to - места до и после неё}.
static func gates(v: Vehicle, a: Vector3, b: Vector3) -> Array:
	var out := []
	var e := signf(b.z - a.z)
	for p in walls(v):
		var o := p.xf.origin
		if (a.z - o.z) * (b.z - o.z) >= 0.0:
			continue
		var y := lerpf(a.y, b.y, (o.z - a.z) / (b.z - a.z))  # к корме настил поднимается
		if absf(o.y - y - 0.9) > p.size.y * 0.5:
			continue
		var doors := Shaped.doors_of(p.data)
		if doors.is_empty():
			continue
		# Из двух дверей - та, что ближе к месту, но охотнее уже открытая: иначе входил бы в одну, выходил в другую и оставлял её настежь.
		var best := 0
		var bd := INF
		for i in doors.size():
			var far := absf((p.xf * Vector3(0, 0, doors[i])).x - b.x) - (2.5 if Shaped.ajar(p.data, i) else 0.0)
			if far < bd:
				bd = far
				best = i
		var c := p.xf * Vector3(0, 0, float(doors[best]))
		c.y = y
		out.append({"x": float(p.data.x), "y0": float(p.data.y0), "i": best, "from": c - Vector3(0, 0, 0.60 * e), "to": c + Vector3(0, 0, 0.60 * e), "e": e})
	out.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return (p.from as Vector3).z * e < (q.from as Vector3).z * e)
	return out


static func leaf(v: Vehicle, g: Dictionary) -> Build.Piece:
	for p in walls(v):
		if is_equal_approx(float(p.data.x), g.x) and is_equal_approx(float(p.data.y0), g.y0):
			return p
	return null


static var _walls: Array = []  # [судно, его rev, переборки]: дорогу к игроку ищут часто, а переборок десяток на полторы тысячи деталей


static func walls(v: Vehicle) -> Array[Build.Piece]:
	var id := v.get_instance_id()
	if _walls.is_empty() or _walls[0] != id or _walls[1] != v.rev:
		var out: Array[Build.Piece] = []
		out.assign(v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "bulk"))
		_walls = [id, v.rev, out]
	return _walls[2]


static func shut(v: Vehicle, g: Dictionary) -> bool:
	var p := leaf(v, g)
	return p != null and not Shaped.ajar(p.data, g.i)


static func broke(d: Dictionary, i: int) -> bool:
	return (d.get("broke", []) as Array).any(func(k: Variant) -> bool: return int(k) == i)


## С какой стороны задвинут засов: -1 или 1 вдоль киля, 0 - не заперто.
static func bolt(d: Dictionary, i: int) -> int:
	return int((d.get("bolt", {}) as Dictionary).get(str(i), 0))


static var opened: PackedStringArray = []  # какие двери открывали: только для проверок


## Дверь переборки открыть или закрыть. smash - вышибли: створка сорвана с петли, пока её не починят.
static func swing(p: Build.Piece, v: Vehicle, i: int, open: bool, smash := false) -> void:
	var d := p.data.duplicate(true)
	var doors := Shaped.doors_of(d)
	d.open = open
	if doors.size() > 1:
		var each := {}
		for k in doors.size():
			each[str(k)] = open if k == i else Shaped.ajar(p.data, k)
		d.ajar = each
		d.open = each.values().has(true)
	if open and G.game.auto:
		opened.append("%.0f с, дверь %d из %d, засовы %s, сорвали %s" % [Time.get_ticks_msec() * 0.001, i, doors.size(), d.get("bolt", {}), smash])
	if open and d.has("bolt"):
		(d.bolt as Dictionary).erase(str(i))
	if smash:
		d.broke = _without(d, i) + [i]
	_remake(p, v, d)


static func _without(d: Dictionary, i: int) -> Array:
	return (d.get("broke", []) as Array).filter(func(k: Variant) -> bool: return int(k) != i)


static func _remake(p: Build.Piece, v: Vehicle, d: Dictionary) -> void:
	Yard.replace(p, v, d)
	Yard.touch()


## Засов: задвигают с той стороны, где стоят. 0 - отодвинуть.
static func lock(p: Build.Piece, v: Vehicle, i: int, side: int) -> void:
	var d := p.data.duplicate(true)
	var all: Dictionary = d.get("bolt", {})
	if side == 0:
		all.erase(str(i))
	else:
		all[str(i)] = side
	d.bolt = all
	_remake(p, v, d)


## Навесить выбитую дверь заново.
static func fix(p: Build.Piece, v: Vehicle, i: int) -> void:
	p.data.broke = _without(p.data, i)
	swing(p, v, i, false)


## Стоит ли с той стороны сундук, стол или бочка, так что не открыть.
static func barred(v: Vehicle, g: Dictionary) -> bool:
	var at: Vector3 = g.to
	for p in v.parts:
		if p.data.get("form", "") == "" and p.item in ["chest", "table", "bed", "chair", "bench", "barrel", "crate"] or p.fix == "lashed":
			var d := p.xf.origin - at
			if Vector2(d.x, d.z).length() < 0.40 + maxf(p.size.x, p.size.z) * 0.4 and absf(d.y) < 1.4:
				return true
	var w := v.global_transform * at
	return G.loose.get_children().any(func(n: Node) -> bool:
		return n is LooseItem and (n as LooseItem).mass > 7.0 and (n as LooseItem).global_position.distance_to(w + Vector3(0, 0.4, 0)) < 0.75)


# --- дорога


## Точки пути по судну: {at, gate - дверь перед этой точкой}.
static func way(v: Vehicle, a: Vector3, b: Vector3) -> Array:
	var out := []
	var p := a
	for q: Vector3 in Repair.route(v, a, b):
		if absf(p.y - q.y) < maxf(0.35, 0.3 * Vector2(p.x - q.x, p.z - q.z).length()):
			for g: Dictionary in gates(v, p, q):
				out.append({"at": g.from})
				out.append({"at": g.to, "gate": g})
		out.append({"at": q})
		p = q
	return out


## Закрытая дверь на пути к игроку: он у себя, и надо стучать. Пусто - дорога открыта.
static func door_to(v: Vehicle, from: Vector3) -> Dictionary:
	for n: Dictionary in way(v, from, spot(v)):
		if n.has("gate") and shut(v, n.gate):
			return n.gate
	return {}


## Где игрок в осях судна.
static func spot(v: Vehicle) -> Vector3:
	return v.global_transform.affine_inverse() * G.player.global_position


## Место рядом с игроком, где можно встать: в том же помещении и на настиле. k - которое по счёту.
static func beside(v: Vehicle, k: int, far := 0.85) -> Vector3:
	var me := spot(v)
	var l := Berth.level_at(v, me.y)
	var found := []
	for r: float in [far, far * 0.7, 1.7, 2.1]:  # вплотную не встать - шаг-полтора, лишь бы в том же помещении
		for i in 8:
			var a := PI * ((i + 1) / 2) * 0.25 * (1.0 if i % 2 else -1.0)
			var p := me + Vector3(sin(a), 0, cos(a)) * r
			var w: Array = (l.get("wide", {}) as Dictionary).get(floori(p.z / 0.25), [])
			if w.is_empty() or p.x < float(w[0]) + 0.2 or p.x > float(w[1]) - 0.2:
				continue
			if (l.get("walls", []) as Array).any(func(z: float) -> bool: return (z - me.z) * (z - p.z) < 0.04):
				continue
			if found.all(func(o: Vector3) -> bool: return o.distance_to(p) > 0.6):
				found.append(p)
	return found[k % found.size()] if not found.is_empty() else me + Vector3(0, 0, 0.5 if k % 2 else -0.5)


# --- шаг


## Идти к этому месту. how - STORM, CALL или POLITE, words - что кричат через дверь. true - дошёл.
static func come(mind: Mate, q: Person, dt: float, to: Vector3, how := STORM, words := "") -> bool:
	var v := mind.ship
	var c: Dictionary = mind.visit
	if c.is_empty() or c.v != v.get_instance_id() or (c.to as Vector3).distance_to(to) > 0.6:
		mind.visit = {"v": v.get_instance_id(), "to": to, "path": way(v, mind.post.at, to), "t": float(c.get("t", 0.0)), "hit": float(c.get("hit", 0.0)), "times": int(c.get("times", 0)), "beat": 0.0}
		c = mind.visit
	c.locked = false
	var path: Array = c.path
	if path.is_empty():
		mind.stride = 0.0
		return true
	var g: Dictionary = path[0].get("gate", {})
	if not g.is_empty() and shut(v, g):
		_at_door(mind, q, dt, c, g, how, words)
		return false
	# У двери уже кто-то стучит: ждут за его спиной.
	if path.size() > 1 and path[1].has("gate") and shut(v, path[1].gate) and _taken(mind, path[1].gate) and (mind.post.at as Vector3).distance_to(path[0].at) < 1.2:
		mind.stride = 0.0
		q.state = "idle"
		return false
	if _stride(mind, q, dt, path[0].at, float(c.get("pace", PACE if how != POLITE else 1.6))):
		if not g.is_empty():
			c.passed = c.get("passed", []) + [g]
		path.pop_front()
	return path.is_empty()


## Вломиться к игроку без стука, где бы он на борту ни был: бунт. k - которым по счёту встать вокруг него. true - уже рядом.
static func enter(mind: Mate, q: Person, dt: float, k := 0) -> bool:
	if mind.ship == null or mind.post.is_empty():
		return false
	var me := spot(mind.ship)
	var c: Dictionary = mind.visit
	# Место у игрока держат, пока он сам не отошёл: иначе топчутся на пороге.
	if c.is_empty() or not c.has("me") or (c.me as Vector3).distance_to(me) > 1.0:
		var to := beside(mind.ship, k)
		var there := come(mind, q, dt, to)
		mind.visit.me = me
		return there
	var there := come(mind, q, dt, c.to)
	mind.visit.me = c.me
	if there:
		mind.post.yaw = lerp_angle(float(mind.post.yaw), Repair._face(me - (mind.post.at as Vector3)), 1.0 - exp(-dt * 8.0))
	return there


static func _key(v: Vehicle, g: Dictionary) -> String:
	return "%d %.2f %.2f %d" % [v.get_instance_id(), g.x, g.y0, g.i]


static func _taken(mind: Mate, g: Dictionary) -> bool:
	var was: Array = _busy.get(_key(mind.ship, g), [])
	return not was.is_empty() and was[0] != mind.get_instance_id() and Time.get_ticks_msec() - int(was[1]) < 600


## Под дверью: стук, крик, ожидание; потом входит. Заперто - наваливается плечом, пока не слетит.
static func _at_door(mind: Mate, q: Person, dt: float, c: Dictionary, g: Dictionary, how: int, words: String) -> void:
	var v := mind.ship
	mind.stride = 0.0
	mind.post.yaw = lerp_angle(float(mind.post.yaw), Repair._face(Vector3(0, 0, float(g.e))), 1.0 - exp(-dt * 9.0))
	if _taken(mind, g):
		q.state = "idle"
		return
	_busy[_key(v, g)] = [mind.get_instance_id(), Time.get_ticks_msec()]
	var w := v.global_transform * ((g.from as Vector3).lerp(g.to, 0.5) + Vector3(0, 1.2, 0))
	var p := leaf(v, g)
	var fast := float(c.get("fast", 0.0))
	c.t = float(c.t) + dt
	c.beat = float(c.beat) - dt
	if how != STORM and float(c.t) < (WAIT if how == CALL else 1.4 if fast > 0.0 else 3.2):
		# Постучал, прокричал, прислушался. И так до трёх раз.
		var phase := fmod(float(c.t), 4.0)
		q.state = "work" if phase < 1.2 else "idle"
		mind.task = "stab"
		if phase < 1.2 and float(c.beat) <= 0.0:
			c.beat = 0.38
			q._work = 0.0
			G.snd.at("place_wood2", w, 0.0 if how == CALL else -7.0)
		if words != "" and phase > 1.2 and int(float(c.t) / 4.0) >= int(c.times):
			c.times = int(c.times) + 1
			G.snd.say(q, "ask", 2.0)
			G.say(Lang.t("%s из-за двери: %s") % [q.pname, words], "bad" if how == CALL else "")
		return
	# В переборке бывает две двери. Заперся хоть на одну - значит, велел не входить: через соседнюю с докладом не лезут.
	if how == POLITE and range(Shaped.doors_of(p.data).size()).any(func(i: int) -> bool: return bolt(p.data, i) != 0):
		c.locked = true
		q.state = "idle"
		return
	if bolt(p.data, g.i) == 0 and not barred(v, g):
		swing(p, v, g.i, true)
		c.t = 0.0
		G.snd.at("door_open", w)
		return
	if how == POLITE:
		c.locked = true  # не открывают - стоит снаружи
		q.state = "idle"
		return
	q.state = "work"
	mind.task = "hew"
	if float(c.hit) == 0.0:
		G.say(Lang.t("Дверь заперта, её ломают"), "bad")
	c.hit = float(c.hit) + dt
	if float(c.beat) <= 0.0:
		c.beat = 0.9
		q._work = 0.0
		G.snd.at("crack" if float(c.hit) > SMASH * 0.5 else "place_wood2", w, 3.0)
		Fx.burst(w, Color("b98a58"), 5, 1.6, 0.04)
	if float(c.hit) >= SMASH:
		c.hit = 0.0
		swing(p, v, g.i, true, true)
		G.snd.at("crack", w, 6.0)
		Fx.burst(w, Color("b98a58"), 20, 3.2, 0.07)
		G.say(Lang.t("Дверь выбита"), "bad")
		for n: Node in G.loose.get_children():
			if n is LooseItem and (n as LooseItem).global_position.distance_to(w) < 1.6:
				(n as LooseItem).apply_central_impulse(v.global_basis * Vector3(0, 0.6, float(g.e)) * (n as LooseItem).mass * 1.6)


## Шаг по судну; по трапу лезет лицом к нему. true - на месте.
static func _stride(mind: Mate, q: Person, dt: float, to: Vector3, sp: float) -> bool:
	var v := mind.ship
	var p: Vector3 = mind.post.at
	var d := to - p
	var flat := Vector2(d.x, d.z).length()
	if absf(d.y) > 0.5 and absf(d.y) > flat * 1.2:
		var o := Repair.shaft(v, to.z, maxf(p.y, to.y))
		mind.s.mend._lean(v, o, minf(p.y, to.y), float(o.at.y))
		q.state = "work"
		mind.task = "climb"
		mind.stride = 0.0
		sp *= 0.6
		mind.post.yaw = lerp_angle(float(mind.post.yaw), Repair._face(-(o.n as Vector3)), 1.0 - exp(-dt * 9.0))
	else:
		q.state = "walk"
		mind.stride = sp
		if flat > 0.05:
			mind.post.yaw = lerp_angle(float(mind.post.yaw), atan2(-d.x, -d.z), 1.0 - exp(-dt * 9.0))
	if d.length() <= sp * dt:
		mind.post.at = to
		return true
	mind.post.at = p + d.normalized() * sp * dt
	return false


## Открыть все двери на этой дороге: ведут с собой и придерживают створки. Засов отодвигают.
static func clear(v: Vehicle, path: Array) -> void:
	for n: Dictionary in path:
		if n.has("gate") and shut(v, n.gate):
			swing(leaf(v, n.gate), v, n.gate.i, true)
			G.snd.at("door_open", v.global_transform * (n.at as Vector3))


# --- визит с докладом


## Матрос q судна v идёт к игроку: в каюту стучит и входит, на палубе просто подходит. urgent - бегом и с одним коротким стуком.
static func call_on(q: Person, v: Vehicle, urgent := false) -> Visit:
	var o := Visit.new()
	o.q = q
	o.v = v
	o.mind = q.brain as Mate
	o.urgent = urgent
	o.home = (o.mind.post as Dictionary).duplicate()
	o.mind.visit = {}
	o.at_door = not door_to(v, o.mind.post.at).is_empty()
	return o


## step зовут каждый кадр, пока не вернёт false. Слова и кнопки - дело того, кто позвал.
class Visit:
	var q: Person
	var v: Vehicle
	var mind: Mate
	var urgent := false
	var state := "walk"  # walk - идёт, knock - стучит, in - стоит перед игроком, shut - заперто, стоит снаружи, out - уходит
	var at_door := false  # была ли на пути дверь
	var home: Dictionary = {}
	var _shuts: Array = []  # какие двери открыл сам: закроет за собой
	var _to := Vector3.INF
	var _over := false

	func step(dt: float) -> bool:
		if _over or not is_instance_valid(q) or not is_instance_valid(v) or mind.ship != v or mind.post.is_empty() or q.brain != mind:
			return false
		mind.task = ""
		mind.tool = ""
		q.state = "idle"
		if state == "out":
			return _leave(dt)
		var me := Knock.spot(v)
		if G.player.deck != v and G.player.vehicle != v:
			leave()
			return true
		if _to == Vector3.INF or _to.distance_to(me) > 2.2:
			_to = Knock.beside(v, 0, 1.2)
			at_door = at_door or not Knock.door_to(v, mind.post.at).is_empty()
		if urgent and not mind.visit.is_empty():
			mind.visit.fast = 1.0
			mind.visit.pace = 3.4  # бегом, и ноги бегут с той же скоростью
		if Knock.come(mind, q, dt, _to, Knock.POLITE):
			state = "in"
			mind.post.yaw = lerp_angle(float(mind.post.yaw), Repair._face(me - (mind.post.at as Vector3)), 1.0 - exp(-dt * 8.0))
			return true
		var c := mind.visit
		var path: Array = c.path
		var here: bool = not path.is_empty() and path[0].has("gate") and Knock.shut(v, path[0].gate)
		state = "shut" if c.get("locked", false) else "knock" if here else "walk"
		for g: Dictionary in c.get("passed", []):
			if not g in _shuts and at_door:
				_shuts.append(g)
		return true

	## Сказал своё: выходит, закрывает за собой и возвращается на место.
	func leave() -> void:
		if state != "out":
			state = "out"
			mind.visit = {}

	func _leave(dt: float) -> bool:
		var there := Knock.come(mind, q, dt, home.at, Knock.STORM)
		for g: Dictionary in _shuts.duplicate():
			# Отошёл за порог - прикрыл дверь. Не дошагнул - ещё не закрывает: иначе тут же открыл бы её снова и оставил настежь.
			var way_: Array = mind.visit.get("path", [])
			var in_door: bool = not way_.is_empty() and way_[0].has("gate")
			if there or not in_door and ((mind.post.at as Vector3).z - (g.from as Vector3).z) * float(g.e) < 0.05:
				_shuts.erase(g)
				var p := Knock.leaf(v, g)
				if p and Shaped.ajar(p.data, g.i) and not Knock.broke(p.data, g.i):
					Knock.swing(p, v, g.i, false)
					G.snd.at("door_close", v.global_transform * (g.from as Vector3))
		if there:
			drop()
		return not there

	## Бросить сразу: бой, взяли под стражу.
	func drop() -> void:
		_over = true
		if mind:
			mind.visit = {}
			mind._goal = {}
			mind._path = []
