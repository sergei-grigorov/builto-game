class_name SquadScreen
extends Control
## Приказы: вкладки «Отряд» и «Команда судна». Слева люди - можно выбрать одного или всех, справа приказы для них.

var who: Person = null
var _s: Squad
var _m: Dictionary = {}
var _page := ""
var _all := false  # вкладка «Эскадра»
var _to: Squad = null  # на какое судно везут груз
var _many: Dictionary = {}  # сколько готовить: вещь -> штук
var _box: VBoxContainer
var _men: VBoxContainer
var _note: Label
var _tabs: HBoxContainer


func _ready() -> void:
	_s = G.folk.squad
	if who and who.brain is Mate:
		_s = (who.brain as Mate).s
		_m = (who.brain as Mate).m
	elif _s.mates.is_empty() or G.player.deck != null and G.folk.fleet.crews().any(func(q: Squad) -> bool: return not q.mates.is_empty()):
		_s = G.folk.fleet.lead()
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1120, 610)
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	v.add_child(_tabs)
	_note = Kit.wrap("", 16, Color(Kit.IV, 0.85))
	v.add_child(_note)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(h)
	var ms := Kit.scroll()
	ms.custom_minimum_size = Vector2(320, 0)
	ms.size_flags_horizontal = SIZE_FILL
	h.add_child(ms)
	_men = VBoxContainer.new()
	_men.custom_minimum_size = Vector2(306, 0)
	_men.add_theme_constant_override("separation", 6)
	ms.add_child(_men)
	var sc := Kit.scroll()
	h.add_child(sc)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 7)
	sc.add_child(_box)
	_show()


func _tab(name: String, on: bool, fn: Callable) -> void:
	var b := Kit.button(name, fn, on)
	b.custom_minimum_size = Vector2(110, 42)
	b.add_theme_font_size_override("font_size", 16)
	_tabs.add_child(b)


func _show() -> void:
	Kit.clear(_tabs)
	Kit.clear(_men)
	Kit.clear(_box)
	var F := G.folk.fleet
	for s: Squad in [G.folk.squad] + F.crews():
		var n := Lang.t("Отряд") if not s.sea else Lang.t("Команда судна") if F.others.is_empty() else "«%s»" % F.title(s)
		_tab("%s: %d" % [n, s.mates.size()], s == _s and not _all, func() -> void:
			_s = s
			_all = false
			_m = {}
			_page = ""
			_show())
	if not F.others.is_empty():
		_tab(Lang.t("Эскадра"), _all, func() -> void:
			_all = true
			_m = {}
			_page = ""
			_show())
	_tabs.add_child(Kit.spacer())
	_tab(Lang.t("Закрыть"), true, G.hud.close)
	if _s.sea:
		_s._find_vessel()
	var ship := _s.vessel if _s.sea else null
	_note.text = _s.note()
	if ship:
		_note.text = Lang.t("%s. Рук %d, для полного хода нужно %d. %s") % [Hold.note(ship), _s.mates.size(), int(ship.hands()), _s.note()]
	if not _s.goal.is_empty():
		_note.text += Lang.t(". Готовят: %s") % _s.goal_note()
	if not _s.mine.is_empty():
		_note.text += Lang.t(". Шахта: %s") % Mine.note(_s.mine)
	if _all:
		_fleet_page()
		return
	if _s.mates.is_empty():
		_box.add_child(Kit.wrap(Lang.t("Здесь пока никого. Помоги деревне и поговори с её жителями: в разговоре можно позвать в отряд или в команду судна, даже если судна ещё нет."), 17))
		return
	_men.add_child(_man(Lang.t("Всем"), _m.is_empty(), func() -> void:
		_m = {}
		_show()))
	for m: Dictionary in _s.mates:
		var what: String = Squad.ROLES[m.role] if _s.sea else "%s, %s" % [Squad.TRADES.get(m.trade, ""), Squad.JOBS.get(m.job, "")]
		if m.get("cap", false):
			what = Lang.t("капитан")
		if _s.ashore and m.get("watch", false):
			what = Lang.t("караульный на судне")
		if m.get("weak", false):
			what += Lang.t(", голоден")
		_men.add_child(_man("%s: %s" % [m.name, what], m == _m, func() -> void:
			_m = m
			_show()))
	match _page:
		"make":
			_making()
			return
		"big":
			_big()
			return
		"mine":
			_mining()
			return
		"bring", "carry":
			_cargo(_page == "bring")
			return
	if not _m.is_empty():
		_personal(ship)
	var aboard := _s.sea and ship and not _s.ashore
	if aboard:
		_ship_orders(ship)
	else:
		_land_orders(ship)


func _man(name: String, on: bool, fn: Callable) -> Button:
	var b := Kit.button(name, fn, on)
	b.add_theme_font_size_override("font_size", 14)
	b.custom_minimum_size = Vector2(300, 40)
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.clip_text = true
	return b


## Лично этому человеку: ремесло или должность, перевод, роспуск.
func _personal(ship: Vehicle) -> void:
	var list := []
	if _s.sea:
		for r: String in ["helm", "sail", "cook", "carp", "guard", "gun", "look"]:
			list.append([Lang.up(Squad.ROLES[r]), func() -> void:
				_s.set_role(_m, r, ship)
				_say("%s: %s" % [_m.name, Squad.ROLES[r]], "ok", true), _m.role == r])
	else:
		for r: String in Squad.TRADES:
			list.append([Lang.up(Squad.TRADES[r]), func() -> void:
				_m.trade = r
				_m.job = "own"
				_say("%s: %s" % [_m.name, Squad.TRADES[r]], "ok", true), _m.trade == r])
	_rows("%s: %s" % [_m.name, Lang.t("должность") if _s.sea else Lang.t("ремесло")], list)
	if _s.sea:
		var F := G.folk.fleet
		var ships := []
		for v in F.free_ships():
			ships.append([Lang.t("Капитаном на судно %d м") % int(v._len), func() -> void:
				var r := F.appoint(_m, _s, v)
				_m = {}
				_say(r, "ok" if G.folk.fleet.of(v) != null else "bad", true)])
		if not ships.is_empty():
			_rows(Lang.t("Свободные суда рядом"), ships.slice(0, 3), 2)
		var to := []
		for c in F.crews():
			if c != _s and c.vessel:
				to.append([Lang.t("На «%s»") % F.title(c), func() -> void:
					var bad := _s.move(_m, c)
					_say(bad if bad != "" else Lang.t("%s переходит на «%s»: %s") % [_m.name, F.title(c), Squad.ROLES[_m.role]], "bad" if bad != "" else "ok", true)
					_m = {}])
		if not to.is_empty():
			_rows(Lang.t("Перевести"), to)
	_rows("", [[Lang.t("В сухопутный отряд") if _s.sea else Lang.t("На судно, в команду"), func() -> void:
		var to: Squad = G.folk.squad if _s.sea else G.folk.crew
		var bad := _s.move(_m, to)
		_say(bad if bad != "" else Lang.t("%s теперь %s") % [_m.name, Lang.t("в отряде") if not to.sea else Lang.t("в команде, %s") % Squad.ROLES[_m.role]], "bad" if bad != "" else "ok", true)
		_m = {}], [Lang.t("Распустить"), func() -> void:
		var q := _s.person(_m)
		if q:
			_s.dismiss(q)
		else:
			_s.mates.erase(_m)
		_m = {}
		_show()]])


func _ship_orders(ship: Vehicle) -> void:
	_rows(Lang.t("Ход"), [[Lang.t("Полный вперёд"), _cmd.bind("go"), _s.go and _s.canvas > 0.9], [Lang.t("Малый вперёд"), _cmd.bind("slow"), _s.go and _s.canvas < 0.9], [Lang.t("Лечь в дрейф"), _cmd.bind("stop"), not _s.go and not ship.moored]])
	_rows(Lang.t("Курс"), [[Lang.t("Держать курс"), _cmd.bind("hold")], [Lang.t("Курс по взгляду"), _cmd.bind("course")], [Lang.t("Лево руля"), _cmd.bind("left")], [Lang.t("Право руля"), _cmd.bind("right")]], 4)
	_rows("", [[Lang.t("Поднять якорь") if ship.moored else Lang.t("Отдать якорь"), _cmd.bind("moor"), ship.moored], [Lang.t("Обычный ход") if G.folk.seas.long else Lang.t("Дальний ход"), _cmd.bind("long"), G.folk.seas.long]])
	_rows(Lang.t("Шлюпки"), [[Lang.t("Сколотить шлюпку"), _boat], [Lang.t("Спустить шлюпки, на берег"), _cmd.bind("shore")]], 2)
	_rows(Lang.t("Команда"), [[Lang.t("По местам") if _s.alert == "all" else Lang.t("Свистать всех наверх"), _cmd.bind("all"), _s.alert == "all"], [Lang.t("Оснастить мачты"), _cmd.bind("rig"), _s.task == "rig"]], 2)
	_rows(Lang.t("Паруса"), [[Lang.t("Все"), _cmd.bind("full"), _s.canvas > 0.9], [Lang.t("Половина"), _cmd.bind("half"), _s.canvas > 0.1 and _s.canvas < 0.9], [Lang.t("Убрать"), _cmd.bind("furl"), _s.canvas < 0.1]])
	if G.folk.fleet.crews().any(func(c: Squad) -> bool: return c != _s and c.vessel != null):
		_rows(Lang.t("Груз между судами, шлюпкой"), [[Lang.t("Отвезти на другое судно..."), func() -> void:
			_page = "carry"
			_show()], [Lang.t("Привезти с другого судна..."), func() -> void:
			_page = "bring"
			_show()]], 2)
	_rows(Lang.t("Бой"), [[Lang.t("Отбой") if _s.alert == "guns" else Lang.t("К орудиям"), _cmd.bind("guns"), _s.alert == "guns"], [Lang.t("Огонь!"), _fire]])


func _boat() -> void:
	var r := _s.build_boat()
	_say(r, "ok" if Lang.like(r, "Ш") and not Lang.like(r, "Шлюпку") or Lang.like(r, "Ско") else "bad")


func _tug(out: bool) -> void:
	var r := Tug.start(_s, out)
	_say(r, "ok" if Lang.like(r, "Заводим") else "bad")


## Приказы сразу всем судам.
func _fleet_page() -> void:
	var F := G.folk.fleet
	_note.text = Lang.t("Флагман - судно, на котором ты: «%s»") % F.title(F.lead())
	for c in F.crews():
		var v := c.vessel
		var far := int(v.global_position.distance_to(G.player.global_position)) if v else 0
		_men.add_child(_man(Lang.t("«%s»: %d чел., %s") % [F.title(c), c.mates.size(), Lang.t("%d м") % far if v else Lang.t("судна нет")], c == F.lead(), func() -> void:
			_s = c
			_all = false
			_show()))
	var go := func(what: String) -> void:
		var r := F.command(what)
		_say(r, "bad" if Lang.like(r, "Нужен") or Lang.like(r, "Судно одно") or Lang.like(r, "Сначала") else "ok")
	_rows(Lang.t("Строй"), [[Lang.t("Колонной"), go.bind("line"), F.line and not F.wedge], [Lang.t("Клином"), go.bind("wedge"), F.line and F.wedge]])
	_rows(Lang.t("Ход"), [[Lang.t("Полный вперёд"), go.bind("go")], [Lang.t("Малый вперёд"), go.bind("slow")], [Lang.t("Лечь в дрейф"), go.bind("stop")]])
	_rows(Lang.t("Курс"), [[Lang.t("Держать курс"), go.bind("hold")], [Lang.t("Курс по взгляду"), go.bind("course")], [Lang.t("Лево руля"), go.bind("left")], [Lang.t("Право руля"), go.bind("right")]], 4)
	_rows("", [[Lang.t("Якорь отдать или поднять"), go.bind("moor")], [Lang.t("Обычный ход") if G.folk.seas.long else Lang.t("Дальний ход"), go.bind("long")]])
	_rows(Lang.t("Команды"), [[Lang.t("Свистать всех наверх"), go.bind("all")], [Lang.t("Все на берег"), go.bind("shore")], [Lang.t("Все на борт"), go.bind("aboard")]])
	_rows(Lang.t("Бой"), [[Lang.t("К орудиям"), go.bind("guns")], [Lang.t("Огонь!"), func() -> void:
		var n := F.fire()
		_say(Lang.t("Залп эскадры: %d") % n if n > 0 else Lang.t("С этого борта заряженных пушек нет"), "ok" if n > 0 else "bad")]])


## Груз между судами: куда или откуда, что и сколько.
func _cargo(fetch: bool) -> void:
	var F := G.folk.fleet
	var list := F.crews().filter(func(c: Squad) -> bool: return c != _s and c.vessel != null)
	if list.is_empty():
		_page = ""
		_show()
		return
	if not _to in list:
		_to = list[0]
	_rows(Lang.t("Откуда привезти") if fetch else Lang.t("Куда отвезти"), list.map(func(c: Squad) -> Array: return ["«%s»" % F.title(c), func() -> void:
		_to = c
		_show(), c == _to]))
	var from: Vehicle = _to.vessel if fetch else _s.vessel
	var have := {}
	for st: Dictionary in Hold.boxes(from):
		for q: Dictionary in st.get("load", []):
			have[q.id] = int(have.get(q.id, 0)) + int(q.get("n", 1))
	if have.is_empty():
		_box.add_child(Kit.wrap(Lang.t("В трюме «%s» пусто") % F.title(_to if fetch else _s), 16))
	for id: String in have:
		var n := int(have[id])
		var pick := []
		for k: int in [mini(5, n), mini(20, n), n]:
			if pick.is_empty() or str(k) != str(pick[-1][0]):
				pick.append([str(k), func() -> void:
					var r := F.deliver(_s, _to, id, k, fetch)
					_say(r, "ok" if Lang.like(r, "Эскадра") else "bad")])
		_rows(Lang.t("%s, есть %d") % [Items.title(id), n], pick)
	_back()


func _land_orders(ship: Vehicle) -> void:
	_rows(Lang.t("Идти"), [[Lang.t("За мной пешком"), _order.bind("follow"), false], [Lang.t("Ждать здесь"), _order.bind("stay")]])
	_rows("", [[Lang.t("На шлюпках колонной"), func() -> void:
		_s.wedge = false
		_say(_s.by_boat()), _s.afloat and not _s.wedge], [Lang.t("На шлюпках клином"), func() -> void:
		_s.wedge = true
		_say(_s.by_boat()), _s.afloat and _s.wedge]])
	_rows(Lang.t("Лагерь"), [[Lang.t("Разбить здесь") if _s.camp.is_empty() else Lang.t("Снять лагерь"), func() -> void:
		var had := not _s.camp.is_empty()
		var bad := _s.strike_camp() if had else _s.make_camp(_s.spot(5.0))
		_say(bad if bad != "" else Lang.t("Снимаем лагерь, идём за тобой") if had else Lang.t("Ставим лагерь: костёр, шалаши, лежанки"), "bad" if bad != "" else "ok")], [Lang.t("Каждый своим делом"), _order.bind("own")], [Lang.t("Охранять"), _order.bind("guard")]])
	_rows(Lang.t("Готовить и складывать здесь"), [[Lang.t("Материалы..."), func() -> void:
		_page = "make"
		_show()], [Lang.t("Из брёвен..."), func() -> void:
		_page = "big"
		_show()], [Lang.t("Сажать лес"), _order.bind("plant")]])
	_rows(Lang.t("Шахта"), [[Lang.t("Добывать руду..."), func() -> void:
		_page = "mine"
		_show(), not _s.mine.is_empty()]])
	_rows(Lang.t("Строить"), [[Lang.t("Дом здесь"), func() -> void: _lay(_s.lay_house(), "house")], [Lang.t("Стапель..."), func() -> void:
		_page = "big"
		_show()], [Lang.t("Киль под судно..."), func() -> void:
		_page = "big"
		_show()]])
	_rows(Lang.t("Лодка"), [[Lang.t("Построить шлюпку"), _boat], [Lang.t("Вытащить на берег"), func() -> void: _tug(true)], [Lang.t("Спустить на воду"), func() -> void: _tug(false)]])
	_rows(Lang.t("Корпус на стапеле"), [[Lang.t("Шпангоуты"), _order.bind("ribs")], [Lang.t("Обшивка"), _order.bind("skin")], [Lang.t("Палуба"), _order.bind("deck")], [Lang.t("Чистить днище"), _order.bind("scrape")]])
	_rows(Lang.t("Запас"), [[Lang.t("Забрать себе"), _take], [Lang.t("Отдать из рюкзака"), _give]])
	if _s.sea and ship:
		var list := [[Lang.t("Готовиться к отплытию"), _cmd.bind("load")], [Lang.t("Все на борт"), _cmd.bind("aboard")]]
		if _s.can_dock():
			list.append([Lang.t("Судно на стапель"), _cmd.bind("dock")])
		_rows(Lang.t("Судно на якоре"), list)


## Материалы впрок: сколько штук и на каком месте складывать.
func _making() -> void:
	_box.add_child(Kit.wrap(Lang.t("Сложат там, куда ты смотришь. Материал из этого запаса ты берёшь в дело сам, когда стоишь рядом."), 16, Color(Kit.IV, 0.8)))
	var tabs := []
	for i in GOODS.size():
		tabs.append([GOODS[i][0], func() -> void:
			_goods = i
			_show(), i == _goods])
	_rows("", tabs, 5)
	var list: Array = GOODS[_goods][1].duplicate()
	if _goods == GOODS.size() - 1:
		for g: Array in Paint.GROUPS:
			for c: Array in g[2]:
				list.append(["paint_" + str(c[0]), 4])
	for q: Array in list:
		var id: String = q[0]
		var n := int(_many.get(id, q[1]))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var paint := id.begins_with("paint_")
		if paint:
			var c := ColorRect.new()
			c.color = Color(id.trim_prefix("paint_"))
			c.custom_minimum_size = Vector2(40, 32)
			c.size_flags_vertical = SIZE_SHRINK_CENTER
			h.add_child(c)
		var l := Kit.label(Lang.t("%s, есть %d") % [Lang.t("Еда") if id == "food" else Lang.up(Items.title(id).trim_prefix(Lang.t("Краска: %s").get_slice("%", 0))) if paint else Items.title(id), _s._have(id)], 16)
		l.custom_minimum_size = Vector2(232 if paint else 280, 40)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(l)
		var step := int(q[1]) / 2
		for d: int in [-step, step]:
			var b := Kit.button("−%d" % step if d < 0 else "+%d" % step, func() -> void:
				_many[id] = clampi(n + d, step, 400)
				_show())
			b.custom_minimum_size = Vector2(70, 40)
			h.add_child(b)
		var go := Kit.button(Lang.t("Готовить %d") % n, func() -> void:
			_s.prepare({"id": id, "n": n}, _s.spot(3.0))
			_say(Lang.t("%s: готовим, складываем сюда. %s") % [_s.word(), _s.goal_note()]), true)
		go.custom_minimum_size = Vector2(170, 40)
		h.add_child(go)
		_box.add_child(h)
	_back()


## Шахта: какую руду и сколько.
func _mining() -> void:
	_box.add_child(Kit.wrap(Lang.t("Люди найдут ближайшую жилу, прокопают к ней наклонный ход и поставят крепи. Земля пойдёт в отвал у входа, камень и руда лягут рядом. Лучше искать у скал: железо глубже семи метров, золото глубже двадцати."), 16, Color(Kit.IV, 0.8)))
	if not _s.mine.is_empty():
		_box.add_child(Kit.wrap(Lang.t("Сейчас: ") + Mine.note(_s.mine), 16))
		_rows("", [[Lang.t("Бросить шахту"), func() -> void:
			_s.mine = {}
			_s.order({}, "own" if not _s.camp.is_empty() else "stay", true)
			_say(Lang.t("Шахту оставили, крепи стоят"))]])
	var n := int(_many.get("ore", 20))
	var cnt := []
	for k: int in [10, 20, 40, 80]:
		cnt.append([str(k), func() -> void:
			_many.ore = k
			_show(), k == n])
	_rows(Lang.t("Сколько руды"), cnt)
	var list := []
	for id: String in Mine.ORES:
		list.append([Mine.ORES[id], func() -> void: _say(Mine.start(_s, id, n))])
	_rows(Lang.t("Что искать"), list)
	_back()


static var GOODS: Array = Lang.deep([
	["Дерево", [["log", 20], ["beam", 20], ["plank", 60], ["stick", 40], ["wedge", 60], ["firewood", 30], ["charcoal", 20], ["resin", 6]]],
	["Камень, земля", [["stone", 40], ["block", 20], ["clay", 30], ["sand", 30], ["gravel", 20], ["dirt", 30], ["lime", 12], ["mortar", 20], ["flint", 10]]],
	["Ткань, снасти", [["fiber", 60], ["rope", 20], ["cloth", 20], ["sailcloth", 30], ["ropeladder", 2], ["pulley", 4], ["sandbag", 10], ["bale", 4]]],
	["Еда, оружие, тара", [["food", 30], ["arrow", 32], ["gunpowder", 12], ["crate", 4], ["trunk", 2], ["keg", 4], ["brush", 2]]],
	["Краски", []],
])
var _goods := 0


## Крупное из брёвен и верфь под судно нужного размера.
func _big() -> void:
	var k := int(_many.get("logs", 6))
	_count(Lang.t("Из скольких брёвен"), "logs", k, 5)
	var many := int(_many.get("count", 1))
	_count(Lang.t("Сколько штук"), "count", many, 4)
	var make := func(id: String, n: int) -> void:
		_s.prepare({"id": id, "n": n, "k": k}, _s.spot(3.0))
		_say(Lang.t("%s: готовим. %s") % [_s.word(), _s.goal_note()])
	_rows(Lang.t("Сделать"), [[Lang.t("Киль %s м") % G.fmt(Yard.keel_len(k)), make.bind("keel", 1)], [Lang.t("Шпангоуты, ширина %s м") % G.fmt(Yard.rib_half(k) * 2.0), make.bind("rib", many)]])
	_rows("", [[Lang.t("Мачты %s м") % G.fmt(Yard.mast_len(k)), make.bind("mast", many)], [Lang.t("Реи %s м") % G.fmt(2.6 + k * 1.4), make.bind("yard", many)]])
	var long := int(_many.get("long", 17))
	_count(Lang.t("Своя длина судна, м"), "long", long, 5, 5)
	_rows("", [[Lang.t("Стапель, %d м") % long, func() -> void: _lay(_s.lay_slip(long), "slip")], [Lang.t("Киль, %d м") % long, func() -> void: _lay(_s.lay_keel(long), "keel")]])
	for what: String in ["slip", "keel"]:
		var list := []
		for q: Array in [[Lang.t("Шлюп, 7 м"), 7.0], [Lang.t("Тендер, 10 м"), 10.0], [Lang.t("Кеч, 13 м"), 13.0], [Lang.t("Бриг, 17 м"), 17.0], [Lang.t("Галеон, 24 м"), 24.0], [Lang.t("Ост-индский, 34 м"), 34.0]]:
			list.append([q[0], func() -> void: _lay(_s.lay_slip(q[1]) if what == "slip" else _s.lay_keel(q[1]), what)])
		_rows(Lang.t("Стапель под судно") if what == "slip" else Lang.t("Заложить киль перед собой"), list)
	_back()


## Число с шагами по одному и крупно. Сверху не ограничено.
func _count(name: String, key: String, now: int, big: int, low := 1) -> void:
	var list := []
	for d: int in [-big, -1, 0, 1, big]:
		list.append([str(now) if d == 0 else "−%d" % -d if d < 0 else "+%d" % d, func() -> void:
			_many[key] = maxi(low, now + d)
			_show(), d == 0])
	_rows(name, list)


func _back() -> void:
	_rows("", [[Lang.t("Назад"), func() -> void:
		_page = ""
		_show()]])


func _rows(name: String, list: Array, per := 3) -> void:
	if name != "":
		_box.add_child(Kit.label(name, 17, Color(Kit.IV, 0.85), true))
	var h: HBoxContainer = null
	for i in list.size():
		if i % (6 if list.size() > 4 and str(list[0][0]).length() < 4 else per) == 0:
			h = HBoxContainer.new()
			h.add_theme_constant_override("separation", 8)
			_box.add_child(h)
		var q: Array = list[i]
		var b := Kit.button(q[0], q[1], q.size() > 2 and q[2])
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(60, 44)
		b.add_theme_font_size_override("font_size", 15)
		h.add_child(b)


func _order(job: String) -> void:
	_s.afloat = false if job != "follow" else _s.afloat
	if _s.afloat:
		_s.land_boats()
	_s.order(_m, job, _m.is_empty())
	_say("%s: %s" % [_s.word() if _m.is_empty() else str(_m.name), Squad.JOBS[job]])


func _cmd(what: String) -> void:
	var r := _s.command(what)
	_say(r, "bad" if ["Нужен", "Судн", "Берег", "Сначала", "Стапел", "Рук", "Шлюпок", "К стапелю", "Не время", "Земля", "Приказывать"].any(func(w: String) -> bool: return Lang.like(r, w)) else "ok")


func _lay(bad: String, job: String) -> void:
	if bad != "":
		_say(bad, "bad")
		return
	_s.order({}, job, true)
	_say("%s: %s" % [_s.word(), Squad.JOBS[job]])


func _fire() -> void:
	for m: Dictionary in _s.mates:
		var q := _s.person(m)
		if q and m.role == "gun" and is_instance_valid((q.brain as Mate).ship):
			var n := (q.brain as Mate).fire_all()
			_say(Lang.t("Залп: %d") % n if n > 0 else Lang.t("С этого борта заряженных пушек нет"), "ok" if n > 0 else "bad")
			return
	_say(Lang.t("Нет артиллериста"), "bad")


func _take() -> void:
	for id: String in _s.store.keys():
		var n := _s.count(id)
		if n > 0 and Items.has(id):
			var k := mini(n, G.player.bag.room_for({"id": id, "n": 1}))
			var w := Items.weight({"id": id, "n": 1})
			k = mini(k, int(maxf(0.0, Bag.LIMIT - 4.0 - G.player.bag.weight()) / maxf(w, 0.01)))
			if k > 0:
				G.player.bag.gain({"id": id, "n": k})
				_s.store[id] = n - k
	_say(Lang.t("Забрал, сколько поместилось"))


func _give() -> void:
	var b := G.player.bag
	for i in range(Bag.BELT, Bag.SIZE):
		var q := b.slots[i]
		if not q.is_empty() and Items.get_def(q.id).c in ["raw", "food", "build"] and not q.has("l") and not Cargo.is_cargo(q.id):
			_s.add(q.id, int(q.n))
			b.slots[i] = {}
	b.touch()
	_say(Lang.t("Сырьё и еда из рюкзака теперь в запасе"))


func _say(text: String, kind := "ok", stay := false) -> void:
	G.say(text, kind)
	if stay:
		_show()
	else:
		G.hud.close()
