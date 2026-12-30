class_name Quarter
extends RefCounted
## Кварталы: дома, из которых состоит деревня, город и порт. Их могут быть сотни, поэтому вдали дом - одна готовая модель,
## а рядом с игроком он становится настоящим: каждый камень и доска отдельно, можно войти, ломать и чинить. Отошёл от целого
## дома - он снова сворачивается в модель; тронутый остаётся как есть.
## Участок: [x, y, z, поворот, вид, насколько уходит вниз цоколь, состояние]. Состояния: 0 - только место, 1 - стоит, 2 - свой, из деталей.

const SHOW := 460.0
const FINE: Array[float] = [34.0, 40.0, 62.0]  # ближе - подробная модель, дальше - простая; по качеству картинки
const BARE: Array[float] = [56.0, 70.0, 100.0]  # ещё дальше - самая простая
const NEAR := 44.0  # раскладка идёт порциями, и начинать надо раньше: до самого дома на бегу секунд шесть
const AWAY := 56.0
const LARGE := 16.0  # трактир, ратуша, церковь: деталей втрое против избы, и браться за них надо раньше, а бросать позже
const INSIDE := 10.0  # до стены шесть метров: обстановку вносят сразу
const PARK: Array[int] = [8, 14, 20]  # столько домов сверх предела стоит отложенными: детали, связи и тела целы, на экране модель, см. _set_aside
const SPARE := 2  # столько домов раскрываем сверх предела, если они прямо по дороге
const CLOSE := 24.0  # до середины дома ближе - раскладываем и рисуем его без очереди
const DEPTH := 6.0

## Каменные дома: ширина, этажи, цвет верха, лавка внизу.
const STONE: Array = [[6.4, 2, 0, false], [7.2, 2, 1, true], [6.4, 3, 2, false], [7.6, 2, 3, false], [7.2, 3, 0, true], [6.4, 2, 4, false], [7.6, 3, 1, false], [7.2, 2, 5, false], [6.4, 3, 3, true], [7.2, 2, 2, false]]

var towns := {}  # деревня -> Town
var _t := 0.0
var _eye := Vector3.INF
var _due: Array = []  # до каких поселений в этом обходе ещё не дошли, см. _watch
var _moved := false
const DULL := 0.3  # дробь у вида материала: большая плоскость издали почти не блестит
static var _arrays := {}
static var _mean := {}
static var _mesh := {}  # вид -> [подробная, простая, окна]
static var _leaves := {}  # вид -> листы заслона, см. Cover
static var _covers := {}  # вид -> сам заслон, один на все такие дома
const SCREEN := 110.0  # заслоняют дома не дальше: за ними закрывать уже нечего
const PLOT := 32.0  # простые дома лежат кучами по столько метров, самые дальние, в триста граней, - по вчетверо большим: что за домами, то не рисуется


class Town:
	var v: Dictionary
	var node: Node3D
	var mm := {}
	var fine := {}  # номер -> узел подробной модели: каждая отдельно, чтобы дома за спиной не рисовались
	var vanes := {}  # номер -> крылья, колесо, стрелки, см. Vanes
	var real := {}  # номер -> {ids, todo, done}
	var dirty := true
	var sorting := {}  # картинка города, которую сейчас раскладывают по порциям, см. _draw
	var busy := false
	var box := AABB()
	var lit := false
	var baked := -1  # сколько видов домов было готово, когда рисовали неполный город
	var aged := -9.0  # когда ветшание смотрели в последний раз, см. Ruins
	var stony := 0
	var ward: Dictionary = {}  # дом рядом, который ещё модель, -> короб, сквозь который не пройти
	var shed: Array = []  # детали только что свёрнутых домов, по дому
	var drop: Array = []  # детали свёрнутых домов, которые ещё не убрали
	var rim := {}  # участки построек, которые занимает порт
	var land: Array = []  # пашня и огороды: [узел издали, узлы рядом...], см. Acres
	var tilled := -1
	var bars := {}  # изгородь рядом с игроком: участок -> преграда
	var far := {}  # участок -> {node, n}: порт издалека одной сеткой
	var trim := {}  # номер -> чего модели раскрытого дома не хватает, см. _hang
	var curb := {}  # номер -> камни цоколя подробной модели
	var plain := {}  # дома, которые в прошлый раз стояли простой моделью
	var cover := {}  # номер -> заслон дома, пока он модель, см. Cover
	var near: Array = []  # дома рядом, которые ещё модели: [расстояние, номер], ближние первыми
	var drafts := -1  # при скольких готовых чертежах их смотрели, см. _unfold
	var spots := {}  # номер -> всё, что для рисовки дома считают один раз, см. _spot
	var sums := {}  # куча -> кто в ней лежит: та же - видеосерверу слать нечего
	var scan: Dictionary = {}  # недосмотренный обход домов: {i, near, next}, см. _scan
	var going := {}  # дома, которые сворачивают: на экране ещё детали, модель встанет вместо них разом
	var stay := {}  # дома, которые тронули раньше, чем их детали показались: пока стоит модель
	var order := {}  # куча -> номера домов в ней, по порядку
	var yards := {}  # двор -> его дальние дома одной сеткой, см. Yonder: {node, mesh, at, live, holes, lots, born}
	var fresh := {}  # двор -> готовая сетка, которая встанет в ближайшей перерисовке города
	var molding := {}  # дворы, чью сетку сейчас лепят
	var rising := {}  # дома, чья подробная модель ещё проступает поверх простой: пока рисуем обе
	var calm := false  # в прошлый полный обход раскрытых домов делать было нечего: ни строить, ни вносить, ни менять вид
	var calm_at := Vector3.INF  # где тогда стоял игрок
	var calm_f := 0  # и в каком кадре это было


# --- какие бывают дома


static func style_of(key: String) -> String:
	return Ruins.plain(key).substr(1).rstrip("0123456789")


## Детали дома: начало - середина пола, фасад в -z. lot - номер участка: снаружи дома одного вида одинаковы, а внутри у каждого своё.
static func pieces(key: String, lot := 0) -> Array:
	if Ruins.stage(key) >= 0:
		return Ruins.pieces(key)
	if Houses.has(key):
		return Houses.pieces(key, false, lot)
	if Publics.is_key(key):
		return Publics.pieces(key)
	var i := int(key.right(1))
	var no := i + lot % 12 * 5
	var out: Array
	if key[0] == "s":
		var q: Array = STONE[i]
		out = Port.house(q[0], DEPTH, q[1], Port.FACADE[q[2]], q[3], no)
	else:
		var st: Dictionary = Folk.STYLE[style_of(key)]
		match style_of(key):
			"tent":
				out = Blueprint.tent()
			"stilt":
				out = Blueprint.stilt(4.4, 3.8, no)
			_:
				out = Blueprint.tall(st.wall, st.roof, 6.0, 4.6, {"adobe": 2.4, "block": 2.52}.get(st.wall, 2.4), 2, 0, no) if i == 3 else Blueprint.house(st.wall, st.roof, [4.6, 5.2, 5.8][i % 3], 4.2, 2.4, 0, no)
	return Blueprint.shutters(out.filter(func(q: Array) -> bool: return q[0] != "chest" or (q[3] as Dictionary).has("room")), i)


static func size_of(key: String) -> Vector2:
	if Houses.has(key):
		return Houses.size(Houses.id_of(key))
	if Publics.is_key(key):
		return Publics.size_of(key)
	if key[0] == "s":
		return Vector2(STONE[int(key.right(1))][0], DEPTH)
	return Vector2(6.0, 5.6) if key.ends_with("3") else Vector2(5.2, 4.8)


static func tall_of(key: String) -> float:
	if Houses.has(key):
		return Houses.high(Houses.id_of(key))
	if Publics.is_key(key):
		return Publics.tall_of(key)
	return (2.8 * int(STONE[int(key.right(1))][1]) + 3.0) if key[0] == "s" else 7.4 if key.ends_with("3") else 4.8


# --- модели


## Собрать дом в одну сетку: у дерева направление волокон переносим в вид материала, цвет краски - в вершины.
static func bake(list: Array, windows := false, foot := Vector2.ZERO, street := false, split := false) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var brickwork := _joints(list) if foot != Vector2.ZERO and not windows else {}
	for q: Array in list:
		if (q[3] as Dictionary).has("room"):
			continue  # обстановку снаружи не видно
		var d: Dictionary = Items.get_def(q[0])
		var xf: Transform3D = q[1]
		var size: Vector3 = q[2]
		if q[0] in ["window", "shutter", "door"]:
			if windows and q[0] == "window":
				for s: float in [-1.0, 1.0]:
					_quad(v, n, c, uv, xf * Transform3D(Basis(Vector3.UP, 0.0 if s > 0.0 else PI), Vector3(0, 0, s * 0.075)), size.x * 0.86, size.y * 0.88, Color("ffcf73"), 5.0)
			elif not windows:
				_opening(v, n, c, uv, q)
			continue
		if windows or not d.has("part") or d.part.get("fix", "") != "" and q[0] != "barrel" and not q[3].has("terrace"):
			continue
		if (q[3] as Dictionary).has("shop"):
			var sign_: Array = Build.clad(q[0], xf, size, q[3])
			_add(v, n, c, uv, G.mesh(sign_[0]), sign_[1][0], xf.basis, Color.WHITE)
			continue
		if (q[3] as Dictionary).has("trim"):
			var own: Array = Trims.clad(xf, size, q[3])
			if street and not str(q[3].trim).get_slice(":", 0) in ["trap", "straw", "roll", "horse"]:
				own[0] += "_far"  # на улице модель видна не ближе 34 м: балясины и колонны проще
			_add(v, n, c, uv, G.mesh(own[0]), own[1][0], xf.basis, _dye(q[3].paint, G.mesh(own[0]), own[0]) if q[3].has("paint") else Color.WHITE)
			continue
		var m: Mesh = G.mesh("p_gore" if (q[3] as Dictionary).has("gore") and G.has_mesh("p_gore") else Build.far_mesh(q[0], d.part.mesh))
		if m == null:
			continue
		var tint := _dye(q[3].paint, m, d.part.mesh) if q[3].has("paint") else Color.WHITE
		if (q[3].has("belt") or q[3].has("quoin")) and G.has_mesh("p_belt_l"):
			# Пояс и углы дома: светлые камни, у углов за ними ещё сам столбик.
			var skin: Array = Build.clad(q[0], xf, size, q[3])
			for x: Transform3D in skin[1]:
				_add(v, n, c, uv, G.mesh(skin[0] + "_l"), x, x.basis, Color.WHITE)
			if q[3].has("belt"):
				continue
		size = Build.snug(q[0], size)
		if not brickwork.is_empty() and MASONRY.has(q[0]) and _stone(v, n, c, uv, brickwork, q, tint):
			continue
		_add(v, n, c, uv, m, xf * Transform3D(Basis.from_scale(size if not d.part.get("real", false) else Vector3.ONE), Vector3.ZERO if not d.part.get("real", false) else Vector3(0, -size.y * 0.5, 0)), xf.basis, tint)
		if q[3].has("skin"):
			var brick: Array = Trims.clad(xf, size, q[3])
			var face := xf.basis.z.normalized() * float(q[3].get("out", -1))
			var board: bool = q[3].skin == "board"
			if face.z < -0.7 or board:
				for x: Transform3D in brick[1]:
					_add(v, n, c, uv, G.mesh(brick[0]), x, x.basis, _dye(q[3].paint, G.mesh(brick[0]), brick[0]) if board else Color.WHITE)
			else:
				# Кирпичи поштучно - только по фасаду: бока и зад издали стоят в тени соседей.
				_quad(v, n, c, uv, Transform3D(Basis(Vector3.UP.cross(face), Vector3.UP, face), xf.origin + face * (size.z * 0.5 + 0.004)), size.x, size.y, HouseBuild._shade("brick_" + str(q[3].skin), ""), Trims.FLAT)
		if q[0] == "sailcloth" and q[3].has("awn") and G.has_mesh("p_awn0"):
			var skin: Array = Build.clad(q[0], xf, size, q[3])
			for x: Transform3D in skin[1]:
				_add(v, n, c, uv, G.mesh(skin[0]), x, x.basis, Color.WHITE)
		if q[3].has("arc") and G.has_mesh("p_arc"):
			for x: Transform3D in Build.clad(q[0], xf, size, q[3])[1]:
				_add(v, n, c, uv, G.mesh("p_arc"), x, x.basis, _dye(q[3].paint, G.mesh("p_arc"), "p_arc"))
		if Build.PATCH.has(q[0]) and G.has_mesh("p_shake_l"):
			var pm := "%s_l" % Build.PATCH[q[0]][0]
			var dye := _dye(q[3].paint, G.mesh(pm), pm) if q[3].has("paint") else Color.WHITE
			for x: Transform3D in (Build.clad(q[0], xf, size, q[3]) + [[], []])[1]:
				_add(v, n, c, uv, G.mesh(pm), x, x.basis, dye)
	if not windows:
		if float(brickwork.get("top", 0.0)) > 0.5:
			# За кладкой - тёмный короб: щели над перемычками и окнами не светятся насквозь.
			_walls(v, n, c, uv, 0.0, brickwork.top, brickwork.far.x * 2.0, brickwork.far.y * 2.0, Color("3a2a20"), 0.0)
		if foot != Vector2.ZERO and not street and G.has_mesh("p_curb_l"):  # на улице камни цоколя лежат сами, см. _curb
			for x: Transform3D in Build.clad("block", Transform3D(Basis.IDENTITY, Vector3(0, -0.85, 0)), Vector3(foot.x, 1.7, foot.y), {})[1]:  # три ряда: на склоне видно и нижние
				_add(v, n, c, uv, G.mesh("p_curb_l"), x, x.basis, Color.WHITE)
		var eave := _eave(list)
		_slice(v, n, c, uv, eave - 0.75)
		_nook(v, n, c, eave)
	return _done(v, n, c, uv, split)


## Разрезать штукатурку по высоте y: тень под свесом лежит полосой, иначе высокие куски стены темнеют целиком и дом идёт заплатами.
static func _slice(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, y: float) -> void:
	for i in range(0, v.size(), 3):
		if uv[i].x < 29.5 or absf(n[i].y) > 0.3:
			continue
		var up := int(v[i].y > y) + int(v[i + 1].y > y) + int(v[i + 2].y > y)
		if up == 0 or up == 3:
			continue
		# Вершина, что осталась по свою сторону одна, и две другие по кругу.
		var k := i
		while (v[k].y > y) != (up == 1):
			k += 1
		var a := i + (k - i + 1) % 3
		var b := i + (k - i + 2) % 3
		var ta := (y - v[k].y) / (v[a].y - v[k].y)
		var tb := (y - v[k].y) / (v[b].y - v[k].y)
		if minf(minf(ta, tb), 1.0 - maxf(ta, tb)) < 0.02:
			continue
		var pa := v[k].lerp(v[a], ta)
		var pb := v[k].lerp(v[b], tb)
		for q: Array in [[pa, a], [v[a], a], [v[b], b], [pa, a], [v[b], b], [pb, b]]:
			v.append(q[0])
			n.append(n[q[1]])
			c.append(c[q[1]])
			uv.append(uv[q[1]])
		v[a] = pa
		v[b] = pb


const PALE := Color("cdc4b4")  # угловые камни и пояса издали
const MASONRY: Dictionary = {"block": "p_block_mid", "adobe": "p_adobe_mid", "brick": "p_brick_mid"}


## Где в стенах дома сходятся соседние камни (там торцов не видно) и на каком удалении стоят сами стены.
static func _joints(list: Array) -> Dictionary:
	var out := {"far": Vector2.ZERO, "top": 0.0}
	for q: Array in list:
		var s: Vector3 = q[2]
		if not MASONRY.has(q[0]) or s.y > 0.5 or s.z > 0.5:
			continue
		var t: Transform3D = q[1]
		for e: float in [-0.5, 0.5]:
			var k := (t.origin + t.basis.x * e * s.x).snapped(Vector3.ONE * 0.12)
			out[k] = int(out.get(k, 0)) + 1
		out.far = (out.far as Vector2).max(G.flat(t.origin.abs()))
		if absf(t.basis.x.z) > 0.7:
			out.top = maxf(out.top, t.origin.y + s.y * 0.5)  # боковые стены без фронтона
	return out


## Камень стены в модели дома: пухлое лицо на улицу и торец на углу. Изнутри модель не видна, стыки прячет сам ряд.
## Ложь - это не стена (труба, перегородка), пусть рисуется как все.
static func _stone(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, joints: Dictionary, q: Array, tint: Color) -> bool:
	var t: Transform3D = q[1]
	var s: Vector3 = q[2]
	if s.y > 0.5 or s.z > 0.5 or not G.has_mesh(MASONRY[q[0]]):
		return false
	var off := t.basis.z.dot(t.origin)
	if absf(off) < 0.8 * absf(t.basis.z.dot(Vector3(joints.far.x, 0, joints.far.y).abs())):
		return false
	var m := G.mesh(MASONRY[q[0]])
	var a := _lists(m)
	var place := Transform3D(t.basis * Basis.from_scale(s * Vector3(1.01, 1.01, 1.0)), t.origin)
	var sides: Array[int] = [78 if off > 0.0 else 24]  # с какой вершины грань в сетке, см. G._pillow: торцы по 6, верх и низ, лица по 54
	for e in 2:
		if int(joints.get((t.origin + t.basis.x * (e - 0.5) * s.x).snapped(Vector3.ONE * 0.12), 0)) < 2:
			sides.append(e * 6)
	for from in sides:
		for at in range(from, from + (6 if from < 24 else 54)):
			var i: int = a[Mesh.ARRAY_INDEX][at]  # порядок граней прежний, а вершины у соседних общие
			v.append(place * (a[Mesh.ARRAY_VERTEX][i] as Vector3))
			n.append((place.basis * (a[Mesh.ARRAY_NORMAL][i] as Vector3)).normalized())
			c.append((a[Mesh.ARRAY_COLOR][i] as Color) * tint)
			uv.append(Vector2((a[Mesh.ARRAY_TEX_UV][i] as Vector2).x, 0))
	return true


## Окно или дверь издали: светлый наличник, стекло, переплёт и цветные ставни с уличной стороны. flat - самое простое, картинками.
static func _pane(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, q: Array, flat := false) -> void:
	var win: bool = q[0] == "window"
	var data := Sashes.full(q[0], q[3])
	var side := float(data.get("out", 0))
	for e: float in [side] if side != 0.0 else [-1.0, 1.0]:
		var like := data if win or e > 0.0 else Sashes.mirrored(data)
		Sashes.far(v, n, c, uv, (q[1] as Transform3D) * Transform3D(Basis(Vector3.UP, 0.0 if e > 0.0 else PI), Vector3.ZERO), q[2], win, like, flat)


## То же окно или дверь изнутри. Лицо у простой модели одно, с улицы, а дом, разложенный на детали, бывает и вокруг игрока: пока подробную
## раму лепят, из избы в проёме было пусто. Стекло из комнаты прозрачно, поэтому у окна здесь только рама и переплёт.
static func _inside(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, item: String, xf: Transform3D, size: Vector3, data: Dictionary) -> void:
	var back := signf(float(data.out))
	if item != "window":
		var like := data.duplicate()
		like.out = -back
		like.erase("cap")  # навес над дверью - с улицы
		_pane(v, n, c, uv, [item, xf, size, like])
		return
	var f := xf * Transform3D(Basis(Vector3.UP, PI if back > 0.0 else 0.0), Vector3.ZERO)
	var d := float(data.get("thick", 0.42)) * 0.5
	var rim := Color(str(data.get("rim", "f1e3c6")))
	for s: float in [-1.0, 1.0]:
		_quad(v, n, c, uv, f * Transform3D(Basis.IDENTITY, Vector3(s * (size.x * 0.5 + 0.06), 0, d)), 0.12, size.y + 0.24, rim, 0.0)
		_quad(v, n, c, uv, f * Transform3D(Basis.IDENTITY, Vector3(0, s * (size.y * 0.5 + 0.06), d)), size.x, 0.12, rim, 0.0)
		# Откосы: торцы брёвен за рамой не видны.
		_quad(v, n, c, uv, f * Transform3D(Basis(Vector3.UP, -s * PI * 0.5), Vector3(s * size.x * 0.5, 0, 0)), d * 2.0, size.y, rim, 0.0)
		_quad(v, n, c, uv, f * Transform3D(Basis(Vector3.RIGHT, s * PI * 0.5), Vector3(0, s * size.y * 0.5, 0)), size.x, d * 2.0, rim, 0.0)
	_quad(v, n, c, uv, f, 0.05, size.y, rim, 0.0)
	_quad(v, n, c, uv, f * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.1, 0.002)), size.x, 0.05, rim, 0.0)


## Одно окно или дверь простой моделью, см. Fitted.afar.
static func lone(item: String, data: Dictionary) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var size := Vector3(Fitted.lone(item).x, Fitted.lone(item).y, 0.3)
	_opening(v, n, c, uv, [item, Transform3D.IDENTITY, size, data])
	var m := _done(v, n, c, uv)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	G._note(m, [a])
	return m


## Окно или дверь двумя ступенями в одной сетке: вблизи выпуклые, поодаль - лист с рисунком, вшестеро меньше вершин. Лишнего вызова это
## не стоит: ступень выбирает движок, см. _laddered. Какой ступени грань, помнит UV.y: 1 - ближняя, 2 - дальняя, 0 - общая.
static func _opening(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, q: Array) -> void:
	var from := uv.size()
	_pane(v, n, c, uv, q)
	if float((q[3] as Dictionary).get("out", 0)) != 0.0:
		_inside(v, n, c, uv, q[0], q[1], q[2], q[3])  # в дом попадают и раньше, чем он сменит модель на детали
	var mid := uv.size()
	_pane(v, n, c, uv, q, true)
	for i in range(from, uv.size()):
		uv[i].y = 1.0 if i < mid else 2.0


const SHEET := 0.03  # мельче этого вблизи только выпуклость окон и дверей: на телефоне они становятся листами метров с двадцати двух


## Ступени подробности: сначала своя, потом те, что посчитает движок. Ближнюю он упрощать не должен - упрощаем уже листы.
static func _laddered(all: Array) -> ArrayMesh:
	var im := ImporterMesh.new()
	var near: Array[PackedInt32Array] = []
	for a: Array in all:
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var one := PackedInt32Array()
		var two := PackedInt32Array()
		for i in range(0, idx.size(), 3):
			var k := uv[idx[i]].y
			if k < 1.5:
				one.append_array(idx.slice(i, i + 3))
			if k < 0.5 or k > 1.5:
				two.append_array(idx.slice(i, i + 3))
		if one.size() == idx.size() or two.is_empty():
			one = PackedInt32Array()  # своей ступени в этой части нет
			two = idx
		near.append(one)
		for i in uv.size():
			uv[i].y = 0.0
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_INDEX] = two
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	return Shaped.steps(im, near, SHEET)


## Где кончается стена и начинается свес крыши.
static func _eave(list: Array) -> float:
	var y := 99.0
	for q: Array in list:
		if q[0] in Ruins.COVER and (q[2] as Vector3).x * (q[2] as Vector3).z > 0.3:
			var t: Transform3D = q[1]
			var s: Vector3 = q[2]
			y = minf(y, t.origin.y - absf(t.basis.x.y) * s.x * 0.5 - absf(t.basis.z.y) * s.z * 0.5)
	return y


## Мягкие тени там, куда не заглядывает небо: у земли, под свесом крыши и снизу. Лежат в альфе цвета, как у остальных моделей.
static func _nook(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, eave: float) -> void:
	for i in v.size():
		var k := 1.0
		if n[i].y < -0.5:
			k = 0.45
		elif absf(n[i].y) < 0.6:
			k = lerpf(0.60, 1.0, smoothstep(-0.05, 0.85, v[i].y)) * lerpf(1.0, 0.55, smoothstep(eave - 0.75, eave + 0.05, v[i].y) if v[i].y < eave + 0.6 else 0.0)
		c[i].a *= k


## Стены дома поясами: у земли и под крышей темнее, середина ровная.
static func _walls(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, y0: float, y1: float, w: float, d: float, col: Color, kind: float) -> void:
	var cuts := PackedFloat32Array([y0, y0 + 0.8, y1 - 0.8, y1] if y0 < 0.1 and y1 - y0 > 2.0 else [y0, y1 - 0.8, y1] if y1 - y0 > 1.2 else [y0, y1])
	for s in 4:
		var f := Basis(Vector3.UP, PI * 0.5 * s)
		var wide := w if s % 2 == 0 else d
		for i in cuts.size() - 1:
			_quad(v, n, c, uv, Transform3D(f, f.z * (d if s % 2 == 0 else w) * 0.5 + Vector3(0, (cuts[i] + cuts[i + 1]) * 0.5, 0)), wide, cuts[i + 1] - cuts[i], col, (19.0 if s % 2 == 1 and kind == 12.0 else kind) + DULL)


## Сруб издали: венец - выпуклая полоса из трёх граней со светлыми торцами по углам, фронтоны - такими же полосами.
static func _crowns(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, h: float, w: float, d: float, rise: float) -> void:
	var rows := roundi(h / 0.30)
	var rh := h / rows
	for s in 4:
		var f := Basis(Vector3.UP, PI * 0.5 * s)
		var long := (w if s % 2 == 0 else d) + 0.44
		var out := (d if s % 2 == 0 else w) * 0.5
		for i in rows:
			var at := Transform3D(f, f.z * out + Vector3(0, (i + 0.5) * rh, 0))
			_crown(v, n, c, uv, at, long, rh, s * 31 + i)
			for e: float in [-1.0, 1.0]:
				_quad(v, n, c, uv, at * Transform3D(Basis(Vector3.UP, e * PI * 0.5), Vector3(e * long * 0.5, 0, 0)), 0.27, rh * 0.94, Color("ecc68c"), 0.0)
		if s % 2 == 0:
			var y := 0.0
			while y < rise - 0.2:
				_crown(v, n, c, uv, Transform3D(f, f.z * out + Vector3(0, h + y + 0.15, 0)), maxf(0.3, (w + 0.1) * (1.0 - (y + 0.15) / rise)), 0.30, s * 17 + int(y * 10.0))
				y += 0.30


static func _crown(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, t: Transform3D, long: float, h: float, no: int) -> void:
	var col := Color("b0713f") * (0.93 + 0.14 * float(absi(hash(no)) % 100) / 100.0)
	var cut := [[-0.5, 0.0, -0.85, 0.5], [-0.27, 0.15, -0.35, 1.0], [0.27, 0.15, 0.40, 1.0], [0.5, 0.0, 0.85, 0.6]]
	for i in 3:
		for p: Vector2i in [Vector2i(-1, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(1, 1)]:
			var q: Array = cut[i + p.y]
			v.append(t * Vector3(p.x * long * 0.5, float(q[0]) * h, float(q[1])))
			n.append(t.basis * Vector3(0, q[2], sqrt(1.0 - float(q[2]) * float(q[2]))))
			c.append(Color(col.r, col.g, col.b, q[3]))
			uv.append(Vector2.ZERO)


## Простая модель для дальних домов: стены коробками, крыша двумя скатами, окна тёмными пятнами.
## bare_ - самая простая, для домов за десятки метров: ровная кровля, ровные стены, без ставней и реек.
static func shell(key: String, list: Array, bare_ := false) -> ArrayMesh:
	if Publics.is_key(key):
		return Publics.shell(list, bare_)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var s := size_of(key)
	for q: Array in list:
		if q[0] in ["tiles", "thatch", "shingle", "hide", "sailcloth"] and (q[2] as Vector3).x * (q[2] as Vector3).z > 0.8:
			if not bare_ and Build.PATCH.has(q[0]) and not (q[3] as Dictionary).has("trim") and G.has_mesh("p_shake_r"):
				var pm := "%s_r" % Build.PATCH[q[0]][0]
				var dye := _dye(q[3].paint, G.mesh(pm), pm) if q[3].has("paint") else Color.WHITE
				for x: Transform3D in (Build.clad(q[0], q[1], q[2], q[3]) + [[], []])[1]:
					_add(v, n, c, uv, G.mesh(pm), x, x.basis, dye)
				_soffit(v, n, c, uv, q)
				continue
			var m: Mesh = G.mesh(Build.far_mesh(q[0], Items.get_def(q[0]).part.mesh))
			_add(v, n, c, uv, m, (q[1] as Transform3D) * Transform3D(Basis.from_scale(q[2]), Vector3.ZERO), (q[1] as Transform3D).basis, _dye(q[3].paint, m, q[0]) if q[3].has("paint") else Color.WHITE)
		elif q[0] in ["window", "door"]:
			if bare_:
				var side := float((q[3] as Dictionary).get("out", 1))
				var win: bool = q[0] == "window"
				_quad(v, n, c, uv, (q[1] as Transform3D) * Transform3D(Basis(Vector3.UP, 0.0 if side >= 0.0 else PI), Vector3(0, 0, (1.0 if side >= 0.0 else -1.0) * 0.21)), (q[2] as Vector3).x * 1.1, (q[2] as Vector3).y * 1.05, Sashes.GLASS.lightened(0.14) if win else Color(str((q[3] as Dictionary).get("leaf", "cc864a"))), 0.0)
			else:
				_pane(v, n, c, uv, q, true)
		elif (q[3] as Dictionary).has("step"):
			_quad(v, n, c, uv, (q[1] as Transform3D) * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -(q[2] as Vector3).z * 0.5)), (q[2] as Vector3).x, (q[2] as Vector3).y, HouseBuild._shade("brick_" + str(q[3].get("skin", "red")), ""), Trims.FLAT)
		elif str((q[3] as Dictionary).get("trim", "")).get_slice(":", 0) in ["column", "post"] and not bare_:
			_box(v, n, c, uv, q[1], (q[2] as Vector3) * Vector3(1.0, 0.75, 0.75), Color(str(q[3].get("paint", "b98a58"))), 0.0)
		elif str((q[3] as Dictionary).get("trim", "")).begins_with("rail_") and not bare_:
			for up: float in [0.44, -0.36]:
				_box(v, n, c, uv, (q[1] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, up, 0)), Vector3((q[2] as Vector3).x, 0.08, 0.10), Color(str(q[3].get("paint", "e4d8c0"))), 0.0)
			for e: float in [0.0, PI]:
				_quad(v, n, c, uv, (q[1] as Transform3D) * Transform3D(Basis(Vector3.UP, e), Vector3.ZERO), (q[2] as Vector3).x, 0.10, Color(str(q[3].get("paint", "e4d8c0"))), 0.0)
		elif q[0] == "plank" and (q[2] as Vector3).z > 0.9 and (q[2] as Vector3).x > 1.8 and absf((q[1] as Transform3D).basis.y.y) > 0.95 and (q[3] as Dictionary).has("deck"):
			_box(v, n, c, uv, q[1], q[2], Color("b98350"), 0.0)
		elif (q[3] as Dictionary).has("frame") and not bare_:
			# Фахверк издали: одна грань наружу.
			var k: int = q[3].frame
			_quad(v, n, c, uv, (q[1] as Transform3D) * Transform3D(Basis(Vector3.UP, 0.0 if k > 0 else PI), Vector3(0, 0, k * (q[2] as Vector3).z * 0.5)), (q[2] as Vector3).x, (q[2] as Vector3).y, Color(str(q[3].paint)), 0.0)
		elif (q[3] as Dictionary).has("belt") and not bare_:
			_quad(v, n, c, uv, (q[1] as Transform3D) * Transform3D(Basis(Vector3.UP, 0.0 if int(q[3].belt) > 0 else PI), Vector3(0, 0, int(q[3].belt) * 0.12)), (q[2] as Vector3).x, (q[2] as Vector3).y, PALE, 0.0)
		elif (q[3] as Dictionary).has("quoin") and not bare_:
			for e in 2:
				_quad(v, n, c, uv, (q[1] as Transform3D) * Transform3D(Basis(Vector3.UP, e * PI * 0.5), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(-0.06 if e == 0 else 0.06, 0, 0.20)), 0.52, (q[2] as Vector3).y, PALE, 0.0)
	if Houses.has(key):
		_volumes(v, n, c, uv, Houses.blocks(key), bare_)
	elif key[0] == "s":
		var p: Array = STONE[int(key.right(1))]
		var w: float = p[0]
		_walls(v, n, c, uv, 0.0, 2.8, w - 0.05, DEPTH - 0.05, Color("dcd4c8"), 28.0)
		var h := 2.8 * (int(p[1]) - 1)
		var wall := Color(Port.FACADE[p[2]])
		_walls(v, n, c, uv, 2.8, 2.8 + h, w - 0.05, DEPTH - 0.05, wall, 30.0)
		_roof_ends(v, n, c, uv, w, DEPTH - 0.1, 2.8 + h, w * 0.36, wall, 30.0)
	elif not style_of(key) in ["tent", "stilt"]:
		var wood := style_of(key) == "wood"
		var col: Color = {"wood": Color("a86d40"), "stone": Color("b9b1a4"), "adobe": Color("d0a46c")}.get(style_of(key), Color("a86d40"))
		var k := 12.0 if wood else 28.0 if style_of(key) == "stone" else 30.0
		var w: float = 6.0 if key.ends_with("3") else [4.6, 5.2, 5.8][int(key.right(1)) % 3]
		var d := 4.6 if key.ends_with("3") else 4.2
		var wall_: String = "log" if wood else "block" if style_of(key) == "stone" else "adobe"
		var h := 2.52 if wall_ == "block" else 2.4
		if key.ends_with("3"):
			h += Blueprint.storey(wall_, h)
		h += 0.12 if wood else 0.0
		if wood and not bare_:
			_crowns(v, n, c, uv, h, w, d, w * 0.42)
		else:
			_walls(v, n, c, uv, 0.0, h, w + 0.1, d + 0.1, col, k)
			_roof_ends(v, n, c, uv, w, d, h, w * 0.42, col, k)
	else:
		for q: Array in list:
			if q[0] in ["log", "beam", "plank", "bamboo"] and (q[2] as Vector3).x > 1.6:
				_box(v, n, c, uv, q[1], q[2], Color("a97b4c"), 12.0)
	_nook(v, n, c, _eave(list))
	return _done(v, n, c, uv, true)


## Подшивка под куском кровли: у простой черепицы нарисованы только верх и торцы, и со свеса снизу было видно небо сквозь голую лесенку.
static func _soffit(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, q: Array) -> void:
	var t: Transform3D = q[1]
	var s: Vector3 = q[2]
	var e := 1.0 if t.basis.y.y >= 0.0 else -1.0
	_quad(v, n, c, uv, t * Transform3D(Basis(Vector3.RIGHT * e, Vector3.BACK, Vector3.DOWN * e), Vector3(0, e * (s.y * 0.5 - 0.02), 0)), s.x, s.z, Color("a9774a"), 0.0)


## Стены и фронтоны дома из каталога по его объёмам.
static func _volumes(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, blocks: Array, bare_: bool) -> void:
	for b: Array in blocks:
		var r: Rect2 = b[0]
		var from := v.size()
		var w := r.size.x
		var d := r.size.y
		if b[7] == "log" and not bare_:
			_crowns(v, n, c, uv, float(b[2]) - float(b[1]), w, d, 0.0)
		else:
			_walls(v, n, c, uv, 0.0, float(b[2]) - float(b[1]), w - 0.04, d - 0.04, b[3], b[4])
		if float(b[5]) > 0.0:
			var high := float(b[2]) - float(b[1])
			if b[6] == "z":
				var at := v.size()
				var back: float = b[9] if b.size() > 9 else 0.0  # за ступенчатым щипцом крыша начинается не сразу
				_roof_ends(v, n, c, uv, w - 0.04, d - 0.04 - back, high, b[5], b[3], b[4])
				for i in range(at, v.size()):
					v[i].z += back * 0.5
			else:
				var at := v.size()
				if b.size() > 8 and b[8]:
					# Мансарда: крутой низ и пологий верх.
					for e: float in [0.0, PI]:
						var t := Transform3D(Basis(Vector3.UP, e), Vector3.ZERO)
						var hw := d * 0.5 - 0.02
						var pts: Array[Vector2] = [Vector2(-hw, 0), Vector2(-hw + 0.8, float(b[5]) * 0.68), Vector2(0, b[5]), Vector2(hw - 0.8, float(b[5]) * 0.68), Vector2(hw, 0)]
						for i in range(1, 4):
							for p: Vector2 in [pts[0], pts[i], pts[i + 1]]:
								v.append(t * Vector3(p.x, high + p.y, w * 0.5 - 0.02))
								n.append(t.basis.z)
								c.append(b[3])
								uv.append(Vector2(float(b[4]) + DULL, 0))
				else:
					_roof_ends(v, n, c, uv, d - 0.04, w - 0.04, high, b[5], b[3], b[4])
				var turn := Basis(Vector3.UP, PI * 0.5)
				for i in range(at, v.size()):
					v[i] = turn * v[i]
					n[i] = turn * n[i]
		var o := Vector3(r.get_center().x, b[1], r.get_center().y)
		for i in range(from, v.size()):
			v[i] += o


## Остатки дома издалека: только крупные куски.
static func _heap(list: Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	for q: Array in list:
		var s: Vector3 = q[2]
		if q[0] in ["window", "door", "shutter"] or Items.get_def(q[0]).get("part", {}).get("fix", "") != "" or maxf(s.x, maxf(s.y, s.z)) < 0.75 or s.x * s.y * s.z < 0.05:
			continue
		var col: Color = {"ashlar": Color("c2b9ab"), "plaster": Color("ecdcc0"), "block": Color("b9b1a4"), "adobe": Color("d0a46c"), "brick": Color("c4643f"), "tiles": Color("d0643d"), "thatch": Color("dbb45a"), "shingle": Color("a57a4e")}.get(q[0], Color("a06a40"))
		var k: float = {"ashlar": 28.0, "block": 28.0, "brick": 28.0, "plaster": 30.0, "adobe": 30.0}.get(q[0], 12.0)
		_box(v, n, c, uv, q[1], s, Color(str(q[3].paint)) if (q[3] as Dictionary).has("paint") else col, k)
	_nook(v, n, c, 99.0)
	return _done(v, n, c, uv)


## Пустая сетка: треугольник без площади.
static func _nothing() -> ArrayMesh:
	return _done(PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]), PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP]), PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE]), PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]))


## split - дерево, камень и железо отдельно от кладки, черепицы и штукатурки: первых девять десятых, и рисует их built, у которого вершина
## вдвое дешевле. Краски раздаёт _painted.
static func _done(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, split := false) -> ArrayMesh:
	var m := ArrayMesh.new()
	if v.is_empty():
		return m
	if split and v.size() >= 600:
		return _parted(v, n, c, uv)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	if v.size() < 600 and not marked(uv):
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return m
	# Общие вершины соседних граней видеочип считает один раз, а мельче точки экрана грани он пропустит сам: улица без этого - 200 тысяч
	# треугольников одних домов.
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	st.index()
	return _laddered([st.commit_to_arrays()])


## Есть ли в сетке окна и двери двумя ступенями, см. _opening.
static func marked(uv: PackedVector2Array) -> bool:
	for q in uv:
		if q.y > 0.5:
			return true
	return false


static func _parted(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array) -> ArrayMesh:
	var all := []
	var plain: Array[bool] = []
	var easy := 0
	for q in uv:
		easy += int(int(q.x + 0.5) in G.PLAIN_KINDS)
	var whole := easy < 1200 and easy < v.size()  # делить не из-за чего: лишний вызов дороже
	for simple: bool in [true, false] if not whole else [false]:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		var v2 := PackedVector3Array()
		var n2 := PackedVector3Array()
		var c2 := PackedColorArray()
		var u2 := PackedVector2Array()
		for i in range(0, v.size(), 3):
			if whole or (int(uv[i].x + 0.5) in G.PLAIN_KINDS) == simple:
				for k in 3:
					v2.append(v[i + k])
					n2.append(n[i + k])
					c2.append(c[i + k])
					u2.append(uv[i + k])
		if v2.is_empty():
			continue
		a[Mesh.ARRAY_VERTEX] = v2
		a[Mesh.ARRAY_NORMAL] = n2
		a[Mesh.ARRAY_COLOR] = c2
		a[Mesh.ARRAY_TEX_UV] = u2
		var st := SurfaceTool.new()
		st.create_from_arrays(a)
		st.index()
		all.append(st.commit_to_arrays())
		plain.append(simple)
	var m := _laddered(all)
	G.note(m, "plain", plain)
	return m


## Раздать краски частям модели: в рабочем потоке, где её лепят, материалов не трогаем.
static func _painted(m: ArrayMesh) -> ArrayMesh:
	var plain: Variant = G.noted(m, "plain")
	if plain != null:
		for i in plain.size():
			m.surface_set_material(i, G.mat("lite"))
	return m


## Чем красить узел с этой сеткой: null - у частей краски свои.
static func _coat(m: Mesh) -> Material:
	return G.mat("bare:fine") if G.noted(m, "soil") != null else null if G.noted(m, "plain") != null else G.mat("lite")


static func _quad(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, t: Transform3D, w: float, h: float, col: Color, kind: float) -> void:
	for p: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		v.append(t * Vector3(p.x * w * 0.5, p.y * h * 0.5, 0))
		n.append(t.basis.z.normalized())
		c.append(col)
		uv.append(Vector2(kind, 0))


static func _box(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, t: Transform3D, s: Vector3, col: Color, kind: float) -> void:
	for f: Basis in [Basis.IDENTITY, Basis(Vector3.UP, PI), Basis(Vector3.UP, PI * 0.5), Basis(Vector3.UP, -PI * 0.5), Basis(Vector3.RIGHT, PI * 0.5), Basis(Vector3.RIGHT, -PI * 0.5)]:
		var z := f.z.abs()
		var x := f.x.abs()
		var y := f.y.abs()
		var side := absf(f.z.x) > 0.5
		_quad(v, n, c, uv, t * Transform3D(f, f.z * s.dot(z) * 0.5), s.dot(x), s.dot(y), col, 19.0 if side and kind == 12.0 else kind)


## Накладка на стену: коробка без задней грани, от z = 0 наружу.
static func _lid(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, t: Transform3D, s: Vector3, col: Color, kind: float) -> void:
	_quad(v, n, c, uv, t * Transform3D(Basis.IDENTITY, Vector3(0, 0, s.z)), s.x, s.y, col, kind)
	for i in 4:
		var f := Basis(Vector3.BACK, PI * 0.5 * i) * Basis(Vector3.RIGHT, PI * 0.5)  # грань смотрит вниз, вбок, вверх, вбок
		var wide := s.x if i % 2 == 0 else s.y
		var out := s.y * 0.5 if i % 2 == 0 else s.x * 0.5
		_quad(v, n, c, uv, t * Transform3D(f, f.z * out + Vector3(0, 0, s.z * 0.5)), wide, s.z, col, kind)


## Треугольники фронтонов.
static func _roof_ends(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, w: float, d: float, y: float, rise: float, col: Color, kind: float) -> void:
	for s: float in [-1.0, 1.0]:
		var a := Vector3(-w * 0.5, y, s * d * 0.5)
		var b := Vector3(w * 0.5, y, s * d * 0.5)
		var t := Vector3(0, y + rise, s * d * 0.5)
		for p: Vector3 in ([a, t, b] if s > 0.0 else [b, t, a]):
			v.append(p)
			n.append(Vector3(0, 0, s))
			c.append(col)
			uv.append(Vector2(kind + DULL, 0))


## Точки сетки. Каждый раз спрашивать у видеочипа долго.
static func _lists(m: Mesh) -> Array:
	var a: Variant = G.peek(_arrays, m)
	if a != null:
		return a
	Laps.asked(&"точки сетки")
	return G.keep(_arrays, m, m.surface_get_arrays(0))


static func _add(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, m: Mesh, t: Transform3D, turn: Basis, tint: Color) -> void:
	var a := _lists(m)
	var mv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var mn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var mc: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] else PackedColorArray()
	var mu: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] else PackedVector2Array()
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] else PackedInt32Array(range(mv.size()))
	# Волокна вдоль x детали: куда смотрит эта ось в доме.
	var ax := turn.x.abs()
	var ay := turn.y.abs()
	var along := 12.0 if ax.x > 0.7 else 18.0 if ax.y > 0.7 else 19.0
	var up := 12.0 if ay.x > 0.7 else 18.0 if ay.y > 0.7 else 19.0
	var inv := t.basis.inverse().transposed()
	for i in idx:
		v.append(t * mv[i])
		n.append((inv * mn[i]).normalized())
		c.append((mc[i] if i < mc.size() else Color.WHITE) * tint)
		var k := mu[i].x if i < mu.size() else 0.0
		k = along if k in [12.0, 17.0, 20.0] else up if k == 18.0 else k
		uv.append(Vector2(k, 0))


static func model(key: String) -> Array:
	var had: Variant = G.peek(_mesh, key)
	if had == null:
		var got: Variant = Baked.take(_pack_of(key), key)
		if got == null:
			var list := pieces(key)
			got = [_make(key, list), Cover.of(list)]
		for m: ArrayMesh in got[0]:
			_painted(m)
		G.keep(_leaves, key, got[1])
		had = G.keep(_mesh, key, got[0])
	return had


## Вылеплена ли модель.
static func cooked(key: String) -> bool:
	return G.peek(_mesh, key) != null


## В какой связке лежит модель, испечённая при сборке, см. Baked. Стройки и развалины не пекут: их лепят из целого дома.
static func _pack_of(key: String) -> String:
	return "" if Ruins.stage(key) >= 0 else "model/p" + key.substr(1).get_slice(".", 0) if Publics.is_key(key) else "model/h" + Houses.id_of(key) if Houses.has(key) else ""


static func _cover(key: String) -> ArrayOccluder3D:
	if not _covers.has(key):
		_covers[key] = Cover.form(G.peek(_leaves, key)) if G.peek(_leaves, key) != null else null
	return _covers[key]


## Силуэт модели для снимка теней: одни точки, сросшиеся, со ступенями. Кладка и рамы в тени не видны, а граней у них больше половины.
static func _husk(m: Mesh) -> ArrayMesh:
	Laps.asked(&"силуэт дома")
	var v := m.get_faces()
	if v.is_empty():
		return ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	st.generate_normals()
	st.index()
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	return Shaped.steps(im)


## [подробная, простая, окна, дальняя, тень]. Развалины и стройки: огней в окнах нет, издалека - те же детали коробками.
static func _make(key: String, list: Array) -> Array:
	var out := _sides(key, list)
	out.append(_husk(out[1]) if Ruins.stage(key) != 0 else model(Ruins.plain(key))[4])
	return out


static func _sides(key: String, list: Array) -> Array:
	var n := Ruins.stage(key)
	if n == 0:
		return [model(Ruins.plain(key))[0], model(Ruins.plain(key))[1], _nothing(), model(Ruins.plain(key))[3]]
	# Обстановки и бочек внутри снаружи не видно.
	list = list.filter(func(q: Array) -> bool: return q[0] != "barrel") if n < 0 else list
	return [bake(list, false, _foot(key) if (key[0] != "s" or Houses.has(key)) and not bare(key) and not Publics.is_key(key) else Vector2.ZERO, true, true), shell(key, list), bake(list, true), shell(key, list, true)] if n < 0 else [bake(list), _heap(list), _nothing(), _heap(list)]


static var _unbaked: Dictionary = {}  # готовое есть в перечне, но не прочлось
static var _cooking := ""  # какую модель сейчас лепит рабочий поток


## Рабочий поток долепил: можно следующую.
static func cook_over() -> void:
	_cooking = ""


## Готова ли модель; нет - лепим её в рабочем потоке, по одной за раз: в главном это рывок на два-три кадра.
static var _drafts: Dictionary = {}  # вид дома -> начерченные детали, пока из них не слепили модель


static func cook(key: String) -> bool:
	if cooked(key):
		return true
	if _cooking != "":
		return false
	var whole := Ruins.plain(key)
	var baked := Baked.find(_pack_of(key), key) if not _unbaked.has(key) else []
	if not baked.is_empty():
		_cooking = key
		G.job(func() -> void:
			var got: Variant = Baked.read(_pack_of(key), baked, key)
			(func() -> void:
				if got == null:
					_unbaked[key] = true  # не прочлось - слепим сами, как без готового
					_cooking = ""
					return
				for m: ArrayMesh in got[0]:
					_painted(m)
				G.keep(_leaves, key, got[1])
				G.keep(_mesh, key, got[0])
				_cooking = "").call_deferred())
		return false
	if Publics.is_key(whole) and not Publics.ready(whole):
		return false
	if Ruins.stage(key) == 0:
		if cook(whole):
			model(key)
		return cooked(key)
	# Чертёж дома на сотни деталей считает рабочий поток: в кадре каждый новый вид дома стоил рывка.
	if not _drafts.has(key):
		_cooking = key
		G.job(func() -> void:
			var list := pieces(whole)
			(func() -> void:
				_drafts[key] = {"list": list, "all": list + ([["ashlar"], ["block"], ["adobe"], ["log"], ["beam"]] if key != whole else []), "at": 0}
				_cooking = "").call_deferred(), false, Vector3.INF, false)
		return false
	if not _ready_part(_drafts[key], 1200):
		return false
	var plain: Array = _drafts[key].list
	_drafts.erase(key)
	_cooking = key
	G.job(func() -> void:
		var list := plain if key == whole else Ruins.make(key)
		var made := _make(key, list)
		var leaves := Cover.of(list)
		(func() -> void:
			for m: ArrayMesh in made:
				_painted(m)
			G.keep(_leaves, key, leaves)
			G.keep(_mesh, key, made)
			if key != whole:
				G.keep(Ruins._kept, key, list)
			_cooking = "").call_deferred())
	return false


## Известны ли числа всех деталей списка; нет - узнаём по две-три за раз.
static func _ready_for(list: Array) -> bool:
	return _ready_part({"all": list, "at": 0}, 1000000)


static func _ready_part(draft: Dictionary, us: int) -> bool:
	var got := 0
	var until := Time.get_ticks_usec() + us  # дом на сотни деталей: проверяем частями, с того места, где остановились
	var list: Array = draft.all
	for k: String in ["p_awn0", "p_awn1", "p_awn2", "p_arc", "p_shake_l", "p_shake_brown_l", "p_tile_l", "p_curb_l", "p_shake_r", "p_shake_brown_r", "p_tile_r", "p_block_mid", "p_adobe_mid", "p_brick_mid"]:
		got += int(_prime(G.mesh(k), k)) if G.has_mesh(k) else 0
	if got > 0:
		return false
	while int(draft.at) < list.size():
		if Time.get_ticks_usec() > until:
			return false
		var q: Array = list[draft.at]
		draft.at = int(draft.at) + 1
		if q.size() > 3 and (q[3] as Dictionary).has("room"):
			continue  # обстановку снаружи не видно
		if q.size() > 3 and q[3].has("shop"):
			var board: String = Build.clad(q[0], q[1], q[2], q[3])[0]
			got += int(_prime(G.mesh(board), board))
			continue
		var own := "" if q.size() < 4 else str(q[3].get("trim", Trims.face(q[3].skin) if q[3].has("skin") else ""))
		if own != "":
			var name := Trims.ready(own)
			got += int(_prime(G.mesh(name), name)) + int(_prime(G.mesh(name + "_far"), name + "_far"))
		var d: Dictionary = Items.get_def(q[0])
		if d.has("part"):
			got += int(_prime(G.mesh(Build.far_mesh(q[0], d.part.mesh)), d.part.mesh)) + int(_prime(G.mesh(Build.far_mesh(q[0], d.part.mesh)), q[0]))
			if got > 2:
				return false
	return true


## Числа готовой сетки спрашиваем у видеочипа один раз: это долго и можно только в главном потоке.
static func _prime(m: Mesh, key: String) -> bool:
	if m == null or G.peek(_arrays, m) != null and G.peek(_mean, key) != null:
		return false
	Paint.learn(key, _lists(m)[Mesh.ARRAY_COLOR], m)
	G.keep(_mean, key, G.peek(Paint._avg, key))
	return true


static var _cold: Array = []  # чего ещё не спросили: [сетка, имя] или ["", тело для толпы]
static var _warm := false


## Какая часть сеток уже забрана у видеосервера.
static func warmed() -> float:
	return 0.0 if not _warm else 1.0 - float(_cold.size()) / maxf(1.0, _cold_all)


static var _cold_all := 1.0


## Спросить числа всех строительных сеток и простых тел для толпы на экране загрузки: видеочип отвечает не сразу, и в игре это был рывок на каждую. Правда - спросили все.
static func warm(us: int) -> bool:
	if not _warm:
		_warm = true
		Fx.cloud()
		for id: String in Items.all:
			var d: Dictionary = Items.all[id]
			if not d.has("part"):
				continue
			var m: String = d.part.mesh
			var far := Build.far_mesh(id, m)
			_cold.append_array([[far, m], [far, id], [far, far], [m, m], ["~", far]])
			for i in int(d.part.get("vary", 0)):
				_cold.append_array([[m + str(i), m + str(i)], ["~", Build.far_mesh(id, m + str(i))]])
			if d.part.has("alt"):
				_cold.append_array([[d.part.alt, d.part.alt], ["~", Build.far_mesh(id, d.part.alt)]])
		for b: String in ["man0", "man1", "man2", "woman0", "woman1", "smith", "sailor", "captain", "guard", "boy", "girl"]:
			_cold.append(["", b])
		for n: String in G._models:
			if n.begins_with("a_") and (n.ends_with("_body") or n.ends_with("_wing") or n.begins_with("a_fish_") or n == "a_shark"):
				_cold.append(["^", n])
		for n: String in G._people:
			if n.begins_with("a_") and n.ends_with("_far"):
				_cold.append(["*", n.trim_prefix("a_").trim_suffix("_far")])
		for k: String in G.meta.animals:
			_cold.append(["|", k])
		for k: String in Build.PEEL + ["p_awn0", "p_awn1", "p_awn2", "p_arc", "p_course", "p_cobble", "p_boards", "p_belt", "p_quoin", "p_plank2", "p_block_mid", "p_adobe_mid", "p_brick_mid"]:
			for e: String in ["", "0", "1", "_l", "_r"]:
				_cold.append([k + e, k + e])
		_cold_all = _cold.size()
	var until := Time.get_ticks_usec() + us
	while not _cold.is_empty():
		if Time.get_ticks_usec() > until:
			return false
		var q: Array = _cold.pop_back()
		if q[0] == "~":
			if G.has_mesh(q[1]):
				Build._husk(G.mesh(q[1]))  # силуэт для сеток тени
			continue
		if q[0] == "^":
			Coarse.mesh(q[1], Flock.NEAR)
			Coarse.mesh(q[1], Flock.FAR)
			continue
		if q[0] == "|":
			Creature.trunk(q[1])  # куда входит вертел: первая же туша на огне стоила главному потоку кадра
			continue
		if q[0] == "*":
			Creature.hide_of(q[1])
			continue
		if q[0] == "" and not G._people.has(q[1] + "_far"):
			continue
		if q[0] == "":
			Figures.body_mesh(q[1])
			Figures.body_mesh(q[1], true)
			Figures.poses()
		elif G.has_mesh(q[0]):
			_prime(G.mesh(q[0]), q[1])
	return Sight.warm(until)


static func _dye(paint: Variant, m: Mesh, key: String) -> Color:
	if str(paint) == "":
		return Color.WHITE
	if G.peek(_mean, key) == null:
		_prime(m, key)
	var c := Color(str(paint))
	var g: Vector3 = G.peek(_mean, key)
	return Color(clampf(c.r / maxf(g.x, 0.12), 0.05, 4.0), clampf(c.g / maxf(g.y, 0.12), 0.05, 4.0), clampf(c.b / maxf(g.z, 0.12), 0.05, 4.0))


## Все ли дома этого места вылеплены.
static func _cooked(t: Town) -> bool:
	for l: Array in t.v.get("lots", []):
		if int(l[6]) == 1 and not cook(l[4]):
			return false
	return true


# --- где стоят


static func xf(l: Array) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, l[3]), Vector3(l[0], _seat(l) if bare(l[4]) else float(l[1]), l[2]))


## Чум и дом на сваях стоят прямо на земле: ни цоколя, ни плиты под ними нет.
static func bare(key: String) -> bool:
	return key[0] != "s" and style_of(key) in ["tent", "stilt", "pile", "longpile"]


## Высота такого дома: середина по его следу, чум - чуть глубже, чтобы полог доставал до земли и ниже по склону.
static func _seat(l: Array) -> float:
	var tent := style_of(l[4]) == "tent"
	var reach := 1.6 if tent else 2.1
	var turn := Basis(Vector3.UP, l[3])
	var sum := 0.0
	var low := 1e9
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(0, 0), Vector2(-1, 1), Vector2(1, 1)]:
		var o := turn * Vector3(q.x * reach, 0, q.y * reach)
		var h := G.world.height(float(l[0]) + o.x, float(l[2]) + o.z)
		sum += h * 0.2
		low = minf(low, h)
	return lerpf(low, sum, 0.6) - 0.02 if tent else sum + 0.05


## Сколько домов у этого места должно стоять сейчас.
static func want(v: Dictionary) -> int:
	var h := absi(hash(str(v.id) + "size")) % 100
	if v.get("dead", false) or v.has("empty") and v.has("lots"):
		return 0
	if v.has("hist"):
		return Layout.want(v)
	if v.get("city", false):
		return 80 + h * 32 / 100
	if v.get("town", false):
		return 24 + h * 22 / 100
	var n := (v.done as Array).size()
	return 0 if n < 4 else mini(2 + n / 4, 5) if v.get("wild", false) or int(v.pop) < 4 else mini(3 + n / 2, 8 + h / 8)


## Разметка улиц: ряды домов лицом друг к другу, между ними улица, раз в несколько домов - переулок. Считается в потоке.
## used - что уже занято: [x, z, радиус].
static func plan(v: Dictionary, n: int, used: Array, f: Transform3D, port: bool, half: float) -> Array:
	var out := []
	var rnd := RandomNumberGenerator.new()
	rnd.seed = hash(str(v.id) + "lots")
	var c := Vector2((v.fire as Vector3).x, (v.fire as Vector3).z)
	var rows: Array = []  # [z, лицом к морю]
	if port:
		var z := Port.DEEP + 3.7
		while z < 190.0:
			rows.append([z, true])
			rows.append([z + 8.6, false])
			z += 8.6 + DEPTH + 6.8
	else:
		var z := 6.4
		while z < 100.0:
			rows.append([z, true])
			rows.append([-z, false])
			rows.append([z + 8.6, false])
			rows.append([-z - 8.6, true])
			z += 8.6 + DEPTH + 6.8
	var style: String = v.style
	var spots: Array = []
	for r: Array in rows:
		var x := -half + rnd.randf() * 3.0
		var k := 0
		var lane := 3 + rnd.randi() % 3
		while x < half:
			var w := 7.2
			var at := f * Vector3(x + w * 0.5, 0, float(r[0]) + rnd.randf_range(-0.35, 0.35))
			var face := f.basis.get_euler().y + (0.0 if r[1] else PI)
			spots.append([at, face, w])
			x += w + 0.7
			k += 1
			if k >= lane:
				k = 0
				lane = 3 + rnd.randi() % 4
				x += 4.4
	# От середины города к краям.
	var mid := (f * Vector3(0, 0, 24.0 if port else 0.0))
	spots.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).distance_squared_to(mid) < (b[0] as Vector3).distance_squared_to(mid))
	var w := G.world
	for s: Array in spots:
		if out.size() >= n:
			break
		var at: Vector3 = s[0]
		var p := Vector2(at.x, at.z)
		# Площадь у огня и главная улица через весь город остаются свободными.
		if p.distance_to(c) < 12.5 or n > 20 and absf((f.affine_inverse() * at).x) < 6.6:
			continue
		var bad := false
		for u: Array in used:
			if p.distance_to(Vector2(u[0], u[1])) < float(u[2]):
				bad = true
				break
		if bad:
			continue
		var turn := Basis(Vector3.UP, s[1])
		var lo := 1e9
		var hi := -1e9
		for dx: float in [-3.6, 0.0, 3.6]:
			for dz: float in [-4.2, 0.0, 3.0]:
				var q := at + turn * Vector3(dx, 0, dz)
				var h := w.height(q.x, q.z)
				if w.water_level(q.x, q.z) > h - 0.5:
					bad = true
				lo = minf(lo, h)
				hi = maxf(hi, h)
		if bad or hi - lo > 3.6:
			continue
		out.append([snappedf(at.x, 0.01), snappedf(hi + 0.10, 0.01), snappedf(at.z, 0.01), snappedf(s[1] + rnd.randf_range(-0.03, 0.03), 0.001), "l%s%d" % [style, [0, 1, 2, 3, 1, 3][rnd.randi() % 6] if n > 20 else rnd.randi() % 3], snappedf(hi - lo + 0.7, 0.1), 0])
	return out


## Участок под постройку вместе с крыльцом и свесами.
static func room_of(key: String) -> Vector2:
	if key[0] == "p":
		return Publics.plot(key)
	key = Ruins.plain(key)
	if Houses.has(key):
		return Houses.lot(Houses.id_of(key))
	return size_of(key) + (Vector2(0.7, 2.2) if key[0] == "s" else Vector2(1.6, 2.4))


## На сколько дом стоит глубже середины своего участка: впереди крыльцо или веранда.
static func fore_of(key: String) -> float:
	key = Ruins.plain(key)
	return Houses.fore(Houses.id_of(key)) * 0.5 if Houses.has(key) else 0.0


## Каким будет дом номер i. before - ключи уже стоящих соседей.
static func choose(job: Dictionary, i: int, before: Array) -> String:
	if job.style != "tent":
		return Houses.pick({"id": job.id, "style": job.style}, int(job.tier), i, before.slice(-3), job.has("shore"))
	var r := absi(hash([job.id, i, "kind"]))
	return "l%s%d" % [job.style, [0, 1, 2, 3, 1, 3][r % 6] if int(job.tier) > 1 else r % 3]


## Что нужно знать о месте потоку, который его размечает.
func _job(v: Dictionary) -> Dictionary:
	v.hist = 1
	var t := Layout.tier(v)
	var had: Array = v.get("lots", [])
	var job := {"id": v.id, "style": v.style, "fire": v.fire, "a0": v.a0, "tier": t, "links": Layout.links(v) if not v.has("streets") else [], "streets": v.get("streets", []), "ways": v.get("ways", []), "have": had.duplicate(true), "used": _used(v)}
	job.homes = maxi(0, Layout.want(v) - had.filter(func(l: Array) -> bool: return (l[4] as String)[0] != "p").size())
	job.asked = Layout.want(v)
	job.civic = Layout.civic(job)
	for l: Array in had:
		for q: Array in job.civic:
			if (l[4] as String)[0] == "p" and Publics.kind(l[4]) == Publics.kind(Publics.key_of(q[0], v.style)):
				job.civic.erase(q)
				break
	if G.folk._shore(v):
		job.along = float(v.shore[2]) + PI * 0.5  # деревня тянется вдоль воды
		if not v.has("port"):
			job.shore = v.shore
			job.yard = G.folk._yard(v)
			job.p = v.p
	return job


## Размечаем то, до чего игрок ещё не дошёл.
static func _drawn(job: Dictionary) -> Dictionary:
	if int(job.tier) > 1 and job.has("shore"):
		var s := Port.scout(job)
		for g: Dictionary in ([s] + (s.wings as Array)) if s.has("f") else []:
			# Берег под будущую набережную не застраивают.
			var x := -float(g.len) * 0.5
			while x < float(g.len) * 0.5 + 6.0:
				var o: Vector3 = (g.f as Transform3D) * Vector3(x, 0, Port.DEEP * 0.5)
				(job.used as Array).append([o.x, o.z, Port.DEEP * 0.5 + 4.6])
				x += 5.0
			(job.get_or_add("quay", []) as Array).append([g.f, g.len])
			if is_same(g, s) and int(job.tier) == 3:
				job.sea = G.flat((g.f as Transform3D) * Vector3(0, 0, Port.DEEP + 3.0))
	return Layout.plan(job, job.homes, job.civic, room_of, func(i: int, before: Array) -> String: return choose(job, i, before))


## Разметка готова: первая - место стоит таким, каким жило до игрока, дальше участки ждут артель.
func _settled(v: Dictionary, job: Dictionary, got: Dictionary) -> void:
	var first := not v.has("streets")
	if first == (job.streets as Array).is_empty():
		v.streets = got.streets
		v.ways = got.ways
		if first:
			v.acres = got.acres
		var all: Array = v.get_or_add("lots", [])
		for l: Array in got.lots:
			l[6] = 1 if first else 0
			all.append(l)
		if first and int(job.tier) > 1:
			v.town = true
			_age_stone(v)
			if not Fate.holds(v) and got.lots.size() > 8:
				for i in range(got.lots.size() - 1, -1, -1):
					if (got.lots[i][4] as String)[0] != "p":
						got.lots[i][4] = Ruins.with(got.lots[i][4], Ruins.SITE)
						break
	v.asked_lots = job.asked
	v.civic_t = job.tier
	if first and v.get("ready", false) and not v.has("empty"):
		Kin.found(v, Layout.souls(v))
	tread(v)
	var t: Town = towns.get(v.id)
	if t:
		_frame(t)
		G.flora.cleared(t.box)
		t.dirty = true


## Разметить место сразу: игрок оказался рядом раньше, чем успел поток.
func lay_out(v: Dictionary) -> void:
	if v.has("streets"):
		return
	var job := _job(v)
	_settled(v, job, _drawn(job))


var _marking: Dictionary = {}  # что сейчас размечает поток


## То же не в кадре: true - место размечено.
func lay_soon(v: Dictionary) -> bool:
	if v.has("streets"):
		return true
	if _marking.has(v.id):
		return false
	_marking[v.id] = true
	var job := _job(v)
	G.job(func() -> void:
		var got := _drawn(job)
		(func() -> void:
			_marking.erase(job.id)
			_settled(v, job, got)).call_deferred(), false, Vector3.INF, false)
	return false


## Нужна ли разметка: место новое, стало тесно или поднялось на ступень.
static func _due_plan(v: Dictionary) -> bool:
	return not v.has("streets") or Layout.want(v) > int(v.get("asked_lots", 0)) or Layout.tier(v) > int(v.get("civic_t", 0))


var _planning := {}


## Разметить в потоке, ничего пока не показывая.
func _ask(v: Dictionary) -> void:
	_planning[v.id] = true
	var job := _job(v)
	G.job(func() -> void:
		var got := _drawn(job)
		(func() -> void: _settled(v, job, got)).call_deferred(), false, Vector3.INF, false)


func _survey(v: Dictionary) -> void:
	var t: Town = towns[v.id]
	if v.has("hist"):
		if not v.has("streets"):
			var c := Vector2i(floori(v.p.x / Folk.CELL), floori(v.p.z / Folk.CELL))
			for i in 9 * Folk.PLOT.size():
				if not G.folk.ready_at(c + Vector2i(i % 3 - 1, i / 3 % 3 - 1), i / 9):
					return  # соседей ещё не знаем: куда вести дороги?
		t.busy = true
		var job := _job(v)
		G.job(func() -> void:
			var got := _drawn(job)
			(func() -> void:
				t.busy = false
				if towns.get(job.id) == t:
					_settled(v, job, got)).call_deferred(), false, Vector3.INF, false)
		return
	t.busy = true
	var used := _used(v)
	var port: bool = v.has("port")
	var f := G.arr_xf(v.port.xf) if port else Transform3D(Basis(Vector3.UP, float(v.a0)), v.fire)
	var n := want(v)
	var half := 66.0 if v.get("city", false) else 40.0 if v.get("town", false) else 26.0
	var had: int = (v.get("lots", []) as Array).size()
	var job := {"id": v.id, "style": v.style, "fire": v.fire}
	G.job(func() -> void:
		var got := plan(job, maxi(0, n - had), used, f, port, half)
		(func() -> void:
			t.busy = false
			if towns.get(job.id) != t:
				return  # пока размечали, место выгрузили
			v.asked_lots = n
			var all: Array = v.get_or_add("lots", [])
			var fresh := all.is_empty() or not G.folk._live.has(v.id)
			for l: Array in got:
				l[6] = 1 if fresh else 0
				all.append(l)
			if fresh:
				_age_stone(v)
				# Живой город всегда растёт: на окраине застаёшь начатые дома.
				if not Fate.holds(v) and got.size() > 8:
					for i in mini(3, got.size() / 8):
						got[-1 - i][4] = Ruins.with(got[-1 - i][4], Ruins.SITE)
			_frame(t)
			tread(v)
			G.flora.cleared(t.box)
			t.dirty = true).call_deferred(), false, Vector3.INF, false)


## Что уже занято: [x, z, радиус].
func _used(v: Dictionary) -> Array:
	var used := []
	for i in (v.plots as Array).size():
		var k: String = v.done[i] if i < (v.done as Array).size() else ""
		if k in ["pier", "wall", "port"] or Folk.FLEET.has(k):
			continue
		used.append([v.plots[i][0], v.plots[i][2], 10.5 if k in ["hall", "barrack", "tall", "tower3", "manor", "belfry", "store", "pub"] else 8.6])
	for l: Array in v.get("lots", []) if not v.has("hist") else []:
		used.append([l[0], l[2], 7.0])
	# Колокольне место держат с самого начала: потом его займут дома.
	if v.get("city", false) and not v.has("hist") and not (v.done as Array).has("belfry") and not v.has("church"):
		var at := G.folk._find_place(v, 4.4, true)
		if at != Vector3.INF:
			v.church = G.arr(at)
	if v.has("church"):
		used.append([v.church[0], v.church[2], 11.0])
	if v.has("fort"):
		used.append([v.fort[0], v.fort[2], 14.0])
	if (v.get("graves", {}) as Dictionary).has("p"):
		used.append([v.graves.p[0], v.graves.p[1], Graves.ROOM + 5.0])
	if v.has("prison"):
		used.append([v.prison[0][0], v.prison[0][2], 7.5])
	var y: Array = v.get("yard", [])
	if not y.is_empty():
		used.append([y[0], y[1], 10.0])
	if v.get("shore") != null and v.has("shore"):
		used.append([v.shore[0], v.shore[1], 7.0])
	var port: bool = v.has("port")
	for g: Array in v.port.get("wings", []) if port else []:
		var e := G.arr_xf(g[0])
		var x := -float(g[1]) * 0.5
		while x < float(g[1]) * 0.5 + 4.0:
			var o := e * Vector3(x, 0, Port.DEEP * 0.5)
			used.append([o.x, o.z, Port.DEEP * 0.5 + 4.6])
			x += 4.0
	return used


## Каменные дома идут от середины: доля камня зависит от возраста города, окраины остаются бревенчатыми.
func _age_stone(v: Dictionary) -> void:
	if not v.get("city", false) or v.has("hist"):  # новые города сразу складываются из домов каталога
		return
	var lots: Array = v.lots
	var part := 0.30 + 0.5 * float(absi(hash(str(v.id) + "age")) % 100) / 100.0
	if not v.has("masonry"):
		# Город сперва весь из брёвен и перекладывается в камень понемногу. У стародавних городов середина уже каменная.
		v.masonry = int(lots.size() * (minf(part, (G.sky.time - float(v.city_at)) * Ruins.RATE) if v.has("city_at") else part))
	for i in mini(int(v.masonry), lots.size()):
		if (lots[i][4] as String)[0] != "s" and not Publics.is_key(lots[i][4]) and int(lots[i][6]) != 2:
			lots[i][4] = "s%d" % (absi(hash([v.id, i])) % STONE.size())


## Дороги места: в брошенном они держатся неделю, потом зарастают.
func tread(v: Dictionary) -> void:
	if not v.has("empty") or G.sky.time - float(v.empty) < 7.0:
		if not v.has("empty") or not v.get("trod", false):
			lay(v)
		v.trod = true
	elif v.get("trod", true):
		v.trod = false
		v.erase("paved")
		Trails.lay(v.id, PackedFloat32Array(), AABB(v.fire - Vector3(80, 0, 80), Vector3(160, 1, 160)))


## Улицы: разбитая земля перед каждым рядом домов, главная улица, площадь у огня и дорожки к дверям. См. Trails.
func lay(v: Dictionary) -> void:
	if v.has("streets"):
		_pave(v)
		return
	var out := PackedFloat32Array()
	var town: bool = v.get("town", false) or v.get("city", false)
	var fire: Vector3 = v.fire
	var box := AABB(fire - Vector3(8, 0, 8), Vector3(16, 1, 16))
	var put := func(a: Vector3, b: Vector3, w: float) -> void:
		out.append_array([a.x, a.z, b.x, b.z, w])
	put.call(fire, fire, 7.5 if town else 4.6)
	for i in (v.plots as Array).size():
		var k: String = v.done[i] if i < (v.done as Array).size() else ""
		if k == "wall" or k == "" or Folk.FLEET.has(k):
			continue
		var at := G.vec(v.plots[i])
		if G.flat(at).distance_to(G.flat(fire)) > (75.0 if town else 48.0):
			continue
		box = box.expand(at)
		put.call(fire, at, 1.7 if town else 1.15)
	var lots: Array = v.get("lots", [])
	var f := G.arr_xf(v.port.xf) if v.has("port") else Transform3D(Basis(Vector3.UP, float(v.a0)), fire)
	var back := f.affine_inverse()
	var near := INF
	var far := -INF
	for l: Array in lots:
		var t := xf(l)
		var a := t * Vector3(-6.4, 0, -6.4)
		var b := t * Vector3(6.4, 0, -6.4)
		put.call(a, b, 2.5 if town else 1.5)
		put.call(t * Vector3(0, 0, -2.0), t * Vector3(0, 0, -6.4), 0.9)
		box = box.expand(a).expand(b)
		var z := (back * t.origin).z
		near = minf(near, z - 6.4)
		far = maxf(far, z + 6.4)
	if lots.size() > 20:
		if v.has("port"):
			near = minf(near, 4.0)
		put.call(f * Vector3(0, 0, near), f * Vector3(0, 0, far), 3.2)
		# От огня до главной улицы напрямик.
		var q := back * fire
		put.call(fire, f * Vector3(0, 0, clampf(q.z, near, far)), 2.2)
		box = box.expand(f * Vector3(0, 0, near)).expand(f * Vector3(0, 0, far))
	elif not lots.is_empty():
		for l: Array in lots:
			put.call(fire, xf(l) * Vector3(0, 0, -6.4), 1.2)
	Trails.lay(v.id, out, box.grow(6.0))


## Улицы места, размеченного по-новому: главные целиком, переулки - докуда застроены, дороги к соседям и дорожки к дверям.
func _pave(v: Dictionary) -> void:
	var out := PackedFloat32Array()
	var t := Layout.tier(v)
	var fire: Vector3 = v.fire
	out.append_array([fire.x, fire.z, fire.x, fire.z, [4.0, 5.0, 8.0, 10.0][t]])
	var boxes: Array[AABB] = [AABB(fire - Vector3(12, 0, 12), Vector3(24, 1, 24))]
	for i in (v.plots as Array).size():
		var k: String = v.done[i] if i < (v.done as Array).size() else ""
		if k in ["wall", "", "pier", "port", "wharf"] or Folk.FLEET.has(k):
			continue
		var at := G.vec(v.plots[i])
		if G.flat(at).distance_to(G.flat(fire)) < 62.0:
			out.append_array([fire.x, fire.z, at.x, at.z, 1.2])
			boxes[0] = boxes[0].expand(at)
	for q: Array in v.streets:
		var a: Array = q[0]
		var left := 1e9 if q[3] else float(q[2]) + 3.0
		if float(q[2]) < 1.0 and not q[3]:
			continue
		for i in range(0, a.size() - 3, 2):
			var b := Vector2(a[i], a[i + 1])
			var e := Vector2(a[i + 2], a[i + 3])
			out.append_array([b.x, b.y, e.x, e.y, float(q[1])])
			boxes[0] = boxes[0].expand(Vector3(e.x, fire.y, e.y))
			left -= b.distance_to(e)
			if left < 0.0:
				break
	for a: Array in v.get("ways", []):
		var box := AABB()
		for i in range(0, a.size() - 3, 2):
			out.append_array([a[i], a[i + 1], a[i + 2], a[i + 3], 1.4])
			var one := AABB(Vector3(a[i], fire.y, a[i + 1]), Vector3.ONE).expand(Vector3(a[i + 2], fire.y, a[i + 3]))
			box = one if i % 16 == 0 else box.merge(one)
			if i % 16 == 14 or i + 4 > a.size() - 2:
				boxes.append(box.grow(3.0))
	for l: Array in v.get("lots", []):
		var f := xf(l)
		var z := -room_of(l[4]).y * 0.5 - Layout.BACK[t] - 1.0
		var a := f * Vector3(0, 0, -1.0)
		var b := f * Vector3(0, 0, z)
		out.append_array([a.x, a.z, b.x, b.z, 0.8])
	Acres.dig(v, out, boxes)
	var key := hash(out)
	if int(v.get("paved", 0)) == key and G.world.road(fire.x, fire.z) > 0.1:
		return
	v.paved = key
	G.world.set_roads(2 + absi(hash(v.id)) % 1000000, out)
	for b in boxes:
		Trails.redraw(b.grow(6.0))


## Пока игрока не было, начатые участки достроили. Делаем это раньше, чем место станет видно.
func _sprout(v: Dictionary) -> void:
	if not v.has("hist") or not v.get("ready", false) or Fate.holds(v):
		return
	var left := int((G.sky.time - float(v.last)) * 1.6)
	for l: Array in v.get("lots", []):
		if left > 0 and int(l[6]) == 0:
			l[6] = 1
			left -= 1


func _frame(t: Town) -> void:
	var first := true
	t.box = AABB()
	for l: Array in t.v.get("lots", []):
		var b := AABB(Vector3(l[0] - 6.0, l[1] - 4.0, l[2] - 6.0), Vector3(12, 16, 12))
		t.box = b if first else t.box.merge(b)
		first = false
	for a: Array in t.v.get("acres", []):
		var r := Vector2(a[3], a[4]).length() * 0.5
		var b := AABB(Vector3(a[0] - r, t.v.p.y - 4.0, a[1] - r), Vector3(r * 2.0, 16, r * 2.0))
		t.box = b if first else t.box.merge(b)
		first = false


## Занятая домами земля в этой клетке леса: там ничего не растёт.
func floors(c: Vector3, r: float) -> Array:
	var out := []
	for id: String in towns:
		var t: Town = towns[id]
		if not t.box.grow(r).has_point(Vector3(c.x, t.box.position.y + 1.0, c.z)):
			continue
		for l: Array in t.v.get("lots", []):
			var far := r + (18.0 if (l[4] as String)[0] == "p" else 6.0)
			if absf(l[0] - c.x) < far and absf(l[2] - c.z) < far:
				var s := (Publics.plot(l[4]) - Vector2(1.8, 3.0) if Publics.is_key(l[4]) else size_of(l[4])) - (Vector2(2.2, 5.0) if Ruins.stage(l[4]) == 3 else Vector2.ZERO)  # в развалинах растёт у самых стен
				out.append([(xf(l) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -1.4))).affine_inverse(), s.x * 0.5 + 0.9, s.y * 0.5 + 2.4, l[1], true])
		for a: Array in t.v.get("acres", []):
			if int(a[5]) != 2 and Vector2(a[0], a[1]).distance_to(G.flat(c)) < r + Vector2(a[3], a[4]).length() * 0.5:
				out.append([Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], 0, a[1])).affine_inverse(), float(a[3]) * 0.5, float(a[4]) * 0.5, 0.0, true])
	return out


## Круги вырубки для дальнего леса: [x, z].
func glades(c: Vector3, r: float) -> Array:
	var out := []
	for q: Array in floors(c, r):
		var o := (q[0] as Transform3D).affine_inverse().origin
		if q[2] > 7.0:
			# Пашня большая: одного круга вырубки ей мало.
			var f := (q[0] as Transform3D).affine_inverse()
			for i in range(-int(q[1] / 6.0), int(q[1] / 6.0) + 1):
				for k in range(-int(q[2] / 6.0), int(q[2] / 6.0) + 1):
					var p := f * Vector3(i * 6.0, 0, k * 6.0)
					out.append(Vector2(p.x, p.z))
			continue
		out.append(Vector2(o.x, o.z))
	return out


# --- каждый кадр


var _at := ""  # чьи дома сейчас обходим
var _began := 0  # когда началась работа этого кадра
var _lazy := 1.0  # во сколько раз кадр длиннее обычного: на медленном телефоне кадров мало, и за каждый дома раскладывают больше


func tick(dt: float) -> void:
	_t -= dt
	_lazy = clampf(dt * 60.0, 1.0, 2.5)
	var me := G.player.global_position
	var began := Time.get_ticks_usec()
	_began = began
	# Засечки покрывают весь шаг без остатка: сумма частей обязана сходиться с целым.
	var lap := Laps.open()
	if _stood != Vector3.INF and _stood.distance_to(me) > maxf(3.0, dt * 15.0):
		_landed(me)
	_stood = me
	Laps.shut(&"люди: quarter, перенос", lap)
	lap = Laps.open()
	if towns.has(_at) and not (towns[_at] as Town).scan.is_empty():
		_scan(towns[_at], me)
		Laps.shut(&"люди: quarter, обход", lap)
	elif not _due.is_empty():
		_at = _due.pop_back()
		_watch(_at, me)
		Laps.shut(&"люди: quarter, присмотр", lap)
	elif _t <= 0.0:
		_t = 0.35
		_look(me)
		Laps.shut(&"люди: quarter, взгляд", lap)
	# Обход и раскладка в одном кадре складывались бы. Но на медленном телефоне раскладка ждать не должна.
	if dt > 0.05 or Time.get_ticks_usec() - began < 1000:
		for id: String in towns:
			_work(towns[id], me)
	lap = Laps.open()
	for id: String in towns:
		if not (towns[id] as Town).vanes.is_empty():
			Vanes.spin(towns[id], dt)
	Laps.shut(&"люди: quarter, крылья", lap)
	G.spent(began)


var _stood := Vector3.INF  # где игрок был в прошлом кадре


## Игрока перенесли, и он уже внутри дома. Издали тот стоял простой моделью, у которой нет ни рам, ни изнанки: ставим подробную сразу, а
## раскрываем этот дом первым, не дожидаясь обхода.
func _landed(me: Vector3) -> void:
	for id: String in towns:
		var t: Town = towns[id]
		var lots: Array = t.v.get("lots", [])
		for i in lots.size():
			var l: Array = lots[i]
			if int(l[6]) != 1 or absf(float(l[0]) - me.x) + absf(float(l[2]) - me.z) > 40.0 or _gap(l, me) > 4.6 or t.going.has(i):
				continue
			if t.real.has(i) and t.real[i].get("seen", false):
				continue
			if not t.fine.has(i) and cooked(l[4]) and t.node.is_inside_tree():
				_unmodel(t, i)
				_stand_in(t, i)
			if not t.real.has(i):
				t.near.push_front([_turn(l, me), i])
				t.drafts = -1


func _look(me: Vector3) -> void:
	for v in G.folk.around(me, 2, true):
		var d := G.flat(v.p).distance_to(G.flat(me))
		# Нового места ещё нет, но улицы его видны издалека, а не встают перед носом. Брошенное - только вместе с развалинами.
		var ahead: bool = not v.get("ready", false) and not v.get("born", false) and Layout.fits(v) and Fate.doom(v) > G.sky.time
		if ahead:
			v.hist = 1
		elif d < SHOW and not v.get("born", false) and not v.has("streets") and Layout.fits(v) and not _planning.has(v.id):
			_ask(v)  # брошенное ещё до игрока: улицы размечаем заранее, а показываем уже с развалинами
		if d < SHOW and not towns.has(v.id) and v.get("fire") != null and (ahead or v.get("ready", false) and not Ages.pending(v)):
			_sprout(v)
			var t := Town.new()
			t.v = v
			t.node = Node3D.new()
			# Дома стоят: сглаживание движения показывало бы их при каждой перерисовке со сдвигом или не сразу.
			t.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			G.folk.add_child(t.node)
			towns[v.id] = t
			_frame(t)
			if v.has("lots") and not (v.lots as Array).is_empty():
				G.flora.cleared(t.box)
	_moved = _eye == Vector3.INF or _eye.distance_to(me) > 5.0
	if _moved:
		_eye = me
	_due = towns.keys()


## Игрок появился посреди города: пока мир за дощечкой, дома рядом становятся настоящими.
func arrived(dt: float) -> bool:
	tick(dt)
	if _eye == Vector3.INF or not _due.is_empty() or towns.has(_at) and not (towns[_at] as Town).scan.is_empty():
		return false
	var me := G.player.global_position
	for id: String in towns:
		var t: Town = towns[id]
		var lots: Array = t.v.get("lots", [])
		for i in lots.size():
			if int(lots[i][6]) == 1 and _gap(lots[i], me) < CLOSE and not (t.real.has(i) and (t.real[i].get("seen", false) or t.real[i].done and not _close_up(t, i, me))):
				return false
	return true


## Одно поселение: кого раскрыть, кого свернуть, что перерисовать. За кадр - одно, вместе они складывались в рывок.
func _watch(id: String, me: Vector3) -> void:
	if not towns.has(id):
		return
	var t: Town = towns[id]
	var d := G.flat(t.v.p).distance_to(G.flat(me))
	if d > SHOW + 80.0:
		# Уходим и из города по частям: по дому за обход, потом его кучи.
		if G.player.active and not t.real.is_empty():
			_fold(t, t.real.keys()[0], false, true)
			return
		if G.player.active and not (t.drop.is_empty() and t.shed.is_empty() and t.going.is_empty()):
			return  # детали ещё разбирают, см. _work
		for i: int in t.real.keys():
			_fold(t, i, true)
		for i: int in t.going:
			G.build.unstage(t.going[i].ids)
			G.build.unpin(t.going[i].ids)
			t.shed.append(t.going[i].ids)
		t.going.clear()
		_clear(t, 1e9)
		_clear(t, 1e9)
		for n: Node in t.node.get_children():
			if n is Node3D:
				(n as Node3D).visible = false
			G.build._waste.append(n)
		G.build._waste.push_front(t.node)  # сам - последним
		t.ward.clear()
		towns.erase(id)
		return
	var lots: Array = t.v.get("lots", [])
	if not t.busy and (want(t.v) > int(t.v.get("asked_lots", 0)) if not t.v.has("hist") else not Fate.holds(t.v) and _due_plan(t.v)):
		_survey(t.v)
	var lap := Laps.open()
	Ruins.tend(self, t)
	Laps.shut(&"люди: quarter, присмотр: развалины", lap)
	lap = Laps.open()
	Vanes.tend(t, me)
	Laps.shut(&"люди: quarter, присмотр: крылья", lap)
	lap = Laps.open()
	if t.v.has("port"):
		_skyline(t)
	Laps.shut(&"люди: quarter, присмотр: порт", lap)
	lap = Laps.open()
	if t.v.has("acres"):
		_till(t, me)
	Laps.shut(&"люди: quarter, присмотр: пашня", lap)
	var night := G.sky.night > 0.45
	if night != t.lit:
		t.lit = night
		t.dirty = true
	if _moved and d < 300.0:
		t.dirty = true
	t.scan = {"i": 0, "near": [], "next": []}


const SCAN := 900  # мкс на обход домов за кадр: их две с лишним сотни


## Кто рядом - становится настоящим, ближние первыми. Обходим понемногу за кадр.
func _scan(t: Town, me: Vector3) -> void:
	var lots: Array = t.v.get("lots", [])
	var near: Array = t.scan.near
	var next: Array = t.scan.next
	var here := G.flat(me)
	var until := Time.get_ticks_usec() + G.us(SCAN)
	var from: int = t.scan.i
	if from == 0 and t.real.is_empty() and t.ward.is_empty() and here.distance_to(here.clamp(G.flat(t.box.position), G.flat(t.box.end))) > AHEAD + 24.0:
		# Весь город дальше, чем раскрывают дома: перебирать две сотни дворов незачем.
		t.scan = {}
		t.near = near
		t.drafts = -1
		return
	for i in range(from, lots.size()):
		if i % 8 == 7 and i > from and Time.get_ticks_usec() > until:
			t.scan.i = i
			return
		var l: Array = lots[i]
		if int(l[6]) != 1:
			continue
		var q := here.distance_to(Vector2(l[0], l[2]))
		if q > AHEAD + 24.0 and not t.real.has(i) and not t.ward.has(i):
			continue
		var g := _gap(l, me)
		var e := _turn(l, me, g)
		if e < AHEAD and not t.real.has(i):
			next.append([e, i])
		_ward(t, i, l, q, me)
		if t.real.has(i):
			if q > AWAY + (LARGE if Publics.is_key(l[4]) else 0.0) and i != int(t.v.get("cast", -1)):
				_fold(t, i)
		elif minf(g, e) < NEAR + (LARGE if q < AWAY + LARGE - 2.0 and Publics.is_key(l[4]) else 0.0) and not t.going.has(i):  # на бегу начинаем с тех, к кому бежим, ещё издали
			near.append([e, i])
	# Обход идёт несколько кадров: пока шли, двор могли снести.
	near.assign(near.filter(func(q: Array) -> bool: return int(q[1]) < lots.size()))
	next.assign(next.filter(func(q: Array) -> bool: return int(q[1]) < lots.size()))
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	next.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	t.scan = {}
	for q: Array in next:
		if _drafting >= DRAFTS:
			break
		_sketched(lots[q[1]][4], q[1])
	t.near = near
	t.drafts = -1  # раскрываем их в _work


const AHEAD := 80.0  # чертежи домов готовят отсюда, раньше, чем дом понадобится: см. NEAR
const DRAFTS := 4  # столько чертят сразу
static var _drafting := 0
static var _drawings := 0  # сколько чертежей уже готово


const WALL := 16.0  # до стены двенадцать метров: такой дом раскрываем сразу, без очереди и сверх предела


## Есть ли у самой стены дом, который ещё не начали.
func _pressing(t: Town, me: Vector3) -> bool:
	if not t.v.has("lots"):
		return false  # город заброшен, и участки у него уже сняли
	for q: Array in t.near:
		if not t.real.has(q[1]) and not t.going.has(q[1]) and int(q[1]) < (t.v.lots as Array).size() and int(t.v.lots[q[1]][6]) == 1 and _turn(t.v.lots[q[1]], me) < WALL and _sketched(t.v.lots[q[1]][4], q[1]):
			return true
	return false


## Чего ждёт раскрытый, но не разложенный дом: для проверок.
func behind(t: Town, i: int, me: Vector3) -> String:
	var r: Dictionary = t.real[i]
	if r.has("plan"):
		return "кроит поток"
	var first := -1
	for k: int in t.real:
		if not t.real[k].done and not t.real[k].has("plan") and (first < 0 or _turn(t.v.lots[k], me) < _turn(t.v.lots[first], me)):
			first = k
	var q: Dictionary = t.real[first]
	var kit: Variant = q.get("kit")
	var what := "детали" if not (q.todo as Array).is_empty() else "готово" if kit == null else "прочность" if kit.web else "связи" if kit.loose else "тела"
	return ("его очередь: " if first == i else "впереди другой: ") + what


## Почему дом рядом ещё не начали: для проверок.
func why(t: Town, i: int) -> String:
	var at := -1
	for n in t.near.size():
		if int(t.near[n][1]) == i:
			at = n
	return "в очереди %d из %d, раскрыто %d, отложено %d, из них тронутых %d, чертёж %s, сворачивается %s" % [at, t.near.size(), t.real.size(), t.real.values().filter(func(r: Dictionary) -> bool: return r.has("parked")).size(), t.real.values().filter(func(r: Dictionary) -> bool: return r.has("keep")).size(), not (_plans.get(_plan_key(t.v.lots[i][4], i), []) as Array).is_empty(), t.going.has(i)]


## Ближним домам, чей чертёж готов, стать настоящими. Чертёж ещё не готов - дом не держит остальных, до него дойдёт очередь, как поспеет.
func _unfold(t: Town, me: Vector3) -> void:
	t.drafts = _drawings
	var most: int = [6, 10, 14][clampi(G.opt.get("quality", 1), 0, 2)]
	var lots: Array = t.v.get("lots", [])
	# Дом, который разбирают под новый, раскрыт для артели, а не для игрока: места не занимает и не уступает. Иначе его сворачивали раньше, чем
	# он успевал разложиться, каждую секунду раскрывали снова, и деревня не строила ничего.
	var cast := int(t.v.get("cast", -1))
	# Тронутый дом свернуть нельзя: выберешь его, и место не освободится, а остальные будут ждать.
	var fixed := func(i: int) -> bool: return i == cast or t.real[i].has("keep") or t.real[i].has("parked") or not cooked(lots[i][4])
	for i: int in t.real:
		if t.real[i].has("parked") and _yield(lots[i], me) < CLOSE:
			t.real[i].erase("parked")  # к нему вернулись: он и так готов, раскладывать нечего
	var held := t.real.keys().filter(func(i: int) -> bool: return not fixed.call(i)).size()
	if held > most:
		var last := -1
		var ld := CLOSE + 6.0
		for i: int in t.real:
			if fixed.call(i):
				continue
			var e := _yield(lots[i], me)
			if e > ld:
				ld = e
				last = i
		if last >= 0:
			t.drafts = -1
			if _set_aside(t, last, me):  # раскрывали сверх предела, а мы уже мимо
				held -= 1
			elif not _pressing(t, me):
				return
	# Очередь составлена при обходе, а на бегу ближним за это время стал другой.
	for q: Array in t.near:
		if int(q[1]) < lots.size():
			q[0] = _turn(lots[q[1]], me)
	t.near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for q: Array in t.near:
		if int(q[1]) >= lots.size():
			continue
		if t.real.has(q[1]) or t.going.has(q[1]) or int(q[1]) >= lots.size() or int(lots[q[1]][6]) != 1 or not _sketched(lots[q[1]][4], q[1]):
			continue
		# Мимо которого вот-вот пробежим, тому места хватит и сверх предела: лишние уйдут, как только отстанут.
		if held >= most + (SPARE if float(q[0]) < CLOSE + 2.0 else 0):
			# Мест нет: уступает самый дальний из раскрытых, если этот заметно ближе. Тому, у которого мы вот-вот окажемся, - сразу.
			var far := -1
			var fd := float(q[0]) + (2.0 if float(q[0]) < CLOSE + 4.0 else 5.0)
			for i: int in t.real:
				if fixed.call(i) or not t.real[i].done and _turn(lots[i], me) < CLOSE:
					continue  # недоложенный по дороге: бросишь его - начинать заново, и моделью останутся оба
				var e := _yield(lots[i], me)
				if e > fd:
					fd = e
					far = i
			if far >= 0:
				var lap := Laps.open()
				var free := _set_aside(t, far, me)
				Laps.shut(&"люди: quarter, раскрытие: свернуть дальний", lap)
				if not free and float(q[0]) >= WALL:
					t.drafts = -1  # место есть, а откроем кадром позже: свернуть и раскрыть разом - вдвое дольше
					return
			elif float(q[0]) >= WALL:
				break
		var lap := Laps.open()
		_open(t, q[1])
		Laps.shut(&"люди: quarter, раскрытие: чертёж", lap)
		t.drafts = -1  # следующий - в другом кадре
		if not t.real.has(q[1]):
			continue  # этому открыться нечем: остальные из-за него не ждут
		return


## Уступить место. Дом рядом не выбрасывают: на повороте к нему возвращаются через секунду-другую, и раскладывать пришлось бы заново. Он только
## не занимает места, а в модель прячется сам, как отойдут. Насовсем сворачивают самого дальнего из лишних отложенных, а всех прочих - обход,
## см. AWAY. true - обошлось без сворачивания, кадру это ничего не стоило.
func _set_aside(t: Town, i: int, me: Vector3) -> bool:
	t.real[i].parked = true
	var aside := t.real.keys().filter(func(k: int) -> bool: return t.real[k].has("parked") and not t.real[k].has("keep"))
	if aside.size() <= PARK[clampi(G.opt.get("quality", 1), 0, 2)]:
		return true
	var far := -1
	var fd := -INF
	for k: int in aside:
		var e := _yield(t.v.lots[k], me)
		if e > fd:
			fd = e
			far = k
	_fold(t, far)
	return false


## Пока дом рядом ещё не разложен на детали, вместо стен стоит простой короб: на бегу сквозь дом не проскочить.
func _ward(t: Town, i: int, l: Array, q: float, me: Vector3) -> void:
	var need: bool = q < 30.0 and not (t.real.has(i) and t.real[i].done and ((t.real[i].rest as Array).is_empty() or t.real[i].has("up")))
	if t.ward.has(i) == need:
		return
	if not need:
		(t.ward[i] as Node).queue_free()
		t.ward.erase(i)
		return
	var s := size_of(l[4])
	var o := xf(l).affine_inverse() * me
	if absf(o.x) < s.x * 0.5 + 0.5 and absf(o.z) < s.y * 0.5 + 0.5:
		return  # игрок внутри: запирать его нельзя
	var h := tall_of(l[4]) * 0.8
	var b := StaticBody3D.new()
	b.collision_layer = G.LAYER_WARD
	b.collision_mask = 0
	var c := CollisionShape3D.new()
	var x := BoxShape3D.new()
	x.size = Vector3(s.x, h, s.y)
	c.shape = x
	b.add_child(c)
	b.transform = xf(l) * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0))
	t.node.add_child(b)
	t.ward[i] = b


static var _plans: Dictionary = {}  # вид и номер внутри -> детали; пусто - ещё чертят


static func _plan_key(key: String, lot: int) -> String:
	return "%s:%d" % [key, lot % 12]


## Готов ли чертёж дома вместе с обстановкой: расставить мебель по трём этажам - это два-три кадра, поэтому чертит рабочий поток.
static func _sketched(key: String, lot: int) -> bool:
	if Ruins.stage(key) >= 0:
		return true
	var k := _plan_key(key, lot)
	if _plans.has(k):
		return not (_plans[k] as Array).is_empty()
	if _drafting >= DRAFTS:
		return false
	while _plans.size() >= 96:
		_plans.erase(_plans.keys()[0])  # первым - тот, что дольше всех не нужен, см. _open
	_plans[k] = []
	_drafting += 1
	G.rush(func() -> void:
		var list := pieces(key, lot)
		(func() -> void:
			_plans[k] = list
			_drafting -= 1
			_drawings += 1).call_deferred(), Vector3.INF, true)
	return false


## Разложить дом на детали.
func _open(t: Town, i: int) -> void:
	Laps.made(&"дом раскрыт")
	var l: Array = t.v.lots[i]
	if t.going.has(i):
		return  # ещё сворачивается
	if (_plans.get(_plan_key(l[4], i), []) as Array).is_empty() and Publics.is_key(l[4]) and not Publics.ready(l[4]):
		return
	var f := xf(l)
	var s := size_of(l[4])
	var foot := []
	if not bare(l[4]):
		for b: Transform3D in _slabs(l):
			foot.append(["ashlar" if (l[4] as String)[0] in ["s", "p"] else "block", Transform3D(Basis.IDENTITY, b.origin), b.basis.get_scale(), {}])
	var k := _plan_key(l[4], i)
	var list: Array = _plans.get(k, [])
	if not list.is_empty():
		_plans.erase(k)
		_plans[k] = list
	var r := {"ids": [], "todo": [], "rest": [], "loft": [], "done": false, "r": s.length() * 0.5 + 1.0, "warm": [], "fires": []}
	var whole: Array = list if not list.is_empty() else pieces(l[4], i)
	# Соседей, от которых зависит крыльцо, отдаём копиями: дворы города тем временем живут своей жизнью.
	var by := []
	if not bare(l[4]):
		var here := Vector2(l[0], l[2])
		for k2 in (t.v.lots as Array).size():
			var o: Array = t.v.lots[k2]
			if k2 != i and int(o[6]) == 1 and here.distance_squared_to(Vector2(o[0], o[2])) < 3600.0:
				by.append(o.duplicate())
	r.den = G.build.house(f * AABB(Vector3(-s.x * 0.5 - 0.6, -1.0, -s.y * 0.5 - 0.6), Vector3(s.x + 1.2, tall_of(l[4]) + 1.0, s.y + 1.2)))
	r.plan = [foot, f, "%s:%d" % [t.v.id, i], float(l[1]) + 0.35, not Publics.is_key(l[4]), whole, l.duplicate(), i, by]
	t.real[i] = r
	t.dirty = true
	var plan: Array = r.plan
	var laid: bool = not Publics.is_key(l[4]) and Ruins.stage(l[4]) <= 0 and G.has_mesh("p_curb_l") and (l[4][0] != "s" or Houses.has(l[4]))  # см. _curb
	G.rush(func() -> void:
		var got := _cut(plan)
		var mine := _pieces_of(got)  # пока список у нас: дальше его разбирает игра
		Build.preview(mine, [2], [false, true])  # таким дом встаёт на место своей модели
		got.append(Build.kit(got[0]))
		var out: Array[Build.Piece] = []
		for q: Array in got[0]:
			out.append(q[0])
		var inner: Array[Build.Piece] = []
		for q: Array in got[1]:
			inner.append(q[0])
		got.append(Build.first(out, Build.tinted(mine), inner))
		got.append(Build.extras(out, Build.tinted(mine), laid))
		_cut_done.call_deferred(r, got)
		# А подойдут ближе - вид понадобится подробнее. Считаем на своих копиях: сами детали уже у игры.
		G.job(func() -> void:
			var same := _pieces_of(_cut(plan))
			Build.preview(same, [1, 0], [true])
			_dressed.call_deferred(mine, same), false, (plan[1] as Transform3D).origin), f.origin, true)


static func _pieces_of(got: Array) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for part: int in [0, 1, 3]:
		for q: Array in got[part]:
			out.append(q[0])
	return out


## Подробный вид готов: отдать его тем же деталям дома, если их с тех пор не тронули.
static func _dressed(all: Array[Build.Piece], same: Array[Build.Piece]) -> void:
	for i in all.size():
		var p := all[i]
		var q := same[i]
		if p.looks_mesh == q.looks_mesh and p.looks_paint == q.looks_paint and p.looks_size == q.looks_size and p.looks_xf == q.looks_xf:
			p.looks.merge(q.looks)


## Раскроить дом: детали на своих местах, с весом и прочностью, - [что снаружи, обстановка низа, очаги, обстановка верхних этажей]. Считает рабочий поток, мира не трогает.
static func _cut(plan: Array) -> Array:
	var out := [[], [], [], []]
	var f: Transform3D = plan[1]
	var all: Array = plan[0] + ([] if bare(plan[6][4]) else _front(plan[6], plan[5], plan[7], plan[8], -1)) + plan[5]
	var edge := all.size() - (plan[5] as Array).size()  # до этого места - цоколь и крыльцо, у каждого участка они свои
	for i in all.size():
		var q: Array = all[i]
		var data: Dictionary = (q[3] as Dictionary).duplicate()
		var at: Transform3D = f * (q[1] as Transform3D)
		if data.has("fire"):
			out[2].append([q[0], at, data])
			continue
		data.folk = 1
		data.lot = plan[2]
		if q[0] in ["barrel", "shelf"]:
			data.items = []
		var s: Vector3 = q[2]
		# Всё, что выше пола, земли не касается: участок ровняли по самой высокой точке.
		var low := at.origin.y - 0.5 * (absf(at.basis.x.y) * s.x + absf(at.basis.y.y) * s.y + absf(at.basis.z.y) * s.z)
		# Обстановку вносят потом: снаружи нужны стены, крыша, окна, двери и крыльцо. Полы и перегородки держат дом, они идут со стенами.
		# Лампа видна и с улицы, поэтому она не ждёт, пока поднимутся. А в трактире и ратуше наверху свои дела у жителей.
		var into := 0
		if (data.has("room") or data.has("nook")) and not Items.get_def(q[0]).has("light"):  # свет в окнах виден издалека: лампы идут со стенами
			into = 3 if plan[4] and at.origin.y > float(plan[3]) + UPPER else 1
		var p := Build.draw(q[0], at, s, data, true)
		p.extra = 1 if i < edge else _amiss(q)
		out[into].append([p, low > float(plan[3])])
	return out


## Чего из этой детали нет в модели дома, см. bake и Piece.extra.
static func _amiss(q: Array) -> int:
	var d: Dictionary = q[3]
	if d.has("room") or d.has("nook") or d.has("poly") or q[0] in ["barrel", "window", "door", "shutter"]:
		return 0
	if str(Items.get_def(q[0]).get("part", {}).get("fix", "")) != "":
		return 3
	return 0


static func _cut_done(r: Dictionary, got: Array) -> void:
	if r.has("plan"):  # иначе ждать не стали, см. _now
		r.erase("plan")
		r.todo = got[0]
		r.rest = got[1]
		r.warm = got[2]
		r.loft = got[3]
		if r.has("keep"):
			r.rest = r.rest + r.loft
			r.loft = []
		if got.size() > 4 and got[4] != null:
			r.kit = got[4]
		if got.size() > 5:
			r.first = got[5]
			r.extras = got[6]


## Дом нужен целиком сейчас же, рабочего потока не ждём.
static func _now(r: Dictionary) -> void:
	if r.has("plan"):
		_cut_done(r, _cut(r.plan))


const RISE := 0.19  # выше ступень уже не шаг


## Что стоит на высоком цоколе перед домом: ступени от земли к каждой наружной двери (цоколь ровняют по высокой стороне участка, и с
## низкой к порогу было не взойти), а у отдельного дома ещё перила по краю и стол со стульями или лавка.
## me - какой из lots он сам, -1 - его там нет. no - номер участка: от него зависит узор перил.
static func _front(l: Array, plan: Array, no: int, lots: Array, me := no) -> Array:
	var out := []
	var f := xf(l)
	var b := _base(l)
	var half := b.basis.get_scale() * 0.5
	var item := "ashlar" if (l[4] as String)[0] in ["s", "p"] else "block"
	var gaps: Array[Vector2] = []  # где по переднему краю ступени: [от, до]
	var drop := func(x: float, z: float) -> float:
		var g := f * Vector3(x, 0, z)
		return f.origin.y - G.world.top(g.x, g.z)
	for q: Array in plan:
		if q[0] != "door":
			continue
		var at: Vector3 = (q[1] as Transform3D).origin
		if at.y - (q[2] as Vector3).y * 0.5 > 0.6:
			continue  # дверь верхнего этажа или балкона
		var c := Vector3(at.x - b.origin.x, 0, at.z - b.origin.z)
		var turned := absf((q[1] as Transform3D).basis.z.x) > 0.7
		var body := size_of(l[4]) * 0.5
		if absf((absf(at.x) if turned else absf(at.z)) - (body.x if turned else body.y)) > (0.55 if turned or at.z > 0.0 else 2.6):
			continue  # внутренняя; спереди дверь бывает и утоплена - за портиком или аркадой
		var k := (2 if at.x < 0.0 else 3) if turned else (0 if at.z < 0.0 else 1)
		var near: float = [half.z + c.z, half.z - c.z, half.x + c.x, half.x - c.x][k]
		var way: Vector3 = [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(1, 0, 0)][k]
		var edge := Vector3(at.x, 0, at.z) + way * near
		var wide := clampf((q[2] as Vector3).x + 0.7, 1.5, 2.6)
		if k == 0:
			gaps.append(Vector2(at.x - wide * 0.5 - 0.06, at.x + wide * 0.5 + 0.06))
		for i in 12:
			var top := -RISE * (i + 1)
			var p := edge + way * 0.34 * (i + 0.5)
			var land: float = -drop.call(p.x, p.z)
			if land > top - 0.05:
				break  # дальше уже земля
			var low := minf(land, top) - 0.25
			var size := Vector3(wide, top - low, 0.34) if k < 2 else Vector3(0.34, top - low, wide)
			out.append([item, Transform3D(Basis.IDENTITY, p + Vector3(0, (top + low) * 0.5, 0)), size, {}])
	# Терраса: у дома без своего крыльца, где перед дверью есть место, а край выше полуметра.
	var front := b.origin.z - half.z
	var wall := -size_of(l[4]).y * 0.5
	if gaps.is_empty() or wall - front < 1.35 or Houses.has(l[4]) and Houses.fore(Houses.id_of(l[4])) > 1.0:
		return out
	if drop.call(-half.x * 0.6, front - 0.3) < 0.5 and drop.call(half.x * 0.6, front - 0.3) < 0.5:
		return out
	var back := f.affine_inverse()
	for i in lots.size():
		if i == me or int(lots[i][6]) != 1:
			continue
		var o := back * Vector3(lots[i][0], f.origin.y, lots[i][2])
		if absf(o.z) < 6.0 and absf(o.x) < half.x + size_of(lots[i][4]).x * 0.5 + 1.2:
			return out  # соседи стоят вплотную: по цоколям ходят как по тротуару
	gaps.sort_custom(func(a: Vector2, c: Vector2) -> bool: return a.x < c.x)
	var kind: String = ["turned", "slat", "cross"][no % 3]
	var z := front + 0.09
	var x := -half.x + 0.09
	var runs: Array[Vector2] = []
	for g in gaps:
		runs.append(Vector2(x, g.x))
		x = g.y
	runs.append(Vector2(x, half.x - 0.09))
	for r in runs:
		if r.y - r.x > 0.35:
			out.append(Arch.rail(Vector3(r.x, 0, z), Vector3(r.y, 0, z), kind))
	for e: float in [-1.0, 1.0]:
		if drop.call(e * (half.x + 0.3), (front + wall) * 0.5) > 0.4:
			out.append(Arch.rail(Vector3(e * (half.x - 0.09), 0, z + 0.06), Vector3(e * (half.x - 0.09), 0, wall - 0.04), kind))
	# Стол и два стула в самой просторной стороне от двери; тесно - лавка у стены.
	runs.sort_custom(func(a: Vector2, c: Vector2) -> bool: return a.y - a.x > c.y - c.x)
	var free := runs[0].y - runs[0].x
	var mid := (runs[0].x + runs[0].y) * 0.5
	var turn := func(a: float) -> Basis: return Basis(Vector3.UP, a)
	if free > 2.5:
		var tz := (front + wall) * 0.5
		out.append(["table", Transform3D(Basis.IDENTITY, Vector3(mid, 0.38, tz)), Vector3(1.1, 0.76, 0.7), {"terrace": true}])
		for e: float in [-1.0, 1.0]:
			out.append(["chair", Transform3D(turn.call(-e * PI * 0.5), Vector3(mid + e * 0.86, 0.45, tz)), Vector3(0.44, 0.9, 0.46), {"terrace": true}])
	elif free > 1.7:
		out.append(["bench", Transform3D(Basis.IDENTITY, Vector3(mid, 0.23, wall - 0.26)), Vector3(1.4, 0.46, 0.34), {"terrace": true}])
	return out


## Цоколь: под домом и на полтора шага перед ним, так что из соседних складывается тротуар ступенями.
static func _base(l: Array) -> Transform3D:
	var h := float(l[5]) + 0.05
	var stone: bool = (l[4] as String)[0] in ["s", "p"]
	var walk := 1.5 if stone else 0.0
	if Houses.has(l[4]):
		walk = maxf(walk, Houses.fore(Houses.id_of(l[4])))
	var s := _foot(l[4])
	return Transform3D(Basis.from_scale(Vector3(s.x, h, s.y + walk)), Vector3(0, -h * 0.5 - 0.0, -walk * 0.5))


## Из чего цоколь сложен на самом деле: под глубоким крыльцом и портиком своя плита.
static func _slabs(l: Array) -> Array[Transform3D]:
	var b := _base(l)
	var s := b.basis.get_scale()
	var deep := _foot(l[4]).y
	if not Houses.has(l[4]) or s.z - deep < 1.6:
		return [b]
	return [Transform3D(Basis.from_scale(Vector3(s.x, s.y, deep)), Vector3(0, b.origin.y, 0)), Transform3D(Basis.from_scale(Vector3(s.x, s.y, s.z - deep)), Vector3(0, b.origin.y, -s.z * 0.5))]


## Цоколь: у сруба и мазанки камни стоят прямо под стенами.
static func _foot(key: String) -> Vector2:
	if Publics.is_key(key):
		return size_of(key) + Vector2(0.3, 0.3)
	if Houses.has(key):
		return size_of(key) + (Vector2(0.4, 0.4) if key[0] != "s" else Vector2(0.24, 0.2))
	if key[0] == "s":
		return size_of(key) + Vector2(0.5, 0.2)
	return Vector2(6.48, 5.08) if Ruins.plain(key).ends_with("3") else Vector2(float([4.6, 5.2, 5.8][int(key.right(1)) % 3]) + 0.48, 4.68)


const LULL := 8  # кадров: дольше раскрытые дома без присмотра не оставляем


func _work(t: Town, me: Vector3) -> void:
	var lap := Laps.open()
	if not t.sorting.is_empty():
		_draw(t)
	elif t.dirty and t.node.is_inside_tree() and G.room(&"город", _began):
		var u := Time.get_ticks_usec()
		if _cooked(t):
			t.dirty = false
			t.baked = -1
			_sort(t, me)
		elif t.baked != _mesh.size():
			# Какие дома уже вылеплены, те и показываем, а не ждём все.
			t.baked = _mesh.size()
			_sort(t, me)
		G.cost(&"город", u)
	Laps.shut(&"люди: quarter, картинка", lap)
	lap = Laps.open()
	# Всё разложено, внесено и показано, а игрок стоит, где стоял, - нового здесь не найти: расстояния те же. Заново обходим, когда он сдвинется,
	# когда у города что-то сменится (calm снимают на месте) и на всякий случай раз в восемь кадров. Очаги и дома, что пора спрятать, - в свой кадр.
	var frame := Engine.get_process_frames()
	var idle: bool = t.calm and frame < t.calm_f + LULL and me.distance_squared_to(t.calm_at) < 0.09 and t.drop.is_empty() and t.shed.is_empty() and (t.drafts == _drawings or t.near.is_empty())
	var waits := false  # кто-то ждёт подмены или обвеса
	# Дом разложен - просим сменить модель деталями: целиком и в одном кадре, см. Build.Swap.
	for i: int in t.real:
		if idle and frame % 20 != i % 20:
			continue
		var r: Dictionary = t.real[i]
		waits = waits or r.has("extras") or r.has("asked") and not r.get("seen", false)
		if frame % 20 == i % 20:
			_stoke(t, i, me)
			if r.get("must", true) == false and r.get("seen", false):
				r.erase("must")  # дверь закроют - дом можно снова спрятать, см. _disguise
		if r.done and r.has("asked") and not r.get("seen", false) and _gap(t.v.lots[i], me) < 4.6:
			G.build.swap_now(r.ids)  # подмена ждала очереди, а игрок уже внутри
		if r.done and (r.get("seen", false) or not r.has("asked")):
			if r.has("extras"):
				var fit := Laps.open()
				_fit_out(t, i, r)
				Laps.shut(&"люди: quarter, обвес", fit)
			if not r.get("seen", false):
				if _close_up(t, i, me):
					_ask_swap(t, i, r)
					if _gap(t.v.lots[i], me) < 4.6:
						G.build.swap_now(r.ids)
			elif frame % 20 == i % 20 and not _close_up(t, i, me):
				_disguise(t, i, r)
	Laps.shut(&"люди: quarter, дома", lap)
	if idle and t.calm and not waits:
		return
	lap = Laps.open()
	if t.drafts != _drawings and not t.near.is_empty() and (_pressing(t, me) or G.room(&"дом", _began)):
		var u := Time.get_ticks_usec()
		_unfold(t, me)
		G.cost(&"дом", u)
	Laps.shut(&"люди: quarter, раскрытие", lap)
	lap = Laps.open()
	# Ближний дом раскладываем первым. У самого дома торопимся, а впрок хватает и миллисекунды на кадр.
	var order: Array[int] = []
	for i: int in t.real:
		if not t.real[i].done:
			order.append(i)
	if order.size() > 1:
		# Отложенный недоложенным - после всех: место он уступил, а начатое не пропадает.
		var turn := func(i: int) -> float:
			var e := _turn(t.v.lots[i], me)
			return e + 1000.0 if e >= CLOSE and t.real[i].has("parked") else e
		order.sort_custom(func(a: int, b: int) -> bool: return turn.call(a) < turn.call(b))
	var rush: bool = not order.is_empty() and _turn(t.v.lots[order[0]], me) < CLOSE
	var some: bool = not t.drop.is_empty() or not t.shed.is_empty() or order.any(func(i: int) -> bool: return not t.real[i].has("plan")) or t.real.keys().any(func(i: int) -> bool: return _craves(t, i, me))
	Laps.shut(&"люди: quarter, очередь", lap)
	t.calm = not waits and not some and order.is_empty()
	t.calm_at = me
	t.calm_f = frame
	if not some or not G.turn(&"дом", 3.0 if rush else 1.0, rush):
		return
	# Игрок уже внутри (вернулся к жизни, перенесли), а вокруг него ещё модель: тут не до порций, их и так задерживают долгие кадры.
	var home := -1
	for i in order:
		if _gap(t.v.lots[i], me) < 4.6:
			home = i
	_quota = (PORTION * 2 if rush else PORTION) if G.player.active and home < 0 else 1 << 20
	lap = Laps.open()
	if not rush:
		_clear(t, G.spare(500, 150))
	Laps.shut(&"люди: quarter, уборка", lap)
	lap = Laps.open()
	_furnish(t, me, not order.is_empty())
	Laps.shut(&"люди: quarter, обстановка", lap)
	_lay_out(t, order, home)


## Раскладка: стены домов по порциям, а как легли все - их прочность и тела.
func _lay_out(t: Town, order: Array[int], home := -1) -> void:
	var until := Time.get_ticks_usec() + (G.us(6000) if home < 0 else 1 << 30)
	for i: int in order:
		var r: Dictionary = t.real[i]
		if r.has("plan"):
			continue  # ещё кроит рабочий поток
		var lap := Laps.open()
		while not (r.todo as Array).is_empty():
			_quota -= _weight(r.todo[0])
			r.ids.append(_put(r.todo.pop_front(), r))
			if _quota <= 0 or Time.get_ticks_usec() > until:
				break
		Laps.shut(&"люди: quarter, раскладка", lap)
		if _quota <= 0 or not (r.todo as Array).is_empty() or Time.get_ticks_usec() > until:
			return
		lap = Laps.open()
		var up := _raised(r, i == home, 10000 if _turn(t.v.lots[i], G.player.global_position) < CLOSE else 4000)
		Laps.shut(&"люди: quarter, тела", lap)
		if not up:
			return
		lap = Laps.open()
		r.done = true
		G.build.land(r.ids)
		if r.has("keep") and (r.rest as Array).is_empty():
			_kept(t, i)
		Laps.shut(&"люди: quarter, ввод", lap)


## Дом разложен весь: прочность и тела входят в мир.
func _raised(r: Dictionary, whole: bool, us := 4000) -> bool:
	if r.has("kit"):
		if not G.build.raise(r.kit, whole, us):
			return false
		r.erase("kit")
	return true


## Модель, какой её видно издали, проще дома: нет фонаря и плит крыльца, а у общественных домов - и перил с лавками. Подойдя к ней на шестнадцать метров, подмену
## было бы видно. Поэтому раскрытому дому лепим обвес - всё, чего модели не хватает, из тех же сеток. Одна сетка на дом, лепит рабочий поток.
func _fit_out(t: Town, i: int, r: Dictionary) -> void:
	if _fitting == Engine.get_process_frames():
		return
	_fitting = Engine.get_process_frames()
	for e: Array in r.extras:
		var m := G.mesh(e[0])
		if m != null and G.peek(_arrays, m) == null:
			if G.turn(&"обвес", 0.5):
				_lists(m)  # точки сетки спрашивает главный поток: по одной за кадр на весь город, а не по одной на каждый дом
			return
	var list: Array = r.extras
	r.erase("extras")
	if list.is_empty():
		r.fitted = true
		return
	G.job(func() -> void:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var c := PackedColorArray()
		var uv := PackedVector2Array()
		for e: Array in list:
			var m := G.mesh(e[0])
			var f: PackedFloat32Array = e[1]
			for o in range(0, f.size(), int(e[2])):
				var x := Transform3D(Vector3(f[o], f[o + 4], f[o + 8]), Vector3(f[o + 1], f[o + 5], f[o + 9]), Vector3(f[o + 2], f[o + 6], f[o + 10]), Vector3(f[o + 3], f[o + 7], f[o + 11]))
				_add(v, n, c, uv, m, x, x.basis.orthonormalized(), Color(f[o + 12], f[o + 13], f[o + 14], f[o + 15]) if int(e[2]) == 16 else Color.WHITE)
		var made := _done(v, n, c, uv, true)
		(func() -> void:
			r.trim = _painted(made)
			r.fitted = true
			if is_same(t.real.get(i), r) and is_same(towns.get(t.v.id), t):
				_upset(t)).call_deferred())


var _fitting := -1  # в каком кадре уже занимались обвесом: по дому за кадр


## Обвес стоит ровно там, где на экране подробная модель раскрытого дома.
func _hang(t: Town) -> void:
	for i: int in t.trim.keys():
		if not t.fine.has(i) or not t.real.has(i) or t.real[i].get("seen", false):
			if is_instance_valid(t.trim[i]):
				(t.trim[i] as Node3D).visible = false
				(t.trim[i] as Node).queue_free()
			t.trim.erase(i)
	for i: int in t.real:
		if t.real[i].has("trim") and not t.trim.has(i) and t.fine.has(i) and not t.real[i].get("seen", false):
			t.trim[i] = _still(t, t.real[i].trim, Transform3D.IDENTITY)


const SHOW_IN := 20.0  # до стены шестнадцать метров: дом показываем деталями. Дальше на экране его модель, а детали держат тела
const SHOW_OUT := 25.0  # обратно в модель - дальше, чтобы на границе не менялся туда-сюда
static var disguise := true  # выключают только в проверке, чтобы сличить картинку


## Нужны ли дому на экране детали.
static func _close_up(t: Town, i: int, me: Vector3) -> bool:
	var r: Dictionary = t.real[i]
	if not disguise or r.has("keep") or r.has("must") or not cooked(t.v.lots[i][4]):
		return true
	var l: Array = t.v.lots[i]
	var seen: bool = r.get("seen", false)
	if minf(_gap(l, me), _turn(l, me)) < (SHOW_OUT if seen else SHOW_IN):
		return true
	# На бегу смена нужна раньше: пока она дождётся очереди, до дома уже рукой подать.
	var go := G.player.velocity * Vector3(2.5, 0, 2.5)
	if go.length_squared() < 7.5 * 7.5:
		return false
	var at := Geometry2D.get_closest_point_to_segment(Vector2(l[0], l[2]), G.flat(me), G.flat(me + go))
	return _gap(l, Vector3(at.x, 0, at.y)) < (SHOW_OUT + 4.0 if seen else SHOW_OUT)


## Отошли от целого дома: на экране снова модель, детали остаются на местах. Открытая дверь в модель не прячется.
func _disguise(t: Town, i: int, r: Dictionary) -> void:
	if not r.has("den") or r.has("hiding") or not r.has("fitted"):
		return  # без обвеса подмена была бы заметна: пусть пока стоит деталями
	for id: int in r.ids:
		var p: Build.Piece = G.build.parts.get(id)
		if p != null and p.data.has("poly") and p.data.get("open", false):
			return
	r.hiding = true
	G.build.stage(r.ids, false, _disguised.bind(t, i, r))


func _disguised(t: Town, i: int, r: Dictionary) -> void:
	for k: String in ["hiding", "asked"]:
		r.erase(k)
	r.seen = false
	_cool(r)
	if is_same(towns.get(t.v.id), t) and i < (t.v.lots as Array).size():
		_stand_in(t, i)


func _stand_in(t: Town, i: int) -> void:
	t.fine[i] = _still(t, model(t.v.lots[i][4])[0], xf(t.v.lots[i]) * SNUG)
	_curb(t, i)
	_hang(t)
	_upset(t)


## С домом, что стоит моделью, что-то случилось: открыли дверь, занялся огонь. Показать деталями. fire - и больше не прятать.
func show(lot: String, fire := false) -> void:
	var t: Town = towns.get(lot.get_slice(":", 0))
	var i := int(lot.get_slice(":", 1))
	if t and t.real.has(i):
		t.calm = false
		t.real[i].must = fire or t.real[i].get("must", false)


## Показать деталями все разложенные дома сейчас же: проверкам.
func unmask() -> void:
	for t: Town in towns.values():
		for i: int in t.real.keys():
			var r: Dictionary = t.real[i]
			if r.done and not r.get("seen", false):
				_ask_swap(t, i, r)
	G.build.swap_all()


func _ask_swap(t: Town, i: int, r: Dictionary) -> void:
	if r.has("asked") or r.get("seen", false):
		return
	r.asked = true
	r.core = (r.ids as Array).size()  # обстановку вносят потом
	if r.has("first"):
		G.build.dress(r.den, r.first)
		r.erase("first")
	G.build.stage(r.ids, true, _real_now.bind(t, i, r))


## Детали дома только что показались все: в этом же кадре уходит модель.
func _real_now(t: Town, i: int, r: Dictionary) -> void:
	r.seen = true
	if t.stay.erase(i):
		G.build.unpin(r.ids)
	if is_same(towns.get(t.v.id), t):
		_unmodel(t, i)
		_upset(t)


## Детали дома только что спрятались: в этом же кадре на их место встаёт модель.
func _model_now(t: Town, i: int, r: Dictionary) -> void:
	t.going.erase(i)
	t.shed.append(r.ids)
	var lots: Array = t.v.get("lots", [])
	if not is_same(towns.get(t.v.id), t) or i >= lots.size():
		_clear(t, 1e9)
		return
	_stand_in(t, i)


## Убрать модель дома отовсюду, не дожидаясь общей перерисовки города.
func _unmodel(t: Town, i: int) -> void:
	for q: Dictionary in [t.fine, t.curb, t.trim]:
		if is_instance_valid(q.get(i)):
			(q[i] as Node3D).visible = false
			(q[i] as Node).queue_free()
		q.erase(i)
	t.rising.erase(i)
	t.plain.erase(i)
	Yonder.leave(t, i)
	for name: String in t.order:
		var list: Array = t.order[name]
		var at := list.find(i)
		if at < 0:
			at = list.find(-1 - i)
		if at >= 0 and t.mm.has(name):
			(t.mm[name] as MultiMeshInstance3D).multimesh.set_instance_transform(at, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			t.sums.erase(name)


## Модель дома на экране: [сетка, где], пусто - стоит деталями или простой. Для проверок.
func model_of(lot: String) -> Array:
	var t: Town = towns.get(lot.get_slice(":", 0))
	var n: Variant = t.fine.get(int(lot.get_slice(":", 1))) if t else null
	return [(n as MultiMeshInstance3D).multimesh.mesh, xf(t.v.lots[int(lot.get_slice(":", 1))]) * SNUG] if is_instance_valid(n) else []  # место у самого множества не спрашиваем: без экрана оно его не помнит


## Стоит ли на месте дома модель.
static func modelled(t: Town, i: int) -> bool:
	return t.fine.has(i) or t.plain.has(i)


const UPPER := 2.05  # выше пола на столько с запасом - уже второй этаж


## Пора ли обставлять верх: вошли в дом или сами стоим высоко, вровень с его окнами. С улицы в верхних окнах виден один потолок.
static func _aloft(l: Array, me: Vector3) -> bool:
	var near := _gap(l, me) - 4.0
	return near < 1.0 or near < 14.0 and me.y > float(l[1]) + 1.6


## Внести обстановку: стены уже нарисованы. Сперва туда, куда сейчас войдут, а поодаль - когда снаружи всё стоит.
const INNER := 19.0  # до стены пятнадцать метров: обстановка становится деталями. Дальше она - часть картинки дома, см. Build.first


## Пора ли вносить в дом обстановку.
static func _craves(t: Town, i: int, me: Vector3) -> bool:
	var r: Dictionary = t.real[i]
	if (r.rest as Array).is_empty() and (r.loft as Array).is_empty():
		return false
	if r.has("keep"):
		return r.done
	if not r.get("seen", false):
		return false
	return (r.has("up") or minf(_gap(t.v.lots[i], me), _turn(t.v.lots[i], me)) < INNER) if not (r.rest as Array).is_empty() else _aloft(t.v.lots[i], me)


func _furnish(t: Town, me: Vector3, busy: bool) -> void:
	var one := -1
	var best := INF
	for i: int in t.real:
		var r: Dictionary = t.real[i]
		if r.get("seen", false) and not (r.loft as Array).is_empty() and (r.rest as Array).is_empty() and _aloft(t.v.lots[i], me):
			r.rest = r.loft
			r.loft = []
			r.up = true
		if _craves(t, i, me) and not (r.rest as Array).is_empty():
			var d := _turn(t.v.lots[i], me) if not r.has("keep") else 0.0
			if d < best:
				best = d
				one = i
	if one < 0 or busy and best > INSIDE:
		return
	var until := Time.get_ticks_usec() + (G.spare(2200, 1000) if best < INSIDE else G.spare(800, 300))
	var r: Dictionary = t.real[one]
	while not (r.rest as Array).is_empty() and _quota > 0 and Time.get_ticks_usec() < until:
		_quota -= _weight(r.rest[0])
		r.ids.append(_put(r.rest.pop_front(), r))
	if (r.rest as Array).is_empty():
		G.build.land(r.ids)
		if r.has("keep"):
			_kept(t, one)


const PORTION := 48  # по две на деталь, за раз: около миллисекунды на машине прогонов, шесть - на телефоне. По времени меряли и прежде, но быстрая
# машина успевала поставить сотню с лишним, и её кадр ничего не говорил о телефоне.
static var _quota := 0


## Окно и дверь - это свои узлы и тело, они стоят пяти отдельных досок.
static func _weight(q: Array) -> int:
	var p: Build.Piece = q[0]
	return 1 if p.pre & Build.LUMP else 10 if p.data.has("poly") or p.fix in ["lamp", "lashed", "sling"] else 1 if p.pre else 2  # у приготовленной с домом ни веса, ни формы считать не надо


## Поставить одну деталь дома: [деталь, не касается ли земли], см. _cut.
func _put(q: Array, r: Dictionary) -> int:
	(q[0] as Build.Piece).den = r.get("den", Build.NOWHERE)
	(q[0] as Build.Piece).hid = not r.get("seen", false)  # до подмены на экране одна модель
	G.build.aloft = q[1]
	G.build.flow = true
	var lap := Laps.open()
	var id := G.build.place(q[0], true)
	if Laps.on and Laps.open() - lap > 2000:
		Laps.made(StringName("долгая деталь %s %d мкс" % [(q[0] as Build.Piece).item, Laps.open() - lap]))
	G.build.flow = false
	G.build.aloft = false
	return id


## До дома: до стены и ещё четыре метра, у обычного это и есть середина. По серединам церковь и ратуша ждали очереди, хотя их стены уже рядом.
static func _gap(l: Array, p: Vector3) -> float:
	var o := Vector2(p.x - float(l[0]), p.z - float(l[2])).rotated(float(l[3]))
	var h := size_of(l[4]) * 0.5
	return Vector2(maxf(absf(o.x) - h.x, 0.0), maxf(absf(o.y) - h.y, 0.0)).length() + 4.0


## Чья очередь: больше весит то, как близко пройдём мимо дома за две с половиной секунды, меньше - сколько до него сейчас. Стоим - это _gap.
## now - это _gap(l, me), если его уже посчитали.
static func _turn(l: Array, me: Vector3, now := -1.0) -> float:
	if now < 0.0:
		now = _gap(l, me)
	var go := G.player.velocity * Vector3(2.5, 0, 2.5)
	if go == Vector3.ZERO:
		return now
	var at := Geometry2D.get_closest_point_to_segment(Vector2(l[0], l[2]), G.flat(me), G.flat(me + go))
	return (_gap(l, Vector3(at.x, 0, at.y)) + now * 0.3) / 1.3


## Кому уступать место: пробежали мимо - через секунду дом уже далеко, и держать его место, пока ближний впереди ждёт, незачем.
static func _yield(l: Array, me: Vector3) -> float:
	return maxf(_turn(l, me), _gap(l, me + G.player.velocity * Vector3(1, 0, 1)))


static func _off(t: Town, i: int, me: Vector3) -> float:
	var l: Array = t.v.lots[i]
	return G.flat(me).distance_squared_to(Vector2(l[0], l[2]))


## Очаги домов рядом с игроком настоящие: горят, греют, на них готовят. Их не держат по всему кварталу: каждый - свет, дым и звук.
func _stoke(t: Town, i: int, me: Vector3) -> void:
	var r: Dictionary = t.real[i]
	var d := _off(t, i, me)
	if r.get("seen", false) and (r.fires as Array).is_empty() and not (r.warm as Array).is_empty() and d < 15.0 * 15.0:
		for q: Array in r.warm:
			var f := Rooms.kindle(q[0], q[1], {"fire": q[2].fire, "folk": 1})
			f.lot = true
			r.fires.append(f)
			var h := G.sky.hour()
			if h > 5.5 and h < 8.5 or h > 17.0 and h < 22.5 or G.sky.temperature(t.v.p) < 4.0:
				f.ignite()
	elif d > 23.0 * 23.0:
		_cool(r)


static func _cool(r: Dictionary) -> void:
	for f: Variant in r.get("fires", []):
		if is_instance_valid(f):
			G.fires.drop(f)
	r.fires = []


## Свернуть дом обратно в модель, если его никто не трогал.
## gone - город остался далеко позади: модель на смену ставить незачем.
func _fold(t: Town, i: int, quick := false, gone := false) -> void:
	var r: Dictionary = t.real[i]
	if (r.has("keep") or r.has("hiding")) and not quick:
		return  # дотронулись: он останется
	Laps.made(&"дом свёрнут")
	if r.done and not quick:
		# Внутри или на стене чужие детали: дом остаётся настоящим.
		var l: Array = t.v.lots[i]
		for id in G.build.structure.near(Vector3(l[0], float(l[1]) + 2.0, l[2]), float(r.r)):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.folk == 0:  # свои все деревенские
				_keep(t, i)
				return
	if r.get("seen", false) and not quick and not gone and not cook(t.v.lots[i][4]):
		return  # ставить на его место ещё нечего
	if r.has("den"):
		G.build.leave(r.den)
	if r.get("seen", false) and not quick and not gone:
		_cool(r)
		t.real.erase(i)
		t.going[i] = r
		G.build.stage(r.ids, false, _model_now.bind(t, i, r))
		_upset(t)
		return
	_cool(r)
	G.build.unstage(r.ids)
	G.build.unpin(r.ids)
	t.shed.append(r.ids)
	if quick:
		_clear(t, 1e9)
	t.real.erase(i)
	_upset(t)


## Убрать детали свёрнутых домов: понемногу за кадр, иначе это рывок.
func _clear(t: Town, us: float) -> void:
	# Сперва тела дома, целиком и своим разом, потом детали.
	while not t.shed.is_empty():
		var ids: Array = t.shed.pop_back()
		G.build.shed(ids)
		t.drop.append_array(ids)
		if us < 1e8:
			return
	if t.drop.is_empty():
		return
	var until := Time.get_ticks_usec() + us
	G.build.lifting = true
	G.build.stream = true
	while not t.drop.is_empty() and Time.get_ticks_usec() < until:
		var id: int = t.drop.pop_back()
		if G.build.parts.has(id):
			G.build.remove(id)
	G.build.lifting = false
	G.build.stream = false
	G.build.settle_stream()


## Дом теперь сам по себе: детали сохраняются, модель больше не нужна.
## Обстановку, которой в нём ещё нет, вносят порциями, как всегда, но не выбирая расстояния: разом это три сотни деталей, и в пожар их ставили
## в одном кадре у каждого занявшегося дома.
func _keep(t: Town, i: int) -> void:
	var r: Dictionary = t.real[i]
	if r.has("keep"):
		return
	if r.has("hiding"):
		G.build.unstage(r.ids)
		r.erase("hiding")
	# Чертёж ещё кроят или стены не доложены - дальше тоже порциями, см. _work: разом это полтысячи миллисекунд на одного задетого огнём соседа.
	if r.done and (r.rest as Array).is_empty() and (r.loft as Array).is_empty() or not G.player.active:
		_now(r)
		for q: Array in r.todo:
			r.ids.append(_put(q, r))
		_raised(r, true)
		for q: Array in r.rest + r.loft:
			r.ids.append(_put(q, r))
		r.todo = []
		r.rest = []
		r.loft = []
		_kept(t, i)
		return
	r.keep = true
	t.calm = false
	r.rest = r.rest + r.loft
	r.loft = []


## Всё на местах: дом больше не чертёж.
func _kept(t: Town, i: int) -> void:
	var r: Dictionary = t.real[i]
	if r.get("seen", false):
		G.build.hurry(r.ids)
	else:
		t.stay[i] = r  # модель постоит, пока детали не нарисованы
		G.build.land(r.ids)
		_ask_swap(t, i, r)
	for id: int in r.ids:
		if G.build.parts.has(id):
			(G.build.parts[id] as Build.Piece).data.erase("lot")
	G.build.handed(r.ids)
	if r.get("seen", false):
		G.build.unpin(r.ids)  # модели у него больше нет: спит, как все постройки
	for q: Array in r.get("warm", []):
		(Rooms.kindle(q[0], q[1], {"fire": q[2].fire, "folk": 1}) as Fire).lot = false
	t.v.lots[i][6] = 2
	t.v.lots[i].resize(8)
	t.v.lots[i][7] = snappedf(G.sky.time, 0.01)
	t.real.erase(i)
	_upset(t)


## Дом сворачивали, а его тронули: детали ещё на месте и на экране, он остаётся.
func _revive(t: Town, i: int) -> void:
	var r: Dictionary = t.going[i]
	t.going.erase(i)
	t.real[i] = r
	G.build.bare(r.ids)
	_upset(t)


## Внести всё, что ещё не внесли: дальше дом живёт без чертежа.
func fill(r: Dictionary) -> void:
	r.seen = true  # подмены уже не будет: ставим видимым
	for q: Array in r.rest + r.loft:
		r.ids.append(_put(q, r))
	r.rest = []
	r.loft = []


## Дом тронули: сломали деталь, покрасили. id - какую: деталь прежнего дома на этом месте, которую ещё не убрали, нового не касается.
func hurt(lot: String, id := -1) -> void:
	var t: Town = towns.get(lot.get_slice(":", 0))
	var i := int(lot.get_slice(":", 1))
	if id >= 0 and t and t.real.has(i) and not t.going.has(i) and not (t.real[i].ids as Array).has(id):
		return
	if t and t.going.has(i):
		_revive(t, i)
	if t and t.real.has(i):
		_keep(t, i)


## Ядро летит в дом, который пока только модель: он тут же становится настоящим. true - что-то раскрыли.
func strike(a: Vector3, b: Vector3) -> bool:
	for id: String in towns:
		var t: Town = towns[id]
		if not t.box.grow(2.0).intersects_segment(a, b):
			continue
		var lots: Array = t.v.get("lots", [])
		for i in lots.size():
			var l: Array = lots[i]
			if int(l[6]) != 1 or t.real.has(i) and t.real[i].done:
				continue
			var back := xf(l).affine_inverse()
			var s := size_of(l[4])
			if AABB(Vector3(-s.x * 0.5, -1.0, -s.y * 0.5), Vector3(s.x, tall_of(l[4]) + 1.0, s.y)).intersects_segment(back * a, back * b):
				if not t.real.has(i):
					_open(t, i)
				if not t.real.has(i):
					continue  # чертёж ещё складывается
				var r: Dictionary = t.real[i]
				_now(r)
				for q: Array in r.todo:
					r.ids.append(_put(q, r))
				r.todo = []
				_raised(r, true)
				r.done = true
				G.build.land(r.ids)
				_upset(t)
				return true
	return false


# --- картинка


## Порт издалека: детали дальних участков спят и не рисуются, вместо них - по одной сетке на участок. С моря город видно за полкилометра.
func _skyline(t: Town) -> void:
	var B := G.build
	if t.rim.is_empty():
		var parts: Array = [[t.v.port.xf, t.v.port.len]] + (t.v.port.get("wings", []) as Array)
		for q: Array in parts:
			var f := G.arr_xf(q[0])
			var x := -float(q[1]) * 0.5 - 36.0
			while x < float(q[1]) * 0.5 + 36.0:
				for z: float in [-44.0, -36.0, -28.0, -20.0, -12.0, -4.0, 4.0, 12.0, 20.0, 28.0, 36.0, 44.0]:
					for y: float in [-8.0, 2.0, 12.0, 22.0]:
						t.rim[Build.region_of(f * Vector3(x, y, z))] = true
				x += 8.0
	for k: Vector3i in t.rim:
		var r: Dictionary = B._regions.get(k, {})
		var need: bool = not r.is_empty() and (not r.live or not r.get("seen", false) or int(r.get("whole", 0)) > Time.get_ticks_msec()) and not (r.ids as Array).is_empty()
		var q: Dictionary = t.far.get(k, {})
		if need and _cooking == "" and int(q.get("n", -1)) != (r.ids as Array).size():
			var at := Vector3(k) * Build.REGION
			var list := []
			for id: int in r.ids:
				var p: Build.Piece = B.parts[id]
				if p.folk > 0 and not p.data.has("lot") and p.size.x * p.size.y * p.size.z > 0.03:
					list.append([p.item, Transform3D(p.xf.basis, p.xf.origin - at), p.size, p.data.duplicate()])
			if _ready_for(list):
				_cast(t, k, at, list, (r.ids as Array).size())
		if not q.is_empty() and q.node:
			(q.node as Node3D).visible = need


## Склеить участок порта в одну сетку в рабочем потоке: в главном это рывок на два-три кадра.
func _cast(t: Town, k: Vector3i, at: Vector3, list: Array, count: int) -> void:
	_cooking = "port"
	var id: String = t.v.id
	G.job(func() -> void:
		var m := bake(list, false, Vector2.ZERO, false, true) if not list.is_empty() else null
		(func() -> void:
			_cooking = ""
			if towns.get(id) != t:
				return
			var q: Dictionary = t.far.get(k, {})
			if not q.is_empty() and q.node:
				(q.node as Node).queue_free()
			t.far[k] = {"n": count, "node": _still(t, _painted(m), Transform3D(Basis.IDENTITY, at)) if m else null}).call_deferred())


## Пашня и огороды: сетки лепит поток, заново - только со сменой зимы. Изгородь рядом с игроком держит.
func _till(t: Town, me: Vector3) -> void:
	var list: Array = t.v.acres
	var cold := int(G.sky.season() == 3)
	if t.tilled != cold and _cooking == "":
		t.tilled = cold
		_cooking = "land"
		var id: String = t.v.id
		var at: Vector3 = t.v.p
		var bare: bool = cold == 1 or t.v.has("empty")
		var own := list.duplicate(true)  # лепят рабочие потоки, а пашню тем временем могут прирезать
		var parts: Array[Callable] = [func() -> ArrayMesh: return Acres.flat(own.filter(func(a: Array) -> bool: return int(a[5]) == 2), at, bare)]
		var seen: Array[float] = [0.0]  # до скольких метров видно; меньше нуля - наоборот, с какого места
		for a: Array in own:
			if int(a[5]) == 2:
				continue
			parts.append(func() -> ArrayMesh: return Acres.flat([a], at, bare))  # издали лоскутом, рядом - вскопанная земля
			seen.append(-Acres.NEAR)
			parts.append(func() -> ArrayMesh: return Acres.soil(a, at))
			seen.append(Acres.NEAR)
			if int(a[5]) == 0:
				parts.append(func() -> ArrayMesh: return Acres.hedge(a, at))
				seen.append(Acres.NEAR)
			for q: Array in Acres.patches(a) if not bare else []:
				parts.append(func() -> ArrayMesh: return Acres.crop(a, q, at))
				seen.append(Acres.NEAR + Acres.off(a, q))  # дальность меряют до середины куска, а лоскут сменяют по середине участка
				parts.append(func() -> ArrayMesh: return Acres.plants(a, q, at))
				seen.append(Acres.FEET)
		G.batch(parts, func(all: Array) -> void:
			_cooking = ""
			if towns.get(id) != t:
				return
			for n: Variant in t.land:
				if n is Node:
					(n as Node).queue_free()
			t.land = []
			for i in all.size():
				if all[i] == null or (all[i] as ArrayMesh).get_surface_count() < 1:
					continue
				# Кусков у большого села с сотню: ставим понемногу за кадр.
				G.post(func() -> void:
					if towns.get(id) != t or t.tilled != cold:
						return
					var n := _still(t, all[i], Transform3D(Basis.IDENTITY, at))
					if seen[i] < 0.0:
						n.visibility_range_begin = -seen[i]
					else:
						n.visibility_range_end = seen[i]
					t.land.append(n)), at)
	for i in list.size():
		var a: Array = list[i]
		if int(a[5]) == 1:
			continue
		var close := G.flat(me).distance_to(Vector2(a[0], a[1])) < 26.0
		if close == t.bars.has(i):
			continue
		if close:
			t.bars[i] = Acres.bars(a)
			t.node.add_child(t.bars[i])
			if G.player.active:
				break  # изгородь - десятки коробов: по одному двору за обход
		else:
			(t.bars[i] as Node).queue_free()
			t.bars.erase(i)


func _still(t: Town, m: ArrayMesh, at: Transform3D) -> MultiMeshInstance3D:
	var n := G.many()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = 1
	mm.set_instance_transform(0, at)
	n.multimesh = mm
	n.material_override = _coat(m)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.node.add_child(n)
	return n


## Камни вокруг цоколя у подробной модели. В саму модель они не входят: там их три ряда, а два нижних почти везде в земле, и половина всех
## граней дома рисовалась впустую. Кладём те, что видны, как у настоящего дома (Build.coat).
## Какие видны, смотрит рабочий поток: это сотня камней по четыре точки земли, и у большого дома кадр вставал на 28 мс. melt - камни проступают.
func _curb(t: Town, i: int, melt := false) -> void:
	if t.curb.has(i):
		(t.curb[i] as Node).queue_free()
		t.curb.erase(i)
	var l: Array = t.v.lots[i]
	var key: String = l[4]
	if Ruins.stage(key) > 0 or key[0] == "s" and not Houses.has(key) or bare(key) or Publics.is_key(key) or not G.has_mesh("p_curb_l"):
		return
	var f := xf(l) * SNUG
	if not G.player.active:
		_lay_curb(t, i, _visible_stones(key, f), melt)
		return
	var id := (t.fine[i] as Node).get_instance_id() if t.fine.get(i) != null else 0  # делу - номер, а не узел: см. G.rush
	G.rush(func() -> void:
		var open := _visible_stones(key, f)
		(func() -> void:
			# Пока считали, модель могли сменить или убрать: у новой камни свои.
			var lots: Array = t.v.get("lots", [])  # город могли разметить заново
			if is_instance_valid(t.node) and is_instance_id_valid(id) and is_same(t.fine.get(i), instance_from_id(id)) and not t.curb.has(i) and i < lots.size() and is_same(lots[i], l):
				_lay_curb(t, i, open, melt)).call_deferred())


static func _visible_stones(key: String, f: Transform3D) -> Array[Transform3D]:
	var foot := _foot(key)
	var open: Array[Transform3D] = []
	for q: Transform3D in Build.clad("block", Transform3D(Basis.IDENTITY, Vector3(0, -0.85, 0)), Vector3(foot.x, 1.7, foot.y), {})[1]:
		var x := f * q
		var low := 1e9
		for o: Vector3 in [Vector3(-0.6, 0, 0.3), Vector3(0.6, 0, 0.3), Vector3(-0.6, 0, 0.9), Vector3(0.6, 0, 0.9)]:
			var p := x * o
			low = minf(low, minf(G.world.height(p.x, p.z), G.world.top(p.x, p.z)))  # землю у дома могли и срезать
		if x.origin.y > low - 0.28:
			open.append(x)
	return open


func _lay_curb(t: Town, i: int, open: Array[Transform3D], melt: bool) -> void:
	if open.is_empty():
		return
	var n := _still(t, _stones(), open[0])
	n.multimesh.instance_count = open.size()
	for k in open.size():
		n.multimesh.set_instance_transform(k, open[k])
	n.material_override = G.mat("built")
	t.curb[i] = n
	if melt:
		Melt.show(n)
	_steps(t, i, n)


## Ступени, перила и стол на цоколе у подробной модели: у каждого участка свой уклон, поэтому в модель дома они не входят.
func _steps(t: Town, i: int, curb: MultiMeshInstance3D) -> void:
	var l: Array = (t.v.lots[i] as Array).duplicate()
	if int(l[6]) != 1:
		return
	var id := curb.get_instance_id()  # делу - номер, а не узел: см. G.rush
	G.rush(func() -> void:
		var list := pieces(l[4], i)
		(func() -> void:
			var c := instance_from_id(id) as Node
			if c == null or not is_instance_valid(t.node) or c.is_queued_for_deletion():
				return
			var front := _front(l, list, i, t.v.get("lots", []))
			if front.is_empty():
				return
			G.rush(func() -> void:
				var m := bake(front)
				(func() -> void:
					var o := instance_from_id(id) as Node
					if o == null or o.is_queued_for_deletion() or t.curb.get(i) != o:
						return
					var n := _still(t, m, xf(l) * SNUG)
					n.reparent(o)
					if G.player.active:
						Melt.show(n)).call_deferred())).call_deferred())


## Убрать камни цоколя вместе со ступенями.
static func _bare(curb: MultiMeshInstance3D) -> void:
	for n in curb.get_children():
		Melt.away(n)
	Melt.away(curb)


static var _low: ArrayMesh = null


## Камни цоколя с той же тенью у земли, что у всей модели, см. _nook.
static func _stones() -> ArrayMesh:
	if _low == null:
		Laps.asked(&"камни цоколя")
		var a := G.mesh("p_curb_l").surface_get_arrays(0)
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		_nook(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], c, 99.0)
		a[Mesh.ARRAY_COLOR] = c
		_low = ArrayMesh.new()
		_low.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return _low


## Модель дома на волос меньше самого дома: пока детали раскладываются, она прячется за ними, а не рябит сквозь стены.
const SNUG := Transform3D(Vector3(0.996, 0, 0), Vector3(0, 0.997, 0), Vector3(0, 0, 0.996), Vector3.ZERO)
const OVER := Transform3D(Vector3(1.004, 0, 0), Vector3(0, 1.003, 0), Vector3(0, 0, 1.004), Vector3.ZERO)  # а пока проступает поверх простой - на волос больше


static func _plot(l: Array, side: float) -> String:
	return "@%d,%d" % [floori(float(l[0]) / side), floori(float(l[2]) / side)]


## Место дома, его кучи и цоколь: считаются один раз, а не при каждой перерисовке города. Строк тут больше сотни, и на телефоне одна
## перерисовка стоила десятков миллисекунд.
func _spot(t: Town, i: int, l: Array) -> Dictionary:
	var q: Dictionary = t.spots.get(i, {})
	if not q.is_empty() and q.key == l[4] and q.y == l[1] and not q.bare:
		return q
	var f := xf(l)
	var key: String = l[4]
	q = {"key": key, "y": l[1], "bare": bare(key), "f": f, "at": Vector2(l[0], l[2]), "near": key + "#1" + _plot(l, PLOT), "far": key + "#3" + _plot(l, PLOT * 4.0), "lamp": key + "#2" + _plot(l, PLOT * 4.0), "shade": "~" + key + "#4", "lit": absi(hash([t.v.id, i])) % 10 < 7, "yard": Vector2i((Vector2(l[0], l[2]) / Yonder.SIDE).floor()), "girth": size_of(key).length() * 0.5 + 2.0}
	if not q.bare:
		q.base = "base_s" if key[0] in ["s", "p"] else "base_l"  # камень под домом - дюжина граней: весь город одной кучей, делить ради отсева незачем
		q.stone = f * _base(l)
		q.sunk = Transform3D(Basis.IDENTITY, Vector3(0, -0.06, 0)) * (q.stone as Transform3D)
	t.spots[i] = q
	return q


static func _put_in(groups: Dictionary, name: String, i: int, at: Transform3D) -> void:
	var g: Variant = groups.get(name)
	if g == null:
		g = [[], []]
		groups[name] = g
	g[0].append(i)
	g[1].append(at)


## Дом сменил вид: недоложенная раскладка уже врёт, начинаем её заново.
static func _upset(t: Town) -> void:
	t.calm = false
	t.sorting = {}
	t.dirty = true


const SORT := 400  # мкс на раскладку домов по кучам за кадр: дворов две с лишним сотни, и на ходу это каждые пять метров


func _sort(t: Town, me: Vector3) -> void:
	t.sorting = {"i": 0, "here": G.flat(me), "groups": {}, "seen": {}, "plain": {}, "shut": {}, "lots": t.v.get("lots", []), "hold": {}, "want": {}, "ready": t.fresh.duplicate()}
	_draw(t)


## Какой дом каким показать. Сперва по порциям раскладываем их по кучам, ничего не трогая, а потом картинка меняется вся разом.
func _draw(t: Town) -> void:
	var j: Dictionary = t.sorting
	var lots: Array = t.v.get("lots", [])
	if not is_same(lots, j.lots) or not t.node.is_inside_tree():
		t.sorting = {}  # город разметили заново
		t.dirty = true
		return
	var groups: Dictionary = j.groups
	var seen: Dictionary = j.seen
	var plain: Dictionary = j.plain
	var shut: Dictionary = j.shut
	var here: Vector2 = j.here
	var simple := BARE[clampi(G.opt.get("quality", 1), 0, 2)]
	var reach := FINE[clampi(G.opt.get("quality", 1), 0, 2)]
	var until := Time.get_ticks_usec() + G.us(SORT)
	for i in range(j.i, lots.size()):
		# Смотрим на часы у каждого дома: заслон и модель нового вида заводятся тут же, и восемь таких подряд занимали треть кадра.
		if i > int(j.i) and G.player.active and Time.get_ticks_usec() > until:
			j.i = i
			return
		var l: Array = lots[i]
		if int(l[6]) != 1 and not t.stay.has(i) or not cooked(l[4]) or t.going.has(i) or t.real.has(i) and t.real[i].get("seen", false):
			continue
		var spot := _spot(t, i, l)
		var f: Transform3D = spot.f
		var gap := here.distance_to(spot.at)
		if gap < SCREEN and _cover(l[4]) != null:
			shut[i] = l[4]
		var fine := gap < reach
		if fine:
			seen[i] = l[4]
			if gap < Shade.REACH + 15.0:  # дальше тени уже нет
				_put_in(groups, spot.shade, i, f)
		# Проступающую подробную модель держит простая, пока та не проявится вся.
		if not fine or t.rising.has(i) or t.fine.get(i) == null and t.plain.has(i) and G.player.active:
			plain[i] = true
			if gap < simple or not Yonder.keeps(t, j, i, spot, gap):
				_put_in(groups, spot.near if gap < simple else spot.far, i, f)
		if not spot.bare:
			# Плиты обвеса лежат вровень с общим камнем: он уходит под них, иначе рябит.
			var sunk: bool = t.real.has(i) and t.real[i].has("trim")
			_put_in(groups, spot.base, -1 - i if sunk else i, spot.sunk if sunk else spot.stone)
		if t.lit and spot.lit:
			_put_in(groups, spot.lamp, i, f)
	j.i = lots.size()
	if not G.turn(&"город"):
		return
	t.sorting = {}
	Laps.made(&"картинка города")
	for i: int in shut:
		if not t.cover.has(i) or (t.cover[i] as OccluderInstance3D).occluder != _cover(shut[i]):
			if t.cover.has(i):
				(t.cover[i] as Node).free()
			t.cover[i] = Cover.hang(t.node, _cover(shut[i]), xf(lots[i]))
	for i: int in seen:
		if t.going.has(i) or t.real.has(i) and t.real[i].get("seen", false) or lots[i][4] != seen[i]:
			t.dirty = true  # пока раскладывали, дом стал настоящим или другим
			continue
		var f := xf(lots[i])
		var one: MultiMeshInstance3D = t.fine.get(i)
		if one == null or one.multimesh.mesh != model(seen[i])[0]:
			if one:
				one.queue_free()
			var late: bool = one == null and plain.has(i) and t.plain.has(i) and G.player.active
			one = _still(t, model(seen[i])[0], f * (OVER if late else SNUG))
			t.fine[i] = one
			_curb(t, i, late)
			if late:
				t.rising[i] = true
				Melt.show(one, func() -> void:
					one.multimesh.set_instance_transform(0, f * SNUG)
					t.rising.erase(i)
					t.dirty = true)
	for i: int in t.fine.keys():
		if not seen.has(i):
			if plain.has(i) and G.player.active:
				(t.fine[i] as MultiMeshInstance3D).multimesh.set_instance_transform(0, xf(lots[i]) * OVER)
				Melt.away(t.fine[i])
				if t.curb.has(i):
					_bare(t.curb[i])
			else:
				(t.fine[i] as Node).queue_free()
				if t.curb.has(i):
					(t.curb[i] as Node).queue_free()
			t.curb.erase(i)
			t.fine.erase(i)
			t.rising.erase(i)
	t.plain = plain
	_hang(t)
	for i: int in t.cover.keys():
		if not shut.has(i):
			(t.cover[i] as Node).free()
			t.cover.erase(i)
	for name: String in t.mm.keys():
		if not groups.has(name):
			(t.mm[name] as Node).queue_free()
			t.mm.erase(name)
			t.sums.erase(name)
			t.order.erase(name)
	for name: String in groups:
		t.order[name] = groups[name][0]
		var n: MultiMeshInstance3D = t.mm.get(name)
		if n == null:
			n = G.many()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			var bare := name.trim_prefix("~").get_slice("@", 0)
			mm.mesh = G.mesh(Build.far_mesh("ashlar", "p_ashlar")) if bare == "base_s" else G.mesh(Build.far_mesh("block", "p_block")) if bare == "base_l" else model(bare.get_slice("#", 0))[int(bare.get_slice("#", 1))]
			n.multimesh = mm
			n.material_override = G.mat("caster" if name.begins_with("~") else "multi:plain") if name.begins_with("~") or bare.ends_with("#2") else _coat(mm.mesh)
			t.node.add_child(n)
			Shade.cast(n, name.begins_with("~"), name.begins_with("~"))
			t.mm[name] = n
		var sum := hash(groups[name][0])
		if t.sums.get(name, 0) == sum:
			continue
		t.sums[name] = sum
		var list: Array = groups[name][1]
		n.multimesh.instance_count = list.size()
		for i in list.size():
			n.multimesh.set_instance_transform(i, list[i])
	Yonder.settle(t, j)


# --- рост


## Заложить следующий дом, если место под него есть. true - артель занята им.
func build_next(v: Dictionary) -> bool:
	var t: Town = towns.get(v.id)
	if t == null or t.busy or G.sky.time < float(v.get("lot_at", 0.0)) and not v.has("next_lot"):
		return false
	var lots: Array = v.get("lots", [])
	var pick := -1
	if v.has("next_lot") and int(lots[int(v.next_lot)][6]) == 0:
		pick = int(v.next_lot)  # место расчищено нарочно под этот дом
	else:
		for i in lots.size():
			if int(lots[i][6]) == 0:
				pick = i
				break
	if pick < 0:
		return false
	v.erase("next_lot")
	v.lot_at = G.sky.time + 0.35
	v.lot = pick
	var l: Array = lots[pick]
	var f := xf(l)
	var list := []
	if not bare(l[4]):
		for one: Transform3D in _slabs(l):
			list.append(["ashlar" if (l[4] as String)[0] in ["s", "p"] else "block", f * Transform3D(Basis.IDENTITY, one.origin), one.basis.get_scale(), {}])
	for q: Array in pieces(l[4]):
		list.append([q[0], f * (q[1] as Transform3D), q[2], q[3]])
	v.queue = list
	v.site = f.origin
	return true


## Дом с участка достроен: дальше он живёт как остальные.
func finished(v: Dictionary) -> void:
	var i := int(v.lot)
	v.erase("lot")
	var l: Array = v.lots[i]
	l[6] = 1
	var t: Town = towns.get(v.id)
	if t == null:
		return
	var ids := []
	var back := xf(l).affine_inverse()
	var s := size_of(l[4]) * 0.5
	var front := s.y + Houses.fore(Houses.id_of(l[4])) + 1.0 if Houses.has(l[4]) else s.y + (2.5 if (l[4] as String).ends_with("3") else 1.8)  # у дома в два этажа спереди ещё лестница с перилами
	for id in G.build.structure.near(Vector3(l[0], float(l[1]) + 2.0, l[2]), 9.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and not p.data.has("lot"):
			var o := back * p.xf.origin
			if absf(o.x) < s.x + 0.7 and o.z < s.y + 1.8 and o.z > -front:
				p.data.lot = "%s:%d" % [v.id, i]
				ids.append(id)
	G.build.handed(ids)
	G.build.pin(ids)
	t.real[i] = {"ids": ids, "todo": [], "rest": [], "loft": [], "done": true, "seen": true, "core": ids.size(), "r": s.length() + 1.0, "warm": [], "fires": []}
	_upset(t)
	v.moved = float(v.get("moved", 0.0)) + 0.3  # в новый дом переедет семья: своя или от соседей
