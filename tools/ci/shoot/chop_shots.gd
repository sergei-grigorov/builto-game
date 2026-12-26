extends RefCounted
# Рубка: стена, жердь, потолок и пол до удара, после первого, после перерубания и после обвала. wip/s-chop
var T: Node

func eye(from: Vector3, to: Vector3, n: String, wait := 1.0) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = from - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - from
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await T.sec(wait)
	await T.shot(n)

func near(at: Vector3, r: float) -> Array:
	return Array(G.build.structure.near(at, r)).map(func(id: int) -> Build.Piece: return G.build.parts[id])

func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	T = t
	var R: RefCounted = load("res://tests/run_chop.gd").new()
	R.T = t
	var c: Vector3 = await load("res://tests/run_houses.gd").field(t)
	R.c = c
	G.sky.set_weather("clear", 90.0)
	G.sky.time = 3.42
	var B := G.build
	# стена сруба
	var at := c + Vector3(0, 0.02, 0)
	var ids: Array = R._hut(at)
	var e := at + Vector3(-1.2, 1.6, -4.6)
	var to := at + Vector3(0.1, 1.1, -2.0)
	await eye(e, to, "chop_wall0", 7.0)
	var one: Build.Piece = B.parts[R._front(ids, at, 3)[0]]
	var y := one.xf.origin
	B.chew(one, y + Vector3(-0.5, 0.05, -0.16), 0.4)
	await eye(e, to, "chop_wall1", 1.5)
	B.chew(one, y + Vector3(-0.5, 0, -0.16), 0.35)
	B.cut(one, y + Vector3(-0.5, 0, -0.16))
	await eye(e, to, "chop_wall2", 1.5)
	for p: Build.Piece in near(y + Vector3(0.6, 0, 0), 0.3).filter(func(p: Build.Piece) -> bool: return p.data.has("sev")):
		B.cut(p, y + Vector3(0.8, 0, -0.16))
	await eye(e, to, "chop_wall3", 2.5)
	R._clear(near(at + Vector3(0, 1, 0), 6.0).map(func(p: Build.Piece) -> int: return p.id))
	R._sweep()
	# жерди на столбах
	var up_ := Basis(Vector3.BACK, PI * 0.5)
	for i in 3:
		B.add("log", Transform3D(up_, c + Vector3(i * 2.2 - 2.2, 0.55, 0)), Vector3(1.7, 0.16, 0.16), {}, true)
	for h: float in [0.5, 1.0]:
		B.add("stick", Transform3D(Basis.IDENTITY, c + Vector3(0, h, -0.11)), Vector3(4.6, 0.09, 0.09), {}, true)
	e = c + Vector3(0.6, 1.5, -2.4)
	to = c + Vector3(1.0, 0.8, 0)
	await eye(e, to, "chop_rail0", 2.0)
	var rail: Build.Piece = near(c + Vector3(0, 1.0, -0.11), 0.05).filter(func(p: Build.Piece) -> bool: return p.item == "stick" and p.xf.origin.y > c.y + 0.8)[0]
	B.chew(rail, c + Vector3(0.5, 1.03, -0.13), 0.05)
	await eye(e, to, "chop_rail1", 1.5)
	B.cut(rail, c + Vector3(0.5, 1.0, -0.11))
	await eye(e, to, "chop_rail2", 1.5)
	R._clear(near(c + Vector3(0, 0.6, 0), 4.0).map(func(p: Build.Piece) -> int: return p.id))
	R._sweep()
	# потолок и пол
	var xf := Transform3D(Basis.IDENTITY, c + Vector3(0, 0.45, 0))
	var s := Houses.stand("burgher", xf, "", 0)
	await t.sec(3.0)
	var h: Dictionary = s.home
	var top := xf.origin.y + float(h.lift) + float(h.H)
	var big: Build.Piece = B.parts[(s.ids as Array).filter(func(id: int) -> bool: return Flooring.sheet(B.parts[id]) and absf((B.parts[id] as Build.Piece).xf.origin.y - top) < 0.1)[0]]
	var z := big.xf.origin.z
	var x := xf.origin.x
	var spot := Vector3(x + float(h.w) * 0.13, top - 0.055, z)
	var beam: Build.Piece = null
	for p: Build.Piece in near(big.xf.origin, 1.0):
		if p.item == "beam" and not Flooring.joist(p, big.xf, big.size).is_empty() and absf(p.xf.origin.x - x) < 0.2:
			beam = p
	e = Vector3(x - float(h.w) * 0.30, top - 1.2, z + 1.0)
	to = spot + Vector3(0, -0.1, -0.3)
	await eye(e, to, "chop_ceil0", 4.0)
	B.chew(big, spot, 0.05)
	B.chew(beam, Vector3(x, top - 0.2, z), 0.12)
	await eye(e, to, "chop_ceil1", 2.0)
	B.cut(beam, Vector3(x, top - 0.13, z))
	await eye(e, to, "chop_ceil2", 4.0)
	await eye(Vector3(x + float(h.w) * 0.38, top + 1.5, z + 1.2), Vector3(x - 1.0, top - 0.4, z - 0.4), "chop_floor", 2.0)
