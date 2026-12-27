extends RefCounted
## Вёсла малых судов: сразу при судне, игрок гребёт без своего весла, команда помогает. Буквы: o - вёсла игрока, c - команда, d - заказ совпадает с готовым.

const KIND := ["dinghy", "sloop", "longboat", "cutter"]
var T: Node
var Y: RefCounted
var P: Player


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "ocd"
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 16)
	await t.sec(4.0)
	if only.contains("o"):
		for k: String in KIND:
			await _oars(k, s)
	if only.contains("c"):
		for k: String in ["longboat", "sloop"]:
			await _crew(k, s)
	if only.contains("d"):
		_same()


func _ship(k: String, s: Vector3) -> Vehicle:
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 16)
	var v := Shipwright.spawn(k, Transform3D(Basis.IDENTITY, s + Vector3(0, -0.3, 0)))
	await load("res://tests/run_ships.gd").ready(T, v)
	await T.sec(5.0)
	v.moored = false
	for p: Build.Piece in v.rig.spars + v.rig.lines:
		if p.data.has("sail"):
			p.data.up = 0.0
	return v


func _bench(v: Vehicle, i: int) -> Build.Piece:
	for p in v.parts:
		if p.data.get("form", "") == "thwart" and absf(float(p.data.x) - float(v.rows[i].piece.data.at)) < 0.1:
			return p
	return null


func _oars(k: String, s: Vector3) -> void:
	var v := await _ship(k, s)
	var l := G.water.level(v.global_position)
	var free := 1e9
	for r in v.rows:
		free = minf(free, (v.global_transform * r.position).y - l)
	T.ok(v.rows.size() >= {"dinghy": 3, "sloop": 2, "longboat": 4, "cutter": 2}[k], "%s: вёсел пар %d, уключины над водой %.2f м, расчёт %s, масса %d, осадка %.2f" % [k, v.rows.size(), free, str(v.rows[0].piece.data.get("drop", "-")) if not v.rows.is_empty() else "", int(v.mass), l - v.global_position.y])
	if v.rows.is_empty():
		return
	# Убранные вёсла лежат внутри борта: ни рукоять, ни лопасть не торчат наружу.
	for r in v.rows:
		if r.piece.data.has("lay"):
			for n: MeshInstance3D in r.get_children():
				var b := n.mesh.get_aabb()
				for e: Vector3 in [Vector3(0, 0, b.position.z), Vector3(0, 0, b.end.z)]:
					var q := r.transform * n.transform * e
					var half := 0.0
					for p in v.parts:
						if p.data.get("form", "") == "rib" and absf(p.xf.origin.z - q.z) < 1.1:
							half = maxf(half, float(p.data.w))
					T.ok(absf(q.x) < half + 0.02, "%s: убранное весло внутри борта: %.2f при полуширине %.2f" % [k, absf(q.x), half])
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	P.bag.touch()
	var q := _bench(v, 0)
	v.board(v.piece_at(v.shape_owner_get_shape_index(q.owner_id, 0)))
	P.set_physics_process(true)
	P.energy = 100.0
	T.ok(v.at_oars(), "%s: сел за вёсла без своего весла" % k)
	var from := v.global_position
	var most := 0.0
	var wet := false
	for i in 100:
		P.stick = Vector2(0, -1)
		await T.sec(0.1)
		most = maxf(most, G.flat(v.linear_velocity).length())
		if i > 30:
			for r in v.rows:
				if r.active:
					var n := r.get_child(1) as MeshInstance3D
					var tip := v.global_transform * r.transform * n.transform * Vector3(0, 0, n.mesh.get_aabb().end.z)
					wet = wet or tip.y < G.water.level(tip)
	var far := G.flat(v.global_position - from).length()
	T.ok(far > 5.0 and v.global_basis.y.y > 0.9, "%s: один гребец прошёл %.1f м за 10 с, до %.1f м/с" % [k, far, most])
	T.ok(wet and v.rows.filter(func(r: Rowing) -> bool: return r.active).size() == 1, "%s: лопасть достаёт до воды, машет одна пара" % k)
	var yaw := v.global_rotation.y
	for i in 50:
		P.stick = Vector2(1, -0.6)
		await T.sec(0.1)
	T.ok(absf(angle_difference(yaw, v.global_rotation.y)) > 0.3, "%s: поворот за 5 с %.0f°" % [k, rad_to_deg(angle_difference(yaw, v.global_rotation.y))])
	P.stick = Vector2.ZERO
	P.leave_vehicle()
	T.ok(not v.at_oars() and v.water < 0.05, "%s: встал, лодка сухая" % k)
	v.lost = true
	v.queue_free()
	await T.sec(0.5)


func _crew(k: String, s: Vector3) -> void:
	var v := await _ship(k, s)
	var c := G.folk.squad
	c.sea = true
	c.mates = []
	var home: Dictionary = G.folk.around(P.global_position, 2)[0]
	home.born = true
	for i in 5:
		var m := {"village": home.id, "index": 400 + i, "name": "Матрос %d" % i, "role": "", "job": "stay", "work": "hunter", "fed": G.sky.time, "tired": 0.0, "at": G.arr(P.global_position), "post": G.arr(P.global_position)}
		c.mates.append(m)
		c._bring(m)
		c.set_role(m, ["helm", "sail", "sail", "sail", "sail"][i], v)
	# Парусов нет: рулевой ведёт, остальные садятся на вёсла.
	for p: Build.Piece in v.rig.spars + v.rig.lines:
		p.data.erase("sail")
	c.course = v.global_rotation.y
	c.go = true
	var from := v.global_position
	var busy := 0
	for i in 30:
		await T.sec(1.0)
		P.global_position = v.global_position + Vector3(0, 8, 14)
		G.sky.time = 3.42
		busy = maxi(busy, v.rows.filter(func(r: Rowing) -> bool: return r.active).size())
	var men := c.mates.filter(func(m: Dictionary) -> bool: return c.person(m) and (c.person(m).brain as Mate).task == "row").size()
	T.ok(busy >= 2 and men >= 3, "%s: команда на вёслах: пар %d, гребцов %d" % [k, busy, men])
	T.ok(G.flat(v.global_position - from).length() > 15.0, "%s: ушли на вёслах на %.0f м" % [k, G.flat(v.global_position - from).length()])
	await T.shot("sw_%s_crew" % k)
	c.go = false
	await T.sec(14.0)
	T.ok(not v.rows.any(func(r: Rowing) -> bool: return r.active), "%s: встали - вёсла убраны" % k)
	for m: Dictionary in c.mates.duplicate():
		if c.person(m):
			c.person(m).queue_free()
			G.folk.people.erase(c.person(m))
	c.mates = []
	v.lost = true
	v.queue_free()
	await T.sec(0.5)


## Заказ на верфи - те же банки, уключины и вёсла на тех же местах, что у готового судна.
func _same() -> void:
	for k: String in KIND:
		var o := Draft.model(k)
		var a := Shipwright.parts(k).filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "oars").map(func(p: Build.Piece) -> float: return float(p.data.at))
		var b: Array = o.oars
		T.ok(a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return absf(float(a[i]) - float(b[i])) < 0.11), "%s: вёсла в заказе там же: %s и %s" % [k, a, b])
		T.ok(not "oars" in o.none, "%s: этап с вёслами в заказе есть" % k)
