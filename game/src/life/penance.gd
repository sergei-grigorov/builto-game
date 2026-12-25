class_name Penance
extends RefCounted
## Распорядок того, кто под стражей в чужом отряде или команде: еда и вода только утром и вечером, днём - работы, если есть что
## делать. На судне затыкают течь, зашивают борт, черпают воду и драят палубу, в лагере носят брёвна и камень. Часы те же, что в
## остроге, см. Jail. Под замком ходят свободно, а у костра под открытым небом связаны: развязывают только поесть и на работу.

const TIRED := 21.0  # столько ждут, пока он ест, прежде чем поторопить, секунд
const GONE := 44.0  # и столько, прежде чем забрать миску
const AWAY := 1.8  # отошёл от миски в лагере
const QUOTA := 18  # больше стольких движений в день не заставляют
const LEASH := 42.0  # дальше от лагеря на работах - окрик, ещё дальше - тревога
const LAZY: Array[float] = [16.0, 26.0]  # стоит без дела: до окрика и до тычка
const LAZY_LAND: Array[float] = [70.0, 105.0]  # в лесу одним взглядом не поймёшь, лентяй или ищет

var c: Culprit
var job: Dictionary = {}  # {k, at, need, got, leak} - at в осях судна или в мире
var _idle := 0.0
var _told := false
var _dish: Node3D = null
var _look := 0.0
var duty: Dictionary = {}  # работает сам, не под стражей: {at, did, scrub}
var _aide: Squad = null  # это судно глазами Repair


func _init(of: Culprit) -> void:
	c = of


static func day() -> bool:
	var h := G.sky.hour()
	return h > Jail.TOIL.x and h < Jail.TOIL.y


## Пора ли нести миску: приём пищи настал, а этого сидельца ещё не кормили.
func due() -> bool:
	if c.me.is_empty() or c.me.held.step != "in" or c.me.held.get("loose", false) or c.me.held.has("bowl"):
		return false
	return Jail._meal_no() > int(c.me.held.get("meal", Jail._meal_no()))


## Сколько часов до миски: спящего к ней разбудят.
func till_meal() -> float:
	if c.me.is_empty() or c.me.held.step != "in" or c.me.held.get("loose", false):
		return 999.0
	var h := G.sky.hour()
	return minf(fposmod(Jail.MEALS[0] - h, 24.0), fposmod(Jail.MEALS[1] - h, 24.0)) + 0.05


## Взяли под стражу: сегодняшние миски уже не в счёт, работать начнёт с утра.
func enter(h: Dictionary) -> void:
	duty = {}
	h.meal = Jail._meal_no()
	h.toiled = G.sky.day() if G.sky.hour() > 6.0 else -1
	job = {}
	_idle = 0.0
	_told = false


func clear() -> void:
	job = {}
	duty = {}
	_plate(false)


# --- миска


## Кок дошёл с миской и кружкой.
func served(q: Person) -> void:
	var h: Dictionary = c.me.held
	h.meal = Jail._meal_no()
	h.bowl = 0.0
	h.erase("ate")
	h.erase("drank")
	_told = false
	if G.player.rest != "":
		G.player.stand_up()
	_plate(true)
	G.snd.any("creak", 3, G.player.global_position, -6.0)
	var half: bool = h.get("half", false) or float(h.get("ration", 1.0)) < 1.0
	var text := Lang.t("%s: подъём, еда. Полмиски и полкружки, больше не заработал") if half else Lang.t("%s: подъём, еда. Каша и вода")
	if h.how == "rope" or h.how == "mast":
		h.free = true
		text += Lang.t(". Руки развязал, ешь при мне")
	G.say(text % q.pname, "" if half else "ok")
	G.player.acts.dirty = true


func eat() -> void:
	var h: Dictionary = c.me.held
	if not h.has("bowl") or h.has("ate"):
		return
	h.ate = true
	G.player.food = minf(100.0, G.player.food + (14.0 if _half(h) else 28.0))
	G.player.hands.swing("eat", 1.1, Callable())
	G.snd.any("eat", 1, G.player.global_position)
	_done(h)


func drink() -> void:
	var h: Dictionary = c.me.held
	if not h.has("bowl") or h.has("drank"):
		return
	h.drank = true
	G.player.thirst = minf(100.0, G.player.thirst + (26.0 if _half(h) else 48.0))
	G.snd.any("drink", 1, G.player.global_position)
	_done(h)


static func _half(h: Dictionary) -> bool:
	return h.get("half", false) or float(h.get("ration", 1.0)) < 1.0


func _done(h: Dictionary) -> void:
	G.player.acts.dirty = true
	if h.has("ate") and h.has("drank"):
		_take_back(h, "")


## Миску забрали: пустую или так и не тронутую. Развязанного вяжут снова, а днём гонят работать.
func _take_back(h: Dictionary, why: String) -> void:
	h.erase("bowl")
	h.erase("half")
	_plate(false)
	if why != "":
		G.say(why, "bad")
	if h.get("free", false):
		h.erase("free")
		if why == "":
			G.say(Lang.t("%s: поел - давай руки обратно") % _voice())
	G.player.acts.dirty = true


func _voice() -> String:
	var s := c.squad()
	if s == null:
		return ""
	var r := s.court.convoy.of(c.me)
	return str(r.warden.name) if r and not r.warden.is_empty() else str(s.mates[-1].name)


## Миска и кружка стоят на полу перед ним.
func _plate(on: bool) -> void:
	if is_instance_valid(_dish):
		_dish.queue_free()
	_dish = null
	if not on:
		return
	var p := G.player
	_dish = Node3D.new()
	var host: Node3D = p.deck if is_instance_valid(p.deck) else G.folk
	host.add_child(_dish)
	var at := p.global_position + Basis(Vector3.UP, p.yaw) * Vector3(0, 0, -0.55)
	var h := G.ray(at + Vector3(0, 0.8, 0), at - Vector3(0, 0.8, 0), G.SOLID, [p.get_rid()])
	_dish.global_position = h.position if not h.is_empty() else at
	G.item_model({"id": "stew", "n": 1}, _dish)
	var k := Node3D.new()
	k.position = Vector3(0.24, 0, 0.05)
	_dish.add_child(k)
	G.item_model({"id": "tea_cup", "n": 1}, k)


func _meal(s: Squad, h: Dictionary, dt: float) -> void:
	if due() and s.court.around(c.me).is_empty() and Jail._meal_no() > int(h.meal):
		h.meal = Jail._meal_no()  # нести некому: этот приём пищи пропал
		return
	if not h.has("bowl"):
		return
	h.bowl = float(h.bowl) + dt
	var gone: bool = h.get("free", false) and is_instance_valid(_dish) and G.flat(_dish.global_position - G.player.global_position).length() > AWAY
	if gone or float(h.bowl) > GONE:
		_take_back(h, Lang.t("%s: не хочешь - твоё право. Миску забираю, до следующего раза") % _voice())
	elif float(h.bowl) > TIRED and not _told:
		_told = true
		G.say(Lang.t("%s: ешь давай, ждать не буду") % _voice(), "bad")


# --- работы


## Сидит: миска, а днём - на работу, если есть на какую.
func sit(s: Squad, h: Dictionary, dt: float) -> void:
	_meal(s, h, dt)
	if h.has("bowl") or not day() or int(h.get("toiled", -1)) == G.sky.day() or h.what == "jail" and h.how == "rope" or due():
		return
	_look -= dt
	if _look > 0.0:
		return
	_look = 3.0
	h.did = 0
	job = _next(s, h)
	if job.is_empty():
		h.toiled = G.sky.day()
		return
	h.erase("free")
	_idle = 0.0
	_told = false
	if h.how == "rope" and not h.get("axe", false):  # после загрузки топор уже при нём
		G.player.bag.gain({"id": "axe_stone", "n": 1})
		h.axe = true
	G.say(Lang.t("%s: на работу! %s. Кормят вечером") % [_voice(), _word()], "bad")
	s.court.convoy._step(s.court.convoy.of(c.me), "toil")


func _word() -> String:
	return {"pail": Lang.t("В трюме вода: вычерпай"), "plug": Lang.t("Течёт борт: заткни мешками"), "board": Lang.t("Пробит борт: прибей доску"), "scrub": Lang.t("Надраишь палубу"),
		"wood": Lang.t("Неси брёвна, жерди или доски"), "stone": Lang.t("Неси камень или глину")}.get(job.get("k", ""), "")


## Куда идти и где стоять, в мире. INF - где угодно (в лесу за брёвнами).
func spot() -> Vector3:
	var s := c.squad() if duty.is_empty() else _aide
	if job.is_empty() or s == null:
		return Vector3.INF
	if job.has("local"):
		return s.vessel.global_transform * (job.at as Vector3) if is_instance_valid(s.vessel) else Vector3.INF
	return job.at if not _haul().is_empty() else Vector3.INF


## Что делать дальше: сперва течь, потом вода, потом борт, а в чистые дни - палуба.
func _next(s: Squad, h: Dictionary) -> Dictionary:
	if int(h.get("did", 0)) >= QUOTA:
		return {}
	if h.how == "rope":
		if int(h.get("did", 0)) > 0:
			return {}
		var at: Vector3 = s.depot if s.depot != Vector3.INF and s.depot.distance_to(G.player.global_position) < 60.0 else c._held_at
		return {"k": ["wood", "stone"][G.sky.day() % 2], "at": at, "need": 4.0, "got": 0.0}
	var v := s.vessel
	if not is_instance_valid(v):
		return {}
	var y := s.mend.yard()
	if y:
		s.mend.refresh(true)
		for l: Dictionary in s.mend.leaks:
			if l.low and not l.bag:
				return {"k": "plug", "leak": l, "at": _foot(v, Repair._spot(v, l)), "local": true, "need": 3, "got": 0}
	if v.water > 0.05:
		var p := s.mend._pool(v, 0)
		if p != Vector3.INF:
			return {"k": "pail", "at": p, "local": true, "need": clampi(ceili(v.water / Repair.PAIL), 3, 8), "got": 0}
	if y:
		for l: Dictionary in s.mend.leaks:
			if not l.low and not l.bag:
				return {"k": "board", "leak": l, "at": _foot(v, Repair._spot(v, l)), "local": true, "need": 4, "got": 0}
	var n := int(h.get("scrub", 0))
	if n < 3 and v._len > 8.0:
		return {"k": "scrub", "at": Mate.on_deck(v, Vector3([0.22, -0.22, 0.12][n] * v._wide, 0, [-0.12, 0.05, 0.22][n] * v._len)), "local": true, "need": 4, "got": 0}
	return {}


## Встать у борта изнутри, на настил под этим местом.
static func _foot(v: Vehicle, at: Vector3) -> Vector3:
	var x := at.x - signf(at.x) * 0.75
	return Vector3(x, Repair.ground(v, x, at.z, at.y + 1.0), at.z)


## Взмах сделан.
func _stroke() -> void:
	var s := c.squad() if duty.is_empty() else _aide
	if s == null or job.is_empty() or c.me.is_empty() and duty.is_empty():
		return
	var h: Dictionary = c.me.held if duty.is_empty() else duty
	var v := s.vessel
	_idle = 0.0
	_told = false
	job.got = int(job.got) + 1
	h.did = int(h.get("did", 0)) + 1
	var p := G.player.global_position
	match str(job.k):
		"pail":
			s.mend._scoop(v, Repair.PAIL)
			G.snd.any("splash", 3, p, -10.0)
			if v.water < Repair.DRY:
				job.got = job.need
		"scrub":
			G.snd.any("step_wood", 1, p, -10.0)
			Fx.burst(p + Basis(Vector3.UP, G.player.yaw) * Vector3(0, 0.05, -0.8), Color("cfe3ea"), 6, 0.8, 0.03)
		_:
			G.snd.any("nail" if job.k == "board" else "thud", 1, p, -6.0)
	if int(job.got) < int(job.need):
		return
	match str(job.k):
		"plug":
			s.mend._lay_bag(job.leak)
			G.say(Lang.t("Течь заткнута"), "ok")
		"board":
			var y := s.mend.yard()
			if y:
				Repair.patch(y, job.leak)
			G.say(Lang.t("Пробоина зашита"), "ok")
		"scrub":
			h.scrub = int(h.get("scrub", 0)) + 1
	job = _next(s, h)
	if job.is_empty():
		if duty.is_empty():
			_finish(s, h, true)
		else:
			_paid()
	G.player.acts.dirty = true


## Что из рюкзака идёт в счёт.
func _haul() -> Array:
	if job.is_empty() or job.has("local"):
		return []
	var worth: Dictionary = Gang.COUNTS[job.k]
	var left := float(job.need) - float(job.got)
	var out := []
	for id: String in worth:
		var n := mini(G.player.bag.count(id), ceili(left / float(worth[id]) - 0.001))
		if n > 0 and left > 0.01:
			out.append([id, n, n * float(worth[id])])
			left -= n * float(worth[id])
	return out


func _deliver() -> void:
	var s := c.squad()
	if s == null:
		return
	for e: Array in _haul():
		if G.player.bag.take(e[0], e[1]):
			job.got = float(job.got) + float(e[2])
			s.add(e[0], e[1])
	G.snd.at("place_wood", G.player.global_position, -4.0)
	_idle = 0.0
	_told = false
	c.me.held.did = roundi(float(job.got) / float(job.need) * QUOTA)
	if float(job.got) >= float(job.need) - 0.01:
		_finish(s, c.me.held, true)


## Работа кончена или стемнело: обратно под замок или к костру.
func _finish(s: Squad, h: Dictionary, whole: bool) -> void:
	h.toiled = G.sky.day()
	h.erase("scrub")
	h.half = not whole and int(h.get("did", 0)) < 8
	if h.get("axe", false):
		h.erase("axe")
		G.player.bag.take("axe_stone", 1)
	job = {}
	G.say((Lang.t("%s: на сегодня хватит. Обратно") if whole else Lang.t("%s: темнеет. Обратно, и ужин вполовину: работать надо было") if h.half else Lang.t("%s: темнеет. Обратно")) % _voice(), "ok" if whole else "")
	s.court.convoy._step(s.court.convoy.of(c.me), "lead")


## На работах: идёт ли время зря, не отошёл ли далеко.
func toil(s: Squad, h: Dictionary, dt: float) -> void:
	if job.is_empty():
		job = _next(s, h)
		if job.is_empty():
			_finish(s, h, true)
			return
	if not day():
		_finish(s, h, false)
		return
	var p := G.player
	if h.how == "rope":
		var d := G.flat(p.global_position - (job.at as Vector3)).length()
		if d > LEASH + 18.0:
			s.court.convoy.alarm(c.me)
			return
		if d > LEASH and not h.get("warned", false):
			h.warned = true
			G.say(Lang.t("%s: куда собрался? Ещё шаг, и это побег") % _voice(), "bad")
		elif d < LEASH - 8.0:
			h.erase("warned")
	var to := spot()
	var there := to != Vector3.INF and p.global_position.distance_to(to) < 2.2
	var busy: bool = p.hands.busy or h.how == "rope" and not _haul().is_empty() or to != Vector3.INF and not there and not s.court.convoy.balks(c.me, 0.6)
	_idle = 0.0 if busy else _idle + dt
	var pace: Array[float] = LAZY_LAND if h.how == "rope" else LAZY
	if _idle > pace[1]:
		_idle = pace[0] * 0.5
		_told = false
		c._strike(c._convoy_men(s))
	elif _idle > pace[0] and not _told:
		_told = true
		G.say(Lang.t("%s: чего встал? Работай!") % _voice(), "bad")


# --- работа по своей воле


## Попросил работу на судне: дают то же, что и всем. Сделал - доверие и доля.
func volunteer(k: Dictionary) -> void:
	if not k.has("trip") or not c.me.is_empty() or not duty.is_empty():
		return
	_aide = Squad.new()
	_aide.sea = true
	_aide.vessel = k.trip.ship
	duty = {"at": k.at, "how": "hold", "did": 0, "scrub": 0}
	job = _next(_aide, duty) if int(k.trip.get("toiled", -1)) != G.sky.day() else {}
	if job.is_empty():
		duty = {}
		G.say(Lang.t("%s: на сегодня всё сделано. Отдыхай") % c._boss(k), "ok")
		c.low.worked(k)
		return
	G.say(Lang.t("%s: есть. %s") % [c._boss(k), _word()], "ok")
	G.player.acts.dirty = true


## Ушёл с судна - уговор забыт.
func serve(k: Dictionary) -> void:
	if not duty.is_empty() and k.get("at", "") != duty.at:
		duty = {}
		job = {}


func chores(a: Acts) -> void:
	if duty.is_empty() or job.is_empty() or not is_instance_valid(_aide.vessel) or G.player.deck != _aide.vessel:
		return
	a.label = "%s, %d/%d" % [_word(), int(job.got), int(job.need)]
	_buttons(a)


func _paid() -> void:
	var k := c.crew()
	duty = {}
	job = {}
	if k.is_empty() or not k.has("trip"):
		return
	k.trip.toiled = G.sky.day()
	k.trip.share = int(k.trip.get("share", 0)) + 4
	Underdog.raise(k, 1.0)
	c.low.worked(k)
	G.say(Lang.t("%s: добро. Прибавлю к твоей доле") % c._boss(k), "ok")


# --- кнопки


## Действия сидельца: миска или работа. true - на работах руки свободны, остальное тоже можно.
func options(a: Acts) -> void:
	var h: Dictionary = c.me.held
	if h.has("bowl"):
		if not h.has("ate"):
			a.list.append(Acts.act(Lang.t("Есть кашу"), "stew", "", 0.0, eat))
		if not h.has("drank"):
			a.list.append(Acts.act(Lang.t("Пить воду"), "tea_cup", "", 0.0, drink))
		return
	if h.step != "toil" or job.is_empty():
		return
	a.label = "%s, %d/%d" % [_word(), int(job.got), int(job.need)]
	_buttons(a)


func _buttons(a: Acts) -> void:
	if job.has("local"):
		if G.player.global_position.distance_to(spot()) < 2.2:
			var name: String = {"pail": Lang.t("Черпать и выливать"), "plug": Lang.t("Затыкать течь"), "board": Lang.t("Прибивать доску"), "scrub": Lang.t("Драить палубу")}[job.k]
			a.list.append(Acts.act(name, {"pail": "bucket", "plug": "sandbag", "board": "hammer_stone", "scrub": "@hand"}[job.k], {"pail": "scoop", "plug": "put", "board": "strike", "scrub": "strike"}[job.k], 1.0, _stroke, true))
		return
	var have := _haul()
	if not have.is_empty() and G.flat(G.player.global_position - (job.at as Vector3)).length() < 4.0:
		a.list.append(Acts.act(Lang.t("Сдать: %s") % ", ".join(have.map(func(e: Array) -> String: return "%s %d" % [Lang.low(Items.title(e[0])), e[1]])), have[0][0], "put", 0.6, _deliver))
