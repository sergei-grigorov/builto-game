class_name Rim
extends RefCounted
## Край ближнего круга. Внутри него всё настоящее, дальше - запись по часам: кто, где на пути, что везёт. Отсюда все, кто ведёт
## дальние дела, узнают, далеко ли видно, видит ли игрок место и где по часам тот, кто в пути. Переходят из записи в живое и обратно
## только вне взгляда или на самом краю.

const MAN := 118.0  # дальше человека на земле не разглядеть
const RAFT := 230.0  # плот с шалашом низкий: дальше это точка на воде
const SHIP := 440.0  # а судно видно, пока его не съест даль


## С какого расстояния судна уже не видно: даль его прячет, а в тумане и раньше.
static func sight() -> float:
	return minf(SHIP, lerpf([330.0, 460.0, 620.0][clampi(G.opt.get("quality", 1), 0, 2)] * 0.85, 90.0, clampf(G.sky.fog, 0.0, 1.0)))


static var _at := Vector3.INF
static var _fresh := 0.0  # с: мир только что загружен или игрок очутился в другом месте, и он ещё ничего здесь не видел


## Мир открыли заново: игрок может стоять там же, где был, но здесь он ещё ничего не видел.
static func reset() -> void:
	_at = Vector3.INF
	_fresh = 0.0
	_tries.clear()


## Раз в кадр из Folk: не перенесло ли игрока.
static func tick(dt: float) -> void:
	var p := G.player.global_position
	if _at == Vector3.INF or p.distance_to(_at) > 30.0:
		_fresh = 6.0
	_at = p
	_fresh = maxf(0.0, _fresh - dt)


## Не увидит ли игрок, как здесь что-то появится или пропадёт: за краем, за спиной и не под боком или за холмом.
static func unseen(p: Vector3, far := MAN, high := 1.0) -> bool:
	var cam := G.player.camera.global_transform
	var v := p + Vector3(0, high, 0) - cam.origin
	var d := v.length()
	if d > far or _fresh > 0.0:
		return true
	if d < far * 0.32:
		return false
	return v.normalized().dot(-cam.basis.z) < 0.3 or hill(cam.origin, p + Vector3(0, high, 0))


static var asked := 0  # сколько раз спросили: счёт для проверок


## То же, но прячут и стены: за домом или в закрытой комнате войти в круг можно и рядом. Лучи дороги, поэтому это только для мига
## появления и ухода, не каждый кадр.
static func hidden(p: Vector3, far := MAN) -> bool:
	asked += 1
	if unseen(p, far):
		return true
	var eye := G.player.camera.global_position
	if eye.distance_to(p + Vector3(0, 1, 0)) < 3.2:
		return false
	for h: float in [1.65, 1.0, 0.4]:
		if G.ray(eye, p + Vector3(0, h, 0), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_WARD | G.LAYER_VEHICLE).is_empty():
			return false
	return true


const LEAP := 120.0  # ближе этого человека не переставляют, если только он не за спиной у игрока и притом за преградой


## Можно ли тронуть человека с этого места или поставить на него числами, а не ногами: далеко, либо игрок и не смотрит сюда, и не увидит,
## обернувшись. Одного «за спиной» мало: он обернётся.
static func blind(p: Vector3) -> bool:
	if _fresh > 0.0 or G.player.asleep:
		return true
	var cam := G.player.camera.global_transform
	var v := p + Vector3(0, 1.0, 0) - cam.origin
	if v.length() > LEAP:
		return true
	if v.length() < 3.2 or v.normalized().dot(-cam.basis.z) > 0.3:
		return false
	if hill(cam.origin, p + Vector3(0, 1.65, 0)):
		return true
	for h: float in [1.65, 1.0, 0.4]:
		if G.ray(cam.origin, p + Vector3(0, h, 0), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_WARD | G.LAYER_VEHICLE).is_empty():
			return false
	return true


## Можно ли человеку пропасть здесь: далеко или за преградой. Одного «за спиной» мало: игрок обернётся, а там никого.
static func covered(p: Vector3) -> bool:
	if _fresh > 0.0 or G.player.asleep:
		return true
	var eye := G.player.camera.global_position
	var d := eye.distance_to(p + Vector3(0, 1.0, 0))
	if d > LEAP:
		return true
	if d < 3.2:
		return false
	if hill(eye, p + Vector3(0, 1.65, 0)):
		return true
	for h: float in [1.65, 1.0, 0.4]:
		if G.ray(eye, p + Vector3(0, h, 0), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_WARD | G.LAYER_VEHICLE).is_empty():
			return false
	return true


## Переставить с места на место: не должно быть видно ни того, ни другого.
static func leap(a: Vector3, b: Vector3) -> bool:
	return blind(a) and blind(b)


## Место на суше вокруг игрока, куда человек может прийти неувиденным и дойти оттуда ногами. INF - нет такого.
static func behind(from := 14.0) -> Vector3:
	var c := G.player.global_position
	for r: float in [from, from + 10.0, from + 22.0, from + 38.0]:
		for i in 12:
			var a := i * TAU / 12.0 + r
			var o := c + Vector3(cos(a), 0, sin(a)) * r
			if G.world.water_level(o.x, o.z) > -900.0:
				continue
			o.y = G.world.top(o.x, o.z)
			if blind(o) and Person.fits(o + Vector3(0, 0.05, 0)):
				return o
	return Vector3.INF


## Закрывает ли рельеф одно место от другого. Земля вдали не построена, поэтому лучом не узнать: считаем по высотам.
static func hill(a: Vector3, b: Vector3) -> bool:
	for i in range(1, 16):
		var p := a.lerp(b, i / 16.0)
		if G.world.height(p.x, p.z) > p.y:
			return true
	return false


static var _tries := {}  # место -> когда искали укрытие


## Откуда людям войти в ближний круг: со своего места, если игрок его не видит, а то из-за ближнего холма или из-за спины игрока -
## дальше они дойдут ногами. INF - пока неоткуда.
static func entry(p: Vector3, far := MAN) -> Vector3:
	var d := G.flat(p).distance_to(G.flat(G.player.global_position))
	if d >= far:
		return Vector3.INF
	if d > far - 14.0 or unseen(p, far):
		return p
	var now := Time.get_ticks_msec()
	var key := Vector2i(roundi(p.x / 16.0), roundi(p.z / 16.0))
	if now < int(_tries.get(key, 0)):
		return Vector3.INF
	if _tries.size() > 40:
		_tries.clear()
	_tries[key] = now + 1500
	for r: float in [18.0, 32.0, 48.0, 66.0]:
		for i in 10:
			var o := p + Vector3(cos(i * TAU / 10.0 + r), 0, sin(i * TAU / 10.0 + r)) * r
			if G.world.water_level(o.x, o.z) > -900.0:
				continue
			o.y = G.world.top(o.x, o.z)
			if unseen(o, far) and not Ford.crosses(o, p):
				return o
	return Vector3.INF


## Человека или отряд пора показать. was - уже на виду: прячутся дальше, чем показываются, иначе на границе мелькают.
static func near(p: Vector3, was: bool, far := MAN) -> bool:
	var d := G.flat(p).distance_to(G.flat(G.player.global_position))
	if was:
		return d < far + 14.0 or not unseen(p, far + 14.0)
	return d < far and (d > far - 14.0 or unseen(p, far))


## Пройти по пути len_ метров: точка сейчас, направление, остаток. Пройденные точки из way убираются.
static func walk(p: Vector3, way: Array, len_: float) -> Array:
	var d := Vector3.ZERO
	while not way.is_empty():
		var to := (G.vec(way[0]) - p) * Vector3(1, 0, 1)
		var l := to.length()
		if l > 0.1:
			d = to / l
		if l > len_:
			return [p + d * len_, d, 0.0]
		len_ -= l
		p += to
		way.pop_front()
	return [p, d, len_]
