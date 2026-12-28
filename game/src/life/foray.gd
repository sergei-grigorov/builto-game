class_name Foray
extends RefCounted
## Дело отряда у чужой деревни: ломать суда или набег с мародёрством. Идут ногами, у причала рубят борта, в деревне бьются по
## правилам набега (War), берут, сколько унесут, и несут в свой запас. На виду это живые люди, вдали - счёт по часам, как у ходки за
## лесом (LogTrip). Кто ушёл, помечен m.foray: по метке он и в запись попадает.
## Своё наказания не несёт, только если игрок житель или староста деревни, что воюет с этой: см. War.stance.

const PACE := 2.0
const NEED := 2  # меньше не ходят
const CARRY := 24.0  # столько уносит один, кг
const HIT := 1.15  # секунд между ударами
const CHOPS := 9  # ударов на дыру
const HOLES := 2  # дыр на судно: одну ещё заткнут
const EYE := 13.0  # ночью замечают отсюда
const EYE_DAY := 34.0
const NIGHT := 21.3
const DAWN := 4.4
const JAIL := 4.0  # суток в остроге за чужие суда и грабёж
const WORK := 2.0  # и отработки, где острога нет
const FORGIVE := 25  # с таким именем игрока его людям прощают
const LEND := 1.5  # столько суток земляк ждёт дела, потом уходит домой

var now: Dictionary = {}  # {kind: boats/raid, v, side, home, stage: out/wait/do/back, k - прошли, at, from, start, via - повороты в обход воды, got, cut, saw, n, last}
var caught: Array = []  # пойманные: {v, t - когда выпустят, m - запись человека}. Кто в остроге, тот ещё и в v.convicts
var _toil: Dictionary = {}  # кто отрабатывает и на виду: ключ -> тело
var _s: WeakRef
var _own: Dictionary = {}  # отряд глазами Warrior: чей он и где его огонь
var _men: Dictionary = {}  # номер -> [человек, тело], пока бьются
var _beat: Dictionary = {}
var _spots: Dictionary = {}  # тело -> где рубит: {ship, e - борт, z, n}


func _init(s: Squad) -> void:
	_s = weakref(s)


func on() -> bool:
	return not now.is_empty()


static func town(d: Dictionary) -> Dictionary:
	return G.folk.villages.get(d.get("v", ""), {})


# --- собраться


## Деревни, где игрок был или о которых слышал. Своя не в счёт.
static func towns(from: Vector3) -> Array:
	var home := G.folk.elder.village()
	var out: Array = G.folk.villages.values().filter(func(v: Dictionary) -> bool:
		return v.get("born", false) and v.has("fire") and int(v.get("pop", 0)) > 0 and not v.has("empty") and v.id != home.get("id", "") and (v.get("seen", false) or G.folk.squad.known.has(v.id) or not home.is_empty() and G.folk.war.at_war(home, v)))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return G.flat(a.fire).distance_to(G.flat(from)) < G.flat(b.fire).distance_to(G.flat(from)))
	return out.slice(0, 6)


static func side_word(v: Dictionary) -> String:
	return {"foe": Lang.t("враг"), "peace": Lang.t("мирная"), "none": Lang.t("чужая"), "own": Lang.t("своя")}[War.stance(G.folk.elder.village(), v)]


static func names(list: Array) -> String:
	return ", ".join(list.slice(0, 3).map(func(m: Dictionary) -> String: return str(m.name))) + (Lang.t(" и ещё %d") % (list.size() - 3) if list.size() > 3 else "")


## Кого можно послать: не под стражей, не в другой ходке, на ногах и на суше.
func _spare(list: Array) -> Array:
	var s: Squad = _s.get_ref()
	return list.filter(func(m: Dictionary) -> bool: return m in s.mates and not m.has("haul_away") and not m.has("held") and not m.get("out", false) and not m.get("weak", false) and not m.get("away", false) and not m.get("wait", false) and s.person(m) != null and not s._aboard(s.person(m)))


## Пойдёт ли человек на такое. foe - дело военное, тогда отказываются только земляки той деревни.
func _agree(m: Dictionary, v: Dictionary, foe: bool) -> bool:
	if m.village == v.id:
		return false
	if foe or m.has("deed"):
		return true
	var s: Squad = _s.get_ref()
	var k := 0.45 + 0.3 * Regard.spirit(s) + (0.35 if Court.sly(m) else 0.0) - (0.3 if Exodus.is_sore(m) else 0.0)
	return float(hash([m.village, m.index, v.id, G.sky.day(), "foray"]) % 1000) / 1000.0 < k


## Приказ. Возвращает [вышло ли, ответ людей].
func order(kind: String, v: Dictionary, list: Array) -> Array:
	var s: Squad = _s.get_ref()
	if on():
		return [false, Lang.t("Люди уже на деле")]
	if s.host != null or s.sea and not s.ashore:
		return [false, Lang.t("Сначала сойдите на берег")]
	var foe := War.stance(G.folk.elder.village(), v) == "foe"
	var no := s.court.mutiny.balk("follow" if foe else "raid")
	if no != "":
		return [false, no]
	if kind == "raid" and not War.rested(v):
		return [false, Lang.t("%s: там ещё зализывают раны, брать нечего") % v.name]
	if kind == "boats" and _ships(v).is_empty():
		return [false, Lang.t("%s: судов у берега не видно") % v.name]
	var men_ := _spare(list)
	var from: Vector3 = s.depot if s.depot != Vector3.INF else G.player.global_position
	if not men_.is_empty():
		from = s.person(men_[0]).global_position
	var via: Array = []
	if not Exodus._dry(from, v.fire):
		var way: Variant = _ask_way(from, v)
		if way == null:
			_seek.kind = kind
			_seek.list = list
			return [true, Lang.t("Напрямик вода. Ищем дорогу в обход")]
		if (way as Array).is_empty():
			return [false, Lang.t("Посуху к ним не пройти")]
		via = (way as Array).duplicate()
	var go := men_.filter(func(m: Dictionary) -> bool: return _agree(m, v, foe))
	var stay := men_.filter(func(m: Dictionary) -> bool: return not m in go)
	if not foe:
		# Приказ слышали все: на душе скверно и у тех, кто пошёл.
		s.court.feel(Lang.t("посылаешь на мирных"), -0.4, 6.0)
		for m: Dictionary in stay:
			m.stale = clampf(float(m.get("stale", 0.0)) + 0.2, 0.0, 1.3)
	if go.size() < NEED:
		return [false, Lang.t("Идти некому: нужно хотя бы двое") if stay.is_empty() else Lang.t("%s: на такое не пойдём") % names(stay)]
	var home := G.folk.elder.village()
	now = {"kind": kind, "v": v.id, "side": War.stance(home, v), "home": home.get("id", ""), "stage": "out", "k": 0.0, "from": G.arr(s.depot if s.depot != Vector3.INF else from), "start": G.arr(from), "at": G.arr(_goal(kind, v, from) if via.is_empty() else _edge(kind, v, from, via)), "via": via.map(func(p: Vector3) -> Array: return G.arr(p)), "got": {}, "cut": 0.0, "saw": false, "n": go.size(), "last": G.sky.time, "id": 1 + (randi() & 0xffffff)}
	for m: Dictionary in go:
		var q := s.person(m)
		s._free(q)
		q._get_up()
		m.foray = now.id
	var word := Lang.t("Идём ломать суда: %s. Дождёмся темноты") if kind == "boats" else Lang.t("Идём набегом: %s")
	return [true, word % v.name + ("" if stay.is_empty() else ". " + Lang.t("Отказались: %s") % names(stay))]


var _seek := {}  # дорога в обход: {v, from, till, way - null, пока ищут; kind и list - приказ, который её ждёт}


## Дорогу в обход ищет рабочий поток. null - ещё ищут, пусто - её нет.
func _ask_way(from: Vector3, v: Dictionary) -> Variant:
	if _seek.get("v", "") == v.id and G.flat(from - (_seek.from as Vector3)).length() < 120.0 and G.sky.time < float(_seek.till):
		return _seek.way
	_seek = {"v": v.id, "from": from, "till": G.sky.time + 0.25, "way": null}
	var to: Vector3 = v.fire
	G.ask(_seek, "way", func() -> Array: return Ford.overland(from, to))
	return null


## Дорога нашлась или её нет: приказ, что её ждал, исполняют.
func _found_way() -> void:
	if not _seek.has("kind") or _seek.way == null:
		return
	var s: Squad = _s.get_ref()
	var kind: String = _seek.kind
	var list: Array = (_seek.list as Array).filter(func(m: Dictionary) -> bool: return m in s.mates)
	_seek.erase("kind")
	_seek.erase("list")
	var v: Dictionary = G.folk.villages.get(_seek.v, {})
	if on() or v.is_empty():
		return
	var r := order(kind, v, list)
	G.say(r[1], "ok" if r[0] else "bad")


## Где останавливаются, если шли в обход: у околицы, на самой дороге. Повороты ближе околицы из via уходят.
func _edge(kind: String, v: Dictionary, from: Vector3, via: Array) -> Vector3:
	via.pop_back()  # последний - сам огонь
	if kind != "raid":
		return _goal(kind, v, from)
	var fire: Vector3 = v.fire
	var b := fire
	while not via.is_empty() and G.flat((via[-1] as Vector3) - fire).length() < 34.0:
		b = via.pop_back()
	var a: Vector3 = via[-1] if not via.is_empty() else from
	for i in 41:
		var p := a.lerp(b, i / 40.0)
		if G.flat(p - fire).length() <= 34.0:
			return _ground(p)
	return _ground(b)


## Вся дорога от начала до конца этой половины пути.
func _line() -> Array:
	var e := _ends()
	var via: Array = (now.get("via", []) as Array).map(func(a: Array) -> Vector3: return G.vec(a))
	if now.stage != "out":
		via.reverse()
	return [e[0]] + via + [e[1]]


## Сколько дороги у него позади.
func _along(p: Vector3) -> float:
	var line := _line()
	var best := 0.0
	var near := 1e9
	var sum := 0.0
	for i in line.size() - 1:
		var a := G.flat(line[i])
		var b := G.flat(line[i + 1])
		var c := Geometry2D.get_closest_point_to_segment(G.flat(p), a, b)
		if c.distance_to(G.flat(p)) < near:
			near = c.distance_to(G.flat(p))
			best = sum + a.distance_to(c)
		sum += a.distance_to(b)
	return best


## Куда идти сейчас: ближний поворот впереди или самый конец.
func _next(p: Vector3) -> Vector3:
	var line := _line()
	if line.size() > 2:
		var k := _along(p) + 4.0
		var sum := 0.0
		for i in line.size() - 1:
			sum += G.flat(line[i + 1] - line[i]).length()
			if sum > k:
				return line[i + 1]
	return line[-1]


## Отозвать: идут назад с тем, что есть.
func recall() -> void:
	if on() and now.stage != "back" and _men.is_empty():
		_home()


## Куда идут: к околице деревни или к берегу у ближнего судна.
func _goal(kind: String, v: Dictionary, from: Vector3) -> Vector3:
	if kind == "raid":
		var d := ((from - (v.fire as Vector3)) * Vector3(1, 0, 1)).normalized()
		return _ground((v.fire as Vector3) + d * 34.0)
	var ship: Vehicle = _ships(v)[0]
	var p := Exodus.shore_near(ship.global_position, 240.0)
	return _ground(p if p != Vector3.INF else v.fire)


static func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, G.world.top(p.x, p.z), p.z)


## Целые суда деревни у берега. Продырявленное до воды второй раз не рубят.
static func _ships(v: Dictionary) -> Array:
	return Harbor.ships_of(v).filter(func(o: Vehicle) -> bool: return not o.sunk and not o.has_meta("hacked") and o.linear_velocity.length() < 1.0 and o.bilge.keel_piece != null)


# --- счёт


func men() -> Array:
	var s: Squad = _s.get_ref()
	return s.mates.filter(func(m: Dictionary) -> bool: return on() and int(m.get("foray", 0)) == int(now.id))


func _ends() -> Array:
	return [G.vec(now.start), G.vec(now.at)] if now.stage == "out" else [G.vec(now.at), G.vec(now.from)]


func _way() -> float:
	var line := _line()
	var sum := 0.0
	for i in line.size() - 1:
		sum += G.flat(line[i + 1] - line[i]).length()
	return sum


func where() -> Vector3:
	if now.stage in ["wait", "do"]:
		return G.vec(now.at)
	var line := _line()
	var left := maxf(0.0, float(now.k))
	for i in line.size() - 1:
		var far := G.flat(line[i + 1] - line[i]).length()
		if left < far:
			return _ground((line[i] as Vector3).lerp(line[i + 1], left / far))
		left -= far
	return _ground(line[-1])


func note() -> String:
	if caught.is_empty():
		return _word()
	var held := Lang.t("Под стражей: %s, выпустят %s") % [names(caught.map(func(c: Dictionary) -> Dictionary: return c.m)), LogTrip.when(float(caught[0].t))]
	return held if not on() else _word() + ". " + held


func _word() -> String:
	if not on():
		return ""
	var v := town(now)
	match str(now.stage):
		"out":
			return Lang.t("На деле: идут к деревне %s") % v.get("name", "?")
		"wait":
			return Lang.t("На деле: ждут темноты у деревни %s") % v.get("name", "?")
		"do":
			return Lang.t("На деле: %s") % v.get("name", "?")
	return Lang.t("Возвращаются с дела")


func tick() -> void:
	var s: Squad = _s.get_ref()
	for m: Dictionary in s.mates.duplicate():
		if m.has("foray") and (not on() or int(m.foray) != int(now.id)):
			m.erase("foray")
		if m.has("deed") and not m.has("foray") and (m.deed.has("done") or G.sky.time > float(m.deed.until)):
			_part(m)
	_serve()
	_known()
	_found_way()
	if not on():
		return
	var sec := maxf(0.0, G.sky.time - float(now.last)) * Sky3D.DAY
	now.last = G.sky.time
	if not _men.is_empty():
		_count()
		return
	var list := men()
	if list.is_empty():
		_close()
		return
	for m: Dictionary in list:
		m.near = G.sky.time
		m.fed = maxf(float(m.fed), G.sky.time - Squad.MEAL * 0.8)  # еда у них с собой
	var v := town(now)
	if now.stage != "back" and (v.is_empty() or v.has("empty") or int(v.pop) < 1):
		_home()
	var me := G.player.global_position
	var here := list.filter(func(m: Dictionary) -> bool: return s.person(m) != null)
	for m: Dictionary in here.duplicate():
		var q := s.person(m)
		if q.global_position.distance_to(me) > Rim.MAN and Rim.unseen(q.global_position):
			if now.stage in ["out", "back"]:
				now.k = maxf(float(now.k), minf(_way(), _along(q.global_position)))
			s._free(q)
			G.folk.people.erase(q)
			q.queue_free()
			here.erase(m)
	if here.is_empty() and G.flat(where() - me).length() < Rim.MAN * 0.85:
		_show(list)
		return
	if here.is_empty():
		_clock(sec, list)
	else:
		_live(here)


## Вдали, по часам.
func _clock(sec: float, list: Array) -> void:
	match str(now.stage):
		"out", "back":
			now.k = float(now.k) + sec * PACE
			if float(now.k) >= _way():
				if now.stage == "out":
					_arrive()
				else:
					_close()
		"wait":
			if _dark():
				now.stage = "do"
		"do":
			now.cut = float(now.cut) + sec * list.size()
			if now.kind == "boats":
				var left := _ships(town(now))
				if left.is_empty():
					_home()
				elif float(now.cut) > CHOPS * HOLES * HIT + 30.0:
					now.cut = 0.0
					_sink(left[0])
					if G.rng.randf() < 0.18:
						now.saw = true
						_home()
			elif float(now.cut) > 60.0:
				_numbers(list)


static func _dark() -> bool:
	var h := G.sky.hour()
	return h > NIGHT or h < DAWN


func _arrive() -> void:
	now.k = 0.0
	now.cut = 0.0
	now.stage = "wait" if now.kind == "boats" and not _dark() else "do"


func _home() -> void:
	if now.stage == "out":
		# Повернули с полдороги: назад тем же путём, через те повороты, что прошли.
		var at := where()
		var line := _line()
		var sum := 0.0
		var past := []
		for i in range(1, line.size() - 1):
			sum += G.flat(line[i] - line[i - 1]).length()
			if sum < float(now.k):
				past.append(G.arr(line[i]))
		now.at = G.arr(at)
		now.via = past
	now.k = 0.0
	now.stage = "back"
	_spots.clear()


## Бой, которого никто не видит, решают числа: наши против взрослых, что были дома. Погибает не больше одного.
func _numbers(list: Array) -> void:
	var v := town(now)
	var foes := maxf(1.0, int(v.pop) * 0.5)
	var win := list.size() * 1.3 * G.rng.randf_range(0.6, 1.4) > foes * (1.0 + 0.35 * Folk.tier(v))
	if win:
		Kin.lose(v, G.rng.randi() % 2 if int(v.pop) >= 6 else 0, War.FEW, "raid")
	else:
		if list.size() > NEED and G.rng.randf() < War.FATAL:
			_dead(list.pop_back())
		if list.size() > NEED:
			_seize(list[-1], null)
	_done(win)


# --- на виду


func _show(list: Array) -> void:
	var s: Squad = _s.get_ref()
	var p := where()
	now.shy = int(now.get("shy", 0)) + 1
	if not Rim.unseen(p):
		p = LogTrip.aside(p, G.player.global_position, _ends()[1], int(now.shy) / 6)
	if p == Vector3.INF:
		return
	now.shy = 0
	for i in list.size():
		var m: Dictionary = list[i]
		if not G.folk.knows(m.village):
			continue
		var b := Mate.new()
		b.m = m
		b.s = s
		var q := Brain.spawn(G.folk.villages[m.village], int(m.index), str(m.work), p + Vector3(cos(i * 2.0), 0, sin(i * 2.0)) * (1.4 + i * 0.4), b)
		q.pname = m.name
		m.at = G.arr(q.global_position)


## Раз в секунду, пока хоть один на виду.
func _live(here: Array) -> void:
	var s: Squad = _s.get_ref()
	var v := town(now)
	var lead := s.person(here[0])
	if now.stage in ["out", "back"] and not (now.get("via", []) as Array).is_empty():
		now.k = maxf(float(now.k), _along(lead.global_position))
	match str(now.stage):
		"out":
			if G.flat(lead.global_position - G.vec(now.at)).length() < 7.0:
				_arrive()
		"wait":
			if _dark():
				now.stage = "do"
		"do":
			if now.kind == "raid":
				if not G.folk._live.has(v.id):
					_numbers(here)
				elif G.folk.war.raid.is_empty():
					_clash(here, true)
			elif _ships(v).is_empty():
				_home()
			elif not now.saw and _spotted(here, v):
				now.saw = true
				var foes := _guard(v, lead.global_position)
				if foes.size() <= here.size() and not foes.is_empty() and G.folk.war.raid.is_empty():
					_clash(here, false)
				else:
					G.say(Lang.t("Заметили! Уходим"), "bad")
					_home()
		"back":
			if here.any(func(m: Dictionary) -> bool: return G.flat(s.person(m).global_position - G.vec(now.from)).length() < 4.0):
				_close()


## Кто в деревне может дать отпор здесь и сейчас.
func _guard(v: Dictionary, p: Vector3) -> Array:
	return G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not q.dead and q.village.get("id", "") == v.id and not q.guest and not q.kid and not q.woman and q.state != "sleep" and q.global_position.distance_to(p) < 60.0)


func _spotted(here: Array, v: Dictionary) -> bool:
	var s: Squad = _s.get_ref()
	var far := EYE if G.sky.is_night() else EYE_DAY
	for q: Person in _guard(v, s.person(here[0]).global_position):
		for m: Dictionary in here:
			var o := s.person(m)
			if q.global_position.distance_to(o.global_position) < far and G.ray(q.global_position + Vector3(0, 1.5, 0), o.global_position + Vector3(0, 1.0, 0), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty():
				return true
	return false


## Ведёт человека кадр за кадром вместо обычных дел: см. Mate._drive.
func drive(b: Mate, q: Person, _dt: float) -> Array:
	b.tool = "axe_stone"
	q._load.visible = false
	if q.state in ["sleep", "sit"] and now.stage != "wait":
		q._get_up()
		q.state = "idle"
	var i := maxi(0, men().find(b.m))
	var off := Vector3(cos(i * 2.0), 0, sin(i * 2.0)) * (1.2 + i * 0.35)
	match str(now.stage):
		"out":
			return _to(b, q, _next(q.global_position) + off, 2.4)
		"wait":
			var r := _to(b, q, G.vec(now.at) + off, 1.6)
			q.state = "sit" if r[1] == 0.0 else "walk"
			return r
		"do":
			return _hew(b, q, i) if now.kind == "boats" else _to(b, q, town(now).fire, 2.6)
	var laden := not (now.got as Dictionary).is_empty()
	if laden:
		q._carry("sack")
	return _to(b, q, _next(q.global_position) + off, 2.0 if laden else 2.8)


static func _to(b: Mate, q: Person, p: Vector3, sp: float) -> Array:
	var v := Brain.to(q, p)
	if v.length() < 1.6:
		q.state = "idle"
		return [Vector3.ZERO, 0.0]
	b.bound = p
	q.state = "walk"
	return [v.normalized(), sp]


## Рубит борт у самой воды: с причала, вброд или вплавь.
func _hew(b: Mate, q: Person, i: int) -> Array:
	var ships := _ships(town(now))
	if ships.is_empty():
		return [Vector3.ZERO, 0.0]
	var v: Vehicle = ships[i % ships.size()]
	var key := q.get_instance_id()
	var o := v.global_transform.affine_inverse() * q.global_position
	var spot: Dictionary = _spots.get(key, {})
	if spot.is_empty() or spot.ship != v:
		spot = {"ship": v, "e": signf(o.x) if absf(o.x) > 0.1 else 1.0, "z": clampf(o.z, -v._len * 0.28, v._len * 0.28) + ((i / maxi(1, ships.size())) % 3 - 1) * 1.6, "n": 0}
		_spots[key] = spot
	var side := v.global_basis.x * float(spot.e)
	if not spot.has("x"):
		spot.x = _skin(v, float(spot.e), float(spot.z))
	var edge := v.global_transform * Vector3(float(spot.e) * float(spot.x), 0, float(spot.z))
	var goal := edge + side * 0.52
	var d := (goal - q.global_position) * Vector3(1, 0, 1)
	# Упёрся в обшивку или в соседа рядом с местом - рубит отсюда.
	if d.length() > (0.75 if q.is_on_wall() else 0.3):
		b.bound = Vector3.INF  # к борту по воде, а не в обход
		q.state = "walk"
		return [d.normalized(), 1.9]
	q._yaw = lerp_angle(q._yaw, atan2(side.x, side.z), q.lag(0.2))
	b.task = "hew"
	var sec := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	if sec - float(_beat.get(key, -9.0)) < HIT:
		return [Vector3.ZERO, 0.0]
	_beat[key] = sec
	q._work = 0.0
	spot.n = int(spot.n) + 1
	var at := edge
	at.y = maxf(q.global_position.y + 0.5, G.water.level(at))
	G.snd.any("chop", 3, at, 0.0)
	Fx.burst(at, Color("b98a58"), 5, 1.6, 0.04)
	if int(spot.n) >= CHOPS:
		spot.n = 0
		_breach(v, float(spot.e), float(spot.z))
		spot.z = clampf(float(spot.z) + 1.8, -v._len * 0.3, v._len * 0.3)
		spot.erase("x")
	return [Vector3.ZERO, 0.0]


## Где у воды кончается обшивка: к корме и носу корпус уже, чем посередине.
static func _skin(v: Vehicle, e: float, z: float) -> float:
	var inv := v.global_transform.affine_inverse()
	var mid := v.global_transform * Vector3(0, 0, z)
	mid.y = G.water.level(mid) + 0.25
	var y := (inv * mid).y
	var h := G.ray(v.global_transform * Vector3(e * (v._wide * 0.5 + 2.0), y, z), v.global_transform * Vector3(0, y, z), G.LAYER_VEHICLE)
	return absf((inv * (h.position as Vector3)).x) if not h.is_empty() and h.collider == v else v._wide * 0.5


## Дыра у самой ватерлинии с этого борта. Довольно дыр - судно считают конченным.
func _breach(v: Vehicle, e: float, z: float) -> void:
	var inv := v.global_transform.affine_inverse()
	var w := v.global_transform * Vector3(e * v._wide * 0.5, 0, z)
	w.y = G.water.level(w) - 0.12
	var a := inv * w
	var h := G.ray(v.global_transform * Vector3(e * (v._wide * 0.5 + 1.5), a.y, z), v.global_transform * Vector3(0, a.y, z), G.LAYER_VEHICLE)
	Breaker.hole(v, inv * (h.position as Vector3) if not h.is_empty() and h.collider == v else a)
	var n := int(v.get_meta("holed", 0)) + 1
	v.set_meta("holed", n)
	if n >= HOLES:
		_sunk(v)


## То же, но никто не видит.
func _sink(v: Vehicle) -> void:
	for e: float in [1.0, -1.0]:
		if not v.has_meta("hacked"):
			_breach(v, e, 0.0)
	if not v.has_meta("hacked"):
		_sunk(v)


func _sunk(v: Vehicle) -> void:
	v.set_meta("hacked", true)
	now.sunk = int(now.get("sunk", 0)) + 1
	now.cost = float(now.get("cost", 0.0)) + Hole.worth(v)
	if now.side == "foe":
		G.folk.hole._prize(v, town(now))


# --- бой


## Наши на время боя становятся воинами: бьются по тем же правилам, что и деревни.
func _clash(here: Array, all: bool) -> void:
	var s: Squad = _s.get_ref()
	var v := town(now)
	if all and int(v.pop) < War.FEW:
		_done(true)  # горстке людей не до боя: отдают сами
		return
	_own = {"id": "~squad", "name": Lang.t("твой отряд"), "p": G.vec(now.from), "fire": G.vec(now.at), "pop": here.size(), "tier": 1, "done": [], "knows": {}}
	var bodies: Array[Person] = []
	_men = {}
	for i in here.size():
		var q := s.person(here[i])
		var w := War.Warrior.new()
		w.own = _own
		w.foe = v
		w.attack = true
		w.setup(_own, i)
		q._drop_steps()
		q._carry("")
		q.brain = w
		bodies.append(q)
		_men[i] = [here[i], q]
	v.raided = snappedf(G.sky.time, 0.01)
	G.folk.war.clash(_own, v, bodies, _fought)
	G.say(Lang.t("%s: набег! Идут твои люди") % v.name if all else Lang.t("%s: у судов дерутся") % v.name, "bad")


func _dead(m: Dictionary) -> void:
	(_s.get_ref() as Squad).mates.erase(m)
	G.say(Lang.t("%s погиб в набеге") % m.name, "bad")


## Кто погиб в бою, того в отряде больше нет.
func _count() -> void:
	for i: int in _men.keys():
		var q: Variant = _men[i][1]
		if not is_instance_valid(q) or (q as Person).dead:
			_dead(_men[i][0])
			_men.erase(i)
	if G.folk.war.raid.is_empty():
		_fought(false)  # бой кончился без нас


func _fought(win: bool) -> void:
	var s: Squad = _s.get_ref()
	var back := _men.values()
	_men = {}
	# Кто остался лежать, того и схватили; двоих, не больше.
	var hurt := back.filter(func(e: Array) -> bool: return is_instance_valid(e[1]) and not (e[1] as Person).dead and (e[1] as Person).brain is War.Warrior and ((e[1] as Person).brain as War.Warrior).down)
	if hurt.is_empty() and back.size() > NEED:
		hurt = [back[-1]]
	for e: Array in back:
		var q: Variant = e[1]
		if not is_instance_valid(q) or (q as Person).dead:
			_dead(e[0])
			continue
		if not win and on() and e in hurt.slice(0, 2) and _seize(e[0], e[1]):
			continue
		var b := Mate.new()
		b.m = e[0]
		b.s = s
		(q as Person).brain = b
		(q as Person).state = "idle"
		b.m.at = G.arr((q as Person).global_position)
	if not on() or now.stage != "do":
		return
	if now.kind == "raid":
		_done(win)
	elif not win:
		_home()


## Набег кончен: победили - берут, что унесут.
func _done(win: bool) -> void:
	var v := town(now)
	v.raided = snappedf(G.sky.time, 0.01)
	now.saw = true
	now.fight = true
	if win:
		v.scar = Ages.now()
		_loot(v)
	G.say((Lang.t("%s: твои взяли верх, несут добычу") if win else Lang.t("%s: набег отбили, твои уходят ни с чем")) % v.name, "ok" if win else "bad")
	_home()


static func _kg(id: String) -> float:
	return maxf(0.05, Items.weight({"id": id, "n": 1}))


## Самое дорогое по весу вперёд, и не больше половины: людям надо на что-то жить.
func _loot(v: Dictionary) -> void:
	var left := CARRY * men().size()
	var stock: Dictionary = v.get("stock", {})
	var ids := stock.keys().filter(func(id: String) -> bool: return Items.has(id) and int(stock[id]) > 1)
	ids.sort_custom(func(a: String, b: String) -> bool: return Folk.price(a) / _kg(a) > Folk.price(b) / _kg(b))
	for id: String in ids:
		var n := mini(int(stock[id]) / 2, int(left / _kg(id)))
		if n > 0:
			stock[id] = int(stock[id]) - n
			now.got[id] = n
			left -= n * _kg(id)
	var coins := mini(int(v.coins) / 2, 20 * men().size())
	if coins > 0:
		v.coins = int(v.coins) - coins
		now.got.coin = int(now.got.get("coin", 0)) + coins


# --- вернулись


## Дело кончено: добыча в запас, а о сделанном узнают.
func _close() -> void:
	var d := now
	var s: Squad = _s.get_ref()
	for id: String in d.got:
		s.add(id, int(d.got[id]))
	if not (d.got as Dictionary).is_empty():
		G.say(Lang.t("Добыча в запасе: %s") % Court.list_of(d.got), "ok")
	now = {}
	_spots.clear()
	_beat.clear()
	for m: Dictionary in s.mates:
		if m.has("foray"):
			m.was = m.foray
			m.erase("foray")
			if m.has("deed"):
				m.deed.done = true
			var q := s.person(m)
			if q:
				q._carry("")
			else:
				m.at = d.from
	_answer(d)


## Кто пострадал, тот запомнит. Судят ли за это дома и ссорятся ли деревни, решает Gossip по тому, враги они или соседи.
func _answer(d: Dictionary) -> void:
	var v := town(d)
	var sunk := int(d.get("sunk", 0))
	if v.is_empty() or sunk == 0 and not d.has("fight"):
		return
	if not d.saw and G.rng.randf() > 0.35:
		G.say(Lang.t("%s: кто прорубил суда, там не знают") % v.name)
		return
	var info := {"bulk": true, "hard": true, "at": v.fire, "cost": float(d.get("cost", 60.0))}
	if sunk > 0:
		G.folk.gossip.bad(v, "fleet", 34, false, info.merged({"ship": true}))
	if d.has("fight"):
		G.folk.gossip.bad(v, "steal", 34, false, info.duplicate())
	# Лица запомнили: этих людей туда больше не пустят, пока игрок не вернёт себе имя.
	for m: Dictionary in (_s.get_ref() as Squad).mates + caught.map(func(c: Dictionary) -> Dictionary: return c.m):
		if m.get("was", 0) == d.id:
			m.barred = v.id
			m.shame = v.id


# --- пойманные


static func _key(m: Dictionary) -> String:
	return "%s:%d" % [m.get("from", m.get("village", "")), int(m.index)]


## Схватили на месте. Своя деревня с этой воюет - за человека не судят, он уходит со всеми. Иначе острог, а нет его - отработка.
func _seize(m: Dictionary, q: Person) -> bool:
	if now.side == "foe":
		return false
	var s: Squad = _s.get_ref()
	var v := town(now)
	var jail: bool = v.has("prison")
	var c := {"v": v.id, "t": G.sky.time + (JAIL if jail else WORK), "m": m}
	s.mates.erase(m)
	m.erase("foray")
	m.was = now.id
	caught.append(c)
	if q:
		q._drop_steps()
		q._get_up()
		q.guest = true
	if jail:
		var rec := {"index": int(m.index), "from": m.village, "name": m.name, "why": 0, "t": c.t, "mate": true}
		(v.get_or_add("convicts", []) as Array).append(rec)
		if q:
			G.folk.jail.admit(v, rec, q)
	elif q:
		_put_to_work(c, q)
	G.say((Lang.t("%s: %s схвачен и сядет в острог") if jail else Lang.t("%s: %s схвачен и будет отрабатывать")) % [v.name, m.name], "bad")
	return true


func _put_to_work(c: Dictionary, q: Person) -> void:
	var b := Toiler.new()
	b.at = G.folk.villages[c.v].fire
	q.brain = b
	_toil[_key(c.m)] = q


## Срок идёт и без игрока. Кто отрабатывает, того видно, пока деревня живая.
func _serve() -> void:
	for c: Dictionary in caught.duplicate():
		if c.has("eta"):
			_meet(c)
			continue
		var v: Dictionary = G.folk.villages.get(c.v, {})
		if G.sky.time > float(c.t) or v.is_empty() or v.has("empty"):
			pardon(_key(c.m))
			continue
		var key := _key(c.m)
		var q: Variant = _toil.get(key)
		if v.has("prison") and (v.get("convicts", []) as Array).any(func(r: Dictionary) -> bool: return r.has("mate") and _key(r) == key):
			continue
		if not G.folk._live.has(v.id):
			if is_instance_valid(q):
				G.folk.people.erase(q)
				(q as Person).queue_free()
			_toil.erase(key)
		elif not is_instance_valid(q) and G.folk.villages.has(c.m.village) and Rim.unseen(v.fire):
			var o := Brain.spawn(G.folk.villages[c.m.village], int(c.m.index), str(c.m.work), (v.fire as Vector3) + Vector3(5, 0.3, 3), Brain.new())
			o.pname = c.m.name
			_put_to_work(c, o)


## Отбыл, выкупили или простили: снова в отряде. Если это земляк, что шёл на одно дело, - домой.
func pardon(key: String) -> bool:
	var s: Squad = _s.get_ref()
	for c: Dictionary in caught:
		if _key(c.m) != key or c.has("eta"):
			continue
		var v: Dictionary = G.folk.villages.get(c.v, {})
		var list: Array = v.get("convicts", [])
		for r: Dictionary in list.duplicate():
			if r.has("mate") and _key(r) == key:
				list.erase(r)
		var m: Dictionary = c.m
		var at: Vector3 = v.get("p", G.player.global_position)
		var q: Variant = _toil.get(key)
		_toil.erase(key)
		for o: Variant in G.folk.people:
			if is_instance_valid(o) and (o as Person).brain is Jail.Convict and _key(((o as Person).brain as Jail.Convict).c) == key:
				q = o
		m.fed = G.sky.time
		if m.has("deed"):
			m.deed.done = true
		G.say(Lang.t("%s снова на воле и возвращается в отряд") % m.name, "ok")
		if is_instance_valid(q):
			caught.erase(c)
			at = (q as Person).global_position
			q._get_up()
			q.tied = false
			q.collision_layer = G.LAYER_BODY
			var b := Mate.new()
			b.m = m
			b.s = s
			(q as Person).brain = b
			(q as Person).state = "idle"
			m.at = G.arr(at)
			m.near = G.sky.time
			s.mates.append(m)
		else:
			# Никто не видит, как он вышел: придёт к своим через столько, сколько сюда идти.
			var to := G.player.global_position if m.job == "follow" or s.depot == Vector3.INF else s.depot
			c.eta = G.sky.time + G.flat(to - at).length() / 1.6 / Sky3D.DAY
		return true
	return false


## Подходит к своим издалека и не на глазах. Негде - ждёт следующего случая.
func _meet(c: Dictionary) -> void:
	if G.sky.time < float(c.eta):
		return
	var s: Squad = _s.get_ref()
	var m: Dictionary = c.m
	var to := G.player.global_position if m.job == "follow" or s.depot == Vector3.INF else s.depot
	var v: Dictionary = G.folk.villages.get(c.v, {})
	c.shy = int(c.get("shy", 0)) + 1
	var d := ((v.get("p", to + Vector3(9, 0, 0)) as Vector3) - to) * Vector3(1, 0, 1)
	var p := LogTrip.aside(_ground(to + d.limit_length(74.0)), G.player.global_position, to, int(c.shy) / 6)
	if p == Vector3.INF and int(c.shy) < 60:
		return
	caught.erase(c)
	m.at = G.arr(p if p != Vector3.INF else to)
	m.near = G.sky.time
	s.mates.append(m)
	if p == Vector3.INF or G.flat(p - G.player.global_position).length() > 110.0 or not G.folk.knows(m.village):
		return
	var b := Mate.new()
	b.m = m
	b.s = s
	var q := Brain.spawn(G.folk.villages[m.village], int(m.index), str(m.work), p, b)
	b.ghost = false
	q.pname = m.name


## Чей это человек: он мог быть и в отряде, и в любой команде игрока.
static func let_out(key: String) -> void:
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		if s.foray.pardon(key):
			return


var _hoot := 0.0


## Кого здесь запомнили, тому кричат вслед. Имя игрока поправилось - прощают и его людей.
func _known() -> void:
	var s: Squad = _s.get_ref()
	for m: Dictionary in s.mates:
		if not m.has("shame"):
			continue
		var v: Dictionary = G.folk.villages.get(m.shame, {})
		if v.is_empty() or v.has("empty") or int(v.rep) >= FORGIVE:
			if m.get("barred", "") == m.shame:
				m.erase("barred")
			m.erase("shame")
			continue
		var q := s.person(m)
		if q == null or G.sky.time < _hoot or not G.folk._live.has(v.id) or G.flat(q.global_position).distance_to(G.flat(v.fire)) > 56.0:
			continue
		for o: Person in _guard(v, q.global_position):
			if o.brain == null and o.global_position.distance_to(q.global_position) < 26.0:
				_hoot = G.sky.time + 0.25
				G.snd.say(o, "no")
				o._yaw = atan2(o.global_position.x - q.global_position.x, o.global_position.z - q.global_position.z)
				G.say(Lang.t("%s: %s, я тебя узнал! Это ты нас грабил. Вон отсюда") % [o.pname, m.name], "bad")
				return


## Отрабатывает: днём носит брёвна к огню, ночью сидит у него.
class Toiler extends Brain:
	var at := Vector3.ZERO
	var _out := true

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("отрабатывает")]

	func drive(q: Person, _dt: float) -> Array:
		var h := G.sky.hour()
		var side := Vector3(cos(float(q.index)), 0, sin(float(q.index)))
		var day := h > 6.0 and h < 19.5
		var to: Vector3 = at + side * (17.0 if day and _out else 4.6)
		var v := Brain.to(q, to)
		if day and v.length() < 1.6:
			_out = not _out
			if not _out:
				G.snd.at("place_wood", q.global_position, -8.0)
		q._carry("log" if day and not _out else "")
		q.state = "walk" if v.length() > 1.4 else "sit" if not day else "idle"
		return [v.normalized(), 1.25] if v.length() > 1.4 else [Vector3.ZERO, 0.0]


# --- земляк


## Позвать жителя своей деревни на одно дело. Возвращает [согласен ли, ответ].
func ask(q: Person, v: Dictionary) -> Array:
	var s: Squad = _s.get_ref()
	var home := q.village
	if Complement.crowded(s):
		return [false, Lang.t("Вас и так много")]
	if q.kid or q.woman or Kin.is_old(home, q.index) or G.folk.elder.is_chief(q) or int(home.pop) < 4:
		return [false, Lang.t("Не по мне такое")]
	var foe := War.stance(home, v) == "foe"
	# Нрав у каждого свой: кто робок, того и вражда не поднимет.
	var brave := float(hash([q.seed_v, "brave"]) % 1000) / 1000.0
	if brave < 0.18:
		return [false, Lang.t("Боюсь я. Зови кого посмелее")]
	var k := (0.55 if foe else 0.12) + 0.006 * float(home.rep) + 0.4 * (brave - 0.5) - 0.004 * maxf(0.0, G.folk.war.value(home, v))
	if float(hash([q.seed_v, G.sky.day(), v.id, "foray"]) % 1000) / 1000.0 >= k:
		if not foe and G.folk.war.value(home, v) > 5:
			# У них там родня и друзья: такое старосте расскажут.
			if G.folk.elder.heads(home):
				G.folk.elder.feel(Lang.t("зовёшь бить соседей"), -4.0)
			else:
				home.rep = int(home.rep) - 6
			return [false, Lang.t("Они нам друзья! Староста об этом узнает")]
		return [false, Lang.t("Нет, без меня")]
	q._drop_steps()
	q._get_up()
	q.guest = true
	var m := {"village": home.id, "index": q.index, "name": q.pname, "trade": "hunt", "role": "", "job": "follow", "work": q.role, "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(q.global_position), "since": G.sky.time, "near": G.sky.time}
	m.who = Kin.leave(home, q.index)
	m.deed = {"home": home.id, "until": G.sky.time + LEND}
	s.mates.append(m)
	var b := Mate.new()
	b.m = m
	b.s = s
	q.brain = b
	if s.depot == Vector3.INF:
		s.depot = q.global_position
	return [true, Lang.t("Пойдём. Когда скажешь - я с тобой")]


## Дело сделано или не дождался: земляк снова житель и идёт домой.
func _part(m: Dictionary) -> void:
	var s: Squad = _s.get_ref()
	var home: Dictionary = G.folk.villages.get(m.deed.home, {})
	var q := s.person(m)
	m.erase("deed")
	if home.is_empty() or home.has("empty"):
		return  # возвращаться некуда: остаётся в отряде
	s.mates.erase(m)
	var i := Kin.enter(home, m)
	G.say(Lang.t("%s уходит домой, в деревню %s") % [m.name, home.name])
	if q == null:
		return
	s._free(q)
	q.index = i
	if not G.folk._live.has(home.id):
		var b := Walker.new()
		b.goal = home.fire
		q.brain = b
		return
	q.brain = null
	q.guest = false
	q.collision_layer = G.LAYER_BODY


## Идёт домой издалека: у края видимости просто уходит из виду.
class Walker extends Brain:
	var goal := Vector3.ZERO

	func drive(q: Person, _dt: float) -> Array:
		var v := Brain.to(q, goal)
		bound = goal
		if v.length() < 14.0 or q.global_position.distance_to(G.player.global_position) > Rim.MAN and Rim.unseen(q.global_position):
			ghost = true
			done = true
		q.state = "walk"
		return [v.normalized(), 1.8]


# --- запись


func save() -> Dictionary:
	return {"now": now.duplicate(true), "caught": caught.duplicate(true)}


func restore(d: Dictionary) -> void:
	now = (d.get("now", {}) as Dictionary).duplicate(true)
	caught = (d.get("caught", []) as Array).duplicate(true)
	_men = {}
	_toil.clear()
	_spots.clear()
