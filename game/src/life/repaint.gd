class_name Repaint
extends RefCounted
## Перекрасить готовое судно руками отряда. Борт красят с качелей, что вешают через планширь, палубы, мачты и борт изнутри - стоя на
## настиле. Ниже воды кистью не достать: туда только на стапеле. Красят то, что велено, остальное не трогают. Мало краски - по приказу
## сходят на берег, соберут сырьё, сварят и вернутся.

const EACH := 0.8  # с на доску или часть
const SWINGS := 4  # столько качелей разом
const FRESH := 3.0  # с: перелепить судно после каждой доски было бы долго, цвет ложится порциями
const NIGHT := Vector2(5.4, 22.0)

var s: Squad
var on := false
var want: Dictionary = {}  # пояс из Draft.COATS -> цвет, "" - счистить до дерева. Только то, что меняют
var pot: Dictionary = {}  # разведённая краска: цвет -> на сколько частей
var gather := false  # отряд на берегу за краской
var pack: Dictionary = {}  # краску с берега несут на судно
var jobs: Array = []
var lots: Array = []  # [{key, out, i, side, at - в осях киля, items: [{p, at, tag, sub, c}]}]
var left := 0
var total := 0
var wet := 0  # частей под водой: их красят на стапеле
var _look := 0.0
var _new := false
var _fresh := 0.0
var _said: Dictionary = {}
var _wait := 0.0


func _init(of: Squad) -> void:
	s = of


# --- что какого цвета


## Все крашеные места судна: {p, at - в осях киля, tag - "paint", "lining" или "paints", sub - часть детали, key - пояс}.
static func spots(y: Yard.Ship) -> Array:
	var out := []
	if y == null or y.ribs.size() < 3 or not y.keel.data.has("w"):
		return out
	var o := Draft.like(y.len())
	Draft.fit(o, y)
	Draft.read(o, y)
	for k: String in Draft.COATS:
		o.paint[k] = k
	var d := Draft.new(y, o, [])
	var real: Array[Build.Piece] = []
	var copy: Array[Build.Piece] = []
	for q: Array in [[y.ribs, d.s.ribs], [y.skins, d.s.skins], [y.decks, d.s.decks], [y.inner, d.s.inner], [y.trims, d.s.trims], [y.bulks, d.s.bulks], [y.other, d.s.other], [y.masts, d.s.masts]]:
		real.append_array(q[0])
		copy.append_array(q[1])
	real.append(y.keel)
	copy.append(d.s.keel)
	for i in real.size():
		copy[i].xf = Turret._local(y, real[i])
	Yard._stations(d.s)
	var b := d.belts()
	for i in real.size():
		if copy[i].data.get("form", "") in ["rib", "inner"]:
			continue
		var got := d.coat(copy[i], b[0], b[1])
		for tag: String in got:
			if got[tag] is Dictionary:
				for sub: String in got[tag]:
					out.append({"p": real[i], "at": copy[i].xf.origin, "tag": tag, "sub": sub, "key": got[tag][sub]})
			else:
				out.append({"p": real[i], "at": copy[i].xf.origin, "tag": tag, "sub": "", "key": got[tag]})
	return out


static func tone(p: Build.Piece, tag: String, sub: String) -> String:
	return str((p.data.get(tag, {}) as Dictionary).get(sub, "")) if sub != "" else str(p.data.get(tag, ""))


## Нынешняя расцветка судна: у каждого пояса тот цвет, которого на нём больше.
static func now(y: Yard.Ship) -> Dictionary:
	var many := {}
	for q: Dictionary in spots(y):
		var c := tone(q.p, q.tag, q.sub)
		if not many.has(q.key):
			many[q.key] = {}
		many[q.key][c] = int(many[q.key].get(c, 0)) + 1
	var out := {}
	for k: String in Draft.COATS:
		var best := ""
		var n := 0
		for c: String in many.get(k, {}):
			if int(many[k][c]) > n:
				n = int(many[k][c])
				best = c
		out[k] = best
	for p in sails(y):
		out.sail = str(p.data.sail.get("c", ""))
		break
	return out


static func sails(y: Yard.Ship) -> Array:
	var r: Rig = y.host.rig if y and y.host else null
	return (r.spars + r.lines).filter(func(p: Build.Piece) -> bool: return p.data.has("sail")) if r else []


## Положить краску на место. "" - счистить до дерева.
static func lay(q: Dictionary, c: String) -> void:
	var p: Build.Piece = q.p
	if q.sub != "":
		var set_: Dictionary = (p.data.get(q.tag, {}) as Dictionary).duplicate()
		if c == "":
			set_.erase(q.sub)
		else:
			set_[q.sub] = c
		if set_.is_empty():
			p.data.erase(q.tag)
		else:
			p.data[q.tag] = set_
	elif c == "":
		p.data.erase(q.tag)
	else:
		p.data[q.tag] = c
	if Shaped.of(p.data):
		p.data.ver = int(p.data.get("ver", 0)) + 1
		p.view = null
		p.away = null


# --- сколько работы


func _under(v: Vehicle, k: Transform3D, at: Vector3) -> bool:
	var p := k * at
	var w := G.water.level(p)
	return w > -900.0 and p.y < w + 0.12


## Что ещё не того цвета, разложенное по местам, откуда это красят.
func survey(paint := want) -> void:
	lots = []
	left = 0
	wet = 0
	var v := s.vessel
	var y := s.mend.yard()
	if y == null or v == null:
		return
	var k := v.global_transform * v.bilge.keel_piece.xf
	var all := {}
	for q: Dictionary in spots(y):
		if not paint.has(q.key) or tone(q.p, q.tag, q.sub) == str(paint[q.key]):
			continue
		var at: Vector3 = q.at
		var form: String = q.p.data.get("form", "")
		if (q.tag != "lining" and form != "deck" and form != "") and _under(v, k, at) or form in ["keel", "rudder"]:
			wet += 1
			continue
		var out: bool = q.tag != "lining" and form in ["skin", "port", "balcony", "turret"]
		var side := 0 if form in ["skin", "port"] and int(q.p.data.get("side", 0)) == 0 or absf(at.z) < 0.3 and out else 1 if at.z >= 0.0 else -1
		var i := Yard._segment(y, at.x) if out and side != 0 or not out else -1
		var key := "%s/%d/%d/%d" % ["o" if out else "i", i, side, 0 if out else roundi(at.y / 1.2)]
		if not all.has(key):
			all[key] = {"key": key, "out": out, "i": i, "side": side, "at": Vector3.ZERO, "items": []}
		all[key].items.append({"p": q.p, "at": at, "tag": q.tag, "sub": q.sub, "c": str(paint[q.key])})
		left += 1
	for l: Dictionary in all.values():
		var c := Vector3.ZERO
		for e: Dictionary in l.items:
			c += (e.at as Vector3) / l.items.size()
		if l.out and int(l.i) >= 0:
			c.x = (float(y.stations[l.i].x) + float(y.stations[int(l.i) + 1].x)) * 0.5
		l.at = c
		(l.items as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.at as Vector3).y > (b.at as Vector3).y)
		lots.append(l)
	if paint.has("sail"):
		left += sails(y).filter(func(p: Build.Piece) -> bool: return str(p.data.sail.get("c", "")) != str(paint.sail)).size() * 4


## Какой краски сколько ещё надо, в мерах: {цвет: {need, have}}. Смета зовёт survey, поэтому list - уже посчитанное.
func bill(paint := want) -> Dictionary:
	survey(paint)
	var n := {}
	for l: Dictionary in lots:
		for e: Dictionary in l.items:
			if e.c != "":
				n[e.c] = int(n.get(e.c, 0)) + 1
	if str(paint.get("sail", "")) != "":
		for p in sails(s.mend.yard()):
			if str(p.data.sail.get("c", "")) != str(paint.sail):
				n[paint.sail] = int(n.get(paint.sail, 0)) + 4
	var out := {}
	for c: String in n:
		out[c] = {"need": ceili(maxi(0, int(n[c]) - int(pot.get(c, 0))) / float(Paint.DROP)), "have": s.mend.have("paint_" + c) + int(pack.get("paint_" + c, 0))}
	return out


## Чего не хватает: {цвет: мер}.
func short(paint := want) -> Dictionary:
	var out := {}
	var b := bill(paint)
	for c: String in b:
		if int(b[c].have) < int(b[c].need):
			out[c] = int(b[c].need) - int(b[c].have)
	return out


## Смета словами.
func brief(paint: Dictionary) -> String:
	var b := bill(paint)
	if left == 0 and wet == 0:
		return Lang.t("Судно уже такого цвета")
	var a := Lang.t("Красить частей: %d") % left
	for c: String in b:
		a += Lang.t(". %s: нужно %d, есть %d") % [Lang.up(Paint.name_of(Color(c))), int(b[c].need), int(b[c].have)]
	if wet > 0:
		a += Lang.t(". Ниже воды частей %d: их красят только на стапеле") % wet
	return a


func note() -> String:
	if gather:
		return Lang.t("ходят за краской")
	return Lang.t("покрашено %d из %d") % [clampi(total - left, 0, total), total]


# --- приказ


## Перекрасить: paint - только те пояса, что меняют. fetch - сперва набрать, чего не хватает.
func order(paint: Dictionary, fetch: bool) -> String:
	if s.vessel == null or s.mend.yard() == null:
		return Lang.t("Судна рядом нет")
	if s.mates.is_empty():
		return Lang.t("Приказывать некому: набери команду в деревнях")
	var lack := short(paint)
	if left == 0:
		return Lang.t("Ниже воды красят только на стапеле") if wet > 0 else Lang.t("Судно уже такого цвета")
	want = paint.duplicate()
	total = left
	on = true
	_said.clear()
	for j: Dictionary in jobs.duplicate():
		drop(j)
	if not lack.is_empty():
		if fetch:
			return _go_fetch(lack)
		if lack.size() == bill().size() and not want.values().has(""):
			on = false
			return Lang.t("Краски нет: %s. Прикажи набрать") % _names(lack)
	if s.ashore:
		return s._go_aboard(true) + Lang.t(". Потом красим")
	var a := Lang.t("Красим судно: частей %d") % left
	if not still():
		a += Lang.t(". Борт снаружи - когда встанем")
	if not lack.is_empty():
		a += Lang.t(". Не хватит краски: %s") % _names(lack)
	return a


func stop() -> String:
	on = false
	gather = false
	for j: Dictionary in jobs.duplicate():
		drop(j)
	return Lang.t("Отставить покраску. Что покрашено, то покрашено")


func _names(lack: Dictionary) -> String:
	return ", ".join(lack.keys().map(func(c: String) -> String: return "%s %d" % [Paint.name_of(Color(c)), int(lack[c])]))


func _go_fetch(lack: Dictionary) -> String:
	if not s.ashore:
		var said := s._go_ashore()
		if not s.ashore:
			return said + Lang.t(". За краской нужно на берег")
	gather = true
	_enough = false
	_aim = ""
	_wait = 4.0
	return Lang.t("Сходим на берег за краской: %s. Наберём, сварим и вернёмся красить") % _names(lack)


## Судно стоит: можно за борт.
func still() -> bool:
	var v := s.vessel
	return v != null and not s.go and not v.driven and v.linear_velocity.length() < 0.9


# --- раз в кадр и раз в секунду


func tick(dt: float) -> void:
	var v := s.vessel
	if not is_instance_valid(v):
		return
	if _new:
		_fresh -= dt
		if _fresh <= 0.0:
			_show()
	if not on:
		return
	_look -= dt
	if _look > 0.0:
		return
	_look = 1.0
	if v.sunk or v.lost or s.breaker.on() or s.strip.on():
		on = false
		return
	for j: Dictionary in jobs.duplicate():
		var q := s.person(j.m)
		if q == null or not q.brain is Mate or not is_same((q.brain as Mate).chore, j) or Time.get_ticks_msec() - int(j.seen) > 6000:
			drop(j)
	if gather:
		_fetching()
		return
	if s.ashore:
		return
	if not pack.is_empty() and s.mates.any(func(m: Dictionary) -> bool: return s.person(m) == null or s._aboard(s.person(m))):
		for id: String in pack:
			s.mend.give(id, int(pack[id]))
		pack = {}
	if jobs.is_empty():
		survey()
		_canvas()
		if left == 0:
			on = false
			_show()
			G.say(Lang.t("%s: судно перекрашено") % s.word() + (Lang.t(". Ниже воды докрасим на стапеле") if wet > 0 else ""), "ok")
			return
		if pack.is_empty() and not _can():
			# Красить нечем: не ждут молча с кистью в руках, а говорят, чего не хватило.
			on = false
			_show()
			G.say(Lang.t("%s: краски не хватило: %s. Покрашено %d из %d") % [s.word(), _names(short()), clampi(total - left, 0, total), total], "bad")
			return
		if s.mates.all(func(m: Dictionary) -> bool: return s.person(m) == null):
			_unseen()


## На берегу: одна краска за другой, потом всё на борт.
func _fetching() -> void:
	if not s.ashore:
		gather = false  # игрок велел иначе
		return
	_wait -= 1.0
	if _wait > 0.0 or s.mates.any(func(m: Dictionary) -> bool: return not m.get("watch", false) and s.boats.any(func(l: Lighter) -> bool: return not l.seat(m).is_empty())):
		return
	if not s.goal.is_empty():
		if not str(s.goal.id).begins_with("paint_"):
			gather = false
			return
		if _aim == str(s.goal.id):
			if not _stuck():
				return
			G.say(Lang.t("%s: больше краски не сварить, рядом не из чего. Красим тем, что есть") % s.word(), "bad")
			_enough = true
		# Наварили, сколько вышло, или запись открыли посреди варки: считают заново.
		s.goal = {}
		s._advance("make", s._after())
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and not s._aboard(q):
				s._free(q)
	_aim = ""
	var lack := {} if _enough else _lack_here()
	if not lack.is_empty():
		var c: String = lack.keys()[0]
		var id := "paint_" + c
		_aim = id
		_best = -1
		s.prepare({"id": id, "n": s.count(id) + int(lack[c])}, s.depot)
		return
	for c: String in bill():
		var id := "paint_" + c
		if s.count(id) > 0:
			pack[id] = int(pack.get(id, 0)) + s.count(id)
			s.store.erase(id)
	var no := s._go_aboard(true)
	gather = s.ashore
	if gather:
		# Шторм или шлюпок не хватает: пробуют снова, а игрок знает, чего ждут.
		_wait = 10.0
		if Time.get_ticks_msec() > int(_said.get("back", 0)):
			_said.back = Time.get_ticks_msec() + 60000
			G.say("%s: %s" % [s.word(), no], "bad")
	elif not _enough:
		G.say(Lang.t("%s: краска готова, возвращаемся красить") % s.word(), "ok")


var _aim := ""  # что варят по этому приказу
var _enough := false  # больше взять негде: возвращаются с тем, что есть
var _best := -1  # сколько краски и сырья на неё уже набиралось
var _still := 0.0  # сколько секунд все стоят без дела
var _vain := 0.0  # сколько запас не растёт
const PATIENCE := 90.0
const HOPE := 600.0


## Чего не хватает, если счесть и сваренное: судно могло отойти от склада, и трюмный счёт берега не видит.
func _lack_here() -> Dictionary:
	var out := short()
	if s.mend._camp():
		return out
	for c: String in out.keys():
		out[c] = int(out[c]) - s.count("paint_" + c)
		if int(out[c]) <= 0:
			out.erase(c)
	return out


## Сырьё кончилось: запас не растёт, а люди стоят или ходят впустую. Ночь, гроза и отдых не в счёт.
func _stuck() -> bool:
	var h := G.sky.hour()
	if h < 6.0 or h > 20.0 or Folk.storm():
		return false
	var n := s.count(_aim) * 100
	for d: Dictionary in s.recipe(_aim).slice(0, 1):
		for id: String in d:
			n += s.count(id)
	var men := s.mates.filter(func(m: Dictionary) -> bool: return m.job == "make" and s.person(m) != null and not s._aboard(s.person(m))).map(func(m: Dictionary) -> Person: return s.person(m))
	if n > _best:
		_best = n
		_still = 0.0
		_vain = 0.0
	if men.is_empty():
		return false  # их не видно: ждут на берегу, пока игрок рядом не окажется
	_vain += 1.0
	if men.all(func(q: Person) -> bool: return q._steps.is_empty() and not q.state in ["sit", "sleep"]):
		_still += 1.0
	return _still > PATIENCE or _vain > HOPE


## Осталось ли что красить тем, что есть.
func _can() -> bool:
	return want.has("sail") and _has(str(want.sail)) and sails(s.mend.yard()).any(func(p: Build.Piece) -> bool: return str(p.data.sail.get("c", "")) != str(want.sail)) or lots.any(func(l: Dictionary) -> bool: return (l.items as Array).any(func(e: Dictionary) -> bool: return _has(e.c)))


## Игрок далеко, людей не видно: то же по часам.
func _unseen() -> void:
	var n := mini(s.mates.size(), 6)
	for l: Dictionary in lots:
		for e: Dictionary in l.items:
			if n <= 0:
				return
			if (not l.out or still()) and _dip(e.c):
				_put(e)
				n -= 1


## Паруса красят разом: полотно снимать не нужно.
func _canvas() -> void:
	if not want.has("sail"):
		return
	for p: Build.Piece in sails(s.mend.yard()):
		var c := str(want.sail)
		if str(p.data.sail.get("c", "")) == c:
			continue
		var ok := true
		for i in 4 if c != "" else 0:
			ok = ok and _dip(c)
		if not ok:
			return
		if c == "":
			p.data.sail.erase("c")
		else:
			p.data.sail.c = c
		var r := s.vessel.rig
		for m: Node in r._views.get(p, []):
			m.queue_free()
		r._views.erase(p)
		r.dirty = true
		left = maxi(0, left - 4)


## Обмакнуть кисть: мера краски кончилась - открывают следующую.
func _dip(c: String) -> bool:
	if c == "":
		return true
	if int(pot.get(c, 0)) <= 0:
		if not s.mend._spend({"paint_" + c: 1}):
			if Time.get_ticks_msec() > int(_said.get(c, 0)):
				_said[c] = Time.get_ticks_msec() + 90000
				G.say(Lang.t("%s: кончилась краска, %s. Прикажи набрать ещё") % [s.word(), Paint.name_of(Color(c))], "bad")
			return false
		pot[c] = int(pot.get(c, 0)) + Paint.DROP
	pot[c] = int(pot[c]) - 1
	return true


func _put(e: Dictionary) -> void:
	lay(e, e.c)
	left = maxi(0, left - 1)
	if not _new:
		_new = true
		_fresh = FRESH


func _show() -> void:
	_new = false
	if is_instance_valid(s.vessel):
		s.vessel._dirty = true


# --- люди


## Зовёт Mate, когда человек на борту. true - красит, прочее подождёт.
func hand(mind: Mate, q: Person, dt: float) -> bool:
	if mind.chore.is_empty():
		if not on or gather or lots.is_empty():
			return false
		mind.ask -= dt
		if mind.ask > 0.0:
			return false
		mind.ask = 0.8
		mind.chore = _assign(mind, q)
		if mind.chore.is_empty():
			return false
		mind.chore.m = mind.m
		jobs.append(mind.chore)
	if mind.chore.get("k", "") != "coat":
		return false
	var j := mind.chore
	j.seen = Time.get_ticks_msec()
	mind.stride = 0.0
	mind.task = ""
	mind.tool = ""
	q.state = "idle"
	if j.lot.out:
		_out(mind, q, j, dt)
	else:
		_in(mind, q, j, dt)
	if j.get("done", false):
		drop(j)
		mind.chore = {}
		mind.ask = 0.1
		mind._goal = {}
		mind._path = []
		q.tip = 0.0
	return true


func drop(j: Dictionary) -> void:
	jobs.erase(j)
	(s.mend._stairs["in"] as Array).erase(j)
	if j.has("swing") and is_instance_valid(j.swing):
		(j.swing as Node).queue_free()
	j.erase("swing")
	if j.has("m") and s.person(j.m) and s.person(j.m).brain is Mate and is_same((s.person(j.m).brain as Mate).chore, j):
		(s.person(j.m).brain as Mate).chore = {}


func _off() -> bool:
	var h := fposmod(G.sky.time, 1.0) * 24.0
	return not on or gather or s.mend.battle() or Battery.rough() or h < NIGHT.x or h > NIGHT.y


func _assign(mind: Mate, q: Person) -> Dictionary:
	var m := mind.m
	if mind.ship != s.vessel or _off() or m.get("out", false) or m.has("held") or m.get("watch", false) or m.role == "helm" and not mind.ship.moored or q.state == "sleep":
		return {}
	if s.go and m.role == "sail" and jobs.size() > s.mates.size() / 3:
		return {}  # на ходу у парусов руки нужнее
	var calm := still()
	var out := jobs.filter(func(j: Dictionary) -> bool: return j.lot.out)
	var k := mind.ship.bilge.keel_piece.xf
	var best := {}
	var bd := 1e9
	for l: Dictionary in lots:
		if (l.items as Array).is_empty() or jobs.any(func(j: Dictionary) -> bool: return j.lot.key == l.key):
			continue
		if not (l.items as Array).any(func(e: Dictionary) -> bool: return _has(e.c)):
			continue
		if l.out and (not calm or out.size() >= SWINGS or out.any(func(j: Dictionary) -> bool: return int(j.lot.side) == int(l.side) and absf((j.lot.at as Vector3).x - (l.at as Vector3).x) < 2.4)):
			continue
		var d := (k * (l.at as Vector3)).distance_to(mind.post.at) + (0.0 if l.out else 4.0)
		if d < bd:
			bd = d
			best = l
	return {"k": "coat", "lot": best, "p": "go", "t": 0.0, "held": {}} if not best.is_empty() else {}


func _has(c: String) -> bool:
	return c == "" or int(pot.get(c, 0)) > 0 or s.mend.have("paint_" + c) > 0


## Мазок. true - на этом месте красить больше нечего.
func _brush(mind: Mate, q: Person, j: Dictionary, dt: float) -> bool:
	var items: Array = j.lot.items
	if items.is_empty() or _off():
		return true
	q.state = "work"
	mind.task = "paint"
	mind.tool = "brush"
	j.t = float(j.t) + dt * clampf(s.pace(mind.ship), 0.6, 1.3)
	if float(j.t) < EACH:
		return false
	j.t = 0.0
	var e: Dictionary = items.pop_front()
	if not _dip(e.c):
		return items.all(func(o: Dictionary) -> bool: return not _has(o.c))
	_put(e)
	var at := mind.ship.global_transform * mind.ship.bilge.keel_piece.xf * (e.at as Vector3)
	Fx.burst(at, Color(e.c) if e.c != "" else Color("e3b878"), 3, 0.7, 0.03)
	G.snd.at("pour1", at, -16.0)
	return items.is_empty()


## С палубы или из трюма.
func _in(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	if not j.has("stand"):
		var o := v.bilge.keel_piece.xf * (j.lot.at as Vector3)
		var floor_ := s.mend.ground(v, o.x * 0.5, o.z, o.y + 0.2)
		var w: Array = Berth.level_at(v, floor_).get("wide", {}).get(floori(o.z / 0.25), [-0.5, 0.5])
		var x := clampf(o.x, float(w[0]) + 0.5, maxf(float(w[0]) + 0.5, float(w[1]) - 0.5))
		if absf(o.x) < 0.45:
			x = 0.55
		j.stand = Vector3(x, floor_, o.z)
		j.face = Repair._face(Vector3(o.x - x, 0, 0.01))
	if s.mend._go(mind, q, j, dt, j.stand, j.face, 1.8):
		j.done = _brush(mind, q, j, dt)


## С качелей за бортом: сверху вниз.
func _out(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var l: Dictionary = j.lot
	var stop := _off() or not still()
	if not j.has("g"):
		var low := l.duplicate()
		low.at = Vector3((l.at as Vector3).x, float(((l.items as Array)[-1].at as Vector3).y), (l.at as Vector3).z)
		j.g = s.mend._rigging(v, low)
	if (j.g as Dictionary).is_empty():
		l.items = []
		j.done = true
		return
	var g: Dictionary = j.g
	var home: Vector3 = g.rail
	var lip: Vector3 = g.lip
	var face := Repair._face(-(g.out as Vector3))
	match str(j.p):
		"go":
			if stop:
				j.done = true
			elif s.mend._go(mind, q, j, dt, home, Repair._face(g.out), 1.8) and s.mend._work(mind, q, j, dt, "haul", 1.4):
				var w := Repair.Swing.new()
				v.add_child(w)
				w.transform = g.xf
				w.top = Vector3(0, g.top, g.back)
				w.setup(true)
				w.put(float(g.top) - 0.32)
				j.swing = w
				G.snd.any("creak", 3, w.global_position, -8.0)
				j.free = true
				j.path = [Vector3(home.x, lip.y, home.z).lerp(lip, 0.55), lip, Repair._sat(g, w.at)]
				j.p = "over"
		"over":
			if s.mend._along(mind, q, j, dt, face, 0.9):
				j.p = "hang"
				j.t = 0.0
		"hang":
			var w: Repair.Swing = j.swing
			var up: bool = stop or (l.items as Array).is_empty() or j.get("dry", false)
			# Сиденье чуть ниже доски, которую красят, но не в воде.
			var to := float(g.top) - 0.32
			if not up:
				to = clampf(((l.items as Array)[0].at as Vector3).y - 0.52, float(g.seat), to)
			w.put(move_toward(w.at, to, dt * (1.0 if up else 0.6)))
			mind.post.at = Repair._sat(g, w.at)
			mind.post.yaw = face
			q.state = "sit"
			if up and absf(w.at - to) < 0.01:
				j.path = [lip, Vector3(home.x, lip.y, home.z).lerp(lip, 0.55), home]
				j.p = "back"
			elif not up and absf(w.at - to) < 0.35:
				j.dry = _brush(mind, q, j, dt)
				q.state = "sit"
		"back":
			if s.mend._along(mind, q, j, dt, face, 0.9):
				j.erase("free")
				j.done = true


# --- запись


func save() -> Dictionary:
	if not on and pot.is_empty() and pack.is_empty():
		return {}
	return {"on": on, "want": want, "pot": pot, "gather": gather, "pack": pack, "total": total}


func restore(d: Dictionary) -> void:
	on = d.get("on", false)
	want = d.get("want", {})
	pot = d.get("pot", {})
	gather = d.get("gather", false)
	pack = d.get("pack", {})
	total = int(d.get("total", 0))
	lots = []
	jobs = []
