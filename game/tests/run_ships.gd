extends RefCounted
## Смотр судов: этапы, виды с палуб при крене, пробоина, трюм и затопление. Буквы: b - берег, s - шлюп, k - кеч, g - галеон.

var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.44
	t.hold("")
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "bskg"
	var P := G.player
	P.set_physics_process(false)
	G.hud.pad.modulate.a = 0.0
	P.hands.visible = false
	if only.contains("b"):
		var home: Vector3 = await Y._flat(t)
		for k: Vector2i in G.flora._near:
			for it: Dictionary in G.flora._near[k].items:
				if it.p.distance_to(home) < 34.0:
					G.flora.gone[it.id] = 0
		G.flora.refresh_season()
		await t.sec(1.5)
		for i in 4:
			var v := Shipwright.spawn("ketch", Transform3D(Basis(Vector3.UP, 0.6), home + Vector3(0, 0.6, 0)), i)
			v.freeze = true
			await Y._look(t, home + Vector3(0, 1.6 if i < 3 else 4.0, 0), Vector3(9, 3.6, -5) if i < 3 else Vector3(14, 5.5, -8), "k_stage%d" % i)
			P.set_physics_process(false)
			if i < 3:
				v.lost = true
				v.queue_free()
				await t.sec(0.3)
	var s: Vector3 = Y._sea()
	P.global_position = s + Vector3(0, 8, 24)
	await t.sec(6.0)
	for name: String in ["sloop", "ketch", "galleon"]:
		if not only.contains({"sloop": "s", "ketch": "k", "galleon": "g"}[name]):
			continue
		var t0 := Time.get_ticks_msec()
		var v := Shipwright.spawn(name, Transform3D(Basis(Vector3.UP, 0.5), s - Vector3(0, float(Shipwright.PLANS[name].k) * 0.13, 0)))  # сразу по осадке: с высоты тяжёлое судно ныряет и черпает бортом
		print(name, ": деталей ", v.parts.size(), " собрано за ", Time.get_ticks_msec() - t0, " мс, объём ", snappedf(v._room, 0.1), " масса ", int(v.mass))
		await ready(t, v)
		await t.sec(8.0)
		var L := float(Shipwright.PLANS[name].l)
		print("   y ", snappedf(v.global_position.y, 0.01), " крен ", snappedf(v.global_basis.y.y, 0.001), " вода ", snappedf(v.water, 0.01))
		t.ok(v.global_basis.y.y > 0.97 and v.water < 0.1, name + " стоит ровно и сухой")
		await Y._look(t, v.global_position + Vector3(0, L * 0.28, 0), v.global_basis * Vector3(L * 0.95, L * 0.26, -L * 0.45), "%s_side" % name)
		P.set_physics_process(false)
		t.stats()
		await Y._look(t, v.global_position + Vector3(0, L * 0.15, 0), v.global_basis * Vector3(-L * 0.55, L * 0.62, L * 0.35), "%s_top" % name)
		P.set_physics_process(false)
		await _decks(t, v, name, "")
		# Крен: держим судно повёрнутым, пока снимаем.
		var up := v.global_transform
		v.freeze = true
		v.global_transform = Transform3D(Basis(up.basis.z.normalized(), 0.42) * up.basis, up.origin)
		await t.sec(0.3)
		await Y._look(t, v.global_position + Vector3(0, L * 0.2, 0), up.basis * Vector3(L * 0.95, L * 0.30, -L * 0.45), "%s_heel" % name)
		P.set_physics_process(false)
		await _decks(t, v, name, "_heel")
		v.global_transform = up
		v.freeze = false
		await t.sec(1.0)
		# Пробоина ниже воды.
		var hit := Vector3.INF
		var more: Array[Vector3] = []  # у большого судна переборки: с одним залитым отсеком оно держится на плаву, поэтому бьём ещё в нос и в корму
		for q in v.parts:
			if q.data.get("form", "") != "skin" or int(q.data.side) != 1 or int(q.data.row) != 2:
				continue
			if float(q.data.at[0]) < 0.0 and float(q.data.at[1]) > -2.0:
				hit = v.global_transform * q.xf.origin
			for z: float in [-0.25, 0.22] if L > 20.0 else []:
				if float(q.data.at[0]) < z * L and float(q.data.at[1]) > z * L:
					more.append(v.global_transform * q.xf.origin)
		var room := v._room
		for q in v.parts.duplicate():
			if q.data.get("form", "") == "skin":
				Yard.breach(q, v, hit, 0.5 if L < 9.0 else 0.8)
				for h in more:
					Yard.breach(q, v, h, 0.8)
		await t.sec(0.6)
		var out := (hit - v.global_position) * Vector3(1, 0, 1)
		await Y._look(t, hit, out.normalized() * 3.2 + Vector3(0, 0.2, 0), "%s_hole" % name)
		P.set_physics_process(false)
		print("   пробоина: объём ", snappedf(room, 0.1), " -> ", snappedf(v._room, 0.1))
		var shots := 0
		for i in 400:
			await t.sec(1.0)
			var k := v.water / maxf(v._room, 0.01)
			if shots == 0 and i > 5 or shots == 1 and k > 0.5 or shots == 2 and (v.sunk or k > 0.98):
				print("   +", i, " с: вода ", snappedf(v.water, 0.1), " (", int(k * 100), "%) y ", snappedf(v.global_position.y, 0.1), " крен ", snappedf(v.global_basis.y.y, 0.01))
				await _decks(t, v, name, "_flood%d" % shots, true)
				await Y._look(t, v.global_position + Vector3(0, L * 0.2, 0), up.basis * Vector3(L * 0.95, L * 0.30, -L * 0.45), "%s_sink%d" % [name, shots])
				P.set_physics_process(false)
				shots += 1
			if v.sunk and shots > 2:
				break
		t.ok(v.sunk, name + " утонул: y %.1f, вода %.1f" % [v.global_position.y, v.water])
		v.lost = true
		v.queue_free()
		await t.sec(0.5)


## Взгляд с каждой палубы вперёд и из трюма.
func _decks(t: Node, v: Vehicle, name: String, tag: String, hold := false) -> void:
	var P := G.player
	var ys: Array = [0.0] if hold else [0.0] + Shipwright.PLANS[name].decks
	var L := float(Shipwright.PLANS[name].l)
	for i in ys.size():
		var y := float(ys[i])
		var at := v.global_transform * Vector3(0.25 if L < 9.0 else 0.95, y + 0.15 + (1.62 if i > 0 or L > 9.0 else 1.0), L * (0.30 if i > 0 else 0.18))
		var to := v.global_transform * Vector3(0, y + (0.9 if i > 0 else 0.4), -L * 0.4)
		P.global_position = at - Vector3(0, P._eye, 0)
		P.reset_physics_interpolation()
		var d := to - at
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = asin(d.normalized().y)
		await t.sec(0.35)
		await t.shot("%s_deck%d%s" % [name, i, tag])


## Судно вылеплено, и дно под ним уже есть: до этого оно скрыто и стоит на месте, а на занятой машине это десятки секунд.
static func ready(t: Node, v: Vehicle) -> void:
	var from := Time.get_ticks_msec()
	while (v._forms.is_empty() or not Shaped._kneading.is_empty() or not G.terrain.loaded(v.global_position)) and Time.get_ticks_msec() - from < 180000:
		await t.get_tree().process_frame
