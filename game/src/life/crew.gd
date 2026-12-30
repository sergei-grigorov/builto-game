class_name Crew
extends Node3D
## Артель деревни: рубит деревья, носит брёвна, пилит доски и кладёт дом по одной детали. Поначалу строит с
## ошибками: пожалеет балок - крыша рухнет, тогда обломки разбирают и делают как надо.
## Живёт, только пока игрок рядом; без него деревня растёт по часам (Folk).

const TRIP := 6.0  # сколько запаса даёт одна ходка
const ROOM := 26.0  # больше у стройки не складывают
const SAW := 0.45
const STEP := 1.6  # одна видимая штука в куче

var v: Dictionary
var pile := 0.0
var heap: SitePile
var gifts: Gifts
var staples: Staples  # доски, брусья и камень у стройки и у судна в починке
var _mix := {}  # из чего сейчас состоит запас, кроме сырья: что -> штук
var _mix_t := 0.0
var _rest := 0.0  # сколько из него остаётся сырьём
var fare: Fare
var _spot := Transform3D.IDENTITY  # где лежит куча
var _spot_at := Vector3.INF  # у какой стройки
var _taken: Dictionary = {}  # деревья и вещи, за которые уже взялись
var _logs: Array[LooseItem] = []
var _crash := 0.0
var over := Crossing.new()  # плоты за лесом, камнем и дичью на тот берег


func setup(village: Dictionary) -> void:
	v = village
	pile = float(v.get("pile", 0.0))
	heap = SitePile.new(self)
	add_child(heap)
	gifts = Gifts.new(self)
	add_child(gifts)
	staples = Staples.new(self)
	add_child(staples)
	over.host = self
	over.restore(v.get_or_add("rafts", []))
	fare = Fare.new(self)
	add_child(fare)


## Что артель отвечает переправе, см. Crossing.
func raft_way(what: String, id: String, n: int) -> Variant:
	match what:
		"home":
			return store()
		"have":
			return Beach.count(v, "log") + (int(pile / STEP) if raw() == "log" else 0)
		"take":
			if raw() == "log" and pile >= STEP * n:
				pile -= STEP * n
				return true
			return G.folk.beach.add(v, "log", -n) >= n
		"give":
			if id == "meat":
				Larder.add(v, n * 0.8)
				v.stock["hide"] = int(v.stock.get("hide", 0)) + 1
			elif id == raw():
				pile += Gifts.unit(id) * n
			elif id == "log":
				G.folk.beach.add(v, "log", n)
			else:
				v.stock[id] = int(v.stock.get(id, 0)) + n
		"need":
			return 12 if id == "meat" else maxi(LogRaft.fits(id, {}, Crossing.MEN), ceili((minf(need(), ROOM) - pile) / Gifts.unit(id)))
		"hands":
			return clampi(int(v.pop) / 2, 1, 6)
		"word":
			return v.name
	return 0


func raw() -> String:
	return {"wood": "log", "stone": "block", "adobe": "adobe", "stilt": "bamboo", "tent": "log"}[v.style]


func placed() -> bool:
	return _spot_at != Vector3.INF


## Где лежит куча: у стройки, а без неё - у края площади. Стройка далеко переехала - старая куча остаётся штабелем, и её
## переносят.
func place() -> Transform3D:
	var at := gifts.site()
	if _spot_at == at or placed() and heap.amount() > 0 and not v.has("site"):
		return _spot
	if placed() and heap.amount() > 0:
		if gifts.close(_spot.origin):
			_spot_at = at
			return _spot
		gifts.leave(raw(), pile / Gifts.unit(raw()), _spot)
		pile = 0.0
		heap.lay(raw(), 0)
	_spot_at = Vector3.INF
	_spot = gifts.find(raw())
	_spot_at = at
	return _spot


## Куда подходят с ношей: сбоку от кучи.
func store() -> Vector3:
	return Gifts.side(place(), raw(), v.fire)


static func cost(q: Array) -> float:
	var s: Vector3 = q[2]
	return clampf(s.x * s.y * s.z * 2.6, 0.12, 3.0) if not str(q[0]) == "block" or s.x < 2.0 else 2.0


## Запас стройки - уже не одни брёвна: что пойдёт следующим, то напилено, наколото и лежит своими штабелями, сколько его уйдёт.
func _sort(dt: float) -> void:
	_mix_t -= dt
	if _mix_t > 0.0 and not is_equal_approx(_rest, pile) and _mix.is_empty():
		_rest = pile
	if _mix_t > 0.0:
		return
	_mix_t = 1.0
	_mix = {}
	_rest = pile
	if v.has("site") and not v.has("tear"):
		var left := pile
		for i in mini((v.queue as Array).size(), 90):
			var e: Array = v.queue[i]
			var id := str(e[0])
			var c := cost(e)
			if left < c:
				break
			left -= c
			if id == raw() or not (_mix.has(id) or _mix.size() < Staples.KINDS and Staples.fits(id)):
				continue
			_mix[id] = int(_mix.get(id, 0)) + 1
			_rest -= c
		staples.lay("site", v.site, _mix, _beside)
	staples.tick()


## Место под новый штабель - рядком с кучей стройки. Не вышло - где угодно вокруг неё, но искать так дорого.
func _beside(id: String) -> Transform3D:
	var o := place()
	var f := SitePile.foot(id)
	var out := (o.basis.z * Vector3(1, 0, 1)).normalized()
	var step := (SitePile.foot(raw()).y + f.y) * 0.5 + 0.55
	for k in 4:
		for e: float in [1.0, -1.0]:
			var xf := gifts._seat(o.origin + out * e * (step + k * 1.7), out, f)
			if G.flat(xf.origin - gifts.site()).length() > gifts._core() + f.y * 0.5 + 0.4 and gifts._score(xf, f, true) >= 0.0:
				return xf
	return gifts.find(id)


## Сколько ещё нужно на всю стройку сверх того, что подарено.
func need() -> float:
	var n := 0.0
	var own := {}
	for q: Array in v.queue:
		var k := Gifts.kin(q[0])
		if not own.has(k):
			own[k] = gifts.have(k)
		var c := cost(q)
		var got := minf(c, float(own[k]))
		own[k] = float(own[k]) - got
		n += c - got
		if n > ROOM:
			break
	return n


## Хватает ли материала на следующую деталь.
func able() -> bool:
	if (v.queue as Array).is_empty() or v.has("tear") or v.get("stage", "") in ["crash", "launch", "clear"]:
		return false
	var c := cost(v.queue[0])
	return pile + minf(c, gifts.have(Gifts.kin(v.queue[0][0]))) >= c


var _call_t := 0.0
var _called := {}  # кого уже звали -> когда можно снова


## Появилось что класть или кончилось чем - свободных зовут сразу: сами они глянули бы на стройку, только догуляв до полуминуты.
func _call(dt: float) -> void:
	_call_t -= dt
	if _call_t > 0.0:
		return
	_call_t = 0.7
	if v.get("stage", "") == "build" and (v.queue as Array).is_empty() and v.has("site") and not v.has("tear") and not v.has("pit") and not G.folk.people.any(func(o: Variant) -> bool: return is_instance_valid(o) and is_same((o as Person).village, v) and (o as Person)._steps.any(func(e: Dictionary) -> bool: return e.get("do", "") == "build")):
		# Последнюю охапку бросили на полпути - ночь, тревога, - и сдать дом стало некому: деревня после этого не строила больше ничего.
		done()
		return
	var h := G.sky.hour()
	if not v.has("tear") and ((v.queue as Array).is_empty() or not v.has("site") or not v.get("stage", "") in ["build", "clear"]) or h < 6.0 or h > 18.4 or Folk.storm():
		return
	var now := Time.get_ticks_msec()
	if _called.size() > 60:
		_called.clear()
	for o: Variant in _at_home():
		if not is_instance_valid(o):
			continue
		var q := o as Person
		if q.brain != null or not q._steps.is_empty() or q._t < 2.0 or q.state == "sleep" or q._lying or q._talk > 0.0 or not q.alarm.is_empty() or not q._way.is_empty() or int(_called.get(q.get_instance_id(), 0)) > now:
			continue
		if lays(q) or short(q) and pile < minf(need(), ROOM):
			_called[q.get_instance_id()] = now + 8000
			q._t = 0.0


func _process(dt: float) -> void:
	var c := Laps.open()
	_call(dt)
	c = Laps.cut(&"артель: позвать", c)
	if not _seek.is_empty() and not _seek.has("done"):
		G.flora.scout(_seek, _taken)
		c = Laps.cut(&"артель: дерево поодаль", c)
	if v.has("site") and _spot_at != v.site and heap.amount() > 0:
		place()
	v.pile = pile
	_sort(dt)
	heap.show_pile(raw(), _rest)
	c = Laps.cut(&"артель: куча", c)
	over.tick(dt)
	Laps.shut(&"артель: переправа", c)
	if _crash > 0.0:
		_crash -= dt
		if _crash <= 0.0:
			if v.stage == "launch":
				v.stage = ""
				G.folk.launch(v, true)
				G.folk.built(v)
			else:
				_after_crash()


## Подарок игрока лёг прямо в кучу: артель пустит его в дело, а имя растёт сразу.
func gift(st: Dictionary) -> void:
	var n := Gifts.pieces(st)
	gifts.store(st.id, n)
	gifts.accept(st.id, n)


## Доброе имя за принесённое: чем лучше тебя уже знают, тем меньше прибавляет каждое бревно.
func owe(worth: float) -> void:
	v.gift = float(v.get("gift", 0.0)) + worth
	v.push = float(v.get("push", 0.0)) + worth
	G.folk.thanks(v, worth * Gifts.FAME * clampf(1.0 - int(v.rep) / 140.0, 0.3, 1.3), "stuff")
	if float(v.gift) >= Folk.GIFT and not v.get("extra", false):
		v.extra = true
		G.folk.thanks(v, 8.0, "stuff")
		G.say(Lang.t("%s: из твоих брёвен строим ещё один дом. Спасибо!") % v.name, "ok")


## За вещь уже кто-то взялся.
func taken(i: int) -> bool:
	return _taken.has(i)


func take(i: int) -> void:
	_taken[i] = true


func drop(i: int) -> void:
	_taken.erase(i)


# --- кому что делать


## Шаги для этого жителя: куда идти, что делать, сколько и чем кончить. Пусто - дела нет.
func next(q: Person) -> Array:
	var prey := Trapper.first(q)
	if not prey.is_empty():
		return prey
	if v.has("tear"):
		return _prying()
	if v.has("pit") and not _curb():
		return [] if _curbing() else _digging()
	var stage: String = v.get("stage", "")
	if stage == "crash" and lays(q):
		# Крыша валится: стоят и ждут, пока осядет пыль, а не уходят на полдня носить чужой груз к берегу.
		return [{"go": Vector3.INF, "r": 1.0, "do": "wait", "t": 2.0, "face": v.site, "carry": "", "fn": Callable()}]
	if stage in ["crash", "launch"]:
		return []
	if stage == "clear":
		return _clearing()
	var spit := _unspit()
	if not spit.is_empty():
		return spit
	var torn := G.folk.outcry.mend(self, q)
	if not torn.is_empty():
		return torn
	var away := over.next(q)
	if not away.is_empty():
		return away
	var build := lays(q)
	var got := gifts.job(q) if not build else []
	if not got.is_empty():
		return got
	if q.role == "smith" and Folk.tier(v) < Ages.metal(v) and G.rng.randf() < 0.6 and (not build or _at_home().any(func(o: Variant) -> bool: return is_instance_valid(o) and o != q and _laying(o))):  # к горну - только когда кто-то и вправду кладёт
		return _forging(q)
	if q.role == "hunter" and not build and not _taken.has("hunt") and Larder.want(v):
		var trip := Larder.hunt(q, v.fire, 75.0, func(n: float) -> void:
			if not Kitchen.feast(q, v, q.get_meta("game", {})):
				Larder.add(v, n * 0.8)
			v.stock["hide"] = int(v.stock.get("hide", 0)) + 1
			G.snd.at("thud", v.fire, -6.0))
		if not trip.is_empty():
			return trip
		trip = _hunt_over(q)
		if not trip.is_empty():
			return trip
	if q.role == "hunter" and not build:
		var loops := Trapper.village(self, q)
		if not loops.is_empty():
			return loops
	var own := G.folk.elder.steward.chore(self, q)
	if not own.is_empty():
		return own
	var given := _given()
	if not given.is_empty():
		return given
	var queue: Array = v.queue
	if _down():
		return []  # в шахте кто-то есть: крышу над ним не ставят, ждут, пока вылезет
	var want := minf(need(), ROOM)
	# Куча почти полна - носить больше некуда: кладут все, кто свободен, а не только плотник, кузнец и охотник.
	if able() and (q.role in ["builder", "smith", "hunter"] or gifts.have(Gifts.kin(queue[0][0])) > 0.0 or pile >= want - TRIP * 0.5 or build):
		return lay()
	if queue.is_empty():
		want = 9.0 if G.rng.randf() < 0.35 else 0.0  # запас впрок
	if pile < want:
		return _fetching(q)
	return []


const HANDS := {"farmer": 0, "weaver": 1, "fisher": 2, "trader": 3, "hunter": 4}  # кого зовут класть, если мастеров нет: охотника последним, он кормит


## Его ли дело сейчас класть. Дом заложен, материал в куче есть - плотник и кузнец строят, а брёвна, подарки и берег на остальных.
## Мастеров дома меньше двух - недостающих заменяют те, кто остался.
func lays(q: Person) -> bool:
	if not able() and not _litter():
		return false
	if q.role in MASTERS:
		return true
	_at_home()
	return _subs.has(q.get_instance_id())


var _litter_on := false
var _litter_till := 0


## Рухнуло, и обломки ещё лежат, или на участке стоит развалина: пока их не вынесут, строить негде. Это дело тех же, кто кладёт. Среди
## трёх новосёлов нет ни плотника, ни охотника - разбирают те, кто есть, а не ждут их вечно.
func _litter() -> bool:
	if v.has("tear"):
		return (v.tear as Array).any(func(id: int) -> bool: return not _taken.has("tear%d" % id) and G.build.parts.has(id))
	var stage: String = v.get("stage", "")
	if stage == "crash":
		return true
	if stage != "clear":
		return false
	var now := Time.get_ticks_msec()
	if now >= _litter_till:
		_litter_till = now + LOOK
		var left := _rubble(v.site, 9.0)
		_litter_on = left.is_empty() or left.any(func(b: LooseItem) -> bool: return not _taken.has(b.get_instance_id()))
	return _litter_on


## Дом заложен, а класть не из чего: за брёвнами идут все, кто свободен, а не только плотник с крестьянином. Охотник кормит деревню.
func short(q: Person) -> bool:
	return not q.kid and q.role != "hunter" and v.has("site") and v.get("stage", "") == "build" and not (v.queue as Array).is_empty() and not able()


const MASTERS: Array[String] = ["builder", "smith"]


const LOOK := 500  # мс: чаще деревню не пересчитывают

var _home: Array[Person] = []
var _subs := {}  # кто сейчас строит вместо мастеров
var _home_till := 0


## Взрослые, кто сейчас в деревне и сам себе хозяин. Спрашивает каждый житель и каждый носильщик, а людей обходят раз в полсекунды.
func _at_home() -> Array[Person]:
	var now := Time.get_ticks_msec()
	if now < _home_till:
		return _home
	_home_till = now + LOOK
	_home.clear()
	_subs.clear()
	var others: Array[Person] = []
	var all: bool = v.has("tear")  # развалину разбирают все, кто есть: пока она стоит, строить негде, и другого дела у деревни важнее нет
	var need := 6 if all else 2
	for o: Variant in G.folk.people:
		if not is_instance_valid(o):
			continue
		var q := o as Person
		if q.guest or q.kid or q.dead or q.brain != null or not is_same(q.village, v):
			continue
		_home.append(q)
		if not q.role in MASTERS:
			others.append(q)
		elif q._steps.is_empty() or _laying(q):
			need -= 1  # у горна, в лесу или с чужой ношей мастер не строит: строят двое, и на его место встаёт другой
	if need < 1:
		return _home
	# Сперва те, кто кладёт или свободен: занятый долгой ходкой заменит мастера только через минуту.
	others.sort_custom(func(a: Person, b: Person) -> bool:
		var x := int(HANDS.get(a.role, 3)) + (0 if a._steps.is_empty() or _laying(a) else 10)
		var y := int(HANDS.get(b.role, 3)) + (0 if b._steps.is_empty() or _laying(b) else 10)
		return x < y or x == y and a.index < b.index)
	for q in others.slice(0, mini(need, others.size() if all else maxi(1, others.size() - 1))):
		_subs[q.get_instance_id()] = true
	return _home


## Занят ли он кладкой: несёт деталь к стене или ставит её.
static func _laying(q: Person) -> bool:
	return q._steps.any(func(e: Dictionary) -> bool: return e.get("do", "") == "build")


## Сперва развалины: пока на участке хлам, новый дом не поставить. Принесённым игроком заняты носильщики: см. Gifts.
func _given() -> Array:
	for k: String in v.get("lost", {}):
		var i := int(k)
		if k != Folk.CAMP and i < (v.plots as Array).size():
			var at := G.vec(v.plots[i])
			for b in _rubble(at, 7.5):
				if not _taken.has(b.get_instance_id()):
					return _haul(b, at, 7.5)
	return []


## Взять деталей на одну ходку и поставить. Подаренное идёт первым: его берут из штабеля и несут на глазах.
func lay() -> Array:
	var got: Array = []
	var src: Array = []
	var large := (v.queue as Array).size() > 90 or (v.get("plan", []) as Array).size() > 150
	while not (v.queue as Array).is_empty() and got.size() < (3 if not large else 9):
		if not got.is_empty() and (_apart(got[-1], v.queue[0]) or not able() or (got[0][1] as Transform3D).origin.distance_to((v.queue[0][1] as Transform3D).origin) > 3.2):
			break
		var c := cost(v.queue[0])
		pile = maxf(0.0, pile - (c - gifts.pay(Gifts.kin(v.queue[0][0]), c, src)))
		got.append(v.queue.pop_front())
	var p: Vector3 = (got[0][1] as Transform3D).origin
	var c: Vector3 = v.get("site", p)
	# Встаёт снаружи дома, лицом к детали.
	var out := (p - c) * Vector3(1, 0, 1)
	if out.length() < 0.5:
		out = (v.fire as Vector3 - c) * Vector3(1, 0, 1)
	var stand := p + out.normalized() * (0.9 + maxf(0.0, 2.6 - out.length() * 0.5) * 0.3)
	stand.y = G.world.top(stand.x, stand.z)
	var steps := []
	if not src.is_empty():
		var xf := G.arr_xf(src[0].xf)
		steps.append({"go": Gifts.side(xf, src[0].id, stand), "r": 1.2, "wait": 14.0, "do": "lift", "t": 0.4, "face": xf.origin, "carry": "", "fn": Callable()})
	elif not Rim.hidden(p):
		# Своё берут из кучи стройки и несут на плече, а не достают из воздуха.
		var mine := staples.at("site", str(got[0][0]))
		var by := Gifts.side(mine[0], str(got[0][0]), stand) if not mine.is_empty() else store()
		steps.append({"go": by, "r": 1.9 if mine.is_empty() else 1.3, "wait": 14.0, "do": "lift", "t": 0.5, "face": place().origin if mine.is_empty() else (mine[0] as Transform3D).origin, "carry": "", "fn": Callable()})
	for i in got.size():
		var e: Array = got[i]
		steps.append({"curb": (e[3] as Dictionary).get("ring", false), "go": stand if i == 0 else Vector3.INF, "r": 1.5, "do": "build", "t": 0.9 if not large else 0.3, "face": e[1].origin, "carry": str(src[0].id) if i == 0 and not src.is_empty() else (str(e[0]) if Staples.fits(str(e[0])) else raw()) if i == 0 and not steps.is_empty() else "", "undo": func() -> void: G.folk._put(v, e), "fn": func() -> void:
			G.folk._put(v, e)
			G.snd.at("place_wood" if Items.get_def(e[0]).get("part", {}).get("stuff", "wood") == "wood" else "place_stone", (e[1] as Transform3D).origin, -6.0)
			if (v.queue as Array).is_empty() and i == got.size() - 1:
				done()})
	return steps


## Колодец: сперва кольцо из камня, потом шахта внутри него, лестница в шахту и только тогда столбы с крышей.
func _curb() -> bool:
	return (v.queue as Array).any(func(e: Array) -> bool: return (e[3] as Dictionary).get("ring", false))


## Последние камни кольца ещё в руках.
func _curbing() -> bool:
	return G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and is_same((q as Person).village, v) and (q as Person)._steps.any(func(e: Dictionary) -> bool: return e.get("curb", false)))


## Кольцо и лестницу кладут отдельно от того, что за ними.
static func _apart(a: Array, b: Array) -> bool:
	return (a[3] as Dictionary).get("ring", false) != (b[3] as Dictionary).get("ring", false) or (a[3] as Dictionary).get("shaft", false) != (b[3] as Dictionary).get("shaft", false)


var _runged := false  # лестницу в старую шахту уже несут


## Сидит ли кто-нибудь в шахте недостроенного колодца. Лестницу ему опустят, а накрывать подождут.
func _down() -> bool:
	var left: Array = v.queue
	if not v.has("site") or left.is_empty() or (left[0][3] as Dictionary).has("shaft") or not left.any(func(e: Array) -> bool: return e[0] == "wellhead"):
		return false
	var o: Vector3 = v.site
	var inside := func(p: Vector3) -> bool: return p.y < o.y - 0.4 and G.flat(p).distance_to(G.flat(o)) < 1.0
	var sits: bool = inside.call(G.player.global_position) or G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and inside.call((q as Person).global_position))
	if sits and not _runged and not (left.any(func(e: Array) -> bool: return (e[3] as Dictionary).has("shaft"))) and not Array(G.build.structure.near(o - Vector3(0, 2.0, 0), 3.0)).any(func(id: int) -> bool: return G.build.parts.has(id) and G.build.parts[id].item == "ladder"):
		# Колодец из прежней записи, без лестницы в чертеже: несут её первой.
		var t := Transform3D(Basis(Vector3.UP, atan2(o.x - v.p.x, o.z - v.p.z)), o)
		var add := Blueprint.well().filter(func(e: Array) -> bool: return (e[3] as Dictionary).has("shaft"))
		for e: Array in add:
			e[1] = t * (e[1] as Transform3D)
		v.queue = add + left
		_runged = true
		return false
	return sits


## Яма под погреб или колодец: копают лопатами, по выемке.
func _digging() -> Array:
	if _taken.has("pit"):
		return []
	_taken["pit"] = true
	var q: Array = v.pit[0]
	var at := G.vec(q[0])
	var out := ((v.fire as Vector3) - at) * Vector3(1, 0, 1)
	var stand := at + (out.normalized() if out.length() > 0.5 else Vector3.RIGHT) * (float(q[1]) + 0.75)
	stand.y = G.world.top(stand.x, stand.z)
	return [{"go": stand, "r": 0.9, "do": "dig", "tool": "shovel", "t": 6.0, "face": at, "soil": "dirt", "carry": "", "undo": func() -> void: _taken.erase("pit"), "fn": func() -> void:
		_taken.erase("pit")
		G.folk.dig_out(v, 1)
		G.snd.at("dig", at, -4.0)}]


## Старый дом разбирают сверху вниз: киркой поддел, скинул на землю, набрал охапку и отнёс в кучу стройки. Каждая деталь снята рукой.
func _prying() -> Array:
	var ids: Array = v.tear
	var got: Array[int] = []
	var at := Vector3.INF
	# Втроём ходят реже: сперва скидывают побольше, потом уносят. По три доски за ходку три новосёла возились с одним домом почти полдня.
	var few := _at_home().size() <= 4
	var most := 8 if few and ids.size() < 200 else 3 if ids.size() < 60 else 6 if ids.size() < 200 else 10
	for id: int in ids:
		if _taken.has("tear%d" % id) or not G.build.parts.has(id):
			continue
		var o: Vector3 = (G.build.parts[id] as Build.Piece).xf.origin
		if at == Vector3.INF:
			at = o
		elif o.distance_to(at) > 3.0:
			continue
		got.append(id)
		if got.size() >= most:
			break
	if got.is_empty():
		return []
	var c: Vector3 = v.get("site", at)
	var out := (at - c) * Vector3(1, 0, 1)
	if out.length() < 0.5:
		out = (v.fire as Vector3 - c) * Vector3(1, 0, 1)
	var stand := at + out.normalized() * 1.5
	stand.y = G.world.top(stand.x, stand.z)
	var steps := []
	var down: Array[MeshInstance3D] = []  # что уже скинули
	var clean := func() -> void:
		for m in down:
			if is_instance_valid(m):
				m.queue_free()
		down.clear()
	for i in got.size():
		var id := got[i]
		_taken["tear%d" % id] = true
		steps.append({"go": stand if i == 0 else Vector3.INF, "r": 1.6, "do": "build", "tool": "pick", "t": 1.7 if got.size() < 6 else 0.6 if few else 0.9, "face": at, "carry": "", "undo": func() -> void:
			_taken.erase("tear%d" % id)
			clean.call(), "fn": func() -> void:
			_taken.erase("tear%d" % id)
			_pry(id, stand, down)})
	steps.append({"go": stand, "r": 1.6, "do": "lift", "t": 0.9, "face": at, "carry": "", "undo": clean, "fn": clean})
	steps.append({"go": store(), "r": 2.0, "do": "drop", "t": 0.5, "carry": raw(), "undo": clean, "fn": func() -> void:
		pile = minf(ROOM, pile + 0.25 * got.size())
		G.snd.at("place_wood2", store(), -8.0)})
	return steps


## Снять деталь: она съезжает на землю к ногам того, кто её поддел.
func _pry(id: int, to: Vector3, down: Array[MeshInstance3D]) -> void:
	(v.get("tear", []) as Array).erase(id)
	if G.build.parts.has(id):
		var p: Build.Piece = G.build.parts[id]
		if to.distance_to(G.player.global_position) < 70.0:
			var look := SitePile.look(p.item)
			var m := G.model("", G.folk)
			m.mesh = look[0]
			var size: Vector3 = p.size / SitePile.size_of(p.item)
			m.global_transform = p.xf * Transform3D(Basis.from_scale(size), Vector3.ZERO) * (look[1] as Transform3D)
			var o := to + Vector3(G.rng.randf_range(-0.7, 0.7), 0.12 + down.size() * 0.06, G.rng.randf_range(-0.7, 0.7))
			var t := m.create_tween()
			t.tween_property(m, "global_position", o, clampf(sqrt(maxf(0.1, p.xf.origin.y - o.y) / 4.9), 0.2, 1.1)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			down.append(m)
			G.snd.at("place_wood2", p.xf.origin, -6.0)
		G.build.lifting = true
		G.build.remove(id)
		G.build.lifting = false
	if (v.get("tear", [0]) as Array).is_empty():
		v.erase("tear")


## Коса заперла вход в гавань: каменщик выходит по ней и снимает глыбу за глыбой, с дальнего края. Стоит на соседней глыбе; где встать
## не на что, камень уйдёт без него, когда туда не смотрят, см. Mouth._strip.
func _unspit() -> Array:
	var p: Dictionary = v.get("port", {})
	if not p.has("pry") or _taken.has("spit"):
		return []
	var fort: Vector3 = G.arr_xf(p.wings[-1][0]).origin if not (p.get("wings", []) as Array).is_empty() else G.arr_xf(p.xf).origin
	var ids: Array = (p.pry as Array).filter(func(id: int) -> bool: return G.build.parts.has(id) and (G.build.parts[id] as Build.Piece).item == "block")
	ids.sort_custom(func(a: int, b: int) -> bool: return (G.build.parts[a] as Build.Piece).xf.origin.distance_to(fort) > (G.build.parts[b] as Build.Piece).xf.origin.distance_to(fort))
	for id: int in ids:
		var e: Build.Piece = G.build.parts[id]
		var o := e.xf.origin
		for near: int in G.build.structure.near(o, 4.0):
			var b: Build.Piece = G.build.parts.get(near)
			if b == null or near == id or not b.item in ["block", "ashlar"] or b.xf.origin.distance_to(fort) > o.distance_to(fort) - 0.5 or G.flat(b.xf.origin - o).length() > 3.4:
				continue
			var stand := Vector3(b.xf.origin.x, b.xf.origin.y + b.size.y * 0.5, b.xf.origin.z)
			_taken["spit"] = true
			return [{"go": stand, "r": 1.4, "do": "build", "tool": "pick", "t": 6.0, "face": o, "carry": "", "undo": func() -> void: _taken.erase("spit"), "fn": func() -> void:
				Mouth.take(v, id)
				G.snd.at("place_wood2", o, -4.0)
				Fx.dust(o + Vector3(0, e.size.y * 0.5, 0), 1.0, Color("a9a49a"))},
				{"go": store(), "r": 2.0, "do": "drop", "t": 0.5, "carry": "block", "undo": func() -> void: _taken.erase("spit"), "fn": func() -> void:
				_taken.erase("spit")
				v.stock["stone"] = int(v.stock.get("stone", 0)) + 4
				G.snd.at("place_wood2", store(), -8.0)}]
	return []


## Кузнец: ломает руду у скалы, несёт в горн, куёт. Три ходки - и вся деревня переходит на новый металл.
func _forging(q: Person) -> Array:
	var src := Toil.source(v, "block", q.global_position, {})
	if src.do != "ore":
		return []  # руду ломают у скалы, а голую землю киркой не бьют
	var rock: Vector3 = src.at
	var wide := float(FloraDefs.LIST[src.it.k].get("r", 0.5))
	var fire: Vector3 = Toil.anvil(v)
	var metal: String = Items.METALS.keys()[Folk.tier(v) + 1]
	return [{"go": rock, "r": 1.4 + wide, "do": "ore", "t": 9.0, "face": rock, "carry": "", "fn": func() -> void: G.snd.any("pick", 3, rock, -4.0)},
		{"go": fire, "r": 1.5, "do": "forge", "t": 8.0, "face": fire, "carry": "block", "fn": func() -> void:
			v.forge = int(v.get("forge", 0)) + 1
			G.snd.at("anvil1", fire, -2.0)
			if int(v.forge) >= 3:
				v.forge = 0
				v.tier = Folk.tier(v) + 1
				v.stock_day = -1
				G.say(Lang.t("%s: кузнец сделал инструмент, теперь у всех %s") % [v.name, {"copper": Lang.t("медный"), "bronze": Lang.t("бронзовый"), "iron": Lang.t("железный"), "steel": Lang.t("стальной")}[metal]], "ok")}]


## kind и put - добыть не на стройку, а в запас деревни: что и как это записать.
func _fetching(q: Person, kind := "", put := Callable()) -> Array:
	var steps := []
	var hoard := put.is_valid()
	var home := store() if not hoard else Beach.store(v)
	if not hoard:
		kind = raw()
		var ready := G.folk.elder.steward.draw(self)
		if not ready.is_empty():
			return ready
	if kind == "log" and v.style != "tent" or v.style == "tent":
		if not _aim.is_empty() and (G.flora.gone.has(_aim.id) or _taken.has(_aim.id)):
			_aim = {}
		_logs.assign(_logs.filter(func(o: Variant) -> bool: return is_instance_valid(o)))
		for b in _logs.duplicate():
			if not _taken.has(b):
				_taken[b] = true
				var box := {"b": b}  # вещь могли унести: замыкание держит её через словарь
				steps = [{"go": b.global_position, "r": 1.7, "do": "lift", "t": 1.0, "face": b.global_position, "carry": "", "fn": func() -> void:
					_taken.erase(box.b)
					if is_instance_valid(box.b):
						_logs.erase(box.b)
						(box.b as Node).queue_free()}]
				break
		if steps.is_empty():
			var it := _tree(q) if _aim.is_empty() else _aim
			if it.is_empty():
				v.bare = true  # рядом вырублено: пора собирать лесоповал
				if G.rng.randf() < 0.45:
					var p := _plant()
					if not p.is_empty():
						return [p]
				it = _far_tree(q)
			if not it.is_empty() and hoard and Ford.crosses(home, it.p):
				return []  # за рекой берут лес только на стройку
			if not it.is_empty():
				var far: Variant = Crossing.beyond(home, it.p)
				_aim = it if far == null else {}
				if far == null:
					return [{"go": Vector3.INF, "r": 1.0, "do": "wait", "t": 1.5, "carry": "", "fn": Callable()}]  # прикидывает, как туда пройти
				if far:
					var by := over.open("log", it.p, q)
					if not by.is_empty():
						return by
				_taken[it.id] = true
				var beats := [0]
				var side := (home - (it.p as Vector3)) * Vector3(1, 0, 1)
				return [{"go": (it.p as Vector3) + side.normalized() * 0.9, "r": 1.4, "do": "chop", "t": 40.0, "face": it.p, "carry": "", "undo": func() -> void: _taken.erase(it.id), "each": func() -> bool:
					if G.flora.gone.has(it.id):
						return true
					if not G.flora._near.has(Flora.cell(it.p)):
						# Далеко от игрока лес не нарисован: рубит без зарубок.
						beats[0] += 1
						if int(beats[0]) > 9:
							G.flora.fell_far(it)
							return true
						return false
					return G.flora.chop(it, q.global_position, 2.3, true) <= 0.0, "fn": func() -> void:
					_taken.erase(it.id)
					_mark_logs(it)}] + _way_home(it, home)
			return []  # живых деревьев не видно: ищут дальше, а воздух не рубят
	else:
		# Глину копают в глинище, камень бьют у валуна, бамбук рубят: ходка пустой не бывает.
		var src := Toil.source(v, kind, q.global_position, _taken)
		if src.is_empty():
			return []
		var at: Vector3 = src.at
		if src.do == "chop":
			var it: Dictionary = src.it
			_taken[it.id] = true
			var side := (home - at) * Vector3(1, 0, 1)
			steps = [{"go": at + side.normalized() * 0.8, "r": 1.4, "do": "chop", "t": 30.0, "face": at, "carry": "", "undo": func() -> void: _taken.erase(it.id), "each": func() -> bool:
				return G.flora.gone.has(it.id) or not G.flora._near.has(Flora.cell(it.p)) or G.flora.chop(it, q.global_position, 2.3, true) <= 0.0, "fn": func() -> void: _taken.erase(it.id)}]
		else:
			var out := (q.global_position - at) * Vector3(1, 0, 1)
			var wide := float(FloraDefs.LIST[src.it.k].get("r", 0.5)) if src.has("it") else 0.2
			steps = [{"go": at + (out.normalized() if out.length() > 0.5 else Vector3.RIGHT) * (wide + 0.8), "r": 1.0, "do": src.do, "t": 7.0, "face": at, "soil": "stone" if kind == "block" else "clay", "carry": "", "fn": Callable()}]
	steps.append({"go": home, "r": 1.9, "do": "drop", "t": 0.6, "carry": kind, "fn": func() -> void:
		if hoard:
			put.call()
		else:
			pile += TRIP
		G.snd.at("place_wood" if kind in ["log", "bamboo"] else "place_stone", home, -4.0)})
	if kind == "log" and not hoard and G.rng.randf() < SAW and not (v.queue as Array).is_empty():
		steps.append({"go": home, "r": 2.2, "do": "saw", "t": 5.0, "face": home, "carry": "", "fn": func() -> void: Fx.burst(home + Vector3(0, 0.8, 0), Color("e3b878"), 10, 1.0)})
	return steps


## Вырубку у деревни засаживают тем, что здесь росло.
func _plant() -> Dictionary:
	var p := Rafting.room(v.p, 15.0, 44.0)
	if p == Vector3.INF:
		return {}
	var kind: String = {"wood": "birch", "stone": "fir", "tent": "fir", "stilt": "palm", "adobe": "palm"}.get(v.style, "")
	var all: Array = FloraDefs.TREE_KIND.keys()
	if not kind in all:
		kind = all[0]
	return {"go": p, "r": 1.3, "do": "dig", "t": 3.2, "face": p, "carry": "", "fn": func() -> void:
		if Rafting.vacant(p, 2.6):
			G.flora.plant_tree(kind, p)
			G.snd.at("step_dirt1", p, -6.0)}


## Дерево свалено далеко: брёвна несут к воде, связывают и сплавляют к деревне. И сажают новое на место срубленного.
func _way_home(it: Dictionary, home: Vector3) -> Array:
	var out := []
	var r := Rafting.route(it.p, home)
	if not r.is_empty():
		out = [{"go": r.a, "r": 2.6, "do": "drop", "t": 1.2, "carry": "log", "fn": func() -> void: G.snd.any("splash", 3, r.a, -4.0)},
			Rafting.ride(r.a, r.b),
			{"go": home, "r": 1.9, "do": "drop", "t": 0.6, "carry": "log", "fn": func() -> void:
				over.adopt(r.a, r.b, 3)
				pile += TRIP * 1.5
				G.snd.at("place_wood", home, -4.0)}]
	var p := Rafting.replant(it)
	if not p.is_empty():
		out.push_front(p)
	return out


var _seek: Dictionary = {}
var _aim := {}  # дерево, к которому ищут дорогу: пока не ясно, за рекой ли оно


## Артель расходится: переправа окончена, всё добытое в куче.
func leave() -> void:
	over.drop()
	v.pile = pile


## Всё рядом вырублено: идут к ближайшему живому дереву, как бы далеко оно ни росло.
func _far_tree(q: Person) -> Dictionary:
	if _seek.is_empty() or _seek.has("done") and (_seek.best as Dictionary).is_empty() and Time.get_ticks_msec() > int(_seek.t) + 40000:
		_seek = {"c": q.global_position, "i": 0, "best": {}, "t": Time.get_ticks_msec()}
	if not _seek.has("done"):
		return {}
	var it: Dictionary = _seek.best
	if not it.is_empty():
		_seek = {}
	return it


## Дичи на своём берегу нет, а за рекой она ходит: туда охотники плывут плотом, втроём и с ножами.
func _hunt_over(q: Person) -> Array:
	for c in G.fauna.list:
		var p := c.global_position
		if c.dead or c.tame or int(c.d.get("meat", 0)) <= 0 or int(c.d.get("dmg", 0)) > 13 or c.has_meta("hunted") or G.flat(p - v.fire).length() > 140.0 or G.world.water_level(p.x, p.z) > -900.0:
			continue
		if Crossing.beyond(store(), p) == true:
			return over.open("meat", p, q)
	return []


## Свободное дерево не в самой деревне, ближнее к складу. За реку - только когда на своём берегу пусто.
func _tree(q: Person) -> Dictionary:
	var best := {}
	var bs := 58.0
	var other := {}
	var bo := 58.0
	var c: Vector3 = v.p
	var home := store()
	for k: Vector2i in G.flora._near:
		if G.flat(Vector3((k.x + 0.5) * Flora.CELL, 0, (k.y + 0.5) * Flora.CELL) - q.global_position).length() > 60.0:
			continue
		for it: Dictionary in G.flora._near[k].items:
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t != "tree" or float(d.len) <= 0.0 or d.log == "" or _taken.has(it.id) or G.flora.gone.has(it.id) or it.get("young", false):
				continue
			if G.flat(it.p - c).length() < 13.0 or absf(it.p.y - c.y) > 9.0 or G.flat(it.p - G.player.global_position).length() < 5.0:
				continue
			var s := G.flat(it.p - q.global_position).length()
			if s >= bs and s >= bo:
				continue
			if Ford.crosses(home, it.p):
				if s < bo:
					bo = s
					other = it
			elif s < bs:
				bs = s
				best = it
	return best if not best.is_empty() else other


## Дерево упало: запомнить его брёвна, чтобы унести именно их, а не те, что лежат у игрока.
func _mark_logs(it: Dictionary) -> void:
	await get_tree().create_timer(5.0).timeout
	if not is_instance_valid(G.loose):
		return  # мир за это время закрыли
	for b in G.loose.get_children():
		if b is LooseItem and str(b.st.id).begins_with("log") and b.global_position.distance_to(it.p) < 14.0 and not b in _logs and b.has_meta("own"):
			_logs.append(b)
			break


# --- ошибка, обвал, переделка


## Мастерство растёт с каждой переделкой и с тем, чему научил игрок.
func skill() -> float:
	return float(v.get("skill", 0)) + (v.knows as Dictionary).size() * 0.5


## Новая стройка: иногда артель спешит с крышей - без балок и фронтонов. Правильный список остаётся на случай обвала.
## solid - из подаренного: тут не спешат и балок не жалеют.
func begin(kind: String, solid := false) -> void:
	v.stage = "build"
	v.plan = (v.queue as Array).duplicate()
	v.flaw = false
	if solid:
		return
	if Shipwright.PLANS.has(kind) and kind != "dinghy" and not kind in Dinghy.KINDS and G.rng.randf() < 0.45 - skill() * 0.12:
		# Пожалели шпангоутов: через один. На берегу стоит, а на воде борт не выдержит.
		var ribs := [0]
		v.leaky = true
		v.queue = (v.queue as Array).filter(func(q: Array) -> bool:
			if q[3].get("form", "") != "rib":
				return true
			ribs[0] += 1
			return int(ribs[0]) % 2 == 1)
		return
	if not kind in ["house", "rich"] or v.style in ["tent", "stilt"] or G.rng.randf() > 0.62 - skill() * 0.14:
		return
	var weak := []
	for q: Array in v.queue:
		var s: Vector3 = q[2]
		var y: float = (q[1] as Transform3D).origin.y - (v.site as Vector3).y
		var beam: bool = y > 2.2 and s.x > 3.5 and (q[0] == "beam" or v.style == "adobe" and q[0] == "log" and absf((q[1] as Transform3D).origin.distance_to(v.site) - y) > 0.12)
		var gable := absf(s.y - 0.30) < 0.001 and absf(s.z - 0.26) < 0.001 and y > 2.2
		if not beam and not gable:
			weak.append(q)
	if weak.size() < (v.queue as Array).size():
		v.flaw = true
		v.queue = weak


func done() -> void:
	if not v.has("site"):
		v.stage = ""
		return
	if v.get("flaw", false):
		# Последняя доска легла - и лишний вес некому держать.
		v.stage = "crash"
		_crash = 7.0
		for id: int in _mine():
			var p: Build.Piece = G.build.parts[id]
			if p.xf.origin.y - (v.site as Vector3).y > 2.2:
				G.build.structure.set_extra(id, 300.0)  # вылезли на крышу всей артелью
			G.build._dirty[id] = true
		if G.player.global_position.distance_to(v.site) < 45.0:
			G.say(Lang.t("%s: крыша трещит!") % v.name, "bad")
		for q in G.folk.people:
			if q.village == v and q.global_position.distance_to(v.site) < 9.0:
				q.flee(v.site)
		return
	if Folk.FLEET.has(v.done[-1]):
		# Последний гвоздь забит: отходят, выбивают подпорки - и на воду.
		v.stage = "launch"
		_crash = 1.0
		return
	v.stage = ""
	G.folk.built(v)


## Номера стоящих деталей этой стройки.
func _mine() -> Array:
	var out := []
	for id in G.build.structure.near((v.site as Vector3) + Vector3(0, 1.5, 0), 9.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and _slot(p.item, p.xf.origin) >= 0:
			out.append(id)
	return out


func _slot(item: String, o: Vector3) -> int:
	var plan: Array = v.plan
	for i in plan.size():
		if plan[i][0] == item and (plan[i][1] as Transform3D).origin.distance_squared_to(o) < 0.0025:
			return i
	return -1


func _after_crash() -> void:
	for id: int in _mine():
		G.build.structure.set_extra(id, 0.0)
	v.queue = rest()
	v.flaw = false
	v.skill = int(v.get("skill", 0)) + 1
	v.stage = "clear"
	if G.player.global_position.distance_to(v.site) < 60.0:
		G.say(Lang.t("%s: крыша рухнула, балок пожалели. Разберут и сделают крепче") % v.name)


## Обломки рухнувшего дома. Узнаём по месту и роду, а не по метке: вещь, что убиралась с глаз, метку теряет.
func _rubble(at: Vector3, r: float) -> Array[LooseItem]:
	var out: Array[LooseItem] = []
	for c: Node in G.loose.get_children():
		var b := c as LooseItem
		if b and not b.is_queued_for_deletion() and G.flat(b.global_position - at).length() < r and (Gifts.WORTH.has(b.st.id) or Items.get_def(b.st.id).has("fit") or Items.get_def(b.st.id).get("part", {}).has("size") and Items.get_def(b.st.id).c == "build"):
			out.append(b)
	return out


## Унести обломок со всем, что лежит вплотную. Каждая ходка убирает его с места.
func _haul(b: LooseItem, at: Vector3, r: float) -> Array:
	var id := b.get_instance_id()
	_taken[id] = true
	var box := {"b": b}
	return [{"go": b.global_position, "r": 3.2, "wait": 12.0, "do": "lift", "t": 0.7, "face": b.global_position, "carry": "", "undo": func() -> void: _taken.erase(id), "fn": func() -> void:
			_taken.erase(id)
			var c: Vector3 = box.b.global_position if is_instance_valid(box.b) else at
			for o in _rubble(at, r):
				if o.get_instance_id() == id or o.global_position.distance_to(c) < 1.8 and not _taken.has(o.get_instance_id()):
					o.queue_free()
					pile = minf(ROOM, pile + 0.8)},
		{"go": store(), "r": 2.0, "do": "drop", "t": 0.5, "carry": raw(), "fn": func() -> void: pile = minf(ROOM, pile + 0.8)}]


func _clearing() -> Array:
	var left := _rubble(v.site, 9.0)
	for b in left:
		if not _taken.has(b.get_instance_id()):
			return _haul(b, v.site, 9.0)
	if not left.is_empty():
		return []  # последние обломки ещё несут
	v.stage = "build"
	if (v.queue as Array).is_empty():
		done()
	return []


## Чего ещё не хватает до правильного дома: и то, что не положено, и то, что рухнуло, и забытые балки.
func rest() -> Array:
	if not v.has("plan") or not v.has("site"):
		return v.queue
	var stand := {}
	var old: Array = v.get("tear", [])  # прежний дом ещё не разобран: его балки не в счёт
	for id: int in _mine():
		if id in old:
			continue
		var p: Build.Piece = G.build.parts[id]
		stand[_slot(p.item, p.xf.origin)] = true
	var left := []
	for i in (v.plan as Array).size():
		if not stand.has(i):
			left.append(v.plan[i])
	return left
