extends RefCounted
## Кадр для заставки: деревня на закате. all - посмотреть её с восьми сторон.


var _calm := 0


## Нечего больше собирать двадцать кадров подряд.
func _ripe() -> bool:
	var p := G.player.global_position
	var late := G.build._regions.values().any(func(r: Dictionary) -> bool:
		return not r.ids.is_empty() and G.build._region_dist(r.k) < 80.0 and (r.dirty or not r.live or not r.get("seen", false)))
	_calm = 0 if late or not G.build._swaps.is_empty() or not G.build._held.is_empty() or G.finish_jobs() or G.waits() or not G.flora.settled() or not G.terrain.loaded(p) else _calm + 1
	return _calm > 20


func run(t: Node, seed_v: int) -> void:
	G.opt.quality = 2
	G.opt.grass = 3
	G.opt.scale = 1.0
	await t.begin(seed_v)
	G.hud.pad.visible = false
	var P := G.player
	P.hands.scale = Vector3.ONE * 0.0001
	var v := {}
	for q in G.folk.around(P.global_position, 14):
		if G.folk._shore(q) and q.style == "wood":
			v = q
			break
	print(v.name, " ", v.p, " ", v.shore)
	G.sky.weather = "clear"
	G.sky._next_weather = 99.0
	await t.put(t.ground(v.p.x - 90, v.p.z) + Vector3(0, 1, 0))
	await t.sec(8.0)
	for i in 6:
		G.folk._start_next(v)
		G.folk._finish(v)
	G.sky.time = 10.0 + 18.7 / 24.0
	for i: int in ([6] if not OS.get_cmdline_user_args().has("all") else range(8)):
		var a := i * TAU / 8.0
		var p := t.ground(v.p.x + cos(a) * 34.0, v.p.z + sin(a) * 34.0) as Vector3
		await t.put(p + Vector3(0, 0.5, 0))
		await t.sec(4.0)
		P.active = false
		P.global_position = p + Vector3(0, 2.6, 0)
		P.reset_physics_interpolation()
		await t.aim(v.fire + Vector3(0, 3.0, 0))
		# Дома, лес и тропы собирают рабочие потоки, а на машине без видеочипа кадр идёт полсекунды: по часам дом выходил на заставку
		# недостроенным - одна стена и полкрыши.
		_calm = 0
		t.ok(await t.till(_ripe, 420.0), "всё вокруг собрано")
		await t.shot("k_%d" % i)
		if i == 6:
			await RenderingServer.frame_post_draw
			t.get_viewport().get_texture().get_image().save_jpg("res://assets/title.jpg", 0.9)
		P.active = true
