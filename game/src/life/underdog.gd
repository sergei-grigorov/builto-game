class_name Underdog
extends RefCounted
## Рядовой у чужих или у бывших своих. Был старшим, а его сместили - над ним подшучивают, лучший кусок не ему, пока не заслужит
## доверия работой, вахтой, вкладом. Держать никого не держат: можно уйти, попросить шлюпку или высадку у земли. А кто просто ест и
## едет, того на судне терпят до второго порта, а на суше дня три, потом спрашивают: работай или ступай.

const TRUSTED := 5.0  # с таким доверием шутки кончаются
const IDLE := 3.0  # суток терпят на суше
const PORTS := 2  # портов терпят на судне, стоянки у островов не в счёт
const ANSWER := 40.0  # секунд на ответ

var c: Culprit
var ask: Dictionary = {}  # спросили про лепту: {at, t}
var _next := 0.0  # когда снова пошутят, мс
var _last := -1
var _lead := 0.0
var _seen := {}  # ключ -> какое доверие было: выросло - значит, работал


func _init(of: Culprit) -> void:
	c = of


# --- доверие


## Где у этой команды помнят про игрока: у отряда свои поля, у судна - в записи рейса.
static func trust(k: Dictionary) -> float:
	if k.has("band"):
		return float((k.band as Gang.Band).trust)
	return float(k.trip.get("faith", 0.0)) if k.has("trip") else 0.0


static func raise(k: Dictionary, n: float) -> void:
	if k.has("band"):
		(k.band as Gang.Band).trust = maxi(0, (k.band as Gang.Band).trust + roundi(n))
	elif k.has("trip"):
		k.trip.faith = maxf(0.0, float(k.trip.get("faith", 0.0)) + n)


static func mocked(k: Dictionary) -> bool:
	return (k.band as Gang.Band).mock if k.has("band") else k.has("trip") and k.trip.get("mock", false)


static func mock(k: Dictionary, on: bool) -> void:
	if k.has("band"):
		(k.band as Gang.Band).mock = on
	elif k.has("trip"):
		k.trip.mock = on


## Потрудился или помог: нахлебником не считают.
func worked(k: Dictionary) -> void:
	if k.has("band"):
		(k.band as Gang.Band).worked = G.sky.time
	elif k.has("trip"):
		k.trip.worked = G.sky.time
		k.trip.ports = 0
	if ask.get("at", "") == k.get("at", "-"):
		ask = {}


# --- раз в четверть секунды


func tick(k: Dictionary, dt: float) -> void:
	if k.is_empty():
		ask = {}
		return
	var now := trust(k)
	if now > float(_seen.get(k.at, now)):
		worked(k)
	_seen[k.at] = now
	_landing(k, dt)
	if mocked(k):
		if now >= TRUSTED:
			mock(k, false)
			G.say(Lang.t("%s: ладно, кто старое помянет. Свой ты") % c._boss(k), "ok")
		else:
			_tease(k, now)
	if not ask.is_empty():
		ask.t = float(ask.t) + dt
		if float(ask.t) > ANSWER:
			reply(k, false)
		return
	if k.has("band"):
		var b := k.band as Gang.Band
		if b.worked < 0.0:
			b.worked = G.sky.time
		if G.sky.time - b.worked > IDLE and b.at.distance_to(G.player.global_position) < 60.0:
			demand(k)


## Шутят те, кто рядом и видит: чем больше доверия, тем реже.
func _tease(k: Dictionary, now: float) -> void:
	var t := Time.get_ticks_msec()
	if _next <= 0.0:
		_next = t + 15000.0
	if t < _next or G.player.rest != "" and G.sky.is_night() or G.hud.screen != null:
		return
	var q := c.witness(c._men(k), 6.0)
	if q == null:
		_next = t + 4000.0
		return
	_next = t + lerpf(28000.0, 150000.0, clampf(now / TRUSTED, 0.0, 1.0)) * G.rng.randf_range(0.7, 1.4)
	var sea := k.has("trip")
	var lines: Array[String] = [Lang.t("%s: смотрите, сам командир ведро несёт"), Lang.t("%s: прикажи ему чего-нибудь. Ах да, теперь не прикажешь"), Lang.t("%s: ваше благородие, миска остынет"), Lang.t("%s: руки-то с непривычки не болят?"),
		Lang.t("%s: раньше ты пальцем показывал, а теперь этим пальцем скреби"), Lang.t("%s: гляди-ка, и работать умеет, когда заставят"), Lang.t("%s: командовать легче было, а?"), Lang.t("%s: место начальству! Вон там, у помоев"),
		Lang.t("%s: не спеши так, а то снова в старшие выбьешься"), Lang.t("%s: ты нам ещё расскажи, как надо"), Lang.t("%s: капитан, а капитан? Швабра твоя где?") if sea else Lang.t("%s: старшой, а старшой? Дров бы подкинул"), Lang.t("%s: ничего, привыкнешь. Мы же привыкли")]
	var i := G.rng.randi() % lines.size()
	if i == _last:
		i = (i + 1) % lines.size()
	_last = i
	G.say(lines[i] % q.pname)
	G.snd.say(q, "talk")
	q._yaw = atan2(q.global_position.x - G.player.global_position.x, q.global_position.z - G.player.global_position.z)


# --- нахлебник


## Судно дошло до порта. true - ещё везут, false - пора сойти или работать.
func port(t: Dictionary) -> bool:
	if not (t.get("hired", false) or t.get("lift", false)) or t.get("spot", {}).get("sea", false):
		return true
	t.ports = int(t.get("ports", 0)) + 1
	if int(t.ports) < PORTS:
		return true
	demand(c.crew())
	return false


func demand(k: Dictionary) -> void:
	if k.is_empty() or not ask.is_empty() or not c.me.is_empty():
		return
	ask = {"at": k.at, "t": 0.0}
	G.say(Lang.t("%s: даром возить не будем. Сходи на берег или вноси свою лепту") % c._boss(k) if k.has("trip") else Lang.t("%s: который день ешь с нами, а толку с тебя нет. Работай или ступай") % c._boss(k), "bad")
	G.player.acts.dirty = true


func reply(k: Dictionary, work: bool) -> void:
	ask = {}
	if work:
		worked(k)
		if k.has("band"):
			var b := k.band as Gang.Band
			var q := b.squad.person(b.lead())
			if q:
				b.give_job(q)
			b.worked = G.sky.time - IDLE + 1.0  # на слово верят день
		else:
			k.trip.ports = PORTS - 1
			c.penance.volunteer(k)
		return
	if k.has("band"):
		(k.band as Gang.Band).kick(Lang.t("%s: ну и ступай. Без обид") % c._boss(k))
		return
	G.say(Lang.t("%s: тогда счастливо. Вещи не забудь") % c._boss(k))
	_off(k)


## На берег: у причала сойдёт сам, а с рейда дают шлюпку.
func _off(k: Dictionary) -> void:
	var s: Vehicle = k.trip.ship
	if G.player.deck == s and s._len >= 9.0 and Seaway.depth(s.global_position + s.global_basis.x * (s._wide * 0.5 + 3.0)) > 0.8:
		Breakaway.begin(s, k.trip, _shore_side(s), true)
	else:
		k.trip.hired = false
		k.trip.lift = false


static func _shore_side(s: Vehicle) -> float:
	var p := Exodus.shore_near(s.global_position, 220.0)
	return 1.0 if p == Vector3.INF or (p - s.global_position).dot(s.global_basis.x) >= 0.0 else -1.0


# --- прошлое


## Признался сам, когда нанимался. Берут неохотно, зато потом этим не попрекнут.
func confess(who: String, q: Person) -> bool:
	if G.rng.randf() > 0.55 + clampf(int(q.village.get("rep", 0)) * 0.006, -0.3, 0.35):
		G.say(Lang.t("%s: за честность спасибо, но нам такого не надо") % q.pname, "bad")
		return false
	for a: Dictionary in c.stain():
		(a.get_or_add("own", []) as Array).append(who)
	G.say(Lang.t("%s: хорошо, что сам сказал. Но глаз с тебя не спущу") % q.pname, "ok")
	return true


# --- уйти по своей воле


## В разговоре с любым из команды судна.
func options(a: Acts, trip: Dictionary, q: Person) -> void:
	if not (trip.get("hired", false) or trip.get("lift", false)) or not c.me.is_empty() or not c.talk.is_empty():
		return
	var k := c.crew()
	if k.is_empty() or not k.has("trip") or k.trip != trip:
		return
	var s: Vehicle = trip.ship
	if c.penance.duty.is_empty() and s._len >= 8.0:
		a.list.append(Acts.act(Lang.t("Есть работа?"), "hammer_stone", "", 0.0, func() -> void: c.penance.volunteer(k)))
	if s._len < 9.0:
		return
	a.list.append(Acts.act(Lang.t("Ухожу, дайте шлюпку"), "oars", "", 0.0, func() -> void:
		G.say(Lang.t("%s: вольному воля. Спускаем") % q.pname, "ok")
		Breakaway.begin(s, trip, _shore_side(s), true)))
	if not trip.get("drop", false) and trip.leg in ["out", "home"]:
		a.list.append(Acts.act(Lang.t("Высадите у земли"), "@down", "", 0.0, func() -> void:
			trip.drop = true
			G.say(Lang.t("%s: покажется берег - ляжем в дрейф и спустим шлюпку") % q.pname, "ok")))


## Просил высадить: показался берег - судно ложится в дрейф.
func _landing(k: Dictionary, dt: float) -> void:
	if not k.has("trip") or not k.trip.get("drop", false):
		return
	_lead -= dt
	if _lead > 0.0:
		return
	_lead = 3.0
	var s: Vehicle = k.trip.ship
	if Exodus.shore_near(s.global_position, 180.0) == Vector3.INF or G.player.deck != s:
		return
	k.trip.erase("drop")
	k.trip.stop = true
	G.say(Lang.t("%s: вот твоя земля. Шлюпка у борта") % c._boss(k), "ok")
	Breakaway.begin(s, k.trip, _shore_side(s), true)


## Кнопки ответа, пока старший ждёт.
func answers(a: Acts) -> bool:
	if ask.is_empty():
		return false
	var k := c.crew()
	if k.is_empty() or k.at != ask.at:
		ask = {}
		return false
	a.label = Lang.t("%s ждёт ответа") % c._boss(k)
	a.list.append(Acts.act(Lang.t("Дайте работу"), "hammer_stone", "", 0.0, func() -> void: reply(k, true)))
	a.list.append(Acts.act(Lang.t("Сойду здесь") if k.has("trip") else Lang.t("Уйду"), "@down", "", 0.0, func() -> void: reply(k, false)))
	return true
