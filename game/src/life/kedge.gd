class_name Kedge
extends Node3D
## Верпование: большое судно от причала шестами не оттолкнуть. Шлюпка завозит малый якорь, верп, на канате туда, где глубоко и
## просторно, отдаёт его и возвращается, а на палубе канат выбирают руками - судно подходит к верпу. Дальше идёт само.

const REACH := [60.0, 48.0, 38.0, 28.0]
const PACE := 0.6  # м/с

var s: Squad
var v: Vehicle
var boat: Lighter
var spot := Vector3.ZERO
var step := "boat"
var _t := 0.0
var _rope: MeshInstance3D
var _drawn := 0.0


## Приказать. Пусто - взялись, иначе почему нельзя.
static func start(q: Squad, who: String) -> String:
	var ship := q.vessel
	if Passage.storm():
		return Lang.t("шторм, шлюпку с верпом не спустить")
	if not q.boats.is_empty():
		return Lang.t("шлюпки ещё в пути, завезти верп не на чем")
	var men := q.mates.filter(func(m: Dictionary) -> bool: return q.person(m) != null and Weigh._able(m) and m.role != "helm" and q._aboard(q.person(m)))
	if men.size() < 4:
		return Lang.t("рук мало: верп завозят четверо, а свободных %d") % men.size()
	var real := q._stowed()
	real.append_array(Boats.on(ship))
	if real.is_empty() and q.count("boat") < 1:
		return Lang.t("шлюпки нет, верп завезти не на чем")
	var at := _seek(ship)
	if at == Vector3.INF:
		return Lang.t("кругом тесно и мелко, верп завезти некуда")
	var k := Kedge.new()
	k.s = q
	k.v = ship
	k.spot = at
	ship.kedge = k
	G.folk.add_child(k)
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
	if G.player.deck == ship:
		G.say(Lang.t("%s: шлюпку на воду, завозим верп. Потом выберем канат и отойдём") % who, "ok")
	return ""


## Куда завезти: дальше всего по глубокой и свободной воде, лучше вперёд или назад, чем вбок.
static func _seek(ship: Vehicle) -> Vector3:
	var c := ship.global_position
	var need := ship.draft() + 0.6
	var best := Vector3.INF
	var most := 0.0
	var y := G.water.level(c)
	for i in 24:
		var d := Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0))
		var along := absf(d.dot(ship.global_basis.z))
		var from := lerpf(ship._wide, ship._len, along) * 0.5
		var a := c + d * from
		a.y = y + 0.6
		var hit := G.ray(a, a + d * 75.0, G.LAYER_BUILD | G.LAYER_VEHICLE, [ship.get_rid()])
		var free := 75.0 if hit.is_empty() else a.distance_to(hit.position) - ship._wide * 0.6
		for r: float in REACH:
			if r > free or r <= most / (0.5 + 0.5 * along):
				continue
			var ok := true
			for k in ceili((from + r) / 5.0):
				if Seaway.depth(c + d * minf(from + r, from + k * 5.0)) < need:
					ok = false
					break
			if ok:
				most = r * (0.5 + 0.5 * along)
				best = c + d * (from + r)
				break
	if best != Vector3.INF:
		best.y = y
	return best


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
		v.linear_velocity *= Vector3(1.0 - minf(1.0, dt), 1.0, 1.0 - minf(1.0, dt))  # пока шлюпка ходит, судно держат на швартовах
		if step == "back" and not is_instance_valid(boat) or step == "back" and not boat in s.boats:
			step = "heave"
			_t = 0.0
		elif step == "boat" and not is_instance_valid(boat):
			_end("")
		return
	var l := DeckLine.hold(v, "line", spot)
	var k := sqrt(clampf(float(l.count()) / l.most(), 0.0, 1.0))
	var to := (spot - v.global_position) * Vector3(1, 0, 1)
	if to.length() < v._len * 0.5 + 6.0 or _t > 260.0:
		_end(Lang.t("Верп выбран, судно на чистой воде"))
		return
	if k <= 0.0:
		return
	v.moored = false
	v.sleeping = false
	var d := to.normalized()
	v.apply_central_force(d * v.mass * clampf(PACE * k - v.linear_velocity.dot(d), 0.0, PACE) * 1.6)
	# Канат идёт с одного конца судна: этот конец к верпу и разворачивается.
	var fw := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	fw *= 1.0 if fw.dot(d) >= 0.0 else -1.0
	v.angular_velocity.y = lerpf(v.angular_velocity.y, clampf(fw.signed_angle_to(d, Vector3.UP), -1.0, 1.0) * 0.10 * k, dt)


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
