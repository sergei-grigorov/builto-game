extends RefCounted
## Топор и бревно на земле: зарубка глубже с каждым ударом, вторая рядом её не сбрасывает, половины острые, торец подтёсывается.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var c: Vector3 = t.ground(G.player.global_position.x + 4.0, G.player.global_position.z)
	var lg: LooseItem = G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis.IDENTITY, c + Vector3(0, 0.3, 0)), Vector3.ZERO)
	lg.freeze = true
	await t.sec(0.3)
	t.hold("axe_iron")
	var at := lg.global_transform * Vector3(0.5, 0.1, 0)
	lg.hew(at, false, 0.3)
	var one := lg.hacked(at)
	lg.hew(at, false, 0.3)
	t.ok(one > 0.25 and lg.hacked(at) > one + 0.25, "зарубка глубже: %.2f -> %.2f" % [one, lg.hacked(at)])
	# Зарубку режет рабочий поток: сетка приходит через несколько кадров.
	var thin := _waist(lg, 0.5)
	var waited := 0
	while thin >= lg.size().y * 0.40 and waited < 30:
		await t.sec(0.1)
		waited += 1
		thin = _waist(lg, 0.5)
	print("    сетка с зарубкой через %.1f с" % (waited * 0.1))
	t.ok(waited < 10, "зарубка видна сразу после удара")
	t.ok(thin < lg.size().y * 0.40, "бревно в этом месте тоньше: полутолщина %.3f из %.3f" % [thin, lg.size().y * 0.5])
	var other := lg.global_transform * Vector3(-0.9, 0.1, 0)
	lg.hew(other, false, 0.2)
	t.ok(lg.hacked(at) > 0.55 and lg.hacked(other) > 0.15, "вторая зарубка первую не сбросила")
	lg.split(at)
	await t.sec(0.4)
	var half: LooseItem = null
	var n := 0
	for q: Node in G.loose.get_children():
		if q is LooseItem and not q.is_queued_for_deletion() and (q as LooseItem).st.has("tips"):
			half = q
			n += 1
	t.ok(n == 2, "две половины с острыми концами: %d" % n)
	if half == null:
		return
	half.freeze = true
	var end := 1 if float(half.st.tips[1]) > 0.0 else 0
	var tip := half.global_transform * Vector3(half.size().x * (0.45 if end == 1 else -0.45), 0, 0)
	t.ok(half.tip_at(tip) == end, "остриё под рукой")
	var was := half.size().x
	for i in 6:
		if half.dress(end, 0.34):
			break
	t.ok(not half.st.has("tips") and half.size().x < was and half.size().x > was - 0.5, "торец ровный: длина %.2f -> %.2f" % [was, half.size().x])
	t.ok(absf(float(half.st.l) - half.size().x) < 0.01 and Items.weight(half.st) < Items.weight({"id": "log", "n": 1}), "вес по новой длине")


## Средняя полутолщина бревна в месте x по его сетке: рубят с одной стороны, поэтому обратная почти цела.
func _waist(b: LooseItem, x: float) -> float:
	# Сетка в долях размера, узел растянут на size: см. Notch.dress. Меряем в метрах.
	var k := b._mi.scale
	var r := 0.0
	var n := 0
	var v: PackedVector3Array = b._mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in v:
		if absf(p.x * k.x - x) < 0.06:
			r += Vector2(p.y * k.y, p.z * k.z).length()
			n += 1
	return r / n if n > 0 else 1e9
