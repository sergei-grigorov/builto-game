class_name Comings
extends RefCounted
## Откуда в ближнем круге берутся люди и куда деваются. Никто не возникает на глазах: человек выходит из двери дома, из-за стены,
## из-за холма или из-за спины игрока и дальше идёт ногами. Уходит так же, см. Leaver.

const STEP := 1.9  # м/с: идёт по делу, а не гуляет
const LATE := 200.0  # с: дольше к месту не идут, берутся за дело откуда дошли


## Стоит ли это место на судне или в лодке: оттуда ногами не выйти и туда не войти.
static func aboard(p: Vector3) -> bool:
	if not G.ray(p + Vector3(0, 0.6, 0), p - Vector3(0, 3.6, 0), G.LAYER_VEHICLE).is_empty():
		return true
	var l := G.world.water_level(p.x, p.z)
	return l > -900.0 and l - G.world.top(p.x, p.z) > 0.25 and Brain.footing(p) < l + 0.2


## За спиной и не вплотную: оттуда человек мог подойти и сам.
static func behind(p: Vector3) -> bool:
	var cam := G.player.camera.global_transform
	var v := (p - cam.origin) * Vector3(1, 0, 1)
	var f := -cam.basis.z * Vector3(1, 0, 1)
	return v.length() > 18.0 and f.length() > 0.05 and v.normalized().dot(f.normalized()) < 0.25


## Откуда выйти тому, кому надо в p: [место, дорожка через дверь, дверь]. Если p не на виду, это само p.
static func source(v: Dictionary, p: Vector3) -> Array:
	if not G.player.active or Rim.hidden(p) or behind(p):
		return [p, PackedVector3Array(), {}]
	# Идут обычно по нескольку человек в одно место: дорогу ищут одну на всех, поиск стоит несколько миллисекунд.
	var key := [v.get("id", ""), roundi(p.x / 6.0), roundi(p.z / 6.0)]
	var now := Time.get_ticks_msec()
	if key == _key and now < _until and (behind(_last[0]) or Rim.hidden(_last[0])):
		return [_last[0], (_last[1] as PackedVector3Array).duplicate(), _last[2]]
	_last = _search(v, p)
	_key = key
	_until = now + 2500
	return [_last[0], (_last[1] as PackedVector3Array).duplicate(), _last[2]]


static var _key: Array = []
static var _until := 0
static var _last: Array = []


static func _search(v: Dictionary, p: Vector3) -> Array:
	var in_ := indoors(v, p)
	if not in_.is_empty():
		return in_
	var me := G.flat(G.player.global_position)
	var back := G.player.camera.global_basis.z * Vector3(1, 0, 1)
	back = back.normalized() if back.length() > 0.05 else Vector3.BACK
	for wet: bool in [false, true]:  # сперва то, откуда к месту нет воды
		for r: float in [16.0, 27.0]:
			for i in 8:
				var a := i * TAU / 8.0 + r
				var o := p + Vector3(cos(a), 0, sin(a)) * r
				if _good(o, p, wet):
					return [Vector3(o.x, G.world.top(o.x, o.z), o.z), PackedVector3Array(), {}]
		for r: float in [40.0, 60.0, Rim.MAN + 3.0]:
			for i in 7:
				var o := G.player.global_position + back.rotated(Vector3.UP, (i + 1) / 2 * 0.3 * (1 if i % 2 else -1)) * r
				if _good(o, p, wet):
					return [Vector3(o.x, G.world.top(o.x, o.z), o.z), PackedVector3Array(), {}]
	# Кругом вода или голое поле: с самого края видимости, со стороны дома.
	for i in 16:
		var d := (G.flat(v.get("p", p) as Vector3) - me).normalized() if v.has("p") else Vector2.RIGHT
		var o := me + d.rotated((i + 1) / 2 * 0.4 * (1 if i % 2 else -1)) * (Rim.MAN + 3.0)
		if G.world.water_level(o.x, o.y) < -900.0:
			return [Vector3(o.x, G.world.top(o.x, o.y), o.y), PackedVector3Array(), {}]
	return [p, PackedVector3Array(), {}]


static func _good(o: Vector3, p: Vector3, wet: bool) -> bool:
	if G.world.water_level(o.x, o.z) > -900.0:
		return false
	o.y = G.world.top(o.x, o.z)
	return (behind(o) or Rim.hidden(o)) and (wet or not Ford.crosses(o, p)) and (not G.terrain.loaded(o) or Person.fits(o + Vector3(0, 0.1, 0)))


## Ближайший к p дом, откуда можно выйти в дверь, пока игрок не видит комнаты.
static func indoors(v: Dictionary, p: Vector3) -> Array:
	var list := []
	for d: Vector3 in G.folk.dwellings(v) if v.has("done") else []:
		if d.distance_to(p) < 70.0 and d.distance_to(G.player.global_position) > 3.6:
			list.append(d)
	list.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(p) < b.distance_squared_to(p))
	for d: Vector3 in list.slice(0, 5):
		var home := d + Vector3(0, 0.4, 0)
		if not Rim.hidden(home):
			continue
		var gate := Doorway.of(v, home)
		if gate.is_empty():
			continue
		var way := Doorway.out(gate, home) if Doorway.inside(gate, home) else PackedVector3Array()
		if not way.is_empty():
			return [home - Vector3(0, 0.1, 0), way, gate]
	return []


## Поставить человека туда, откуда он выйдет, и послать к месту. walk - к месту он идёт сам, своей волей.
static func bring(q: Person, p: Vector3, walk := false) -> void:
	var s := source(q.village, p)
	q.global_position = (s[0] as Vector3) + Vector3(0, 0.1, 0)
	if not (s[1] as PackedVector3Array).is_empty():
		q._gate = s[2]
		q._way = s[1]
		q._exit = true
	if not walk and G.flat(q.global_position).distance_to(G.flat(p)) > 1.5:
		q.inbound = p
		q._in_for = q.brain
	q.reset_physics_interpolation()


## Тот же человек ещё не ушёл с глаз: зовут его, а второй такой же не выходит.
static func recall(v: Dictionary, i: int, role: String, wear: String, p: Vector3) -> Person:
	for q in G.folk.people:
		if is_instance_valid(q) and q.brain is Leaver and q.index == i and is_same(q.village, v) and q.role == role and q.wear == wear and not q.dead and not q.kid \
				and not (q.brain as Leaver).away() and G.flat(q.global_position).distance_to(G.flat(p)) < 60.0:
			return q
	return null


## Уходит из деревни насовсем: стоит с узлом и ждёт своих. Ватага заберёт его как есть, см. Exodus.depart. Не забрала - уходит сам.
class Parting extends Brain:
	var _t := 0.0

	func _init() -> void:
		polite = true

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("собирается в дорогу")]

	func drive(_q: Person, dt: float) -> Array:
		_t += dt
		done = _t > 4.0
		return [Vector3.ZERO, 0.0]


static func part(q: Person) -> void:
	q._drop_steps()
	q._get_up()
	q.guest = true
	q.state = "idle"
	var b := Parting.new()
	b.ghost = true
	q.brain = b


## Кто из уходящих ещё ждёт своих.
static func parting(village: String, i: int) -> Person:
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and (q as Person).brain is Parting and (q as Person).index == i and str((q as Person).village.get("id", "")) == village:
			return q
	return null


## Пришёл жить: тот же человек, под новым номером. Дальше он обычный житель, см. Folk._people. Деревня далеко и спит - зайдёт в дом.
static func settle(q: Person, v: Dictionary, i: int) -> void:
	q._drop_steps()
	q._get_up()
	q.poles = 0
	q.inbound = Vector3.INF
	q.village = v
	q.index = i
	q.seed_v = Kin.seed_of(v, i)
	if not G.folk._live.has(v.id):
		q.brain = null
		q.depart()
		return
	q.brain = null
	q.guest = false
	q.state = "idle"
	q._t = 0.0
	for r: Dictionary in Kin.of(v):
		if int(r.i) == i:
			q.role = str(r.get("r", q.role))
	var homes := G.folk.elder.vacant(v, G.folk.dwellings(v))
	q.home = (homes[i % homes.size()] if not homes.is_empty() else v.fire + Vector3(2, 0, 0)) + Vector3(0, 0.4, 0)
	q.job = G.folk._job(v, q.role, i)
