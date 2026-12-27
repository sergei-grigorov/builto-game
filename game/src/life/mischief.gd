class_name Mischief
## Как проступок выглядит: вор и правда подходит к запасу, присаживается, берёт и прячет; уснувший на вахте спит на посту; драка идёт у
## всех на глазах. Увидел игрок сам - человек вздрагивает и ждёт, что решат.

const TAKE := 3.4  # сколько роется в запасе, с
const SIGHT := 15.0  # дальше этого игрок не разберёт, что тот делает
const WAIT := 16.0  # сколько стоит пойманный


## На суше: [куда, как быстро]; пусто - человек занят своим.
static func land(c: Court, b: Mate, q: Person, dt: float) -> Array:
	var d := c.deed
	var k := Court.key(b.m)
	if d.who != k and d.pal != k or d.step == "wait" or b.m.has("held"):
		return []
	d.t = float(d.t) + dt
	var me := G.player.global_position
	if d.who != k:
		return _pal(c, b, q)
	if d.step == "caught":
		return _caught(c, b, q)
	if not q._steps.is_empty():
		q._drop_steps()
	match str(d.k):
		"steal", "drink", "break":
			if not d.has("spot"):
				d.spot = c.s._by_depot(q) if c.s.depot != Vector3.INF else q.global_position
				if d.k == "break" and c.s.camp_beds() > 0:
					d.spot = (c.s._beds[-1] as Build.Piece).xf.origin
			if d.step == "go":
				var v := Brain.to(q, d.spot)
				if v.length() > (2.2 if d.k == "break" else 1.3) and float(d.t) < 40.0:
					q.state = "walk"
					return [v.normalized(), 1.3]
				_step(d, "take")
			elif d.step == "take":
				if _rummage(c, b, q, c.s.depot if c.s.depot != Vector3.INF and d.k != "break" else d.spot):
					# Прячет подальше от запаса и от глаз.
					var away := (q.global_position - me) * Vector3(1, 0, 1)
					d.spot = q.global_position + away.normalized() * 8.0
			elif d.step == "hide":
				var v := Brain.to(q, d.spot)
				if v.length() > 1.0 and float(d.t) < 9.0:
					q.state = "walk"
					if seen(q) and float(d.t) < 6.0:
						return caught(c, b, q)
					return [v.normalized(), 2.6]
				c.finish()
			if d.get("k", "") != "" and d.step in ["take", "hide"] and seen(q):
				return caught(c, b, q)
		"fight":
			var o := c.s.person(c.mate(d.pal))
			if o == null:
				c.finish()
				return []
			var v := Brain.to(q, o.global_position)
			if d.step == "go":
				if v.length() > 1.15 and float(d.t) < 30.0:
					q.state = "walk"
					return [v.normalized(), 2.8]
				_step(d, "brawl")
				G.say(Lang.t("%s и %s сцепились!") % [b.m.name, o.pname], "bad")
				G.snd.say(q, "no")
			_swing(b, q, o)
			if float(d.t) > 7.0:
				c.finish(o.global_position.distance_to(me) < SIGHT and seen(q))
		"sleep":
			q.state = "sleep"
			if near(q):
				return caught(c, b, q)
			if float(d.t) > 90.0:
				c.finish()
		"idle":
			q.state = "sit"
			if float(d.t) > 6.0 and near(q):
				return caught(c, b, q)
			if float(d.t) > 80.0:
				c.finish()
	return [Vector3.ZERO, 0.0]


## На палубе. true - занят.
static func ship(c: Court, b: Mate, q: Person, dt: float) -> bool:
	var d := c.deed
	var k := Court.key(b.m)
	if d.who != k and d.pal != k or d.step == "wait" or b.m.has("held"):
		return false
	d.t = float(d.t) + dt
	if d.who != k:
		return not _pal(c, b, q).is_empty()
	if d.step == "caught":
		return not _caught(c, b, q).is_empty()
	var v := b.ship
	match str(d.k):
		"steal", "drink":
			if d.step == "go":
				if not d.has("spot"):
					d.spot = _store(v, b.post.at)
				if not b._walk(q, {"at": d.spot, "yaw": float(b.post.yaw)}, dt) and float(d.t) < 60.0:
					return true
				_step(d, "take")
			elif d.step == "take":
				_rummage(c, b, q, Vector3.INF)
			elif float(d.t) > 3.0:
				c.finish()
				b._goal = {"at": Vector3.INF, "yaw": 0.0}
				return true
			if d.step in ["take", "hide"] and seen(q):
				caught(c, b, q)
		"fight":
			var pal := c.mate(d.pal)
			var o := c.s.person(pal)
			if o == null or (o.brain as Mate).post.is_empty():
				c.finish()
				return true
			var at: Vector3 = (o.brain as Mate).post.at + Vector3(0, 0, 0.85)
			if d.step == "go":
				if not b._walk(q, {"at": at, "yaw": 0.0}, dt) and float(d.t) < 40.0:
					return true
				_step(d, "brawl")
				G.say(Lang.t("%s и %s сцепились!") % [b.m.name, o.pname], "bad")
			_swing(b, q, o)
			if float(d.t) > 7.0:
				c.finish(seen(q))
				b._goal = {"at": Vector3.INF, "yaw": 0.0}
		_:
			q.state = "sleep" if d.k == "sleep" else "sit"
			b.stride = 0.0
			if float(d.t) > 4.0 and near(q):
				caught(c, b, q)
			elif float(d.t) > 90.0:
				c.finish()
				q.state = "idle"
	return true


static func _step(d: Dictionary, to: String) -> void:
	d.step = to
	d.t = 0.0


## Роется в запасе. true - набрал и уходит.
static func _rummage(c: Court, b: Mate, q: Person, face: Vector3) -> bool:
	var d := c.deed
	q.state = "work"
	b.task = {"steal": "lift", "break": "stab"}.get(d.k, "eat")
	if face != Vector3.INF:
		var f := face - q.global_position
		q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), q.lag(0.15))
	if float(d.t) < TAKE:
		return false
	if d.k == "steal":
		d.got = c.grab()
	elif d.k == "break":
		d.torn = Ruin.tear(c.s)
	_step(d, "hide")
	return true


## Кого бьют, тот отвечает.
static func _pal(c: Court, b: Mate, q: Person) -> Array:
	var o := c.s.person(c.mate(c.deed.who))
	if c.deed.step != "brawl" or o == null:
		return []
	_swing(b, q, o)
	return [Vector3.ZERO, 0.0]


static func _swing(b: Mate, q: Person, o: Person) -> void:
	var f := o.global_position - q.global_position
	q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), q.lag(0.2))
	if not b.post.is_empty() and is_instance_valid(b.ship):
		b.post.yaw = q._yaw - b.ship.global_rotation.y
	q.state = "work"
	b.task = "stab"
	if q._work > 0.9:
		q._work = 0.0
		G.snd.any("thud", 1, q.global_position, -8.0)


## Игрок смотрит на него и видит, что тот делает.
static func seen(q: Person) -> bool:
	return G.player.rest == "" and not G.player.dead and G.hud.screen == null and Brain.seen(q.global_position + Vector3(0, 0.9, 0), SIGHT)


static func near(q: Person) -> bool:
	return q.global_position.distance_to(G.player.global_position) < 5.0 and seen(q)


## Попался: вздрагивает, поворачивается к игроку и ждёт. Сразу спрашивают, что с ним делать.
static func caught(c: Court, b: Mate, q: Person) -> Array:
	var k: String = c.deed.k
	c.deed.step = "caught"
	c.deed.t = 0.0
	q.state = "idle"
	b._goal = {}
	G.snd.say(q, "no")
	G.say({"steal": Lang.t("%s: я только посмотреть!"), "drink": Lang.t("%s: да я глоточек..."), "sleep": Lang.t("%s: не сплю я! Глаза прикрыл"), "break": Lang.t("%s: да пропади оно всё!"), "idle": Lang.t("%s: я только присел")}.get(k, "%s: ...") % b.m.name, "bad")
	var record := c.finish(true)
	c.deed = {"who": Court.key(b.m), "k": k, "step": "caught", "t": 0.0, "late": 0.0, "pal": "", "no": record.get("no", 0)}
	G.hud.open("court", {"s": c.s, "m": b.m, "caught": true})
	return [Vector3.ZERO, 0.0]


static func _caught(c: Court, b: Mate, q: Person) -> Array:
	q.state = "idle"
	b.task = ""
	b.stride = 0.0
	var f := G.player.global_position - q.global_position
	q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), q.lag(0.15))
	if not b.post.is_empty() and is_instance_valid(b.ship):
		b.post.yaw = q._yaw - b.ship.global_rotation.y
	if float(c.deed.t) > WAIT and G.hud.name_open != "court":
		c.deed = {}
	return [Vector3.ZERO, 0.0]


## Где на судне лежит еда: к этому тюку и крадётся.
static func _store(v: Vehicle, from: Vector3) -> Vector3:
	var best := from
	var bd := 1e9
	for p in v.parts:
		if p.fix != "lashed" or not p.data.has("st") or (p.data.st.get("load", []) as Array).is_empty():
			continue
		var d := p.xf.origin.distance_to(from)
		if d < bd:
			bd = d
			var l := Berth.level_at(v, p.xf.origin.y)
			best = Vector3(p.xf.origin.x * 0.35, float(l.get("y", p.xf.origin.y)) + 0.02, p.xf.origin.z + 0.8)
	return best
