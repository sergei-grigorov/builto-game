class_name Arch
## Части исторических домов из тех же деталей, что и у игрока: стены разной кладки с проёмами, фахверк, крыши (двускатная, мансардная,
## со ступенчатым щипцом), слуховые окна, трубы, крыльца, веранды, галереи, балконы, лестницы. Дома складывают из них Houses и Publics.
## Оси дома: начало - середина пола, фасад смотрит в -z. Деталь: [предмет, место, размер, данные]; Pack помнит ещё этап стройки и этаж.

const T := 0.32  # толщина стен
const DARK := "6e4a30"  # морёный дуб
const BRICKS: Array[String] = ["red", "brown", "yellow"]


## Куда складывают детали дома: для отряда важен порядок, см. CabinPlan._put.
class Pack:
	var out: Array = []  # [предмет, место, размер, данные, этап, этаж, высота]
	var stage := "wall"
	var storey := 0

	func put(q: Array, y := INF) -> void:
		out.append([q[0], q[1], q[2], q[3], stage, storey, (q[1] as Transform3D).origin.y if y == INF else y])

	func all(list: Array, t := Transform3D.IDENTITY, more := 0.0) -> void:
		for q: Array in list:
			q[1] = t * (q[1] as Transform3D)
			put(q, (q[1] as Transform3D).origin.y + more)

	func on(st: String, f := -1) -> Pack:
		stage = st
		if f >= 0:
			storey = f
		return self


static func p(item: String, pos: Vector3, size: Vector3, yaw := 0.0, data: Dictionary = {}) -> Array:
	return [item, Transform3D(Basis(Vector3.UP, yaw), pos), size, data]


static func bar(a: Vector3, b: Vector3, th: Vector2, data: Dictionary = {}) -> Array:
	var x := (b - a).normalized()
	var z := x.cross(Vector3.UP if absf(x.y) < 0.95 else Vector3.BACK).normalized()
	return ["beam", Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5), Vector3(a.distance_to(b), th.x, th.y), data]


static func up(x: float, y0: float, y1: float, z: float, th := 0.16, data: Dictionary = {}) -> Array:
	return ["beam", Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, (y0 + y1) * 0.5, z)), Vector3(y1 - y0, th, th), data]


static func tint(d: Dictionary, c: String) -> Dictionary:
	if c != "":
		d.paint = c
	return d


# --- стены


## Кусок стены этой кладки. out - с какой стороны (по местной z) улица.
static func panel(skin: String, at: Vector3, size: Vector3, paint: String, out: int) -> Array:
	match skin:
		"ashlar":
			return p("ashlar", at, size, 0.0, tint({"out": out}, paint))
		"brick", "brick_red", "brick_brown", "brick_yellow":
			return p("plaster", at, size, 0.0, {"skin": skin.get_slice("_", 1) if skin.contains("_") else "red", "out": out})
		"board":
			# Рубленый короб, обшитый тёсом внахлёст.
			return p("plank", at, size, 0.0, {"skin": "board", "out": out, "nail": true, "face": out, "back": "a06c40", "paint": paint if paint != "" else "c9a27a"})
	return p("plaster", at, size, 0.0, tint({} if skin == "mud" else {"face": out, "back": "efe6d6"}, paint if paint != "" else "d6ab74" if skin == "mud" else "efe2c8"))


## Стена вдоль x с проёмами [x0, x1, y0, y1]. Простенки цельные; у сруба - венцы.
static func wall(skin: String, w: float, h: float, holes: Array, paint := "", out := -1, y0 := 0.0) -> Array:
	if skin == "log":
		return Blueprint._wall("log", w, h, holes, y0)
	var list := []
	var cut: Array = [-w * 0.5, w * 0.5]
	for o: Array in holes:
		for x: float in [o[0], o[1]]:
			if not x in cut:
				cut.append(x)
	cut.sort()
	for i in cut.size() - 1:
		var a: float = cut[i]
		var b: float = cut[i + 1]
		if b - a < 0.02:
			continue
		var spans := [[0.0, h]]
		for o: Array in holes:
			if o[0] < b - 0.01 and o[1] > a + 0.01:
				spans = [[0.0, o[2]], [o[3], h]]
		for s: Array in spans:
			if s[1] - s[0] > 0.03:
				list.append(panel(skin, Vector3((a + b) * 0.5, (s[0] + s[1]) * 0.5, 0), Vector3(b - a, s[1] - s[0], T), paint, out))
	return list


## Фахверк по стене: стойки у углов и по краям проёмов, нижний и верхний пояс, раскосы в глухих концах. Лицо в -z, стена толщиной T.
static func frame(w: float, h: float, holes: Array, paint := DARK) -> Array:
	var out := []
	const B := 0.20
	var z := -T * 0.5 - 0.03
	var d := {"paint": paint, "frame": -1, "nail": true}
	var beam := func(a: Vector2, b: Vector2) -> void:
		out.append(["beam", Transform3D(Basis(Vector3.BACK, (b - a).angle()), Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, z)), Vector3(a.distance_to(b), B, 0.18), d.duplicate()])
	var xs: Array[float] = [-w * 0.5 + 0.10, w * 0.5 - 0.10]
	for o: Array in holes:
		xs.append(float(o[0]) - 0.24)
		xs.append(float(o[1]) + 0.24)
	xs.sort()
	var was := -INF
	var posts: Array[float] = []
	for x in xs:
		if x - was > 0.34 and absf(x) <= w * 0.5 - 0.08:
			posts.append(x)
			beam.call(Vector2(x, 0.10), Vector2(x, h - 0.10))
			was = x
	beam.call(Vector2(-w * 0.5, h - 0.09), Vector2(w * 0.5, h - 0.09))
	for i in posts.size() - 1:
		var a := posts[i]
		var b := posts[i + 1]
		var hole := holes.filter(func(o: Array) -> bool: return float(o[0]) < (a + b) * 0.5 and float(o[1]) > (a + b) * 0.5)
		if hole.is_empty():
			beam.call(Vector2(a, h * 0.36), Vector2(b, h * 0.36))
			if b - a > 0.55:
				# Раскос смотрит от угла дома к середине, как подпорка.
				var s := 1.0 if (a + b) * 0.5 < 0.0 else -1.0
				var c := (a + b) * 0.5
				var e := minf(b - a, 1.5) * 0.5 - 0.10
				beam.call(Vector2(c - s * e, h * 0.36 + 0.10), Vector2(c + s * e, h - 0.20))
		elif float(hole[0][2]) > 0.3:
			beam.call(Vector2(a, float(hole[0][2]) - 0.20), Vector2(b, float(hole[0][2]) - 0.20))
	return out


# --- проёмы


## Окно по середине стены. out - сторона улицы, o - вид: см. Sashes.
static func window(at: Vector3, w: float, h: float, yaw: float, out: int, o: Dictionary, thick := 0.42) -> Array:
	var q := Blueprint._fit("window", at.x, at.y, at.z, w, h, yaw)
	q[3].merge(o, true)
	q[3].out = out
	q[3].thick = thick
	return q


## Дверь открывается внутрь: створка навешена изнутри и не бьёт по крыльцу. y - порог. wide больше 1,3 - двустворчатая.
static func door(at: Vector3, w: float, h: float, yaw: float, o: Dictionary, thick := 0.42) -> Array:
	var out := []
	var two: bool = w > 1.3 or o.get("two", false)
	for s: float in ([-1.0, 1.0] if two else [0.0]):
		var l := w * 0.5 if two else w
		var t := Transform3D(Basis(Vector3.UP, yaw), at) * Transform3D(Basis(Vector3.UP, PI), Vector3(s * w * 0.25, h * 0.5, 0))
		var q := Blueprint._fit("door", 0, 0, 0, l, h, 0.0)
		q[1] = t
		q[3].merge(o, true)
		q[3].erase("two")
		q[3].out = 1
		q[3].thick = thick
		if two:
			q[3].pair = 1
			if s > 0.0:
				q[3].erase("left")
			else:
				q[3].left = true
		out.append(q)
	return out


# --- крыши


## Двускатная крыша. w - пролёт поперёк конька, l - длина стен вдоль него; конёк вдоль z, для «x» поворачивается.
## o: eave - свес вниз по скату, verge - у фронтонов [спереди, сзади], skin и paint - чем зашиты фронтоны, dark - фахверк по фронтону,
## curb - мансардная, step - спереди ступенчатый щипец, barge - цвет резных причелин, ridge - "x"/"z", cap - "log", "" или "horse".
static func roof(k: Pack, mat: String, w: float, l: float, y: float, rise: float, o: Dictionary = {}) -> void:
	var turn := Transform3D(Basis(Vector3.UP, PI * 0.5 if o.get("ridge", "z") == "x" else 0.0), Vector3.ZERO)
	var eave: float = o.get("eave", 0.5)
	var verge: Array = o.get("verge", [0.45, 0.45])
	var skin: String = o.get("skin", "plaster")
	var paint: String = o.get("paint", "")
	var step: bool = o.get("step", false)
	var z0 := -l * 0.5 - float(verge[0]) if not step else -l * 0.5 + T
	var z1 := l * 0.5 + float(verge[1])
	var tile := tint({}, str(o.get("tone", "")))
	k.on("roof")
	# Скаты: [от конька вбок, верх, вбок, низ].
	var curb: bool = o.get("curb", false)
	var folds := [[0.0, y + rise, w * 0.5, y]]
	if curb:
		folds = [[0.0, y + rise, w * 0.5 - 0.80, y + rise * 0.68], [w * 0.5 - 0.80, y + rise * 0.68, w * 0.5, y]]
	# Фронтоны: ряды со скошенными краями ложатся ровно под скат.
	for e: float in [-1.0, 1.0]:
		if e < 0.0 and step:
			_stepped(k, turn, skin, paint, w, l, y, rise)
			continue
		var z := e * (l * 0.5 - T * 0.5)
		for f: Array in folds:
			var n := maxi(1, roundi((float(f[1]) - float(f[3])) / 0.52))
			for i in n:
				var a := lerpf(float(f[2]), float(f[0]), float(i) / n)
				var b := lerpf(float(f[2]), float(f[0]), float(i + 1) / n)
				var h := (float(f[1]) - float(f[3])) / n
				var at := Vector3(0, float(f[3]) + (i + 0.5) * h, z)
				if skin == "log":
					if a + b > 0.35:
						k.all([Blueprint._p("log", at, Vector3(a + b, h, 0.28))], turn)
					continue
				var tag := Trims.tag("trap", (a - b) * 2.0 / maxf(0.05, a + b), 0.01, 200)
				if skin.begins_with("brick"):
					# За кирпичным лицом - скошенный ряд в цвет: у ската кирпич не крошится ступеньками.
					k.all([p("plaster", at, Vector3(a + b, h + 0.01, T), 0.0, {"trim": tag, "paint": {"brick_brown": "8a4834", "brick_yellow": "d3aa66"}.get(skin, "ae5338")})], turn)
				elif skin == "ashlar" and a + b > 1.0:
					k.all([p("plaster", at, Vector3(a + b, h + 0.01, T), 0.0, {"trim": tag, "paint": "b9b1a4"})], turn)
				else:
					k.all([p("plaster", at, Vector3(a + b, h + 0.01, T), 0.0, {"trim": tag, "paint": paint if paint != "" else "a97b4c" if skin == "board" else "efe2c8"})], turn)
	if o.has("dark"):
		k.all(truss(w, l, y, rise, o.dark, step), turn, 1.0)
	# Коньковый прогон и по прогону на скат.
	k.all([p("beam", Vector3(0, y + rise - (0.12 if not curb else 0.09), (z0 + z1) * 0.5), Vector3(z1 - z0 - 0.1, 0.2, 0.2), PI * 0.5)], turn)
	for s: float in [-1.0, 1.0]:
		k.all([p("beam", Vector3(s * (w * 0.26 if not curb else w * 0.5 - 0.86), y + rise * (0.48 if not curb else 0.68) - (0.11 if not curb else 0.06), (z0 + z1) * 0.5), Vector3(z1 - z0 - 0.1, 0.18, 0.18), PI * 0.5)], turn)
		if not curb:
			k.all([p("beam", Vector3(s * w * 0.40, y + rise * 0.20 - 0.12, (z0 + z1) * 0.5), Vector3(z1 - z0 - 0.1, 0.23, 0.22), PI * 0.5, {"cab": 2 if l < 6.0 else 5})], turn)  # нижний прогон держит край кровли
	var n := maxi(2, roundi((z1 - z0) / 2.3))
	for i in folds.size():
		var f: Array = folds[i]
		var run := float(f[2]) - float(f[0])
		var drop := float(f[1]) - float(f[3])
		var ang := atan2(drop, run)
		var len := sqrt(run * run + drop * drop) + (eave if i == folds.size() - 1 else 0.10)
		var dir := Vector2(cos(ang), -sin(ang))
		var from := Vector2(f[0], f[1]) + Vector2(sin(ang), cos(ang)) * 0.09
		# Длинный скат - двумя рядами внахлёст: одной полосой его не поднять.
		var m := 2 if len > 3.4 else 1
		for s: float in [-1.0, 1.0]:
			for r in m:
				var c := from + dir * len * (r + 0.5) / m
				for j in n:
					k.all([[mat, Transform3D(Basis(Vector3.BACK, -s * ang), Vector3(s * c.x, c.y, lerpf(z0, z1, (j + 0.5) / n))), Vector3(len / m + 0.04, 0.16 if mat != "thatch" else 0.24, (z1 - z0) / n + 0.012), {"trim": Trims.tag("straw", len / m, 0.46)} if mat == "thatch" else tile.duplicate()]], turn, 20.0)
	var ridge := Vector3(0, y + rise + 0.13, (z0 + z1) * 0.5)
	if mat == "tiles":
		k.all([p("beam", ridge, Vector3(z1 - z0 + 0.04, 0.15, 0.30), PI * 0.5, {"paint": "a84f38" if str(o.get("tone", "")) == "" else str(o.tone)})], turn, 25.0)
	elif o.get("cap", "") in ["log", "horse"] or mat == "shingle":
		k.all([Blueprint._p("log", ridge + Vector3(0, 0.05, 0), Vector3(z1 - z0 + 0.16, 0.25, 0.25), PI * 0.5)], turn, 25.0)
	else:
		# Соломенный гребень: толстый валик, прижатый жердями.
		k.all([p("thatch", ridge + Vector3(0, 0.02, 0), Vector3(0.80, 0.26, z1 - z0 + 0.10), 0.0, {"trim": Trims.tag("roll", z1 - z0, 0.5)})], turn, 25.0)
	if o.get("cap", "") == "horse":
		k.all([p("beam", Vector3(0, y + rise + 0.42, z0 - 0.02), Vector3(0.24, 0.9, 0.9), 0.0, {"trim": "horse", "nail": true})], turn, 30.0)
	if o.has("barge") and not curb:
		var ang := atan2(rise, w * 0.5)
		var len := sqrt(rise * rise + w * w * 0.25) + eave
		for z: float in [z0 - 0.03, z1 + 0.03]:
			for s: float in [-1.0, 1.0]:
				var c := Vector2(0, y + rise + 0.02) + Vector2(cos(ang), -sin(ang)) * len * 0.5
				k.all([["plank", Transform3D(Basis(Vector3.BACK, -s * ang), Vector3(s * c.x, c.y, z)), Vector3(len, 0.27, 0.06), {"trim": Trims.tag("barge", len, 0.26), "paint": o.barge, "nail": true}]], turn, 28.0)
	if o.has("finial"):
		k.all([up(0.0, y + rise + 0.15, y + rise + 0.95, z0 + 0.06, 0.2, {"nail": true, "paint": o.finial})], turn, 30.0)


## Ступенчатый щипец голландского дома: стена выше кровли, уступами, каждый накрыт камнем.
static func _stepped(k: Pack, turn: Transform3D, skin: String, paint: String, w: float, l: float, y: float, rise: float) -> void:
	var z := -l * 0.5 + T * 0.5
	var n := maxi(3, roundi(rise / 0.62))
	var h := (rise + 0.25) / n
	for i in n:
		var half := w * 0.5 * (1.0 - float(i) / n) + 0.02
		var row := panel(skin, Vector3(0, y + (i + 0.5) * h, z), Vector3(half * 2.0, h, T), paint, -1)
		row[3].step = 1  # уступы щипца видны и издали
		k.all([row], turn)
		var next := w * 0.5 * (1.0 - float(i + 1) / n) + 0.02
		for s: float in [-1.0, 1.0]:
			k.all([p("ashlar", Vector3(s * (half + next) * 0.5, y + (i + 1) * h + 0.045, z), Vector3(half - next + 0.10, 0.09, T + 0.10))], turn, 0.5)
	k.all([p("ashlar", Vector3(0, y + n * h + 0.20, z), Vector3(0.62, 0.40, T)), p("ashlar", Vector3(0, y + n * h + 0.45, z), Vector3(0.78, 0.10, T + 0.10))], turn, 1.0)


## Фахверк фронтона: бабка, затяжка, подкосы. front - спереди его закрывает щипец.
static func truss(w: float, l: float, y: float, rise: float, paint: String, front := false) -> Array:
	var out := []
	for e: float in ([1.0] if front else [-1.0, 1.0]):
		var f := Transform3D(Basis(Vector3.UP, 0.0 if e < 0.0 else PI), Vector3(0, y, e * (l * 0.5 + 0.03)))
		var beam := func(a: Vector2, b: Vector2) -> void:
			out.append(["beam", f * Transform3D(Basis(Vector3.BACK, (b - a).angle()), Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0)), Vector3(a.distance_to(b), 0.18, 0.17), {"paint": paint, "frame": -1, "nail": true}])
		beam.call(Vector2(-w * 0.5, 0.05), Vector2(w * 0.5, 0.05))
		beam.call(Vector2(0, 0.1), Vector2(0, rise * 0.92))
		beam.call(Vector2(-w * 0.27, rise * 0.45), Vector2(w * 0.27, rise * 0.45))
		for s: float in [-1.0, 1.0]:
			beam.call(Vector2(s * w * 0.25, 0.1), Vector2(s * w * 0.25, rise * 0.48))
			beam.call(Vector2(s * w * 0.22, 0.14), Vector2(s * 0.10, rise * 0.42))
	return out


## Слуховое окно на скате, что смотрит в -z. at - середина низа рамы на скате, slope - уклон (верх на метр).
static func dormer(k: Pack, at: Vector3, w: float, h: float, slope: float, mat: String, paint: String, o: Dictionary, tone := "") -> void:
	k.on("roof")
	var deep := minf(h / slope + 0.05, 2.4)
	var hw := w * 0.5 + 0.17
	k.all([p("plaster", at + Vector3(0, -0.02, 0), Vector3(hw * 2.0, 0.22, 0.14), 0.0, {"paint": paint, "nail": true})], Transform3D.IDENTITY, 21.0)
	for s: float in [-1.0, 1.0]:
		k.all([p("plaster", at + Vector3(s * (hw - 0.07), h * 0.5 + 0.05, 0), Vector3(0.14, h + 0.36, 0.16), 0.0, {"paint": paint, "nail": true})], Transform3D.IDENTITY, 21.0)
		# Щека только над скатом: прямоугольная уходила сквозь крышу в комнату.
		var tall := h + 0.36
		var run := minf(tall / slope, 3.0)
		k.all([p("plaster", at + Vector3(s * (hw - 0.05), h * 0.5 + 0.05, run * 0.5), Vector3(0.10, tall, run), 0.0, {"paint": paint, "nail": true, "trim": "cheek:1"})], Transform3D.IDENTITY, 21.0)
		# Кровелька: два ската к своему коньку.
		var a := 0.62
		var len := (hw + 0.16) / cos(a)
		k.all([[mat, Transform3D(Basis(Vector3.BACK, -s * a), at + Vector3(s * (hw + 0.16) * 0.5, h + 0.10 + (hw + 0.16) * tan(a) * 0.5 + 0.05, deep * 0.5 - 0.09)), Vector3(len + 0.05, 0.10, deep + 0.42), tint({"nail": true}, tone)]], Transform3D.IDENTITY, 24.0)
	k.all([p("plaster", at + Vector3(0, h + 0.06, 0), Vector3(hw * 2.0, 0.14, 0.14), 0.0, {"paint": paint, "nail": true}), p("plaster", at + Vector3(0, h + 0.13 + hw * 0.31, 0), Vector3(hw, hw * 0.62, 0.12), 0.0, {"paint": paint, "nail": true, "trim": "trap:200"})], Transform3D.IDENTITY, 22.0)
	k.on("fit")
	var q := window(at + Vector3(0, h * 0.5 + 0.03, 0), w, h - 0.08, 0.0, -1, o, 0.22)
	q[3].bare = true
	k.put(q)


## Печная труба: из кровли от from до top, наверху расширение и поддувало.
## deep и yaw - дымоход плашмя к стене, у которой стоит очаг.
static func chimney(k: Pack, x: float, z: float, from: float, top: float, skin := "ashlar", s := 0.62, deep := 0.0, yaw := 0.0, stands := false) -> void:
	k.on("roof")
	var h := top - from
	var e := deep if deep > 0.0 else s
	var base := {"nail": true, "stack": true} if stands else {"nail": true}  # кладка очага под ней стоит на своём основании
	if skin == "ashlar":
		k.put(p("ashlar", Vector3(x, from + h * 0.5, z), Vector3(s, h, e), yaw, base.merged({"pipe": true})), 60.0)
	else:
		k.put(p("brick", Vector3(x, from + h * 0.5, z), Vector3(s, h, e), yaw, base.merged({"paint": {"brick_brown": "8a4834", "brick_yellow": "d3aa66"}.get(skin, "ae5338")})), 60.0)
	k.put(p("ashlar", Vector3(x, top + 0.06, z), Vector3(s + 0.20, 0.14, e + 0.20), yaw, {"nail": true}), 61.0)
	k.put(p("ashlar", Vector3(x, top + 0.24, z), Vector3(s * 0.66, 0.24, e * 0.66), yaw, {"paint": "8d8478", "nail": true}), 62.0)


# --- снаружи у двери


## Перила: a и b - основания на полу, kind - turned, slat, cross, plain.
static func rail(a: Vector3, b: Vector3, kind: String, paint := "") -> Array:
	var l := a.distance_to(b)
	return ["plank", Transform3D(Basis(Vector3.UP, atan2(-(b - a).z, (b - a).x)), (a + b) * 0.5 + Vector3(0, 0.49, 0)), Vector3(l, 0.95, 0.10), tint({"trim": Trims.tag("rail_" + kind, l, {"turned": 0.18, "slat": 0.20, "cross": 0.95}.get(kind, 0.16)), "nail": true}, paint)]


## Столб крыльца или веранды: kind - post (точёный), column (колонна), beam (простой брус).
static func pillar(x: float, y0: float, y1: float, z: float, kind: String, paint := "", th := 0.18) -> Array:
	var q := up(x, y0, y1, z, th, tint({"nail": true}, paint))
	if kind != "beam":
		q[3].trim = kind
	return q


## Галерея или веранда вдоль фасада: столбы, подкосы, перила, настил верхнего яруса. front - z стены, deep - вынос, doors - где проход [x0, x1]
## внизу; floors - ярусов настила (1 - только навес внизу). tops - высота, на которой столбы держат крышу.
static func gallery(k: Pack, x0: float, x1: float, front: float, deep: float, H: float, floors: int, gap: Array, top: float, o: Dictionary) -> void:
	var kind: String = o.get("pillar", "post")
	var paint: String = o.get("wood", "")
	var rails: String = o.get("rail", "turned")
	var z := front - deep + 0.12
	var n := maxi(2, roundi((x1 - x0) / 2.3))
	var xs: Array[float] = []
	for i in n + 1:
		xs.append(lerpf(x0 + 0.10, x1 - 0.10, float(i) / n))
	# Столб не встаёт перед дверью: отступает к её краю.
	for i in xs.size():
		if xs[i] > float(gap[0]) - 0.1 and xs[i] < float(gap[1]) + 0.1:
			xs[i] = float(gap[0]) - 0.14 if xs[i] < (float(gap[0]) + float(gap[1])) * 0.5 else float(gap[1]) + 0.14
	for f in floors:
		var y := f * H
		var ceil_ := H * (f + 1) - 0.30 if f < floors - 1 else top - 0.18
		k.on("stairs", mini(f + 1, 1))
		for x in xs:
			k.put(pillar(x, y + (0.0 if f == 0 else 0.07), ceil_, z, kind, paint, 0.20 if kind != "column" else 0.34), 5.0 + f * 30.0)
			if kind != "column":
				for s: float in [-1.0, 1.0]:
					if x + s * 0.5 > x0 and x + s * 0.5 < x1:
						k.put(bar(Vector3(x + s * 0.06, ceil_ - 0.50, z), Vector3(x + s * 0.50, ceil_ - 0.04, z), Vector2(0.10, 0.09), tint({"nail": true}, paint)), 6.0 + f * 30.0)
		k.put(p("beam", Vector3((x0 + x1) * 0.5, ceil_ + 0.09, z), Vector3(x1 - x0, 0.18, 0.18), 0.0, tint({"nail": true}, paint)), 7.0 + f * 30.0)
		if f < floors - 1:
			# Настил верхнего яруса на балках от стены.
			var m := maxi(3, roundi((x1 - x0) / 1.2))
			for i in m + 1:
				k.put(p("beam", Vector3(lerpf(x0 + 0.12, x1 - 0.12, float(i) / m), H * (f + 1) - 0.10, front - deep * 0.5 + 0.12), Vector3(deep + 0.40, 0.16, 0.14), PI * 0.5, tint({"nail": true}, paint)), 8.0 + f * 30.0)
			k.put(p("plank", Vector3((x0 + x1) * 0.5, H * (f + 1) + 0.03, front - deep * 0.5), Vector3(x1 - x0, 0.09, deep), 0.0, {"nail": true, "deck": 1}), 9.0 + f * 30.0)
		var yr := y + 0.02 if f == 0 else y + 0.07
		for i in xs.size() - 1:
			if f == 0 and (o.get("open", false) or xs[i] < float(gap[1]) and xs[i + 1] > float(gap[0])):
				continue
			k.put(rail(Vector3(xs[i] + 0.09, yr, z), Vector3(xs[i + 1] - 0.09, yr, z), rails, paint), 11.0 + f * 30.0)
		if f > 0 or not o.get("open", false):
			for e: float in [xs[0], xs[-1]]:
				k.put(rail(Vector3(e, yr, z + 0.10), Vector3(e, yr, front - 0.04), rails, paint), 11.0 + f * 30.0)


## Навес одним скатом от стены: hi у стены, lo над краем.
static func lean(k: Pack, x0: float, x1: float, front: float, deep: float, hi: float, lo: float, mat: String, tone := "", stage := "porch") -> void:
	k.on(stage)
	var ang := atan2(hi - lo, deep)
	var len := deep / cos(ang) + 0.30
	var n := maxi(1, roundi((x1 - x0) / 2.3))
	for i in n:
		var by := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, -ang)
		k.put([mat, Transform3D(by, Vector3(lerpf(x0, x1, (i + 0.5) / n), (hi + lo) * 0.5 + 0.06 - 0.15 * sin(ang), front - deep * 0.5 - 0.15 * cos(ang))), Vector3(len, 0.13, (x1 - x0) / n + 0.01), {"nail": true, "trim": Trims.tag("straw", len, 0.46)} if mat == "thatch" else tint({"nail": true}, tone)], 90.0)
	k.put(p("beam", Vector3((x0 + x1) * 0.5, hi - 0.10, front - 0.07), Vector3(x1 - x0 - 0.1, 0.14, 0.14), 0.0, {"nail": true}), 80.0)


## Балкон: настил на консолях, перила с трёх сторон. y - пол этажа.
static func balcony(k: Pack, x: float, y: float, front: float, w: float, deep: float, o: Dictionary, f := 1) -> void:
	k.on("porch", f)
	var paint: String = o.get("wood", "")
	for s: float in [-1.0, 0.0, 1.0]:
		var at := x + s * (w * 0.5 - 0.14)
		k.put(p("beam", Vector3(at, y - 0.08, front - deep * 0.5 + 0.14), Vector3(deep + 0.36, 0.16, 0.14), PI * 0.5, tint({"nail": true}, paint)), 1.0)
		k.put(bar(Vector3(at, y - 0.72, front - 0.02), Vector3(at, y - 0.14, front - deep * 0.72), Vector2(0.15, 0.12), tint({"nail": true}, paint)), 0.5)
	k.put(p("plank", Vector3(x, y + 0.04, front - deep * 0.5), Vector3(w, 0.08, deep), 0.0, {"nail": true, "deck": 1}), 2.0)
	var z := front - deep + 0.08
	var kind: String = o.get("rail", "turned")
	for s: float in [-1.0, 1.0]:
		k.put(up(x + s * (w * 0.5 - 0.07), y + 0.08, y + 1.12, z, 0.12, tint({"nail": true}, paint)), 3.0)
		k.put(rail(Vector3(x + s * (w * 0.5 - 0.07), y + 0.07, z + 0.06), Vector3(x + s * (w * 0.5 - 0.07), y + 0.07, front - 0.02), kind, paint), 4.0)
	k.put(rail(Vector3(x - w * 0.5 + 0.13, y + 0.07, z), Vector3(x + w * 0.5 - 0.13, y + 0.07, z), kind, paint), 4.0)


## Внутренняя лестница вдоль задней стены: ступени на двух косоурах и поручень. foot, top - середины краёв на полу.
static func stairs(k: Pack, foot: Vector3, top: Vector3, wide: float, f: int) -> void:
	k.on("stairs", f + 1)
	var list := Blueprint.stairs(foot, top, wide, [0, 0])
	var side := 1.0 if top.x < foot.x else -1.0
	for q: Array in list:
		if q[0] == "stick":
			continue
		k.put(q)
	var a := foot + Vector3(0, 0.92, -wide * 0.5 + 0.05)
	var b := top + Vector3(0, 0.92, -wide * 0.5 + 0.05)
	k.put(bar(a, b, Vector2(0.09, 0.08), {"nail": true}))
	for q: Vector3 in [a, a.lerp(b, 0.5), b]:
		k.put(up(q.x + 0.05 * side, q.y - 0.95, q.y, q.z, 0.09, {"nail": true}))
