class_name Skyline
extends MeshInstance3D
## Судно у самого края видимости: одна лёгкая сетка на чертёж - корпус, мачты, паруса. Команды, груза и физики у него нет, рейс идёт
## записью (Dockside.far). Подойдёт ближе - на этом же месте встаёт настоящее.

const NEAR := 330.0  # ближе судно уже настоящее
const FAR := 420.0  # а настоящее уходит в запись только здесь: на самой границе не мелькает

static var _made := {}  # чертёж -> сетка

var _p := Vector3.INF
var _yaw := 0.0
var _tag := ""


static func show_at(t: Dictionary, old: Skyline) -> Skyline:
	var n := old
	if n == null:
		n = Skyline.new()
		n.material_override = G.mat("solid")
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		Shade.cast(n, false)
		G.folk.add_child(n)
	if n._tag != t.plan:
		n.mesh = _of(t.plan)
		n._tag = t.plan if n.mesh != null else ""
	return n


## Место из записи меняется рывками - отошло от причала, повернуло у буя, - а глазу нужен ровный ход.
func follow(p: Vector3, yaw: float, dt: float) -> void:
	var l := G.world.water_level(p.x, p.z)
	p.y = l if l > -900.0 else p.y
	if _p == Vector3.INF or _p.distance_to(p) > 70.0:
		_p = p
		_yaw = yaw
	_p = _p.move_toward(p, 4.5 * dt)
	_yaw = lerp_angle(_yaw, yaw, 1.0 - exp(-dt * 0.35))
	var tm := Time.get_ticks_msec() * 0.001 + float(get_instance_id() % 50)
	global_transform = Transform3D(Basis(Vector3.UP, _yaw) * Basis(Vector3.BACK, sin(tm * 0.7) * 0.015), _p)


static var _asked := {}  # чертёж -> его лепит рабочий поток


## null - ещё лепят: на четырёх сотнях метров парус покажется кадром позже, а в кадре он стоил рывка.
static func _of(plan: String) -> ArrayMesh:
	if _made.has(plan):
		return _made[plan]
	if not _asked.has(plan):
		_asked[plan] = true
		var c := Traders.of(plan)
		G.job(func() -> void:
			var m := _form(c)
			(func() -> void:
				_made[plan] = m
				_asked.erase(plan)).call_deferred())
	return null


static func _form(c: Dictionary) -> ArrayMesh:
	var s := Shaped.Soup.new()
	var l := float(c.l)
	var w := float(c.wide) * 0.5
	var top := maxf(0.7, float(c.h) - float(c.draw))
	var bow := float(c.get("bow", 0.0))
	var stern := float(c.get("stern", 0.0))
	var hull := Color("6b4a33")
	var trim := Color("8e6a45")
	# Обводы: острый нос, широкая середина, срезанная корма. Нос смотрит в -Z.
	var ring := func(u: float) -> Array:
		var k := clampf(sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, -u), 2.6))), 0.03, 1.0) * lerpf(1.0, 0.72, smoothstep(0.55, 1.0, u))
		var y := top + bow * smoothstep(0.45, 0.9, -u) + stern * smoothstep(0.4, 0.75, u)
		return [Vector3(w * k, y, u * l * 0.5), Vector3(w * k * 0.72, -0.6, u * l * 0.47)]
	var n := 9
	for i in n:
		var a: Array = ring.call(-1.0 + 2.0 * i / n)
		var b: Array = ring.call(-1.0 + 2.0 * (i + 1) / n)
		for e: float in [1.0, -1.0]:
			var m := Vector3(e, 1, 1)
			_quad(s, (a[0] as Vector3) * m, (b[0] as Vector3) * m, (b[1] as Vector3) * m, (a[1] as Vector3) * m, Vector3(e, 0.1, 0), hull)
		var in_ := Vector3(0, 0.45, 0)
		_quad(s, a[0] - in_, b[0] - in_, (b[0] as Vector3) * Vector3(-1, 1, 1) - in_, (a[0] as Vector3) * Vector3(-1, 1, 1) - in_, Vector3.UP, trim)
	var z: Array = ring.call(1.0)
	_quad(s, z[0], (z[0] as Vector3) * Vector3(-1, 1, 1), (z[1] as Vector3) * Vector3(-1, 1, 1), z[1], Vector3.BACK, hull)
	if float(c.sprit) > 0.0:
		Props.bar(s, Vector3(0, top + bow, -l * 0.47), Vector3(0, top + bow + float(c.sprit) * 0.4, -l * 0.5 - float(c.sprit) * 0.8), 0.2, 0.2, trim)
	for q: Array in c.get("masts", []):
		var at := -float(q[0]) * l
		var h := float(q[1]) - (float(c.draw) if c.has("square") else 0.0)
		Props.bar(s, Vector3(0, 0, at), Vector3(0, h, at), 0.028 * h * 0.6, 0.028 * h * 0.6, trim)
		var rig := str(q[2]) if q[2] is String else ""
		if not rig in ["", "cross", "mizzen", "snow", "cog"]:
			# Косой парус: гафель, латинский рей или рейка люггера, сбоку он виден целиком.
			var long := minf(l * 0.34, h * 0.62)
			var hook := Vector3(0, h * (0.96 if rig == "lateen" else 0.90), at + (long * 0.62 if rig != "lateen" else long * 0.45))
			var luff := Vector3(0, h * (0.72 if rig != "lateen" else 0.34), at + (0.2 if rig != "lateen" else -long * 0.55))
			var tack := Vector3(0, top + 1.3, luff.z)
			var clew := Vector3(0, top + 1.5, at + long)
			for e: float in [1.0, -1.0]:
				_quad(s, luff, hook, clew, tack, Vector3(e, 0.1, 0), Color("e6d8b8"))
			Props.bar(s, luff, hook, 0.13, 0.13, trim)
			if rig != "topgaff":
				continue
		var tiers := int(q[2]) if not q[2] is String else 1 if rig == "cog" else clampi(roundi((h - top) / 7.0), 2, 3)
		for i in tiers:
			var from := top + 1.6 if rig != "topgaff" else h * 0.74
			var lo := lerpf(from, h * 0.94, float(i) / tiers)
			var hi := lerpf(from, h * 0.94, float(i + 1) / tiers) - 0.3
			var r := w * lerpf(1.7, 1.1, float(i) / maxf(1.0, tiers))
			var a := Vector3(-r, hi, at - 0.25)
			var b := Vector3(r, hi, at - 0.25)
			var d := Vector3(r * 1.08, lo, at - 0.25)
			var e := Vector3(-r * 1.08, lo, at - 0.25)
			_quad(s, a, b, d, e, Vector3.FORWARD, Color("e9dcbf"))
			_quad(s, a, b, d, e, Vector3.BACK, Color("dccdae"))
			Props.bar(s, Vector3(-r, hi, at - 0.2), Vector3(r, hi, at - 0.2), 0.14, 0.14, trim)
			# Косые паруса между мачтами: сбоку судно узнают по ним.
			var g := Vector3(0, hi, at + 0.3)
			var o := Vector3(0, lo, at + l * 0.24)
			var u := Vector3(0, lo, at + 0.3)
			if i == 0 and rig != "topgaff":
				for e2: float in [1.0, -1.0]:
					s.tri(g, o, u, Vector3(e2, 0.1, 0), Color("e2d4b4"), 15.0, Vector3(-e2 * 3.0, lo, at))
	return Shaped.to_mesh(s)


static func _quad(s: Shaped.Soup, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	var mid := n * -3.0
	s.tri(a, b, c, n, col, 15.0, mid)
	s.tri(a, c, d, n, col, 15.0, mid)
