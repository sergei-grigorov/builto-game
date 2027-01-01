class_name Breaker
extends RefCounted
## Конец судна руками его же людей. «Пустить ко дну»: выносят шлюпки за борт, грузят воду и еду, рубят топорами днище, садятся и
## отходят. То же самое люди начинают сами, когда судно уже не спасти: зовут капитана в шлюпку, упрямого вяжут и уводят, а на
## окрик отступают и отдают честь. Сидит у себя в каюте - стучат, потом входят: см. Knock.
## Шлюпки - Lifeboat, пробоины и вода настоящие: Yard.breach и Bilge.

const RUNS := 4  # столько ходок до близкого берега делает каждая шлюпка
const NEAR := 130.0  # берег ближе этого - успеют сделать несколько ходок
const LOAD := 420.0  # сколько груза берёт шлюпка за ходку, кг
const CARRY := 32.0  # кг в одни руки за раз
const DEEP := 0.45  # на сколько ниже воды рубят
const HOLE := 0.46  # каким проломом кончается работа топором, м
const HEW := 9.0  # сколько рубят один пролом, с
const ASK := 25.0  # сколько ждут ответа капитана, с
const BEG := 7.0  # сколько уговаривают, прежде чем вязать, с
const GUILT := 0.5  # суток люди ходят виноватыми
const LONG := 0.3  # столько суток после боя помнят, что судно было побито в нём
const HOPE := 0.6  # залило больше - уже не откачать
const WADE := 0.32  # воды на палубе по колено: по ней ещё ходят
const DOOM := 150.0  # осталось плавать меньше стольких секунд - пора в шлюпки
const WATER: Array[String] = ["waterskin", "bucket_water", "water_bowl"]
const DEAR: Array[String] = ["coin", "gunpowder", "arrow", "rope", "cloth", "sailcloth"]
const MINE: Array[String] = ["tackle", "save", "hew", "step", "leap", "fetch"]

static var DOES: Dictionary = Lang.deep({"tackle": "спускает шлюпку", "save": "несёт припас в шлюпку", "hew": "рубит днище", "step": "идёт к шлюпке", "leap": "прыгает за борт", "fetch": "идёт за капитаном", "pry": "разбирает судно", "lower": "спускает мачту", "wait": "ждёт у шлюпки"})
static var SORRY: Array[String] = Lang.list(["Простите, капитан. Не могли мы вас там оставить", "Хоть накажите - а вас бы не бросили", "Любим мы вас, вот и всё", "Зато живой"])

var s: Squad
var job: Dictionary = {}  # {k: sink - по приказу, flee - сами, v, save, step, t, seat: {ключ: номер шлюпки}, haul, keep: [[вещь, сколько]], ...}
var boats: Array[Lifeboat] = []
var cap := ""  # что с капитаном-игроком: knock, ask, go, fetch, beg, led, stay, in
var cap_t := 0.0
var guilt := -1.0  # до какого часа виноваты, что связали
var held := -1.0  # до какого часа держатся по приказу
var _sec := 0.0
var _was := -1.0  # сколько воды было полсекунды назад
var _rate := 0.0  # кубометров в секунду
var _bad := 0.0  # сколько секунд подряд не спасти
var _line := 0
var _next := 0.0
var _path: Array = []  # дорога, которой ведут капитана, в осях судна
var _at := Vector3.ZERO  # где он сейчас, в осях судна
var _back := {}  # запись из сохранения, пока мир не встал на место


func _init(of: Squad) -> void:
	s = of


func on() -> bool:
	return not job.is_empty()


## Ведут ли сейчас игрока со связанными руками.
static func bound() -> bool:
	return G.folk != null and G.folk.fleet.crews().any(func(c: Squad) -> bool: return c.breaker.cap == "led")


## Моряк в спасательной шлюпке: его не подтаскивают к игроку и не ищут ему пост.
func holds(m: Dictionary) -> bool:
	return boats.any(func(l: Lifeboat) -> bool: return m in l.men)


func ship() -> Vehicle:
	var v: Variant = job.get("v")
	return v if is_instance_valid(v) else null


# --- расчёт


## Что спасают первым: вода, еда, ценное, прочее.
static func rank(id: String) -> int:
	if id in WATER:
		return 0
	var d := Items.get_def(id)
	if d.has("food"):
		return 1
	return 2 if id in DEAR or d.get("c", "") in ["tool", "gear"] else 3


static func _kg(id: String, n := 1) -> float:
	return maxf(0.05, Items.weight({"id": id, "n": 1})) * n


## Шлюпки, что есть: на палубе и на рострах. Новых не строят, и плот тут ни при чём.
func craft(v: Vehicle) -> Array:
	var out := []
	for n: Node in G.game.vehicles.get_children():
		if n is Vehicle and not (n as Vehicle).lost and (n as Vehicle).stowed == v and (n as Vehicle)._len < 10.6 and not (n as Vehicle).is_raft():
			out.append(n)
	out.append_array(Boats.on(v))
	for i in s.count("boat"):
		out.append(null)
	if out.is_empty() and s.host:
		out.append(null)  # у чужого судна своя шлюпка всегда на палубе
	return out


func people(v: Vehicle) -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool:
		var q := s.person(m)
		return q != null and (q.brain as Mate).ship == v and not (q.brain as Mate).shore)


static func rides(v: Vehicle) -> bool:
	var p := G.player
	if not is_instance_valid(v) or p.dead:
		return false
	if p.deck == v or p.vehicle == v:
		return true
	# Подпрыгнул, лезет по вантам, качнуло - под ногами пусто, но он на борту.
	var q := v.global_transform.affine_inverse() * p.global_position
	return p.deck == null and p.vehicle == null and not p.in_water and absf(q.x) < v._wide * 0.5 + 0.7 and absf(q.z) < v._len * 0.5 + 1.0 and q.y > -v._len * 0.2


## Груз судна по порядку спасения: [[вещь, сколько], ...].
static func goods(v: Vehicle) -> Array:
	var sum := {}
	for st: Dictionary in Hold.boxes(v):
		for q: Dictionary in st.get("load", []):
			sum[q.id] = int(sum.get(q.id, 0)) + int(q.get("n", 1))
	var wet := pails(v)
	if wet > 0:
		# Открытую бочку в шлюпку не возьмёшь: воду из неё берут вёдрами.
		sum.bucket_water = int(sum.get("bucket_water", 0)) + wet
		sum.bucket = int(sum.bucket) - wet
	var out := []
	for id: String in sum:
		if Items.has(id) and int(sum[id]) > 0:
			out.append([id, int(sum[id])])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		var x := rank(a[0])
		var y := rank(b[0])
		return x < y if x != y else Court.value(a[0]) / _kg(a[0]) > Court.value(b[0]) / _kg(b[0]))
	return out


const PAILS := 6  # больше вёдер воды в шлюпки не ставят


static func pails(v: Vehicle) -> int:
	return mini(PAILS, mini(Stock.pails(v), Hold.count(v, "bucket")))


static func have(v: Vehicle, id: String) -> int:
	return Hold.count(v, id) + (pails(v) if id == "bucket_water" else 0)


static func take(v: Vehicle, id: String, n: int) -> bool:
	if have(v, id) < n:
		return false
	var k := mini(n, Hold.count(v, id))
	if k > 0:
		Hold.take(v, id, k)
	if n > k:
		Hold.take(v, "bucket", n - k)
		Stock.scoop(v, n - k)
	return true


## Сколько мест, сколько людей, что войдёт и что уйдёт на дно. quick - бегут: ходок до берега не будет.
func plan(v: Vehicle, quick := false) -> Dictionary:
	var list := craft(v)
	var seats := 0
	for c: Variant in list:
		seats += Lighter.room(c)
	var men := people(v).size() + (1 if rides(v) else 0)
	var shore := Squad.bank_of(v.global_position, 6.0) if quick else shore_near(v.global_position, Vector3.ZERO, NEAR)
	if quick:
		shore = Vector3.INF
	var last := maxi(0, seats - men) * Lifeboat.FREE
	var most := last + (RUNS * list.size() * LOAD if shore != Vector3.INF else 0.0)
	var take := []
	var lost := []
	var kg := 0.0
	for q: Array in goods(v):
		var n := mini(int(q[1]), maxi(0, floori((most - kg) / _kg(q[0]) + 0.001)))
		if n > 0:
			take.append([q[0], n])
			kg += _kg(q[0], n)
		if n < int(q[1]):
			lost.append([q[0], int(q[1]) - n])
	return {"boats": list.size(), "seats": seats, "men": men, "last": last, "most": most, "kg": kg, "take": take, "lost": lost, "shore": shore, "wet": maxi(0, men - seats)}


static func _sum(list: Array, r: int) -> float:
	var w := 0.0
	for q: Array in list:
		if rank(q[0]) == r:
			w += _kg(q[0], int(q[1]))
	return w


static func _names(list: Array, most := 4) -> String:
	var out := list.slice(0, most).map(func(q: Array) -> String: return "%s %d" % [Lang.low(Items.title(q[0])), int(q[1])])
	if list.size() > most:
		out.append(Lang.t("и ещё вещей: %d") % (list.size() - most))
	return ", ".join(out)


## То же словами, для экрана приказа.
func brief(v: Vehicle, save := true) -> String:
	var p := plan(v)
	var a := Lang.t("Шлюпок %d, мест %d, людей %d") % [p.boats, p.seats, p.men]
	if int(p.wet) > 0:
		a += Lang.t(". Мест не хватит: %d чел. останутся в воде и будут держаться за борт") % p.wet
	if save:
		var parts: Array[String] = []
		var names: Array = [Lang.t("вода"), Lang.t("еда"), Lang.t("ценное"), Lang.t("прочее")]
		for i in 4:
			var w := _sum(p.take, i)
			if w >= 0.5:
				parts.append("%s %d" % [names[i], roundi(w)])
		a += Lang.t(". Припаса влезет %d кг") % roundi(p.most)
		if not parts.is_empty():
			a += ": " + ", ".join(parts)
		if p.shore != Vector3.INF and float(p.kg) > float(p.last):
			a += Lang.t(". Берег рядом: сделаем несколько ходок")
		if not (p.lost as Array).is_empty():
			a += Lang.t(". Уйдёт на дно: %s") % _names(p.lost)
	elif not goods(v).is_empty():
		a += Lang.t(". Уйдёт на дно всё, что в трюме: %s") % _names(goods(v))
	if s.loan != "":
		a += Lang.t(". Судно чужое: деревня %s сочтёт это злом не меньше поджога") % G.folk.villages.get(s.loan, {}).get("name", "?")
	elif weight_of(v, save) > 0.05:
		a += ". " + Lang.t("Команда примет это тяжело")
	return a


## Одной строкой, пока зовут: сколько людей и как быстро прибывает вода.
func brief_short() -> String:
	var v := ship()
	if v == null:
		return ""
	var t := _left()
	return Lang.t("Трюм залит на %d%%") % clampi(roundi(v.water / maxf(v._room, 0.01) * 100.0), 0, 100) + (Lang.t(", до конца около %d с") % int(t) if t < 600.0 else "")


## Насколько больно команде терять судно: своё целое - больно, обречённое и в бою - меньше, захваченное - вовсе нет.
func weight_of(v: Vehicle, save := true) -> float:
	if marked(v, "prize") or s.loan != "" or s.host:
		return 0.0
	var k := 0.25 if fought(v) else 0.45 if dying(v) else 0.8
	var p := plan(v)
	return k * (0.8 if save and (p.lost as Array).is_empty() else 1.0 if save else 1.2) + 0.12 * int(p.wet)


static var _tops: Dictionary = {}  # судно -> [правка, верх борта посередине]


## Верх обшивки посередине судна, в его осях.
static func _gunwale(v: Vehicle) -> float:
	var was: Array = _tops.get(v.get_instance_id(), [])
	if not was.is_empty() and int(was[0]) == v.rev:
		return was[1]
	var y := -1e9
	for p in v.parts:
		if p.data.get("form", "") == "skin" and absf(p.xf.origin.z) < v._len * 0.2:
			y = maxf(y, Strip.top(p))
	if y < -1e8:
		y = Repair.rail(v, 0.0, 1.0).y + 0.7
	if _tops.size() > 12:
		_tops.clear()
	_tops[v.get_instance_id()] = [v.rev, y]
	return y


## На сколько ещё можно осесть, м. Палубное судно - пока по палубе можно ходить, открытая лодка - пока вода не перельёт через борт.
static func spare_height(v: Vehicle) -> float:
	var deck := v.global_transform * Vector3(0, Repair.rail(v, 0.0, 1.0).y, 0)
	var l := G.water.level(deck)
	if l <= -900.0:
		return 9.0
	if deck.y < l - v.water / (v._len * v._wide * 0.55) + 0.1:
		return (v.global_transform * Vector3(0, _gunwale(v), 0)).y - l  # пол и без течи ниже воды: лодка без палубы
	return deck.y + WADE - l


## Сколько ещё воды примет судно, прежде чем его захлестнёт, м3: низкобортному хватает задолго до полного трюма.
static func spare_of(v: Vehicle) -> float:
	return maxf(0.0, spare_height(v)) * v._len * v._wide * 0.55


static func low(v: Vehicle) -> bool:
	return v.water > v._room * 0.12 and spare_of(v) < maxf(2.0, v._room * 0.12)


static func dying(v: Vehicle) -> bool:
	return v.water > v._room * 0.3 or low(v) or v.stuck and v.water > v._room * 0.15


func fought(v: Vehicle) -> bool:
	return s.mend.battle() or G.sky.time - v.struck < LONG


## Память о самом судне лежит у его киля и сохраняется вместе с ним: prize - захвачено, stood - на нём уже оставался капитан.
static func mark(v: Vehicle, what: String) -> void:
	if v and v.bilge.keel_piece:
		v.bilge.keel_piece.data[what] = true


static func marked(v: Vehicle, what: String) -> bool:
	return v != null and v.bilge.keel_piece != null and v.bilge.keel_piece.data.get(what, false)


## Почему сейчас нельзя. Пусто - можно.
func refuse(v: Vehicle) -> String:
	if on():
		return Lang.t("Уже этим заняты")
	if s.strip.on():
		return Lang.t("Судно разбирают: сперва прикажи отставить")
	if s.mates.is_empty():
		return Lang.t("Приказывать некому: набери команду в деревнях")
	if not s.court.mutiny.riot.is_empty():
		return Lang.t("Команда тебя не слушает")
	if not is_instance_valid(v) or not v._afloat or v.bilge.keel_piece == null:
		return Lang.t("Пускают ко дну то, что на плаву")
	if s.ashore or people(v).is_empty():
		return Lang.t("Сначала все на борт")
	return ""


# --- приказ


## «Пустить ко дну». Возвращает ответ команды.
func sink(save: bool) -> String:
	var v := s.vessel
	var no := refuse(v)
	if no != "":
		return no
	_begin("sink", v, save)
	if boats.is_empty():
		return Lang.t("Шлюпок нет: рубим днище и прыгаем за борт, держаться будем за обломки")
	return Lang.t("Шлюпки за борт! Спасаем припасы, потом рубим днище") if save else Lang.t("Шлюпки за борт! Рубим днище")


func _begin(k: String, v: Vehicle, save: bool) -> void:
	if s.strip.on():
		s.strip._quit()
	var p := plan(v, k == "flee")
	s.go = false
	v.driven = false
	v.moored = v.moored or k == "sink"
	s.alert = ""
	s.task = ""
	s.setup = {}
	s.mend.on = false
	s.court.runs_stop_all()
	for j: Dictionary in s.mend.chores.duplicate():
		s.mend.drop(j)
	s.stock.halt()
	for l in s.boats.duplicate():
		if l._step != "land":
			l._drop()
	job = {"k": k, "v": v, "save": save, "step": "swing", "t": 0.0, "seat": {}, "haul": [], "keep": [], "spots": [], "hewn": 0, "fight": fought(v), "sick": k == "flee" or dying(v), "hurt": weight_of(v, save), "shore": p.shore, "loan": s.loan}
	if save:
		# Близкий берег: лишнее увозят ходками, а воду и еду - последними, вместе с людьми.
		var room := float(p.last)
		for q: Array in p.take:
			var n := mini(int(q[1]), floori(room / _kg(q[0]) + 0.001))
			if n > 0:
				job.keep.append([q[0], n])
				room -= _kg(q[0], n)
			if n < int(q[1]):
				job.haul.append([q[0], int(q[1]) - n])
	boats.clear()
	var list := craft(v)
	s.store["boat"] = 0
	for i in list.size():
		var l := Lifeboat.hang(self, v, list[i], i, list.size())
		boats.append(l)
		s.boats.append(l)
	_seat_all()
	cap = ""
	G.snd.at("whistle", v.global_position, 2.0)


## Кому в какую шлюпку. Игроку место в первой; капитан из своих садится последним, а то и вовсе остаётся.
func _seat_all() -> void:
	var free: Array[int] = []
	for l in boats:
		free.append(l.seats())
	if rides(job.v) and not free.is_empty():
		free[0] -= 1
	var i := 0
	for m: Dictionary in people(job.v):
		var got := -1
		for k in free.size():
			var n := (i + k) % free.size()
			if free[n] > 0:
				got = n
				break
		if got >= 0:
			free[got] -= 1
			i += 1
		job.seat[Court.key(m)] = got
		if m.get("cap", false) and job.k == "flee":
			job.head = Court.key(m)
			job.stays = absi(hash(Court.key(m))) % 3 == 0
	for k in boats.size():
		boats[k].spare = maxi(0, free[k]) * Lifeboat.FREE
		boats[k].limit = boats[k].spare if job.haul.is_empty() else LOAD


# --- ход дела


func tick(dt: float) -> void:
	if not _back.is_empty() and G.player != null and G.player.active:
		_resume()
	if cap == "led":
		_lead(dt)
	_sec -= dt
	if _sec > 0.0:
		return
	_sec = 0.5
	_guilty()
	if job.is_empty():
		_watch()
		return
	job.t = float(job.t) + 0.5
	cap_t += 0.5
	var v := ship()
	if v:
		_gauge(v)
	if v == null or v.lost or v.sunk or v.water > v._room * 0.9 or _awash(v):
		_abandon()
	match str(job.step):
		"swing":
			if boats.all(func(l: Lifeboat) -> bool: return l._step != "swing"):
				_step(_then() if boats.is_empty() or job.haul.is_empty() and job.keep.is_empty() else "load")
		"load":
			_load()
		"hew":
			for o: Dictionary in job.spots:
				# Кто рубил, того не стало или отозвали: место снова свободно.
				if not o.done and o.has("who") and not s.mend.chores.any(func(j: Dictionary) -> bool: return j.k == "hew" and is_same(j.get("spot"), o)):
					o.erase("who")
			if (job.spots as Array).all(func(q: Dictionary) -> bool: return q.done) and _count("hew") == 0 or v == null or people(v).is_empty() or float(job.t) > 600.0:
				_step("board")
		"board":
			_board()
		"watch":
			_wait()
		"pick":
			_pick()
		"row":
			if boats.is_empty() or float(job.t) > 900.0:
				_finish()


func _step(to: String) -> void:
	job.step = to
	job.t = 0.0
	if to == "hew":
		job.spots = _spots(job.v)
		G.say(Lang.t("%s: топоры в руки, рубим днище") % s.word())
	elif to == "board":
		_say_one(Lang.t("Все по шлюпкам!") if not boats.is_empty() else Lang.t("Все за борт!"))


func _then() -> String:
	return "hew" if job.k == "sink" else "board"


## Захлестнуло: по палубе уже не пройти.
static func _awash(v: Vehicle) -> bool:
	return spare_height(v) < 0.0


## Бросаем всё: кто где есть - в шлюпки и за борт.
func _abandon() -> void:
	if job.step in ["watch", "pick", "row"]:
		return
	for j: Dictionary in s.mend.chores.duplicate():
		s.mend.drop(j)
	if ship():
		for m: Dictionary in people(job.v):
			var l := _boat_of(m)
			var q := s.person(m)
			if l and l._step in ["hang", "lower", "off", "watch", "swing"] and l.global_position.distance_to(q.global_position) < 7.0:
				l.take(m)
			else:
				_overboard(m, q)
	for l in boats:
		l.lower()
	if cap in ["knock", "ask", "go", "fetch", "beg", "led"]:
		_loose()
	_step("watch")


## С борта - в воду, вынырнул и плывёт к шлюпке.
func _overboard(m: Dictionary, q: Person) -> void:
	var v: Vehicle = job.v
	var mind := q.brain as Mate
	s._free(q)
	q.tied = false
	mind.shore = true
	mind.ship = null
	mind.post = {}
	mind.chore = {}
	mind.visit = {}
	m.job = "follow"
	var a := q.global_position
	var x := (v.global_transform.affine_inverse() * a).x
	var out := (v.global_basis.x * Vector3(1, 0, 1)).normalized() * (1.0 if x >= 0.0 else -1.0)
	var w := a + out * maxf(1.6, v._wide * 0.5 + 1.8 - absf(x))
	var l := G.water.level(w)
	w.y = (l if l > -900.0 else a.y) - 1.0
	mind.trip = Trip.walk(PackedVector3Array([a.lerp(w, 0.4) + Vector3(0, maxf(0.4, (a.y - w.y) * 0.4), 0), w]))
	mind.trip.after = func() -> void:
		q.collision_layer = G.LAYER_BODY
		Fx.splash(q.global_position, 1.0)
		G.snd.any("splash", 3, q.global_position, -4.0)


func _load() -> void:
	var busy := _count("save") > 0
	if float(job.t) > 900.0:
		_step(_then())  # что успели, то и спасли
		return
	if job.k == "flee" and _left() < 40.0:
		_say_one(Lang.t("Бросай груз, в шлюпки!"))
		_step("board")
		return
	if boats.any(func(l: Lifeboat) -> bool: return l.trip or l.limit > l.spare):
		# Ходки до берега: полная уходит, остальные грузят.
		for l in boats:
			if l._step != "hang" or l.trip or _count("save", l) > 0:
				continue
			var full: bool = job.haul.is_empty() or l.weight() + _kg(job.haul[0][0]) > l.limit
			if full and not l.freight.is_empty():
				_ferry(l)
			elif full or l.runs >= RUNS:
				l.limit = l.spare
		if boats.all(func(l: Lifeboat) -> bool: return l.runs >= RUNS):
			job.haul = []
		return
	if not busy and (job.keep.is_empty() or boats.all(func(l: Lifeboat) -> bool: return l._step != "hang" or l.weight() + _kg(job.keep[0][0]) > l.limit)):
		_step(_then())


## Двое гребут к берегу с грузом, остальные тем временем носят дальше.
func _ferry(l: Lifeboat) -> void:
	var at := people(job.v).filter(func(m: Dictionary) -> bool: return is_same(_boat_of(m), l) and _far(m, l) < 1.6 and (s.person(m).brain as Mate).chore.is_empty())
	if at.is_empty():
		if not people(job.v).any(func(m: Dictionary) -> bool: return is_same(_boat_of(m), l)):
			l.limit = l.spare  # людей меньше, чем шлюпок: эту вести некому
		return  # ещё идут к шлюпке: см. _assign
	var land := shore_near(job.v.global_position, Vector3.ZERO, NEAR * 1.6)
	if land == Vector3.INF:
		l.limit = l.spare
		return
	l.ferry(at.slice(0, 2), land)


func _far(m: Dictionary, l: Lifeboat) -> float:
	var q := s.person(m)
	if q == null or (q.brain as Mate).ship != l.v or (q.brain as Mate).post.is_empty():
		return 1e9
	return ((q.brain as Mate).post.at as Vector3).distance_to(l.rim)


## Шлюпка вернулась с ходки: гребцы снова на палубе.
func back(l: Lifeboat) -> void:
	for m: Dictionary in l.men.duplicate():
		_out_of(l, m)


func _out_of(l: Lifeboat, m: Dictionary) -> void:
	l.men.erase(m)
	var q := s.person(m)
	if q == null or not is_instance_valid(l.v):
		return
	var mind := q.brain as Mate
	mind.shore = false
	mind.ship = l.v
	mind.post = {"at": l.rim, "yaw": 0.0}
	mind._goal = {}
	mind.visit = {}
	mind.ask = 0.0


func _board() -> void:
	var v: Vehicle = job.v
	_ask()
	for i in boats.size():
		var l := boats[i]
		if l._step != "hang" or not l.settled() or people(v).any(func(m: Dictionary) -> bool: return is_same(_boat_of(m), l) and not _stays(m)):
			continue
		if i == 0 and rides(v) and not cap in ["stay", "in"]:
			continue  # без капитана не отходят
		l.lower()
	if boats.all(func(l: Lifeboat) -> bool: return not l._step in ["hang", "swing"]) and people(v).all(_stays):
		_step("watch")


## Капитан из своих, который решил уйти под воду вместе с судном. Его потом выловят.
func _stays(m: Dictionary) -> bool:
	return job.get("stays", false) and job.get("head", "") == Court.key(m)


## Ждут в стороне, пока судно не уйдёт под воду.
func _wait() -> void:
	var v := ship()
	var gone := v == null or v.lost or v.sunk
	if gone and not job.get("down", false):
		job.down = true
		if v:
			_wreckage(v)
			for m: Dictionary in people(v):
				_overboard(m, s.person(m))
		_went(v)
	elif not gone and _reach_me(v):
		return
	if gone and float(job.t) > 6.0 or float(job.t) > 420.0:
		_step("pick")


## Игрок в воде: за ним идёт ближняя свободная шлюпка. ship - судно ещё на плаву, и сквозь него не плывут. true - пошла.
func _reach_me(v: Vehicle = null) -> bool:
	var p := G.player
	if p.dead or p.vehicle != null or p.is_on_floor() and not p.in_water or Seaway.depth(p.global_position) <= 0.8 or v != null and rides(v) or boats.any(func(l: Lifeboat) -> bool: return l.me or l._want == p):
		return false
	var best: Lifeboat = null
	for l in boats:
		if l._step != "watch" or l.global_position.distance_to(p.global_position) > 260.0 or v != null and _blocked(v, l.global_position, p.global_position):
			continue
		if best == null or l.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position):
			best = l
	if best == null:
		return false
	best.fetch(p)
	if cap == "stay" and v != null and v.water < v._room * 0.7:
		cap = "in"  # сам прыгнул с целого ещё судна: хвалить не за что
	_say_one(Lang.t("Капитан в воде! Навались!") if s.host == null else Lang.t("Человек за бортом! Навались!"))
	return true


## Стоит ли судно на прямой между двумя точками.
static func _blocked(v: Vehicle, a: Vector3, b: Vector3) -> bool:
	var t := v.global_transform.affine_inverse()
	var p := t * a
	var q := t * b
	for i in 13:
		var c := p.lerp(q, i / 12.0)
		if absf(c.x) < v._wide * 0.5 + 0.8 and absf(c.z) < v._len * 0.5 + 0.8:
			return true
	return false


func _went(v: Vehicle) -> void:
	_grieve()
	G.say(Lang.t("Судно ушло под воду"), "bad")
	if job.get("loan", "") != "" and job.k == "sink":
		var home: Dictionary = G.folk.villages.get(job.loan, {})
		if not home.is_empty():
			G.folk.gossip.bad(home, "wreck", 45, false, {"at": v.global_position if v else G.player.global_position})


## Доски, брёвна и бочки из трюма всплывают обломками.
static func _wreckage(v: Vehicle) -> int:
	var left := 10
	for q: Array in goods(v):
		if left <= 0 or not q[0] in ["log", "beam", "plank", "plank_dark", "barrel", "crate", "firewood", "stick", "oar"]:
			continue
		var n := mini(int(q[1]), mini(left, 4))
		if n <= 0 or not Hold.take(v, q[0], n):
			continue
		for i in n:
			left -= 1
			var a := G.rng.randf() * TAU
			var p := v.global_position + Vector3(cos(a) * v._wide, 0, sin(a) * v._len * 0.4) * G.rng.randf_range(0.5, 1.1)
			p.y = G.water.level(p) - 0.5
			G.loose.spawn({"id": q[0], "n": 1}, Transform3D(Basis(Vector3.UP, G.rng.randf() * TAU), p), Vector3(0, 0.6, 0))
	return 10 - left


## Командный дух: своё судно, ушедшее на дно, переживают тяжело и долго.
func _grieve() -> void:
	if job.get("sad", false):
		return
	job.sad = true
	var k := float(job.hurt)
	if k <= 0.02:
		return
	s.court.feel(Lang.t("судно погибло") if job.k == "flee" else Lang.t("дом наш на дно пустили"), -k, 6.0 if k > 0.4 else 3.0)
	s.court.note(Lang.t("Судно погибло, люди подавлены") if job.k == "flee" else Lang.t("Судно пустили ко дну, люди подавлены"))


## Подобрать всех, кто в воде: сперва капитана.
func _pick() -> void:
	var p := G.player
	if cap == "stay" and p.dead:
		_praise(false)
		cap = "gone"
	if float(job.t) < 180.0 and not boats.is_empty():
		if boats.any(func(l: Lifeboat) -> bool: return l._step in ["fetch", "off", "lower"]):
			return
		var free := boats.filter(func(l: Lifeboat) -> bool: return l._step == "watch")
		var by := func(at: Vector3) -> Lifeboat:
			free.sort_custom(func(a: Lifeboat, b: Lifeboat) -> bool: return a.global_position.distance_to(at) < b.global_position.distance_to(at))
			return free[0] if not free.is_empty() and free[0].global_position.distance_to(at) < 260.0 else null
		if _reach_me():
			return
		if cap == "stay" and not p.dead and p.vehicle == null and Seaway.depth(p.global_position) > 0.8 and by.call(p.global_position) != null and not boats.any(func(l: Lifeboat) -> bool: return l.me):
			return  # капитан ещё не вынырнул: без него не уходят
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q == null or holds(m) or Seaway.depth(q.global_position) < 0.8:
				continue
			if (q.brain as Mate).trip != null:
				return  # ещё летит в воду
			var l: Lifeboat = by.call(q.global_position)
			if l and l.men.size() < l.seats() + Lifeboat.GRIPS:
				l.fetch(q)
				return
	if cap == "stay" and boats.any(func(l: Lifeboat) -> bool: return l.me):
		_praise(true)
		cap = "in"
	_step("row")
	leave_to(job.get("to", Vector3.INF))


## Подплыли к человеку и втащили через борт.
func haul_in(l: Lifeboat, q: Person) -> void:
	if q and q.brain is Mate:
		(q.brain as Mate).trip = null
		l.take((q.brain as Mate).m)


## Куда плыть всем шлюпкам. INF - к ближайшему берегу.
func leave_to(at: Vector3) -> void:
	if boats.is_empty():
		return
	var from := boats[0].global_position
	if at == Vector3.INF:
		at = shore_near(from)
	if at == Vector3.INF:
		return
	for l in boats:
		l.leave(at)
	G.say(Lang.t("Гребём к берегу, до него %d м") % int(from.distance_to(at)))


## Ближайшая суша, хоть за версту. way - только в той стороне.
static func shore_near(c: Vector3, way := Vector3.ZERO, far := 2400.0) -> Vector3:
	var r := 6.0
	var spare := Vector3.INF
	var last := far
	while r < last:
		var n := 24 if way == Vector3.ZERO else 5
		for i in n:
			var d := Vector3(cos(i * TAU / n), 0, sin(i * TAU / n)) if way == Vector3.ZERO else way.rotated(Vector3.UP, (i - 2) * 0.12)
			var p := c + d * r
			if not dry(p):
				continue
			var q := p + d * 3.0 if dry(p + d * 3.0) else p
			q.y = G.world.top(q.x, q.z)
			# Сойти должно быть где всем: на косу в шаг шириной и под обрыв не правят, если рядом есть берег лучше.
			var e := d.cross(Vector3.UP) * 3.5
			var l := G.water.level(p - d * 5.0)
			if q != p and dry(q + e) and dry(q - e) and dry(q + d * 2.5) and (l < -900.0 or q.y - l < 3.5):
				return q
			if spare == Vector3.INF:
				spare = q
				last = minf(far, r + 45.0)
		r += 4.0 if r < 200.0 else 18.0
	return spare


static func dry(p: Vector3) -> bool:
	return G.world.water_level(p.x, p.z) < -900.0


## Приказ шлюпкам: near - к ближайшему берегу, look - куда смотрит игрок, wait - держаться вместе и ждать.
func steer(what: String) -> String:
	if boats.is_empty() or not job.step in ["watch", "pick", "row"]:
		return Lang.t("Шлюпки ещё у борта")
	if what == "wait":
		for l in boats:
			if l._step == "row":
				l._step = "watch"
		return Lang.t("Суши вёсла! Держимся вместе")
	var to := Vector3.INF
	if what == "look":
		to = shore_near(boats[0].global_position, (G.player.look() * Vector3(1, 0, 1)).normalized())
		if to == Vector3.INF:
			return Lang.t("В той стороне берега не видно")
	job.to = to
	if job.step == "row":
		job.t = 0.0
		leave_to(to)
	return Lang.t("Есть! Гребём туда")


## Шлюпка на песке, все сошли.
func landed(l: Lifeboat) -> void:
	for m: Dictionary in l.men:
		m.job = "follow"
		var q := s.person(m)
		if q:
			(q.brain as Mate).shore = false
			(q.brain as Mate).ship = null
	s.boats.erase(l)
	boats.erase(l)
	l.queue_free()
	if boats.is_empty():
		_finish()


func _finish() -> void:
	if job.is_empty():
		return
	var k: String = job.k
	_grieve()
	job = {}
	cap = ""
	for l in boats.duplicate():
		l._drop()
	boats.clear()
	s.ashore = false
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			(q.brain as Mate).shore = false
	G.say(Lang.t("Все на берегу, припас сложили рядом") if k == "sink" else Lang.t("Спаслись. Припас сложили рядом"), "ok")


# --- сами бросают судно


## Сколько секунд судно ещё продержится: по тому, как прибывает вода.
func _left() -> float:
	var v := ship() if on() else s.vessel
	if v == null:
		return 0.0
	return minf(maxf(0.0, v._room * 0.95 - v.water), spare_of(v)) / _rate if _rate > 0.0005 else 1e9


func _gauge(v: Vehicle) -> void:
	if _was >= 0.0:
		_rate = lerpf(_rate, (v.water - _was) * 2.0, 0.12)
	_was = v.water


func _watch() -> void:
	var v := s.vessel
	if not s.sea or not is_instance_valid(v) or v.sunk or v.lost or s.ashore or not v._afloat or v._room < 0.5 or v.water < v._room * 0.05 or people(v).is_empty():
		_was = -1.0
		_rate = 0.0
		_bad = 0.0
		return
	_gauge(v)
	var k := v.water / v._room
	var gone := (k > 0.3 or low(v)) and _left() < DOOM or k > 0.7 and _rate > -0.002 or _awash(v)
	if held > G.sky.time and k < HOPE + 0.1 and not _awash(v):
		gone = false
	_bad = _bad + 0.5 if gone else maxf(0.0, _bad - 1.0)
	if _bad >= 6.0 and (s.mend._means("sandbag").is_empty() or k > 0.45 or _left() < DOOM * 0.5):
		_bad = 0.0
		flee()


## Насосы бросают, садятся в шлюпки.
func flee() -> void:
	var v := s.vessel
	if on() or not is_instance_valid(v) or not s.court.mutiny.riot.is_empty():
		return
	_begin("flee", v, true)
	_say_one(Lang.t("Не спасти! Шлюпки на воду!") if not boats.is_empty() else Lang.t("Не спасти! За борт, держись за обломки!"))


## Есть ли ещё смысл держаться.
func hope() -> bool:
	var v := ship()
	return v != null and job.k == "flee" and s.host == null and job.step in ["swing", "load", "board"] and v.water < v._room * HOPE and _left() > 25.0 and not s.mend._means("bucket").is_empty()


## «Держаться!»: пока надежда есть, возвращаются к вёдрам.
func hold_on() -> String:
	if not hope():
		return Lang.t("Поздно, капитан: вода прибывает быстрее, чем мы черпаем")
	for j: Dictionary in s.mend.chores.duplicate():
		s.mend.drop(j)
	for l in boats.duplicate():
		back(l)
		if l._own == null:
			s.add("boat", 1)
		var all: Dictionary = l.all_in()
		for id: String in all:
			s.mend.give(id, int(all[id]))
		l.freight.clear()
		l.boxes = l.boxes.filter(func(b: Dictionary) -> bool: return b.own and not Tare.board(s.vessel, b.st))  # ящик игрока - снова в трюм
		l._drop()
	boats.clear()
	for m: Dictionary in people(job.v):
		(s.person(m).brain as Mate).chore = {}
	_loose()
	job = {}
	held = G.sky.time + 0.12
	return Lang.t("Держимся! Все к помпам и вёдрам")


# --- капитан


## Зовут игрока. Главного уговаривают и уводят силой, матроса и попутчика просто зовут. Он в каюте - сперва стучат.
func _ask() -> void:
	var v: Vehicle = job.v
	if boats.is_empty() or not rides(v):
		if cap in ["knock", "ask", "go", "fetch", "beg"]:
			_loose()
		return
	var l := boats[0]
	match cap:
		"":
			cap_t = 0.0
			var men := _nearest(2)
			if not men.is_empty() and (Berth.private(v, Knock.spot(v)) or not Knock.door_to(v, v.global_transform.affine_inverse() * s.person(men[0]).global_position).is_empty()):
				cap = "knock"
				_call(men.slice(0, 1))
				return
			_call_out()
		"knock":
			var men := _guards()
			if men.is_empty() or cap_t > 60.0 or men[0].global_position.distance_to(G.player.global_position) < 2.2 and Knock.door_to(v, v.global_transform.affine_inverse() * (men[0] as Person).global_position).is_empty():
				_call_out()
		"ask", "go":
			if cap == "go" and l._step == "hang" and (v.global_transform * l.rim).distance_to(G.player.global_position) < 1.7:
				_sit_down()
			elif cap_t > (term() if cap == "ask" else term() * 1.6):
				_send()
			elif cap == "go" and fmod(cap_t, 12.0) < 0.4 and cap_t > 6.0:
				_say_one(Lang.t("Сюда, капитан, в шлюпку!"))
		"fetch":
			var men := _guards()
			if men.is_empty():
				cap = "stay"  # вести некому
			elif men.all(func(q: Person) -> bool: return q.global_position.distance_to(G.player.global_position) < 1.9) or cap_t > 45.0:
				cap = "beg"
				cap_t = 0.0
				_line_of(men[0], Lang.t("Капитан, уходим. Не заставляйте вязать"))
		"beg":
			if cap_t > BEG:
				_bind()


## Сколько ждут ответа: судно вот-вот захлестнёт - недолго.
func term() -> float:
	return BEG if cap == "beg" else float(job.get("term", ASK))


func _call_out() -> void:
	cap = "ask"
	cap_t = 0.0
	job.term = ASK * clampf(_left() / 90.0, 0.35, 1.0)
	_say_one(Lang.t("Капитан, судно тонет, в шлюпку!") if s.host == null else Lang.t("Чего стоишь? В шлюпку!"))
	_open()


func _open() -> void:
	if G.hud.screen == null:
		G.hud.open("abandon", self)


## Ближайшие к игроку из тех, кто ещё на палубе; все уже в шлюпке - двое вылезут обратно.
func _nearest(n: int) -> Array:
	var near := people(job.v).filter(func(m: Dictionary) -> bool: return not m.has("held") and not _stays(m))
	for m: Dictionary in boats[0].men.duplicate() if boats[0]._step == "hang" else []:
		if near.size() < n:
			_out_of(boats[0], m)
			near.append(m)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return s.person(a).global_position.distance_to(G.player.global_position) < s.person(b).global_position.distance_to(G.player.global_position))
	return near.slice(0, n)


func _call(men: Array) -> void:
	job.guards = men
	for m: Dictionary in men:
		var mind := s.person(m).brain as Mate
		if not mind.chore.is_empty():
			s.mend.drop(mind.chore)
			mind.chore = {}
		mind.visit = {}
		mind.ask = 0.0


## Ответ игрока с экрана: sit, stay, shout, hold.
func answer(what: String) -> void:
	if G.hud.name_open == "abandon":
		G.hud.close()
	match what:
		"sit":
			cap = "go"
			cap_t = 0.0
			G.say(Lang.t("Шлюпка у борта: подойди к ней и перелезешь"))
		"stay":
			_send()
		"shout":
			_salute()
		"hold":
			var yes := hope()
			G.say(hold_on(), "ok" if yes else "bad")


func _send() -> void:
	if s.host != null:
		cap = "stay"
		job.erase("guards")
		_say_one(Lang.t("Некогда ждать, отходим!"))
		return
	cap = "fetch"
	cap_t = 0.0
	_call(_nearest(2))
	if not _guards().is_empty():
		_line_of(_guards()[0], Lang.t("Капитана не бросим. Пошли за ним"))
		_open()


func _guards() -> Array:
	return (job.get("guards", []) as Array).map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Person) -> bool: return q != null)


func _bind() -> void:
	var v: Vehicle = job.v
	if G.hud.name_open == "abandon":
		G.hud.close()
	if G.player.vehicle:
		G.player.leave_vehicle()
	if G.player.rest != "":
		G.player.stand_up()
	cap = "led"
	cap_t = 0.0
	_at = Knock.spot(v)
	var way := Knock.way(v, _at, boats[0].rim)
	Knock.clear(v, way)
	_path = way.map(func(n: Dictionary) -> Vector3: return n.at)
	G.player.carried()
	G.snd.any("creak", 3, G.player.global_position, -6.0)
	G.say(Lang.t("Тебе связали руки и ведут к шлюпке"), "bad")


## Ведут: игрок идёт дорогой между двумя матросами, смотреть может куда угодно.
func _lead(dt: float) -> void:
	var v := ship()
	if v == null or boats.is_empty() or G.player.dead:
		_loose()
		return
	if not _path.is_empty():
		var d := (_path[0] as Vector3) - _at
		var step := 1.25 * dt
		if d.length() <= step:
			_at = _path.pop_front()
		else:
			_at += d.normalized() * step
	G.player.global_position = v.global_transform * (_at + Vector3(0, 0.03, 0))
	G.player.velocity = Vector3.ZERO
	G.player.reset_physics_interpolation()
	if _path.is_empty():
		_sit_down()


## Отпустили: руки свободны, никто не зовёт.
func _loose() -> void:
	if cap == "led":
		G.player.set_physics_process(true)
	cap = ""
	job.erase("guards")
	if G.hud.name_open == "abandon":
		G.hud.close()


func _sit_down() -> void:
	var led := cap == "led"
	cap = "in"
	job.erase("guards")
	boats[0].take_me()
	if G.hud.name_open == "abandon":
		G.hud.close()
	if led:
		guilt = G.sky.time + GUILT
		_next = 6.0
		_line = 0
		for m: Dictionary in s.mates:
			m.glad = maxf(float(m.get("glad", 0.0)), guilt)  # стараются загладить: слушаются живее
		G.say(Lang.t("В шлюпке тебя сразу развязали. Люди прячут глаза"))


## «Не трогать!»: отступают, отдают честь и уходят без капитана.
func _salute() -> void:
	cap = "stay"
	var men := _guards()
	for q: Person in men:
		q.wave()
	if not men.is_empty():
		_line_of(men[0], Lang.t("Есть, капитан. Честь имеем"))
	job.erase("guards")
	s.court.feel(Lang.t("капитан остался на судне"), -0.3, 3.0)
	G.say(Lang.t("Они отступили, отдали честь и идут к шлюпкам. Судно твоё до конца"))


## Капитан не бросил гибнущее судно: об этом расскажут в каждом порту. За целое, что пустил на дно сам, не хвалят, и дважды за одно тоже.
func _praise(alive: bool) -> void:
	var v := ship()
	if job.is_empty() or s.host != null or not (job.sick or job.fight) or marked(v, "stood"):
		return
	mark(v, "stood")
	G.folk.gossip.brave(G.player.global_position)
	for m: Dictionary in s.mates:
		m.glad = maxf(float(m.get("glad", 0.0)), G.sky.time + 3.0)
	if alive:
		_say_one(Lang.t("Живой! Руку, капитан. Другого такого поискать"), "ok")
	s.court.note(Lang.t("Капитан не бросил судно. Об этом расскажут в каждом порту"), "", "ok")


# --- вина


func guilty() -> bool:
	return G.sky != null and guilt > G.sky.time


## Полсуток прячут глаза, винятся по очереди и первыми несут поесть и попить.
func _guilty() -> void:
	if not guilty() or s.mates.is_empty():
		return
	_next -= 0.5
	if _next > 0.0 or G.hud.screen != null:
		return
	var near := s.mates.filter(func(m: Dictionary) -> bool:
		var q := s.person(m)
		return q != null and q.state != "sleep" and q.global_position.distance_to(G.player.global_position) < 9.0)
	if near.is_empty():
		_next = 5.0
		return
	var m: Dictionary = near[_line % near.size()]
	if _line < SORRY.size():
		_line_of(s.person(m), SORRY[_line])
		_next = G.rng.randf_range(7.0, 12.0)
	elif G.player.food < 80.0 or G.player.thirst < 80.0:
		_treat(m)
		_next = 45.0
	else:
		_line_of(s.person(m), SORRY[G.rng.randi() % SORRY.size()])
		_next = G.rng.randf_range(80.0, 150.0)
	_line += 1


## Подносят воду и хлеб из общего припаса.
func _treat(m: Dictionary) -> void:
	var got: Array[String] = []
	for list: Array in [WATER, Squad.EAT]:
		for id: String in list:
			var from: Array = []
			for l in boats:
				from.append_array(l.freight.filter(func(q: Array) -> bool: return q[0] == id and int(q[1]) > 0))
			if not from.is_empty():
				from[0][1] = int(from[0][1]) - 1
			elif s.count(id) > 0:
				s.store[id] = s.count(id) - 1
			else:
				continue
			s.gifts.append({"st": {"id": id, "n": 1}, "who": m.name})  # поднесёт и отдаст из рук, см. Workshop.bring
			got.append(Lang.low(Items.title(id)))
			break
	if not got.is_empty():
		_line_of(s.person(m), Lang.t("Возьмите, капитан: %s") % ", ".join(got))


## Простил: люди вздохнули.
func forgive() -> void:
	guilt = -1.0
	s.court.feel(Lang.t("капитан простил, что увели его силой"), 0.18, 3.0)
	for m: Dictionary in s.mates:
		if s.person(m):
			_line_of(s.person(m), Lang.t("Спасибо, капитан. Камень с души"))
			return


## Наказал тех, кто его спас: команда этого не поймёт.
func punished() -> void:
	if guilty():
		s.court.feel(Lang.t("наказал тех, кто его спас"), -0.35, 6.0)


func options(a: Acts) -> void:
	if guilty() and s.host == null:
		a.list.append(Acts.act(Lang.t("Прощаю"), "@talk", "", 0.0, forgive))


func _line_of(q: Person, text: String, kind := "") -> void:
	if q == null:
		return
	G.snd.say(q, "mm" if guilty() else "ask", 0.0)
	G.say("%s: %s" % [q.pname, text], kind)


## Говорит старший, а нет его - кто есть.
func _say_one(text: String, kind := "bad") -> void:
	var best: Person = null
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q and (best == null or m.get("cap", false) or m.get("chief", false)):
			best = q
	if best:
		G.snd.say(best, "ask", 3.0)
	G.say("%s: %s" % [best.pname if best else s.word(), text], kind)


# --- руки на борту


## Где рубить: ниже воды, по обе стороны, там, куда можно встать изнутри. {at - в осях судна, stand, out, done, who}
static func _spots(v: Vehicle) -> Array:
	var out := []
	var y := Yard.ship_of(v.bilge.keel_piece)
	if y == null or y.stations.size() < 3:
		return out
	var need := clampi(ceili(v._room / (0.35 * 110.0) / 0.62), 2, 8)
	var x0 := float(y.stations[0].x)
	var x1 := float(y.stations[-1].x)
	for n in need:
		var x := lerpf(x0, x1, 0.25 + 0.5 * ((n / 2) + 0.5) / ceilf(need / 2.0))
		var side := 1.0 if n % 2 == 0 else -1.0
		var i := Yard._segment(y, x)
		var best := Vector3.INF
		var bd := 1e9
		for j in y.rows() + 20:
			var p := Yard._bend(y, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j + 0.5, y.rows()))
			var c := v.bilge.keel_piece.xf * Vector3(p.x, p.y, p.z * side)
			var w := v.global_transform * c
			var d := absf(G.water.level(w) - w.y - DEEP)
			if d < bd:
				bd = d
				best = c
		var o := Vector3(signf(best.x), 0, 0)
		var at := best - o * 0.80
		at.y = Repair.ground(v, at.x, at.z, best.y + 0.6)
		out.append({"at": best, "stand": at, "out": o, "done": false})
	return out


## Настоящая дыра: и наружная обшивка, и внутренняя.
static func hole(v: Vehicle, at: Vector3, r := HOLE) -> void:
	var w := v.global_transform * at
	v.breach(w, r)
	for p in v.parts.duplicate():
		if p.data.get("form", "") == "inner" and (v.global_transform * p.xf.origin).distance_to(w) < p.size.x * 0.5 + r:
			Yard.breach(p, v, w, r)
	Fx.splash(w, 1.6)
	G.snd.any("splash", 3, w, 0.0)


## Главный вход: зовёт Mate, когда человек на борту. true - занят спасением, прочее подождёт.
func hand(mind: Mate, q: Person, dt: float) -> bool:
	if job.is_empty() or ship() == null or mind.ship != job.v:
		return false
	if not mind.chore.is_empty() and not str(mind.chore.k) in MINE:
		s.mend.drop(mind.chore)
		mind.chore = {}
	mind.stride = 0.0
	mind.task = ""
	mind.tool = ""
	mind._meal = 0.0
	mind._clear_dish()
	q.tied = false
	q.state = "idle"
	if mind.chore.is_empty():
		mind.ask -= dt
		if mind.ask > 0.0:
			return true
		mind.ask = 0.3
		mind.chore = _assign(mind)
		if mind.chore.is_empty():
			return true
		mind.chore.m = mind.m
		mind.chore.merge({"held": {}})
		s.mend.chores.append(mind.chore)
	var j := mind.chore
	j.seen = Time.get_ticks_msec()  # жив и при деле: см. Repair.tick
	match str(j.k):
		"tackle":
			_tackle(mind, q, j, dt)
		"save":
			_save(mind, q, j, dt)
		"hew":
			_hew(mind, q, j, dt)
		"step", "leap":
			_go_down(mind, q, j, dt)
		"fetch":
			_fetch(mind, q, j, dt)
	if j.get("done", false):
		s.mend._end(mind, q, j)
	return true


func _count(k: String, l: Lifeboat = null) -> int:
	return s.mend.chores.filter(func(j: Dictionary) -> bool: return j.k == k and (l == null or is_same(j.get("to"), l))).size()


func _boat_of(m: Dictionary) -> Lifeboat:
	var i := int(job.seat.get(Court.key(m), -1))
	return boats[i] if i >= 0 and i < boats.size() else null


func _assign(mind: Mate) -> Dictionary:
	var m := mind.m
	if (job.get("guards", []) as Array).any(func(o: Dictionary) -> bool: return is_same(o, m)):
		return {"k": "fetch"}
	var own := _boat_of(m)
	match str(job.step):
		"swing":
			for l in boats:
				if _count("tackle", l) < 2:
					return {"k": "tackle", "to": l, "no": _count("tackle", l)}
		"load":
			var r := _pick_load()
			if not r.is_empty():
				return r
			# Носить нечего: ждут у своей шлюпки, двое из них и погребут.
			if own and own._step == "hang" and _far(m, own) > 1.5:
				return {"k": "tackle", "to": own, "no": _count("tackle", own), "wait": true}
		"hew":
			for o: Dictionary in job.spots:
				if not o.done and not o.has("who"):
					o.who = Court.key(m)
					return {"k": "hew", "spot": o}
			if own and own._step == "hang":
				return {"k": "step", "to": own}
		"board":
			if _stays(m):
				if not job.get("told", false) and _count("step") == 0:
					job.told = true
					_line_of(s.person(m), Lang.t("Отходите без меня. Я на своём судне остаюсь"))
				return {}
			if job.get("head", "") == Court.key(m) and people(job.v).size() > 1:
				return {}  # капитан уходит последним
			if own:
				return {"k": "step", "to": own} if own._step in ["hang", "swing"] else {"k": "leap"}
			if boats.all(func(l: Lifeboat) -> bool: return not l._step in ["hang", "swing", "lower"]):
				return {"k": "leap"}
	return {}


## Что нести и в какую шлюпку: сперва то, что увозят ходками.
func _pick_load() -> Dictionary:
	var ferry := boats.any(func(l: Lifeboat) -> bool: return l.trip or l.limit > l.spare)
	var list: Array = job.haul if ferry else job.keep
	while not list.is_empty():
		var id: String = list[0][0]
		var one := _kg(id)
		var there := have(job.v, id)
		if there <= 0 or int(list[0][1]) <= 0:
			list.pop_front()
			continue
		var to: Lifeboat = null
		var room := 0.0
		for l in boats:
			if l._step != "hang" or l.trip:
				continue
			var free := l.limit - l.weight()
			for j: Dictionary in s.mend.chores:
				if j.k == "save" and is_same(j.to, l):
					free -= _kg(j.id, int(j.n))
			if free >= one and free > room:
				room = free
				to = l
		if to == null:
			if ferry or _count("save") > 0 or boats.any(func(l: Lifeboat) -> bool: return l._step != "hang"):
				return {}
			list.pop_front()  # крупное не влезло: может, войдёт что помельче
			continue
		var n := mini(mini(there, int(list[0][1])), maxi(1, floori(minf(CARRY, room) / one)))
		list[0][1] = int(list[0][1]) - n
		return {"k": "save", "id": id, "n": n, "to": to, "p": "store"}
	return {}


## У талей: двое выносят и травят. Или просто ждут у своей шлюпки.
func _tackle(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var l: Lifeboat = j.to if is_instance_valid(j.to) else null
	var idle: bool = j.has("wait")
	if l == null or l._step != ("hang" if idle else "swing") or job.step != ("load" if idle else "swing"):
		j.done = true
		return
	var at := l.rim + Vector3(0, 0, 0.55 if int(j.no) % 2 else -0.55)
	if s.mend._go(mind, q, j, dt, at, Repair._face(Vector3(l.side, 0, 0)), 2.4):
		if idle:
			j.done = true
			return
		q.state = "work"
		mind.task = "haul"


func _save(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v: Vehicle = job.v
	var l: Lifeboat = j.to if is_instance_valid(j.to) else null
	if l == null or not job.step in ["load", "swing"]:
		j.done = true
		return
	if j.p == "store":
		if not j.has("box"):
			var butt: Build.Piece = Stock.near(v, "water", mind.post.at, int(Stock.PAIL)) if j.id == "bucket_water" and Hold.count(v, j.id) == 0 else null
			j.box = Magazine.beside(v, butt) if butt else s.mend._store(v, mind.post.at)
		if s.mend._go(mind, q, j, dt, j.box, 0.0, 2.3) and s.mend._work(mind, q, j, dt, "lift", 0.9):
			var n := mini(int(j.n), have(v, j.id))
			if n <= 0 or not take(v, j.id, n):
				j.done = true
				return
			j.n = n
			j.held = {j.id: n}
			j.p = "rail"
		return
	s.mend._bear(q, _look(j.id))
	if s.mend._go(mind, q, j, dt, l.rim, Repair._face(Vector3(l.side, 0, 0)), 1.7) and l._step == "hang" and s.mend._work(mind, q, j, dt, "lift", 0.7):
		var left := l.put(j.id, int(j.n))
		j.held = {j.id: left} if left > 0 else {}
		G.snd.at("place_wood2", l.global_position, -10.0)
		j.done = true


## Как это выглядит в руках: доски и брёвна сами собой, остальное ящиком.
static func _look(id: String) -> String:
	return id if id in ["log", "beam", "plank", "plank_dark", "sandbag", "stone", "stick", "barrel"] else "crate"


func _hew(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v: Vehicle = job.v
	var o: Dictionary = j.spot
	mind.tool = "axe"
	if not s.mend._go(mind, q, j, dt, o.stand, Repair._face(o.out), 1.9):
		return
	j.chip = float(j.get("chip", 0.0)) + dt
	if float(j.chip) > 0.75:
		j.chip = 0.0
		q._work = 0.0
		var w := v.global_transform * (o.at as Vector3)
		Fx.burst(w, Color("d7a868"), 6, 1.8, 0.05)
		G.snd.at("chop", w, -4.0)
	if s.mend._work(mind, q, j, dt, "hew", HEW):
		hole(v, o.at)
		o.done = true
		job.hewn = int(job.hewn) + 1
		_grieve()
		j.done = true


## К шлюпке и через борт, а кому шлюпки нет - за борт.
func _go_down(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var l: Lifeboat = j.to if j.k == "step" and is_instance_valid(j.to) else null
	if j.k == "step" and (l == null or not l._step in ["hang", "swing"]):
		j.done = true
		return
	if not j.has("aim"):
		var p: Vector3 = mind.post.at
		j.aim = l.rim if l else Repair.rail(job.v, p.z, 1.0 if p.x >= 0.0 else -1.0)
	if not s.mend._go(mind, q, j, dt, j.aim, Repair._face(Vector3(signf((j.aim as Vector3).x), 0, 0)), 2.5) or l and l._step != "hang":
		return
	s.mend._end(mind, q, j)
	if l:
		l.take(mind.m)
	else:
		_overboard(mind.m, q)


## За капитаном: один стучит и зовёт, а упрямится - подходят с двух сторон и ведут: один впереди, другой сзади.
func _fetch(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var men: Array = job.get("guards", [])
	var i := -1
	for k in men.size():
		i = k if is_same(men[k], mind.m) else i
	if i < 0 or not cap in ["knock", "fetch", "beg", "led"]:
		mind.visit = {}
		j.done = true
		return
	var v: Vehicle = job.v
	if cap == "led":
		var to := _at
		if i == 0:
			to = Convoy._ahead(_at, _path, 0.95)
		else:
			var trail: PackedVector3Array = j.get("trail", PackedVector3Array())
			Convoy._mark(trail, _at)
			j.trail = trail
			to = Convoy._behind(trail, 0.95)
		var d := to - (mind.post.at as Vector3)
		if d.length() > 0.03:
			mind.post.at = (mind.post.at as Vector3) + d.limit_length(2.0 * dt)
			mind.post.yaw = lerp_angle(float(mind.post.yaw), atan2(-d.x, -d.z), 1.0 - exp(-dt * 8.0))
			q.state = "walk"
			mind.stride = 1.25
		return
	var me := Knock.spot(v)
	if not j.has("me") or (j.me as Vector3).distance_to(me) > 0.9:
		j.me = me
		j.aim = Knock.beside(v, i)
	if Knock.come(mind, q, dt, j.aim, Knock.CALL if cap == "knock" else Knock.STORM, Lang.t("Капитан, судно тонет, в шлюпку!")):
		mind.post.yaw = lerp_angle(float(mind.post.yaw), Repair._face(me - (mind.post.at as Vector3)), 1.0 - exp(-dt * 8.0))


# --- сохранение


func save() -> Dictionary:
	if job.is_empty():
		return {"guilt": guilt} if guilty() else {}
	var wet: bool = job.step in ["watch", "pick", "row"] or ship() == null
	return {"k": job.k, "save": job.save, "hurt": job.hurt, "sick": job.sick, "fight": job.fight, "sad": job.get("sad", false), "down": job.get("down", false), "loan": job.get("loan", ""), "cap": cap if cap == "stay" else "", "guilt": guilt, "wet": wet, "n": boats.filter(func(l: Lifeboat) -> bool: return l._own == null).size(),
		"boats": boats.map(func(l: Lifeboat) -> Dictionary: return {"at": G.arr(l.global_position), "yaw": l.global_rotation.y, "men": l.men.map(func(m: Dictionary) -> String: return Court.key(m)), "me": l.me, "own": is_instance_valid(l._own)}) if wet else []}


func restore(d: Dictionary) -> void:
	guilt = float(d.get("guilt", -1.0))
	if d.has("k"):
		_back = d


## Продолжить с того места, где записались: на судне - заново к шлюпкам, на воде - в тех же шлюпках.
func _resume() -> void:
	var d := _back
	var keep := {"hurt": d.hurt, "sick": d.sick, "fight": d.fight, "sad": d.sad, "loan": d.get("loan", "")}
	if not d.wet:
		if not is_instance_valid(s.vessel) or people(s.vessel).is_empty():
			return  # команда ещё не вышла на палубу
		_back = {}
		s.store["boat"] = maxi(s.count("boat"), int(d.n))
		_begin(d.k, s.vessel, d.save)
		job.merge(keep, true)
		return
	_back = {}
	job = {"k": d.k, "v": null, "save": d.save, "step": "watch", "t": 0.0, "seat": {}, "haul": [], "keep": [], "spots": [], "hewn": 0, "down": d.down, "shore": Vector3.INF}
	job.merge(keep, true)
	cap = d.cap
	boats.clear()
	for b: Dictionary in d.boats:
		var at := G.vec(b.at)
		var own: Vehicle = null
		for n: Node in G.game.vehicles.get_children():
			var v := n as Vehicle
			if v and b.own and v._len < 9.6 and v.global_position.distance_to(at) < 6.0:
				own = v
			elif v and v._len > 4.5 and job.v == null and v.global_position.distance_to(at) < 90.0 and (v.sunk or v.water > v._room * 0.2):
				job.v = v
		var l := Lifeboat.adrift(self, own, boats.size(), Transform3D(Basis(Vector3.UP, float(b.yaw)), at))
		boats.append(l)
		s.boats.append(l)
		for k: String in b.men:
			var m := s.court.mate(k)
			if m.is_empty():
				continue
			m.job = "follow"
			m.at = b.at
			if s.person(m) == null:
				s._bring(m)
			l.take(m)
		if b.me:
			l.take_me()
			cap = "in"
