class_name Ranks
extends RefCounted
## Рядовые большой команды. В полную силу живут LIVE человек (s.mates), остальные записаны в s.rest такими же записями: вид у них
## лёгкий, а работают они числом - у парусов, пушек и помп. Кто кем станет, меняют только wake, retire и fell.

const EVERY := 20.0  # с на заряд одной пушки одним человеком
const WAGE := 4.0  # суток
const PAIL := 0.004  # м3 воды в секунду с человека

var s: Squad
var lean := 1  # куда больше людей: 0 - к парусам, 1 - поровну, 2 - к пушкам
var hungry := 0.0  # сколько суток не ели
var _paid := -1.0  # когда платили жалованье
var _owe := 0  # сколько сроков не плачено
var _due := 0.0  # сколько порций задолжали
var _was := -1.0
var _load := 0.0


func _init(squad: Squad) -> void:
	s = squad


## Рабочие руки рядовых: голодные тянут вполсилы.
func arms() -> float:
	return s.rest.size() * (0.45 if starved() else 0.95)


func starved() -> bool:
	return hungry > Squad.MEAL * 2.0


func count(role: String) -> int:
	var n := 0
	for m: Dictionary in s.rest:
		n += int(m.role == role)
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


## Жалованье пришлым морякам: монета за WAGE суток. Два срока без денег - у берега уходит каждый пятый.
func _wages() -> void:
	if s.host != null:
		return
	var men := 0
	for m: Dictionary in s.mates + s.rest:
		men += int(m.get("press", false))
	if men == 0:
		_paid = -1.0
		_owe = 0
		return
	if _paid < 0.0:
		_paid = G.sky.time
	if G.sky.time - _paid < WAGE:
		return
	_paid = G.sky.time
	if s.count("coin") >= men:
		s.spend({"coin": men})
		_owe = 0
		G.say(Lang.t("Жалованье морякам: %d монет") % men)
		return
	_owe += 1
	if _owe < 2 or Complement.market(s.vessel.global_position if is_instance_valid(s.vessel) else s.depot).is_empty():
		G.say(Lang.t("Морякам нечем платить: в казне нужно %d монет") % men, "bad")
		return
	G.say(Lang.t("Без жалованья ушли моряки: %d") % pay_off(ceili(s.rest.size() * 0.2)), "bad")


# --- ход времени


func tick(dt: float) -> void:
	_eat()
	_wages()
	if s.rest.is_empty():
		return
	# Живых не осталось - старшие из рядовых принимают дело.
	while s.mates.size() < 6 and not s.rest.is_empty() and s.host == null:
		var m: Dictionary = s.rest[0]
		if s.depot != Vector3.INF:
			m.at = G.arr(s.depot)
		wake(m)
		m.role = ""
		m.role = s.wanted() if s.sea else ""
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
		worst.water = maxf(0.0, float(worst.water) - mini(s.rest.size(), 40) * PAIL * dt * (0.45 if starved() else 1.0))
		v.bilge.total(v)


## Судно погибло: рядовые выбираются на ближний берег и ждут там.
func wreck(p: Vector3) -> void:
	if s.rest.is_empty():
		return
	var b := Squad.bank_of(p, 160.0)
	if b != Vector3.INF:
		s.depot = b


func save() -> Dictionary:
	return {"rest": s.rest.map(func(m: Dictionary) -> Dictionary: return m.duplicate()), "lean": lean, "hungry": snappedf(hungry, 0.01), "paid": _paid, "owe": _owe} if not s.rest.is_empty() else {}


func restore(d: Dictionary) -> void:
	s.rest = d.get("rest", [])
	lean = int(d.get("lean", 1))
	hungry = float(d.get("hungry", 0.0))
	_paid = float(d.get("paid", -1.0))
	_owe = int(d.get("owe", 0))
