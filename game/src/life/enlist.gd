class_name Enlist
extends RefCounted
## Кем игрок приходится чужим людям: пассажир или свой в команде, и что в это время с его собственным отрядом. Подобрали в море -
## он пассажир до берега, и только. В команду или в чужой отряд вступают лишь через вопрос (JoinScreen), где сказано, на что
## соглашаешься. Свои люди тем временем ждут со старшим, а вернулся к ним - снова идут следом. Уйти можно в любой день и без вины.

const BACK := 40.0  # с такого расстояния свои замечают, что игрок вернулся

static var on := false  # он сейчас при чужих: кнопка отряда нужна и тому, у кого своих людей нет

var _t := 0.0
var _dry := 0.0


# --- свои люди


static func mates() -> Array:
	var out: Array = G.folk.squad.mates.duplicate()
	for c in G.folk.fleet.crews():
		out.append_array(c.mates)
	return out


## Рядом своё судно с командой или своя шлюпка: чужим подбирать некого.
static func own_near(far := 220.0) -> bool:
	if G.folk.squad.afloat and not G.folk.squad.mates.is_empty():
		return true
	return G.folk.fleet.crews().any(func(c: Squad) -> bool: return not c.mates.is_empty() and is_instance_valid(c.vessel) and not c.vessel.sunk and c.vessel.global_position.distance_to(G.player.global_position) < far)


## Кто остаётся за старшего на земле: назначенный помощник, а нет его - первый по списку.
static func deputy(s: Squad) -> Dictionary:
	for m: Dictionary in s.mates:
		if m.get("chief", false) and not m.has("held"):
			return m
	for m: Dictionary in s.mates:
		if not m.has("held") and not m.get("out", false):
			return m
	return {}


## Где люди отряда: у лагеря, на берегу, с игроком.
static func whereabouts(s: Squad) -> String:
	if s.mates.is_empty():
		return ""
	var at := G.vec(s.mates[0].at) if s.camp.is_empty() else s.camp.at as Vector3
	var d := G.flat(at).distance_to(G.flat(G.player.global_position))
	if s.mates.any(func(m: Dictionary) -> bool: return m.job == "follow"):
		return Lang.t("с тобой")
	return (Lang.t("в лагере") if not s.camp.is_empty() else Lang.t("ждут на берегу") if s.mates.any(func(m: Dictionary) -> bool: return m.get("back", false)) else Lang.t("на земле")) + (Lang.t(", %d м") % roundi(d) if d > 40.0 else "")


## Что будет с отрядом, если игрок уйдёт к чужим.
static func fate() -> String:
	var out := PackedStringArray()
	var s := G.folk.squad
	if not s.mates.is_empty():
		out.append((Lang.t("Твой отряд, людей: %d. Ждут тебя у лагеря, главным остаётся %s") if not s.camp.is_empty() else Lang.t("Твой отряд, людей: %d. Ждут тебя на берегу, главным остаётся %s")) % [s.mates.size(), deputy(s).get("name", s.mates[0].name)])
	for c in G.folk.fleet.crews():
		if not c.mates.is_empty():
			var cap := c.mates.filter(func(m: Dictionary) -> bool: return m.get("cap", false))
			out.append(Lang.t("Судно «%s», людей: %d. Стоит и ждёт, капитан %s") % [G.folk.fleet.title(c), c.heads(), (cap[0] if not cap.is_empty() else c.mates[0]).name])
	return ". ".join(out) + "." if not out.is_empty() else ""


## Свои остаются: кто шёл следом, ждёт у лагеря, а нет лагеря - там, где стоит.
static func part() -> void:
	var s := G.folk.squad
	var left := 0
	for m: Dictionary in s.mates:
		if m.job != "follow" or m.has("held") or m.get("away", false):
			continue
		var q := s.person(m)
		var p := q.global_position if q else G.vec(m.at)
		if s.camp.is_empty():
			if Seaway.depth(p) > 0.4:
				var o := Exodus.shore_near(p, 260.0)
				p = o if o != Vector3.INF else p
			m.job = "stay"
		else:
			p = s.camp.at
			m.job = "own"
		m.post = G.arr(p)
		m.back = true
		m.near = G.sky.time
		if q:
			s._free(q)
		left += 1
	s.afloat = false
	var d := deputy(s)
	if left > 0 and not d.is_empty() and not s.mates.any(func(m: Dictionary) -> bool: return m.get("chief", false)):
		d.chief = true


# --- вопрос перед вступлением


## Спросить, прежде чем записаться. who - кто зовёт, about - откуда, terms - на что соглашается, yes - вступить.
static func ask(who: String, about: String, terms: String, yes: Callable, confess := Callable(), ride := Callable()) -> void:
	G.hud.open("join", {"who": who, "about": about, "terms": terms, "yes": yes, "confess": confess, "ride": ride})


## Судно зовёт в команду.
static func ask_ship(t: Dictionary, name: String, yes: Callable, confess := Callable(), ride := Callable()) -> void:
	var v: Dictionary = G.folk.villages.get(t.from, {})
	var to: Dictionary = G.folk.villages.get(t.to if t.leg != "home" else t.from, {})
	var poor := int(v.get("rep", 0)) < -5
	ask(name, Lang.t("судно деревни %s, идёт в деревню %s") % [v.get("name", "?"), to.get("name", "?")], (Lang.t("Матросом: командует капитан, работа и вахты на тебе. Кормят, в порту платят монет: %d") % (6 if poor else 14)) + ". " + Lang.t("Уйти можно в любой день"), yes, confess, ride)


# --- где он сейчас


## Положение игрока у чужих: {line, hint, acts: [[надпись, что сделать], ...]}. Пусто - сам себе хозяин.
static func status() -> Dictionary:
	var c := G.folk.culprit
	var k := c.crew()
	if k.is_empty():
		return {}
	if not c.me.is_empty():
		return {"line": Lang.t("Ты под стражей: %s") % Court.word(c.me), "hint": "", "acts": []}
	if k.has("band"):
		var b := k.band as Gang.Band
		return {"line": Lang.t("Ты в чужом отряде: %s, вожак %s, людей: %d") % [b.title(), b.lead().get("name", ""), b.squad.mates.size()], "hint": Lang.up(b.order()) if not b.job.is_empty() else "",
			"acts": [[Lang.t("Уйти из отряда"), func() -> void: b.leave()]]}
	var t: Dictionary = k.trip
	var s: Vehicle = t.ship
	var v: Dictionary = k.v
	var to: Dictionary = G.folk.villages.get(t.to if t.leg != "home" else t.from, {})
	var sails: bool = t.leg in ["out", "home", "cast"]
	var line: String = (Lang.t("Ты матрос на судне деревни %s") if t.get("hired", false) else Lang.t("Ты пассажир на судне деревни %s")) % v.get("name", "?")
	if sails:
		line += Lang.t(", идёте в деревню %s") % to.get("name", "?")
	var acts := []
	if t.get("hired", false):
		acts.append([Lang.t("Уйти из команды"), func() -> void: quit(t)])
	var hint := ""
	if sails and G.player.deck == s:
		if s._len >= 9.0:
			acts.append([Lang.t("Дайте шлюпку"), func() -> void:
				G.say(Lang.t("Капитан: вольному воля. Спускаем"), "ok")
				Breakaway.begin(s, t, Underdog._shore_side(s), true)])
			if not t.get("drop", false):
				acts.append([Lang.t("Высадите у земли"), func() -> void:
					t.drop = true
					G.say(Lang.t("Капитан: покажется берег - ляжем в дрейф и спустим шлюпку"), "ok")])
			else:
				hint = Lang.t("Покажется берег - высадят")
		else:
			hint = Lang.t("Лодка мала, шлюпки нет: сойдёшь, как пристанут, или прыгай за борт")
	elif not sails:
		hint = Lang.t("Стоянка: сойти на берег можно сейчас")
	return {"line": line, "hint": hint, "acts": acts}


## Уходит из команды сам и без вины. В море он дальше пассажир, на стоянке - вольный человек.
static func quit(t: Dictionary) -> void:
	t.hired = false
	t.erase("share")
	G.folk.culprit.low.ask = {}
	if G.player.deck == t.ship:
		t.lift = true
		G.say(Lang.t("Капитан: воля твоя. Довезём пассажиром, сойдёшь на берегу"), "ok")
	else:
		G.say(Lang.t("Капитан: воля твоя. Счастливо"), "ok")


## Он сейчас на палубе чужого судна как пассажир или матрос.
static func at_sea() -> bool:
	var k := G.folk.culprit.crew()
	return k.has("trip") and G.player.deck == k.trip.ship


# --- раз в секунду


func tick(dt: float) -> void:
	_t += dt
	if _t < 1.0 or G.player.dead:
		return
	var gone := _t
	_t = 0.0
	on = not G.folk.culprit.crew().is_empty()
	_ashore(gone)
	if not on:
		_reunite()
	elif at_sea():
		part()  # и в записи, сделанной раньше: по чужой палубе свои за ним не ходят


## Пассажир сошёл на берег - поездка кончилась, чужим он больше не попутчик.
func _ashore(dt: float) -> void:
	var p := G.player
	for t: Dictionary in G.folk.harbor.trips:
		if not t.get("lift", false) or not G.folk.culprit.me.is_empty():
			continue
		# Пока его поднимают из воды (hoist), пол под ногами - от прошлого кадра, и берега там нет.
		# На суше или судно ушло далеко: вплавь за ним уже не гонятся. Землю щупаем под ногами: кто бежит и прыгает, тоже на берегу, а «стоит на
		# полу» у него то и дело обрывалось, и счёт начинался заново.
		var gone: bool = not is_instance_valid(t.ship) or (t.ship as Vehicle).global_position.distance_to(p.global_position) > 160.0
		var off: bool = p.is_physics_processing() and p.deck == null and not p.climbing and (gone or p.vehicle == null and not p.in_water and not G.ray(p.global_position + Vector3(0, 0.5, 0), p.global_position - Vector3(0, 1.2, 0), G.LAYER_TERRAIN | G.LAYER_BUILD).is_empty())
		_dry = _dry + dt if off else 0.0
		if _dry > 5.0:
			_dry = 0.0
			t.lift = false
			t.erase("drop")
			G.say(Lang.t("Ты сошёл на берег. Дальше сам по себе") if not p.in_water else Lang.t("Судно ушло. Дальше сам по себе"), "ok")
		return
	_dry = 0.0


## Вернулся к своим: кто ждал, снова идёт следом.
func _reunite() -> void:
	var s := G.folk.squad
	if G.player.deck != null or G.player.in_water:
		return
	var said := false
	for m: Dictionary in s.mates:
		if not m.get("back", false):
			continue
		var q := s.person(m)
		if q == null or q.global_position.distance_to(G.player.global_position) > BACK:
			continue
		m.erase("back")
		m.job = "follow"
		m.near = G.sky.time
		(q.brain as Mate).hail(q)
		if not said:
			said = true
			G.say(Lang.t("%s: вернулся! Мы ждали. Идём с тобой") % m.name, "ok")
			G.snd.say(q, "hi")


# --- на борт


static var _climb: Tween = null


## Подъём бросают на полпути: игрока уже переправили в другое место.
static func unhoist() -> void:
	if _climb and _climb.is_valid():
		_climb.kill()
		G.player.set_physics_process(true)
	_climb = null


## Поднимают из воды на конце, руками, а не переносят: от воды вдоль борта и через планширь на палубу.
static func hoist(s: Vehicle) -> void:
	var p := G.player
	if p.deck == s:
		return
	if p.vehicle:
		p.leave_vehicle()
	p.velocity = Vector3.ZERO
	p.deck = null
	var inv := s.global_transform.affine_inverse()
	var a := inv * p.global_position
	var b: Vector3 = Mate.on_deck(s, Vector3(signf(a.x) * s._wide * 0.2, 0, clampf(a.z, -0.3, 0.3) * s._len * 0.5)) + Vector3(0, 0.25, 0)
	var side := Vector3((s._wide * 0.5 + 0.5) * (signf(a.x) if a.x != 0.0 else 1.0), a.y, b.z)
	var rail := Vector3(side.x, b.y + 1.1, b.z)
	var pts: Array[Vector3] = [a, side, rail, b]
	p.carried()
	G.snd.any("creak", 3, p.global_position, -4.0)
	unhoist()
	p.carried()
	var tw := p.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_climb = tw
	var go := func(k: float) -> void:
		if not is_instance_valid(s) or s.lost:
			return
		var i := mini(int(k), 2)
		p.global_position = s.global_transform * pts[i].lerp(pts[i + 1], k - i)
		p.velocity = Vector3.ZERO
	tw.tween_method(go, 0.0, 1.0, clampf(a.distance_to(side) / 2.4, 0.3, 6.0))
	tw.tween_method(go, 1.0, 2.0, clampf(absf(rail.y - side.y) / 1.4, 0.6, 5.0))
	tw.tween_method(go, 2.0, 3.0, 0.8)
	tw.tween_callback(func() -> void:
		p.set_physics_process(true)
		p.reset_physics_interpolation())
