class_name VillageScreen
extends Control
## Своя деревня на одном экране. Слева - как живут и что думают о старшем, справа - приказы по разделам. Житель видит общий запас и
## свою долю дел, староста приказывает, а издали экран только показывает: приказы там не слышны.

static var PAGES: Dictionary = Lang.deep({"look": "Вести", "build": "Строить", "stock": "Запас", "ships": "Суда", "trade": "Торговля", "aid": "Помощь", "war": "Война", "law": "Закон"})

var v: Dictionary
var page := ""
var _E: Elder
var _tabs: HBoxContainer
var _side: VBoxContainer
var _box: VBoxContainer
var _note: Label
var _sure := ""  # что просят подтвердить вторым касанием
var _with: Dictionary = {}  # с какой деревней дело
var _sell: Dictionary = {}
var _buy: Dictionary = {}
var _gift := 0
var _ship: Vehicle = null  # какое судно снаряжаем
var _ports: Array = []


## arg: деревня или [деревня, раздел].
func setup(arg: Variant) -> void:
	v = arg[0] if arg is Array else arg if arg else {}
	page = arg[1] if arg is Array else ""


func _ready() -> void:
	_E = G.folk.elder
	if v.is_empty():
		v = _E.village()
	if page == "":
		page = "build" if _E.heads(v) else "stock"
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1160, 620)
	c.add_child(p)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 8)
	p.add_child(all)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	all.add_child(_tabs)
	_note = Kit.wrap("", 16, Color(Kit.IV, 0.85))
	all.add_child(_note)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.size_flags_vertical = SIZE_EXPAND_FILL
	all.add_child(h)
	var ls := Kit.scroll()
	ls.custom_minimum_size = Vector2(318, 0)
	ls.size_flags_horizontal = SIZE_FILL
	h.add_child(ls)
	_side = VBoxContainer.new()
	_side.custom_minimum_size = Vector2(306, 0)
	_side.add_theme_constant_override("separation", 5)
	ls.add_child(_side)
	var sc := Kit.scroll()
	h.add_child(sc)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 7)
	_box.size_flags_vertical = SIZE_EXPAND_FILL
	sc.add_child(_box)
	_show()


## Слышат ли сейчас приказы.
func _near() -> bool:
	return _E.near(v)


func _say(text: String, bad := false) -> void:
	_note.text = text
	_note.add_theme_color_override("font_color", Kit.BAD if bad else Color(Kit.IV, 0.9))
	if bad:
		G.snd.ui("ui_no", -6.0)


func _show(keep := false) -> void:
	if v.is_empty() or not _E.lives(v):
		G.hud.close.call_deferred()
		return
	Kit.clear(_tabs)
	Kit.clear(_side)
	Kit.clear(_box)
	var head := _E.heads(v)
	for k: String in PAGES:
		if head or k in ["look", "stock"]:
			_tab(PAGES[k], k == page, _open.bind(k))
	if head:
		_tab(Lang.t("Одежда"), false, func() -> void: G.hud.open("dress", {"v": v}))
	_tabs.add_child(Kit.spacer())
	_tab(Lang.t("Закрыть"), false, G.hud.close)
	if not keep:
		_say(_hint())
	_state()
	match page:
		"look":
			_look()
		"build":
			_build()
		"stock":
			_stock()
		"ships":
			_ships()
		"trade", "aid", "war":
			_ties()
		"law":
			_law()


func _open(k: String) -> void:
	page = k
	_sure = ""
	_sell = {}
	_buy = {}
	_gift = 0
	_show()


func _tab(name: String, on: bool, fn: Callable) -> void:
	var b := Kit.button(name, fn, on)
	b.custom_minimum_size = Vector2(112, 44)
	b.add_theme_font_size_override("font_size", Kit.fs(16))
	_tabs.add_child(b)


func _hint() -> String:
	if _E.heads(v) and not _near():
		return Lang.t("Ты далеко, за старшего %s. Прежние приказы исполняют, новые услышат, когда вернёшься") % Elder.name_at(v, int(_E.me.get("deputy", 0)))
	match page:
		"look":
			return Lang.t("Что случилось в деревне за последние дни")
		"build":
			return Lang.t("Скажи, что строить следующим. Справа - сколько материала есть и сколько нужно, недостающее добудут")
		"ships":
			return Lang.t("Коснись свободного судна, чтобы отправить его в путь. Новое строят такое, какое здесь уже видели")
		"trade":
			return Lang.t("Выбери соседей, потом касайся товара: сколько везём и что взять взамен")
		"aid":
			return Lang.t("Соседи помнят добро: пошли им еду, материал или людей в помощь")
		"war":
			return Lang.t("Война стоит людей и доверия. Проиграешь - будем платить дань")
		"law":
			return Lang.t("Выслушай всех и реши по вине. Осудишь невиновного или спустишь вору - люди запомнят")
	return Lang.t("На что налегать и сколько еды держать. Коснись вещи, чтобы взять её или отдать") if _E.heads(v) else Lang.t("Общий запас: в день можно взять понемногу. Своё отдают сюда же, это зачтётся")


# --- слева: как дела


func _line(text: String, size := 16, c := Color(Kit.IV, 0.9)) -> void:
	_side.add_child(Kit.wrap(text, size, c))


func _bar(k: float, col: Color) -> void:
	var g := Bar.new()
	g.k = k
	g.col = col
	g.custom_minimum_size = Vector2(0, 16)
	_side.add_child(g)


func _state() -> void:
	var kids := (v.get("kids", []) as Array).size()
	_side.add_child(Kit.label(v.name, 24, Kit.IV, true))
	var both := Kin.sexes(v)
	_line(Lang.t("Взрослых %d, детей %d") % [int(v.pop), kids])
	_line(Lang.t("Мужчин %d, женщин %d") % [both.x, both.y], 15, Kit.BAD if both.x == 0 or both.y == 0 else Color(Kit.IV, 0.75))
	_line(Lang.t("Мест для семей: %d") % G.folk.homes(v))
	var d := Larder.days(v)
	_line(Lang.t("Еды на %s %s") % [G.fmt(snappedf(d, 0.1)), Lang.t("суток")])
	_bar(d / Larder.keep(v), Kit.BAD if d < 1.6 else Kit.GREEN)
	if _E.heads(v):
		var k := _E.trust()
		_line(Lang.t("Люди: %s") % Elder.trust_word(k))
		_bar(k / 100.0, Kit.BAD if k < Elder.LOW else Kit.AC if k < 55.0 else Kit.GREEN)
		for f: Array in _E.reasons().slice(0, 4):
			_line(("+ " if float(f[1]) > 0.0 else "- ") + str(f[0]), 15, Color("b9d58a") if float(f[1]) > 0.0 else Color("e8a58a"))
		if _E.me.has("ask"):
			_line(Lang.t("Сход соберут %s") % (Lang.t("сегодня") if float(_E.me.ask) - G.sky.time < 0.5 else Lang.t("завтра") if float(_E.me.ask) - G.sky.time < 1.5 else Lang.t("через два дня")), 15, Kit.BAD)
		_line(Lang.t("Заместитель: %s") % Elder.name_at(v, int(_E.me.get("deputy", 0))), 15, Color(Kit.IV, 0.75))
		_side.add_child(Kit.spacer(4.0))
		_side.add_child(_small(Lang.t("Сложить полномочия") if _sure != "down" else Lang.t("Точно? Коснись ещё раз"), func() -> void:
			if _sure != "down":
				_sure = "down"
				_say(Lang.t("Выберут другого, а ты останешься жителем. Доброе имя не пострадает"))
				_show(true)
				return
			_E.step_down()
			G.hud.close()))
	else:
		var left := maxf(0.0, float(_E.me.due) - G.sky.time)
		_line(Lang.t("Твоя доля дел: %d из %d") % [mini(int(_E.me.share), int(Elder.SHARE)), int(Elder.SHARE)])
		_bar(float(_E.me.share) / Elder.SHARE, Kit.AC if float(_E.me.share) < Elder.SHARE else Kit.GREEN)
		_line(Lang.t("Смотреть будут через %s %s. Еда, материал и помощь деревне идут в счёт") % [G.fmt(snappedf(left, 0.1)), Lang.t("суток")], 15, Color(Kit.IV, 0.75))
		_line((Lang.t("Дом: метров %d отсюда") % roundi(G.flat(G.vec(_E.me.home)).distance_to(G.flat(G.player.global_position)))) if not (_E.me.home as Array).is_empty() else Lang.t("Дом тебе ещё строят, ночуй у огня"), 15, Color(Kit.IV, 0.75))
		_side.add_child(Kit.spacer(4.0))
	_side.add_child(_small(Lang.t("Уехать из деревни") if _sure != "go" else Lang.t("Точно? Коснись ещё раз"), func() -> void:
		if _sure != "go":
			_sure = "go"
			_say(Lang.t("Дом отдадут другим, а доброе имя останется при тебе"))
			_show(true)
			return
		_E.leave()
		G.hud.close()))


func _small(text: String, fn: Callable) -> Button:
	var b := Kit.button(text, fn)
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", Kit.fs(16))
	b.mouse_filter = MOUSE_FILTER_PASS
	return b


# --- справа: разделы


func _head(text: String) -> void:
	_box.add_child(Kit.label(text, 19, Kit.AC, true))


func _grid(n := 2) -> GridContainer:
	var g := GridContainer.new()
	g.columns = n
	g.size_flags_horizontal = SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 7)
	_box.add_child(g)
	return g


## Кнопка в две строки: что это и зачем, справа - сколько стоит. off - почему нельзя.
func _card(to: Container, title: String, sub: String, right: String, fn: Callable, off := "", icon := "") -> Button:
	var b := Kit.button("", fn)
	b.custom_minimum_size = Vector2(0, 74 if sub != "" or off != "" else 60)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.mouse_filter = MOUSE_FILTER_PASS
	b.clip_contents = true
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -12
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	b.add_child(row)
	if icon != "":
		var ic := TextureRect.new()
		ic.texture = G.icon(icon)
		ic.custom_minimum_size = Vector2(44, 44)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(ic)
	var t := VBoxContainer.new()
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	t.mouse_filter = MOUSE_FILTER_IGNORE
	t.add_theme_constant_override("separation", 0)
	row.add_child(t)
	var top := HBoxContainer.new()
	top.mouse_filter = MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 8)
	t.add_child(top)
	for i in 2:
		var text := title if i == 0 else off if off != "" else sub
		if text == "":
			continue
		var l := Kit.label(text, 19 if i == 0 else 17, Kit.BROWN if i == 0 else Color("8f2f10") if off != "" else Color(Kit.BROWN, 0.88), i == 0)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.mouse_filter = MOUSE_FILTER_IGNORE
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		(top if i == 0 else t).add_child(l)
	if right != "":
		var l := Kit.label(right, 18, Color("a3541a"), true)
		l.mouse_filter = MOUSE_FILTER_IGNORE
		top.add_child(l)
	b.modulate.a = 1.0 if off == "" else 0.86
	to.add_child(b)
	return b


## Раздел пуст: одна строка посередине.
func _void(text: String) -> void:
	var l := Kit.wrap(text, 20, Color(Kit.IV, 0.75))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = SIZE_EXPAND_FILL
	_box.add_child(l)


func _look() -> void:
	var news: Array = _E.me.get("news", [])
	if news.is_empty():
		_void(Lang.t("Пока всё тихо"))
	for q: Array in news:
		var ago := G.sky.time - float(q[1])
		var when := Lang.t("сегодня") if int(q[1]) == G.sky.day() else Lang.t("вчера") if int(q[1]) == G.sky.day() - 1 else Lang.t("%d дн. назад") % maxi(1, roundi(ago))
		_box.add_child(Kit.wrap("%s: %s" % [Lang.up(when), Lang.low(str(q[0]))], 17, Kit.BAD if q[2] == "bad" else Color("b9d58a") if q[2] == "ok" else Kit.IV))


func _build() -> void:
	var S := _E.steward
	var list: Array = _E.me.queue
	var now := _now()
	_head(Lang.t("Сейчас и дальше"))
	_box.add_child(Kit.wrap(now if now != "" else Lang.t("Стройки сейчас нет"), 16))
	for i in list.size():
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var l := Kit.label("%d. %s" % [i + 1, Steward.NAMES[list[i]]], 17)
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		h.add_child(l)
		if i > 0:
			h.add_child(_small(Lang.t("Раньше"), func() -> void:
				S.first(i)
				_show()))
		h.add_child(_small(Lang.t("Отменить"), func() -> void:
			S.drop(i)
			_show()))
		_box.add_child(h)
	_choices(Lang.t("Дома"), Steward.HOMES)
	_choices(Lang.t("Хозяйство"), Steward.WORKS)


## Что строят прямо сейчас и сколько осталось.
func _now() -> String:
	var q: Array = v.queue
	if q.is_empty() or (v.done as Array).is_empty():
		return ""
	var all := maxi(q.size(), (v.get("plan", []) as Array).size())
	var what: String = Steward.NAMES.get(v.done[-1], Lang.t("Дом")) if not v.has("lot") else Lang.t("Дом")
	return Lang.t("%s: готово на %d%%") % [what, clampi(100 - 100 * q.size() / maxi(1, all), 0, 99)]


func _choices(title: String, kinds: Array) -> void:
	var S := _E.steward
	_head(title)
	var g := _grid()
	for k: String in kinds:
		var c := S.cost(v, k)
		var no := S.can(v, k)
		var have := int(v.stock.get(c.id, 0))
		_card(g, Steward.NAMES[k], Steward.USE[k], Lang.t("%d из %d") % [mini(have, int(c.n)), int(c.n)], _order.bind(k), no, c.id)


func _order(k: String) -> void:
	if not _near():
		_say(_hint(), true)
		return
	var no := _E.steward.order(v, k)
	if no == "":
		_say(Lang.t("%s: приказ принят") % Steward.NAMES[k])
	else:
		_say(no, true)
	_show(true)


func _stock() -> void:
	if _E.heads(v):
		_head(Lang.t("На что налегать"))
		var h := _grid(4)
		for k: String in Steward.FOCUS:
			var b := Kit.button(Steward.FOCUS[k], func() -> void:
				if not _near():
					_say(_hint(), true)
					return
				_E.me.focus = k
				_show(), _E.me.focus == k)
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.mouse_filter = MOUSE_FILTER_PASS
			h.add_child(b)
		var n := HBoxContainer.new()
		n.add_theme_constant_override("separation", 8)
		var l := Kit.label(Lang.t("Держать еды на %d %s") % [int(_E.me.norm), G.plural(int(_E.me.norm), Lang.t("день"), Lang.t("дня"), Lang.t("дней"))], 17)
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		n.add_child(l)
		for d: int in [-1, 1]:
			var b := _small("  -  " if d < 0 else "  +  ", func() -> void:
				_E.me.norm = clampi(int(_E.me.norm) + d, 1, int(Larder.keep(v)))
				_show())
			b.custom_minimum_size = Vector2(64, 44)
			n.add_child(b)
		_box.add_child(n)
	_head(Lang.t("Общий запас: взять"))
	var ids := (v.stock as Dictionary).keys().filter(func(id: String) -> bool: return int(v.stock[id]) > 0)
	ids.sort_custom(func(a: String, b: String) -> bool: return Folk.price(a) * int(v.stock[a]) > Folk.price(b) * int(v.stock[b]))
	_goods(ids, func(id: String) -> int: return int(v.stock[id]), func(id: String) -> void:
		var no := _E.take(v, id)
		_say(no if no != "" else Lang.t("Взял: %s") % Lang.low(Items.title(id)), no != "")
		_show(true))
	_head(Lang.t("Своё: отдать"))
	var own := []
	for q in G.player.bag.slots:
		if not q.is_empty() and q.id != "coin" and Folk.price(q.id) > 0 and not q.id in own:
			own.append(q.id)
	_goods(own, func(id: String) -> int: return G.player.bag.count(id), func(id: String) -> void:
		if Items.get_def(id).has("food"):
			if G.player.bag.take(id, 1):
				_E.returned(id, 1)
				G.folk.feed(v, id, 1)
		else:
			_E.put(v, id, 1)
		_say(Lang.t("Отдал: %s") % Lang.low(Items.title(id)))
		_show(true))


func _goods(ids: Array, count: Callable, fn: Callable) -> void:
	if ids.is_empty():
		_box.add_child(Kit.wrap(Lang.t("Пусто"), 16, Color(Kit.IV, 0.6)))
		return
	var g := _grid()
	for id: String in ids:
		_card(g, Items.title(id), "", "×%d" % int(count.call(id)), fn.bind(id), "", id)


func _ships() -> void:
	var S := _E.steward
	var L := _E.ties
	var all := Harbor.ships_of(v)
	if not all.is_empty():
		_head(Lang.t("Наши суда"))
		var f := _grid()
		for s: Vehicle in all:
			var free: bool = G.folk.harbor._idle(s) and not L.wait.any(func(q: Dictionary) -> bool: return q.get("ship") == s)
			var b := _card(f, Lang.t("Лодка, %s м") % G.fmt(snappedf(s._len, 0.1)) if s._len < 6.5 else Lang.t("Судно, %d м") % roundi(s._len), L.where(s), Lang.t("в путь") if free else "", func() -> void:
				_ship = s if free and _ship != s else null
				_show())
			if s == _ship:
				Kit.mark(b, true)
		_box.add_child(_small(Lang.t("Без приказа в рейсы не ходят") if v.get("stay_home", false) else Lang.t("Ходят в рейсы и сами"), func() -> void:
			v.stay_home = not v.get("stay_home", false)
			_show()))
		if is_instance_valid(_ship) and _ship in all:
			_tour()
			return
	_head(Lang.t("Построить"))
	var g := _grid()
	for k: String in Folk.FLEET:
		var c := S.cost(v, k)
		_card(g, Steward.NAMES[k], Steward.USE[k], Lang.t("%d из %d") % [mini(int(v.stock.get(c.id, 0)), int(c.n)), int(c.n)], _order.bind(k), S.can(v, k), c.id)


# --- соседи


func _ties() -> void:
	var L := _E.ties
	var list := L.known(v)
	if list.is_empty():
		_void(Lang.t("Соседей мы пока не знаем"))
		return
	if _with.is_empty() or not list.any(func(w: Dictionary) -> bool: return w.id == _with.id):
		_with = list[0]
	var g := _grid()
	for w: Dictionary in list:
		var b := _card(g, w.name, "%s, %s" % [Lang.t("%d м") % (roundi(G.flat(w.p).distance_to(G.flat(v.p)) / 10.0) * 10), L.regard(v, w)], "", func() -> void:
			_with = w
			_open(page))
		if w.id == _with.id:
			Kit.mark(b, true)
	match page:
		"trade":
			_trade()
		"aid":
			_aid()
		"war":
			_war()


## Чем повезут и почему нельзя.
func _road() -> String:
	var no := _E.ties.why_not(v, _with)
	if no != "":
		_box.add_child(Kit.wrap(no, 16, Kit.BAD))
		return no
	var by := _E.ties.means(v, _with)
	var kg := Ties.heft(_sell)
	_box.add_child(Kit.wrap((Lang.t("Пойдёт судно, берёт %d кг") if by.has("ship") else Lang.t("Понесут на плечах, самое большее %d кг")) % int(by.kg) + Lang.t(". Выбрано %d кг") % roundi(maxf(kg, Ties.heft(_buy))), 16))
	return ""


## Касание прибавляет понемногу, после последнего - снова ничего.
func _more(d: Dictionary, id: String, most: int) -> void:
	var step := maxi(1, ceili(most / 4.0))
	var n := int(d.get(id, 0))
	d[id] = 0 if n >= most else mini(most, n + step)
	_show()


func _pickable(d: Dictionary, ids: Array, most: Callable, cost: Callable) -> void:
	if ids.is_empty():
		_box.add_child(Kit.wrap(Lang.t("Нечего"), 16, Color(Kit.IV, 0.6)))
		return
	var g := _grid()
	for id: String in ids:
		var top := int(most.call(id))
		var n := int(d.get(id, 0))
		var sub: String = cost.call(id, n) if cost.is_valid() else ""
		var b := _card(g, Items.title(id), sub, Lang.t("%d из %d") % [n, top], _more.bind(d, id, top), "", id)
		if n > 0:
			Kit.mark(b, true)


func _coins(n: int) -> String:
	return "%d %s" % [n, G.plural(n, Lang.t("монета"), Lang.t("монеты"), Lang.t("монет"))]


func _trade() -> void:
	if _road() != "":
		return
	var w := _with
	var ours := (v.stock as Dictionary).keys().filter(func(id: String) -> bool: return mini(int(v.stock[id]), Market.need(w, id)) > 0 and Folk.price(id) > 0)
	ours.sort_custom(func(a: String, b: String) -> bool: return Market.bid(w, a, 1) > Market.bid(w, b, 1))
	var theirs := (w.get("stock", {}) as Dictionary).keys().filter(func(id: String) -> bool: return int(w.stock[id]) > 0 and Folk.price(id) > 0)
	theirs.sort_custom(func(a: String, b: String) -> bool: return Folk.price(a) > Folk.price(b))
	var gain := 0
	for id: String in _sell:
		gain += Market.bid(w, id, int(_sell[id])) if int(_sell[id]) > 0 else 0
	var spend := 0
	for id: String in _buy:
		spend += Market.ask(w, id, int(_buy[id])) if int(_buy[id]) > 0 else 0
	var go := Kit.button(Lang.t("Отправить: выручим %d, потратим %d") % [mini(gain, int(w.coins)), spend], _ship_off, true)
	go.mouse_filter = MOUSE_FILTER_PASS
	_box.add_child(go)
	_box.add_child(Kit.wrap(Lang.t("В нашей казне %s, у них %s") % [_coins(int(v.coins)), _coins(int(w.coins))], 15, Color(Kit.IV, 0.7)))
	_head(Lang.t("Везём продать"))
	_pickable(_sell, ours, func(id: String) -> int: return mini(int(v.stock[id]), Market.need(w, id)), func(id: String, n: int) -> String: return Lang.t("дадут %d") % Market.bid(w, id, maxi(1, n)))
	_head(Lang.t("Купить у них"))
	_pickable(_buy, theirs, func(id: String) -> int: return int(w.stock[id]), func(id: String, n: int) -> String: return Lang.t("просят %d") % Market.ask(w, id, maxi(1, n)))


func _ship_off() -> void:
	if not _near():
		_say(_hint(), true)
		return
	var no := _E.ties.trade(v, _with, _sell, _buy) if page == "trade" else _E.ties.aid(v, _with, _sell)
	if no != "":
		_say(no, true)
		return
	_sell = {}
	_buy = {}
	_say(Lang.t("Приказ принят: собираются в деревню %s") % _with.name)
	_show(true)


func _aid() -> void:
	var w := _with
	var d := Larder.days(w) if w.get("ready", false) else 3.0
	_box.add_child(Kit.wrap("%s: %s" % [w.name, Lang.t("там голодно, ждут еды") if d < 1.6 else Lang.t("строятся, материал и руки пригодятся") if not (w.queue as Array).is_empty() else Lang.t("живут без нужды, но подарку рады")], 16, Kit.BAD if d < 1.6 else Kit.IV))
	if _road() != "":
		return
	var some := _sell.values().any(func(n: Variant) -> bool: return int(n) > 0)
	var go := Kit.button(Lang.t("Послать выбранное") if some else Lang.t("Послать троих на помощь, без груза"), _ship_off, true)
	go.mouse_filter = MOUSE_FILTER_PASS
	_box.add_child(go)
	var ids := (v.stock as Dictionary).keys().filter(func(id: String) -> bool: return int(v.stock[id]) > 0 and (Beach._fill(id) > 0.0 or Gifts.WORTH.has(id) or id in ["medicine", "bandage", "rope", "cloth"]))
	ids.sort_custom(func(a: String, b: String) -> bool: return Beach._fill(a) * int(v.stock[a]) > Beach._fill(b) * int(v.stock[b]))
	_head(Lang.t("Что послать"))
	_pickable(_sell, ids, func(id: String) -> int: return int(v.stock[id]), Callable())


func _war() -> void:
	var L := _E.ties
	var w := _with
	var at_war := G.folk.war.at_war(v, w)
	var k := L.odds(v, w)
	_box.add_child(Kit.wrap(Lang.t("%s: жителей %d. Если дойдёт до боя, %s") % [w.name, int(w.pop), Ties.odds_word(k)], 17, Kit.BAD if k < 0.85 else Kit.IV))
	var act := func(fn: Callable, good: String) -> void:
		if not _near():
			_say(_hint(), true)
			return
		var no: String = fn.call()
		_say(good if no == "" else no, no != "")
		_show(true)
	if not at_war:
		_card(_box, Lang.t("Объявить войну") if _sure != "war" else Lang.t("Точно объявить? Коснись ещё раз"), Lang.t("Торговля с ними встанет, их друзья отвернутся, наши будут ворчать"), "", func() -> void:
			if _sure != "war":
				_sure = "war"
				_show()
				return
			_sure = ""
			act.call(L.declare.bind(v, w), Lang.t("Война объявлена")))
		return
	_card(_box, Lang.t("Вести людей в поход"), Lang.t("Пойдёт до %d человек. Победим - станут платить дань") % mini(Ties.ARMY, maxi(0, int(v.pop) - 2)), "", func() -> void: act.call(L.march.bind(v, w), Lang.t("Люди берут оружие и выступают")))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var l := Kit.label(Lang.t("Дары: %s") % _coins(_gift), 17)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(l)
	for d: int in [-10, 10]:
		var b := _small("  -  " if d < 0 else "  +  ", func() -> void:
			_gift = clampi(_gift + d, 0, int(v.coins))
			_show())
		b.custom_minimum_size = Vector2(64, 44)
		h.add_child(b)
	_box.add_child(h)
	_card(_box, Lang.t("Предложить мир"), Lang.t("С дарами согласятся охотнее"), "", func() -> void: act.call(L.peace.bind(v, w, _gift), Lang.t("Гонец в пути, ответ принесёт сам")))


# --- закон


func _law() -> void:
	var L := _E.law
	var c := L.case()
	if c.is_empty():
		_void(Lang.t("Сейчас судить некого. Придут с тяжбой - позовут"))
	else:
		_head(Law.PLOTS[c.kind].n)
		_box.add_child(Kit.wrap(L.text("text"), 18))
		var ask := {"a": Lang.t("Спросить: %s") % c.a, "b": Lang.t("Спросить: %s") % c.b, "c": Lang.t("Расспросить соседей")}
		for k: String in ask:
			if k in c.heard:
				_box.add_child(Kit.wrap("%s: %s" % [c.a if k == "a" else c.b if k == "b" else Lang.t("Соседи"), L.text(k)], 16, Color("f0dcae")))
		var h := _grid(3)
		for k: String in ask:
			if not k in c.heard:
				h.add_child(_small(ask[k], func() -> void:
					L.hear(k)
					_show()))
				(h.get_child(-1) as Control).size_flags_horizontal = SIZE_EXPAND_FILL
		_head(Lang.t("Твоё решение: %s") % c.b)
		var g := _grid(2)
		var sub := {"pardon": Lang.t("Отпустить с миром"), "fine": Lang.t("Шесть монет в казну"), "work": Lang.t("Лес рубить и строить на всех"), "jail": Lang.t("Полтора дня под замком"), "exile": Lang.t("Уйдёт и не вернётся")}
		for k: String in Law.DO:
			_card(g, Law.DO[k], sub[k], "", func() -> void:
				if not _near():
					_say(_hint(), true)
					return
				var no := L.why_not(v, k)
				_say(no if no != "" else L.rule(v, k), no != "")
				_show(true), L.why_not(v, k))
	var list: Array = v.get("convicts", [])
	if not list.is_empty():
		_head(Lang.t("Сидят в остроге"))
		var g := _grid(2)
		for q: Dictionary in list:
			_card(g, str(q.get("name", Person.name_of(v, int(q.index)))), Lang.t("выйдет через %s %s. Коснись, чтобы отпустить") % [G.fmt(snappedf(maxf(0.0, float(q.t) - G.sky.time), 0.1)), Lang.t("суток")], "", func() -> void:
				L.release(v, q)
				_show())


## Судно в путь: порты по порядку и что везти.
func _tour() -> void:
	var L := _E.ties
	var list := L.ports(v)
	var go := Kit.button(Lang.t("Отправить в путь") if not _ports.is_empty() else Lang.t("Отправить по ближайшим портам"), func() -> void:
		if not _near():
			_say(_hint(), true)
			return
		var no := L.tour(v, _ship, _ports.duplicate(), _sell)
		if no == "":
			_ship = null
			_ports = []
			_sell = {}
		_say(no if no != "" else Lang.t("Приказ принят: грузятся и пойдут. Можно пойти с ними, поднимись на борт до отхода"), no != "")
		_show(true), true)
	go.mouse_filter = MOUSE_FILTER_PASS
	_box.add_child(go)
	_head(Lang.t("Порты по порядку"))
	if list.is_empty():
		_box.add_child(Kit.wrap(Lang.t("Портов мы пока не знаем"), 16, Color(Kit.IV, 0.6)))
	var g := _grid()
	for w: Dictionary in list:
		var i := _ports.find(str(w.id))
		var b := _card(g, w.name, Lang.t("%d м") % (roundi(G.flat(w.p).distance_to(G.flat(v.p)) / 10.0) * 10), str(i + 1) if i >= 0 else "", func() -> void:
			if str(w.id) in _ports:
				_ports.erase(str(w.id))
			else:
				_ports.append(str(w.id))
			_show())
		if i >= 0:
			Kit.mark(b, true)
	_head(Lang.t("Что везти, %d кг") % roundi(Ties.heft(_sell)))
	var ids := (v.stock as Dictionary).keys().filter(func(id: String) -> bool: return int(v.stock[id]) > 1 and Folk.price(id) > 0)
	ids.sort_custom(func(a: String, b: String) -> bool: return Folk.price(a) * int(v.stock[a]) > Folk.price(b) * int(v.stock[b]))
	_pickable(_sell, ids, func(id: String) -> int: return int(v.stock[id]), Callable())


## Полоска: сколько из скольких.
class Bar extends Control:
	var k := 0.0
	var col := Color.WHITE

	func _draw() -> void:
		Kit.gauge(self, Rect2(Vector2.ZERO, size), clampf(k, 0.0, 1.0), col)
