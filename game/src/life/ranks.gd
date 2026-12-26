class_name Ranks
extends RefCounted
## Рядовые большой команды. В полную силу живут LIVE человек (s.mates), остальные записаны в s.rest такими же записями: вид у них
## лёгкий, а работают они числом - у парусов, пушек и помп. Кто кем станет, меняют только wake, retire и fell.

const EVERY := 20.0  # с на заряд одной пушки одним человеком
const PAIL := 0.004  # м3 воды в секунду с человека

var s: Squad
var lean := 1  # куда больше людей: 0 - к парусам, 1 - поровну, 2 - к пушкам
var hungry := 0.0  # сколько суток не ели
var _due := 0.0  # сколько порций задолжали
var _was := -1.0
var _load := 0.0


func _init(squad: Squad) -> void:
	s = squad


## Рабочие руки рядовых: голодные тянут вполсилы.
func arms() -> float:
	return s.passage.aboard().size() * (0.45 if starved() else 0.95)


func starved() -> bool:
	return hungry > Squad.MEAL * 2.0


func count(role: String) -> int:
	var n := 0
	for m: Dictionary in s.rest:
		n += int(m.role == role and not m.get("ashore", false))
	return n


## Разделить людей между парусами и пушками: к пушке не больше двух.
func share() -> void:
	var guns := Complement.guns(s.vessel) if is_instance_valid(s.vessel) else 0
	var n := mini(roundi(s.rest.size() * float([0.2, 0.5, 0.75][lean])), guns * 2)
	for i in s.rest.size():
		s.rest[i].role = "gun" if i < n else "sail"


# --- кто живёт в полную силу


## Можно ли убрать в рядовые: на нём ничего не держится, и своей истории сейчас нет.
static func plain(m: Dictionary) -> bool:
	if m.role in ["helm", "cook", "carp"] or int(m.get("team", 0)) > 0:
		return false
	for k: String in ["cap", "chief", "held", "out", "watch", "haul_away", "foray", "halt", "catch", "owes", "back", "away", "wait"]:
		if m.has(k) and (not m[k] is bool or m[k]):
			return false
	return true


## Рядовой стал настоящим. Тело ставит тот, кто позвал.
func wake(m: Dictionary) -> void:
	_drop(m)
	m.fed = G.sky.time - minf(hungry, Squad.MEAL)
	m.use = G.sky.time
	s.mates.append(m)


## Настоящий стал рядовым. Тело к этому часу уже убрано.
func retire(m: Dictionary) -> void:
	s.mates.erase(m)
	if m.role != "gun":
		m.role = "sail"
	s.rest.append(m)


func fell(m: Dictionary) -> void:
	_drop(m)


func _drop(m: Dictionary) -> void:
	for i in s.rest.size():
		if is_same(s.rest[i], m):
			s.rest.remove_at(i)
			return


## Рассчитать n рядовых: уходят те, кто пришёл последним.
func pay_off(n: int) -> int:
	n = mini(n, s.rest.size())
	for k in n:
		var m: Dictionary = s.rest.pop_back()
		var v: Dictionary = G.folk.villages.get(m.village, {})
		if not v.is_empty():
			Kin.back(v, m)
	share()
	return n


## Все рядовые переходят в другое место.
func pass_to(to: Squad) -> void:
	while not s.rest.is_empty() and not Complement.crowded(to):
		to.rest.append(s.rest.pop_front())
	to.ranks.share()


# --- дело на суше


const RATE: Dictionary = {"log": 150.0, "stone": 60.0, "food": 90.0, "fiber": 40.0, "plank": 40.0}  # с на одну штуку одним человеком
const TRADE: Dictionary = {"wood": "log", "mine": "stone", "hunt": "food", "cook": "food", "build": "plank"}
var _got: Dictionary = {}


## Рядовые добывают числом. Лес при этом убывает взаправду: падает дерево, которого игрок сейчас не видит.
func _toil(dt: float) -> void:
	if s.host != null or s.depot == Vector3.INF or G.sky.hour() < 5.5 or G.sky.hour() > 21.0:
		return
	var men := {}
	for m: Dictionary in s.passage.ashore() if s.sea else s.rest:
		if m.has("foray"):
			continue
		var what := str(TRADE.get(m.get("trade", ""), "")) if m.job in ["own", "stock"] else str(m.job)
		if RATE.has(what):
			men[what] = int(men.get(what, 0)) + 1
	for what: String in men:
		_got[what] = float(_got.get(what, 0.0)) + dt * int(men[what]) / float(RATE[what]) * (0.45 if starved() else 1.0)
		var n := int(_got[what])
		if what == "log":
			if n >= 3:
				_got[what] = float(_got[what]) - 3.0
				if _tree():
					s.add("log", 3)
		elif n >= 1:
			_got[what] = float(_got[what]) - n
			if what == "plank":
				var logs := mini(ceili(n / 6.0), s.count("log"))
				if logs > 0:
					s.spend({"log": logs})
					s.add("plank", mini(n, logs * 6))
			elif what == "food":
				s.add("berries", n)
			else:
				s.add(what, n)


## Во сколько раз быстрее идёт дело, когда рядом те же руки: рядом с одним помещаются ещё двое.
func help(m: Dictionary) -> float:
	return float(_help.get(m.job, 1.0)) if not RATE.has(m.job) else 1.0


var _help: Dictionary = {}


func _count_help() -> void:
	_help = {}
	if s.sea and not s.ashore:
		return
	var own := {}
	var more := {}
	for m: Dictionary in s.mates:
		own[m.job] = int(own.get(m.job, 0)) + 1
	for m: Dictionary in s.passage.ashore() if s.sea else s.rest:
		if not m.has("foray"):
			more[m.job] = int(more.get(m.job, 0)) + 1
	for job: String in more:
		if own.has(job):
			_help[job] = 1.0 + minf(2.0, float(more[job]) / float(own[job])) * (0.45 if starved() else 1.0)


func _tree() -> bool:
	for k: Vector2i in G.flora._near:
		for o: Dictionary in G.flora._near[k].items:
			var d: Dictionary = FloraDefs.LIST[o.k]
			if d.t != "tree" or float(d.len) < 3.0 or G.flora.gone.has(o.id) or G.flat(o.p).distance_to(G.flat(s.depot)) > 160.0:
				continue
			if G.flat(o.p).distance_to(G.flat(G.player.global_position)) < 22.0 or Brain.seen(o.p + Vector3(0, 3, 0), 400.0) or Gossip.theirs(o.p, "pen"):
				continue
			G.flora.remove(o, 0)
			return true
	return false


# --- ход времени


func tick(dt: float) -> void:
	_eat()
	s.passage.tick(dt)
	if s.rest.is_empty():
		_help = {}
		return
	# Живых не осталось - старшие из рядовых принимают дело.
	while s.mates.size() < 6 and not s.rest.is_empty() and s.host == null:
		var m: Dictionary = s.rest[0]
		if s.depot != Vector3.INF:
			m.at = G.arr(s.depot)
		wake(m)
		m.role = ""
		m.role = s.wanted() if s.sea else ""
	_count_help()
	if not s.sea or s.ashore:
		_toil(dt)
	if s.sea and is_instance_valid(s.vessel):
		_serve_guns(dt)
		_pump(dt)


func _eat() -> void:
	var now := G.sky.time
	var gone := clampf(now - _was, 0.0, 30.0) if _was >= 0.0 else 0.0
	_was = now
	if s.rest.is_empty() or s.host != null:
		_due = 0.0
		hungry = 0.0
		return
	_due += gone / s.meal() * s.rest.size()
	var want := int(_due)
	if want < 1:
		return
	_due -= want
	var got := 0
	var v := s.vessel if s.sea and is_instance_valid(s.vessel) else null
	var g := Galley.of(v) if v else null
	while got < want and g and Galley.count(g) > s.mates.size() and Galley.serve(g) != "":
		got += 1
	for id in Squad.EAT:
		if got >= want:
			break
		if v:
			got = want - Hold.take_many(v, id, want - got)
		var k := mini(want - got, s.count(id))
		if k > 0:
			s.spend({id: k})
			got += k
	# За эти порции прошло want / людей приёмов пищи: недоели - голод копится, поели - проходит втрое быстрее.
	var span := Squad.MEAL * want / s.rest.size()
	var part := float(got) / want
	hungry = clampf(hungry + span * (1.0 - part) - span * 3.0 * part, 0.0, 3.0)


func _serve_guns(dt: float) -> void:
	var men := count("gun")
	if men == 0:
		return
	_load = minf(_load + dt * men / EVERY * (0.45 if starved() else 1.0), 6.0)
	for p in s.vessel.battery.guns:
		if _load < 1.0:
			return
		if p.data.get("load", false):
			continue
		if Stock.charge(s.vessel, p) <= 0.0:
			_load = 0.0
			return
		p.data.load = true
		s.vessel.battery.loaded(p)
		_load -= 1.0


## Вода в трюме: свободные встают к помпам и вёдрам цепью. Самую течь заделывает Repair.
func _pump(dt: float) -> void:
	var v := s.vessel
	if v.water < 0.03:
		return
	var worst := {}
	for r: Dictionary in v.bilge.rooms:
		if worst.is_empty() or float(r.water) > float(worst.water):
			worst = r
	if not worst.is_empty():
		worst.water = maxf(0.0, float(worst.water) - mini(s.passage.aboard().size(), 40) * PAIL * dt * (0.45 if starved() else 1.0))
		v.bilge.total(v)


func save() -> Dictionary:
	return {"rest": s.rest.map(func(m: Dictionary) -> Dictionary: return m.duplicate()), "lean": lean, "hungry": snappedf(hungry, 0.01)} if not s.rest.is_empty() else {}


func restore(d: Dictionary) -> void:
	s.rest = d.get("rest", [])
	lean = int(d.get("lean", 1))
	hungry = float(d.get("hungry", 0.0))
