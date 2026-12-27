class_name Stanch
extends RefCounted
## Чужая команда спасает своё судно от течи: тем же порядком, что и команда игрока (Repair) - мешок к дыре, помпа, вёдра цепью. Один
## встаёт к борту над дырой, гонит вора криком, а достаёт - багром. Кто освободился, возвращается на своё место.

const BAILS := 0.12  # столько воды замечают и без криков
const POKE := 3.6  # длина багра с руками
const AWAY := 9.0  # отплыл дальше - больше не гонят


## Команда для Repair: люди - моряки рейса, а не отряд игрока.
class Band extends Squad:
	func person(m: Dictionary) -> Person:
		var q: Variant = m.get("who")
		return q as Person if is_instance_valid(q) and not (q as Person).dead else null

	func pace(_v: Vehicle) -> float:
		return 1.0

	func word() -> String:
		return name


class Works extends Repair:
	var bags := 0  # мешков с песком на судне

	func tick() -> void:
		var v := s.vessel
		for j: Dictionary in chores.duplicate():
			if s.person(j.m) == null or Time.get_ticks_msec() - int(j.seen) > 6000:
				drop(j)
				(j.m.mind as Mate).chore = {}
		refresh()
		_idle = 0.0 if not chores.is_empty() else _idle + 1.0
		if _idle > 3.0 and not _rungs.is_empty():
			_unlean()
		if s.mates.all(func(m: Dictionary) -> bool: return s.person(m) == null):
			_unseen(v)

	func refresh(force := false) -> void:
		super(force)
		wrecks = []  # перила и двери подождут до порта

	func battle() -> bool:
		return false

	func have(id: String) -> int:
		return bags if id == "sandbag" else 9 if id in ["bucket", "rag"] else 0

	func _spend(need: Dictionary) -> bool:
		if need.keys().any(func(id: String) -> bool: return have(id) < int(need[id])):
			return false
		bags -= int(need.get("sandbag", 0))
		return true

	func give(id: String, n: int) -> void:
		if id == "sandbag":
			bags += n

	func _tell(key: String, text: String, kind := "bad", every := 45000) -> void:
		if not key in ["bag", "shut"] or Time.get_ticks_msec() < int(_said.get(key, 0)) or s.vessel.global_position.distance_to(G.player.global_position) > 60.0:
			return
		_said[key] = Time.get_ticks_msec() + every
		G.say("%s: %s" % [s.word(), Lang.t("мешков больше нет, держимся на помпе и вёдрах") if key == "bag" else text], kind)

	func _blocked(mind: Mate, j: Dictionary, v: Vector3) -> Dictionary:
		var me: Vector3 = mind.post.at
		var go := Vector3(v.x, 0, v.z).normalized()
		for o: Dictionary in chores:
			if is_same(o, j) or not o.has("m") or s.person(o.m) == null:
				continue
			var d: Vector3 = (o.m.mind as Mate).post.at - me
			if absf(d.y) < 0.8 and Vector2(d.x, d.z).length() < 0.62 and Vector3(d.x, 0, d.z).normalized().dot(go) > 0.55 and (o.get("queue", false) or _turn(o) < _turn(j)):
				return o
		return {}


var trip: Dictionary
var s := Band.new(true)
var works := Works.new(s)
var hot := 0.0  # сколько ещё гонят вора
var at := Vector3.INF  # где ломают, в осях судна
var _eye: Dictionary = {}  # кто у борта: {m, path...}
var _poke := 0.0
var _shout := 0.0


func _init(t: Dictionary) -> void:
	trip = t
	s.vessel = t.ship
	s.name = str(G.folk.villages.get(t.from, {}).get("name", ""))
	works.bags = int(t.get("bags", clampi(roundi(s.vessel._len * 0.3), 2, 10)))


func _men() -> Array:
	return (G.folk.harbor._men.get(trip.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Harbor.Hand and not (q as Person).brain is Shipmates.Wake)


## Подняли крик: q увидел или услышал, где ломают борт. true - кричит впервые.
func alarm(q: Person, where: Vector3, saw: bool) -> bool:
	var first := hot <= 0.0
	hot = 40.0
	at = s.vessel.global_transform.affine_inverse() * where
	works.refresh(true)
	if first and q:
		q._get_up()
		q.wave()
		G.snd.say(q, "no", 3.0)
		G.say((Lang.t("%s: Эй! Он борт ломает! К помпам, мешки сюда!") if saw else Lang.t("%s: Стучат под бортом! Течь! К помпам, мешки сюда!")) % q.pname, "bad")
	return first


## Раз в секунду. false - больше делать нечего.
func tick() -> bool:
	var v := s.vessel
	if not is_instance_valid(v) or v.lost or v.sunk or not trip in G.folk.harbor.trips or trip.get("foe", false):
		_free()
		return false
	for m: Dictionary in s.mates.duplicate():
		if s.person(m) == null and not (m.mind as Mate).chore.is_empty():
			works.drop((m.mind as Mate).chore)
			(m.mind as Mate).chore = {}
	works.tick()
	trip.bags = works.bags
	var busy := hot > 0.0 or v.water > Repair.DRY or not works.chores.is_empty() or works.leaks.any(func(l: Dictionary) -> bool: return l.low and Repair._gushes(l)) or s.mates.any(func(m: Dictionary) -> bool: return s.person(m) != null and m.has("home"))
	if not busy:
		_free()
	return busy


func _free() -> void:
	for j: Dictionary in works.chores.duplicate():
		works.drop(j)
	works._unlean()
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			q._load.visible = false
			q.tip = 0.0
			q.stroll = 0.0
		(m.mind as Mate).m = {}
		(m.mind as Mate).s = null
		m.clear()  # запись и разум держат друг друга
	s.mates.clear()


func _of(h: Harbor.Hand, q: Person) -> Dictionary:
	for m: Dictionary in s.mates:
		if is_same(m.get("who"), q):
			return m
	var cap: bool = h.helm or h is Dockside.Sailor and (h as Dockside.Sailor).role == "cap"
	var m := {"village": q.village.get("id", ""), "index": q.index, "name": q.pname, "role": "helm" if cap else "sail", "job": "", "who": q}
	var b := Mate.new()
	b.m = m
	b.s = s
	b.ship = s.vessel
	m.mind = b
	s.mates.append(m)
	return m


## Кадр моряка. true - занят судном, остальное подождёт.
func hand(h: Harbor.Hand, q: Person, dt: float) -> bool:
	if q.state == "sleep":
		q._get_up()
	var m := _of(h, q)
	var b := m.mind as Mate
	b.post = {"at": h.at, "yaw": wrapf(q._yaw - h.ship.global_rotation.y, -PI, PI)}
	b.stride = 0.0
	b.task = ""
	b.tool = ""
	var on := _watch(m, b, q, dt)
	if not on:
		if not m.has("home"):
			m.home = b.post.duplicate()
		on = works.hand(b, q, dt)
	if on:
		m.away = true
	elif m.has("away"):
		# Дело сделано: обратно на своё место, через те же трапы.
		var j: Dictionary = m.get_or_add("back", {})
		q.state = "idle"
		on = not works._go(b, q, j, dt, m.home.at, m.home.yaw, 1.5)
		if not on:
			for k: String in ["away", "back", "home"]:
				m.erase(k)
	else:
		m.erase("home")
	if not on:
		q.stroll = 0.0
		return false
	h.at = b.post.at
	h.task = b.task
	h.tool = b.tool
	h._to = Vector3.INF
	q.global_position = h.ship.global_transform * h.at
	q._yaw = h.ship.global_rotation.y + float(b.post.yaw)
	q.velocity = Vector3.ZERO
	q.stroll = b.stride
	q.collision_layer = G.LAYER_BODY if q.global_position.distance_to(G.player.global_position) < 14.0 else 0
	return true


## Тот, кто ближе всех к дыре, встаёт над ней у борта. Вор рядом - кричит и достаёт багром.
func _watch(m: Dictionary, b: Mate, q: Person, dt: float) -> bool:
	if hot <= 0.0 or at == Vector3.INF or not b.chore.is_empty():
		if is_same(_eye.get("m"), m):
			_eye = {}
		return false
	if _eye.is_empty() or s.person(_eye.m) == null:
		var near: Person = null
		for o: Person in _men():
			if near == null or o.global_position.distance_to(s.vessel.global_transform * at) < near.global_position.distance_to(s.vessel.global_transform * at):
				near = o
		if near != q:
			return false
		_eye = {"m": m}
		m.home = b.post.duplicate()
	if not is_same(_eye.m, m):
		return false
	hot -= dt
	_poke -= dt
	_shout -= dt
	var side := 1.0 if at.x >= 0.0 else -1.0
	var out := Vector3(side, 0, 0)
	if not works._go(b, q, _eye, dt, Repair.rail(s.vessel, at.z, side), Repair._face(out), 2.4):
		return true
	b.tool = "spear_stone"
	q.state = "idle"
	var p := G.player
	var me := s.vessel.global_transform.affine_inverse() * p.global_position
	var far := G.flat(me - at).length()
	if p.dead or far > AWAY:
		hot = minf(hot, 6.0)  # уплыл: ещё поглядит за борт и пойдёт к помпе
		return true
	hot = maxf(hot, 12.0)
	b.post.yaw = Repair._face((me - (b.post.at as Vector3)) * Vector3(1, 0, 1))
	G.folk.hole.spotted(s.vessel, q)
	if _shout <= 0.0:
		_shout = 7.0
		q.wave()
		G.snd.say(q, "no", 3.0)
		G.say(Lang.t("%s: Прочь от борта, ворюга!") % q.pname, "bad")
	var reach := G.flat(p.global_position - q.global_position).length()
	if reach < POKE and absf(p.global_position.y - q.global_position.y) < POKE + 0.6 and not (absf(me.x) < s.vessel._wide * 0.5 and me.y > (b.post.at as Vector3).y - 1.0):
		if _poke <= 0.0:
			_poke = 2.6
			q._work = 0.0
			G.snd.any("thud", 1, p.global_position)
			p.velocity += (p.global_position - q.global_position).normalized() * Vector3(3.0, 0.0, 3.0)
			if p.health > Goad.LEAST + 5.0:
				p.hurt(5.0, Lang.t("Ткнули багром с борта"))
		if _poke > 1.6:
			b.task = "stab"
			q.state = "work"
	return true
