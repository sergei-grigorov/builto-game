class_name Outpost
extends RefCounted
## Жильё у стройки. Судно строят днями, и ходить ночевать за полверсты незачем. Взялся за него весь отряд - прежний лагерь снимают и
## разбивают заново рядом со стапелем. Строит часть людей - у стройки встаёт второй лагерь, со своим костром и шалашами, а в прежнем
## живут остальные: там еда, там же повар. Лес и доски, пока стройка идёт, лежат у неё.
##
## Второй лагерь устроен так же, как первый: тот же код ставит, считает места и снимает, просто на это время у отряда подменяют
## лагерь и склад, см. inside.

const CLOSE := 45.0  # до такой дали на стройку ходят из лагеря
const STEADY := 12  # с: столько раздача дел должна продержаться, прежде чем людям собирать вещи
const OVER := 0.25  # суток у стройки никого - второй лагерь снимают
const SITE: Array[String] = ["ship", "timber", "slip", "keel", "ribs", "skin", "deck", "scaffold", "unscaf"]  # это дела у стапеля
const LENT: Array[String] = ["boats", "raft", "house", "mine", "make"]  # а на это склад только одалживают
const WOOD: Array[String] = ["log", "log_birch", "log_clean", "plank", "beam", "bamboo", "stick"]  # это лежит у стройки

var s: Squad
var camp: Dictionary = {}  # второй лагерь, как Squad.camp
var depot := Vector3.INF
var men: Array = []  # кто в нём живёт, см. Court.key
var busy := false  # сейчас считают по второму лагерю
var _hut := {}
var _pitcher: Variant = null
var _beds: Array = []
var _beds_at := 0
var _view: Stash = null
var _sign := 0
var _same := 0  # сколько секунд раздача дел не меняется
var _was := ""
var _last := -1.0  # когда у стройки были люди
var _told := Vector3.INF  # о какой стройке уже сказали
var _share := {}  # какую долю последней минуты человек строит: дела в очереди меняются, а жильё из-за этого не меняют


## Лес и доски у стройки: запас у отряда один, лежит он в двух местах.
class Woodpile extends Stash:
	var post: Outpost

	func store() -> Vector3:
		return post.depot

	func shown(what: String) -> int:
		return squad.front.shown(what, false) if what in Outpost.WOOD else 0


func _init(of: Squad) -> void:
	s = of


func on() -> bool:
	return busy or not camp.is_empty()


func has(m: Dictionary) -> bool:
	return not men.is_empty() and on() and men.has(Court.key(m))


## Посчитать так, будто лагерь и склад отряда - те, что у стройки.
func inside(fn: Callable) -> Variant:
	if busy:
		return fn.call()
	_swap()
	busy = true
	var out: Variant = fn.call()
	busy = false
	_swap()
	return out


func _swap() -> void:
	var was := [s.camp, s.depot, s._hut, s._pitcher, s._beds, s._beds_at]
	s.camp = camp
	s.depot = depot
	s._hut = _hut
	s._pitcher = _pitcher
	s._beds = _beds
	s._beds_at = _beds_at
	camp = was[0]
	depot = was[1]
	_hut = was[2]
	_pitcher = was[3]
	_beds = was[4]
	_beds_at = was[5]


# --- раз в секунду


static func _builds(m: Dictionary) -> bool:
	return m.job in SITE


## Строит ли он всё время, а не зашёл помочь. Закреплённый за стройкой - её человек сразу.
func _resident(m: Dictionary) -> bool:
	return float(_share.get(Court.key(m), 0.0)) > (0.35 if has(m) else 0.6)


func _count() -> void:
	for m: Dictionary in s.mates:
		var k := Court.key(m)
		var e: Dictionary = s.agenda.by_id(int(m.get("affair", 0)))
		var at: bool = _builds(m) or not m.has("off") and not m.job in Agenda.REST and not e.is_empty() and e.job in SITE
		_share[k] = move_toward(float(_share.get(k, 0.0)), 1.0 if at else 0.0, 0.05)


func tick() -> void:
	if s.host != null or s.sea:
		return
	_draw()
	if s.camp.is_empty():
		if on():
			_swap()  # прежний лагерь сняли или отобрали: остался этот
			men = []
		return
	_home()
	var y := s.yard
	var l := float(y.o.get("l", 0.0))
	_count()
	var hands := s.mates.filter(_resident)
	if not hands.is_empty():
		_last = G.sky.time
	if y.at == Vector3.INF or l <= Vehicle.BOAT or hands.is_empty():
		if on() and (y.at == Vector3.INF or G.sky.time - _last > OVER):
			close()
		_same = 0
		return
	_tell(y.at)
	if G.flat(y.at - (s.camp.at as Vector3)).length() < CLOSE + l * 0.5 or s.camp.has("site") and G.flat(y.at - (s.camp.site as Vector3)).length() < 20.0:
		if on():
			close()
		return
	# Кто остаётся жить в прежнем лагере. Кто идёт с игроком или ушёл по делу, тот в нём и так не живёт.
	var rest := s.mates.filter(func(m: Dictionary) -> bool: return not _resident(m) and m.job != "follow" and not m.has("foray") and not m.has("held"))
	# Повар кормит прежний лагерь, пока там есть кого кормить.
	var go := hands.filter(func(m: Dictionary) -> bool: return rest.is_empty() or not Victual.is_cook(s, m)).map(func(m: Dictionary) -> String: return Court.key(m))
	var now := "%s%s" % [rest.is_empty(), go]
	_same = _same + 1 if now == _was else 0
	_was = now
	if _same < STEADY or go.is_empty() or s.mates.any(func(m: Dictionary) -> bool: return m.job in ["load", "stow", "strike"]):
		return
	if rest.is_empty():
		if on():
			# Взялись все: второй лагерь становится единственным.
			_swap()
			inside(func() -> void: s.strike_camp(true))
			men = []
			G.say(Lang.t("%s: теперь строим все, живём у стройки. Старый лагерь снимаем") % s.word(), "ok")
		else:
			_move(y.at, l)
	elif on():
		if men != go:
			men = go
			camp.erase("full")
			camp.erase("slung")
	else:
		_open(y.at, l, go)


## Склад, который на время уносили к шлюпке или шахте, возвращают в лагерь, когда там закончили.
func _home() -> void:
	if not s.camp.has("store") or not s.camp.get("lent_store", false) or G.flat(s.depot - (s.camp.store as Vector3)).length() < 1.0:
		return
	if not s.mates.any(func(m: Dictionary) -> bool: return m.job in LENT or not on() and m.job in SITE):
		s.depot = s.camp.store
		s.camp.erase("lent_store")


## Где будет стройка: ушли выбирать место - говорят, куда.
func _tell(c: Vector3) -> void:
	if _told != Vector3.INF and G.flat(_told - c).length() < 12.0:
		return
	_told = c
	var way := (c - G.player.global_position) * Vector3(1, 0, 1)
	if way.length() > 18.0:
		G.say(Lang.t("%s: стройка в %d м %s. Место отметили на карте") % [s.word(), ceili(way.length()), Vehicle.side_of(way.normalized())], "ok")


## Сухое ровное место у стройки, подальше от воды и не под самым бортом.
func _near(c: Vector3, l: float) -> Vector3:
	var best := c
	var least := INF
	for r: float in [l * 0.5 + 14.0, l * 0.5 + 22.0]:
		for i in 16:
			var d := Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0))
			var p := c + d * r
			p.y = G.world.top(p.x, p.z)
			if G.world.water_level(p.x, p.z) > -900.0 or G.world.water_level(p.x + d.x * 8.0, p.z + d.z * 8.0) > -900.0:
				continue
			var cost := absf(p.y - c.y) * 2.0 + r * 0.3 + G.flat(p - G.player.global_position).length() * 0.05
			if cost < least:
				least = cost
				best = p
	return best


func _move(c: Vector3, l: float) -> void:
	var old := [s.camp, s.depot]
	s.camp = {}
	var bad := s.make_camp(_near(c, l), true)
	if bad != "":
		s.camp = old[0]
		s.depot = old[1]
		s.camp.site = c  # встать у стройки негде: живут, где жили
		G.say(Lang.t("%s: у стройки лагерю места нет, ночевать ходим в прежний") % s.word())
		return
	var fresh := [s.camp, s.depot]
	s.camp = old[0]
	s.depot = (old[0] as Dictionary).get("store", old[1])
	s.strike_camp(true)
	s.camp = fresh[0]
	s.depot = fresh[1]
	s.camp.site = c
	G.say(Lang.t("%s: до стройки %d м, переносим туда лагерь. Старый снимаем") % [s.word(), int(G.flat(c - ((old[0] as Dictionary).at as Vector3)).length())], "ok")


func _open(c: Vector3, l: float, who: Array) -> void:
	var at := _near(c, l)
	men = who
	var bad: String = inside(func() -> String: return s.make_camp(at, true))
	if bad != "":
		men = []
		s.camp.site = c
		G.say(Lang.t("%s: у стройки лагерю места нет, ночевать ходим в прежний") % s.word())
		return
	camp.site = c
	if s.camp.has("store"):
		s.depot = s.camp.store
		s.camp.erase("lent_store")
	G.say(Lang.t("%s: у стройки ставим второй лагерь, жить в нём будут %d") % [s.word(), men.size()], "ok")


## Стройка кончена: второй лагерь снимают, люди возвращаются в прежний.
func close() -> void:
	if not on():
		return
	inside(func() -> void: s.strike_camp(true))
	men = []
	camp = {}
	depot = Vector3.INF
	_same = 0
	G.say(Lang.t("%s: лагерь у стройки снимаем, возвращаемся в прежний") % s.word(), "ok")


func _draw() -> void:
	if not on():
		if _view:
			_view.queue_free()
			_view = null
			s._sign = 0
		return
	var now := hash([s.store, s.front.stamp(), depot, depot.distance_to(G.player.global_position) < Stash.REACH])
	if now == _sign and _view:
		return
	_sign = now
	if _view == null:
		var h := Woodpile.new(s)
		h.post = self
		_view = h
		G.folk.add_child(h)
		s._sign = 0  # и у прежнего склада лес больше не показывают
	_view.show_all()


# --- запись


func save() -> Dictionary:
	if camp.is_empty():
		return {}
	var rest: Array = inside(s._unbuilt)
	return {"camp": {"at": G.arr(camp.at), "huts": camp.huts, "fire": camp.fire, "lent": camp.get("lent", false), "site": G.arr(camp.site), "rest": rest}, "depot": G.arr(depot), "men": men.duplicate()}


func restore(d: Dictionary) -> void:
	if d.is_empty():
		return
	var c: Dictionary = d.camp
	camp = {"at": G.vec(c.at), "huts": int(c.huts), "fire": c.fire, "lent": c.lent, "site": G.vec(c.site), "ids": []}
	if not (c.get("rest", []) as Array).is_empty():
		camp.rest = c.rest
	depot = G.vec(d.depot)
	men = d.men
	_told = camp.site
	_last = G.sky.time
