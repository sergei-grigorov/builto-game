class_name Kinds
## Каталог судов 15-18 веков: каждый вид - строка данных, из неё складывается обычный заказ Draft. Своего кода у вида нет: что
## построит отряд, то и на картинке, и любую строчку заказа потом можно поменять.
## l - длина по палубе, b - ширина, м. d - настилы над килем, первый - пол трюма. r - насколько борт выше верхней палубы.
## a, f - ярусы кормы и бака: доли длины; число с минусом - просто приподнятый борт, на столько метров. k - нос с площадкой.
## m - мачты от носа: [место, высота от киля, вид: см. Rigging.KINDS]. j - бушприт. p - пушек на борт по палубам снизу вверх.
## draw - осадка, м: от неё балласт и ватерлиния, у образцов она в чертеже. sort - trade, war, fish. age - века [с какого, по какой].
## land - чьи берега: english, dutch, french, iberia, north, south, west; нет поля - ходят всюду.
## g - галереи [этажей, пролётов с борта]. u - обводы. c - раскраска. n - людей в команде. base - образец Shipwright вместо d.

static var GROUPS: Array = Lang.deep([["boats", "Мелкие"], ["one", "Одна мачта"], ["two", "Две-три мачты"], ["early", "Старинные"], ["south", "Южные"], ["trade", "Торговые"], ["war", "Военные"], ["line", "Линейные"]])

static var NAME: Dictionary = Lang.deep({
	"boat": "Ялик", "dinghy": "Шлюпка", "gig": "Гичка", "barge": "Шлюпочный катер", "boat7": "Парусная лодка", "longboat": "Баркас",
	"sloop": "Шлюп", "cutter": "Тендер", "bermuda": "Бермудский шлюп", "hoy": "Хой", "smack": "Смак",
	"yawl": "Йол", "ketch": "Кеч", "bomb": "Бомбардирский кеч", "lugger": "Люггер", "schooner": "Шхуна", "topschooner": "Марсельная шхуна", "brigantine": "Бригантина", "snow": "Снау", "brig": "Торговый бриг", "warbrig": "Военный бриг, 14 пушек", "warbrig18": "Военный бриг, 18 пушек", "galliot": "Галиот",
	"cog": "Ког", "caravel": "Каравелла", "redonda": "Каравелла-редонда", "carrack": "Каракка", "galleon1": "Малый галеон", "galleon": "Большой галеон", "fluyt": "Флейт", "pinnace": "Пинас",
	"xebec": "Шебека", "felucca": "Фелюга", "galley": "Полугалера",
	"bark": "Барк", "cat": "Угольщик", "merchant": "Торговый корабль",
	"corvette": "Корвет", "frigate28": "Фрегат, 28 пушек", "frigate38": "Фрегат, 38 пушек", "frigate44": "Фрегат, 44 пушки",
	"indiaman": "Индиаман, 2 палубы", "indiaman3": "Индиаман, 3 палубы", "indiaman4": "Индиаман, 4 палубы",
	"liner50": "Линейный 4-го ранга", "liner64": "Линейный 3-го ранга, малый", "liner74": "Линейный 3-го ранга", "liner80": "Линейный 3-го ранга, большой", "liner2": "Линейный 2-го ранга", "liner1": "Линейный 1-го ранга",
})

const LIST: Dictionary = {
	"boat": {"s": "boats", "base": "boat", "n": 2, "draw": 0.28, "sort": "fish", "age": [15, 18]},
	"gig": {"s": "boats", "base": "gig", "n": 6, "draw": 0.30, "c": "white", "sort": "war", "age": [18, 18]},
	"barge": {"s": "boats", "base": "barge", "n": 10, "draw": 0.40, "c": "sea", "sort": "war", "age": [17, 18]},
	"dinghy": {"s": "boats", "base": "dinghy", "n": 6, "draw": 0.30, "sort": "fish", "age": [15, 18]},
	"boat7": {"s": "boats", "base": "sloop", "n": 4, "draw": 0.40, "sort": "trade", "age": [15, 18]},
	"longboat": {"s": "boats", "base": "longboat", "n": 12, "draw": 0.35, "sort": "fish", "age": [16, 18]},
	"sloop": {"s": "one", "l": 14.0, "b": 4.6, "d": [0.32, 3.0], "r": 0.5, "a": [-0.28, 0.26], "m": [[0.10, 15.5, "gaff"]], "j": 5.0, "u": 0, "n": 8, "c": "warm", "draw": 1.80, "sort": "trade", "age": [17, 18], "land": ["english", "west"]},
	"cutter": {"s": "one", "l": 18.0, "b": 6.6, "d": [0.42, 3.4], "r": 1.10, "a": [-0.28, 0.24], "m": [[0.10, 21.5, "topgaff"]], "j": 8.0, "u": 2, "p": [4], "n": 30, "c": "sea", "draw": 1.90, "sort": "war", "age": [18, 18], "land": ["english"]},
	"bermuda": {"s": "one", "l": 18.5, "b": 5.6, "d": [0.42, 3.4], "r": 1.10, "a": [-0.56, 0.32], "m": [[0.14, 21.5, "leg"]], "j": 8.5, "u": 2, "p": [2], "n": 24, "c": "white", "draw": 1.90, "sort": "trade", "age": [17, 18], "land": ["west"]},
	"hoy": {"s": "one", "l": 15.0, "b": 5.2, "d": [0.36, 2.71], "r": 0.45, "f": [-0.28, 0.22], "m": [[0.16, 14.0, "gaff"]], "j": 4.0, "u": 1, "n": 5, "c": "tar", "draw": 1.50, "sort": "trade", "age": [15, 18], "land": ["english", "dutch"]},
	"smack": {"s": "one", "l": 13.0, "b": 4.4, "d": [0.32, 2.8], "r": 0.42, "m": [[0.08, 13.0, "topgaff"]], "j": 5.0, "u": 1, "n": 5, "c": "olive", "draw": 1.70, "sort": "fish", "age": [17, 18], "land": ["english", "north"]},
	"yawl": {"s": "two", "l": 12.0, "b": 4.2, "d": [0.32, 2.67], "r": 0.42, "m": [[0.12, 13.5, "topgaff"], [-0.40, 7.5, "gaff"]], "j": 4.5, "u": 2, "n": 4, "c": "sea", "draw": 1.30, "sort": "fish", "age": [18, 18]},
	"ketch": {"s": "two", "l": 17.0, "b": 5.4, "d": [0.4, 3.45], "r": 0.7, "a": [-0.56, 0.26], "f": [-0.28, 0.24], "m": [[0.13, 17.0, ""], [-0.27, 12.5, "gaff"]], "j": 5.0, "u": 1, "n": 9, "c": "warm", "draw": 2.00, "sort": "trade", "age": [17, 18], "land": ["english", "dutch"]},
	"bomb": {"s": "two", "l": 28.0, "b": 8.4, "d": [0.6, 4.75], "r": 1.10, "a": [0.26], "k": true, "f": [0.17], "m": [[0.0, 26.5, ""], [-0.31, 18.5, "gaff"]], "j": 8.0, "u": 1, "p": [4], "n": 60, "c": "yellow", "fig": "figure_eagle", "draw": 2.80, "sort": "war", "age": [17, 18], "land": ["english", "french"]},
	"lugger": {"s": "two", "l": 21.4, "b": 5.6, "d": [0.42, 3.35], "r": 1.10, "m": [[0.29, 16.5, "lug"], [0.0, 18.5, "lug"], [-0.38, 11.5, "lug"]], "j": 6.0, "u": 2, "p": [3], "n": 50, "c": "tar", "draw": 1.90, "sort": "fish", "age": [18, 18], "land": ["french", "english"]},
	"schooner": {"s": "two", "l": 15.4, "b": 4.9, "d": [0.36, 3.1], "r": 0.6, "a": [-0.28, 0.30], "m": [[0.18, 15.0, "gaff"], [-0.12, 16.0, "gaff"]], "j": 5.5, "u": 2, "n": 25, "c": "white", "draw": 1.90, "sort": "trade", "age": [18, 18], "land": ["west", "english"]},
	"topschooner": {"s": "two", "l": 24.0, "b": 6.6, "d": [0.45, 3.6], "r": 1.10, "a": [-0.42, 0.26], "m": [[0.18, 23.0, "topgaff"], [-0.13, 23.0, "gaff"]], "j": 9.0, "u": 2, "p": [6], "n": 45, "c": "dark", "draw": 1.95, "sort": "trade", "age": [18, 18], "land": ["west"]},
	"brigantine": {"s": "two", "l": 21.0, "b": 6.2, "d": [0.44, 3.55], "r": 1.10, "a": [0.25], "f": [-0.28, 0.22], "m": [[0.21, 19.5, ""], [-0.13, 20.5, "gaff"]], "j": 7.0, "u": 0, "p": [3], "n": 20, "c": "green", "draw": 1.95, "sort": "trade", "age": [16, 18], "land": ["english", "south", "french"]},
	"snow": {"s": "two", "l": 27.0, "b": 7.8, "d": [0.55, 4.9], "r": 1.10, "a": [0.28], "f": [0.18], "k": true, "m": [[0.21, 24.5, ""], [-0.13, 26.5, "snow"]], "j": 8.5, "u": 1, "p": [5], "g": [1, 1], "n": 35, "c": "blue", "fig": "figure_horse", "draw": 2.80, "sort": "trade", "age": [17, 18], "land": ["english", "north", "french"]},
	"brig": {"s": "two", "l": 22.0, "b": 6.8, "d": [0.48, 4.5], "r": 0.85, "a": [0.27], "f": [-0.28, 0.24], "m": [[0.22, 20.5, ""], [-0.15, 21.5, ""]], "j": 7.0, "u": 1, "g": [1, 1], "n": 14, "c": "warm", "draw": 2.60, "sort": "trade", "age": [18, 18], "land": ["english", "north", "french"]},
	"warbrig": {"s": "two", "l": 24.1, "b": 7.7, "d": [0.55, 4.65], "r": 1.10, "m": [[0.22, 23.5, ""], [-0.15, 25.0, ""]], "j": 9.0, "u": 2, "p": [7], "n": 90, "c": "yellow", "fig": "figure_eagle", "draw": 2.70, "sort": "war", "age": [18, 18], "land": ["english", "french"]},
	"warbrig18": {"s": "two", "l": 30.5, "b": 9.3, "d": [0.6, 2.95, 5.35], "r": 1.12, "m": [[0.22, 28.5, ""], [-0.15, 30.5, ""]], "j": 10.5, "u": 2, "p": [9], "n": 121, "c": "check", "fig": "figure_eagle", "draw": 3.00, "sort": "war", "age": [18, 18], "land": ["english", "french"]},
	"galliot": {"s": "two", "l": 19.0, "b": 5.6, "d": [0.42, 3.0], "r": 0.6, "a": [-0.42, 0.24], "f": [-0.28, 0.20], "m": [[0.10, 17.0, "topgaff"], [-0.34, 10.5, "lateen"]], "j": 6.0, "u": 3, "n": 6, "c": "olive", "draw": 1.60, "sort": "trade", "age": [17, 18], "land": ["dutch", "north"]},
	"cog": {"s": "early", "l": 23.3, "b": 7.6, "d": [0.5, 4.05], "r": 0.95, "a": [0.26], "m": [[0.02, 22.0, "cog"]], "u": 1, "n": 18, "c": "plain", "draw": 2.20, "sort": "trade", "age": [13, 15], "land": ["north", "dutch"]},
	"caravel": {"s": "early", "l": 15.2, "b": 4.85, "d": [0.36, 3.15], "r": 0.72, "a": [0.34], "m": [[0.12, 14.0, "lateen"], [-0.20, 13.0, "lateen"]], "u": 0, "n": 24, "c": "plain", "draw": 1.90, "sort": "trade", "age": [15, 16], "land": ["iberia"]},
	"redonda": {"s": "early", "l": 20.0, "b": 6.0, "d": [0.45, 3.65], "r": 0.8, "a": [0.34], "f": [-0.42, 0.18], "m": [[0.27, 15.0, "cog"], [0.0, 18.0, "lateen"], [-0.30, 14.0, "lateen"]], "j": 4.5, "u": 0, "n": 30, "c": "red", "draw": 2.10, "sort": "trade", "age": [15, 16], "land": ["iberia"]},
	"carrack": {"s": "early", "l": 25.0, "b": 8.0, "d": [0.55, 4.45], "r": 1.10, "a": [0.42, 0.20], "f": [0.22, 0.15], "m": [[0.27, 19.0, "cog"], [-0.02, 25.0, "", 2], [-0.32, 17.0, "lateen"]], "j": 6.0, "u": 1, "p": [3], "n": 40, "c": "red", "draw": 2.40, "sort": "trade", "age": [15, 16], "land": ["iberia", "south"]},
	"galleon1": {"s": "early", "l": 28.0, "b": 8.0, "d": [0.60, 2.95, 5.30], "r": 1.10, "a": [0.40, 0.19], "f": [0.17], "k": true, "m": [[0.26, 22.0, ""], [0.0, 25.5, ""], [-0.30, 18.0, "mizzen"]], "j": 8.0, "u": 0, "p": [0, 7], "g": [1, 1], "n": 90, "c": "royal", "fig": "figure_dragon", "draw": 3.10, "sort": "trade", "age": [16, 17], "land": ["iberia", "english"]},
	"galleon": {"s": "early", "l": 38.0, "b": 10.1, "d": [0.70, 3.05, 5.40, 7.75], "r": 1.10, "a": [0.42, 0.26, 0.13], "f": [0.17], "k": true, "m": [[0.27, 30.0, ""], [0.02, 34.0, ""], [-0.28, 25.0, "mizzen"]], "j": 11.0, "u": 0, "p": [0, 11, 9], "g": [3, 2], "n": 180, "c": "royal", "fig": "figure_dragon", "draw": 3.90, "sort": "war", "age": [16, 17], "land": ["iberia"]},
	"fluyt": {"s": "early", "l": 30.7, "b": 7.4, "d": [0.6, 4.95], "r": 1.10, "a": [0.26], "m": [[0.27, 22.5, ""], [0.0, 26.0, ""], [-0.31, 17.5, "mizzen"]], "j": 8.0, "u": 3, "p": [3], "g": [1, 1], "n": 15, "c": "green", "draw": 2.80, "sort": "trade", "age": [17, 18], "land": ["dutch", "north"]},
	"pinnace": {"s": "early", "l": 28.3, "b": 7.6, "d": [0.6, 3.0, 5.4], "r": 1.10, "a": [0.36, 0.17], "f": [0.17], "k": true, "m": [[0.26, 24.0, ""], [0.0, 27.0, ""], [-0.30, 19.0, "mizzen"]], "j": 8.0, "u": 2, "p": [6], "g": [2, 1], "n": 60, "c": "blue", "fig": "figure_eagle", "draw": 3.20, "sort": "trade", "age": [17, 17], "land": ["dutch", "north"]},
	"xebec": {"s": "south", "l": 31.0, "b": 6.9, "d": [0.5, 3.5], "r": 1.10, "a": [0.26], "m": [[0.27, 19.5, "lateen"], [-0.02, 22.5, "lateen"], [-0.31, 15.5, "lateen"]], "j": 6.0, "u": 2, "p": [8], "n": 90, "c": "red", "draw": 2.05, "sort": "war", "age": [17, 18], "land": ["south", "iberia"]},
	"felucca": {"s": "south", "l": 14.0, "b": 4.2, "d": [0.32, 2.67], "r": 0.42, "m": [[0.20, 11.0, "lateen"], [-0.14, 11.0, "lateen"]], "u": 2, "n": 10, "c": "white", "draw": 1.30, "sort": "trade", "age": [15, 18], "land": ["south", "iberia"]},
	"galley": {"s": "south", "l": 30.0, "b": 5.6, "d": [0.0, 2.3], "r": 0.50, "a": [0.15], "m": [[0.24, 14.0, "lateen"], [-0.06, 16.0, "lateen"]], "u": 2, "n": 110, "c": "red", "draw": 1.15, "oars": [9.0, -8.5], "boats": [], "sort": "war", "age": [16, 18]},
	"bark": {"s": "trade", "l": 30.0, "b": 8.0, "d": [0.6, 2.95, 5.35], "r": 0.95, "a": [0.25], "f": [-0.42, 0.22], "m": [[0.27, 25.5, ""], [0.0, 28.0, ""], [-0.31, 21.0, "gaff"]], "j": 8.0, "u": 1, "g": [1, 1], "n": 22, "c": "green", "draw": 3.10, "sort": "trade", "age": [17, 18], "land": ["english", "french"]},
	"cat": {"s": "trade", "l": 32.0, "b": 8.9, "d": [0.7, 3.3, 5.7], "r": 0.95, "a": [-0.56, 0.30], "f": [-0.28, 0.22], "m": [[0.29, 25.5, ""], [0.0, 29.0, ""], [-0.30, 21.5, "cross"]], "j": 9.0, "u": 1, "n": 18, "c": "tar", "draw": 3.35, "sort": "trade", "age": [18, 18], "land": ["english", "north"]},
	"merchant": {"s": "trade", "l": 35.0, "b": 9.4, "d": [0.7, 3.95, 6.35], "r": 1.10, "a": [0.30], "f": [0.17], "k": true, "m": [[0.27, 28.0, ""], [0.0, 31.5, ""], [-0.30, 24.0, "cross"]], "j": 10.0, "u": 1, "p": [0, 7], "g": [1, 2], "n": 50, "c": "blue", "fig": "figure_horse", "draw": 3.90, "sort": "trade", "age": [17, 18]},
	"corvette": {"s": "war", "l": 29.4, "b": 8.3, "d": [0.6, 2.95, 5.35], "r": 1.10, "a": [0.24], "f": [0.16], "k": true, "m": [[0.27, 26.0, ""], [0.0, 29.0, ""], [-0.29, 22.0, "cross"]], "j": 9.0, "u": 2, "p": [8], "g": [1, 1], "n": 125, "c": "yellow", "fig": "figure_eagle", "draw": 3.00, "sort": "war", "age": [18, 18], "land": ["french", "english"]},
	"indiaman": {"s": "trade", "base": "indiaman", "n": 100, "c": "blue", "sort": "trade", "age": [17, 18], "land": ["english", "dutch", "french"]},
	"indiaman3": {"s": "trade", "base": "indiaman3", "n": 130, "c": "check", "sort": "trade", "age": [18, 18], "land": ["english", "dutch"]},
	"indiaman4": {"s": "trade", "base": "indiaman4", "n": 160, "c": "yellow", "sort": "trade", "age": [18, 18], "land": ["english"]},
	"frigate28": {"s": "war", "base": "frigate28", "n": 200, "c": "yellow", "sort": "war", "age": [18, 18], "land": ["english", "french"]},
	"frigate38": {"s": "war", "base": "frigate38", "n": 284, "c": "check", "sort": "war", "age": [18, 18], "land": ["english", "french"]},
	"frigate44": {"s": "war", "base": "frigate44", "n": 450, "c": "white2", "sort": "war", "age": [18, 18], "land": ["west"]},
	"liner50": {"s": "line", "base": "liner50", "n": 350, "c": "yellow", "sort": "war", "age": [17, 18], "land": ["english", "dutch"]},
	"liner64": {"s": "line", "base": "liner64", "n": 500, "c": "yellow", "sort": "war", "age": [18, 18], "land": ["english", "dutch", "french"]},
	"liner74": {"s": "line", "base": "liner74", "n": 650, "c": "check", "sort": "war", "age": [18, 18], "land": ["english", "french"]},
	"liner80": {"s": "line", "base": "liner80", "n": 750, "c": "blue", "sort": "war", "age": [18, 18], "land": ["french", "iberia"]},
	"liner2": {"s": "line", "base": "liner2", "n": 750, "c": "yellow", "sort": "war", "age": [17, 18], "land": ["english"]},
	"liner1": {"s": "line", "base": "liner1", "n": 850, "c": "check", "sort": "war", "age": [17, 18], "land": ["english"]},
}


static func of(group: String) -> Array:
	return LIST.keys().filter(func(k: String) -> bool: return LIST[k].s == group)


## Готовый заказ этого вида.
static func order(kind: String, l := 0.0) -> Dictionary:
	var c: Dictionary = LIST[kind]
	if l > 0.0 and c.has("l") and absf(l - float(c.l)) > 0.05:
		c = resized(c, l)
	if c.has("base"):
		var q := Draft.model(c.base, l)
		q.kind = kind
		q.souls = int(c.n)
		if c.has("c"):
			q.paint = (Draft.DRESS[c.c][1] as Dictionary).duplicate()
		return q
	var L := float(c.l)
	var o := Draft.model("galleon" if L > 26.0 else "brig" if L >= 16.0 else "ketch", L)
	o.boats = c.boats if c.has("boats") else [] if L < 16.0 else [["dinghy", "boom"]] if L < 20.0 else Boats.order({"l": L, "masts": c.m, "guns": (c.get("p", []) as Array).filter(func(n: int) -> bool: return n > 0).size()}) if c.s != "early" else [["dinghy", "boom"]] if L > 24.0 else []
	var decks: Array = (c.d as Array).slice(1)
	var top := float(decks[-1])
	var h := snappedf(top + float(c.r), 0.01)
	var paint: Dictionary = (Draft.DRESS[c.get("c", "warm")][1] as Dictionary).duplicate()
	o.merge({"kind": kind, "souls": int(c.n), "draw": float(c.draw), "model": "", "l": L, "w": snappedf(float(c.b) * 0.5, 0.01), "h": h, "hull": int(c.get("u", 0)), "floor": float(c.d[0]), "decks": decks.duplicate(), "sprit": float(c.get("j", 0.0)), "figure": str(c.get("fig", "figure_dragon")), "gap": 1, "gal": {}, "towers": [], "paint": paint, "square": true, "boom": true, "jibs": c.has("j"), "crest": c.has("g"), "wales": L > 13.0}, true)
	for st: String in ["aft", "fore"]:
		var list: Array = c.get(st[0], [])
		var out := []
		if not list.is_empty() and float(list[0]) < 0.0:
			out.append({"up": -float(list[0]), "len": float(list[1])})
		else:
			for i in list.size():
				out.append({"up": snappedf(top + Draft.HEAD * (i + 1) + Draft.LIP - h, 0.01), "len": float(list[i])})
		var bare := out.is_empty()
		if bare:
			out.append({"up": Yard.BELT, "len": 0.24})
		for i in out.size():
			out[i].merge(Draft.room_of(st))
			if st == "fore":
				out[i].beak = bool(c.get("k", false)) and not bare
			elif not bare and L > 16.0:
				out[i].side = 3 if L < 24.0 else 4
				out[i].doors = 4 if i == 0 and L > 20.0 else 1
		o[st] = out
	o.masts = (c.m as Array).map(func(q: Array) -> Array: return q.duplicate())
	var guns_: Array = c.get("p", [])
	o.ports = range(decks.size()).map(func(i: int) -> int: return int(guns_[i - decks.size() + guns_.size()]) if i - decks.size() + guns_.size() >= 0 else 0)
	if not guns_.is_empty():
		o.pitch = snappedf(maxf(1.18, 0.81 * L / float(guns_.max()) / maxi(1, roundi(0.81 * L / float(guns_.max()) / 1.45))), 0.01)  # между портами шпангоут и простенок
	var house := c.has("a") and float(c.a[0]) > 0.0
	if c.has("g") and house:
		var fs := Draft.stern_floors(o, L).slice(-int(c.g[0]))
		for i in fs.size():
			o.gal[fs[i][0]] = Draft.gallery("open" if i == fs.size() - 1 else "shut", int(c.g[1]))
	var none := ["inner", "scaf", "tower"]
	if c.has("oars"):
		# Банки через метр по обе стороны прохода, мимо мачт.
		var x := float(c.oars[0])
		while x > float(c.oars[1]):
			if not (c.m as Array).any(func(q: Array) -> bool: return absf(float(q[0]) * L - x) < 0.75):
				o.oars.append(snappedf(x, 0.05))
			x -= 1.0
	else:
		none.append("oars")
	if (o.boats as Array).is_empty():
		none.append("davit")
	if float(c.d[0]) <= 0.0:
		none.append("hold")
	if not c.has("a"):
		none.append("aft")
	if not c.has("f"):
		none.append("fore")
	if not house:
		none.append("cabin")
	if (o.gal as Dictionary).is_empty():
		none.append("gallery")
	if not c.has("j"):
		none.append("sprit")
		if o.masts.size() < 2:
			none.append("stays")
	if not c.has("fig"):
		none.append("figure")
	if guns_.is_empty():
		none.append_array(["ports", "guns"])
	if L < 16.0:
		none.append_array(["carve", "bulk"])
	o.none = none
	return o


## Та же строка на другую длину: ширина, рангоут и число пушек - по длине, а рост под палубой прежний, поэтому короткому судну
## достаётся одной палубой меньше.
static func resized(c: Dictionary, l: float) -> Dictionary:
	var q := c.duplicate(true)
	var f := l / float(c.l)
	q.l = l
	var d: Array = q.d
	var most := 1 + (1 if l < 27.0 else 2 if l < 36.0 else 3 if l < 50.0 else 4)
	while d.size() > maxi(2, most):
		d.remove_at(1)
		var down := float(d[1]) - float(c.d[1])
		for i in range(1, d.size()):
			d[i] = snappedf(float(d[i]) - down, 0.05)
		if q.has("p") and (q.p as Array).size() >= d.size():
			(q.p as Array).pop_front()
	var h := float(d[-1]) + float(c.r)
	q.b = snappedf(clampf(float(c.b) * f, h * 1.30, maxf(h * 1.35, l * 0.42)), 0.1)
	for m: Array in q.m:
		m[1] = snappedf(maxf(float(m[1]) * f, h + 3.5), 0.5)
	if q.has("j"):
		q.j = snappedf(float(c.j) * f, 0.1)
	if q.has("p"):
		q.p = (q.p as Array).map(func(n: int) -> int: return maxi(1, roundi(n * f)) if n > 0 else 0)
	if q.has("oars"):
		q.oars = [float(c.oars[0]) * f, float(c.oars[1]) * f]
	q.draw = snappedf(minf(float(c.draw) * clampf(f, 0.75, 1.25), h * 0.62), 0.05)
	q.n = maxi(2, roundi(float(c.n) * f * f))
	return q


## Осадка, м: от верха киля до воды у судна в балласте.
static func draught(kind: String) -> float:
	var c: Dictionary = LIST[kind]
	return float(c.draw) if c.has("draw") else float(Shipwright.PLANS[c.base].get("draw", 1.0))


## Наименьшая глубина, где такое судно ходит: киль и треть метра под ним. Длинное на волне клюёт носом и кормой ниже, ему запас больше.
static func deep(kind: String) -> float:
	var l := size(kind).x
	var d := draught(kind)
	# Длинное и мелко сидящее волна качает сильнее, чем глубокое той же длины: у флейта киль уходил на треть метра ниже обычного.
	# И судно средней осадки ходит на волне вверх-вниз заметнее тяжёлого.
	var light := 0.1 if d > 1.5 and d < 3.3 else 0.0
	return snappedf(d + Shaped.KEEL.x + 0.35 + maxf(light, maxf(clampf((l - 36.0) * 0.02, 0.0, 0.3), clampf((l / d - 9.4) * 0.12, 0.0, 0.14))), 0.05)


## Длина и ширина, м.
static func size(kind: String) -> Vector2:
	var c: Dictionary = LIST[kind]
	if c.has("l"):
		return Vector2(float(c.l), float(c.b))
	var p: Dictionary = Shipwright.PLANS[c.base]
	return Vector2(float(p.l), Yard.rib_half(float(p.k)) * 2.0)


## Сколько пушек закажут.
static func guns(o: Dictionary) -> int:
	var n := 0
	for q: Variant in o.get("ports", []):
		n += maxi(0, int(q)) * 2
	for q: Dictionary in Draft.storeys(o, "aft") + Draft.storeys(o, "fore"):
		n += maxi(0, int(q.get("ports", 0))) * 2
	return n if not "guns" in o.get("none", []) else 0


## Сколько людей управляются с таким судном. Для своего размера - по длине.
static func crew(o: Dictionary) -> int:
	var c: Dictionary = LIST.get(o.get("kind", ""), {})
	if not c.is_empty() and (not c.has("l") or absf(float(c.l) - float(o.l)) < 1.1):
		return int(c.n)
	return maxi(2, roundi(float(o.l) * float(o.l) * 0.05) + guns(o) * 4)


## Груз в тоннах: место в трюме и на нижних палубах.
static func cargo(o: Dictionary) -> int:
	if float(o.l) < 9.5:
		return maxi(1, roundi(float(o.l) * float(o.w) * 0.12))
	return roundi(float(o.l) * 0.72 * float(o.w) * 1.55 * (float(o.decks[0]) - float(o.get("floor", 0.0))) * 0.55)
