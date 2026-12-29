class_name Brain
extends RefCounted
## Своя воля поверх распорядка: вредитель, воин, путник, спутник игрока. Пока она есть, житель слушает её, а не деревню.

var tool := ""  # что в руках
var task := ""  # каким движением работает
var done := false  # закончил: житель возвращается к обычной жизни или уходит совсем
var outward := false  # закончив, уходит прочь из деревни, а не в ближайший дом
var polite := false  # с игроком в ладу: не подходит вплотную и уступает дорогу
var bound := Vector3.INF  # куда идёт, если это далеко: по дороге поищет мост или брод
var lamps: Array = []  # фонари, что его попросили зажечь: {k, p, fn}, см. Folk._lighters
var _lamp_t := 0.0
var ghost := false  # пришлый: закончив, уходит своими ногами и пропадает только вне взгляда, см. Leaver


## Идёт к своему ближайшему фонарю и зажигает его. Отдаёт то же, что drive.
func light(q: Person, dt: float) -> Array:
	var e: Dictionary = lamps[0]
	var to := Brain.to(q, e.p)
	_lamp_t += dt
	if to.length() > 1.7:
		if _lamp_t > 60.0:
			lamps.clear()  # не пройти: попросят другого
			_lamp_t = 0.0
		return [to, 1.7]
	_lamp_t = maxf(_lamp_t, 1000.0)
	q._yaw = lerp_angle(q._yaw, atan2(-to.x, -to.z), 1.0 - exp(-dt * 7.0))
	if _lamp_t > 1001.4:
		_lamp_t = 0.0
		lamps.pop_front()
		if (e.fn as Callable).is_valid():  # дом с фонарём могли тем временем снести
			(e.fn as Callable).call()
	return [Vector3.ZERO, 0.0]


## Куда идти и как быстро: [направление, скорость].
func drive(_q: Person, _dt: float) -> Array:
	return [Vector3.ZERO, 0.0]


func hurt(_q: Person, _who: Node3D) -> void:
	pass


func label(_q: Person) -> String:
	return ""


func options(_a: Acts, _q: Person) -> bool:
	return false


static func to(q: Person, p: Vector3) -> Vector3:
	q._ask = p
	return (p - q.global_position) * Vector3(1, 0, 1)


## Видит ли игрок эту точку: в кадре, недалеко и ничем не закрыта.
static func seen(p: Vector3, far := 60.0) -> bool:
	var cam := G.player.camera.global_transform
	var v := p - cam.origin
	if v.length() > far or v.normalized().dot(-cam.basis.z) < 0.55:
		return false
	return G.ray(cam.origin, p, G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty() or v.length() < 2.0 or G.ray(cam.origin, p - v.normalized() * 1.2, G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty()


## Во что одет: стража в кирасах, на судах матросы, у штурвала большого судна капитан.
static func _wear(b: Brain) -> String:
	if b is Jail.Watch or b is Jail.Taker or b is Jail.Keeper:
		return "guard"
	if b is Settlers.Rider or b is Settlers.Passenger:
		return ""  # едет, а не служит: одет в своё
	var ship: Variant = b.get("ship")
	if ship is Vehicle:
		return "captain" if b.get("helm") == true and (ship as Vehicle)._len > 9.0 else "sailor"
	return "sailor" if b is Tender.Oarsman or b is Skiff.Boatman else ""


## Ушёл из деревни в чей-то отряд: его имя и лицо второй раз не выпускают.
static func hired(v: Dictionary, i: int) -> bool:
	var all: Array = [G.folk.squad] + G.folk.fleet.crews()
	for b in G.folk.gang.list:
		all.append(b.squad)
	return all.any(func(s: Squad) -> bool: return s != null and (s.mates + s.rest).any(func(m: Dictionary) -> bool: return m.get("village", "") == v.id and int(m.get("index", -1)) == i))


## Поставить жителя на землю в этом месте.
## На чём стоять в этой точке: земля, а над водой - мостовая или причал, раз место назвали на её высоте. Дно под набережной - не земля.
static func footing(p: Vector3) -> float:
	var top := G.world.top(p.x, p.z)
	var l := G.world.water_level(p.x, p.z)
	return p.y if l > -900.0 and top < l + 0.3 and p.y > l + 0.2 and p.y < l + 6.0 else top


## Место p на виду - человек выходит из двери, из-за стены или из-за холма и идёт к нему сам, см. Comings. swap - он уже был здесь
## фигуркой и становится настоящим на том же месте.
static func spawn(v: Dictionary, i: int, role: String, p: Vector3, b: Brain, swap := false) -> Person:
	var gate := not swap and G.player.active and not Comings.aboard(p)
	var was := Comings.recall(v, i, role, _wear(b), p) if gate else null
	if was:
		b.ghost = true
		was.home = p
		was.job = p
		was.brain = b
		was._in_for = b
		was.inbound = p if not b is Mate and G.flat(was.global_position).distance_to(G.flat(p)) > 1.5 else Vector3.INF
		return was
	var q := Person.new()
	q.role = role
	q.wear = _wear(b)
	q.setup(v, i)
	q.guest = true
	q.home = p
	q.job = p
	q.brain = b
	b.ghost = true
	if swap:
		q.set_meta("swap", true)
	G.folk.add_child(q)
	var y := footing(p)
	q.hover = 12.0 if y > G.world.top(p.x, p.z) + 0.05 else 0.0
	p.y = y + 0.3
	q.global_position = p
	if gate:
		Comings.bring(q, p, b is Mate)
	q.reset_physics_interpolation()
	if b is Mate:
		Dress.don(q, Dress.of(q))  # вернулся на глаза уже одетым
	G.folk.people.append(q)
	return q
