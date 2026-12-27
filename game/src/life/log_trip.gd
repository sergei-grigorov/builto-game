class_name LogTrip
extends RefCounted
## Ходка отряда за дальним лесом. Рядом всё вырублено - часть людей уходит в настоящий лес в округе, рубит, при нужде ночует и
## возвращается с брёвнами: сплавом, если между лесом и складом вода, иначе на плечах. На виду это живые люди, вдали - только счёт
## по светлому времени. Исчезают и появляются далеко и не на глазах. В лесу после них остаются пни и стоянка.
## Кто ушёл, помечен m.haul_away = номер ходки: по этой метке он и в запись попадает, второго списка людей нет.

const NEAR := 75.0  # ближние деревья носят поодиночке
const SHOW := 85.0
const HIDE := 98.0
const PACE := 1.5
const FELL := 60.0  # секунд одному на дерево, из него три бревна
const FOOT := 5  # брёвен на человека пешком
const RAFT := 8  # и сплавом
const DAWN := 5.6
const DUSK := 20.4
const JOBS: Array[String] = ["ship", "timber", "log", "plank", "own", "make", "stock", "house"]

var list: Array = []  # {id, at, home, a, b, stage, k, want, got, cut, stop, last}. stage: out - идут, cut - рубят, back - несут; k - сколько прошли
var _s: WeakRef
var _seek := false  # лес сейчас ищет рабочий поток
var _found := {}  # найденный лес: {at, way}. Пусто - ещё не искали или он вырублен
var _bare: Array = []  # здесь уже вырубили: [точка, радиус]


func _init(s: Squad) -> void:
	_s = weakref(s)


# --- светлое время


## Сколько суток светлого времени прошло к часу t.
static func _sun(t: float) -> float:
	return floorf(t) * (DUSK - DAWN) / 24.0 + clampf((t - floorf(t)) * 24.0 - DAWN, 0.0, DUSK - DAWN) / 24.0


## Когда закончат дело на sec секунд, если ночью спят.
static func after(t: float, sec: float) -> float:
	var day := (DUSK - DAWN) / 24.0
	var f := _sun(t) + sec / Sky3D.DAY
	return floorf(f / day) + DAWN / 24.0 + fmod(f, day)


## «завтра к полудню»
static func when(t: float) -> String:
	var n := int(floorf(t) - floorf(G.sky.time))
	var h := (t - floorf(t)) * 24.0
	var part := Lang.t("к утру") if h < 10.0 else Lang.t("к полудню") if h < 14.0 else Lang.t("к вечеру") if h < 19.0 else Lang.t("к ночи")
	return Lang.t("сегодня %s") % part if n <= 0 else Lang.t("завтра %s") % part if n == 1 else Lang.t("через %d дн. %s") % [n, part]


# --- собраться


## Далёкое ли это дерево: за таким ходят артелью.
func far(it: Dictionary) -> bool:
	var s: Squad = _s.get_ref()
	return s.host == null and s.depot != Vector3.INF and (it.is_empty() or G.flat((it.p as Vector3) - s.depot).length() > NEAR)


## Сколько брёвен ещё нужно.
func lack() -> int:
	var s: Squad = _s.get_ref()
	if not s.yard.line.is_empty():
		var t := s.yard.timber()
		return maxi(1, int(t.need) - int(t.have))
	return 12


## Свободные для ходки. Кто на привале, под стражей, в карауле или ослаб, остаётся.
func _spare() -> Array:
	var s: Squad = _s.get_ref()
	return s.mates.filter(func(m: Dictionary) -> bool: return m.job in JOBS and not m.has("haul_away") and not m.has("foray") and not m.has("halt") and not m.has("held") and not m.get("out", false) and not m.get("weak", false) and not m.get("watch", false) and not m.get("away", false) and s.person(m) != null)


## Собраться за лесом. true - ходка идёт или собирается, самому туда бежать не надо.
func gather() -> bool:
	if _seek or not list.is_empty():
		return true
	var s: Squad = _s.get_ref()
	var h := G.sky.hour()
	if h < DAWN or h > 16.5 or Folk.storm():
		return false
	if _found.is_empty():
		_seek = true
		var c := s.depot
		var full := Lumber._camps() + _bare
		var towns := G.folk.villages.values().filter(func(v: Dictionary) -> bool: return v.has("p")).map(func(v: Dictionary) -> Array: return [G.flat(v.p), 75.0])
		G.job(func() -> void:
			var f := forest(c, full + towns)
			f.append_array(forest(c, full + towns, 380.0, 12.0))
			f.append(beyond(c))
			_judge.bind(f).call_deferred())
		return true
	return _leave(_spare())


## Леса вокруг, лучшие первыми: на суше, ровно, и дорога туда сухая или по воде.
static func forest(c: Vector3, full: Array, from := 95.0, step := 5.0) -> Array:
	var out := []
	for i in 54:
		var a := i * 2.4
		var r := from + i * step
		var p := c + Vector3(cos(a), 0, sin(a)) * r
		if not Exodus.land(p.x, p.z) or not G.world.biome(p.x, p.z) in [2, 3, 4] or full.any(func(q: Array) -> bool: return (q[0] as Vector2).distance_to(G.flat(p)) < float(q[1])):
			continue
		var d := G.folk._slope(p, 5.0)
		if d.y - d.x > 2.6:
			continue
		p.y = G.world.top(p.x, p.z)
		var way := Rafting.route(p, c)
		if way.is_empty() and not Exodus._dry(p, c):
			continue
		out.append({"at": p, "way": way, "s": r + (0.0 if not way.is_empty() else 30.0) + (d.y - d.x) * 8.0})
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.s < y.s)
	return out.slice(0, 8)


## Леса в округе нет вовсе: уходят за край знакомых мест, туда, куда ведёт сухая дорога. Дальше только срок.
static func beyond(c: Vector3) -> Dictionary:
	var best := c + Vector3(700, 0, 0)
	for i in 24:
		var p := c + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (780.0 - i * 20.0)
		if Exodus.land(p.x, p.z) and Exodus._dry(p, c):
			best = p
			break
	return {"at": best, "way": {}, "deep": true}


## Живые деревья вокруг места, ближние первыми.
static func trees(at: Vector3, far_ := 42.0) -> Array:
	var out := []
	var n := ceili(far_ / Flora.CELL)
	for x in range(-n, n + 1):
		for z in range(-n, n + 1):
			for it: Dictionary in G.flora.items_of(Flora.cell(at) + Vector2i(x, z)):
				var d: Dictionary = FloraDefs.LIST[it.k]
				if d.t == "tree" and float(d.len) > 0.0 and d.log != "" and not it.get("young", false) and G.flat((it.p as Vector3) - at).length() < far_:
					out.append(it)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.p as Vector3).distance_squared_to(at) < (b.p as Vector3).distance_squared_to(at))
	return out


func _judge(all: Array) -> void:
	_seek = false
	if _s.get_ref() == null:
		return
	for f: Dictionary in all:
		if f.has("deep") or trees(f.at).size() >= 8:
			_found = f
			return


func _leave(men: Array) -> bool:
	var s: Squad = _s.get_ref()
	if men.is_empty():
		return false
	# Первыми идут незанятые; хотя бы один остаётся, если есть кому.
	men.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return s.person(a)._steps.size() < s.person(b)._steps.size())
	var by_raft := not (_found.way as Dictionary).is_empty()
	var each := RAFT if by_raft else FOOT
	var n := clampi(ceili(lack() / float(each)), 1, clampi(int(men.size() * 0.7), 1, 6))
	var id := 1 + (randi() & 0xffffff)
	for m: Dictionary in men.slice(0, n):
		m.haul_away = id
	var t := {"id": id, "at": G.arr(_found.at), "home": G.arr(s.depot), "stage": "out", "k": 0.0, "want": n * each, "got": 0, "cut": 0.0, "stop": "", "last": G.sky.time}
	if by_raft:
		t.a = G.arr(_found.way.a)
		t.b = G.arr(_found.way.b)
	if _found.has("deep"):
		t.deep = true
		_found = {}  # в другой раз поищут снова: лес подрастает
	list.append(t)
	return true


# --- счёт


func _men(t: Dictionary) -> Array:
	var s: Squad = _s.get_ref()
	return s.mates.filter(func(m: Dictionary) -> bool: return int(m.get("haul_away", 0)) == int(t.id))


func _way(t: Dictionary) -> float:
	return G.flat(G.vec(t.at) - G.vec(t.home)).length()


## Когда будут дома.
func due(t: Dictionary) -> float:
	var way := _way(t)
	var sec := 0.0
	match str(t.stage):
		"out":
			sec = (way - float(t.k) + way) / PACE + _work(t)
		"cut":
			sec = _work(t) + way / PACE
		"back":
			sec = maxf(0.0, way - float(t.k)) / PACE
	return after(G.sky.time, sec)


func _work(t: Dictionary) -> float:
	return maxf(0.0, int(t.want) - int(t.got)) / 3.0 * FELL / maxi(1, _men(t).size())


func note() -> String:
	var out: Array[String] = []
	for t: Dictionary in list:
		out.append(Lang.t("За лесом: %s, вернутся %s") % [", ".join(_men(t).map(func(m: Dictionary) -> String: return str(m.name))), when(due(t))])
	return ". ".join(out)


func trip(m: Dictionary) -> Dictionary:
	for t: Dictionary in list:
		if int(t.id) == int(m.get("haul_away", 0)):
			return t
	return {}


func tick() -> void:
	var s: Squad = _s.get_ref()
	for m: Dictionary in s.mates:
		if m.has("haul_away") and trip(m).is_empty():
			m.erase("haul_away")
	for t: Dictionary in list.duplicate():
		_step(t)


## Где сейчас те, кого не видно.
func _where(t: Dictionary) -> Vector3:
	var a := G.vec(t.home) if t.stage == "out" else G.vec(t.at)
	var b := G.vec(t.at) if t.stage == "out" else G.vec(t.home)
	var p := a if t.stage == "cut" else a.lerp(b, clampf(float(t.k) / maxf(1.0, _way(t)), 0.0, 1.0))
	p.y = maxf(G.world.top(p.x, p.z), G.world.water_level(p.x, p.z))
	return p


func _step(t: Dictionary) -> void:
	var s: Squad = _s.get_ref()
	var me := G.player.global_position
	var sun := maxf(0.0, _sun(G.sky.time) - _sun(float(t.last))) * Sky3D.DAY
	t.last = G.sky.time
	var men := _men(t)
	for m: Dictionary in men.duplicate():
		m.near = G.sky.time  # ушли по делу, а не брошены
		m.fed = maxf(float(m.fed), G.sky.time - Squad.MEAL * 0.8)  # еда у них с собой
		if not m.job in JOBS and s.person(m):
			m.erase("haul_away")  # позвали или дали другое дело, а он на виду: ходка для него кончена
			men.erase(m)
	if men.is_empty():
		_close(t)
		return
	# Заказ отменили или всех позвали: бросают рубить и идут назад.
	if t.stage != "back" and men.all(func(m: Dictionary) -> bool: return not m.job in JOBS or m.job in ["ship", "timber"] and s.yard.o.is_empty()):
		_home(t)
	var bodies := men.filter(func(m: Dictionary) -> bool: return s.person(m) != null)
	# Скрылись из виду - дальше по часам.
	for m: Dictionary in bodies.duplicate():
		var q := s.person(m)
		var d := q.global_position.distance_to(me)
		if d > 170.0 or d > HIDE and not q._steps.any(func(e: Dictionary) -> bool: return e.has("ride")) and not Brain.seen(q.global_position + Vector3(0, 1, 0), 160.0):
			if t.stage != "cut":
				t.k = maxf(float(t.k), minf(_way(t), G.flat(q.global_position - G.vec(t.home if t.stage == "out" else t.at)).length()))
			s._free(q)
			G.folk.people.erase(q)
			q.queue_free()
			bodies.erase(m)
	var p := _where(t)
	if G.flat(p - me).length() < SHOW and not (t.has("deep") and t.stage == "cut") and (bodies.is_empty() or t.stage == "cut" and bodies.size() < men.size()):
		_show(t, men, p)
		return
	if not bodies.is_empty():
		return  # пока хоть один на виду, время за них не считают
	match str(t.stage):
		"out":
			t.k = float(t.k) + sun * PACE
			if float(t.k) >= _way(t):
				_arrive(t)
		"cut":
			t.cut = float(t.cut) + sun * men.size()
			while float(t.cut) >= FELL and int(t.got) < int(t.want):
				t.cut = float(t.cut) - FELL
				if t.has("deep"):
					t.got = int(t.got) + 3
					continue
				var all := trees(G.vec(t.at), 60.0).filter(func(it: Dictionary) -> bool: return not G.flora._near.has(Flora.cell(it.p)))
				if all.is_empty():
					_spent(t)
					return
				G.flora.fell_far(all[0])
				t.got = int(t.got) + 3
			if int(t.got) >= int(t.want):
				_home(t)
		"back":
			t.k = float(t.k) + sun * PACE
			if float(t.k) >= _way(t):
				if s.sea and is_instance_valid(s.vessel) and G.flat(s.vessel.global_position - G.vec(t.home)).length() > 150.0:
					return  # судно ушло: ждут на берегу с брёвнами
				_close(t)


func _arrive(t: Dictionary) -> void:
	t.stage = "cut"
	t.k = 0.0
	if t.stop == "" and not t.has("deep"):
		t.stop = G.folk.exodus._pitch(G.vec(t.at), 1 if _men(t).size() < 3 else 2)


## Здесь деревья кончились.
func _spent(t: Dictionary) -> void:
	_bare.append([G.flat(G.vec(t.at)), 70.0])
	_found = {}
	_home(t)


func _home(t: Dictionary) -> void:
	t.k = maxf(0.0, _way(t) - float(t.k)) if t.stage == "out" else 0.0
	t.stage = "back"
	var s: Squad = _s.get_ref()
	for m: Dictionary in _men(t):
		var q := s.person(m)
		if q:
			s._free(q)
	for st: Dictionary in G.folk.exodus.stops:
		if st.id == t.stop and st.live:
			st.live = false
			st.t = G.sky.time
			st.cut = int(t.got)
	if not _found.is_empty() and trees(_found.at).size() < 8:
		_bare.append([G.flat(_found.at), 70.0])
		_found = {}


## Ходка кончена: что ещё при них - в запас.
func _close(t: Dictionary) -> void:
	if t.stage != "back":
		_home(t)
	var s: Squad = _s.get_ref()
	list.erase(t)
	if int(t.got) > 0:
		s.add("log", int(t.got))
	t.got = 0
	for m: Dictionary in _men(t):
		m.erase("haul_away")
		if s.person(m) == null:
			m.at = t.home


# --- люди на виду


## Появляются не ближе сорока шагов, не на глазах и с той стороны, куда уходили; если игрок глаз оттуда не сводит - чуть сбоку.
func _show(t: Dictionary, men: Array, p: Vector3) -> void:
	var s: Squad = _s.get_ref()
	var me := G.player.global_position
	t.shy = int(t.get("shy", 0)) + 1
	var from := p if _hidden(p, me) else Vector3.INF
	if from == Vector3.INF and t.stage != "cut" and (not t.has("a") or int(t.shy) > 40):
		from = aside(p, me, G.vec(t.home if t.stage == "back" else t.at), int(t.shy) / 6)
		if from != Vector3.INF:
			t.erase("a")  # остаток пути пешком
	if from == Vector3.INF:
		return
	t.shy = 0
	for i in men.size():
		var m: Dictionary = men[i]
		if s.person(m) or not G.folk.villages.has(m.village):
			continue
		var o := from + Vector3(cos(i * 2.0), 0, sin(i * 2.0)) * (1.6 + i * 0.4)
		var b := Mate.new()
		b.m = m
		b.s = s
		var q := Brain.spawn(G.folk.villages[m.village], int(m.index), str(m.work), o, b)
		b.ghost = false
		q.pname = m.name
		var l := G.world.water_level(o.x, o.z)
		if l > -900.0:
			q.global_position.y = maxf(q.global_position.y, l)
		m.at = G.arr(o)


## Место невдалеке от p, куда игрок не смотрит и откуда к to ведёт сухая дорога. Сперва с той же стороны, more - насколько шире искать.
static func aside(p: Vector3, me: Vector3, to: Vector3, more: int) -> Vector3:
	if _hidden(p, me):
		return p
	var d := (p - me) * Vector3(1, 0, 1)
	d = (d.normalized() if d.length() > 1.0 else Vector3.RIGHT) * 74.0
	for i in mini(10, 2 + more):
		var o := me + d.rotated(Vector3.UP, (i / 2 + 1) * 0.55 * (1.0 if i % 2 == 0 else -1.0))
		o.y = G.world.top(o.x, o.z)
		if G.world.water_level(o.x, o.z) < -900.0 and _hidden(o, me) and Exodus._dry(o, to):
			return o
	return Vector3.INF


static func _hidden(o: Vector3, me: Vector3) -> bool:
	return G.flat(o - me).length() > 40.0 and not Brain.seen(o + Vector3(0, 1, 0), 160.0)


## Шаги тому, кто в ходке и на виду.
func steps(q: Person, m: Dictionary) -> Array:
	var t := trip(m)
	if t.is_empty():
		return []
	var i := _men(t).find(m)
	var off := Vector3(cos(i * 2.0), 0, sin(i * 2.0)) * 2.4
	match str(t.stage):
		"out":
			return _road(q, t, true, "") + [{"go": G.vec(t.at) + off, "r": 3.0, "do": "wait", "t": 0.5, "wait": 500.0, "carry": "", "fn": func() -> void:
				if t.stage == "out":
					_arrive(t)}]
		"cut":
			if int(t.got) >= int(t.want):
				_home(t)
				return []
			return _fell(q, t)
		"back":
			var home := G.vec(t.home)
			var n := ceili(int(t.got) / float(maxi(1, _men(t).size())))
			var load := "log" if n > 0 else ""
			return _road(q, t, false, load) + [{"go": home + off.normalized() * 1.5, "r": 2.2, "do": "drop", "t": 0.7, "wait": 500.0, "face": home, "carry": load, "fn": func() -> void: _put(t, m, n)}]
	return []


## Донёс свою долю. Последний закрывает ходку.
func _put(t: Dictionary, m: Dictionary, n: int) -> void:
	if not m.has("haul_away"):
		return
	var k := mini(n, int(t.got))
	t.got = int(t.got) - k
	if k > 0:
		(_s.get_ref() as Squad).add("log", k)
		G.snd.at("place_wood", G.vec(t.home), -4.0)
	m.erase("haul_away")
	if _men(t).is_empty():
		_close(t)


## Вода по дороге: на связке брёвен туда и обратно.
func _road(q: Person, t: Dictionary, out: bool, carry: String) -> Array:
	if not t.has("a"):
		return []
	var a := G.vec(t.b) if out else G.vec(t.a)
	var b := G.vec(t.a) if out else G.vec(t.b)
	var p := q.global_position
	var goal := G.vec(t.at) if out else G.vec(t.home)
	if G.flat(p - goal).length() < G.flat(b - goal).length() + 6.0:
		return []  # вода уже позади
	var l := G.world.water_level(p.x, p.z)
	if l > -900.0 and l - G.world.height(p.x, p.z) > 0.7:
		return [Rafting.ride(Vector3(p.x, l, p.z), b, 5)]
	return [{"go": a, "r": 2.8, "do": "drop", "t": 1.2, "wait": 300.0, "carry": carry, "fn": func() -> void: G.snd.any("splash", 3, a, -4.0)}, Rafting.ride(a, b, 5)]


## Свалить дерево у стоянки и снести к ней брёвна.
func _fell(q: Person, t: Dictionary) -> Array:
	var s: Squad = _s.get_ref()
	var at := G.vec(t.at)
	var it := {}
	var all := trees(at, 60.0)
	if all.is_empty():
		_spent(t)
		return []
	for o: Dictionary in all:
		if not s._taken.has(o.id) and G.flat((o.p as Vector3) - G.player.global_position).length() > 5.0:
			it = o
			break
	if it.is_empty():
		return []
	s._taken[it.id] = true
	var beats := [0]
	var side := ((at - (it.p as Vector3)) * Vector3(1, 0, 1)).normalized()
	var heap := at + Vector3(-3.4, 0, 2.2)
	var due := {}  # брёвна на плече: запись их не теряет
	return [{"go": (it.p as Vector3) + side * 0.9, "r": 1.4, "do": "chop", "t": 60.0, "face": it.p, "carry": "", "undo": func() -> void: s._taken.erase(it.id), "each": func() -> bool:
			if G.flora.gone.has(it.id):
				return true
			if not G.flora._near.has(Flora.cell(it.p)):
				beats[0] += 1
				if int(beats[0]) > 9:
					G.flora.fell_far(it)
				return int(beats[0]) > 9
			return G.flora.chop(it, q.global_position, 2.4) <= 0.0, "fn": func() -> void: s._taken.erase(it.id)},
		{"go": Vector3.INF, "r": 1.0, "do": "cut", "t": 5.0, "face": it.p, "carry": "", "fn": func() -> void:
			due.log = 3
			s.lift_logs(it.p)},
		{"go": heap, "r": 2.0, "do": "drop", "t": 0.6, "face": heap, "carry": "log", "due": due, "fn": func() -> void:
			if t in list:
				t.got = int(t.got) + 3
			else:
				s.add("log", 3)
			G.snd.at("place_wood", heap, -4.0)}]


# --- запись


func save() -> Dictionary:
	return {"list": list.duplicate(true), "bare": _bare.map(func(b: Array) -> Array: return [b[0].x, b[0].y, b[1]])}


func restore(d: Dictionary) -> void:
	list = d.get("list", [])
	_bare = (d.get("bare", []) as Array).map(func(b: Array) -> Array: return [Vector2(float(b[0]), float(b[1])), float(b[2])])
