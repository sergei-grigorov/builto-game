class_name Perch
## Куда поставить игрока, когда он очнулся после смерти или провалился: на твёрдое, в рост и посуху. Земля вокруг ещё может лепиться,
## поэтому сперва место выбирают по ядру мира, а последний шаг делают, когда под ним уже есть на что встать.

const FAR := 160.0  # дальше сухого места не ищут


## Место рядом с p, каким его знает ядро мира: не в толще земли и не в воде. Свой погреб и пещера с постелью остаются.
static func ground(p: Vector3) -> Vector3:
	if p.y < G.world.top(p.x, p.z) - 0.6:
		var f := G.world.surface(p.x, p.z, p.y + 0.5)
		if G.world.density(p + Vector3(0, 0.9, 0)) < 0.0 and G.world.density(p + Vector3(0, 1.5, 0)) < 0.0 and f > p.y - 2.5 and not flooded(Vector3(p.x, f, p.z)):
			return p
		p.y = G.world.top(p.x, p.z) + 0.05
	elif p.y > G.world.top(p.x, p.z) + 2.2 and G.build.structure.near(p - Vector3(0, 0.6, 0), 2.6).is_empty():
		p.y = G.world.top(p.x, p.z) + 0.05  # дома, где он спал, уже нет, или землю под ним срыли
	return _dry(p)


## Стоя здесь, он был бы в воде по пояс: погреб, вырытый ниже воды, затопило.
static func flooded(p: Vector3) -> bool:
	return G.water.level(p) > p.y + 0.8 and G.water.covers(p + Vector3(0, 0.4, 0))


static func _wet(x: float, z: float) -> bool:
	var l := G.world.water_level(x, z)
	return l > -900.0 and G.world.top(x, z) < l - 0.3


## Из воды - на ближний берег, где не слишком круто. На мостках, сваях и плоту воды под ногами не боятся.
static func _dry(p: Vector3) -> Vector3:
	if not _wet(p.x, p.z) or not G.build.structure.near(p - Vector3(0, 0.6, 0), 1.6).is_empty():
		return p
	var r := 2.0
	while r < FAR:
		for i in 16:
			var x := p.x + cos(i * TAU / 16.0) * r
			var z := p.z + sin(i * TAU / 16.0) * r
			if _wet(x, z) or _wet(x + 1.2, z) or _wet(x - 1.2, z) or _wet(x, z + 1.2) or _wet(x, z - 1.2):
				continue
			var y := G.world.top(x, z)
			if absf(G.world.top(x + 1.0, z) - y) + absf(G.world.top(x, z + 1.0) - y) < 1.2:
				return Vector3(x, y + 0.05, z)
		r *= 1.25
	var s: Vector3 = G.game.spawn
	return Vector3(s.x, G.world.top(s.x, s.z) + 0.05, s.z)


## Опора под ногами, когда земля и дома уже встали. INF - её нет.
static func floor_at(p: Vector3) -> Vector3:
	var h := G.ray(p + Vector3(0, 0.9, 0), p - Vector3(0, 2.6, 0), G.SOLID, [G.player.get_rid()] as Array[RID])
	return Vector3.INF if h.is_empty() or (h.normal as Vector3).y < 0.4 else h.position + Vector3(0, 0.03, 0)


## Встать у p: на опору, в рост, не в стене и не в кровати. INF - поблизости негде.
static func stand(p: Vector3) -> Vector3:
	var at := floor_at(p)
	if at != Vector3.INF and _room(at) and not flooded(at):
		return at
	var r := 0.5
	while r < 5.0:
		for i in 12:
			var q := p + Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * r
			var o := floor_at(q)
			if o != Vector3.INF and _room(o) and not flooded(o):
				return o
		r += 0.5
	return Vector3.INF


static func _room(p: Vector3) -> bool:
	return Person.fits(p) and G.world.density(p + Vector3(0, 0.5, 0)) < 0.12 and G.world.density(p + Vector3(0, 1.4, 0)) < 0.12
