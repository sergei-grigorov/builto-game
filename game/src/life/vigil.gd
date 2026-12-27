class_name Vigil
extends RefCounted
## Судно ждёт на якоре, пока игрок с частью людей далеко. Стоит у них там лагерь - ждут сколько угодно: живут на борту, едят из трюма,
## шлют весть. Снял лагерь и не возвращается или ушёл без стоянки - команда считает дни. Повернул назад - счёт сначала. Дождались
## срока - решают, что их бросили, и уводят судно домой. Судно без людей просто стоит на якоре.

const NEAR := 110.0
const HOME := 320.0  # своя стоянка у самого судна: оно дома, ждать нечего
const LEFT := 3.5  # суток после снятого лагеря
const GONE := 5.5  # суток, если лагеря и не было
const STEP := 60.0  # настолько ближе - значит, возвращается

var s: Squad
var out: Dictionary = {}  # {t - с какого часа считают, mark - как далеко был, camp - стоял ли лагерь, home - где он спал, told}


func _init(of: Squad) -> void:
	s = of


## Раз в двадцать секунд: см. Squad._wait_out.
func tick() -> void:
	var v := s.vessel
	if s.host or not s.sea or not is_instance_valid(v) or s.mates.is_empty() or not s.court.mutiny.riot.is_empty():
		out = {}
		return
	var d := G.flat(v.global_position).distance_to(G.flat(G.player.global_position))
	if d < NEAR or s.go or v.driven or G.player.deck == v:
		out = {}
		return
	_eat()
	if out.is_empty():
		out = {"t": G.sky.time, "mark": d, "camp": false, "home": G.arr(G.player.home) if G.player.home != Vector3.INF else [], "told": false}
	if _camps():
		out.camp = true
		out.t = G.sky.time
		out.mark = d
		out.told = false
		return
	if _at_home():
		out.t = G.sky.time
		return
	if d < float(out.mark) - STEP:
		out.t = G.sky.time  # возвращается
		out.told = false
		out.mark = d
	out.mark = maxf(float(out.mark), d)
	var ago := G.sky.time - float(out.t)
	if ago > term():
		_leave()
	elif ago > term() * 0.6 and not out.told:
		out.told = true
		G.say(Lang.t("Весть с «%s»: стоим %s, тебя не видно. Команда поговаривает, что ты не вернёшься") % [G.folk.fleet.title(s), place()], "bad")
		G.snd.ui("ui_no", -6.0)


func term() -> float:
	return LEFT if out.get("camp", false) else GONE


## Стоит ли где-то вдали от судна лагерь: отряда, команды другого судна или его собственная постель.
func _camps() -> bool:
	var p := G.flat(s.vessel.global_position)
	for o: Squad in [G.folk.squad] + G.folk.fleet.crews():
		if o != s and not o.camp.is_empty() and G.flat(o.camp.at).distance_to(p) > NEAR:
			return true
	var home := G.player.home
	if home == Vector3.INF or G.flat(home).distance_to(p) < NEAR or not (out.home as Array).is_empty() and home.distance_to(G.vec(out.home)) < 1.0:
		return false  # лёг он там ещё до отъезда: это старое место, а не стоянка
	for id in G.build.structure.near(home, 1.6):
		if (G.build.parts[id] as Build.Piece).fix in ["bed", "sling"]:
			return true
	return false


## Судно стоит у своего лагеря или домов на берегу.
func _at_home() -> bool:
	var p := G.flat(s.vessel.global_position)
	for o: Squad in [G.folk.squad] + G.folk.fleet.crews():
		if not o.camp.is_empty() and G.flat(o.camp.at).distance_to(p) < HOME and o != s:
			return true
		if o.cabins.houses.any(func(h: Dictionary) -> bool: return h.built and G.flat((h.t as Transform3D).origin).distance_to(p) < HOME):
			return true
	return false


## Игрока рядом нет, и тел у людей нет, а едят они по-прежнему: горячее с камбуза, потом что есть в трюме.
func _eat() -> void:
	for m: Dictionary in s.mates:
		if s.person(m) != null or m.has("held"):
			continue
		while G.sky.time - float(m.fed) > Squad.MEAL:
			var g := Galley.of(s.vessel)
			var ok := g != null and Galley.serve(g) != ""
			for id in Squad.EAT:
				ok = ok or Hold.take(s.vessel, id)
			if not ok:
				break
			m.fed = maxf(float(m.fed) + Squad.MEAL, G.sky.time - Squad.MEAL * 3.0)


## На сколько суток хватит еды.
func food() -> float:
	var g := Galley.of(s.vessel)
	return (Hold.food(s.vessel) + (Galley.count(g) if g else 0)) / maxf(1.0, s.heads() / Squad.MEAL)


## Где стоит: у знакомой деревни или в какой стороне от игрока.
func place() -> String:
	var p := s.vessel.global_position
	for v: Dictionary in G.folk.around(p, 3, true):
		if v.get("seen", false) and G.flat(v.p).distance_to(G.flat(p)) < 350.0:
			return Lang.t("у деревни %s") % v.name
	var d := p - G.player.global_position
	return Lang.t("в %d м, %s") % [roundi(G.flat(d).length() / 10.0) * 10, TalkScreen.side(d)]


## Строка для экрана отряда. Пусто - игрок рядом или судно в пути.
func note() -> String:
	if not s.sea or not is_instance_valid(s.vessel) or s.mates.is_empty() or s.go or G.flat(s.vessel.global_position).distance_to(G.flat(G.player.global_position)) < NEAR:
		return ""
	var n := floori(food())
	var t := Lang.t("Судно ждёт %s, людей %d, %s") % [place(), s.heads(), Lang.t("еды на %d %s") % [n, G.plural(n, Lang.t("день"), Lang.t("дня"), Lang.t("дней"))] if n > 0 else Lang.t("еды меньше чем на день")]
	if out.is_empty() or _camps() or _at_home():
		return t
	return t + Lang.t(". Уйдут через %s сут., если не вернёшься") % G.fmt(maxf(0.1, term() - (G.sky.time - float(out.t))))


## Не дождались. Втроём и больше уводят судно в родной порт, меньше - сходят на берег, а судно остаётся на якоре.
func _leave() -> void:
	var men := s.mates.filter(func(m: Dictionary) -> bool: return not m.has("held"))
	var name := G.folk.fleet.title(s)
	out = {}
	if men.size() >= Exodus.AFLOAT:
		var caps := men.filter(func(m: Dictionary) -> bool: return m.get("cap", false))
		var lead: Dictionary = caps[0] if not caps.is_empty() else men[0]
		var home: Dictionary = G.folk.villages.get(lead.get("village", ""), {})
		G.say(Lang.t("Команда «%s» решила, что ты не вернёшься, и увела судно домой") % name, "bad")
		if not home.is_empty():
			Exodus.bitter(home, "left")
		G.folk.exodus.count += s.heads()
		Mutiny.sail_home(s, lead, false)
	else:
		G.say(Lang.t("Команда «%s» решила, что ты не вернёшься, и сошла на берег. Судно стоит на якоре") % name, "bad")
		var land := Exodus.shore_near(s.vessel.global_position, 900.0)
		for m: Dictionary in s.mates:
			m.at = G.arr(land if land != Vector3.INF else G.player.global_position)
		s.vessel.moored = true
		var gone := s.mates.duplicate()
		for m: Dictionary in gone:
			m.erase("held")
		s.court.runs_clear()
		s.mates.clear()
		s.rest.clear()
		G.folk.exodus.count += gone.size()
		G.folk.exodus.depart(gone, G.vec(gone[0].at), "left", s.known.keys())
		G.folk.exodus.sour(gone, s)
	G.snd.ui("ui_no")


func save() -> Dictionary:
	return out.duplicate(true)


func restore(d: Dictionary) -> void:
	out = d
