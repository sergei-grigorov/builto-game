extends RefCounted
## Время без игрока: молва по расстоянию, рост деревень к возвращению, новые деревни сразу взрослые, вражда и набег при встрече.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	var P := G.player
	var F := G.folk
	var all := F.around(P.global_position, 4)
	var home: Dictionary = all[0]
	await t.sec(1.5)
	home.rank = 3
	for v in all:
		v.doom = 1e9  # здесь проверяем рост: пустеть никому не надо, см. run_fate
	Ages.hurry(home)
	print("    дома день %.1f построек %d жителей %d" % [G.sky.time, home.done.size(), int(home.pop)])
	# Молва.
	F.era = {"metal0": true}
	Ages.learn("brick", home.p)
	Ages.learn("tiles", home.p)
	Ages.learn("lamp", home.p)
	var far: Dictionary = all[-1]
	far.wild = false
	var d := G.flat(far.p).distance_to(G.flat(home.p))
	t.ok(Ages.heard(home, "brick") and not Ages.heard(far, "brick"), "рядом знают сразу, за %d м - ещё нет" % int(d))
	var days := (d - Ages.NEAR) / Ages.NEWS
	G.sky.time += days * 0.85
	t.ok(not Ages.heard(far, "brick"), "через %.1f дня туда ещё не дошло" % (days * 0.85))
	far.seen = true
	t.ok(Ages.heard(far, "brick"), "а там, где игрока знают, уже слышали")
	far.seen = false
	far.rep = -20
	G.sky.time += days * 0.2
	t.ok(not Ages.heard(far, "brick"), "где с ним в ссоре - узнают позже")
	far.rep = 0
	t.ok(Ages.heard(far, "brick"), "остальные узнали через %.1f дня" % (days * 1.05))
	# Возвращение через месяц.
	home.last = G.sky.time
	home.seen = true
	var was: int = home.done.size()
	var pop: int = home.pop
	G.sky.time += 30.0
	var t0 := Time.get_ticks_msec()
	Ages.owe(home)
	print("    задолжали ", home.get("owed", {}), " предел ", Ages.limit(home), " темп %.2f" % Ages.pace(home))
	var worst := 0
	var steps := 0
	# Чертёж дома и место под него готовит рабочий поток, а ответ сдаёт между кадрами. Кадры идут, как в игре: без них ждали бы вечно.
	while Ages.pending(home) and Time.get_ticks_msec() - t0 < 240000:
		var t1 := Time.get_ticks_msec()
		Ages.work(home, 10)
		worst = maxi(worst, Time.get_ticks_msec() - t1)
		steps += 1
		await t.get_tree().process_frame
	print("    достройка %d мс, шагов %d, самый долгий %d мс" % [Time.get_ticks_msec() - t0, steps, worst])
	t.ok(not Ages.pending(home), "достроили всё, что задолжали: осталось %s, кладут %s" % [home.get("owed", {}), home.get("laying", "")])
	# Дома, которым не нашлось места, в счёт больше не идут: растут настолько, насколько есть куда.
	t.ok(home.done.size() > was + 4 and int(home.pop) > pop, "за 30 дней: построек %d -> %d, жителей %d -> %d" % [was, home.done.size(), pop, int(home.pop)])
	t.ok(home.knows.has("brick") and home.knows.has("tiles"), "кирпич и черепица в ходу")
	# Новые деревни - разные и взрослые.
	var sizes := []
	var towns := 0
	for v in all.slice(1, 9):
		Ages.hurry(v)
		sizes.append("%s %d/%d%s" % [v.name, v.done.size(), int(v.pop), " город" if v.get("town", false) else ""])
		towns += int(v.get("town", false))
	print("    ", sizes)
	var n := all.slice(1, 9).map(func(v: Dictionary) -> int: return v.done.size())
	t.ok(n.max() > 20 and n.min() < n.max() - 6, "деревни разного размера: от %d до %d, городов %d" % [n.min(), n.max(), towns])
	print("    деталей в мире ", G.build.parts.size())
	# Вражда за это время.
	print("    войн ", F.war.wars.size(), " из пар ", F.war.when.size(), ", под чужой рукой ", all.filter(func(v: Dictionary) -> bool: return v.get("lord", "") != "").size(), ", со следами набега ", all.filter(func(v: Dictionary) -> bool: return v.has("scar")).size())
	t.ok(F.war.when.size() > 4, "отношения соседей прожиты: пар %d" % F.war.when.size())
	# Застать набег и пожарище.
	var a: Dictionary = all[1]
	var b: Dictionary = all[2]
	G.sky.time = floorf(G.sky.time) + 0.45  # сперва полдень, потом война: иначе срок набега проскочит, пока деревни ещё не видно, и всё решат числа
	F.war.raid = {}
	F.war.peace(a, b)
	a.erase("lord")
	b.erase("lord")
	b.pop = maxi(8, int(b.pop))
	F.war.declare(a, b, "проверка")
	b.scar = G.sky.time - 0.4
	b.last = G.sky.time - 1.0
	P.set_physics_process(false)
	P.global_position = b.p + Vector3(20, 12, 20)
	for i in 8:
		await t.sec(1.0)
		if F._live.has(b.id):
			break
	t.ok(F._live.has(b.id), "вошли в деревню")
	print("    набег ", {"идёт": not F.war.raid.is_empty(), "людей": F.war.raid.get("n", 0), "против": F.war.raid.get("m", 0)}, ", войны ", F.war.wars, ", сейчас %.2f, %s %s %d чел., %s %s %d чел., под рукой «%s», отбились %s, до проверки %.1f, отношения %d" % [G.sky.time, a.name, a.id, int(a.pop), b.name, b.id, int(b.pop), b.get("lord", ""), b.get("tired", 0), F.war._tick, F.war.value(a, b)])
	var burnt := 0
	for id: int in G.build.parts:
		burnt += 1 if G.build.parts[id].data.get("char", 0.0) > 0.8 else 0
	t.ok(burnt > 3, "обгорелый остов дома: брёвен %d" % burnt)
	await t.aim(b.p + Vector3(0, 1, 0))
	await t.shot("g_scar")
	var w: Array = F.war.wars.filter(func(q: Dictionary) -> bool: return q.a == b.id or q.b == b.id)
	t.ok(not F.war.raid.is_empty() or not w.is_empty() and float(w[0].next) - G.sky.time < 0.1, "набег в разгаре или вот-вот: %s" % ("идёт" if not F.war.raid.is_empty() else "через %.2f дня" % (float(w[0].next) - G.sky.time) if not w.is_empty() else "нет"))
	if F.war.raid.is_empty():
		F.war.strike(a, b)
	await t.sec(9.0)
	await t.aim(b.p + Vector3(0, 1, 0))
	await t.shot("g_raid")
	# Сохранение.
	var sv: Dictionary = JSON.parse_string(JSON.stringify(F.save()))
	t.ok(sv._war.has("when") and sv._era.brick is Array, "молва и отношения сохраняются")
