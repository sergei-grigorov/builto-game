class_name Ward
extends RefCounted
## Хозяйство острога: осмотр перед тем, как запереть, чистка и мелкая починка, миска, счёт инструмента. Брёвна в стену ставят жители (см.
## Outcry.mend), а стражник сам выносит лишнее, засыпает подкоп лопатой и закрепляет расшатанное. Всё ногами и руками, на глазах.

const STUCK := 14.0  # столько стоит на месте - значит, застрял
const DISH := 0.5  # порций в миске: кормят дважды в день, а порция - сутки сытой жизни, см. Larder
const LATE := 80.0  # столько ждут несущего миску, потом шлют другого
const STALE := 0.45  # суток: нетронутую миску уносят
const FIND := 11.0  # с такого расстояния видно брошенный топор

var j: Jail
var chore := {}  # {kind, start, trip, drop}
var meal := {}  # {q, stage, t}
var _bad := {}  # кто не донёс
var _fails := 0
var _news := false  # еды нет: надо пойти и сказать
var _walk := 0.0
var _porter: Person = null  # несёт мешок с вещами узника
var _bag: Node3D = null  # этот мешок у поста
var _dish: Node3D = null
var _state := ""
var _ms := -9999
var _n := 0


func _init(of: Jail) -> void:
	j = of


func village() -> Dictionary:
	return G.folk.villages.get(j.on.get("v", ""), {})


# --- осмотр


## Что не так: hole - нет бревна или решётки, junk - внутри лишнее или заставлен проём, root - торчит пень или валун, pit - рыли,
## rough - пол буграми, shake - расшатано. Пусто - можно запирать.
func state(fresh := false) -> String:
	var now := Time.get_ticks_msec()
	if not fresh and now - _ms < 1500:
		return _state
	_ms = now
	var v := village()
	if j.on.is_empty() or v.is_empty():
		_state = ""
		return ""
	survey(v)
	_state = "hole" if not Outcry.holes(v, true).is_empty() else "junk" if not junk().is_empty() else "root" if not roots().is_empty() else "pit" if v.has("dug") or j.hole() > 0.4 else "rough" if float(j.bump()[0]) > BUMP else "shake" if j.broken() > 0 else ""
	return _state


const BUMP := 0.32  # бугор ниже этого под ногами не мешает


## Пни, валуны и кусты внутри: сруб поставили поверх них.
func roots() -> Array:
	var back := j._frame().affine_inverse()
	return G.flora.standing(G.vec(j.on.at), Jail.HALF * 1.5 + 1.0).filter(func(e: Dictionary) -> bool:
		var p := back * (e.p as Vector3)
		var m := Jail.HALF - 0.1 + (minf(float(e.r) * 0.6, 0.9) if e.t in ["rock", "stump"] else 0.0)  # валун под стеной торчит и внутрь
		return absf(p.x) < m and absf(p.z) < m and p.y > -1.2 and p.y < 1.5)


var _in := false
var _in_ms := -9999


## Есть ли дело внутри, для которого нужна открытая дверь. Дыра в стене ему не помеха: брёвна тем временем ставят жители.
func inner() -> bool:
	var now := Time.get_ticks_msec()
	if now - _in_ms > 1500:
		_in_ms = now
		_in = not junk().is_empty() or not roots().is_empty() or village().has("dug") or j.hole() > 0.4 or float(j.bump()[0]) > BUMP
	return _in


## Вскрыты ли стена или пол: есть ли узнику дорога наружу мимо двери.
func breach() -> bool:
	var v := village()
	return survey(v, false) > 0.0 or v.has("dug") or j.hole() > 0.4


## Сверить сруб с тем, каким его ставили. Чего нет - в список на починку, а note = false - только посчитать. Возвращает долю недостающего.
func survey(v: Dictionary, note := true) -> float:
	if not v.has("prison"):
		return 0.0
	var t := Transform3D(Basis(Vector3.UP, float(v.prison[1])), G.vec(v.prison[0]))
	var have := {}
	for id in G.build.structure.near(t.origin + Vector3(0, 1.0, 0), 4.8):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and p.v == null:
			(have.get_or_add(p.item, []) as Array).append(p)
	var all := 0
	var no := 0
	for q: Array in Jail.hut(1):
		if q[0] in ["thatch", "bedroll"] or q[3].has("gate") and (not j.gate.is_empty() or j.on.get("open", false)):
			continue
		all += 1
		var xf: Transform3D = t * (q[1] as Transform3D)
		if (have.get(q[0], []) as Array).any(func(p: Build.Piece) -> bool: return p.xf.origin.distance_squared_to(xf.origin) < 0.01 and absf(p.size.x - (q[2] as Vector3).x) < 0.12):
			continue
		no += 1
		if not note:
			continue
		var d: Dictionary = (q[3] as Dictionary).duplicate()
		d.folk = 1
		Outcry.lose(v, [q[0], xf, q[2], d], true, not v.has("haven"))  # сгоревшее никто не крал
	return float(no) / maxi(all, 1)


## Лишнее в камере и в проёме: [что, где в осях сруба].
func junk() -> Array:
	var out := []
	var back := j._frame().affine_inverse()
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion():
			continue
		var p := _inside(back * b.global_transform, b._size)
		if p != Vector3.INF:
			out.append([b, p])
	for id in G.build.structure.near(G.vec(j.on.at) + Vector3(0, 0.9, 0), 4.6):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk == 0 and p.v == null:
			var o := _inside(back * p.xf, p.size)
			if o != Vector3.INF:
				out.append([p, o])
	for f: Fire in G.fires.list:
		var o := _inside(back * f.global_transform, Vector3.ONE * 0.2)
		if o != Vector3.INF:
			out.append([f, o])
	for s: Sack in G.game.sacks:
		if is_instance_valid(s) and not s.has_meta("jail"):
			var o := _inside(back * s.global_transform, Vector3.ONE * 0.2)
			if o != Vector3.INF:
				out.append([s, o])
	# Сперва проём: иначе внутрь не войти.
	out.sort_custom(func(a: Array, b: Array) -> bool: return (a[1] as Vector3).z < (b[1] as Vector3).z)
	return out


## Ближняя к двери точка вещи, что внутри или в проёме. INF - не мешает.
static func _inside(xf: Transform3D, s: Vector3) -> Vector3:
	var best := Vector3.INF
	var along := xf.basis.x.normalized() * s.x if s.x >= s.z else xf.basis.z.normalized() * s.z
	for k in 9:
		var p := xf.origin + along * (k / 8.0 - 0.5) * 0.96
		var room := absf(p.x) < Jail.HALF - 0.12 and absf(p.z) < Jail.HALF - 0.12
		var door := absf(p.x) < 0.62 and p.z > -Jail.HALF - 0.45 and p.z < -Jail.HALF + 0.3
		if (room or door) and p.y > -0.7 and p.y < 1.9 and p.z < best.z:
			best = p
	return best


# --- работа стражника


## Есть ли ему что делать самому. Пусто - нечего.
func step(q: Person, dt: float) -> Array:
	if chore.is_empty() and not _next(q):
		return []
	if chore.has("trip"):
		if not (chore.trip as Trip).go(q, dt):
			return [Vector3.INF, 0.0]
		q.velocity = Vector3.ZERO
		chore.erase("trip")
		if chore.has("st"):
			# Вынес - кладёт в стороне от двери.
			_n += 1
			var at := _aside()
			var v := Brain.to(q, at)
			if v.length() > 1.0 and float(chore.get("late", 0.0)) < 9.0:
				chore.carry = at
				return [Vector3.ZERO, 0.0]
			_put(q)
		chore = {}
		_ms = -9999
		return [Vector3.ZERO, 0.0]
	if chore.has("carry"):
		chore.late = float(chore.get("late", 0.0)) + dt
		q._carry(str(chore.st.id))
		var v := Brain.to(q, chore.carry)
		if v.length() > 1.0 and float(chore.late) < 9.0:
			q.state = "walk"
			return [v.normalized(), 1.3]
		_put(q)
		chore = {}
		_ms = -9999
		return [Vector3.ZERO, 0.0]
	var to := Brain.to(q, chore.start)
	chore.late = float(chore.get("late", 0.0)) + dt
	if to.length() > 0.9 and float(chore.late) < 12.0:
		q.state = "walk"
		return [to.normalized(), 2.4]
	chore.trip = chore.go
	chore.late = 0.0
	return [Vector3.ZERO, 0.0]


func _aside() -> Vector3:
	# Сбоку от сруба может стоять забор или чужой дом: тогда с другой стороны или перед дверью поодаль.
	var p := Vector3.ZERO
	for o: Vector2 in [Vector2(-4.8, -1.6), Vector2(4.8, -1.6), Vector2(-3.6, -5.2), Vector2(3.8, -6.0)]:
		p = j._frame() * Vector3(o.x + signf(o.x) * 0.35 * (_n % 4), 0, o.y + 0.8 * (_n % 3))
		p.y = G.world.top(p.x, p.z)
		if Person.fits(p + Vector3(0, 0.05, 0)) and absf(p.y - j._frame().origin.y) < 1.5:
			break
	return p


func _put(q: Person) -> void:
	q._carry("")
	var st: Dictionary = chore.st
	if st.has("items"):
		(j.on.things as Array).append_array(st.items)
		return
	var p := q.global_position + Vector3(-sin(q._yaw), 0, -cos(q._yaw)) * 0.8
	var o := j._frame().affine_inverse() * p
	if absf(o.x) < Jail.HALF + 1.3 and o.z > -Jail.HALF - 1.3 and o.z < Jail.HALF + 1.3:
		p = q.global_position + (q.global_position - j._frame().origin).normalized() * Vector3(1, 0, 1) * 1.6  # не донёс: только не обратно в проём
	G.loose.drop(st, p + Vector3(0, 0.7, 0), Vector3(0, 0.3, 0)).set_meta("own", true)
	G.snd.at("place_wood", q.global_position, -4.0)


func _next(q: Person) -> bool:
	var t := j._frame()
	var v := village()
	if j.blaze.hot(v):
		return false  # в огонь за хламом не лезут
	if _shaken():
		return true
	if not j.on.get("open", false):
		return false  # заперто или запирают: внутрь ради уборки не лезут
	var me := j.inside(G.player.global_position)
	var list := junk()
	if not list.is_empty() and not me:
		var e: Array = list[0]
		var o: Vector3 = e[1]
		var way := PackedVector3Array([t * Jail.OUT])
		if o.z > -Jail.HALF + 0.25:
			way.append_array(PackedVector3Array([t * Jail.IN, t * Vector3(clampf(o.x, -1.5, 1.5), 0.05, clampf(o.z - 0.55, -Jail.HALF + 0.7, 1.4))]))
		var trip := Trip.work(way, [])
		trip.task = "dig"
		chore = {"kind": "junk", "start": t * (Jail.OUT + Vector3(0, 0, -0.5)), "go": trip}
		trip.acts = [{"t": 0.9, "face": t * o, "fn": func() -> void: trip.haul = _lift(e[0])}]
		return true
	var torn := roots() if not me else []
	if not torn.is_empty():
		_grub(torn[0])
		return true
	if v.has("dug") or j.hole() > 0.4:
		if me and G.player.global_position.y < t.origin.y - 0.35:
			return false  # сперва пусть вылезет
		var at := t.origin + t.basis * Vector3(0, 0, -0.4)
		if v.has("dug"):
			var e: Array = v.dug[0]
			at = Vector3(float(e[0]), float(e[2]), float(e[1]))
		var o := t.affine_inverse() * at
		var trip: Trip
		if absf(o.x) < Jail.HALF and absf(o.z) < Jail.HALF:
			trip = Trip.work(PackedVector3Array([t * Jail.OUT, t * Jail.IN, t * Vector3(clampf(o.x, -1.4, 1.4), 0.05, clampf(o.z - 0.7, -Jail.HALF + 0.6, 1.2))]), [])
			chore = {"kind": "pit", "start": t * (Jail.OUT + Vector3(0, 0, -0.5)), "go": trip}
		else:
			var side := at + (at - t.origin).normalized() * Vector3(1, 0, 1) * 0.7
			side.y = G.world.top(side.x, side.z)
			trip = Trip.work(PackedVector3Array([side]), [])
			chore = {"kind": "pit", "start": side, "go": trip}
		trip.task = "dig"
		trip.tool = "shovel_stone"
		trip.acts = [{"t": 5.0, "face": at, "fn": func() -> void: fill(v)}]
		return true
	var hump := j.bump()
	if float(hump[0]) > BUMP and not me:
		var trip := _within(hump[1])
		trip.task = "dig"
		trip.tool = "shovel_stone"
		trip.acts = [{"t": 6.0, "face": t * (hump[1] as Vector3), "fn": func() -> void:
			Jail.smooth(t)
			G.snd.any("dig", 3, t.origin, -2.0)}]
		chore = {"kind": "rough", "start": t * (Jail.OUT + Vector3(0, 0, -0.5)), "go": trip}
		return true
	return false


## Дорожка внутрь, к месту o в осях сруба: встать перед ним.
func _within(o: Vector3) -> Trip:
	var t := j._frame()
	return Trip.work(PackedVector3Array([t * Jail.OUT, t * Jail.IN, t * Vector3(clampf(o.x, -1.5, 1.5), 0.05, clampf(o.z - 0.8, -Jail.HALF + 0.7, 1.2))]), [])


## Пень рубит по корням и выворачивает, валун поддевает, а ямку тут же ровняет. Дрова и камень уносит за дверь.
func _grub(e: Dictionary) -> void:
	var t := j._frame()
	var trip := _within(t.affine_inverse() * (e.p as Vector3))
	var wood: bool = e.t != "rock"
	trip.task = "chop" if wood else "dig"
	trip.tool = "axe_stone" if wood else "pick_stone"
	trip.acts = [{"t": 6.0, "face": e.p, "fn": func() -> void:
			trip.task = "dig"
			trip.tool = "shovel_stone"},
		{"t": 4.0, "face": e.p, "fn": func() -> void:
			if e.t == "stump":
				G.flora.uproot(e.id)
			else:
				G.flora.remove(e.it, 900)
			Jail.smooth(t)
			chore.st = {"id": "log", "n": 1} if e.t in ["stump", "tree"] else {"id": "stone", "n": 3} if e.t == "rock" else {"id": "stick", "n": 2}
			trip.haul = str(chore.st.id)
			Fx.burst((e.p as Vector3) + Vector3(0, 0.3, 0), Color("6b5138"), 12, 2.0, 0.05)
			G.snd.any("dig", 3, e.p, -2.0)}]
	chore = {"kind": "root", "start": t * (Jail.OUT + Vector3(0, 0, -0.5)), "go": trip}


## Расшатанное закрепляют снаружи: подошёл к бревну и вбил клин.
func _shaken() -> bool:
	if j.broken() == 0:
		return false
	for id: int in j.on.ids:
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or float(p.data.get("shake", 0.0)) <= 0.3:
			continue
		var out := j._frame().affine_inverse() * p.xf.origin
		out = Vector3(signf(out.x), 0, 0) if absf(out.x) > absf(out.z) else Vector3(0, 0, signf(out.z))
		var side := p.xf.origin + j._frame().basis * out * 0.95
		side.y = G.world.top(side.x, side.z)
		var trip := Trip.work(PackedVector3Array([side]), [{"t": 3.0, "face": p.xf.origin, "fn": tighten}])
		chore = {"kind": "shake", "start": side, "go": trip}
		return true
	return false


## Закрепить всё расшатанное.
func tighten() -> void:
	for id: int in j.on.get("ids", []):
		var p: Build.Piece = G.build.parts.get(id)
		if p:
			p.data.erase("shake")
	G.snd.at("nail", j._frame() * Jail.OUT, -2.0)


## Взять в руки то, чему здесь не место. Отдаёт, что видно в руках.
func _lift(o: Variant) -> String:
	if not is_instance_valid(o):
		return ""
	if o is LooseItem:
		chore.st = (o as LooseItem).st.duplicate(true)
		for b in G.loose.same_near(o, 0.9):
			if b != o:
				chore.st.n = int(chore.st.get("n", 1)) + int(b.st.get("n", 1))
			b.queue_free()
	elif o is Sack:
		chore.st = {"id": "rope", "n": 1, "items": (o as Sack).items}
		G.game.sacks.erase(o)
		(o as Sack).queue_free()
	elif o is Fire:
		chore.st = {"id": "stick", "n": 1}
		G.fires.drop(o)
	elif o is Build.Piece:
		var p: Build.Piece = o
		if not G.build.parts.has(p.id):
			return ""
		chore.st = G.build.stack_of(p)
		G.build.spill(p)
		G.build.lifting = true
		G.build.remove(p.id)
		G.build.lifting = false
	if chore.get("st", {}).get("id", "") == "axe_stone" and j.on.has("short"):
		j.on.erase("short")
		G.say(Lang.t("Стражник нашёл топор"), "bad")
	return str(chore.get("st", {}).get("id", ""))


## Пока чистят, ничего не потерялось бы: бросил на полдороге - положит, где стоит.
func drop(q: Person) -> void:
	if chore.has("trip"):
		(chore.trip as Trip).acts = []
	if chore.has("st") and q:
		_put(q)
	chore = {}


# --- копка


## Рыли у острога: место и какой была земля. Срезанный самой игрой порог сюда не попадает.
static func dug(v: Dictionary, at: Vector3) -> void:
	var list: Array = v.get_or_add("dug", [])
	for e: Array in list:
		if Vector2(float(e[0]) - at.x, float(e[1]) - at.z).length() < 0.35:
			return
	list.append([snappedf(at.x, 0.01), snappedf(at.z, 0.01), snappedf(G.world.top(at.x, at.z), 0.01)])


func fill(v: Dictionary) -> void:
	for e: Array in v.get("dug", []):
		for o: Vector2 in [Vector2.ZERO, Vector2(0.25, 0), Vector2(-0.25, 0), Vector2(0, 0.25), Vector2(0, -0.25)]:
			var x := float(e[0]) + o.x
			var z := float(e[1]) + o.y
			var n := 0
			while G.world.top(x, z) < float(e[2]) - 0.05 and n < 24:
				G.terrain.pour(Vector3(x, G.world.top(x, z), z), 0.09, 2)
				n += 1
	v.erase("dug")
	if not j.on.is_empty():
		j.mend()
		Jail.smooth(j._frame())
	G.snd.any("dig", 3, j._frame() * Vector3.ZERO if not j.on.is_empty() else G.vec(v.prison[0]), -2.0)
	_ms = -9999


# --- миска


## Раз в кадр, пока узник сидит: кто несёт, где стоит, не пора ли унести.
func serve(dt: float) -> void:
	_show()
	if not j.on.has("due"):
		return
	if meal.is_empty() and Larder.food(village()) < dish():
		# В деревне пусто: стражник придёт и скажет, один раз за приём пищи. Появится еда - понесут.
		if int(j.on.get("bare", -1)) != Jail._meal_no():
			j.on.bare = Jail._meal_no()
			_news = true
		return
	if meal.is_empty():
		var q := _bearer()
		if q == null:
			return
		# Двое не донесли - стражник берёт миску у себя на посту: от поста до решётки дорога есть всегда.
		meal = {"q": q, "stage": "fetch" if q != j.guard else "post", "t": 0.0, "w": 0.0}
		return
	meal.t = float(meal.t) + dt
	var q: Variant = meal.q
	var ok: bool = is_instance_valid(q) and not (q as Person).dead and float(meal.t) < LATE and ((q as Person).brain is Bearer or q == j.guard)
	if ok:
		# Топчется на месте - ждать до конца срока незачем.
		var d := (q as Person).global_position.distance_to(meal.get("was", Vector3.INF))
		meal.idle = 0.0 if d > 0.8 or meal.stage in ["scoop", "put"] else float(meal.get("idle", 0.0)) + dt
		if d > 0.8:
			meal.was = (q as Person).global_position
		ok = float(meal.idle) < STUCK
	if ok:
		return
	_fails += 1
	if is_instance_valid(q):
		_bad[(q as Person).index] = true
	stop()


## Сколько порций берут из запасов деревни: узнику и тем, кто сидит с ним. Не выработал норму - вполовину.
func dish() -> float:
	var n := 0.5 if j.on.get("half", false) else 1.0
	for o in G.folk.people:
		if is_instance_valid(o) and (o.brain is Jail.Inmate or o.brain is Jail.Convict) and j.inside(o.global_position):
			n += 1.0
	return DISH * n


## Стражник без миски: подходит к решётке и говорит, что есть нечего.
func tell(q: Person, _dt: float) -> Array:
	var to := Brain.to(q, _place())
	_walk += _dt
	if to.length() > 1.6 and _walk < 25.0:
		q.state = "walk"
		return [to.normalized(), 1.7]
	_walk = 0.0
	_news = false
	if j.on.has("due") and Larder.food(village()) < dish():
		G.snd.say(q, "no")
		G.say(Lang.t("Стражник: сегодня без каши, самим есть нечего"), "bad")
	return [Vector3.ZERO, 0.0]


func stop() -> void:
	var q: Variant = meal.get("q")
	if meal.has("took"):
		Larder.add(meal.v, float(meal.took))  # не донёс: каша вернулась в котёл
	if is_instance_valid(q):
		Convoy._tray(q, false)
		if (q as Person).brain is Bearer:
			(q as Person).brain.done = true
	meal = {}


## Кто понесёт: свободный житель поближе. Не донёс или нет никого - сам стражник: узник без еды не останется.
func _bearer() -> Person:
	var best: Person = null
	var bd := 60.0
	var at := G.vec(j.on.at)
	for q in G.folk.people:
		if not is_instance_valid(q) or not is_same(q.village, village()) or q.kid or q.guest or q.dead or q.brain != null or q.state == "sleep" or q.alarm.size() > 0 or _bad.has(q.index) or q.inbound != Vector3.INF or q._talk > 0.0 or q.role == "trader" or q._load.visible:
			continue
		var d := q.global_position.distance_to(at)
		d += 25.0 if Chase.roofed(q.global_position) else 0.0  # кто на улице, тот и ближе
		if d < bd:
			bd = d
			best = q
	if best and _fails < 2:
		best._drop_steps()
		best._get_up()
		var b := Bearer.new()
		b.ward = self
		best.brain = b
		return best
	return j.guard if is_instance_valid(j.guard) and not j.on.has("nab") else null


## Кадр того, кто несёт: к огню, зачерпнуть, к решётке, просунуть.
func carry(q: Person, dt: float) -> Array:
	var v := village()
	if not meal.has("out"):
		meal.out = Chase.way_out(q)  # позвали из дома: сперва выйти в свою дверь
	if meal.out != null:
		if (meal.out as Trip).go(q, dt):
			meal.out = null
			q.velocity = Vector3.ZERO
		return [Vector3.INF, 0.0]
	meal.w = float(meal.w) + dt
	match str(meal.stage):
		"post":
			var to := Brain.to(q, G.vec(j.on.post))
			if to.length() > 1.6 and float(meal.w) < 12.0:
				q.state = "walk"
				return [to.normalized(), 2.2]
			meal.stage = "scoop"
			meal.w = 0.0
		"fetch":
			var to := Brain.to(q, v.fire)
			if to.length() > 2.2 and (to.length() > 4.0 or float(meal.w) < 45.0):  # у огня бывает тесно
				q.state = "walk"
				return [to.normalized(), 2.2]
			meal.stage = "scoop"
			meal.w = 0.0
		"scoop":
			q.state = "idle"
			if float(meal.w) > 1.6:
				var n := dish()
				if Larder.food(v) < n:
					stop()  # пока шёл, котёл опустел
					return [Vector3.ZERO, 0.0]
				Larder.add(v, -n)
				meal.took = n
				meal.v = v
				Convoy._tray(q, true)
				G.snd.at("splash1", q.global_position, -14.0)
				meal.stage = "bring"
				meal.w = 0.0
		"bring":
			var at := _place()
			var to := Brain.to(q, at)
			if to.length() > (1.15 if not j.on.has("yard") else 1.7) and (to.length() > 2.0 or float(meal.w) < 60.0):
				q.state = "walk"
				return [to.normalized(), 1.7]
			q._yaw = atan2(-to.x, -to.z)
			meal.stage = "put"
			meal.w = 0.0
		"put":
			q.state = "work"
			if q.brain:
				q.brain.task = ""
			if float(meal.w) > 1.1:
				Convoy._tray(q, false)
				meal.erase("took")
				placed(q)
				stop()
	return [Vector3.ZERO, 0.0]


## Где встанет миска: за решёткой у порога, а под открытым небом - перед узником.
func _place() -> Vector3:
	if j.on.has("yard"):
		return G.player.global_position
	return j._frame() * Vector3(0.28, 0, -Jail.HALF - 0.55)


func placed(q: Person) -> void:
	var at := j._frame() * Vector3(0.28, 0.35, -Jail.HALF + 0.55)
	if j.on.has("yard"):
		var d := (q.global_position - G.player.global_position) * Vector3(1, 0, 1)
		at = G.player.global_position + d.normalized() * 0.7 + Vector3(0, 0.4, 0)
	var h := G.ray(at + Vector3(0, 0.3, 0), at - Vector3(0, 1.4, 0), G.LAYER_TERRAIN | G.LAYER_BUILD)
	if not h.is_empty():
		at = h.position
	var half: bool = j.on.get("half", false)
	j.on.bowl = {"at": G.arr(at), "t": G.sky.time, "half": half}
	j.on.fed = Jail._meal_no()
	j.on.erase("due")
	j.on.erase("bare")
	_news = false
	_bad.clear()
	_fails = 0
	if is_instance_valid(_dish):
		_dish.queue_free()
	_dish = null
	_show()
	G.snd.any("creak", 3, at)
	G.say(Lang.t("%s: ешь. Норму не сделал - вот тебе полмиски и полковша") % q.pname if half else Lang.t("%s: каша и вода, ешь") % q.pname, "" if half else "ok")
	G.player.acts.dirty = true
	# Сокамерникам тоже.
	for o in G.folk.people:
		if is_instance_valid(o) and (o.brain is Jail.Inmate or o.brain is Jail.Convict) and j.inside(o.global_position):
			o.dine(9.0, "porridge")


func _show() -> void:
	if not j.on.has("bowl"):
		if is_instance_valid(_dish):
			_dish.queue_free()
		_dish = null
		return
	if is_instance_valid(_dish) or G.flat(G.vec(j.on.bowl.at) - G.player.global_position).length() > 40.0:
		return
	_dish = Node3D.new()
	G.folk.add_child(_dish)
	_dish.global_position = G.vec(j.on.bowl.at)
	if not j.on.bowl.has("ate"):
		G.item_model({"id": "stew", "n": 1}, _dish)
	else:
		G.item_model({"id": "bowl" if Items.has("bowl") else "stew", "n": 1}, _dish)
	var k := Node3D.new()
	k.position = Vector3(0.24, 0, 0.05)
	_dish.add_child(k)
	G.item_model({"id": "tea_cup", "n": 1}, k)


## Вещи узника видны: по дороге в острог мешок несёт стражник, потом мешок стоит у поста.
func pack() -> void:
	var on := j.on
	var full: bool = not (on.things as Array).is_empty() and not on.out
	var led: bool = full and (on.has("hand") or on.get("go", "") in ["in", "yard"] and on.get("why", "") == "arrest") and is_instance_valid(j.guard) and chore.is_empty()
	if led:
		if _porter != j.guard:
			_drop_pack()
			_porter = j.guard
		_porter._carry("sack")
	elif _porter != null:
		_drop_pack()
	if not full or led:
		if is_instance_valid(_bag):
			_bag.queue_free()
		_bag = null
	elif not is_instance_valid(_bag):
		_bag = Node3D.new()
		G.folk.add_child(_bag)
		var p := G.vec(on.post) + Basis(Vector3.UP, float(on.yaw)) * Vector3(0.7, 0, 0.3)
		p.y = G.world.top(p.x, p.z)
		_bag.global_position = p
		G.model("sack", _bag)


func _drop_pack() -> void:
	if is_instance_valid(_porter):
		_porter._carry("")
	_porter = null
	if is_instance_valid(_bag):
		_bag.queue_free()
	_bag = null


func by_bowl() -> bool:
	return j.on.has("bowl") and G.vec(j.on.bowl.at).distance_to(G.player.global_position) < 2.3


func eat() -> void:
	if not by_bowl() or j.on.bowl.has("ate"):
		return
	j.on.bowl.ate = true
	G.player.food = minf(100.0, G.player.food + (14.0 if j.on.bowl.half else 28.0))
	G.player.hands.swing("eat", 1.1, Callable())
	G.snd.any("eat", 1, G.player.global_position)
	if is_instance_valid(_dish):
		_dish.queue_free()
	_dish = null
	_show()
	G.player.acts.dirty = true


func drink() -> void:
	if not by_bowl() or j.on.bowl.has("drank"):
		return
	j.on.bowl.drank = true
	G.player.thirst = minf(100.0, G.player.thirst + (26.0 if j.on.bowl.half else 48.0))
	G.snd.any("drink", 1, G.player.global_position)
	G.player.acts.dirty = true


## Обход: пустую посуду забирают, нетронутую - когда остынет.
func collect() -> void:
	if j.on.has("bowl") and (j.on.bowl.has("ate") and j.on.bowl.has("drank") or G.sky.time - float(j.on.bowl.t) > STALE):
		j.on.erase("bowl")
		_show()
		G.snd.any("creak", 3, j._frame() * Jail.OUT, -8.0)


# --- топор


## Лежит ли выданный топор там, где его видно с этого места.
static func axe(q: Person, far := FIND) -> LooseItem:
	var eye := q.global_position + Vector3(0, 1.5, 0)
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or b.st.id != "axe_stone" or b.global_position.distance_to(q.global_position) > far:
			continue
		if G.ray(eye, b.global_position + Vector3(0, 0.12, 0), G.LAYER_TERRAIN | G.LAYER_BUILD).is_empty():
			return b
	return null


func clear() -> void:
	stop()
	_drop_pack()
	_news = false
	chore = {}
	_bad.clear()
	_fails = 0
	if is_instance_valid(_dish):
		_dish.queue_free()
	_dish = null


## Житель несёт миску узнику.
class Bearer extends Brain:
	var ward: Ward

	func _init() -> void:
		polite = true

	func label(q: Person) -> String:
		return q.title() + "\n" + Lang.t("Несёт еду в острог")

	func drive(q: Person, dt: float) -> Array:
		if ward.meal.get("q") != q or ward.j.on.is_empty() or ward.j.on.has("nab"):
			Convoy._tray(q, false)
			if ward.meal.get("q") == q:
				ward.meal = {}
			done = true
			return [Vector3.ZERO, 0.0]
		return ward.carry(q, dt)
