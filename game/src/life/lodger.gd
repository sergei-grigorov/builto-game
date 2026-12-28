class_name Lodger
extends RefCounted
## Отряд ночует в деревне, а у кого-то здесь свой дом: вечером он идёт к своим, ложится в своей комнате, утром возвращается к делу.
## Дом узнают по родне (та же семья в Kin), а нет её - по памяти о том, где жил до отряда (m.hut). Дом разрушен или полон - остаётся
## в шалаше, как все. Кто дома, помечен m.abed: по этой метке его находят и после загрузки.

const NEAR := 85.0  # лагерь или игрок ближе этого к середине деревни - ночуют в ней
const LOST := 200.0  # с столько идёт до двери, прежде чем махнуть рукой


static func night() -> bool:
	return G.sky.hour() > 22.0 or G.sky.hour() < 5.4


## Пускает ли дело домой: не караул, не ходка, не бунт и не зов.
static func _free_man(b: Mate, q: Person) -> bool:
	var m := b.m
	var s := b.s
	if s.host != null or s.sea or s.afloat or b.leave or m.job == "guard" or m.has("haul_away") or m.has("halt") or m.has("barred") or m.get("away", false) or m.get("wait", false) or b._haste > 0.0 or b._calm > 0.0 or not q.alarm.is_empty():
		return false
	var v := q.village
	if not G.folk._live.has(v.id) or v.has("empty") or v.get("dead", false) or v.has("banned") or v.has("wanted"):
		return false
	var c: Vector3 = s.camp.at if not s.camp.is_empty() and m.job != "follow" else G.player.global_position
	return G.flat(c).distance_to(G.flat(v.p)) < NEAR


## Без него в лагере есть кому караулить.
static func _spared(b: Mate) -> bool:
	if b.s.camp.is_empty() or b.m.job == "follow" or b.m.has("abed"):
		return true
	if G.folk.defend.on_watch(b.s, b.m):
		return false
	return b.s.mates.any(func(o: Dictionary) -> bool:
		var q := b.s.person(o)
		return not is_same(o, b.m) and o.job != "follow" and not o.has("abed") and q != null and (q.brain as Mate).door_at == Vector3.INF and Defend.able(q) and Defend.man(q))


## Его комната: место, где живут, как у жителей. INF - ночевать негде.
static func room(b: Mate, q: Person) -> Vector3:
	var v := q.village
	var all := G.folk.elder.vacant(v, G.folk.dwellings(v)).map(func(p: Vector3) -> Vector3: return p + Vector3(0, 0.4, 0))
	if all.is_empty():
		return Vector3.INF
	var want: Array[Vector3] = []
	var f := int((b.m.get("who", {}) as Dictionary).get("f", -1))
	for o in G.folk.people:
		if f >= 0 and is_instance_valid(o) and is_same(o.village, v) and not o.guest and int(Kin.rec(v, o.index).get("f", -2)) == f:
			want.append(o.home)
	if b.m.has("hut"):
		want.append(G.vec(b.m.hut))
	if want.is_empty():
		want.append(all[int(b.m.index) % all.size()])  # прежние записи: дом, что достался бы ему в деревне
	for p in want:
		for at: Vector3 in all:
			if at.distance_to(p) > 0.8 or not q._roofed(at):
				continue
			var n := G.folk.people.filter(func(o: Variant) -> bool: return is_instance_valid(o) and o != q and is_same(o.village, v) and (o.home as Vector3).distance_to(at) < 0.8).size()
			if n < q._beds() and not Doorway.of(v, at).is_empty():
				return at
	return Vector3.INF


## Есть ли ему куда пойти. Спрашивают часто, а дома за полминуты не меняются.
static func local(b: Mate, q: Person) -> bool:
	var now := Time.get_ticks_msec()
	if now > b.local_at:
		b.local_at = now + 30000
		b.local = _free_man(b, q) and room(b, q) != Vector3.INF
	return b.local


## Ночной шаг: [куда, как быстро]. Пусто - дома у него здесь нет, ночует как все.
static func drive(b: Mate, q: Person, dt: float, how: String) -> Array:
	if not _free_man(b, q) or not _spared(b):
		return []
	if q.hearth == Vector3.INF:
		if b.m.has("abed") and b.door_at == Vector3.INF and b.walked < 40.0:
			# Запись открыли среди ночи. Дома после загрузки встают не сразу: ждёт свой, а не ищет себе другой и не идёт в лагерь.
			var was := G.vec(b.m.abed)
			var g := Doorway.of(q.village, was) if q._roofed(was) else {}
			if g.is_empty():
				b.walked += dt
				q.velocity = Vector3.ZERO
				q.state = "idle"
				return [Vector3.ZERO, 0.0]
			b.door_at = was
			b.gate = g
			b.walked = 0.0
			b.door_t = 5.0
			if not Doorway.inside(g, q.global_position) and G.flat(q.global_position).distance_to(G.flat(was)) < 6.0 and (q.newborn() or Rim.leap(q.global_position, was)):
				q.global_position = was
				q.reset_physics_interpolation()
		b.door_t -= dt
		if b.door_t <= 0.0:
			b.door_t = 5.0
			var at := room(b, q)
			if at != b.door_at:
				b.door_at = at
				b.gate = Doorway.of(q.village, at) if at != Vector3.INF else {}
				b.walked = 0.0
		if b.door_at == Vector3.INF or b.gate.is_empty() or b.walked > LOST:
			b.m.erase("abed")
			return []
		if Doorway.inside(b.gate, q.global_position + Vector3(0, 0.3, 0)):
			# Открыли запись среди ночи: он уже дома.
			_settle(b, q)
			return [Vector3.ZERO, 0.0]
		var foot: Vector3 = (b.gate.way as PackedVector3Array)[-1]
		var v := Brain.to(q, foot)
		if v.length() > 0.9:
			b.walked += dt
			if q.state in ["sit", "sleep"]:
				q._get_up()
			q.state = "walk"
			b._bed_at = foot
			b.bound = foot
			return [v.normalized(), 1.8]
		b.trip = Trip.walk(Doorway.back(b.gate))
		b.trip.after = func() -> void:
			if is_instance_valid(q) and not q.dead:
				_settle(b, q)
				_greet(b, q)
		return [Vector3.INF, 0.0]
	if how == "sleep" and q.state != "sleep":
		q.lodging = q._bunk()
		q.rolled = q._padded
	q.state = how
	return [Vector3.ZERO, 0.0]


static func _settle(b: Mate, q: Person) -> void:
	q.hearth = b.door_at
	q.home = b.door_at
	b.m.abed = G.arr(b.door_at)


## Свои рады: кто не спит, махнёт рукой.
static func _greet(b: Mate, q: Person) -> void:
	for o in G.folk.people:
		if is_instance_valid(o) and o != q and is_same(o.village, q.village) and not o.guest and o.state != "sleep" and o.global_position.distance_to(q.global_position) < 6.0:
			o.wave()
			G.snd.say(o, "hi", -4.0)
			return


## Остаётся ли он ещё в постели.
static func stays(b: Mate, q: Person) -> bool:
	return night() and _free_man(b, q) and q._roofed(q.hearth)


## Встал и вышел через дверь: дальше к своим.
static func out(b: Mate, q: Person) -> Array:
	if q.state in ["sit", "sleep"]:
		q.state = "idle"
	q._get_up()
	var g: Dictionary = Doorway.of(q.village, q.hearth)
	var from := q.hearth + Vector3(0, -0.35, 0)
	q.hearth = Vector3.INF
	b.m.erase("abed")
	b.door_t = 0.0
	b.door_at = Vector3.INF
	if g.is_empty():
		return [Vector3.ZERO, 0.0]  # дом разобрали: он и так на улице
	var way := Doorway.out(g, q.global_position)
	if way.is_empty() and G.flat(q.global_position).distance_to(G.flat(from)) < 4.5:
		way = (g.way as PackedVector3Array).duplicate()  # с кровати до порога
	if way.is_empty():
		return [Vector3.ZERO, 0.0]
	b.trip = Trip.walk(way)
	return [Vector3.INF, 0.0]
