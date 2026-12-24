class_name SquadScreen
extends Control
## Отряд целиком на одном экране. Слева все люди по местам: кто на земле, кто на каком судне. Выбирают одного, нескольких,
## свою группу или всё место, справа - куда их послать и что им делать.

const TEAMS := 3  # сколько групп можно собрать для вылазок

var who: Person = null
var _s: Squad
var _pick: Array = []  # выбранные люди
var _page := ""
var _all := false  # вкладка «Эскадра»
var _to: Squad = null  # на какое судно везут груз
var _many: Dictionary = {}  # сколько готовить: вещь -> штук
var _sure := false  # просили выгнать с судна, ждём подтверждения
var _box: VBoxContainer
var _men: VBoxContainer
var _note: Label
var _tabs: HBoxContainer


func _ready() -> void:
	_s = G.folk.squad
	if who and who.brain is Mate:
		_s = (who.brain as Mate).s
		_pick = [(who.brain as Mate).m]
	elif _s.mates.is_empty() or G.player.deck != null and not G.folk.fleet.lead().mates.is_empty():
		_s = G.folk.fleet.lead()
		for c in G.folk.fleet.crews():
			if _s.mates.is_empty():
				_s = c
	if _pick.is_empty():
		_pick = _s.mates.duplicate()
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
	ms.custom_minimum_size = Vector2(340, 0)
	ms.size_flags_horizontal = SIZE_FILL
	h.add_child(ms)
	_men = VBoxContainer.new()
	_men.custom_minimum_size = Vector2(326, 0)
	_men.add_theme_constant_override("separation", 6)
	ms.add_child(_men)
	var sc := Kit.scroll()
	h.add_child(sc)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 7)
	sc.add_child(_box)
	_show()


func _exit_tree() -> void:
	_s.only = []


func _tab(name: String, on: bool, fn: Callable) -> void:
	var b := Kit.button(name, fn, on)
	b.custom_minimum_size = Vector2(110, 42)
	b.add_theme_font_size_override("font_size", 16)
	_tabs.add_child(b)


## Все места, где есть люди: сперва земля, потом суда.
func _places() -> Array[Squad]:
	var out: Array[Squad] = []
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		if not s.mates.is_empty():
			out.append(s)
	return out


func _place_name(s: Squad) -> String:
	if s.sea and is_instance_valid(s.vessel):
		return "«%s»" % G.folk.fleet.title(s) + (Lang.t(", на берегу") if s.ashore else "")
	if s.sea:
		return Lang.t("Без судна")
	return Lang.t("На земле")


func _is_picked(m: Dictionary) -> bool:
	return _pick.any(func(o: Dictionary) -> bool: return is_same(o, m))


func _choose(list: Array) -> void:
	_pick = list
	_page = ""
	_all = false
	_sure = false
	_s.only = []
	for s in _places():
		if s.mates.any(_is_picked):
			_s = s
			break
	_show()


## Из полного списка первым касанием берут одного, дальше добавляют и убирают по человеку.
func _touch(m: Dictionary, s: Squad) -> void:
	if s.mates.size() > 1 and _pick.size() >= s.mates.size() and s.mates.all(_is_picked):
		_choose([m])
	elif _is_picked(m):
		var left := _pick.filter(func(o: Dictionary) -> bool: return not is_same(o, m))
		_choose(left if not left.is_empty() else s.mates.duplicate())
	else:
		_choose(_pick + [m])


func _show() -> void:
	Kit.clear(_tabs)
	Kit.clear(_men)
	Kit.clear(_box)
	var F := G.folk.fleet
	var places := _places()
	var total := 0
	for s in places:
		total += s.mates.size()
	_tab(Lang.t("Отряд: %d") % total, not _all, func() -> void:
		_all = false
		_page = ""
		_show())
	if F.crews().filter(func(c: Squad) -> bool: return c.vessel != null).size() > 1:
		_tab(Lang.t("Эскадра"), _all, func() -> void:
			_all = true
			_page = ""
			_show())
	_tabs.add_child(Kit.spacer())
	_tab(Lang.t("Закрыть"), true, G.hud.close)
	if _all:
		_fleet_page()
		return
	if total == 0:
		_note.text = ""
		_box.add_child(Kit.wrap(Lang.t("Здесь пока никого. Помоги деревне и поговори с её жителями: в разговоре можно позвать в отряд. Чем лучше о тебе думают, тем охотнее идут."), 17))
		return
	_pick = _pick.filter(func(m: Dictionary) -> bool: return F.holder(m) != null)
	if _pick.is_empty():
		_s = places[0]
		_pick = _s.mates.duplicate()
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
	_people(places, total)
	var one_place := _pick.all(func(m: Dictionary) -> bool: return is_same(F.holder(m), _s))
	_s.only = _pick.duplicate() if one_place and _pick.size() < _s.mates.size() else []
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
	_box.add_child(Kit.label(Lang.t("Выбрано: %d из %d") % [_pick.size(), total] if _pick.size() > 1 else str(_pick[0].name), 18, Kit.IV, true))
	if one_place and (_pick.size() == 1 or _pick.size() < _s.mates.size()):
		_trades(ship)
	_serve()
	if not one_place:
		_part()
		_box.add_child(Kit.wrap(Lang.t("Выбраны люди с разных мест: дать дело можно тем, кто вместе."), 16, Color(Kit.IV, 0.8)))
		return
	if _s.sea and ship and not _s.ashore:
		_ship_orders(ship)
	else:
		_land_orders(ship)
	_part()


func _people(places: Array[Squad], total: int) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	_men.add_child(h)
	var chip := func(text: String, list: Array) -> void:
		var b := Kit.button(text, _choose.bind(list), not list.is_empty() and list.size() == _pick.size() and list.all(_is_picked))
		b.custom_minimum_size = Vector2(48, 40)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.disabled = list.is_empty()
		b.add_theme_font_size_override("font_size", 15)
		h.add_child(b)
	var all := []
	for s in places:
		all.append_array(s.mates)
	chip.call(Lang.t("Все"), all)
	for t in range(1, TEAMS + 1):
		chip.call(Lang.t("Гр. %d") % t, all.filter(func(m: Dictionary) -> bool: return int(m.get("team", 0)) == t))
	for s in places:
		if places.size() > 1:
			_men.add_child(_man("%s: %d" % [_place_name(s), s.mates.size()], s.mates.all(_is_picked), _choose.bind(s.mates.duplicate()), true))
		for m: Dictionary in s.mates:
			_men.add_child(_man("%s: %s" % [m.name, _state(m, s)], _is_picked(m), _touch.bind(m, s)))


## Чем занят и каков: одной строкой.
func _state(m: Dictionary, s: Squad) -> String:
	var what: String = Squad.ROLES[m.role] if s.sea and is_instance_valid(s.vessel) else "%s, %s" % [Squad.TRADES.get(m.get("trade", ""), ""), Squad.JOBS.get(m.job, "")]
	if m.get("cap", false):
		what = Lang.t("капитан")
	if s.ashore and m.get("watch", false):
		what = Lang.t("караульный на судне")
	if m.get("out", false):
		what = Lang.t("выгнан, ждёт землю")
	if int(m.get("team", 0)) > 0:
		what = Lang.t("гр. %d") % int(m.team) + ", " + what
	if Exodus.is_sore(m):
		what += Lang.t(", обижен")
	elif float(m.get("stale", 0.0)) >= 0.45:
		what += Lang.t(", недоволен")
	if m.get("weak", false):
		what += Lang.t(", голоден")
	return what


func _man(name: String, on: bool, fn: Callable, head := false) -> Button:
	var b := Kit.button(name, fn, on)
	b.add_theme_font_size_override("font_size", 16 if head else 14)
	b.custom_minimum_size = Vector2(320, 44 if head else 40)
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.clip_text = true
	return b


## Ремесло или должность - сразу всем выбранным.
func _trades(ship: Vehicle) -> void:
	var list := []
	var pick := _pick.duplicate()
	if _s.sea and ship:
		for r: String in ["helm", "sail", "cook", "carp", "guard", "gun", "look"]:
			list.append([Lang.up(Squad.ROLES[r]), func() -> void:
				for m: Dictionary in pick:
					_s.set_role(m, r, ship)
				_say("%s: %s" % [_names(pick), Squad.ROLES[r]], "ok", true), pick.all(func(m: Dictionary) -> bool: return m.role == r)])
	else:
		for r: String in Squad.TRADES:
			list.append([Lang.up(Squad.TRADES[r]), func() -> void:
				for m: Dictionary in pick:
					m.trade = r
					m.job = "own"
				_say("%s: %s" % [_names(pick), Squad.TRADES[r]], "ok", true), pick.all(func(m: Dictionary) -> bool: return m.get("trade", "") == r)])
	_rows(Lang.t("Должность") if _s.sea and ship else Lang.t("Ремесло"), list)


static func _names(list: Array) -> String:
	return ", ".join(list.slice(0, 3).map(func(m: Dictionary) -> String: return m.name)) + (Lang.t(" и ещё %d") % (list.size() - 3) if list.size() > 3 else "")


## Куда послать выбранных: на землю или на своё судно.
func _serve() -> void:
	var F := G.folk.fleet
	var pick := _pick.duplicate()
	var to := []
	if pick.any(func(m: Dictionary) -> bool: return F.holder(m).sea):
		to.append([Lang.t("На землю, при мне"), func() -> void:
			var bad := ""
			for m: Dictionary in pick:
				var from := F.holder(m)
				if from.sea and bad == "":
					bad = from.move(m, G.folk.squad)
			_say(bad if bad != "" else Lang.t("%s: теперь при тебе") % _names(pick), "bad" if bad != "" else "ok", true)])
	var ships: Array[Vehicle] = []
	for c in F.crews():
		if is_instance_valid(c.vessel) and not c.mates.is_empty():
			ships.append(c.vessel)
	for v: Vehicle in ships + F.free_ships().filter(func(o: Vehicle) -> bool: return not o in ships):
		var c := F.of(v)
		if to.size() > 5 or c != null and pick.all(func(m: Dictionary) -> bool: return is_same(F.holder(m), c)):
			continue
		var title := Lang.t("На «%s»") % F.title(c) if c and not c.mates.is_empty() else Lang.t("На судно, %d м") % int(v._len)
		to.append([title, func() -> void:
			var r := F.assign(pick, v)
			_say(r, "ok" if F.of(v) != null and F.holder(pick[-1]) == F.of(v) else "bad", true)])
	if not to.is_empty():
		_rows(Lang.t("Место службы"), to)


## Собрать группу для вылазок, отпустить или выгнать.
func _part() -> void:
	var F := G.folk.fleet
	var pick := _pick.duplicate()
	var teams := []
	for t in range(1, TEAMS + 1):
		var on := pick.all(func(m: Dictionary) -> bool: return int(m.get("team", 0)) == t)
		teams.append([Lang.t("Группа %d") % t, func() -> void:
			for m: Dictionary in pick:
				m.team = 0 if on else t
			_show(), on])
	_rows(Lang.t("В группу для вылазок"), teams)
	var sea := pick.any(func(m: Dictionary) -> bool: return F.holder(m).sea and is_instance_valid(F.holder(m).vessel) and not F.holder(m).ashore)
	var bye := Lang.t("Выгнать с судна") if sea else Lang.t("Отпустить домой")
	_rows("", [[Lang.t("Точно выгнать? Этого не простят") if _sure else bye, func() -> void:
		if sea and not _sure:
			_sure = true
			_show()
			return
		_sure = false
		var said := G.folk.exodus.release(pick)
		_say(said if pick.size() == 1 else Lang.t("%s: больше не в отряде") % _names(pick), "bad" if sea else "ok", true), _sure]])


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
			_choose(c.mates.duplicate())))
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
	_s.order({}, job, true)
	_say("%s: %s" % [_s.word() if _s.only.is_empty() else _names(_s.only), Squad.JOBS[job]])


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
