extends RefCounted
## Вооружение судов: каждый вид стоит целиком, снасти кончаются на своих местах и не режут палубу, парус тянет, как ему положено.
## Буквы: a - все виды на одном корпусе, p - готовые чертежи, w - ход к ветру, o - постановка и рифы, k - каталог, f - упавшая мачта.

const RIGS: Dictionary = {
	"sloop": [[0.10, 15.0, 0, "gaff"]],
	"cutter": [[0.10, 19.0, 0, "topgaff"]],
	"bermuda": [[0.12, 18.0, 0, "leg"]],
	"ketch": [[0.13, 16.5, 0, ""], [-0.27, 12.0, 0, "gaff"]],
	"schooner": [[0.18, 15.5, 0, "gaff"], [-0.12, 16.5, 0, "gaff"]],
	"tops_schooner": [[0.18, 19.0, 0, "topgaff"], [-0.13, 19.5, 0, "gaff"]],
	"brigantine": [[0.21, 18.0, 0, ""], [-0.13, 19.0, 0, "gaff"]],
	"snow": [[0.21, 18.0, 0, ""], [-0.13, 20.0, 0, "snow"]],
	"brig": [[0.21, 18.0, 0, ""], [-0.15, 19.5, 0, ""]],
	"ship": [[0.27, 18.0, 0, ""], [0.0, 20.0, 0, ""], [-0.29, 16.0, 0, "cross"]],
	"ship_old": [[0.27, 18.0, 0, ""], [0.0, 20.0, 0, ""], [-0.29, 15.0, 0, "mizzen"]],
	"carrack": [[0.27, 14.0, 0, "cog"], [0.0, 19.0, 2, ""], [-0.30, 13.0, 0, "lateen"]],
	"xebec": [[0.27, 14.0, 0, "lateen"], [0.0, 16.0, 0, "lateen"], [-0.30, 12.0, 0, "lateen"]],
	"lugger": [[0.27, 14.0, 0, "lug"], [0.0, 15.5, 0, "lug"], [-0.36, 10.0, 0, "lug"]],
}


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "apwof"
	var P := G.player
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 9, 26)
	await t.sec(5.0)
	P.health = 100.0
	if only.contains("a"):
		for id: String in RIGS:
			var v := hull(id, s)
			await t.sec(0.6)
			look_over(t, v, id)
			gone(v)
			await t.sec(0.2)
	if only.contains("p"):
		for id: String in ["ketch", "brig", "fluyt", "galleon", "indiaman", "frigate28", "liner74", "liner1"]:
			var v := Shipwright.spawn(id, Transform3D(Basis.IDENTITY, s))
			v.freeze = true
			await t.sec(0.6)
			look_over(t, v, id)
			gone(v)
			await t.sec(0.2)
	if only.contains("w"):
		await _polar(t, s)
	if only.contains("o"):
		await _canvas(t, s)
	if only.contains("f"):
		await _fallen(t, s)


## Судно этого вида на корпусе брига.
static func hull(id: String, at: Vector3) -> Vehicle:
	var c: Dictionary = Shipwright.PLANS.brig.duplicate(true)
	c.masts = RIGS[id]
	if id in ["ketch", "xebec", "lugger"]:
		c.sprit = 4.0
	Shipwright.drafts["r_" + id] = c
	var v := Shipwright.spawn("r_" + id, Transform3D(Basis.IDENTITY, at))
	v.freeze = true
	return v


static func gone(v: Vehicle) -> void:
	v.lost = true
	v.queue_free()


## Снасти судна целиком: рангоут над палубой, канаты не кончаются в пустоте и не проходят сквозь настил.
static func look_over(t: Node, v: Vehicle, id: String) -> void:
	var r := v.rig
	if r.dirty:
		r.refresh()
	r._laid = false
	r._strings(5.0)
	var yards := r.spars.filter(func(p: Build.Piece) -> bool: return p.fix == "yard").size()
	var booms := r.spars.size() - yards
	var jibs := r.lines.filter(func(l: Build.Piece) -> bool: return l.data.has("sail")).size()
	var live := 0
	var low := []
	var odd := []
	var all := []
	for q: Array in r.tackle.still:
		all.append([q[0], q[1], "still"])
	for p: Build.Piece in r.tackle.hooks:
		var m := r.tackle.moves(p)
		for i in 2:
			for q: Array in m[i]:
				all.append([q[0], q[1], "%s %d" % [p.fix, int(p.data.get("tier", -1))]])
				live += 1
	for q: Array in all:
		var a: Vector3 = q[0]
		var b: Vector3 = q[1]
		if not a.is_finite() or not b.is_finite() or a.distance_to(b) > 60.0:
			odd.append(q)
			continue
		# Канат над палубой не ныряет под неё: смотрим точки вдоль него внутри бортов.
		for k in 9:
			var o := a.lerp(b, k / 8.0)
			var f := under(r, o)
			if f.y > 0.0 and o.y < f.y - 0.12 and o.y > f.y - 1.6 and absf(f.z) < f.x - 0.45:
				low.append([q[2], a.snappedf(0.1), b.snappedf(0.1), snappedf(f.y, 0.1)])
				break
	print("    %s: рей %d, косых %d, на штагах %d, стоячих ниток %d, ходовых %d, блоков %d" % [id, yards, booms, jibs, r.tackle.still.size(), live, r._ropes[1].multimesh.instance_count])
	t.ok(odd.is_empty(), "%s: у каждой снасти два конца на судне: %s" % [id, odd.slice(0, 3)])
	t.ok(low.is_empty(), "%s: канаты не проходят сквозь палубу: %d %s" % [id, low.size(), low.slice(0, 4)])
	for p in r.spars:
		if p.fix == "boom" and r._reach.has(p):
			t.ok(float(r._reach[p]) > 0.33, "%s: гик ходит до вант: %.2f" % [id, r._reach[p]])
	# За штурвалом стоят: канаты, кроме привода руля, обходят это место.
	for w: Build.Piece in v.parts:
		if w.item != "helm":
			continue
		var man := w.xf.origin + Vector3(0, -0.7, 0.55)  # у судна корма в +z, рулевой лицом к носу
		var hit := []
		for l: Build.Piece in r.lines:
			if l.data.role == "steer":
				continue
			for q: Array in r.path(l)[0]:
				for i in (q[0] as Array).size() - 1:
					var c := Geometry3D.get_closest_points_between_segments(q[0][i], q[0][i + 1], man + Vector3(0, 0.1, 0), man + Vector3(0, 1.75, 0))
					if c[0].distance_to(c[1]) < 0.38:
						hit.append([l.data.role, snappedf(c[0].distance_to(c[1]), 0.01), (q[0][i] - man).snappedf(0.01), (q[0][i + 1] - man).snappedf(0.01)])
		t.ok(hit.is_empty(), "%s: канаты не проходят сквозь рулевого: %s" % [id, hit.slice(0, 3)])


## Верхний настил под этим местом: {x - полуширина борта, y - высота, z - насколько место в стороне от киля}. Осей две: судна и киля.
static func under(r: Rig, o: Vector3) -> Vector3:
	for m: Build.Piece in r._masts:
		var k: Build.Piece = r._by.get(int(m.data.keel))
		var q := k.xf.affine_inverse() * o
		var y := r.tackle.deck(k, q.x)
		if y < 0.4 or absf(q.x) > k.size.x * 0.5:
			return Vector3.ZERO
		return Vector3(absf((k.xf.affine_inverse() * r.tackle.edge(k, q.x, 1.0)).z), y + k.xf.origin.y, q.z)
	return Vector3.ZERO


## Тяга вперёд при лучшей постановке парусов.
func _polar(t: Node, s: Vector3) -> void:
	var got := {}
	for id: String in ["schooner", "cutter", "xebec", "brig", "ship", "ship_old", "carrack"]:
		var v := hull(id, s)
		await t.sec(0.4)
		var line := []
		var most := 0.0
		for deg in range(30, 181, 10):
			var f: float = v.rig.drive(float(deg))
			line.append(f)
			most = maxf(most, f)
		var near := 180
		for i in line.size():
			if float(line[i]) > most * 0.16:
				near = 30 + i * 10
				break
		got[id] = [near, line[-1], line[3], most, roundi(line[2] / most * 100.0)]
		print("    %s: с %d градусов; %s" % [id, near, line.map(func(q: float) -> int: return roundi(q / most * 100.0))])
		gone(v)
		await t.sec(0.2)
	t.ok(got.schooner[4] > got.ship[4] * 2 and got.cutter[4] > got.brig[4] * 2, "косые идут круче к ветру, тяга на 50 градусах из ста: шхуна %d, тендер %d, бриг %d, корабль %d" % [got.schooner[4], got.cutter[4], got.brig[4], got.ship[4]])
	t.ok(got.carrack[0] >= got.ship[0], "каракка к ветру хуже корабля: %d и %d" % [got.carrack[0], got.ship[0]])
	t.ok(got.brig[1] > got.schooner[1] * 1.15, "по ветру прямые тянут сильнее: %.0f и %.0f" % [got.brig[1], got.schooner[1]])


## Поставить, взять рифы, убрать: марса-рей спускается вместе с парусом, полотно не ложится на палубу.
func _canvas(t: Node, s: Vector3) -> void:
	var v := hull("brig", s)
	await t.sec(0.5)
	var top: Build.Piece = v.rig.spars.filter(func(p: Build.Piece) -> bool: return int(p.data.get("tier", 0)) == 1)[0]
	var y1 := Rig.now(top).origin.y
	top.data.up = 0.35
	var y2 := Rig.now(top).origin.y
	top.data.up = 0.0
	var y3 := Rig.now(top).origin.y
	t.ok(y1 > y2 + 0.8 and y2 > y3 + 0.4, "марса-рей опускают, беря рифы и убирая: %.1f, %.1f, %.1f" % [y1, y2, y3])
	var low: Build.Piece = v.rig.spars.filter(func(p: Build.Piece) -> bool: return int(p.data.get("tier", 0)) == 0 and p.data.mast == top.data.mast)[0]
	t.ok(y3 > Rig.now(low).origin.y + 0.5, "убранный марсель лежит над нижней реей: %.1f над %.1f" % [y3, Rig.now(low).origin.y])
	var d: Dictionary = v.save()
	t.ok(d.has("parts") and str(d.parts).contains("parts"), "составные мачты пишутся в запись")
	gone(v)
	await t.sec(0.2)


## Мачту сбили: её рей, паруса и канаты падают, чужие остаются.
func _fallen(t: Node, s: Vector3) -> void:
	var v := hull("brig", s)
	await t.sec(0.6)
	var n := v.rig.spars.size()
	var m: Build.Piece = v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") == "keel")[0]
	v._burst(m)
	await t.sec(0.8)
	t.ok(v.rig.spars.size() < n and v.rig.spars.size() > 0, "упала мачта: рей было %d, осталось %d" % [n, v.rig.spars.size()])
	t.ok(v.rig._ropes[0].multimesh.instance_count == v.rig.tackle.still.size(), "нитки переложены")
	gone(v)
	await t.sec(0.2)
