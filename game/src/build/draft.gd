class_name Draft
extends RefCounted
## Заказ судна словарём (размеры, палубы, бак, ют, мачты, краски) и его детали по этапам: теми же правилами верфи, что и у
## игрока, и с учётом того, что уже стоит, хоть заложенного руками. Считает в осях киля на копии судна, поэтому годится и
## рабочему потоку. Кто и когда это строит, решает Shipyard.

## Этапы по порядку. Порядок свободный: чего не хватает, скажет why().
const STAGES: Array[String] = ["slip", "keel", "ribs", "scaf", "ballast", "hold", "beams", "masts", "yards", "deck", "hatch", "bulk", "fore", "aft", "sprit", "skin", "inner", "cabin", "gallery", "tower", "rail", "ports", "guns", "shrouds", "stays", "sails", "ropes", "nest", "helm", "oars", "anchor", "figure", "carve", "lamps", "pump", "davit", "galley", "paint", "launch"]
static var NAME: Dictionary = Lang.deep({
	"slip": "Стапель", "keel": "Киль", "ribs": "Шпангоуты", "scaf": "Строительные леса", "beams": "Балки", "skin": "Обшивка", "inner": "Обшивка изнутри", "ballast": "Балласт", "hold": "Пол в трюме", "deck": "Палубы", "hatch": "Люки и трапы", "fore": "Бак", "aft": "Ют и шканцы", "bulk": "Переборки", "cabin": "Каюты", "gallery": "Галереи и балконы", "tower": "Круглая башня", "rail": "Планширь и перила", "ports": "Пушечные порты", "guns": "Пушки",
	"masts": "Мачты", "sprit": "Бушприт", "yards": "Реи", "shrouds": "Ванты", "stays": "Штаги", "sails": "Паруса", "ropes": "Фалы и брасы", "nest": "Воронье гнездо", "helm": "Штурвал и руль", "oars": "Банки и вёсла", "anchor": "Якоря", "figure": "Носовая фигура", "carve": "Резьба и флаги", "lamps": "Фонари", "pump": "Помпа", "davit": "Шлюпки и подъёмники", "galley": "Камбуз", "paint": "Покраска", "launch": "Спуск на воду",
})
const BOARDS: Array[String] = ["plank", "plank_dark"]  # чем шьют
static var CLAD: Dictionary = Lang.deep({"low": "Подводная часть", "side": "Борт", "fore": "Бак", "aft": "Ют и транец", "inner": "Изнутри", "deck": "Палубы"})
const RIG: Array[String] = ["yards", "shrouds", "stays", "sails", "ropes", "nest"]  # считает Rigging по стоящей мачте
const BIG: Array[String] = ["keel", "rib", "mast", "yard", "boom"]  # тешут из целых брёвен
const GAPS: Array[float] = [1.6, 1.25, 1.0]  # редкие шпангоуты, обычные, частые
const HEAD := 2.35  # от палубы до палубы: под балками остаётся 2,1 м, в рост с запасом
const STEEP := 0.32  # выше этой доли длины борт не закладывают: судно было бы валким
const ROW := 99  # окна во всю корму сплошным рядом, между ними пилястры
const TALL := 4  # поясов в высоту у окна такого ряда, у обычного три
const LIP := 0.22  # насколько борт надстройки выше её палубы

## Чем обходится отряд, если вещь можно сделать без кузницы. Остальное - по общим рецептам.
const COST: Dictionary = {
	"bed": {"plank": 6, "cloth": 2, "fiber": 12}, "table": {"plank": 5, "beam": 1}, "chair": {"plank": 3, "stick": 2}, "chest": {"plank": 6, "rope": 1}, "helm": {"plank": 4, "beam": 1, "wedge": 10}, "rudder": {"plank": 5, "log": 1, "rope": 2},
	"anchor_stone": {"stone": 8, "stick": 4, "rope": 3}, "anchor_wood": {"log": 2, "stone": 6, "rope": 3}, "davit": {"stick": 12, "rope": 3}, "hatchnet": {"rope": 6, "stick": 6}, "nest": {"plank": 6, "stick": 8, "rope": 3}, "galley_stone": {"stone": 14, "clay": 3, "plank": 2}, "galley_clay": {"clay": 10, "stone": 2, "plank": 2},
	"pump": {"log": 2, "plank": 3, "rope": 1}, "lamp_deck": {"plank": 1, "bone": 2, "fat": 1, "rope": 1}, "figure_dragon": {"log": 1, "wedge": 2}, "figure_horse": {"log": 1, "wedge": 2}, "figure_eagle": {"log": 1, "wedge": 2},
}

## Краски судна по частям: из них складывается расцветка. Пусто - дерево как есть.
static var COATS: Dictionary = Lang.deep({"low": "Днище", "side": "Борт", "gun": "Полосы по портам", "belt": "Пояс под планширем", "edge": "Верхняя кромка", "up": "Надстройки", "trim": "Киль, руль, планширь", "rail": "Перила и галерея", "lid": "Крышки портов", "in": "Борт изнутри", "deck": "Палубы", "mast": "Мачты", "sail": "Паруса"})
## Готовые расцветки из красок, которые в игре и варят: [название, {часть: цвет}].
static var DRESS: Dictionary = Lang.deep({
	"warm": ["Тёплая", {"low": "6e4e38", "side": "", "belt": "7a8045", "edge": "f2ecdf", "up": "", "trim": "45362c", "rail": "f2ecdf", "lid": "b9502f", "in": "", "deck": "", "mast": "", "sail": ""}],
	"royal": ["Парадная", {"low": "45362c", "side": "c98a2e", "belt": "56603a", "edge": "f2ecdf", "up": "e6b84a", "trim": "2b292b", "rail": "f2ecdf", "lid": "8a3626", "in": "", "deck": "", "mast": "", "sail": ""}],
	"sea": ["Морская", {"low": "8a3626", "side": "f2ecdf", "belt": "55534f", "edge": "2b292b", "up": "b4b0a8", "trim": "2b292b", "rail": "f2ecdf", "lid": "8a3626", "in": "", "deck": "", "mast": "", "sail": ""}],
	"dark": ["Тёмная", {"low": "2b292b", "side": "55534f", "belt": "8a3626", "edge": "e6b84a", "up": "45362c", "trim": "2b292b", "rail": "e6b84a", "lid": "8a3626", "in": "", "deck": "", "mast": "", "sail": ""}],
	"yellow": ["Охра с чёрным", {"low": "6e4e38", "side": "c98a2e", "gun": "e6b84a", "belt": "2b292b", "edge": "2b292b", "up": "55534f", "trim": "2b292b", "rail": "f0d48a", "lid": "8a3626", "in": "", "deck": "", "mast": "", "sail": ""}],
	"check": ["Чёрная с охрой", {"low": "6e4e38", "side": "2b292b", "gun": "e6b84a", "belt": "2b292b", "edge": "2b292b", "up": "2b292b", "trim": "2b292b", "rail": "e6b84a", "lid": "2b292b", "in": "", "deck": "", "mast": "", "sail": ""}],
	"white2": ["Чёрная с белым", {"low": "8a3626", "side": "2b292b", "gun": "f2ecdf", "belt": "2b292b", "edge": "f2ecdf", "up": "2b292b", "trim": "2b292b", "rail": "f2ecdf", "lid": "2b292b", "in": "", "deck": "", "mast": "", "sail": ""}],
	"blue": ["Серая с охрой", {"low": "f2ecdf", "side": "c98a2e", "gun": "e6b84a", "belt": "55534f", "edge": "e6b84a", "up": "85827d", "trim": "2b292b", "rail": "e6b84a", "lid": "b9502f", "in": "", "deck": "", "mast": "", "sail": ""}],
	"green": ["Зелёная", {"low": "45362c", "side": "", "gun": "", "belt": "56603a", "edge": "f0d48a", "up": "56603a", "trim": "45362c", "rail": "f0d48a", "lid": "8a3626", "in": "", "deck": "", "mast": "", "sail": ""}],
	"olive": ["Оливковая", {"low": "2b292b", "side": "9a6a48", "gun": "", "belt": "7a8045", "edge": "f2ecdf", "up": "7a8045", "trim": "45362c", "rail": "f2ecdf", "lid": "7a8045", "in": "", "deck": "", "mast": "", "sail": ""}],
	"red": ["Красная", {"low": "f2ecdf", "side": "", "gun": "", "belt": "b9502f", "edge": "e6b84a", "up": "b9502f", "trim": "45362c", "rail": "e6b84a", "lid": "b9502f", "in": "", "deck": "", "mast": "", "sail": ""}],
	"tar": ["Смолёная", {"low": "2b292b", "side": "45362c", "gun": "45362c", "belt": "f2ecdf", "edge": "2b292b", "up": "6e4e38", "trim": "2b292b", "rail": "9a6a48", "lid": "8a3626", "in": "", "deck": "", "mast": "", "sail": ""}],
	"white": ["Белый борт", {"low": "7a8045", "side": "f2ecdf", "gun": "f2ecdf", "belt": "2b292b", "edge": "c98a2e", "up": "f2ecdf", "trim": "2b292b", "rail": "f2ecdf", "lid": "2b292b", "in": "", "deck": "", "mast": "", "sail": ""}],
	"line": ["Линейная", {"low": "8a5236", "side": "2b292b", "gun": "e6b84a", "belt": "2b292b", "edge": "2b292b", "up": "2b292b", "trim": "2b292b", "rail": "e6b84a", "lid": "2b292b", "in": "", "deck": "", "mast": "e6b84a", "sail": ""}],
	"plain": ["Дерево", {"low": "", "side": "", "belt": "", "edge": "", "up": "", "trim": "", "rail": "", "lid": "", "in": "", "deck": "", "mast": "", "sail": ""}],
})


# --- заказ


## Заказ по образцу. l - своя длина, иначе как у образца.
static func model(name: String, l := 0.0) -> Dictionary:
	var c: Dictionary = Shipwright.PLANS[name]
	if l <= 0.0:
		l = float(c.l)
	var f := l / float(c.l)
	var boat := int(c.get("hull", 0)) == 4
	var h0 := Shipwright.tall(c)
	var w := snappedf(Yard.rib_half(c.k) * f, 0.01)
	# Рост под палубой нужен судну любой длины: короче образца - не значит ниже.
	var fh := maxf(1.0, f) if c.has("floor") else f
	var h := snappedf(h0 * fh, 0.01)
	var o := {"v": 1, "model": name, "l": snappedf(l, 0.5), "w": w, "h": h, "hull": int(c.get("hull", 0)), "gap": 2 if l < 9.0 else 1, "skin": 0, "inner": "all", "clad": {"low": "plank", "side": "plank", "fore": "plank", "aft": "plank", "inner": "plank", "deck": "plank"}, "trims": 0, "hatch": "stairs" if l > 8.0 else "none", "bulk": 0 if l < 12.0 else 1 if l < 20.0 else 2, "cabin": 1, "cabin_up": 0, "hatches": {}, "poop": {"helm": "top", "rail": true, "lamps": 3 if l > 16.0 else 1, "stairs": 2}, "gal": {}, "towers": [], "rail": 0, "ports": [],
		"sprit": snappedf(float(c.get("sprit", 0.0)) * f, 0.1), "figure": str(c.get("figure", "figure_dragon")), "anchor": "anchor_wood", "anchors": 1 if l < 13.0 else 2, "lamps": "plain", "galley": "galley_stone", "crest": l > 11.0, "wales": l > 9.0, "square": true, "boom": true, "jibs": true, "paint": (DRESS["royal" if l > 16.0 else "warm"][1] as Dictionary).duplicate(), "on": {}}
	# Палубы: главная - на том же расстоянии от кромки борта, нижние - с прежней высотой помещений.
	var decks := []
	var roofs := []
	o.floor = float(c.decks[0]) if c.has("floor") else 0.0
	for y: float in (c.decks as Array).slice(1 if c.has("floor") else 0):
		if y < h0:
			decks.append(y)
		else:
			roofs.append(y)
	var y := snappedf(h - (h0 - float(decks[-1])) * fh, 0.05)
	o.decks = [y]
	for i in range(decks.size() - 2, -1, -1):
		y = snappedf(y - (float(decks[i + 1]) - float(decks[i])), 0.05)
		if y > 0.3:
			o.decks.push_front(y)
	# Надстройки: сколько над кромкой борта и какую долю длины занимают.
	var aft := []
	var fore := {}
	if c.has("zones"):
		var was := -0.5
		for z: Array in c.zones:
			if c.has("tiers") and not z[2]:
				pass  # шкафут и так на высоте борта: лишним ярусом юта он не будет
			elif z[2] and float(z[0]) < 0.0 or z[2] == false and float(z[1]) > 0.0 and float(z[0]) < 0.3:
				aft.push_front({"up": snappedf((float(z[1]) - h0) * f, 0.01), "len": snappedf(float(z[0]) + 0.5, 0.01)})
			elif z[2]:
				fore = {"up": snappedf((float(z[1]) - h0) * f, 0.01), "len": snappedf(float(z[0]) - was, 0.01), "beak": true}
			was = float(z[0])
	else:
		if float(c.stern) > 0.0:
			aft.append({"up": snappedf(float(c.stern) * fh, 0.01), "len": 0.26})
		if float(c.bow) > 0.0:
			fore = {"up": snappedf(float(c.bow) * f, 0.01), "len": 0.23, "beak": false}
	o.aft = aft if not aft.is_empty() else [{"up": Yard.BELT, "len": 0.26}]
	o.fore = [fore if not fore.is_empty() else {"up": Yard.BELT, "len": 0.23, "beak": false}]
	for st: String in ["aft", "fore"]:
		for q: Dictionary in o[st]:
			q.merge(room_of(st), true)
	if l >= 16.0 and not roofed(o, float(o.aft[-1].up)):
		# От брига и больше капитан живёт на корме: крытый ют в рост, за ним кормовой балкон.
		o.aft[-1].up = snappedf(HEAD + LIP + float(o.decks[-1]) - h, 0.01)
		o.aft[-1].len = maxf(0.28, float(o.aft[-1].len))
	if l >= 16.0:
		o.aft[0].doors = 4
		for q: Dictionary in o.aft:
			q.side = 3 if l < 20.0 else 4  # окна светят в каждую каюту; лишние расчёт просто не поставит
	if c.has("tiers"):
		for z: Array in c.zones:
			if z.size() > 3:
				o.aft[0].merge({"lip": z[3], "ports": roundi(float(c.qg) * f)}, true)
		o.pitch = c.gap
		o.draw = c.draw
		o.nose = c.beak
		o.fore[0].ports = int(c.fc)
	if c.get("name", "") == "liner":
		o.paint = (DRESS.line[1] as Dictionary).duplicate()
	o.masts = []
	for i in (c.masts as Array).size():
		var q: Array = c.masts[i]
		var kind := Rigging.kind_of(q, str(c.get("rig", "")), i)
		o.masts.append([float(q[0]), snappedf(float(q[1]) * f, 0.5)] if kind == "" and int(q[2]) < 1 else [float(q[0]), snappedf(float(q[1]) * f, 0.5), kind, int(q[2])])
	if name == "galleon":
		# Грот у самого юта, бак короче: между ними открытый шкафут под грузовой люк с людскими по обе стороны.
		o.masts[1][0] = -0.10
		o.fore[0].len = 0.17
	if c.has("gallery"):
		var fs := stern_floors(o, l).slice(-int(c.gallery[0]))
		for i in fs.size():
			o.hall = true  # перед каютой капитана - кают-компания за своей переборкой
			o.gal[fs[i][0]] = gallery("open" if i == fs.size() - 1 else "shut", int(c.gallery[1]) if i == fs.size() - 1 else 1)
	# Чего у образца нет вовсе.
	o.none = []
	if float(c.stern) <= 0.0:
		o.none.append("aft")
	if float(c.bow) <= 0.0:
		o.none.append("fore")
	for q: Array in [["gallery", "gallery"], ["sprit", "sprit"], ["figure", "figure"], ["cabin", "cabin"]]:
		if not c.has(q[1]):
			o.none.append(q[0])
	# Люки: на верхних палубах по одному через пролёт, сколько именно влезет, скажет расчёт.
	for i in (o.decks as Array).size():
		var tier := i - (o.decks as Array).size() + int(c.get("guns", 0))
		# У больших кораблей портов столько, сколько стояло на настоящих; на другой длине - с тем же шагом.
		o.ports.append(0 if tier < 0 else maxi(1, roundi(float(c.tiers[tier]) * f)) if c.has("tiers") else maxi(1, roundi(l * 0.20)))
	if int(c.get("guns", 0)) == 0:
		o.none.append_array(["ports", "guns"])
	o.none.append("tower")
	if o.masts.is_empty():
		o.none.append_array(["masts", "yards", "shrouds", "stays", "sails", "ropes", "nest"])
		o.masts = [[0.10, snappedf(l * 0.9, 0.5)]]
	if o.floor <= 0.0:
		o.none.append("hold")
	if l < 9.0:
		o.none.append("ballast")
		o.none.append_array(["hatch", "bulk", "davit", "galley", "beams"])
	if l < 12.0:
		o.none.append_array(["cabin", "nest", "carve"])
	if o.sprit <= 0.0 and o.masts.size() < 2:
		o.none.append("stays")  # одна мачта без бушприта: тянуть штаг не к чему
	if o.sprit <= 0.0:
		o.sprit = snappedf(l * 0.3, 0.1)
	o.rig = str(c.get("rig", ""))
	o.kit = c.get("kit", false)
	if c.has("tiller"):
		o.tiller = snappedf(float(c.tiller) * f, 0.05)
	o.oars = []
	o.bench = []
	if c.has("oars"):
		o.oars = (c.oars as Array).map(func(x: float) -> float: return snappedf(x * f, 0.05))
		o.bench = (c.get("bench", []) as Array).map(func(x: float) -> float: return snappedf(x * f, 0.05))
	elif c.has("rows"):
		for i in int(c.get("bench", int(c.rows) + 1)):
			(o.oars if i < int(c.rows) else o.bench).append(snappedf(minf(0.95, l * 0.17) - i * 0.95, 0.05))
	if boat:
		o.none.append_array(["anchor", "pump", "lamps", "carve", "nest", "figure"])
	if o.oars.is_empty():
		o.none.append("oars")
	o.boats = Boats.order(c)
	if (o.boats as Array).is_empty() and not "davit" in o.none:
		o.none.append("davit")
	o.none.append_array(["inner", "scaf"])  # это только отдельным приказом
	return o


## Настройки одного яруса надстройки: входы в передней стене и окна. Баку окон не предлагают, у него пушечные люки.
static func room_of(st: String) -> Dictionary:
	return {"doors": 1, "at": "mid", "back": ROW, "side": 1, "front": 0, "ports": 0} if st == "aft" else {"doors": 1, "at": "mid", "back": 0, "side": 0, "front": 0, "ports": 0}


static func gallery(kind: String, sides := 1) -> Dictionary:
	return {"kind": kind, "sides": sides, "style": 1, "n": 1, "where": "mid", "glass": true, "over": false}


## Ярусы бака или юта снизу вверх. В первых записях бак был одним словарём.
static func storeys(q: Dictionary, st: String) -> Array:
	var list: Variant = q.get(st, [])
	return list if list is Array else [list]


## Крытые этажи надстроек: {st, k, a, b - где вдоль киля, low - пол, roof - палуба над ним, y - борт}. Снизу вверх.
static func rooms(q: Dictionary, L: float, real := false) -> Array:
	var c := q
	if not real:
		c = q.duplicate()
		c.on = {"aft": true, "fore": true}
		c.off = {}
	var out_ := []
	for st: String in ["aft", "fore"]:
		var list := zones(c, L).filter(func(e: Dictionary) -> bool: return e.st == st and not e.has("prow"))
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("k", 0)) < int(b.get("k", 0)))
		var low := float(q.decks[-1])
		for e: Dictionary in list:
			if e.flat:
				out_.append({"st": st, "k": e.k, "a": -L * 0.5 if st == "aft" else float(e.a), "b": float(e.b) if st == "aft" else minf(L * 0.5, float(list[-1].b)), "low": low, "roof": e.roof, "y": e.y})
				low = float(e.roof)
	return out_


## Этажи, где у кормы можно повесить галерею: [ключ, высота пола]. 0 - главная палуба, 1 и 2 - этажи юта, минус - палубы ниже.
static func stern_floors(q: Dictionary, L: float, real := false) -> Array:
	var out_ := []
	var ds: Array = q.decks
	for i in ds.size():
		if float(ds[i]) > float(q.h) * 0.6:
			out_.append([str(i - ds.size() + 1), float(ds[i])])
	for e: Dictionary in rooms(q, L, real):
		if e.st == "aft" and int(e.k) > 0:
			out_.append([str(e.k), float(e.low)])
	return out_


## Надстройка, которую игрок построил сам: сколько в ней ярусов, какой высоты и длины. От неё и считают новые этажи.
static func read(q: Dictionary, y: Yard.Ship) -> void:
	if y.ribs.size() < 3 or not y.keel.data.has("w"):
		return
	var L := y.len()
	var h := float(y.keel.data.h)
	var list := []
	for p in y.ribs:
		var x := float(p.data.x)
		var top := minf(float(p.data.top[0]), float(p.data.top[1]))
		list.append([x, top, top - float(Yard.design(y, x, float(y.keel.data.w), h).h)])
	list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for st: String in ["aft", "fore"]:
		var seq := list.duplicate()
		var beak := false
		if st == "fore":
			seq.reverse()
			var bk := Yard.beak(y)
			while bk >= 0 and seq.size() > 2 and float(seq[0][0]) > float(y.stations[bk].x) + 0.05:
				seq.pop_front()
				beak = true
		var got := []
		for i in seq.size():
			if float(seq[i][2]) < 0.2 or absf(float(seq[i][0])) < 0.3 and i > seq.size() / 2:
				break
			if got.is_empty() or absf(float(seq[i][1]) - float(got[-1].top)) > 0.7:
				got.append({"top": float(seq[i][1]), "raise": float(seq[i][2]), "x": 0.0})
			got[-1].raise = minf(float(got[-1].raise), float(seq[i][2]))
			got[-1].x = (float(seq[i][0]) + float(seq[mini(i + 1, seq.size() - 1)][0])) * 0.5
		if got.is_empty():
			continue
		got.reverse()
		var out_ := []
		for e: Dictionary in got:
			var up := float(e.top) - h
			var n := {"up": snappedf(up if roofed(q, up) else float(e.raise), 0.01), "len": snappedf((float(e.x) / L + 0.5) if st == "aft" else (0.335 if beak else 0.5) - float(e.x) / L, 0.01)}
			n.merge(room_of(st))
			n.merge({"back": -1, "side": -1, "doors": -1}, true)  # что игрок сделал сам, без приказа не трогают
			if st == "aft":
				q.poop = {"helm": "keep", "rail": false, "lamps": -1, "stairs": -1}
			if st == "fore":
				n.beak = beak
			out_.append(n)
		q[st] = out_
		q.on[st] = true
	if not y.decks.is_empty():
		q.hatches = "keep"  # проёмы, что сделал игрок, остаются как есть, пока не выберет другие


## Образец, ближайший по длине: с него начинается заказ судна любого размера.
static func like(l: float) -> Dictionary:
	var best := "sloop"
	for n: String in ["dinghy", "sloop", "longboat", "cutter", "ketch", "brig", "galleon", "indiaman"]:
		if absf(float(Shipwright.PLANS[n].l) - l) < absf(float(Shipwright.PLANS[best].l) - l):
			best = n
	var o := model(best, l)
	if best in ["galleon", "indiaman"] and l < 21.0:
		o = model("brig", l)
	return o


## Счёт пушечных люков по палубам, когда снизу прибавили палуб или убрали: каждый ряд остаётся при своей.
static func shift(ports: Array, d: int) -> Array:
	var out_ := ports.duplicate()
	for i in absi(d):
		if d > 0:
			out_.push_front(0)
		elif not out_.is_empty():
			out_.pop_front()
	return out_


## С какой длины судно держит такой борт.
static func least(h: float) -> int:
	return ceili(h / STEEP - 0.01)


## Киль уже лежит, шпангоуты могут стоять: заказ подстраивается под них.
static func fit(o: Dictionary, s: Yard.Ship) -> void:
	o.l = s.len()
	o.hull = int(s.keel.data.get("hull", 0))
	if s.keel.data.has("w") and not s.ribs.is_empty():
		var h := float(s.keel.data.h)
		if absf(h - float(o.h)) > 0.02:
			var k := h / float(o.h)
			var ds: Array = o.decks
			var y := snappedf(h - (float(o.h) - float(ds[-1])) * k, 0.05)
			var was: float = ds[-1]
			var out := [y]
			for i in range(ds.size() - 2, -1, -1):
				y = snappedf(y - (was - float(ds[i])), 0.05)
				was = float(ds[i])
				if y > 0.3:
					out.push_front(y)
			o.decks = out
		o.w = float(s.keel.data.w)
		o.h = h
	# Палуба уже настелена на своей высоте: держимся её. Самый нижний настил у киля - это пол трюма.
	var had := levels(s)
	if not had.is_empty() and had[0] < Yard.SOLE and (absf(had[0] - float(o.decks[0])) > 0.45 or float(o.decks[0]) > Yard.SOLE):
		o.floor = had[0]
	for i in (o.decks as Array).size():
		for y: float in had:
			if absf(y - float(o.decks[i])) < 0.45:
				o.decks[i] = y


## Высоты стоящих палуб.
static func levels(s: Yard.Ship) -> Array[float]:
	var out: Array[float] = []
	for p in s.decks:
		var y := snappedf(float(p.data.y), 0.05)
		if not out.has(y):
			out.append(y)
	out.sort()
	return out


## Сколько брёвен уходит на один шпангоут такого судна.
static func logs(o: Dictionary) -> int:
	return maxi(2, roundi(((float(o.w) - 0.55) / 0.32 + (float(o.h) - 0.60) / 0.42) * 0.25))


static func on(o: Dictionary, st: String) -> bool:
	return (o.on as Dictionary).has(st)


## Крытая надстройка: под её палубой помещается каюта. Ниже - просто приподнятый борт.
static func roofed(o: Dictionary, up: float) -> bool:
	return float(o.h) + up - LIP - float(o.decks[-1]) >= 1.75 or up >= 1.12


## Приподнятые части судна от кормы к носу: {a, b, up, flat, y - борт, roof - палуба, st - этап, prow}.
static func zones(o: Dictionary, L: float) -> Array:
	var out := []
	var h := float(o.h)
	var off: Dictionary = o.get("off", {})
	if off.has("aft"):
		out.append({"a": -L, "b": L * (float(storeys(o, "aft")[0].len) - 0.5), "up": 0.0, "flat": false, "y": h, "roof": 0.0, "st": "aft", "k": 0})
	elif on(o, "aft"):
		var list := storeys(o, "aft")
		for i in range(list.size() - 1, -1, -1):
			var up := float(list[i].up)
			var flat := roofed(o, up)
			# Ровная кромка не ниже самой высокой точки борта под ней: к корме борт поднимается.
			var y := maxf(h + up, h * 1.20 + 0.08) if flat and not o.has("draw") else h + up
			var lip := float(list[i].get("lip", LIP))
			out.append({"a": -L if i == list.size() - 1 else L * (float(list[i + 1].len) - 0.5), "b": L * (float(list[i].len) - 0.5), "up": up, "flat": flat, "y": snappedf(y, 0.01), "roof": snappedf(y - lip, 0.05) if flat else 0.0, "st": "aft", "k": i})
	if off.has("fore"):
		out.append({"a": L * 0.12, "b": L, "up": 0.0, "flat": false, "y": h, "roof": 0.0, "st": "fore", "k": 0})
	elif on(o, "fore"):
		var list := storeys(o, "fore")
		var beak: bool = list[0].get("beak", false) and roofed(o, float(list[0].up)) and L > 12.0
		var end := L * (float(o.get("nose", 0.335)) if beak else 0.5)
		for i in list.size():
			var up := float(list[i].up)
			var flat := roofed(o, up)
			var y := maxf(h + up, h * (1.10 if beak else 1.22) + 0.08) if flat and not o.has("draw") else h + up
			out.append({"a": end - L * float(list[i].len), "b": (end if beak else L) if i == list.size() - 1 else end - L * float(list[i + 1].len), "up": up, "flat": flat, "y": snappedf(y, 0.01), "roof": snappedf(y - LIP, 0.05) if flat else 0.0, "st": "fore", "k": i})
		if beak:
			out.append({"a": end, "b": L, "up": 0.0, "flat": true, "prow": true, "y": snappedf(float(o.decks[-1]) + Shipwright.PROW if o.has("draw") else minf(float(o.decks[-1]) + 0.95, float(out[-list.size()].y) - 0.95), 0.01), "roof": 0.0, "st": "fore"})
	return out


static func zone_at(z: Array, x: float) -> Dictionary:
	for q: Dictionary in z:
		if x >= float(q.a) and x < float(q.b):
			return q
	return {}


## Верх шпангоута на этом месте.
static func top_at(s: Yard.Ship, o: Dictionary, z: Array, x: float) -> float:
	var d := Yard.design(s, x, s.keel.data.get("w", o.w), s.keel.data.get("h", o.h))
	var q := zone_at(z, x)
	if q.is_empty():
		return float(d.h)
	return float(q.y) if q.flat else float(d.h) + float(q.up)


## Чего не хватает этапу: пустая строка - можно начинать. s может быть пуст: киля ещё нет.
static func why(st: String, s: Yard.Ship, o: Dictionary) -> String:
	if st in ["slip", "keel"]:
		return ""
	if s == null:
		return Lang.t("сначала киль")
	if st in ["ribs", "scaf"]:
		return ""
	if st in ["ballast", "hold"]:
		return "" if s.ribs.size() > 4 else Lang.t("сначала шпангоуты: камни и пол лежат на них")
	if s.ribs.size() < 3 or not s.ribs.any(func(p: Build.Piece) -> bool: return float(p.data.x) < -s.len() * 0.5 + 0.5):
		return Lang.t("сначала шпангоуты в корме") if s.ribs.size() >= 3 else Lang.t("сначала шпангоуты")
	var skins := s.skins.size() >= s.stations.size() * 6
	match st:
		"carve", "rail", "gallery", "anchor", "davit":
			if not skins:
				return Lang.t("сначала обшивка борта")
		"hatch", "bulk", "fore", "aft", "helm", "oars", "galley", "pump", "lamps", "guns":
			if s.decks.is_empty():
				return Lang.t("сначала палуба")
		"masts":
			if s.decks.is_empty() and not s.masts.any(func(p: Build.Piece) -> bool: return p.data.has("beam")):
				return Lang.t("сначала балки палуб")
	match st:
		"cabin":
			if not zones(o, s.len()).any(func(q: Dictionary) -> bool: return q.flat and not q.has("prow")):
				return Lang.t("сначала крытый ют или бак: каюта под его палубой")
			if s.decks.is_empty():
				return Lang.t("сначала палуба")
		"guns":
			if not s.skins.any(func(p: Build.Piece) -> bool: return p.data.form == "port"):
				return Lang.t("сначала пушечные порты")
		"shrouds", "yards", "nest", "lamps":
			if not s.masts.any(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow"):
				return Lang.t("сначала мачты")
		"stays":
			if not s.masts.any(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow"):
				return Lang.t("сначала мачты")
			if s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast").size() < 2:
				return Lang.t("сначала бушприт или вторая мачта")
		"sails", "ropes":
			if G.build == null or not G.build.rig.spars.any(func(p: Build.Piece) -> bool: return s.masts.any(func(m: Build.Piece) -> bool: return int(m.data.get("rid", -1)) == int(p.data.get("mast", -2)))):
				return Lang.t("сначала реи")
		"paint":
			if s.skins.is_empty():
				return Lang.t("сначала обшивка борта")
	return ""


# --- расчёт деталей


var s: Yard.Ship  # копия судна в осях киля: сюда же ложатся будущие детали
var o: Dictionary
var z: Array = []
var more: Array[Build.Piece] = []  # штурвал, пушки, трапы, фонари, мебель - всё, что само о киле не знает
var out: Dictionary = {}  # этап -> [{op, item, xf, size, data, need, ph}]
var world := Transform3D.IDENTITY  # киль в мире
var have: Dictionary = {}  # этап -> сколько уже стоит
var redo: Dictionary = {}  # этап -> {что сняли ради него: true}: тем же этапом и вернут
var sew: Array = []  # где борт зашивают после снятого: [этап, сторона, x0, x1, y0, y1]
var jam: Dictionary = {}  # этап -> [что мешает, но без спроса не снимут]
var rerig: Dictionary = {"masts": {}, "ribs": {}}  # снасти этих мачт и на этих шпангоутах - долой, пока растёт борт: id -> этап
var limits: Dictionary = {}  # сколько чего влезет: {"deck0": люков, "fore0": ..., "aft0": {back, side, front}}
var hatchways: Dictionary = {}  # промежутки палуб с настройками их люков, см. Hatch.gaps
var pits: Dictionary = {}  # проёмы в палубах: ключ палубы -> [{x0, x1, z0, z1, crew, way, e}]
var _front: Dictionary = {}  # передние стены надстроек: деталь -> этап
var _moved: Dictionary = {}  # этап -> борт у него сейчас меняют или меняли


## ship - живое судно на берегу, near - остальные детали вокруг него. Копию снимает главный поток, run можно считать в рабочем.
func _init(ship: Yard.Ship, order: Dictionary, near: Array) -> void:
	o = order.duplicate(true)
	world = ship.xf
	var inv := ship.xf.affine_inverse()
	s = Yard.Ship.new()
	s.rid = ship.rid
	s.keel = _copy(ship.keel, inv)
	for q: Array in [[ship.ribs, s.ribs], [ship.skins, s.skins], [ship.decks, s.decks], [ship.inner, s.inner], [ship.trims, s.trims], [ship.bulks, s.bulks], [ship.other, s.other], [ship.masts, s.masts]]:
		for p: Build.Piece in q[0]:
			(q[1] as Array).append(_copy(p, inv))
	for p: Build.Piece in near:
		more.append(_copy(p, inv))
	z = zones(o, s.len())
	redo = o.get("redo", {}).duplicate(true)
	sew = o.get("sew", []).duplicate(true)
	for st: String in redo:
		_moved[st] = true


## Тот же расчёт прямо на судне ship, без копии: так готовым судам (Shipwright) ставят надстройки, двери, лестницы и балконы.
static func upon(ship: Yard.Ship, order: Dictionary) -> Draft:
	var d := Draft.new(ship, order, [])
	d.s = ship
	for st in STAGES:
		d.out[st] = []
		d.have[st] = 0
	return d


## Прорубить борт под двери поставленных балконов: у судна в мире это делает верфь (Balcony.placed).
func cut_doors() -> void:
	for p: Build.Piece in s.other:
		if p.data.form != "balcony" or not p.data.has("cut"):
			continue
		var list: Array = p.data.cut
		p.data.erase("cut")
		for q: Dictionary in list:
			var side := 1.0 if float(q.p[1]) >= 0.0 else -1.0
			var holes := [Jamb.hole(q, float(p.data.y), side)]
			for k: Build.Piece in s.skins + s.other.filter(func(w: Build.Piece) -> bool: return w.data.form == "cap" and w.data.has("row")):
				var got := Turret._cut(s, k, holes, side)
				var list_: Array = s.skins if k.data.form != "cap" else s.other
				if got[0]:
					list_.erase(k)
					for e: Dictionary in got[1]:
						list_.append(Shipwright._piece(e.item, G.arr_xf(e.xf).orthonormalized(), G.vec(e.size), e.data))


## Вельс у окна каюты разомкнут: куски бруса до рамы и после неё. Пусто - окон на его пути нет.
func crop_wale(p: Build.Piece) -> Array:
	var side := float(p.data.side)
	var holes := []
	for q in s.skins:
		if q.data.has("pane") and float(q.data.side) == side and side != 0.0:
			var o_ := q.xf.origin - Vector3(0, Shaped.KEEL.x * 0.5, 0)
			var dir := Vector2(q.xf.basis.x.x, q.xf.basis.x.z).normalized()
			holes.append(["slot", o_.x, o_.z * side, q.size.x * 0.5 - 0.02, o_.y - q.size.z * 0.5 - 0.04, o_.y + q.size.z * 0.5 + 0.04, dir.x, dir.y * side])
	if holes.is_empty():
		return []
	var got := Turret._crop(s, p, holes, side)
	return (got[1] as Array).map(func(e: Dictionary) -> Build.Piece: return Shipwright._piece(e.item, G.arr_xf(e.xf).orthonormalized(), G.vec(e.size), e.data)) if got[0] else []


static func _copy(p: Build.Piece, inv: Transform3D) -> Build.Piece:
	var q := Build.Piece.new()
	q.id = p.id
	q.item = p.item
	q.fix = p.fix
	q.size = p.size
	q.xf = inv * p.xf
	q.data = p.data.duplicate(true)
	return q


func run() -> void:
	for st in STAGES:
		out[st] = []
		have[st] = 0
	Yard._stations(s)
	_find_fronts()
	for p: Build.Piece in s.ribs + s.skins + s.decks + s.inner + s.trims + s.bulks + s.other + s.masts + more:
		var st := stage_of(p)
		if st != "":
			have[st] = int(have[st]) + 1
	have.keel = 1
	for st: String in o.get("off", {}):
		_strip(st)
	_ribs()
	_raise()
	_skins()
	_decks()
	_walls()
	_beams()
	_inner()
	_reclad()
	_rails()
	_galleries()
	_towers()
	_masts()
	_gear()
	_carve()
	_cabins()
	_paint()
	_last_boards()
	for st: String in o.get("off", {}):
		if not st in ["aft", "fore"]:  # у них остаётся починка кромки борта
			out[st] = (out[st] as Array).filter(func(e: Dictionary) -> bool: return e.op in ["swap", "drop"])


## Борт шьют последним: у бака и юта сперва каркас, палуба, передняя стена и лестница, а их доски ложатся вместе со всем корпусом, снизу
## вверх. Корпус уже обшит, и растёт только надстройка - её доски при ней, но тоже после палубы и лестниц.
func _last_boards() -> void:
	var bare := (out.skin as Array).any(func(e: Dictionary) -> bool: return e.op == "add")
	for st: String in ["fore", "aft"]:
		if (o.get("off", {}) as Dictionary).has(st):
			continue
		var stay := []
		for e: Dictionary in out[st]:
			if e.op != "add" or not (e.data as Dictionary).get("form", "") in ["skin", "port"]:
				if int(e.ph) > 4:
					e.ph = int(e.ph) + 2
				stay.append(e)
				continue
			e.ph = int(e.ph) if bare else int(e.ph) + 4
			if bare:
				e.st = "skin"
				(out.skin as Array).append(e)
			else:
				stay.append(e)
		out[st] = stay


## Этап велено разобрать: снимают всё, что к нему относится. Борт бака и юта подрубит _raise: там зона без подъёма.
func _strip(st: String) -> void:
	for l: Array in [s.skins, s.decks, s.inner, s.trims, s.bulks, s.other, s.masts, more]:
		for p: Build.Piece in l.duplicate():
			if stage_of(p) == st and p.item != "keel":
				drop(st, p, -1 if st in ["fore", "aft"] else 0)


## Передние стены: там, где борт за ними сразу ниже. Остальные стены под надстройкой - перегородки кают.
func _find_fronts() -> void:
	for p in s.bulks:
		if float(p.data.y0) < float(o.decks[-1]) - 0.3:
			continue
		var x := float(p.data.x)
		for i in s.stations.size():
			if absf(float(s.stations[i].x) - x) > 0.05:
				continue
			var k := i + (1 if x < 0.0 else -1)
			if k >= 0 and k < s.stations.size() and s.stations[k].has("p") and minf(float(s.stations[i].top[0]), float(s.stations[i].top[1])) - minf(float(s.stations[k].top[0]), float(s.stations[k].top[1])) > 0.5:
				_front[p] = "aft" if x < 0.0 else "fore"


## К какому этапу относится стоящая деталь.
func stage_of(p: Build.Piece) -> String:
	match str(p.data.get("form", "")):
		"keel":
			return ""
		"rib":
			return "ribs"
		"port":
			return _port_stage(p)
		"skin":
			if int(p.data.row) >= 1000:
				return "fore"
			if int(p.data.row) >= s.rows():
				var q := zone_at(z, p.xf.origin.x)
				if not q.is_empty():
					return q.st
			return "skin"
		"inner":
			return "inner"
		"trim", "flag", "stern":
			return "carve"
		"joinery":
			return "cabin"
		"ballast":
			return "ballast"
		"deck":
			if is_floor(float(p.data.y)):
				return "hold"
			var q := zone_at(z, (float(p.data.at[0]) + float(p.data.at[1])) * 0.5)
			return q.st if not q.is_empty() and float(p.data.y) > float(o.decks[-1]) + 0.6 else "deck"
		"leaf":
			return "fore"
		"bulk":
			return _front[p] if _front.has(p) else "bulk" if float(p.data.y0) < float(o.decks[-1]) - 0.3 or (o.decks as Array).size() < 2 and float(p.data.y0) < 0.2 else "cabin"
		"grate", "hang", "coam":
			return "hold" if p.data.has("sump") else "hatch"
		"cap":
			return "carve" if p.data.has("crest") or p.data.has("row") else "rail"
		"balcony":
			return "rail" if p.data.get("only", false) else "gallery"
		"turret":
			return "tower"
		"net":
			return "shrouds"
		"nest":
			return "nest"
		"rudder":
			return "helm"
		"thwart", "lock", "oars", "kit":
			return "oars"
		"figure":
			return "figure"
		"galley":
			return "galley"
		"skid", "boat":
			return "davit"
		"mech":
			return "davit" if p.data.get("kind", "") == "davit" else "anchor"
	if p.data.has("beam"):
		return "beams"
	if p.data.has("part"):
		return p.data.part
	match p.item:
		"mast":
			return "sprit" if p.data.get("step", "") == "bow" else "masts"
		"helm", "pump":
			return p.item
		"cannon":
			return "guns"
		"ladder":
			return "hatch"
		"bed", "table", "chair", "chest":
			return "cabin"
	return "lamps" if Lamps.has(p.item) else ""


## Окно относится к юту, галерее или каюте - смотря откуда его заказали, люк бака - к баку, остальные люки сами по себе.
func _port_stage(p: Build.Piece) -> String:
	if p.data.has("pane"):
		return o.get("panes", "aft")
	var q := zone_at(z, p.xf.origin.x)
	return "fore" if q.get("st", "") == "fore" and q.flat and p.xf.origin.y > float(o.decks[-1]) + Shaped.KEEL.x * 0.5 else "ports"


## Новая деталь: в список этапа и в копию судна, чтобы следующие её видели.
func put(st: String, item: String, xf: Transform3D, size: Vector3, data: Dictionary, need: Dictionary, ph := 0) -> Build.Piece:
	(out[st] as Array).append({"op": "add", "st": st, "item": item, "xf": world * xf, "size": size, "data": data, "need": need, "ph": ph, "x": xf.origin.x, "y": xf.origin.y, "z": xf.origin.z})
	var p := Shipwright._piece(item, xf, size, data.duplicate(true))
	p.id = -1
	_enlist(p)
	return p


func _enlist(p: Build.Piece) -> void:
	match str(p.data.get("form", "")):
		"rib":
			s.ribs.append(p)
		"skin", "port":
			s.skins.append(p)
		"deck":
			s.decks.append(p)
		"inner":
			s.inner.append(p)
		"trim":
			s.trims.append(p)
		"bulk":
			s.bulks.append(p)
		"":
			if p.item == "mast" or p.data.has("beam"):
				s.masts.append(p)
			else:
				more.append(p)
		_:
			s.other.append(p)


## Деталь по плану верфи: доски по размеру, прочее по цене.
func plan(st: String, item: String, r: Dictionary, need := {}, ph := 0) -> Build.Piece:
	if r.is_empty() or r.get("bad", "") != "" or not r.has("data"):
		return null
	if need.is_empty() and item in BOARDS and not r.data.get("form", "") in ["balcony", "turret"]:
		var c := maxi(1, roundi(float(r.len) * float(r.wide) / 0.5 + 0.2)) if r.has("wide") else maxi(1, int(r.get("cost", 2)))
		r.data.n = c
		r.data.pegs = c
		need = {item: c}
	return put(st, item, r.xf, r.size, r.data, need, ph)


## Большая вещь: доски к ней носят охапками, и только потом собирают. Сколько уже принесли, помнит заказ.
func heap(st: String, id: String, need: Dictionary, ph: int, xf: Transform3D) -> Dictionary:
	var n := int(need.get("plank", 0))
	if n <= 10:
		return need
	var got := int(((o.get("heap", {}) as Dictionary).get(id, ["", 0]) as Array)[1])
	var i := ceili(got / 8.0)
	while got < n:
		var k := mini(8, n - got)
		(out[st] as Array).append({"op": "bring", "st": st, "heap": id, "i": i, "item": "plank", "need": {"plank": k}, "ph": ph, "data": {}, "size": Vector3.ONE, "xf": world * xf, "x": xf.origin.x, "y": 0.6, "z": xf.origin.z})
		got += k
		i += 1
	var rest := need.duplicate()
	rest.erase("plank")
	return rest


## Такая вещь целиком: сперва доски охапками, потом сборка.
func big(st: String, id: String, q: Dictionary, need: Dictionary, ph: int) -> Build.Piece:
	var p := plan(st, "plank", q, heap(st, id, need, ph, q.xf), ph + 1)
	if p:
		(out[st] as Array)[-1].used = id
	return p


## Стоящую деталь заменить такой же с другими данными.
func swap(st: String, p: Build.Piece, data: Dictionary, size: Vector3, xf: Transform3D, need: Dictionary, ph := 0) -> void:
	if p.id >= 0:
		(out[st] as Array).append({"op": "swap", "st": st, "id": p.id, "item": p.item, "xf": world * xf, "size": size, "data": data.duplicate(true), "need": need, "ph": ph, "x": xf.origin.x, "y": xf.origin.y, "z": xf.origin.z})
	else:
		for e: Dictionary in out[st]:
			if e.op == "add" and e.item == p.item and (e.xf as Transform3D).is_equal_approx(world * p.xf):
				e.data = data.duplicate(true)
				e.size = size
				e.xf = world * xf
	p.data = data.duplicate(true)
	p.size = size
	p.xf = xf


## Стоящую деталь разобрать: доски вернутся в запас.
func drop(st: String, p: Build.Piece, ph := 0) -> void:
	if p.id >= 0:
		sew.append_array(hems(s, st, p, p.xf.origin))
	if p.id >= 0:
		(out[st] as Array).append({"op": "drop", "st": st, "id": p.id, "item": p.item, "form": str(p.data.get("form", "")), "xf": world * p.xf, "size": p.size, "data": {}, "need": {}, "ph": ph, "x": p.xf.origin.x, "y": p.xf.origin.y, "z": p.xf.origin.z})
	else:
		for k: String in out:
			for e: Dictionary in (out[k] as Array).duplicate():
				if e.op == "add" and e.item == p.item and (e.xf as Transform3D).is_equal_approx(world * p.xf):
					(out[k] as Array).erase(e)
	for l: Array in [s.skins, s.decks, s.inner, s.trims, s.bulks, s.other, s.masts, more]:
		l.erase(p)


func _again() -> void:
	s.stations.clear()
	Yard._stations(s)


## Обводы задаёт первый шпангоут: киль их запоминает (как Yard.placed).
func _shape(w: float, h: float) -> void:
	var d := s.keel.data
	d.w = w
	d.h = h
	d.n = clampi(roundi(Shaped.arc(w, h, Yard.lines(s.len(), w, h, int(d.get("hull", 0))).mid if Yard.modern(s) else 2.7) / Yard.BELT), 3, 400)
	d.rise = snappedf(float(Yard.design(s, s.len() * 0.5, w, h).h), 0.01)


func _ribs() -> void:
	var L := s.len()
	if s.ribs.is_empty():
		_shape(float(o.w), float(o.h))
	var w := float(s.keel.data.w)
	var h := float(s.keel.data.h)
	var a := -L * 0.5 + (0.25 if L >= Yard.BIG or Yard.modern(s) else 0.8)
	var b := Yard.nose(s)
	var n := maxi(3, roundi((b - a) / (float(o.pitch) if o.has("pitch") and int(o.gap) == 1 else GAPS[clampi(int(o.gap), 0, 2)])))
	var order := range(n + 1)
	order.sort_custom(func(i: int, j: int) -> bool: return absf(i - n * 0.5) < absf(j - n * 0.5))
	for i: int in order:
		var x := snappedf(lerpf(a, b, float(i) / n), 0.05)
		if s.ribs.any(func(p: Build.Piece) -> bool: return absf(float(p.data.x) - x) < 0.58):
			continue
		var d := Yard.design(s, x, w, h)
		var top := snappedf(top_at(s, o, z, x), 0.01)
		var data := {"form": "rib", "keel": s.rid, "x": x, "w": d.w, "h": d.h, "m": d.m, "top": [top, top], "k": logs(o)}
		if s.ribs.is_empty():
			data.base = [w, h]
		put("ribs", "rib", Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + top * 0.5, 0)), Vector3(Shaped.RIB.x, top, float(d.w) * 2.0), data, {"log": logs(o) + (1 if top > h * 1.3 else 0)})
	_again()


## Бак и ют на уже стоящих шпангоутах: ветви наращивают или подрубают, а всё, что мешает, снимают заранее.
func _raise() -> void:
	var up := {}  # станции, где борт станет другим: ось -> этап
	var was := {}
	for p in s.ribs:
		if p.id < 0:
			continue
		var x := float(p.data.x)
		var q := zone_at(z, x)
		var st := side_of(x)
		var now := minf(float(p.data.top[0]), float(p.data.top[1]))
		var want := snappedf(top_at(s, o, z, x), 0.01)
		if q.is_empty() and (not on(o, st) or now < want + 0.1) or absf(want - now) < 0.05:
			continue
		up[x] = st
		was[x] = now
	if not up.is_empty():
		_reshape(up, was)
	# Нос подняли - за ним вытягивается форштевень: это делает Yard.placed, здесь только счёт.
	var prow := 0.0
	for p in s.ribs:
		if float(p.data.x) > s.len() * 0.22:
			prow = maxf(prow, maxf(float(p.data.top[0]), float(p.data.top[1])))
	if prow > maxf(float(s.keel.data.get("rise", 1.0)), float(s.keel.data.get("prow", 0.0))) + 0.05:
		s.keel.data.prow = snappedf(prow + 0.1, 0.01)
	_again()


func _reshape(up: Dictionary, was: Dictionary) -> void:
	var bk := Yard.beak(s)
	var nose_x := float(s.stations[bk].x) if bk >= 0 else INF
	var floor_ := {}  # мачта -> палуба под ней, пока всё по-старому
	for p in s.masts:
		if p.item == "mast" and p.data.get("step", "") != "bow":
			floor_[p] = deck(p.xf.origin.x)
	for st: String in ["aft", "fore"]:
		if up.values().has(st):
			_moved[st] = true
			_dismantle(st, up, was)
	for p: Build.Piece in s.ribs.duplicate():
		var x := float(p.data.x)
		if p.id < 0 or not up.has(x):
			continue
		var want := snappedf(top_at(s, o, z, x), 0.01)
		var d: Dictionary = p.data.duplicate(true)
		d.top = [want, want]
		rerig.ribs[p.id] = up[x]
		swap(up[x], p, d, Vector3(p.size.x, want, p.size.z), Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + want * 0.5, 0)), {"log": 1} if want > float(was[x]) else {})
	_again()
	_trim_boards(up, was)
	_new_beak(up, was, nose_x)
	_roofs(up)
	for p: Build.Piece in floor_:
		var st := side_of(p.xf.origin.x)
		if not up.values().has(st):
			continue
		var roof := float(o.decks[-1])
		for q: Dictionary in rooms(o, s.len(), true):
			if q.st == st and p.xf.origin.x > float(q.a) and p.xf.origin.x < float(q.b):
				roof = maxf(roof, float(q.roof))
		if absf(roof + Shaped.KEEL.x * 0.5 - float(floor_[p])) > 0.3:
			rerig.masts[p.id] = st
		var free := p.xf.origin.y + p.size.x * 0.5 - roof - Shaped.KEEL.x * 0.5
		if free < 2.6:
			_stop(st, p, Lang.t("мачта коротка: над новой палубой останется %s м") % G.fmt(maxf(0.0, free)))


## К какой надстройке относится это место вдоль киля.
func side_of(x: float) -> String:
	return zone_at(z, x).get("st", "aft" if x < 0.0 else "fore")


## Пушку и мачту без спроса не снимают: говорят, что мешает. Разрешили - снимают вместе со всем.
func _stop(st: String, p: Build.Piece, why_: String) -> void:
	if (o.get("yes", {}) as Dictionary).has(st):
		if p.item == "mast":
			rerig.masts[p.id] = st
		drop(st, p, -2)
		return
	(jam.get_or_add(st, []) as Array).append(why_)


func _gone(st: String, what: String) -> void:
	(redo.get_or_add(st, {}) as Dictionary)[what] = true


## Снять то, что мешает поднять или опустить борт: перила, планширь, ванты, фонари, флаг, балконы и башни на нём.
func _dismantle(st: String, up: Dictionary, was: Dictionary) -> void:
	var xs := up.keys().filter(func(x: float) -> bool: return up[x] == st)
	var lo := float(xs.min()) - 0.6
	var hi := float(xs.max()) + 0.6
	var near := func(x: float) -> bool: return x > lo and x < hi
	var brim := func(x: float) -> float:
		var best := 1e9
		var y := 0.0
		for k: float in xs:
			if absf(k - x) < best:
				best = absf(k - x)
				y = minf(float(was[k]), top_at(s, o, z, k))
		return y + Shaped.KEEL.x * 0.5
	for p: Build.Piece in s.other.duplicate():
		var x := float(p.data.x) if p.data.get("x", null) is float else p.xf.origin.x
		match str(p.data.get("form", "")):
			"cap":
				if not p.data.has("row") and not p.data.has("crest"):
					_gone(st, "cap")
					drop(st, p, -2)
			"balcony":
				if p.data.get("only", false):
					if side_of(x) == st:
						_gone(st, "rail")
						drop(st, p, -2)
				elif near.call(x) and float(p.data.y) + float(p.data.get("tall", 0.9)) > float(brim.call(x)) - Shaped.KEEL.x * 0.5 + 0.12:
					_gone(st, "gallery")
					drop(st, p, -2)
			"turret":
				if near.call(x) or near.call(x - float(p.data.r)) or near.call(x + float(p.data.r)):
					_gone(st, "tower")
					drop(st, p, -2)
			"net":
				if x > lo - 0.8 and x < hi + 0.8:
					_gone(st, "rig")
					drop(st, p, -2)
			"mech":
				if near.call(x):
					_gone(st, "mech")
					drop(st, p, -2)
			"flag":
				if st == "aft" and not p.data.get("long", false) and near.call(float(s.stations[0].x)):
					_gone(st, "rig")
					drop(st, p, -2)
	for p: Build.Piece in more.duplicate():
		if Lamps.has(p.item) and near.call(p.xf.origin.x) and p.xf.origin.y > float(brim.call(p.xf.origin.x)) - 0.7:
			_gone(st, "lamps")
			drop(st, p, -2)


## Доски у прежней кромки: верхние пояса подрезаны по ней, дальше пойдут целые. Меряют по прежней высоте борта: план считают
## заново после каждой снятой доски, и «самая верхняя» разобрала бы борт до киля.
func _trim_boards(up: Dictionary, was: Dictionary) -> void:
	var key := func(p: Build.Piece) -> int: return Yard._segment(s, (float(p.data.at[0]) + float(p.data.at[1])) * 0.5) * 2 + (1 if int(p.data.side) > 0 else 0)
	var last_x := float(s.ribs.map(func(p: Build.Piece) -> float: return float(p.data.x)).max())
	for list: Array in [s.skins, s.inner, s.trims]:
		var top := {}  # последний ряд в каждом пролёте
		for p: Build.Piece in list:
			if int(p.data.side) != 0 and p.data.form != "port":
				var k: int = key.call(p)
				top[k] = maxi(int(top.get(k, 0)), int(p.data.row))
		for p: Build.Piece in list.duplicate():
			if int(p.data.row) >= 1000:
				continue
			var back := int(p.data.side) == 0
			var i := 0 if back else Yard._segment(s, (float(p.data.at[0]) + float(p.data.at[1])) * 0.5)
			var st: String = up.get(float(s.stations[i].x), "" if back else up.get(float(s.stations[mini(i + 1, s.stations.size() - 1)].x), ""))
			if st == "" and i >= s.stations.size() - 4 and up.has(last_x):
				st = "fore"  # перед последним шпангоутом борт держит штевень, он поднялся вместе с ним
			if st == "":
				continue
			var over := false  # борт здесь подрубили: доска торчит выше кромки
			var brim := false  # доска доходила до прежней кромки
			for k: int in ([i] if back else [i, mini(i + 1, s.stations.size() - 1)]):
				var a := s.stations[k]
				if up.has(float(a.x)):
					var edge := Shaped.spot(a, int(p.data.row) + int(p.data.get("rows", 1)), s.rows()).y - Shaped.KEEL.x * 0.5
					over = over or edge > float(a.top[0]) + (0.14 if back else 0.02)
					brim = brim or edge > float(was[float(a.x)]) - 0.13
			if p.data.form == "port":
				if over and not p.data.has("pane") and more.any(func(g: Build.Piece) -> bool: return g.item == "cannon" and g.xf.origin.distance_to(p.xf.origin) < 1.6):
					_stop(st, p, Lang.t("пушка у люка, который уйдёт вместе с бортом"))
				elif over:
					drop(st, p, -1)
			elif over or not back and (p.data.get("cut", false) or brim and int(p.data.row) >= int(top[key.call(p)])):
				drop(st, p, -1)


## Передняя стена бака дугой: если бак сдвинулся - вся заново, если вырос - подрезанный верх.
func _new_beak(up: Dictionary, was: Dictionary, nose_x: float) -> void:
	if not up.values().has("fore") or nose_x == INF:
		return
	var bk := Yard.beak(s)
	var same := bk >= 0 and absf(float(s.stations[bk].x) - nose_x) < 0.05
	var top := minf(float(s.stations[bk].top[0]), float(was.get(float(s.stations[bk].x), s.stations[bk].top[0]))) if same else 0.0
	for p: Build.Piece in s.skins.duplicate():
		if int(p.data.row) >= 1000 and (not same or float(p.data.low) + (int(p.data.row) - 999) * Yard.BELT > top + 0.03):
			drop("fore", p, -1)
	for p: Build.Piece in s.other + s.decks:
		if (p.data.get("form", "") == "leaf" or p.data.has("arc")) and not same:
			drop("fore", p, -1)


## Палубы и стены надстроек, которых в новом заказе нет: их разбирают, пушки и мачты на них - только с разрешения.
func _roofs(up: Dictionary) -> void:
	var list := rooms(o, s.len(), true)
	var main := float(o.decks[-1])
	# Ярус, у которого борт сейчас меняют, меряют строже: его палуба ляжет точно на новое место.
	var strict := {}
	for x: float in up:
		var q := zone_at(z, x)
		if not q.is_empty():
			strict["%s%d" % [q.st, int(q.get("k", -1))]] = true
	var slack := func(q: Dictionary) -> float: return 0.07 if strict.has("%s%d" % [q.st, int(q.k)]) else 0.3
	var held := func(x: float, y: float) -> bool: return list.any(func(q: Dictionary) -> bool: return x > float(q.a) - 0.7 and x < float(q.b) + 0.7 and absf(float(q.roof) - y) < float(slack.call(q)))
	var lost := []  # [x0, x1, y] снятого настила
	for p: Build.Piece in s.decks.duplicate():
		var x := (float(p.data.at[0]) + float(p.data.at[1])) * 0.5
		var y := float(p.data.y)
		if y < main + 0.6 or not up.values().has(side_of(x)) or held.call(minf(x, s.len() * 0.33) if p.data.has("arc") else x, y):
			continue
		lost.append([float(p.data.at[0]), float(p.data.at[1]), y])
		drop(side_of(x), p, -1)
	for p: Build.Piece in s.bulks.duplicate():
		var x := float(p.data.x)
		var st := side_of(x)
		if float(p.data.y0) < main - 0.3 or not up.values().has(st):
			continue
		if not list.any(func(q: Dictionary) -> bool: return q.st == st and absf(float(q.low) - float(p.data.y0)) < 0.3 and absf(float(q.roof) - float(p.data.y1) - Shaped.THICK) < float(slack.call(q)) + 0.02 and x > float(q.a) - 0.1 and x < float(q.b) + 0.1 and (not _front.has(p) or absf(_edge(q) - x) < 0.1)):
			drop(st, p, -1)
	for p: Build.Piece in more.duplicate():
		var x := p.xf.origin.x
		var st := side_of(x)
		if not up.values().has(st) or p.item == "helm":
			continue
		var y := p.xf.origin.y - p.size.y * 0.5 - Shaped.KEEL.x * 0.5
		var gone := lost.any(func(e: Array) -> bool: return x > float(e[0]) - 0.1 and x < float(e[1]) + 0.1 and absf(float(e[2]) - y) < 0.35)
		if p.item == "ladder":
			var hi := y + p.size.y
			if p.data.get("part", "") == st and not list.any(func(q: Dictionary) -> bool: return q.st == st and absf(float(q.roof) - hi) < 0.3 and absf(_edge(q) - x) < 0.6):
				drop(st, p, -2)
		elif p.item == "cannon":
			var at_ := list.filter(func(q: Dictionary) -> bool: return q.st == st and absf(float(q.low) - y) < 0.35)
			var under := at_.any(func(q: Dictionary) -> bool: return x > float(q.a) and x < float(q.b) and float(q.low) > main + 0.6 and not s.decks.any(func(d: Build.Piece) -> bool: return absf(float(d.data.y) - float(q.roof)) < 0.3))
			var wall := at_.any(func(q: Dictionary) -> bool: return absf(_edge(q) - x) < 0.95)
			if gone or under or wall:
				_stop(st, p, Lang.t("пушка на палубе, которую снимут") if gone else Lang.t("пушка на месте передней стены") if wall else Lang.t("пушка окажется под крышей"))
		elif gone and not Lamps.has(p.item):
			drop(st, p, -2)


## Где стоит передняя стена этого этажа: последний шпангоут к середине судна.
func _edge(q: Dictionary) -> float:
	var best := INF
	for p in s.ribs:
		var x := float(p.data.x)
		if x >= float(q.a) and x < float(q.b) and (best == INF or (x > best) == (q.st == "aft")):
			best = x
	return best


## Приподнят ли этот пролёт: доски выше главного пояса относятся к баку или юту.
func _part(i: int) -> String:
	for k: int in [i, mini(i + 1, s.stations.size() - 1)]:
		var q := zone_at(z, float(s.stations[k].x))
		if not q.is_empty() and not q.has("prow"):
			return q.st
	return ""


## Какой доской шьют это место: у подводной части, борта, бака и юта своя.
func board(row: int, st: String, back := false) -> String:
	var part := st if st in ["fore", "aft"] else "aft" if back and row > s.rows() * 0.42 else "low" if row < s.rows() * 0.42 else "side"
	return o.clad.get(part, "plank")


## Перешить: стоящую доску снимают и на её место кладут такую же из другого дерева. Только если так и велено.
func _reclad() -> void:
	var re: Dictionary = o.get("re", {})
	for q: Array in [["skin", s.skins], ["inner", s.inner], ["deck", s.decks]]:
		if not re.has(q[0]):
			continue
		for p: Build.Piece in q[1]:
			if p.id < 0 or not p.item in BOARDS or p.data.get("form", "") == "port":
				continue
			var want := str(o.clad.get(q[0], "plank"))
			if q[0] == "skin":
				want = o.clad.fore if int(p.data.row) >= 1000 else board(int(p.data.row), stage_of(p), int(p.data.side) == 0)
			if want == p.item:
				continue
			var n := maxi(1, int(p.data.get("n", 1)))
			(out[q[0]] as Array).append({"op": "reclad", "st": q[0], "id": p.id, "item": want, "form": str(p.data.form), "xf": world * p.xf, "size": p.size, "data": {}, "need": {want: n}, "ph": 0, "x": p.xf.origin.x, "y": p.xf.origin.y, "z": p.xf.origin.z})


func _skins() -> void:
	if s.stations.size() < 2:
		return
	var rows := s.rows()
	if o.hatch != "none" and not o.hatches is String and s.ribs.size() > 4:
		pits = Hatch.openings(self)
	_ports()
	_panes()
	var gates := _doorways()
	var all: Array[Build.Piece] = s.skins
	for i in s.stations.size() - 1:
		var xa := float(s.stations[i].x)
		var xb := float(s.stations[i + 1].x)
		var part := _part(i)
		for side: float in [-1.0, 1.0]:
			# Считаем по пролётам: перебирать все доски судна ради одной слишком долго.
			var here: Array[Build.Piece] = []
			var cut := false
			for p in all:
				if int(p.data.side) == int(side) and float(p.data.at[0]) < xb and float(p.data.at[1]) > xa:
					here.append(p)
					cut = cut or p.data.form == "port"
			var n := here.size()
			s.skins = here
			for j in rows + 60:
				var st := part if part != "" and (j >= rows or (o.get("off", {}) as Dictionary).has(part)) else "skin"
				if st == "skin" and int(o.skin) > 0 and j >= int(o.skin):
					continue
				var got := false
				for x: float in [xa + 0.04, (xa + xb) * 0.5, xb - 0.04] if cut else [(xa + xb) * 0.5]:
					var r := Yard.skin_at(s, i, side, j, x)
					if not r.is_empty():
						var to := st
						if not gates.is_empty() or not sew.is_empty():
							var mx := (float(r.data.at[0]) + float(r.data.at[1])) * 0.5
							var y := Yard._bend(s, i, clampf((mx - xa) / maxf(xb - xa, 0.05), 0.0, 1.0), func(k: Dictionary) -> Vector3: return Shaped.spot(k, j + 0.5, rows)).y - Shaped.KEEL.x * 0.5
							if _within(gates, side, mx, y) != "":
								continue  # проход на балкон доской не закрывают
							var hem := _within(sew, side, mx, y)
							to = hem if hem != "" else st
						plan(to, board(j, st), r, {}, 0 if to == "skin" else 1)
						got = true
				if not got and j > rows + 2 and Yard._spare(s, i, 1 if side > 0.0 else 0, j) < 0.0:
					break
			for k in range(n, here.size()):
				all.append(here[k])
	s.skins = all
	if Yard.transom(s):
		_back_rows()
		for j in 90:
			var r := Yard._plan_transom(s, Vector3(0, j * 0.2, 0))
			if r.bad != "":
				break
			var hem_ := _within(sew, 0.0, 0.0, (r.xf as Transform3D).origin.y - Shaped.KEEL.x * 0.5)
			var st := hem_ if hem_ != "" else "aft" if int(r.data.row) >= rows and on(o, "aft") else "skin"
			if st == "skin" and int(o.skin) > 0 and int(r.data.row) >= int(o.skin):
				# Дальше только выше: остальной транец зашьют вместе с бортом.
				break
			plan(st, board(int(r.data.row), st, true), r, {}, 0 if st == "skin" else 1)


## Есть ли это место в списке проёмов [этап, сторона, x0, x1, y0, y1]. Возвращает этап.
static func _within(list: Array, side: float, x: float, y: float) -> String:
	for q: Array in list:
		if float(q[1]) == side and x > float(q[2]) and x < float(q[3]) and y > float(q[4]) and y < float(q[5]):
			return q[0]
	return ""


## Двери сквозь борт на балконы: эти места остаются открытыми.
func _doorways() -> Array:
	var out_ := []
	for p in s.other:
		if p.data.form != "balcony" or p.data.get("only", false) or p.data.get("over", false) or (p.data.get("doors", []) as Array).is_empty():
			continue
		var c := Balcony.path(s, float(p.data.y))
		for q: Dictionary in p.data.doors:
			var at := Balcony.at(c, float(q.u))
			if at.x > float(s.stations[0].x) + 0.1:
				out_.append(["gate", signf(at.z), at.x - 0.55, at.x + 0.55, float(p.data.y) - 0.15, float(p.data.y) + Balcony.DOOR.y + 0.1])
	return out_


## Окна в ряд от кормы к носу с ровным шагом: n или сколько выйдет. list - годные пролёты по порядку.
static func even(list: Array, n: int) -> Array:
	for k in range(mini(n, list.size()), 0, -1):
		for step in range(1, 5 if k > 1 else 2):
			for a: int in list:
				var row := range(k).map(func(i: int) -> int: return a + i * step)
				if row.all(func(i: int) -> bool: return list.has(i)):
					return row
	return []


## Поровну из списка мест. shun - места ряда ниже: встают вразбежку с ними, пока хватает остальных.
static func spread(list: Array, n: int, shun: Array = []) -> Array:
	n = clampi(n, 0, list.size())
	var free := list.filter(func(x: Variant) -> bool: return not shun.has(x))
	if free.size() < n:
		var rest := list.filter(func(x: Variant) -> bool: return shun.has(x))
		var more_ := n - free.size()
		for k in more_:
			free.append(rest[clampi(floori((k + 0.5) * rest.size() / more_), 0, rest.size() - 1)])
		free.sort()
		return free
	var out_ := []
	for k in n:
		out_.append(free[clampi(floori((k + 0.5) * free.size() / n), 0, free.size() - 1)])
	return out_


## Нижняя кромка пояса над килем посередине пролёта.
func _belt_y(i: int, row: float) -> float:
	return Yard._bend(s, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, row, s.rows())).y - Shaped.KEEL.x * 0.5


## Пояс, чья нижняя кромка в этом пролёте ближе всего к высоте y.
func _belt(i: int, y: float) -> int:
	var best := 1
	for j in s.rows() + 40:
		if absf(_belt_y(i, j) - y) < absf(_belt_y(i, best) - y):
			best = j
	return best


## Пояс, по которому идёт ряд люков этой палубы.
func _gun_row(y: float, x := 0.0) -> int:
	return _belt(Yard._segment(s, x), y + 0.03 + Yard.GUN_AXIS - Yard.BELT * 0.5 * port_rows())


## Во сколько поясов порт: у большого корабля он выше и шире, почти метр на метр.
func port_rows() -> int:
	return 3 if o.has("draw") else 2


## Где вода у полностью гружёного судна, м над килем: своё, балласт и полный трюм против объёма корпуса.
func waterline() -> float:
	if o.has("draw"):
		return float(o.draw) + 0.25  # балласт кладут под эту осадку, четверть метра - на груз
	var top := float(o.h)
	var vol := func(y: float) -> float:
		var sum := 0.0
		for i in s.stations.size() - 1:
			var wide := 0.0
			for k in 10:
				wide += (Shaped.breadth(s.stations[i], y * (k + 0.5) / 10.0) + Shaped.breadth(s.stations[i + 1], y * (k + 0.5) / 10.0)) * y / 10.0
			sum += wide * (float(s.stations[i + 1].x) - float(s.stations[i].x))
		return sum
	var hold := 0.0  # площадь трюма и нижних палуб: туда и ставят груз
	for i in s.stations.size() - 1:
		for d in (o.decks as Array).size():
			hold += maxf(0.0, Shaped.breadth(s.stations[i], maxf(0.3, float(o.floor)) if d == 0 else float(o.decks[d - 1])) * 2.0 - 0.6) * (float(s.stations[i + 1].x) - float(s.stations[i].x))
	var tons: float = float(vol.call(top)) * 0.2 + hold * 0.14
	var lo := 0.0
	var hi := top
	for k in 14:
		var y := (lo + hi) * 0.5
		if float(vol.call(y)) < tons:
			lo = y
		else:
			hi = y
	return lo


## Проём в борту между двумя шпангоутами: рама в несколько поясов. Доски под ним прорежет верфь.
func _hole(i: int, side: float, row: int, rows: int, wide: float) -> Dictionary:
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var gap := float(b.x) - float(a.x)
	var mid := (float(a.x) + float(b.x)) * 0.5
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	for c in 3:
		var k := (mid - wide * 0.5 + wide * c / 2.0 - float(a.x)) / gap
		var u := Yard._bend(s, i, k, func(st: Dictionary) -> Vector3: return Shaped.spot(st, row, s.rows()))
		var v := Yard._bend(s, i, k, func(st: Dictionary) -> Vector3: return Shaped.spot(st, row + rows, s.rows()))
		lo.append(Vector3(u.x, u.y, u.z * side))
		hi.append(Vector3(v.x, v.y, v.z * side))
	return _frame(Yard._ribbon(s, lo, hi, Vector3(0, -0.2, side)), {"at": [snappedf(mid - wide * 0.5, 0.01), snappedf(mid + wide * 0.5, 0.01)], "side": int(side), "row": row, "rows": rows})


static func _frame(q: Dictionary, data: Dictionary) -> Dictionary:
	var e: Array = q.data.e
	var xf: Transform3D = q.xf
	q.data.flip = (xf * Vector3(e[0], e[1], e[2])).y > (xf * Vector3(e[3], e[4], e[5])).y
	q.data.merge({"form": "port", "open": false, "n": 2, "pegs": 2})
	q.data.merge(data, true)
	return q


## Проём прорезан: доски под ним в копии укорачивают, как это сделает верфь.
func _notch(p: Build.Piece) -> void:
	for list: Array in [s.skins, s.inner]:
		for k: Build.Piece in list.duplicate():
			if k == p or k.data.form == "port" or int(k.data.side) != int(p.data.side) or int(k.data.row) < int(p.data.row) or int(k.data.row) >= int(p.data.row) + int(p.data.rows) or minf(float(k.data.at[1]), float(p.data.at[1])) - maxf(float(k.data.at[0]), float(p.data.at[0])) < 0.02:
				continue
			var ends := [[float(k.data.at[0]), float(p.data.at[0])], [float(p.data.at[1]), float(k.data.at[1])]]
			list.erase(k)
			for w: Array in ends:
				if float(w[1]) - float(w[0]) > 0.06:
					var c := _copy(k, Transform3D.IDENTITY)
					c.data.at = [w[0], w[1]]
					c.id = k.id
					list.append(c)


## Люк или окно зашивают: снимают раму, а доски на её место пойдут тем же этапом.
func _shut(st: String, p: Build.Piece) -> void:
	drop(st, p, 0)


## Где в борту останется дыра, если снять эту деталь: [[этап, сторона, x0, x1, y0, y1]...]. Доски туда кладёт тот же этап.
## Сторона 0 - корма, там счёт по рядам. o_ - середина детали в осях киля.
static func hems(y: Yard.Ship, st: String, p: Build.Piece, o_: Vector3) -> Array:
	var h := o_.y - Shaped.KEEL.x * 0.5
	match str(p.data.get("form", "")):
		"port", "skin":
			if int(p.data.row) >= 1000:
				return []
			var tall := Yard.BELT * 0.5 * int(p.data.get("rows", 1)) + 0.05
			if int(p.data.side) == 0:
				return [[st, 0.0, -1.0, 1.0, h - tall - 0.05, h + tall + 0.05]] if p.data.form == "port" or st in ["gallery", "aft", "tower"] else []
			if p.data.form == "port" or st in ["aft", "fore"]:
				return [[st, float(p.data.side), float(p.data.at[0]) - 0.1, float(p.data.at[1]) + 0.1, h - tall, h + tall]]
		"balcony":
			var out_ := []
			for d: Dictionary in p.data.get("doors", []):
				var at := Balcony.at(Balcony.path(y, float(p.data.y)), float(d.u))
				if at.x > float(y.stations[0].x) + 0.1:
					out_.append([st, signf(at.z), at.x - 0.8, at.x + 0.8, float(p.data.y) - 0.2, float(p.data.y) + 2.2])
			return out_
		"turret":
			# Доски под башней снимали целиком, до соседних шпангоутов: туда и возвращают.
			return (p.data.hole as Array).filter(func(e: Array) -> bool: return e[0] != "gate").map(func(e: Array) -> Array: return [st, float(p.data.side), float(e[1]) - float(e[3]) - 1.4, float(e[1]) + float(e[3]) + 1.4, float(e[4]) - 0.5, minf(float(e[5]), 90.0) + 0.5])
	return []


## Что занимает борт на этой высоте: руслени вант, башни, балконы и закрытые галереи. [сторона, x0, x1]
func _busy(y0: float, y1: float) -> Array:
	var out_ := []
	for q: Array in o.masts if not o.has("draw") else []:  # у большого корабля руслени выше люков
		var x := float(q[0]) * s.len() - 0.6
		for i in s.stations.size() - 1:
			if float(s.stations[i].x) <= x and float(s.stations[i + 1].x) > x:
				for e: float in [-1.0, 1.0]:
					out_.append([e, float(s.stations[i].x), float(s.stations[i + 1].x)])
	for p in s.other:
		if p.data.form == "turret" and float(p.data.y) - 1.5 < y1 and float(p.data.y) + float(p.data.v) + 0.3 > y0:
			out_.append([float(p.data.side), float(p.data.x) - float(p.data.r) - 0.2, float(p.data.x) + float(p.data.r) + 0.2])
	for q: Dictionary in o.get("towers", []):
		var w := _tower_at(q)
		if not q.get("off", false) and w.y - 1.5 < y1 and w.y + HEAD * int(q.tiers) + 0.3 > y0:
			out_.append([float(q.side), w.x - float(q.r) - 0.6, w.x + float(q.r) + 0.6])
	# За пушкой в откате должен остаться настил, а не грузовой проём.
	for k: String in pits:
		var y := float(o.decks[clampi((o.decks as Array).size() - 1 + int(k), 0, (o.decks as Array).size() - 1)])
		if y + 1.0 < y0 or y - 0.2 > y1:
			continue
		for q: Dictionary in pits[k]:
			var half := Shaped.breadth(s.stations[Yard._segment(s, (float(q.x0) + float(q.x1)) * 0.5)], y + 0.5)
			for e: float in [-1.0, 1.0]:
				if half - (float(q.z1) if e > 0.0 else -float(q.z0)) < (2.05 if s.len() > 26.0 else 1.55):
					out_.append([e, float(q.x0) - 0.2, float(q.x1) + 0.2])
	for f: Array in stern_floors(o, s.len(), true):
		var g: Dictionary = o.gal.get(f[0], {})
		if g.is_empty() or g.kind in ["none", "keep"] or int(g.sides) == 0 or float(f[1]) > y1 + 0.3 or float(f[1]) + (2.0 if g.kind == "shut" else 0.2) < y0:
			continue
		var x := _side_marks(Balcony.path(s, float(f[1])), int(g.sides))
		for e: float in [-1.0, 1.0]:
			out_.append([e, -s.len(), x])
	return out_


## Докуда вперёд дойдёт галерея, если с кормы она заходит на столько пролётов.
func _side_marks(c: Dictionary, n: int) -> float:
	var xs := []
	for u: float in c.marks:
		var q := Balcony.at(c, u)
		if q.z > 0.0 and q.x > float(s.stations[0].x) + 0.1:
			xs.append(q.x)
	xs.sort()
	return float(xs[mini(n, xs.size()) - 1]) if not xs.is_empty() and n > 0 else float(s.stations[0].x)


static func _hit(list: Array, side: float, x0: float, x1: float) -> bool:
	return list.any(func(q: Array) -> bool: return float(q[0]) == side and x1 > float(q[1]) + 0.05 and x0 < float(q[2]) - 0.05)


static func _brim_at(a: Dictionary) -> float:
	return minf(float(a.top[0]), float(a.top[1]))


## Почему в этом пролёте люка не будет. Пусто - место годится.
func _no_port(i: int, row: int, y: float, sea: float, busy: Array) -> String:
	var a := s.stations[i]
	var b := s.stations[i + 1]
	if _belt_y(i, row) < sea:
		return Lang.t("палуба у самой воды: гружёному судну зальёт люки")
	if float(b.x) - float(a.x) < 0.86:
		return Lang.t("шпангоуты стоят слишком часто")
	if absf(_belt_y(i, row) + Yard.BELT * 0.5 * port_rows() - y - 0.03 - Yard.GUN_AXIS) > 0.22 or minf(_brim_at(a), _brim_at(b)) < _belt_y(i, row + port_rows()) - 0.03:
		return Lang.t("борт над палубой низок")
	if minf(Shaped.breadth(a, y + 0.5), Shaped.breadth(b, y + 0.5)) < 1.5:
		return Lang.t("палуба узка: за откаченной пушкой не пройти")
	if _hit(busy, 1.0, float(a.x), float(b.x)) and _hit(busy, -1.0, float(a.x), float(b.x)):
		return Lang.t("место занято вантами, галереей или башней")
	return ""


## Пушечные люки: у каждой палубы своё число на борт, у бака своё. Поровну, на одном поясе, верхний ряд вразбежку с нижним, все
## выше воды у гружёного судна. Лишние зашивают, недостающие прорезают. Сколько влезет и почему не больше - в limits.
func _ports() -> void:
	if s.ribs.size() < 3:
		return
	var L := s.len()
	var small := L <= Vehicle.BOAT or Yard.boat(s.keel.data, L)
	var sea := 0.0 if small else waterline() + 0.5
	var rows := []
	var bak := rooms(o, L, true).filter(func(q: Dictionary) -> bool: return q.st == "fore")
	var hut := rooms(o, L, true).filter(func(q: Dictionary) -> bool: return q.st == "aft")
	for i in (o.decks as Array).size():
		var want := int(o.ports[i]) if i < (o.ports as Array).size() else 0
		# У короткого судна каюта тесная: с пушкой в ней к койке не пройти, и бьют только с открытой палубы.
		var from := -L if hut.is_empty() or L > 18.0 or absf(float(hut[0].low) - float(o.decks[i])) > 0.5 else float(hut[0].b) + 0.3
		rows.append({"key": "deck%d" % i, "y": float(o.decks[i]), "n": want, "on": on(o, "ports"), "st": "ports", "a": from, "b": float(bak[0].a) if not bak.is_empty() and i == (o.decks as Array).size() - 1 else L})
	for q: Dictionary in z:
		if q.st == "aft" and q.flat and storeys(o, "aft")[q.k].has("lip"):
			# Шканцы за высоким бортом: лёгкие пушки под открытым небом.
			rows.append({"key": "qd", "y": float(q.roof), "n": int(storeys(o, "aft")[q.k].get("ports", 0)), "on": on(o, "ports"), "st": "ports", "a": float(q.a), "b": float(q.b) - 0.3})
	for q: Dictionary in bak:
		rows.append({"key": "fore%d" % int(q.k), "y": float(q.low), "n": int(storeys(o, "fore")[q.k].get("ports", 0)), "on": on(o, "fore"), "st": "fore", "a": float(q.a) - 0.05, "b": float(q.b)})
	var below: Array = []
	for q: Dictionary in rows:
		if small:
			limits[q.key] = {"max": 0, "why": Lang.t("на лодку пушек не ставят")}
			continue
		var x0 := maxf(float(q.a), -L * 0.5 + 0.5)
		var x1 := minf(float(q.b), Yard.nose(s) - 0.4)
		var row := _gun_row(q.y, clampf(0.0, x0, x1) if q.st == "ports" else (x0 + x1) * 0.5)
		var busy := _busy(float(q.y), float(q.y) + 1.2)
		var got := []
		var no := {}
		var narrow := false  # пушки обоих бортов друг против друга перегородят палубу: ставят вразбежку
		for i in s.stations.size() - 1:
			var a := s.stations[i]
			var b := s.stations[i + 1]
			if float(a.x) < x0 - 0.02 or float(b.x) > x1 + 0.05 or not a.has("p") or not b.has("p"):
				continue
			var why_ := _no_port(i, row, float(q.y), sea, busy)
			if why_ != "":
				no[why_] = int(no.get(why_, 0)) + 1
				continue
			narrow = narrow or minf(Shaped.breadth(a, float(q.y) + 0.5), Shaped.breadth(b, float(q.y) + 0.5)) < 2.35
			got.append(i)
		var most := got.size() / 2 if narrow else got.size()
		var why := ""
		for k: String in no:
			if why == "" or int(no[k]) > int(no[why]):
				why = k
		var lim := {"max": most, "why": why, "narrow": narrow, "have": 0}
		limits[q.key] = lim
		var used := []
		for e: float in [-1.0, 1.0]:
			var here := s.skins.filter(func(p: Build.Piece) -> bool: return p.data.form == "port" and not p.data.has("pane") and float(p.data.side) == e and absf(p.xf.origin.y - Shaped.KEEL.x * 0.5 - float(q.y) - 0.65) < 0.5 and p.xf.origin.x > float(q.a) and p.xf.origin.x < float(q.b))
			lim.have = maxi(int(lim.have), here.size())
			if int(q.n) < 0 or not q.on or here.size() == mini(int(q.n), most):
				for p: Build.Piece in here:
					used.append(Yard._segment(s, p.xf.origin.x))
				continue
			var list := got.filter(func(i: int) -> bool: return not _hit(busy, e, float(s.stations[i].x), float(s.stations[i + 1].x)))
			if narrow:
				list = list.filter(func(i: int) -> bool: return got.find(i) % 2 == (0 if e > 0.0 else 1))
			# Окна каюты стоят там же, где пушки: люк берёт свободный пролёт, а не хватает их - окно уступает.
			var glass := s.skins.filter(func(p: Build.Piece) -> bool: return p.data.has("pane") and float(p.data.side) == e and int(p.data.row) < row + port_rows() and int(p.data.row) + int(p.data.get("rows", 3)) > row)
			var open_ := list.filter(func(i: int) -> bool: return not glass.any(func(p: Build.Piece) -> bool: return Yard._segment(s, p.xf.origin.x) == i))
			var stand := here.map(func(p: Build.Piece) -> int: return Yard._segment(s, p.xf.origin.x))
			if open_.size() < mini(int(q.n), most):
				open_ = list
			var pick := spread(open_, mini(int(q.n), most), below)
			for p: Build.Piece in glass:
				var i := Yard._segment(s, p.xf.origin.x)
				if pick.has(i) and not stand.has(i):
					_shut(q.st, p)
			for p: Build.Piece in here.duplicate():
				var i := Yard._segment(s, p.xf.origin.x)
				if pick.has(i):
					pick.erase(i)
					used.append(i)
					continue
				var gun: Build.Piece = null
				for g in more:
					if g.item == "cannon" and g.xf.origin.distance_to(p.xf.origin) < 1.9:
						gun = g
				if gun:
					_stop(q.st, gun, Lang.t("пушка у лишнего люка"))
				if gun == null or (o.get("yes", {}) as Dictionary).has(q.st):
					_shut(q.st, p)
			for i: int in pick:
				used.append(i)
				_notch(plan(q.st, "plank", _hole(i, e, row, port_rows(), minf(float(s.stations[i + 1].x) - float(s.stations[i].x) - (0.44 if o.has("draw") else 0.24), 1.0 if o.has("draw") else 0.86)), {"plank": 2}, 0 if q.st == "ports" else 1))
		below = used


# --- окна кают


## Окна юта: в борту и в корме, на каждом этаже своё число. Мимо шпангоутов, руля, дверей, балконов и башен.
func _panes() -> void:
	if s.ribs.size() < 3 or not on(o, "aft"):
		return
	var st: String = o.get("panes", "aft")
	for q: Dictionary in rooms(o, s.len(), true):
		if q.st != "aft":
			continue
		var low := float(q.low)
		var set_: Dictionary = storeys(o, "aft")[q.k]
		var lim := {"side": 0, "back": [0], "why": "", "have": 0, "have_back": 0}
		limits["aft%d" % int(q.k)] = lim
		if float(q.roof) - low < 1.75:
			lim.why = Lang.t("этаж низок для окон")
			continue
		var row := _belt(Yard._segment(s, (float(q.a) + _edge(q)) * 0.5), low + 0.80)
		var busy := _busy(low + 0.6, low + 1.7)
		var got := []
		var exits := _ways_out(str(int(q.k)), low)
		busy.append_array(exits)
		# Готовому окну мешают только башня, ванты да дверь: уже прорезанное из-за соседней галереи не зашивают.
		var gal: Dictionary = o.gal
		o.gal = {}
		var hard := _busy(low + 0.6, low + 1.7)
		o.gal = gal
		hard.append_array(exits)
		for i in s.stations.size() - 1:
			var a := s.stations[i]
			var b := s.stations[i + 1]
			if float(b.x) > _edge(q) + 0.05 or not a.has("p") or not b.has("p") or float(b.x) - float(a.x) < 0.80 or _belt_y(i, row) < low + 0.45 or _belt_y(i, row + 3) > minf(minf(_brim_at(a), _brim_at(b)), float(q.roof) - 0.08) + 0.04:
				continue
			got.append(i)
		# Борта зеркальны: окно ставят там, где ему есть место с обеих сторон.
		for e: float in [-1.0, 1.0]:
			got = got.filter(func(i: int) -> bool: return not _hit(busy, e, float(s.stations[i].x), float(s.stations[i + 1].x)) and not s.skins.any(func(p: Build.Piece) -> bool: return p.data.form == "port" and not p.data.has("pane") and float(p.data.side) == e and int(p.data.row) < row + 3 and int(p.data.row) + int(p.data.get("rows", 2)) > row and Yard._segment(s, p.xf.origin.x) == i))
		lim.side = got.size()
		for e: float in [-1.0, 1.0]:
			var here := s.skins.filter(func(p: Build.Piece) -> bool: return p.data.has("pane") and float(p.data.side) == e and p.xf.origin.y - Shaped.KEEL.x * 0.5 > low and p.xf.origin.y - Shaped.KEEL.x * 0.5 < float(q.roof))
			lim.have = maxi(int(lim.have), here.size())
			var n := int(set_.get("side", 0))
			var stay := here.map(func(p: Build.Piece) -> int: return Yard._segment(s, p.xf.origin.x)).filter(func(i: int) -> bool: return not _hit(hard, e, float(s.stations[i].x), float(s.stations[i + 1].x)))
			stay.sort()
			stay = stay.filter(func(i: int) -> bool: return not s.skins.any(func(p: Build.Piece) -> bool: return p.data.form == "port" and not p.data.has("pane") and float(p.data.side) == e and int(p.data.row) < row + 3 and int(p.data.row) + int(p.data.get("rows", 2)) > row and Yard._segment(s, p.xf.origin.x) == i))
			var fit_ := got.duplicate()
			fit_.append_array(stay.filter(func(i: int) -> bool: return not got.has(i)))
			fit_.sort()
			var cap := even(fit_, fit_.size()).size()
			lim.side = maxi(int(lim.side), cap)
			# Стоят, сколько велено или сколько влезает, - не трогаем, даже если шаг у них свой: судно строили раньше.
			if n < 0 or stay.size() == here.size() and (stay.size() == n or n > cap and stay.size() >= cap):
				continue
			var pick := even(fit_, n)
			for p: Build.Piece in here.duplicate():
				var i := Yard._segment(s, p.xf.origin.x)
				if pick.has(i):
					pick.erase(i)
				else:
					_shut(st, p)
			for i: int in pick:
				var r := _hole(i, e, row, 3, minf(float(s.stations[i + 1].x) - float(s.stations[i].x) - 0.28, 0.78))
				r.data.pane = true
				# Борт здесь зашивают после снятого балкона или башни: и окно вернёт тот же этап.
				var hem_ := _within(sew, e, (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5, _belt_y(i, row + 1.5))
				_notch(plan(hem_ if hem_ != "" else st, "plank", r, {"plank": 3}, 1))
		_back(q, set_, lim, st)


## Пролёты борта, где у открытого балкона этого этажа дверь или будет дверь: [сторона, x0, x1]. Окна встают дальше к носу.
func _ways_out(key: String, y: float) -> Array:
	var g: Dictionary = o.gal.get(key, {})
	if g.is_empty() or g.kind != "open" or (o.get("off", {}) as Dictionary).has("gallery") or (o.none as Array).has("gallery") or not Yard.transom(s):
		return []
	var doors := []
	var hung := s.other.filter(func(p: Build.Piece) -> bool: return p.data.form == "balcony" and not p.data.get("only", false) and not p.data.get("over", false) and absf(float(p.data.y) - y) < 0.4 and p.xf.origin.x < 0.0)
	if not hung.is_empty():
		var c := Balcony.path(s, float(hung[0].data.y))
		doors = (hung[0].data.get("doors", []) as Array).map(func(d: Dictionary) -> Vector3: return Balcony.at(c, float(d.u)))
	else:
		# Дверь выбирает место первой, будто окон ещё нет.
		var was := s.skins
		var bare: Array[Build.Piece] = []
		bare.append_array(was.filter(func(p: Build.Piece) -> bool: return not p.data.has("pane")))
		s.skins = bare
		doors = _exits(g, y)
		s.skins = was
	return doors.filter(func(p: Vector3) -> bool: return p.x > float(s.stations[0].x) + 0.1).map(func(p: Vector3) -> Array: return [signf(p.z), p.x - 0.5, p.x + 0.5])


## Окна в самой корме: парами по сторонам от старнпоста.
func _back(q: Dictionary, set_: Dictionary, lim: Dictionary, st: String) -> void:
	if not Yard.transom(s):
		return
	var a := s.stations[0]
	var low := float(q.low)
	var rows := s.rows()
	var row := 1
	for j in rows + 60:
		if absf(Shaped.spot(a, j, rows).y - Shaped.KEEL.x * 0.5 - low - 0.80) < absf(Shaped.spot(a, row, rows).y - Shaped.KEEL.x * 0.5 - low - 0.80):
			row = j
	if Shaped.spot(a, row + 3, rows).y - Shaped.KEEL.x * 0.5 > minf(_brim_at(a), float(q.roof)) - 0.05:
		return
	var here := s.skins.filter(func(p: Build.Piece) -> bool: return p.data.has("pane") and int(p.data.side) == 0 and p.xf.origin.y - Shaped.KEEL.x * 0.5 > low and p.xf.origin.y - Shaped.KEEL.x * 0.5 < float(q.roof))
	var g: Dictionary = o.gal.get(str(int(q.k)), {})
	if g.get("kind", "") == "shut" or s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "balcony" and p.data.has("walls") and absf(float(p.data.y) - low) < 0.4):
		lim.why = Lang.t("в корме этого этажа закрытая галерея: окна у неё свои")
		return
	var wide := Shaped.spot(a, row, rows).z + 0.05
	var half := minf(Shaped.spot(a, row, rows).z, Shaped.spot(a, row + 3, rows).z) - 0.34
	var post := Shaped.spot(a, row, rows).y - Shaped.KEEL.x * 0.5 < float(s.keel.data.get("rise", 1.0)) + 0.15
	# Двери на балкон прорубят тут же: окна их обходят.
	var doors := []
	if g.get("kind", "") == "open":
		for u: Vector3 in _exits(g, low):
			if u.x < float(a.x) + 0.1:
				doors.append(u.z)
	for p in s.other:
		if p.data.form == "balcony" and absf(float(p.data.y) - low) < 0.4:
			for d: Dictionary in p.data.get("doors", []):
				var v := Balcony.at(Balcony.path(s, float(p.data.y)), float(d.u))
				if v.x < float(a.x) + 0.1:
					doors.append(v.z)
	var free := func(z_: float) -> bool: return absf(z_) < half - 0.31 + 0.001 and not doors.any(func(d: float) -> bool: return absf(d - z_) < 0.86) and (not post or absf(z_) > 0.44)
	var fits := func(n: int) -> Array:
		var out_ := []
		if n % 2 == 1:
			if not free.call(0.0):
				return []
			out_.append(0.0)
		var from := 0.86 if n % 2 == 1 else 0.44
		var last := from - 0.86
		for k in n / 2:
			var want := lerpf(from, half - 0.31, (k + 0.5) / (n / 2))
			var best := -1.0
			var z_ := maxf(from, last + 0.86)
			while z_ < half - 0.30:
				if free.call(z_) and free.call(-z_) and (best < 0.0 or absf(z_ - want) < absf(best - want)):
					best = z_
				z_ += 0.05
			if best < 0.0:
				return []
			last = best
			out_.append_array([best, -best])
		return out_
	for n in range(1, 9):
		if not (fits.call(n) as Array).is_empty():
			(lim.back as Array).append(n)
	lim.have_back = here.size()
	var n := int(set_.get("back", 0))
	# Сплошной ряд: окна выше обычных, шаг ровный, дверь на балкон стоит в том же ряду.
	var low_row := row
	while low_row > 1 and Shaped.spot(a, low_row, rows).y - Shaped.KEEL.x * 0.5 > low + 0.62:
		low_row -= 1
	var line := []
	if Shaped.spot(a, low_row + TALL, rows).y - Shaped.KEEL.x * 0.5 < minf(_brim_at(a), float(q.roof)) - 0.16:
		line = stern_row(minf(Shaped.spot(a, low_row, rows).z, Shaped.spot(a, low_row + TALL, rows).z), doors, post, g.get("glass", false))
	if line.size() > 1:
		(lim.back as Array).append(ROW)
	var tall := 3
	if n == ROW and line.size() > 1:
		tall = TALL
		row = low_row
		wide = Shaped.spot(a, row, rows).z + 0.05
		n = line.size()
		if have_row(here, line, wide):
			lim.have_back = ROW
			return
	else:
		line = []
	if n < 0:
		return
	while n > 0 and not n in lim.back:
		n -= 1
	if here.size() == n and line.is_empty():
		return
	# Доски кормы кто-то уже резал под проём галереи или двери: туда окон не лепят.
	for p in s.skins:
		if int(p.data.side) == 0 and p.data.form == "skin" and int(p.data.row) >= row and int(p.data.row) < row + tall and not p.data.has("z") and p.size.x < wide * 1.7:
			lim.back = [0]
			lim.why = Lang.t("доски кормы уже прорезаны под другое")
			return
	for p: Build.Piece in here:
		drop(st, p, 0)
	var hem_ := _within(sew, 0.0, 0.0, Shaped.spot(a, row + 1.5, rows).y - Shaped.KEEL.x * 0.5)
	if hem_ != "":
		st = hem_
	for z_: float in (fits.call(n) as Array if line.is_empty() else line):
		var c := z_ / wide
		var w := 0.31 / wide
		plan(st, "plank", _frame(_stern_board(row, row + tall, c - w, c + w), {"at": [-1e5, 1e5], "side": 0, "row": row, "rows": tall, "pane": true, "z": [snappedf(c - w, 0.001), snappedf(c + w, 0.001)]}), {"plank": 3}, 1)


## Места окон сплошного ряда на корме с полушириной half: ровный шаг, посередине дверь или старнпост, края одинаковы.
static func stern_row(half: float, doors: Array, post: bool, glass := false) -> Array:
	const STEP := 0.82
	var out_ := []
	var from := 0.0
	if doors.any(func(z_: float) -> bool: return absf(z_) < 0.15):
		from = (Jamb.PAIR * 0.5 if glass and half * 2.0 > Jamb.PAIR + 1.0 else Jamb.WIDE * 0.5) + 0.14 + 0.36
	elif post:
		from = 0.46
	var last := half - 0.36
	if from == 0.0 and last > 0.0:
		var n := floori(last * 2.0 / STEP) + 1
		for k in n:
			out_.append((k - (n - 1) * 0.5) * minf(STEP * 1.12, last * 2.0 / maxi(1, n - 1)))
	elif last >= from:
		var n := floori((last - from) / STEP) + 1
		var step := minf(STEP * 1.12, (last - from) / maxi(1, n - 1))
		for k in n:
			out_.append_array([from + k * step, -from - k * step])
	out_ = out_.filter(func(z_: float) -> bool: return not doors.any(func(d: float) -> bool: return absf(d - z_) < (0.86 if absf(d) > 0.15 else from - 0.02)))
	out_.sort()
	return out_.map(func(z_: float) -> float: return snappedf(z_, 0.001))


## Стоит ли уже ровно такой ряд.
static func have_row(here: Array, line: Array, wide: float) -> bool:
	return here.size() == line.size() and line.all(func(z_: float) -> bool: return here.any(func(p: Build.Piece) -> bool: return p.data.has("z") and int(p.data.get("rows", 3)) == TALL and absf((float(p.data.z[0]) + float(p.data.z[1])) * 0.5 * wide - z_) < 0.06))


## Кусок кормовой доски от пояса j0 до j1. from, to - долями полуширины, от -1 до 1.
func _stern_board(j0: int, j1: int, from: float, to: float) -> Dictionary:
	var a := s.stations[0]
	var p := Shaped.spot(a, j0, s.rows())
	var q := Shaped.spot(a, j1, s.rows())
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	for c in 5:
		var k := lerpf(from, to, c / 4.0)
		lo.append(Vector3(p.x - Shaped.RIB.x * 0.5, p.y, (p.z + 0.05) * k))
		hi.append(Vector3(q.x - Shaped.RIB.x * 0.5, q.y, (q.z + 0.05) * k))
	return Yard._ribbon(s, lo, hi, Vector3(-1, 0, 0))


## Доски кормы вокруг окон: ряд с окном идёт кусками, без окна - целой доской.
func _back_rows() -> void:
	var panes := s.skins.filter(func(p: Build.Piece) -> bool: return p.data.has("pane") and int(p.data.side) == 0)
	var rows := {}
	for p: Build.Piece in s.skins:
		if int(p.data.side) == 0 and p.data.has("z"):
			for j in int(p.data.get("rows", 1)):
				rows[int(p.data.row) + j] = true
	var st: String = o.get("panes", "aft")
	for j: int in rows:
		var want := []
		var from := -1.0
		var holes_ := panes.filter(func(p: Build.Piece) -> bool: return int(p.data.row) <= j and j < int(p.data.row) + int(p.data.get("rows", 3))).map(func(p: Build.Piece) -> Array: return p.data.z)
		holes_.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		for q: Array in holes_:
			want.append([from, float(q[0])])
			from = float(q[1])
		want.append([from, 1.0])
		var had := s.skins.filter(func(p: Build.Piece) -> bool: return int(p.data.side) == 0 and p.data.form == "skin" and int(p.data.row) == j)
		var same := func(q: Array) -> bool: return had.any(func(p: Build.Piece) -> bool:
			var v: Array = p.data.get("z", [-1.0, 1.0])
			return absf(float(v[0]) - float(q[0])) < 0.02 and absf(float(v[1]) - float(q[1])) < 0.02)
		if had.size() == want.size() and want.all(same):
			continue
		var hem_ := _within(sew, 0.0, 0.0, Shaped.spot(s.stations[0], j + 0.5, s.rows()).y - Shaped.KEEL.x * 0.5)
		if hem_ != "":
			st = hem_
		for p: Build.Piece in had:
			drop(st, p, 0)
		for q: Array in want:
			var r := _stern_board(j, j + 1, q[0], q[1])
			r.data.merge({"form": "skin", "at": [-1e5, 1e5], "side": 0, "row": j}, true)
			if want.size() > 1:
				r.data.z = [snappedf(float(q[0]), 0.001), snappedf(float(q[1]), 0.001)]
			plan(st, board(j, "aft", true), r, {}, 1)


## Где на балконе этой кормы будут двери, в осях киля.
func _exits(g: Dictionary, y: float) -> Array:
	var c := Balcony.path(s, y)
	# Дверь выбирает место первой, будто окон ещё нет: иначе она прыгала бы вслед за ними, а они за ней.
	var was := s.skins
	var bare: Array[Build.Piece] = []
	bare.append_array(was.filter(func(p: Build.Piece) -> bool: return not p.data.has("pane")))
	s.skins = bare
	# Палубу юта стелют позже окон, а без неё двери места нет: прикидываем настил у кормы, иначе окна ставили бы и снимали без конца.
	var laid := s.decks
	if not laid.any(func(p: Build.Piece) -> bool: return absf(float(p.data.y) - y) < 0.3 and p.xf.origin.x < float(s.stations[0].x) + 3.0):
		var soon: Array[Build.Piece] = []
		soon.append_array(laid)
		s.decks = soon
		var m := Yard.strips(s)
		for i in mini(5, s.stations.size() - 1):
			for j in m:
				var b := Yard.deck_at(s, i, y, j, m, (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5)
				if b.has("data"):
					soon.append(Shipwright._piece("plank", b.xf, b.size, b.data))
	var r := Balcony._plain(s, c, y, 0.8, int(g.n), str(g.where), _stern_part(c), {"side": int(g.sides), "style": int(g.style), "glass": g.get("glass", false)})
	s.skins = was
	s.decks = laid
	return (r.data.doors as Array).map(func(d: Dictionary) -> Vector3: return Balcony.at(c, float(d.u))) if r.has("data") else []


## Отрезок пути вдоль самой кормы, без бортов.
func _stern_part(c: Dictionary) -> Vector2:
	var out_ := Vector2(c.u[-1], 0.0)
	for k in (c.p as PackedVector3Array).size():
		if c.p[k].x < float(s.stations[0].x) + 0.05:
			out_ = Vector2(minf(out_.x, c.u[k]), maxf(out_.y, c.u[k]))
	return out_


## Пол ли это трюма, а не палуба.
func is_floor(y: float) -> bool:
	return float(o.floor) > 0.0 and absf(y - float(o.floor)) < 0.25


## Камни под полом трюма: сколько положено по размеру судна, груда за грудой вдоль киля.
func _ballast() -> void:
	if s.ribs.size() < 5:
		return
	var low := float(o.floor) if float(o.floor) > 0.0 else minf(0.55, float(o.decks[0]) - 0.1)
	for q: Dictionary in Shipwright.stones(s, low):
		plan("ballast", "stone", q, {"stone": int(q.cost)})


## Где у этой палубы люк: между двумя шпангоутами у середины, на каждой палубе со сдвигом. -1 - нет.
func hatch_x(di: int) -> int:
	if o.hatch == "none" or s.len() < 8.5:
		return -1
	if _holes.has(di):
		return _holes[di]
	var known: Array = o.get("holes", [])
	if di < known.size() and float(known[di]) < 1e8:
		_holes[di] = Yard._segment(s, float(known[di]))
		return _holes[di]
	# Палубу уже стелили и оставили люк сами: он и остаётся.
	var m := Yard.strips(s)
	for i in s.stations.size() - 1:
		var side := 0
		var mid := 0
		for p in s.decks:
			if absf(float(p.data.y) - float(o.decks[di])) < 0.3 and float(p.data.at[0]) < float(s.stations[i + 1].x) - 0.05 and float(p.data.at[1]) > float(s.stations[i].x) + 0.05 and int(p.data.strip) >= 0:
				if absi(int(p.data.strip) * 2 - m + 1) <= 1 + m % 2:
					mid += 1
				else:
					side += 1
		if side > 1 and mid == 0 and s.stations[i].has("p") and s.stations[i + 1].has("p"):
			_holes[di] = i
			return i
	var want := s.len() * (0.12 - 0.22 * (di % 2))
	var best := -1
	for i in s.stations.size() - 1:
		if not s.stations[i].has("p") or not s.stations[i + 1].has("p"):
			continue
		var x := (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5
		if best < 0 or absf(x - want) < absf((float(s.stations[best].x) + float(s.stations[best + 1].x)) * 0.5 - want):
			best = i
	_holes[di] = best
	return best


var _holes: Dictionary = {}


## Места люков по палубам: заказ их помнит, чтобы недостеленная палуба не приняла за люк чужую дыру.
func holes() -> Array:
	var out_ := []
	for i in (o.decks as Array).size():
		var k := int(_holes.get(i, -1))
		out_.append((float(s.stations[k].x) + float(s.stations[k + 1].x)) * 0.5 if k >= 0 and k + 1 < s.stations.size() else 1e9)
	return out_ if s.stations.size() > 4 else []


func _decks() -> void:
	if s.stations.size() < 2:
		return
	_ballast()
	var m := Yard.strips(s)
	var all: Array = []
	if float(o.floor) > 0.0:
		all.append([float(o.floor), -1, "hold"])
	for i in (o.decks as Array).size():
		all.append([float(o.decks[i]), i, "deck"])
	for q: Dictionary in z:
		if float(q.roof) > 0.0:
			var y := float(q.roof)
			for w: Array in all:
				if absf(float(w[0]) - y) < 0.3:
					y = float(w[0])
			if not all.any(func(w: Array) -> bool: return w[0] == y):
				all.append([y, 99, q.st])
	var was := levels(s)
	for w: Array in all:
		var y := float(w[0])
		for k: float in was:
			if absf(k - y) < 0.3:
				y = k
		w[0] = y
		var kept: bool = o.hatches is String  # палубы игрока: его проёмы не трогают
		var gap := hatch_x(int(w[1])) if w[2] == "deck" and kept else -1
		var pit: Array = pits.get(Hatch.key(o, int(w[1])), []) if w[2] == "deck" and not kept else []
		var floor_: Array[Build.Piece] = s.decks
		for i in s.stations.size() - 1:
			var here: Array[Build.Piece] = []
			for p in floor_:
				if absf(float(p.data.y) - y) < 0.2 and float(p.data.at[0]) < float(s.stations[i + 1].x) - 0.03 and float(p.data.at[1]) > float(s.stations[i].x) + 0.03:
					here.append(p)
			var n := here.size()
			s.decks = here
			var x := (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5
			var q := zone_at(z, x)
			for j in m:
				if i == gap and absi(j * 2 - m + 1) <= 1 + m % 2 or w[2] == "hold" and i == Yard._segment(s, s.len() * Shipwright.SUMP) and j == m / 2:
					continue
				if pit.any(func(h: Dictionary) -> bool: return float(h.x1) > float(s.stations[i].x) and float(h.x0) < float(s.stations[i + 1].x)):
					_cell(i, j, m, y, pit, here)
					continue
				# Палуба юта над главной относится к юту, продолжение главной под ним - к палубам.
				plan(w[2] if w[2] in ["deck", "hold"] else q.get("st", w[2]), o.clad.deck, Yard.deck_at(s, i, y, j, m, x), {}, 0 if w[2] in ["deck", "hold"] else 2)
			for k in range(n, here.size()):
				floor_.append(here[k])
		s.decks = floor_
		if gap >= 0:
			_hatch(gap, y, m)
	if not o.hatches is String:
		_hatchways()
	if float(o.floor) > 0.0 and not s.other.any(func(p: Build.Piece) -> bool: return p.data.has("sump")):
		var net := Shipwright.sump(s, float(o.floor))
		if net.has("data"):
			plan("hold", "hatchnet", net, cost("hatchnet"), 1)


## Доски одной полосы одного пролёта вокруг проёмов. Лишнее в готовой палубе снимают, недостающее кладут.
func _cell(i: int, j: int, m: int, y: float, pit: Array, here: Array[Build.Piece]) -> void:
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var xa := float(a.x)
	var xb := float(b.x)
	if y > minf(_brim_at(a), _brim_at(b)) + 0.12:
		return
	var want := Hatch.around(pit, xa, xb, Hatch.edge(s, i, j, m, y))
	var had := here.filter(func(p: Build.Piece) -> bool: return int(p.data.strip) == j)
	var fresh := had.is_empty()
	for p: Build.Piece in had:
		var v: Array = p.data.get("zz", [-1e6, 1e6])
		var fits := want.filter(func(c: Array) -> bool: return absf(float(c[0]) - float(p.data.at[0])) < 0.04 and absf(float(c[1]) - float(p.data.at[1])) < 0.04 and absf(maxf(float(c[2]), -1e6) - float(v[0])) < 0.04 and absf(minf(float(c[3]), 1e6) - float(v[1])) < 0.04)
		if not fits.is_empty():
			want.erase(fits[0])
		elif on(o, "hatch"):
			drop("hatch", p)
			here.erase(p)
		else:
			return  # палуба настелена сплошь, а люков ещё не приказывали
	for c: Array in want:
		if float(c[1]) - float(c[0]) < 0.08:
			continue  # щепку у самого проёма не кладут
		plan("deck" if fresh else "hatch", o.clad.deck, Hatch.board(s, i, j, m, y, c), {}, 0 if fresh else 1)


## Палуба сверху для схемы на странице: {hull - контур (x, z), masts, holes, gaps, walls}. Нос справа.
func view(di: int) -> Dictionary:
	var y := float(o.decks[di])
	var right := PackedVector2Array()
	var left := PackedVector2Array()
	for st in s.stations:
		if st.has("p") or float(st.x) < Yard.nose(s) + 0.9:
			var w := Shaped.breadth(st, y)
			right.append(Vector2(float(st.x), w))
			left.append(Vector2(float(st.x), -w))
	left.reverse()
	right.append(Vector2(s.len() * 0.5, 0.0))
	var k := Hatch.key(o, di)
	var walls := []
	if k == "0":
		for q: Dictionary in rooms(o, s.len()):
			if int(q.k) == 0:
				walls.append(_edge(q))
	return {"hull": right + left, "masts": (o.masts as Array).map(func(q: Array) -> float: return mast_x(float(q[0]) * s.len())) if not "masts" in o.none or on(o, "masts") else [], "holes": pits.get(k, []), "gaps": hatchways.get(k, []), "walls": walls}


## Комингсы, крышки, решётки и лестницы в проёмах. Что стоит не там, где велено, снимают.
func _hatchways() -> void:
	var want := []  # [что, план]
	for k: String in pits:
		var di: int = (o.decks as Array).size() - 1 + int(k)
		var y := float(o.decks[di])
		var low := float(o.decks[di - 1]) if di > 0 else maxf(0.12, float(o.floor))
		if not s.decks.any(func(p: Build.Piece) -> bool: return absf(float(p.data.y) - y) < 0.2):
			continue
		for q: Dictionary in pits[k]:
			if q.crew:
				want.append(["plank", Hatch.coaming(s, q, y)])
				want.append(["ladder", Hatch.ladder(s, q, y, low)])
			else:
				want.append(["plank", Hatch.coaming(s, q, y)])
				if k == "0":
					want.append(["hatchnet", Hatch.grating(s, q, y)])
	var list := s.other.filter(func(p: Build.Piece) -> bool: return p.data.form in ["coam", "grate"] and not p.data.has("sump")) + more.filter(func(p: Build.Piece) -> bool: return p.item == "ladder" and p.data.get("part", "") == "hatch")
	for p: Build.Piece in list:
		var fits := want.filter(func(e: Array) -> bool: return str((e[1].data as Dictionary).get("form", "")) == str(p.data.get("form", "")) and (e[1].xf as Transform3D).origin.distance_to(p.xf.origin) < 0.20 and (e[1].size as Vector3).distance_to(p.size) < 0.12)
		if fits.is_empty():
			if on(o, "hatch"):
				drop("hatch", p)
		else:
			want.erase(fits[0])
	for e: Array in want:
		var need := {"plank": 3} if e[0] == "plank" else cost("hatchnet") if e[0] == "hatchnet" else {"stick": maxi(4, ceili(float(e[1].size.y) * 4.0)), "rope": 1}
		if e[0] == "plank":
			e[1].data.n = 3
			e[1].data.nail = true
		plan("hatch", e[0], e[1], need, 2)


## Люк: прорубить, если настелили сплошь, и поставить трап или накрыть сеткой.
func _hatch(i: int, y: float, m: int) -> void:
	var xa := float(s.stations[i].x)
	var xb := float(s.stations[i + 1].x)
	for p: Build.Piece in s.decks.duplicate():
		if absf(float(p.data.y) - y) < 0.1 and float(p.data.at[0]) < xb - 0.05 and float(p.data.at[1]) > xa + 0.05 and int(p.data.strip) >= 0 and absi(int(p.data.strip) * 2 - m + 1) <= 1 + m % 2:
			drop("hatch", p)
	if o.hatch == "net":
		var r := Yard.plan_grate(s, Vector3((xa + xb) * 0.5, Shaped.KEEL.x * 0.5 + y, 0))
		plan("hatch", "hatchnet", r, cost("hatchnet"), 1)
		return
	var low := maxf(0.12, float(o.floor))
	for p in s.decks:
		if float(p.data.y) < y - 0.9 and float(p.data.at[0]) < xa + 0.4 and float(p.data.at[1]) > xa + 0.1:
			low = maxf(low, float(p.data.y))
	var tall := y - low
	var at := Vector3(xa + 0.20, Shaped.KEEL.x * 0.5 + low + tall * 0.5, 0)
	if tall < 0.7 or more.any(func(p: Build.Piece) -> bool: return p.item == "ladder" and p.xf.origin.distance_to(at) < 0.8):
		return
	put("hatch", "ladder", Transform3D(Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT), at), Vector3(0.56, tall, 0.08), {"nail": true, "of": s.rid}, {"stick": maxi(4, ceili(tall * 4.0)), "rope": maxi(1, ceili(tall * 0.6))}, 1)


## Стены: передняя стена бака дугой с дверью, поперечные стены бака и юта, переборки трюма.
func _walls() -> void:
	if s.stations.size() < 2:
		return
	var bk := Yard.beak(s)
	if bk >= 0 and on(o, "fore"):
		var low := Yard.beak_low(s, bk)
		for k in 80:
			var q := Yard._plan_beak(s, bk, Vector3(0, low + 0.2, 1.0 if k % 2 else -1.0), true, true)
			if q.get("bad", "") != "" or plan("fore", "plank", q, {}, 3) == null:
				break
		for n in 2:
			var d := Yard._beak_leaf(s, bk)
			if d.is_empty():
				break
			plan("fore", "plank", d, {"plank": 3}, 4)
		for q: Dictionary in z:
			if q.st == "fore" and float(q.roof) > 0.0:
				var r := Yard._beak_deck(s, bk, float(q.roof))
				if not r.is_empty():
					plan("fore", "plank", r, {}, 4)
	for q: Dictionary in rooms(o, s.len(), true):
		_face(q)
	if on(o, "bulk"):
		var n := int(o.bulk)
		for i in n:
			var x := s.len() * ((i + 1.0) / (n + 1.0) - 0.5) * 0.9
			var best: Build.Piece = null
			for p in s.ribs:
				if not s.masts.any(func(k: Build.Piece) -> bool: return k.item == "mast" and absf(k.xf.origin.x - float(p.data.x)) < 0.2) and (best == null or absf(float(p.data.x) - x) < absf(float(best.data.x) - x)):
					best = p
			if best and (o.decks as Array).size() > 0:
				_bulk("bulk", float(best.data.x), 0.0, true)


## Стена там, где надстройка обрывается к середине судна: входы, сколько и с какой стороны велено, и трап на её палубу.
func _face(q: Dictionary) -> void:
	var x := _edge(q)
	if x == INF:
		return
	var set_: Dictionary = storeys(o, q.st)[q.k]
	var low := _floor(x, float(q.roof) - 1.2)
	var plan_ := doors_of(q, set_, low)
	limits["%s%d" % [q.st, int(q.k)]] = (limits.get("%s%d" % [q.st, int(q.k)], {}) as Dictionary).merged({"sides": plan_.sides, "three": plan_.three, "wide": plan_.wide})
	var had: Build.Piece = null
	for p in s.bulks:
		if absf(float(p.data.x) - x) < 0.1 and absf(float(p.data.y0) - low) < 0.5:
			had = p
	if had == null:
		_bulk(q.st, x, low, int(set_.doors) != 0, 3, plan_.doors, plan_.twin)
	elif int(set_.doors) >= 0:
		var now: Array = had.data.get("doors", [0.0]) if had.data.get("door", false) else []
		var want: Array = plan_.doors
		if had.data.has("twin") != plan_.twin or now.size() != want.size() or range(now.size()).any(func(i: int) -> bool: return absf(float(now[i]) - float(want[i])) > 0.05):
			var d: Dictionary = had.data.duplicate(true)
			d.door = not want.is_empty()
			d.open = false
			d.erase("ajar")
			d.doors = want
			d.erase("twin")
			if plan_.twin:
				d.twin = true
			swap(o.get("doors_by", q.st), had, d, had.size, had.xf, {"plank": 2 * maxi(1, absi(now.size() - want.size()))}, 3)
	_stairs(q, x, low, plan_.stairs)


## Лестницы на крышу яруса: наклонные, по бокам передней стены, между ними - дверь.
func _stairs(q: Dictionary, x: float, low: float, spots: Array) -> void:
	var tall := float(q.roof) - low
	if tall < 1.0 or int(o.poop.stairs) < 0:
		return
	var front := 1.0 if q.st == "aft" else -1.0
	var head := Vector3(x + (Shaped.RIB.x * 0.5 + 0.13 if front > 0.0 else -Shaped.RIB.x * 0.5 - 0.09), float(q.roof) + 0.10, 0.0)
	var foot := Vector3(head.x + front * clampf(tall * 0.32, 0.4, 0.95), low - 0.05, 0.0)  # чуть утоплена в настил: крепко держится за него
	var up := (head - foot).normalized()
	var had := more.filter(func(p: Build.Piece) -> bool: return p.item == "ladder" and p.data.get("part", "") == q.st and absf(p.xf.origin.x - (head.x + foot.x) * 0.5) < 0.7 and absf(p.xf.origin.y - Shaped.KEEL.x * 0.5 - (head.y + foot.y) * 0.5) < 0.8)
	for z_: float in spots:
		var here := had.filter(func(p: Build.Piece) -> bool: return absf(p.xf.origin.z - z_) < 0.25)
		if not here.is_empty():
			had.erase(here[0])
			continue
		var len := head.distance_to(foot)
		put(q.st, "ladder", Transform3D(Basis(Vector3.FORWARD, up, Vector3.FORWARD.cross(up)), (head + foot) * 0.5 + Vector3(0, Shaped.KEEL.x * 0.5, z_)), Vector3(0.62, len, 0.10), {"nail": true, "of": s.rid, "part": q.st, "form": "steps", "rails": true, "tilt": snappedf(atan2(foot.x - head.x, head.y - foot.y), 0.001)}, {"stick": maxi(4, ceili(tall * 4.0)), "rope": maxi(1, ceili(tall * 0.6))}, 4)
	for p: Build.Piece in had:
		drop(q.st, p, -1)  # двери переехали, и лестница на прежнем месте мешает


## Мачты судна по оси киля: и стоящие, и те, что ещё поставят. Стены, двери и мебель собирают раньше мачт, и пока мачта была только в
## чертеже, дверь каюты вставала прямо перед ней.
func mast_xs() -> Array[float]:
	var out_: Array[float] = []
	for p in s.masts:
		if p.item == "mast" and p.data.get("step", "") != "bow":
			out_.append(p.xf.origin.x)
	if s.ribs.size() > 2 and not (o.none as Array).has("masts"):
		for q: Array in o.masts:
			var x := mast_x(float(q[0]) * s.len())
			if not out_.any(func(m: float) -> bool: return absf(m - x) < 1.2):
				out_.append(x)
	return out_


## Где в передней стене двери и лестницы наверх: {doors, twin - двойная, stairs, sides и three - есть ли место для входов у бортов}.
## Дверь не ближе тридцати сантиметров к борту и не за мачтой, лестница не закрывает двери.
func doors_of(q: Dictionary, set_: Dictionary, low: float) -> Dictionary:
	var x := _edge(q)
	var st := s.stations[Yard._segment(s, x)]
	for k in s.stations:
		if absf(float(k.x) - x) < 0.05:
			st = k
	var half := minf(Shaped.breadth(st, low + 0.35), Shaped.breadth(st, minf(low + 1.95, float(q.roof)))) - 0.12
	var lim := half - Shaped.DOOR.x * 0.5 - 0.30
	var front := 1.0 if q.st == "aft" else -1.0
	var mast := mast_xs().any(func(m: float) -> bool: return (m - x) * front > -1.15 and (m - x) * front < 1.1)
	var mid := minf(0.80, lim) if mast and lim > 0.55 else 0.0
	var side := clampf(half * 0.55, 0.72, maxf(lim, 0.72))
	var able := lim >= 0.72
	var twin := false
	var out_: Array = []
	match clampi(int(set_.get("doors", 1)), 0, 4):
		1:
			out_ = [-side] if able and str(set_.at) == "left" else [side] if able and str(set_.at) == "right" else [mid]
		2:
			out_ = [-side, side] if able else [mid]
		3:
			out_ = [-lim, 0.0, lim] if lim >= 1.15 else [-side, side] if able else [mid]
		4:
			twin = half >= 1.5 and not mast
			out_ = [-Shaped.DOOR.x * 0.5, Shaped.DOOR.x * 0.5] if twin else [mid]
	# Лестницы: по одной с каждого борта, на узком судне одна сбоку, а дверь тогда чуть сдвигают от неё.
	var clear := func(k: float) -> float:
		var room := 9.0
		for d: float in out_:
			room = minf(room, absf(d - k) - Shaped.DOOR.x * 0.5 - 0.31)
		return room
	var stairs := []
	var wing := half - 0.43
	for p in more:
		# Пушка у самой стены: лестница встаёт за её откатом, ближе к середине.
		if p.item == "cannon" and absf(p.xf.origin.y - Shaped.KEEL.x * 0.5 - low - 0.5) < 0.9 and (p.xf.origin.x - x) * front > -0.2 and (p.xf.origin.x - x) * front < 2.0:
			wing = minf(wing, absf(p.xf.origin.z) - maxf(p.size.x, p.size.z) * 0.5 - 0.40)
	if int(o.poop.stairs) != 0 and wing > 0.0:
		for k: float in [wing, half * 0.5, 0.0]:
			if mast and k < 0.55:
				continue  # перед мачтой к лестнице не подойти
			if stairs.is_empty() and float(clear.call(k)) > 0.05 and float(clear.call(-k)) > 0.05:
				stairs = [k, -k] if int(o.poop.stairs) > 1 and k > 0.45 else [k]
		if stairs.is_empty() and out_.size() == 1 and absf(float(out_[0])) < 0.1 and lim > 0.2:
			out_ = [-minf(lim, 0.45)]
			stairs = [wing] if float(clear.call(wing)) > 0.0 else []
		if stairs.is_empty():
			for k: float in [wing, -wing] if mast else [wing, -wing, half * 0.5, -half * 0.5]:
				if stairs.is_empty() and float(clear.call(k)) > 0.0:
					stairs = [k]
	return {"doors": out_.map(func(d: float) -> float: return snappedf(d, 0.01)), "twin": twin, "stairs": stairs.map(func(d: float) -> float: return snappedf(d, 0.01)), "sides": able, "three": lim >= 1.15, "wide": half >= 1.5 and not mast}


## Настил, на котором стоят под высотой y.
func _floor(x: float, y: float) -> float:
	var out_ := 0.0
	for p in s.decks:
		if float(p.data.at[0]) - 0.1 <= x and float(p.data.at[1]) + 0.1 >= x and float(p.data.y) < y:
			out_ = maxf(out_, float(p.data.y))
	return out_


func _bulk(st: String, x: float, low: float, door: bool, ph := 0, doors: Array = [], twin := false) -> void:
	var at := Vector3(x, Shaped.KEEL.x * 0.5 + low + 0.12, 0)
	if s.bulks.any(func(p: Build.Piece) -> bool: return absf(float(p.data.x) - x) < 0.4 and absf(float(p.data.y0) - low) < 0.5):
		return
	var r := Yard._plan_bulk(s, at, door)
	if r.get("bad", "") != "" and door:
		r = Yard._plan_bulk(s, at, false)
	if r.has("data"):
		r.data.nail = true
		r.data.n = int(r.cost)
		if r.data.has("door") and not doors.is_empty():
			r.data.doors = doors
			if twin:
				r.data.twin = true
		plan(st, "plank", r, {"plank": int(r.cost)}, ph)


## Поперечные балки под палубы: каждая от борта до борта у своего шпангоута.
func _beams() -> void:
	if not on(o, "beams"):
		return
	var th: float = Items.get_def("beam").part.size.y
	var ys := levels(s)
	for y0: float in o.decks:
		if not ys.any(func(y: float) -> bool: return absf(y - y0) < 0.3):
			ys.append(y0)
	for y: float in ys:
		var yb := y - th * 0.5 - Shaped.THICK
		if yb < 0.35 or is_floor(y):
			continue
		var whole := (o.decks as Array).any(func(h: float) -> bool: return absf(h - y) < 0.3)
		var pit := []
		for k: String in pits:
			var di: int = (o.decks as Array).size() - 1 + int(k)
			if di >= 0 and absf(float(o.decks[di]) - y) < 0.3:
				pit = pits[k]
		var laid := s.decks.any(func(k: Build.Piece) -> bool: return absf(float(k.data.y) - y) < 0.2) and s.masts.any(func(k: Build.Piece) -> bool: return k.data.get("beam", "") == "cross" and absf(float(k.data.y) - yb) < 0.2)
		for p in s.ribs:
			if yb > minf(float(p.data.top[0]), float(p.data.top[1])) - 0.05 or absf(float(p.data.x)) > s.len() * 0.46:
				continue
			var bx := float(p.data.x) + Shaped.RIB.x * 0.5 + th * 0.5
			var half := Shaped.breadth(p.data, yb) - 0.08
			if half < 0.3:
				continue
			# Под крышей надстройки балки только там, где эта крыша есть: высокий шпангоут на её краю сам по себе балку не держит.
			if not whole and not s.decks.any(func(k: Build.Piece) -> bool: return absf(float(k.data.y) - y) < 0.2 and float(k.data.at[0]) < bx + 0.1 and float(k.data.at[1]) > bx - 0.1):
				continue
			# Проём балка не перегораживает: по сторонам от него ложатся короткие, концы держат продольные брусья под комингсом.
			var want := [[-half, half]]
			for q: Dictionary in pit:
				if bx + th * 0.5 > float(q.x0) + 0.02 and bx - th * 0.5 < float(q.x1) - 0.02:
					var next := []
					for c: Array in want:
						if float(q.z1) < float(c[0]) or float(q.z0) > float(c[1]):
							next.append(c)
							continue
						next.append([c[0], float(q.z0) - 0.05])
						next.append([float(q.z1) + 0.05, c[1]])
					want = next
			want = want.filter(func(c: Array) -> bool: return float(c[1]) - float(c[0]) > 0.35)
			var had := s.masts.filter(func(k: Build.Piece) -> bool: return k.data.get("beam", "") == "cross" and absf(k.xf.origin.x - bx) < 0.12 and absf(float(k.data.y) - yb) < 0.2)
			# Проём прорубают на готовой палубе: и короткие балки у него - часть этапа люков, даже если цельную уже сняли.
			var cut := want.size() != 1 or float(want[0][0]) > -half + 0.02 or float(want[0][1]) < half - 0.02
			var st := "hatch" if cut and laid and on(o, "hatch") else "beams"
			for k: Build.Piece in had:
				var fits := want.filter(func(c: Array) -> bool: return absf((float(c[0]) + float(c[1])) * 0.5 - k.xf.origin.z) < 0.1 and absf(float(c[1]) - float(c[0]) - k.size.x) < 0.3)
				if not fits.is_empty():
					want.erase(fits[0])
				elif on(o, "hatch"):
					st = "hatch"
					drop("hatch", k, 1)
				else:
					want.clear()  # стоит цельная, а люков ещё не приказывали
			if had.is_empty() and s.masts.any(func(k: Build.Piece) -> bool: return k.item == "mast" and absf(k.xf.origin.x - bx) < th * 0.5 + k.size.y * 0.5):
				continue
			for c: Array in want:
				var len := float(c[1]) - float(c[0])
				put(st, "beam", Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(bx, Shaped.KEEL.x * 0.5 + yb, (float(c[0]) + float(c[1])) * 0.5)), Vector3(len, th, th), {"beam": "cross", "y": yb, "x": p.data.x, "keel": s.rid, "pegs": 2}, {"beam": maxi(1, ceili(len / 4.1))}, 0 if st == "beams" else 2)


func _inner() -> void:
	if not on(o, "inner"):
		return
	# Где палуба встречает борт: трюм ниже неё, фальшборт выше.
	var line := 0
	var mid := s.stations[Yard._segment(s, 0.0)]
	while line < s.rows() and Shaped.spot(mid, line + 1, s.rows()).y - Shaped.KEEL.x * 0.5 < float(o.decks[-1]) - 0.05:
		line += 1
	var from := line if str(o.inner) == "top" else 0
	var to := line if str(o.inner) == "hold" else s.rows() + 60
	for i in s.stations.size() - 1:
		if not s.stations[i].has("p") or not s.stations[i + 1].has("p"):
			continue
		var x := (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5
		for side: float in [-1.0, 1.0]:
			for j in range(from, to):
				var r := Yard.skin_at(s, i, side, j, x, "inner")
				if r.is_empty():
					if j > s.rows() + 2:
						break
					continue
				plan("inner", o.clad.inner, r)


## Зоны в том виде, как их читает Shipwright: [докуда долей длины, высота борта, крыто ли].
func _c() -> Dictionary:
	var c := {"l": s.len(), "decks": levels(s), "name": "", "masts": o.masts, "gallery": [1, 1]}
	if z.any(func(q: Dictionary) -> bool: return q.flat):
		c.zones = []
		var at := -1.0
		for q: Dictionary in z:
			if float(q.a) / s.len() > at + 0.001 and at > -1.0 or at == -1.0 and float(q.a) > -s.len() * 0.6:
				c.zones.append([float(q.a) / s.len(), 0.0, false])
			c.zones.append([9.0 if float(q.b) >= s.len() * 0.49 else float(q.b) / s.len(), float(q.y) if q.flat else 0.0, q.flat and not q.has("prow")])
			at = float(q.b) / s.len()
		if float(c.zones[-1][0]) < 1.0:
			c.zones.append([9.0, 0.0, false])
	return c


## Детали, что насчитал Shipwright в той же копии: берём те, которых ещё нет.
func _take(st: String, list: Array, need: Callable, ph := 0) -> void:
	for p: Build.Piece in list:
		s.other.erase(p)
		var twin := false
		for q: Build.Piece in s.other + more:
			if q.item == p.item and str(q.data.get("form", "")) == str(p.data.get("form", "")) and q.xf.origin.distance_to(p.xf.origin) < 0.45:
				twin = true
				break
		if not twin:
			put(st, p.item, p.xf, p.size, p.data, need.call(p), ph)


func _rails() -> void:
	if s.ribs.size() < 3:
		return
	for e: float in [-1.0, 1.0]:
		if not s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "cap" and int(p.data.side) == int(e) and not p.data.has("row") and not p.data.has("crest")):
			var by := "aft" if (redo.get("aft", {}) as Dictionary).has("cap") else "fore" if (redo.get("fore", {}) as Dictionary).has("cap") else "rail"
			plan(by, "plank", Yard.cap(s, e), {}, 0 if by == "rail" else 6)
	var c := _c()
	if int(o.rail) >= 0 and c.has("zones"):
		var list := []
		c.crest = bool(o.get("crest", false)) or s.other.any(func(p: Build.Piece) -> bool: return p.data.has("crest"))
		Shipwright._rails(list, s, c)
		for p: Build.Piece in list:
			p.data.style = int(o.rail)
			_gate(p)
		for st: String in ["aft", "fore", "rail"]:
			var mine := list.filter(func(p: Build.Piece) -> bool:
				var by := side_of(float(p.data.x) if p.data.has("x") else p.xf.origin.x)
				return (by if (redo.get(by, {}) as Dictionary).has("rail") or by == "aft" and on(o, "aft") and o.poop.rail else "rail") == st)
			_take(st, mine, func(p: Build.Piece) -> Dictionary: return {"plank": maxi(1, int(p.data.get("n", 2)))}, 1 if st == "rail" else 6)


## Перила над передней стеной расступаются там, куда приходят лестницы.
func _gate(p: Build.Piece) -> void:
	if not p.data.has("x") or int(p.data.get("gap", -1)) < 0:
		return
	for q: Dictionary in rooms(o, s.len(), true):
		if absf(_edge(q) - float(p.data.x)) < 0.1 and absf(float(q.roof) + LIP - float(p.data.y)) < 0.4:
			var n: int = (p.data.posts as Array).size() - 1
			var w := p.size.z * 0.5
			var open_ := {}
			for by: float in doors_of(q, storeys(o, q.st)[q.k], float(q.low)).stairs:
				open_[clampi(int((w - by) / (w * 2.0) * n), 0, n - 1)] = true
			if not open_.is_empty():
				p.data.gap = open_.keys()[0]
				p.data.also = open_.keys().slice(1)


## Галереи и балконы: на каждом этаже кормы своё - ничего, открытый балкон или закрытая галерея с окнами, а снаружи неё ещё и
## балкон во всю корму. У бака - вдоль бортов. Проход внутрь есть всегда: дверь сквозь борт или проём за галереей.
func _galleries() -> void:
	if not on(o, "gallery") or s.ribs.size() < 3:
		return
	var fs := stern_floors(o, s.len(), true)
	var tops := fs.map(func(f: Array) -> float: return float(f[1]))
	for i in fs.size():
		var key: String = fs[i][0]
		var y := float(tops[i])
		var g: Dictionary = o.gal.get(key, {})
		var had := s.other.filter(func(p: Build.Piece) -> bool: return p.data.form == "balcony" and not p.data.get("only", false) and absf(float(p.data.y) - y) < 0.4 and p.xf.origin.x < 0.0)
		if g.is_empty() or g.kind == "keep":
			continue
		var st := "aft" if (redo.get("aft", {}) as Dictionary).has("gallery") else "gallery"
		var main := had.filter(func(p: Build.Piece) -> bool: return not p.data.get("over", false))
		var over := had.filter(func(p: Build.Piece) -> bool: return p.data.get("over", false))
		var sig := "%s/%d/%d/%d/%s" % [g.kind, int(g.sides), int(g.style), int(g.n) if g.kind == "open" else 0, g.where if g.kind == "open" else ""]
		var bad: bool = not main.is_empty() and (g.kind == "none" or (g.kind == "shut") != (main[0] as Build.Piece).data.has("walls") or str((main[0] as Build.Piece).data.get("sig", sig)) != sig)
		if bad:
			for p: Build.Piece in main + over:
				drop(st, p, 0)
			_unframe(st, y)
			main = []
			over = []
		if g.kind == "none":
			continue
		var roof := _brim_at(s.stations[0])
		if i + 1 < tops.size():
			roof = float(tops[i + 1])
		else:
			for q: Dictionary in rooms(o, s.len(), true):
				if q.st == "aft" and str(int(q.k)) == key:
					roof = float(q.roof)
		if main.is_empty():
			if y > roof - 0.7:
				continue
			var c := Balcony.path(s, y)
			var r := {}
			if g.kind == "open" and Yard.transom(s) and s.decks.any(func(p: Build.Piece) -> bool: return absf(float(p.data.y) - y) < 0.3):
				r = _hung(y, {"dep": 0.95 - 0.12 * i, "n": int(g.n), "where": g.where, "style": int(g.style), "side": int(g.sides), "glass": g.get("glass", false)}, st)
			else:
				var part := _stern_part(c)
				var m: PackedFloat32Array = c.marks
				var a := m.size() - 1
				var b := 0
				for k in m.size():
					if m[k] > part.x - 0.05 and m[k] < part.y + 0.05:
						a = mini(a, k)
						b = maxi(b, k)
				a = maxi(0, a - int(g.sides))
				b = mini(m.size() - 1, b + int(g.sides))
				var q := {"y": y, "a": m[a], "b": m[b], "dep": 0.95 - 0.12 * i, "shape": 0, "style": int(g.style)}
				if g.kind == "shut":
					q.tall = maxf(1.75, roof - y - 0.1)
					q.walls = [[m[a] - 0.1, m[b] + 0.1, "win"]]
					q.belly = i == 0 or (o.gal.get(fs[i - 1][0], {}) as Dictionary).get("kind", "none") == "none"  # под нижним ярусом раковина сходит на борт
					_window(y, float(q.tall), st)
				r = Balcony.build(s, c, q)
			if not r.has("data"):
				continue
			r.data.sig = sig
			big(st, "gal" + key, r, {"plank": int(r.cost)}, 1)
		if g.kind == "shut":
			var o_sig := "%d/%s" % [int(g.n), g.where]
			if not over.is_empty() and (not g.over or str((over[0] as Build.Piece).data.get("sig", o_sig)) != o_sig):
				drop(st, over[0], 0)
				over = []
			if g.over and over.is_empty():
				var r := Balcony.whole(s, y, {"dep": 0.85, "n": int(g.n), "where": g.where, "style": int(g.style)})
				if r.has("data"):
					r.data.sig = o_sig
					big(st, "over" + key, r, {"plank": int(r.cost)}, 3)
	for q: Dictionary in rooms(o, s.len(), true):
		if q.st == "fore":
			_bow_gallery(q)


## Балкон во всю корму с дверями. Окна уступают двери место: без входа балкон не нужен.
func _hung(y: float, ask: Dictionary, st: String) -> Dictionary:
	var r := Balcony.whole(s, y, ask)
	r.erase("swap")
	var panes := s.skins.filter(func(p: Build.Piece) -> bool: return p.data.has("pane") and p.xf.origin.y - Shaped.KEEL.x * 0.5 > y and p.xf.origin.y - Shaped.KEEL.x * 0.5 < y + 2.2)
	if panes.is_empty():
		return r
	var was := s.skins
	var bare: Array[Build.Piece] = []
	bare.append_array(was.filter(func(p: Build.Piece) -> bool: return not p in panes))
	s.skins = bare
	var better := Balcony.whole(s, y, ask)
	better.erase("swap")
	s.skins = was
	if not better.has("data"):
		return r
	var c := Balcony.path(s, y)
	if r.has("data"):
		# Бортовая дверь ближе к корме стоит того, чтобы подвинуть окно, а кормовым окнам двери зря не мешают.
		var ahead := func(q: Dictionary) -> float:
			var far := -INF
			for d: Dictionary in q.data.doors:
				far = maxf(far, Balcony.at(c, float(d.u)).x)
			return far
		var stern := float(s.stations[0].x) + 0.1
		if (better.data.doors as Array).size() < (r.data.doors as Array).size() or (better.data.doors as Array).size() == (r.data.doors as Array).size() and (float(ahead.call(better)) < stern or float(ahead.call(better)) > float(ahead.call(r)) - 0.4):
			return r
	for d: Dictionary in better.data.doors:
		var at := Balcony.at(c, float(d.u))
		for p: Build.Piece in panes.duplicate():
			# И окно напротив бортовой двери: борта зеркальны.
			var side_ := at.x > float(s.stations[0].x) + 0.1 and int(p.data.side) != 0
			if Vector2(p.xf.origin.x - at.x, absf(p.xf.origin.z) - absf(at.z) if side_ else p.xf.origin.z - at.z).length() > 1.05:
				continue
			panes.erase(p)
			if int(p.data.side) != 0:
				_shut(st, p)
			else:
				drop(st, p, 0)
	return better


## Балкон или галерея вдоль бортов бака, с дверью в каждой.
func _bow_gallery(q: Dictionary) -> void:
	var key := "f%d" % int(q.k)
	var g: Dictionary = o.gal.get(key, {})
	if g.is_empty() or g.kind == "keep":
		return
	var st := "fore" if (redo.get("fore", {}) as Dictionary).has("gallery") else "gallery"
	var y := float(q.low)
	var c := Balcony.path(s, y)
	var sig := "%s/%d" % [g.kind, int(g.style)]
	for e: float in [1.0, -1.0]:
		var had := s.other.filter(func(p: Build.Piece) -> bool: return p.data.form == "balcony" and not p.data.get("only", false) and absf(float(p.data.y) - y) < 0.4 and signf(p.xf.origin.z) == e and p.xf.origin.x > float(q.a) - 0.5)
		if not had.is_empty() and (g.kind == "none" or str((had[0] as Build.Piece).data.get("sig", sig)) != sig):
			drop(st, had[0], 0)
			had = []
		if g.kind == "none" or not had.is_empty():
			continue
		var us: Array[float] = []
		for u: float in c.marks:
			var v := Balcony.at(c, u)
			if signf(v.z) == e and v.x > float(q.a) - 0.1 and v.x < minf(float(q.b), Yard.nose(s) - 0.9) + 0.1:
				us.append(u)
		if us.size() < 2:
			continue
		var a: float = us.min()
		var b: float = us.max()
		us.sort()
		# Дверь - на ровном месте борта, поближе к середине балкона.
		var doors := Balcony.spots(s, y, 0.68).filter(func(e_: Dictionary) -> bool: return float(e_.u) > a + 0.6 and float(e_.u) < b - 0.6)
		if doors.is_empty():
			doors = Balcony.spots(s, y, 0.68, true).filter(func(e_: Dictionary) -> bool: return float(e_.u) > a + 0.6 and float(e_.u) < b - 0.6)
		doors.sort_custom(func(m: Dictionary, n: Dictionary) -> bool: return absf(float(m.u) - (a + b) * 0.5) < absf(float(n.u) - (a + b) * 0.5))
		var w := {"y": y, "a": a, "b": b, "dep": 0.75, "shape": 0, "style": int(g.style), "doors": [{"u": snappedf(float(doors[0].u), 0.01), "open": false}] if not doors.is_empty() else []}
		if g.kind == "shut":
			w.tall = maxf(1.75, float(q.roof) - y - 0.1)
			w.walls = [[a - 0.1, b + 0.1, "win"]]
		var r := Balcony.build(s, c, w)
		if not r.has("data"):
			continue
		if not doors.is_empty():
			r.data.cut = [doors[0].q]
		r.data.sig = sig
		big(st, key + ("r" if e > 0.0 else "l"), r, {"plank": int(r.cost)}, 1)


## Косяки проёма за снятой галереей больше не нужны, а прорезанные доски кормы кладут заново целыми.
func _unframe(st: String, y: float, tall := 2.4) -> void:
	for p: Build.Piece in more.duplicate():
		if p.data.has("frame") and absf(float(p.data.frame) - y) < 0.4:
			drop(st, p, 0)
	var a := s.stations[0]
	for p: Build.Piece in s.skins.duplicate():
		var h := p.xf.origin.y - Shaped.KEEL.x * 0.5
		if int(p.data.side) == 0 and p.data.form == "skin" and not p.data.has("z") and h > y - 0.1 and h < y + tall and p.size.x < Shaped.breadth(a, h) * 1.8:
			drop(st, p, 0)
			sew.append([st, 0.0, -1.0, 1.0, h - 0.2, h + 0.2])


## Проём за закрытой галереей: середину кормы прорубают, по краям косяки. Они помечены этажом, чтобы снять их вместе с галереей.
func _window(y: float, tall: float, st: String) -> void:
	var a := s.stations[0]
	var w := minf(Shaped.breadth(a, y + tall * 0.5) - 0.7, 1.75)
	if w < 0.8 or tall < 1.7:
		return
	var rows := s.rows()
	for j in rows + 60:
		var h := Shaped.spot(a, j + 0.5, rows).y - Shaped.KEEL.x * 0.5
		if h > y + tall - 0.24 or Shaped.spot(a, j + 1, rows).y - Shaped.KEEL.x * 0.5 > _brim_at(a) + 0.14:
			break
		if h < y + 0.04:
			continue
		# Куски ряда по сторонам проёма помечены: по span верфь видит, что второй кладут не поверх первого, и готовое не трогает.
		var k := snappedf(w / (Shaped.spot(a, j + 0.5, rows).z + 0.05), 0.01)
		var want := [[-1.0, -k], [k, 1.0]] if k < 0.97 else []
		for p: Build.Piece in s.skins.duplicate():
			if int(p.data.side) != 0 or int(p.data.row) >= 1000 or not Yard.covers(p.data, j):
				continue
			var v: Array = p.data.get("span", [9.0, 9.0])
			var fits := want.filter(func(q: Array) -> bool: return absf(float(q[0]) - float(v[0])) < 0.02 and absf(float(q[1]) - float(v[1])) < 0.02)
			if fits.is_empty():
				drop(st, p)
			else:
				want.erase(fits[0])
		for q: Array in want:
			var r := _stern_board(j, j + 1, q[0], q[1])
			r.data.merge({"form": "skin", "at": [-1e5, 1e5], "side": 0, "row": j, "span": q}, true)
			plan(st, board(j, "aft", true), r, {}, 1)
	if more.any(func(p: Build.Piece) -> bool: return p.data.has("frame") and absf(float(p.data.frame) - y) < 0.4):
		return
	var was := s.skins
	var none: Array[Build.Piece] = []
	s.skins = none
	var list := []
	Shipwright._cabin(list, s, y, tall)
	s.skins = was
	for p: Build.Piece in list:
		p.data.merge({"frame": y, "of": s.rid}, true)
		put(st, p.item, p.xf, p.size, p.data, {"plank": maxi(1, int(p.data.get("n", 1)))}, 1)


# --- круглая башня


## Где стоит башня этого заказа: Vector2(вдоль киля, пол нижнего яруса).
func _tower_at(q: Dictionary) -> Vector2:
	var L := s.len()
	for e: Dictionary in rooms(o, L, true):
		if e.st == q.st and int(e.k) == int(q.get("k", 0)):
			return Vector2(-L * 0.5 if q.st == "aft" else (maxf(float(e.a), 0.0) + minf(float(e.b), Yard.nose(s))) * 0.5, float(e.low))
	return Vector2(-L * 0.5 if q.st == "aft" else L * 0.27 if q.st == "fore" else float(q.get("x", 0.0)), float(o.decks[-1]))


static func tower(st := "aft") -> Dictionary:
	return {"st": st, "k": 0, "side": 1, "r": 1.0, "tiers": 1, "roof": "dome", "doors": 1, "style": 1, "walk": 0}


## Башни-галереи по заказу: борт под ними разбирают доска за доской, проход внутрь прорезан по кругу башни.
func _towers() -> void:
	if not on(o, "tower") or s.ribs.size() < 3:
		return
	var free := s.other.filter(func(p: Build.Piece) -> bool: return p.data.form == "turret")
	for q: Dictionary in o.get("towers", []):
		var at := _tower_at(q)
		var st: String = q.st if (redo.get(q.st, {}) as Dictionary).has("tower") else "tower"
		var ask := {"side": float(q.side), "x": at.x, "y": at.y, "r": float(q.r), "tiers": int(q.tiers), "roof": q.roof, "doors": int(q.doors), "style": int(q.style)}
		if int(q.walk) > 0:
			ask.walk = {"n": int(q.walk), "tier": mini(int(q.get("walk_at", 0)), int(q.tiers) - 1), "style": int(q.style)}
		var had: Build.Piece = null
		for p: Build.Piece in free:
			if int(p.data.side) == int(q.side) and absf(float(p.data.x) - at.x) < 2.2 and absf(float(p.data.y) - at.y) < 1.2:
				had = p
		if had:
			free.erase(had)
			var d := had.data
			if not q.get("off", false) and absf(float(d.r) - float(q.r)) < 0.03 and int(d.tiers) == int(q.tiers) and d.roof == q.roof and int(d.doors) == int(q.doors) and int(d.style) == int(q.style) and int(((d.get("walk", {}) as Dictionary).get("order", {}) as Dictionary).get("n", 0)) == int(q.walk):
				continue
			drop(st, had, 0)
			_unframe(st, float(d.y) - 0.4, float(d.v) + 0.8)
		if q.get("off", false):
			continue
		var r := Turret.plan(s, ask)
		if not r.has("data"):
			(jam.get_or_add(st, []) as Array).append(Lang.low(str(r.get("bad", ""))))
			continue
		for p in Turret.blocks(s, r):
			if p.item in BOARDS and p.data.form in ["skin", "inner", "trim", "bulk"] and int(p.data.get("side", 1)) != 0:
				drop(st, p, 0)  # доски кормы подрежет сама башня, когда встанет
		var id := "tower%d%s%d" % [int(q.side), q.st, int(q.get("k", 0))]
		r.data.erase("again")
		var p := big(st, id, r, r.need, 1)
		if p:
			(out[st] as Array)[-1].ask = ask
			sew.append_array(hems(s, st, p, p.xf.origin))


## Верх настила под открытым небом на этом месте, в осях киля.
func deck(x: float) -> float:
	var y := 0.0
	for p in s.decks:
		if float(p.data.at[0]) - 0.05 <= x and float(p.data.at[1]) + 0.05 >= x:
			y = maxf(y, float(p.data.y))
	return y + Shaped.KEEL.x * 0.5


## Ось мачты: по заказу, но мимо шпангоутов и люков.
func mast_x(want: float) -> float:
	var x := want
	for i in (o.decks as Array).size() if o.hatches is String else 0:
		var g := hatch_x(i)
		if g >= 0 and x > float(s.stations[g].x) - 0.2 and x < float(s.stations[g + 1].x) + 0.2:
			x = float(s.stations[g].x) - 0.34 if want < (float(s.stations[g].x) + float(s.stations[g + 1].x)) * 0.5 else float(s.stations[g + 1].x) + 0.34
	for p in s.ribs:
		if absf(float(p.data.x) - x) < 0.34:
			x = float(p.data.x) + (0.34 if x >= float(p.data.x) else -0.34)
	return snappedf(x, 0.01)


func _masts() -> void:
	if s.ribs.size() < 3:
		return
	var L := s.len()
	var free: Array[Build.Piece] = s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow")
	for q: Array in o.masts:
		var x := mast_x(float(q[0]) * L)
		var near: Build.Piece = null
		for p in free:
			if absf(p.xf.origin.x - x) < 1.2 and (near == null or absf(p.xf.origin.x - x) < absf(near.xf.origin.x - x)):
				near = p
		if near:
			free.erase(near)
			continue
		var l := maxf(float(q[1]), deck(x) + 2.5)
		var th := Yard.mast_thick(l)
		var data := {"keel": s.rid, "x": x, "step": "keel", "rid": Rig.fresh()}
		if q.size() > 2 and str(q[2]) != "":
			data.rig = str(q[2])
		var base := deck(x) - Shaped.KEEL.x * 0.5
		var tiers := int(q[3]) if q.size() > 3 else 0
		if tiers > 0:
			data.n = tiers
		var parts := Spars.split(str(data.get("rig", "")), base, l - base, tiers)
		if not parts.is_empty():
			data.parts = parts
		put("masts", "mast", Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), Vector3(x, Shaped.KEEL.x * 0.5 + l * 0.5, 0)), Vector3(l, th, th), data, {"log": maxi(1, ceili((l - 4.0) / 2.4) + 1)})
	s.masts.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.x > b.xf.origin.x)
	var th := Yard.mast_thick(float(o.sprit))
	var r := Fittings.plan_sprit(s, Vector3(minf(float(o.sprit), L * 0.54), th, th))
	if r.has("data"):
		r.data.rid = Rig.fresh()
		Shipwright.sprit_parts(r.data, (r.size as Vector3).x, s.masts)
		plan("sprit", "mast", r, {"log": maxi(1, ceili((float(o.sprit) - 4.0) / 2.4) + 1)})
	if s.ribs.size() > 2:
		_rig()


## Такелаж по стоящим мачтам считает Rigging, а пока их нет - прикидка: сколько чего уйдёт.
func _rig() -> void:
	var guess := func(st: String, n: int, need: Dictionary) -> void:
		for i in n:
			(out[st] as Array).append({"op": "guess", "st": st, "item": st, "need": need, "ph": 0, "x": 0.0, "y": 3.0, "z": 0.0})
	var list: Array[Build.Piece] = s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow")
	for p in list:
		if p.id >= 0:
			continue
		var free := p.xf.origin.y + p.size.x * 0.5 - deck(p.xf.origin.x)
		var wide := float(Yard.design(s, p.xf.origin.x, float(s.keel.data.w), float(s.keel.data.h)).w)
		guess.call("shrouds", 2, {"rope": clampi(ceili(free * 0.8), 4, 14)})
		var kind := str(p.data.get("rig", ""))
		if Rigging.has_boom(kind, p == list[-1]) and o.boom:
			guess.call("yards", 1, {"log": 2, "rope": 1})
			guess.call("sails", 1, {"sailcloth": maxi(2, ceili(free * free * 0.3 * Rigging.SAIL_K)), "log": 1, "rope": 1})
		if not Spars.parts(p).is_empty():
			guess.call("shrouds", 6 if kind in Rigging.SQUARE else 2, {"rope": ceili(free / 4.0)})
		for t: Dictionary in Rigging.yards(p, kind, free, wide):
			var l := float(t.l)
			if o.square:
				guess.call("yards", 1, {"log": maxi(1, ceili(l / 4.2)), "rope": 1})
				if not t.bare:
					guess.call("sails", 1, {"sailcloth": maxi(1, ceili(l * float(t.h) * Rigging.SAIL_K)), "rope": 1})
				guess.call("ropes", 3, {"rope": ceili(free / 5.0)})
		if free > 5.0 and Spars.nest(p):
			guess.call("nest", 1, {"plank": 6, "rope": 2})
		guess.call("carve", 1, {"cloth": 1, "stick": 1})
	var bow := s.masts.any(func(p: Build.Piece) -> bool: return p.data.get("step", "") == "bow" and p.id >= 0)
	if list.any(func(p: Build.Piece) -> bool: return p.id < 0) or not bow and on(o, "sprit"):
		guess.call("stays", maxi(1, list.size()), {"rope": 3})
		if o.jibs:
			guess.call("sails", maxi(1, list.size()), {"sailcloth": ceili(s.len() * 0.6), "rope": 1})


func cost(id: String) -> Dictionary:
	return price(id)


## Во что обойдётся готовая вещь. Есть она в запасе - берут её.
static func price(id: String) -> Dictionary:
	if COST.has(id):
		return COST[id]
	for q: Dictionary in Recipes.list:
		if q.out == id:
			return q.need
	return {id: 1}


## Штурвал с рулём, якоря, пушки, фигура, фонари, помпа, шлюпбалки, камбуз.
func _gear() -> void:
	if s.ribs.size() < 3:
		return
	var L := s.len()
	if o.has("tiller"):
		s.keel.data.tiller = float(o.tiller)
	var boat := Yard.boat(s.keel.data, L) or o.has("tiller")
	var hx := -L * 0.5 + (1.4 if L > 9.0 else 1.7)
	var cabins_ := rooms(o, L, true).filter(func(q: Dictionary) -> bool: return q.st == "aft")
	var atop: bool = not cabins_.is_empty() and o.poop.helm in ["top", "deck"]  # штурвал заказан вместе с надстройкой
	if atop and o.poop.helm == "deck":
		hx = _edge(cabins_[0]) + 1.5
	var helm: Build.Piece = null
	for p in more:
		if p.item == "helm":
			helm = p
	if helm == null and not boat and not s.decks.is_empty():
		helm = put("aft" if atop else "helm", "helm", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(hx, deck(hx) + 0.7, 0)), Vector3(0.5, 1.4, 0.3), {"rid": Rig.fresh(), "nail": true, "of": s.rid}, cost("helm"), 5 if atop else 0)
	elif helm and helm.id >= 0 and atop and on(o, "aft") and absf(helm.xf.origin.x - hx) > 0.9:
		# Велено другое место: штурвал переносят, канаты к рулю тянутся следом.
		swap("aft", helm, helm.data.duplicate(true), helm.size, Transform3D(helm.xf.basis, Vector3(hx, deck(hx) + helm.size.y * 0.5, helm.xf.origin.z)), {}, 5)
	elif helm and helm.id >= 0 and _moved.has(side_of(helm.xf.origin.x)):
		# Палуба под штурвалом стала другой: его поднимают на новую или заранее снимают со старой.
		var want := deck(helm.xf.origin.x) + helm.size.y * 0.5
		if absf(want - helm.xf.origin.y) > 0.3:
			swap(side_of(helm.xf.origin.x), helm, helm.data.duplicate(true), helm.size, Transform3D(helm.xf.basis, Vector3(helm.xf.origin.x, want, helm.xf.origin.z)), {}, 5 if want > helm.xf.origin.y else -2)
	var r := Yard._plan_rudder(s, Vector3.ZERO)
	if r.has("data"):
		r.data.rid = Rig.fresh()
		plan("helm", "rudder", r, cost("rudder"))
	if not "oars" in o.none and not s.skins.is_empty():
		if L > 10.5:
			s.keel.data.oared = true
		for x: float in o.get("oars", []):
			if s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "oars" and absf(float(p.data.at) - x) < 0.5):
				continue
			if not s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "thwart" and absf(float(p.data.x) - x) < 0.5):
				plan("oars", "plank", Rowing.plan_thwart(s, Vector3(x, 0, 0)), {"plank": 2})
			if not s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "lock" and absf(float(p.data.at) - x) < 0.5):
				plan("oars", "log", Rowing.plan_lock(s, Vector3(x - 0.32, 0, 0)), {"log": 1}, 1)
			plan("oars", "oars", Rowing.plan_oars(s, Vector3(x - 0.32, 0, 0)), {"oars": 1}, 2)
		var bare: Array = (o.get("bench", []) as Array).duplicate()
		if Yard.boat(s.keel.data, L) and L > 6.6:
			for p in s.masts:
				if p.item == "mast" and p.data.get("step", "") != "bow":
					bare.append(snappedf(p.xf.origin.x - 0.24, 0.05))
		for x: float in bare:
			if not s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "thwart" and absf(float(p.data.x) - x) < 0.5):
				plan("oars", "plank", Rowing.plan_thwart(s, Vector3(x, 0, 0)), {"plank": 2})
		if o.get("kit", false) and not s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "kit"):
			plan("oars", "plank", Wherry.kit(s), {"plank": 2, "stick": 2, "rope": 2}, 3)
	if not boat and not o.get("steered", false):
		(out.helm as Array).append({"op": "steer", "st": "helm", "item": "line", "xf": world * Transform3D(Basis.IDENTITY, Vector3(-L * 0.5, 1.2, 0)), "need": {"rope": 4}, "ph": 1, "x": -L * 0.5, "y": 1.2, "z": 0.0})
	if not s.skins.is_empty():
		var x := L * 0.30
		var had: Array = s.other.filter(func(p: Build.Piece) -> bool: return p.data.form == "mech" and str(p.data.kind).begins_with("anchor"))
		for side: float in ([1.0, -1.0] if int(o.anchors) > 1 else [1.0]):
			if had.any(func(p: Build.Piece) -> bool: return signf(p.xf.origin.z) == side):
				continue
			var at := Machine.edge(s.skins + s.other, s, x, side)
			if at.y > -INF:
				var kind := str(o.anchor)
				var by := side_of(x) if (redo.get(side_of(x), {}) as Dictionary).has("mech") else "anchor"
				put(by, kind, Transform3D(Basis(Vector3(side, 0, 0), Vector3.UP, Vector3(0, 0, side)), Vector3(x, at.y + 0.02, at.z)), Machine.KINDS[kind].size, {"form": "mech", "keel": s.rid, "kind": kind, "h": 1.0, "k": 0.0, "big": snappedf(clampf(L / 15.0, 0.7, 1.9), 0.05)}, cost(kind), 0 if by == "anchor" else 6)
		if not s.decks.is_empty():
			if o.has("boats"):
				# Сколько шлюпок положено такому судну: ростры, балки и сами лодки.
				if not s.other.any(func(p: Build.Piece) -> bool: return p.data.form in ["skid", "boat"]):
					for q: Array in Boats.plan(s, s.skins + s.other + more, o.boats):
						var kind_ := str(q[3].form)
						var need: Dictionary = cost("davit") if kind_ == "mech" else {"beam": 3} if kind_ == "skid" else {"longboat": {"plank": 40, "log": 3, "rope": 3}, "dinghy": {"plank": 24, "log": 2, "rope": 2}, "boat": {"plank": 16, "log": 1, "rope": 2}}[q[3].kind]
						put("davit", q[0], q[1], q[2], q[3], need, 1 if kind_ == "boat" else 0)
			else:
				var dx := -L * 0.06
				var at := Machine.edge(s.skins + s.other, s, dx, 1.0)
				if at.y > -INF and not s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "mech" and p.data.kind == "davit"):
					put("davit", "davit", Transform3D(Basis(Vector3.RIGHT, Vector3.UP, Vector3.BACK), Vector3(dx, at.y + 0.02, at.z)), Machine.KINDS.davit.size, {"form": "mech", "keel": s.rid, "kind": "davit", "h": Machine.KINDS.davit.h, "k": 0.0, "foot": snappedf(clampf(at.y - deck(dx), 0.15, 2.4), 0.01)}, cost("davit"))
				if not o.get("boated", false):
					(out.davit as Array).append({"op": "boat", "st": "davit", "item": "boat", "xf": world * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)), "need": {"plank": 24, "log": 2, "rope": 2}, "ph": 1, "x": 0.0, "y": 0.0, "z": 0.0})
	if not s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "figure"):
		plan("figure", str(o.figure), Fittings.plan_figure(s, o.figure), cost(o.figure))
	if L > Vehicle.BOAT and not boat:
		for p in s.skins:
			if p.data.form != "port" or p.data.has("pane"):
				continue
			var g := Yard.gun_at(s, p)
			if g.is_empty() or more.any(func(k: Build.Piece) -> bool: return k.item == "cannon" and k.xf.origin.distance_to((g.xf as Transform3D).origin) < 0.8):
				continue
			put("guns", "cannon", g.xf, g.size, {"of": s.rid}, cost("cannon"))
			if p.id >= 0:
				var d: Dictionary = p.data.duplicate(true)
				d.merge({"open": true, "armed": true}, true)
				swap("guns", p, d, p.size, p.xf, {}, 1)
	if s.decks.is_empty():
		return
	var main: Build.Piece = null
	for p in s.masts:
		if p.item == "mast" and p.data.get("step", "") != "bow" and (main == null or absf(p.xf.origin.x) < absf(main.xf.origin.x)):
			main = p
	if not more.any(func(p: Build.Piece) -> bool: return p.item == "pump"):
		var x := (main.xf.origin.x if main else 0.0) - 0.95
		var side_ := 0.55
		for zz: float in [0.55, -0.55, 0.95, -0.95, 1.35, -1.35]:
			side_ = zz
			if not (pits.get("0", []) as Array).any(func(q: Dictionary) -> bool: return x > float(q.x0) - 0.35 and x < float(q.x1) + 0.35 and zz > float(q.z0) - 0.35 and zz < float(q.z1) + 0.35):
				break
		put("pump", "pump", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, deck(x) + 0.5, side_)), Vector3(0.4, 1.0, 0.4), {"nail": true, "of": s.rid}, cost("pump"))
	if not s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "galley"):
		# Кубрик: крытое место повыше, ближе к носу. Нет такого - прямо на палубе.
		var x := L * 0.20
		var y := -1.0
		var ys := levels(s)
		for i in ys.size():
			if i + 1 < ys.size() and ys[i + 1] - ys[i] > 1.7 and ys[i] < float(o.decks[-1]) + 0.1:
				y = ys[i]
		if y < 0.0:
			y = float(o.decks[-1])
		var zz := -minf(Shaped.breadth(s.stations[Yard._segment(s, x)], y) - 0.75, 1.2)
		put("galley", str(o.galley), Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + y + Galley.SIZE.y * 0.5, zz)), Galley.SIZE, {"form": "galley", "keel": s.rid, "kind": o.galley, "fuel": 0, "meals": {}}, cost(o.galley))
	if main:
		_lamps()


func _lamps() -> void:
	var list := []
	var had := more.filter(func(p: Build.Piece) -> bool: return Lamps.has(p.item))
	var n := int(o.poop.lamps) if on(o, "aft") and not rooms(o, s.len(), true).is_empty() else 1
	if o.lamps == "brass":
		Lamps.fit_out(list, s, _c(), deck)
		var back := list.filter(func(p: Build.Piece) -> bool: return p.item == "lamp_stern")
		if n >= 0 and back.size() == 3:
			for i in 3:
				if n == 1 and i != 1 or n == 2 and i == 1 or n == 0:
					list.erase(back[i])
	else:
		# Простые палубные фонари: на каждой мачте и на корме.
		for p in s.masts:
			if p.item == "mast" and p.data.get("step", "") != "bow":
				var r := p.size.y * 0.5
				var x := p.xf.origin.x
				list.append(Lamps.seat("lamp_deck", "hook", Vector3(x - r, deck(x) + 2.0, 0), Vector3.LEFT))
		list.append_array(_stern_lamps(1 if n < 0 else n))
		list = list.map(func(q: Array) -> Build.Piece: return Shipwright._piece(q[0], q[1], q[2], q[3]))
	# Велели другое число кормовых фонарей: лишние снимают.
	if n >= 0 and on(o, "aft"):
		for p: Build.Piece in had.duplicate():
			if _at_stern(p) and not list.any(func(q: Build.Piece) -> bool: return q.xf.origin.distance_to(p.xf.origin) < 0.6):
				had.erase(p)
				drop("aft", p, 0)
	for p: Build.Piece in list:
		p.data.merge({"on": false, "watch": true, "firm": true, "of": s.rid}, true)
		if not had.any(func(q: Build.Piece) -> bool: return q.xf.origin.distance_to(p.xf.origin) < 0.6):
			var by := side_of(p.xf.origin.x)
			var own := on(o, "aft") and n > 0 and not rooms(o, s.len(), true).is_empty() and _at_stern(p)
			by = by if (redo.get(by, {}) as Dictionary).has("lamps") or own else "lamps"
			put(by, p.item, p.xf, p.size, p.data, cost(p.item), 0 if by == "lamps" else 6)


## Кормовые фонари у заднего поручня: один посередине, два по углам или три. Над резным венцом - по его дуге.
func _stern_lamps(n: int) -> Array:
	var out_ := []
	var st := s.stations[0]
	var y := _brim_at(st)
	var w := Shaped.breadth(st, y) * 0.96
	var crest: bool = s.other.any(func(p: Build.Piece) -> bool: return p.data.has("crest"))
	var spots: Array = [[], [0.0], [-0.8, 0.8], [-0.8, 0.0, 0.8]][clampi(n, 0, 3)]
	for q: float in spots:
		var h := (0.30 + w * 0.26) * (1.0 - q * q) * 0.7 + 0.12 if crest else 0.62 if on(o, "aft") and o.poop.rail else -0.30
		out_.append(Lamps.seat("lamp_deck", "hook", Vector3(float(st.x) + Shaped.fore(st, y + minf(h, 0.0)) - Shaped.RIB.x * 0.5 - (0.24 if crest else 0.03), y + h + Shaped.KEEL.x * 0.5, q * w), Vector3.LEFT))
	return out_


## Кормовой ли это фонарь.
func _at_stern(p: Build.Piece) -> bool:
	var st := s.stations[0]
	return p.xf.origin.x < float(st.x) + Shaped.fore(st, _brim_at(st)) + 0.1 and p.xf.origin.y > _brim_at(st) - 0.5


func _carve() -> void:
	if s.ribs.size() < 3:
		return
	if o.wales:
		var row := _gun_row(float(o.decks[-1]))
		var wales := [row - 1, row + 3]
		if o.has("draw"):
			# У большого корабля вельсы идут над и под каждым рядом портов.
			wales = []
			for k: int in _stripes():
				wales.append_array([k - 1, k + port_rows() + 1])
		for r: int in wales:
			if r < 2 or r >= s.rows():
				continue
			for e: float in [-1.0, 1.0]:
				if not s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "cap" and int(p.data.side) == int(e) and p.data.has("row") and absi(int(p.data.row) - r) < 2):
					var q := Yard.cap(s, e, r)
					var bits := crop_wale(Shipwright._piece("plank", q.xf, q.size, q.data))
					if bits.is_empty():
						plan("carve", "plank", q)
					for w: Build.Piece in bits:
						var n := maxi(1, ceili(w.size.x / 2.2))
						w.data.merge({"n": n, "pegs": n}, true)
						put("carve", "plank", w.xf, w.size, w.data, {"plank": n})
	if int(o.trims) > 0:
		var rows := s.rows()
		for j in range(2, rows):
			if int(o.trims) == 1 and j != rows - 1 or int(o.trims) == 2 and (rows - 1 - j) % 3 != 0 or j < rows * 0.42:
				continue
			for i in s.stations.size() - 1:
				for e: float in [-1.0, 1.0]:
					plan("carve", "plank", Yard.skin_at(s, i, e, j, (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5, "trim"))
	var old: Build.Piece = null
	for p in s.other:
		if p.data.form == "stern":
			old = p
	var dress := Stern.plan(self)
	if old and (dress.is_empty() or str(old.data.get("sig", "")) != str(dress.data.sig)):
		drop("carve", old)
		old = null
	if old == null and not dress.is_empty():
		plan("carve", "plank", dress, {"plank": 4}, 1)
	var crest: Build.Piece = null
	for p in s.other:
		if p.data.has("crest"):
			crest = p
	if o.crest and (crest == null or _moved.has("aft")):
		var list := []
		Shipwright._crest(list, s, _c())
		if crest == null:
			_take("carve", list, func(_p: Build.Piece) -> Dictionary: return {"plank": 4}, 1)
		elif absf((list[0] as Build.Piece).xf.origin.y - crest.xf.origin.y) > 0.1:
			var n: Build.Piece = list[0]
			var d: Dictionary = crest.data.duplicate(true)
			d.e = n.data.e
			swap("aft", crest, d, n.size, n.xf, {}, 6)  # венец переезжает на новую кромку


## Каюты под ютом: стены с дверьми и обстановка в самой кормовой.
func _cabins() -> void:
	if not on(o, "cabin"):
		return
	var list := rooms(o, s.len(), true).filter(func(q: Dictionary) -> bool: return q.st == "aft")
	if list.is_empty():
		return
	var room_: Dictionary = list[clampi(int(o.cabin_up), 0, list.size() - 1)]
	var low := float(room_.low)
	var rib: Array[float] = []
	for p in s.ribs:
		if float(p.data.x) >= float(room_.a) - 0.3 and float(p.data.x) < float(room_.b):
			rib.append(float(p.data.x))
	if rib.is_empty():
		return
	rib.sort()
	var n := clampi(int(o.cabin), 1, 3)
	for i in range(1, n):
		var x := rib[clampi(roundi((rib.size() - 1.0) * i / n), 1, rib.size() - 1)]
		_bulk("cabin", x, low, true)
	for q: Dictionary in list:
		var front := rib[clampi(roundi((rib.size() - 1.0) / n), 1, rib.size() - 1)] if n > 1 and q == room_ else _edge(q)
		if not s.decks.any(func(p: Build.Piece) -> bool: return absf(float(p.data.y) - float(q.low)) < 0.2 and p.xf.origin.x < front):
			continue  # пола ещё нет: мебели стоять не на чем
		var hall := hall_x(q) if n == 1 and is_same(q, list[0]) else INF
		if hall != INF:
			_bulk("cabin", hall, float(q.low), true, 0, hall_door(hall))
		var goods := furnish(q, hall if hall != INF else front, is_same(q, list[0]))
		var seen := {}
		for e: Array in goods:
			seen[e[0]] = int(seen.get(e[0], 0)) + 1
			if e.size() > 3:
				if not s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "joinery" and p.data.kind == e[3].kind and absf(p.xf.origin.y - (e[1] as Transform3D).origin.y) < 0.4 and (e[3].kind != "locker" or absf(p.xf.origin.z - (e[1] as Transform3D).origin.z) < 0.5)):
					put("cabin", "plank", e[1], e[2], (e[3] as Dictionary).merged({"n": 4, "pegs": 4}), {"plank": 4}, 1)
				continue
			if more.filter(func(p: Build.Piece) -> bool: return p.item == e[0] and p.xf.origin.y > float(q.low) and p.xf.origin.y < float(q.roof) and p.xf.origin.x < maxf(front, _edge(q))).size() >= int(seen[e[0]]):
				continue
			put("cabin", e[0], e[1], e[2], {"nail": true, "of": s.rid}, cost(e[0]), 1)


## Переборка между каютой капитана и кают-компанией: у шпангоута в пяти метрах от кормы, не у мачты. INF - каюта и так невелика.
func hall_x(q: Dictionary) -> float:
	var edge := _edge(q)
	var back := float(s.stations[0].x)
	if not o.get("hall", false) or edge == INF or edge - back < 6.5:
		return INF
	var best := INF
	for p in s.ribs:
		var x := float(p.data.x)
		if x < back + 3.6 or x > edge - 2.4 or mast_xs().any(func(m: float) -> bool: return absf(m - x) < 0.8):
			continue
		if best == INF or absf(x - back - 4.8) < absf(best - back - 4.8):
			best = x
	return best


## Где в этой переборке дверь: посередине, а за мачтой - в стороне от неё.
func hall_door(x: float) -> Array:
	return [0.80] if mast_xs().any(func(m: float) -> bool: return absf(m - x) < 1.5) else [0.0]


## Вся мебель яруса: каюта капитана, а перед ней, за переборкой или просто в передней половине большой каюты, стол с лавками.
func furnish(q: Dictionary, front: float, captain: bool) -> Array:
	var edge := _edge(q)
	var mid := front if front < edge - 0.5 else float(s.stations[0].x) + 4.4 if captain and o.get("hall", false) and edge - float(s.stations[0].x) > 6.5 else INF
	var out_ := furniture(q, minf(front, mid), captain)
	if mid != INF and captain:
		out_.append_array(furniture(q, edge, false, mid))
	return out_


## Где в каюте q стоит мебель: [[вещь, место, размер, данные встроенной]...]. Проходы к дверям и мачта остаются свободны.
## front - передняя стена, captain - каюта капитана: рундуки под окнами, конторка, посудный шкаф.
## from - если это кают-компания перед каютой: где её задняя переборка. Там большой стол с лавками и рундуки офицеров.
func furniture(q: Dictionary, front: float, captain: bool, from := INF) -> Array:
	var low := float(q.low)
	var back := float(s.stations[0].x) + Shaped.fore(s.stations[0], low) + 0.12
	var mess := from != INF
	if mess:
		back = from + 0.16
	var shut: Array[Rect2] = []  # вдоль судна, поперёк
	for p in s.bulks:
		if absf(float(p.data.y0) - low) < 0.5 and absf(float(p.data.x) - front) < 0.3:
			for d: float in Shaped.doors_of(p.data):
				shut.append(Rect2(front - 1.15, d - 0.55, 1.4, 1.1))
		if mess and absf(float(p.data.y0) - low) < 0.5 and absf(float(p.data.x) - from) < 0.3:
			for d: float in Shaped.doors_of(p.data):
				shut.append(Rect2(from - 0.2, d - 0.55, 1.3, 1.1))
	for p in more:
		if p.item == "cannon" and absf(p.xf.origin.y - Shaped.KEEL.x * 0.5 - low - 0.5) < 0.9:
			shut.append(Rect2(p.xf.origin.x - 0.65, minf(p.xf.origin.z, 0.0) - 1.1 if p.xf.origin.z < 0.0 else p.xf.origin.z - 1.5, 1.3, 2.6))
	for p in s.other:
		if p.data.form == "balcony" and not p.data.get("only", false) and absf(float(p.data.y) - low) < 0.4:
			for d: Dictionary in p.data.get("doors", []):
				var in_ := Vector2(d.p[0], d.p[1]) + Vector2(p.xf.origin.x, p.xf.origin.z)
				var n := -Vector2(d.x[1], -float(d.x[0]))
				shut.append(Rect2(in_, Vector2.ZERO).expand(in_ + n * 1.35).grow(0.48))
			if p.data.has("walls"):
				shut.append(Rect2(back - 1.0, -0.7, 1.7, 1.4))  # проход в галерею
	for m in mast_xs():
		shut.append(Rect2(m - 0.3, -0.3, 0.6, 0.6))
	var out_ := []
	if captain:
		# Рундуки во всю корму под окнами: расступаются у двери на балкон и у прохода в галерею.
		var half := Shaped.breadth(s.stations[0], low + 0.25) - 0.18
		var gap := 0.0
		for p in s.other:
			if p.data.form == "balcony" and not p.data.get("only", false) and absf(float(p.data.y) - low) < 0.4:
				if p.data.has("walls"):
					gap = maxf(gap, minf(Shaped.breadth(s.stations[0], low + float(p.data.get("tall", 2.0)) * 0.5) - 0.7, 1.75) + 0.12)
				for d: Dictionary in p.data.get("doors", []):
					if p.xf.origin.x + float(d.p[0]) < float(s.stations[0].x) + 0.1:
						gap = maxf(gap, absf(p.xf.origin.z + float(d.p[1])) + float(d.w) * 0.5 + 0.16)
		var bits := [[-half, half]] if gap == 0.0 else [[-half, -gap], [gap, half]]
		for b: Array in bits:
			var wide := float(b[1]) - float(b[0])
			if wide > 0.55:
				var size := Vector3(wide, Builtin.SIZE.locker.y, Builtin.SIZE.locker.z)
				var at := Vector3(back + 0.02 + size.z * 0.5, Shaped.KEEL.x * 0.5 + low + size.y * 0.5, (float(b[0]) + float(b[1])) * 0.5)
				out_.append(["plank", Transform3D(Basis(Vector3.UP, PI * 0.5), at), size, {"form": "joinery", "kind": "locker", "keel": s.rid}])
				shut.append(Rect2(back - 0.5, b[0], size.z + 0.72, wide))
	var set_ := func(item: String, x: float, z_: float, turn: float) -> bool:
		var built: bool = Builtin.SIZE.has(item)
		var size: Vector3 = Builtin.SIZE[item] if built else Items.get_def(item).part.size
		var h := Vector2(size.x, size.z) * 0.5 if absf(cos(turn)) > 0.5 else Vector2(size.z, size.x) * 0.5
		if x - h.x < back or x + h.x > front - 0.12:
			return false
		for u: float in [x - h.x, x + h.x]:
			var st := s.stations[Yard._segment(s, u)]
			for v: float in [0.1, minf(size.y, 1.8)]:
				if absf(z_) + h.y > Shaped.breadth(st, low + v) - 0.17:
					return false
		if size.y > 1.3 and s.skins.any(func(p: Build.Piece) -> bool: return p.data.has("pane") and p.xf.origin.z * z_ > 0.0 and int(p.data.side) != 0 and absf(p.xf.origin.x - x) < h.x + 0.45 and p.xf.origin.y > low and p.xf.origin.y < low + 2.2):
			return false  # высокое окон не заслоняет
		var r := Rect2(x - h.x, z_ - h.y, h.x * 2.0, h.y * 2.0)
		if shut.any(func(k: Rect2) -> bool: return k.intersects(r)):
			return false
		shut.append(r)
		out_.append([item, Transform3D(Basis(Vector3.UP, turn), Vector3(x, Shaped.KEEL.x * 0.5 + low + size.y * 0.5, z_)), size])
		if built:
			out_[-1][0] = "plank"
			out_[-1].append({"form": "joinery", "kind": item, "keel": s.rid})
		return true
	# У борта: от кормы к носу, вплотную к обшивке, сколько даёт завал.
	var along := func(item: String, turn: Callable, sides: Array) -> bool:
		var full: Vector3 = Builtin.SIZE[item] if Builtin.SIZE.has(item) else Items.get_def(item).part.size
		var deep: float = (full.z if absf(cos(turn.call(1.0) as float)) > 0.5 else full.x) * 0.5
		var x := back + 0.2
		while x < front:
			for e: float in sides:
				var half := Shaped.breadth(s.stations[Yard._segment(s, x)], low + 0.1)
				var z_ := half
				while z_ > maxf(half - deep - 0.60, 0.45):  # только вплотную к борту, а не вторым рядом
					if set_.call(item, x, z_ * e, turn.call(e)):
						return true
					z_ -= 0.06
			x += 0.15
		return false
	if not mess:
		along.call("bed", func(_e: float) -> float: return PI * 0.5, [-1.0, 1.0])
	var mid := false
	if Shaped.breadth(s.stations[Yard._segment(s, (back + front) * 0.5)], low + 0.5) > 2.9:
		for k in 14:
			for z_: float in [1.35, -1.35, 0.0] if mess else [0.0]:
				mid = mid or set_.call("table", back + (1.3 if mess else 2.0) + k * 0.2, z_, PI * 0.5)
	if mid or along.call("table", func(_e: float) -> float: return 0.0, [1.0, -1.0]):
		var c: Vector3 = (out_[-1][1] as Transform3D).origin
		var spots := [[Vector2(-0.85, 0), PI * 0.5], [Vector2(0.85, 0), -PI * 0.5]] if mid else [[Vector2(0, -0.72 * signf(c.z)), 0.0 if c.z > 0.0 else PI]]
		if mess:
			for e: float in [-1.0, 1.0]:
				var by := Vector2(c.x + 0.66 * e, c.z) if mid else Vector2(c.x, c.z + 0.66 * e)
				if not set_.call("bench", by.x, by.y, PI * 0.5 if mid else 0.0):
					# Лавке тесно: по стулу, где пускает проход.
					for k: float in [0.35, -0.35, 0.0]:
						if set_.call("chair", by.x + (0.0 if mid else k), by.y + (k if mid else 0.0), (-PI * 0.5 * e) if mid else (0.0 if e < 0.0 else PI)):
							break
		else:
			for e: Array in spots:
				if set_.call("chair", c.x + (e[0] as Vector2).x, c.z + (e[0] as Vector2).y, e[1]) and not captain:
					break
	var inward := func(e: float) -> float: return PI if e > 0.0 else 0.0
	along.call("chest", inward, [1.0, -1.0])
	if captain:
		along.call("desk", inward, [-1.0, 1.0])
		along.call("cupboard", inward, [1.0, -1.0])
	if mess:
		along.call("chest", inward, [-1.0, 1.0])
		along.call("cupboard", inward, [1.0, -1.0])
	return out_


# --- краска


## Какой краской покрыть деталь: {paint, lining, paints}. Пусто - не красят.
func coat(p: Build.Piece, crown: Dictionary, line: int) -> Dictionary:
	var c: Dictionary = o.paint
	var got := {}
	match str(p.data.get("form", "")):
		"skin":
			var row := int(p.data.row)
			var key := "side"
			if row >= 1000:
				key = "edge" if row == 1000 else "up"
			else:
				var top := int(crown.get(_span(p), 0))
				var raised := not zone_at(z, p.xf.origin.x).is_empty() or int(p.data.side) == 0 and on(o, "aft")
				if row >= top and s.len() > 9.0:
					key = "edge"
				elif int(p.data.side) != 0 and str(c.get("gun", "")) != "" and _banded().has(row):
					key = "gun"
				elif raised and row > line:
					key = "up"
				elif row >= line - (3 if s.len() > 9.0 else 1) and row <= line:
					key = "belt"
				elif row < _wet:
					key = "low"
			got = {"paint": c[key], "lining": "#" + str(c["in"]) if str(c["in"]) != "" else ""}
		"port":
			got = {"paints": _tones({"frame": c.rail} if p.data.has("pane") else {"lid": c.lid, "frame": c.trim})}
		"cap", "keel", "rudder":
			got = {"paint": c.edge if p.data.has("crest") else c.trim}
		"stern":
			got = {"paints": _tones({"post": c.rail, "rim": c.trim, "board": c.trim})}
		"balcony", "turret":
			got = {"paints": _tones({"leg": c.rail, "arch": c.rail, "post": c.rail, "rim": c.trim, "knee": c.trim, "wall": c.up, "frieze": c.rail, "cornice": c.trim})}
		"deck":
			got = {"paint": c.deck}
		"":
			if p.item == "mast":
				got = {"paint": c.mast}
	for k: String in got.keys():
		if got[k] is String and got[k] == "" or got[k] is Dictionary and (got[k] as Dictionary).is_empty():
			got.erase(k)
	return got


var _bands: Dictionary = {}
var _wet := 0  # до какого пояса красят днище, см. belts


## Нижний пояс каждого ряда пушечных портов.
func _stripes() -> Array:
	var out_ := []
	for p in s.skins:
		if p.data.form == "port" and not p.data.has("pane") and not out_.has(int(p.data.row)):
			out_.append(int(p.data.row))
	return out_


## Пояса, которые красят полосой: сами порты и по одному сверху и снизу.
func _banded() -> Dictionary:
	if _bands.is_empty():
		_bands[-1] = true
		for r: int in _stripes():
			for k in port_rows() + 2:
				_bands[r - 1 + k] = true
	return _bands


static func _tones(d: Dictionary) -> Dictionary:
	for k: String in d.keys():
		if d[k] == "":
			d.erase(k)
	return d


func _span(p: Build.Piece) -> int:
	return Yard._segment(s, (float(p.data.at[0]) + float(p.data.at[1])) * 0.5) * 2 + (1 if int(p.data.side) > 0 else 0) if int(p.data.side) != 0 else 9999


## Верхний пояс борта в каждом пролёте и ряд, по которому идёт цветной пояс: [верх, ряд].
func belts() -> Array:
	_wet = _belt(Yard._segment(s, 0.0), float(o.draw) + 0.1) if o.has("draw") else int(s.rows() * 0.42)
	_bands = {}
	var crown := {}
	var low := {}
	for p in s.skins:
		if p.data.form == "skin" and int(p.data.row) < 1000:
			var k := _span(p)
			crown[k] = maxi(int(crown.get(k, 0)), int(p.data.row))
			if int(p.data.side) != 0 and absf(p.xf.origin.x) < s.len() * 0.12:
				low[k] = maxi(int(low.get(k, 0)), int(p.data.row))
	return [crown, int(low.values().min()) if not low.is_empty() else s.rows()]


## Красят то, что стоит, и то, что ещё встанет. Одно ведро краски - Paint.DROP частей.
func _paint() -> void:
	if not on(o, "paint"):
		return
	var b := belts()
	var crown: Dictionary = b[0]
	var line: int = b[1]
	for p: Build.Piece in s.skins + s.decks + s.other + s.masts + [s.keel]:
		var want := coat(p, crown, line)
		if want.is_empty():
			continue
		var same := true
		for k: String in want:
			if want[k] is Dictionary:
				for e: String in want[k]:
					same = same and str((p.data.get(k, {}) as Dictionary).get(e, "")) == str(want[k][e])
			else:
				same = same and str(p.data.get(k, "")) == str(want[k])
		if same:
			have.paint = int(have.paint) + 1
			continue
		var tone: String = want.get("paint", want.get("lining", (want.get("paints", {"x": ""}) as Dictionary).values()[0]))
		(out.paint as Array).append({"op": "paint", "st": "paint", "id": p.id, "item": p.item, "xf": world * p.xf, "size": p.size, "data": want, "need": {}, "tone": tone, "ph": 0 if p.id >= 0 else 9, "x": p.xf.origin.x, "y": p.xf.origin.y, "z": p.xf.origin.z})
	if str(o.paint.sail) != "":
		(out.paint as Array).append({"op": "canvas", "st": "paint", "item": "sailcloth", "xf": world, "size": Vector3.ONE, "data": {"c": o.paint.sail}, "need": {}, "tone": o.paint.sail, "ph": 1, "x": 0.0, "y": 0.0, "z": 0.0})
