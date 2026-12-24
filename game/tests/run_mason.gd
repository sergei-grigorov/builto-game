extends RefCounted
## Помощник стройки: доска на ребре, стена рядами, пол по балкам, крыша по стропилам, борт по шпангоутам.

var t: Node


func run(tt: Node, seed_v: int) -> void:
	t = tt
	await t.begin(seed_v)
	G.opt.tips = false
	var P := G.player
	var o: Vector3 = _flat(P.global_position)
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if it.p.distance_to(o) < 16.0:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	await t.put(o + Vector3(0, 0.3, 2.1))
	await t.sec(1.5)
	# Доска на длинном узком ребре прямо на земле.
	t.hold("plank", 20)
	t.give("wedge", 60)
	P.acts.pose = Mason.EDGE
	await t.aim(t.ground(o.x, o.z))
	print("    ", t.names())
	await t.do("Положить")
	var a := _last()
	t.ok(absf(a.xf.basis.z.normalized().y) > 0.98, "доска стоит на длинном ребре")
	# Стена: смотрим на верхний край и просто жмём.
	P.acts.pose = Mason.AUTO
	for i in 7:
		await t.aim(_last().xf.origin + Vector3(0, 0.07, 0))
		if i == 2:
			await t.shot("m_wall1")
		await t.do("Положить")
	var top := _last()
	t.ok(absf(top.xf.origin.y - a.xf.origin.y - 7 * 0.25) < 0.03, "семь досок встали ровными рядами: %.2f" % (top.xf.origin.y - a.xf.origin.y))
	t.ok(Vector2(top.xf.origin.x - a.xf.origin.x, top.xf.origin.z - a.xf.origin.z).length() < 0.02, "стена не съехала вбок")
	# В длину: смотрим у конца доски.
	await t.aim(a.xf.origin + a.xf.basis.x.normalized() * 0.92)
	await t.do("Положить")
	var b := _last()
	t.ok(absf((b.xf.origin - a.xf.origin).dot(a.xf.basis.x.normalized()) - 2.0) < 0.03, "доска продолжила стену в длину")
	# Держим кнопку, глядя на нижнюю доску: ряды растут сами.
	await t.aim(b.xf.origin + Vector3(0, 0.07, 0))
	for i in 4:
		await t.do("Положить")
	t.ok(absf(_last().xf.origin.y - b.xf.origin.y - 1.0) < 0.03, "ряд за рядом без нового прицела: %.2f" % (_last().xf.origin.y - b.xf.origin.y))
	await t.shot("m_wall2")
	# Стойки и стропила: доски ложатся поперёк.
	var c := o + Vector3(9, 0, 0)
	c.y = G.world.top(c.x, c.z)
	var sz := Vector3(2.6, 0.16, 0.16)
	for i in 3:
		for s: float in [-1.0, 1.0]:
			var ang := deg_to_rad(35.0) * -s
			var x := c + Vector3(s * 1.03, 2.55, (i - 1) * 0.92)
			G.build.add("beam", Transform3D(Basis(Vector3.BACK, ang), x), sz)
			G.build.add("beam", Transform3D(Basis(Vector3.BACK, PI * 0.5), c + Vector3(s * 1.95, 0.95, (i - 1) * 0.92)), Vector3(2.0, 0.16, 0.16))
	await t.put(c + Vector3(3.4, 0.2, 0.4))
	await t.sec(0.6)
	var n0 := G.build.parts.size()
	var raft := c + Vector3(1.03, 2.55, 0)
	var down := Vector3(cos(deg_to_rad(35.0)), -sin(deg_to_rad(35.0)), 0)
	var up := Vector3(sin(deg_to_rad(35.0)), cos(deg_to_rad(35.0)), 0)
	G.terrain.pour(c + Vector3(3.6, 1.0, 0.4), 2.2, 2)
	await t.sec(1.0)
	await t.put(t.ground(c.x + 3.2, c.z + 0.4) + Vector3(0, 0.3, 0))
	await t.sec(0.8)
	await t.aim(raft + down * 0.78 + up * 0.08)
	print("    ", t.names())
	await t.do("Положить")
	var r := _last()
	t.ok(G.build.parts.size() == n0 + 1 and absf(r.xf.basis.y.normalized().dot(up)) > 0.97 and absf(r.xf.basis.x.normalized().z) > 0.97, "доска легла поперёк стропил по скату")
	for i in 6:
		await t.aim(_last().xf.origin - down * 0.08 + up * 0.03)
		await t.do("Положить")
	t.ok(absf(_last().xf.origin.distance_to(r.xf.origin) - 1.5) < 0.05, "крыша набрана рядами: %.2f" % _last().xf.origin.distance_to(r.xf.origin))
	await t.shot("m_roof")
	# Борт: доски по шпангоутам.
	t.give("plank", 20)
	t.hold("plank")
	var h := o + Vector3(-9, 0, 0)
	h.y = G.world.top(h.x, h.z)
	for i in 4:
		G.build.add("beam", Transform3D(Basis(Vector3.BACK, PI * 0.5 - 0.30), h + Vector3(0, 1.0, (i - 1.5) * 0.62)), Vector3(2.2, 0.16, 0.16))
	await t.put(h + Vector3(2.8, 0.3, 0.3))
	await t.sec(0.5)
	await t.aim(h + Vector3(-0.1, 0.55, 0.31))
	print("    ", t.names())
	await t.do("Положить")
	var s0 := _last()
	for i in 5:
		await t.aim(_last().xf.origin + _last().xf.basis.z.normalized() * 0.07 * signf(_last().xf.basis.z.y))
		await t.do("Положить")
	t.ok(_last().xf.origin.distance_to(s0.xf.origin) > 1.1, "борт обшит рядами: %.2f" % _last().xf.origin.distance_to(s0.xf.origin))
	await t.shot("m_hull")


func _last() -> Build.Piece:
	var best := -1
	for id: int in G.build.parts:
		best = maxi(best, id)
	return G.build.parts[best]


func _flat(p: Vector3) -> Vector3:
	var best := p
	var bs := 1e9
	for i in 200:
		var q: Vector3 = t.ground(p.x + sin(i * 2.4) * i * 0.35, p.z + cos(i * 2.4) * i * 0.35)
		var s := 0.0
		for k in 12:
			s += absf(G.world.height(q.x + cos(k * 0.52) * 9.0, q.z + sin(k * 0.52) * 9.0) - q.y)
		s += 50.0 if q.y < 1.5 else 0.0
		if s < bs:
			bs = s
			best = q
	return best
