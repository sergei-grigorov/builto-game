class_name Kin
## Состав деревни поимённо. У жителя номер на всю жизнь: по номеру имя, лицо и нрав. Выбыл - номер больше никто не займёт.
## Прибывают двумя путями: родились здесь или пришли своими ногами из другого места. Остались одни мужчины или одни женщины -
## детей нет, и деревня пустеет: см. Fate.
## v.kin - взрослые, v.kids - дети, v.mob - безымянное большинство города {m, w}, v.pop - сколько всего взрослых.
## Запись: {i - номер, w - женщина ли, a - имя, f - фамилия, b - день рождения, r - дело, n - имя, которого нет в таблице}.

const GROWN := 12.0  # за сколько дней ребёнок вырастает
const WED := 60.0  # до какого возраста заводят детей
const OLD := 72.0
const LAST := 92.0  # раньше от старости не умирают
const SPAN := 40.0
const RATE := 0.16  # детей в сутки на женщину, если есть место и еда
const NAMED := 30  # стольких в городе знают поимённо, остальные - числом
const LEGACY := 16  # столько имён было до 1.5.0: старые жители зовутся по-прежнему
const MEMORY := 21.0  # сколько суток помнят, что людей увёл игрок
const ALONE := 2.5  # сколько суток ждут, прежде чем звать соседей
const LEAVE := 7.0  # и когда решают уходить самим
const ROLES: Array[String] = ["trader", "farmer", "builder", "hunter", "farmer", "smith", "fisher", "weaver", "builder"]
const CAMP: Array[String] = ["builder", "hunter", "farmer", "builder", "fisher"]  # пока деревня - несколько шалашей
const CRAFT: Array[String] = ["smith", "weaver", "builder"]
# Фамилии нейтральные: похожие на ремесло путались бы с должностью в отряде.
static var SURS_M: Array[String] = Lang.list(["Белов", "Лесин", "Ершов", "Гордеев", "Савин", "Туманов", "Ветров", "Зорин", "Снегов", "Рощин", "Соколов", "Журавлёв", "Орлов", "Лебедев", "Воронов", "Калинин", "Берёзин", "Дубов", "Кленов", "Ручьёв", "Озеров", "Громов", "Морозов", "Крылов", "Зимин", "Вешняков", "Серов", "Рябов", "Тихонов", "Фролов", "Назаров", "Ларин", "Панин", "Юдин", "Северов", "Горин", "Котов", "Волков", "Степанов", "Малинин", "Рябинин", "Травин", "Чайкин", "Осокин", "Медведев", "Ясенев", "Устинов", "Дроздов"])
static var SURS_F: Array[String] = Lang.list(["Белова", "Лесина", "Ершова", "Гордеева", "Савина", "Туманова", "Ветрова", "Зорина", "Снегова", "Рощина", "Соколова", "Журавлёва", "Орлова", "Лебедева", "Воронова", "Калинина", "Берёзина", "Дубова", "Кленова", "Ручьёва", "Озерова", "Громова", "Морозова", "Крылова", "Зимина", "Вешнякова", "Серова", "Рябова", "Тихонова", "Фролова", "Назарова", "Ларина", "Панина", "Юдина", "Северова", "Горина", "Котова", "Волкова", "Степанова", "Малинина", "Рябинина", "Травина", "Чайкина", "Осокина", "Медведева", "Ясенева", "Устинова", "Дроздова"])


static var spy := Callable()  # прогоны слушают, кто прибыл и выбыл: (что, деревня, запись). В игре пусто


static func _tell(what: String, v: Dictionary, r: Dictionary) -> void:
	if spy.is_valid():
		spy.call(what, v, r)


# --- кто здесь живёт


## Взрослые деревни. Если число жителей поменяли со стороны, список под него подгоняют.
static func of(v: Dictionary) -> Array:
	if not v.has("pop") or not v.has("id") or not v.has("kin") and not G.folk.villages.has(v.id):
		return []  # не деревня: торговое судно, пираты
	var list: Array = v.get_or_add("kin", [])
	var have := size(v)
	var want := maxi(0, int(v.pop))
	if have < want:
		_more(v, want - have)
	elif have > want:
		_fewer(v, have - want)
	return list


static func size(v: Dictionary) -> int:
	var mob: Dictionary = v.get("mob", {})
	return (v.get("kin", []) as Array).size() + int(mob.get("m", 0)) + int(mob.get("w", 0))


static func ids(v: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for r: Dictionary in of(v):
		out.append(int(r.i))
	return out


## Все, у кого есть голос: поимённые и безымянные.
static func voters(v: Dictionary) -> Array[int]:
	var out := ids(v)
	for k in size(v) - out.size():
		out.append(100000 + k)
	return out


static func rec(v: Dictionary, i: int) -> Dictionary:
	for r: Dictionary in of(v):
		if int(r.i) == i:
			return r
	for r: Variant in v.get("kids", []):
		if r is Dictionary and int(r.i) == i:
			return r
	return {}


static func has(v: Dictionary, i: int) -> bool:
	return not rec(v, i).is_empty()


## Сколько мужчин и женщин, вместе с безымянными.
static func sexes(v: Dictionary) -> Vector2i:
	var out := Vector2i(int(v.get("mob", {}).get("m", 0)), int(v.get("mob", {}).get("w", 0)))
	for r: Dictionary in of(v):
		if r.w:
			out.y += 1
		else:
			out.x += 1
	return out


## Остались только мужчины или только женщины.
static func lonely(v: Dictionary) -> bool:
	var n := sexes(v)
	return n.x + n.y > 0 and (n.x == 0 or n.y == 0)


static func age(r: Dictionary) -> float:
	return Ages.now() - float(r.b)


static func is_old(v: Dictionary, i: int) -> bool:
	var r := rec(v, i)
	return not r.is_empty() and age(r) > OLD


## Сколько ребёнок успел вырасти, 0..1.
static func stage(r: Dictionary) -> float:
	return clampf((G.sky.time - float(r.b)) / GROWN, 0.0, 1.0)


# --- лицо и имя


## Откуда взяты лицо и нрав: у переселенца остаются прежние. {номер: [зерно, деревня, номер, седой]}.
static func _face(v: Dictionary, i: int) -> Array:
	return (v.get("alias", {}) as Dictionary).get(i, [])


static func seed_of(v: Dictionary, i: int) -> int:
	var a := _face(v, i)
	return int(a[0]) if not a.is_empty() else hash([v.get("id", ""), i])


static func woman(v: Dictionary, i: int) -> bool:
	return seed_of(v, i) % 2 == 0


static func grey(v: Dictionary, i: int) -> bool:
	var a := _face(v, i)
	return a.size() > 3 and bool(a[3])


## Где человек жил с самого начала: [деревня, номер].
static func root(v: Dictionary, i: int) -> Array:
	var a := _face(v, i)
	return [a[1], int(a[2])] if a.size() > 2 and str(a[1]) != "" else [v.get("id", ""), i]


static func key(v: Dictionary, i: int) -> String:
	var a := root(v, i)
	return "%s:%d" % [a[0], a[1]]


static func full(r: Dictionary) -> String:
	var first: Array[String] = Folk.NAMES_F if r.w else Folk.NAMES_M
	var last := SURS_F if r.w else SURS_M
	return "%s %s" % [r.n if r.has("n") else first[int(r.a) % first.size()], last[int(r.f) % last.size()]]


## Имя с фамилией жителя номер i, когда самого человека ещё нет.
static func name_of(v: Dictionary, i: int) -> String:
	var r := rec(v, i) if v.has("kin") else {}
	return full(r if not r.is_empty() else _by_seed(seed_of(v, i), i))


static func _by_seed(s: int, i: int, pool := 0) -> Dictionary:
	var w := s % 2 == 0
	return {"i": i, "w": w, "a": (s / 7) % (pool if pool > 0 else Folk.NAMES_M.size()), "f": (s / 29) % SURS_M.size()}


## Имена, которые уже носят: в деревнях, в отрядах игрока и в дороге.
static func taken() -> Dictionary:
	var out := {}
	if G.folk == null:
		return out
	for k: String in G.folk.villages:
		var v: Dictionary = G.folk.villages[k]
		for r: Variant in (v.get("kin", []) as Array) + (v.get("kids", []) as Array):
			if r is Dictionary:
				out[full(r)] = true
	for s: Squad in crews():
		for m: Dictionary in s.mates:
			out[str(m.name)] = true
	for b: Dictionary in G.folk.exodus.bands:
		for m: Dictionary in b.men:
			out[str(m.name)] = true
	return out


## Все люди игрока: на земле и на судах.
static func crews() -> Array:
	return ([G.folk.squad] as Array) + (G.folk.fleet.crews() as Array)


## Свободное имя: сперва меняем само имя, потом фамилию.
static func _unlike(r: Dictionary, used: Dictionary) -> void:
	var n := Folk.NAMES_M.size()
	for k in n * SURS_M.size():
		if not used.has(full(r)):
			break
		r.erase("n")
		r.a = (int(r.a) + 1) % n
		if k % n == n - 1:
			r.f = (int(r.f) + 1) % SURS_M.size()
	used[full(r)] = true


## Тёзок среди людей игрока нет: у новичка с занятыми именем и фамилией другая фамилия.
static func sole(m: Dictionary) -> Dictionary:
	var used := {}
	for s: Squad in crews():
		for o: Dictionary in s.mates + s.rest:
			if not is_same(o, m):
				used[str(o.name)] = true
	if not used.has(str(m.name)):
		return m
	var w := Squad.is_woman(m)
	var first := str(m.name).get_slice(" ", 0)
	for f: String in SURS_F if w else SURS_M:
		if not used.has("%s %s" % [first, f]):
			m.name = "%s %s" % [first, f]
			if m.has("who"):
				m.who.f = (SURS_F if w else SURS_M).find(f)
			break
	return m


static var _first: Dictionary = {}
static var _last: Dictionary = {}
static var _lang := "?"


## В коротких сообщениях зовут по имени. А если в отряде два Егора - с фамилией.
static func brief(text: String) -> String:
	if not text.contains(" "):
		return text
	if _lang != Lang.code:
		_lang = Lang.code
		_first.clear()
		_last.clear()
		for n: String in Folk.NAMES_M + Folk.NAMES_F:
			_first[n] = true
		for n: String in SURS_M + SURS_F:
			_last[n] = true
	var out := PackedStringArray()
	var twins: Dictionary = {}
	for w in text.split(" "):
		if not out.is_empty():
			var last := w.rstrip(",.:;!?»)\"")
			last = last.get_slice("\n", 0) if last.contains("\n") else last
			var first := out[-1].get_slice("\n", out[-1].get_slice_count("\n") - 1).lstrip("«(\"")
			if _last.has(last) and _first.has(first):
				if twins.is_empty():
					twins = _twins()
				if int(twins.get(first, 0)) < 2:
					out[-1] += w.substr(last.length())
					continue
		out.append(w)
	return " ".join(out)


## Сколько раз встречается каждое имя у людей игрока.
static func _twins() -> Dictionary:
	var out := {"": 0}
	if G.folk == null:
		return out
	for s: Squad in crews():
		for m: Dictionary in s.mates:
			var n := str(m.name).get_slice(" ", 0)
			out[n] = int(out.get(n, 0)) + 1
	return out


# --- прибыли


## Следующий номер. С 50 до 5000 заняты пришлыми: торговцы, моряки, прохожие.
static func _next(v: Dictionary) -> int:
	var i := int(v.get("num", 0))
	if i >= 50 and i < 5000:
		i = 5000
	v.num = i + 1
	return i


static func _fair(v: Dictionary) -> bool:
	return (Folk.STYLE.get(v.get("style", "wood"), Folk.STYLE.wood).skin as Color).r >= 0.85


## Лицо под номером i нужного пола. Не то вышло по номеру - берём соседнее зерно и запоминаем.
static func _cast(v: Dictionary, i: int, w: bool, old := false) -> int:
	var own := hash([v.id, i])
	var s := own
	var fair := _fair(v)
	while (s % 2 == 0) != w or fair and ((s / 17) % 5 == 4) != old:
		s += 1
	if s != own or old:
		(v.get_or_add("alias", {}) as Dictionary)[i] = [s, "", 0, old]
	return s


## Первые жители места: те, кто жил здесь ещё до игрока. Обоих полов поровну или почти поровну.
static func _more(v: Dictionary, n: int) -> void:
	var used := taken()
	for k in n:
		var both := _count(v)
		if (v.kin as Array).size() >= NAMED:
			var mob: Dictionary = v.get_or_add("mob", {"m": 0, "w": 0})
			var to := "m" if both.x <= both.y else "w"
			mob[to] = int(mob[to]) + 1
			continue
		var i := _next(v)
		var s := hash([v.id, i])
		var all := both.x + both.y
		var w := s % 2 == 0
		if all > 0 and (both.x == 0 or both.y * 1.0 / (all + 1) > 0.6):
			w = false
		elif all > 0 and (both.y == 0 or both.x * 1.0 / (all + 1) > 0.6):
			w = true
		var old := all > 4 and ((s / 17) % 5 == 4)
		s = _cast(v, i, w, old)
		var r := _by_seed(s, i)
		r.b = snappedf(G.sky.time - (OLD + 1.0 + 14.0 * _roll(s) if old else 14.0 + 40.0 * _roll(s)), 0.01)
		if w:
			for o: Dictionary in v.kin:
				if not o.w and not (v.kin as Array).any(func(x: Dictionary) -> bool: return x.w and int(x.f) == int(o.f)) and (s / 31) % 5 < 3:
					r.f = o.f  # семья
					break
		_unlike(r, used)
		(v.kin as Array).append(r)


static func _roll(s: int) -> float:
	return float((s / 53) % 1000) / 1000.0


static func _count(v: Dictionary) -> Vector2i:
	var out := Vector2i(int(v.get("mob", {}).get("m", 0)), int(v.get("mob", {}).get("w", 0)))
	for r: Dictionary in v.get("kin", []):
		if r.w:
			out.y += 1
		else:
			out.x += 1
	return out


## Убавилось числом: сперва безымянные, потом последние в списке, но не последний мужчина и не последняя женщина.
static func _fewer(v: Dictionary, n: int) -> void:
	var out := []
	for k in n:
		var both := _count(v)
		var mob: Dictionary = v.get("mob", {})
		if int(mob.get("m", 0)) + int(mob.get("w", 0)) > 0:
			var from := "m" if int(mob.m) > 0 and (both.x >= both.y or int(mob.w) == 0) else "w"
			mob[from] = int(mob[from]) - 1
			continue
		var list: Array = v.kin
		var at := list.size() - 1
		if list.size() > 2:
			for j in range(list.size() - 1, -1, -1):
				if (both.y if list[j].w else both.x) > 1 and int(list[j].i) != int(v.get("chief", -1)):
					at = j
					break
		out.append(list[at])
		list.remove_at(at)
	for r: Dictionary in out:
		_tell("убавили", v, r)
		_parted(v, r)


## Поднять число жителей до n: место, которое строится до прихода игрока, см. Ages.found.
static func found(v: Dictionary, n: int, kids := 0) -> void:
	v.pop = maxi(int(v.pop), n)
	of(v)
	var list: Array = v.get_or_add("kids", [])
	while list.size() < kids:
		var r := bear(v)
		r.b = snappedf(G.sky.time - GROWN * (0.1 + 0.8 * _roll(seed_of(v, int(r.i)))), 0.01)


## Родился ребёнок: фамилия от родителей, пол чаще тот, которого не хватает.
static func bear(v: Dictionary) -> Dictionary:
	var both := _count(v)
	var i := _next(v)
	var roll := _roll(hash([v.id, i, "sex"]))
	var s := _cast(v, i, roll < 0.5 + 0.3 * float(both.x - both.y) / maxf(1.0, both.x + both.y))
	var r := _by_seed(s, i)
	r.b = snappedf(Ages.now(), 0.01)
	var mums := of(v).filter(func(o: Dictionary) -> bool: return o.w and age(o) < WED)
	var dads := of(v).filter(func(o: Dictionary) -> bool: return not o.w)
	if not mums.is_empty():
		var mum: Dictionary = mums[(s / 13) % mums.size()]
		var own := dads.filter(func(o: Dictionary) -> bool: return int(o.f) == int(mum.f))
		r.f = mum.f if not own.is_empty() or dads.is_empty() else dads[(s / 17) % dads.size()].f
	_unlike(r, taken())
	(v.get_or_add("kids", []) as Array).append(r)
	_tell("родился", v, r)
	return r


## Человек пришёл жить: m - запись спутника, путника или сидельца. Свой возвращается под прежним номером. Возвращает номер.
static func enter(v: Dictionary, m: Dictionary) -> int:
	of(v)
	var from := str(m.get("village", v.id))
	var i := int(m.get("index", 0))
	var home: Dictionary = G.folk.villages.get(from, {})
	var r: Dictionary = m.get("who", {})
	m.erase("who")
	if r.is_empty():
		var s := seed_of(home if not home.is_empty() else {"id": from}, i)
		r = _by_seed(s, i)
		r.b = snappedf(Ages.now() - 14.0 - 40.0 * _roll(s), 0.01)
		_named(r, str(m.get("name", "")))
	if from != v.id or has(v, i):
		var a := _face(home, i)
		var was := root(home, i) if not home.is_empty() else [from, i]
		var s := seed_of(home if not home.is_empty() else {"id": from}, i)
		i = _next(v)
		(v.get_or_add("alias", {}) as Dictionary)[i] = [s, was[0], was[1], a.size() > 3 and bool(a[3])]
	r = r.duplicate()
	r.i = i
	r.erase("r")
	r.b = maxf(float(r.b), Ages.now() - OLD + 6.0) if not grey(v, i) else maxf(float(r.b), Ages.now() - LAST)
	(v.kin as Array).append(r)
	v.pop = size(v)
	_tell("пришёл", v, r)
	return i


## Разобрать готовое имя на имя и фамилию из таблиц.
static func _named(r: Dictionary, text: String) -> void:
	if text == "":
		return
	var first := text.get_slice(" ", 0)
	var a := (Folk.NAMES_F if r.w else Folk.NAMES_M).find(first)
	if a >= 0:
		r.a = a
	else:
		r.n = first
	var f := (SURS_F if r.w else SURS_M).find(text.get_slice(" ", 1)) if text.contains(" ") else -1
	if f >= 0:
		r.f = f


# --- выбыли


## Человек номер i ушёл отсюда живым: завербован, изгнан, сидит, переехал. Возвращает его запись. Смерть - это die.
static func leave(v: Dictionary, i: int) -> Dictionary:
	var r := rec(v, i)
	_tell("выбыл", v, r if not r.is_empty() else {"i": i, "b": Ages.now(), "nobody": true})
	return _out(v, i, r)


static func _out(v: Dictionary, i: int, r: Dictionary) -> Dictionary:
	if r.is_empty():
		# Безымянный: моряк, прохожий, сиделец. Убыл один такой же.
		r = _by_seed(seed_of(v, i), i)
		r.b = snappedf(Ages.now() - 14.0 - 40.0 * _roll(seed_of(v, i)), 0.01)
		var k := "w" if r.w else "m"
		var mob: Dictionary = v.get("mob", {})
		if int(mob.get(k, 0)) > 0:
			mob[k] = int(mob[k]) - 1
		else:
			for o: Dictionary in of(v):
				if bool(o.w) == bool(r.w) and int(o.i) != int(v.get("chief", -1)) and body(v, int(o.i)) == null:
					(v.kin as Array).erase(o)
					v.pop = size(v)
					_parted(v, o)
					break
		v.pop = size(v)
	elif (v.kin as Array).has(r):
		(v.kin as Array).erase(r)
		v.pop = size(v)
		_parted(v, r)
	else:
		(v.kids as Array).erase(r)
	return r


## То же, но с записью для дороги: ватага, стража, отряд. Сам человек ждёт, пока его заберут, см. Comings.parting.
static func take(v: Dictionary, i: int) -> Dictionary:
	var q := body(v, i)
	var m := {"village": v.id, "index": i, "name": q.pname if q else name_of(v, i), "role": "", "at": G.arr(q.global_position if q else v.p)}
	m.who = leave(v, i)
	if q:
		Comings.part(q)  # тело не пропадает: его заберёт ватага
	return m


## Умер или погиб: единственный путь к могиле. why - отчего: raid - набег на них, march - их поход, beast:вид, tree, age, player.
static func die(v: Dictionary, i: int, why := "") -> void:
	var r := rec(v, i)
	if r.is_empty() or is_child(v, i):
		return  # дети не гибнут, что бы ни случилось
	_mourn(v, r, why)
	_out(v, i, r)


static func is_child(v: Dictionary, i: int) -> bool:
	return (v.get("kids", []) as Array).any(func(r: Variant) -> bool: return r is Dictionary and int(r.i) == i)


static func _mourn(v: Dictionary, r: Dictionary, why: String) -> void:
	var q := r.duplicate()
	q.why = why
	_tell("умер", v, q)
	if G.folk:
		G.folk.graves.bury(v, r, why)


static func body(v: Dictionary, i: int) -> Person:
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and not (q as Person).dead and (q as Person).index == i and is_same((q as Person).village, v) and not (q as Person).is_queued_for_deletion():
			return q
	return null


## После ухода: старшего выберут снова, обиду семья помнит за него.
static func _parted(v: Dictionary, r: Dictionary) -> void:
	var i := int(r.i)
	if int(v.get("chief", -1)) == i:
		v.erase("chief")
	if G.folk == null:
		return
	if G.folk.elder.heads(v) and int(G.folk.elder.me.get("deputy", -1)) == i:
		G.folk.elder.me.deputy = Elder.chief(v)
	var list: Array = v.get("feuds", [])
	for f: Dictionary in list.duplicate():
		if int(f.get("i", -1)) != i:
			continue
		var own := (v.kin as Array).filter(func(o: Dictionary) -> bool: return int(o.f) == int(r.f))
		if own.is_empty() or list.any(func(o: Dictionary) -> bool: return int(o.i) == int(own[0].i)):
			list.erase(f)
		else:
			f.i = int(own[0].i)
			f.name = full(own[0])


## Кого зовут на опасное или дальнее дело: сперва мужчины, без старшего, стариков и тех, кто на виду. n - сколько нужно.
static func pick(v: Dictionary, n: int, seen := false) -> Array[int]:
	var boss := Elder.chief(v)
	var far: Array = G.folk.lumber.away(v).map(func(x: Variant) -> int: return int(x)) if v.has("cut") else []  # лесорубов дома нет: ни в поход, ни под чужой меч
	var list := of(v).filter(func(r: Dictionary) -> bool: return int(r.i) != boss and not int(r.i) in far and age(r) < OLD and (seen or body(v, int(r.i)) == null))
	var both := sexes(v)
	var out: Array[int] = []
	for w: bool in [false, true]:
		for r: Dictionary in list:
			if bool(r.w) == w and out.size() < n and (both.y if w else both.x) > 1:
				out.append(int(r.i))
				if w:
					both.y -= 1
				else:
					both.x -= 1
	return out


## Потери вдали: числом названо, а выбывают настоящие люди. Последних не добивают - без игрока мелкие стычки деревню не губят.
static func lose(v: Dictionary, n: int, floor_ := 4, why := "raid") -> int:
	var k := 0
	for i in pick(v, mini(n, int(v.pop) - floor_), true):
		var q := body(v, i)
		if q == null:
			die(v, i, why)
			k += 1
	return k


## Дома ли он и свободен: не в лесу с артелью и не занят на улице чужим делом. Кого не видно, тот в доме.
static func idle(v: Dictionary, i: int) -> bool:
	if v.has("cut") and i in G.folk.lumber.away(v):
		return false
	var q := body(v, i)
	return q == null or q.brain == null and not q.guest


## Люди в дорогу: кто стоит рядом - тех и забираем, остальных по списку, а кто в лесу или занят - последними. Не меньше одного мужчины и одной женщины в ватаге, если есть.
static func crowd(v: Dictionary, n: int) -> Array:
	var all := ids(v)
	var near: Array[int] = []
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and is_same((q as Person).village, v) and not (q as Person).guest and not (q as Person).kid and (q as Person).brain == null and (q as Person).index in all:
			near.append((q as Person).index)
	var boss := Elder.chief(v)
	var rest := all.filter(func(i: int) -> bool: return not i in near)
	all = near + rest.filter(func(i: int) -> bool: return idle(v, i)) + rest.filter(func(i: int) -> bool: return not idle(v, i))
	if boss in all and all.size() > n:
		all.erase(boss)
	var out := []
	for i: int in all.slice(0, n):
		out.append(take(v, i))
	return out


## Дети уходят с последними взрослыми.
static func bring(from: Dictionary, b: Dictionary) -> void:
	var list: Array = from.get("kids", [])
	if not list.is_empty():
		b.kids = list.map(func(r: Dictionary) -> Dictionary: return {"village": from.id, "index": int(r.i), "who": r})
		from.kids = []


static func settle_kids(v: Dictionary, list: Array) -> void:
	for m: Dictionary in list:
		var b := float(m.who.b)
		enter(v, m)
		var r: Dictionary = (v.kin as Array).pop_back()
		r.b = b
		v.pop = size(v)
		(v.get_or_add("kids", []) as Array).append(r)


## Место опустело.
static func clear(v: Dictionary) -> void:
	v.kin = []
	v.kids = []
	v.pop = 0
	for k: String in ["mob", "alone", "taken", "chief", "cradle", "moved"]:
		v.erase(k)


# --- дни идут


## Раз в игровой час: дети растут, старики уходят, рождаются новые. Вдали - теми же шагами по часам деревни, см. Ages.step.
static func live(v: Dictionary, dt: float) -> void:
	v.age = float(v.get("age", 0.0)) + dt
	if float(v.age) < 0.04:
		return
	dt = v.age
	v.age = 0.0
	of(v)
	var here: bool = G.folk._live.has(v.id) and Ages.clock < 0.0
	_grow_up(v, here)
	_wither(v, dt, here)
	if int(v.pop) < 1:
		if not Fate.holds(v):
			Fate.desert(v, Ages.now())
		return
	_births(v, dt, here)
	Layout.thrive(v, dt)
	_alone(v, here)
	if not Fate.holds(v):
		_guests(v, dt)


static func _grow_up(v: Dictionary, here: bool) -> void:
	for r: Dictionary in (v.get_or_add("kids", []) as Array).duplicate():
		var q := body(v, int(r.i)) if here else null
		if age(r) < GROWN:
			if q and q.kid:
				q.grow(stage(r))
			continue
		if q and not Rim.hidden(q.global_position):
			q.grow(1.0)
			continue  # на глазах из подростка взрослым не становятся: подождёт, пока отвернутся
		(v.kids as Array).erase(r)
		_tell("подрос", v, r)
		if (v.kin as Array).size() >= NAMED:
			var mob: Dictionary = v.get_or_add("mob", {"m": 0, "w": 0})
			mob["w" if r.w else "m"] = int(mob["w" if r.w else "m"]) + 1
		else:
			(v.kin as Array).append(r)
		v.pop = size(v)
		if not here:
			continue
		# Подрос на том же месте, где бегал.
		var at := q.global_position if q else Vector3.INF
		if q:
			q._drop_steps()
			G.folk.people.erase(q)
			q.queue_free()
		G.folk._people(v)
		q = body(v, int(r.i))
		if q and at != Vector3.INF:
			q.global_position = at
			q.reset_physics_interpolation()
		G.say((Lang.t("%s: %s выросла и берётся за дело") if r.w else Lang.t("%s: %s вырос и берётся за дело")) % [v.name, full(r)], "ok")


## Старики умирают своей смертью, ночью и не на глазах.
static func _wither(v: Dictionary, dt: float, here: bool) -> void:
	for r: Dictionary in (v.kin as Array).duplicate():
		var i := int(r.i)
		var y := age(r)
		if y > OLD and not grey(v, i):
			(v.get_or_add("alias", {}) as Dictionary)[i] = [seed_of(v, i)] + root(v, i) + [true]
		if y < LAST + SPAN * _roll(seed_of(v, i) / 3):
			continue
		var q := body(v, i) if here else null
		if q and (q.brain != null or q.state != "sleep" and not Creature.unseen(q)):
			continue
		G.folk.graves.fresh = {}
		die(v, i, "age")
		if q:
			# Утром его вынесут и проводят, см. Farewell.
			G.folk.farewell.fall(q, G.folk.graves.fresh, true)
			q.dead = true
			G.folk.people.erase(q)
			q.queue_free()
		elif here and v.get("seen", false):
			G.say((Lang.t("%s: %s дожила свой век, её проводили всей деревней") if r.w else Lang.t("%s: %s дожил свой век, его проводили всей деревней")) % [v.name, full(r)])
	var mob: Dictionary = v.get("mob", {})
	if not mob.is_empty():
		mob.d = float(mob.get("d", 0.0)) + dt * (int(mob.m) + int(mob.w)) / 100.0
		while float(mob.d) >= 1.0:
			mob.d = float(mob.d) - 1.0
			var k := "m" if int(mob.m) >= int(mob.w) else "w"
			if int(mob[k]) < 1:
				continue
			_mourn(v, _elder_of(v, k == "w"), "age")
			mob[k] = int(mob[k]) - 1
		v.pop = size(v)


## Старик из большинства города, которого поимённо не вели: имя и годы ему дают на кресте.
static func _elder_of(v: Dictionary, w: bool) -> Dictionary:
	var s := absi(hash([v.id, int(v.mob.m), int(v.mob.w), int(Ages.now() * 10.0)])) / 2 * 2 + int(not w)
	var r := _by_seed(s, -1)
	r.b = snappedf(Ages.now() - LAST - SPAN * 0.5 * _roll(s / 3), 0.01)
	return r


## Сколько ещё человек уместится под крышами.
static func room(v: Dictionary) -> int:
	return mini(G.folk.homes(v) * 3, Folk.crowd(v)) - int(v.pop) - (v.get("kids", []) as Array).size()


## Дети: нужны мужчина и женщина, еда и место в домах.
static func _births(v: Dictionary, dt: float, here: bool) -> void:
	var mums := int(v.get("mob", {}).get("w", 0)) * 0.6
	var dads := int(v.get("mob", {}).get("m", 0))
	for r: Dictionary in v.kin:
		if r.w and age(r) < WED:
			mums += 1.0
		elif not r.w and age(r) < LAST:
			dads += 1
	var free := room(v)
	if mums < 1.0 or dads < 1 or free < 1 or Larder.hungry(v) or v.has("ebb"):
		return
	v.cradle = float(v.get("cradle", 0.0)) + dt * RATE * minf(mums, dads * 2.0) * (0.7 + 0.1 * mini(free, 8))
	while float(v.cradle) > 0.9 and free > 0:
		v.cradle = maxf(0.0, float(v.cradle) - 0.9)
		free -= 1
		var r := bear(v)
		if here:
			G.say((Lang.t("%s: родилась девочка, %s") if r.w else Lang.t("%s: родился мальчик, %s")) % [v.name, full(r)], "ok")
			G.folk._people(v)


## Остались одни мужчины или одни женщины: детей не будет. Сперва ждут, потом зовут к себе от соседей, а не вышло - уходят сами.
static func _alone(v: Dictionary, here: bool) -> void:
	if not lonely(v) or v.has("ebb"):
		if v.has("alone") and not lonely(v):
			v.erase("alone")
			if v.get("seen", false) and here:
				G.say(Lang.t("%s: снова есть кому растить детей") % v.name, "ok")
		return
	var none := sexes(v).y == 0  # женщин нет
	if not v.has("alone"):
		v.alone = {"t": Ages.now(), "me": guilty(v, none), "next": Ages.now() + ALONE}
		if v.get("seen", false) and Fate.near(v, 420.0):
			G.say(((Lang.t("%s: остались одни мужчины. Детей не будет, деревня опустеет") if none else Lang.t("%s: остались одни женщины. Детей не будет, деревня опустеет"))) % v.name, "bad")
		return
	# Подрастает кто-то нужный - ждут.
	if (v.kids as Array).any(func(r: Dictionary) -> bool: return bool(r.w) == none) or str(v.id).begins_with("n") and int(v.pop) < 2 and not v.alone.me:
		return
	var a: Dictionary = v.alone
	if Ages.now() > float(a.next):
		a.next = Ages.now() + 1.5
		# К тому, у кого людей увели, родниться идут неохотно.
		if not a.me or not a.has("tried") and _roll(hash([v.id, int(v.get("num", 0)), "wed"])) < 0.3:
			var w := _mate_for(v, none)
			if not w.is_empty():
				var who: Dictionary = of(w).filter(func(r: Dictionary) -> bool: return bool(r.w) == none and age(r) < WED * 0.8 and int(r.i) != Elder.chief(w))[0]
				move(w, v, [int(who.i)], Lang.t("Иду жить в деревню %s: звали") % v.name)
				a.next = Ages.now() + 4.0
		a.tried = true
	if Ages.now() - float(a.t) > LEAVE and not _coming(v):
		Fate.wane(v, "alone", Ages.now())


## Идёт ли сюда кто-нибудь жить.
static func _coming(v: Dictionary) -> bool:
	return G.folk.exodus.bands.any(func(b: Dictionary) -> bool: return b.to == v.id)


## Сосед, у которого есть кого отпустить.
static func _mate_for(v: Dictionary, w: bool) -> Dictionary:
	for o in G.folk.around(v.p, 2, true):
		if o.id == v.id or not o.get("ready", false) or Fate.holds(o) or o.get("wild", false) != v.get("wild", false) or int(o.pop) < 5 or G.folk.war.at_war(v, o):
			continue
		var both := sexes(o)
		if (both.y if w else both.x) > 1 and of(o).any(func(r: Dictionary) -> bool: return bool(r.w) == w and age(r) < WED * 0.8 and int(r.i) != Elder.chief(o)) and Exodus._dry(v.p, o.p):
			return o
	return {}


## Редкие переселенцы: из тесной деревни пара уходит туда, где дома пустуют.
static func _guests(v: Dictionary, dt: float) -> void:
	if room(v) < 4 or v.has("alone") or v.get("wild", false):
		return
	v.moved = float(v.get("moved", 0.0)) + dt / 6.0
	if float(v.moved) < 1.0:
		return
	v.moved = 0.0
	for o in G.folk.around(v.p, 2, true):
		if o.id == v.id or not o.get("ready", false) or Fate.holds(o) or o.get("wild", false) or int(o.pop) < 8 or room(o) > 1 or G.folk.war.at_war(v, o) or not Exodus._dry(v.p, o.p):
			continue
		var pair: Array[int] = []
		for w: bool in [false, true]:
			for r: Dictionary in of(o):
				if bool(r.w) == w and age(r) < WED * 0.7 and int(r.i) != Elder.chief(o):
					pair.append(int(r.i))
					break
		if pair.size() == 2:
			move(o, v, pair, Lang.t("Переезжаем в деревню %s: там дома пустуют") % v.name)
		return


## Переселить людей. При игроке идут по дороге, вдали просто приходят.
static func move(from: Dictionary, to: Dictionary, who: Array, why: String) -> void:
	if Ages.clock < 0.0 and (Fate.near(from, 260.0) or Fate.near(to, 260.0)):
		var men := who.map(func(i: int) -> Dictionary: return take(from, i))
		var b := G.folk.exodus.depart(men, (from.fire as Vector3) + Vector3(4, 0, 4), "free")
		b.t = 0.0
		b.to = to.id
		b.way = [G.arr(to.p)]
		b.why = why
		b.erase("by")
		return
	for i: int in who:
		enter(to, take(from, i))


# --- дела


## Кто чем занят. Дело держится за человеком, а если без торговца, охотника или мастера не остаётся никого, его берёт лишний.
static func duties(v: Dictionary) -> void:
	var list := CAMP if v.has("folks") and (v.done as Array).size() <= 7 else ROLES
	var all := of(v)
	var need := {}
	for k in mini(all.size(), list.size()):
		need[list[k]] = int(need.get(list[k], 0)) + 1
	var spare := []
	var fresh := []
	for r: Dictionary in all:
		var own := str(r.get("r", ""))
		if own != "" and int(need.get(own, 0)) > 0:
			need[own] = int(need[own]) - 1
		elif own == "" or not own in list:
			fresh.append(r)
		else:
			spare.append(r)
	var gaps: Array[String] = []
	for k in mini(all.size(), list.size()):
		if int(need[list[k]]) > 0:
			need[list[k]] = int(need[list[k]]) - 1
			gaps.append(list[k])
	for r: Dictionary in fresh:
		_assign(v, r, gaps.pop_front() if not gaps.is_empty() else list[int(r.i) % list.size()])
	for k in gaps:
		if not spare.is_empty():
			_assign(v, spare.pop_back(), k)


static func _assign(v: Dictionary, r: Dictionary, role: String) -> void:
	r.r = role
	var q := body(v, int(r.i))
	if q and not q.guest:
		q.role = role
		q.job = G.folk._job(v, role, int(r.i))


# --- игрок уводит и приводит


## Скольких игрок увёл отсюда за последнее время.
static func lost(v: Dictionary) -> int:
	var list: Array = v.get("taken", [])
	return list.filter(func(q: Array) -> bool: return Ages.now() - float(q[0]) < MEMORY).size()


## Виноват ли игрок, что людей этого пола не осталось.
static func guilty(v: Dictionary, w: bool) -> bool:
	return (v.get("taken", []) as Array).any(func(q: Array) -> bool: return bool(q[1]) == w and Ages.now() - float(q[0]) < MEMORY * 2.0)


## Во что деревне встанет уход этого человека: {k - на сколько упадёт имя, warn - о чём предупредить, bye - что скажут, hard - не оправится}.
static func toll(v: Dictionary, i: int) -> Dictionary:
	var r := rec(v, i)
	var w := bool(r.w) if not r.is_empty() else woman(v, i)
	var both := sexes(v)
	var out := {"k": 0, "warn": "", "bye": "", "hard": false}
	var n := lost(v) + 1
	var part := float(n) / maxf(1.0, int(v.pop) + n - 1)
	if int(v.pop) > 4:
		duties(v)
		var own := str(r.get("r", ""))
		var peers := of(v).filter(func(o: Dictionary) -> bool: return str(o.get("r", "")) == own)
		if peers.size() == 1 and (own == "hunter" or own in CRAFT):
			out.k += 3
			out.warn = Lang.t("Останутся без охотника") if own == "hunter" else Lang.t("Останутся без мастера")
			out.bye = Lang.t("Кто ж теперь зверя добудет?") if own == "hunter" else Lang.t("Кто ж теперь мастерить будет?")
	if part > 0.25 and n > 1:
		out.k += 3 + roundi((part - 0.25) * 24.0)
		out.warn = Lang.t("Людей и так мало осталось")
		out.bye = Lang.t("Кто ж теперь пахать будет?")
		if part > 0.45 or int(v.pop) < 5:
			out.hard = true
			out.warn = Lang.t("Увести - деревня не оправится")
	if (both.y if w else both.x) == 1 and (both.x if w else both.y) > 0:
		out.k += 12
		out.hard = true
		out.warn = Lang.t("Останутся одни мужчины") if w else Lang.t("Останутся одни женщины")
		out.bye = Lang.t("Одни мужики остались. Не жить нам теперь, а доживать") if w else Lang.t("Одни женщины остались. Не жить нам теперь, а доживать")
	return out


## Игрок увёл человека: имя падает, если деревне без него худо.
static func hired(v: Dictionary, m: Dictionary, q: Person) -> void:
	var t := toll(v, int(m.index))
	m.who = leave(v, int(m.index))
	(v.get_or_add("taken", []) as Array).append([snappedf(G.sky.time, 0.01), bool(m.who.w), int(m.index)])
	if int(t.k) < 1:
		return
	m.toll = int(t.k)
	v.rep = int(v.rep) - int(t.k)
	var by: Person = null
	for o: Variant in G.folk.people:
		if is_instance_valid(o) and o != q and is_same((o as Person).village, v) and not (o as Person).guest and not (o as Person).kid and (o as Person).state != "sleep" and (o as Person).global_position.distance_to(G.player.global_position) < 30.0:
			by = o
			break
	if by:
		by.wave()
		G.snd.say(by, "no")
	G.say("%s: %s" % [by.pname if by else str(v.name), t.bye], "bad")


## Человек из отряда игрока остаётся здесь: вернулся свой или пришёл новый. Имя растёт, а если с ним деревня спасена - намного.
static func back(v: Dictionary, m: Dictionary) -> int:
	if m.get("press", false):
		m.erase("press")
		if room(v) < 1:
			return int(m.index)  # осесть негде: пойдёт искать другое место
	var was := lonely(v)
	var home: bool = m.get("village", "") == v.id
	var i := int(m.get("index", -1))
	var k := 0
	if home:
		var list: Array = v.get("taken", [])
		for q: Array in list.duplicate():
			if int(q[2]) == i:
				list.erase(q)
		k = int(m.get("toll", 0)) / 2
	else:
		k = 3
	m.erase("toll")
	i = enter(v, m)
	if was and not lonely(v):
		k += 9
		G.say(Lang.t("%s: спасибо, что привёл. Теперь заживём!") % v.name, "ok")
	if k > 0:
		v.rep = maxi(int(v.rep), mini(100, int(v.rep) + k))
	return i


## Деревня опустела. По вине игрока - слух идёт по соседям, и отряду там рады меньше.
static func blame(v: Dictionary, why: String) -> void:
	if not v.get("alone", {}).get("me", false) and not (why == "alone" and (guilty(v, true) or guilty(v, false))):
		return
	var g := G.folk.gossip
	var id := g._note(v, "drain", 26, false, false)
	var a: Dictionary = {}
	for q: Dictionary in g.acts:
		if q.id == id:
			a = q
	var to := Fate.haven(v)
	if not a.is_empty() and not to.is_empty():
		g.hear(to, a, 1.0, v.name)


# --- прежние сохранения


## Записи до 1.5.0: состав собираем из числа жителей и нынешних номеров один раз, люди остаются теми же, у всех теперь фамилии.
static func upgrade(d: Dictionary) -> void:
	if d.has("_kin"):
		return
	var gone := {}  # деревня -> номера тех, кто давно не здесь
	var men: Array = []
	for k: String in d:
		if k.begins_with("_"):
			_people_in(d[k], men)
	for k: String in d:
		if not k.begins_with("_"):
			for c: Dictionary in d[k].get("convicts", []):
				if c.has("name"):
					c.village = c.get("from", k)
					men.append(c)
				(gone.get_or_add(c.get("from", k), {}) as Dictionary)[int(c.index)] = true
	for m: Dictionary in men:
		if m.has("at"):  # в отряде или в дороге; у должника и ответчика места нет - они дома
			(gone.get_or_add(str(m.village), {}) as Dictionary)[int(m.index)] = true
	var used := {}
	for k: String in d:
		if not k.begins_with("_"):
			_old_village(d[k], gone.get(k, {}), used)
	var told := {}  # прежняя подпись -> новая
	var names := {}
	for m: Dictionary in men:
		var id := "%s:%d:%s" % [m.village, int(m.index), m.name]
		if not names.has(id):
			var v: Dictionary = d.get(m.village, {"id": m.village})
			var own := (v.get("kin", []) as Array).filter(func(o: Dictionary) -> bool: return int(o.i) == int(m.index))
			if not own.is_empty() and full(own[0]).begins_with(str(m.name) + " "):
				names[id] = full(own[0])
				continue
			var r := _by_seed(seed_of(v, int(m.index)), int(m.index), LEGACY)
			_named(r, str(m.name))
			for x in SURS_M.size():
				if not used.has(full(r)):
					break
				r.f = (int(r.f) + 1) % SURS_M.size()
			used[full(r)] = true
			names[id] = full(r)
			told["%s:%s:%s" % [m.village, m.index, m.name]] = "%s:%s:%s" % [m.village, m.index, names[id]]
			told["%s %s %s" % [m.village, m.index, m.name]] = "%s %s %s" % [m.village, m.index, names[id]]
	for m: Dictionary in men:
		var id := "%s:%d:%s" % [m.village, int(m.index), m.name]
		if names.has(id):
			m.name = names[id]
	for k: String in d:
		if k.begins_with("_"):
			_retell(d[k], told)


## Все записи людей внутри: у каждой есть деревня, номер и имя.
static func _people_in(d: Variant, out: Array) -> void:
	if d is Array:
		for q: Variant in d:
			if q is Array or q is Dictionary:
				_people_in(q, out)
	elif d is Dictionary:
		if d.has("village") and d.has("index") and d.get("name") is String and str(d.village) != "":
			if not out.any(func(o: Dictionary) -> bool: return is_same(o, d)):
				out.append(d)
		for k: Variant in d:
			if d[k] is Array or d[k] is Dictionary:
				_people_in(d[k], out)


## Подписи людей внутри других записей: дела суда, кто где спит, кто с кем в паре.
static func _retell(d: Variant, told: Dictionary) -> void:
	if d is Array:
		for i in (d as Array).size():
			if d[i] is String and told.has(d[i]):
				d[i] = told[d[i]]
			elif d[i] is Array or d[i] is Dictionary:
				_retell(d[i], told)
	elif d is Dictionary:
		for k: Variant in (d as Dictionary).keys():
			if d[k] is String and told.has(d[k]):
				d[k] = told[d[k]]
			elif d[k] is Array or d[k] is Dictionary:
				_retell(d[k], told)
			if k is String and told.has(k):
				d[told[k]] = d[k]
				(d as Dictionary).erase(k)


static func _old_village(v: Dictionary, gone: Dictionary, used: Dictionary) -> void:
	if v.has("kin"):
		return
	var pop := int(v.get("pop", 0))
	var folks: Array = v.get("folks", [])
	v.kin = []
	var i := 0
	while (v.kin as Array).size() < mini(pop, NAMED):
		if not gone.has(i):
			var known: Dictionary = folks[i] if i < folks.size() else {}
			if not known.is_empty():
				(v.get_or_add("alias", {}) as Dictionary)[i] = [hash([str(known.village), int(known.index)]), str(known.village), int(known.index), false]
			var s := seed_of(v, i)
			var r := _by_seed(s, i, LEGACY)
			var old := _fair(v) and (s / 17) % 5 == 4
			r.b = snappedf(G.sky.time - (OLD + 1.0 + 14.0 * _roll(s) if old else 14.0 + 40.0 * _roll(s)), 0.01)
			if not known.is_empty():
				_named(r, str(known.name))
			for x in SURS_M.size():
				if not used.has(full(r)):
					break
				r.f = (int(r.f) + 1) % SURS_M.size()
			used[full(r)] = true
			(v.kin as Array).append(r)
		i += 1
	var rest := pop - (v.kin as Array).size()
	if rest > 0:
		v.mob = {"m": rest / 2, "w": rest - rest / 2}
	for g: int in gone:
		if g < 50:
			i = maxi(i, g + 1)
	v.num = i
	if v.has("chief") and not (v.kin as Array).any(func(r: Dictionary) -> bool: return int(r.i) == int(v.chief)):
		v.erase("chief")
	var kids := []
	for b: Variant in v.get("kids", []):
		if b is Dictionary:
			kids.append(b)
			continue
		var k := _next(v)
		(v.get_or_add("alias", {}) as Dictionary)[k] = [hash([v.id, 100 + int(float(b) * 10.0) % 1000]), "", 0, false]
		var r := _by_seed(seed_of(v, k), k, LEGACY)
		r.b = float(b)
		if not (v.kin as Array).is_empty():
			r.f = v.kin[k % (v.kin as Array).size()].f
		_unlike(r, used)
		kids.append(r)
	v.kids = kids
