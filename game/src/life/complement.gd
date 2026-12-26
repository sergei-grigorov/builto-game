class_name Complement
## Сколько людей нужно судну. Мера игры - один человек за семь настоящих: у линейного первого ранга было около 850, здесь 120,
## у фрегата 300 - здесь 45, у торгового брига 8. Соотношения между судами верные, а числа посильны и миру, и телефону.
## low - меньше не справятся, work - полный ход, full - есть кому и паруса тянуть, и бить обоими бортами.

const BAND := 24  # столько ходит с игроком по земле и сходит с судна
const LIVE := 24  # столько людей рядом с игроком живут в полную силу, остальные - рядовые, см. Ranks
const CORE := 6  # старшие на судах, что от игрока дальше
const MANY := 8  # пушек больше - нужны люди сверх тех, что ведут судно
const ADVANCE := 2  # монет задатка моряку
const FRESH := 1.0  # за сколько суток в порт приходят новые

static var _was: Dictionary = {}  # судно -> [правка, счёт]


static func reckon(l: float, guns: int) -> Dictionary:
	var h := 1 if l < 10.0 else ceili((l - 5.0) / 2.6)
	var tall := 1.6 + clampf((l - 18.0) / 10.0, 0.0, 1.0)  # чем больше судно, тем больше мачт, реев и вахт
	var g := guns if guns > MANY else 0
	var work := maxi(h, ceili(g * 0.70))
	return {"low": maxi(maxi(1, ceili(h * 0.7)), ceili(g * 0.40)), "work": work, "full": maxi(maxi(work, 2), maxi(ceili(h * tall), roundi(g * 1.17)))}


## То же по настоящей команде n этого вида судна: каталог кладёт её в киль меткой souls. Малые суда жмём меньше, чем большие:
## иначе у шлюпа не осталось бы и одного матроса. 20 - 8, 100 - 25, 600 - 91, 850 - 118.
static func by(n: int) -> Dictionary:
	var full := maxi(2, roundi(0.933 * pow(n, 0.717)))
	var k := clampf(full / 40.0, 0.0, 1.0)
	return {"low": maxi(1, roundi(full * lerpf(0.5, 0.34, k))), "work": maxi(1, ceili(full * lerpf(0.72, 0.62, k))), "full": full}


## Счёт судна: метка crew = [наименьшая, рабочая, полная], иначе команда из каталога, иначе по длине и пушкам.
static func of(v: Vehicle) -> Dictionary:
	if v.has_meta("crew"):
		var c: Array = v.get_meta("crew")
		return {"low": int(c[0]), "work": int(c[1]), "full": int(c[2])}
	var was: Array = _was.get(v.get_instance_id(), [])
	if not was.is_empty() and int(was[0]) == v.rev:
		return was[1]
	if _was.size() > 40:
		_was.clear()
	var out := {}
	for p in v.parts:
		if int(p.data.get("souls", 0)) > 0:
			out = by(int(p.data.souls))
			break
	if out.is_empty():
		out = reckon(v._len, guns(v))
	_was[v.get_instance_id()] = [v.rev, out]
	return out


static func guns(v: Vehicle) -> int:
	var n := 0
	for p in v.parts:
		n += int(p.item == "cannon")
	return n


## Сколько людей берёт судно: полная команда, а малое - до двадцати четырёх, как и отряд.
static func berths(v: Vehicle) -> int:
	return maxi(BAND, int(of(v).full))


## Больше сюда не взять.
static func crowded(s: Squad) -> bool:
	return s.heads() >= (berths(s.vessel) if s.sea and is_instance_valid(s.vessel) else BAND)


## Сколько людей этой команды живёт в полную силу: у того, кто ближе к игроку, LIVE, у прочих судов только старшие.
static func live(s: Squad) -> int:
	if not s.sea or not is_instance_valid(s.vessel):
		return LIVE
	var d := s.vessel.global_position.distance_to(G.player.global_position)
	for c in G.folk.fleet.crews():
		if c != s and is_instance_valid(c.vessel) and c.heads() > 0 and c.vessel.global_position.distance_to(G.player.global_position) < d:
			return CORE
	return LIVE


## Чем плохо, что людей мало. Пусто - хватает.
static func short(s: Squad) -> String:
	if not is_instance_valid(s.vessel):
		return ""
	var c := of(s.vessel)
	var n := s.heads() + 1
	if n < int(c.low):
		return Lang.t("Людей мало: %d, а нужно хотя бы %d. Судно еле ползёт") % [n, c.low]
	if n * 10 < int(c.work) * 7:
		return Lang.t("Мало людей: паруса ставим почти вдвое дольше")
	return ""


## Сколько пушек разом есть кому навести и выпалить.
static func salvo(s: Squad, v: Vehicle) -> int:
	return maxi(4, ceili(float((s.heads() if s else 0) + 1) / maxf(1.0, float(of(v).work)) * guns(v)))


# --- набор


static func _gone(v: Dictionary) -> int:
	var q: Dictionary = v.get("press", {})
	return roundi(float(q.get("n", 0)) * clampf(1.0 - (G.sky.time - float(q.get("t", -99.0))) / FRESH, 0.0, 1.0))


## Сколько моряков без места ждут судна в этом порту. Это пришлые, а не жители: деревня от набора не пустеет.
static func pool(v: Dictionary) -> int:
	if v.is_empty() or v.has("empty") or int(v.get("rep", 0)) < 0:
		return 0
	var done: Array = v.get("done", [])
	var most := 120 if v.get("city", false) else 40 if v.get("town", false) else 0
	if done.has("port") or done.has("wharf"):
		most = maxi(most + 24, 32)
	elif done.has("pier") or done.has("pub"):
		most = maxi(most, 8)
	return maxi(0, most - _gone(v))


## Где набирать: ближняя деревня с причалом или кабаком.
static func market(p: Vector3) -> Dictionary:
	var best := {}
	var bd := 170.0
	for v in G.folk.around(p, 1, true):
		var d := G.flat(v.p).distance_to(G.flat(p))
		if d < bd and pool(v) > 0:
			bd = d
			best = v
	return best


## Задаток одному. Где о капитане говорят хорошо, идут дешевле.
static func fee(v: Dictionary) -> int:
	return ADVANCE - int(int(v.get("rep", 0)) >= 60)


## Записать до n моряков: отдаёт их записи. Платит казна отряда, чего не хватит - кошель игрока. Они ещё в порту: дорогу до судна
## ведёт Passage.
static func enlist(s: Squad, v: Dictionary, n: int) -> Array:
	var purse := s.count("coin") + G.player.bag.count("coin")
	n = mini(mini(n, pool(v)), purse / fee(v))
	if n <= 0:
		return []
	var due := n * fee(v)
	var own := mini(due, s.count("coin"))
	if own > 0:
		s.spend({"coin": own})
	if due > own:
		G.player.bag.take("coin", due - own)
	v.press = {"n": _gone(v) + n, "t": snappedf(G.sky.time, 0.0001)}
	var out := []
	for k in n:
		var m := sailor(v, s)
		m.ashore = true
		s.rest.append(m)
		out.append(m)
	s.ranks.share()
	return out


## Запись моряка: номера пришлых идут с пяти тысяч, с жителями не путаются.
static func sailor(v: Dictionary, _s: Squad = null) -> Dictionary:
	var i := int(v.get("sailed", 5000))
	while Kin.woman(v, i):
		i += 1
	v.sailed = i + 1
	return {"village": v.id, "index": i, "name": Person.name_of(v, i), "trade": "hunt", "role": "sail", "job": "follow", "work": "sailor", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(v.get("fire", v.p)), "since": G.sky.time, "near": G.sky.time, "press": true}
