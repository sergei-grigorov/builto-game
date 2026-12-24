extends RefCounted
## Своё тело: стоя, на ходу, сидя, лёжа, в гамаке; глаза сидящего вровень с жителями. Заодно кнопки и табличка деревни.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var P := G.player
	var v: Dictionary = G.folk.around(P.global_position, 1)[0]
	var o: Vector3 = v.fire + Vector3(1.6, 0, 2.6)
	await t.put(t.ground(o.x, o.z) + Vector3(0, 0.3, 0))
	await t.sec(6.0)
	P.yaw = 0.4
	P.pitch = -1.35
	await t.sec(0.4)
	t.ok(P.body.visible, "смотришь вниз - видно себя")
	await t.shot("b_down")
	P.stick = Vector2(0, -1)
	P.pitch = -1.15
	await t.sec(0.7)
	await t.shot("b_walk")
	P.stick = Vector2.ZERO
	P.settle("sit", t.ground(P.global_position.x, P.global_position.z))
	P.pitch = -0.45
	await t.sec(0.8)
	await t.shot("b_sit")
	t.ok(absf(P._eye - 1.10) < 0.03, "глаза сидящего на %.2f м" % P._eye)
	P.settle("lie", P.global_position)
	P.pitch = -0.1
	await t.sec(1.0)
	await t.shot("b_lie")
	P.stand_up()
	await t.sec(0.5)
	P.pitch = 0.0
	await t.shot("b_hud")
	t.ok(P.body.visible == false or P.pitch < -0.4, "смотришь прямо - тело не мешает")
	print("    ", G.hud.pad._village())
