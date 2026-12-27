class_name Kedge
extends Node3D
## Верпование: большое судно от причала шестами не оттолкнуть. Шлюпка завозит малый якорь, верп, на канате туда, где глубоко и
## просторно, отдаёт его и возвращается, а на палубе канат выбирают руками - судно подходит к верпу. Дальше идёт само.

const REACH := 60.0  # дальше канат не завозят
const THROW := 26.0  # докуда добросят выброску с канатом

var s: Squad
var v: Vehicle
var boat: Lighter
var spot := Vector3.ZERO
var step := "boat"
var fast := false  # канат закрепили за причал или судно, верп не понадобился
var _t := 0.0
var _rope: MeshInstance3D
var _drawn := 0.0


## Приказать. Пусто - взялись, иначе почему нельзя.
static func start(q: Squad, dir: Vector3) -> String:
	var ship := q.vessel
	var men := q.mates.filter(func(m: Dictionary) -> bool: return q.person(m) != null and Weigh._able(m) and m.role != "helm" and q._aboard(q.person(m)))
	if men.size() < 2:
		return Lang.t("канат выбирать некому, свободных рук %d") % men.size()
	var no := ""
	if Passage.storm():
		no = Lang.t("шторм, шлюпку с верпом не спустить")
	elif not q.boats.is_empty():
		no = Lang.t("шлюпки ещё в пути, завезти верп не на чем")
	elif men.size() < 4:
		no = Lang.t("рук мало: верп завозят четверо, а свободных %d") % men.size()
	elif Boats.on(ship).is_empty() and q.count("boat") < 1 and not G.game.vehicles.get_children().any(func(n: Node) -> bool: return n is Vehicle and (n as Vehicle).stowed == ship):
		no = Lang.t("шлюпки нет, верп завезти не на чем")
	var at := _seek(ship, dir) if no == "" else Vector3.INF
	if no == "" and at == Vector3.INF:
		no = Lang.t("кругом тесно и мелко, верп завезти некуда")
	var hold := _bollard(ship, dir) if no != "" else Vector3.INF
	if no != "" and hold == Vector3.INF:
		return no
	var k := Kedge.new()
	k.s = q
	k.v = ship
	k.spot = at if no == "" else hold
	k.fast = no != ""
	k.step = "boat" if no == "" else "heave"
	ship.kedge = k
	G.folk.add_child(k)
	if k.fast:
		return ""
	var real := q._stowed()
	real.append_array(Boats.on(ship))
	var crew := men.slice(0, 2)
	for m: Dictionary in crew:
		var p := q.person(m)
		m.job = "follow"
		q._free(p)
		var b := p.brain as Mate
		b.shore = true
		b.ship = null
		b.post = {}
	k.boat = Lighter.launch(q, crew, at, 0, real[0] if not real.is_empty() else null)
	k.boat.kedge = k
	q.boats.append(k.boat)
	return ""


## Куда завезти в эту сторону: дальше, но туда, где шлюпка ещё пройдёт и ничего не стоит.
static func _seek(ship: Vehicle, d: Vector3) -> Vector3:
	var c := ship.global_position
	var from := absf(d.dot(ship.global_basis.z)) * ship._len * 0.5 + absf(d.dot(ship.global_basis.x)) * ship._wide * 0.5
	var y := G.water.level(c)
	var a := c + d * from
	a.y = y + 0.6
	var hit := G.ray(a, a + d * (REACH + 4.0), G.LAYER_BUILD | G.LAYER_VEHICLE, [ship.get_rid()])
	var free := REACH if hit.is_empty() else a.distance_to(hit.position) - 4.0
	var far := 0.0
	while far + 2.0 < minf(free, REACH) and Seaway.depth(c + d * (from + far + 2.0)) > 0.9:
		far += 2.0
	return Vector3(c.x + d.x * (from + far), y, c.z + d.z * (from + far)) if far > 12.0 else Vector3.INF


## За что зацепиться без шлюпки: причал или чужое судно в ту же сторону, куда добросит выброска.
static func _bollard(ship: Vehicle, d: Vector3) -> Vector3:
	var c := ship.global_position
	var best := Vector3.INF
	var bd := 0.5
	for i in 24:
		var e := d.rotated(Vector3.UP, (i - 12) * 0.08)
		var from := absf(e.dot(ship.global_basis.z)) * ship._len * 0.5 + absf(e.dot(ship.global_basis.x)) * ship._wide * 0.5
		var a := c + e * from
		a.y = G.water.level(c) + 0.9
		var hit := G.ray(a, a + e * THROW, G.LAYER_BUILD | G.LAYER_VEHICLE, [ship.get_rid()])
		if not hit.is_empty() and a.distance_to(hit.position) > 7.0 and e.dot(d) > bd:
			bd = e.dot(d)
			best = hit.position
	return best


## Канат завезён, и его выбирают: только тогда судно идёт.
func ready() -> bool:
	return step == "heave" and is_instance_valid(v) and v.deck_line != null and v.deck_line.count() > 0


## Шлюпка на месте: верп за борт, и обратно.
func dropped(at: Vector3) -> void:
	spot = Vector3(at.x, G.world.top(at.x, at.z), at.z)
	step = "back"
	G.snd.any("splash", 3, at, 2.0)


func _physics_process(dt: float) -> void:
	if not is_instance_valid(v) or v.lost or v.sunk or not is_instance_valid(s) or s.vessel != v or not s.go:
		_end("")
		return
	_t += dt
	_draw(dt)
	if step != "heave":
		v.linear_velocity *= Vector3(1.0 - minf(1.0, dt * 4.0), 1.0, 1.0 - minf(1.0, dt * 4.0))  # пока шлюпка ходит, судно держат на швартовах
		if step == "back" and not is_instance_valid(boat) or step == "back" and not boat in s.boats:
			step = "heave"
			_t = 0.0
		elif step == "boat" and not is_instance_valid(boat):
			_end("")
		return
	DeckLine.hold(v, "line", spot)
	var to := (spot - v.global_position) * Vector3(1, 0, 1)
	# Ведёт Pilot; кончил он - кончен и канат.
	_idle = _idle + dt if not pulls() else 0.0
	if to.length() < v._len * 0.5 + 5.0 or _t > 260.0 or _idle > 3.0:
		_end(Lang.t("Канат выбран, судно на чистой воде") if _idle > 3.0 or to.length() < v._len * 0.5 + 5.0 else "")


var _idle := 0.0


## Ведёт ли ещё рулевой судно этим канатом. Остановился и меряет дорогу заново - канат не бросают: верп лежит, где лежал.
func pulls() -> bool:
	return v.pilot != null and v.pilot.held()


## Годится ли завезённое для дороги в эту сторону: шлюпка ещё в пути или канат тянет туда же, и до верпа есть куда подтягиваться.
func serves(d: Vector3) -> bool:
	var to := (spot - v.global_position) * Vector3(1, 0, 1)
	return step != "heave" or to.length() > v._len * 0.5 + 8.0 and to.normalized().dot(d) > 0.75


func _draw(dt: float) -> void:
	_drawn -= dt
	if _drawn > 0.0:
		return
	_drawn = 0.06
	if _rope == null:
		_rope = MeshInstance3D.new()
		_rope.material_override = G.mat("solid")
		_rope.top_level = true
		add_child(_rope)
	var b := boat.global_position + Vector3(0, 0.5, 0) if step == "boat" and is_instance_valid(boat) else spot
	var fw := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	var z := -1.0 if fw.dot(b - v.global_position) >= 0.0 else 1.0
	var a := v.global_transform * Vector3(v._wide * 0.06, Freight.brim(v, z * v._len * 0.44) + 0.05, z * v._len * 0.44)
	var u := Shaped.Soup.new()
	var last := Vector3.ZERO
	var sag := 0.3 if step == "heave" else 2.0
	for i in range(1, 9):
		var k := i / 8.0
		var p := (b - a) * k - Vector3(0, sin(k * PI) * sag, 0)
		Props.bar(u, last, p, 0.03, 0.03, Shaped.ROPE)
		last = p
	_rope.mesh = Shaped.to_mesh(u)
	_rope.global_transform = Transform3D(Basis.IDENTITY, a)


func _end(text: String) -> void:
	if text != "" and G.player.deck == v:
		G.say(text, "ok")
	if is_instance_valid(boat):
		boat.kedge = null
	if is_instance_valid(v):
		v.kedge = null
	queue_free()
