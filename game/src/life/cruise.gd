class_name Cruise
extends RefCounted
## Ход одной командой: «вниз по течению», «идти на север», «вдоль берега». Приказ отдают раз, дальше отряд в шлюпке или команда судна
## ведут сами. Куда идти, считает Course, а здесь помнят приказ, просят следующий кусок заранее, пока прежний ещё не пройден, и в конце
## встают на рейд до нового приказа. Шлюпку по этим точкам гребут Rowers, судно держит на них steer. У каждой шлюпки и судна ход свой.

const AHEAD := 2  # кусков: тот, по которому идут, и следующий
const BEAT := 0.5  # с: чаще о дороге не думают
const LOOK := 3.0  # с: так часто смотрят, не встал ли кто на пути
const LEFT := 90.0  # м: отстал игрок дальше - без него не уходят, вдали у людей и тел нет
const KNOWN := 3000.0  # м: о деревнях дальше этого не вспоминают
const TRIES := 3  # столько раз ищут, как обойти место, где застряли
const REACH := 700.0  # м: дальше берега не видно
const WAKE := 60.0  # с: столько после загрузки ждут, пока все встанут по местам

static var maker: Callable = Course.leg  # кто считает куски; проверки подставляют своё

var s: Squad
var crew: Rowers = null  # чья шлюпка; пусто - судно команды
var what: Dictionary = {}  # приказ: {k, yaw, side}; пусто - хода нет
var way: Array = []  # точки впереди; у шлюпки это тот же список, что Rowers._way
var done := ""  # чем кончится way; пусто - дальше будет ещё кусок
var holds := false  # судно стоит, пока впереди достраивается берег, см. Voyage.holds

var _legs: Array = []  # из каких кусков сложена way: {n - точек, keep - память хода до него}
var _keep := {}  # память хода после последнего куска
var _home := ""  # к какой деревне пришли
var _job := {}  # что сейчас считает рабочий поток
var _under := false  # уже идут
var _from := Vector3.INF  # откуда идут к первой точке
var _most := 1.0  # сколько парусов велел нести игрок
var _creeps := false  # рядом берег, который ещё строится: самым малым
var _shut: Array = []  # где корпус уже не прошёл
var _tries := 0
var _held := Vector3.INF  # где застряли в прошлый раз
var _coast := ""  # что стояло у воды, когда меряли дорогу
var _waits := -1
var _wake := 0.0
var _t := 0.0
var _look_t := 0.0


func _init(squad: Squad, rowers: Rowers = null) -> void:
	s = squad
	crew = rowers


func on() -> bool:
	return not what.is_empty()


func hull() -> Vehicle:
	var v: Variant = crew.v if crew else s.vessel
	return v if is_instance_valid(v) else null


func _voice() -> String:
	return s.word() if crew or s.mates.is_empty() else Voyage._voice(s)


# --- приказ


## Почему сейчас не пойти. Пусто - можно.
func _refuse() -> String:
	if crew:
		if hull() == null or crew.men.is_empty():
			return Lang.t("Сначала посади людей в шлюпку")
		if crew.v.rows.is_empty():
			return Lang.t("Вёсел на шлюпке нет: грести нечем")
		if not crew.rowed():
			return Lang.t("За вёслами никого: посади туда людей")
	else:
		var no := s.deaf("go")
		if no == "":
			no = G.folk.parcel.warn(s.vessel)
		if no == "":
			no = G.folk.refit.warn(s.vessel)
		if no == "":
			no = s.unready()
		if no != "":
			return no
		if not _manned():
			return Lang.t("Нужен рулевой: поставь человека к штурвалу")
		if G.folk.fleet.line and G.folk.fleet.lead() != s:
			return Lang.t("Идём строем: приказывай флагману, «%s»") % G.folk.fleet.title(G.folk.fleet.lead())
	return "" if _near(hull()) else Lang.t("Сначала вернись к нам: без тебя не пойдём")


## Править есть кому и без игрока.
func _manned() -> bool:
	return s.mates.any(func(m: Dictionary) -> bool: return m.role == "helm" and not m.has("held"))


static func _near(v: Vehicle) -> bool:
	var p := G.player
	return p.vehicle == v or p.deck == v or G.flat(p.global_position - v.global_position).length() < LEFT


## Отдать приказ: k - как у Course, yaw - сторона света для way, side - с какого борта держать берег для along. Ответ отряда.
func order(k: String, yaw := 0.0, side := "") -> String:
	var no := _refuse()
	if no != "":
		return no
	if k == "along":
		yaw = beside(hull().global_position, side == "left")
		if yaw == INF:
			return Lang.t("Берега не видно")
	# Прежний путь кончился, что бы это ни было.
	if crew:
		crew.rest()
	else:
		G.folk.elder.voyage.ordered(s, "course")
	what = {"k": k, "yaw": yaw, "side": side}
	return Lang.t("Есть! %s") % note()


## Что велено, одной строкой: и ответ, и надпись над кнопками.
func note() -> String:
	match what.get("k", ""):
		"up": return Lang.t("Идём вверх по течению")
		"down": return Lang.t("Идём вниз по течению")
		"town": return Lang.t("Идём до ближайшего поселения")
		"way": return Lang.t("Идём на %s") % TalkScreen.side(Vector3(-sin(what.yaw), 0, -cos(what.yaw)))
		"land": return Lang.t("Идём до земли")
		"port": return Lang.t("Идём до порта")
		"along": return Lang.t("Идём вдоль берега, берег слева") if what.side == "left" else Lang.t("Идём вдоль берега, берег справа")
	return ""


## «Отставить»: судно ложится в дрейф, в шлюпке сушат вёсла.
func halt() -> String:
	if crew:
		crew.rest()
	else:
		s.go = false
	drop()
	return Lang.t("Есть! Ход отставлен")


## Приказ судну о другом. Про ход и курс - этот кончился, про паруса - несут, сколько велено. Дальний ход ему не мешает: он только
## торопит дни.
func ordered(w: String) -> void:
	if not on():
		return
	match w:
		"full": _most = 1.0
		"half": _most = 0.45
		"furl": _most = 0.0
		"go", "slow", "stop", "course", "hold", "left", "right", "moor", "roads", "shore", "dock": drop()


## Забыть приказ. Сами люди и паруса остаются как есть: что им делать, решает тот, кто отменил.
func drop() -> void:
	what = {}
	way = []
	done = ""
	holds = false
	_legs = []
	_keep = {}
	_home = ""
	_job = {}
	_under = false
	_most = 1.0
	_creeps = false
	_shut = []
	_tries = 0
	_held = Vector3.INF
	_waits = -1
	_wake = 0.0
	_t = 0.0


## Игрок сам взялся за вёсла или штурвал.
func seized() -> void:
	drop()
	G.say(Lang.t("%s: правишь сам, прежний ход отставлен") % _voice())


# --- дорога


## Каждый шаг: забрать посчитанное, а раз в полсекунды подумать, что дальше.
func think(dt: float) -> void:
	_take()
	_t -= dt
	var v := hull()
	if _t > 0.0 or not on() or v == null:
		return
	_t = BEAT
	_look_t -= BEAT
	_trim()
	if _under and not _near(v):
		finish("alone")
		return
	if crew == null:
		if _under and not _manned():
			drop()
			s.go = false
			G.say(Lang.t("Нужен рулевой: поставь человека к штурвалу"), "bad")
			return
		_grope(v)
	if not _job.is_empty():
		return
	if _under and not way.is_empty() and _look_t <= 0.0:
		_look_t = LOOK
		var now := Voyage._coast(v.global_position, v)
		if now != _coast:
			_coast = now
			_again(v)
			return
	if done == "" and _legs.size() < AHEAD:
		_next(v)


## Сколько воды и места нужно корпусу: [глубина, в каждую сторону]. Первым - с запасом, дальше - впритык, если с запасом не пройти.
func _room(v: Vehicle) -> Array:
	if crew:
		return [[maxf(Rowers.DEEP, v.draft() + 0.15), v._wide * 0.5 + 1.2]]
	return [[v.draft() + 0.6, v._wide * 0.5 + 1.0], [v.draft() + 0.35, v._wide * 0.5 + 1.0]]


func _next(v: Vehicle) -> void:
	var from: Vector3 = v.global_position if way.is_empty() else way[-1]
	var j := {"got": null, "step": "leg", "from": from, "keep": _keep}
	_job = j
	var fn := maker
	var ask := {"k": what.k, "yaw": what.yaw, "towns": towns(from), "keep": _keep}
	var room := _room(v)
	var gone := G.flora.gone.duplicate()
	G.ask(j, "got", func() -> Dictionary:
		var got := _count(fn, from, ask, room)
		got.way = Course.skirt(from, got.way, room[-1][0], room[-1][1], gone)
		return got)


## Что знают о деревнях вокруг. Где у них вода, знают не про все: остальным досчитает поток.
static func towns(from: Vector3) -> Array:
	var out := []
	for id: String in G.folk.villages:
		var v: Dictionary = G.folk.villages[id]
		if v.has("empty") or v.has("shore") and v.shore == null or G.flat(v.p).distance_to(G.flat(from)) > KNOWN:
			continue
		var built: Array = v.get("done", [])
		out.append({"id": id, "name": v.name, "p": v.p, "shore": v.get("shore"), "pier": ["pier", "port", "wharf"].any(func(k: String) -> bool: return k in built)})
	return out


## В рабочем потоке: следующий кусок. Не пройти с запасом - пробуют впритык.
static func _count(fn: Callable, from: Vector3, ask: Dictionary, room: Array) -> Dictionary:
	var known := []
	for t: Dictionary in ask.towns:
		var q: Variant = t.shore if t.shore != null else Folk._shore_at(t.p)
		if q != null:
			var at := Vector3(q[0], 0, q[1]) + Vector3(cos(q[2]), 0, sin(q[2])) * 7.0
			at.y = Dockside.mirror(at)
			known.append({"id": t.id, "name": t.name, "at": at, "pier": t.pier})
	var best := {}
	for r: Array in room:
		var got: Dictionary = fn.call(from, {"k": ask.k, "yaw": ask.yaw, "towns": known, "keep": (ask.keep as Dictionary).duplicate(true)}, r[0], r[1])
		if best.is_empty() or Voyage._long(from, got.way) > Voyage._long(from, best.way):
			best = got
		if not (got.way as Array).is_empty() and got.end != "shoal":
			return got
	return best


func _take() -> void:
	if _job.is_empty() or _job.got == null:
		return
	var j := _job
	_job = {}
	var v := hull()
	if v == null:
		return
	match j.step:
		"leg":
			# Топтание на месте - тоже конец: иначе просили бы такой же кусок без конца.
			if (j.got.way as Array).is_empty() or j.got.end == "" and Voyage._long(j.from, j.got.way) < 3.0:
				_dead()
			else:
				_past(j.from, j.got, j.keep, v)
		"past":
			if not (j.got as Array).is_empty():
				_join(j.got, j.leg, j.keep)
			elif _shut.is_empty():
				_join(j.leg.way, j.leg, j.keep)  # не обойти вовсе: идут по воде, как она есть, а у преграды смотрят по месту
			else:
				_jammed()
		"again":
			if not (j.got as Array).is_empty():
				if j.got != j.list:
					_bend(j.list, j.got, v)
			elif not _shut.is_empty():
				if crew and _tries < TRIES:
					# В узкой реке в обход не пройти, а держать могло и плывущее бревно: отходят кормой и пробуют снова.
					_shut = []
					v.heave(((v.global_position - (way[0] as Vector3)) * Vector3(1, 0, 1)).normalized() if not way.is_empty() else v.global_basis.z)
				else:
					_jammed()


## Дорогу провели иначе. Пока её меряли, часть точек was уже прошли: назад к ним не возвращаются.
func _bend(was: Array, to: Array, v: Vehicle) -> void:
	for p: Vector3 in was.slice(0, was.size() - way.size()):
		if to.size() > 1 and to[0] == p:
			to.pop_front()
	way.assign(to)
	_legs = [{"n": way.size(), "keep": _legs[0].keep}]
	_from = v.global_position
	_aim(v)


## Причалы и стоящие суда расчёт не знает: дорогу мимо них ищут здесь.
func _past(from: Vector3, leg: Dictionary, keep: Dictionary, v: Vehicle) -> void:
	var j := {"got": null, "step": "past", "leg": leg, "keep": keep}
	if not _round(j, from, leg.way, v):
		_join(leg.way, leg, keep)


## Тот же путь от того места, где стоим: на берегах что-то изменилось или здесь не пролезли.
func _again(v: Vehicle) -> void:
	_round({"got": null, "step": "again"}, v.global_position, way, v)


## Отдать потоку путь, который надо провести мимо преград. false - преград нет.
func _round(j: Dictionary, from: Vector3, pts: Array, v: Vehicle) -> bool:
	var walls := Voyage._walls(from, pts[-1], v) + _shut
	if crew:
		var own := []  # свои шлюпки и плот идут следом: они не стена
		for r in s.teams():
			for o: Variant in [r.v, r.raft]:
				if is_instance_valid(o):
					own.append(Dockside._box(o.global_position, o.global_rotation.y, o._len, o._wide))
		walls = walls.filter(func(w: Array) -> bool: return not own.any(func(o: Array) -> bool: return Dockside._cross(w, o)))
	var soon := Voyage._coming(from, pts[-1]) if crew == null else []
	if walls.is_empty() and soon.is_empty():
		return false
	_job = j
	var list := pts.duplicate()
	j.list = list
	var room: Array = _room(v)[-1]
	var gone := G.flora.gone.duplicate()
	G.ask(j, "got", func() -> Array:
		if not soon.is_empty():
			var far := _clear(from, list, walls + soon, room[0], room[1])
			if not far.is_empty():
				return Course.skirt(from, far, room[0], room[1], gone)  # дальше от берега, где вот-вот встанет пристань
		return Course.skirt(from, _clear(from, list, walls, room[0], room[1]), room[0], room[1], gone))
	return true


## В рабочем потоке: та же дорога, но мимо преград. Меняют только тот отрезок, где перегорожено. Пусто - не обойти.
static func _clear(from: Vector3, way_: Array, walls: Array, need: float, wide: float) -> Array:
	var pts := [from] + way_
	var a := -1
	var b := -1
	for i in pts.size() - 1:
		if Warp.barred(G.flat(pts[i]), G.flat(pts[i + 1]), walls, wide):
			a = i if a < 0 else a
			b = i + 1
	if a < 0:
		return way_
	var free := func(p: Vector3) -> bool: return not walls.any(func(w: Array) -> bool: return Warp.gap(G.flat(p), w) < wide)
	while b < pts.size() - 1 and not free.call(pts[b]):
		b += 1
	if not free.call(pts[b]):
		pts[b] = _beside(pts[b], free, need)  # само место занято: встают рядом
		if pts[b] == Vector3.INF:
			return []
	for more: float in [0.4, 0.0]:
		var by := Harbor.fairway(pts[a], pts[b], need + more, walls, wide, true)
		if not by.is_empty():
			return pts.slice(1, a + 1) + by.slice(1) + pts.slice(b + 1)
	return []


static func _beside(p: Vector3, free: Callable, need: float) -> Vector3:
	for r: float in [12.0, 20.0, 30.0, 42.0, 56.0]:
		for i in 16:
			var q := p + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * r
			if Dockside._deep(q) >= need and free.call(q):
				return q
	return Vector3.INF


func _join(pts: Array, leg: Dictionary, keep: Dictionary) -> void:
	way.append_array(pts)
	_legs.append({"n": pts.size(), "keep": keep})
	_keep = leg.get("keep", {})
	done = str(leg.get("end", ""))
	_home = str(leg.get("id", ""))
	if _under:
		_aim(hull())
	else:
		_off()


## Первый кусок есть: пошли.
func _off() -> void:
	var v := hull()
	if crew == null and not s.go:
		var y := G.folk.elder.voyage
		y._own = true  # ход даёт сам капитан: этим приказом наш не отменяют
		var no := s.command("go")
		y._own = false
		if not s.go:
			drop()
			G.say(no, "bad")
			return
	_under = true
	_from = v.global_position
	_coast = Voyage._coast(_from, v)
	_look_t = LOOK
	_aim(v)


func _aim(v: Vehicle) -> void:
	if crew:
		crew.follow(way)
	elif v.pilot:
		v.pilot.longer()


## Пройденные куски забывают. Прошли его весь - и место, где застревали, уже позади.
func _trim() -> void:
	var n := 0
	for l: Dictionary in _legs:
		n += int(l.n)
	while _legs.size() > 1 and way.size() <= n - int(_legs[0].n):
		n -= int(_legs[0].n)
		_legs.pop_front()
		_shut = []
		_tries = 0


## Дальше расчёт дороги не нашёл.
func _dead() -> void:
	if _under:
		done = "shoal"  # дойдут, докуда уже проложено
		return
	var k: String = what.k
	var who := _voice()
	drop()
	match k:
		"port": G.say(Lang.t("%s: порта поблизости не знаем") % who, "bad")
		"town": G.say(Lang.t("%s: поселения у воды поблизости не знаем") % who, "bad")
		_: G.say(Lang.t("%s: туда не подойти, мелко") % who, "bad")


## Корпусом здесь не пролезли. true - ищут другую дорогу.
func balk() -> bool:
	var v := hull()
	if not _under or v == null or way.is_empty():
		return false
	if _held == Vector3.INF or G.flat(_held - v.global_position).length() > 25.0:
		_tries = 0  # то место давно позади, это другое
		_shut = []
	_held = v.global_position
	if _tries >= TRIES:
		return false
	_tries += 1
	var d := (((way[0] as Vector3) - v.global_position) * Vector3(1, 0, 1)).normalized()
	var r := 5.0 if crew else 10.0
	_shut.append(Dockside._box(v.global_position + d * (v._len * 0.5 + r * 0.7), 0.0, r, r))
	_again(v)
	return true


func _jammed() -> void:
	finish("shut")


## Пришли или дальше некуда: якорь и ждать приказа.
func finish(end := done) -> void:
	var text := ""
	match end:
		"sea": text = Lang.t("река кончилась, вышли в море")
		"town", "port":
			var v: Dictionary = G.folk.villages.get(_home, {})
			text = Lang.t("пришли") if v.is_empty() else Lang.t("пришли, %s") % v.name
		"land": text = Lang.t("пришли к земле")
		"wall": text = Lang.t("впереди суша, дальше не пройти")
		"shut": text = Lang.t("проход занят, другой дороги нет")
		"alone": text = Lang.t("без тебя дальше не идём")
		_: text = Lang.t("дальше мелко, не пройти")
	var who := _voice()
	var v := hull()
	drop()
	if crew:
		crew.anchor()
	else:
		s.go = false
		v.moored = true
		v.set_meta("swing", true)
	G.say(Lang.t("%s: %s. Стоим на якоре, ждём приказа") % [who, text], "ok" if end in ["sea", "town", "port", "land"] else "")


# --- судно


## Каждый кадр: держать судно на дороге. Как Voyage._steer, но без якоря между кусками.
func steer(dt: float) -> void:
	if what.is_empty():
		return
	var v := hull()
	if _wake > 0.0:
		_wake -= dt
		if v == null or not _near(v) or not G.terrain.loaded(v.global_position) or not s.mates.any(func(m: Dictionary) -> bool: return m.role == "helm" and s.person(m) != null):
			if _wake <= 0.0:
				drop()
			return
		_wake = 0.0
	if v == null or s.mates.is_empty() or s.ashore or not s.court.mutiny.riot.is_empty():
		drop()
		return
	var F := G.folk.fleet
	if F.halted > 0.0 or F.line and F.lead() != s:
		return  # эскадра ждёт шлюпку или ведёт другой: дорога за это время никуда не денется
	if _under and not s.go:
		drop()
		return
	if G.player.vehicle == v and _under:
		if G.player.stick.length() > 0.3:
			seized()
			return
		v.coxed = Time.get_ticks_msec() + 400  # игрок у штурвала, а правит рулевой
	think(dt)
	if not _under:
		return
	if way.is_empty():
		s.canvas = minf(_most, 0.22)  # следующий кусок ещё считают
		return
	var p := v.global_position
	while way.size() > 1 and G.flat((way[0] as Vector3) - p).length() < maxf(10.0, v._len * 0.7):
		_from = way.pop_front()
	var d := G.flat((way[0] as Vector3) - p).length()
	if way.size() == 1 and d < maxf(9.0, v._len * 0.6):
		if done != "":
			finish()
		else:
			_from = way.pop_front()
		return
	var aim := Voyage.along(_from, way[0], p, maxf(20.0, v._len * 2.5)) - p
	s.course = atan2(-aim.x, -aim.z)
	var left := d + Voyage._long(way[0], way)
	var sail := 1.0 if left > 70.0 else 0.4 if left > 28.0 or done == "" else 0.22
	s.canvas = minf(_most, minf(sail, 0.22) if _creeps else sail)


## Берег, который мир ещё не достроил: какие там мостки, не знает никто. Стоят и ждут, потом крадутся самым малым.
func _grope(v: Vehicle) -> void:
	_creeps = _under and G.folk.villages.values().any(func(e: Dictionary) -> bool: return Voyage._raw(e, v.global_position, Voyage.RAW))
	if _creeps:
		var now := Time.get_ticks_msec()
		if _waits < 0:
			_waits = now
			G.say(Lang.t("%s: берег незнакомый, постоим, осмотримся") % _voice())
		holds = now - _waits < int(Voyage.LOOK_ROUND * 1000.0)
	elif _job.is_empty():
		holds = false
		_waits = -1


# --- вода вокруг


static func river(p: Vector3) -> bool:
	return G.world.column(p.x, p.z).river > 0.25


## Что под судном и рядом: [река, море]. У устья и то и другое: оттуда идут и вверх по реке, и в море.
static func waters(p: Vector3) -> Array:
	var ring := func(r: float, fn: Callable) -> bool: return range(8).any(func(i: int) -> bool: return fn.call(p + Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * r))
	var here := river(p)
	return [here or ring.call(14.0, river), not here or ring.call(40.0, func(q: Vector3) -> bool: return G.water.is_sea(q) and not river(q))]


## Куда идти, чтобы ближний берег был с этого борта. INF - берега не видно.
static func beside(p: Vector3, left: bool) -> float:
	var q := Exodus.shore_near(p, REACH)
	if q == Vector3.INF:
		return INF
	var d := ((q - p) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, -PI * 0.5 if left else PI * 0.5)
	return atan2(-d.x, -d.z)


# --- запись


## Сама дорога не пишется: после загрузки её просят заново оттуда, где стоят, с той же памятью, с какой начинали этот кусок.
func save() -> Dictionary:
	if not on():
		return {}
	return {"k": what.k, "yaw": what.yaw, "side": what.side, "keep": (_legs[0].keep if not _legs.is_empty() else _keep).duplicate(true), "most": _most}


func restore(d: Dictionary) -> void:
	drop()
	if d.is_empty():
		return
	what = {"k": d.k, "yaw": float(d.yaw), "side": str(d.side)}
	_keep = d.get("keep", {})
	_most = float(d.get("most", 1.0))
	_wake = WAKE
