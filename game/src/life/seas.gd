class_name Seas
extends Node3D
## Открытое море: дальний ход, встречные торговцы и пираты, киты, дельфины и акулы, обломки чужих крушений. Живёт, пока игрок на судне
## далеко от берега.

const FAST := 6.0  # во столько раз быстрее идут дни на дальнем ходу
const LAND := 240.0  # ближе к берегу дальний ход кончается

var open := false  # вокруг одно море
var long := false  # идём дальним ходом
var ships: Array[Skipper] = []
var beasts: Array[SeaBeast] = []
var _t := 0.0
var _next := 90.0
var _asked := false


## Судно, на котором сейчас игрок.
static func mine() -> Vehicle:
	var v := G.player.vehicle if G.player.vehicle else G.player.deck
	return v if v and is_instance_valid(v) and v._afloat and v._wheels.is_empty() else null


## Далеко ли берег: ближайшая суша по шестнадцати сторонам, м.
static func shore(c: Vector3, far: float) -> float:
	for r: float in [60.0, 120.0, 180.0, far]:
		if r > far:
			break
		for i in 16:
			var a := i * TAU / 16.0
			if G.world.height(c.x + cos(a) * r, c.z + sin(a) * r) > 0.0:
				return r
	return far + 1.0


func _process(dt: float) -> void:
	if G.player == null or not G.player.active:
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = 1.0
	var v := mine()
	open = v != null and shore(v.global_position, LAND) > LAND
	if long:
		var why := ""
		if v == null:
			why = Lang.t("ты не на судне")
		elif not open:
			why = Lang.t("рядом земля")
		elif not _threat().is_empty():
			why = _threat()
		elif G.sky.wind > 0.86:
			why = Lang.t("шторм")
		elif v.water > v._room * 0.12:
			why = Lang.t("в трюме вода")
		if why != "":
			slow(Lang.t("Дальний ход окончен: %s") % why)
	G.sky.speed = FAST if long and v and v.linear_velocity.length() > 0.8 else 1.0
	for s: Skipper in ships.duplicate():
		if not is_instance_valid(s) or s.gone:
			ships.erase(s)
			if is_instance_valid(s):
				s.queue_free()
	for b: SeaBeast in beasts.duplicate():
		if not is_instance_valid(b):
			beasts.erase(b)
		elif b.global_position.distance_to(G.player.global_position) > 260.0:
			beasts.erase(b)
			b.queue_free()
	if v == null or not open:
		return
	if not _asked and v.linear_velocity.length() > 1.5 and v._len > 6.0:
		_asked = true
		G.say(Lang.t("Берег пропал из виду. «Дальний ход» в приказах или у штурвала ускорит дни, пока идём морем"))
	_next -= 1.0 * (1.6 if long else 1.0) if ships.is_empty() and beasts.is_empty() else 0.0
	if _next <= 0.0:
		_next = G.rng.randf_range(110.0, 240.0)
		meet(v)


# --- запись


## Корпуса встречных лежат в записи деталями, как и всё, что не ходит по чертежу. Здесь - кто на них и куда шёл: без этого после
## загрузки посреди моря стояло бы пустое судно.
func save() -> Array:
	return ships.filter(func(s: Skipper) -> bool: return is_instance_valid(s) and not s.gone and is_instance_valid(s.v) and not s.v.lost).map(func(s: Skipper) -> Dictionary: return s.save())


var _lost: Array = []


func restore(a: Array) -> void:
	_lost = a


## Мир загружен: команды снова на своих судах. me - где игрок. Ничьё судно прежних записей уходит, пока не видно, что его нет.
func reunite(me: Vector3) -> void:
	var left: Array = G.game.vehicles.get_children().filter(func(n: Node) -> bool: return n is Vehicle and (n as Vehicle).folk == "sea" and not (n as Vehicle).lost)
	for d: Dictionary in _lost:
		for v: Vehicle in left:
			if v.global_position.distance_to(d.at) < 6.0:
				left.erase(v)
				var s := Skipper.new()
				s.home = self
				add_child(s)
				s.resume(v, d)
				ships.append(s)
				break
	_lost = []
	for v: Vehicle in left:
		if v.global_position.distance_to(me) > v._len + 20.0:
			v.lost = true
			v.queue_free()


func _threat() -> String:
	for s in ships:
		if is_instance_valid(s) and not s.gone and is_instance_valid(s.v) and s.v.global_position.distance_to(G.player.global_position) < 170.0:
			return Lang.t("пираты на горизонте") if s.kind == "pirate" else Lang.t("впереди чужое судно")
	for b in beasts:
		if is_instance_valid(b) and b.angry and b.global_position.distance_to(G.player.global_position) < 90.0:
			return Lang.t("раненый %s рядом") % Lang.low(b.title())
	return ""


func start() -> String:
	var v := mine()
	if v == null:
		return Lang.t("Дальний ход - на судне")
	if not open:
		return Lang.t("Земля рядом: выйди в открытое море")
	if _threat() != "":
		return Lang.t("Не время: %s") % _threat()
	long = true
	return Lang.t("Дальний ход: дни полетят быстрее, пока вокруг море. Увидим землю или чужой парус - остановимся")


func toggle() -> void:
	if long:
		slow(Lang.t("Идём обычным ходом"))
	else:
		G.say(start())


func _show(what: String, model: String, at: Vector3, v: Vehicle, ship: Vehicle) -> void:
	if v.lost or at.distance_to(v.global_position) < Rim.sight() * 0.9:
		ship.free()
		return
	var s := Skipper.new()
	s.kind = what
	s.home = self
	s.model = model
	add_child(s)
	s.launch(at, v, ship)
	ships.append(s)
	if not G.folk.report.sail(s):
		G.say(Lang.t("Парус на горизонте!") if what == "trader" else Lang.t("Чужой парус, чёрный флаг! Пираты"), "ok" if what == "trader" else "bad")


func slow(why: String) -> void:
	long = false
	G.sky.speed = 1.0
	G.say(why)


## Кто встретится: торговец, пираты, морские звери или обломки.
func meet(v: Vehicle, what := "") -> void:
	var r := G.rng.randf()
	if what == "":
		what = "trader" if r < 0.34 else "pirate" if r < 0.56 and v._len > 8.0 else "wreck" if r < 0.72 else "beast"
	match what:
		"trader", "pirate":
			var at := _spot(v, Rim.sight() * 1.2)  # парус показывается из-за края моря
			if at == Vector3.INF:
				return
			# Судно строит рабочий поток, чтобы море не дёрнулось.
			var model := Traders.stranger(what, at, v._len)
			Traders.raise(model, 3, func(ship: Vehicle) -> void:
				if is_instance_valid(v):
					_show(what, model, at, v, ship)
				else:
					ship.free())
		"wreck":
			var at := _spot(v, 125.0)
			if at == Vector3.INF:
				return
			G.say(Lang.t("Впереди в воде обломки: можно подобрать груз"))
			for i in 3 + G.rng.randi() % 3:
				var p := at + Vector3(G.rng.randf_range(-8, 8), 0.3, G.rng.randf_range(-8, 8))
				G.loose.drop({"id": "plank", "n": 3 + G.rng.randi() % 5} if i % 2 else loot(), p)
		_:
			var at := _spot(v, 55.0)
			if at == Vector3.INF:
				return
			if what == "beast":
				what = ["dolphin", "dolphin", "dolphin", "whale", "whale", "orca", "shark", "shark", "turtle", "ray"][G.rng.randi() % 10]
			var n: int = {"dolphin": 4 + G.rng.randi() % 4, "orca": 2 + G.rng.randi() % 3, "turtle": 1 + G.rng.randi() % 2, "ray": 1 + G.rng.randi() % 3}.get(what, 1)
			for i in n:
				var b := SeaBeast.new()
				b.kind = what
				b.slot = i
				b.prey = v
				add_child(b)
				b.global_position = at + Vector3((i % 3) * 3.0, -3.0, (i / 3) * 3.5)
				beasts.append(b)


## Тюк с добром.
static func loot() -> Dictionary:
	var pool := [["cloth", 12], ["rope", 14], ["meat_smoked", 8], ["gunpowder", 10], ["coin", 30], ["ingot_iron", 6], ["salt", 10], ["sailcloth", 14], ["coal", 14], ["glass", 8], ["ingot_gold", 2], ["bread", 10]]
	pool.shuffle()
	var st := {"id": ["bale", "crate", "trunk", "keg"][G.rng.randi() % 4], "n": 1, "load": []}
	for q: Array in pool.slice(0, 3):
		if Items.has(q[0]):
			(st.load as Array).append({"id": q[0], "n": maxi(1, int(q[1] * G.rng.randf_range(0.5, 1.2)))})
	if st.id == "trunk" and G.rng.randf() < 0.3:
		(st.load as Array).append({"id": "chart", "n": 1})
	return st


## Глубокое место впереди по курсу на таком расстоянии.
func _spot(v: Vehicle, far: float) -> Vector3:
	var fw := -v.global_basis.z
	for i in 36:
		var d := fw.rotated(Vector3.UP, G.rng.randf_range(-1.1, 1.1) * (1.0 if i < 12 else 2.8))  # впереди берег - придёт с другой стороны
		var p := v.global_position + d * far * G.rng.randf_range(0.85, 1.15)
		if G.world.height(p.x, p.z) < -5.5:
			return Vector3(p.x, 0, p.z)
	return Vector3.INF


## Чужое судно, на которое смотрит игрок: его можно окликнуть.
func hail() -> Skipper:
	for s in ships:
		if is_instance_valid(s) and is_instance_valid(s.v) and s.kind == "trader":
			var to := s.v.global_position + Vector3(0, 2, 0) - G.player.eye()
			if to.length() < 60.0 and to.normalized().dot(G.player.look()) > 0.86:
				return s
	return null
