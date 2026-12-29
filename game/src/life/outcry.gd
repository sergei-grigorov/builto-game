class_name Outcry
extends RefCounted
## Одно место, куда попадает любой поступок игрока с чужим: рубит, расшатывает, жжёт, роет, берёт, лезет в дом, бежит из-под стражи.
## Отсюда люди вокруг узнают о нём глазами или на слух и решают по одному правилу: первый раз окликают, второй раз идут отнимать
## инструмент, и соседи сбегаются помогать. На воле дальше ведёт суд (Gossip, Trial), узника берёт стража (Jail). Здесь же помнят, что
## выломано: это чинят сами жители из своего материала, а за своё же добро деревня не благодарит.

const SIGHT := 45.0
## С какого расстояния слышно: топор далеко, руки и копку - только вплотную.
const LOUD: Dictionary = {"hew": 38.0, "crash": 16.0, "fire": 14.0, "hearth": 9.0, "loosen": 3.6, "dig": 3.6, "steal": 0.0, "enter": 0.0, "flee": 0.0}
const CALM := 45.0  # секунд помнят первый окрик
const AFTER := 0.5  # столько даётся, чтобы опустить руки
const ROUSE := 0.7  # доля слышного, что будит спящего
const TOOLS: Array[String] = ["axe", "saw", "pick", "hammer", "shovel", "hoe", "sledge"]
const HANDS := 2  # столько жителей чинят разом

var case := {}  # {v, k, n, t, stage}: из-за чего сейчас шум
var log: Array = []  # последние поступки: {k, whose, v, at, t, by, lent, saw, n, answer}
var help: Array = []  # соседи, что прибежали помочь
var _t := 0.0
var _slow := 0.0
var _marks := {}  # где ломал: что там стояло
var _word := -99999
var _room := 0.0
var _fires := {}


# --- поступок


## k - что делает: hew, loosen, crash, fire, hearth, dig, steal, enter, flee. q - по чему бьёт. Звать до того, как детали не стало.
func deed(k: String, at: Vector3, q: Build.Piece = null, info := {}, of := {}) -> Dictionary:
	if q != null and (q.v != null or q.folk <= 0 or q.data.has("trek")):
		return {}
	var v := of if not of.is_empty() else G.folk.at(at, 90.0)
	if v.is_empty() or v.has("empty") or not G.folk._live.has(v.id) or G.player.dead:
		return {}
	var whose := _whose(v, at)
	if q != null:
		_keep(v, q, whose, k == "loosen")
	var men := witnesses(v, at, k)
	var hand := G.player.bag.hand()
	var r := {"k": k, "whose": whose, "v": v.id, "at": at, "t": G.sky.time, "ms": Time.get_ticks_msec(), "by": hand.get("id", ""), "lent": hand.get("lent", "") == v.id, "saw": men[0].index if not men.is_empty() else -1, "n": men.size(), "answer": ""}
	r.merge(info)
	log.append(r)
	if log.size() > 40:
		log.pop_front()
	if not men.is_empty():
		_rule(v, r, men)
	return r


## Чьё это: острог, жилой дом или общее.
func _whose(v: Dictionary, at: Vector3) -> String:
	if v.has("prison") and Jail.by(v, at, 1.6):
		return "jail"
	var i := Trial._plot(v, at)
	return "house" if i >= 0 and Folk.UNITS.has(v.done[i]) else "common"


## Кто это видит или слышит: стража первой, потом ближние. Громкое будит.
func witnesses(v: Dictionary, at: Vector3, k: String) -> Array[Person]:
	var out: Array[Person] = []
	var loud := float(LOUD.get(k, 0.0))
	var dark := G.sky.is_night() and G.fires.near_lit(at, 6.0) == null
	var see := SIGHT * (0.35 if dark else 1.0) * (0.6 if G.player.want_crouch else 1.0)
	if k in ["loosen", "dig"] and not G.folk.jail.on.is_empty() and G.folk.jail.inside(G.player.global_position):
		see = 0.0  # из-за стены не видно, а слышно только вплотную
	var rays := 0
	for q in G.folk.people:
		if not is_instance_valid(q) or q.dead or q.kid or not is_same(q.village, v) or q.tied or q.brain is Mate or q.brain is Jail.Inmate or q.brain is Jail.Convict or not q.is_inside_tree():
			continue
		var d := q.global_position.distance_to(at)
		if q.state == "sleep":
			if d < loud * ROUSE and loud > 10.0:
				_rouse(q)
				out.append(q)
			continue
		if d < loud:
			out.append(q)
			continue
		if d > see or rays > 10:
			continue
		var f := at - q.global_position
		if d > 6.0 and Vector3(-sin(q._yaw), 0, -cos(q._yaw)).dot((f * Vector3(1, 0, 1)).normalized()) < 0.0:
			continue
		rays += 1
		if G.ray(q.global_position + Vector3(0, 1.5, 0), G.player.eye(), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty():
			out.append(q)
	out.sort_custom(func(a: Person, b: Person) -> bool: return _rank(a, at) < _rank(b, at))
	return out


static func _rank(q: Person, at: Vector3) -> float:
	return q.global_position.distance_to(at) - (60.0 if guard(q) else 0.0)


static func guard(q: Person) -> bool:
	return q.brain is Jail.Watch or q.brain is Jail.Keeper or q.brain is Trial.Bailiff


static func _rouse(q: Person) -> void:
	q._get_up()
	q.state = "idle"
	q._t = 25.0  # уже не заснёт, пока шумят


# --- правило


## Окрик, потом люди. Одно на всех: кто бы ни увидел и чьё бы ни было.
func _rule(v: Dictionary, r: Dictionary, men: Array[Person]) -> void:
	var held: bool = not G.folk.jail.on.is_empty() and G.folk.jail.on.v == v.id
	if case.is_empty() or case.v != v.id:
		case = {"v": v.id, "k": r.k, "n": 0, "t": 0.0, "stage": "", "ms": 0}
	case.t = 0.0
	case.k = r.k
	if case.stage == "come":
		r.answer = "come"
		return
	if held and r.k in ["loosen", "dig"] and G.folk.jail.inside(G.player.global_position):
		# За стеной не видно, чем он занят, слышен только шорох: стражник пойдёт посмотреть.
		r.answer = "check"
		G.folk.jail.alert()
		return
	if case.n > 0 and Time.get_ticks_msec() - int(case.ms) < int(AFTER * 1000.0):
		return
	case.n = int(case.n) + 1
	case.ms = Time.get_ticks_msec()
	if int(case.n) == 1 and not r.k in ["fire", "steal", "flee"]:
		r.answer = "hail"
		_hail(v, r, men[0], held)
		if held and G.folk.jail.inside(G.player.global_position):
			G.folk.jail.alert()
		return
	if held:
		r.answer = "come"
		case.stage = "come"
		_charge(v, r, men[0])
		G.folk.jail.nab(r.k if r.k != "hew" or r.whose != "jail" else "breakout")
		call_help(v, men)
		return
	if r.k in ["steal", "fire"]:
		r.answer = "told"  # за это спрос уже идёт своим чередом: см. Gossip
		if not G.folk.trial.now.is_empty() or v.has("wanted"):
			case.stage = "come"
			call_help(v, men)
		return
	if Trial.heads(v) or G.folk.trial.off or not G.folk.war.raid.is_empty():
		r.answer = "hail"
		return
	r.answer = "come"
	case.stage = "come"
	if G.folk.trial.now.is_empty():
		_charge(v, r, men[0])
	call_help(v, men)


func _charge(v: Dictionary, r: Dictionary, q: Person) -> void:
	var what: String = {"fire": "fire", "steal": "steal", "flee": "fled", "enter": "break"}.get(r.k, "breakout" if r.whose == "jail" else "break")
	if r.k in ["fire", "steal"]:
		return  # записано там, где взял или поджёг
	if r.k in ["flee", "enter"]:
		return
	G.folk.gossip._calm.erase(str(v.id) + what)
	G.folk.gossip.bad(v, what, 12 if what == "breakout" else 5, false, {"hard": true, "saw": q.index, "proof": 0.95, "at": r.at, "parts": 1, "cost": 4.0})


func _hail(v: Dictionary, r: Dictionary, q: Person, held: bool) -> void:
	var d := G.player.global_position - q.global_position
	if q.brain == null:
		q._yaw = atan2(-d.x, -d.z)
	q.wave()
	G.snd.say(q, "no", 3.0)
	var who := Lang.t("Стражник") if guard(q) else q.pname
	var text := ""
	match str(r.k):
		"hew", "loosen", "crash":
			text = Lang.t("%s: топор тебе на дрова дали, а не стены рубить! Брось!") if r.lent else Lang.t("%s: эй! Это не твоё, не ломай!") if r.whose != "jail" else Lang.t("%s: отойди от острога!")
		"hearth":
			text = Lang.t("%s: туши огонь, стены спалишь!")
		"dig":
			text = Lang.t("%s: чего роешь? А ну брось!")
		"enter":
			text = Lang.t("%s: куда полез? Выходи из дома!")
		_:
			text = Lang.t("%s: эй, а ну стой!")
	G.say(text % who, "bad")
	if held and is_instance_valid(G.folk.jail.guard):
		G.folk.jail.guard._yaw = atan2(G.folk.jail.guard.global_position.x - G.player.global_position.x, G.folk.jail.guard.global_position.z - G.player.global_position.z)


## Соседи, что сбежались на крик: взрослые мужчины поближе, двое, а в городе трое.
func call_help(v: Dictionary, men: Array[Person]) -> void:
	help = help.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Hand)
	var most := 3 if v.get("town", false) or v.get("city", false) else 2
	var at := G.player.global_position
	var some: Array = men.duplicate()
	for q in G.folk.people:
		if is_instance_valid(q) and is_same(q.village, v) and not q in some and q.state != "sleep" and q.global_position.distance_to(at) < 32.0:
			some.append(q)
	some = some.filter(func(q: Person) -> bool: return not q.kid and not q.woman and not q.guest and not q.dead and q.brain == null and q.index != Elder.chief(v) and q != G.folk.trial.warden)
	some.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_to(at) < b.global_position.distance_to(at))
	for q: Person in some:
		if help.size() >= most:
			return
		q._drop_steps()
		q._get_up()
		q._angry = 0.0
		var b := Hand.new()
		b.i = help.size()
		q.brain = b
		help.append(q)


## Идёт ли ещё из-за него погоня или ведут.
func busy() -> bool:
	return G.folk.jail.on.has("nab") or str(G.folk.jail.on.get("go", "")) == "in" and G.folk.jail.on.get("tied", false) or str(G.folk.trial.now.get("stage", "")) in ["fetch", "lead"] or is_instance_valid(G.folk.jail._seek) and G.folk.jail._seek.brain is Jail.Taker


## Инструмент отнимают: всё, чем ломают и жгут. Возвращает отнятое.
static func disarm() -> Array:
	var out := []
	var bag := G.player.bag
	for i in Bag.SIZE:
		if not bag.slots[i].is_empty() and _tool(bag.slots[i]):
			out.append(bag.slots[i])
			bag.slots[i] = {}
	if not bag.left.is_empty() and _tool(bag.left):
		out.append(bag.left)
		bag.left = {}
	bag.touch()
	return out


static func _tool(st: Dictionary) -> bool:
	return str((Items.get_def(st.id).get("tool", {}) as Dictionary).get("kind", "")) in TOOLS or st.id in ["torch", "brand", "gunpowder"]


# --- время


func tick(dt: float) -> void:
	_t += dt
	if _t < 0.25:
		return
	dt = _t
	_t = 0.0
	Chase.tread()
	if not case.is_empty():
		case.t = float(case.t) + dt
		if float(case.t) > CALM and not busy() or case.stage == "come" and float(case.t) > 4.0 and not busy():
			case = {}
	_slow -= dt
	if _slow > 0.0:
		return
	_slow = 1.0
	_settle()
	_step_in()
	_hearths()


## Забрался в чужой дом тот, кому там быть нельзя: узник с работ или изгнанный.
func _step_in() -> void:
	_room -= 1.0
	var jail := G.folk.jail
	var out: bool = jail.on.get("day", false)
	var v: Dictionary = G.folk.villages.get(jail.on.get("v", ""), {}) if out else G.folk.at(G.player.global_position, 60.0)
	if v.is_empty() or _room > 0.0 or not out and (not v.has("banned") or G.sky.time < float(v.get("pass", 0.0)) or not jail.on.is_empty()):
		return
	if G.folk.trespass.where(G.player.global_position).is_empty():
		return
	_room = 5.0
	if not deed("enter", G.player.global_position).is_empty() and not out:
		jail._catch = 0.0  # выгонять идут сразу


## Огонь, разведённый у чужих стен.
func _hearths() -> void:
	for f: Fire in G.fires.list:
		if not f.has_meta("hand") or not f.lit or f.global_position.distance_to(G.player.global_position) > 30.0:
			continue
		var id := f.get_instance_id()
		if Time.get_ticks_msec() < int(_fires.get(id, 0)):
			continue
		_fires[id] = Time.get_ticks_msec() + 9000
		if _fires.size() > 20:
			_fires.clear()
		for i in G.build.structure.near(f.global_position + Vector3(0, 0.6, 0), 1.5):
			var q: Build.Piece = G.build.parts.get(i)
			if q and q.folk > 0 and q.v == null and q.stuff in ["wood", "thatch", "cloth"] and q.fix == "":
				deed("hearth", f.global_position)
				break


# --- что выломано


## Запомнить, что стояло вокруг, пока не сломано: по этому и чинят.
func _keep(v: Dictionary, q: Build.Piece, whose: String, soft := false) -> void:
	var o := q.xf.origin
	var key := "%s %d %d" % [v.id, roundi(o.x / 5.0), roundi(o.z / 5.0)]
	var m: Dictionary = _marks.get_or_add(key, {"v": v.id, "all": {}, "t": 0.0, "jail": whose == "jail"})
	m.t = 0.0
	m.soft = soft  # руками вынимают без грохота
	var all: Dictionary = m.all
	for id in G.build.structure.near(o, 3.4):
		if all.has(id):
			continue
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.folk <= 0 or p.v != null or p.data.has("trek") or p.data.has("gate") or p.item in ["bedroll"] or p.data.has("fire"):
			continue
		if all.values().any(func(e: Array) -> bool: return e[0] == p.item and _within(e, p.xf.origin)):
			continue  # это уже обрубок того, что записано
		var d: Dictionary = p.data.duplicate(true)
		for k: String in ["shake", "hack", "smash", "items", "jail"]:
			d.erase(k)
		all[id] = [p.item, p.xf, p.size, d]


static func _within(e: Array, p: Vector3) -> bool:
	var o := (e[1] as Transform3D).affine_inverse() * p
	var s: Vector3 = e[2]
	return absf(o.x) < s.x * 0.5 + 0.02 and absf(o.y) < s.y * 0.5 + 0.02 and absf(o.z) < s.z * 0.5 + 0.02


## Чего не стало с прошлого раза.
func _settle() -> void:
	for key: String in _marks.keys():
		var m: Dictionary = _marks[key]
		var v: Dictionary = G.folk.villages.get(m.v, {})
		m.t = float(m.t) + 1.0
		if v.is_empty() or not G.folk._live.has(m.v) or float(m.t) > 240.0:
			_marks.erase(key)
			continue
		var all: Dictionary = m.all
		var gone := Vector3.INF
		for id: int in all.keys():
			if G.build.parts.has(id):
				continue
			var e: Array = all[id]
			all.erase(id)
			if _split(e, all):
				continue  # от удара настил только разошёлся на доски: ничего не пропало
			gone = (e[1] as Transform3D).origin
			lose(v, e, m.jail)
		if gone != Vector3.INF:
			deed("loosen" if m.get("soft", false) else "crash", gone)


## Стоит ли на этом месте то же самое, но другими кусками. Их и запомнить вместо прежней детали.
static func _split(e: Array, all: Dictionary) -> bool:
	var s: Vector3 = e[2]
	var here := {}
	var sum := 0.0
	for id in G.build.structure.near((e[1] as Transform3D).origin, s.length() * 0.5 + 0.1):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and p.v == null and p.item == e[0] and _within(e, p.xf.origin):
			if p.size.z > s.z * 0.9:
				return false  # той же ширины, только короче: перерубили поперёк, это уже поломка
			sum += p.size.x * p.size.y * p.size.z
			here[id] = p
	if sum < s.x * s.y * s.z * 0.8:
		return false
	for id: int in here:
		var p: Build.Piece = here[id]
		if not all.has(id):
			all[id] = [p.item, p.xf, p.size, p.data.duplicate(true)]
	return true


## Записать дыру: [вещь, место, размер, данные]. Из этого же следует, что бревно деревенское, где бы оно потом ни лежало.
static func lose(v: Dictionary, e: Array, jail: bool, his := true) -> void:
	var list: Array = v.get_or_add("holes", [])
	var o: Vector3 = (e[1] as Transform3D).origin
	if list.any(func(h: Dictionary) -> bool: return h.i == e[0] and G.arr_xf(h.x).origin.distance_squared_to(o) < 0.0025):
		return
	list.append({"i": e[0], "x": G.xf_arr(e[1]), "s": G.arr(e[2]), "d": e[3], "j": jail})
	if his:
		rob(v, e[0], Crew.cost([e[0], e[1], e[2]]) / Gifts.unit(e[0]))


## Дыры, которые чинят: где дом сносят или ставят заново, там своя работа.
static func holes(v: Dictionary, jail := false) -> Array:
	var list: Array = v.get("holes", [])
	if list.is_empty():
		return list
	var lost: Dictionary = v.get("lost", {})
	for h: Dictionary in list.duplicate():
		var i := Trial._plot(v, G.arr_xf(h.x).origin) if not lost.is_empty() and not h.j else -1
		if i >= 0 and lost.has(str(i)):
			list.erase(h)
	return list if not jail else list.filter(func(h: Dictionary) -> bool: return h.j)


## Работа жителю: взять материал из кучи, донести и поставить на место. Снизу вверх, острог вперёд всего. Нет материала - идёт за ним.
func mend(crew: Crew, q: Person) -> Array:
	var v := crew.v
	if v.has("tear"):
		return []
	var list := holes(v)
	if list.is_empty() or q.role == "trader":
		return []
	var now := Time.get_ticks_msec()
	var hands := {}
	for h: Dictionary in list:
		if int(h.get("busy", 0)) > now:
			hands[h.who] = true
	if hands.size() >= HANDS:
		return []
	var hot := G.folk.jail.blaze.hot(v)  # в горящую стену брёвен не вставляют
	var free: Array = list.filter(func(h: Dictionary) -> bool: return int(h.get("busy", 0)) <= now and not (h.j and hot))
	if free.is_empty():
		return []
	free.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.j and not b.j if a.j != b.j else G.arr_xf(a.x).origin.y < G.arr_xf(b.x).origin.y)
	var got: Array = []
	var need := 0.0
	for h: Dictionary in free:
		if got.size() >= 3 or not got.is_empty() and G.arr_xf(h.x).origin.distance_to(G.arr_xf(got[0].x).origin) > 3.4:
			break
		need += Crew.cost([h.i, null, G.vec(h.s)])
		got.append(h)
	var kin := Gifts.kin(got[0].i)
	if crew.pile + crew.gifts.have(kin) < need:
		return crew._fetching(q)
	crew.pile = maxf(0.0, crew.pile - (need - crew.gifts.pay(kin, need)))
	for h: Dictionary in got:
		h.busy = now + 90000
		h.who = q.index
	var p := G.arr_xf(got[0].x).origin
	var stand := _stand(v, got[0], q.global_position)
	var home := crew.store()
	var steps := [{"go": home, "r": 1.9, "do": "lift", "t": 0.6, "face": home, "carry": "", "undo": _drop.bind(got), "fn": Callable()}]
	for i in got.size():
		var h: Dictionary = got[i]
		steps.append({"go": stand if i == 0 else Vector3.INF, "r": 1.3, "do": "build", "t": 2.4, "face": G.arr_xf(h.x).origin, "carry": crew.raw() if i == 0 else "", "undo": _drop.bind([h]), "fn": lay.bind(v, h)})
	G.snd.at("place_wood", p, -12.0)
	return steps


static func _drop(list: Array) -> void:
	for h: Dictionary in list:
		h.erase("busy")


## Снаружи стены, лицом к дыре.
static func _stand(v: Dictionary, h: Dictionary, from: Vector3) -> Vector3:
	var t := G.arr_xf(h.x)
	var p := t.origin
	var c := G.vec(v.prison[0]) if h.j else p
	if not h.j:
		var i := Trial._plot(v, p)
		c = G.vec(v.plots[i]) if i >= 0 else p + (p - from)
	var out := (p - c) * Vector3(1, 0, 1)
	var z := t.basis.z * Vector3(1, 0, 1)
	if z.length() > 0.3:
		out = z.normalized() * (1.0 if z.dot(out) >= 0.0 else -1.0)
	if out.length() < 0.2:
		out = (from - p) * Vector3(1, 0, 1)
	var at := p + out.normalized() * 1.0
	at.y = G.world.top(at.x, at.z)
	return at


## Поставить на место. Обрубки старого убирают, а если в проломе стоит игрок, ждут.
func lay(v: Dictionary, h: Dictionary) -> void:
	h.erase("busy")
	if not h in (v.get("holes", []) as Array):
		return
	var e := [h.i, G.arr_xf(h.x), G.vec(h.s), (h.d as Dictionary).duplicate(true)]
	var me := (e[1] as Transform3D).affine_inverse() * (G.player.global_position + Vector3(0, 0.9, 0))
	if absf(me.x) < e[2].x * 0.5 + 0.2 and absf(me.y) < 1.0 + e[2].y and absf(me.z) < 0.45 + e[2].z * 0.5:
		return
	(v.holes as Array).erase(h)
	G.build.lifting = true
	for id in G.build.structure.near((e[1] as Transform3D).origin, e[2].x * 0.5 + 0.3):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and p.v == null and p.item == e[0] and _within(e, p.xf.origin):
			G.build.remove(id)
	G.build.lifting = false
	e[3].folk = 1
	if h.j and not G.folk.jail.on.is_empty() and G.folk.jail.on.v == v.id:
		e[3].jail = true
	var id := G.build.add(e[0], e[1], e[2], e[3], true)
	if e[3].has("jail"):
		G.folk.jail.on.ids = (G.folk.jail.on.ids as Array).filter(func(k: int) -> bool: return G.build.parts.has(k))  # выбитого и рухнувшего уже нет
		(G.folk.jail.on.ids as Array).append(id)
	G.snd.at("place_wood" if Items.get_def(e[0]).get("part", {}).get("stuff", "wood") == "wood" else "place_stone", (e[1] as Transform3D).origin, -4.0)
	if (v.holes as Array).is_empty():
		v.erase("holes")
		if v.get("seen", false):
			G.say(Lang.t("%s: сломанное починили") % v.name, "ok")


## Игрока давно не было: починили без него. Зовёт Folk, пока людей ещё нет.
func heal(v: Dictionary, gone: float) -> void:
	for h: Dictionary in v.get("holes", []):
		h.erase("busy")
	if gone < 0.35:
		return
	for h: Dictionary in holes(v).duplicate():
		lay(v, h)
	v.erase("holes")


# --- своё и чужое


## Это добро деревни: спасибо за него не скажут, пока столько же не вернётся.
static func rob(v: Dictionary, id: String, n: float) -> void:
	if n <= 0.0 or v.is_empty():
		return
	var k := "#" + Gifts.kin(id) if Gifts.WORTH.has(id) else id
	var r: Dictionary = v.get_or_add("robbed", {})
	r[k] = snappedf(float(r.get(k, 0.0)) + n * (Gifts.unit(id) if Gifts.WORTH.has(id) else 1.0), 0.01)


## Сколько из принесённого - честное.
func honest(v: Dictionary, id: String, n: float) -> float:
	var r: Dictionary = v.get("robbed", {})
	if r.is_empty() or n <= 0.0:
		return n
	var k := "#" + Gifts.kin(id) if Gifts.WORTH.has(id) else id
	var u := Gifts.unit(id) if Gifts.WORTH.has(id) else 1.0
	var back := minf(float(r.get(k, 0.0)), n * u)
	if back <= 0.0:
		return n
	r[k] = float(r[k]) - back
	if float(r[k]) < 0.01:
		r.erase(k)
	if r.is_empty():
		v.erase("robbed")
	if Time.get_ticks_msec() - _word > 20000:
		_word = Time.get_ticks_msec()
		G.say(Lang.t("%s: это же наше и есть. Заберём, а спасибо не за что") % v.name)
	return maxf(0.0, n - back / u)


## Рассчитались: суд прошёл, срок вышел, вернул или заплатил.
static func square(v: Dictionary) -> void:
	v.erase("robbed")


# --- сосед


## Прибежал на крик: встаёт кругом, один стережёт выход, пока другой ищет внутри. Поймал первым - держит до стражи.
class Hand extends Brain:
	var i := 0
	var chase := Chase.new()
	var _late := 0.0

	func label(q: Person) -> String:
		return q.title() + "\n" + Lang.t("Помогает страже")

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			Feud.add(q, 1)

	func drive(q: Person, dt: float) -> Array:
		var o := G.folk.outcry
		_late = 0.0 if o.busy() else _late + dt
		if _late > 5.0 or G.player.dead:
			done = chase.trip == null
			if not done:
				return chase.step(q, dt, 2.0) if not chase.gone else [Vector3.ZERO, 0.0]
			return [Vector3.ZERO, 0.0]
		var me := G.player.global_position
		var to := Brain.to(q, me)
		var jail := G.folk.jail
		if not jail.on.is_empty() and jail.inside(me) and not jail.on.out:
			# Он в камере: внутрь входит стражник, а соседи ждут у двери.
			var at := jail._frame() * (Jail.OUT + Vector3(-2.0 - i * 0.9, 0, -1.4))
			var v := Brain.to(q, at)
			chase.trip = null
			if v.length() > 0.9:
				q.state = "walk"
				return [v.normalized(), 2.6 if v.length() > 5.0 else 1.6]
			q._yaw = atan2(-to.x, -to.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if chase.trip == null and i % 2 == 1 and Chase.roofed(me) and not Chase.roofed(q.global_position):
			# Караулит выход: где игрок в последний раз был под открытым небом.
			for k in range(Chase.last(), Chase.first - 1, -1):
				if not Chase.marks[k - Chase.first].under:
					var v := Brain.to(q, Chase.mark(k))
					if v.length() > 1.8:
						q.state = "walk"
						return [v.normalized(), 3.6]
					break
			q._yaw = atan2(-to.x, -to.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		polite = not o.busy() or G.folk.jail.on.has("go") or str(G.folk.trial.now.get("stage", "")) == "lead"
		if chase.reach(q) and o.caught(q):
			return [Vector3.ZERO, 0.0]
		var led: bool = str(G.folk.trial.now.get("stage", "")) == "lead" or G.folk.jail.on.has("go")
		if to.length() < (3.4 if led else 2.4) and chase.trip == null and Chase.open(q, me):
			q._yaw = lerp_angle(q._yaw, atan2(-to.x, -to.z), minf(1.0, dt * 6.0))
			q.state = "idle"
			if to.length() < 1.2:
				return [-to.normalized(), 1.4]
			return [Vector3.ZERO, 0.0]
		var go := chase.step(q, dt, 4.0)
		if go.is_empty():
			done = true
			return [Vector3.ZERO, 0.0]
		return go


## Схватил тот, кто добежал первым. true - взяли.
func caught(q: Person) -> bool:
	if G.folk.jail.on.has("nab"):
		G.folk.jail.nabbed(q)
		return true
	return false
