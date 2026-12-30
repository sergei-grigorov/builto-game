extends RefCounted
## Кнопки: «где я × что в руке × на что смотрю». Печатает для каждого сочетания большие и малые кнопки и сверяет их с правилами:
## инструмент в руке задаёт главную, вредное главной не бывает, пить из реки главной - только пустой рукой или посудой, одинаковых
## подписей и значков нет, ничто на экране ни на что не наезжает. Буквы: g - земля, w - вода, r - плот, b - шлюпка и судно, p - люди и звери, h - дом,
## l - самые длинные подписи на всех языках, c - ноша, s - сижу, лежу, верхом, под стражей, v - деревня и лавка, j - дрожь прицела.

const HANDS: Array[String] = ["", "axe_iron", "saw_iron", "pick_iron", "shovel_iron", "hammer_iron", "knife_iron", "spear_iron", "bow", "stick", "plank", "log", "rope",
	"torch", "bucket", "bucket_water", "bowl", "bread", "waterskin", "paddle", "rod", "stone", "gunpowder", "rag", "seed_wheat", "keg", "bale", "firewood", "nails", "boulder"]
const FEW: Array[String] = ["", "axe_iron", "hammer_iron", "knife_iron", "stick", "log", "rope", "torch", "bucket", "bread", "stone"]
## Чем пьют и черпают.
const WARE: Array[String] = ["", "bucket", "bowl", "waterskin", "bucket_water", "water_bowl"]
## Что не должно оказаться под пальцем само: ни в одной строке это не главная кнопка, если в руке не тот самый инструмент.
const HARM: Dictionary = {
	"Поджечь": [], "Ударить": ["axe", "spear", "knife"], "Разобрать": ["hammer"], "Снять": [], "Сломать": ["axe"], "Развязать": [], "Потушить": [], "Отвязать": [],
	"Разбить": ["axe", "pick", "hammer", "hoe", "shovel"], "Стащить": [], "Взять в руки": [], "Унести чужое": [], "Столкнуть": [], "Выбросить": []}

var T: Node
var P: Player
var Y: RefCounted
var rows := 0
var scenes := 0
var wrong := {}


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gwrbphcsvjl"
	var o := Vector3.INF
	for k in only:
		if k in ["g", "p", "h", "c", "s", "j"] and o == Vector3.INF:
			o = await Y._flat(t)
		match k:
			"g": await _ground(o)
			"w": await _water()
			"r": await _raft()
			"b": await _ships()
			"p": await _folk(o)
			"h": await _home(o)
			"c": await _carry(o)
			"s": await _state(o)
			"v": await _village()
			"j": await _shake(o)
			"l": _long()
	print("    сочетаний ", rows, ", мест ", scenes)
	for k: String in wrong:
		for i in mini(12, (wrong[k] as Array).size()):
			print("      ", k, ": ", wrong[k][i])
		t.ok(false, "%s: %d" % [k, (wrong[k] as Array).size()])
	t.ok(rows > 60 or only.length() < 3, "прошли сочетаний: %d" % rows)


func hand(id: String, x := {}) -> void:
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	P.bag.left = {}
	P.bag.sel = 0
	if id != "":
		var one := int(Items.get_def(id).get("st", 20)) < 3 or Items.get_def(id).has("tool")
		P.bag.slots[0] = {"id": id, "n": 1 if one else 4}
		if id == "torch":
			P.bag.slots[0].merge({"lit": true, "x": 200.0})
		if id == "waterskin":
			P.bag.slots[0].x = 2.0
		P.bag.slots[0].merge(x, true)
	# В кармане у бывалого игрока лежит понемногу всего: иначе половины кнопок не увидишь.
	for q: Array in [["wedge", 8], ["stick", 4], ["firewood", 3], ["rope", 4]]:
		if q[0] != id:
			P.bag.slots[Bag.BELT + 2 + ["wedge", "stick", "firewood", "rope"].find(q[0])] = {"id": q[0], "n": q[1]}
	P.bag.touch()


## Пересчитать кнопки сейчас, тем же путём, каким это делает игра.
func look() -> void:
	P.acts._heap = {}
	P.acts._hole_t = -1.0
	P.acts.held = false
	P.acts.dirty = true
	P.acts._process(0.0)


## Куда встаёт каждая кнопка: [главная, вторая, третья], [малые], [не поместились].
func places() -> Array:
	var l := P.acts.list
	var big := []
	var small := []
	var lost := []
	var face: Array = P.acts.face
	for i in 3:
		big.append(str(l[face[i]].n) if i < face.size() and face[i] >= 0 and face[i] < l.size() else "-")
	for i in range(3, face.size()):
		(small if i < 3 + Scatter.NESTS.size() - 1 else lost).append(str(l[face[i]].n))
	return [big, small, lost]


const UNIT := 0.571  # одна точка раскладки в dp на телефоне 1080 точек по высоте
## Раскладка тянется по меньшей стороне: 2400x1080 и 1600x720 - одно и то же поле, у 2340x1080 оно выше, у 1280x960 почти квадратное.
const SCREENS: Array[Vector2] = [Vector2(1600, 720), Vector2(1600, 738), Vector2(1600, 1200), Vector2(1680, 720)]


## Всё, что видно поверх мира: [имя, круг или прямоугольник, кнопка ли, чья подпись]. Круг - [центр, радиус].
static func shown(pad: Pad) -> Array:
	var f := Kit.font()
	var out := []
	var text := func(n: String, s: String, at: Vector2, sz: int, own := "") -> void:
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		out.append([n, Rect2(at.x - w * 0.5, at.y - sz * 0.8, w, sz), false, own])
	for i in 3:
		if i > 0 and pad.spot(i).is_empty():
			continue
		out.append(["большая %d" % i, [[pad.main_at(), pad.second_at(), pad.third_at()][i], 60.0 if i == 0 else 54.0], true])
		if not pad.spot(i).is_empty():
			text.call("подпись «%s»" % pad.big_name(i), pad.big_name(i), pad._tag_at(i), pad._tag_size(i), "большая %d" % i)
	for n: int in pad.small.at:
		if pad.small.at[n].go:
			continue
		var name: String = pad.small.at[n].a.n
		out.append(["малая «%s»" % (name if name != "" else "ещё"), [pad.small.place(n), Scatter.R], true])
		var r := pad.small.tag_rect(n)
		if r.size.x > 0.0:
			out.append(["подпись малой «%s»" % name, r, false, "малая «%s»" % name])
	out.append(["прыжок", [pad._jump_at(), 34.0], true])
	out.append(["присед", [pad._crouch_at(), 34.0], true])
	out.append(["выбросить", [pad._toss_at(), 50.0], true])
	text.call("подпись «Выбросить»", Lang.t("Выбросить"), pad._toss_at() + Vector2(0, 73), 16, "выбросить")
	out.append(["рюкзак", [pad._bag_at(), 34.0], true])
	out.append(["приказы", [pad._order_at(), 34.0], true])
	out.append(["шкалы слева", pad._left_rect(), false])
	out.append(["шкалы справа", pad._right_rect(), false])
	out.append(["часы", Rect2(pad._left_rect().end.x + 14.0, 14, 240, 76), false])
	out.append(["джойстик", [Vector2(168 + pad._safe.x, pad.size.y - 154), 72.0], true])
	for i in 7:
		out.append(["петля %d" % i, pad._slot_rect(i), false])
	out.append(["прицел", [pad.size * 0.5, 22.0], false])
	var y := pad.size.y * 0.5 + 46.0
	for l in pad.aim_lines():
		text.call("подпись прицела «%s»" % l, l, Vector2(pad.size.x * 0.5, y), 16)
		y += 22.0
	return out


static func _gap(a: Variant, b: Variant) -> float:
	if a is Array and b is Array:
		return (a[0] as Vector2).distance_to(b[0]) - float(a[1]) - float(b[1])
	if a is Rect2 and b is Rect2:
		var d := ((a.position - b.end) as Vector2).max(b.position - a.end)
		return d.max(Vector2.ZERO).length() if d.x > 0.0 or d.y > 0.0 else maxf(d.x, d.y)
	var c: Array = a if a is Array else b
	var r: Rect2 = b if a is Array else a
	return (c[0] as Vector2).distance_to((c[0] as Vector2).clamp(r.position, r.end)) - float(c[1])


## Что на что наехало: между кнопками и от подписи до чужой кнопки не меньше 6 dp, прочее просто не касается, всё внутри экрана.
static func clash(pad: Pad) -> Array[String]:
	var all := shown(pad)
	var bad: Array[String] = []
	var free := Rect2(pad._safe.x, 0, pad.size.x - pad._safe.x - pad._safe.z, pad.size.y)
	for i in all.size():
		var q: Variant = all[i][1]
		var r: Rect2 = q if q is Rect2 else Rect2(q[0] - Vector2.ONE * float(q[1]), Vector2.ONE * float(q[1]) * 2.0)
		if not free.encloses(r):
			bad.append("%s за краем: %s" % [all[i][0], r])
		for j in i:
			if str(all[i][0]).begins_with("петля") and str(all[j][0]).begins_with("петля") or str(all[i][0]).begins_with("подпись прицела") and str(all[j][0]).begins_with("подпись прицела"):
				continue
			var g := _gap(q, all[j][1])
			var apart: bool = all[i][2] and all[j][2]
			for q2: Array in [[all[i], all[j]], [all[j], all[i]]]:
				apart = apart or q2[1][2] and (q2[0] as Array).size() > 3 and q2[0][3] != q2[1][0]
			if g < (6.0 / UNIT if apart else 1.0):
				bad.append("%s и %s: %.0f" % [all[i][0], all[j][0], g])
	return bad


## Нынешний набор на всех размерах экрана, с вырезами по бокам и с раскрытым вторым кольцом.
func _fits(where: String, h: String) -> void:
	var pad: Pad = G.hud.pad
	for s in SCREENS:
		for cut: float in [0.0, 48.0]:
			for more: bool in [false, true]:
				screen(pad, s, cut)
				pad.small.at.clear()
				pad.small.open = 9.0 if more else 0.0
				pad.small.step(0.2)
				# Ни одно действие не потерялось: в раскрытом кольце видны все и кнопка «ещё».
				var need := pad.acts_shown() if pad.acts_shown() <= 6 else pad.acts_shown() + 1 if more else 6
				if pad.small.at.size() != need:
					_bad("пропали малые кнопки", where, h, [pad.small.at.size(), need])
				for b in clash(pad):
					var k := "налезает (%dx%d)" % [s.x, s.y]
					if not wrong.has(k):
						wrong[k] = []
					if not wrong[k].any(func(o: String) -> bool: return o.begins_with(b)):
						wrong[k].append("%s   | %s, в руке «%s»" % [b, where, h])
				if pad.acts_shown() <= 6:
					break
	screen(pad, Vector2.ZERO, 0.0)
	pad.small.open = 0.0
	# Рядом не бывает двух кнопок с одним значком.
	var ics := {}
	for i in P.acts.face.size():
		var a := pad.spot(i)
		if a.is_empty():
			continue
		if ics.has(a.ic):
			var k := "одинаковые значки"
			if not wrong.has(k):
				wrong[k] = []
			wrong[k].append("%s: «%s» и «%s» (%s), в руке «%s»" % [where, ics[a.ic], a.n, a.ic, h])
		ics[a.ic] = a.n


## Примерить раскладку на другой экран. Ноль - вернуть настоящий.
static func screen(pad: Pad, s: Vector2, cut: float) -> void:
	if s == Vector2.ZERO:
		pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pad._safe_area()
		return
	pad.set_anchors_preset(Control.PRESET_TOP_LEFT)
	pad.size = s
	pad._safe = Vector4(cut, 0, cut, 0)


## Самые длинные подписи каждого языка разом во всех гнёздах и на больших кнопках.
func _long() -> void:
	var pad: Pad = G.hud.pad
	var names := ["Подрезать вровень", "Выбить камень", "Разбить на части", "Забраться внутрь", "Залезть на брёвна", "Прорубить дверь", "Подровнять торец", "Привязать канат", "Разобрать в постройку", "Съесть прямо с огня",
		"Нарвать лапника", "Пришнуровать", "Перерубить", "Проём для двери: %s", "Выходов на балкон: %d", "Послушать разговоры", "Закрыть всю окнами", "Навесить дверь: досок %d из 2", "Балкон снаружи галереи", "Провести канаты к рулю",
		"Положение: само", "Поднять якорь", "Натянуть сюда", "Поднять кливер"]
	P.acts.set_process(false)
	var was := Lang.code
	for code: String in ["ru", "de", "en", "fr", "pl", "uk", "es", "pt", "it", "nl", "cs", "tr", "id"]:
		Lang._read(code)
		for turn in names.size():
			P.acts.list.clear()
			for i in 14:
				var n: String = Lang.t(names[(turn + i) % names.size()])
				P.acts.list.append(Acts.act(n % 3 if n.contains("%d") else n % Lang.t("нет") if n.contains("%s") else n, "stone", "take", 0.3, func() -> void: pass))
				if names[(turn + i) % names.size()] == "Положение: само":
					P.acts.list[-1].knob = true  # у настройки под кружком видно и её состояние
			Rank.order(P.acts)
			P.acts.label = " ".join(names.slice(0, 7).map(func(n: String) -> String: return Lang.t(n).get_slice(":", 0)))
			_fits("язык " + code, "")
			wrong.erase("одинаковые значки")
			rows += 1
	Lang._read(was)
	P.acts.set_process(true)


## Одно место и одна цель со всеми вещами в руке. Одинаковые ответы печатаются одной строкой.
func see(where: String, at: Vector3, hands: Array = HANDS, frozen := true) -> void:
	scenes += 1
	if frozen:
		P.set_physics_process(false)
	await T.aim(at)
	print("  == ", where)
	var same := {}
	for h: String in hands:
		hand(h)
		look()
		var q := places()
		rows += 1
		_rules(where, h, q)
		_fits(where, h)
		var line := "%s | %s | %s%s   <%s>" % [q[0][0], q[0][1], q[0][2], ("  +  " + ", ".join(q[1]) if not q[1].is_empty() else "") + ("  НЕ ВЛЕЗЛО: " + ", ".join(q[2]) if not q[2].is_empty() else ""),
			P.acts.label.replace("\n", " / ").left(70)]
		if not same.has(line):
			same[line] = []
		same[line].append("пусто" if h == "" else h)
	for l: String in same:
		print("    [", ", ".join(same[l]), "]  ", l)
	hand("")
	look()


func _bad(k: String, where: String, h: String, q: Array) -> void:
	if not wrong.has(k):
		wrong[k] = []
	wrong[k].append("%s, в руке «%s»: %s" % [where, h, str(q)])


func _rules(where: String, h: String, q: Array) -> void:
	var main: String = q[0][0]
	var kind := P.acts.hand_kind()
	var all: Array = q[0].filter(func(s: String) -> bool: return s != "-") + q[1] + q[2]
	for i in all.size():
		if all.find(all[i]) != i:
			_bad("одинаковые подписи", where, h, q)
			break
	if not (q[2] as Array).is_empty():
		_bad("не поместились", where, h, q)
	if main == "Попить" and not h in WARE and P.acts.label.contains(Lang.t("Пресная вода")):
		_bad("пить главной с вещью в руке", where, h, q)
	for w: String in HARM:
		if main.begins_with(w) and not kind in HARM[w] and not (P.acts.target is Fire and w in ["Поджечь", "Снять"]) and not where.contains("злой") and not (w == "Ударить" and where in ["зверь: deer", "зверь: wolf"]):
			_bad("вредное главной", where, h, q)
	if main != "-" and Rank.knob(P.acts.list[0]):
		_bad("настройка главной", where, h, q)


func plant(kind: String, far := 0.0) -> Dictionary:
	var best := {}
	var near := 1e9
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t != kind or G.flora.gone.has(it.id) or G.world.water_level(it.p.x, it.p.z) > -900.0 or kind == "rock" and (float(d.r) * float(it.s) < far or d.has("h")):
				continue
			var l := (it.p as Vector3).distance_to(P.global_position)
			if l < near:
				near = l
				best = it
	return best


func thing(st: Dictionary, at: Vector3, turn := 0.0) -> LooseItem:
	var b: LooseItem = G.loose.spawn(st, Transform3D(Basis(Vector3.UP, turn), at + Vector3(0, G.loose.size_of(st).y * 0.5 + 0.03, 0)), Vector3.ZERO)
	b.freeze = true
	return b


func piece(id: String, at: Vector3, size := Vector3.ZERO, data := {}) -> Build.Piece:
	var s: Vector3 = size if size != Vector3.ZERO else Items.get_def(id).part.size
	var mid: bool = Items.get_def(id).part.mesh in Build.MID
	return G.build.parts.get(G.build.add(id, Transform3D(Basis.IDENTITY, at + Vector3(0, s.y * 0.5 + (1.0 if mid else 0.0), 0)), s, data, true))


# --- земля


func _ground(o: Vector3) -> void:
	P.set_physics_process(false)
	await T.put(o + Vector3(0, 0.1, 0))
	await T.sec(1.0)
	await see("на земле, трава под ногами", T.ground(o.x, o.z - 1.8))
	await see("на земле, небо", o + Vector3(0, 6, -6))
	G.terrain.paint(T.ground(o.x + 3, o.z), 1.2, 3)
	G.terrain.paint(T.ground(o.x + 3, o.z - 4), 1.2, 18)
	await T.sec(1.5)
	await T.put(o + Vector3(3, 0.1, 1.8))
	await see("на земле, песок", T.ground(o.x + 3, o.z), FEW + ["shovel_iron", "pick_iron"])
	await T.put(o + Vector3(3, 0.1, -2.2))
	await see("на земле, пашня", T.ground(o.x + 3, o.z - 4), ["", "shovel_iron", "hoe_iron", "seed_wheat", "bucket_water", "stick"])
	var b := thing({"id": "log", "n": 1}, o + Vector3(-4, 0, 0))
	await T.put(o + Vector3(-4, 0.1, 1.7))
	await see("на земле, лежащее бревно", b.global_position + Vector3(0.3, 0.1, 0))
	var c := thing({"id": "log", "n": 1}, o + Vector3(-4, 0, 0.36))
	await T.sec(0.4)
	await see("на земле, два бревна рядом", b.global_position + Vector3(0.3, 0.1, 0), ["", "rope", "axe_iron", "log", "hammer_iron"])
	b.queue_free()
	c.queue_free()
	for q: Array in [["stone", 1], ["stick", 3], ["plank", 2], ["boulder", 1], ["bread", 1], ["axe_iron", 1], ["bucket", 1]]:
		b = thing({"id": q[0], "n": q[1]}, o + Vector3(-4, 0, -4))
		await T.put(o + Vector3(-4, 0.1, -2.4))
		await T.sec(0.2)
		await see("на земле, лежит %s" % q[0], b.global_position, HANDS if q[0] == "stone" else FEW)
		b.queue_free()
		await T.sec(0.1)
	for q: Array in [["tree", 0.0], ["bush", 0.0], ["berry", 0.0], ["rock", 0.2], ["rock", 1.4]]:
		var it := plant(q[0], q[1])
		if it.is_empty():
			print("  нет рядом: ", q[0])
			continue
		var r: float = 1.5 + float(FloraDefs.LIST[it.k].get("r", 0.3)) * float(it.s) * (0.7 if q[0] == "rock" else 0.3)
		var at: Vector3 = it.p
		await T.stand(Vector3(at.x + r, G.world.top(at.x + r, at.z) + 0.1, at.z))
		await T.sec(1.0)
		await see("%s (%s)" % [{"tree": "у дерева", "bush": "у куста", "berry": "у ягод", "rock": "у камня"}[q[0]], FloraDefs.LIST[it.k].n], at + Vector3(0, {"tree": 1.2, "bush": 0.5, "berry": 0.4, "rock": 0.25}[q[0]], 0))
		if q[0] == "tree":
			for i in 40:
				if G.flora.chop(it, P.global_position, 3.0) <= 0.0:
					break
			await T.sec(3.0)
			await see("у пня или упавшего дерева", at + Vector3(0, 0.2, 0), FEW + ["shovel_iron", "pick_iron"])


# --- вода


## Пресный берег: ноги на суше, вода перед глазами. [берег, куда смотреть, уровень воды, глубокое место].
func _bank() -> Array:
	for i in 9000:
		var p := P.global_position + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 7.0
		var l := G.world.water_level(p.x, p.z)
		if l < -900.0 or l - G.world.height(p.x, p.z) < 2.6 or G.water.is_sea(p):
			continue
		for k in 16:
			var d := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
			for r in range(2, 22):
				var q := p + d * r
				if G.world.water_level(q.x, q.z) < -900.0 and G.world.height(q.x, q.z) > l + 0.05 and G.world.height(q.x, q.z) < l + 0.8:
					return [q, -d, l, p]
	return []


func _water() -> void:
	var b := _bank()
	T.ok(not b.is_empty(), "пресный берег найден")
	if b.is_empty():
		return
	var q: Vector3 = b[0]
	var d: Vector3 = b[1]
	var l: float = b[2]
	await T.stand(Vector3(q.x, G.world.top(q.x, q.z) + 0.1, q.z))
	await T.sec(4.0)
	P.set_physics_process(false)
	await T.put(T.ground(q.x, q.z) + Vector3(0, 0.05, 0))
	await T.calm(q)
	await T.sec(0.2)
	await see("на берегу, река", Vector3(q.x, l, q.z) + d * 2.0)
	# По пояс: дно на метр ниже воды.
	var w := q
	for r in 60:
		w = q + d * r * 0.25
		if l - G.world.height(w.x, w.z) > 0.8:
			break
	await T.put(T.ground(w.x, w.z) + Vector3(0, 0.02, 0))
	P.in_water = l - P.global_position.y > 0.95
	await see("по пояс в воде, вода", Vector3(w.x, l, w.z) + d * 1.6)
	var s: Vector3 = b[3]
	await T.put(Vector3(s.x, l - 1.45, s.z))
	P.in_water = true
	await see("плыву, вода", Vector3(s.x, l - 0.3, s.z) + d * 1.2)
	await see("плыву, вперёд", Vector3(s.x, l + 0.2, s.z) + d * 6.0, FEW)
	await T.put(Vector3(s.x, maxf(G.world.height(s.x, s.z) + 0.1, l - 4.0), s.z))
	P.in_water = true
	P.underwater = true
	await see("под водой, дно", T.ground(s.x, s.z - 1.0), FEW + ["shovel_iron", "pick_iron", "spear_iron"])
	P.underwater = false
	# Море: вода солёная.
	var z: Vector3 = Y._sea()
	P.global_position = z + Vector3(0, -1.45, 0)
	await T.sec(1.0)
	P.in_water = true
	await see("плыву, море", z + Vector3(0, -0.4, -1.0), ["", "axe_iron", "bucket", "waterskin"])
	P.in_water = false


# --- плот


func _raft() -> void:
	var b := _bank()
	if b.is_empty():
		return
	var s: Vector3 = b[3]
	P.set_physics_process(false)
	P.global_position = Vector3(s.x, float(b[2]) + 6.0, s.z + 6.0)
	await T.sec(6.0)
	var logs := []
	for i in 6:
		logs.append({"id": "log", "n": 1})
	var r := G.loose.spawn({"id": "lograft", "n": 1, "logs": logs, "mass": 6 * Items.weight(logs[0])}, Transform3D(Basis.IDENTITY, Vector3(s.x, float(b[2]) + 0.2, s.z)), Vector3.ZERO)
	r.wake()
	await T.sec(2.0)
	await T.put(Vector3(r.global_position.x, float(b[2]) - 1.45, r.global_position.z + 1.9))
	P.in_water = true
	await see("плыву, связка брёвен", r.global_position + Vector3(0, 0.05, 0.3), FEW + ["paddle"])
	P.in_water = false
	var v := Rafting.board(r)
	P.set_physics_process(true)
	await T.sec(2.0)
	T.ok(P.deck == v, "стою на плоту")
	var side := v.global_transform * Vector3(0, 0.2, 0) + v.global_basis.z * 2.4 * (1.0 if v._len < 3.0 else 0.0) + v.global_basis.x * 2.2
	await see("на плоту, вода у борта", Vector3(side.x, float(b[2]), side.z), HANDS, false)
	await see("на плоту, брёвна под ногами", v.global_transform * Vector3(0.6, 0.16, 0.5), HANDS, false)
	await see("на плоту, вдаль", v.global_position + Vector3(0, 0.4, -9), FEW + ["paddle"], false)
	P.set_physics_process(false)
	P.deck = null
	await T.put(Vector3(v.global_position.x, float(b[2]) - 1.45, v.global_position.z + v._wide * 0.5 + 1.3))
	P.in_water = true
	await see("плыву, плот", v.global_position + Vector3(0, 0.05, v._wide * 0.4), FEW + ["paddle"])
	P.in_water = false
	v.lost = true
	v.queue_free()


# --- шлюпка и судно


func _part(v: Vehicle, f: Callable) -> Build.Piece:
	for p in v.parts:
		if f.call(p):
			return p
	return null


## Встать рядом с деталью так, чтобы взгляд нашёл именно её, и показать кнопки.
func _by(v: Vehicle, p: Build.Piece, where: String, hands: Array = FEW, lift := 0.0) -> void:
	if p == null:
		print("  нет на судне: ", where)
		return
	var c := v.global_transform * p.xf.origin + Vector3(0, lift, 0)
	var got := false
	for r: float in [1.5, 1.1, 2.0, 0.8]:
		for i in 12:
			var e := c + Vector3(cos(i * TAU / 12.0) * r, 0.9 if lift == 0.0 else 0.5, sin(i * TAU / 12.0) * r)
			var h := P.acts.see(e, (c - e).normalized())
			if h.get("collider") == v and v.piece_at(h.shape) and v._real(v.piece_at(h.shape)) == p:
				P.set_physics_process(false)
				P.global_position = e - Vector3(0, P._eye, 0)
				P.deck = v
				await see(where, c, hands)
				got = true
				break
		if got:
			break
	if not got:
		print("  не видно: ", where)


func _ships() -> void:
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 14)
	await T.sec(4.0)
	var v := Shipwright.spawn("dinghy", Transform3D(Basis.IDENTITY, s + Vector3(0, 0.3, 0)))
	await T.sec(4.0)
	v.moored = true
	P.global_position = v.global_position + v.global_basis.x * (v._wide * 0.5 + 1.1) + Vector3(0, -1.2, 0)
	P.in_water = true
	await see("плыву, шлюпка", v.global_transform * Vector3(v._wide * 0.45, 0.25, 0.3), FEW)
	P.in_water = false
	var bench := _part(v, func(p: Build.Piece) -> bool: return p.data.get("form", "") == "thwart")
	await _by(v, bench, "в шлюпке, банка", FEW + ["paddle"])
	P.set_physics_process(true)
	v.moored = false
	v.board(v.piece_at(v.shape_owner_get_shape_index(bench.owner_id, 0)))
	await T.sec(1.0)
	await see("за вёслами", v.global_position + Vector3(0, 0, -6), ["", "paddle", "rod", "axe_iron", "bread"], false)
	P.leave_vehicle()
	P.deck = null
	v.lost = true
	v.queue_free()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 24)
	v = Shipwright.spawn("galleon", Transform3D(Basis.IDENTITY, s + Vector3(0, -1.0, 0)))
	v.moored = true
	await load("res://tests/run_ships.gd").ready(T, v)
	await T.sec(4.0)
	v.freeze = true
	var form := func(f: String) -> Build.Piece: return _part(v, func(p: Build.Piece) -> bool: return p.data.get("form", "") == f)
	var fix := func(f: String) -> Build.Piece: return _part(v, func(p: Build.Piece) -> bool: return p.fix == f)
	await _by(v, form.call("deck"), "на палубе, доски под ногами", HANDS, 0.1)
	await _by(v, fix.call("helm"), "у штурвала")
	await _by(v, fix.call("cannon"), "у пушки", FEW + ["gunpowder", "rag"])
	await _by(v, form.call("port"), "у пушечного люка")
	await _by(v, form.call("leaf"), "у двери бака")
	await _by(v, _part(v, func(p: Build.Piece) -> bool: return p.data.get("form", "") == "bulk" and p.data.get("door", false)), "у двери переборки")
	await _by(v, _part(v, func(p: Build.Piece) -> bool: return p.item == "mast"), "у мачты", FEW, 1.0)
	await _by(v, form.call("net"), "у вант")
	await _by(v, fix.call("sling"), "у гамака")
	await _by(v, fix.call("bed"), "у койки")
	await _by(v, fix.call("chest"), "у сундука на борту")
	var seen := {}
	for p in v.parts:
		if p.data.get("form", "") in ["mech", "galley"] and not seen.has(p.item):
			seen[p.item] = true
			await _by(v, p, "у механизма " + p.item)
	for q: Build.Piece in v.rig.lines:
		var role: String = q.data.role
		if not seen.has(role) and role in ["halyard", "brace", "sheet", "stay"]:
			seen[role] = true
			var at: Vector3 = v.global_transform * v.rig.path(q)[0][0][0][-1] + Vector3(0, 1.0, 0)
			P.global_position = at + Vector3(1.0, -1.2, 0.4)
			P.deck = v
			await see("у каната: " + role, at, FEW)
	# Вода в трюме.
	v.water = 0.4
	await _by(v, form.call("inner"), "в трюме, вода", ["", "bucket", "bowl", "rag", "axe_iron", "plank", "sandbag"])
	v.water = 0.0
	# За штурвалом.
	var h: Build.Piece = fix.call("helm")
	if h:
		P.global_position = v.global_transform * h.xf.origin + Vector3(0, 0.2, 1.0)
		P.set_physics_process(true)
		v.board(v.piece_at(v.shape_owner_get_shape_index(h.owner_id, 0)))
		await T.sec(0.6)
		await see("за штурвалом", v.global_position + Vector3(0, 0, -20), ["", "axe_iron", "rod", "bread", "spyglass"], false)
		P.leave_vehicle()
	P.deck = null
	P.set_physics_process(false)
	v.lost = true
	v.queue_free()


# --- люди и звери


func _folk(o: Vector3) -> void:
	await T.put(o + Vector3(0, 0.1, 0))
	var at: Vector3 = T.ground(o.x, o.z - 1.7)
	for q: Array in [["deer", false], ["wolf", false], ["cow", true], ["horse", true], ["chicken", true]]:
		if not Species.ALL.has(q[0]):
			print("  нет такого зверя: ", q[0])
			continue
		var c := G.fauna.add(q[0], at + Vector3(0, 0.1, 0))
		c.tame = q[1]
		c.grown = 1.0
		c.set_physics_process(false)
		await T.sec(0.4)
		await see("зверь: %s%s" % [q[0], " (свой)" if q[1] else ""], c.global_position + Vector3(0, c.height() * 0.7, 0), FEW + ["spear_iron", "bow", "apple", "fiber"])
		if q[0] == "horse":
			c.saddled = true
			await see("зверь: лошадь под седлом", c.global_position + Vector3(0, 0.9, 0), ["", "axe_iron", "apple", "spear_iron", "rope"])
		G.fauna.list.erase(c)
		c.queue_free()
		await T.sec(0.1)
	for bare: bool in [false, true]:
		G.fauna.lay({"kind": "deer", "bare": bare, "meat": 6}, at + Vector3(0, 0.05, 0), 1.57)
		var c: Creature = G.fauna.list[-1]
		await T.sec(2.0)
		await see("туша%s" % (" без шкуры" if bare else ""), c.global_position + Vector3(0, 0.25, 0), FEW + ["flint"])
		G.fauna.list.erase(c)
		c.queue_free()
		await T.sec(0.1)
	var v: Dictionary = G.folk.around(P.global_position, 3)[0]
	var q := Brain.spawn(v, 903, "farmer", at + Vector3(0, 0.1, 0), Brain.new(), true)
	q.set_physics_process(false)
	await T.sec(0.5)
	await see("человек: житель", q.global_position + Vector3(0, 1.2, 0))
	q._angry = 20.0
	await see("человек: злой житель", q.global_position + Vector3(0, 1.2, 0), FEW + ["spear_iron"])
	q.queue_free()
	var s := G.folk.squad
	load("res://tests/run_orders.gd").new()._hire(s, v, 1)
	s.mates[0].at = G.arr(at)
	await T.till(func() -> bool: return s.person(s.mates[0]) != null, 12.0)
	var m: Person = s.person(s.mates[0])
	if m:
		m.set_physics_process(false)
		m.global_position = at + Vector3(0, 0.1, 0)
		await T.sec(0.5)
		await see("человек: свой из отряда", m.global_position + Vector3(0, 1.2, 0))
	s.mates.clear()


# --- дом


func _home(o: Vector3) -> void:
	var p := o + Vector3(6, 0, 6)
	for id: String in ["chest", "barrel", "workbench", "bed", "hammock", "chair", "table", "sign", "trough", "ladder", "anvil", "cannon", "beehive", "lantern", "pump", "scarecrow"]:
		if not Items.has(id) or not Items.get_def(id).has("part"):
			print("  нет такой вещи: ", id)
			continue
		var g: Vector3 = T.ground(p.x, p.z)
		var q := piece(id, g)
		await T.put(g + Vector3(0, 0.1, 1.6))
		await T.sec(0.3)
		if q:
			await see("дом: " + id, q.xf.origin + Vector3(0, q.size.y * 0.2, 0), HANDS if id == "chest" else FEW)
			G.build.remove_piece(q)
		await T.sec(0.1)
	var g: Vector3 = T.ground(p.x, p.z)
	var wall: Array = []
	for i in 4:
		wall.append(piece("log", g + Vector3(0, i * 0.3, 0), Vector3(4, 0.32, 0.32), {"nail": true}))
	await T.put(g + Vector3(0, 0.1, 1.7))
	await T.sec(0.4)
	await see("дом: своя стена", g + Vector3(0.3, 0.8, 0.1))
	for q: Build.Piece in wall:
		q.folk = 1
	await see("дом: чужая стена", g + Vector3(0.3, 0.8, 0.1))
	for q: Build.Piece in wall:
		q.folk = 0
		G.build.remove_piece(q)
	var fl := piece("plank", g, Vector3(3.0, 0.08, 1.6))
	await T.put(g + Vector3(0, 0.15, 1.5))
	await T.sec(0.3)
	await see("дом: пол из досок", g + Vector3(0.2, 0.08, 0.2))
	G.build.remove_piece(fl)
	for kind: String in ["campfire", "hearth", "oven_big"]:
		var f := G.fires.make(g, kind)
		f.rebuild()
		await T.put(g + Vector3(0, 0.1, 1.7))
		await T.sec(0.3)
		await see("огонь: %s, пусто" % kind, f.global_position + Vector3(0, 0.15, 0), FEW + ["firewood", "bucket_water", "flint", "meat"])
		f.fuel = 600.0
		await see("огонь: %s, дрова сложены" % kind, f.global_position + Vector3(0, 0.15, 0), FEW + ["firewood", "bucket_water", "flint", "meat"])
		f.ignite()
		await T.sec(0.3)
		await see("огонь: %s горит" % kind, f.global_position + Vector3(0, 0.15, 0), FEW + ["firewood", "bucket_water", "meat", "spit", "tripod"])
		if kind == "campfire":
			f.on = "spit"
			f.put({"id": "meat_cooked", "n": 1})
			await see("огонь: готовое на вертеле", f.global_position + Vector3(0, 0.3, 0), FEW)
			f.slots.clear()
			f.on = "tripod"
			f.pot = {"water": true, "ing": [], "p": 0.0}
			await see("огонь: котёл с водой", f.global_position + Vector3(0, 0.3, 0), FEW + ["carrot", "meat"])
		G.fires.drop(f)
		await T.sec(0.1)


# --- ноша


func _carry(o: Vector3) -> void:
	await T.put(o + Vector3(0, 0.1, 0))
	await T.sec(0.4)
	var b := thing({"id": "bale", "n": 1, "load": [{"id": "stone", "n": 30}]}, o + Vector3(0, 0, -1.7))
	await T.sec(0.3)
	await see("лежит тяжёлый тюк", b.global_position, FEW)
	hand("")
	b.freeze = false
	Haul.start(b)
	await see("тащу тюк, смотрю на него", b.global_position, FEW)
	await see("тащу тюк, смотрю на землю", T.ground(o.x + 1.6, o.z + 0.8), FEW)
	b.let_go()
	b.queue_free()
	b = thing({"id": "keg", "n": 1, "load": [{"id": "stone", "n": 30}]}, o + Vector3(0, 0, -1.6))
	await T.sec(0.3)
	await see("стоит бочонок", b.global_position, FEW)
	hand("")
	b.freeze = false
	Haul.start(b)
	await see("качу бочонок", b.global_position, FEW)
	b.let_go()
	b.queue_free()
	b = thing({"id": "crate", "n": 1, "load": [{"id": "bread", "n": 3}]}, o + Vector3(0, 0, -1.6))
	await T.sec(0.3)
	await see("стоит лёгкий ящик", b.global_position, FEW)
	b.queue_free()
	await T.sec(0.2)
	await see("ноша на плече, земля", T.ground(o.x, o.z - 1.8), ["log", "keg", "bale", "crate", "boulder"])
	await see("ноша на плече, вдаль", o + Vector3(0, 1.6, -9), ["log", "keg", "bale", "crate", "boulder"])


# --- состояния


func _state(o: Vector3) -> void:
	await T.put(o + Vector3(0, 0.1, 0))
	P.set_physics_process(true)
	for how: String in ["sit", "lie"]:
		P.settle(how, P.global_position)
		await T.sec(0.4)
		await see("%s, земля" % {"sit": "сижу", "lie": "лежу"}[how], T.ground(o.x, o.z - 1.8), ["", "bread", "axe_iron", "waterskin", "bandage", "torch"], false)
	P.stand_up()
	var c := G.fauna.add("horse", o + Vector3(1.6, 0.2, 0))
	c.tame = true
	c.saddled = true
	await T.sec(0.4)
	c.rider = true
	P.mount = c
	await T.sec(0.3)
	await see("верхом", o + Vector3(0, 1.0, -6), ["", "spear_iron", "axe_iron", "bread", "bow"], false)
	P.dismount()
	G.fauna.list.erase(c)
	c.queue_free()
	P.set_physics_process(false)
	# Под стражей на судне и в лагере: что остаётся связанному.
	var K := G.folk.culprit
	for how: String in ["rope", "hold", "mast"]:
		K.me = {"name": "игрок", "me": true, "village": "", "index": -1, "job": "own", "role": "", "fed": G.sky.time,
			"held": {"how": how, "step": "in", "what": "sit", "days": 2.0, "until": G.sky.time + 2.0, "k": "steal", "by": "x", "when": G.sky.time, "since": G.sky.time, "tries": 0}}
		await see("под стражей: %s" % how, T.ground(o.x, o.z - 1.8), ["", "bread"])
		K.me = {}


# --- деревня


func _village() -> void:
	var v: Dictionary = G.folk.around(P.global_position, 2)[0]
	await T.stand(v.p + Vector3(6, 1.0, 6))
	await T.sec(6.0)
	v.pop = 10
	v.tier = 2
	G.folk._people(v)
	var S: RefCounted = load("res://tests/run_shop.gd").new()
	S.v = v
	S._raise("stall_food")
	await T.sec(4.0)
	P.set_physics_process(false)
	var good: Node3D = null
	for n: Node in T.get_tree().root.find_children("*", "", true, false):
		if n is Shops.Good:
			good = n
			break
	if good:
		var g := good.global_position
		for i in 12:
			var e := g + Vector3(cos(i * TAU / 12.0) * 1.7, 0.6, sin(i * TAU / 12.0) * 1.7)
			if P.acts.see(e, (g - e).normalized()).get("collider") == good:
				P.global_position = e - Vector3(0, P._eye, 0)
				await see("прилавок: товар", g, FEW + ["coin"])
				break
	else:
		print("  товара на прилавке нет")
	var i: int = (v.done as Array).find("well")
	if i >= 0:
		var at := G.vec(v.plots[i])
		await T.stand(Vector3(at.x + 2.2, G.world.top(at.x + 2.2, at.z) + 0.2, at.z))
		await T.sec(1.0)
		await see("колодец", at + Vector3(0.3, 0.2, 0.2), FEW + ["bowl"])
	for id: int in G.build.parts:
		var q: Build.Piece = G.build.parts[id]
		if q.fix == "door" and q.folk > 0 and q.xf.origin.distance_to(v.p) < 60.0:
			var out := q.xf.basis.z.normalized()
			var e := q.xf.origin + out * 1.5
			P.global_position = Vector3(e.x, G.world.top(e.x, e.z) + 0.1, e.z)
			await see("дверь чужого дома", q.xf.origin, FEW)
			break


# --- дрожь прицела


## Прицел дрожит на границе двух целей: подпись главной кнопки не должна мелькать. Повёл взгляд уверенно - меняется сразу.
func _shake(o: Vector3) -> void:
	# После деревни ровное место нашлось прямо в избе: под прицелом была кровать, а не ведро. Нужен голый луг.
	for i in 400:
		var c := o + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 3.0
		c.y = G.world.top(c.x, c.z)
		if G.world.water_level(c.x, c.z) < -900.0 and G.build.structure.near(c + Vector3(0, 1.0, 0), 7.0).is_empty() and absf(G.world.top(c.x, c.z - 1.7) - c.y) < 0.12 and G.ray(c + Vector3(0, 1.5, 0), c + Vector3(0, 0.3, -1.7), G.SOLID | G.LAYER_TREE).is_empty():
			o = c
			break
	await T.stand(o + Vector3(0, 0.1, 0))
	await T.put(o + Vector3(0, 0.1, 0))
	P.set_physics_process(false)
	var b := thing({"id": "bucket", "n": 1}, o + Vector3(0, 0, -1.7))
	hand("shovel_iron")
	var far := b.global_position + Vector3(0.5, -0.1, 0)
	# Край ведра: по одну сторону оно, по другую земля. Ищем настоящей камерой, рука дрожит на полградуса в обе стороны.
	await T.aim(b.global_position)
	var on := func() -> bool: return P.acts.see(P.eye(), P.look()).get("collider") == b
	T.ok(on.call(), "ведро под прицелом")
	var x := P.yaw
	var y := P.yaw - 0.5
	for i in 12:
		P.yaw = (x + y) * 0.5
		await T.sec(0.08)
		if on.call():
			x = P.yaw
		else:
			y = P.yaw
	var yaw := (x + y) * 0.5
	var flips := 0
	var was := ""
	var seen := {}
	for i in 60:
		P.yaw = yaw + (0.009 if i % 2 == 0 else -0.009)
		await T.sec(0.05)
		seen[on.call()] = true
		var q: Array = places()[0]
		if was != "" and q[0] != was:
			flips += 1
		was = q[0]
	T.ok(seen.size() == 2, "прицел ходит через край ведра")
	T.ok(flips <= 6, "прицел дрожит три секунды: главная сменилась %d раз" % flips)
	await T.aim(b.global_position)
	var one: String = places()[0][0]
	await T.aim(far)
	T.ok(places()[0][0] != one, "взгляд ушёл - кнопка другая: %s -> %s" % [one, places()[0][0]])
	b.queue_free()
