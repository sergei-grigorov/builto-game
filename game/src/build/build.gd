class_name Build
extends Node3D
## Постройки: каждая деталь отдельно - бревно, кирпич, окно. Держатся по весу и опорам, рушатся по-настоящему.

const REGION := 16.0
const NOWHERE := Vector3i(1 << 29, 0, 0)
const SHORT := 0.55  # короче - обрубок, в стене не держится
const MID: Array[String] = ["f_ladder", "f_wheel", "f_lantern_wall", "f_wellhead", "f_shelf", "sconce"]
const TILTS: Array[float] = [0.0, 30.0, 45.0, 60.0, -30.0, -45.0]


class Piece:
	var id: int
	var item: String
	var xf: Transform3D:  # середина детали
		set(v):
			xf = v
			_touch()
	var size: Vector3
	var stuff: String
	var mesh: String
	var fix := ""
	var data: Dictionary = {}:
		set(v):
			data = v
			_touch()
	var hp := 100.0:
		set(v):
			hp = v
			_touch()
	var rk: Vector3i
	var owner_id := -1
	var body: StaticBody3D = null  # тело участка, в котором лежит её форма
	var node: Node3D = null
	var extra := 0  # чего нет у модели дома: 1 - цоколь и крыльцо участка, 3 - фонарь и прочее навесное
	var den := NOWHERE  # чья картинка её рисует: своего участка (rk) или дома целиком, см. house
	var pre := 0  # что о ней уже сделано вместе со всем домом, см. Bulk
	var hid := false  # вместо дома стоит модель: деталь есть, но её не рисуют, см. Swap
	var nailed := false:
		set(v):
			nailed = v
			_touch()
	var folk := 0:  # чьей деревни
		set(v):
			folk = v
			_touch()
	var v: Vehicle = null  # судно, к которому прикручена
	var view: RefCounted = null  # готовая сетка детали своей формы (Shaped)
	var away: RefCounted = null  # она же издали, попроще
	var looks: Dictionary = {}  # готовый вид для MultiMesh: подробность -> [[модель, числа]]
	var looks_xf: Transform3D
	var looks_size: Vector3
	var looks_mesh := ""
	var looks_paint := ""
	var pack: Pack = null  # с кем вместе лежит в записи
	var dealt := false  # какой из похожих сеток её рисовать, уже решено, см. _deal
	var known: Array = []  # вес и прочность, если их уже счёл рабочий поток, см. draw

	func _touch() -> void:
		if pack:
			pack.stale = true


## Соседи по номеру, готовые к записи: пока ни одного не тронули, байты прежние.
class Pack:
	var ids: Array[int] = []
	var inner := []  # содержимое (сундук, дверь, надпись) меняют изнутри, поэтому его сверяют по key перед каждой записью
	var key := 0
	var stale := true  # кого-то добавили, убрали, сдвинули, повредили, прибили или сменили хозяина
	var many := 0  # сколько деталей легло в bytes
	var bytes := PackedByteArray()


var parts: Dictionary = {}  # id -> Piece
var _packs: Dictionary = {}  # id >> 5 -> Pack
var structure := BuiltoStructure.new()
var keels: Array[int] = []  # заложенные суда
var _next := 1
var _regions: Dictionary = {}  # Vector3i -> {body, bodies, ids, mm, dirty}
var _shapes: Dictionary = {}
var _dirty: Dictionary = {}
var _doom: Dictionary = {}  # id -> секунды до падения
var _push: Dictionary = {}
var _tick := 0.0
var _todo: Dictionary = {}  # участки, которые пора перерисовать
var _beat: Array = []  # участки, до которых в этом обходе ещё не дошли, см. _patrol
var _step := 1
var _asleep: Array = []  # кого в этом обходе пора разбудить: [расстояние, участок]
var _waking: Array = []  # участки, что встают вдали: [место, номера, сколько уже]
var _rousing := false
var _slow: Dictionary = {}  # участок, который перерисовывается порциями
var _held: Dictionary = {}  # участок -> собранный, но его окна или рубленые брёвна ещё лепит рабочий поток: остальных он не держит
var _creak := 0.0
var _under := -1
var rig := Rig.new()
var lifting := false  # корпус целиком переходит в судно
var flow := false  # дом раскладывается: формы копятся в теле вне мира и входят в него разом, см. land
var stream := false  # сворачивается дом квартала: детали уходят потоком
var _loosed := PackedInt32Array()  # соседи выбитых подпорок


func _ready() -> void:
	add_child(rig)
	if structure.has_method(&"twin"):
		structure.call(&"twin")


static func region_of(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / REGION), floori(p.y / REGION), floori(p.z / REGION))


static func _props(p: Piece) -> Vector4:
	if not p.known.is_empty():
		return p.known[0]
	var s: Dictionary = Items.STUFF[p.stuff]
	var d: Dictionary = Items.get_def(p.item)
	var fill: float = d.part.get("fill", 1.0) if d.has("part") else 1.0
	if Shaped.of(p.data):
		# Остов судна гнуто-клеёный: его ломают топором, камнями и огнём, а не собственным весом.
		var m := Shaped.volume(p.size, p.data) * float(s.rho)
		return Vector4(maxf(m, 0.5), 1e8, 1e8, maxf(m * 12.0, 2000.0))
	if p.data.has("st"):
		return Vector4(Cargo.weight(p.data.st) + 1.0, 1e7, 1e7, 4000.0)
	var vol := p.size.x * p.size.y * p.size.z
	if p.data.has("slat"):
		vol *= minf(1.0, 0.04 / p.size.y)  # лист нарисован толще настоящей доски
	var mass: float = vol * float(s.rho) * fill
	if str(p.data.get("trim", "")).begins_with("rail"):
		mass *= 0.4  # перила - столбики и поручень, а не щит
	if d.get("c", "") == "home" or d.get("c", "") == "machine":
		mass = float(p.data.get("kg", float(d.w) * 2.0))
	if p.item == "mast":
		# В степсе на киле мачта стоит намертво, на палубе её держат только клинья.
		return Vector4(vol * float(s.rho) * 0.6, 1e8, 1e8, 40000.0 if p.data.get("step", "") == "keel" else 6000.0)
	var h := maxf(minf(p.size.y, p.size.z), 0.05)
	var b := maxf(p.size.y, p.size.z)
	var firm := 4.0 * float(p.data.get("cab", 1)) if p.folk > 0 or p.data.has("cab") else 1.0  # жители и строители отряда подбирают прямослойное дерево: полы не трещат
	var loose: bool = p.data.has("slat") and not p.data.has("firm")
	var tie := 4.0 if p.nailed else 1.6 if p.data.has("pegs") else 1.0
	if firm > 1.0 and p.nailed and p.item == "beam":
		# Балки, подкосы и кронштейны несут весь пол, когда он разобран на доски.
		firm *= 2.0
		tie *= 1.6
	if p.data.has("sev") or loose:
		tie = 1.0
	return Vector4(maxf(mass, 0.5), float(s.bend) * b * h * h * firm, float(s.crush) * maxf(0.02, minf(p.size.x, 1.0) * p.size.z), float(s.joint) * (0.2 if p.data.has("sev") else 1.0) * (0.1 if loose else 1.0) * tie * clampf(vol * 30.0, 0.35, 3.0))


## Сколько килограммов держит метр опоры под деталью: подрубленную стену сомнёт её же вес.
static func _press(p: Piece) -> float:
	if not p.known.is_empty():
		return p.known[1]
	if p.data.has("poly") or p.fix != "" or Shaped.of(p.data):
		return 1e6
	return float(Items.STUFF[p.stuff].press) * (1.5 if p.nailed else 1.0) * float(p.data.get("cab", 1))


## Отдать деталь расчёту прочности.
func _weigh(p: Piece) -> void:
	if p.pre & WEB:
		_culled += 1
	p.pre &= ~WEB  # в готовом куске она уже не та
	var h: Array = p.known[2] if p.known.size() > 2 else Build._heft(p)
	structure.add(p.id, h[0], h[1], _props(p), h[2] or _grounded(p), _press(p), h[3], h[4])
	if int(h[5]) and structure.has_method("set_loose"):
		structure.set_loose(p.id, h[5])


# --- дом одним куском

enum { WEB = 1, LUMP = 2, FIRM = 4 }  # прочность уже сосчитана; форма войдёт в тело дома; стоит на земле


## Дом, приготовленный рабочим потоком: его прочность со всеми связями и списки форм по участкам. Детали ставят по-прежнему порциями, но соседей им
## больше не ищут и форм по одной не заводят: и то и другое входит в мир в конце, см. raise.
class Bulk:
	var all: Array[Piece] = []  # по порядку номеров внутри куска
	var web: RefCounted = null  # ещё ни с чем не связанная BuiltoStructure
	var lumps: Dictionary = {}  # [участок, окна ли это] -> детали, чьи формы лягут в одно тело. Окна отдельно: им потом заводят узлы
	var at := 0  # сколько деталей участка уже в телах
	var ids := PackedInt32Array()  # под какими номерами детали встали, и какие из них на земле: собирается частями
	var firm := PackedInt32Array()
	var culled := -1  # при каком _culled собирали: с тех пор кого-то убрали - собираем заново
	var loose := false  # поставлен, но с соседями ещё не связан


## Мира не трогает. list - [деталь, не касается ли земли]. null - ядро старое, ставим по одной.
static func kit(list: Array) -> Bulk:
	if not ClassDB.class_has_method(&"BuiltoStructure", &"add_many"):
		return null
	var k := Bulk.new()
	var ids := PackedInt32Array()
	var rows := PackedFloat32Array()
	var flags := PackedByteArray()
	for q: Array in list:
		var p: Piece = q[0]
		if p.known.size() < 3 or Rig.soft(p):
			continue
		var h: Array = p.known[2]
		var b := (h[0] as Transform3D).basis
		var o := (h[0] as Transform3D).origin
		var s: Vector3 = h[1]
		var m := _props(p)
		ids.append(k.all.size())
		rows.append_array([b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, o.x, o.y, o.z, s.x, s.y, s.z, m.x, m.y, m.z, m.w, _press(p)])
		flags.append(int(h[2]) | int(h[3]) << 1 | int(h[4]) << 2 | int(h[5]) << 3)
		k.all.append(p)
		p.pre = WEB
		if not p.data.has("poly") and not Shaped.of(p.data) and p.mesh != "p_trestle" and not p.fix in ["lamp", "lashed", "sling"] and not p.data.get("form", "") in ["mech", "oars", "boat"]:
			p.pre |= LUMP
			(k.lumps.get_or_add([region_of(p.xf.origin), false], []) as Array).append(p)
		elif p.data.has("poly") and not Fitted.simple(p).is_empty():
			p.pre |= LUMP
			(k.lumps.get_or_add([region_of(p.xf.origin), true], []) as Array).append(p)
	k.web = BuiltoStructure.new()
	k.web.call(&"add_many", ids, rows, flags)
	return k


const BODY := 24  # форм в одном теле дома
const LISTED := 100  # деталей в списке за раз
const KNIT := 32  # деталей, которым за раз ищут соседей
var _culled := 0  # сколько раз трогали деталь, чью прочность ещё не ввели


## Ввести дом в мир: сперва прочность, потом тела участков. Правда - всё на месте. whole - сразу, а не понемногу за кадр.
## Каждый приём короток: список и связи - частями, тела - не больше BODY форм. Физика при каждой новой форме пересчитывает тело целиком, и
## две сотни форм в одном теле стоили кадру до двадцати миллисекунд.
## us - сколько мкс телефона на это есть: приёмы идут друг за другом, пока оно не вышло. По одному приёму за кадр большой дом входил две сотни
## кадров, и к трактиру подбегали раньше.
func raise(k: Bulk, whole := false, us := 4000) -> bool:
	var until := Time.get_ticks_usec() + G.us(us)
	while k.web:
		var lap := Laps.open()
		if k.culled != _culled or whole:
			k.culled = _culled
			k.ids = PackedInt32Array()
			k.firm = PackedInt32Array()
		var most := k.all.size() if whole else mini(k.all.size(), k.ids.size() + LISTED)
		for i in range(k.ids.size(), most):
			var p := k.all[i]
			var on: bool = p.pre & WEB != 0 and p.id > 0 and is_same(parts.get(p.id), p)
			k.ids.append(p.id if on else -1)  # тронули, пока раскладывали: её считают отдельно или уже нет
			if on and p.pre & FIRM:
				k.firm.append(p.id)
		Laps.shut(&"люди: quarter, тела: список", lap)
		if k.ids.size() == k.all.size():
			lap = Laps.open()
			for p in k.all:
				p.pre &= LUMP
			if structure.has_method(&"lay"):
				structure.call(&"lay", k.web, k.ids)
				structure.call(&"ground_all", k.firm)
				k.loose = true
			else:
				structure.call(&"join", k.web, k.ids)
				for id in k.firm:
					structure.set_grounded(id, true)
			k.web = null
			Laps.shut(&"люди: quarter, тела: прочность", lap)
		if not whole and Time.get_ticks_usec() > until:
			return false
	if k.loose:
		var lap := Laps.open()
		while not structure.call(&"knit", KNIT):
			if not whole and Time.get_ticks_usec() > until:
				Laps.shut(&"люди: quarter, тела: связи", lap)
				return false
		k.loose = false
		Laps.shut(&"люди: quarter, тела: связи", lap)
		if not whole and Time.get_ticks_usec() > until:
			return false
	while not k.lumps.is_empty():
		var key: Array = k.lumps.keys()[0]
		var rk: Vector3i = key[0]
		var r: Dictionary = _regions.get(rk, {})
		var list: Array = k.lumps[key]
		if r.is_empty() or not r.live or r.has("waking"):
			# Участок спит или встаёт сам: он заведёт формы всех своих деталей, см. _wake_region.
			_give_up(k, key, r)
			continue
		var lap := Laps.open()
		var body := _slab(r, rk)
		var map: Dictionary = body.get_meta("map")
		while k.at < list.size() and map.size() < BODY:
			var p: Piece = list[k.at]
			k.at += 1
			p.pre = 0
			if p.owner_id >= 0 or p.node != null or p.id <= 0 or not is_same(parts.get(p.id), p):
				continue
			p.body = body
			p.owner_id = body.create_shape_owner(body)
			var pane: Array = Fitted.pane(p) if key[1] else [p.xf, p.size]
			body.shape_owner_set_transform(p.owner_id, pane[0])
			body.shape_owner_add_shape(p.owner_id, _shape(pane[1]))
			map[p.owner_id] = p.id
		Laps.shut(&"люди: quarter, тела: формы", lap)
		lap = Laps.open()
		if map.is_empty():
			(r.bodies as Array).erase(body)
			body.free()
		else:
			add_child(body)
		Laps.shut(&"люди: quarter, тела: ввод тела", lap)
		if k.at >= list.size():
			k.at = 0
			k.lumps.erase(key)
		if not whole and Time.get_ticks_usec() > until and not k.lumps.is_empty():
			return false
	return true


func _give_up(k: Bulk, key: Array, r: Dictionary) -> void:
	k.at = 0
	for p: Piece in k.lumps[key]:
		p.pre = 0
		if not r.is_empty() and r.live and not r.has("waking") and p.owner_id < 0 and p.node == null and p.id > 0 and is_same(parts.get(p.id), p):
			_embody(p, r)
	k.lumps.erase(key)


const HEEL := 16  # шпангоут стоит на киле врубленной пяткой, см. structure.hpp


## Какой её видит расчёт: [место, размер, держится ли сама, кровля ли, пришита ли, чем не держится]. Мира не трогает.
static func _heft(p: Piece) -> Array:
	if p.fix == "lamp" and (p.data.has("how") or p.data.has("hold")):
		# Подвешенное держится за своё (Fixture) и само никого не подпирает.
		return [p.xf, Vector3.ONE * 0.04, true, false, false, 0]
	if Nooks.light(p.data, p.item, p.size):
		# Картина, шкаф, камин стен не подпирают и сами под ними не ломаются. Упадут, когда под ними или за ними пусто: см. _topple.
		return [p.xf, Vector3.ONE * 0.04, true, false, false, 0]
	var thin := p.stuff == "wood" and p.fix == "" and Mason.sheet(p.size)
	var pinned := thin and (p.nailed or p.data.has("pegs")) and not p.data.has("slat")
	# Клин достаёт до бревна и через щель: обшивка ложится на круглые брёвна не всей плоскостью.
	var size := p.size + Vector3.ONE * 0.10 if pinned else p.size
	if p.data.has("slat") and p.nailed:
		size.y += 0.10  # лист доставал до балок гвоздями, и доски достают
	if p.data.get("form", "") == "keel":
		size.z = maxf(size.z, float(p.data.get("w", 0.3)) * 1.7)  # стоит на кильблоках
	var xf := p.xf
	var sev := int(p.data.get("sev", 0))
	if sev:
		# Перерубленный конец ни на что не опирается: остриё соседа только касается.
		var off := maxf(0.06, minf(maxf(p.size.y, p.size.z) * 0.75, p.size.x * 0.4) * 0.5 if p.data.has("tips") else 0.0)
		var a := off if sev & 1 else 0.0
		var b := off if sev & 2 else 0.0
		if size.x - a - b > 0.1:
			size.x -= a + b
			xf = xf * Transform3D(Basis.IDENTITY, Vector3((a - b) * 0.5, 0, 0))
	return [xf, size, false, Items.get_def(p.item).get("part", {}).get("roof", false), pinned, _loose(p, sev) | (HEEL if p.data.get("form", "") == "rib" else 0)]


enum { LAID = 1, SEVERED = 2, STUB = 4, BOARD = 8 }  # то же, что в core/structure


## Чем деталь не держится. Бревно в стене лежит на нижнем и на верхнем не висит; перерубленное держится за один конец, только пока
## короткое; вырубленное с обеих сторон скатывается.
static func _loose(p: Piece, sev: int) -> int:
	if p.stuff != "wood" or p.fix != "" or p.data.has("poly") or Shaped.of(p.data) or p.data.has("nook"):
		return 0
	var out := SEVERED if sev else 0
	if p.data.has("slat") and not p.data.has("firm") or not p.nailed and (sev or not p.data.has("pegs")) and minf(p.size.y, p.size.z) > 0.09:
		out |= LAID
		if sev == 3:
			out |= STUB
	if p.data.has("slat") and not p.data.has("firm") or p.nailed and p.item == "beam" and (p.folk > 0 or p.data.has("cab")):
		out |= BOARD
	return out


## Широкий настил - на самом деле доски: снимают и рубят по одной. Возвращает ту, что под рукой.
func strip(p: Piece, at: Vector3) -> Piece:
	if not Flooring.wide(p) or not parts.has(p.id):
		return p
	var best: Piece = null
	var least := INF
	for q in Flooring.split(p, at):
		var o := q.xf.affine_inverse() * at
		var d := maxf(0.0, absf(o.z) - q.size.z * 0.5) + maxf(0.0, absf(o.x) - q.size.x * 0.5)
		if d < least:
			least = d
			best = q
	fresh(best)
	return best


var aloft := false  # ставим заведомо выше земли: не искать под деталью грунт, это дороже всего остального


func _grounded(p: Piece) -> bool:
	if p.data.get("tree", false) or p.data.get("stack", false) or p.fix == "lamp" and (p.data.has("how") or p.data.has("hold")):
		return true
	if p.data.get("form", "") == "keel" and float(p.data.get("legs", 0.0)) > 0.0 or p.data.has("scaf") and p.data.has("foot"):
		return true
	if aloft:
		return false  # после меток: печь под трубой - огонь, а не деталь, и без метки труба дома повисла бы ни на чём
	var h := p.size * 0.5
	for x: float in [-0.92, -0.45, 0.0, 0.45, 0.92]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-0.7, 0.7]:
				var q := p.xf * Vector3(x * h.x, y * h.y, z * h.z)
				if q.y <= p.xf.origin.y + 0.02 and G.world.density(q) > -0.16:
					return true
	return false


## Поставить деталь. data - содержимое сундука, надпись, форма проёма и прочее.
func add(item: String, xf: Transform3D, size: Vector3, data: Dictionary = {}, calm := false) -> int:
	var d: Dictionary = Items.get_def(item)
	if data.has("fire") and not d.has("part"):
		Rooms.kindle(item, xf, data)  # очаг из чертежа комнаты - огонь, а не деталь
		return -1
	return place(draw(item, xf, size, data), calm)


## Деталь, которую осталось поставить (place). Мира не трогает: дома города так готовит рабочий поток. sure - сразу счесть вес и прочность.
static func draw(item: String, xf: Transform3D, size: Vector3, data: Dictionary, sure := false) -> Piece:
	var d: Dictionary = Items.get_def(item)
	var p := Piece.new()
	p.item = item
	p.xf = xf.orthonormalized()
	p.size = size
	var dp: Dictionary = d.get("part", {"stuff": "wood", "mesh": "p_plank"})
	p.stuff = dp.stuff
	if data.has("poly"):
		p.stuff = "wood"
	if data.get("form", "") == "keel" and not data.has("rid"):
		data.rid = Rig.fresh()
	p.mesh = dp.mesh
	p.fix = dp.get("fix", d.get("fit", ""))
	p.data = data
	p.nailed = data.get("nail", false)
	p.folk = data.get("folk", 0)
	p.hp = clampf(size.x * size.y * size.z * float(Items.STUFF[p.stuff].rho) * 0.9, 18.0, 260.0)
	if sure:
		p.known = [_props(p), _press(p)]
		p.known.append(_heft(p))
	return p


## Какой из похожих сеток её рисовать: у камней их три, доски двух цветов. n - любой номер, лишь бы у соседей разный.
static func _deal(p: Piece, dp: Dictionary, n: int) -> void:
	p.dealt = true
	if dp.has("vary"):
		p.mesh += str(n % int(dp.vary))
	elif dp.has("alt") and n % 3 == 0:
		p.mesh = dp.alt
	elif p.data.has("alt"):
		p.mesh = "p_plank2" if int(p.data.alt) else dp.mesh  # кусок той же доски - того же цвета
	elif p.item == "plank" and n % 2 == 0:
		p.mesh = "p_plank2"


## Одеть детали дома заранее, в рабочем потоке: из чего сложится их вид при такой подробности. Участку останется сложить готовые числа.
## Сколько краски на участке, знает только он сам: если рядом крашеный сосед, вид посчитается по-старому, на месте.
static func preview(all: Array[Piece], lods: Array[int], puffs: Array[bool]) -> void:
	var paint := tinted(all)
	for i in all.size():
		var p := all[i]
		if not p.dealt:
			_deal(p, Items.get_def(p.item).get("part", {"stuff": "wood", "mesh": "p_plank"}), i)
		if p.data.has("poly") or Rig.soft(p) or p.fix in ["lashed", "sling"] or p.fix == "lamp" and p.data.has("how") or Shaped.of(p.data) or Notch.of(p.data) or p.data.has("nook") or p.item == "trough":
			continue
		p.looks.clear()
		p.looks_xf = p.xf
		p.looks_size = p.size
		p.looks_mesh = p.mesh
		p.looks_paint = _tone(p)
		p.looks[LID] = _lid(p)
		for lod in lods:
			var look := []
			for puff in puffs:
				if look.is_empty() or PATCH.has(p.item):  # пухлость есть только у кровли
					look = _look(p, lod, true, paint, puff)
				p.looks[_kind(lod, puff, true, paint)] = look


## Чего не хватает модели дома рядом с настоящим: кучи тех деталей, каких в ней нет, теми же сетками и на тех же местах. laid - ступени и
## камни цоколя у модели уже свои. Мира не трогает.
static func extras(all: Array[Piece], painted: bool, laid: bool) -> Array:
	var out := []
	var kind := _kind(2, false, true, painted)
	for p in all:
		if p.extra == 0:
			continue
		for e: Array in p.looks.get(kind, []):
			var m: String = e[0]
			if m.begins_with("~") or p.extra == 1 and laid and not m.begins_with("p_flag"):
				continue
			out.append([m, e[1], 16 if painted else 12])
	return out


## Есть ли в доме краска: тогда цвет несёт каждая его деталь.
static func tinted(all: Array[Piece]) -> bool:
	return all.any(func(p: Piece) -> bool: return p.data.has("paint") or p.data.has("back"))


static func _kind(lod: int, puff: bool, clad_: bool, painted: bool) -> int:
	return lod * 8 + (4 if puff else 0) + (2 if clad_ else 0) + (1 if painted else 0)


## Поставить готовую деталь.
func place(p: Piece, calm := false) -> int:
	Laps.made(&"деталь")
	var item := p.item
	var data := p.data
	var veiled := p.hid
	if _regions.has(p.den) and (_regions[p.den].get("still", []) as Array).has(p):
		_regions[p.den].still.erase(p)
		p.hid = true  # на картинке дома она уже есть: перерисовывать нечего
	var dp: Dictionary = Items.get_def(item).get("part", {"stuff": "wood", "mesh": "p_plank"})
	p.id = _next
	_next += 1
	if not p.dealt:
		Build._deal(p, dp, p.id)
	parts[p.id] = p
	if data.has("keel") or data.get("form", "") == "keel":
		Yard.changed(p, true)
	if not _packs.has(p.id >> 5):
		_packs[p.id >> 5] = Pack.new()
	p.pack = _packs[p.id >> 5]
	p.pack.ids.append(p.id)
	p.pack.stale = true
	p.rk = region_of(p.xf.origin)
	var r := _region(p.rk)
	r.ids.append(p.id)
	if p.den == NOWHERE or not _regions.has(p.den):
		p.den = p.rk
	var d: Dictionary = _regions[p.den]
	if p.den != p.rk:
		d.ids.append(p.id)
		d.walls += 1
		if PATCH.has(item):
			d.roof = true
		if r.live and not r.get("ready", false) and not r.dirty:
			_hush(r)  # самому участку рисовать нечего, но что он уже показан, спрашивают вещи и валики у стен
	if Footing.counts(p):
		r.roots[p.id] = true
	if p.folk == 0 or data.has("trek") or data.has("tent"):
		r.free.append(p.id)  # не деревенское: такое люди обходят, см. Detour
		r.rev += 1
	r.walls += 1  # по этим числам Detour узнаёт, что стены на участке уже другие: rev - не деревенские, walls - любые
	if data.get("form", "") == "keel":
		keels.append(p.id)
	if data.has("lot"):
		r.solo = true
	if PATCH.has(item):
		r.roof = true
	if Rig.soft(p):
		p.known = []
		rig.dirty = true
		p.hid = veiled
		return p.id
	if p.pre & WEB:
		if _grounded(p):
			p.pre |= FIRM
	else:
		_weigh(p)
	p.known = []
	if r.live and p.pre & LUMP:
		if not p.hid:
			_hush(d)
	elif r.live:
		var urgent: bool = d.dirty and not d.get("calm", false)
		_embody(p, r)
		if calm and not urgent and not p.hid:
			_hush(d)
	elif p.den != p.rk and not p.hid:
		_hush(d)
	if not calm:
		_dirty[p.id] = true
	if G.world != null and Flora.low(p):
		r.low[p.id] = true
		r.erase("rows")
		if G.flora and G.player and G.player.active:
			G.flora.floor_laid(p.xf.origin)
	p.hid = veiled
	return p.id


var _loud := true  # появился участок, который ждать не может: очередь смотрят в этом же кадре


## Участок изменился.
func _soil(r: Dictionary) -> void:
	_loud = true
	r.erase("stash")
	r.dirty = true
	_todo[r.k] = true


## Перерисовать участок, где стоит деталь.
func fresh(p: Piece) -> void:
	if _regions.has(p.den):
		_regions[p.den].erase("first")
		_hush(_regions[p.den])


## Детали идут потоком (раскрывается или сворачивается дом квартала): участок перерисуем разом, когда поток кончится.
func _hush(r: Dictionary) -> void:
	var was := _loud
	_soil(r)
	_loud = was  # может и подождать
	r.calm = true
	r.hot = Engine.get_process_frames()


## Какие картинки рисуют эти детали: номер самой новой на каждой. Номера только растут, и картинка с ней уже показывает и остальные.
func _last(ids: Array) -> Dictionary:
	var out := {}
	for id: int in ids:
		if parts.has(id):
			var k := (parts[id] as Piece).den
			out[k] = maxi(id, int(out.get(k, -1)))
	return out


## На каких участках эти детали стоят.
func _sites(ids: Array) -> Dictionary:
	var out := {}
	for id: int in ids:
		if parts.has(id):
			out[(parts[id] as Piece).rk] = true
	return out


## Накопленные формы входят в мир: физика считает тело один раз, а не на каждой детали.
func _land(r: Dictionary) -> void:
	var b: StaticBody3D = r.get("raw")
	r.erase("raw")
	if b and not b.is_inside_tree():
		add_child(b)


func land(ids: Array) -> void:
	for k: Vector3i in _sites(ids):
		_land(_regions[k])


const AT_HOME := 2.5  # от игрока до ближней детали: он в доме или у самой стены


## Игрок внутри деревенского дома, а тот ещё стоит моделью: участки рисовались бы по очереди, а потом ждали бы соседей. Рисуем их сразу, по
## скольку успеем за кадр, но не меньше одного, и показываем весь дом разом. С ним - соседей, с которыми у него общие участки.
func _at_home() -> void:
	if not G.player.active:
		return
	var me := G.player.global_position
	var home := false
	var k := region_of(me)
	for house: String in _guarded.get(k, []):
		home = home or not _guards[house].open
	if not home or not _regions.has(k) or not Array(structure.near(me + Vector3(0, 1.0, 0), AT_HOME)).any(func(id: int) -> bool: return parts.has(id) and (parts[id] as Piece).rk == k and (parts[id] as Piece).folk > 0):
		return
	var all: Array[Vector3i] = [k]
	var been := {k: true}
	var i := 0
	while i < all.size():
		for house: String in _guarded.get(all[i], []):
			for z: Vector3i in _guards[house].keys:
				if not been.has(z) and _regions.has(z):
					been[z] = true
					all.append(z)
		i += 1
	var until := Time.get_ticks_usec() + G.us(12000)
	for z in all:
		var r: Dictionary = _regions[z]
		if r.live and (r.get("seen", false) or r.get("ready", false)) or (r.ids as Array).is_empty():
			continue
		if Time.get_ticks_usec() > until:
			return
		if not r.live:
			_wake_region(z)
		_forget(z)
		r.calm = false
		var j := _begin(z)
		_gather(j, INF)
		_finish(j)
	for z in all:
		if _regions[z].live and _regions[z].get("ready", false) and not _regions[z].get("seen", false):
			_veil(z, true, true)
	_greet(all)


## Дом разложен: его участки рисуем, не дожидаясь, пока рядом доложат соседа.
func hurry(ids: Array) -> void:
	for k: Vector3i in _last(ids):
		_regions[k].want = true
	land(ids)


# --- подмена дома моделью и обратно


## Дом меняется с моделью целиком и в одном кадре. on - детали встают вместо модели, иначе уходят. Пока новая картинка готова не на всех его
## участках, на экране прежняя, а участки держат собранное при себе, см. _swap_step.
class Swap:
	var ids: Array
	var on: bool
	var then: Callable  # тут же, в этом же кадре, убрать или поставить модель
	var keys: Array = []  # участки дома; пусто - ещё не начали
	var rough: Array = []  # они же, пока ждёт: перебирать сотни деталей каждого ждущего дома каждый кадр нельзя
	var begun := false


var _swaps: Array[Swap] = []


func stage(ids: Array, on: bool, then: Callable) -> void:
	var s := Swap.new()
	s.ids = ids
	s.on = on
	s.then = then
	s.rough = _last(ids).keys()
	_swaps.append(s)


## Завершить все подмены сейчас же: проверкам на застывшем кадре.
func swap_all() -> void:
	for s: Swap in _swaps.duplicate():
		if not s.begun and s.on:
			s.rough = _last(s.ids).keys()
			if s.rough.any(func(k: Vector3i) -> bool: return _regions[k].has("swap") or not _open_to(_regions[k])):
				continue
			s.begun = true
			s.keys = s.rough
			_hide(s.ids, false)
			for k: Vector3i in s.keys:
				_regions[k].swap = s
			_hasten(s)


## Игрок внутри дома, который ещё стоит моделью: сменить её сейчас же.
func swap_now(ids: Array) -> void:
	for s: Swap in _swaps:
		if not is_same(s.ids, ids) or not s.on:
			continue
		if not s.begun:
			s.rough = _last(s.ids).keys()
			if s.rough.is_empty() or s.rough.any(func(k: Vector3i) -> bool: return _regions[k].has("swap") or not _open_to(_regions[k])):
				return
			if _from_stash(s):
				return
			s.begun = true
			s.keys = s.rough
			_hide(s.ids, false)
			for k: Vector3i in s.keys:
				_regions[k].swap = s
				_regions[k].lod = 2
				_regions[k].clad = true
		_hasten(s)
		return


## Подмену раздумали: на экране остаётся то, что было, а детали не видны.
func unstage(ids: Array) -> void:
	for s: Swap in _swaps.duplicate():
		if not is_same(s.ids, ids):
			continue
		_swaps.erase(s)
		if s.begun:
			_hide(ids, true)
			for k: Vector3i in s.keys:
				_regions[k].erase("swap")
				_forget(k)
				if _regions[k].live:
					_hush(_regions[k])


## Показать детали без подмены: модели у них больше нет.
func bare(ids: Array) -> void:
	unstage(ids)
	_hide(ids, false)
	for k: Vector3i in _last(ids):
		_regions[k].erase("over")
		if _regions[k].live:
			_hush(_regions[k])


func _hide(ids: Array, off: bool) -> void:
	for id: int in ids:
		if parts.has(id):
			(parts[id] as Piece).hid = off


## Недособранная картинка участка уже не та.
func _forget(k: Vector3i) -> void:
	_drop_held(k)
	if not _slow.is_empty() and _slow.k == k:
		_slow = {}


func _swap_step() -> void:
	if _swaps.is_empty():
		return
	for s: Swap in _swaps.duplicate():
		if s.begun and s.keys.all(func(k: Vector3i) -> bool: return _laid(k, s)):
			if G.turn(&"подмена дома", 3.0, s.keys.any(func(k: Vector3i) -> bool: return _flat_gap(k) < CLOSE * 3.0)):
				var began := Time.get_ticks_usec()
				_swap(s)
				G.spent(began)
			break
	var wait: Array = []
	for s in _swaps:
		if not s.begun:
			var gap := INF
			for k: Vector3i in s.rough:
				gap = minf(gap, _flat_gap(k))
			wait.append([gap, s])
	wait.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var until := Time.get_ticks_usec() + G.us(1500)
	var turned_ := 0
	for q: Array in wait:
		if turned_ > 0 and G.player.active and Time.get_ticks_usec() > until:
			break  # у края города меняется сразу несколько домов: остальные - со следующего кадра, ближние первыми
		var s: Swap = q[1]
		var shut := func(k: Vector3i) -> bool: return _regions[k].has("swap") or s.on and not _open_to(_regions[k])
		if s.rough.any(shut):
			continue  # на его участке меняется сосед, участок спит или сам ещё не показан
		s.rough = _last(s.ids).keys()  # пока ждал, детали могли прибавиться или пропасть
		if s.rough.any(shut):
			continue
		turned_ += 1
		if _from_stash(s):
			continue
		s.begun = true
		s.keys = s.rough
		_hide(s.ids, not s.on)
		if not s.on and s.keys.all(func(k: Vector3i) -> bool: return _regions[k].has("den")):
			# Картинка у дома своя, соседей на ней нет: прячем, и всё.
			for k: Vector3i in s.keys:
				_forget(k)
				_veil(k, false)
				var whole: bool = _regions[k].get("ready", false) and not _regions[k].dirty and not (_regions[k].mm as Dictionary).is_empty()
				_regions[k].ready = false
				if whole:
					_regions[k].stash = true  # картинка цела: вернётся игрок - покажем её, а не соберём заново
					continue
				_waste.append_array((_regions[k].mm as Dictionary).values())
				_regions[k].mm = {}
				_regions[k].sums = {}
			_swapped(s)
			continue
		for k: Vector3i in s.keys:
			var r: Dictionary = _regions[k]
			r.swap = s
			if r.has("den") and s.on and G.player.active:
				r.lod = 2
				r.clad = true
			_forget(k)
			if r.live:
				_land(r)
				_hush(r)
				r.want = s.on
				if r.has("first"):
					_ready_made(k)
		if not G.player.active:
			_hasten(s)


## Есть ли что показать в каждом проёме прежней картинки. Узел окну могли завести, пока дом стоял моделью: рамы у такого ещё нет, а простой
## модели в картинке не было - проём остался бы пустым.
func _glazed_all(k: Vector3i) -> bool:
	var r: Dictionary = _regions[k]
	for id: int in r.ids:
		var p: Piece = parts[id]
		if p.den != k or not p.data.has("poly"):
			continue
		var f := p.node as Fitted
		if f != null and not f.lean:
			if f.raw or f._frame == null:
				return false
		elif not (r.mm as Dictionary).has((r.get("panes", {}) as Dictionary).get(id, "")):
			return false
	return true


## Дом прятали под модель, и с тех пор в нём ничего не изменилось: прежняя картинка годится, показываем её в этом же кадре.
func _from_stash(s: Swap) -> bool:
	if not s.on or s.rough.is_empty() or not s.rough.all(func(k: Vector3i) -> bool: return _regions[k].has("stash") and _regions[k].live and not _regions[k].dirty and _glazed_all(k)):
		return false
	s.begun = true
	s.keys = s.rough
	_hide(s.ids, false)
	for k: Vector3i in s.keys:
		_regions[k].erase("stash")
		_regions[k].ready = true
		_veil(k, true, true)
	_swapped(s)
	return true


## Картинку дома целиком уже сложил рабочий поток, см. Build.first: перебирать детали не надо.
func _ready_made(k: Vector3i) -> void:
	var r: Dictionary = _regions[k]
	var f: Dictionary = r.first
	r.erase("first")
	if int(f.n) != (r.ids as Array).size():
		return
	var j := _begin(k)
	if int(j.lod) != 2 or not j.clad or j.painted != f.painted:
		_hush(r)
		r.want = true
		return
	var g: Dictionary = f.looks[int(j.puff)]
	j.groups = (g.groups as Dictionary).duplicate()
	j.sums = g.sums
	j.cover = f.cover
	j.rooms = f.rooms
	j.list = []
	j.i = (j.ids as Array).size()
	j.welding = {"done": true}
	j.room = f.room
	for q: Array in f.knots:
		if q[1] != "":
			j.panes[(q[0] as Piece).id] = q[1]
		elif (q[0] as Piece).node == null and (q[0] as Piece).data.has("poly"):
			open_eye(q[0], true)  # крашеное, кривое или открытое простой моделью не показать: узел ему нужен сразу
		var n: Node3D = (q[0] as Piece).node
		if n != null:
			j.nodes.append(n)
			if n is Fitted:
				j.lean[n] = q[1] != ""
				if q[1] == "":
					(n as Fitted).look()
	for p: Piece in f.hewn:
		j.hewn[p.id] = p
	_held[k] = j


## Сложить картинку дома, каким он встаёт на место своей модели. Мира не трогает, виды деталей уже посчитаны (preview).
## inner - обстановка: издали её видно через окна, а деталями она станет, когда подойдут.
static func first(all: Array[Piece], painted: bool, inner: Array[Piece] = []) -> Dictionary:
	var still: Array[Piece] = []
	for p in inner:
		if not (p.data.has("poly") or Rig.soft(p) or p.fix in ["lashed", "sling", "lamp"] or Shaped.of(p.data) or Notch.of(p.data) or p.item == "trough" or p.data.get("form", "") != ""):
			still.append(p)
	var out := {"still": still, "rooms": [], "n": all.size(), "painted": painted, "looks": [], "knots": [], "hewn": [], "cover": PackedFloat32Array()}
	var plain := []
	var known := {}
	for p in all:
		if p.data.has("poly"):
			var q := Fitted.simple(p)
			out.knots.append([p, "" if q.is_empty() else str(q[0])])  # какой простой моделью показан; пусто - только своим узлом
			if not q.is_empty():
				plain.append([[q[0], _pack([q[1]], painted, Color.WHITE)]])
				if not known.has(q[0]):
					known[q[0]] = true
					Fitted.ensure(q)  # мы в рабочем потоке: у каждого дома свои цвета рам, и лепить их в кадре подмены долго
		elif Rig.soft(p) or p.fix in ["lashed", "sling"] or p.fix == "lamp" and p.data.has("how"):
			out.knots.append([p, ""])
		elif Notch.of(p.data):
			out.hewn.append(p)
		elif p.fix == "lamp":
			out.knots.append([p, ""])  # и сетка в общей куче, и свой узел
		elif Shaped.of(p.data) or p.data.has("nook") or p.item == "trough" or p.data.get("form", "") != "":
			return {}  # такого в стенах не бывает; встретилось - сложит игра
	for puff: bool in [false, true]:
		var list := plain.duplicate()
		var kind := _kind(2, puff, true, painted)
		for p: Piece in all + still:
			if p.looks.has(kind):
				list.append(p.looks[kind])
		var groups := {}
		_stack(groups, list)
		var sums := {}
		for m: String in groups:
			if not m.begins_with("~"):
				sums[m] = hash(groups[m])
		out.looks.append({"groups": groups, "sums": sums})
	for p in still:
		if p.data.has("nook"):
			out.rooms.append([p.data.nook, p.xf * Transform3D(Basis.IDENTITY, Vector3(0, -p.size.y * 0.5, 0))])
	out.room = [_room_key(out.rooms), null if (out.rooms as Array).is_empty() else Nooks.fuse(out.rooms)]
	for p: Piece in all + still:
		if p.looks.has(LID) and not (p.looks[LID] as Array).is_empty():
			out.cover.append_array(p.looks[LID][0])
	return out


# --- окна и двери: узлы только рядом


const SIGHT := 15.0  # ближе окну и двери нужен свой узел: подробная рама, створка, тень
var _panes: Array[Piece] = []  # кому завести узел, ближние дома первыми


## Поодаль закрытое окно - часть картинки дома, а форма его лежит в общем теле. Подошли или тронули - оно получает свой узел. На экране при
## этом остаётся простая модель, пока картинка не сменится на подробную.
func open_eye(p: Piece, calm := false) -> void:
	if p.node != null or not p.data.has("poly") or not is_same(parts.get(p.id), p) or not _regions[p.rk].live:
		return
	if p.owner_id >= 0 and is_instance_valid(p.body):
		p.body.remove_shape_owner(p.owner_id)
		(p.body.get_meta("map") as Dictionary).erase(p.owner_id)
	p.owner_id = -1
	p.body = null
	p.pre &= ~LUMP
	p.node = Fitted.new()
	p.node.visible = false
	add_child(p.node)
	(p.node as Fitted).setup(p)
	(p.node as Fitted).lean = true
	var d: Dictionary = _regions[p.den]
	if not calm and d.live and not p.hid and (int(d.lod) < 2 or Fitted.simple(p).is_empty()):
		_hush(d)


func _look_out(r: Dictionary) -> void:
	r.sighted = true
	for id: int in r.ids:
		var p: Piece = parts[id]
		if p.node == null and p.data.has("poly"):
			_panes.append(p)


# --- картинка дома целиком


var _dens := 0


## Дом города рисуется сам по себе, а не участками: участок делят несколько домов, и с каждым новым соседом пересобирались все. Тела и
## окна остаются на своих участках. Отдаёт место картинки, его ставят деталям дома (Piece.den) до place.
func house(box: AABB) -> Vector3i:
	_dens += 1
	var k := Vector3i((1 << 20) + _dens, 0, 0)
	var r := _blank(k)
	r.den = box
	r.live = true
	r.solo = true
	r.lod = 2
	_regions[k] = r
	return k


func dress(k: Vector3i, f: Dictionary) -> void:
	if _regions.has(k) and not f.is_empty():
		_regions[k].first = f
		_regions[k].paint = f.painted
		_regions[k].still = f.still
		for p: Piece in f.still:
			p.den = k


## Дом свернули: картинку убрать, как только уйдёт последняя его деталь.
func leave(k: Vector3i) -> void:
	if _regions.has(k):
		_regions[k].over = true


func _raze(k: Vector3i) -> void:
	var r: Dictionary = _regions[k]
	_forget(k)
	r.live = false
	for m: String in r.mm:
		(r.mm[m] as Node3D).visible = false
		_waste.append(r.mm[m])
	for n: Variant in r.get("ghosts", []):
		if is_instance_valid(n):
			(n as Node).queue_free()
	for n: String in ["cast", "room"]:
		if r.get(n) != null:
			(r[n] as Node).queue_free()
	_uncover(r)
	show_hewn(self, r.get("hewn", {}), {})
	Shaped.show(self, r.get("forms", {}), {})
	_todo.erase(k)
	_regions.erase(k)


## Тронутый дом остался далеко: дальше его детали рисуют их участки, как все постройки.
func _scatter(k: Vector3i) -> void:
	for id: int in _regions[k].ids:
		var p: Piece = parts[id]
		p.den = p.rk
		p.hid = false
		if _regions[p.rk].live:
			_hush(_regions[p.rk])
	(_regions[k].ids as Array).clear()
	_raze(k)


## Меняется ли здесь дом с моделью или ждёт этого.
func _swapping(k: Vector3i) -> bool:
	return _regions[k].has("swap") or _swaps.any(func(s: Swap) -> bool: return s.rough.has(k))


## Где стоит участок или дом со своей картинкой.
func _plot_of(k: Vector3i) -> AABB:
	var r: Variant = _regions.get(k)
	return r.den if r != null and r.has("den") else AABB(Vector3(k) * REGION, Vector3.ONE * REGION)


func _open_to(r: Dictionary) -> bool:
	return r.live and not r.has("waking") and (r.has("den") or r.get("seen", false) or _towns_only(r))


## Готова ли на участке новая картинка целиком: кучи, рубленые брёвна, окна и двери.
func _laid(k: Vector3i, s: Swap) -> bool:
	if not _regions[k].live:
		return not s.on
	return _held.has(k) and _held[k].get("set", false)


func _swap(s: Swap) -> void:
	for k: Vector3i in s.keys:
		if _regions[k].live:
			var j: Dictionary = _held[k]
			_held.erase(k)
			j.now = false
			_finish(j, true)
			for n: Node in (j.fresh as Dictionary).values():
				n.queue_free()  # пока готовили, такую кучу участок уже завёл
	_swapped(s)


## Ждать нельзя: дом ломают или мир ещё за дощечкой.
func _hasten(s: Swap) -> void:
	for k: Vector3i in s.keys:
		_forget(k)
		if _regions[k].live:
			_regions[k].calm = false
			var j := _begin(k)
			_gather(j, INF)
			_finish(j, true)
	_swapped(s)


## Дом города показан деталями: участкам под ним спать нельзя, пока его не сменила модель, иначе на его месте пусто.
func pin(ids: Array) -> void:
	for k: Vector3i in _last(ids):
		(_pins.get_or_add(k, []) as Array).append(ids)


func unpin(ids: Array) -> void:
	for k: Vector3i in _pins.keys():
		var list: Array = _pins[k]
		for i in range(list.size() - 1, -1, -1):
			if is_same(list[i], ids):
				list.remove_at(i)
		if list.is_empty():
			_pins.erase(k)


var _pins: Dictionary = {}  # участок -> [детали домов]


func _swapped(s: Swap) -> void:
	_swaps.erase(s)
	if s.on:
		pin(s.ids)
	else:
		unpin(s.ids)
	for k: Vector3i in s.keys:
		_regions[k].erase("swap")
	for id: int in s.ids:
		var p: Piece = parts.get(id)
		if p == null:
			continue
		if not s.on:
			if p.node:
				p.node.visible = false
		elif p.hid:
			p.hid = false  # поставили, пока меняли
			_hush(_regions[p.den])
	s.then.call()


## Чего не видно у дома, показанного деталями: для проверок.
func missing(ids: Array) -> String:
	for id: int in ids:
		if parts.has(id) and sight([id]) == 0:
			var p: Piece = parts[id]
			var r: Dictionary = _regions[p.den]
			return "%s, участок %s: %s, показан %s, нарисовано до %d из %d, скрыта %s, подмена %s" % [p.item, p.rk, "живой" if r.live else "спит", r.get("seen", false), int(r.get("upto", -1)), id, (r.get("shut", {}) as Dictionary).has(id), r.has("swap")]
	return ""


## Есть ли в проёме хоть что-то: простая модель в картинке или готовый узел.
static func _paned(p: Piece, r: Dictionary) -> bool:
	return (r.get("panes", {}) as Dictionary).has(p.id) or p.node is Fitted and p.node.visible and not (p.node as Fitted).raw


static var _facing: Dictionary = {}  # сетка -> [есть ли грани, что смотрят по -z, по +z], только для проверок


## Есть ли у сетки грани, видные с этой стороны: краска построек односторонняя.
static func _faces_to(m: Mesh, side: float) -> bool:
	if m == null or m.get_surface_count() == 0:
		return false
	if not _facing.has(m):
		var got := [false, false]
		for s in m.get_surface_count():
			for q: Vector3 in m.surface_get_arrays(s)[Mesh.ARRAY_NORMAL]:
				got[0] = got[0] or q.z < -0.7
				got[1] = got[1] or q.z > 0.7
		_facing[m] = got
	return _facing[m][int(side > 0.0)]


## На экране ли узел для того, кто смотрит с такого расстояния.
static func _on_screen(n: GeometryInstance3D, far: float) -> bool:
	return n != null and n.is_visible_in_tree() and (n.visibility_range_end <= 0.0 or far < n.visibility_range_end) and far >= n.visibility_range_begin


## Нарисовано ли что-то в проёме для того, кто смотрит из eye: сетка есть, видна, повёрнута к нему и не растаяла.
static func _drawn(p: Piece, r: Dictionary, eye: Vector3) -> bool:
	var side := (p.xf.affine_inverse() * eye).z
	var far := p.xf.origin.distance_to(eye)
	var f := p.node as Fitted
	if f != null and _on_screen(f._frame, far) and _faces_to(f._frame.mesh, side):
		return true
	var n: MultiMeshInstance3D = r.mm.get((r.get("panes", {}) as Dictionary).get(p.id, ""))
	if not _on_screen(n, far) or n.multimesh.instance_count == 0 or not _faces_to(n.multimesh.mesh, side):
		return false
	# Проступает весь дом - проступает и стена; одно окно - на его месте обязано таять прежнее.
	if n.has_meta("melt"):
		var gone: Variant = n.get_instance_shader_parameter(&"melt")
		if gone is Vector2 and (gone as Vector2).x > 0.9:
			return true  # проступила вся, а пометку снимут следующим кадром
	return not n.has_meta("melt") or int(r.get("whole", 0)) > Time.get_ticks_msec() or (r.get("ghosts", []) as Array).any(func(g: Variant) -> bool: return is_instance_valid(g) and (g as MultiMeshInstance3D).multimesh.mesh == n.multimesh.mesh)


static var _glazed: Dictionary = {}  # [сетка модели, проём, сторона] -> есть ли в нём грань лицом к этой стороне, только для проверок


## Видно ли что-то в проёме, пока дом стоит моделью: идём от глаз сквозь проём у самой середины и ищем грань, повёрнутую к нам.
static func _in_model(p: Piece, m: Mesh, at: Transform3D, eye: Vector3) -> bool:
	var side := signf((p.xf.affine_inverse() * eye).z)
	var key := [m, (at.affine_inverse() * p.xf.origin).snapped(Vector3.ONE * 0.05), side]
	if not _glazed.has(key):
		var back := at.affine_inverse() * p.xf
		var a := back * Vector3(0.008, p.size.y * 0.27, side * 0.8)
		var b := back * Vector3(0.008, p.size.y * 0.27, -side * 0.35)
		var faces := G.faces(m)
		var got := false
		for i in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.segment_intersects_triangle(a, b, faces[i], faces[i + 1], faces[i + 2])
			# Лицо - по часовой стрелке, если смотреть на него.
			if hit != null and (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).dot(a - b) > 0.0:
				got = true
				break
		_glazed[key] = got
	return _glazed[key]


## То же для домов, что ещё стоят моделью: проёмы, в которых из eye не видно ничего.
func hollow_models(reach: float) -> Array[String]:
	var out: Array[String] = []
	var eye := G.player.camera.global_position
	for id in structure.near(eye, reach):
		var p: Piece = parts.get(id)
		if p == null or not p.data.has("poly") or p.folk == 0 or _regions[p.den].get("seen", false) or p.data.get("open", false):
			continue
		var q: Array = G.folk.quarter.model_of(str(p.data.lot)) if p.data.has("lot") else G.terrain.horizon.model_at(p.xf.origin)
		if not q.is_empty() and not _in_model(p, q[0], q[1], eye):
			out.append("%s %s: модель, с %s" % [p.item, p.data.get("lot", p.rk), "улицы" if (p.xf.affine_inverse() * eye).z * float(p.data.get("out", 0)) > 0.0 else "комнаты"])
	return out


## Проёмы без окна или двери у показанных домов не дальше reach: для проверок.
func gaps(reach: float) -> Array[String]:
	var out: Array[String] = []
	var me := G.player.global_position
	var eye := G.player.camera.global_position
	for k: Vector3i in _regions:
		var r: Dictionary = _regions[k]
		if not r.live or not r.get("seen", false) or _region_gap(k) > reach:
			continue
		for id: int in r.ids:
			var p: Piece = parts[id]
			if p.den == k and p.data.has("poly") and not p.hid and id <= int(r.get("upto", -1)) and p.xf.origin.distance_to(me) < reach and not _drawn(p, r, eye):
				var f := p.node as Fitted
				var m: String = (r.get("panes", {}) as Dictionary).get(p.id, "")
				var n: MultiMeshInstance3D = r.mm.get(m)
				var how := "; рама %s, видна %s, вместо неё простая %s; простая «%s»: куча %s, видна %s, тает %s; участок грязен %s, подробность %d, собирают %s, крашено %s, открыто %s, гарь %s, гость %s" % [f != null and f._frame != null, f != null and f.visible, f != null and f.lean, m, n != null, n != null and n.is_visible_in_tree(), n != null and n.has_meta("melt"), r.dirty, r.lod, _held.has(k) or _slow.get("k") == k, p.data.has("paint"), p.data.get("open", false), p.data.has("soot"), p.folk == 0]
				out.append("%s %s, с %s, узел %s, лепится %s" % [p.item, p.data.get("lot", k), "улицы" if (p.xf.affine_inverse() * eye).z * float(p.data.get("out", 0)) > 0.0 else "комнаты", p.node != null, p.node is Fitted and (p.node as Fitted).raw] + how)
	return out


## Что из этих деталей на экране: 0 - ничего, 1 - часть, 2 - все. Судим по самой картинке участков, а не по намерениям.
func sight(ids: Array) -> int:
	var some := false
	var gap := false
	for id: int in ids:
		var p: Piece = parts.get(id)
		if p == null:
			continue
		var r: Dictionary = _regions[p.den]
		var on: bool = r.live and r.get("seen", false) and id <= int(r.get("upto", -1)) and not (r.get("shut", {}) as Dictionary).has(id)
		if on and p.data.has("poly"):
			on = _paned(p, r)
		elif on and (r.get("hewn", {}) as Dictionary).has(id):
			on = (r.hewn[id][0] as Node3D).visible
		some = some or on
		gap = gap or not on
	return 0 if not some else 1 if gap else 2


# --- дома деревень: их детали стоят всегда, а издали вместо них модель (Horizon)


signal turned(names: Array, on: bool)  # эти дома целиком показаны деталями или целиком спрятаны: модель меняется в этом же кадре

var _guards: Dictionary = {}  # дом -> {keys, open}
var _guarded: Dictionary = {}  # участок -> [дома]


## На каких участках стоит дом: f - середина пола, s - ширина и глубина. Дома города тут ни при чём, у них свои модели.
func holds(f: Transform3D, s: Vector2, tall: float) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var back := f.affine_inverse()
	for k in _around(f, s, tall):
		for id: int in _regions[k].ids:
			var p: Piece = parts[id]
			if _inside(p, back * p.xf.origin, s, tall):
				out.append(k)
				break
	return out


## Те же детали списком для Quarter.bake: место - от середины пола.
func likeness(f: Transform3D, s: Vector2, tall: float) -> Array:
	var out := []
	var back := f.affine_inverse()
	for k in _around(f, s, tall):
		for id: int in _regions[k].ids:
			var p: Piece = parts[id]
			if _inside(p, back * p.xf.origin, s, tall):
				out.append([p.item, back * p.xf, p.size, p.data.duplicate()])
	return out


static func _inside(p: Piece, o: Vector3, s: Vector2, tall: float) -> bool:
	return p.folk > 0 and absf(o.x) < s.x * 0.5 + 1.2 and absf(o.z) < s.y * 0.5 + 2.0 and o.y > -3.0 and o.y < tall + 4.0 and not p.data.has("lot")


## По этому числу видно, что постройки у дома уже другие.
func stir_of(f: Transform3D, s: Vector2, tall: float) -> int:
	var n := 0
	for k in _around(f, s, tall):
		n += int(_regions[k].walls)
	return n


func _around(f: Transform3D, s: Vector2, tall: float) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var r := s.length() * 0.5 + 2.0
	var a := region_of(f.origin - Vector3(r, 3.0, r))
	var b := region_of(f.origin + Vector3(r, tall + 4.0, r))
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for z in range(a.z, b.z + 1):
				if _regions.has(Vector3i(x, y, z)):
					out.append(Vector3i(x, y, z))
	return out


## Ложь - сейчас нельзя: часть его участков уже показана, а часть нет. Модель легла бы поверх показанного. Спросят снова, см. Horizon._heed.
## far - дом далеко, и модель на его месте уже стоит: показанное прячем, пока не готов весь.
func guard(house: String, keys: Array[Vector3i], far := false) -> bool:
	var had: Dictionary = _guards.get(house, {})
	if not had.is_empty() and had.keys == keys:
		return true
	var some := keys.any(_seen)
	var open := some and keys.all(_seen)
	if some and not open:
		if had.get("open", false):
			# Дом, что уже показан, достраивают: новый его участок вот-вот нарисуется, модель поверх стройки не нужна.
			open = true
			for k in keys:
				_wake_region(k)
		elif not far:
			return false
	unguard(house)
	if keys.is_empty():
		return true
	_guards[house] = {"keys": keys, "open": open}
	for k in keys:
		(_guarded.get_or_add(k, []) as Array).append(house)
	if some and not open:
		var all := keys.duplicate()
		var names := _bunch(all)
		if not all.any(func(k: Vector3i) -> bool: return _pins.has(k)):
			_cover_up(all, names)
	return true


func unguard(house: String) -> void:
	if not _guards.has(house):
		return
	for k: Vector3i in _guards[house].keys:
		(_guarded[k] as Array).erase(house)
		if (_guarded[k] as Array).is_empty():
			_guarded.erase(k)
	_guards.erase(house)


## Чем показан дом: 1 - деталями, 0 - моделью, -1 - на его месте ещё ничего не построено.
func opened(house: String) -> int:
	return -1 if not _guards.has(house) else int(_guards[house].open)


func _seen(k: Vector3i) -> bool:
	return _regions[k].live and _regions[k].get("seen", false)


## Оставить из готовых участков те, чьи дома встанут целиком.
func _entire(group: Array[Vector3i]) -> Dictionary:
	var go := {}
	for q in group:
		go[q] = true
	var more := true
	while more:
		more = false
		for q: Vector3i in go.keys():
			for house: String in _guarded.get(q, []):
				if (_guards[house].keys as Array).any(func(z: Vector3i) -> bool: return not go.has(z) and not _seen(z)):
					go.erase(q)
					more = true
					break
	return go


func _greet(keys: Array) -> void:
	var names := []
	for k: Vector3i in keys:
		for house: String in _guarded.get(k, []):
			var g: Dictionary = _guards[house]
			if not g.open and (g.keys as Array).all(_seen):
				g.open = true
				names.append(house)
	if not names.is_empty():
		turned.emit(names, true)


## Можно ли усыпить участок. Дома, что на нём стоят, уступают место моделям целиком и в одном кадре, а до тех пор не спит никто из них.
func _part(k: Vector3i) -> bool:
	if _pins.has(k):
		return false  # дом города ещё не свернули
	if not _guarded.has(k) or not _regions[k].get("seen", false):
		return true
	var all: Array[Vector3i] = [k]
	var names := _bunch(all)
	for z in all:
		if _seen(z) and _region_dist(z) <= 6.0 * REGION:
			return false
	_cover_up(all, names)
	return true


## Дома, что стоят на этих участках, и все участки этих домов: дополняет all, отдаёт имена.
func _bunch(all: Array[Vector3i]) -> Dictionary:
	var been := {}
	for k in all:
		been[k] = true
	var names := {}
	var i := 0
	while i < all.size():
		for house: String in _guarded.get(all[i], []):
			names[house] = true
			for z: Vector3i in _guards[house].keys:
				if not been.has(z):
					been[z] = true
					all.append(z)
		i += 1
	return names


## Дома целиком и в одном кадре уступают место своим моделям.
func _cover_up(all: Array[Vector3i], names: Dictionary) -> void:
	for z in all:
		if _regions[z].live:
			_veil(z, false)
	for house: String in names:
		_guards[house].open = false
	turned.emit(names.keys(), false)


## Нарисованы ли сейчас постройки в этом месте.
func shown(p: Vector3) -> bool:
	var r: Variant = _regions.get(region_of(p))
	return r != null and r.live and r.get("seen", false)


## Чего ждёт дом, который просили показать деталями: для проверок.
func pending(ids: Array) -> String:
	for s: Swap in _swaps:
		if not is_same(s.ids, ids):
			continue
		if not s.begun:
			return "очереди: " + ", ".join(s.rough.map(func(k: Vector3i) -> String: return "меняется %s, просыпается %s, открыт %s" % [_regions[k].has("swap"), _regions[k].has("waking"), _open_to(_regions[k])]))
		return ", ".join(s.keys.map(func(k: Vector3i) -> String:
			var j: Dictionary = _held.get(k, {})
			if j.is_empty():
				return "сборки: %s" % ("идёт" if _slow.get("k") == k else "в очереди")
			var raw := (j.nodes as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n) and n is Fitted and (n as Fitted).raw and not j.lean.get(n, false)).size()
			if j.has("set"):
				return "подмены: готов весь"
			if raw > 0 or not j.get("welding", {}).get("done", false):
				return "потока: %s" % ("рамы" if raw > 0 else "кучи")
			return "вставки: кучи по приёмам"))
	return "подмены нет"


## Стоят ли здесь постройки, которых ещё не видно: картинка дома постоит, пока они не готовы.
func waits(p: Vector3) -> bool:
	var r: Variant = _regions.get(region_of(p))
	return r != null and not r.ids.is_empty() and not r.get("seen", false)


func _region(k: Vector3i) -> Dictionary:
	if not _regions.has(k):
		_regions[k] = _blank(k)
		if G.player and _region_dist(k) < 5.0 * REGION:
			_wake_region(k)
	return _regions[k]


static func _blank(k: Vector3i) -> Dictionary:
	return {"k": k, "ids": [], "live": false, "body": null, "bodies": [], "mm": {}, "sums": {}, "dirty": false, "lod": 0, "free": [], "low": {}, "roots": {}, "rev": 0, "walls": 0}


func _region_dist(k: Vector3i) -> float:
	return _plot_of(k).get_center().distance_to(G.player.global_position)


## До ближней грани участка: по середине выходило, что дом у самого угла участка рисуется простым, хотя до него рукой подать.
func _region_gap(k: Vector3i) -> float:
	var b := _plot_of(k)
	var p := G.player.global_position
	return p.distance_to(p.clamp(b.position, b.end))


## То же по земле, без высоты.
func _flat_gap(k: Vector3i) -> float:
	var b := _plot_of(k)
	var p := G.flat(G.player.global_position)
	return p.distance_to(p.clamp(G.flat(b.position), G.flat(b.end)))


## Чья очередь рисоваться. Дом, что ещё стоит моделью, сменится только весь сразу: его верхние этажи ждать наравне с далёкими
## домами не должны.
func _queue_gap(k: Vector3i, want: bool) -> float:
	if want:
		return _flat_gap(k) + absf(_plot_of(k).position.y - G.player.global_position.y) * 0.05
	return _region_dist(k) if _region_gap(k) > CLOSE else _region_gap(k)


## У стены дом стоит моделью и ждёт, пока соберут этот участок: он идёт вперёд прочих.
func _urgent(k: Vector3i) -> bool:
	var r: Dictionary = _regions.get(k, {})
	return not r.is_empty() and r.live and r.dirty and r.get("calm", false) and r.get("want", false) and not r.has("waking") and not _held.has(k) and _flat_gap(k) < CLOSE * 2.0


static var skins := true  # выключают только в замере, чтобы сравнить цену
const CLOSE := 8.0  # до участка ближе - рисуется первым и своего кадра не ждёт
const STEPS: Array[float] = [3.6, 7.2, 30.0]  # до скольких метров какая подробность
const CLAD := 19.0
const PUFF := 12.0  # дальше круглый край дощечки кровли тоньше трёх точек экрана: вместо 164 граней на лоскут - 42, цвета те же
const LAG := 1.15  # назад, к простому виду, участок уходит дальше, чем подошёл: на границе ничего не мигает


const LITE_WOOD := 7.0  # дерево, камень, кирпич и кровля: цвет готов в вершинах, точка кладёт рисунок и тень с тем же мягким краем
const LITE := 22.0  # штукатурка и широкие стены: дальше рельеф штукатурки тоньше точки: красит lite


## Краска участка по расстоянию: вблизи house и built, поодаль lite. Тающий узел получит свою, когда проявится.
func _repaint(k: Vector3i, r: Dictionary) -> void:
	var gap := _region_gap(k)
	var had: int = r.get("lite", 0)
	var far := 2 if gap > LITE * (1.0 if had > 1 else LAG) else 1 if gap > LITE_WOOD * (1.0 if had > 0 else LAG) else 0
	if had == far:
		return
	r.lite = far
	for m: String in r.mm:
		var n: MultiMeshInstance3D = r.mm[m]
		if not n.has_meta("melt"):
			n.material_override = G.far_mat(n.material_override, far, m)
		else:
			r.lite = had  # ещё тает: переспросим в следующий обход


## Выбрать участку подробность по расстоянию. Правда - она сменилась.
func _refine(k: Vector3i, r: Dictionary) -> bool:
	var gap := _region_gap(k)
	if r.get("room") != null:
		(r.room as GeometryInstance3D).lod_bias = 0.5 if gap < STEPS[1] else 0.2  # подробна утварь изнутри, а с улицы сквозь стекло хватает простой
	if r.has("den") and r.has("swap") and (r.swap as Swap).on and G.player.active:
		return false  # дом встаёт на место модели таким, каким его сложил рабочий поток, а подробности проступят потом: ждать их - стоять у модели вплотную
	var fresh: bool = not r.get("ready", false)
	var lod := STEPS.size()
	for i in STEPS.size():
		if gap < STEPS[i] * (LAG if r.lod <= i and not fresh else 1.0):
			lod = i
			break
	var clad := gap < CLAD * (LAG if r.get("clad", true) and not fresh else 1.0)  # дранка и камни цоколя поштучно - дальше брёвен: плоская крыша заметнее плоского бревна
	if r.get("solo", false) and skins:
		# Дом города встаёт на место своей модели, а она в кирпиче и дранке: голая штукатурка вместо них бросалась бы в глаза.
		lod = mini(lod, 2)
		clad = true
	var puff: bool = not r.get("roof", false) or gap < PUFF * (LAG if r.get("puff", true) and not fresh else 1.0)
	if r.lod == lod and r.get("clad", true) == clad and r.get("puff", true) == puff:
		return false
	r.lod = lod
	r.puff = puff
	r.clad = clad
	return true


func _wake_region(k: Vector3i) -> void:
	Laps.made(&"участок проснулся")
	var r: Dictionary = _regions[k]
	if r.live:
		return
	r.live = true
	if G.player:
		_refine(k, r)  # сразу в том виде, что нужен отсюда: иначе дальний участок собирался бы дважды
	r.body = _slab(r, k)
	if G.player and G.player.active and r.ids.size() > 8 and _region_gap(k) > 10.0:
		# Дойти сюда - секунды: тела и окна встают по частям, см. _rouse. Ближе десяти метров - сразу: по стенам уже ходят.
		_waking.append([k, (r.ids as Array).duplicate(), 0])
		r.waking = true
		_hush(r)
	else:
		for id: int in r.ids:
			_embody(parts[id], r)
		if not r.dirty:
			_hush(r)
	for b: StaticBody3D in r.bodies:
		if not b.is_inside_tree():
			add_child(b)  # со всеми формами сразу: по одной тело пересчитывалось бы на каждой


const SLAB := 48  # форм в одном теле: физика при каждой новой форме пересчитывает тело целиком


## Новое тело участка. Их несколько: одно большое пришлось бы пересобирать на каждой детали.
func _slab(r: Dictionary, k: Vector3i) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = G.LAYER_BUILD
	b.collision_mask = 0
	b.set_meta("region", k)
	b.set_meta("map", {})
	(r.bodies as Array).append(b)
	return b


## Просыпающиеся вдали участки: понемногу за кадр.
func _rouse(until: int) -> void:
	while not _waking.is_empty() and Time.get_ticks_usec() < until:
		var q: Array = _waking[0]
		var r: Dictionary = _regions.get(q[0], {})
		if r.is_empty() or not r.live or int(q[2]) >= (q[1] as Array).size():
			_waking.pop_front()
			r.erase("waking")
			continue
		var n := 0
		var from: int = r.bodies.size()
		_rousing = true
		_slab(r, q[0])
		while n < SLAB and int(q[2]) < (q[1] as Array).size():
			var p: Piece = parts.get(q[1][q[2]])
			q[2] = int(q[2]) + 1
			if p and p.owner_id < 0 and p.node == null and p.rk == q[0]:
				_embody(p, r)
				n += 1
			if (n % 8 == 7 or p and p.node) and Time.get_ticks_usec() > until:
				break
		_rousing = false
		for i in range(from, r.bodies.size()):
			if not (r.bodies[i] as Node).is_inside_tree():
				add_child(r.bodies[i])
		_hush(r)


func _sleep_region(k: Vector3i) -> void:
	Laps.made(&"участок уснул")
	var r: Dictionary = _regions[k]
	r.live = false
	for b: Node in r.bodies:
		if b.is_inside_tree():
			_waste.append(b)
		else:
			b.free()
	r.bodies.clear()
	r.erase("raw")
	r.body = null
	r.seen = false
	r.ready = false
	r.erase("stash")
	for m: String in r.mm:
		(r.mm[m] as Node3D).visible = false
		_waste.append(r.mm[m])
	r.mm.clear()
	r.sums.clear()
	r.erase("cast_key")
	if r.get("cast"):
		(r.cast as Node).queue_free()
		r.erase("cast")
	r.erase("room_key")
	if r.get("room") != null:
		(r.room as Node).queue_free()
		r.erase("room")
	_uncover(r)
	r.erase("cover_key")
	# Окон, дверей и рубленых брёвен на участке сотни: убери их все сразу - движок в конце кадра освобождал бы тысячу узлов.
	for q: Array in (r.get("hewn", {}) as Dictionary).values():
		(q[0] as Node3D).visible = false
		_waste.append(q[0])
	r.hewn = {}
	r.forms = Shaped.show(self, r.get("forms", {}), {})
	for id: int in r.ids:
		var p: Piece = parts[id]
		p.owner_id = -1
		p.body = null
		if p.node:
			p.node.visible = false
			_waste.append(p.node)
			p.node = null
		if p.den != k and _regions.has(p.den):
			_regions[p.den].erase("sighted")


func _shape(s: Vector3) -> BoxShape3D:
	if not _shapes.has(s):
		var b := BoxShape3D.new()
		b.size = s.max(Vector3.ONE * 0.04)
		_shapes[s] = b
	return _shapes[s]


## Из чего состоит деталь для столкновений: обычно один брусок, у шпангоута и козелков - несколько.
func solids(p: Piece) -> Array[Shape3D]:
	if Shaped.of(p.data):
		return Shaped.shapes(p)
	if p.mesh == "p_trestle":
		return Camp.legs(p.size)
	return [_shape(p.size if p.fix != "lamp" else p.size * 0.9)]


func _embody(p: Piece, r: Dictionary) -> void:
	if Rig.soft(p):
		return
	if p.data.has("poly"):
		p.node = Fitted.new()
		p.node.visible = false  # покажется вместе со стеной, см. _finish
		add_child(p.node)
		(p.node as Fitted).setup(p)
		_stir(p)
		return
	var b: StaticBody3D = r.bodies[-1]
	if flow and (r.body as Node).is_inside_tree():
		b = r.get("raw")
		if b == null or (b.get_meta("map") as Dictionary).size() >= SLAB:
			_land(r)
			b = _slab(r, p.rk)
			r.raw = b
	elif is_same(b, r.get("raw")):
		_land(r)
	if not flow and (b.get_meta("map") as Dictionary).size() >= SLAB:
		b = _slab(r, p.rk)
		if (r.body as Node).is_inside_tree() and not _rousing:
			add_child(b)
	p.body = b
	p.owner_id = b.create_shape_owner(b)
	b.shape_owner_set_transform(p.owner_id, p.xf)
	for s in solids(p):
		b.shape_owner_add_shape(p.owner_id, s)
	b.get_meta("map")[p.owner_id] = p.id
	_stir(p)
	if p.data.get("form", "") == "mech":
		p.node = Machine.make(p)
		add_child(p.node)
	elif p.data.get("form", "") == "oars":
		p.node = Rowing.make(p)
		add_child(p.node)
	elif p.data.get("form", "") == "boat":
		p.node = Boats.make(p)
		add_child(p.node)
	if p.fix in ["lamp", "lashed", "sling"]:
		p.node = Fixture.make(p)
		add_child(p.node)
	if p.node:
		p.node.visible = false


## Деталь встала или сменила узел: её картинку пора перерисовать.
func _stir(p: Piece) -> void:
	if p.hid or not _regions.has(p.den):
		return
	if _rousing:
		_hush(_regions[p.den])
		return
	_soil(_regions[p.den])
	_regions[p.den].calm = false


static func visual_xf(p: Piece) -> Transform3D:
	var d: Dictionary = Items.get_def(p.item)
	if d.part.get("real", false):
		var off := Vector3.ZERO if p.mesh in MID else Vector3(0, -p.size.y * 0.5, 0)
		return p.xf * Transform3D(Basis.IDENTITY, off)
	return Spars.shown(p)


static func far_mesh(item: String, m: String) -> String:
	var f: String = Items.get_def(item).part.get("far", m)
	return f + "_far" if G.has_mesh(f + "_far") else f


const PATCH: Dictionary = {"thatch": ["p_shake", 1.72, 0.84], "shingle": ["p_shake_brown", 1.72, 0.84], "tiles": ["p_tile", 1.80, 0.90]}


## Чем деталь одета вблизи: кровля - пухлыми дощечками ряд за рядом вниз по скату, широкий каменный цоколь - валунами по краю.
## Это только вид: деталь остаётся одна. Возвращает [сетка, места] или пусто.
static func coat(p: Piece) -> Array:
	var out := clad(p.item, p.xf, p.size, p.data)
	if out.is_empty() or out[0] != "p_curb" or p.v != null:
		return out
	# На склоне цоколь выше с одной стороны: камни, которые целиком в земле, не кладём.
	var open: Array[Transform3D] = []
	for x: Transform3D in out[1]:
		var a := x * Vector3(-0.6, 0, 0.3)
		var b := x * Vector3(0.6, 0, 0.3)
		if x.origin.y > minf(G.world.height(a.x, a.z), G.world.height(b.x, b.z)) - 0.22:
			open.append(x)
	return [] if open.is_empty() else [out[0], open]


## Какой сеткой одеть деталь отсюда: вблизи каждая дощечка и камень пухлые, дальше те же гранёные, совсем вдали - рядами.
static func wear(kind: String, full: bool, lod: int, puff := true) -> String:
	if full and not puff and lod < 3 and kind in ROOF and G.has_mesh(kind + "_l"):
		return kind + "_l"  # из таких же дощечек слеплена и модель дома, на месте которой он раскрыт
	if kind.begins_with("p_tr_"):
		return "" if (kind.begins_with("p_tr_brick") or kind == "p_tr_siding") and lod > 2 else kind + "_far" if lod > 1 and not kind.ends_with("_far") else kind
	if kind == "p_arc":
		return kind if G.has_mesh(kind) else ""  # круглая башня круглая и издали
	if kind == "p_ring" or kind.begins_with("p_sign"):
		return kind if lod < 3 and G.has_mesh(kind) else ""
	if kind in FINE:
		# Мостовая, плиты, углы и пояса: под ногами круглые, дальше те же камни проще, совсем вдали - лист с рисунком или сама деталь.
		var m := kind if lod == 0 else kind + "_l" if full else "p_cobble_r" if kind == "p_cobble" else ""
		return m if G.has_mesh(m) else ""
	if kind == "p_curb" and lod == 2:
		return "p_curb_l"  # втрое меньше граней и одна куча вместо двух
	if full:
		return "" if kind.begins_with("p_boards") and lod > 1 or not G.has_mesh(kind) and not G.has_mesh(kind + "0") else kind
	if not PEEL.has(kind) or kind == "p_curb" and lod > 2:
		return ""
	var m := kind + ("_r" if lod > 2 else "_l")
	return m if G.has_mesh(m) else ""


const PEEL: Array[String] = ["p_shake", "p_shake_brown", "p_tile", "p_curb"]
const ROOF: Array[String] = ["p_shake", "p_shake_brown", "p_tile"]
const FINE: Array[String] = ["p_cobble", "p_flag", "p_quoin", "p_belt"]


## Каменная терраса у дома: сверху плиты рядами вразбежку, по краю их держат камни цоколя.
static func flags(p: Piece) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var s := p.size
	var b := p.xf.basis
	if p.item != "ashlar" or p.v != null or s.x < 1.4 or s.z < 1.4 or s.y < 0.36 or b.y.y < 0.95 or p.data.has("tier"):
		return out
	var long := s.x >= s.z
	var x := b.x if long else b.z
	var z := b.z if long else -b.x
	var l := maxf(s.x, s.z) - 0.74
	var rows := maxi(1, roundi((minf(s.x, s.z) - 0.74) / 0.45))
	var deep := (minf(s.x, s.z) - 0.74) / rows
	for j in rows:
		# В соседних рядах разное число лоскутов, и швы нигде не встают в линию.
		var n := maxi(1, floori(l / 1.5) + j % 2)
		for i in n:
			var e := 1.0 if absi(hash(j * 131 + i * 17)) % 2 == 0 else -1.0
			out.append(Transform3D(Basis(x * e * (l / n / 1.5), b.y, z * e * (deep / 0.45)), p.xf.origin + x * ((i + 0.5) / n - 0.5) * l + z * (j + 0.5 - rows * 0.5) * deep + b.y * (s.y * 0.5 - FLAG)))
	return out


const FLAG := 0.046  # толщина плиты: на столько опущен сам камень под ней


## Изнутри скат обшит досками вдоль уклона: снизу видно их, а не рисунок черепицы.
static func lining(p: Piece) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var s := p.size
	var b := p.xf.basis
	if not PATCH.has(p.item) or p.v != null or s.x * s.z < 2.0 or absf(b.y.y) > 0.97:
		return out
	var by_x := absf(b.x.y) > absf(b.z.y)
	var run := b.x if by_x else b.z
	var under := b.y if b.y.y < 0.0 else -b.y
	var side := run.cross(under)
	var long := (s.x if by_x else s.z) - 0.05
	var wide := (s.z if by_x else s.x) - 0.03
	var nx := maxi(1, roundi(long / 2.0))
	var nz := maxi(1, roundi(wide / 1.2))
	for i in nx:
		for j in nz:
			out.append(Transform3D(Basis(run * (long / nx / 2.0), under, side * (wide / nz / 1.2)), p.xf.origin + run * ((i + 0.5) / nx - 0.5) * long + side * ((j + 0.5) / nz - 0.5) * wide + under * (s.y * 0.5 + 0.004)))
	return out


## Штукатурка: соседние куски заходят друг на друга на волос, иначе на стыке разных кусков просвечивает пунктир.
static func snug(item: String, size: Vector3) -> Vector3:
	return size + Vector3(0.008, 0.008, 0.0) if item == "plaster" else size


static func clad(item: String, xf: Transform3D, s: Vector3, data: Dictionary) -> Array:
	if data.has("trim") or data.has("skin"):
		return Trims.clad(xf, s, data)
	var b := xf.basis
	var out: Array[Transform3D] = []
	if PATCH.has(item):
		if s.x * s.z < 0.45 or s.y > 0.4:
			return []
		var q: Array = PATCH[item]
		var up := b.y if b.y.y >= 0.0 else -b.y
		var by_x := absf(b.x.y) > absf(b.z.y)
		var down := b.x if by_x else b.z
		if down.y > 0.0:
			down = -down
		var side := up.cross(down)
		var run := s.x if by_x else s.z
		var wide := s.z if by_x else s.x
		var nx := maxi(1, roundi(wide / float(q[1])))
		var nz := maxi(1, roundi(run / float(q[2])))
		var f := Basis(side * (wide / nx / float(q[1])), up, down * (run / nz / float(q[2])))
		for i in nx:
			for j in nz:
				out.append(Transform3D(f, xf.origin + side * ((i + 0.5) / nx - 0.5) * wide + down * ((j + 0.5) / nz - 0.5) * run + up * s.y * 0.5))
		return [q[0], out]
	if item == "sailcloth" and data.has("awn"):
		# Навес лавки: полосы с фестонами по нижнему краю. down - куда он наклонён.
		var low := b.z if b.z.y < 0.0 else -b.z
		return ["p_awn%d" % int(data.awn), [Transform3D(Basis(b.y.cross(low) * (s.x / 2.2), b.y, low * (s.z / 1.9)), xf.origin + b.y * s.y * 0.5)]]
	if item == "ashlar" and s.x > 1.4 and s.z > 1.4 and s.y < 0.36 and b.y.y > 0.95:
		# Мостовая и причал: булыжник поштучно.
		var mx := maxi(1, roundi(s.x / 1.8))
		var mz := maxi(1, roundi(s.z / 1.8))
		for i in mx:
			for j in mz:
				out.append(Transform3D(Basis(b.x * (s.x / mx / 1.8), b.y, b.z * (s.z / mz / 1.8)), xf.origin + b.x * ((i + 0.5) / mx - 0.5) * s.x + b.z * ((j + 0.5) / mz - 0.5) * s.z + b.y * s.y * 0.5))
		return ["p_cobble", out]
	if data.has("quoin"):
		var nq := maxi(1, roundi(s.y / 1.6))
		for i in nq:
			out.append(Transform3D(Basis(b.x, b.y * (s.y / nq / 1.6), b.z), xf.origin + b.y * (float(i) / nq - 0.5) * s.y))
		return ["p_quoin", out]
	if data.has("ring"):
		return ["p_ring", [Transform3D(Basis(b.x, b.y * (s.y / 0.27), b.z), xf.origin)]]
	if data.has("belt"):
		var face := float(data.belt)
		var nb := maxi(1, roundi(s.x / 1.4))
		for i in nb:
			out.append(Transform3D(Basis(b.x * face * (s.x / nb / 1.4), b.y * (s.y / 0.22), b.z * face), xf.origin + b.x * ((i + 0.5) / nb - 0.5) * s.x))
		return ["p_belt", out]
	if data.has("arc"):
		# Грань маяка: сверху выпуклая облицовка, и башня из восьми стенок выходит круглой. arc - от оси до середины стенки.
		var r := float(data.arc)
		var wide := (r + s.z * 0.5) / cos(PI / 8.0) + 0.01
		return ["p_arc", [Transform3D(Basis(b.x * wide, b.y * s.y, b.z * wide), xf.origin - b.z * r)]]
	if item == "plank" and data.has("wares"):
		# Прилавок палатки: доски спереди и корзины с товаром.
		return ["p_wares%d" % int(data.wares), [Transform3D(Basis(b.x * (s.x / (2.5 if int(data.wares) < 3 else 1.75)), b.y, b.z), xf.origin + b.y * s.y * 0.5)]]
	if item == "plank" and data.has("shop"):
		return [ShopPlan.fascia_mesh(data.shop) if data.has("flat") else ShopPlan.sign_mesh(data.shop), [Transform3D(b, xf.origin)]]  # вывеска лавки на кронштейне
	if item == "plank" and data.has("bar"):
		# Таверна: 0 - стойка в пухлой облицовке с кружками и бочонком, 1 - полка с бутылками.
		return ["p_bar%d" % int(data.bar), [Transform3D(b, xf.origin + b.y * s.y * 0.5)]]
	if int(data.get("slat", -1)) >= 0:
		return Flooring.clad(xf, s, int(data.slat))
	if item == "plank" and s.y < 0.2 and s.x > 1.2 and s.z > 0.8 and (b.y.y > 0.95 or absf(b.y.y) < 0.2):
		# Большой настил: доски поштучно, вдоль длинной волны. Стена из широких щитов - с обеих сторон.
		var lx := maxi(1, roundi(s.x / 2.0))
		var lz := maxi(1, roundi(s.z / 1.2))
		for e: float in [1.0] if b.y.y > 0.95 else [1.0, -1.0]:
			for i in lx:
				for j in lz:
					out.append(Transform3D(Basis(b.x * (s.x / lx / 2.0), b.y * e, b.z * e * (s.z / lz / 1.2)), xf.origin + b.x * ((i + 0.5) / lx - 0.5) * s.x + b.z * ((j + 0.5) / lz - 0.5) * s.z + b.y * e * s.y * 0.5))
		return ["p_boards", out]
	if item == "ashlar" and s.z < (1.3 if data.has("out") else 0.75) and s.x > 0.24 and s.y > 0.24 and b.y.y > 0.95:
		# Стена из тёсаного камня: пухлые камни рядами с уличной стороны, а где она, неизвестно - с обеих.
		var side := float(data.get("out", 0.0))
		var ry := maxi(1, roundi(s.y / 0.35))
		var rx := maxi(1, roundi(s.x / 1.2))
		for e: float in [side] if side != 0.0 else [-1.0, 1.0]:
			for j in ry:
				if (1.0 - (j + 0.5) / ry) * s.y > float(data.get("deep", 1e9)):
					continue  # ниже - вода или земля
				for n in rx:
					var i := (n + j) % rx if rx % 2 == 0 else n  # два рисунка ряда чередуются и вверх: швы не встают столбиком
					out.append(Transform3D(Basis(b.x * e * (s.x / rx / 1.2), b.y * (s.y / ry / 0.35), b.z * e), xf.origin + b.x * ((i + 0.5) / rx - 0.5) * s.x + b.y * ((j + 0.5) / ry - 0.5) * s.y + b.z * e * s.z * 0.5))
				if data.has("pipe"):
					# Труба: камни со всех четырёх сторон.
					out.append(Transform3D(Basis(b.z * -e * (s.z / 1.2), b.y * (s.y / ry / 0.35), b.x * e), xf.origin + b.y * ((j + 0.5) / ry - 0.5) * s.y + b.x * e * s.x * 0.5))
		return ["p_course", out]
	if item in ["block", "ashlar"] and s.x > 2.0 and s.y < 0.45 and s.z > 0.75 and s.z <= 1.4 and b.y.y > 0.95:
		# Кромка набережной: окатанные плиты одна за другой, а не один длинный брусок.
		var nk := roundi(s.x / 1.17)
		for i in nk:
			out.append(Transform3D(Basis(b.x * (s.x / nk - 0.012), b.y * (s.y + 0.04), b.z * (s.z + 0.05)), xf.origin + b.x * ((i + 0.5) / nk - 0.5) * s.x))
		return ["p_step", out]
	if item in ["block", "ashlar"] and s.x > 1.4 and s.z > 1.4 and b.y.y > 0.95 or item == "block" and s.x > 1.3 and s.z > 0.85 and s.y > 0.45 and b.y.y > 0.95:
		var rows := clampi(floori((s.y + 0.05) / 0.4), 1, 6)  # до самого низа: у дороги земля ниже, и край облицовки торчал бахромой
		for e in 4:
			var along := b.x if e % 2 == 0 else b.z
			var face := (b.z if e % 2 == 0 else -b.x) * (1.0 if e < 2 else -1.0)
			var l := (s.x if e % 2 == 0 else s.z) + 0.06
			var half := (s.z if e % 2 == 0 else s.x) * 0.5
			var n := maxi(1, roundi(l / 1.44))
			for r in rows:
				for i in n:
					out.append(Transform3D(Basis(b.y.cross(face) * (l / n / 1.44), b.y, face), xf.origin + along * ((i + 0.5) / n - 0.5) * l + face * half + b.y * (s.y * 0.5 + 0.03 - r * 0.40)))
		return ["p_curb", out]
	return []


## Перерисовать участок. Детали помнят свой готовый вид (Piece.looks), поэтому второй раз участок просто склеивается.
## Куча одинаковых деталей участка: одна сетка на много мест.
func _heap(m: String, painted: bool, far := 0) -> MultiMeshInstance3D:
	var n := G.many()
	n.material_override = G.far_mat(G.built_mat(m), far, m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = painted
	mm.mesh = G.mesh(m)
	n.multimesh = mm
	add_child(n)
	Shade.cast(n, false)
	return n


## Сложить виды деталей участка в кучи - в рабочем потоке. Правда - готово.
func _pile_up(j: Dictionary) -> bool:
	if j.has("welding"):
		return j.welding.done
	var box := {"done": false}
	j.welding = box
	var list: Array = j.list
	var kind := Build._kind(int(j.lod), j.puff, j.clad, j.painted)
	var ask := [int(j.lod), j.clad, j.painted, j.puff]
	var rooms: Array = j.rooms
	var room_key := _room_key(rooms)
	var fuse: bool = not rooms.is_empty() and int(_regions[j.k].get("room_key", 0)) != room_key
	G.rush(func() -> void:
		var looks := []
		var new_ := []  # [деталь, вид, лист заслона]
		var cover := PackedFloat32Array()
		for q: Variant in list:
			if (q as Array).size() == 2 and q[0] is Piece:
				var look := _look(q[1], ask[0], ask[1], ask[2], ask[3])
				var lid := _lid(q[1])
				if not lid.is_empty():
					cover.append_array(lid[0])
				new_.append([q[0], look, lid])
				looks.append(look)
			else:
				looks.append(q)
		var room: ArrayMesh = Nooks.fuse(rooms) if fuse else null
		var groups := {}
		_stack(groups, looks)
		var sums := {}
		for m: String in groups:
			if not m.begins_with("~"):
				sums[m] = hash(groups[m])
		(func() -> void:
			if fuse:
				j.room = [room_key, room]
			for q: Array in new_:
				var p: Piece = q[0]
				if p.looks_xf == p.xf and p.looks_size == p.size and p.looks_mesh == p.mesh and p.looks_paint == Build._tone(p):
					p.looks[kind] = q[1]
					p.looks[LID] = q[2]
			j.groups = groups
			j.sums = sums
			j.cover.append_array(cover)
			j.list = []
			box.done = true).call_deferred(), _plot_of(j.k).get_center())
	return false


## Завести узлы собранного участка заранее и понемногу, невидимыми: у высокого дома их сотня с лишним, и разом это был рывок.
## Правда - всё готово, участок можно показать одним махом (_finish).
func _prepare(j: Dictionary, until: int) -> bool:
	var r: Dictionary = _regions[j.k]
	if not j.has("fresh"):
		var mm: Dictionary = r.mm
		var had: Dictionary = r.get("hewn", {})
		j.fresh = {}
		j.logs = {}
		j.ask = (j.groups as Dictionary).keys().filter(func(m: String) -> bool: return not m.begins_with("~") and (not mm.has(m) or int(r.sums.get(m, 0)) != Build._sum(j, m)))
		j.cut = (j.hewn as Dictionary).keys().filter(func(k: Variant) -> bool: return not had.has(k))
	var some := 24 if G.player.active else 1 << 20  # главный предел здесь - время
	while not (j.ask as Array).is_empty():
		some -= 1
		if some < 0:
			return false
		var m: String = j.ask.pop_back()
		var n := _heap(m, j.painted, r.get("lite", 0))
		n.visible = false
		var f: PackedFloat32Array = j.groups[m]
		n.multimesh.instance_count = f.size() / (16 if j.painted else 12)
		n.multimesh.buffer = f
		j.fresh[m] = n
		if Time.get_ticks_usec() > until:
			return false
	while not (j.cut as Array).is_empty():
		var one := {}
		for i in mini(4, (j.cut as Array).size()):
			var k: Variant = j.cut.pop_back()
			if parts.has(k):
				one[k] = j.hewn[k]
		one = Build.show_hewn(self, {}, one)
		for k: Variant in one:
			(one[k][0] as Node3D).visible = false
		j.logs.merge(one)
		if Time.get_ticks_usec() > until:
			return false
	return true


## Число, по которому видно, сменилась ли куча. Его уже посчитал рабочий поток.
static func _sum(j: Dictionary, m: String) -> int:
	var sums: Dictionary = j.get("sums", {})
	return sums[m] if sums.has(m) else hash(j.groups[m])


var _waste: Array[Node] = []  # прежние кучи: уже спрятаны, убираем понемногу


## Участок раздумали показывать: он изменился или уснул.
func _drop_held(k: Vector3i) -> void:
	var j: Dictionary = _held.get(k, {})
	_held.erase(k)
	for n: Node in (j.get("fresh", {}) as Dictionary).values():
		n.queue_free()
	for q: Array in (j.get("logs", {}) as Dictionary).values():
		(q[0] as Node).queue_free()


func _redraw(k: Vector3i) -> void:
	if _regions[k].has("swap"):
		_hasten(_regions[k].swap)
		return
	var j := _begin(k)
	_gather(j, INF)
	_finish(j)


func _begin(k: Vector3i) -> Dictionary:
	var r: Dictionary = _regions[k]
	r.dirty = false
	var want: bool = r.get("want", false)
	r.erase("want")
	if G.player:
		_refine(k, r)  # подробность - по тому, где игрок сейчас: обход участков мог отстать, и дом у самых глаз рисовался бы как дальний
	var painted: bool = r.get("paint", false)
	for id: int in r.ids if not painted else []:
		var p: Piece = parts[id]
		if p.den == k and (p.data.has("paint") or p.data.has("back")):
			painted = true
			break
	var ids: Array = (r.ids as Array).duplicate()
	return {"k": k, "top": ids.max() if not ids.is_empty() else -1, "ids": ids + r.get("still", []), "i": 0, "groups": {}, "hewn": {}, "forms": {}, "rooms": [], "cover": PackedFloat32Array(), "nodes": [], "lean": {}, "panes": {}, "shut": {}, "painted": painted, "lod": r.lod, "clad": r.get("clad", true), "puff": r.get("puff", true), "want": want}


## Собрать детали в кучи по моделям, пока не вышло время. Правда - собраны все.
func _gather(j: Dictionary, until: float) -> bool:
	var groups: Dictionary = j.groups
	var ids: Array = j.ids
	var painted: bool = j.painted
	var kind := Build._kind(int(j.lod), j.puff, j.clad, painted)
	var aside: bool = until != INF  # виды складывает рабочий поток, см. _pile_up
	var list: Array = j.get_or_add("list", [])
	var n := 0
	var i: int = j.i
	while i < ids.size():
		if n > 0 and Time.get_ticks_usec() > until or aside and n >= GATHER and G.player.active:
			break
		n += 1
		var p: Piece = ids[i] if ids[i] is Piece else parts.get(ids[i])
		i += 1
		if p == null:
			continue
		if p.den != j.k:
			n -= 1  # её рисует дом
			continue
		if p.hid:
			j.shut[p.id] = true
			continue
		if aside and not p.looks.has(kind) and not _ripe(p):
			i -= 1
			break
		if p.node == null and p.data.has("poly") and Fitted.simple(p).is_empty():
			open_eye(p)  # кривое или открытое простой моделью не показать, а проём пустым не бывает
		if p.node != null:
			j.nodes.append(p.node)
			if p.node is Fitted:
				# Окна и двери поодаль - простыми моделями, все одинаковые на участке разом: у города это сотни вызовов.
				var fit := p.node as Fitted
				var far: Array = fit.afar() if j.lod > 1 else []
				if far.is_empty():
					fit.look()
					if fit.raw:
						# Раму ещё лепят. Пока её нет, в проёме стоит простая модель; простой не бывает - либо ждём (см. _held), либо лепим сейчас.
						far = fit.afar()
						if not far.is_empty():
							fit.eager = true
						elif not aside:
							fit.mold_now()
				j.lean[p.node] = not far.is_empty()  # узел переменится вместе с картинкой, а не раньше неё, см. _finish
				if not far.is_empty():
					j.panes[p.id] = far[0]
					list.append([[far[0], _pack([far[1]], painted, Color.WHITE)]])
		if p.looks_xf != p.xf or p.looks_size != p.size or p.looks_mesh != p.mesh or p.item == "trough" or p.looks_paint != Build._tone(p):
			p.looks.clear()
			p.looks_xf = p.xf
			p.looks_size = p.size
			p.looks_mesh = p.mesh
			p.looks_paint = Build._tone(p)
		if p.node == null and p.data.has("poly"):
			var far := Fitted.simple(p)
			if not far.is_empty():
				Fitted.ensure(far)
				j.panes[p.id] = far[0]
				list.append([[far[0], _pack([far[1]], painted, Color.WHITE)]])
		if p.data.has("poly") or Rig.soft(p) or p.fix in ["lashed", "sling"] or p.fix == "lamp" and p.data.has("how"):
			continue
		if Shaped.of(p.data):
			var g := int(p.data.get("keel", p.data.get("rid", -int(p.data.get("scaf", 0)))))  # у лесов своя сетка: ставят их не вместе с судном
			if not j.forms.has(g):
				j.forms[g] = []
			j.forms[g].append(p)
			continue
		if Notch.of(p.data):
			j.hewn[p.id] = p
			continue
		if p.data.has("nook"):
			j.rooms.append([p.data.nook, p.xf * Transform3D(Basis.IDENTITY, Vector3(0, -p.size.y * 0.5, 0))])
			continue
		if aside and not p.looks.has(kind):
			# Вид ещё не считали: отдаём рабочему потоку копию, сама деталь остаётся у игры.
			var twin := Build.draw(p.item, p.xf, p.size, p.data.duplicate())
			twin.mesh = p.mesh
			twin.xf = p.xf  # draw выправляет оси ещё раз, и числа расходились бы в последнем знаке
			twin.folk = p.folk
			list.append([p, twin])
			continue
		var look: Array = p.looks.get(kind, [])
		if look.is_empty():
			look = _look(p, j.lod, j.clad, painted, j.puff)
			p.looks[kind] = look
		if not p.looks.has(LID):
			p.looks[LID] = _lid(p)
		if not (p.looks[LID] as Array).is_empty():
			j.cover.append_array(p.looks[LID][0])
		list.append(look)
	j.i = i
	if not aside:
		_stack(groups, list)
		list.clear()
	return i >= ids.size()


const GATHER := 140  # деталей за раз: на машине прогонов это доли миллисекунды
const LID := -1  # под этим номером среди видов детали лежит её лист заслона


static func _lid(p: Piece) -> Array:
	return [Cover.pack(p.xf, p.size)] if Cover.fits(p.item, p.size, p.data) else []


## Сложить виды деталей в кучи по моделям.
static func _stack(groups: Dictionary, list: Array) -> void:
	for look: Array in list:
		for q: Array in look:
			if groups.has(q[0]):
				groups[q[0]].append_array(q[1])  # без приведения типа: оно дописывало бы в копию
			else:
				groups[q[0]] = (q[1] as PackedFloat32Array).duplicate()


## Полы у земли в этом круге: участки помнят их сами. Перебирать ради них все детали улицы стоило десятка миллисекунд на плитку травы.
func low_near(c: Vector3, r: float) -> Array[Piece]:
	var out: Array[Piece] = []
	var a := region_of(c - Vector3(r + 3.0, 14.0, r + 3.0))
	var b := region_of(c + Vector3(r + 3.0, 14.0, r + 3.0))
	for x in range(a.x, b.x + 1):
		for z in range(a.z, b.z + 1):
			for y in range(a.y, b.y + 1):
				for id: int in _regions.get(Vector3i(x, y, z), {}).get("low", {}):
					var p: Piece = parts.get(id)
					if p != null and G.flat(p.xf.origin - c).length() < r + maxf(p.size.x, p.size.z) * 0.5:
						out.append(p)
	return out


## То же для леса и травы: [обратное место, полдлины, полширины, высота], по всем участкам, которых касается круг. Лишнее отсеет сам счёт
## клетки, а здесь остаётся сложить готовые списки: перебор полов городской улицы стоил кадру трёх миллисекунд.
func low_rows(c: Vector3, r: float) -> Array:
	var out := []
	var a := region_of(c - Vector3(r + 3.0, 14.0, r + 3.0))
	var b := region_of(c + Vector3(r + 3.0, 14.0, r + 3.0))
	for x in range(a.x, b.x + 1):
		for z in range(a.z, b.z + 1):
			for y in range(a.y, b.y + 1):
				var q: Dictionary = _regions.get(Vector3i(x, y, z), {})
				if q.is_empty() or (q.low as Dictionary).is_empty():
					continue
				if not q.has("rows"):
					var rows := []
					for id: int in q.low:
						var p: Piece = parts.get(id)
						if p != null:
							rows.append([p.xf.affine_inverse(), p.size.x * 0.5 + 0.12, p.size.z * 0.5 + 0.12, p.xf.origin.y])
					q.rows = rows
				out.append_array(q.rows)
	return out


## Готова ли отделка этой детали. Нет - её лепит рабочий поток, а участок подождёт: в кадре первая черепица или вывеска стоила до 18 мс.
static func _ripe(p: Piece) -> bool:
	if p.item == "plank" and p.data.has("shop"):
		return _cut_out("p_%s_%s" % ["fascia" if p.data.has("flat") else "sign", p.data.shop], (ShopPlan.fascia_mesh if p.data.has("flat") else ShopPlan.sign_mesh).bind(str(p.data.shop)))
	var tag: String = Trims.face(p.data.skin) if p.data.has("skin") else str(p.data.get("trim", ""))
	return tag == "" or _cut_out("p_tr_" + tag, Trims.ready.bind(tag))


static var _cutting := {}  # какую отделку сейчас лепят


static func _cut_out(name: String, fn: Callable) -> bool:
	if G.has_mesh(name):
		return true
	if not _cutting.has(name):
		_cutting[name] = true
		G.rush(func() -> void:
			fn.call()
			(func() -> void: _cutting.erase(name)).call_deferred())
	return false


static func _tone(p: Piece) -> String:
	return "%s%s%s" % [p.data.get("paint", ""), p.data.get("back", ""), p.data.get("face", "")]


## Крашеная с одной стороны деталь - две половины: лицо своим цветом, изнанка своим.
static func _sided(out: Array, p: Piece, m: String, at: Transform3D, painted: bool) -> void:
	var f := int(p.data.get("face", 0))
	if not painted or f == 0 or not p.data.has("paint") and not p.data.has("back"):
		out.append([m, _pack([at], painted, Paint.tint(p, m) if painted else Color.WHITE)])
		return
	for front: bool in [true, false]:
		var c := str(p.data.get("paint" if front else "back", ""))
		out.append([Paint.half(m, f, front), _pack([at], true, Paint.over(Color(c), G.mesh(m), m) if c != "" else Color.WHITE)])


## Из каких моделей складывается вид детали: [имя, числа для MultiMesh]. С «~» - то, что рисует только тень.
static func _look(p: Piece, lod: int, clad: bool, painted: bool, puff := true) -> Array:
	var out := []
	var m := p.mesh
	if lod > 1 or lod == 1 and p.stuff != "wood" and p.stuff != "thatch":
		m = m + "_mid" if lod < 3 and G.has_mesh(m + "_mid") else far_mesh(p.item, m)
	if p.mesh == "p_ashlar" and p.size.y < 0.5 and lod < 3 and G.has_mesh("p_step"):
		m = "p_step"
	if p.data.get("full", false) and p.item == "trough":
		m = "f_trough_full"
	elif p.data.has("gore") and G.has_mesh("p_gore"):
		m = "p_gore"
	var at := visual_xf(p)
	if p.item == "plaster":
		at = Transform3D(p.xf.basis * Basis.from_scale(snug(p.item, p.size)), p.xf.origin)
	var top := Build.flags(p)
	var tm := "" if top.is_empty() else Build.wear("p_flag", clad, lod)
	if tm != "":
		at = Transform3D(p.xf.basis * Basis.from_scale(p.size - Vector3(0, FLAG, 0)), p.xf.origin - p.xf.basis.y * FLAG * 0.5)
		out.append([tm, _pack(top, painted, Color.WHITE)])
	if lod < 2 or lod == 2 and clad:
		var roof := Build.lining(p)
		if not roof.is_empty() and lod < 2:
			out.append(["p_boards", _pack(roof, painted, Color.WHITE)])
		elif not roof.is_empty():
			var under := p.xf.basis.y * -signf(p.xf.basis.y.y)
			out.append(["p_plank_far", _pack([Transform3D(p.xf.basis * Basis.from_scale(p.size * Vector3(1, 0, 1) + Vector3(-0.05, 0.03, -0.03)), p.xf.origin + under * p.size.y * 0.5)], painted, Color.WHITE)])
		if p.item == "ashlar" and p.data.has("out") and p.size.z < 0.42 and p.size.y > 0.24:
			# Каменный дом изнутри оштукатурен: голая кладка выглядела бы рисунком на ровной стене.
			var inn := p.xf.basis.z * -float(p.data.out)
			out.append(["p_plaster_far", _pack([Transform3D(p.xf.basis * Basis.from_scale(snug("plaster", Vector3(p.size.x, p.size.y, 0.05))), p.xf.origin + inn * (p.size.z * 0.5 - 0.005))], painted, Color.WHITE)])
	if lod < 2 and painted and str(p.data.get("skin", "")) == "board" and p.data.has("back"):
		# Дощатый дом обшит и изнутри: некрашеными досками.
		var inn := Trims.clad(p.xf, p.size, {"skin": "board", "out": -int(p.data.get("out", -1))})
		if G.has_mesh(inn[0]):
			out.append([inn[0], _pack(inn[1], true, Paint.over(Color(str(p.data.back)), G.mesh(inn[0]), inn[0]))])
	if p.size.y < 0.6 and p.size.z < 0.6 and not p.data.has("ring") and G.has_mesh(p.mesh + "_grout"):
		# Кладка: вблизи в швах виден раствор, дальше камни сходятся вплотную.
		var over := Basis.from_scale(Vector3(1.0 + 0.016 / p.size.x, 1.0 + 0.012 / p.size.y, 1.0))
		if m == p.mesh:
			out.append([m + "_grout", _pack([Transform3D(at.basis * over * Basis.from_scale(Vector3(1, 1, 0.5)), at.origin)], painted, Paint.tint(p, m) if painted else Color.WHITE)])
		else:
			at.basis = at.basis * over
	var skin := Build.coat(p)
	var sm := "" if skin.is_empty() else Build.wear(skin[0], clad, lod, puff)
	if sm.begins_with("p_boards"):
		# Под досками настила - ровный брус, а не одна доска, растянутая на весь лист: у той край скруглён на три сантиметра вниз и на
		# десять вглубь, и сбоку, с воды, доски висели над ним в воздухе, а кромка причала шла зубцами.
		m = far_mesh(p.item, p.mesh)
	if not sm.begins_with("p_belt") and sm != "p_ring" and not sm.begins_with("p_sign") and not p.data.has("trim"):
		_sided(out, p, m, at, painted)
	if sm == "p_course" and lod > 1:
		out.append(["p_course0", _pack(skin[1], painted, Paint.tint(p, "p_course0") if painted else Color.WHITE)])
	elif sm in ["p_curb", "p_course"]:
		for e in 2:
			var half: Array = []
			for n in range(e, (skin[1] as Array).size(), 2):
				half.append(skin[1][n])
			if not half.is_empty():
				out.append(["%s%d" % [sm, e], _pack(half, painted, Paint.tint(p, "%s%d" % [sm, e]) if painted else Color.WHITE)])
	elif sm != "":
		out.append([sm, _pack(skin[1], painted, Paint.tint(p, sm) if painted and str(p.data.get("skin", "board")) == "board" else Color.WHITE)])
	# Тень рисует простая модель без контура: разницы не видно, а граней втрое меньше. На каком расстоянии ей пропасть, решает шейдер.
	# Обстановка городского дома всегда под крышей: её тень всё равно накрыта тенью дома.
	if p.data.has("trim"):
		out.append(["~" + str(skin[0]) + "_far", _pack(skin[1], false, Color.WHITE)])  # сквозь перила светит солнце
	elif not (p.data.has("lot") and p.mesh in ROOMY or p.mesh == "f_rug"):
		out.append(["~" + far_mesh(p.item, p.mesh), _pack([visual_xf(p)], false, Color.WHITE)])
	return out


static func _pack(list: Array, tinted: bool, c: Color) -> PackedFloat32Array:
	var f := PackedFloat32Array()
	for t: Transform3D in list:
		var b := t.basis
		var o := t.origin
		f.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])
		if tinted:
			f.append_array([c.r, c.g, c.b, c.a])
	return f


## Участок показывается разом: и стены, и окна с дверями. До этого стоит прежний вид, а у нового участка - ничего.
var _later: Array[Dictionary] = []  # участки, которым ещё отдать в работу тени, заслоны и утварь


func _adorn(j: Dictionary) -> void:
	if not _regions.has(j.k) or not _regions[j.k].live or int(_regions[j.k].get("no", 0)) != int(j.no):
		return  # участок уснул или его уже перерисовали снова
	_fit_rooms(j.k, j.rooms)
	var cast: Dictionary = j.cast
	for n: Variant in j.nodes:
		var own: Array = (n as Fitted).still_shade() if is_instance_valid(n) and n is Fitted else []
		if not own.is_empty():
			if not cast.has(own[0]):
				cast[own[0]] = PackedFloat32Array()
			cast[own[0]].append_array(_pack([own[1]], false, Color.WHITE))
	_mould_shade(j.k, cast)
	_mould_cover(j.k, j.cover)


var _times := 0  # сколько участков нарисовано


## hard - вместе с соседними участками, в кадре, когда дом сменяет модель: таять тут нечему.
func _finish(j: Dictionary, hard := false) -> void:
	var since := Laps.open()
	Laps.made(&"участок")
	var r: Dictionary = _regions[j.k]
	_times += 1
	r.no = _times
	j.no = _times
	r.upto = j.top
	r.shut = j.shut
	r.panes = j.panes
	if j.has("room"):
		_room_in(r, j.room[0], j.room[1])
	for n: Variant in j.lean:
		if is_instance_valid(n):
			(n as Fitted).lean = j.lean[n]
	var groups: Dictionary = j.groups
	var logs: Dictionary = r.get("hewn", {})
	if j.has("logs"):
		for k: Variant in j.logs:
			(j.logs[k][0] as Node3D).visible = true
			if logs.has(k):
				(j.logs[k][0] as Node).queue_free()  # пока готовили, она уже встала
		logs = logs.merged(j.logs)
		j.logs = {}
	r.hewn = Build.show_hewn(self, logs, j.hewn)
	for k: Variant in j.forms:
		# Пока участок готовили, стапель мог опустеть: детали уже на судне, и рисует их оно.
		j.forms[k] = (j.forms[k] as Array).filter(func(p: Piece) -> bool: return is_same(parts.get(p.id), p))
	r.forms = Shaped.show(self, r.get("forms", {}), j.forms)
	Laps.shut(&"постройки: вставка, рубленое", since)
	var cast := {}
	for m: String in groups.keys():
		if m.begins_with("~"):
			cast[G.mesh(m.trim_prefix("~"))] = groups[m]
			groups.erase(m)
	j.cast = cast
	if j.get("now", true):
		_adorn(j)
	else:
		_later.append(j)  # тени, заслоны и утварь - следующим кадром: их всё равно лепит рабочий поток
	# Сменилась только подробность, а не постройка: прежний вид тает в новый.
	var look := int(j.lod) * 4 + int(j.clad) * 2 + int(j.puff)
	var soft: bool = not hard and r.get("seen", false) and r.get("look", look) != look
	r.look = look
	if (r.get("ghosts", []) as Array).any(func(n: Variant) -> bool: return is_instance_valid(n)):
		for n: MultiMeshInstance3D in (r.mm as Dictionary).values():
			Melt.finish(n)
	for n: Variant in r.get("ghosts", []):
		if is_instance_valid(n):
			(n as Node).queue_free()
	r.ghosts = []
	for m: String in r.mm.keys():
		if soft and (not groups.has(m) or Build._sum(j, m) != r.sums.get(m, 0)) and Melt.able(r.mm[m]):
			r.ghosts.append(r.mm[m])
			Melt.away(r.mm[m])
			r.mm.erase(m)
		elif not groups.has(m) or j.has("fresh") and (j.fresh as Dictionary).has(m):
			(r.mm[m] as Node3D).visible = false
			_waste.append(r.mm[m])
			r.mm.erase(m)
	var born: Array[MultiMeshInstance3D] = []
	for m: String in groups:
		var n: MultiMeshInstance3D = r.mm.get(m)
		if n == null:
			n = (j.fresh as Dictionary).get(m) if j.has("fresh") else null
			if n:
				j.fresh.erase(m)
				n.visible = true
				r.sums[m] = Build._sum(j, m)
			else:
				n = _heap(m, j.painted, r.get("lite", 0))
			r.mm[m] = n
			born.append(n)
		var tinted: bool = j.painted
		if n.multimesh.use_colors != tinted:
			n.multimesh.instance_count = 0
			n.multimesh.use_colors = tinted
		var f: PackedFloat32Array = groups[m]
		var sum := Build._sum(j, m)
		if n.multimesh.instance_count == 0 or r.sums.get(m, 0) != sum:
			n.multimesh.instance_count = f.size() / (16 if tinted else 12)
			n.multimesh.buffer = f
			r.sums[m] = sum
	if soft:
		for n in born:
			Melt.show(n)
	r.ready = true
	if r.get("seen", false):
		for n: Variant in j.nodes:
			if is_instance_valid(n):
				var own: bool = not (n is Fitted and (n as Fitted).lean)
				if soft and not own and (n as Node3D).visible:
					# Окно прячется, когда его простая модель проявилась вся.
					(n as Node).create_tween().tween_callback(func() -> void: (n as Node3D).visible = (n as Node3D).visible and not (n as Fitted).lean).set_delay(Melt.LAST)
				else:
					(n as Node3D).visible = own
	elif hard:
		_veil(j.k, true, true)
	elif (j.get("now", true) or r.get("solo", false) and _towns_only(r)) and not _guarded.has(j.k):
		_veil(j.k, true)
	else:
		_veil(j.k, false)
		_reveal(j.k)


const INDOOR := 30.0  # от середины участка: домашнюю утварь видно изнутри и через окно, дальше её не рисуем

## Утварь участка (Nooks) - одна сетка на всё: видов вещей десятки, и отдельной кучей каждый - лишний вызов отрисовки. Лепит рабочий
## поток. Смена подробности стен её не касается.
func _fit_rooms(k: Vector3i, list: Array) -> void:
	var r: Dictionary = _regions[k]
	var key := _room_key(list)
	if r.get("room_key", 0) == key:
		return
	if list.is_empty():
		_room_in(r, key, null)
		return
	r.room_key = key
	G.job(func() -> void:
		var m := Nooks.fuse(list)
		(func() -> void:
			if not _regions.has(k) or _regions[k] != r or r.get("room_key", 0) != key:
				return
			var since := Laps.open()
			_room_in(r, key, m)
			Laps.shut(&"сдача: утварь дома", since)).call_deferred(), false, _plot_of(k).get_center())


## Порядок не важен: вещь могла из картинки стать деталью.
static func _room_key(list: Array) -> int:
	var key := 0
	for q: Array in list:
		key += hash(q)
	return key


## Поставить готовую сетку утвари. Когда её слепили вместе с кучами, она встаёт в одном кадре со стенами.
func _room_in(r: Dictionary, key: int, m: ArrayMesh) -> void:
	r.room_key = key
	if m == null:
		if r.get("room") != null:
			(r.room as Node).queue_free()
			r.room = null
		return
	var n: MeshInstance3D = r.get("room")
	if n == null:
		n = MeshInstance3D.new()
		n.material_override = G.mat("solid")
		n.lod_bias = 0.5
		Shade.cast(n, false)
		Shaped.ranged(n, 0.0, INDOOR)
		n.visible = r.get("seen", false)
		add_child(n)
		r.room = n
	n.mesh = m


## Тени участка - одна сетка на все детали: силуэту ни цвет, ни узор не нужны, а вызовов на снимок уходило по одному на каждый вид
## детали. Лепит её рабочий поток, до этого стоит прежняя. Смена подробности тень не меняет, тогда и лепить нечего.
func _mould_shade(k: Vector3i, cast: Dictionary) -> void:
	var r: Dictionary = _regions[k]
	var key := cast.hash()
	if r.get("cast_key", 0) == key:
		return
	r.cast_key = key
	var list := []
	for m: Mesh in cast:
		list.append([m, cast[m]])
	G.job(func() -> void:
		# Силуэт новой детали спрашивают у видеосервера: главный поток ждал бы, пока тот дорисует кадр.
		var mesh := _fuse(list.map(func(q: Array) -> Array: return [_husk(q[0]), q[1]]))
		(func() -> void:
			if not is_instance_valid(self) or not is_same(_regions.get(k), r) or r.get("cast_key", 0) != key:
				return
			var n: MeshInstance3D = r.get("cast")
			if n == null:
				n = MeshInstance3D.new()
				n.material_override = G.mat("fused")
				Shade.cast(n, true, true)
				add_child(n)
				r.cast = n
			var since := Laps.open()
			n.mesh = mesh
			_shade_near(k, r)
			Laps.shut(&"сдача: тень участка", since)).call_deferred(), false, _plot_of(k).get_center())


## Заслон участка, см. Cover. Детали сменились - прежний убираем сразу: за разобранной стеной не должно зиять пустое место.
func _mould_cover(k: Vector3i, f: PackedFloat32Array) -> void:
	var r: Dictionary = _regions[k]
	var key := hash(f)
	if r.get("cover_key", 0) == key:
		return
	r.cover_key = key
	_uncover(r)
	if f.is_empty():
		return
	G.job(func() -> void:
		var a := Cover.leaves(f)
		(func() -> void:
			if not is_instance_valid(self) or not is_same(_regions.get(k), r) or r.get("cover_key", 0) != key:
				return
			var since := Laps.open()
			_uncover(r)
			r.cover = Cover.hang(self, Cover.form(a))
			(r.cover as Node3D).visible = r.get("seen", false)
			Laps.shut(&"сдача: заслон участка", since)).call_deferred(), false, _plot_of(k).get_center())


static func _uncover(r: Dictionary) -> void:
	if r.get("cover") != null:
		(r.cover as Node).free()
		r.erase("cover")


const ROOMY: Array[String] = ["f_bed", "f_chair", "f_shelf", "f_chest", "f_table", "f_rug"]
const BLUR := 0.05  # точка карты теней - 8 см, упрощение мельче неё не видно. Растяжение детали не в счёт: движок для общих сеток его тоже не считал

## Ступени модели от подробной к грубой: [на сколько отступает от настоящей, точки граней подряд].
static func _husk(mesh: Mesh) -> Array:
	var had: Variant = G.noted(mesh, "husk")
	if had != null:
		return had
	Laps.asked(&"силуэт детали")
	var out := [[0.0, G.faces(mesh)]]
	if mesh.get_surface_count() == 1:
		var d := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
		var l: Array = d.get("lods", [])
		var a: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if not l.is_empty() else PackedVector3Array()
		for i in l.size():
			out.append([float(l[i].edge_length), _corners(a, l[i].index_data)])
	G.note(mesh, "husk", out)
	return out


## Углы граней по номерам точек, как их держит видеочип.
static func _corners(v: PackedVector3Array, raw: PackedByteArray) -> PackedVector3Array:
	var short := v.size() <= 65536
	var out := PackedVector3Array()
	out.resize(raw.size() / (2 if short else 4))
	for i in out.size():
		out[i] = v[raw.decode_u16(i * 2) if short else raw.decode_u32(i * 4)]
	return out


static func _fuse(list: Array) -> ArrayMesh:
	var v := PackedVector3Array()
	for q: Array in list:
		var f: PackedFloat32Array = q[1]
		for i in range(0, f.size(), 12):
			var t := Transform3D(Vector3(f[i], f[i + 4], f[i + 8]), Vector3(f[i + 1], f[i + 5], f[i + 9]), Vector3(f[i + 2], f[i + 6], f[i + 10]), Vector3(f[i + 3], f[i + 7], f[i + 11]))
			var step: Array = q[0][0]
			for o: Array in q[0]:
				if float(o[0]) <= BLUR:
					step = o
			v.append_array(t * (step[1] as PackedVector3Array))
	if v.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	st.index()
	return st.commit()


## Дальше Shade.REACH тень растаяла: такой участок в снимок не идёт.
func _shade_near(k: Vector3i, r: Dictionary) -> void:
	var n: MeshInstance3D = r.get("cast")
	if n == null:
		return
	var b := _plot_of(k)
	var p := G.flat(G.player.global_position)
	# Деталь записана на участок по середине и может торчать наружу.
	var on: bool = r.get("seen", false) and p.distance_to(p.clamp(G.flat(b.position), G.flat(b.end))) < Shade.REACH + 9.0
	if n.visible != on:
		n.visible = on


## Показать или скрыть всё, что нарисовано на участке.
func _veil(k: Vector3i, on: bool, hard := false) -> void:
	var r: Dictionary = _regions[k]
	# Вдали постройка проступает, а не выскакивает; у самых ног ждать нечего.
	var soft: bool = on and not hard and not r.get("seen", false) and G.player.active and _region_gap(k) > STEPS[1]
	r.seen = on
	if on:
		r.erase("since")
	for m: String in r.mm:
		(r.mm[m] as Node3D).visible = on
		if soft and not (r.mm[m] as Node).has_meta("melt"):
			Melt.show(r.mm[m])
			r.whole = Time.get_ticks_msec() + int(Melt.LAST * 1000.0) + 60
	_shade_near(k, r)
	for n: String in ["room", "cover"]:
		if r.get(n) != null:
			(r[n] as Node3D).visible = on
	for q: Array in (r.get("hewn", {}) as Dictionary).values():
		(q[0] as Node3D).visible = on
	for q: Dictionary in (r.get("forms", {}) as Dictionary).values():
		for list: Array in (q.n as Dictionary).values():
			for n: Variant in list:  # среди сеток лежит и подпись вида
				if n is Node3D:
					(n as Node3D).visible = on
	for id: int in r.ids:
		var p: Piece = parts[id]
		if p.node and p.den == k:
			p.node.visible = on and not p.hid and not (p.node is Fitted and (p.node as Fitted).lean)


## На участке только детали домов города. Склад или мостки по соседству моделью не подменены: им соседей ждать надо,
## иначе на набережной сперва появлялась одна стена склада.
## Перебрать участок - это сотни деталей, а спрашивают о нём соседи и по многу раз за кадр: помним ответ, пока на участке ничего не изменилось.
func _towns_only(r: Dictionary) -> bool:
	if int(r.get("town_at", -1)) == int(r.walls):
		return r.town
	r.town_at = r.walls
	r.town = true
	for id: int in r.ids:
		if not (parts[id] as Piece).data.has("lot"):
			r.town = false
			break
	return r.town


## Детали перешли от города к деревне или обратно (data.lot).
func handed(ids: Array) -> void:
	for id: int in ids:
		if parts.has(id):
			_regions[(parts[id] as Piece).rk].erase("town_at")
			_regions[(parts[id] as Piece).den].erase("town_at")


const PATIENT := 300  # столько кадров участок ждёт соседей


## Дом часто стоит на двух-трёх участках: ещё не виденные соседи показываются вместе, когда готовы все.
## Дома города ждать соседей не должны: до готовности там стоит модель (solo).
func _reveal(k: Vector3i) -> void:
	var mine: Dictionary = _regions[k]
	# Терпение считаем кадрами, а не часами: на слабой машине сосед за четыре секунды не успевал, и дом вставал куском - окно и труба
	# без стен.
	if not mine.has("since"):
		mine.since = Engine.get_process_frames()
	var patient := Engine.get_process_frames() - int(mine.since) < PATIENT
	if patient and mine.has("stuck"):
		# Того же соседа ждали и в прошлый раз: пока он не готов, обходить остальных незачем.
		var w: Dictionary = _regions.get(mine.stuck, {})
		if not w.is_empty() and w.live and not w.get("seen", false) and not w.get("ready", false) and not w.ids.is_empty():
			return
		mine.erase("stuck")
	var group: Array[Vector3i] = [k]
	var been := {k: true}
	var i := 0
	while i < group.size() and group.size() < 60:
		var at := group[i]
		i += 1
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					var q := at + Vector3i(x, y, z)
					if been.has(q) or not _regions.has(q):
						continue
					been[q] = true
					var r: Dictionary = _regions[q]
					if not r.live or r.get("seen", false) or r.ids.is_empty() or r.get("solo", false) and _towns_only(r):
						continue
					if not r.get("ready", false):
						if patient:
							# Ждут его все, кого успели обойти: они стоят цепочкой, и каждый прошёл бы её заново ради того же ответа.
							for w in group:
								_regions[w].stuck = q
							return
						continue
					group.append(q)
	var go := _entire(group)  # терпение кончилось - ждать чужих больше не будем, но куском дом не встанет и тогда
	for q in group:
		if not go.has(q):
			_regions[q].nap = Engine.get_process_frames() + 20  # дом ещё не весь: вся эта кучка спросит не раньше, см. _patrol
	for q: Vector3i in go:
		_veil(q, true, _guarded.has(q))
	_greet(go.keys())


static var _carved: Dictionary = {}  # метка рубленой детали -> сетка


static func _carve_key(p: Piece) -> int:
	return hash([p.item, p.mesh, p.data.get("cuts"), p.data.get("tips"), p.data.get("was"), p.size, _tone(p), p.data.get("skin"), p.data.get("out"), p.data.get("deck")])


## Целое, из которого вырублена деталь: [где оно стоит, из каких сеток сложено, его размеры, где на нём середина детали].
static func whole(p: Piece) -> Array:
	var was: Array = p.data.get("was", [p.size.x, 0.0])
	var q := Piece.new()
	q.item = p.item
	q.stuff = p.stuff
	q.mesh = p.mesh
	q.fix = p.fix
	q.data = p.data
	q.size = Vector3(float(was[0]), p.size.y, p.size.z)
	q.xf = p.xf * Transform3D(Basis.IDENTITY, Vector3(-float(was[1]), 0, 0))
	var at := Build.visual_xf(q)
	return [at, q, float(was[1])]


## Что лепить: [сетки целого по местам, размеры целого, где середина, длина, зарубки, острия]. Сетки читает главный поток, режет - любой.
static func _wood(p: Piece) -> Array:
	var w := whole(p)
	var q: Piece = w[1]
	var back := (w[0] as Transform3D).affine_inverse()
	var src := []
	for e: Array in Build._look(q, 0, true, true) if p.v == null else [[p.mesh, _pack([w[0]], true, Paint.tint(p, p.mesh))]]:
		if str(e[0]).begins_with("~") or not G.has_mesh(e[0]):
			continue
		var f: PackedFloat32Array = e[1]
		for i in range(0, f.size(), 16):
			var t := Transform3D(Vector3(f[i], f[i + 4], f[i + 8]), Vector3(f[i + 1], f[i + 5], f[i + 9]), Vector3(f[i + 2], f[i + 6], f[i + 10]), Vector3(f[i + 3], f[i + 7], f[i + 11]))
			t = back * t
			src.append([Notch.lists(G.mesh(e[0])), Transform3D.IDENTITY if t.is_equal_approx(Transform3D.IDENTITY) else t, Color(f[i + 12], f[i + 13], f[i + 14], f[i + 15])])
	return [src, q.size, w[2], p.size.x, (p.data.get("cuts", []) as Array).duplicate(true), (p.data.get("tips", [0.0, 0.0]) as Array).duplicate()]


## Готовы ли сетки рубленых деталей участка. Вырезать полсотни брёвен в одном кадре - рывок, поэтому режет поток.
func _carve(j: Dictionary) -> bool:
	if j.has("carving"):
		return j.carving.done
	var had: Dictionary = _regions[j.k].get("hewn", {})
	var list := []
	for k: Variant in j.hewn:
		var p: Piece = j.hewn[k]
		if not had.has(k) and not _carved.has(_carve_key(p)):
			list.append([_carve_key(p), _wood(p)])
	if list.size() < 3:
		return true
	var box := {"done": false}
	j.carving = box
	G.rush(func() -> void:
		var out := {}
		for q: Array in list:
			if not out.has(q[0]):
				out[q[0]] = Notch.carve.callv(q[1])
		(func() -> void:
			if _carved.size() > 600:
				_carved.clear()
			_carved.merge(out)
			box.done = true).call_deferred(), _plot_of(j.k).get_center())
	return false


## Сетка рубленой детали. Готовой нет - режет поток, а пока стоит прежняя, у только что тронутой - целая: удар не стоит кадра.
static func _hewn(n: MeshInstance3D, p: Piece, key: int) -> void:
	n.set_meta("cut", key)
	if _carved.has(key):
		n.mesh = _carved[key]
		return
	var src := _wood(p)
	if n.mesh == null:
		n.mesh = Notch.carve(src[0], src[1], src[2], src[3], [], [0.0, 0.0])  # без среза, но со своей краской: резать почти нечего, это быстро
	var id := n.get_instance_id()  # делу - номер, а не узел: см. G.rush
	G.rush(func() -> void:
		var m: ArrayMesh = Notch.carve.callv(src)
		(func() -> void:
			var o := instance_from_id(id) as MeshInstance3D
			if o != null and o.get_meta("cut", 0) == key:
				o.mesh = m).call_deferred())


## Рубленые детали рисуются каждая своей сеткой. was - прежние узлы: номер -> [узел, метка состояния].
static func show_hewn(parent: Node3D, was: Dictionary, now: Dictionary) -> Dictionary:
	var out := {}
	for k: Variant in now:
		var p: Piece = now[k]
		var sign_ := _carve_key(p)
		var q: Array = was.get(k, [])
		if q.is_empty():
			var n := MeshInstance3D.new()
			n.material_override = G.mat("multi:ship" if parent is Vehicle else "house")  # свет и тень те же, что у целых соседей
			Shade.cast(n, true)
			parent.add_child(n)
			q = [n, 0]
		if q[1] != sign_:
			q[1] = sign_
			_hewn(q[0], p, sign_)
		q[0].transform = whole(p)[0]
		out[k] = q
	for k: Variant in was:
		if not out.has(k):
			was[k][0].queue_free()
	return out


func piece_at(body: Object, shape: int) -> Piece:
	if body is Vehicle:
		return (body as Vehicle).piece_at(shape)
	if body is StaticBody3D and (body as Node).has_meta("region"):
		var r: Dictionary = _regions.get((body as Node).get_meta("region"), {})
		if r.is_empty():
			return null
		var id: int = (body.get_meta("map") as Dictionary).get((body as StaticBody3D).shape_find_owner(shape), -1)
		return parts.get(id)
	if body is Node and (body as Node).has_meta("pid"):
		return parts.get((body as Node).get_meta("pid"))
	return null


## Дом свёрнут: тела, в которых нет ничего, кроме его деталей, уходят целиком. Вынимать из тела формы по одной дорого: физика каждый раз
## складывает его заново.
func shed(ids: Array) -> void:
	var by := {}
	var plain := {}  # участки, где ушедшее было видно
	for id: int in ids:
		var p: Piece = parts.get(id)
		if p != null and p.owner_id >= 0 and p.body != null:
			(by.get_or_add(p.body, []) as Array).append(p)
			if not p.hid:
				plain[p.den] = true
	for b: StaticBody3D in by:
		var r: Dictionary = _regions.get(b.get_meta("region"), {})
		if r.is_empty() or not r.live or is_same(b, r.body) or (b.get_meta("map") as Dictionary).size() != (by[b] as Array).size():
			continue
		for p: Piece in by[b]:
			p.owner_id = -1
			p.body = null
		(r.bodies as Array).erase(b)
		if is_same(b, r.get("raw")):
			r.erase("raw")
		b.queue_free()
	for k: Vector3i in plain:
		_hush(_regions[k])


var _stirred: Array = []  # откуда ушли детали потока: [место, радиус]


## Поток деталей на этот кадр кончился: вещи, что лежали на ушедших, просыпаются. Вещей перебираем один раз, а не на каждой детали.
func settle_stream() -> void:
	if _stirred.is_empty() or G.loose == null:
		_stirred.clear()
		return
	var box := AABB(_stirred[0][0], Vector3.ZERO)
	var far := 0.0
	for q: Array in _stirred:
		box = box.expand(q[0])
		far = maxf(far, q[1])
	for b: LooseItem in G.loose.lying(box.grow(far)):
		for q: Array in _stirred:
			if b.freeze and b.global_position.y > (q[0] as Vector3).y + 0.05 and b.global_position.distance_to(q[0]) < float(q[1]) + b.size().length() * 0.5:
				b.wake()
				break
	_stirred.clear()


## Лежат ли на этой детали листы настила. Лист надо распустить на доски, пока опора цела, и каждый - десятки миллисекунд: ставим их в очередь, по
## одному за кадр. Правда - опору пока убирать рано.
func unroll_over(id: int) -> bool:
	var p: Piece = parts.get(id)
	if p == null:
		return false
	_unroll_over(p)
	for q in structure.neighbors(id):
		if q in _unroll:
			return true
	return false


func remove(id: int, burnt := false) -> void:
	var p: Piece = parts.get(id)
	if p == null:
		return
	if not lifting and p.data.has("lot"):
		G.folk.quarter.hurt(p.data.lot, id)
	if not stream and not lifting:
		# Настил теряет опору: пока она на месте, лист расходится на доски, а какие удержатся, решит расчёт.
		for q in structure.neighbors(id):
			var over: Piece = parts.get(q)
			if over and Flooring.bears(p, over) and Flooring.sheet(over) and _regions[over.rk].live:
				var left: Array[int] = [q]
				while not left.is_empty():
					Flooring.split(parts[left.pop_back()])
					left.append_array(Flooring.rest)
	if p.pre & WEB:
		_culled += 1
	var near := structure.neighbors(id)
	# Свёрнутый дом уходит целиком: считать, держится ли его половина, незачем, да и рухнула бы она на глазах.
	if not stream:
		for q in near:
			_dirty[q] = true
	if burnt and not lifting:
		p.data.burnt = true
		(func() -> void:
			var c := Laps.open()
			Wall.check(p)
			Laps.shut(&"постройки: стена после огня", c)).call_deferred()
	if not lifting and not near.is_empty() and G.player and G.player.active and p.xf.origin.distance_squared_to(G.player.global_position) < 1600.0 and not p.data.has("scaf") and _grounded(p):
		_loosed.append_array(near)
	structure.remove(id)
	if not lifting and not stream and not p.data.has("nook"):
		_shaken.append([p.xf.origin, p.size.length() * 0.5 + 1.8, Engine.get_physics_frames() + 2])
	var r: Dictionary = _regions[p.rk]
	r.ids.erase(id)
	r.roots.erase(id)
	if r.low.erase(id):
		r.erase("rows")
	keels.erase(id)
	if r.free.has(id):
		r.free.erase(id)
		r.rev += 1
	r.walls += 1
	var d: Dictionary = _regions[p.den]
	if p.den != p.rk:
		d.ids.erase(id)
		d.walls += 1
		d.erase("first")
	if r.live:
		if p.owner_id >= 0:
			p.body.remove_shape_owner(p.owner_id)
			(p.body.get_meta("map") as Dictionary).erase(p.owner_id)
			p.owner_id = -1
			if p.hid:
				pass  # его и так не видно
			elif (stream or burnt) and (d.get("calm", false) or not d.dirty):
				_hush(d)
			else:
				_soil(d)
				d.calm = false
		elif not p.hid and (stream or p.node is Fitted) and (d.get("calm", false) or not d.dirty):
			_hush(d)  # тело уже ушло целиком, см. shed, а картинку перерисовать надо
		if p.node:
			p.node.queue_free()
	elif p.den != p.rk and not p.hid:
		_hush(d)
	parts.erase(id)
	if p.data.has("keel") or p.data.get("form", "") == "keel":
		Yard.changed(p, false)
	p.pack.ids.erase(id)
	p.pack.inner = []
	p.pack.stale = true
	if p.pack.ids.is_empty():
		_packs.erase(id >> 5)
	p.pack = null
	if G.loose and p.size.x > 0.3:
		if stream:
			_stirred.append([p.xf.origin, p.size.length() * 0.5])
		else:
			G.loose.stir(p.xf.origin, p.size.length() * 0.5)
	if p.data.has("rid") or Rig.soft(p):
		rig.dirty = true
	_doom.erase(id)
	G.fires.part_gone(id)


func remove_piece(p: Piece) -> void:
	if p.v:
		p.v.detach(p)
	else:
		remove(p.id)


func nail(p: Piece) -> void:
	p.nailed = true
	if p.v:
		return
	structure.remove(p.id)
	_weigh(p)
	_dirty[p.id] = true


func touch_region(p: Piece) -> void:
	if p.v == null and _regions.has(p.den):
		_regions[p.den].erase("first")
		_soil(_regions[p.den])
		_regions[p.den].calm = false


func stack_of(p: Piece) -> Dictionary:
	if p.fix == "lamp":
		return Lamps.stack(p)
	if p.fix == "lashed" and p.data.has("st"):
		return (p.data.st as Dictionary).duplicate(true)  # увязанный груз - это сам груз, со всем, что внутри
	var st := {"id": p.item, "n": 1}
	if p.item == "hatchnet":
		st.g = [p.size.x, p.size.z]
		st.kg = Hatch.heft(p.size)
	if p.data.has("scaf"):
		st.n = int(p.data.get("n", 1))
		return st
	if Shaped.of(p.data):
		if p.item == "keel":
			st.l = p.size.x
		elif p.item == "rib":
			st.k = int(p.data.k)
		else:
			st.n = int(p.data.get("n", 1))
			if p.size.x < 1.7 and st.n == 1:
				st.l = snappedf(p.size.x, 0.05)
		return st
	if p.item == "trestle":
		st.k = int(p.data.get("k", 2))
		return st
	if p.data.has("cost"):
		st.n = int(p.data.cost)
		return st
	var d: Dictionary = Items.get_def(p.item)
	if d.has("part") and not d.part.get("real", false) and absf(p.size.x - float(d.part.size.x)) > 0.04:
		st.l = snappedf(p.size.x, 0.05)
	if p.data.has("of"):
		st.of = p.data.of
	return st


func spill(p: Piece) -> void:
	for st: Dictionary in p.data.get("items", []):
		if not st.is_empty():
			G.loose.drop(st, p.xf.origin + Vector3(0, 0.5, 0))
	p.data.erase("items")


## Деталь сорвалась: из неподвижной становится падающей.
func knock(id: int, push := Vector3.ZERO) -> void:
	# У детали судна номера в постройках нет.
	if id < 0:
		return
	var p: Piece = parts.get(id)
	if p == null:
		return
	spill(p)
	remove(id)
	if p.data.has("poly"):
		G.snd.at("glass_break" if p.item == "window" else "thud", p.xf.origin)
		Fx.burst(p.xf.origin, Color("bfe0e4") if p.item == "window" else Color("b98a58"), 14, 2.0)
		return
	if G.player.global_position.distance_to(p.xf.origin) > 60.0:
		G.loose._far.append({"st": stack_of(p), "xf": p.xf, "own": p.folk > 0})
		return
	if masonry(p):
		# Упала целая стена: рассыпается на камни, а не летит плитой.
		G.snd.at("collapse", p.xf.origin, -3.0) if p.size.x * p.size.y * p.size.z > 0.8 else G.snd.at("thud", p.xf.origin)
		Fx.dust(p.xf.origin, clampf(p.size.length() * 0.5, 0.8, 3.0))
		_rubble(p, AABB(-p.size * 0.5, p.size), push)
		return
	if (p.stuff in ["brick", "stone", "adobe"] or p.data.has("slat")) and G.rng.randf() < 0.45 and G.loose.get_child_count() > 40:
		Fx.dust(p.xf.origin, 0.8)
		return
	var st := stack_of(p)
	if p.data.has("tips"):
		st.tips = p.data.tips  # упало таким, каким его срубили
	if p.data.has("soot"):
		st.soot = true  # и на земле чёрное
	var stuck := int(p.data.get("sev", 0)) == 3 and absf(p.xf.basis.x.y) < 0.5 and p.stuff == "wood" and not p.data.has("slat")
	if stuck:
		# Середина зажата между венцами: выкатывается из стены к тому, кто рубил.
		var n := p.xf.basis.x.cross(Vector3.UP).normalized()
		push = n * signf((G.player.global_position - p.xf.origin).dot(n) + 0.001) * 1.9
	var b := G.loose.spawn(st, p.xf, push + Vector3(G.rng.randf_range(-0.3, 0.3), 0, G.rng.randf_range(-0.3, 0.3)))
	b.angular_velocity = Vector3.ZERO if stuck else Vector3(G.rng.randf_range(-1, 1), G.rng.randf_range(-1, 1), G.rng.randf_range(-1, 1))
	if stuck:
		b.slip_out(maxf(p.size.y, p.size.z))
	if p.folk > 0:
		b.set_meta("own", true)


## Из чего сложена кладка: этим она и рассыпается.
const MASON: Dictionary = {"ashlar": "stone", "plaster": "brick", "block": "stone", "brick": "brick", "adobe": "clay"}


## Крупная кладка: одна деталь на целый простенок. Ломается по камню, а не вся разом.
static func masonry(p: Piece) -> bool:
	return MASON.has(p.item) and p.v == null and p.fix == "" and not p.data.has("poly") and (p.size.x > 0.75 or p.size.y > 0.5)


## Камни из кладки: сколько их вылетает из такого объёма.
func _rubble(p: Piece, box: AABB, push: Vector3) -> int:
	var vol := box.size.x * box.size.y * box.size.z
	var n := clampi(ceili(vol / 0.07), 1, 9)
	if G.player.global_position.distance_to(p.xf * box.get_center()) > 70.0:
		return n
	for i in n:
		if G.loose.get_child_count() > 90:
			break
		var o := p.xf * (box.position + box.size * Vector3(G.rng.randf_range(0.15, 0.85), G.rng.randf_range(0.15, 0.85), G.rng.randf_range(0.15, 0.85)))
		var b := G.loose.spawn({"id": MASON[p.item], "n": 1}, Transform3D(Basis(Vector3.UP, G.rng.randf() * TAU), o), push * G.rng.randf_range(0.5, 1.2) + Vector3(G.rng.randf_range(-0.8, 0.8), G.rng.randf_range(0.0, 1.2), G.rng.randf_range(-0.8, 0.8)))
		b.angular_velocity = Vector3(G.rng.randf_range(-5, 5), G.rng.randf_range(-5, 5), G.rng.randf_range(-5, 5))
		if p.folk > 0:
			b.set_meta("own", true)
	return n


## Выбить из кладки дыру полуразмера r вокруг точки. Остаток распадается на прямоугольные куски вокруг дыры, и дальше их
## держит или не держит расчёт прочности: над широкой дырой стена садится сама.
func breach(p: Piece, at: Vector3, r: float, push := Vector3.ZERO) -> int:
	var half := p.size * 0.5
	var l := (p.xf.affine_inverse() * at).clamp(-half, half)
	var lo := Vector3.ZERO
	var hi := Vector3.ZERO
	var up := 1
	for i in 3:
		# Дыра идёт по швам: камни в кладке ростом в 0,3 м.
		var step := 0.3 if i == 1 else 0.4
		lo[i] = maxf(-half[i], -half[i] + floorf((l[i] - r + half[i]) / step) * step)
		hi[i] = minf(half[i], maxf(lo[i] + step, -half[i] + ceilf((l[i] + r + half[i]) / step - 0.35) * step))
		if absf(p.xf.basis[i].normalized().y) > 0.7:
			up = i
	var a := -half
	var b := half
	var keep: Array[AABB] = []
	# Сначала режем по высоте: сверху и снизу остаются целые ряды.
	for i: int in [up, (up + 1) % 3, (up + 2) % 3]:
		if lo[i] - a[i] > 0.02:
			var e := b
			e[i] = lo[i]
			keep.append(AABB(a, e - a))
			a[i] = lo[i]
		if b[i] - hi[i] > 0.02:
			var s := a
			s[i] = hi[i]
			keep.append(AABB(s, b - s))
			b[i] = hi[i]
	var item := p.item
	var data := p.data.duplicate(true)
	data.erase("dent")
	var folk := p.folk
	var xf := p.xf
	remove(p.id)
	var n := _rubble(p, AABB(a, b - a), push)
	for q in keep:
		var s := q.size
		if s.x * s.y * s.z < 0.02 or minf(s.x, minf(s.y, s.z)) < 0.12:
			_rubble(p, q, push * 0.3)
			continue
		var d := data.duplicate(true)
		d.folk = folk
		add(item, xf * Transform3D(Basis.IDENTITY, q.get_center()), s, d, true)
	Fx.dust(at, 0.9 + r)
	return n


func hit_piece(p: Piece, dmg: float, push := Vector3.ZERO) -> void:
	if masonry(p):
		# Пулей простенок не свалить: чем толще кладка, тем слабее её берёт.
		dmg *= clampf(0.12 / maxf(0.02, p.size.x * p.size.y * p.size.z), 0.03, 1.0)
	p.hp -= dmg
	if p.v:
		p.v.hurt_piece(p)
		return
	if p.hp <= 0.0:
		G.snd.at("crack", p.xf.origin)
		Fx.dust(p.xf.origin, 1.0)
		knock(p.id, push)


func hit_at(body: Object, shape: int, dmg: float) -> void:
	var p := piece_at(body, shape)
	if p:
		hit_piece(p, dmg)


## Взрыв или удар ядра.
func blast(at: Vector3, r: float, dmg: float) -> void:
	for id in structure.near(at, r):
		var p: Piece = parts.get(id)
		if p and masonry(p):
			# Ядро ломает кладку там, куда попало, а не там, где у детали середина.
			var near := p.xf * (p.xf.affine_inverse() * at).clamp(-p.size * 0.5, p.size * 0.5)
			if near.distance_to(at) < r * 0.7:
				breach(p, near, clampf(dmg / 380.0, 0.25, 0.95) * (1.0 - 0.4 * near.distance_to(at) / r), (near - at).normalized() * 3.0)
			continue
		if p:
			var v := p.xf.origin - at
			hit_piece(p, dmg * clampf(1.2 - v.length() / r, 0.0, 1.0), v.normalized() * 5.0)


## Перерубить деталь в точке. Так делают окна и двери в срубе - любой кривизны. Короткий обрубок не висит в
## стене, а выпадает; если в ряду осталось меньше половины, стену ведёт (Wall).
func cut(p: Piece, at: Vector3) -> void:
	if p.v:
		p.v.cut(p, at)
		return
	if Shaped.of(p.data):
		Yard.breach(p, null, at, 0.16)
		G.snd.at("crack", at, -4.0)
		return
	p = strip(p, at)
	var x := clampf((p.xf.affine_inverse() * at).x, -p.size.x * 0.5, p.size.x * 0.5)
	var old := p.xf
	var two := Notch.halves(p.data, x, p.size)
	remove(p.id)
	for h: Dictionary in two:
		if h.len < 0.10:
			continue
		var xf := old * Transform3D(Basis.IDENTITY, Vector3(h.mid, 0, 0))
		var size := Vector3(h.len - 0.012, p.size.y, p.size.z)
		if h.len < SHORT and p.stuff == "wood" and not p.nailed:
			_chip(p.item, xf, size, h.data)
			continue
		h.data.nail = p.nailed
		h.data.folk = p.folk
		if p.item == "plank":
			h.data.alt = int(p.mesh == "p_plank2")
		add(p.item, xf, size, h.data)
	G.snd.at("crack", at, -4.0)
	Wall.check(p, at)


## Срезать остриё, оставшееся от топора: торец ровный, бревно на ладонь короче.
func trim(p: Piece, end: int) -> void:
	var tips: Array = (p.data.tips as Array).duplicate()
	var off := minf(maxf(p.size.y, p.size.z) * 0.5 * 1.5, p.size.x * 0.4) * 0.72
	tips[end] = 0.0
	var real: Piece = p.v._real(p) if p.v else p
	if real == null:
		return
	var data := real.data.duplicate(true)
	if float(tips[0]) + float(tips[1]) <= 0.0:
		data.erase("tips")
	else:
		data.tips = tips
	for c: Array in data.get("cuts", []):
		c[0] = float(c[0]) + off * (0.5 if end == 1 else -0.5)
	data.erase("was")
	var xf := p.xf * Transform3D(Basis.IDENTITY, Vector3(off * (-0.5 if end == 1 else 0.5), 0, 0))
	var size := Vector3(p.size.x - off, p.size.y, p.size.z)
	if p.v:
		var v := p.v
		v._free_part(real)
		v.attach(p.item, xf, size, data)
		return
	lifting = true
	remove(p.id)
	lifting = false
	add(p.item, xf, size, data)


## Торчит ли деталь дальше соседок: {end - какой конец, x - где резать}. Смотрим на параллельные брёвна сверху, снизу и
## рядом, а у угла - на грань поперечной стены.
func flush(p: Piece, at: Vector3) -> Dictionary:
	if p.v or p.fix != "" or p.data.has("poly") or Shaped.of(p.data) or p.size.x < 0.6:
		return {}
	var inv := p.xf.affine_inverse()
	var x := (inv * at).x
	var end := 1 if x > 0.0 else 0
	var e := 1.0 if end == 1 else -1.0
	var dir := p.xf.basis.x.normalized()
	var best := INF
	var votes := 0
	for id in structure.near(p.xf * Vector3(e * p.size.x * 0.5, 0, 0), 1.3):
		var q: Piece = parts.get(id)
		if q == null or q == p or q.fix != "" or q.data.has("poly") or Shaped.of(q.data):
			continue
		var d := q.xf.basis.x.normalized().dot(dir)
		var o := inv * q.xf.origin
		if absf(d) > 0.985 and Vector2(o.y, o.z).length() < maxf(p.size.y, p.size.z) * 1.4 + 0.05:
			var qe := e * o.x + q.size.x * 0.5
			if qe > 0.3 and qe < p.size.x * 0.5 - 0.03 and qe < absf(x) + 0.06:
				best = minf(best, qe) if votes == 0 else maxf(best, qe)
				votes += 1
	if votes == 0:
		# Обшивка у угла: режем по дальней грани поперечной доски или бревна.
		for id in structure.near(p.xf * Vector3(e * p.size.x * 0.5, 0, 0), 0.9):
			var q: Piece = parts.get(id)
			if q == null or q == p or q.fix != "" or Shaped.of(q.data) or absf(q.xf.basis.x.normalized().dot(dir)) > 0.25:
				continue
			var o := inv * q.xf.origin
			var half := Mason.extent(q.xf.basis.orthonormalized(), q.size, dir)
			var qe := e * o.x + half
			if absf(o.y) < 0.5 and qe > 0.3 and qe < p.size.x * 0.5 - 0.03 and qe < absf(x) + 0.06:
				best = minf(best, qe)
				votes += 1
	return {"end": end, "x": best * e} if votes > 0 else {}


## Срезать деталь по этому месту, лишнее падает обрезком.
func shorten(p: Piece, f: Dictionary) -> void:
	var e := 1.0 if int(f.end) == 1 else -1.0
	var from := -p.size.x * 0.5 * e
	var to := float(f.x)
	var len := absf(to - from)
	var data := p.data.duplicate(true)
	var tips: Array = (data.get("tips", [0.0, 0.0]) as Array).duplicate()
	tips[int(f.end)] = 0.0
	if float(tips[0]) + float(tips[1]) <= 0.0:
		data.erase("tips")
	else:
		data.tips = tips
	var mid := (from + to) * 0.5
	var cuts := []
	for c: Array in data.get("cuts", []):
		if absf(float(c[0]) - mid) < len * 0.5:
			c[0] = float(c[0]) - mid
			cuts.append(c)
	data.cuts = cuts
	if cuts.is_empty():
		data.erase("cuts")
	data.erase("was")
	data.nail = p.nailed
	var rest := p.size.x - len
	if rest > 0.12:
		_chip(p.item, p.xf * Transform3D(Basis.IDENTITY, Vector3(to + e * rest * 0.5, 0, 0)), Vector3(rest, p.size.y, p.size.z), {})
	var xf := p.xf * Transform3D(Basis.IDENTITY, Vector3(mid, 0, 0))
	lifting = true
	remove(p.id)
	lifting = false
	add(p.item, xf, Vector3(len, p.size.y, p.size.z), data, true)


## Вынуть старое бревно и сразу вставить новое на его место: стена не успевает осесть.
func swap(p: Piece, st: Dictionary) -> void:
	var xf := p.xf
	var size := p.size
	var old := stack_of(p)
	var data := {"nail": p.nailed} if p.nailed else {}
	for k: String in ["pegs", "folk"]:
		if p.data.has(k):
			data[k] = p.data[k]
	lifting = true
	remove(p.id)
	lifting = false
	add(str(st.id), xf, size, data, true)
	var out := (G.player.global_position - xf.origin) * Vector3(1, 0, 1)
	G.loose.spawn(old, xf.translated(out.normalized() * 0.5), out.normalized() * 1.2)


## Обрубок летит наружу, к тому, кто рубит.
func _chip(item: String, xf: Transform3D, size: Vector3, data: Dictionary) -> void:
	var st := {"id": item, "n": 1, "l": snappedf(size.x, 0.05)}
	if data.has("tips"):
		st.tips = data.tips
	var out := (G.player.global_position - xf.origin) * Vector3(1, 0, 1)
	var e := G.loose.spawn(st, xf, out.normalized() * 1.6 + Vector3(0, 0.6, 0))
	e.angular_velocity = Vector3(G.rng.randf_range(-3, 3), G.rng.randf_range(-3, 3), G.rng.randf_range(-3, 3))


## Ход рубки или пиления: зарубка углубляется, потом деталь делится.
func chew(p: Piece, at: Vector3, amount: float, saw := false) -> bool:
	var real: Piece = p.v._real(p) if p.v else p
	if real == null:
		return false
	if Shaped.of(real.data):
		if real.data.form in ["keel", "rib"]:
			hit_piece(p, amount * 60.0)
			return false
		real.data.hack = float(real.data.get("hack", 0.0)) + amount * 1.6
		if real.data.hack < 1.0:
			return false
		real.data.erase("hack")
		cut(p, at)
		return true
	if p.v == null:
		real = strip(p, at)
		p = real
	var local := p.xf.affine_inverse() * at
	var k := Notch.chop(real.data, p.size, local, amount / clampf(p.size.y * p.size.z * 14.0, 0.12, 3.0), saw)
	if k >= 1.0:
		cut(p, at)
		return true
	if p.v:
		p.v._dirty = true
	else:
		fresh(p)
		_unroll_over(p)
	return false


var _unroll: Array[int] = []  # листы настила, которые по полосе за кадр расходятся на доски: под ними рубят балку


## Взялись за балку: пол над ней расходится на доски заранее, а не весь в тот миг, когда она переломится.
func _unroll_over(p: Piece) -> void:
	for id in structure.neighbors(p.id):
		var q: Piece = parts.get(id)
		if q and not id in _unroll and Flooring.bears(p, q) and Flooring.sheet(q):
			_unroll.append(id)


## Скоро упадёт: t - через сколько секунд, push - куда поведёт.
func doom(id: int, t: float, push := Vector3.ZERO) -> void:
	if parts.has(id) and not _doom.has(id):
		_doom[id] = t
		_push[id] = push


func ground_changed(p: Vector3, r: float) -> void:
	Pits.touch(p, r)
	for id in structure.near(p, r):
		var q: Piece = parts.get(id)
		if q:
			structure.set_grounded(id, _grounded(q))
			_dirty[id] = true


func stand_on(p: Piece) -> void:
	var id := p.id if p else -1
	if id == _under:
		return
	if _under >= 0 and parts.has(_under):
		structure.set_extra(_under, 0.0)
	_under = id
	if p:
		structure.set_extra(id, 85.0)
		_dirty[id] = true


## Обойти участки: кому проснуться, кому уснуть, у кого сменить подробность. За кадр - двадцатая часть, полный круг меньше чем за полсекунды.
func _patrol() -> void:
	if _beat.is_empty():
		_beat = _regions.keys()
		_step = int(_beat.size() / 20.0 * clampf(get_process_delta_time() * 60.0, 1.0, 4.0)) + 1  # трижды в секунду и на медленном телефоне
	var until := Time.get_ticks_usec() + G.us(5000)
	var shown_ := false  # уже показали кого-то в этом кадре
	var slept := false  # и уложили
	for i in _step if G.player.active else _beat.size():
		if _beat.is_empty():
			break
		var k: Vector3i = _beat.pop_back()
		if not _regions.has(k):
			continue
		var r: Dictionary = _regions[k]
		if r.has("den"):
			if r.ids.is_empty():
				if r.has("over") and not _swapping(k):
					_raze(k)
				continue
			if not _towns_only(r):
				if _region_dist(k) > 6.5 * REGION and not _swapping(k):
					var out := Laps.open()
					_scatter(k)
					Laps.shut(&"постройки: обход, дом по участкам", out)
					continue
			elif not r.get("seen", false):
				continue  # ещё или уже стоит моделью
			if not r.has("sighted") and _region_gap(k) < SIGHT:
				_look_out(r)
		if r.ids.is_empty() and not r.live:
			continue
		var d := _region_dist(k)
		if r.has("den"):
			d = 0.0  # спать ему незачем: свернут или разойдётся по участкам
		if not r.live:
			if d < 5.0 * REGION:
				_asleep.append([d, k])
			continue
		if d > 6.0 * REGION:
			if slept and G.player.active:
				_beat.push_front(k)  # участок далеко, спешить некуда: второй уснёт в другом кадре
				continue
			var nap := Laps.open()
			if _part(k):
				_sleep_region(k)
				slept = true
			Laps.shut(&"постройки: обход, засыпание", nap)
			continue
		if r.get("ready", false) and not r.get("seen", false) and Engine.get_process_frames() > int(r.get("nap", -1)):
			if shown_ and G.player.active and Time.get_ticks_usec() > until:
				_beat.push_front(k)  # двух соседних домов в одном кадре не показываем: подождёт конца круга
			else:
				shown_ = true
				var since := Laps.open()
				_reveal(k)
				Laps.shut(&"постройки: обход, показ", since)
		_repaint(k, r)
		_shade_near(k, r)
		if not (r.get("forms", {}) as Dictionary).is_empty():
			Shaped.focus(r.forms, G.player.camera.global_position)
		if _refine(k, r) and not r.dirty:
			_soil(r)
			r.calm = true  # изменилась только подробность: можно и подождать кадр-другой
			if _region_gap(k) < CLOSE:
				r.want = true
	if not _beat.is_empty() or _asleep.is_empty():
		return
	# Ближние участки просыпаются первыми и без очереди, дальние - по одному за раз.
	var asleep := _asleep
	_asleep = []
	asleep.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if G.player.active:
		_rising = asleep  # по одному за кадр, см. _rise
		return
	_awake(asleep)


var _rising: Array = []


## Разбудить следующий участок, ближний первым.
func _rise() -> void:
	while not _rising.is_empty():
		var q: Array = _rising.pop_front()
		if _regions.has(q[1]) and not _regions[q[1]].live:
			if _region_dist(q[1]) < 5.0 * REGION:
				_awake([[_region_dist(q[1]), q[1]]])
			return


func _awake(asleep: Array) -> void:
	var until := Time.get_ticks_usec() + G.us(3000)
	for i in asleep.size():
		if i > 0 and float(asleep[i][0]) > 2.5 * REGION and Time.get_ticks_usec() > until:
			break
		_wake_region(asleep[i][1])
		var up: Dictionary = _regions[asleep[i][1]]
		# Дома города до поры стоят моделями: рисовать их участок одним махом, на весь кадр, незачем.
		var town := _towns_only(up)
		# Остальное в игре тоже встаёт по частям, ближнее первым: сразу целиком - только то, до чего рукой подать.
		var near: bool = town or G.player.active and _region_gap(asleep[i][1]) > CLOSE
		up.calm = near or float(asleep[i][0]) > 2.5 * REGION
		_loud = _loud or not up.calm
		if near and float(asleep[i][0]) <= 2.5 * REGION:
			up.want = true
		if i > 0 and Time.get_ticks_usec() > until + G.us(5000):
			break


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"постройки", since)


func _each_frame(dt: float) -> void:
	if G.player == null:
		return
	_tick -= dt
	_creak -= dt
	if not _loosed.is_empty():
		var near := _loosed
		_loosed = PackedInt32Array()
		var c := Laps.open()
		Slip.released(near)
		Laps.shut(&"постройки: подпорки судна", c)
	var fell := Laps.open()
	var stop := Time.get_ticks_usec() + G.us(5000)
	var down := 0
	for id: int in _doom.keys():
		if not _doom.has(id):
			continue  # упало вместе с соседом
		_doom[id] -= dt
		if _doom[id] <= 0.0:
			if down > 0 and G.player.active and Time.get_ticks_usec() > stop:
				continue  # рушится многое разом: остальное упадёт в следующем кадре
			down += 1
			_doom.erase(id)
			if parts.has(id):
				var p: Piece = parts[id]
				if G.rng.randf() < 0.4:
					G.snd.at("crack", p.xf.origin, -3.0)
				if p.size.x * p.size.y * p.size.z > 0.05 or G.rng.randf() < 0.25:
					Fx.dust(p.xf.origin, 0.9)
				knock(id, _push.get(id, Vector3.ZERO))
				_push.erase(id)
	Laps.shut(&"постройки: падение", fell)
	if not _unroll.is_empty():
		var id: int = _unroll.pop_back()
		if parts.has(id):
			for q in Flooring.split(parts[id]):
				fresh(q)
			_unroll.append_array(Flooring.rest)
	if _tick < 0.0 and not (_dirty.is_empty() and _shaken.is_empty()):
		_tick = 0.12
		_solve()
	elif not _thinking and Engine.get_process_frames() % 32 == 0 and G.player.active and structure.has_method(&"behind") and int(structure.call(&"behind")) > 2000:
		_think(PackedInt32Array())
	var mark := Laps.open()
	_at_home()
	Laps.shut(&"постройки: обход, дом у стены", mark)
	_patrol()
	if not _rising.is_empty():
		var up := Laps.open()
		_rise()
		Laps.shut(&"постройки: обход, пробуждение", up)
	Laps.shut(&"постройки: обход", mark)
	mark = Laps.open()
	var began := Time.get_ticks_usec()
	if not _waking.is_empty() and G.turn(&"пробуждение"):
		_rouse(began + G.spare(1200))
	for i in mini(clampi(_waste.size() / 20, 4, 16) if G.player.active else _waste.size(), _waste.size()):
		(_waste.pop_back() as Node).queue_free()
	G.spent(began)
	var part := Laps.open()
	for i in mini(2 if G.player.active else _panes.size(), _panes.size()):
		open_eye(_panes.pop_front())
	_swap_step()
	Laps.shut(&"постройки: подмена", part)
	part = Laps.open()
	# Смену подробности разносим по кадрам: у деревни разом меняется десяток участков, и кадр вставал колом.
	var next: Variant = null
	var best := INF
	# Пока один участок собирают, новых из очереди не берут: перебирать её всю каждый кадр незачем.
	var look: bool = _slow.is_empty() or _loud or Engine.get_process_frames() % 4 == 0
	if look and not _slow.is_empty() and not _slow.want and _todo.keys().any(_urgent):
		# У стены дом стоит моделью: чужая перерисовка уступает и начнётся заново.
		var late_: Vector3i = _slow.k
		_slow = {}
		if _regions.has(late_) and _regions[late_].live:
			_hush(_regions[late_])
	_loud = false
	for k: Vector3i in _todo.keys() if look else []:
		if not _regions.has(k):
			_todo.erase(k)
			continue
		var r: Dictionary = _regions[k]
		if not r.live or not r.dirty:
			_todo.erase(k)
			continue
		if r.get("calm", false):
			# Из тех, что могут подождать, первым идёт ближний: под ногами подробность нужнее.
			if _slow.is_empty() and not r.has("waking") and not (r.has("swap") and _held.has(k)) and (r.get("want", false) or Engine.get_process_frames() - int(r.get("hot", -9)) > 2):
				var d := _queue_gap(k, r.get("want", false))
				if _urgent(k):
					d -= 1000.0  # ради такого чужую сборку бросают, значит, и начинают с него: иначе брошенный ближний начинался бы снова и снова
				if d < best:
					best = d
					next = k
			continue
		if r.get("seen", false) and _region_dist(k) > 1.5 * REGION:
			_hush(r)  # чинят или ломают поодаль: пара кадров там незаметна
			continue
		if not _slow.is_empty() and _slow.k == k:
			_slow = {}
		_drop_held(k)
		r.calm = false
		_redraw(k)
	Laps.shut(&"постройки: сбор участка: чья очередь", part)
	Laps.shut(&"постройки: сбор участка: очередь", mark)
	var part_ := Laps.open()
	if next != null and _slow.is_empty():
		_regions[next].calm = false
		_drop_held(next)
		var want: bool = _regions[next].get("want", false)
		_slow = _begin(next)
		_slow.ms = 1500 if best > 1.5 * REGION else 3000 if _regions[next].get("seen", false) else 5000
		_slow.least = 700 if int(_slow.ms) < 5000 else 3000  # под боком ещё пусто: тут не до экономии
		if want and best < 2.0 * REGION:
			_slow.ms = 5000
			_slow.least = 3000  # здесь дом ещё стоит моделью
	Laps.shut(&"постройки: сбор участка: начало", part_)
	part_ = Laps.open()
	if not _slow.is_empty():
		began = Time.get_ticks_usec()
		if not (_regions.has(_slow.k) and _regions[_slow.k].live):
			_slow = {}
		elif G.turn(&"сбор участка", 2.0 if _slow.want else 1.0, _slow.want and _flat_gap(_slow.k) < CLOSE * 2.0) and _gather(_slow, began + G.spare(int(_slow.ms), int(_slow.least))):
			_held[_slow.k] = _slow
			_slow = {}
		G.spent(began)
	Laps.shut(&"постройки: сбор участка: детали", part_)
	Laps.shut(&"постройки: сбор участка", mark)
	mark = Laps.open()
	# За кадр встаёт один участок, ближний первым. Чего ещё ждут от рабочего потока, стоят прежними.
	var done: Variant = null
	best = INF
	for k: Vector3i in _held.keys():
		if not (_regions.has(k) and _regions[k].live):
			_drop_held(k)
			continue
		if _held[k].has("set"):
			continue  # ждёт остальные участки дома, см. _swap_step
		var d := _queue_gap(k, _held[k].want)
		var carved := _carve(_held[k])  # спрашиваем каждого: так все резцы заняты сразу
		carved = _pile_up(_held[k]) and carved
		if d < best and carved and not (_held[k].nodes as Array).any(func(n: Variant) -> bool: return is_instance_valid(n) and n is Fitted and (n as Fitted).raw and not _held[k].lean.get(n, false)):
			best = d
			done = k
	if (done == null or _later.size() > 3) and not _later.is_empty() and G.room(&"тени") and G.turn(&"тени участка"):
		began = Time.get_ticks_usec()
		_adorn(_later.pop_front())
		G.cost(&"тени", began)
		G.spent(began)
	if done != null:
		began = Time.get_ticks_usec()
		var j: Dictionary = _held[done]
		# Здесь дом ещё стоит моделью. До него дальше шестнадцати метров - вставка ждала своей очереди среди леса, земли и прочих по восемь
		# кадров на каждый приём, и бегущий за эти полторы секунды успевал добежать.
		var near: bool = best <= CLOSE or j.want and _flat_gap(done) < CLOSE * 3.0
		if G.turn(&"вставка участка", 3.0 if near else 1.5, near) and _prepare(j, began + (G.spare(4000, 3000) if near else G.spare(2000, 1000))):
			if _regions[done].has("swap"):
				j.set = true
			else:
				_held.erase(done)
				j.now = false
				var u := Time.get_ticks_usec()
				_finish(j)
				G.cost(&"участок", u)
				for n: Node in (j.fresh as Dictionary).values():
					n.queue_free()  # пока готовили, такую кучу участок уже завёл
		G.spent(began)
	Laps.shut(&"постройки: вставка участка", mark)


const STANDS: Array[String] = ["table", "bed", "chest", "barrel", "sit", "workbench", "rug"]  # стоит на полу, а не держится за стену
var _shaken: Array = []  # где убрали деталь: [место, как далеко от неё смотреть утварь, с какого шага физики]


## Утварь, из-под которой выбили пол или стену, падает вместе с ними.
func _topple() -> void:
	# Тело убранной детали физика забывает на следующем шаге: раньше спрашивать, есть ли опора, рано.
	var now := Engine.get_physics_frames()
	var list := _shaken.filter(func(q: Array) -> bool: return int(q[2]) <= now)
	if list.is_empty():
		return
	_shaken = _shaken.filter(func(q: Array) -> bool: return int(q[2]) > now)
	var seen := {}
	for q: Array in list:
		for id in structure.near(q[0], q[1]):
			var p: Piece = parts.get(id)
			if p == null or seen.has(id) or _doom.has(id) or not (Nooks.light(p.data, p.item, p.size) or p.fix in STANDS and not p.nailed and p.v == null and p.mesh not in MID) or not _regions[p.rk].live:
				continue
			seen[id] = true
			if not _propped(p):
				_doom[id] = G.rng.randf_range(0.04, 0.35)
	_tumble(list)


## Кто спал или сидел на провалившемся полу, просыпается уже в падении: стоячих тянет вниз и так.
func _tumble(list: Array) -> void:
	if G.folk == null:
		return
	for who: Person in G.folk.people:
		if not is_instance_valid(who) or who.dead or not who.state in ["sleep", "sit"]:
			continue
		var at := who.global_position
		if not list.any(func(q: Array) -> bool: return at.y > (q[0] as Vector3).y - 0.3 and at.distance_to(q[0]) < float(q[1])):
			continue
		if G.ray(at + Vector3(0, 0.5, 0), at - Vector3(0, 0.6, 0), G.LAYER_BUILD | G.LAYER_TERRAIN).is_empty():
			who.listen()
			who.state = "idle"


## Есть ли пол под вещью или стена за ней. Половик мягкий: дыра под любой его четвертью - и он проваливается.
func _propped(p: Piece) -> bool:
	if _grounded(p):
		return true  # лежит прямо на земле: её тело проба не видит, и лежанка у костра падала оттого, что рядом убрали бочонок
	if p.fix == "rug":
		for k: Vector2 in [Vector2(-0.3, -0.3), Vector2(0.3, -0.3), Vector2(-0.3, 0.3), Vector2(0.3, 0.3)]:
			if not _rests(p, p.xf * Transform3D(Basis.IDENTITY, Vector3(p.size.x * k.x, -0.06, p.size.z * k.y)), Vector3(0.12, 0.16, 0.12)):
				return false
		return true
	if p.stuff != "stone" and p.data.has("nook") and not p.data.has("perch") and not Nooks.hung(p.data.nook) or p.fix in STANDS and not p.nailed:
		# Шкаф и кровать стоят на полу, а не держатся за стену: половины донца мало, если середина уже над дырой.
		var legs := 0
		for k: Vector2 in [Vector2(-0.35, -0.35), Vector2(0.35, -0.35), Vector2(-0.35, 0.35), Vector2(0.35, 0.35)]:
			legs += int(_rests(p, p.xf * Transform3D(Basis.IDENTITY, Vector3(p.size.x * k.x, -p.size.y * 0.5 - 0.04, p.size.z * k.y)), Vector3(0.1, 0.2, 0.1)))
		return legs > 2 or _rests(p, p.xf * Transform3D(Basis.IDENTITY, Vector3(0, -p.size.y * 0.5 - 0.04, 0)), Vector3(0.1, 0.2, 0.1))
	if p.nailed:
		return _rests(p, p.xf, Nooks.held(p.size))
	return _rests(p, p.xf * Transform3D(Basis.IDENTITY, Vector3(0, -p.size.y * 0.5, 0)), Vector3(p.size.x * 0.8, 0.24, maxf(0.1, p.size.z * 0.8)))


func _rests(p: Piece, at: Transform3D, size: Vector3) -> bool:
	var box := BoxShape3D.new()
	var sp := PhysicsShapeQueryParameters3D.new()
	sp.shape = box
	sp.collision_mask = G.LAYER_BUILD | G.LAYER_TERRAIN
	box.size = size
	sp.transform = at
	for hit in get_world_3d().direct_space_state.intersect_shape(sp, 24):
		var b := piece_at(hit.collider, hit.shape)
		if b == null and not (hit.collider as Node).has_meta("map") or b != null and b != p and (p.data.has("perch") or not b.data.has("nook")):
			return true
	return false


func _solve() -> void:
	if not _shaken.is_empty():
		var c := Laps.open()
		_topple()
		Laps.shut(&"постройки: утварь без опоры", c)
	if _thinking:
		return  # прошлый расчёт ещё идёт: тронутое подождёт следующего
	var seeds := PackedInt32Array()
	for id: int in _dirty:
		if parts.has(id):
			seeds.append(id)
	_dirty.clear()
	if seeds.is_empty():
		return
	if G.player.active and structure.has_method(&"solve_aside"):
		_think(seeds)
		return
	var since := Laps.open()
	var from := Time.get_ticks_usec()
	var v: Dictionary = structure.solve(seeds)
	_tick = maxf(_tick, (Time.get_ticks_usec() - from) * 1e-5)  # долгий счёт - реже: в пожар его просят без конца
	Laps.shut(&"постройки: прочность", since)
	_solved(v)


var _thinking := false  # рабочий поток считает прочность на двойнике, см. BuiltoStructure.solve_aside


## Расчёт идёт в рабочем потоке на копии всех деталей: в пожар просят его без конца, а связан в городе целый квартал. Пустой список - только
## передать копии накопившиеся перемены.
func _think(seeds: PackedInt32Array) -> void:
	_thinking = true
	var s := structure
	var me := get_instance_id()  # делу - номер, а не узел: см. G.rush
	G.job(func() -> void:
		var v: Dictionary = s.call(&"solve_aside", seeds)
		(func() -> void:
			var b := instance_from_id(me) as Build
			if b != null:
				b._thinking = false
				if not seeds.is_empty():
					var since := Laps.open()
					b._solved(v)
					Laps.shut(&"сдача: прочность построек", since)).call_deferred(), false, Vector3.INF, false)


## Что расчёт нашёл: кому трещать, кому падать. Пока он шёл, деталь могли и убрать.
func _solved(v: Dictionary) -> void:
	for k: String in ["crack", "fall"]:
		v[k] = Array(v[k]).filter(func(id: int) -> bool: return parts.has(id))
	Laps.made(&"деталей в расчёте", (v.stress as Dictionary).size())
	var loud := false
	for id: int in v.crack:
		if not _doom.has(id):
			_doom[id] = G.rng.randf_range(0.9, 1.5)  # сначала трещит, потом ломается
			loud = true
	for id: int in v.fall:
		if not _doom.has(id):
			_doom[id] = G.rng.randf_range(0.04, 0.35)
			loud = true
	if loud and _creak < 0.0:
		_creak = 0.8
		var id0: int = v.crack[0] if not (v.crack as Array).is_empty() else v.fall[0]
		var at: Vector3 = parts[id0].xf.origin
		G.snd.any("creak", 3, at, 3.0)
		Fx.dust(at, 0.7)
		if v.fall.size() + v.crack.size() > 12:
			G.snd.at("collapse", at, 4.0)
			G.player.shake(clampf(8.0 / maxf(2.0, at.distance_to(G.player.global_position)), 0.0, 1.0))
	elif not v.stress.is_empty() and _creak < 0.0:
		for id: int in v.stress:
			if v.stress[id] > 0.82 and parts.has(id):
				_creak = 5.0
				G.snd.any("creak", 3, parts[id].xf.origin, -2.0)
				Fx.dust(parts[id].xf.origin - Vector3(0, 0.2, 0), 0.4)
				if G.player.global_position.distance_to(parts[id].xf.origin) < 9.0:
					G.say(Lang.t("Скрипит: перегружено. Поставь опору"))
				break


# --- примерка: куда ляжет деталь


func _round(item: String) -> bool:
	return Items.get_def(item).get("part", {}).get("round", false)


## turn - четверти и доли поворота в градусах, tilt - номер наклона.
func plan(st: Dictionary, hit: Dictionary, cam_yaw: float, turn: float, tilt: int, free: bool, pose := 0, assist := false) -> Dictionary:
	var near := piece_at(hit.collider, hit.shape) if Camp.aimed == null else Camp.aimed
	if Yard.helps(st.id, near) and not (st.id == "yard"):
		var y := Yard.plan(st, hit, near, cam_yaw, turn)
		if not y.is_empty():
			return y
	if Camp.helps(st.id, near):
		var c := Camp.plan(st, hit, near, cam_yaw, turn)
		if not c.is_empty():
			return c
	var q := _plan(st, hit, cam_yaw, turn, tilt, free, pose, assist)
	if Yard.snap and not free and near and near.data.get("form", "") == "deck" and Items.get_def(st.id).part.get("real", false) and not st.id in Rig.SOFT and (hit.normal as Vector3).dot(near.xf.basis.y.normalized()) > 0.6:
		var s := Yard.ship_of(near)
		if s:
			var c := Yard.center(s, q.xf)
			q.xf = c.xf
			if c.why != "":
				q.why = c.why
	if free or tilt != 0 or st.id in Rig.SOFT or near and near.data.has("raft") or Items.get_def(st.id).part.get("real", false) or Items.get_def(st.id).part.stuff != "wood":
		return q
	return Mason.snug(q, hit.position)


func _plan(st: Dictionary, hit: Dictionary, cam_yaw: float, turn: float, tilt: int, free: bool, pose: int, assist: bool) -> Dictionary:
	var d: Dictionary = Items.get_def(st.id)
	var size: Vector3 = d.part.size
	if st.has("l"):
		size.x = st.l
	var real: bool = d.part.get("real", false)
	var target := piece_at(hit.collider, hit.shape)
	var tilt_b := Basis(Vector3(0, 0, 1), deg_to_rad(TILTS[tilt % TILTS.size()])) * Mason.pose_basis(pose) if not real else Basis.IDENTITY
	if assist and not real and target and pose == Mason.AUTO and tilt == 0:
		var s := Mason.suggest(st.id, size, hit, target, turn)
		if not s.is_empty() and (s.xf.origin as Vector3).distance_to(hit.position) < Mason.FAR:
			return s
	var pos: Vector3 = hit.position
	var n: Vector3 = hit.normal
	if st.id in Rig.SOFT:
		return _plan_spar(st.id, size, pos, n, target)
	if target and target.data.has("raft") and n.dot(target.v.global_basis.y) > 0.5:
		# На связке всё встаёт на её верх, как на пол: ровно по брёвнам или под углом через 15 градусов.
		var vb := target.v.global_basis
		var b := vb * Basis(Vector3.UP, deg_to_rad(snappedf(rad_to_deg(cam_yaw - vb.get_euler().y), 15.0) + turn)) * tilt_b
		var up := (absf(b.x.dot(vb.y)) * size.x + absf(b.y.dot(vb.y)) * size.y + absf(b.z.dot(vb.y)) * size.z) * 0.5
		return {"xf": Transform3D(b, pos + vb.y * (up - (0.02 if not real else 0.0))), "size": size, "target": target}
	if target == null or free or target.data.has("poly"):
		var step := 15.0 if not free else 5.0
		var yaw := deg_to_rad(snappedf(rad_to_deg(cam_yaw), step) + turn)
		var b := Basis(Vector3.UP, yaw) * tilt_b
		if pose == Mason.SLOPE and not real and target == null:
			# По склону: оба конца лежат на земле.
			var half := b.x * size.x * 0.46
			var ya := G.world.surface(pos.x - half.x, pos.z - half.z, pos.y + 2.5)
			var yb := G.world.surface(pos.x + half.x, pos.z + half.z, pos.y + 2.5)
			if absf(yb - ya) < size.x * 0.7:
				var x := (half * 2.0 + Vector3(0, yb - ya, 0)).normalized()
				var z := x.cross(Vector3.UP).normalized()
				b = Basis(x, z.cross(x), z)
				return {"xf": Transform3D(b, Vector3(pos.x, (ya + yb) * 0.5, pos.z) + b.y * (size.y * 0.5 - 0.05)), "size": size, "target": null}
		var up := absf(b.x.y) * size.x * 0.5 + absf(b.y.y) * size.y * 0.5 + absf(b.z.y) * size.z * 0.5
		if n.y < 0.4 and st.id in ["lantern_wall", "ladder", "sign", "shelf"]:
			b = Basis.looking_at(-Vector3(n.x, 0, n.z).normalized())
			return {"xf": Transform3D(b, pos + Vector3(n.x, 0, n.z).normalized() * size.z * 0.5), "size": size, "target": target}
		var off := up - (0.04 if not real else 0.0)
		if n.y < -0.4:
			off = -up
		if target and n.y < 0.4 and n.y > -0.4:
			var e := absf(b.x.dot(n)) * size.x * 0.5 + absf(b.y.dot(n)) * size.y * 0.5 + absf(b.z.dot(n)) * size.z * 0.5
			return {"xf": Transform3D(b, pos + n * e), "size": size, "target": target}
		return {"xf": Transform3D(b, pos + Vector3(0, off, 0)), "size": size, "target": target}
	# Прилаживаемся к соседу: берём его оси, прижимаемся к грани, ищем ровное место.
	var tb := target.xf.basis
	var fwd := Vector3(sin(cam_yaw), 0, cos(cam_yaw))
	var hx := Vector3(tb.x.x, 0, tb.x.z)
	if hx.length() < 0.3:
		hx = Vector3(tb.z.x, 0, tb.z.z)
	hx = hx.normalized()
	var base_yaw := atan2(-hx.z, hx.x)
	var quarter := roundf(angle_difference(base_yaw, cam_yaw) / (PI * 0.5)) * PI * 0.5
	var yaw2 := base_yaw + quarter + deg_to_rad(turn)
	var nb := Basis(Vector3.UP, yaw2) * tilt_b
	if real and st.id in ["lantern_wall", "ladder", "shelf"] and absf(n.y) < 0.5:
		nb = Basis.looking_at(-Vector3(n.x, 0, n.z).normalized())
	var ax := [tb.x, tb.y, tb.z]
	var face := Vector3.UP
	var best := -1.0
	for a: Vector3 in ax:
		for s: float in [-1.0, 1.0]:
			if (a * s).dot(n) > best:
				best = (a * s).dot(n)
				face = a * s
	var th := Vector3.ZERO
	var ext := func(b: Basis, s: Vector3, v: Vector3) -> float:
		return absf(b.x.dot(v)) * s.x * 0.5 + absf(b.y.dot(v)) * s.y * 0.5 + absf(b.z.dot(v)) * s.z * 0.5
	var e_new: float = ext.call(nb, size, face)
	var e_old: float = ext.call(tb, target.size, face)
	var lap := 1.0
	if _round(st.id) and _round(target.item) and face.y > 0.8 and absf(nb.x.dot(tb.x)) < 0.4:
		lap = 0.5  # врубка в полдерева: стены сруба смыкаются
	var c := target.xf.origin + face * (e_old + e_new) * lap
	for a: Vector3 in ax:
		if absf(a.dot(face)) > 0.7:
			continue
		var ht: float = ext.call(tb, target.size, a)
		var hn: float = ext.call(nb, size, a)
		var want: float = (pos - target.xf.origin).dot(a)
		var opts: Array[float] = [0.0, ht - hn, hn - ht]
		if hn < 0.55 and ht < 3.0 * hn + 0.5:
			for i in range(-6, 7):
				opts.append(i * hn)
		elif hn < 0.55:
			opts.append(roundf(want / hn) * hn)
		if hn > 0.8:
			opts.append_array([hn - 0.30 - ht + ht, -(hn - 0.30), ht + hn, -ht - hn])
		if ht > 0.8:
			opts.append_array([ht - 0.30, 0.30 - ht])
		var bo := want
		var bd := 0.45 if hn > 0.55 or ht > 0.8 else 9.0
		for o in opts:
			if absf(o - want) < bd:
				bd = absf(o - want)
				bo = o
		c += a * clampf(bo, -ht - hn + 0.03, ht + hn - 0.03)
	return {"xf": Transform3D(nb, c + th), "size": size, "target": target, "fwd": fwd}


## Рея ложится поперёк мачты с той стороны, где стоишь; гик торчит от мачты к тебе.
func _plan_spar(id: String, size: Vector3, pos: Vector3, n: Vector3, target: Piece) -> Dictionary:
	if id == "yard" and target and target.data.get("step", "") == "bow":
		var ax := target.xf.basis.x.normalized()
		var s2 := ax.cross(Vector3.UP).normalized()
		var on := target.xf.origin + ax * clampf((pos - target.xf.origin).dot(ax), 0.0, target.size.x * 0.44)
		return {"xf": Transform3D(Basis(s2, Vector3.UP, s2.cross(Vector3.UP)), on - Vector3(0, target.size.y * 0.5 + size.y * 0.5 + 0.05, 0)), "size": size, "target": target}
	if target == null or not Rig.upright(target):
		return {"xf": Transform3D(Basis.IDENTITY, pos + n * 0.2), "size": size, "target": target, "bad": Lang.t("Наведись на мачту: бревно, поставленное торчком")}
	var o := target.xf.origin
	var out := Vector3(n.x, 0, n.z)
	if out.length() < 0.3:
		out = (G.player.global_position - o) * Vector3(1, 0, 1)
	out = out.normalized()
	if target.v:
		# На судне рея встаёт ровно поперёк, гик - ровно вдоль.
		var b := target.v.global_basis
		var best := -1.0
		for a: Vector3 in [b.x, -b.x, b.z, -b.z]:
			if a.dot(n) > best:
				best = a.dot(n)
				out = (a * Vector3(1, 0, 1)).normalized()
	var r := maxf(target.size.y, target.size.z) * 0.5
	var side := Vector3.UP.cross(out)
	var at := Vector3(o.x, pos.y, o.z)
	if id == "yard":
		return {"xf": Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), at + out * (r + size.z * 0.5)), "size": size, "target": target}
	return {"xf": Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), at + out * (r + size.x * 0.5)), "size": size, "target": target}


## Можно ли поставить: не внутри другого и есть на что опереться.
func check(st: Dictionary, q: Dictionary) -> String:
	if st.id == "cannon":
		var no := RaftGun.refuse(q.get("target"))
		if no != "":
			return no
	if st.id in Rig.SOFT or q.has("yard"):
		return q.get("bad", "")
	var xf: Transform3D = q.xf
	var size: Vector3 = q.size
	var sp := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	var k := 0.45 if _round(st.id) else 0.86
	b.size = Vector3(maxf(0.03, size.x * (0.94 if size.x > 1.0 else k)), maxf(0.02, size.y * k), maxf(0.03, size.z * k))
	sp.shape = b
	sp.transform = xf
	sp.collision_mask = G.LAYER_BUILD | G.LAYER_BODY | G.LAYER_TREE
	for h: Dictionary in G.game.get_world_3d().direct_space_state.intersect_shape(sp, 4):
		return Lang.t("Здесь занято") if not h.collider is Player else Lang.t("Отойди чуть дальше")
	var p := Piece.new()
	p.xf = xf
	p.size = size
	if _grounded(p):
		return ""
	b.size = size + Vector3.ONE * 0.07
	sp.collision_mask = G.LAYER_BUILD | G.LAYER_VEHICLE
	if G.game.get_world_3d().direct_space_state.intersect_shape(sp, 2).is_empty():
		return Lang.t("Не на что опереть")
	return ""


# --- проёмы любой формы


## Ощупать отверстие в стене лучами: возвращает многоугольник в плоскости стены.
func probe_hole(from: Vector3, dir: Vector3, door: bool) -> Dictionary:
	var hit := G.ray(from, from + dir * 5.0, G.LAYER_BUILD)
	var seen: Array = []  # [место, куда смотрит грань, деталь]
	# Стену ищем вокруг направления взгляда: смотрим ведь в дыру.
	var side := dir.cross(Vector3.UP).normalized()
	var upv := side.cross(dir).normalized()
	for i in 24:
		var a := i * TAU / 24.0
		for k: float in [0.12, 0.24, 0.40]:
			var r := G.ray(from, from + (dir + (side * cos(a) + upv * sin(a)) * k).normalized() * 5.0, G.LAYER_BUILD)
			if not r.is_empty():
				var p := piece_at(r.collider, r.shape)
				if p and absf((r.normal as Vector3).y) < 0.5:
					seen.append([r.position, r.normal, p])
				break
	# Сквозь дыру видно и то, что за стеной (стул, полка): стена - та плоскость, на которой лежит больше всего точек.
	var wall: Array = []
	for q: Array in seen:
		var near := seen.filter(func(w: Array) -> bool: return absf(((w[0] as Vector3) - q[0]).dot(q[1])) < 0.45)
		if near.size() > wall.size():
			wall = near
	if wall.size() < 6:
		return {"bad": Lang.t("Наведись на проём в стене")}
	var walls: Array[Piece] = []
	var n_sum := Vector3.ZERO
	for q: Array in wall:
		walls.append(q[2])
		n_sum += q[1]
	var wb: Basis = walls[0].xf.basis
	var nrm := n_sum.normalized()
	var best := -1.0
	var wn := Vector3.BACK
	for a: Vector3 in [wb.x, wb.z, -wb.x, -wb.z, wb.y, -wb.y]:
		if absf(a.y) < 0.4 and a.dot(nrm) > best:
			best = a.dot(nrm)
			wn = Vector3(a.x, 0, a.z).normalized()
	var mid := Vector3.ZERO
	for p in walls:
		mid += p.xf.origin
	mid /= walls.size()
	var plane := Plane(wn, wn.dot(mid))
	var c: Variant = plane.intersects_ray(from, dir)
	if c == null or (c as Vector3).distance_to(from) > 5.5:
		return {"bad": Lang.t("Подойди к проёму")}
	var o: Vector3 = c
	var rx := Vector3.UP.cross(wn).normalized()
	var poly := PackedVector2Array()
	var miss := 0
	for i in 40:
		var a := i * TAU / 40.0
		var v := rx * cos(a) + Vector3.UP * sin(a)
		var r := G.ray(o, o + v * 2.4, G.LAYER_BUILD | G.LAYER_TERRAIN)
		if r.is_empty():
			miss += 1
			poly.append(Vector2(cos(a), sin(a)) * (0.0 if miss > 6 else 1.2))
		else:
			poly.append(Vector2(cos(a), sin(a)) * maxf(0.05, ((r.position as Vector3) - o).length()))
	if miss > 6 or not hit.is_empty() and hit.position.distance_to(from) < o.distance_to(from) - 0.3:
		return {"bad": Lang.t("Проём не замкнут: нужен край со всех сторон")}
	# Углы: лучи по кругу срезают их, поэтому добираем вершины по соседним граням.
	poly = _sharpen(poly)
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for q in poly:
		lo = lo.min(q)
		hi = hi.max(q)
	if (hi - lo).x < 0.25 or (hi - lo).y < 0.25:
		return {"bad": Lang.t("Слишком тесно: прорежь пошире")}
	if door and (hi - lo).y < 1.5:
		return {"bad": Lang.t("Для двери нужен проём выше полутора метров")}
	return {"poly": poly, "xf": Transform3D(Basis(rx, Vector3.UP, wn), o), "lo": lo, "hi": hi}


static func _sharpen(p: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := p.size()
	for i in n:
		var a := p[(i - 1 + n) % n]
		var b := p[i]
		var c := p[(i + 1) % n]
		var d := p[(i + 2) % n]
		out.append(b)
		var x: Variant = Geometry2D.line_intersects_line(b, b - a, c, d - c)
		if x != null and absf((b - a).normalized().cross((d - c).normalized())) > 0.6:
			var q: Vector2 = x
			if q.distance_to(b) < 0.55 and q.distance_to(c) < 0.55 and q.length() < maxf(b.length(), c.length()) * 1.35 and q.length() > minf(b.length(), c.length()):
				out.append(q)
	# Лишние точки на прямых не нужны.
	var res := PackedVector2Array()
	n = out.size()
	for i in n:
		var a := out[(i - 1 + n) % n]
		var c := out[(i + 1) % n]
		if absf((out[i] - a).normalized().cross((c - out[i]).normalized())) > 0.05 and out[i].distance_to(a) > 0.02:
			res.append(out[i])
	return res if res.size() > 2 else out


func add_fit(item: String, h: Dictionary) -> int:
	var size: Vector2 = h.hi - h.lo
	var mid: Vector2 = (h.hi + h.lo) * 0.5
	var poly := PackedVector2Array()
	for q: Vector2 in h.poly:
		poly.append(q - mid)
	var xf: Transform3D = h.xf
	xf.origin += xf.basis.x * mid.x + xf.basis.y * mid.y
	var flat := []
	for q in poly:
		flat.append([snappedf(q.x, 0.001), snappedf(q.y, 0.001)])
	return add(item, xf, Vector3(size.x, size.y, 0.09), {"poly": flat, "open": false})


# --- сохранение


func save() -> Array:
	var out := []
	for id: int in parts:
		if not parts[id].data.has("lot"):  # целый дом из квартала восстановится сам: см. Quarter
			out.append(_row(parts[id], id))
	return out


static func _row(p: Piece, id: int) -> Array:
	var x := p.data.duplicate()
	if p.nailed:
		x.nail = true
	if p.folk:
		x.folk = p.folk
	return [p.item, G.xf_arr(p.xf), G.arr(p.size), x, snappedf(p.hp, 0.1), id]


var _due: Array = []  # до каких пачек перед записью ещё не дошли
var _due_on := false


## Кодирует пачку, если в ней хоть что-то сменилось.
func _fresh(k: Pack) -> void:
	if not k.stale and hash(k.inner) == k.key:
		return
	k.stale = false
	k.inner = []
	var out := []
	for id in k.ids:
		var p: Piece = parts[id]
		k.inner.append(p.data)
		if not p.data.has("lot"):
			out.append(_row(p, id))
	k.key = hash(k.inner)
	k.many = out.size()
	k.bytes = var_to_bytes(out).slice(8)  # без заголовка списка: он будет один на всех


## Подготовить запись загодя, не дольше most мкс за раз. true - все детали обойдены.
func rows_step(most: int) -> bool:
	if not _due_on:
		_due_on = true
		_due = _packs.values()
	var t := Time.get_ticks_usec()
	while not _due.is_empty():
		var k: Pack = _due.pop_back()
		if not k.ids.is_empty():
			_fresh(k)
		if Time.get_ticks_usec() - t > most:
			return false
	_due_on = false
	return true


## Все детали для записи: [сколько их, байты, байты…]. Верно и без rows_step, только дольше.
func rows() -> Array:
	var out := [0]
	_due_on = false
	_due = []
	for k: Pack in _packs.values():
		_fresh(k)
		out[0] += k.many
		out.append(k.bytes)
	return out


func restore(a: Array) -> Dictionary:
	var remap := {}
	for q: Array in a:
		if not Items.has(q[0]):
			continue
		var at := Items.refit(q[0], G.arr_xf(q[1]), G.vec(q[2]))
		var id := add(q[0], at[0], at[1], q[3], true)
		parts[id].hp = q[4]
		if q.size() > 5:
			remap[int(q[5])] = id
	return remap
