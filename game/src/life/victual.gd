class_name Victual
extends RefCounted
## Пропитание отряда. Запас держат по числу ртов: весной и летом дня на три-четыре, с осени сразу на всю зиму - зимой ни ягод, ни кореньев.
## Отвечает за него повар: кормить своих ему важнее любого приказа. Видит, что еды меньше, чем на сутки, - зовёт с собой свободного
## добытчика, сперва на охоту, а нет дичи - собирать; нет добытчика - идёт сам. Жалуется, только если добыть и вправду нечего.

const AHEAD: Array[float] = [3.0, 4.0, 8.0, 3.0]  # на сколько суток держат еды: весна, лето, осень, зима
const LOW := 1.0  # меньше, чем на столько суток, - пора добывать
const WELL := 2.0  # а на столько - добытчик возвращается к своим делам
const REACH := 70.0  # дальше за зверем не ходят
const FIERCE := 13  # кто бьёт сильнее, на того не охотятся
const HOME := 40.0  # повара, что стоит на посту или идёт за игроком, дело отвлекает не дальше этого от лагеря
# Отсюда повара не отрывают: собираются в дорогу или уже ушли.
const AWAY: Array[String] = ["cutter", "load", "strike", "stow", "freight", "trade", "boats", "raft"]

var s: Squad
var _barren := -1.0  # когда в последний раз не нашли ничего
var _told := -1.0


func _init(of: Squad) -> void:
	s = of


# --- сколько есть и сколько нужно


## Сколько порций держат впрок.
func goal() -> int:
	return maxi(40, roundi(s.heads() / Squad.MEAL * AHEAD[G.sky.season()]))


## Вся еда: готовая, сырая, на столе, в своих шлюпках и в трюме, если судно тут же.
func stock() -> int:
	var n := s._food() + s.raw_food() + s.feast.left()
	if s.sea and is_instance_valid(s.vessel) and (s.depot == Vector3.INF or s.depot.distance_to(s.vessel.global_position) < 160.0):
		var g := Galley.of(s.vessel)
		n += Hold.food(s.vessel) + (Galley.count(g) if g else 0)
	if s.depot == Vector3.INF:
		return n
	var whole := Kitchen.game(s)
	n += whole.meat_left if whole else 0  # туша ждёт вертела
	for v: Vehicle in Stowage.stores(s, s.depot):
		for id: String in Stowage.things(v):
			n += int(Stowage.things(v)[id]) if id in Squad.EAT or Hold.RAW.has(id) else 0
	return n


## На сколько суток её хватит.
func days() -> float:
	return stock() * s.meal() / maxi(1, s.heads())


## Для экрана отряда.
func note() -> String:
	var d := days()
	var text := Lang.t("Еды на %s дн.") % G.fmt(snappedf(d, 0.1))
	return text + (" " + Lang.t("Зимой ничего не растёт, держите хотя бы на 7") if G.sky.season() == 2 and d < float(Sky3D.SEASON_DAYS) else "")


# --- повар


static func is_cook(q: Squad, m: Dictionary) -> bool:
	return str(m.role if q.sea else m.get("trade", "")) == "cook"


func _hungry(own: bool) -> bool:
	return (not Kitchen._raw(s).is_empty() or Kitchen.game(s) != null) and s.feast.short() >= (1 if own else maxi(1, s.feast.want() / 3))


## Стоит ли оторвать повара от поста или от дороги за игроком: лагерь рядом, день, а кормить людей нечем.
func calls(b: Mate, q: Person) -> bool:
	var m := b.m
	if s.host != null or not m.job in ["stay", "guard", "follow"] or not is_cook(s, m) or s.depot == Vector3.INF:
		return false
	if b.feeds and (not q._steps.is_empty() or b._wait <= 0.0):
		return true  # занят едой или вот-вот решит, с чего начать
	b.feeds = false
	var from := G.player.global_position if m.job == "follow" else q.global_position
	if Time.get_ticks_msec() < b.feeds_at or Mate.late() or G.flat(from - s.depot).length() > HOME:
		return false
	b.feeds_at = Time.get_ticks_msec() + 2500
	b.feeds = _hungry(false) or days() < LOW
	if b.feeds:
		b._wait = 0.0
	return b.feeds


## Дело повара: сготовить, чего не хватает, или добыть. Пусто - люди сыты, можно вернуться к приказу.
func duty(q: Person) -> Array:
	var m := (q.brain as Mate).m
	if s.host != null or not is_cook(s, m) or m.job in AWAY or m.has("haul_away") or s.depot == Vector3.INF or s.feast._packing() or G.flat(q.global_position - s.depot).length() > 120.0:
		return []
	if _hungry(m.job == "own"):
		var stew := Kitchen.mess(s, q)
		if not stew.is_empty():
			return stew
	return provide(q) if days() < LOW else []


## Еды мало: позвать добытчика и идти вместе, а некого - одному.
func provide(q: Person) -> Array:
	var o := _helper(q)
	if not o.is_empty():
		var man := s.person(o)
		return [{"go": man.global_position, "track": man, "r": 2.4, "do": "talk", "t": 1.4, "face": man.global_position, "carry": "", "wait": 40.0, "fn": func() -> void:
			if not o.job in ["own", "stock"] and not s.agenda.lends(o):
				return
			o.chore = G.sky.time + 0.6
			var p := s.person(o)
			if p and not p._load.visible:
				s._free(p)
			G.say(Lang.t("%s: %s, еды на %s дн. Пойдём за дичью") % [q.pname, o.name, G.fmt(snappedf(days(), 0.1))])}]
	return forage(q)


## Свободный добытчик поближе, которого ещё не звали.
func _helper(q: Person) -> Dictionary:
	var best := {}
	var bd := 60.0
	for m: Dictionary in s.mates:
		var p := s.person(m)
		if p == null or p == q or m.has("chore") or not m.job in ["own", "stock"] and not s.agenda.lends(m) or m.get("away", false) or m.get("out", false) or m.has("foray") or m.has("haul_away") or p.dead or p.state == "sleep":
			continue
		if str(Squad.LIKE.get(m.role, "hunt") if s.sea else m.get("trade", "hunt")) == "hunt" and p.global_position.distance_to(q.global_position) < bd:
			bd = p.global_position.distance_to(q.global_position)
			best = m
	return best


## Позвал ли его повар: тогда сперва еда.
func chore(q: Person, m: Dictionary) -> Array:
	if not m.has("chore"):
		return []
	if G.sky.time > float(m.chore) or days() >= WELL:
		m.erase("chore")
		return []
	return forage(q)


# --- добыть


## Сперва охота, а нет дичи - что растёт.
func forage(q: Person) -> Array:
	var out := hunt(q)
	if out.is_empty():
		out = s._pick(q, "food")
	if out.is_empty():
		_nothing(q)
	return out


## Сперва собрать, что растёт: так заготавливают не спеша. Не растёт ничего - на охоту.
func gather(q: Person) -> Array:
	var out := s._pick(q, "food")
	if out.is_empty():
		out = hunt(q)
	if out.is_empty() and days() < LOW:
		_nothing(q)
	return out


func _nothing(q: Person) -> void:
	_barren = G.sky.time
	if s.host == null and days() < LOW and G.sky.time > _told + 0.5:
		_told = G.sky.time
		G.say(Lang.t("%s: ни дичи, ни ягод рядом не осталось, а еды на %s дн. Перейти бы на новое место или купить") % [q.pname, G.fmt(snappedf(days(), 0.1))], "bad")


## Искали и не нашли: только тогда о еде и говорят вслух.
func barren() -> bool:
	return _barren >= 0.0 and G.sky.time - _barren < 0.1


func hunt(q: Person) -> Array:
	if stock() >= goal():
		return []
	var prey: Creature = null
	var bd := REACH
	for c in G.fauna.list:
		if c.dead or c.tame or c.own != "" or c.has_meta("hunted") or int(c.d.get("meat", 0)) < 1 or int(c.d.get("dmg", 0)) > FIERCE or G.world.water_level(c.global_position.x, c.global_position.z) > c.global_position.y:
			continue
		var d := c.global_position.distance_to(q.global_position)
		if d < bd:
			bd = d
			prey = c
	if prey == null:
		return []
	var i := prey.get_instance_id()  # зверя могли уже разделать и убрать: шаг помнит номер
	prey.set_meta("hunted", true)  # второй охотник пойдёт за другим
	var free := func() -> void:
		var it := instance_from_id(i) as Creature
		if it:
			it.remove_meta("hunted")
	var at := prey.global_position
	var out: Array = []
	for k in 3:
		out.append({"go": at, "track": prey, "r": 12.0, "do": "aim", "t": 1.5, "face": at, "carry": "", "undo": free, "fn": func() -> void:
			var it := instance_from_id(i) as Creature
			if it and not it.dead:
				var from := q.global_position + Vector3(0, 1.4, 0)
				var to := it.global_position + Vector3(0, it.height() * 0.5, 0) - from
				Shot.fire(from + to.normalized() * 0.6, to.normalized() * 30.0, "arrow", 0.0, q)
				G.snd.at("bow", from)
				it.hurt(60.0, from, q)})
	out.append({"go": at, "track": prey, "r": 2.0, "do": "cut", "tool": "knife", "t": 3.0 if Kitchen.fits(prey.kind) else 5.0, "face": at, "carry": "", "undo": free, "fn": func() -> void:
		var it := instance_from_id(i) as Creature
		if it == null:
			return
		if not it.dead or it.meat_left < 1:
			free.call()
			return
		_dress(q, it)})
	return out


## Разделать добычу. Небольшого несут целиком, если повар зажарит его сейчас; прочих режут на месте, а от крупных берут, сколько унесут.
func _dress(q: Person, it: Creature) -> void:
	if Kitchen.fits(it.kind) and Kitchen.chef(s) and s.feast.short() > 0 and Kitchen.game(s) == null:
		var st := it.as_load()
		var lay := func() -> void:
			var o := q.global_position + q.global_basis.z * -0.8
			G.fauna.lay(st, Vector3(o.x, G.world.top(o.x, o.z) + 0.05, o.z))
		q._steps.assign([{"go": s._by_depot(q), "r": 1.9, "do": "drop", "t": 0.8, "face": s.depot, "carry": "beast", "beast": st, "undo": lay, "fn": lay}])
	else:
		var n := it.meat_left if Kitchen.fits(it.kind) else maxi(1, it.meat_left / 2)
		var hide := 0 if it.skinned else int(it.d.get("hide", 0))
		var id := "poultry" if it.d.has("poultry") else "meat"
		var step := s._put_step(q, id, n, "carcass")
		if hide > 0:
			var put: Callable = step.fn
			step.fn = func() -> void:
				s.add("hide", hide)
				put.call()
		q._steps.assign([step])
	G.fauna.list.erase(it)
	it.queue_free()
