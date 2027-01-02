class_name Aide
## «В помощь»: человек работает на том же деле, что и тот, кому помогает, и переходит вслед за ним. Тяжёлое берут вдвоём: валят одно
## дерево, тешут на одних козлах, несут один шпангоут, бьют одного зверя; иначе подносит материал и берёт соседнюю деталь.
## У помощника в m.aid - чей он (Court.key).


## Кому он помогает. Пусто - никому: того уже нет в отряде, и помощник снова берёт дела по очереди.
static func boss(a: Agenda, m: Dictionary) -> Dictionary:
	var k := str(m.get("aid", ""))
	if k == "":
		return {}
	for o: Dictionary in a.s.mates:
		if Court.key(o) == k:
			return o
	m.erase("aid")
	a.ver += 1
	return {}


## Назначить. Пусто - вышло, иначе почему нельзя.
static func put(a: Agenda, m: Dictionary, to: Dictionary) -> String:
	var o := to
	while not o.is_empty():
		if is_same(o, m):
			return Lang.t("%s сам ему помогает: по кругу нельзя") % Agenda.short(to) if not is_same(to, m) else Lang.t("Сам себе не помощник")
		o = boss(a, o)
	a.loose(m)
	m.aid = Court.key(to)
	if to.has("off"):
		_after(a, m, to)
	else:
		m.erase("off")
		var e := _deed(a, to)
		if not e.is_empty() and not e.job in Agenda.FIXED:
			a._put(m, e)  # к нему сразу, пока он при том же деле
		elif str(m.job) in Agenda.REST:
			a._base(m)
		a._call(m)
	a.ver += 1
	return ""


static func release(a: Agenda, m: Dictionary) -> void:
	m.erase("aid")
	a._call(m)
	a.ver += 1


static func helpers(a: Agenda, m: Dictionary) -> Array:
	var k := Court.key(m)
	return a.s.mates.filter(func(o: Dictionary) -> bool: return str(o.get("aid", "")) == k)


## «помогает Егору». Пусто - никому.
static func word(a: Agenda, m: Dictionary) -> String:
	var o := boss(a, m)
	return Lang.t("помогает %s") % to_whom(Agenda.short(o)) if not o.is_empty() else ""


## Имя в дательном падеже: по-русски «Егору», на других языках как есть.
static func to_whom(name: String) -> String:
	if Lang.code != "ru" or name.length() < 2:
		return name
	var stem := name.left(-1)
	match name.right(1):
		"а":
			return stem + "е"
		"я":
			return stem + ("и" if stem.ends_with("и") else "е")
		"й", "ь":
			return stem + ("и" if name.ends_with("овь") else "ю")
		"о", "е", "ё", "и", "у", "ы", "э", "ю":
			return name
	return name + "у"


## Тот, кому помогают, ушёл с игроком или встал на пост - помощник за ним; взялся за дело - и он.
static func tick(a: Agenda) -> void:
	for m: Dictionary in a.s.mates:
		var o := boss(a, m)
		if o.is_empty() or a._gone(m) or a._gone(o) or Rowers.of(a.s, m) != null:
			continue
		if o.has("off") and (not m.has("off") or str(m.job) != str(o.job)) and str(o.job) in Agenda.REST and str(o.job) != "cutter":
			_after(a, m, o)
		elif not o.has("off") and (m.has("off") or str(m.job) == "stay" and not str(o.job) in Agenda.REST):
			m.erase("off")
			var e := _deed(a, o)
			if e.is_empty():
				a._base(m)
			else:
				a._put(m, e)


static func _after(a: Agenda, m: Dictionary, o: Dictionary) -> void:
	m.off = true
	m.job = o.job
	if o.has("post"):
		m.post = (o.post as Array).duplicate()
	var q := a.s.person(m)
	if q and not a.s._aboard(q):
		if m.job == "follow":
			a.s._hail(q)
		else:
			a.s._free(q)


static func _deed(a: Agenda, o: Dictionary) -> Dictionary:
	if str(o.job) in Agenda.REST:
		return {}
	var e := a.by_id(int(o.get("affair", 0)))
	return e if not e.is_empty() and o in a.men(e) else a.of(a.kind(str(o.job)))


## Дело помощнику. null - тот, кому помогают, сейчас без дела: помощник берёт из общей очереди.
static func work(a: Agenda, q: Person, m: Dictionary, o: Dictionary) -> Variant:
	var e := _deed(a, o)
	if e.is_empty() or e.job in Agenda.FIXED or e.get("hold", false):
		return null
	var was := str(m.job)
	m.job = a._now(e)
	m.affair = int(e.id)
	var r := _pair(a, q, a.s.person(o), e)
	if r.is_empty():
		r = a.attempt(e, q, m)
	if not r.is_empty():
		return r
	if not e in a.list:
		m.job = was
		return null  # дело кончилось, пока спрашивали
	# Вдвоём там сейчас не развернуться: ждёт при нём.
	var p := a.s.person(o)
	if p and G.flat(p.global_position - q.global_position).length() > 9.0:
		return [{"go": p.global_position, "r": 4.0, "do": "wait", "t": 1.0, "face": p.global_position, "carry": "", "wait": 40.0, "fn": Callable()}]
	return []


## Взяться вместе за то, что он сейчас делает.
static func _pair(a: Agenda, q: Person, p: Person, e: Dictionary) -> Array:
	if p == null or p._steps.is_empty():
		return []
	var s := a.s
	var st: Dictionary = p._steps[0]
	if st.has("track") and is_instance_valid(st.track) and st.track is Creature and not (st.track as Creature).dead:
		return [_shot(q, st.track)]
	if st.do == "chop":
		var it := _tree(st.face)
		if not it.is_empty():
			return [_chop(q, it, st.go)]
	if e.job in ["ship", "timber"]:
		var j := a.bench_of(p)
		if not j.is_empty():
			var r := a.bench(q, func(o: Dictionary) -> bool: return is_same(o, j))
			if not r.is_empty():
				return r
		if e.job == "ship":
			var near := s.yard._stack(q)
			return near if not near.is_empty() else a.stage_work(q)
	return []


## Второй выстрел по тому же зверю.
static func _shot(q: Person, prey: Creature) -> Dictionary:
	var i := prey.get_instance_id()
	var at := prey.global_position
	return {"go": at, "track": prey, "r": 12.0, "do": "aim", "t": 1.5, "face": at, "carry": "", "fn": func() -> void:
		var it := instance_from_id(i) as Creature
		if it and not it.dead:
			var from := q.global_position + Vector3(0, 1.4, 0)
			var to := it.global_position + Vector3(0, it.height() * 0.5, 0) - from
			Shot.fire(from + to.normalized() * 0.6, to.normalized() * 30.0, "arrow", 0.0, q)
			G.snd.at("bow", from)
			it.hurt(60.0, from, q)}


static func _tree(at: Vector3) -> Dictionary:
	var c := Flora.cell(at)
	for it: Dictionary in G.flora._near[c].items if G.flora._near.has(c) else []:
		if (it.p as Vector3).distance_to(at) < 0.3 and not G.flora.gone.has(it.id):
			return it
	return {}


## Второй топор с другой стороны: дерево падает вдвое скорее, а брёвна уносит тот, кто его начал.
static func _chop(q: Person, it: Dictionary, from: Vector3) -> Dictionary:
	var p: Vector3 = it.p
	var side := ((p - from) * Vector3(1, 0, 1)).normalized()
	return {"go": p + side * 0.9, "r": 1.4, "do": "chop", "t": 45.0, "face": p, "carry": "", "each": func() -> bool:
		return G.flora.gone.has(it.id) or not G.flora._near.has(Flora.cell(p)) or G.flora.chop(it, q.global_position, 2.4) <= 0.0, "fn": Callable()}
