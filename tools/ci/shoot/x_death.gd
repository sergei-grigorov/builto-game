extends RefCounted
## Гибель далеко от дома: табличка, кнопка «Очнуться», дощечка, пока вокруг не поднимется мир, и первый взгляд у дома.
func button(n: Node) -> Button:
	if n is Button and (n as Button).visible:
		return n
	for c in n.get_children():
		var b := button(c)
		if b:
			return b
	return null

func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var P := G.player
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 1.42
	var v: Dictionary = G.folk.around(P.global_position, 3)[0]
	var c: Vector3 = v.fire
	P.home = t.ground(c.x + 9.0, c.z + 9.0) + Vector3(0, 0.6, 0)
	await t.stand(t.ground(c.x + 900.0, c.z + 200.0) + Vector3(0, 0.6, 0))
	await t.sec(8.0)
	await t.shot("x_death_0")
	G.hud.death("проверка")
	P.dead = true
	await t.sec(0.6)
	await t.shot("x_death_1")
	var b := button(G.hud.screen)
	print("КНОПКА ", b)
	G.game.auto = false  # в прогонах дощечку не кладут
	var ms := Time.get_ticks_msec()
	b.pressed.emit()
	G.game.auto = true
	print("ДОЩЕЧКА легла: ", G.game._load != null, ", игрок ждёт: ", not P.active)
	var i := 2
	while G.game._load != null and Time.get_ticks_msec() - ms < 120000:
		if i < 6:
			await t.shot("x_death_%d" % i)
			i += 1
		await t.sec(1.0)
	print("ДОЩЕЧКА ушла через ", Time.get_ticks_msec() - ms, " мс, играет: ", P.active, ", до дома ", G.flat(P.global_position).distance_to(G.flat(P.home)), ", маска глаз ", P.camera.cull_mask)
	for k in 6:
		await t.shot("x_death_after%d" % k)
		await t.sec(0.3 if k < 4 else 3.0)
	print("ГОТОВО x_death")
