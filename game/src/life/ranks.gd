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


# --- ход времени


func tick(dt: float) -> void:
	_eat()
	s.passage.tick(dt)
	if s.rest.is_empty():
		return
	# Живых не осталось - старшие из рядовых принимают дело.
	while s.sea and s.mates.size() < Complement.CORE and s.host == null and is_instance_valid(s.vessel) and not s.passage.aboard().is_empty():
		var m: Dictionary = s.passage.aboard()[0]
		if s.depot != Vector3.INF:
			m.at = G.arr(s.depot)
		wake(m)
		m.role = ""
		m.role = s.wanted() if s.sea else ""
	_thin()
	if s.sea and is_instance_valid(s.vessel):
		_serve_guns(dt)
		_pump(dt)


## Лишних живых по одному возвращают в рядовые, пока на них не смотрят.
func _thin() -> void:
	if not s.sea or s.ashore or not is_instance_valid(s.vessel) or not s.boats.is_empty() or s.mates.size() <= Complement.live(s):
		return
	for i in range(s.mates.size() - 1, -1, -1):
		var m: Dictionary = s.mates[i]
		var q := s.person(m)
		if not plain(m) or q and ((q.brain as Mate).mourn != null or not s._aboard(q) or q.global_position.distance_to(G.player.global_position) < 12.0 or Brain.seen(q.global_position + Vector3(0, 1, 0), 120.0)):
			continue
		if q:
			m.at = G.arr(q.global_position)
			s._free(q)
			G.folk.people.erase(q)
			q.queue_free()
		retire(m)
		return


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
