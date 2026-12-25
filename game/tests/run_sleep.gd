extends RefCounted
## Бодрость: тает за день, режет потолок сил, возвращается сном.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	var P := G.player
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()
	t.hold("")
	t.ok(P.fresh > 99.0 and P.top_energy() == 100.0, "новый день начат бодрым")
	# Сколько часов можно не спать.
	var h := 0.0
	while P.fresh > 0.0 and h < 40.0:
		P._tire_out(0.5)
		h += 0.5 / Sky3D.DAY * 24.0
	t.ok(h > 19.0 and h < 21.0, "спокойно ходишь до изнеможения %.1f ч" % h)
	P.fresh = 100.0
	h = 0.0
	P.hands.swing("chop", 1e6, Callable())
	while P.fresh > 0.0 and h < 40.0:
		P._tire_out(0.5)
		h += 0.5 / Sky3D.DAY * 24.0
	P.hands.cancel()
	t.ok(h > 13.0 and h < 17.0, "работая без передышки - %.1f ч" % h)
	P.fresh = 100.0
	P.health = 100.0
	P.hurt(20.0, "проверка")
	t.ok(P.fresh < 98.0, "рана выматывает: %.1f" % P.fresh)
	# Потолок сил.
	P.fresh = 80.0
	t.ok(P.top_energy() == 100.0, "днём усталости не видно")
	P.fresh = 20.0
	P.energy = 100.0
	await t.sec(1.2)
	var top := P.top_energy()
	t.ok(top < 60.0 and P.energy <= top + 0.01, "усталому сил не больше %.0f: %.0f" % [top, P.energy])
	P.energy = 10.0
	await t.sec(3.0)
	var slow := P.energy - 10.0
	P.fresh = 100.0
	P.energy = 10.0
	await t.sec(3.0)
	var fast := P.energy - 10.0
	t.ok(slow > 1.0 and slow < fast * 0.6, "силы прибывают медленнее: %.0f против %.0f" % [slow, fast])
	P.rested = 100.0
	P.energy = 10.0
	await t.sec(3.0)
	t.ok(P.energy - 10.0 > fast * 1.2, "а выспавшемуся быстрее: %.0f" % (P.energy - 10.0))
	P.rested = 0.0
	P.food = 90.0
	P.thirst = 90.0
	P.warmth = 100.0
	P.fresh = 20.0
	P.health = 50.0
	await t.sec(3.0)
	var heal := P.health - 50.0
	P.fresh = 90.0
	await t.sec(3.0)
	t.ok(heal < 0.01 and P.health > 50.5, "сонному раны не заживают: %.2f, бодрому заживают: %.2f" % [heal, P.health - 50.0])
	P.fresh = 20.0
	t.ok(P.slack() > 1.3, "и взмах дольше")
	P.fresh = 0.0
	var shut: bool = await t.till(func() -> bool: return P.doze > 0.8, 26.0)
	var open: bool = await t.till(func() -> bool: return P.doze < 0.05, 6.0)
	t.ok(shut and open and not P.asleep and P.health > 0.0, "на нуле глаза слипаются на миг, но сам не засыпает")
	# Бодрым днём сон не идёт.
	P.fresh = 100.0
	G.sky.time = floorf(G.sky.time) + 0.45
	var at := G.sky.time
	G.game.sleep(null)
	await t.sec(1.5)
	t.ok(not P.asleep and G.sky.time - at < 0.02, "бодрым днём спать не ложится")
	# Ночь в кровати.
	var o := P.global_position
	var g: Vector3 = t.ground(o.x + 2.0, o.z)
	var b: int = G.build.add("bed", Transform3D(Basis.IDENTITY, g + Vector3(0, 0.3, 0)), Vector3(1.0, 0.6, 2.0), {}, true)
	var bed: Build.Piece = G.build.parts[b]
	await t.put(o + Vector3(0, 0.1, 0))
	G.sky.time = floorf(G.sky.time) + 21.0 / 24.0
	var hot := P.bag.warm().x + G.sky.temperature(P.global_position) + G.fires.warmth(P.global_position)
	if hot <= 6.0:
		G.sky.time += 28.0  # холодная ночь спутала бы проверку: берём лето
		G.sky.time = floorf(G.sky.time) - 21.0 + 21.0 / 24.0
	P.fresh = 12.0
	P.food = 80.0
	P.thirst = 80.0
	P.health = 60.0
	G.game.sleep(bed)
	await t.sec(3.5)
	print("    тепло ", hot, " часы ", G.sky.clock_text(), " бодрость ", P.fresh, " выспался ", P.rested)
	t.ok(P.fresh > 99.0 and P.rested > 200.0 and P.energy > 99.0, "ночь в кровати: бодрость %.0f, выспался" % P.fresh)
	t.ok(P.food < 70.0 and P.food > 50.0 and P.thirst < 65.0 and P.health > 90.0, "еда %.0f, вода %.0f, здоровье %.0f" % [P.food, P.thirst, P.health])
	# Дневной сон усталого и сон на земле.
	G.sky.time = floorf(G.sky.time) + 0.55
	P.fresh = 10.0
	P.food = 80.0
	P.thirst = 80.0
	at = G.sky.time
	G.game.sleep(null)
	await t.sec(3.5)
	t.ok(P.fresh > 40.0 and P.fresh < 82.0 and P.rested == 0.0, "на земле днём: проспал %.1f ч, бодрость %.0f" % [(G.sky.time - at) * 24.0, P.fresh])
	var s := func(soft: bool, warm: bool, hungry: bool, wet: bool) -> float: return Game.slumber(10.0, 22.0, soft, warm, hungry, wet).fresh
	print("    ночь с 22 до 7 с бодрости 10: кровать %.0f, голодным %.0f, в холоде %.0f, земля %.0f, земля и холод %.0f, земля под дождём %.0f" % [s.call(true, true, false, false), s.call(true, true, true, false), s.call(true, false, false, false), s.call(false, true, false, false), s.call(false, false, false, false), s.call(false, true, false, true)])
	t.ok(s.call(true, true, false, false) == 100.0 and s.call(false, true, false, false) < 82.0 and s.call(false, false, false, false) < s.call(false, true, false, true), "холод, голод и дождь мешают")
	# Среди ночи после вечернего сна не вскакивают.
	var ends := PackedStringArray()
	var odd := 0
	for hh: float in [6.0, 9.0, 12.0, 14.0, 15.0, 17.6, 18.4, 19.0, 23.0, 3.0]:
		for f: float in [5.0, 40.0, 65.0]:
			var up := fposmod(hh + float(Game.slumber(f, hh, false, true, false, false).hours), 24.0)
			ends.append("%.0f->%.1f" % [hh, up])
			odd += int(up > 19.6 or up < 5.4)
	t.ok(odd == 0, "просыпается утром или днём: %s" % ", ".join(ends))
	# Гамак.
	G.sky.time = floorf(G.sky.time) + 22.0 / 24.0
	P.fresh = 30.0
	P.food = 80.0
	P.thirst = 80.0
	var hm: int = G.build.add("hammock", Transform3D(Basis.IDENTITY, g + Vector3(4.0, 0.9, 0)), Vector3(0.62, 0.34, 2.0), {}, true)
	var net: Build.Piece = G.build.parts[hm]
	G.game.sleep(net)
	await t.sec(3.5)
	t.ok(net.fix == "sling" and P.fresh > 99.0, "в гамаке высыпаешься: %.0f" % P.fresh)
	# Сохранение.
	P.fresh = 37.0
	P.rested = 44.0
	var d := P.save()
	P.fresh = 1.0
	P.restore(d)
	t.ok(absf(P.fresh - 37.0) < 0.1 and absf(P.rested - 44.0) < 0.1, "бодрость сохраняется")
	d.erase("fresh")
	d.erase("rested")
	P.restore(d)
	t.ok(P.fresh == 100.0, "старый мир открывается бодрым")
