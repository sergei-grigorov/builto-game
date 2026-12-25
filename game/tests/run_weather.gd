extends RefCounted
## Погода и огонь: дождь короткий и редкий, костёр в дождь горит, в грозу гаснет не сразу, зола ложится на дно очага.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.time = 3.45
	var P := G.player
	_year(t)
	await _fire(t, t.ground(P.global_position.x + 2.0, P.global_position.z) + Vector3(0, 0.02, 0))
	G.sky.set_weather("rain", 0.1)
	G.sky.skip(9.0)
	t.ok(G.sky.weather != "rain" and G.sky.rain < 0.01 and G.sky._dry_till > G.sky.time, "проснулся - дождь уже кончился")
	var d := G.sky.save()
	d.erase("dry")
	d.weather = "rain"
	d.next = d.time + 0.39
	G.sky.restore(d)
	t.ok(G.sky._next_weather < G.sky.time + 0.05, "в прежнем мире затяжной дождь кончается за час")


func _year(t: Node) -> void:
	var keep := G.sky.save()
	var wet := 0.0
	var longest := 0.0
	var gap := 1e9
	var storms := 0
	var rains := 0
	var ended := -1.0
	var began := -1.0
	var from := G.sky.time
	while G.sky.time < from + 84.0:
		var was := G.sky.weather
		var at := G.sky.time
		G.sky.time = G.sky._next_weather + 0.0001
		G.sky._pick_weather()
		if was in ["rain", "storm"]:
			wet += G.sky.time - at
			longest = maxf(longest, G.sky.time - began)
			ended = G.sky.time
		if G.sky.weather in ["rain", "storm"]:
			began = G.sky.time
			rains += 1
			storms += int(G.sky.weather == "storm")
			if ended > 0.0:
				gap = minf(gap, began - ended)
	G.sky.restore(keep)
	print("    за 84 дня дождей %d, из них гроз %d; льёт %.1f%% времени, самый долгий %.1f ч, самый короткий перерыв %.1f ч" % [rains, storms, wet / 84.0 * 100.0, longest * 24.0, gap * 24.0])
	t.ok(longest * 24.0 < 4.3 and gap * 24.0 > 20.0 and rains > 18 and rains < 60 and storms > 1, "дождь не дольше четырёх часов, потом сутки сухо")


func _fire(t: Node, at: Vector3) -> void:
	var f: Fire = G.fires.make(at, "hearth", 0.0)
	f.add_fuel("firewood")
	f.add_fuel("firewood")
	f.add_fuel("firewood")
	f.ignite()
	G.sky.set_weather("rain", 9.0)
	G.sky.rain = 0.6
	await t.sec(100.0)
	t.ok(f.lit and f.temp > 330.0, "под дождём полторы минуты: горит, жар %.0f" % f.temp)
	G.sky.set_weather("storm", 9.0)
	G.sky.rain = 1.0
	await t.sec(40.0)
	var still := f.lit
	var out: bool = await t.till(func() -> bool: return not f.lit, 70.0)
	t.ok(still and out, "гроза гасит, но не сразу")
	f.heat = 0.0
	G.sky.set_weather("rain", 9.0)
	G.sky.rain = 0.6
	f.coals = 0.0
	var n := 0
	while not f.lit and n < 60:
		G.player.energy = 100.0
		G.player.acts._rub(f)
		n += 1
		await t.sec(0.7)
	t.ok(f.lit and n < 36, "под дождём разжёг трением за %d раз" % n)
	f.put_out()
	G.sky.set_weather("clear", 9.0)
	G.sky.rain = 0.0
	f.coals = 2.0
	f.fuel = 200.0
	await t.sec(4.0)
	var lying := G.loose.get_children().filter(func(q: Node) -> bool: return q is LooseItem and (q as LooseItem).st.id == "ash").size()
	t.ok(f.ash == 1 and f._ash.visible and lying == 0, "зола на дне очага, а не поверх дров")
	var g := Fire.new()
	G.fires.add_child(g)
	g.restore(f.save())
	t.ok(g.ash == 1, "зола сохраняется")
	g.queue_free()
	await t.shot("w_ash")
