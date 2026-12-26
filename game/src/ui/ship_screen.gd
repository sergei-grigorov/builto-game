class_name ShipScreen
extends Control
## Постройка судна отрядом: слева все этапы и что с ними, справа настройка выбранного, цена и приказ. Ничего не начинается само:
## делают то, что приказано, по порядку очереди. Целиком строят, только если так и велено.

const PALE := Color(0.98, 0.96, 0.90, 0.78)

var s: Squad
var y: Shipyard
var _st := "order"  # выбранный этап; order - размеры и лес, line - очередь
var _part := "side"  # что красят
var _deal := 0  # какую мачту или этаж правят
var _list: VBoxContainer
var _box: VBoxContainer
var _head: Label
var _note: Label
var _seen := -1
var _t := 0.0
var _roll: ScrollContainer


func _ready() -> void:
	if s == null:
		s = G.folk.squad
	y = s.yard
	if y.ship() == null:
		y.adopt(G.player.global_position, 45.0)
	if y.o.is_empty():
		y.order(9.0)
	if y.ship() and _st == "order":
		for st in Draft.STAGES:
			if not st in y.o.get("none", []) and not y.done(st):
				_st = y.line[0] if not y.line.is_empty() else st
				break
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1400, 660)
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	_head = Kit.label("", 24, Kit.IV, true)
	_head.size_flags_horizontal = SIZE_EXPAND_FILL
	_head.clip_text = true
	top.add_child(_head)
	_tab(top, Lang.t("Отряд"), func() -> void: G.hud.open("squad"))
	_tab(top, Lang.t("Закрыть"), G.hud.close, true)
	_note = Kit.wrap("", 15, PALE)
	v.add_child(_note)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(h)
	var ls := Kit.scroll()
	ls.custom_minimum_size = Vector2(452, 0)
	ls.size_flags_horizontal = SIZE_FILL
	h.add_child(ls)
	_list = VBoxContainer.new()
	_list.custom_minimum_size = Vector2(436, 0)
	_list.add_theme_constant_override("separation", 5)
	ls.add_child(_list)
	_roll = Kit.scroll()
	h.add_child(_roll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 8)
	_roll.add_child(_box)
	_show()


func _tab(h: Control, name: String, fn: Callable, main := false) -> void:
	var b := Kit.button(name, fn, main)
	b.custom_minimum_size = Vector2(136, 46)
	h.add_child(b)


## Люди работают, пока страница открыта: цифры на ней живые.
func _process(dt: float) -> void:
	_t -= dt
	if _t < 0.0 and y.ver != _seen:
		_t = 0.6
		_show()


func _show() -> void:
	_seen = y.ver
	var o := y.o
	var up := y.ship() != null
	_head.text = Lang.t("Постройка судна: %s м") % G.fmt(float(o.l))
	var wood := y.timber()
	var going := Lang.t("Очередь пуста, люди ждут приказа") if y.line.is_empty() else Lang.t("Делают: %s") % Lang.low(Draft.NAME[y.line[0]]) + (Lang.t(", дальше %s") % ", ".join(y.line.slice(1, 4).map(func(k: String) -> String: return Lang.low(Draft.NAME[k]))) if y.line.size() > 1 else "")
	_note.text = "%s. %s. %s" % [going, Lang.t("Людей у судна: %d") % y.men(), Lang.t("Леса есть %d из %d брёвен") % [int(wood.have), int(wood.need)]]
	Kit.clear(_list)
	Kit.clear(_box)
	_item("order", Lang.t("Размеры, образец и лес"), Lang.t("заложено") if up else "")
	_item("line", Lang.t("Очередь работ"), str(y.line.size()) if not y.line.is_empty() else "")
	for st in Draft.STAGES:
		_item(st, Draft.NAME[st], _status(st))
	match _st:
		"order":
			_order()
		"line":
			_queue()
		_:
			_stage(_st)


## Что с этапом - парой слов справа от названия.
func _status(st: String) -> String:
	var q := y.state(st)
	if q.skip:
		return Lang.t("пропущен")
	if q.going:
		var i := y.line.find(st)
		if str(q.lack) != "":
			return Lang.t("нет: %s") % Lang.low(Items.title(q.lack))
		return Lang.t("идёт, ещё %d") % int(q.left) if i == 0 else Lang.t("в очереди %d") % (i + 1)
	if y.done(st) or int(q.done) > 0 and int(q.left) == 0 and st != "launch":
		return Lang.t("готово")
	if int(q.done) > 0:
		return Lang.t("стоит %d, ещё %d") % [int(q.done), int(q.left)]
	return ""


func _item(st: String, name: String, tail: String) -> void:
	var b := Kit.button("", func() -> void:
		if _st != st:
			_deal = 0
			_roll.scroll_vertical = 0
		_st = st
		_show(), _st == st)
	b.custom_minimum_size = Vector2(430, 46)
	b.mouse_filter = MOUSE_FILTER_PASS
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	h.offset_left = 14
	h.offset_right = -14
	h.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(h)
	var l := Kit.label(name, 16, Kit.BROWN, true)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	l.mouse_filter = MOUSE_FILTER_IGNORE
	h.add_child(l)
	if tail != "":
		var t := Kit.label(tail, 14, Color(Kit.BROWN, 0.82))
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		t.mouse_filter = MOUSE_FILTER_IGNORE
		h.add_child(t)
	_list.add_child(b)


# --- кирпичики страницы


func _title(text: String) -> void:
	_box.add_child(Kit.label(text, 22, Kit.IV, true))


func _say(text: String, c := PALE) -> void:
	_box.add_child(Kit.wrap(text, 16, c))


## Ряд кнопок: [[надпись, что сделать, выбрана ли, нельзя ли]].
func _row(name: String, list: Array, per := 4) -> void:
	if name != "":
		_box.add_child(Kit.label(name, 16, PALE, true))
	var h: HBoxContainer = null
	for i in list.size():
		if i % per == 0:
			h = HBoxContainer.new()
			h.add_theme_constant_override("separation", 8)
			_box.add_child(h)
		var q: Array = list[i]
		var b := Kit.button(q[0], q[1], q.size() > 2 and q[2])
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(54, 50)
		b.add_theme_font_size_override("font_size", 18)
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.disabled = q.size() > 3 and q[3]
		b.mouse_filter = MOUSE_FILTER_PASS
		h.add_child(b)


## Число с шагом: название, −, сколько, +.
func _step(name: String, text: String, less: Callable, more: Callable, big := []) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var l := Kit.label(name, 16)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(l)
	for q: Array in ([[str(big[0]), big[1]]] if big.size() > 1 else []) + [["−", less], [text, Callable()], ["+", more]] + ([[str(big[2]), big[3]]] if big.size() > 3 else []):
		if (q[1] as Callable).is_valid():
			var b := Kit.button(q[0], q[1])
			b.custom_minimum_size = Vector2(66, 50)
			b.mouse_filter = MOUSE_FILTER_PASS
			h.add_child(b)
		else:
			var t := Kit.label(q[0], 18, Kit.IV, true)
			t.custom_minimum_size = Vector2(150, 50)
			t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			h.add_child(t)
	_box.add_child(h)


func _put(k: String, v: Variant) -> Callable:
	return func() -> void:
		y.set_opt(k, v)
		_show()


func _pick(name: String, k: String, list: Array, per := 4) -> void:
	_row(name, list.map(func(q: Array) -> Array: return [q[0], _put(k, q[1]), y.o.get(k) == q[1]]), per)


## Сколько чего уйдёт и сколько есть.
func _cost(need: Dictionary) -> void:
	if need.is_empty():
		return
	var g := HFlowContainer.new()
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 4)
	for id: String in need:
		var n := int(need[id])
		var has := s.count(id)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var ic := TextureRect.new()
		ic.texture = G.icon(id)
		ic.custom_minimum_size = Vector2(34, 34)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(ic)
		var l := Kit.label(Lang.t("%s: нужно %d, есть %d") % [Lang.low(Items.title(id)), n, has], 15, Kit.GREEN if has >= n else Kit.IV if y.can_make(id) else Kit.BAD)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(l)
		g.add_child(h)
	_box.add_child(g)


# --- размеры, образец, лес


func _order() -> void:
	var o := y.o
	var laid := y.ship() != null
	_title(Lang.t("Какое судно"))
	if laid:
		_say(Lang.t("Киль лежит: длина %s м. Ширину и высоту задаёт первый шпангоут: борт %s м, ширина %s м. Надстройки, палубы, мачты и цвет меняются дальше.") % [G.fmt(float(o.l)), G.fmt(float(o.h)), G.fmt(float(o.w) * 2.0)])
	else:
		_row(Lang.t("По образцу"), [["dinghy", Lang.t("Шлюпка, 6 м")], ["sloop", Lang.t("Шлюп, 7 м")], ["longboat", Lang.t("Баркас, 9 м")], ["cutter", Lang.t("Тендер, 10 м")], ["ketch", Lang.t("Кеч, 13 м")], ["brig", Lang.t("Бриг, 17 м")], ["galleon", Lang.t("Галеон, 24 м")]].map(func(q: Array) -> Array: return [q[1], func() -> void:
			y.order(0.0, q[0])
			_show(), o.model == q[0]]))
		_row(Lang.t("Большие корабли"), [["indiaman", Lang.t("Индиаман, 2 палубы")], ["indiaman3", Lang.t("Индиаман, 3 палубы")], ["indiaman4", Lang.t("Индиаман, 4 палубы")], ["liner50", Lang.t("50-пушечный")], ["liner64", Lang.t("64-пушечный")], ["liner74", Lang.t("74-пушечный")], ["liner2", Lang.t("Линейный 2-го ранга")], ["liner1", Lang.t("Линейный 1-го ранга")]].map(func(q: Array) -> Array: return [q[1], func() -> void:
			y.order(0.0, q[0])
			_show(), o.model == q[0]]), 2)
		_step(Lang.t("Длина киля"), Lang.t("%s м") % G.fmt(float(o.l)), _long(-1.0), _long(1.0), ["−5", _long(-5.0), "+5", _long(5.0)])
	if not laid or y.ship().ribs.is_empty():
		_step(Lang.t("Ширина корпуса"), Lang.t("%s м") % G.fmt(float(o.w) * 2.0), _size("w", -0.1), _size("w", 0.1))
		_step(Lang.t("Высота борта"), Lang.t("%s м") % G.fmt(float(o.h)), _size("h", -0.1), _size("h", 0.1))
		var k := float(o.h) / float(o.w)
		if k > 1.5:
			_say(Lang.t("Узкое и высокое: в бортовую волну будет валко"), Kit.BAD)
		elif k < 0.95:
			_say(Lang.t("Широкое и низкое: устойчивое, но захлёстывает волной"))
	if not laid:
		_row(Lang.t("Обводы"), range(4).map(func(i: int) -> Array: return [Lang.up(Yard.HULLS[i]), _put("hull", i), int(o.hull) == i]), 2)
	_title(Lang.t("Лес под судно"))
	var t := y.timber()
	_say(Lang.t("Нужно брёвен: %d, есть: %d (считая доски и заготовки). Складывают у места, где ляжет киль.") % [int(t.need), int(t.have)], Kit.GREEN if int(t.have) >= int(t.need) else PALE)
	if y.at == Vector3.INF:
		_say(Lang.t("Место ещё не выбрано: встань на берегу, где быть стапелю, и смотри туда."))
	var kinds: Array = y.fund.get("kinds", [])
	var fill := func(k: Array) -> Callable: return func() -> void:
		if y.at == Vector3.INF and not _spot():
			return
		y.stock_up(k)
		_tell(Lang.t("%s: готовим под судно %s") % [s.word(), Lang.t("лес")], "ok")
	_row("", [[Lang.t("Складывать лес"), fill.call(["log"]), kinds == ["log"]], [Lang.t("Лес и доски"), fill.call(["log", "plank"]), kinds == ["log", "plank"]], [Lang.t("Тесать шпангоуты"), fill.call(["rib"]), kinds == ["rib"]], [Lang.t("Мачты впрок"), fill.call(["mast"]), kinds == ["mast"]]])
	if not y.ready.is_empty():
		var n := {"rib": 0, "mast": 0}
		for r: Dictionary in y.ready:
			n[r.item] = int(n.get(r.item, 0)) + 1
		_say(Lang.t("Готовые заготовки: шпангоутов %d, мачт %d") % [int(n.rib), int(n.mast)])
	_title(Lang.t("Всё сразу"))
	_say(Lang.t("Построят от начала до конца по этому заказу, без новых вопросов. Любой этап можно по дороге поменять, отменить или пропустить."))
	_row("", [[Lang.t("Построить целиком"), _whole, false, s.mates.is_empty()]] + ([[Lang.t("Заказать другое судно"), _anew]] if laid else []), 2)


func _long(d: float) -> Callable:
	return func() -> void:
		var l := clampf(snappedf(float(y.o.l) + d, 1.0), 6.0, 60.0)
		var was := str(y.o.model)
		var own := Shipwright.RATED.has(was) and l >= 26.0
		if own and l < Draft.least(float(Draft.model(was, l).h)):
			_tell(Lang.t("Столько палуб держит судно от %d м") % Draft.least(float(Draft.model(was, l).h)), "bad")
			return
		y.order(l, was if own else "")  # палуб у большого корабля столько же и на другой длине
		_show()


func _size(k: String, d: float) -> Callable:
	return func() -> void:
		var l := float(y.o.l)
		var was := float(y.o[k])
		var v := snappedf(was + d, 0.05)
		if k == "w":
			v = clampf(v, maxf(0.7, l * 0.10), l * 0.24)
		else:
			v = clampf(v, 0.8, l * Draft.STEEP)
			# Палубы остаются на том же расстоянии от кромки борта.
			var ds: Array = (y.o.decks as Array).map(func(q: float) -> float: return snappedf(q + v - was, 0.05)).filter(func(q: float) -> bool: return q > 0.3)
			y.o.ports = Draft.shift(y.o.ports, ds.size() - (y.o.decks as Array).size())
			y.o.decks = ds if not ds.is_empty() else [snappedf(v * 0.5, 0.05)]
		y.set_opt(k, v)
		_show()


func _spot() -> bool:
	var bad := y.place_slip() if float(y.o.l) > Vehicle.BOAT else y.place_keel()
	if bad != "":
		_tell(bad, "bad")
		return false
	return true


func _whole() -> void:
	if y.ship() == null and y.at == Vector3.INF and not _spot():
		return
	y.whole()
	_tell(Lang.t("%s: строим судно целиком, %d м. Этапов: %d") % [s.word(), int(y.o.l), y.line.size()], "ok")


## Прежний корпус остаётся стоять, новый заказ начинается с чистого листа.
func _anew() -> void:
	y.o = {}
	y.line.clear()
	y.at = Vector3.INF
	y.clear_up()
	y.order(9.0)
	_st = "order"
	_show()


func _tell(text: String, kind := "ok", stay := true) -> void:
	G.say(text, kind)
	if stay:
		_show()


# --- очередь


func _queue() -> void:
	_title(Lang.t("Очередь работ"))
	if y.line.is_empty():
		_say(Lang.t("Пусто. Выбери этап слева и прикажи его делать: сделают и будут ждать следующего приказа. Можно приказать сразу несколько, их сделают по порядку."))
		return
	_say(Lang.t("Делают сверху вниз. Если следующему ещё чего-то не хватает, берутся за то, что можно."))
	for i in y.line.size():
		var st: String = y.line[i]
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var q := y.state(st)
		var l := Kit.label("%d. %s%s" % [i + 1, Draft.NAME[st], ": " + str(q.wait) if str(q.wait) != "" else ""], 17, Kit.IV if str(q.wait) == "" else PALE)
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_child(l)
		for k: Array in [[Lang.t("Выше"), func() -> void: y.shift(st, -1), i == 0], [Lang.t("Ниже"), func() -> void: y.shift(st, 1), i == y.line.size() - 1], [Lang.t("Отменить"), func() -> void: y.cancel(st), false]]:
			var b := Kit.button(k[0], func() -> void:
				(k[1] as Callable).call()
				_show())
			b.disabled = k[2]
			b.custom_minimum_size = Vector2(118, 48)
			b.mouse_filter = MOUSE_FILTER_PASS
			h.add_child(b)
		_box.add_child(h)
	_row("", [[Lang.t("Отменить всё"), func() -> void:
		for st: String in y.line.duplicate():
			y.cancel(st)
		y._rest()
		_show()]], 3)


# --- этап


static var ABOUT: Dictionary = Lang.deep({
	"slip": "Полозья от сухого берега до глубины, где судно всплывёт. Без них спускают только суда до девяти метров.",
	"keel": "Хребет судна. Тешут прямо на месте из целых брёвен.",
	"ribs": "Каждый тешут на козлах у стапеля, вдвоём несут к килю и ставят.",
	"scaf": "Настил вокруг корпуса с лестницами: с него достают до верха борта.",
	"beams": "Поперечные брусья от борта до борта: на них ляжет палуба, и борта не сложит волной.",
	"skin": "Доски снаружи, пояс за поясом от киля вверх.",
	"inner": "Второй слой досок изнутри: держит воду, если пробьёт наружный.",
	"ballast": "Камни под полом трюма, вдоль самого киля: чем ниже вес, тем крепче судно стоит на волне. Сколько их нужно, решает размер.",
	"hold": "Ровный настил над балластом, от борта до борта: по нему ходят и ставят груз. У мачты в нём лючок под решёткой, оттуда черпают воду.",
	"deck": "Главная палуба и те, что под ней. От настила до настила не меньше двух метров тридцати пяти: ходят в полный рост.",
	"hatch": "Грузовой люк - посередине между мачтами и сквозь все палубы до трюма, под решёткой. Людские - с крышкой, поручнем с трёх сторон и лестницей вниз. Ещё верёвочный трап за борт.",
	"fore": "Приподнятый нос. Высокий бак - крытый, с палубой наверху и дверью внутрь.",
	"aft": "Приподнятая корма: шканцы, над ними ют и полуют. Крытый ярус вмещает каюты.",
	"bulk": "Стены поперёк трюма. Пробоина зальёт один отсек, а не всё судно.",
	"cabin": "Комнаты под ютом и их обстановка: кровать, стол, стул, сундук.",
	"gallery": "На каждом этаже своё: ничего, открытый балкон или закрытая галерея с окнами. Проход внутрь прорежут сами.",
	"tower": "Круглая башня с окнами у борта: у кормы, у бака или посередине. Борт под ней разберут, вход прорежут изнутри.",
	"rail": "Брус по кромке борта и перила на баке и юте.",
	"ports": "Окна с крышками в борту. На каждой палубе своё число, все выше воды даже у гружёного судна. Пушки к ним - отдельным этапом.",
	"guns": "По пушке к каждому порту. Бронзу для них сами не добудут.",
	"masts": "Стоят на киле и проходят сквозь палубы.",
	"sprit": "Наклонный брус над носом: от него тянут штаги под кливера.",
	"yards": "Реи ярусами и гик бизани.",
	"shrouds": "Сети от бортов к верху мачты: держат её, и по ним лезут.",
	"stays": "Канаты вперёд, к бушприту или соседней мачте.",
	"sails": "Прямые паруса на реи, косые на гик и штаги.",
	"ropes": "Фалы поднимают паруса, брасы разворачивают реи.",
	"nest": "Площадка на мачте для вперёдсмотрящего.",
	"helm": "Штурвал, руль и привод к нему.",
	"anchor": "На балке у борта, ближе к носу.",
	"figure": "Режут на козлах из цельного бревна и ставят на форштевень.",
	"carve": "Вельсы вдоль борта, резной венец над кормой, вымпелы и флаг.",
	"lamps": "На корме и на мачтах. Ночью их зажигает команда.",
	"pump": "Деревянная помпа у мачты: с ней воду откачивают вдвое быстрее.",
	"davit": "Две стрелы у борта и шлюпка к ним. Она будет ждать у берега.",
	"galley": "Печь для кока: горячее на всю команду.",
	"paint": "Краску варят сами: из травы, глины, угля и извести. Одного горшка хватает на сорок досок.",
	"launch": "Выбьют подпорки, и судно пойдёт на воду ровно таким, каким его построили.",
})


func _stage(st: String) -> void:
	var q := y.state(st)
	_title(Draft.NAME[st])
	_say(ABOUT.get(st, ""))
	if str(q.wait) != "" and not y.done(st):
		_say(Lang.up(str(q.wait)), Kit.BAD)
	_options(st)
	var left := int(q.left)
	if st != "launch":
		var text := Lang.t("Готово") if y.done(st) or left == 0 and int(q.done) > 0 else Lang.t("Стоит: %d, осталось: %d") % [int(q.done), left]
		if y.rough.has(st) and int((y.rough[st] as Dictionary).get("drop", 0)) > 0 and not y.done(st):
			text += Lang.t(". Сперва разберут мешающее: %s. Материал вернётся в запас") % _drops(y.rough[st].drops)
		_say(text)
		_cost(q.need)
		if left > 0 and not y.done(st):
			var w := y.toil(st)
			_say(Lang.t("Людей нужно не меньше %d, есть %d. Работы примерно на %d мин") % [int(w.men), s.mates.size(), int(w.min)])
		if y.jams.has(st):
			_say(Lang.t("Мешает: %s. Без твоего слова не снимут") % ", ".join(y._jam(st)), Kit.BAD)
			if st != "tower":
				_row("", [[Lang.t("Снять и это"), func() -> void:
					y.allow(st)
					_show()]], 3)
	_actions(st, q)


func _drops(d: Dictionary) -> String:
	var a: Array[String] = []
	for k: String in d:
		a.append("%s %d" % [k, int(d[k])])
	return ", ".join(a)


func _actions(st: String, q: Dictionary) -> void:
	if s.mates.is_empty():
		_say(Lang.t("Приказывать некому: в отряде нет людей на земле"), Kit.BAD)
		return
	var list := []
	if y.done(st):
		if not st in ["slip", "keel", "ribs", "launch"]:
			list.append([Lang.t("Переделать"), func() -> void:
				y.undo(st, true)
				_tell(Lang.t("%s: разбираем и делаем заново, %s") % [s.word(), Lang.low(Draft.NAME[st])])])
			list.append([Lang.t("Разобрать"), func() -> void:
				y.undo(st)
				_tell(Lang.t("%s: разбираем, %s") % [s.word(), Lang.low(Draft.NAME[st])])])
	elif q.going:
		if y.line.find(st) > 0:
			list.append([Lang.t("Делать первым"), func() -> void:
				y.want(st, true)
				_show(), true])
		list.append([Lang.t("Отменить"), func() -> void:
			y.cancel(st)
			_tell(Lang.t("%s: отставить, %s") % [s.word(), Lang.low(Draft.NAME[st])])])
	else:
		list.append([Lang.t("Делать") if y.line.is_empty() else Lang.t("В очередь"), _go.bind(st), true])
		if not y.line.is_empty():
			list.append([Lang.t("Делать сейчас"), _go.bind(st, true)])
		if int(q.done) > 0 and not st in ["slip", "keel", "ribs", "launch"]:
			list.append([Lang.t("Разобрать"), func() -> void:
				y.undo(st)
				_show()])
	if not st in ["keel", "ribs", "launch"] and not y.done(st):
		list.append([Lang.t("Вернуть") if q.skip else Lang.t("Пропустить"), func() -> void:
			y.skip(st)
			_show(), q.skip])
	_row("", list)


func _go(st: String, first := false) -> void:
	if st == "slip" and not y.slipped() and y.ship() == null or st == "keel" and y.ship() == null and y.at == Vector3.INF:
		var bad := y.place_slip() if st == "slip" else y.place_keel()
		if bad != "":
			_tell(bad, "bad")
			return
	var why := y.want(st, first)
	_tell("%s: %s%s" % [s.word(), Lang.low(Draft.NAME[st]), Lang.t(". Подождёт: %s") % why if why != "" else ""], "ok" if why == "" else "bad")


# --- настройки этапов


func _options(st: String) -> void:
	var o := y.o
	match st:
		"keel":
			if y.ship() == null:
				_step(Lang.t("Длина киля"), Lang.t("%s м") % G.fmt(float(o.l)), _long(-1.0), _long(1.0), ["−5", _long(-5.0), "+5", _long(5.0)])
				_row(Lang.t("Обводы"), range(4).map(func(i: int) -> Array: return [Lang.up(Yard.HULLS[i]), _put("hull", i), int(o.hull) == i]), 2)
		"ribs":
			_ribs()
		"scaf":
			_woods()
		"skin", "inner":
			_belts(st)
		"deck":
			_decks()
		"hatch":
			_hatches()
		"fore", "aft":
			_tower(st)
		"bulk":
			_pick(Lang.t("Сколько переборок"), "bulk", range(1, 5).map(func(i: int) -> Array: return [str(i), i]))
		"cabin":
			var list := Draft.rooms(o, float(o.l)).filter(func(q: Dictionary) -> bool: return q.st == "aft")
			if list.size() > 1:
				_pick(Lang.t("На каком этаже капитанская каюта"), "cabin_up", range(list.size()).map(func(i: int) -> Array: return [Lang.up(NAMES.aft[i]), i]), 3)
			_pick(Lang.t("Сколько комнат подряд"), "cabin", range(1, 4).map(func(i: int) -> Array: return [str(i), i]))
			if not list.is_empty():
				var i := clampi(int(o.cabin_up), 0, list.size() - 1)
				_doors("aft", int(list[i].k), "cabin")
				_panes(int(list[i].k), "cabin")
		"gallery":
			_galleries()
		"tower":
			_towers()
		"rail":
			_pick(Lang.t("Перила на баке и юте"), "rail", [[Lang.t("Не нужны"), -1]] + range(Balcony.STYLES.size()).map(func(i: int) -> Array: return [Lang.up(Balcony.STYLES[i]), i]))
		"ports":
			_ports()
		"masts":
			_masts()
		"sprit":
			_step(Lang.t("Длина"), Lang.t("%s м") % G.fmt(float(o.sprit)), _num("sprit", -0.5, 2.0, float(o.l) * 0.5), _num("sprit", 0.5, 2.0, float(o.l) * 0.5))
		"yards", "sails":
			_row(Lang.t("Какие паруса"), [[Lang.t("Прямые на реях"), _put("square", not o.square), o.square], [Lang.t("Косая бизань"), _put("boom", not o.boom), o.boom], [Lang.t("Кливера, стаксели"), _put("jibs", not o.jibs), o.jibs]], 3)
		"anchor":
			_pick(Lang.t("Какой"), "anchor", [[Lang.t("Каменный"), "anchor_stone"], [Lang.t("Деревянный"), "anchor_wood"], [Lang.t("Железный"), "anchor"]], 3)
			_pick(Lang.t("Сколько"), "anchors", [["1", 1], ["2", 2]])
		"figure":
			_pick("", "figure", Fittings.FIGURES.map(func(id: String) -> Array: return [Items.title(id), id]), 3)
		"carve":
			_row("", [[Lang.t("Вельсы вдоль борта"), _put("wales", not o.wales), o.wales], [Lang.t("Венец над кормой"), _put("crest", not o.crest), o.crest]], 2)
		"lamps":
			_pick("", "lamps", [[Lang.t("Простые, из доски и кости"), "plain"], [Lang.t("Медные, со стеклом"), "brass"]], 2)
		"galley":
			_pick("", "galley", [[Lang.t("Из камня"), "galley_stone"], [Lang.t("Из глины"), "galley_clay"], [Lang.t("Железный"), "galley_iron"]], 3)
		"paint":
			_colors()


func _num(k: String, d: float, lo: float, hi: float) -> Callable:
	return func() -> void:
		y.set_opt(k, clampf(snappedf(float(y.o[k]) + d, 0.1), lo, hi))
		_show()


## Места под шпангоуты: можно велеть только выбранные.
func _ribs() -> void:
	var up := y.ship()
	if up == null or up.ribs.is_empty():
		_step(Lang.t("Ширина корпуса"), Lang.t("%s м") % G.fmt(float(y.o.w) * 2.0), _size("w", -0.1), _size("w", 0.1))
		_step(Lang.t("Высота борта"), Lang.t("%s м") % G.fmt(float(y.o.h)), _size("h", -0.1), _size("h", 0.1))
	_pick(Lang.t("Как часто"), "gap", [[Lang.t("редко"), 0], [Lang.t("обычно"), 1], [Lang.t("часто"), 2]], 3)
	if up == null:
		return
	var here := up.ribs.map(func(p: Build.Piece) -> float: return float(p.data.x))
	var free := y.places("ribs")
	var all: Array = here + free
	all.sort()
	var picked: Array = (y.o.get("some", {}) as Dictionary).get("ribs", [])
	_row(Lang.t("Места от кормы к носу. Тёмные уже стоят, отмеченные поставят, а остальные подождут"), all.map(func(x: float) -> Array:
		var stands := here.has(x)
		var on := picked.any(func(k: float) -> bool: return absf(k - x) < 0.06)
		return [str(all.find(x) + 1), func() -> void:
			var next := picked.filter(func(k: float) -> bool: return absf(k - x) > 0.06)
			if not on:
				next.append(x)
			y.some("ribs", next)
			_show(), on, stands]), 12)
	if not picked.is_empty():
		_row("", [[Lang.t("Все места"), func() -> void:
			y.some("ribs", [])
			_show()]], 3)


## Леса: с какого борта, вокруг носа и кормы, во сколько ярусов. То же, что на странице лесов у отряда.
func _woods() -> void:
	var now: Dictionary = {"sides": 0, "bow": false, "stern": false, "tiers": 0}
	now.merge(y.o.get("scaf", {}), true)
	var put := func(k: String, v: Variant) -> Callable: return func() -> void:
		var n := now.duplicate()
		n[k] = v
		if "scaf" in y.line:
			s.scaf = {}  # заказ сменился на ходу: чертёж пересчитают, стоящее останется
		Scaffold._glance.t = 0
		y.set_opt("scaf", n)
		_show()
	_row(Lang.t("С какого борта"), [[Lang.t("С обоих"), 0], [Lang.t("С левого"), 1], [Lang.t("С правого"), 2]].map(func(q: Array) -> Array: return [q[0], put.call("sides", q[1]), int(now.sides) == q[1]]), 3)
	_row(Lang.t("Обойти"), [[Lang.t("Вокруг носа"), put.call("bow", not now.bow), now.bow], [Lang.t("Вокруг кормы"), put.call("stern", not now.stern), now.stern]], 2)
	_row(Lang.t("Сколько ярусов"), [[Lang.t("До верха"), 0], ["1", 1], ["2", 2], ["3", 3]].map(func(q: Array) -> Array: return [q[0], put.call("tiers", q[1]), int(now.tiers) == q[1]]), 4)


## Чем и докуда шить. Снаружи доска своя у подводной части, борта, бака и юта, изнутри - одна.
func _belts(st: String) -> void:
	if st == "skin":
		var rows := 12
		if y.ship() and not y.ship().ribs.is_empty():
			rows = y.ship().rows()
		else:
			rows = clampi(roundi(Shaped.arc(float(y.o.w), float(y.o.h), Yard.lines(float(y.o.l), float(y.o.w), float(y.o.h), int(y.o.hull)).mid) / Yard.BELT), 3, 90)
		var now := int(y.o.skin)
		var go := func(d: int) -> Callable: return func() -> void:
			var v := (now if now > 0 else rows) + d
			y.set_opt("skin", 0 if v >= rows else maxi(1, v))
			_show()
		_step(Lang.t("До какого пояса, всего их %d") % rows, Lang.t("весь борт") if now == 0 else str(now), go.call(-1), go.call(1))
		for k: String in ["low", "side", "fore", "aft"]:
			_wood(k)
		_pick(Lang.t("Накладные доски поверх швов"), "trims", [[Lang.t("нет"), 0], [Lang.t("верхний пояс"), 1], [Lang.t("через два пояса"), 2]], 3)
	else:
		_pick(Lang.t("Где"), "inner", [[Lang.t("Весь борт"), "all"], [Lang.t("Только трюм"), "hold"], [Lang.t("Только над палубой"), "top"]], 3)
		_wood("inner")
	_again(st)


func _wood(k: String) -> void:
	_row(Draft.CLAD[k], [["plank", Lang.t("Светлая доска")], ["plank_dark", Lang.t("Морёная доска")]].map(func(q: Array) -> Array: return [q[1], func() -> void:
		var n: Dictionary = (y.o.clad as Dictionary).duplicate()
		n[k] = q[0]
		y.set_opt("clad", n)
		_show(), y.o.clad.get(k, "plank") == q[0]]), 2)


## Уже обшито, а доска выбрана другая: можно перешить.
func _again(st: String) -> void:
	var q := y.recount(st)
	if int(q[1]) == 0 or (y.o.get("re", {}) as Dictionary).has(st):
		return
	_say(Lang.t("Стоит из другой доски: %d мест. Перешить - снимут старые и положат новые, на это нужно досок: %d. Старые вернутся в запас.") % [int(q[1]), int(q[0])])
	_row("", [[Lang.t("Перешить"), func() -> void:
		y.reclad(st)
		_tell(Lang.t("%s: перешиваем, %s") % [s.word(), Lang.low(Draft.NAME[st])]), true]], 3)


func _decks() -> void:
	var o := y.o
	var ds: Array = o.decks
	var main := float(ds[-1])
	var move := func(d: float) -> Callable: return func() -> void:
		var v := clampf(snappedf(main + d, 0.05), 0.4, float(o.h) - 0.15)
		var n := ds.duplicate()
		n[-1] = v
		y.set_opt("decks", n.filter(func(q: float) -> bool: return q == v or q < v - 1.4))
		_show()
	_step(Lang.t("Главная палуба над килем"), Lang.t("%s м") % G.fmt(main), move.call(-0.1), move.call(0.1))
	var sole := float(o.floor)
	var under := float(ds[-2]) if ds.size() > 1 else sole
	_say(Lang.t("Фальшборт над ней %s м, под ней до киля %s м") % [G.fmt(float(o.h) - main), G.fmt(main)] + (Lang.t(". Под балками в рост: %s м") % G.fmt(main - under - 0.25) if under > 0.0 else ""))
	var more := func(d: int) -> Callable: return func() -> void:
		var n := ds.duplicate()
		if d < 0 and n.size() > 1:
			n.pop_front()
			y.o.ports = Draft.shift(o.ports, -1)
		elif d > 0:
			var low := snappedf(float(n[0]) - Draft.HEAD, 0.05)
			var need := (sole + Draft.HEAD if sole > 0.0 else 1.6) - low
			if need > 0.0:
				if y.ship() and not y.ship().ribs.is_empty():
					_tell(Lang.t("Палубе в рост не хватает %s м высоты, а шпангоуты уже стоят") % G.fmt(need), "bad")
					return
				if Draft.least(float(o.h) + need) > float(o.l):
					_tell(Lang.t("Столько палуб держит судно от %d м") % Draft.least(float(o.h) + need), "bad")
					return
				# Шпангоутов ещё нет: борт просто закладывают выше.
				n = n.map(func(v: float) -> float: return snappedf(v + need, 0.05))
				low = snappedf(low + need, 0.05)
				y.o.h = snappedf(float(o.h) + need, 0.05)
				G.say(Lang.t("Борт поднят до %s м, чтобы под каждой палубой ходить в рост") % G.fmt(float(y.o.h)), "ok")
			n.push_front(low)
			y.o.ports = Draft.shift(o.ports, 1)
		y.set_opt("decks", n)
		_show()
	_step(Lang.t("Палуб под ней"), str(ds.size() - 1), more.call(-1), more.call(1))
	if sole > 0.0:
		_say(Lang.t("Ниже них пол трюма на высоте %s м, под ним балласт: это отдельные этапы") % G.fmt(sole))
	_wood("deck")
	_again("deck")


static var NAMES: Dictionary = Lang.deep({"aft": ["шканцы", "ют", "полуют"], "fore": ["бак", "верхний бак", "третий ярус бака"]})


## Бак и ют: этажи снизу вверх, у каждого высота, длина, входы, окна или люки. На готовом судне этаж добавляют и убирают так же:
## мешающее разберут сами и вернут на место.
func _tower(st: String) -> void:
	var o := y.o
	var list := Draft.storeys(o, st)
	_deal = clampi(_deal, 0, list.size() - 1)
	var keep := func(n: Array) -> void:
		y.set_opt(st, n)
		_show()
	_row(Lang.t("Этажи снизу вверх"), range(list.size()).map(func(i: int) -> Array: return [Lang.up(NAMES[st][i]), func() -> void:
		_deal = i
		_show(), i == _deal]), 5)
	var turn := []
	if list.size() < 3:
		turn.append([Lang.t("+1 этаж"), func() -> void:
			var n := list.duplicate(true)
			var top: Dictionary = (n[-1] as Dictionary).duplicate(true)
			top.up = snappedf(float(top.up) + (Draft.HEAD + 0.15 if Draft.roofed(o, float(top.up)) else Draft.HEAD + Draft.LIP + float(o.decks[-1]) - float(o.h)), 0.01)
			top.len = maxf(0.12, snappedf(float(top.len) * (0.62 if Draft.roofed(o, float(n[-1].up)) else 1.0), 0.01))
			top.merge(Draft.room_of(st), true)
			if Draft.roofed(o, float(n[-1].up)):
				n.append(top)
			else:
				n[-1] = top  # высокий борт подрастает до крытого этажа
			_deal = n.size() - 1
			keep.call(n)])
	if list.size() > 1:
		turn.append([Lang.t("−1 этаж"), func() -> void:
			var n := list.duplicate(true)
			n.pop_back()
			keep.call(n)])
	_row("", turn, 5)
	var q: Dictionary = list[_deal]
	var up := float(q.up)
	var tune := func(k: String, d: float, lo: float, hi: float) -> Callable: return func() -> void:
		var n := list.duplicate(true)
		n[_deal][k] = clampf(snappedf(float(n[_deal][k]) + d, 0.01), lo, hi)
		keep.call(n)
	_step(Lang.t("Выше борта, поясами"), "+%d" % roundi(up / Yard.BELT), tune.call("up", -Yard.BELT, Yard.BELT, 9.0), tune.call("up", Yard.BELT, Yard.BELT, 9.0))
	var rooms := Draft.rooms(o, float(o.l)).filter(func(e: Dictionary) -> bool: return e.st == st and int(e.k) == _deal)
	if not rooms.is_empty():
		var room := float(rooms[0].roof) - float(rooms[0].low)
		_say(Lang.t("Крытый: наверху своя палуба, внутри %s м") % G.fmt(room) + ("" if room >= 2.0 else Lang.t(". Для двери нужно два метра: подними ещё на пояс")))
	else:
		_say(Lang.t("Просто высокий борт. Чтобы под ним поместилась каюта, нужно поясов: %d") % ceili((Draft.HEAD + Draft.LIP + float(o.decks[-1]) - float(o.h)) / Yard.BELT))
	_step(Lang.t("Длина вдоль судна"), Lang.t("%s м") % G.fmt(float(q.len) * float(o.l)), tune.call("len", -0.02, 0.10, 0.6), tune.call("len", 0.02, 0.10, 0.6 if st == "aft" else 0.42))
	if st == "fore" and _deal == 0:
		_row(Lang.t("Нос перед баком"), [[Lang.t("Бак до самого штевня"), func() -> void:
			var n := list.duplicate(true)
			n[0].beak = false
			keep.call(n), not q.get("beak", false)], [Lang.t("Площадка к бушприту"), func() -> void:
			var n := list.duplicate(true)
			n[0].beak = true
			keep.call(n), q.get("beak", false)]], 2)
	if rooms.is_empty():
		return
	_doors(st, _deal, st)
	if st == "aft":
		_panes(_deal, "aft")
		_atop()
	else:
		_guns_row("fore%d" % _deal, Lang.t("Пушечных люков на борт"), int(q.get("ports", 0)), func(v: int) -> void:
			var n := list.duplicate(true)
			n[_deal].ports = v
			keep.call(n))


## Что стоит наверху надстройки, на крыше каюты, и как туда поднимаются.
func _atop() -> void:
	var now: Dictionary = y.o.poop
	var pick := func(name: String, k: String, list: Array, cols := 4) -> void:
		_row(name, list.map(func(q: Array) -> Array: return [q[0], func() -> void:
			var n := now.duplicate()
			n[k] = q[1]
			y.set_opt("poop", n)
			_show(), now[k] == q[1]]), cols)
	pick.call(Lang.t("Наверху надстройки: штурвал"), "helm", [[Lang.t("Наверху"), "top"], [Lang.t("Внизу, перед каютой"), "deck"], [Lang.t("Не трогать"), "keep"]], 3)
	pick.call(Lang.t("Перила по краям"), "rail", [[Lang.t("Поставить"), true], [Lang.t("Отдельным этапом"), false]], 2)
	pick.call(Lang.t("Кормовых фонарей"), "lamps", [[Lang.t("нет"), 0], ["1", 1], ["2", 2], ["3", 3]])
	pick.call(Lang.t("Лестницы наверх, по бокам от двери"), "stairs", [[Lang.t("Две"), 2], [Lang.t("Одна"), 1], [Lang.t("Без лестниц"), 0]], 3)


## Одна настройка одного этажа надстройки. by - с какой страницы велено: тем этапом и сделают.
func _tune(st: String, i: int, k: String, v: Variant, by := {}) -> void:
	var n := Draft.storeys(y.o, st).duplicate(true)
	n[i][k] = v
	for e: String in by:
		y.o[e] = by[e]
	y.set_opt(st, n)
	_show()


## Входы в передней стене: сколько и где.
func _doors(st: String, i: int, by: String) -> void:
	var q: Dictionary = Draft.storeys(y.o, st)[i]
	var lim: Dictionary = y.limits.get("%s%d" % [st, i], {})
	var now := int(q.get("doors", 1))
	var sides: bool = lim.get("sides", true)
	var list := [[Lang.t("Без входа"), 0], [Lang.t("Один"), 1]]
	if lim.get("wide", true):
		list.append([Lang.t("Двойная дверь"), 4])
	if sides:
		list.append([Lang.t("Два, по бортам"), 2])
	if lim.get("three", true):
		list.append([Lang.t("Три"), 3])
	_row(Lang.t("Входов с палубы") if now >= 0 else Lang.t("Входов с палубы, сейчас оставлено как есть"), list.map(func(e: Array) -> Array: return [e[0], func() -> void: _tune(st, i, "doors", e[1], {"doors_by": by}), now == int(e[1])]), 5)
	if now == 1 and sides:
		_row(Lang.t("Где вход"), [[Lang.t("Слева"), "left"], [Lang.t("Посередине"), "mid"], [Lang.t("Справа"), "right"]].map(func(e: Array) -> Array: return [e[0], func() -> void: _tune(st, i, "at", e[1], {"doors_by": by}), q.at == e[1]]), 3)
	elif not sides:
		_say(Lang.t("Стена узкая: места только на одну дверь посередине"))


## Окна этажа: в корме и на каждом борту. by - какой этап их прорежет.
func _panes(i: int, by: String) -> void:
	var q: Dictionary = Draft.storeys(y.o, "aft")[i]
	var lim: Dictionary = y.limits.get("aft%d" % i, {})
	if lim.is_empty():
		return
	var back: Array = lim.get("back", [0])
	var side := int(lim.get("side", 0))
	if back.size() > 1:
		var now := int(q.get("back", 0))
		_row(Lang.t("Окон в корме этого этажа"), back.map(func(n: int) -> Array: return [Lang.t("сплошной ряд") if n == Draft.ROW else str(n) if n > 0 else Lang.t("нет"), func() -> void: _tune("aft", i, "back", n, {"panes": by}), (int(lim.get("have_back", 0)) if now < 0 else now) == n]), 8)
	if side > 0:
		var now := int(q.get("side", 0))
		_row(Lang.t("Окон на каждый борт"), range(side + 1).map(func(n: int) -> Array: return [str(n) if n > 0 else Lang.t("нет"), func() -> void: _tune("aft", i, "side", n, {"panes": by}), (int(lim.get("have", 0)) if now < 0 else mini(now, side)) == n]), 8)
	if str(lim.get("why", "")) != "" and (back.size() < 2 or side == 0):
		_say(Lang.up(str(lim.why)))


## Люки палубы: схема сверху, промежутки между мачтами и что в каждом прорезать.
var _floor_ := 0


func _hatches() -> void:
	var o := y.o
	if o.hatches is String:
		_say(Lang.t("Палубы уже были, когда отряд взялся за судно: проёмы в них оставлены как есть."))
		_row("", [[Lang.t("Прорезать по заказу"), func() -> void:
			y.set_opt("hatches", {})
			_show()]], 3)
		return
	var n: int = (o.decks as Array).size()
	_floor_ = clampi(_floor_, 0, n - 1)
	if n > 1:
		_row(Lang.t("Палуба"), range(n).map(func(i: int) -> Array: return [Lang.t("Главная") if i == 0 else Lang.t("Под главной") if i == 1 else Lang.t("Нижняя"), func() -> void:
			_floor_ = i
			_deal = 0
			_show(), i == _floor_]), 3)
	var di := n - 1 - _floor_
	var k := Hatch.key(o, di)
	var list: Array = y.ways.get(k, [])
	if y._rough_draft == null or (y._rough_draft.o.decks as Array).size() != n:
		_say(Lang.t("Считаем..."))  # палубы только что поменяли: чертёж ещё прежний
		return
	if list.is_empty():
		_say(Lang.t("Сначала шпангоуты и мачты в заказе: люки ставят между мачтами"), Kit.BAD)
		return
	_deal = clampi(_deal, 0, list.size() - 1)
	var map := DeckMap.new()
	map.view = y._rough_draft.view(di)
	map.pick = _deal
	map.tapped = func(i: int) -> void:
		_deal = i
		_show()
	_box.add_child(map)
	_row(Lang.t("Промежуток, от носа к корме"), range(list.size()).map(func(i: int) -> Array: return [list[i].name, func() -> void:
		_deal = i
		_show(), i == _deal]), 2)
	var g: Dictionary = list[_deal]
	var now: Dictionary = g.set
	var put := func(q: Dictionary) -> Callable: return func() -> void:
		var all: Dictionary = (o.hatches as Dictionary).duplicate(true)
		var one := now.duplicate()
		one.merge(q, true)
		(all.get_or_add(k, {}) as Dictionary)[g.key] = one
		y.set_opt("hatches", all)
		_show()
	var shaft: bool = g.has("shaft")
	if k == "0":
		if float(g.cargo) > 0.0:
			_row(Lang.t("Грузовой люк, %s м на %s, сквозь все палубы") % [G.fmt(float(g.cargo)), G.fmt(float(g.long))], [[Lang.t("Есть"), put.call({"cargo": true}), now.cargo], [Lang.t("Нет"), put.call({"cargo": false}), not now.cargo]], 2)
		else:
			_say(Lang.up(str(g.no)))
	elif shaft:
		_say(Lang.t("Здесь проём от грузового люка верхней палубы."))
	if now.cargo and k == "0" or shaft:
		for q: Array in [["front", Lang.t("Людских впереди него")], ["back", Lang.t("Людских позади него")]]:
			if int(g[q[0]]) == 0:
				_say("%s: %s" % [q[1], Lang.t("не поместятся, тесно")])
			else:
				_row(q[1], range(int(g[q[0]]) + 1).map(func(i: int) -> Array: return [[Lang.t("нет"), Lang.t("один, по оси"), Lang.t("два рядом")][i], put.call({q[0]: i}), int(now[q[0]]) == i]), 3)
	else:
		_row(Lang.t("Людских люков"), (g.crew as Array).map(func(i: int) -> Array: return [Lang.t("нет") if i == 0 else str(i), put.call({"crew": i}), int(now.crew) == i]), 4)
		if int(now.crew) == 2:
			_row(Lang.t("У какой мачты"), [[Lang.t("У передней"), put.call({"at": "fore"}), now.at == "fore"], [Lang.t("У задней"), put.call({"at": "aft"}), now.at == "aft"]], 2)
	_row(Lang.t("Чем спускаться"), [[Lang.t("Приставная лестница"), put.call({"way": "ladder"}), now.way == "ladder"], [Lang.t("Трап с перилами"), put.call({"way": "stairs"}), now.way == "stairs"]], 2)


## Палуба сверху: контур, мачты, люки. Касание выбирает промежуток.
class DeckMap extends Control:
	var view: Dictionary = {}
	var pick := 0
	var tapped := Callable()

	func _init() -> void:
		custom_minimum_size = Vector2(0, 176)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _at(p: Vector2) -> Vector2:
		var pts: PackedVector2Array = view.hull
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for q in pts:
			lo = lo.min(q)
			hi = hi.max(q)
		var k := minf((size.x - 24.0) / (hi.x - lo.x), (size.y - 16.0) / (hi.y - lo.y))
		return size * 0.5 + Vector2((p.x - (lo.x + hi.x) * 0.5) * k, p.y * k)

	func _rect(x0: float, x1: float, z0: float, z1: float) -> Rect2:
		var a := _at(Vector2(x0, z0))
		return Rect2(a, _at(Vector2(x1, z1)) - a)

	func _draw() -> void:
		if view.is_empty() or (view.hull as PackedVector2Array).size() < 4:
			return
		var pts := PackedVector2Array()
		for p in view.hull as PackedVector2Array:
			pts.append(_at(p))
		draw_colored_polygon(pts, Color("c98a4b"))
		pts.append(pts[0])
		var gaps: Array = view.gaps
		if pick < gaps.size():
			var g: Dictionary = gaps[pick]
			draw_rect(_rect(g.a, g.b, -float(g.w) * 0.94, float(g.w) * 0.94), Color(1, 0.95, 0.75, 0.45))
		draw_polyline(pts, Kit.BROWN, 3.0, true)
		for x: float in view.walls:
			var w := 0.0
			for p in view.hull as PackedVector2Array:
				if absf(p.x - x) < 1.0:
					w = maxf(w, absf(p.y))
			draw_line(_at(Vector2(x, -w)), _at(Vector2(x, w)), Kit.BROWN, 3.0)
		for q: Dictionary in view.holes:
			var r := _rect(q.x0, q.x1, q.z0, q.z1)
			draw_rect(r, Color("4a3328"))
			draw_rect(r, Color("f1e3c6"), false, 2.0)
			if not q.crew:
				for i in range(1, 4):
					draw_line(r.position + Vector2(r.size.x * i / 4.0, 0), r.position + Vector2(r.size.x * i / 4.0, r.size.y), Color("a9753f"), 2.0)
					draw_line(r.position + Vector2(0, r.size.y * i / 4.0), r.position + Vector2(r.size.x, r.size.y * i / 4.0), Color("a9753f"), 2.0)
		for x: float in view.masts:
			draw_circle(_at(Vector2(x, 0)), 8.0, Kit.BROWN)
			draw_circle(_at(Vector2(x, 0)), 5.0, Color("d9a062"))

	func _gui_input(e: InputEvent) -> void:
		if not (e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
			return
		var gaps: Array = view.get("gaps", [])
		for i in gaps.size():
			if _rect(gaps[i].a, gaps[i].b, -float(gaps[i].w), float(gaps[i].w)).has_point(e.position) and tapped.is_valid():
				tapped.call(i)
				return


## Число люков на борт у одной палубы: сколько можно, а если нельзя - почему.
func _guns_row(key: String, name: String, now: int, put: Callable) -> void:
	var lim: Dictionary = y.limits.get(key, {})
	if lim.is_empty():
		return
	var most := int(lim.max)
	if most == 0:
		_say("%s: %s" % [name, Lang.t("нельзя, %s") % lim.why])
		return
	if now < 0:
		now = int(lim.get("have", 0))
	now = mini(now, most)
	_step(Lang.t("%s, можно до %d") % [name, most], str(now), func() -> void: put.call(maxi(0, now - 1)), func() -> void: put.call(mini(most, now + 1)))


func _ports() -> void:
	var o := y.o
	var ds: Array = o.decks
	var all := 0
	for i in range(ds.size() - 1, -1, -1):
		var key := "deck%d" % i
		var name := Lang.t("Главная палуба") if i == ds.size() - 1 else Lang.t("Палуба под ней") if i == ds.size() - 2 else Lang.t("Средняя палуба") if i > 0 else Lang.t("Нижняя палуба")
		var now := int(o.ports[i]) if i < (o.ports as Array).size() else 0
		_guns_row(key, name, now, func(v: int) -> void:
			var n: Array = (o.ports as Array).duplicate()
			while n.size() < ds.size():
				n.append(0)
			n[i] = v
			y.set_opt("ports", n)
			_show())
		var lim: Dictionary = y.limits.get(key, {})
		all += mini(int(lim.get("have", 0)) if now < 0 else now, int(lim.get("max", 0))) * 2
	var fore := Draft.rooms(o, float(o.l)).filter(func(q: Dictionary) -> bool: return q.st == "fore")
	for q: Dictionary in fore:
		var n := int(Draft.storeys(o, "fore")[q.k].get("ports", 0))
		all += maxi(0, n) * 2
	if not fore.is_empty():
		_say(Lang.t("Люки бака заказывают на странице бака"))
	_say(Lang.t("Всего люков на оба борта: %d. Досок на них %d, пушек по одной к каждому: %d, их ставить необязательно") % [all, all * 2, all])


## Галереи и балконы по этажам.
func _galleries() -> void:
	var o := y.o
	var fs := Draft.stern_floors(o, float(o.l)).map(func(f: Array) -> Array: return [f[0], [Lang.t("Палуба под главной"), Lang.t("Главная палуба"), Lang.t("Этаж юта"), Lang.t("Этаж полуюта")][clampi(int(f[0]) + 1, 0, 3)]])
	for q: Dictionary in Draft.rooms(o, float(o.l)):
		if q.st == "fore":
			fs.append(["f%d" % int(q.k), Lang.up(NAMES.fore[q.k])])
	if fs.is_empty():
		_say(Lang.t("Вешать не на что: сначала палуба у кормы"), Kit.BAD)
		return
	_deal = clampi(_deal, 0, fs.size() - 1)
	_row(Lang.t("Этаж"), range(fs.size()).map(func(i: int) -> Array: return [fs[i][1], func() -> void:
		_deal = i
		_show(), i == _deal]), 3)
	var key: String = fs[_deal][0]
	var bow := key.begins_with("f")
	var g: Dictionary = (o.gal.get(key, Draft.gallery("none")) as Dictionary).duplicate()
	var put := func(k: String, v: Variant) -> Callable: return func() -> void:
		var all: Dictionary = (o.gal as Dictionary).duplicate(true)
		var n: Dictionary = g.duplicate()
		n[k] = v
		all[key] = n
		y.set_opt("gal", all)
		_show()
	var pick := func(name: String, k: String, list: Array, cols := 4) -> void:
		_row(name, list.map(func(q: Array) -> Array: return [q[0], put.call(k, q[1]), g[k] == q[1]]), cols)
	var kinds := [[Lang.t("Ничего"), "none"], [Lang.t("Открытый балкон"), "open"], [Lang.t("Закрытая галерея"), "shut"]]
	if g.kind == "keep":
		kinds.push_front([Lang.t("Как есть"), "keep"])
	pick.call(Lang.t("Что здесь"), "kind", kinds)
	if g.kind in ["none", "keep"]:
		return
	pick.call(Lang.t("Перила"), "style", range(Balcony.STYLES.size()).map(func(i: int) -> Array: return [Lang.up(Balcony.STYLES[i]), i]), 3)
	if bow:
		_say(Lang.t("Вдоль обоих бортов бака, с дверью в каждой."))
		return
	pick.call(Lang.t("Заход на борта"), "sides", [[Lang.t("только корма"), 0], [Lang.t("на пролёт"), 1], [Lang.t("на два"), 2], [Lang.t("на четыре"), 4]])
	if g.kind == "shut":
		pick.call(Lang.t("Снаружи галереи"), "over", [[Lang.t("Ничего"), false], [Lang.t("Балкон на всю корму"), true]], 2)
	if g.kind == "open" or g.over:
		pick.call(Lang.t("Выходов на балкон"), "n", range(1, 5).map(func(i: int) -> Array: return [str(i), i]))
		pick.call(Lang.t("Где выходы"), "where", range(Balcony.WHERE.size()).map(func(i: int) -> Array: return [Lang.up(Balcony.SPOTS[i]), Balcony.WHERE[i]]), 3)
	if g.kind == "open" and int(key) >= 0 and Draft.rooms(o, float(o.l)).any(func(q: Dictionary) -> bool: return q.st == "aft" and int(q.k) == int(key)):
		_panes(int(key), "gallery")


## Круглые башни: где, какого размера, что наверху, вход и балкон.
func _towers() -> void:
	var o := y.o
	var list: Array = o.towers
	_deal = clampi(_deal, 0, maxi(0, list.size() - 1))
	var keep := func(n: Array) -> void:
		y.set_opt("towers", n)
		_show()
	var top := range(list.size()).map(func(i: int) -> Array: return [Lang.t("Башня %d") % (i + 1) + (Lang.t(", снести") if list[i].get("off", false) else ""), func() -> void:
		_deal = i
		_show(), i == _deal])
	if list.size() < 4:
		top.append([Lang.t("Добавить"), func() -> void:
			var n := list.duplicate(true)
			var q := Draft.tower()
			q.side = -1 if n.any(func(e: Dictionary) -> bool: return int(e.side) == 1 and e.st == "aft") else 1
			n.append(q)
			_deal = n.size() - 1
			keep.call(n)])
	_row(Lang.t("Башни"), top, 4)
	if list.is_empty():
		_say(Lang.t("Пока ни одной. Добавь башню и выбери ей место."))
		return
	var q: Dictionary = list[_deal]
	var put := func(k: String, v: Variant) -> Callable: return func() -> void:
		var n := list.duplicate(true)
		n[_deal][k] = v
		if k == "st":
			n[_deal].k = 0
		keep.call(n)
	var pick := func(name: String, k: String, all: Array, cols := 4) -> void:
		_row(name, all.map(func(e: Array) -> Array: return [e[0], put.call(k, e[1]), q[k] is String and q[k] == e[1] or not q[k] is String and not e[1] is String and float(q[k]) == float(e[1])]), cols)
	pick.call(Lang.t("Где"), "st", [[Lang.t("У кормы"), "aft"], [Lang.t("Посередине"), "mid"], [Lang.t("У бака"), "fore"]], 3)
	pick.call(Lang.t("Борт"), "side", [[Lang.t("Левый"), -1], [Lang.t("Правый"), 1]], 2)
	var rooms := Draft.rooms(o, float(o.l)).filter(func(e: Dictionary) -> bool: return e.st == q.st)
	if rooms.size() > 1:
		pick.call(Lang.t("С какого этажа"), "k", rooms.map(func(e: Dictionary) -> Array: return [Lang.up(NAMES[q.st][e.k]), int(e.k)]), 3)
	pick.call(Lang.t("Поперечник"), "r", [1.0, 1.2, 1.4, 1.6].map(func(v: float) -> Array: return [Lang.t("%s м") % G.fmt(v * 2.0), v]))
	pick.call(Lang.t("Ярусов"), "tiers", [["1", 1], ["2", 2], ["3", 3]], 3)
	pick.call(Lang.t("Наверху"), "roof", Turret.ROOFS.map(func(k: String) -> Array: return [Lang.up(Turret.ROOF[k]), k]), 3)
	pick.call(Lang.t("Вход изнутри"), "doors", range(Turret.DOORS.size()).map(func(i: int) -> Array: return [Lang.up(Turret.DOORS[i]), i]), 3)
	pick.call(Lang.t("Балкон вокруг, выходов на него"), "walk", [[Lang.t("без балкона"), 0], ["1", 1], ["2", 2], ["3", 3]])
	if int(q.walk) > 0 or q.roof == "deck":
		pick.call(Lang.t("Перила"), "style", range(Balcony.STYLES.size()).map(func(i: int) -> Array: return [Lang.up(Balcony.STYLES[i]), i]), 3)
	var up := y.ship()
	var stands := up != null and up.other.any(func(p: Build.Piece) -> bool: return p.data.form == "turret" and int(p.data.side) == int(q.side))
	_row("", [[Lang.t("Оставить") if q.get("off", false) else Lang.t("Снести") if stands else Lang.t("Убрать из заказа"), func() -> void:
		var n := list.duplicate(true)
		if stands:
			n[_deal].off = not q.get("off", false)
		else:
			n.remove_at(_deal)
		keep.call(n)]], 3)


func _masts() -> void:
	var list: Array = y.o.masts
	_deal = clampi(_deal, 0, list.size() - 1)
	_row(Lang.t("Мачты от носа к корме"), range(list.size()).map(func(i: int) -> Array: return [Lang.t("Мачта %d") % (i + 1), func() -> void:
		_deal = i
		_show(), i == _deal]) + ([[Lang.t("Добавить"), func() -> void:
		var n := list.duplicate(true)
		n.append([_gap(n), snappedf(float(n[0][1]) * 0.85, 0.5)])
		n.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
		y.set_opt("masts", n)
		_show()]] if list.size() < 4 and _gap(list) < 1.0 else []) + ([[Lang.t("Убрать эту"), func() -> void:
		var n := list.duplicate(true)
		n.remove_at(_deal)
		y.set_opt("masts", n)
		_show()]] if list.size() > 1 else []), 6)
	var q: Array = list[_deal]
	var tune := func(i: int, d: float, lo: float, hi: float) -> Callable: return func() -> void:
		var n := list.duplicate(true)
		n[_deal][i] = clampf(snappedf(float(n[_deal][i]) + d, 0.01 if i == 0 else 0.5), lo, hi)
		y.set_opt("masts", n)
		_show()
	var x := float(q[0]) * float(y.o.l)
	_step(Lang.t("Место"), Lang.t("%s м к носу") % G.fmt(x) if x > 0.05 else Lang.t("%s м к корме") % G.fmt(-x) if x < -0.05 else Lang.t("середина"), tune.call(0, -0.02, -0.40, 0.36), tune.call(0, 0.02, -0.40, 0.36))
	_step(Lang.t("Высота от киля"), Lang.t("%s м") % G.fmt(float(q[1])), tune.call(1, -0.5, float(y.o.h) + 2.0, float(y.o.l) * 1.3), tune.call(1, 0.5, float(y.o.h) + 2.0, float(y.o.l) * 1.3))
	var free := float(q[1]) - float(y.o.decks[-1])
	_say(Lang.t("Над палубой %s м, рей на ней: %d") % [G.fmt(free), Rigging.tiers(free).size()])


## Самое просторное место для ещё одной мачты. 1 - тесно.
func _gap(list: Array) -> float:
	var xs := [-0.42]
	xs.append_array(list.map(func(q: Array) -> float: return float(q[0])))
	xs.append(0.36)
	xs.sort()
	var best := 1.0
	var wide := 0.20
	for i in xs.size() - 1:
		if float(xs[i + 1]) - float(xs[i]) > wide:
			wide = float(xs[i + 1]) - float(xs[i])
			best = snappedf((float(xs[i + 1]) + float(xs[i])) * 0.5, 0.01)
	return best


func _colors() -> void:
	var c: Dictionary = y.o.paint
	_row(Lang.t("Расцветка"), Draft.DRESS.keys().map(func(k: String) -> Array: return [Draft.DRESS[k][0], func() -> void:
		y.set_opt("paint", (Draft.DRESS[k][1] as Dictionary).duplicate())
		_show(), c.hash() == (Draft.DRESS[k][1] as Dictionary).hash()]), 5)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 6)
	_box.add_child(Kit.label(Lang.t("Или по частям: выбери часть, потом цвет"), 16, PALE, true))
	for k: String in Draft.COATS:
		var b := _swatch(str(c.get(k, "")), Draft.COATS[k], func() -> void:
			_part = k
			_show(), k == _part)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		g.add_child(b)
	_box.add_child(g)
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	var all := [["", Lang.t("дерево")]]
	for q: Array in Paint.GROUPS:
		all.append_array(q[2])
	for q: Array in all:
		var b := _swatch(q[0], q[1], func() -> void:
			var n := c.duplicate()
			n[_part] = q[0]
			y.set_opt("paint", n)
			_show(), str(c.get(_part, "")) == q[0])
		b.custom_minimum_size.x = 204
		f.add_child(b)
	_box.add_child(f)


## Кнопка с пятном краски слева.
func _swatch(c: String, name: String, fn: Callable, on: bool) -> Button:
	var b := Kit.button("", fn, on)
	b.custom_minimum_size = Vector2(120, 48)
	b.mouse_filter = MOUSE_FILTER_PASS
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	h.offset_left = 11
	h.offset_right = -10
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(h)
	var spot := Panel.new()
	spot.add_theme_stylebox_override("panel", Kit.box(Color(c) if c != "" else Color("b98a55"), 7, 0, 2, Kit.BROWN))
	spot.custom_minimum_size = Vector2(28, 28)
	spot.size_flags_vertical = SIZE_SHRINK_CENTER
	spot.mouse_filter = MOUSE_FILTER_IGNORE
	h.add_child(spot)
	var l := Kit.label(name, 16, Kit.BROWN)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = MOUSE_FILTER_IGNORE
	h.add_child(l)
	return b
