class_name Seize
extends RefCounted
## Чужое судно под чужими руками: игрок встал к штурвалу или взялся за якорь судна, которое ему никто не давал. Команда на борту не
## станет ни выбирать для него якорь, ни терпеть его у штурвала: окликнут, подойдут, оттащат, а полез снова - драка. Людей на борту
## нет - увидят с берега, и это уже кража судна: спросят, как за любую кражу (Gossip, Trial, Convoy).

const STEP := 0.25
const ASK := 7.0  # столько ждут после оклика
const AGAIN := 0.12  # суток помнят, что уже оттаскивали
const OWN := 1.5  # с такого расстояния берут за руку

var ship: Vehicle = null  # у какого судна сейчас спор
var men: Array = []  # кто к нему идёт
var told := 0.0  # секунд после оклика
var hands := false  # пустил руки в ход: взялся за якорь
var book: Dictionary = {}  # судно -> {t - когда оттащили, crime - уже записано}
var _t := 0.0


## Команда рейса на борту: живые, бодрые, не в драке.
static func crew(v: Vehicle) -> Array:
	for t: Dictionary in G.folk.harbor.trips:
		if is_same(t.get("ship"), v):
			if t.get("foe", false) or t.get("hired", false) or t.get("prize", false):
				return []
			return (G.folk.harbor._men.get(t.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Harbor.Hand and (q as Person).state != "sleep")
	return []


static func alien(v: Vehicle) -> bool:
	return is_instance_valid(v) and v._len >= Vehicle.BOAT and Hole.judge(v) == "village" and not G.folk.harbor.trips.any(func(t: Dictionary) -> bool: return is_same(t.get("ship"), v) and (t.get("hired", false) or t.get("prize", false)))


## Взялся за якорь или снасть. true - не дали.
func stops(v: Vehicle) -> bool:
	if not alien(v):
		return false
	var own := crew(v)
	if own.is_empty():
		_crime(v)
		return false
	hands = true
	_start(v, own)
	return true


func _start(v: Vehicle, own: Array) -> void:
	if ship == v:
		return
	ship = v
	told = 0.0
	var at := G.player.global_position
	own.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_to(at) < b.global_position.distance_to(at))
	men = own.slice(0, 2)
	var q: Person = men[0]
	G.snd.say(q, "no")
	G.say((Lang.t("%s: опять ты? Прочь от судна!") if book.has(v.get_instance_id()) else Lang.t("%s: эй, отойди! Судно не твоё, без капитана его не трогают")) % q.pname, "bad")


func tick(dt: float) -> void:
	_t += dt
	if _t < STEP:
		return
	var sec := _t
	_t = 0.0
	var v := G.player.vehicle
	if v != null and alien(v):
		var own := crew(v)
		if own.is_empty():
			if v.linear_velocity.length() > 0.5:
				_crime(v)
		else:
			_start(v, own)
	if ship == null:
		return
	men = men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead)
	var on := is_instance_valid(ship) and (G.player.vehicle == ship or G.player.deck == ship and hands)
	if not on or men.is_empty():
		_drop()
		return
	told += sec
	if G.player.vehicle != ship:
		hands = false  # отошёл от якоря - и ладно
	var near: Person = null
	for q: Person in men:
		if q.global_position.distance_to(G.player.global_position) < OWN + 0.6:
			near = q
	if G.player.vehicle == ship and near != null and told > ASK:
		_drag(near)


## Протаранили своим судном. Первый раз окликнут, второй - берутся за ножи и к себе больше не пустят.
func rammed(v: Vehicle) -> void:
	var own := crew(v)
	if own.is_empty():
		return
	var r: Dictionary = book.get_or_add(v.get_instance_id(), {"t": -9.0})
	var now := Engine.get_physics_frames()
	if now - int(r.get("ram", -100000)) < 4 * Engine.physics_ticks_per_second:
		return  # тот же удар: борта ещё трутся
	var again: bool = r.has("ram")
	r.ram = now
	var q: Person = own[0]
	G.snd.say(q, "no")
	if not again:
		G.say(Lang.t("%s: куда прёшь?! Борт нам проломишь! Отворачивай!") % q.pname, "bad")
		return
	for t: Dictionary in G.folk.harbor.trips:
		if is_same(t.get("ship"), v):
			t.foe = true
	G.say(Lang.t("%s: да он нарочно таранит! К оружию!") % q.pname, "bad")


func _drop() -> void:
	ship = null
	men = []
	hands = false
	told = 0.0


## Взяли за плечи и отвели от штурвала. Второй раз - уже драка.
func _drag(q: Person) -> void:
	var v := ship
	var id := v.get_instance_id()
	var again: bool = book.has(id) and G.sky.time - float(book[id].t) < AGAIN
	if not book.has(id):
		book[id] = {}
	book[id].t = G.sky.time
	G.player.leave_vehicle()
	var off := (G.player.global_position - q.global_position) * Vector3(1, 0, 1)
	G.player.velocity += off.normalized() * 2.5
	G.player.shake(0.4)
	G.snd.any("thud", 1, q.global_position, -4.0)
	_drop()
	if again:
		for t: Dictionary in G.folk.harbor.trips:
			if is_same(t.get("ship"), v):
				t.foe = true
		G.say(Lang.t("%s: сам напросился! Братцы, гони его с палубы!") % q.pname, "bad")
		_crime(v, q)
		return
	G.say(Lang.t("%s оттащил тебя от штурвала. Ещё раз полезешь - будет драка") % q.pname, "bad")
	var b: Dictionary = G.folk.villages.get(v.folk, {})
	if not b.is_empty():
		G.folk.gossip.bad(b, "break", 4, false, {"saw": q.index, "proof": 0.9, "ship": true, "at": v.global_position})


## Увёл судно. Видели - дело о краже, цена судна сверху; не видел никто - хватятся позже, но на него не укажут.
func _crime(v: Vehicle, by: Person = null) -> void:
	var id := v.get_instance_id()
	var r: Dictionary = book.get_or_add(id, {"t": -9.0})
	if r.has("crime"):
		return
	var b: Dictionary = G.folk.villages.get(v.folk, {})
	if b.is_empty():
		return
	var saw := by
	for q: Variant in G.folk.people if saw == null else []:
		if is_instance_valid(q) and not (q as Person).dead and is_same((q as Person).village, b) and (q as Person).state != "sleep" and (q as Person).global_position.distance_to(G.player.global_position) < Gossip.EYES:
			saw = q
			break
	if saw == null:
		return
	r.crime = true
	G.folk.gossip.bad(b, "steal", 24, false, {"boat": true, "ship": true, "hard": true, "cost": Hole.worth(v), "saw": saw.index, "proof": 0.95, "at": v.global_position})


## Матрос идёт к игроку. Зовёт Harbor.Hand каждый кадр.
func hand(b: Harbor.Hand, q: Person, dt: float) -> bool:
	if ship == null or b.ship != ship or not q in men:
		return false
	var me := ship.global_transform.affine_inverse() * G.player.global_position
	var i := men.find(q)
	var to := me + Vector3(0.95 if i == 0 else -0.95, 0, 0.35)
	if absf(me.y - b.at.y) < 1.2:
		to.y = b.at.y
	else:
		to = Mate.on_deck(ship, to)
	if told < 1.2 or b.at.distance_to(to) < 0.4 or b.go(q, {"at": to, "yaw": 0.0}, dt):
		q._yaw = lerp_angle(q._yaw, atan2(q.global_position.x - G.player.global_position.x, q.global_position.z - G.player.global_position.z), 1.0 - exp(-dt * 8.0))
		q.global_position = ship.global_transform * b.at
		q.state = "idle"
		b.task = ""
	return true
