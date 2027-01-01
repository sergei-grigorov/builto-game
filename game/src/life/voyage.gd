class_name Voyage
extends RefCounted
## Море старосты. Он может взойти на судно своей деревни и повести его сам: моряки становятся его командой с прежним капитаном, все
## приказы, порядки и бунты такие же, как на своём судне, а вернётся домой - судно и люди снова деревенские. Вперёдсмотрящий любого
## судна игрока докладывает о портах и о пустеющем трюме, а зайти или пройти мимо, решает старший. В чужой деревне главу встречают:
## дают дом на время стоянки и кормят его людей.

const HOME := 170.0  # ближе к своему берегу судно можно сдать
const SEE := 340.0  # с такого расстояния виден порт
const ASK := 20.0  # с на ответ, потом решает капитан
const STAY := 1.6  # суток кормят людей гостя
const AGAIN := 4.0  # раньше второй раз не потчуют

var ask: Dictionary = {}  # {v - порт, t, why - food или port}
var pilot: Dictionary = {}  # {crew, to, way}
var guest: Dictionary = {}  # {v, home, until}
var _t := 0.0
var _told := {}  # порт -> когда о нём докладывали
var _path := {}  # фарватер, который ищет поток


func _E() -> Elder:
	return G.folk.elder


# --- своё судно деревни


## Команда, взятая у деревни вместе с судном.
func lent() -> Squad:
	for s in G.folk.fleet.crews():
		if s.loan != "" and not s.mates.is_empty():
			return s
	return null


func why_not(v: Dictionary, s: Vehicle) -> String:
	if not _E().heads(v):
		return Lang.t("Судно деревни слушает её старосту")
	if lent():
		return Lang.t("Ты уже ведёшь судно деревни")
	if s.sunk or s.lost or s.hauling or s.folk != str(v.id):
		return Lang.t("Это судно не на ходу")
	if G.folk.freight.dealing(s):
		return Lang.t("Судно ещё грузят, подожди")
	if int(v.pop) < 6:
		return Lang.t("Людей в деревне мало, некому идти")
	return ""


## Глава поднимается на борт и ведёт судно. Капитан остаётся капитаном: пока глава молчит, правит он.
func take(v: Dictionary, s: Vehicle) -> String:
	var no := why_not(v, s)
	if no != "":
		return no
	var load := {}
	var manned := false
	for t: Dictionary in G.folk.harbor.trips.duplicate():
		if is_same(t.get("ship"), s):
			manned = true
			load = t.get("load", {})
			if t.has("camp"):
				G.folk.harbor._strike(t.camp)
			G.folk.harbor.trips.erase(t)
			G.folk.harbor._crew_off(t)
	G.folk.harbor._cargo(s, {})
	G.folk.dockside.wake(s)
	s.folk = ""
	s.moored = true
	s.linear_velocity = Vector3.ZERO
	# Прежняя команда игрока могла разойтись, а её запас ещё лежит на берегу: он не пропадает.
	var c := G.folk.crew if G.folk.crew.mates.is_empty() and G.folk.crew.store.values().all(func(k: int) -> bool: return k <= 0) else Squad.new(true)
	if c != G.folk.crew:
		G.folk.fleet.others.append(c)
	c.vessel = s
	c._vessel_at = s.global_position
	c.depot = s.global_position
	c.ashore = false
	c.go = false
	c.loan = str(v.id)
	c.store = {}
	c.known[v.id] = true
	var n := clampi(ceili(s.hands()) + 1, 2, mini(7, int(v.pop) - 4))
	var skip := [Elder.chief(v), int(_E().me.get("deputy", -1))]
	# Судно взяли прямо из рейса - люди уже на палубе. Стояло у берега - зовут тех, кто в деревне, и на борт они идут сами.
	var order: Array = Kin.ids(v)
	order.reverse()
	order = order.filter(func(i: int) -> bool: return not i in skip)
	var seen := order.filter(func(i: int) -> bool: return Elder.person(v, i) != null)
	var rest := order.filter(func(i: int) -> bool: return not i in seen)
	order = rest + seen if manned else seen + rest
	var walk := false
	for i: int in order.slice(0, n):
		var q := Elder.person(v, i) if not manned else null
		var m := {"village": v.id, "index": i, "name": Elder.name_at(v, i), "trade": "hunt", "role": "", "job": "follow", "work": "sailor", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(q.global_position if q else s.global_position), "since": G.sky.time, "near": G.sky.time}
		m.who = Kin.leave(v, i)
		c.mates.append(m)
		if q:
			walk = true
			q._drop_steps()
			q._get_up()
			q.guest = true
			var b := Mate.new()
			b.m = m
			b.s = c
			b.shore = true
			q.brain = b
		c.set_role(m, "helm" if c.mates.size() == 1 else c.wanted(), s if q == null else null)
		if c.mates.size() == 1:
			m.cap = true
	c.vessel = s
	# На большое судно деревни не хватит: недостающих до наименьшей команды берут в порту из пришлых.
	var few := mini(int(Complement.of(s).low) - c.mates.size(), Complement.pool(v))
	if few > 0:
		v.press = {"n": Complement._gone(v) + few, "t": snappedf(G.sky.time, 0.01)}
		for k in few:
			c.rest.append(Complement.sailor(v, c))
		c.ranks.share()
	if walk:
		c.ashore = true
		c.depot = c.bank() if c.bank() != Vector3.INF else Freight.bank_near(v, s.global_position)
	for id: String in load:
		if Items.has(id) and int(load[id]) > 0:
			Hold.stow(s, id, int(load[id]))
	var cap: String = c.mates[0].name if not c.mates.is_empty() else "?"
	_E().me.sea = {"since": G.sky.time, "men": c.mates.size()}
	if walk:
		c._go_aboard(false)
		G.say(Lang.t("%s, капитан: собираю людей, сейчас все будут на борту. Каюта твоя, веди. Молчишь - правлю я") % cap, "ok")
	else:
		G.say(Lang.t("%s, капитан: добро пожаловать на борт. Каюта твоя, веди. Молчишь - правлю я") % cap, "ok")
	return ""


## Судно снова деревенское: груз с него выносят на склад, люди сходят на берег и идут по домам. Ничего не переносится само.
func give_back() -> String:
	var c := lent()
	if c == null:
		return Lang.t("Судна деревни у тебя нет")
	if not _home.is_empty():
		return Lang.t("Люди уже сходят на берег")
	var v: Dictionary = G.folk.villages.get(c.loan, {})
	var s: Vehicle = c.vessel if is_instance_valid(c.vessel) else null
	if v.is_empty() or v.has("empty"):
		c.loan = ""
		return Lang.t("Возвращать уже некому: судно и люди теперь твои")
	if s == null:
		c.loan = ""
		return Lang.t("Судна больше нет")
	if Vector2(v.shore[0], v.shore[1]).distance_to(G.flat(s.global_position)) > HOME:
		return Lang.t("Сперва приведи судно домой")
	if c.court.mutiny.riot.size() > 0:
		return c.court.mutiny.balk("moor")
	if not c.ashore:
		c.go = false
		if s.linear_velocity.length() > 1.5:
			return Lang.t("Сначала останови судно")
		c._go_ashore()  # своих шлюпок нет - люди дождутся на борту лодок с берега
	pilot = {}
	c.cruise.drop()
	s.moored = true
	c.ranks.pay_off(c.rest.size())  # пришлые моряки получают расчёт в порту
	var goods := Freight.goods(s)
	for id: String in goods.keys():
		# Запас команды уже в этом счёте, а лежит не в трюме: иначе просили бы у трюма больше, чем там есть, и не взяли бы ничего.
		goods[id] = int(goods[id]) - maxi(0, c.count(id))
		if not Items.has(id) or int(goods[id]) <= 0 or not Hold.take(s, id, int(goods[id])):
			goods.erase(id)
	for id: String in c.store:
		if Items.has(id) and c.count(id) > 0:
			goods[id] = int(goods.get(id, 0)) + c.count(id)
	c.store = {}
	v.coins = int(v.coins) + int(goods.get("coin", 0))
	goods.erase("coin")
	s.folk = str(v.id)
	if not goods.is_empty():
		var t := {"id": randi() & 0xffffff, "from": v.id, "to": v.id, "ship": s, "load": goods.duplicate(), "leg": "home"}
		G.folk.harbor._cargo(s, goods)
		G.folk.freight.carry(v, s, Harbor.unload(t), [], t)
	_home = {"crew": c, "v": v, "ship": s, "rich": not goods.is_empty(), "lost": maxi(0, int((_E().me.get("sea", {}) as Dictionary).get("men", 0)) - c.mates.size()), "t": 0.0}
	G.say(Lang.t("%s: судно дома. Груз несут на склад, люди сходят на берег") % v.name, "ok")
	return ""


var _home: Dictionary = {}  # судно сдают: {crew, v, ship, rich, lost, t}


## Кто ступил на берег, тот снова житель. Кого никто не видит, тот уже дома. Нет шлюпки или шторм - ждут, пока снимут груз, и
## сходят, как команды самой деревни: у причала по сходням, на рейде вниз, в трюм, а не тают на палубе.
func _dismiss() -> void:
	var c: Squad = _home.crew
	var v: Dictionary = _home.v
	_home.t = float(_home.t) + 1.0
	var going := c.ashore or not c.boats.is_empty() or is_instance_valid(_home.ship) and G.folk.freight.of_ship(_home.ship) != null
	for m: Dictionary in c.mates.duplicate():
		var q := c.person(m)
		var rowing := c.boats.any(func(l: Lighter) -> bool: return m in l.men and l._step != "land")
		var here := q != null and c._aboard(q) and not rowing
		var near := q != null and q.global_position.distance_to(G.player.global_position) < 60.0 and not Creature.unseen(q)
		if (rowing or here and going) and near and float(_home.t) < 180.0:
			continue
		c.mates.erase(m)
		var i := Kin.enter(v, m)
		if q == null:
			continue
		q.index = i
		if here and near and is_instance_valid(_home.ship):
			c._free(q)
			q._drop_steps()
			q.guest = false
			Boarding.retire(q, _home.ship)
			continue
		if rowing or c._aboard(q) or not G.folk._live.has(v.id):
			G.folk.people.erase(q)
			q.queue_free()
			continue
		c._free(q)
		q._drop_steps()
		q.brain = null
		q.guest = false
		q.collision_layer = G.LAYER_BODY
		var all := _E().vacant(v, G.folk.dwellings(v))
		if not all.is_empty():
			q.home = (all[q.index % all.size()] as Vector3) + Vector3(0, 0.4, 0)
	if not c.mates.is_empty():
		return
	for l: Variant in c.boats:
		if is_instance_valid(l):
			(l as Node).queue_free()
	c.boats.clear()
	c.loan = ""
	c.vessel = null
	c._vessel_at = Vector3.INF
	c.ashore = false
	c.go = false
	if is_instance_valid(_home.ship):
		G.folk.dockside.wake(_home.ship)
	if _E().heads(v):
		_E().me.erase("sea")
		if int(_home.lost) > 0:
			_E().feel(Lang.t("не все вернулись с моря"), -5.0 * int(_home.lost))
		else:
			_E().feel(Lang.t("судно вернулось с добром") if _home.rich else Lang.t("судно вернулось целым"), 4.0 if _home.rich else 1.0)
	_home = {}


# --- доклады


func tick(dt: float) -> void:
	_steer(dt)
	for c in G.folk.fleet.crews():
		c.cruise.steer(dt)
		c.plunder.prize.tick(dt)
	_t -= dt
	if _t > 0.0:
		return
	_t = 1.0
	if not _handing.is_empty():
		_resume()
	if not _home.is_empty():
		_dismiss()
	if not guest.is_empty() and G.sky.time > float(guest.until):
		guest = {}
	if not ask.is_empty():
		ask.t = float(ask.t) - 1.0
		if float(ask.t) <= 0.0:
			_decide()
	_look()
	_welcome()


## Судно, на котором сейчас игрок, и его команда.
func _mine() -> Squad:
	var d: Variant = G.player.deck if G.player.deck else G.player.vehicle
	return G.folk.fleet.of(d as Vehicle) if is_instance_valid(d) else null


## На сколько суток хватит еды.
static func days(c: Squad) -> float:
	return c.victual.days()  # счёт один со страницей отряда: и сырое, и стол, и шлюпки


static func _voice(c: Squad) -> String:
	for m: Dictionary in c.mates:
		if m.get("cap", false):
			return Lang.t("%s, капитан") % m.name
	for m: Dictionary in c.mates:
		if m.role == "look":
			return Lang.t("%s, вперёдсмотрящий") % m.name
	return str(c.mates[0].name)


## Порт, до которого ближе всего по прямой.
func nearest(s: Vehicle, far: float) -> Dictionary:
	var best := {}
	var bd := far
	for v: Dictionary in G.folk.around(s.global_position, 6, true):
		if v.get("born", false) and not v.has("empty") and G.folk._shore(v):
			var d := G.flat(Harbor.dock(v, s._len)).distance_to(G.flat(s.global_position))
			if d < bd:
				bd = d
				best = v
	return best


## О порте уже сказали иначе: второй раз не докладывают.
func hush(v: Dictionary) -> void:
	_told[v.id] = G.sky.time


func _look() -> void:
	if not ask.is_empty() or not pilot.is_empty():
		return
	var c := _mine()
	if c == null or c.mates.is_empty() or c.ashore or not is_instance_valid(c.vessel) or c.vessel.moored or not c.go or not c.court.mutiny.riot.is_empty():
		return
	if c.cruise.what.get("k", "") in ["town", "port"] or c.plunder.prize.on():
		return  # туда и идут: спрашивать нечего
	var p := c.vessel.global_position
	var fw := (-c.vessel.global_basis.z * Vector3(1, 0, 1)).normalized()
	var best := {}
	var bd := SEE
	for v: Dictionary in G.folk.around(p, 6, true):
		if not v.get("born", false) or v.has("empty") or not G.folk._shore(v):
			continue
		var to := (Harbor.dock(v, c.vessel._len) - p) * Vector3(1, 0, 1)
		var far := to.length()
		if far > bd or far < 45.0 or G.sky.time - float(_told.get(v.id, -9.0)) < Report.AGAIN or to.normalized().dot(fw) < 0.15:
			continue
		bd = far
		best = v
	if best.is_empty():
		return
	_told[best.id] = G.sky.time
	var far := roundi(bd / 10.0) * 10
	var foe := G.folk.war.wars.any(func(w: Dictionary) -> bool: return _E().me.get("head", false) and _E().me.v in [w.a, w.b] and best.id in [w.a, w.b])
	var text := Lang.t("Впереди порт %s, метров %d. Зайдём?") % [best.name, far]
	if foe:
		text += Lang.t(" Только там нам не рады: воюем")
	var in_ := func() -> void: put_in(c, best)
	var by := func() -> void: G.say(Lang.t("%s: есть, идём прежним курсом") % _voice(c))
	if G.folk.report.tell(c, "port " + str(best.id), text, false, [[Lang.t("Зайти в порт: %s") % best.name, in_], [Lang.t("Идём мимо"), by]], func() -> void: G.say(Lang.t("%s: значит, мимо") % _voice(c))):
		return
	# Послать некого - спрашивают с места.
	ask = {"v": best.id, "t": ASK, "why": "port", "far": far}
	G.say("%s: %s" % [_voice(c), text], "bad" if foe else "")
	G.snd.at("whistle", p, -10.0)


## Кнопки ответа, пока ждут решения: см. Harbor.hail.
func hail(a: Acts) -> void:
	if ask.is_empty() or _mine() == null:
		return
	var v: Dictionary = G.folk.villages.get(ask.v, {})
	a.list.append(Acts.act(Lang.t("Зайти в порт: %s") % v.get("name", "?"), "@talk", "", 0.0, func() -> void: answer(true)))
	a.list.append(Acts.act(Lang.t("Идём мимо"), "@down", "", 0.0, func() -> void: answer(false)))


func answer(yes: bool) -> void:
	var c := _mine()
	var id: String = ask.get("v", "")
	ask = {}
	if c == null or id == "":
		return
	if yes:
		put_in(c, G.folk.villages[id])
	else:
		G.say(Lang.t("%s: есть, идём прежним курсом") % _voice(c))


## Глава молчит: капитан решает сам. Без еды мимо порта не ходят, к врагу не заходят.
func _decide() -> void:
	var c := _mine()
	var why: String = ask.why
	var id: String = ask.v
	ask = {}
	if c == null:
		return
	if why == "food":
		G.say(Lang.t("%s: молчание - знак согласия. Заходим, без еды далеко не уйдём") % _voice(c))
		put_in(c, G.folk.villages[id])
	else:
		G.say(Lang.t("%s: значит, мимо") % _voice(c))


const BY := 120.0  # ближе этого до причала - уже у порта: вести туда незачем


## Старший промолчал, а люди голодны. Порт рядом - туда не ведут: от него только что отошли по приказу старшего, и якорь у того же
## берега ничего не дал бы. Порт дальше - ведут, но говорят, почему и как отменить.
func feed(c: Squad, v: Dictionary) -> void:
	if not is_instance_valid(c.vessel) or c.plunder.prize.on():
		return  # за чужим судном гонятся по приказу: о еде скажут после
	if G.flat(Harbor.dock(v, c.vessel._len)).distance_to(G.flat(c.vessel.global_position)) < BY:
		G.say(Lang.t("%s: идём, как приказано, но люди голодные. Еду можно купить тут же, в порту %s") % [_voice(c), v.name], "bad")
		return
	G.say(Lang.t("%s: молчание - знак согласия. Идём за едой в порт %s. Прикажешь другое - отверну") % [_voice(c), v.name])
	put_in(c, v)


## Капитан сам ведёт судно к причалу. Любой приказ о ходе и курсе отменяет заход.
func put_in(c: Squad, v: Dictionary) -> void:
	if is_instance_valid(c.vessel):
		var at := Harbor.haven(v, c.vessel._len, c.vessel.draft() + 0.2, c.vessel.global_position)
		if c.vessel._len > 32.0 or at == Vector3.INF:
			G.say(c.roads(v), "ok")  # такому судну в порту тесно: встаёт на рейде
			return
		sail_to(c, at, Lang.t("на порт %s") % v.name, str(v.id))  # причал мелок - на рейд


const PLANK := 1.5  # м: мельче доски на воде не различают


## Что стоит на воде у этой дороги: причалы и порты, стоящие суда, а у деревень вблизи - и всякий настил, какой там есть.
static func _walls(from: Vector3, to: Vector3, but: Vehicle) -> Array:
	var spots := [from, (from + to) * 0.5, to]
	var about := G.folk.dockside._about(spots, but)
	var out: Array = about[0] + about[1]
	var seen := {}
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages.get(id, {})
		if v.get("shore") == null or not spots.any(func(p: Vector3) -> bool: return G.flat(p).distance_to(G.flat(v.p)) < 460.0):
			continue
		for k in G.build.structure.near(G.folk._shore_xf(v).origin, 44.0):
			var p: Build.Piece = G.build.parts.get(k)
			if p == null or p.v != null:
				continue
			var o := p.xf.origin
			var l := G.world.water_level(o.x, o.z)
			if l < -900.0 or absf(o.y - l - 0.6) > 1.6:
				continue
			# Длинная доска - несколько клеток.
			var n := ceili(p.size.x / PLANK)
			for i in n:
				var q := p.xf * Vector3((float(i) + 0.5) / n * p.size.x - p.size.x * 0.5, 0, 0)
				var c := Vector2i(roundi(q.x / PLANK), roundi(q.z / PLANK))
				if not seen.has(c):
					seen[c] = true
					out.append(Dockside._box(Vector3(c.x * PLANK, 0, c.y * PLANK), 0.0, PLANK, PLANK))
	return out


const RAW := 80.0  # м: ближе этого к месту, где деревня ещё встаёт, не идут, а ждут
const LOOK_ROUND := 45.0  # с: дольше не ждут, крадутся самым малым


## Деревня у воды рядом с этой точкой, которую мир ещё не достроил: какие у неё мостки, пока не знает никто.
static func _raw(v: Dictionary, p: Vector3, far: float) -> bool:
	return v.get("shore") != null and not v.has("empty") and Vector2(v.shore[0], v.shore[1]).distance_to(G.flat(p)) < far and Ages.pending(v)


## Где у недостроенных деревень встанет пристань, когда к ним подойдут: полоса вдоль берега и на длину мостков в воду. Откуда идут и куда,
## того не загораживают.
static func _coming(from: Vector3, to: Vector3) -> Array:
	var out := []
	for id: String in G.folk.villages:
		var v: Dictionary = G.folk.villages[id]
		if not [from, (from + to) * 0.5, to].any(func(p: Vector3) -> bool: return _raw(v, p, 260.0)):
			continue
		var f := G.folk._shore_xf(v)
		var strip := Dockside._box(f * Vector3(0, 0, -5.0), f.basis.get_euler().y, 16.0, 54.0)
		if not [from, to].any(func(p: Vector3) -> bool: return Dockside._cross(strip, Dockside._box(p, 0.0, 14.0, 14.0))):
			out.append(strip)
	return out


static func _long(from: Vector3, way: Array) -> float:
	var n := 0.0
	for p: Vector3 in way:
		n += G.flat(p - from).length()
		from = p
	return n


## То же к любому месту на воде.
func sail_to(c: Squad, to: Vector3, name: String, id := "", again := false) -> void:
	if not is_instance_valid(c.vessel):
		return
	if not again:
		c.cruise.drop()
	var from := c.vessel.global_position
	# Рулевой у мели отворачивает раньше, чем коснётся дна: и дорогу ищут с тем же запасом, а нет такой - впритык.
	var need := c.vessel.draft() + 0.2
	var job := {"way": null, "crew": c, "to": id, "name": name, "again": again}
	_path = job
	_shores = _coast(from, c.vessel)
	stopped = null
	if not again:
		_closed.clear()
		barred = ""
	var walls := _walls(from, to, c.vessel) + _closed
	var shut := not _closed.is_empty()
	job.shut = shut
	var wide := c.vessel._wide * 0.5 + 1.0
	var soon := _coming(from, to)
	G.ask(job, "way", func() -> Array:
		# Дальше всего от берега, где вот-вот встанет пристань; в узкой протоке так не пройти - тогда мимо того, что уже стоит.
		if not soon.is_empty():
			for more: float in [1.0, 0.2]:
				var past := Harbor.fairway(from, to, need + more, walls + soon, wide, true)
				if not past.is_empty():
					return past
		# Сперва мимо причалов, мостков и стоящих судов. Не обойти их вовсе - по воде, как она есть: встанет перед ними рулевой.
		if not walls.is_empty():
			for more: float in [1.4, 0.4, 0.0]:
				var past := Harbor.fairway(from, to, need + more, walls, wide, true)
				if not past.is_empty():
					return past
		if shut:
			return []  # прямо здесь уже не пролезли: другой дороги нет, и второй раз туда не ведут
		# Судно уже в море, а не у причала: мель рядом с ним - такая же мель, через неё курс не берут. Нет иного пути - как от причала.
		for more: float in [0.4, 0.0]:
			var clear := Harbor.fairway(from, to, need + more, [], 0.0, true)
			if clear.is_empty():
				continue
			# Лучше дорога поглубже: под парусами сносит, и по самой кромке мели не пройти. Но не в большой обход.
			var deep := Harbor.fairway(from, to, need + 1.4, [], 0.0, true)
			return deep if not deep.is_empty() and _long(from, deep) < _long(from, clear) * 1.3 else clear
		var way := Harbor.fairway(from, to, need + 0.4)
		return way if not way.is_empty() else Harbor.fairway(from, to, need))


var _closed: Array = []  # места, где корпус уже не прошёл: дорогу этого рейса ведут мимо них
var barred := ""  # к кому не дошли, потому что прохода нет


## Лоцман доложил: этим местом корпусу не пройти. Ищут другую дорогу, а нет её - встают на якорь и говорят об этом, а не лезут снова.
func bar(c: Squad) -> void:
	if c.cruise.on():
		if not c.cruise.balk():
			c.cruise.finish("shut")
		return
	if pilot.is_empty() or not is_same(pilot.crew, c) or not is_instance_valid(c.vessel):
		return
	var p := c.vessel.global_position
	var d := (((pilot.way as Array)[0] as Vector3) - p) * Vector3(1, 0, 1)
	_closed.append(Dockside._box(p + d.normalized() * (c.vessel._len * 0.5 + 7.0), 0.0, 10.0, 10.0))
	sail_to(c, (pilot.way as Array)[-1], "", str(pilot.to), true)


var _shores := ""  # что стояло на берегах, когда меряли дорогу
var _shores_t := 0.0


## Что построено у воды вокруг: деревню за поворотом мир достраивает, только когда к ней подойдут, и пристань встаёт поперёк уже выбранной дороги.
static func _coast(p: Vector3, me: Vehicle) -> String:
	var out := []
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o != null and o != me and o.moored and not o.lost and o._len >= 6.0 and G.flat(o.global_position - p).length() < 150.0:
			out.append("s%d" % o.get_instance_id())  # кто-то встал у берега или ушёл
	for id: String in G.folk.villages:
		var v: Dictionary = G.folk.villages[id]
		if v.get("shore") != null and G.flat(p).distance_to(Vector2(v.shore[0], v.shore[1])) < 260.0:
			var done: Array = v.get("done", [])
			out.append("%s%s%s%s%s" % [id, "pier" in done, "wharf" in done, "port" in done, Ages.pending(v)])
	out.sort()
	return " ".join(out)


var _hold_on := false  # стоят перед недостроенным берегом
var _waits := -1  # с какого мига


## Велено ли этому судну в рейсе постоять.
func holds(c: Squad) -> bool:
	return c.cruise.holds or _hold_on and not pilot.is_empty() and is_same(pilot.crew, c)


## Берега изменились - дорогу меряют снова, от того места, где судно. Пока ищут, идут по прежней.
func _look_again(c: Squad, dt: float) -> void:
	_shores_t -= dt
	if _shores_t > 0.0 or not _path.is_empty():
		return
	_shores_t = 0.5
	if _coast(c.vessel.global_position, c.vessel) != _shores:
		sail_to(c, (pilot.way as Array)[-1], "", str(pilot.to), true)


var stopped: Squad = null  # кому старший отменил этот путь своим приказом


## Старший приказал своё про ход и курс: капитан больше не ведёт к берегу.
func ordered(c: Squad, what: String) -> void:
	if not _own:
		c.cruise.ordered(what)
		c.plunder.prize.ordered(what)
	if what in ["course", "hold", "left", "right", "stop", "moor", "long", "go", "slow"] and not _own and (not pilot.is_empty() and pilot.crew == c or not _path.is_empty() and _path.crew == c):
		pilot = {}
		_path = {}
		stopped = c


var _own := false  # ход даёт сам капитан, ведя к порту: это не приказ старшего


## Куда править, чтобы идти по самой прямой a-b, а не просто к её концу: снесло вбок - возвращаются на неё. Дорогу мерили по этой прямой,
## рядом с ней бывает мель. far - на сколько метров вперёд смотрят.
static func along(a: Vector3, b: Vector3, p: Vector3, far: float) -> Vector3:
	var u := (b - a) * Vector3(1, 0, 1)
	var l := u.length()
	if l < 1.0:
		return b
	u /= l
	return a + u * minf(maxf((p - a).dot(u), 0.0) + far, l)


func _steer(_dt: float) -> void:
	if not _path.is_empty() and _path.way != null:
		var j := _path
		_path = {}
		var c: Squad = j.crew
		if j.get("again", false):
			if not pilot.is_empty() and is_same(pilot.crew, c) and is_instance_valid(c.vessel) and not (j.way as Array).is_empty():
				pilot = {"crew": c, "to": j.to, "way": j.way, "from": c.vessel.global_position}
			elif j.get("shut", false) and not pilot.is_empty() and is_same(pilot.crew, c) and is_instance_valid(c.vessel):
				pilot = {}
				c.go = false
				c.vessel.moored = true
				barred = str(j.to)
				G.say(Lang.t("%s: дальше проход занят, корпусом не пройти, а другой дороги нет. Встали на якорь") % _voice(c), "bad")
			return
		if (j.way as Array).is_empty() or not is_instance_valid(c.vessel):
			G.say(Lang.t("%s: туда не подойти, мелко") % _voice(c), "bad")
			return
		_own = true
		var bad := c.command("go") if not c.go else ""
		_own = false
		if not c.go:
			G.say(bad, "bad")
			return
		pilot = {"crew": c, "to": j.to, "way": j.way, "from": c.vessel.global_position}
		_hold_on = false
		_waits = -1
		G.say(Lang.t("%s: беру курс %s") % [_voice(c), j.name], "ok")
	if pilot.is_empty():
		return
	var c: Squad = pilot.crew
	if not is_instance_valid(c.vessel) or c.mates.is_empty() or not c.court.mutiny.riot.is_empty():
		pilot = {}
		return
	if not c.go:
		pilot = {}
		return
	_look_again(c, _dt)
	var way: Array = pilot.way
	var p := c.vessel.global_position
	while way.size() > 1 and G.flat((way[0] as Vector3) - p).length() < maxf(10.0, c.vessel._len * 0.7):
		pilot.from = way.pop_front()
	var d := ((way[0] as Vector3) - p) * Vector3(1, 0, 1)
	var left := d.length()
	for i in way.size() - 1:
		left += G.flat((way[i + 1] as Vector3) - (way[i] as Vector3)).length()
	if way.size() == 1 and d.length() < maxf(9.0, c.vessel._len * 0.6):
		var v: Dictionary = G.folk.villages.get(pilot.to, {})
		pilot = {}
		c.go = false
		c.vessel.moored = true
		G.say(Lang.t("%s: пришли%s. Отдали якорь") % [_voice(c), ", " + str(v.name) if not v.is_empty() else ""], "ok")
		return
	var aim := along(pilot.get("from", p), way[0], p, maxf(20.0, c.vessel._len * 2.5)) - p
	c.course = atan2(-aim.x, -aim.z)
	c.canvas = 1.0 if left > 70.0 else 0.4 if left > 28.0 else 0.22
	if G.folk.villages.values().any(func(v: Dictionary) -> bool: return _raw(v, p, RAW)):
		c.canvas = minf(c.canvas, 0.22)  # впереди берег ещё строится: крадутся, пока не видно, что на нём
		var now := Time.get_ticks_msec()
		if _waits < 0:
			_waits = now
			G.say(Lang.t("%s: берег незнакомый, постоим, осмотримся") % _voice(c))
		_hold_on = now - _waits < int(LOOK_ROUND * 1000.0)
	elif _path.is_empty():
		_hold_on = false  # берег встал, и дорога мимо него уже измерена
		_waits = -1


# --- гость


## Главу другой деревни встречают: дают дом на время стоянки и кормят его людей. С кем воюют, того берут под стражу.
func _welcome() -> void:
	var E := _E()
	if not E.me.get("head", false) or not guest.is_empty() or G.folk.jail.on.size() > 0:
		return
	var v := G.folk.at(G.player.global_position, 62.0)
	if v.is_empty() or v.id == E.me.v or v.has("empty") or not G.folk._live.has(v.id) or int(v.pop) < 3:
		return
	var home := E.village()
	if G.folk.war.at_war(home, v):
		if G.sky.time - float(v.get("foe_at", -9.0)) > 1.0:
			v.foe_at = G.sky.time
			if v.has("prison"):
				v.wanted = G.sky.time
				G.say(Lang.t("%s: это же голова врагов! Взять его!") % v.name, "bad")
			else:
				G.say(Lang.t("%s: уходи, пока цел. С твоей деревней мы воюем") % v.name, "bad")
				v.rep = mini(int(v.rep), -6)
		return
	if G.sky.time - float(v.get("host_at", -99.0)) < AGAIN or G.sky.hour() < 6.5 or G.sky.hour() > 21.0 or int(v.rep) < -5:
		return
	v.host_at = G.sky.time
	var all := G.folk.dwellings(v)
	var at := Vector3.INF
	for i in range(all.size() - 1, -1, -1):
		if Elder._tenants(v, all[i]).is_empty():
			at = all[i]
			break
	if at == Vector3.INF and all.size() > 1:
		at = all[-1]
		for q in Elder._tenants(v, at):
			q.home = (all[0] as Vector3) + Vector3(0, 0.4, 0)  # хозяева на эти дни идут к соседям
	guest = {"v": v.id, "home": G.arr(at + Vector3(0, 0.4, 0)) if at != Vector3.INF else [], "until": G.sky.time + STAY}
	var men := _feed(v)
	G.folk.war.shift(home, v, 5)
	G.folk.thanks(v, 2.0, "trade")
	var who := Elder.name_at(v, Elder.chief(v))
	var text := Lang.t("%s, %s: рады гостю из деревни %s!") % [who, Elder.post(v), home.name]
	if at != Vector3.INF:
		text += Lang.t(" Дом для тебя на %s, метров %d.") % [TalkScreen.side(at - G.player.global_position), roundi(G.flat(at).distance_to(G.flat(G.player.global_position)))]
	if men > 0:
		text += Lang.t(" Людей твоих накормим")
	G.say(text, "ok")
	var q := Elder.person(v, Elder.chief(v))
	if q and q.brain == null:
		q.wave()
		G.snd.say(q, "hi")


## Люди гостя едят с общего стола хозяев.
func _feed(v: Dictionary) -> int:
	var n := 0
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		for m: Dictionary in s.mates:
			if G.vec(m.at).distance_to(v.p) < 220.0 and Larder.days(v) > 0.6:
				m.fed = G.sky.time + STAY - Squad.MEAL
				m.erase("weak")
				Larder.add(v, -STAY * 0.7)
				n += 1
	return n


## Гостевой дом: хозяева туда не ходят и не гонят.
func at_home(p: Vector3) -> bool:
	return not guest.is_empty() and not (guest.home as Array).is_empty() and G.vec(guest.home).distance_to(p) < 5.5


func save() -> Dictionary:
	return {"guest": guest, "told": _told, "handing": {"v": _home.v.id, "rich": _home.rich, "lost": _home.lost} if not _home.is_empty() else _handing}


var _handing: Dictionary = {}  # судно сдавали, когда мир сохранили: {v, rich, lost}


## После загрузки люди сходят на берег дальше, и судно остаётся за деревней.
func _resume() -> void:
	var d := _handing
	_handing = {}
	var c := lent()
	var v: Dictionary = G.folk.villages.get(d.v, {})
	if c == null or v.is_empty():
		return
	var s: Vehicle = null
	for n: Node in G.game.vehicles.get_children():
		if n is Vehicle and (n as Vehicle).folk == str(v.id) and (n as Vehicle).global_position.distance_to(c._vessel_at) < 25.0:
			s = n
	_home = {"crew": c, "v": v, "ship": s, "rich": d.rich, "lost": int(d.lost), "t": 0.0}


func restore(d: Dictionary) -> void:
	guest = d.get("guest", {})
	_told = d.get("told", {})
	_handing = d.get("handing", {})
	ask = {}
	pilot = {}
	_path = {}
	_home = {}
