class_name Blaze
extends RefCounted
## Пожар у острога. Горит сам сруб или вплотную к нему - стражник первым делом отпирает и выводит всех, кто внутри, на чистое место, и там их
## стерегут. Погасло и сруб цел - возвращают. Сгорело - сидят под стражей на дворе, пока жители не поставят заново (см. Outcry.mend).
## Место, куда вывели, деревня помнит: v.haven. Далёкий пожар и обычный костёр поста не снимают.

const NEAR := 1.6  # ближе этого к стене огонь уже вплотную
const CALM := 4.0  # столько секунд не горит - значит, погасло
const LAST := 20.0  # столько ждут, пока отопрут, а дальше сидельцы ломятся сами

var j: Jail
var _now := 0.0
var _t := 0.0
var _look := 0.0
var _seen := {}  # деревня -> когда горело в последний раз
var _since := {}  # деревня -> когда загорелось
var _line := {}  # кто где стоит на чистом месте
var _late := 0.0
var _slow := 0.0


func _init(of: Jail) -> void:
	j = of


## Горит ли сейчас острог этой деревни.
func hot(v: Dictionary) -> bool:
	return _seen.has(v.get("id", ""))


func tick(dt: float) -> void:
	_now += dt
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.5
	_look -= 0.5
	var any := not G.fires.burning.is_empty() or not G.fires.wild.is_empty()
	for id: String in _seen.keys():
		if not G.folk._live.has(id):
			_seen.erase(id)
			_since.erase(id)
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages[id]
		if not v.has("prison"):
			continue
		if any and _burns(v):
			if not hot(v):
				_since[id] = _now
			_seen[id] = _now
			_mark(v)
		elif hot(v):
			if _now - float(_seen[id]) > CALM:
				_seen.erase(id)
				_since.erase(id)
		elif v.has("haven") and _look <= 0.0:
			_settle(v)
	if _look <= 0.0:
		_look = 2.0
	_bolt()


static func frame(v: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(v.prison[1])), G.vec(v.prison[0]))


func _mine(v: Dictionary) -> bool:
	return j.on.get("v", "") == v.id


func _burns(v: Dictionary) -> bool:
	var back := frame(v).affine_inverse()
	for id: int in G.fires.burning:
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.v != null or p.xf.origin.distance_squared_to(G.vec(v.prison[0])) > 144.0:
			continue
		var s := p.size
		var along := p.xf.basis.x * s.x if s.x >= s.y and s.x >= s.z else p.xf.basis.y * s.y if s.y >= s.z else p.xf.basis.z * s.z
		for k in 5:
			if _by(back * (p.xf.origin + along * (k / 4.0 - 0.5))):
				return true
	for q: Dictionary in G.fires.wild.values():
		if is_instance_valid(q.node) and _by(back * (q.node as Node3D).global_position):
			return true
	return false


static func _by(p: Vector3) -> bool:
	var r := Jail.HALF + 0.25 + NEAR
	return absf(p.x) < r and absf(p.z) < r and p.y > -1.5 and p.y < 4.5


## Далеко ли огонь от этого места.
static func _clear(p: Vector3) -> bool:
	for q: Dictionary in G.fires.burning.values() + G.fires.wild.values():
		if is_instance_valid(q.node) and (q.node as Node3D).global_position.distance_to(p) < 3.0:
			return false
	return true


## Куда выводить. Огонь подобрался и туда - выбирают другое место.
func _mark(v: Dictionary) -> void:
	if v.has("haven") and _clear(G.vec(v.haven)):
		return
	var t := frame(v)
	var from := t * Jail.OUT + Vector3(0, 1.0, 0)
	var best := Vector3.INF
	for o: Vector2 in [Vector2(-2.3, -6.2), Vector2(2.3, -6.2), Vector2(0, -6.6), Vector2(-4.4, -5.8), Vector2(4.4, -5.8), Vector2(0, -9), Vector2(-5, -9), Vector2(5, -9)]:
		var p := t * Vector3(o.x, 0, o.y)
		p.y = G.world.top(p.x, p.z)
		if absf(p.y - t.origin.y) > 1.5 or G.world.water_level(p.x, p.z) > p.y or not Person.fits(p + Vector3(0, 0.05, 0)) or not _clear(p):
			continue
		if G.ray(from, p + Vector3(0, 1.0, 0), G.LAYER_BUILD).is_empty():
			best = p
			break
	if best == Vector3.INF:
		if v.has("haven"):
			return  # лучше места нет
		best = t * Jail.YARD
		best.y = G.world.top(best.x, best.z)
	v.haven = G.arr(best)
	_line.clear()
	if _mine(v):
		j.on.erase("fire")


## Погасло. Сруб цел или его уже поставили заново - держать на дворе незачем.
func _settle(v: Dictionary) -> void:
	if _mine(v) and (j.on.has("yard") or j.on.get("go", "") == "yard"):
		return  # узника заводит стражник, когда всё осмотрит
	j.ward.survey(v)
	if Outcry.holes(v, true).is_empty():
		home(v)


## Можно обратно под крышу.
func home(v: Dictionary) -> void:
	v.erase("haven")
	_line.clear()


## Пора ли выводить узника.
func due(v: Dictionary) -> bool:
	return hot(v) and v.has("haven") and not j.on.has("fire") and not j.on.get("day", false) and not j.on.out and not j.on.get("go", "") in ["free", "out"] and not G.player.asleep


# --- дверь


func unbarred(v: Dictionary) -> bool:
	if _mine(v):
		return j.on.get("open", false)
	return j.gate.get("v", "") == v.id and float(j.gate.want) > 0.5


## Отпереть острог, где узника нет: одни здешние сидельцы.
func _unbar(v: Dictionary) -> void:
	if _mine(v):
		j._open(true)
		return
	if not j.on.is_empty() or not j.gate.is_empty():
		return  # створка занята: сидельцы выйдут сами
	j.ward.survey(v)
	var t := frame(v)
	G.build.lifting = true
	for id in G.build.structure.near(t * Jail.OUT + Vector3(0, 1.0, 0), 2.4):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and p.data.has("gate"):
			G.build.remove(id)
	G.build.lifting = false
	j.gate = {"t": t, "k": 0.0, "want": 1.0, "node": null, "v": v.id}
	_slow = 0.0
	G.snd.at("creak2", t * Jail.OUT, -4.0)


## Все вернулись - дверь за ними закрывают.
func _bolt() -> void:
	if not j.gate.has("v") or not j.on.is_empty() or float(j.gate.want) < 0.5:
		return
	var v: Dictionary = G.folk.villages[j.gate.v]
	if not G.folk._live.has(v.id):
		j._shut_gate()
	elif not v.has("haven"):
		_slow += 0.5
		if _slow > 30.0 or not _held(v).any(func(q: Person) -> bool: return not within(v, q.global_position)):
			j.gate.want = 0.0


# --- люди


static func within(v: Dictionary, p: Vector3) -> bool:
	return Jail.by(v, p, 0.2)


func _held(v: Dictionary) -> Array:
	return (j._held.get(v.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Jail.Convict)


## Остался ли кто внутри.
func _anyone(v: Dictionary) -> bool:
	if _held(v).any(func(q: Person) -> bool: return within(v, q.global_position)):
		return true
	return _mine(v) and (not j.on.out and within(v, G.player.global_position) or j._cell.any(func(q: Variant) -> bool: return is_instance_valid(q) and within(v, (q as Person).global_position)))


## Где кому стоять на чистом месте: рядами за узником.
func line(v: Dictionary, k: int) -> Vector3:
	var key := "%s:%d" % [v.id, k]
	if not _line.has(key):
		var p := G.vec(v.haven) + frame(v).basis * Vector3(-1.1 - (k % 4) * 0.9, 0, -0.9 - (k / 4) * 0.9)
		p.y = G.world.top(p.x, p.z)
		_line[key] = Person.clear_spot(p, 3.0)
	return _line[key]


## Стражник бежит к двери и отпирает. Пусто - выводить некого или уже открыто.
func rescue(v: Dictionary, q: Person, dt: float) -> Array:
	if v.is_empty() or not v.has("haven") or unbarred(v) or not _anyone(v):
		_late = 0.0
		return []
	var t := frame(v)
	var to := Brain.to(q, t * (Jail.OUT + Vector3(1.6, 0, -0.2)))
	_late += dt
	if to.length() > 1.4 and _late < LAST:
		q.state = "walk"
		return [to.normalized(), 4.3]
	_late = 0.0
	_unbar(v)
	if G.player.global_position.distance_to(q.global_position) < 40.0:
		G.say(Lang.t("Стражник: Горим! Выходи все, живо!"), "bad")
		G.snd.say(q, "no")
	q.state = "idle"
	return [Vector3.ZERO, 0.0]


## Сиделец выходит в отпертую дверь и ждёт под присмотром. k - который он в ряду, b.way - его дорога через дверь.
func out(v: Dictionary, q: Person, b: Brain, k: int) -> Array:
	q.stroll = 0.0
	var t := frame(v)
	var spot := line(v, k)
	if within(v, q.global_position):
		q._get_up()
		if not unbarred(v) and (not hot(v) or _now - float(_since[v.id]) < LAST):
			q.velocity = Vector3.ZERO
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		b.set("way", Trip.walk(PackedVector3Array([t * Jail.IN, t * Jail.OUT, t * (Jail.OUT + Vector3(-0.3, 0, -1.6))])))
		return [Vector3.INF, 0.0]
	var to := Brain.to(q, spot)
	if to.length() > 0.8:
		q.state = "walk"
		return [to.normalized(), 2.6 if hot(v) else 1.6]
	q.state = "idle"
	return [Vector3.ZERO, 0.0]


## Стоит при выведенных, лицом к ним.
func watch(v: Dictionary, q: Person) -> Array:
	var c := G.vec(v.haven)
	var to := Brain.to(q, c + frame(v).basis * Vector3(1.6, 0, 0.3))
	if to.length() > 0.9:
		q.state = "walk"
		return [to.normalized(), 2.4]
	var f := Brain.to(q, line(v, 0))
	q._yaw = atan2(-f.x, -f.z)
	q.state = "idle"
	return [Vector3.ZERO, 0.0]
