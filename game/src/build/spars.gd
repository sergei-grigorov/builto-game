class_name Spars
## Рангоут: из чего составлены мачта и бушприт. Мачта в записи - одна деталь, а в data.parts лежит, где кончается нижняя мачта и
## начинаются стеньга и брам-стеньга: [палуба, марс, топ нижней мачты, салинг, топ стеньги], метры от шпора; 0 - такой части нет.
## Отсюда же берут места реи, паруса, ванты, штаги и канаты. Мачта без parts - цельная, как у лодок и в старых записях.

const RIM := 1.0  # на таком расстоянии от мачты стоят юферсы стень-вант: край марса
const RIB := 0.66  # а без марса - концы краспиц
const SNOW := 0.30  # насколько трисель-мачта снау отстоит от грот-мачты
const STEP: Array = [[1.0], [0.47, 0.53], [0.38, 0.38, 0.24], [0.335, 0.335, 0.20, 0.13]]  # доли ярусов снизу вверх


## Сколько ярусов прямых парусов несёт мачта такой высоты над палубой. want - сколько велел чертёж, 0 - по высоте.
static func count(free: float, want := 0) -> int:
	var n := 1 if free < 5.6 else 2 if free < 12.0 else 3 if free < 27.0 else 4
	return mini(want, n) if want > 0 else n


## Ярусы реи: [[высота реи над палубой, высота полотна, доля длины]].
static func rows(free: float, want := 0, kind := "") -> Array:
	var n := count(free, 2 if kind == "topgaff" else want)
	var part: Array = [0.60, 0.40] if n == 2 and (kind == "topgaff" or want == 2) else STEP[n - 1]  # старинный нижний парус больше марселя
	var use := free - 1.35 - (0.45 if n < 3 else 0.9)
	var out := []
	var y := 1.35
	for i in n:
		var h: float = use * float(part[i])
		y += h
		out.append([y, h - (0.12 if i == 0 else 0.20), [1.0, 0.72, 0.47, 0.34][i]])
	return out


## Из чего составить мачту. base - палуба над шпором, free - мачты над палубой. Пусто - цельная.
static func split(kind: String, base: float, free: float, want := 0) -> Array:
	if kind in ["lateen", "lug", "leg", "sprit", "cog"] or free < 7.5:
		return []
	var dub := clampf(free * 0.075, 0.7, 2.4)
	if kind == "gaff":
		return [] if free < 12.0 else _round([base, base + free * 0.76, base + free * 0.76 + dub * 0.7, 0.0, 0.0])
	if kind == "mizzen":
		var r := mizzen(free)
		return _round([base, base + float(r[0]) + 0.25, base + float(r[0]) + 0.25 + dub, 0.0, 0.0])
	var t := rows(free, want, kind)
	if t.size() < 2:
		return []
	var top := base + float(t[0][0]) + 0.26
	if t.size() < 3:
		return _round([base, top, top + dub, 0.0, 0.0])
	var cross := base + float(t[1][0]) + 0.34
	return _round([base, top, top + dub, cross, cross + clampf(dub * 0.55, 0.5, 1.3)])


static func _round(a: Array) -> Array:
	return a.map(func(v: float) -> float: return snappedf(v, 0.01))


## Бизань старого судна: латинский парус, над ним крюйсель. [верх латинского рея у мачты, рея крюйселя, высота его полотна].
static func mizzen(free: float) -> Array:
	var low := free * 0.66
	var y := free - 0.55
	return [low, y, y - low - 0.75]


## Мачта с такими частями несёт реи каких ярусов: [[высота над палубой, полотно, доля]].
static func tiers(mast: Build.Piece, kind: String, free: float) -> Array:
	if kind == "cog":
		return [[free - 1.1, minf(free - 2.9, 14.0), 1.12]]
	if kind == "mizzen":
		var r := mizzen(free)
		return [[r[0], 0.0, 1.0], [r[1], r[2], 0.72]]
	return rows(free, int(mast.data.get("n", 0)), kind)


## Есть ли у мачты марс. На гафельных, латинских и люгерных его не было: только краспицы или вовсе голый топ.
static func nest(p: Build.Piece) -> bool:
	return str(p.data.get("rig", "")) in ["", "cross", "mizzen", "snow", "cog"]


static func rim(p: Build.Piece) -> float:
	return RIM if nest(p) else RIB


static func parts(p: Build.Piece) -> Array:
	return p.data.get("parts", []) if p and p.item == "mast" else []


## Мачта, какой её рисует судно: составная - только нижняя часть, остальное Rig ставит своей сеткой.
static func shown(p: Build.Piece) -> Transform3D:
	var q := parts(p)
	if q.is_empty():
		return Transform3D(p.xf.basis * Basis.from_scale(p.size), p.xf.origin)
	var l: float = p.size.x * float(q[0]) if p.data.get("step", "") == "bow" else float(q[2])
	return Transform3D(p.xf.basis * Basis.from_scale(Vector3(l, p.size.y, p.size.z)), p.xf * Vector3((l - p.size.x) * 0.5, 0, 0))


## Толщина частей и насколько каждая стоит впереди нижней мачты: [стеньга, её вынос, брам-стеньга, вынос].
static func lead(th: float) -> Array:
	var a := maxf(th * 0.64, 0.13)
	var b := maxf(th * 0.40, 0.10)
	var out := th * 0.5 + a * 0.5 + 0.03
	return [a, out, b, out + a * 0.5 + b * 0.5 + 0.02]


## Насколько клотик стоит впереди нижней мачты: туда и вымпел.
static func truck(mast: Build.Piece) -> float:
	var q := parts(mast)
	if q.is_empty():
		return 0.0
	return float(lead(maxf(mast.size.y, mast.size.z))[3 if float(q[3]) > 0.0 else 1])


## На сколько впереди оси мачты висит рея этого яруса.
static func ahead(mast: Build.Piece, tier: int) -> float:
	var th := maxf(mast.size.y, mast.size.z)
	var q := parts(mast)
	if q.is_empty() or tier == 0:
		return th * 0.5 + 0.09
	var l := lead(th)
	return float(l[1]) + float(l[0]) * 0.5 + 0.09 if tier == 1 or float(q[3]) <= 0.0 else float(l[3]) + float(l[2]) * 0.5 + 0.08


## Верх той части мачты, за которую поднимают рею: метры от шпора.
static func head(mast: Build.Piece, tier: int) -> float:
	var q := parts(mast)
	if q.is_empty():
		return mast.size.x - 0.06
	if tier <= 0:
		return float(q[2]) - 0.15
	return float(q[3]) - 0.05 if tier == 1 and float(q[3]) > 0.0 else mast.size.x - 0.25


## Где к мачте идут штаги: метры от шпора, сверху вниз.
static func heads(mast: Build.Piece) -> Array:
	var q := parts(mast)
	if q.is_empty():
		return []
	var out := []
	if float(q[3]) > 0.0:
		out.append(mast.size.x - 0.7)
	out.append(float(q[3]) - 0.25 if float(q[3]) > 0.0 else mast.size.x - 0.5)
	out.append(float(q[1]) - 0.35)
	return out


## Верхние части рангоута одной мачты в осях судна: стеньга, брам-стеньга, эзельгофты, салинг; у бушприта - утлегарь и мартин-гик.
## fwd - нос.
static func carve(s: Shaped.Soup, p: Build.Piece, fwd: Vector3) -> void:
	var q := parts(p)
	if q.is_empty():
		return
	var up := p.xf.basis.x.normalized()
	var foot := p.xf * Vector3(-p.size.x * 0.5, 0, 0)
	var th := maxf(p.size.y, p.size.z)
	var honey := Color(str(p.data.paint)) if p.data.has("paint") else Shaped.HONEY
	var dark := Color("5a4030")
	var pole := func(a: Vector3, b: Vector3, r0: float, r1: float, col: Color) -> void:
		var x := (b - a).normalized()
		var u := x.cross(Vector3.BACK if absf(x.z) < 0.8 else Vector3.RIGHT).normalized()
		var w := x.cross(u)
		var at := PackedVector3Array()
		var one := []
		var two := []
		for k: float in [0.0, 0.03, 0.5, 0.97, 1.0]:
			var r := lerpf(r0, r1, k) * (0.72 if k == 0.0 or k == 1.0 else 1.0)
			at.append(a.lerp(b, k))
			one.append(u * r)
			two.append(w * r)
		Shaped.tube(s, at, one, two, col, 12.0, 8, 0.95, 0.4)
	if p.data.get("step", "") == "bow":
		# Утлегарь лежит на бушприте и уходит вперёд за его нок.
		var l := p.size.x
		var n := p.xf.basis.y.normalized()
		var r := th * 0.30
		var lift := n * (th * 0.5 + r)
		pole.call(foot + up * l * (float(q[0]) - 0.16) + lift, foot + up * l + lift * 0.9, r, r * 0.62, honey)
		var cap := foot + up * l * (float(q[0]) - 0.012)
		Props.bar(s, cap - n * th * 0.55, cap + n * (th * 0.55 + r * 2.2), th * 0.52, 0.055 + th * 0.12, dark, 12.0)
		pole.call(cap, cap - Vector3(0, l * 0.13, 0), 0.055, 0.035, honey)
		return
	var side := fwd.cross(up).normalized()
	var ld := lead(th)
	var cap := func(y: float, a: float, b: float, off: float) -> void:
		# Эзельгофт: колодка на топе нижней части, сквозь неё проходит верхняя.
		var c: Vector3 = foot + up * y + fwd * off * 0.5
		Props.bar(s, c - fwd * (off * 0.5 + a * 0.62), c + fwd * (off * 0.5 + b * 0.75), maxf(a, b) * 0.62, 0.06 + a * 0.12, dark, 12.0)
	var single := float(q[3]) <= 0.0
	var end := p.size.x if single else float(q[4])
	pole.call(foot + up * (float(q[1]) - 0.35) + fwd * float(ld[1]), foot + up * end + fwd * float(ld[1]), float(ld[0]) * 0.5, float(ld[0]) * (0.30 if single else 0.42), honey)
	cap.call(float(q[2]), th, float(ld[0]), float(ld[1]))
	# Лонга- и краспицы под марсом: на них он и лежит.
	for e: float in [-1.0, 1.0]:
		var c := foot + up * (float(q[1]) - 0.16) + side * e * (th * 0.5 + 0.06)
		Props.bar(s, c - fwd * 0.75, c + fwd * 0.85, 0.05, 0.075, dark, 12.0)
	if not nest(p):
		# Без марса верхние ванты разводят краспицы: три поперечные планки.
		for k: float in [-0.45, 0.05, 0.55]:
			var c := foot + up * (float(q[1]) - 0.10) + fwd * k
			Props.bar(s, c - side * (RIB + 0.06), c + side * (RIB + 0.06), 0.042, 0.036, dark, 12.0)
	if str(p.data.get("rig", "")) == "snow":
		# Трисель-мачта снау: тонкая, вплотную за гротом, от палубы до марса.
		pole.call(foot + up * float(q[0]) - fwd * (th * 0.5 + SNOW * 0.5), foot + up * (float(q[1]) - 0.05) - fwd * (th * 0.5 + SNOW * 0.5), 0.085, 0.075, honey)
	if single:
		return
	pole.call(foot + up * (float(q[3]) - 0.2) + fwd * float(ld[3]), foot + up * p.size.x + fwd * float(ld[3]), float(ld[2]) * 0.5, float(ld[2]) * 0.28, honey)
	cap.call(float(q[4]), float(ld[0]), float(ld[2]), float(ld[3]) - float(ld[1]))
	# Салинг: две продольные и три поперечные планки.
	var o := foot + up * float(q[3]) + fwd * float(ld[1])
	for e: float in [-1.0, 1.0]:
		var c := o + side * e * (float(ld[0]) * 0.5 + 0.04)
		Props.bar(s, c - fwd * 0.36, c + fwd * 0.55, 0.030, 0.045, dark, 12.0)
	for k: float in [-0.30, 0.02, 0.50]:
		var c := o + fwd * k + up * 0.06
		Props.bar(s, c - side * 0.62, c + side * 0.62, 0.030, 0.028, dark, 12.0)
	Shaped.ball(s, foot + up * (p.size.x + 0.02) + fwd * float(ld[3]), up * 0.045, fwd * 0.10, side * 0.10, Shaped.GOLD, 16.0, 8)
