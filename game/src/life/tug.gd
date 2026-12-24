class_name Tug
extends Node3D
## Люди канатами вытаскивают лодку на берег или стаскивают её в воду: двое-трое у бортов, остальные тянут за нос.

const FAR := 30.0

var s: Squad
var v: Vehicle
var out := true  # на берег
var _way: Array = []  # куда ползёт киль
var _rope: MeshInstance3D
var _t := 0.0
var _go := false
var _dir := Vector3.FORWARD


## Сколько рук нужно этой лодке.
static func need(v: Vehicle) -> int:
	return clampi(ceili(v.mass / 300.0), 2, 14)


## Ближайшая лодка, которую можно тащить туда или сюда.
static func find(at: Vector3, out_: bool) -> Vehicle:
	var best: Vehicle = null
	for n: Node in G.game.vehicles.get_children():
		var b := n as Vehicle
		if b == null or b.lost or b.sunk or b.stowed or b._len > 9.6 or not b._wheels.is_empty() or b.driven or b.global_position.distance_to(at) > FAR:
			continue
		var wet := b._afloat or G.world.water_level(b.global_position.x, b.global_position.z) > -900.0 and G.world.water_level(b.global_position.x, b.global_position.z) - G.world.height(b.global_position.x, b.global_position.z) > 0.5
		if wet == out_ and (best == null or b.global_position.distance_to(at) < best.global_position.distance_to(at)):
			best = b
	return best


static func start(q: Squad, out_: bool) -> String:
	if is_instance_valid(q.tug):
		return Lang.t("Уже тянем")
	var men := q.mates.filter(func(m: Dictionary) -> bool: return q.person(m) != null and not q._aboard(q.person(m)))
	if men.is_empty():
		return Lang.t("Тянуть некому: люди не на берегу")
	var at := G.player.global_position
	var b := find(at, out_)
	if b == null:
		return Lang.t("Рядом нет лодки %s") % (Lang.t("на воде") if out_ else Lang.t("на берегу"))
	if men.size() < need(b):
		return Lang.t("Рук мало: для этой лодки нужно %d, а здесь %d") % [need(b), men.size()]
	var w := Squad.bank_of(b.global_position, 40.0) if not out_ else Vector3.INF
	var to := Vector3.INF
	var legs := []
	if out_:
		var best := ramp(b)
		if best.is_empty():
			return Lang.t("Берег кругом крутой, лодку не вытащить: отведи её к пологому месту")
		to = best[-1]
		legs = best
	elif w != Vector3.INF:
		var d := ((w - b.global_position) * Vector3(1, 0, 1)).normalized()
		to = w
		for i in 24:
			var p := w + d * i * 0.5
			var l := G.world.water_level(p.x, p.z)
			to = p
			if l > -900.0 and l - G.world.height(p.x, p.z) > 0.9:
				break
	if to == Vector3.INF:
		return Lang.t("Берег слишком крутой или далеко") if out_ else Lang.t("Воды рядом нет")
	var t := Tug.new()
	t.s = q
	t.v = b
	t.out = out_
	t._way = legs if not legs.is_empty() else [to]
	t._dir = (((t._way[0] as Vector3) - b.global_position) * Vector3(1, 0, 1)).normalized()
	G.folk.add_child(t)
	q.tug = t
	for m: Dictionary in men:
		q._free(q.person(m))
	b.moored = false
	b.freeze = true
	b.held = true
	return Lang.t("Заводим канаты. Тянем лодку %s") % (Lang.t("на берег") if out_ else Lang.t("в воду"))


## Пологий выход на берег: [точка у кромки воды, место на суше]. Крутой склон не годится.
static func ramp(b: Vehicle) -> Array:
	return ramp_at(b.global_position, b._len)


static func ramp_at(o: Vector3, len: float) -> Array:
	var best := []
	var bd := 1e9
	var need_ := len + 1.0
	for i in 48:
		var d := Vector3(cos(i * TAU / 48), 0, sin(i * TAU / 48))
		var r := 1.0
		while r < 45.0:
			var p := o + d * r
			if G.world.water_level(p.x, p.z) < -900.0:
				# Куда здесь поднимается берег.
				var up := Vector3(G.world.height(p.x + 1.5, p.z) - G.world.height(p.x - 1.5, p.z), 0, G.world.height(p.x, p.z + 1.5) - G.world.height(p.x, p.z - 1.5))
				var h0 := G.world.height(p.x, p.z)
				for dir: Vector3 in [d, up.normalized() if up.length() > 0.05 else d]:
					if dir.dot(d) < -0.1:
						continue
					var worst := 0.0
					var ok := true
					var last := h0
					for k in range(1, int(need_) + 2):
						var q := p + dir * k
						var h := G.world.height(q.x, q.z)
						worst = maxf(worst, absf(h - last))
						last = h
						ok = ok and G.world.water_level(q.x, q.z) < -900.0
					# Поперёк тоже ровно, и ничего не стоит на пути.
					var side := dir.cross(Vector3.UP)
					var m := p + dir * need_ * 0.6
					worst = maxf(worst, absf(G.world.height(m.x + side.x, m.z + side.z) - G.world.height(m.x - side.x, m.z - side.z)) * 0.5)
					if not ok or worst > 0.42 or last - h0 > need_ * 0.32 or not G.build.structure.near(m + Vector3(0, 0.6, 0), 2.6).is_empty():
						continue
					var cost := r + worst * 40.0
					if cost < bd:
						bd = cost
						best = [p, p + dir * need_]
				break
			r += 1.0
	return best


## Место человека: первые у бортов, остальные вдоль двух канатов впереди. {at, yaw, pull}.
func seat(m: Dictionary) -> Dictionary:
	if not is_instance_valid(v):
		return {}
	var i := s.mates.find(m)
	var side := _dir.cross(Vector3.UP)
	var e := 1.0 if i % 2 else -1.0
	var p := v.global_position
	if i < 2:
		p += side * e * (v._wide * 0.5 + 0.5) - _dir * v._len * 0.15
	else:
		p += _dir * (v._len * 0.5 + 1.6 + (i / 2 - 1) * 1.1) + side * e * 0.55
	p.y = maxf(G.world.top(p.x, p.z), G.water.level(p) - 1.0)
	return {"at": p, "yaw": atan2(-_dir.x, -_dir.z) + (0.0 if i < 2 else PI)}


func _physics_process(dt: float) -> void:
	if not is_instance_valid(v) or v.lost or v.driven:
		_end("")
		return
	_t += dt
	if not _go:
		# Ждём, пока встанут к канатам.
		var here := 0
		for m: Dictionary in s.mates:
			var q := s.person(m)
			var a := seat(m)
			if q and G.flat(q.global_position - (a.at as Vector3)).length() < 1.3:
				here += 1
		_go = here >= mini(need(v), s.mates.size()) or _t > 14.0
		return
	var to: Vector3 = _way[0]
	var d := (to - v.global_position) * Vector3(1, 0, 1)
	if d.length() < 0.4 and _way.size() > 1:
		_way.pop_front()
		_want = (((_way[0] as Vector3) - v.global_position) * Vector3(1, 0, 1)).normalized()
		return
	if _want != Vector3.ZERO:
		_dir = _dir.slerp(_want, 1.0 - exp(-dt * 1.2)).normalized()
	if d.length() < 0.25:
		_end(Lang.t("Лодка на берегу") if out else Lang.t("Лодка на воде"))
		return
	# Рывками: раз-два, взяли.
	var beat := maxf(0.0, sin(_t * 3.0))
	if beat > 0.95 and fmod(_t, 2.1) < dt * 1.5:
		G.snd.any("creak", 3, v.global_position, -8.0)
	var step := d.normalized() * (0.5 + 1.2 * beat) * dt
	var p := v.global_position + step
	# Нос смотрит туда, куда тянут, киль лежит по земле или на воде.
	var fw := _dir
	var a := p + fw * v._len * 0.35
	var b := p - fw * v._len * 0.35
	var ya := _bed(a)
	var yb := _bed(b)
	var up := Vector3(fw.x * v._len * 0.7, ya - yb, fw.z * v._len * 0.7).normalized()
	var bs := Basis(up.cross(Vector3.UP).normalized() * 1.0, Vector3.UP, Vector3.BACK)
	var z := -up
	var x := Vector3.UP.cross(z).normalized()
	bs = Basis(x, z.cross(x), z)
	# Дорожка ведёт кормой вперёд, если так ближе разворачиваться.
	if (-v.global_basis.z).dot(fw) < -0.2:
		bs = Basis(-x, z.cross(x), -z)
	var y := (ya + yb) * 0.5 - _keel_low()
	v.global_transform = Transform3D(v.global_basis.orthonormalized().slerp(bs.orthonormalized(), 1.0 - exp(-dt * 1.6)), Vector3(p.x, lerpf(v.global_position.y, y, 1.0 - exp(-dt * 3.0)), p.z))
	v.reset_physics_interpolation()
	_ropes()


func _bed(p: Vector3) -> float:
	var l := G.water.level(p)
	return maxf(G.world.top(p.x, p.z), l - Rowing.draft(v.parts) if l > -900.0 else -1e9)


var _low := INF
var _want := Vector3.ZERO


## Насколько низ киля ниже начала координат лодки.
func _keel_low() -> float:
	if _low == INF:
		_low = 0.0
		for p in v.parts:
			if p.data.get("form", "") == "keel":
				_low = p.xf.origin.y - Shaped.KEEL.x * 0.5
				return _low
			_low = minf(_low, p.xf.origin.y - p.size.y * 0.5)
	return _low


func _ropes() -> void:
	if _rope == null:
		_rope = MeshInstance3D.new()
		_rope.material_override = G.mat("solid")
		_rope.top_level = true
		add_child(_rope)
	var u := Shaped.Soup.new()
	var side := _dir.cross(Vector3.UP)
	var o := v.global_position
	var n := maxi(0, (s.mates.size() - 2 + 1) / 2)
	var nose := o + _dir * v._len * 0.46 + Vector3(0, 0.35, 0)
	for e: float in [-1.0, 1.0]:
		var last := nose
		for i in n:
			var p := o + _dir * (v._len * 0.5 + 1.6 + i * 1.1) + side * e * 0.55
			p.y = maxf(G.world.top(p.x, p.z), G.water.level(p) - 1.0) + 0.85
			Props.bar(u, last - o, p - o, 0.022, 0.022, Shaped.ROPE)
			last = p
	if n > 0:
		_rope.mesh = Shaped.to_mesh(u)
	_rope.global_transform = Transform3D(Basis.IDENTITY, o)


func _end(text: String) -> void:
	if is_instance_valid(v):
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO
		v.moored = true
		v.held = out and text != ""
	if text != "":
		G.say("%s: %s" % [s.word(), text.to_lower()], "ok")
	s.tug = null
	queue_free()
