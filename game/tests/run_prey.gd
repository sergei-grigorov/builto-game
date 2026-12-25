extends RefCounted
## Охота врукопашную: сколько ударов нужно на зверя, попадания по морде и крупу, раны, след, бегство.

const AXE: Dictionary = {"rabbit": 1, "chicken": 1, "sheep": 2, "goat": 2, "deer": 2, "boar": 3, "cow": 3, "wolf": 3, "croc": 5, "tiger": 5, "bear": 7}
var T: Node
var _o: Vector3


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.42
	_o = G.player.global_position
	for r in range(40, 400, 20):
		var a := r * 0.7
		var p := _o + Vector3(cos(a) * r, 0, sin(a) * r)
		var flat := true
		for i in 8:
			var q := p + Vector3(cos(i * PI / 4), 0, sin(i * PI / 4)) * 9.0
			flat = flat and absf(G.world.top(q.x, q.z) - G.world.top(p.x, p.z)) < 0.7 and G.world.water_level(q.x, q.z) < -900.0
		if flat and not G.folk.inside(p, 30.0):
			_o = p
			break
	_o.y = G.world.top(_o.x, _o.z)
	await t.stand(_o + Vector3(0, 0.3, 0))
	_clear()
	print("  удары в корпус (здоровье / урон), стоящий зверь:")
	for k: String in AXE:
		var n := await _count(k, "axe_iron")
		t.ok(n == AXE[k], "железный топор, %s: %d" % [Species.ALL[k].n, n])
	for q: Array in [["boar", "axe_stone", 4], ["deer", "axe_stone", 3], ["boar", "knife_iron", 5], ["deer", "spear_iron", 2], ["boar", "spear_iron", 2]]:
		var n := await _count(q[0], q[1])
		t.ok(n == q[2], "%s, %s: %d" % [Items.title(q[1]), Species.ALL[q[0]].n, n])
	await _ends()
	await _moving()
	await _wounded()
	await _fight()
	await _bow()


func _clear() -> void:
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()


## Поставить зверя боком в двух метрах перед игроком.
func _place(k: String, still := true, far := 2.0) -> Creature:
	_clear()
	G.player.health = 100.0
	await T.put(_o + Vector3(0, 0.05, 0))
	var g: Vector3 = T.ground(_o.x, _o.z - far)
	var c := G.fauna.add(k, g + Vector3(0, 0.05, 0))
	c._yaw = PI * 0.5
	c.rotation.y = c._yaw
	if still:
		c.set_physics_process(false)
	await T.sec(0.12)
	return c


func _belly(c: Creature) -> Vector3:
	return c.global_position + Vector3(0, c.height() * 1.05, 0)


func _count(k: String, tool: String) -> int:
	var c := await _place(k)
	T.hold(tool)
	await T.aim(_belly(c))
	var n := 0
	while not c.dead and n < 15:
		if not await T.do("Ударить"):
			return -1
		n += 1
	return n


## Морда и круп: раньше взгляд проходил насквозь, теперь и там есть «Ударить».
func _ends() -> void:
	T.hold("axe_iron")
	for k: String in ["boar", "deer", "croc"]:
		var c := await _place(k)
		await T.aim(c.head())
		var a: int = T.has_act("Ударить")
		var hp := c.hp
		await T.do("Ударить")
		var got := hp - c.hp
		T.ok(a >= 0 and got > 40.0, "%s, в голову: %.0f против 29 в корпус" % [c.d.n, got])
		var c2 := await _place(k)
		await T.aim(_belly(c2) - Vector3(-sin(c2._yaw), 0, -cos(c2._yaw)) * c2.length() * 0.62)
		T.ok(T.has_act("Ударить") >= 0, "%s, круп под прицелом" % c2.d.n)


## Бегущий мимо зверь: удар засчитан, хотя за время взмаха он сдвинулся.
func _moving() -> void:
	T.hold("axe_iron")
	var hits := 0
	for i in 5:
		var c := await _place("sheep", false, 2.2)
		c.state = "flee"
		c._t = 9.0
		c._fear = Vector3(-1 if i % 2 == 0 else 1, 0, 0)
		await T.aim(_belly(c))
		c.global_position = T.ground(_o.x - c._fear.x * 1.2, _o.z - 2.2) + Vector3(0, 0.05, 0)
		await T.get_tree().physics_frame
		G.player.acts.strike(c)
		hits += int(c.hp < float(c.d.hp))
	T.ok(hits == 5, "бегущей мимо овце достаётся: %d из 5" % hits)


func _wounded() -> void:
	T.hold("axe_iron")
	var c := await _place("boar", false)
	var was := c.limp()
	c.hurt(28.8, G.player.global_position, null)
	c.hurt(28.8, G.player.global_position, null)
	T.ok(c._marks.size() == 2 and c._flinch > 0.0, "вздрогнул, на боку две отметины")
	T.ok(c.limp() < was * 0.75, "раненый хромает: скорость %.0f%% от прежней" % (c.limp() * 100.0))
	G.fauna._stain_t.fill(0.0)
	c.scare(G.player.global_position)
	c._t = 60.0
	var from := c.global_position
	var hp := c.hp
	await T.sec(3.0)
	var low := c.hp
	var sp := c.global_position.distance_to(from) / 3.0
	T.ok(low < hp and not c.dead, "за три секунды не зажило, а убыло: %.1f -> %.1f" % [hp, low])
	T.ok(sp < Player.RUN, "догнать можно: бежит %.1f м/с, а здоровый %.1f" % [sp, float(c.d.r)])
	await T.till(func() -> bool: return c.dead, 60.0)
	var trail := 0
	for i in G.fauna._stain_t.size():
		trail += int(G.fauna._stain_t[i] > 0.0)
	T.ok(c.dead and trail >= 5, "истёк кровью в %.0f м, капель на земле %d, здоровья %.1f, рана %.1f, земля %s, %s" % [c.global_position.distance_to(from), trail, c.hp, c._bleed, G.terrain.loaded(c.global_position), c.state])
	var hare := await _place("cow", false)
	hare.hurt(10.0, G.player.global_position, null)
	await T.sec(1.0)
	T.ok(not hare.dead and hare.hp < float(hare.d.hp), "царапина корову не губит: %.0f" % hare.hp)


## Настоящая драка: кабан нападает, игрок держит кнопку.
func _fight() -> void:
	var c := await _place("boar", false, 2.6)
	T.hold("axe_iron")
	c.state = "hunt"
	c._foe = G.player
	var n := 0
	var t0 := Time.get_ticks_msec()
	while not c.dead and Time.get_ticks_msec() - t0 < 40000:
		var d := _belly(c) - G.player.eye()
		G.player.yaw = atan2(-d.x, -d.z)
		G.player.pitch = asin(clampf(d.normalized().y, -1, 1))
		G.player.stick = Vector2(0, -1) if d.length() > 2.4 else Vector2.ZERO
		G.player.want_run = true
		G.player.energy = 100.0
		if T.has_act("Ударить") >= 0 and not G.player.hands.busy and d.length() < 3.4:
			G.player.acts.press(T.has_act("Ударить"))
			G.player.acts.release()
			n += 1
		await T.get_tree().physics_frame
	G.player.stick = Vector2.ZERO
	G.player.want_run = false
	T.ok(c.dead and n <= 6, "кабан в драке: взмахов %d, %.0f с, здоровья осталось %.0f" % [n, (Time.get_ticks_msec() - t0) / 1000.0, G.player.health])


func _bow() -> void:
	var c := await _place("deer", true, 9.0)
	Shot.fire(G.player.eye(), (_belly(c) - G.player.eye()).normalized() * 46.0 + Vector3(0, 0.6, 0), "arrow", 34.0, G.player)
	await T.sec(0.8)
	T.ok(absf(float(c.d.hp) - c.hp - 34.0) < 1.0, "стрела в бок: %.0f" % (float(c.d.hp) - c.hp))
	c = await _place("deer", true, 9.0)
	Shot.fire(G.player.eye(), (c.head() - G.player.eye()).normalized() * 46.0 + Vector3(0, 0.6, 0), "arrow", 34.0, G.player)
	await T.sec(0.8)
	T.ok(c.dead, "полный лук в голову оленю - наповал: %.0f" % c.hp)
	_clear()
