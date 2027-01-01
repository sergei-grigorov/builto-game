class_name Report
extends RefCounted
## Доклад капитану или старшему лагеря. Случилось важное - один свободный человек идёт к игроку своими ногами, где бы тот ни был:
## на палубе подходит, у каюты стучит. Срочное - земля, течь, враг, шторм - бегом, остальное шагом, по одному делу и не чаще раза в
## пару минут. О том же второй раз - не раньше чем через полдня. Не с кем послать - остаётся прежняя строчка на экране.

const QUIET := 120.0  # с между делами, которые терпят
const AGAIN := 0.5  # суток молчат о том же
const LOW := 2.0  # на столько суток еды и воды - уже пора сказать
const STAND := 14.0  # с стоит и ждёт ответа
const LOST := 0.08  # суток земли не видно - значит, вышли в море: следующую встретят криком
const SIPS := 6.0  # глотков в ведре
const DRINK := 3.0  # глотков в сутки на человека

var now: Dictionary = {}  # {key, text, fast, acts, mute, s, m, step, t, late}
var _told := {}  # дело -> до какого дня молчат
var _calm := 0.0
var _t := 1.0
var _coast := {"seen": true, "lost": 0.0}
var _wet := -1.0  # сколько воды было в трюме: прибывает или нет
var _dry := 0.0  # сколько выпито из начатого ведра
var _out: Array = []  # сказали своё и уходят от игрока, закрывая за собой: [запись человека, визит]
## Дорога к игроку, стук и двери - одни на всех, см. Knock. Берётся по имени файла: пока его нет, докладывают из-за переборки.
static var _knock: GDScript = load("res://src/life/knock.gd") if ResourceLoader.exists("res://src/life/knock.gd") else null


# --- кому докладывать


## Свои люди вокруг игрока: команда судна под ногами или лагерь. Пусто - докладывать некому.
static func mine() -> Squad:
	var p := G.player
	if p == null or p.dead or not p.active or G.folk.jail.on.size() > 0:
		return null
	var v: Variant = p.vehicle if p.vehicle else p.deck
	var s: Squad = G.folk.fleet.of(v as Vehicle) if is_instance_valid(v) else G.folk.squad
	if s == null or s.host or s.mates.is_empty() or not s.court.mutiny.riot.is_empty():
		return null
	return s


## Кто пойдёт: ближний из тех, кто не у штурвала, не под стражей и не занят делом, которое нельзя бросить. Срочное поднимет и спящего.
func _runner(s: Squad, fast: bool) -> Dictionary:
	var best := {}
	var bd := INF
	for m: Dictionary in s.mates:
		if m.has("held") or m.get("out", false) or m.get("away", false) or m.role == "helm" and s.go:
			continue
		if m.has("barred") and G.flat(G.folk.villages.get(m.barred, {"p": Vector3.INF}).p).distance_to(G.flat(G.player.global_position)) < 60.0:
			continue  # в эту деревню его не пускают: ждёт на околице
		var q := s.person(m)
		if q == null or not q.brain is Mate:
			continue
		var b := q.brain as Mate
		if b.mourn != null or not b.chore.is_empty() or b.haul != null or b.stow != null or b.trip != null or is_instance_valid(b.ferry) or q.state == "sleep" and not fast:
			continue
		if not q._steps.is_empty() and (b.shore or q._steps[0].has("ride")) or s.boats.any(func(l: Lighter) -> bool: return not l.seat(m).is_empty()):
			continue  # на трапе или в шлюпке
		if s.sea and not s.ashore and (b.ship == null or b.ship != s.vessel or b.shore):
			continue
		var d := q.global_position.distance_to(G.player.global_position)
		if d < (90.0 if s.sea else 60.0) and d < bd:
			bd = d
			best = m
	return best


## Послать человека с этим делом. acts - ответы: [надпись, что сделать]. mute - что решат сами, если ответа нет. false - идти некому или
## об этом уже говорили: тогда вызвавший решает сам, см. covers.
func tell(s: Squad, key: String, text: String, fast := false, acts := [], mute := Callable()) -> bool:
	if s == null or s != mine() or covers(key):
		return false
	if not now.is_empty() and (not fast or now.fast) or not fast and _calm > 0.0:
		return false
	var m := _runner(s, fast)
	if m.is_empty():
		return false
	if not now.is_empty():
		_told.erase(now.key)  # перебили срочным: о прежнем скажут потом
		_drop()
	_told[key] = G.sky.time + AGAIN
	now = {"key": key, "text": text, "fast": fast, "acts": acts, "mute": mute, "s": s, "m": m, "step": "go", "t": 0.0, "late": 0.0}
	return true


## Об этом уже докладывают или недавно доложили.
func covers(key: String) -> bool:
	return not now.is_empty() and now.key == key or G.sky.time < float(_told.get(key, -1.0))


func _drop() -> void:
	var q: Person = now.s.person(now.m) if not now.is_empty() else null
	if q and q.brain is Mate:
		if now.has("visit"):
			now.visit.leave()
			_out.append([now.m, now.visit])
		else:
			(q.brain as Mate)._served = true  # назад на пост
	now = {}


# --- ход дела


func tick(dt: float) -> void:
	_calm = maxf(0.0, _calm - dt)
	if not now.is_empty():
		now.t = float(now.t) + dt
		now.late = float(now.late) + dt
		var gone: bool = now.s != mine() or now.s.person(now.m) == null or now.m.has("held")
		if gone or now.step == "go" and float(now.late) > 75.0:
			# Не дошёл: ушли с судна, ранен или не пробиться. Чтобы важное не пропало, говорит издали.
			if now.step == "go" and now.has("asked"):
				_told.erase(now.key)  # не отпер: придут ещё раз
			elif now.step == "go":
				G.say("%s: %s" % [now.m.name, now.text], "bad" if now.fast else "")
			_drop()
		elif now.step == "say" and float(now.t) > STAND:
			var mute: Callable = now.mute
			_drop()
			_calm = QUIET
			if mute.is_valid():
				mute.call()
	_t -= dt
	if _t > 0.0:
		return
	_t = 2.0
	var s := mine()
	if s == null or G.player.asleep:
		return
	_watch(s)


## Дошёл: сказать своё.
func _speak(q: Person, through := false) -> void:
	now.step = "say"
	now.t = 0.0
	G.snd.say(q, "talk", 2.0 if through else 0.0)
	q._wave = 0.8 if not through else 0.0
	G.say("%s: %s" % [q.pname if q.pname == now.m.name else now.m.name, now.text], "bad" if now.fast else "")
	if (now.acts as Array).is_empty() and not (now.mute as Callable).is_valid():
		now.t = STAND - 4.0  # ответа не ждёт: сказал и пошёл


## Человек на судне: ведёт его вместо обычных дел. true - занят докладом.
func hand(b: Mate, q: Person, dt: float) -> bool:
	for e: Array in _out:
		if is_same(e[0], b.m):
			if e[1].step(dt):
				return true
			_out.erase(e)
			b._served = true
			return false
	if now.is_empty() or not is_same(now.m, b.m) or now.s != b.s:
		return false
	var v := b.ship
	var me := v.global_transform.affine_inverse() * G.player.global_position
	if q.state == "sleep":
		q.state = "idle"
	b._meal = 0.0
	b._clear_dish()
	if _knock:
		return _visit(q, v, dt)
	var door := _door(v, me, b.post.at)
	if now.step == "go":
		var to: Dictionary = now.get("to", {})
		if to.is_empty() or (now.get("aim", Vector3.INF) as Vector3).distance_to(me) > 1.2:
			var from: Vector3 = b.post.at
			var off := (from - me) * Vector3(1, 0, 1)
			var at: Vector3 = door if door != Vector3.INF else Vector3(me.x, me.y, me.z) + (off.normalized() if off.length() > 0.2 else Vector3(0, 0, 1)) * 1.35
			if door == Vector3.INF:
				at.y = Mate.on_deck(v, at).y if absf(Mate.on_deck(v, at).y - me.y) < 1.4 else me.y
			to = {"at": at, "yaw": atan2(at.x - me.x, at.z - me.z)}
			now.to = to
			now.aim = me
		if b._walk(q, to, dt, 3.6 if now.fast else 1.7):
			now.step = "knock" if door != Vector3.INF else "in"
			now.t = 0.0
	elif now.step == "knock":
		q.state = "work"
		b.task = "knock"
		if not now.has("knocked"):
			now.knocked = true
			G.snd.at("nail", q.global_position, -2.0)
			G.snd.at("nail", q.global_position, -2.0, 0.0, 0.25)
			if not now.fast:
				G.say("%s: %s" % [now.m.name, Lang.t("Разрешите, капитан?")])
		if float(now.t) > (0.5 if now.fast else 1.8):
			_speak(q, true)
	elif now.step == "in":
		_speak(q)
	else:
		q.state = "idle"
		b.post.yaw = lerp_angle(float(b.post.yaw), atan2((b.post.at as Vector3).x - me.x, (b.post.at as Vector3).z - me.z), 1.0 - exp(-dt * 8.0))
	return true


## Суть срочного одной фразой: через дощатую дверь слышно только её.
static func cry(key: String) -> String:
	match key:
		"foe":
			return Lang.t("Капитан, пираты!")
		"leak":
			return Lang.t("Капитан, течь!")
		"storm":
			return Lang.t("Капитан, шторм идёт!")
		"land":
			return Lang.t("Капитан, земля!")
	return Lang.t("Капитан, беда! Отоприте!")


## К игроку ведёт Knock: он знает трапы и двери, а здесь только слова. Заперто - просят отпереть.
func _visit(q: Person, v: Vehicle, dt: float) -> bool:
	if not now.has("visit"):
		now.visit = _knock.call_on(q, v, now.fast)
	var w: Variant = now.visit
	if w == null or not w.step(dt):
		now.erase("visit")
		if now.step == "go":
			_told.erase(now.key)  # не дошёл: скажут в другой раз
		_drop()
		return false
	if now.step == "go":
		match str(w.state):
			"knock":
				if not now.has("knocked"):
					now.knocked = true
					if not now.fast:
						G.say("%s: %s" % [now.m.name, Lang.t("Разрешите, капитан?")])
			"in":
				_speak(q)
			"shut":
				# На засове: сквозь дверь не докладывают. Просит отпереть и ждёт, а отперли - входит и говорит. Срочное ждать не может:
				# колотит и кричит суть, а подробности и ответ - когда отопрут.
				now.pound = float(now.get("pound", 0.0)) - dt
				if not now.has("asked") or now.fast and float(now.pound) <= 0.0:
					now.pound = 9.0
					G.snd.say(q, "ask", 2.0)
					if now.fast:
						for k in 3:
							G.snd.at("place_wood2", q.global_position + Vector3(0, 1.2, 0), 1.0, 0.0, 0.2 * k)
						G.say("%s: %s" % [now.m.name, cry(now.key)], "bad")
					else:
						G.say(Lang.t("%s: капитан, отоприте, дело есть") % now.m.name)
					now.asked = true
	return true


## Каюта игрока закрыта переборкой: где встать снаружи. Пусто - до него дойти можно.
static func _door(v: Vehicle, me: Vector3, from: Vector3) -> Vector3:
	if not Berth.private(v, me) or Berth.private(v, from) and from.distance_to(me) < 3.0:
		return Vector3.INF
	var l := Berth.level_at(v, me.y)
	var r := Berth.room(l, me.z)
	var z := float(r[1]) + 0.65 if absf(float(r[1])) < absf(float(r[0])) else float(r[0]) - 0.65
	return Vector3(0.0, float(l.y), z)


## То же на суше: куда идти и как быстро. Пусто - делом не занят.
func march(b: Mate, q: Person) -> Array:
	if now.is_empty() or not is_same(now.m, b.m) or now.s != b.s:
		return []
	if q.state in ["sleep", "sit"]:
		q._get_up()
		q.state = "idle"
	var d := Brain.to(q, G.player.global_position)
	if now.step == "go":
		if d.length() < float(now.get("best", INF)) - 0.25:
			now.best = d.length()
			now.stuck = now.t
		# Упёрся в забор или ствол рядом с игроком - говорит оттуда, где стоит.
		if d.length() > 2.3 and (d.length() > 7.0 or float(now.t) - float(now.stuck) < 3.0):
			b.bound = G.player.global_position if d.length() > 12.0 else Vector3.INF
			q.state = "walk"
			return [d.normalized(), 4.2 if now.fast else 1.6]
		_speak(q)
	q.state = "idle"
	q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), q.lag(0.12))
	return [d.normalized(), 1.6] if d.length() > 4.5 else [Vector3.ZERO, 0.0]


## Этот человек сейчас идёт к игроку с докладом.
func walks(m: Dictionary) -> bool:
	return not now.is_empty() and is_same(now.m, m) and now.step == "go"


## Ответы, пока человек стоит перед игроком: см. Harbor.hail.
func hail(a: Acts) -> void:
	if now.is_empty() or now.step != "say":
		return
	for q: Array in now.acts:
		a.list.append(Acts.act(q[0], "@talk", "", 0.0, func() -> void:
			if now.is_empty():
				return
			_drop()
			_calm = QUIET
			(q[1] as Callable).call()))


## Из-за чего сейчас не до сна. Пусто - спи.
func alarm() -> String:
	if mine() == null:
		return ""
	if not now.is_empty() and now.fast:
		return Lang.t("Не уснуть: в дверь стучат, дело срочное") if now.step != "say" else Lang.t("Не до сна: ждут твоего ответа")
	return ""


# --- поводы


func _watch(s: Squad) -> void:
	var v := s.vessel if s.sea and is_instance_valid(s.vessel) and not s.ashore else null
	if v:
		_drinks(s, v)
		if _leak(s, v) or _storm(s, v) or _land(s, v):
			return
	if now.is_empty() and _calm <= 0.0:
		if _food(s, v) or v and _water(s, v) or _culprit(s):
			return


func _order(s: Squad, what: String) -> Callable:
	return func() -> void:
		if what == "hold" and s.cruise.on():
			G.say(Lang.t("%s: есть, идём прежним курсом") % Voyage._voice(s))  # велено идти по реке или вдоль берега: этого и держатся
		else:
			G.say(s.command(what))


func _leak(s: Squad, v: Vehicle) -> bool:
	var was := _wet
	_wet = v.water
	if v.water < 0.05 or was < 0.0 or v.water <= was + 0.0005:
		return false
	var low := s.mend.leaks.filter(func(l: Dictionary) -> bool: return l.low).size()
	var text := Lang.t("Капитан, течь! Вода в трюме прибывает")
	if low > 0:
		text = Lang.t("Капитан, течь! Пробоин ниже воды: %d, вода прибывает") % low
	var acts := []
	if not s.mend.on:
		acts.append([Lang.t("Чинить"), _order(s, "mend")])
	if s.alert != "all":
		acts.append([Lang.t("Все к насосам"), _order(s, "all")])
	return tell(s, "leak", text, true, acts)


func _storm(s: Squad, v: Vehicle) -> bool:
	if G.sky.weather != "storm" or G.sky.rain > 0.9:
		return false
	var up := not v.battery.open_ports(v).is_empty()
	var acts := []
	var shut := func() -> void:
		if not is_instance_valid(v) or not Battery.rough():
			return  # пока ждали ответа, шторм прошёл
		v.battery.order("shut")
		G.say(Lang.t("Есть задраить люки!"))
	if up:
		acts.append([Lang.t("Задраить люки"), shut])
	if s.canvas > 0.1 and s.go:
		acts.append([Lang.t("Убрать паруса"), _order(s, "furl")])
	return tell(s, "storm", Lang.t("Шторм идёт, капитан! Крепим груз.") + (Lang.t(" Задраить люки?") if up else ""), true, acts, shut if up else Callable())


## Сколько суток люди ещё сыты.
func _food(s: Squad, v: Vehicle) -> bool:
	var d := Voyage.days(s)
	if s.scant and d > LOW * 2.0:
		s.scant = false
		G.say(Lang.t("%s: еды снова вдоволь, паёк прежний") % s.word(), "ok")
	if d > LOW:
		return false
	var acts := []
	if not s.scant:
		acts.append([Lang.t("Урезать пайку"), func() -> void:
			s.scant = true
			s.court.feel(Lang.t("урезали пайку"), -0.12)
			G.say(Lang.t("%s: есть урезать пайку. Протянем подольше") % now.get("m", s.mates[0]).name)])
	var mute := Callable()
	if v and not v.moored:
		var port := G.folk.elder.voyage.nearest(v, 1200.0)
		if not port.is_empty():
			var go := func() -> void: G.folk.elder.voyage.put_in(s, port)
			acts.append([Lang.t("Идти к ближнему порту: %s") % port.name, go])
			mute = func() -> void: G.folk.elder.voyage.feed(s, port)
	var text := Lang.t("Еда кончилась, капитан. Люди голодные") if d < 0.3 else Lang.t("Еды осталось на %s суток, капитан. Что прикажешь?") % G.fmt(snappedf(d, 0.1))
	return tell(s, "food", text, false, acts, mute)


## Команда пьёт из трюма, если воду туда грузили.
func _drinks(s: Squad, v: Vehicle) -> void:
	var n := Hold.count(v, "bucket_water")
	if n < 1:
		return
	_dry += (s.heads() + 1) * DRINK * 2.0 * G.sky.speed / Sky3D.DAY
	while _dry >= SIPS and n > 0:
		_dry -= SIPS
		n -= 1
		if Hold.take(v, "bucket_water", 1):
			Hold.stow(v, "bucket", 1)
	v.set_meta("wet", true)


func _water(s: Squad, v: Vehicle) -> bool:
	if not v.has_meta("wet"):
		return false  # воды с собой не брали
	var d := (Hold.count(v, "bucket_water") * SIPS - _dry) / (DRINK * (s.heads() + 1))
	if d > LOW:
		return false
	var acts := []
	var port := G.folk.elder.voyage.nearest(v, 1200.0) if not v.moored else {}
	if not port.is_empty():
		acts.append([Lang.t("Идти к ближнему порту: %s") % port.name, func() -> void: G.folk.elder.voyage.put_in(s, port)])
	return tell(s, "water", Lang.t("Питьевая вода вышла, капитан") if d <= 0.05 else Lang.t("Питьевой воды осталось на %s суток, капитан") % G.fmt(snappedf(d, 0.1)), false, acts)


## Пойманный ждёт решения.
func _culprit(s: Squad) -> bool:
	for m: Dictionary in s.mates:
		if m.has("held") and str(m.held.get("what", "")) == "" and not m.held.get("riot", false):
			return tell(s, "culprit " + str(m.name), Lang.t("Поймали, капитан: %s под стражей. Что с ним делать?") % m.name, false, [[Lang.t("Решить сейчас"), func() -> void: G.hud.open("court", {"s": s, "m": m})]])
	return false


## Чужое судно на горизонте, см. Seas.meet.
func sail(k: Skipper) -> bool:
	var s := mine()
	if s == null or not s.sea or not is_instance_valid(k.v):
		return false
	var side := bearing(s.vessel, k.v.global_position)
	if k.kind != "pirate":
		return tell(s, "sail", Lang.t("Парус %s, капитан. Похоже, торговец") % side)
	var acts := []
	if s.alert != "guns":
		acts.append([Lang.t("К бою"), _order(s, "guns")])
	acts.append([Lang.t("Уходим, все паруса"), _order(s, "go")])
	return tell(s, "foe", Lang.t("Чужой парус %s, чёрный флаг! Пираты, капитан!") % side, true, acts)


## Где это относительно носа судна.
static func bearing(v: Vehicle, p: Vector3) -> String:
	var fw := -v.global_basis.z * Vector3(1, 0, 1)
	var a := rad_to_deg(fw.signed_angle_to((p - v.global_position) * Vector3(1, 0, 1), Vector3.UP))
	if absf(a) < 14.0:
		return Lang.t("прямо по курсу")
	if absf(a) > 145.0:
		return Lang.t("за кормой")
	if absf(a) < 62.0:
		return Lang.t("слева по носу") if a > 0.0 else Lang.t("справа по носу")
	return Lang.t("по левому борту") if a > 0.0 else Lang.t("по правому борту")


# --- земля


## Ближняя суша, которую видно с судна: {p, far}. Ночью и в туман видно хуже.
static func sight(v: Vehicle) -> Dictionary:
	var see := 340.0 * (0.55 if G.sky.is_night() else 1.0) * (1.0 - 0.5 * clampf(G.sky.fog, 0.0, 1.0))
	var c := v.global_position
	for r: float in [60.0, 120.0, 180.0, 240.0, 290.0, 340.0]:
		if r > see:
			break
		for i in 24:
			var a := i * TAU / 24.0
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			if G.world.water_level(p.x, p.z) < -900.0:
				p.y = G.world.height(p.x, p.z)
				return {"p": p, "far": r}
	return {}


## Земля! Кричат один раз, когда берег показался после открытого моря. Вдоль берега и у самого порта не кричат.
func _land(s: Squad, v: Vehicle) -> bool:
	if v.moored:
		_coast.seen = true
		return false
	var at := sight(v)
	if at.is_empty():
		if _coast.seen:
			_coast = {"seen": false, "lost": G.sky.time}
		return false
	if _coast.seen:
		return false
	var long := G.sky.time - float(_coast.lost)
	_coast.seen = true
	if long < LOST:
		return false
	_told.erase("land")
	var p: Vector3 = at.p
	var side := bearing(v, p)
	var look := scenery(p)
	var port: Dictionary = look.v
	for m: Dictionary in s.mates:
		if m.role == "look" and s.person(m):
			G.say(Lang.t("%s: земля! Земля %s!") % [m.name, side], "ok")
			G.snd.say(s.person(m), "hi", 4.0)
			break
	var acts := []
	if not port.is_empty() and G.folk._shore(port):
		G.folk.elder.voyage.hush(port)
		acts.append([Lang.t("Править к берегу"), func() -> void: G.folk.elder.voyage.put_in(s, port)])
	else:
		acts.append([Lang.t("Править к берегу"), func() -> void: G.folk.elder.voyage.sail_to(s, landing(v, p), Lang.t("к берегу"))])
	acts.append([Lang.t("Держать курс"), _order(s, "hold")])
	var shoal := _shoal(s, v)
	if shoal != 0.0:
		acts.append([Lang.t("Обойти: впереди мелко"), func() -> void:
			s.course += shoal
			G.say(Lang.t("Есть обойти! Забираем %s") % (Lang.t("влево") if shoal > 0.0 else Lang.t("вправо")))])
	return tell(s, "land", Lang.t("Капитан, земля! %s, метров %d. %s") % [Lang.up(side), roundi(float(at.far) / 50.0) * 50, look.text], true, acts)


## Что на том берегу видно с воды: {text, v - поселение}.
static func scenery(p: Vector3) -> Dictionary:
	var best := {}
	for v: Dictionary in G.folk.around(p, 3, true):
		if G.flat(v.p).distance_to(G.flat(p)) < 170.0 and v.get("born", false) and (best.is_empty() or G.flat(v.p).distance_to(G.flat(p)) < G.flat(best.p).distance_to(G.flat(p))):
			best = v
	if not best.is_empty():
		if best.has("empty"):
			return {"text": Lang.t("Стоят дома, а дыма нет: похоже, брошено"), "v": {}}
		var what := Lang.t("город") if best.get("town", false) or best.get("city", false) else Lang.t("деревня")
		if best.get("seen", false):
			return {"text": Lang.t("Дым над крышами, это %s") % best.name, "v": best}
		return {"text": Lang.t("Дым над крышами: там %s, имени не знаем") % what, "v": best}
	var wet := 0
	for i in 12:
		var a := i * TAU / 12.0
		wet += 1 if G.world.water_level(p.x + cos(a) * 130.0, p.z + sin(a) * 130.0) > -900.0 else 0
	if wet >= 9:
		return {"text": Lang.t("Остров, дыма не видно"), "v": {}}
	if not G.folk.around(p, 2, true).any(func(v: Dictionary) -> bool: return v.get("seen", false) and G.flat(v.p).distance_to(G.flat(p)) < 700.0):
		return {"text": Lang.t("Берег пустой, места незнакомые"), "v": {}}
	return {"text": Lang.t("Берег пустой, дыма не видно"), "v": {}}


## Последняя глубокая вода перед этим берегом.
static func landing(v: Vehicle, p: Vector3) -> Vector3:
	var c := v.global_position
	var need := v.draft() + 0.6
	var out := c
	for i in 40:
		var q := c.lerp(p, i / 39.0)
		if Seaway.depth(q) < need:
			break
		out = q
	return out


## Мель впереди по курсу: на сколько отвернуть, чтобы её обойти. Ноль - чисто.
static func _shoal(s: Squad, v: Vehicle) -> float:
	var need := v.draft() + 0.4
	var clear := func(a: float) -> float:
		var d := Vector3(-sin(a), 0, -cos(a))
		for r: float in [30.0, 60.0, 90.0, 130.0, 170.0]:
			if Seaway.depth(v.global_position + d * r) < need:
				return r
		return 999.0
	if clear.call(s.course) > 900.0:
		return 0.0
	for k: float in [0.5, 0.9, 1.4]:
		for side: float in [1.0, -1.0]:
			if clear.call(s.course + k * side) > 900.0:
				return k * side
	return 0.0


func save() -> Dictionary:
	return {"told": _told, "coast": _coast, "dry": _dry}


func restore(d: Dictionary) -> void:
	now = {}
	_out = []
	_told = d.get("told", {})
	_coast = d.get("coast", {"seen": true, "lost": 0.0})
	_dry = float(d.get("dry", 0.0))
