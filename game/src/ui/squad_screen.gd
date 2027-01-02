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
var _sail: Cruise = null  # чей ход выбирают на странице «Идти на...»: шлюпки или судна
var _many: Dictionary = {}  # сколько готовить: вещь -> штук
var _sure := false  # просили выгнать с судна, ждём подтверждения
var _box: VBoxContainer
var _men: VBoxContainer
var _note: Label
var _tabs: HBoxContainer
var _strip: HBoxContainer  # вкладки приказов: иначе их пришлось бы листать
static var _topic := {"land": "go", "ship": "sail"}  # какая открыта: помнится и после закрытия экрана
var _mine: VBoxContainer  # кем игрок сейчас у чужих: см. Enlist


func _ready() -> void:
	_s = G.folk.squad
	if who and who.brain is Mate:
		_s = (who.brain as Mate).s
		_pick = [(who.brain as Mate).m]
		_topic.land = "men"  # подошёл к человеку: сперва о нём самом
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
	_mine = VBoxContainer.new()
	_mine.add_theme_constant_override("separation", 4)
	v.add_child(_mine)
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
	var side := VBoxContainer.new()
	side.size_flags_horizontal = SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	h.add_child(side)
	_strip = HBoxContainer.new()
	_strip.add_theme_constant_override("separation", 6)
	side.add_child(_strip)
	var sc := Kit.scroll()
	side.add_child(sc)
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
	return Lang.up(Enlist.whereabouts(s)) if not s.mates.is_empty() else Lang.t("На земле")


## Кто игрок у чужих людей и как от них уйти. Свой отряд при этом остаётся ниже, отдельным списком.
func _abroad() -> bool:
	Kit.clear(_mine)
	var st := Enlist.status()
	_mine.visible = not st.is_empty()
	if st.is_empty():
		return false
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	_mine.add_child(h)
	var l := Kit.wrap(st.line, 18, Kit.AC)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	h.add_child(l)
	for q: Array in st.acts:
		var b := Kit.button(q[0], func() -> void:
			(q[1] as Callable).call()
			if G.hud.screen == self:
				_show())
		b.custom_minimum_size = Vector2(120, 42)
		b.add_theme_font_size_override("font_size", 15)
		h.add_child(b)
	if st.hint != "":
		_mine.add_child(Kit.wrap(st.hint, 15, Color(Kit.IV, 0.75)))
	return true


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
	Kit.clear(_strip)
	_strip.visible = false
	var F := G.folk.fleet
	var abroad := _abroad()
	var places := _places()
	var total := 0
	for s in places:
		total += s.heads()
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
		_box.add_child(Kit.wrap((Lang.t("Своих людей у тебя нет.") + " " if abroad else "") + Lang.t("Здесь пока никого. Помоги деревне и поговори с её жителями: в разговоре можно позвать в отряд. Чем лучше о тебе думают, тем охотнее идут."), 17))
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
		_note.text = Lang.t("%s. Рук %d, для полного хода нужно %d. %s") % [Hold.note(ship), _s.heads(), int(ship.hands()), _s.note()]
	if _s.vigil.note() != "":
		_note.text = _s.vigil.note() + ". " + _note.text
	if not _s.yard.line.is_empty():
		_note.text += Lang.t(". Судно: %s") % Lang.low(Draft.NAME[_s.yard.line[0]])
	if _s.yard.asks() and _page == "" and str(_topic.get("land", "")) != "deeds":  # в «Делах» тот же вопрос стоит у самой стройки
		_rows(_s.yard.ask_text(), [[Lang.t("Продолжить с лесами"), func() -> void: _say(_s.yard.with_woods()), true], [Lang.t("Отменить стройку"), func() -> void: _say(_s.yard.quit())]])
	if not _s.goal.is_empty():
		_note.text += Lang.t(". Готовят: %s") % _s.goal_note()
	if _s.trips.note() != "":
		_note.text += ". " + _s.trips.note()
	if _s.foray.note() != "":
		_note.text += ". " + _s.foray.note()
	if _s.plunder.prize.note() != "":
		_note.text += ". " + _s.plunder.prize.note()
	if _s.cabins.note() != "":
		_note.text += ". " + _s.cabins.note()
	if not _s.mine.is_empty():
		_note.text += Lang.t(". Шахта: %s") % Mine.note(_s.mine)
	_people(places, total)
	_mood()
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
		"scaf":
			_scaffold()
			return
		"bring", "carry":
			_cargo(_page == "bring")
			return
		"cannons":
			_cannons()
			return
		"stock":
			_stock()
			return
		"coat":
			_recoating()
			return
		"fair":
			_fair()
			return
		"foray":
			_foray()
			return
		"plunder":
			PlunderPage.sea(self)
			return
		"sink":
			_sinking()
			return
		"apart":
			_apart()
			return
		"heading":
			if _sail != null and _sail.hull() != null:
				_compass()
				return
			_page = ""
	if _s.breaker.on():
		_leaving()
		return
	if not one_place:
		_box.add_child(Kit.label(Lang.t("Выбрано: %d из %d") % [_pick.size(), _mates_in(places)], 18, Kit.IV, true))
		_serve()
		_part()
		_box.add_child(Kit.wrap(Lang.t("Выбраны люди с разных мест: дать дело можно тем, кто вместе."), 16, Color(Kit.IV, 0.8)))
		return
	var afloat := _s.sea and ship != null and not _s.ashore
	var topic := _topics("ship" if afloat else "land")
	# Бунт и требования людей видны на любой вкладке.
	var urgent: bool = not _s.court.mutiny.riot.is_empty() or not _s.court.mutiny.ask.is_empty()
	if urgent:
		_order_rows()
	if topic == "men":
		_box.add_child(Kit.label(Lang.t("Выбрано: %d из %d") % [_pick.size(), _mates_in(places)] if _pick.size() > 1 else str(_pick[0].name), 18, Kit.IV, true))
		if _pick.size() == 1 or _pick.size() < _s.mates.size():
			_trades(ship)
		_aide_rows()
		if not urgent:
			_order_rows()
		_ranks()
		if not afloat:
			_purse_rows()
		PlunderPage.pay(self)
		if _s.host == null and _s.court.mutiny.ask.is_empty() and _s.court.mutiny.riot.is_empty():
			_rows(Lang.t("Помириться и порадовать"), [[Lang.t("Раздать по %d монеты") % Mutiny.PAY, func() -> void:
				var bad := _s.court.mutiny.treat()
				_say(bad if bad != "" else Lang.t("Спасибо! Вот это дело"), "bad" if bad != "" else "ok")
				_show()]], 1)
		_rows(Lang.t("Одежда, одна на всех своих"), [[Lang.t("Форма: %s") % Dress.FORM[str(_s.form.get("f", ""))], func() -> void: G.hud.open("dress", {"s": _s}), not _s.form.is_empty()]], 1)
		_serve()
		_part()
	elif afloat:
		_ship_orders(ship, topic)
	else:
		_land_orders(ship, topic)


static var TOPICS: Dictionary = Lang.deep({"land": {"go": "Идти", "deeds": "Дела", "camp": "Лагерь", "work": "Работа", "build": "Стройка", "water": "Вода", "men": "Люди"}, "ship": {"sail": "Ход", "water": "Шлюпки", "hold": "Судно", "fight": "Бой", "men": "Люди"}})


## Полоса вкладок над приказами. Возвращает, какая открыта.
func _topics(kind: String) -> String:
	_strip.visible = true
	var on: String = _topic[kind]
	var queue := _s.agenda.on()  # у команды судна очереди нет
	if on == "deeds" and not queue:
		on = "go"
	for k: String in TOPICS[kind]:
		if k == "deeds" and not queue:
			continue
		var b := Kit.button(TOPICS[kind][k], func() -> void:
			_topic[kind] = k
			_show(), k == on)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(60, 42)
		b.add_theme_font_size_override("font_size", 16)
		_strip.add_child(b)
	return on


## Кому приказывают поимённо: рядовые идут следом за своими старшими.
static func _mates_in(places: Array[Squad]) -> int:
	var n := 0
	for s in places:
		n += s.mates.size()
	return n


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
		if places.size() > 1 or _mine.visible:
			_men.add_child(_man("%s: %d" % [_place_name(s), s.mates.size()], s.mates.all(_is_picked), _choose.bind(s.mates.duplicate()), true))
		for m: Dictionary in s.mates:
			_men.add_child(_man("%s: %s" % [m.name, _state(m, s)], _is_picked(m), _touch.bind(m, s)))
		_crowd(s)


## Рядовые - группами по службе, а не по одному: их бывает полторы сотни.
func _crowd(s: Squad) -> void:
	if s.rest.is_empty():
		return
	var guns := s.ranks.count("gun")
	var left := s.rest.size() - guns
	var say := func(text: String) -> void:
		var l := Kit.wrap(text, 15, Color(Kit.IV, 0.85))
		l.custom_minimum_size = Vector2(320, 0)
		_men.add_child(l)
	if s.sea and is_instance_valid(s.vessel):
		if s.passage.note() != "":
			say.call(s.passage.note())
		say.call(Lang.t("Матросов у снастей: %d") % left)
		if guns > 0:
			say.call(Lang.t("Матросов у пушек: %d") % guns)
	else:
		say.call(Lang.t("Лагерем на берегу ждут судна: %d") % s.rest.size())
	if s.ranks.starved():
		say.call(Lang.t("Люди голодают и работают вполсилы"))


## Дела рядовых и набор в порту.
func _ranks() -> void:
	var r := _s.ranks
	if _s.sea and is_instance_valid(_s.vessel):
		var c := Complement.of(_s.vessel)
		_box.add_child(Kit.wrap(Lang.t("Людей с тобой %d. Судну нужно: наименьшее %d, полный ход %d, полная команда %d") % [_s.heads() + 1, c.low, c.work, c.full], 15, Kit.BAD if _s.heads() + 1 < int(c.low) else Color(Kit.IV, 0.85)))
	if not _s.rest.is_empty():
		if _s.sea and is_instance_valid(_s.vessel) and Complement.guns(_s.vessel) > 0:
			var put := func(k: int) -> void:
				r.lean = k
				r.share()
				_say(Lang.t("У снастей %d, у пушек %d") % [_s.rest.size() - r.count("gun"), r.count("gun")], "ok", true)
			_rows(Lang.t("Матросов по местам"), [[Lang.t("Больше к парусам"), put.bind(0), r.lean == 0], [Lang.t("Поровну"), put.bind(1), r.lean == 1], [Lang.t("Больше к пушкам"), put.bind(2), r.lean == 2]])
	if not _s.sea:
		var ships := []
		for o: Vehicle in G.game.vehicles.get_children().filter(func(n: Node) -> bool: return n is Vehicle):
			var c := G.folk.fleet.of(o)
			if o.folk == "" and o._afloat and not o.lost and not o.sunk and o.stowed == null and o._len > 6.0 and o.global_position.distance_to(G.player.global_position) < 260.0 and ships.size() < 4:
				ships.append([Lang.t("На «%s», мест %d") % [G.folk.fleet.title(c), Passage.room(o)] if c else Lang.t("На судно, %d м, мест %d") % [int(o._len), Passage.room(o)], func() -> void: _say(Passage.embark(_s, o), "ok", true)])
		if not ships.is_empty():
			_rows(Lang.t("Всем на борт"), ships, 2)
			_rows("", [[Lang.t("Запас лагеря берём с собой"), func() -> void:
				G.folk.crew.passage.cargo = true
				_show(), G.folk.crew.passage.cargo], [Lang.t("Запас оставляем"), func() -> void:
				G.folk.crew.passage.cargo = false
				_show(), not G.folk.crew.passage.cargo]], 2)
	for camp: Squad in ([G.folk.squad] + G.folk.fleet.crews()) if _s.sea and is_instance_valid(_s.vessel) else []:
		if camp != _s and camp.vessel == null and not camp.passage.ashore().is_empty():
			_rows("", [[Lang.t("Взять из лагеря на берегу: %d") % camp.passage.ashore().size(), func() -> void: _say(_s.passage.take_camp(camp), "ok", true)]])
	if not _s.sea or not is_instance_valid(_s.vessel):
		return
	var v := Complement.market(_s.vessel.global_position)
	if v.is_empty():
		return
	var need := Passage.room(_s.vessel)
	if need > 0 or _s.passage.fill != "":
		_rows(Lang.t("%s: ищут работу %d, задаток каждому %d") % [v.name, Complement.pool(v), Complement.fee(v)], [[Lang.t("Набрать до полной, %d") % need, func() -> void: _say(_s.passage.hire(v), "ok", true), _s.passage.fill != ""]])
	if _s.rest.size() > 0:
		_rows("", [[Lang.t("Рассчитать пятерых"), func() -> void: _say(Lang.t("Сошли на берег: %d") % r.pay_off(5), "ok", true)], [Lang.t("Рассчитать половину"), func() -> void: _say(Lang.t("Сошли на берег: %d") % r.pay_off(ceili(_s.rest.size() * 0.5)), "ok", true)]])


## Чем занят и каков: одной строкой.
func _state(m: Dictionary, s: Squad) -> String:
	var what: String = Squad.ROLES[m.role] if s.sea and is_instance_valid(s.vessel) else "%s, %s" % [Squad.TRADES.get(m.get("trade", ""), ""), Lang.t("на деле") if m.has("foray") else Lang.t("ушёл за лесом") if m.has("haul_away") else Squad.JOBS.get(m.job, "")]
	if m.job == "cutter" and not (s.sea and is_instance_valid(s.vessel) and not s.ashore):
		what = Rowers.word(s, m)
	if m.get("cap", false):
		what = Lang.t("капитан")
	if s.ashore and m.get("watch", false):
		what = Lang.t("караульный на судне")
	if m.get("out", false):
		what = Lang.t("выгнан, ждёт землю")
	if m.get("chief", false):
		what = Lang.t("старший") + ", " + what
	if m.has("held"):
		return Court.word(m)
	if m.get("back", false):
		what = Lang.t("ждёт тебя")
	var aid := Aide.word(s.agenda, m)
	if aid != "":
		what = aid  # делает то же, что и тот: рядом с ремеслом и делом оно в строку не влезает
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
				_s.agenda.told("own", pick, false)
				_say("%s: %s" % [_names(pick), Squad.TRADES[r]], "ok", true), pick.all(func(m: Dictionary) -> bool: return m.get("trade", "") == r)])
	_rows(Lang.t("Должность") if _s.sea and ship else Lang.t("Ремесло"), list)


static func _names(list: Array) -> String:
	return ", ".join(list.slice(0, 3).map(func(m: Dictionary) -> String: return m.name)) + (Lang.t(" и ещё %d") % (list.size() - 3) if list.size() > 3 else "")


## В помощь: выбранные работают вместе с этим человеком и переходят за ним. Второе касание отпускает.
func _aide_rows() -> void:
	var a := _s.agenda
	if not a.on() or _s.host != null or _pick.size() >= _s.mates.size():
		return
	var pick := _pick.duplicate()
	var list := []
	for o: Dictionary in _s.mates:
		if _is_picked(o):
			continue
		var on := pick.all(func(m: Dictionary) -> bool: return str(m.get("aid", "")) == Court.key(o))
		list.append([Aide.to_whom(Agenda.short(o)), func() -> void:
			var bad := ""
			for m: Dictionary in pick:
				if on:
					Aide.release(a, m)
				elif bad == "":
					bad = Aide.put(a, m, o)
			_say(bad if bad != "" else Lang.t("%s: теперь сам по себе") % _names(pick) if on else "%s: %s" % [_names(pick), Aide.word(a, pick[0])], "bad" if bad != "" else "ok", true), on])
	_rows(Lang.t("В помощь"), list, 4)
	for m: Dictionary in _pick.slice(0, 1):
		var by := Aide.helpers(a, m)
		if not by.is_empty():
			_hint(Lang.t("Помогают: %s") % Agenda.names(by, 5))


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


## Дух людей: шкала и от чего она такая.
func _mood() -> void:
	if _s.mates.is_empty():
		return
	var k := Regard.spirit(_s)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_box.add_child(h)
	var l := Kit.label(Lang.t("Дух: %s") % Court.mood_word(k), 17, Kit.IV, true)
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	h.add_child(l)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(170, 14)
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	bar.draw.connect(func() -> void: Kit.gauge(bar, Rect2(Vector2.ZERO, bar.size), (k + 1.0) * 0.5, Kit.GREEN if k > 0.35 else Kit.AC if k > -0.1 else Kit.RED))
	h.add_child(bar)
	var why := _s.court.reasons()
	if not why.is_empty():
		var w := Kit.wrap(", ".join(why.slice(0, 3)), 15, Color(Kit.IV, 0.85))
		w.size_flags_horizontal = SIZE_EXPAND_FILL
		w.size_flags_vertical = SIZE_SHRINK_CENTER
		h.add_child(w)


## Порядок: открытые дела, стража, старший группы и кто решает сам.
func _order_rows() -> void:
	var c := _s.court
	var w := c.mutiny
	if not w.riot.is_empty():
		_box.add_child(Kit.wrap(Lang.t("Бунт: людьми командует %s. Поднимись на борт и договорись или отбей судно") % c.mate(w.riot.lead).get("name", ""), 16, Kit.BAD))
		return
	if not w.ask.is_empty():
		var left := maxf(0.0, float(w.ask.due) - G.sky.time)
		_rows(Lang.t("Требуют: %s. Осталось: %s") % [w.want(), Court.days_left({"until": w.ask.due}) if left > 0.0 else Lang.t("время вышло")], [[Lang.t("Ответить"), func() -> void: G.hud.open("court", {"s": _s, "demand": true}), true]])
	var list := []
	for q: Dictionary in c.open_cases().slice(0, 3):
		var m := c.mate(q.who)
		if q.by != "":
			list.append(["%s: %s" % [m.name, Court.KINDS[q.k].n], func() -> void: G.hud.open("court", {"s": _s, "m": m}), true])
		else:
			for k: String in q.sus:
				var o := c.mate(k)
				if not o.is_empty():
					list.append([Lang.t("%s: под подозрением") % o.name, func() -> void: G.hud.open("court", {"s": _s, "m": o}), true])
	for m: Dictionary in _s.mates:
		if m.has("held"):
			list.append(["%s: %s" % [m.name, Court.word(m)], func() -> void: G.hud.open("court", {"s": _s, "m": m}), true])
	if not list.is_empty():
		_rows(Lang.t("Порядок"), list, 2)
	if _pick.size() == 1 and not _pick[0].has("held") and not _pick[0].get("out", false):
		var m: Dictionary = _pick[0]
		var row := []
		if not _s.sea:
			row.append([Lang.t("Помощник без меня"), func() -> void: _say(c.raise_up(m), "ok", true), m.get("chief", false)])
		if m.get("cap", false):
			row.append([Lang.t("Разжаловать, пусть выберут другого"), func() -> void:
				var new := Court.vote(_s)
				_say(Lang.t("Новый капитан - %s") % new.name if new.has("name") else Lang.t("Выбирать не из кого"), "ok" if new.has("name") else "bad", true)])
			row.append([Lang.t("Запереть капитана"), func() -> void:
				# Сперва снимают с должности: под стражу капитана берёт уже команда нового.
				var new := Court.vote(_s)
				if new.is_empty() or m.get("cap", false):
					_say(Lang.t("Поставить на его место некого"), "bad", true)
					return
				G.hud.open("court", {"s": _s, "m": m})])
		else:
			if _s.sea and is_instance_valid(_s.vessel):
				row.append([Lang.t("Назначить капитаном"), func() -> void: _say(_captain(m), "ok", true)])
			row.append([{"hold": Lang.t("Запереть в трюме"), "mast": Lang.t("Привязать к мачте"), "rope": Lang.t("Связать")}[c.how(m)] + "...", func() -> void: G.hud.open("court", {"s": _s, "m": m})])
		_rows("" if not list.is_empty() else Lang.t("Порядок"), row, 2)
		if not _s.sea:
			_hint(Lang.t("Помощник присматривает за людьми, когда тебя нет рядом: вяжет провинившегося и приводит к тебе на суд. Главный - ты"))
	if _s.mates.any(func(m: Dictionary) -> bool: return m.get("cap", false) and _s.sea or m.get("chief", false)):
		_rows(Lang.t("Провинившихся судит капитан") if _s.sea else Lang.t("Провинившихся берёт под стражу старший"), [[Lang.t("Сам"), func() -> void:
			c.ask = false
			_show(), not c.ask], [Lang.t("Сперва спросит меня"), func() -> void:
			c.ask = true
			_show(), c.ask]], 2)
	for q: Dictionary in c.book.slice(0, 2):
		_box.add_child(Kit.wrap("%s: %s" % [Convoy.ago(float(q.t)), q.text], 15, Color(Kit.IV, 0.75)))


## Мелкая строка под кнопками: что они делают.
func _hint(text: String) -> void:
	_box.add_child(Kit.wrap(text, 15, Color(Kit.IV, 0.72)))


var _ceding := ""


## Отдать отряд: переспрашивают, потому что запас, лагерь и судно остаются у них.
func _cede(m: Dictionary, stay: bool) -> void:
	var key := "%s%s" % [m.name, stay]
	if _ceding != key:
		_ceding = key
		_say(Lang.t("Судно, трюм и всё на борту останутся у них. Нажми ещё раз, если решил") if _s.sea else Lang.t("Лагерь и общий запас останутся у них. Нажми ещё раз, если решил"), "bad", true)
		return
	_ceding = ""
	var bad := _s.hand_over(m, stay)
	if bad != "":
		_say(bad, "bad", true)
	else:
		G.hud.close()


## Капитаном становится этот человек, прежний идёт в матросы. Снял за дело - команда довольна, без вины - ворчит.
func _captain(m: Dictionary) -> String:
	var old := {}
	for o: Dictionary in _s.mates:
		if o.get("cap", false):
			old = o
	var bad := _s.court.air() < 0.0
	if not old.is_empty():
		old.erase("cap")
		_s.set_role(old, "sail", _s.vessel)
		old.stale = clampf(float(old.get("stale", 0.0)) + 0.35, 0.0, 1.3)
		_s.court.feel(Lang.t("сняли плохого капитана") if bad else Lang.t("капитана сняли ни за что"), 0.18 if bad else -0.18)
	m.cap = true
	_s.set_role(m, "helm", _s.vessel)
	return Lang.t("Капитан теперь %s") % m.name + (Lang.t(", а %s - простой матрос") % old.name if not old.is_empty() else "")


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
	if pick.size() == 1 and _s == G.folk.squad and _s.mates.size() > 1 and not pick[0].has("held") and not pick[0].get("out", false):
		var m: Dictionary = pick[0]
		var list := []
		for stay: bool in [true, false]:
			var sure := _ceding == "%s%s" % [m.name, stay]
			list.append([Lang.t("Точно? Обратно не вернуть") if sure else Lang.t("И остаться рядовым") if stay else Lang.t("И уйти одному"), func() -> void: _cede(m, stay), sure])
		_rows(Lang.t("Отдать команду насовсем: главным станет %s") % m.name if _s.sea else Lang.t("Отдать отряд насовсем: главным станет %s") % m.name, list, 2)
		_hint(Lang.t("Судно, трюм и всё на борту останутся у них") if _s.sea else Lang.t("Лагерь и общий запас останутся у них"))


## Ход одной командой, одинаково для шлюпки и судна: на реке по течению, в море по сторонам света и вдоль берега. Что велено, написано над
## кнопками и подсвечено, рядом «Отставить».
func _cruise_rows(c: Cruise) -> void:
	if c.hull() == null:
		return
	var wet := Cruise.waters(c.hull().global_position)
	var k: String = c.what.get("k", "")
	var go := func(kind: String, side := "") -> void: _sail_say(c.order(kind, 0.0, side))
	var all := []
	if wet[0]:
		all.append([Lang.t("По реке"), [[Lang.t("Вверх по течению"), go.bind("up"), k == "up"], [Lang.t("Вниз по течению"), go.bind("down"), k == "down"], [Lang.t("До ближайшего поселения"), go.bind("town"), k == "town"]]])
	if wet[1]:
		all.append([Lang.t("По морю"), [[Lang.t("Идти на..."), func() -> void:
			_sail = c
			_page = "heading"
			_show(), k == "way"], [Lang.t("До земли"), go.bind("land"), k == "land"], [Lang.t("До порта"), go.bind("port"), k == "port"]]])
		all.append([Lang.t("Вдоль берега"), [[Lang.t("Берег слева"), go.bind("along", "left"), k == "along" and c.what.side == "left"], [Lang.t("Берег справа"), go.bind("along", "right"), k == "along" and c.what.side == "right"]]])
	if c.on():
		all[0][0] = c.note()
		(all[0][1] as Array).append([Lang.t("Отставить"), func() -> void: _sail_say(c.halt())])
	for q: Array in all:
		_rows(q[0], q[1], (q[1] as Array).size())


func _sail_say(said: String) -> void:
	_say("%s: %s" % [_s.word(), said], "ok" if Lang.like(said, "Есть") else "bad")


## Восемь сторон света. Подсвечена та, куда игрок сейчас смотрит.
func _compass() -> void:
	_box.add_child(Kit.label(Lang.t("Идти на сторону света"), 18, Kit.IV, true))
	var look := G.player.look()
	var near := posmod(roundi(atan2(look.x, -look.z) / TAU * 8.0), 8)
	var list := []
	for i in 8:
		var yaw := -i * TAU / 8.0  # север - это -Z, дальше по часовой
		list.append([Lang.up(TalkScreen.side(Vector3(-sin(yaw), 0, -cos(yaw)))), func() -> void:
			_page = ""
			_sail_say(_sail.order("way", yaw)), i == near])
	_rows("", list.slice(0, 4), 4)
	_rows("", list.slice(4), 4)
	_hint(Lang.t("Подсвечено, куда ты смотришь. Упрутся в сушу - встанут на якорь"))
	_back()


func _ship_orders(ship: Vehicle, topic: String) -> void:
	match topic:
		"sail":
			_cruise_rows(_s.cruise)
			_rows(Lang.t("Ход"), [[Lang.t("Полный вперёд"), _cmd.bind("go"), _s.go and _s.canvas > 0.9], [Lang.t("Малый вперёд"), _cmd.bind("slow"), _s.go and _s.canvas < 0.9], [Lang.t("Лечь в дрейф"), _cmd.bind("stop"), not _s.go and not ship.moored]])
			_rows(Lang.t("Курс"), [[Lang.t("Держать курс"), _cmd.bind("hold")], [Lang.t("Курс по взгляду"), _cmd.bind("course")], [Lang.t("Лево руля"), _cmd.bind("left")], [Lang.t("Право руля"), _cmd.bind("right")]], 4)
			_rows("", [[Lang.t("Поднять якорь") if ship.moored else Lang.t("Отдать якорь"), _cmd.bind("moor"), ship.moored], [Lang.t("Встать на рейд"), _cmd.bind("roads")], [Lang.t("Обычный ход") if G.folk.seas.long else Lang.t("Дальний ход"), _cmd.bind("long"), G.folk.seas.long]])
			_rows(Lang.t("Паруса"), [[Lang.t("Все"), _cmd.bind("full"), _s.canvas > 0.9], [Lang.t("Половина"), _cmd.bind("half"), _s.canvas > 0.1 and _s.canvas < 0.9], [Lang.t("Убрать"), _cmd.bind("furl"), _s.canvas < 0.1]])
			_rows(Lang.t("Команда"), [[Lang.t("По местам") if _s.alert == "all" else Lang.t("Свистать всех наверх"), _cmd.bind("all"), _s.alert == "all"], [Lang.t("Оснастить мачты"), _cmd.bind("rig"), _s.task == "rig"]], 2)
			_port(ship)
		"water":
			_rows(Lang.t("Шлюпки"), [[Lang.t("Сколотить шлюпку"), _boat], [Lang.t("Спустить шлюпку"), _cmd.bind("boat_down")], [Lang.t("Поднять шлюпку"), _cmd.bind("boat_up")], [Lang.t("Поднять трап") if ship.trap else Lang.t("Спустить трап"), _cmd.bind("ladder"), ship.trap]], 2)
			var land := func(k: int, who := "", at := false) -> void:
				_s.landing = k
				_s.pick = who
				_s.aim = at
				_cmd("shore")
			_rows(Lang.t("Высадка. Вахта останется на судне"), [[Lang.t("Все, кто может, до %d") % Complement.BAND, land.bind(Complement.BAND)], [Lang.t("Туда, куда смотрю"), land.bind(Complement.BAND, "", true)], [Lang.t("Шестеро"), land.bind(6)], [Lang.t("Стрелки и пушкари"), land.bind(12, "guns")], [Lang.t("Матросы"), land.bind(12, "sail")]])
			if G.folk.fleet.crews().any(func(c: Squad) -> bool: return c != _s and c.vessel != null):
				_rows(Lang.t("Груз между судами, шлюпкой"), [[Lang.t("Отвезти на другое судно..."), func() -> void:
					_page = "carry"
					_show()], [Lang.t("Привезти с другого судна..."), func() -> void:
					_page = "bring"
					_show()]], 2)
		"hold":
			if _s.loan != "":
				_rows("", [[Lang.t("Вернуть судно деревне %s") % G.folk.villages.get(_s.loan, {}).get("name", "?"), func() -> void:
					var no := G.folk.elder.voyage.give_back()
					if no != "":
						_say(no, "bad", true)
						return
					G.hud.close()]])
			_s.mend.refresh(true)
			if not _s.mend.wrecks.is_empty() and _s.mend.leaks.is_empty() and not _s.mend.on:
				_hint(Lang.t("Ремонт. %s. Чинят сами, как стихнет") % _s.mend.note())
			if _s.mend.on or not _s.mend.leaks.is_empty():
				_rows(Lang.t("Ремонт. %s") % _s.mend.note(), [[Lang.t("Отставить ремонт") if _s.mend.on else Lang.t("Починить пробоины"), _cmd.bind("mend"), _s.mend.on]], 2)
			_refit(ship)
			_recoat_row()
			_hatches(ship)
			_rows(Lang.t("Конец судна"), [[Lang.t("Пустить ко дну..."), func() -> void:
				_page = "sink"
				_sure = false
				_show()], [Lang.t("Разобрать судно..."), _apart_page, _s.strip.on()]], 2)
		"fight":
			_rows(Lang.t("Бой"), [[Lang.t("Отбой") if _s.alert == "guns" else Lang.t("К орудиям"), _cmd.bind("guns"), _s.alert == "guns"], [Lang.t("Огонь!"), _fire], [Lang.t("Прекратить огонь"), _cease]])
			PlunderPage.door(self)
			_rows(Lang.t("Припас на палубе: %s") % _s.stock.note(), [[Lang.t("Припас к пушкам и вода..."), func() -> void:
				_page = "stock"
				_show()]], 1)
			_rows("", [[Lang.t("Поставить или снять пушки..."), func() -> void:
				_page = "cannons"
				_show(), G.folk.lading.of(ship) != null]])


var _save_goods := true  # спасать ли имущество


## Пустить ко дну: что войдёт в шлюпки, что пропадёт, и точно ли.
func _sinking() -> void:
	var v := _s.vessel
	var no := _s.breaker.refuse(v)
	if no != "":
		_page = ""
		_say(no, "bad", true)
		return
	_box.add_child(Kit.label(Lang.t("Пустить судно ко дну"), 18, Kit.IV, true))
	_box.add_child(Kit.wrap(_s.breaker.brief(v, _save_goods), 17, Kit.IV))
	var pick := func(yes: bool) -> void:
		_save_goods = yes
		_sure = false
		_show()
	_rows(Lang.t("Спасать имущество?"), [[Lang.t("Да, сколько влезет"), pick.bind(true), _save_goods], [Lang.t("Нет, рубить сразу"), pick.bind(false), not _save_goods]], 2)
	_rows("", [[Lang.t("Точно? Судно не вернуть") if _sure else Lang.t("Пустить ко дну"), func() -> void:
		if not _sure:
			_sure = true
			_show()
			return
		_sure = false
		_page = ""
		var r := _s.breaker.sink(_save_goods)
		_say(r, "ok" if _s.breaker.on() else "bad"), _sure], [Lang.t("Назад"), func() -> void:
		_page = ""
		_sure = false
		_show()]], 2)


func _apart_page() -> void:
	_page = "apart"
	_sure = false
	_show()


var _where := "slip"  # где разбирать: slip - на стапеле, sea - на воде


## Разобрать судно: где, что вернётся, и точно ли. Идёт работа - остановить.
func _apart() -> void:
	var b := _s.strip
	_box.add_child(Kit.label(Lang.t("Разобрать судно"), 18, Kit.IV, true))
	if b.on():
		_box.add_child(Kit.wrap(Lang.up(b.note()), 17, Kit.IV))
		_rows("", [[Lang.t("Отставить разборку"), func() -> void:
			_page = ""
			_say(b.stop())], [Lang.t("Назад"), func() -> void:
			_page = ""
			_show()]], 2)
		return
	var y := b.hull()
	if y == null:
		_page = ""
		_say(Lang.t("Судна рядом нет"), "bad", true)
		return
	if y.host == null:
		_where = "slip"
	var pick := func(where: String) -> void:
		_where = where
		_sure = false
		_show()
	_rows(Lang.t("Где"), [[Lang.t("На стапеле"), pick.bind("slip"), _where == "slip"], [Lang.t("На воде"), pick.bind("sea"), _where == "sea"]], 2)
	_box.add_child(Kit.wrap(b.brief(_where), 17, Kit.IV))
	_rows("", [[Lang.t("Точно? Судна не станет") if _sure else Lang.t("Разобрать"), func() -> void:
		var no := b.refuse(_where)
		if no != "":
			_say(no, "bad")
			return
		if not _sure:
			_sure = true
			_show()
			return
		_sure = false
		_page = ""
		var r := b.order(_where)
		_say(r, "ok" if b.on() else "bad"), _sure], [Lang.t("Назад"), func() -> void:
		_page = ""
		_sure = false
		_show()]], 2)


## Уходят с судна: куда плыть шлюпкам и не передумать ли.
func _leaving() -> void:
	var b := _s.breaker
	_box.add_child(Kit.label(Lang.t("Команда уходит с судна"), 18, Kit.IV, true))
	if b.brief_short() != "":
		_box.add_child(Kit.wrap(b.brief_short(), 17, Kit.IV))
	if b.hope():
		_rows("", [[Lang.t("Держаться! Все к помпам"), func() -> void:
			var r := b.hold_on()
			_say(r, "ok" if not b.on() else "bad")]], 1)
	var go := func(what: String) -> void: _say(b.steer(what))
	_rows(Lang.t("Шлюпкам"), [[Lang.t("К ближайшему берегу"), go.bind("near")], [Lang.t("Туда, куда смотрю"), go.bind("look")], [Lang.t("Держаться вместе, ждать"), go.bind("wait")]], 2)


var _coats: Dictionary = {}  # какие цвета выбраны на странице покраски
var _was: Dictionary = {}  # и какие на судне сейчас


func _recoat_row() -> void:
	var r := _s.recoat
	_rows(Lang.t("Покраска") if not r.on else Lang.t("Покраска: %s") % r.note(), [[Lang.t("Перекрасить судно..."), func() -> void:
		_page = "coat"
		_was = Repaint.now(_s.mend.yard())
		_coats = _was.merged(r.want, true) if r.on else _was.duplicate()
		_show(), r.on]])


## Перекрасить готовое судно: цвета, смета краски и приказ.
func _recoating() -> void:
	var r := _s.recoat
	if _s.mend.yard() == null or _was.is_empty():
		_page = ""
		_show()
		return
	_box.add_child(Kit.label(Lang.t("Перекрасить судно"), 18, Kit.IV, true))
	var list := {}
	for k: String in _coats:
		if str(_coats[k]) != str(_was[k]) or r.on and r.want.has(k):
			list[k] = _coats[k]
	var c := Coats.new()
	c.paint = _coats
	c.part = _coat_part
	c.hint = func(id: String) -> String:
		var n := _s.mend.have("paint_" + id)
		return Lang.t("есть %d") % n if n > 0 else ""
	c.changed.connect(func(n: Dictionary) -> void:
		_coat_part = c.part
		_coats = n
		_show())
	_box.add_child(Kit.wrap(r.brief(list) if not list.is_empty() else Lang.t("Выбери новые цвета. Борт красят с качелей, когда судно стоит, палубу и мачты - и на ходу. Ниже воды - только на стапеле"), 17, Kit.IV))
	var go := func(fetch: bool) -> void:
		var a := r.order(list, fetch)
		_page = ""
		_say(a, "ok" if r.on else "bad", not r.on)
	var acts := []
	if not list.is_empty():
		acts.append([Lang.t("Красить"), go.bind(false)])
		if not r.short(list).is_empty():
			acts.append([Lang.t("Набрать краску и красить"), go.bind(true)])
	if r.on:
		acts.append([Lang.t("Отставить покраску"), func() -> void:
			_page = ""
			_say(r.stop())])
	acts.append([Lang.t("Назад"), func() -> void:
		_page = ""
		_show()])
	_rows("", acts, 2)
	_box.add_child(c)  # смета и приказ над красками: до них не надо листать


var _coat_part := "side"


## Снарядить судно с берега или вынести всё, кроме корпуса.
func _refit(ship: Vehicle) -> void:
	var j := G.folk.refit.of(ship)
	var on := "" if j == null else j.mode
	_rows(Lang.t("Снаряжение") if j == null else Lang.t("Снаряжение. %s") % j.note(), [[Lang.t("Отставить") if on == "in" else Lang.t("Снарядить судно"), _cmd.bind("fitout"), on == "in"], [Lang.t("Отставить") if on == "out" else Lang.t("Разгрузить до корпуса"), _cmd.bind("strip"), on == "out"]], 2)
	if j == null:
		_hint(Lang.t("Разгрузить - на берег уйдёт всё, кроме корпуса, мачт и дверей. Снарядить - вернут по местам и дополнят из запаса лагеря"))


## Пушечные люки: открыть и выкатить пушки или закатить и задраить. Всё судно разом или одна палуба.
func _hatches(ship: Vehicle) -> void:
	var B := ship.battery
	var covers := Hatch.lids(ship, true).size()
	var both := covers + Hatch.lids(ship, false).size()
	if both > 0:
		_rows(Lang.t("Люки в палубах: открыто %d из %d") % [covers, both], [[Lang.t("Откинуть крышки"), _covers.bind(false), covers == both], [Lang.t("Закрыть крышки"), _covers.bind(true), covers == 0]], 2)
	if B.slots.is_empty():
		return
	var up := Battery.open_ports(ship).size()
	var rows := B.rows()
	_rows(Lang.t("Пушечные люки: открыто %d из %d") % [up, B.slots.size()], [[Lang.t("Открыть люки"), _lids.bind("open", -1), up == B.slots.size()], [Lang.t("Задраить люки"), _lids.bind("shut", -1), up == 0]], 2)
	if rows.size() < 2:
		return
	for i in rows.size():
		var name: String = Lang.t("Нижняя палуба") if i == 0 else Lang.t("Верхняя палуба") if i == rows.size() - 1 else Lang.t("Средняя палуба") if rows.size() == 3 else Lang.t("%d-я палуба снизу") % (i + 1)
		_rows("", [[Lang.t("%s: открыть") % name, _lids.bind("open", rows[i])], [Lang.t("%s: задраить") % name, _lids.bind("shut", rows[i])]], 2)


func _covers(shut: bool) -> void:
	if _s.ashore:
		_say(Lang.t("Сначала все на борт"), "bad")
		return
	var n := _s.vessel.battery.cover(shut)
	_say(Lang.t("Люки в палубах и так закрыты") if n == 0 and shut else Lang.t("Люки в палубах и так открыты") if n == 0 else Lang.t("Закрыть люки в палубах: %d") % n if shut else Lang.t("Открыть люки в палубах: %d") % n)


func _lids(what: String, row: int) -> void:
	if _s.ashore:
		_say(Lang.t("Сначала все на борт"), "bad")
		return
	var n := _s.vessel.battery.order(what, row)
	if n == 0:
		_say(Lang.t("Люки и так открыты, пушки выкачены") if what == "open" else Lang.t("Люки и так задраены"))
		return
	_say(Lang.t("Открыть люки! Пушки к борту: %d") % n if what == "open" else Lang.t("Задраить люки! Пушки внутрь: %d") % n)


func _cease() -> void:
	var shut := _s.vessel.battery.cease()
	_say(Lang.t("Прекратить огонь! Шторм: пушки закатываем, люки задраиваем") if shut else Lang.t("Прекратить огонь! Люки оставляем открытыми") if not Battery.open_ports(_s.vessel).is_empty() else Lang.t("Прекратить огонь!"))


var _deck := -2  # на какую палубу ставят пушки: -2 - на все
var _side := 0  # с какого борта: 0 - с обоих


## Ядра, порох и вода на палубе: чего сколько и где. Тару сколотят, поставят, привяжут и наполнят сами.
func _stock() -> void:
	var v := _s.vessel
	if not is_instance_valid(v):
		_page = ""
		_show()
		return
	var m := _s.stock
	m.adopt()
	_box.add_child(Kit.wrap(Lang.t("Команда сколотит ящики и бочки, привяжет к палубе и наполнит: ядра и порох из трюма, воду с берега вёдрами. Из ближнего ящика заряжают быстрее. Сейчас: %s.") % m.note(), 16))
	var set_ := func(what: Callable) -> void:
		what.call()
		m.given = true
		_show()
	for d: Dictionary in Magazine.decks(v):
		var lv := int(d.lv)
		if int(d.guns) == 0 and not d.top:
			continue
		var most := Magazine.racks(v, lv).size() + Stock.all(v, "shotbox").filter(func(p: Build.Piece) -> bool: return is_same(Berth.level_at(v, p.xf.origin.y), Berth.levels(v)[lv])).size()
		if most == 0:
			continue
		_rows(Lang.t("Ядра: %s, ящиков") % Lang.low(d.name), [0, 1, 2, 4, 6, 8].filter(func(n: int) -> bool: return n <= most or n == 0).map(func(n: int) -> Array: return [str(n), set_.bind(func() -> void: m.shot[lv] = n), int(m.shot.get(lv, 0)) == n]), 6)
	_rows(Lang.t("Порох, бочонков"), range(0, 5).map(func(n: int) -> Array: return [str(n), set_.bind(func() -> void: m.powder = n), m.powder == n]), 6)
	if m.powder > 0:
		var where := [[Lang.t("Подальше от огня"), set_.bind(func() -> void: m.powder_on = -1), m.powder_on < 0]]
		for d: Dictionary in Magazine.decks(v):
			where.append([str(d.name), set_.bind(func() -> void: m.powder_on = int(d.lv)), m.powder_on == int(d.lv)])
		_rows(Lang.t("Где держать порох"), where, 2)
	_rows(Lang.t("Вода на верхней палубе, открытых бочек"), range(0, 5).map(func(n: int) -> Array: return [str(n), set_.bind(func() -> void: m.water = n), m.water == n]), 6)
	_hint(Lang.t("Дождь доливает открытую бочку, шторм расплёскивает. Морскую не лить: пить нельзя будет"))
	_rows("", [[Lang.t("Назад"), func() -> void:
		_page = ""
		_show()]])


## Пушки на судно и с судна: куда, с какого борта, сколько их и сколько свободных люков.
func _cannons() -> void:
	var v := _s.vessel
	if not is_instance_valid(v):
		_page = ""
		_show()
		return
	var j := Lading.Guns.new()
	j.v = v
	var free := j.spots()
	var have := j.taken()
	_box.add_child(Kit.wrap(Lang.t("Пушку стропят, поднимают реей с блоком или краном, опускают в грузовой люк и канатами тянут на палубу. На судне пушек: %d, свободных люков: %d, под рукой пушек: %d.") % [have.size(), free.size(), j._stores()], 16))
	var at := func(q: Variant) -> int: return Lading.Guns.level(v, (q.xf as Transform3D).origin.y)
	var decks := {}
	for q: Variant in have + free:
		decks[at.call(q)] = true
	var list := decks.keys()
	list.sort()
	if list.size() > 1:
		var names := [[Lang.t("Все палубы"), _set_guns.bind(-2, _side), _deck == -2]]
		for i in list.size():
			var d: int = list[i]
			var name: String = Lang.t("Нижняя") if i == 0 else Lang.t("Верхняя") if i == list.size() - 1 else Lang.t("Средняя") if list.size() == 3 else Lang.t("Средняя %d") % i
			var k := have.filter(func(q: Variant) -> bool: return at.call(q) == d).size()
			names.append([Lang.t("%s: %d из %d") % [name, k, k + free.filter(func(q: Variant) -> bool: return at.call(q) == d).size()], _set_guns.bind(d, _side), _deck == d])
		_rows(Lang.t("Палуба: сколько пушек стоит"), names, 2)
	_rows(Lang.t("Борт"), [[Lang.t("Оба"), _set_guns.bind(_deck, 0), _side == 0], [Lang.t("Левый"), _set_guns.bind(_deck, -1), _side == -1], [Lang.t("Правый"), _set_guns.bind(_deck, 1), _side == 1]])
	var on := G.folk.lading.of(v)
	if on != null:
		_rows(Lang.t("Работа идёт: %d из %d") % [on.n, on.total], [[Lang.t("Отставить: закончить с этой и хватит"), func() -> void:
			on.stop = true
			_say(Lang.t("Эту доведём и заканчиваем"))]], 1)
	else:
		_rows("", [[Lang.t("Поставить пушки"), _gun_order.bind(false), true], [Lang.t("Снять пушки"), _gun_order.bind(true)]], 2)
	_rows("", [[Lang.t("Назад"), func() -> void:
		_page = ""
		_show()]])


func _set_guns(deck: int, side: int) -> void:
	_deck = deck
	_side = side
	_show()


func _gun_order(out: bool) -> void:
	var r := G.folk.lading.order(_s, _s.vessel, out, _deck, _side)
	_say(r[1], "ok" if r[0] else "bad")


## Судно стоит у чужого берега: торговля и перевозка.
func _port(ship: Vehicle) -> void:
	var v := Freight.port_near(ship)
	if v.is_empty():
		return
	var o := G.folk.freight.dealing(ship)
	_rows(Lang.t("Торговля. В казне команды монет: %d") % _s.count("coin"), [[Lang.t("Торговать: %s") % v.name if o == null else Lang.t("Груз: %s, как идёт") % v.name, func() -> void:
		var no := G.folk.freight.refuse(v, ship) if o == null else ""
		if no != "":
			_say(no, "bad")
			return
		G.hud.open("deal", [v, ship]), o != null]])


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
		var r := F.last.duplicate()
		if not r.is_empty():
			r.n = n
			r.wait = 0
			for c in F.crews():
				r.wait += c.vessel.battery.waiting() if is_instance_valid(c.vessel) else 0
		_volley(r, true)], [Lang.t("Прекратить огонь"), func() -> void:
		var shut := false
		for c in F.crews():
			if is_instance_valid(c.vessel):
				shut = c.vessel.battery.cease() or shut
		_say(Lang.t("Прекратить огонь! Шторм: пушки закатываем, люки задраиваем") if shut else Lang.t("Прекратить огонь!"))]])
	var lids := func(what: String) -> void:
		var n := 0
		for c in F.crews():
			if is_instance_valid(c.vessel) and not c.ashore:
				n += c.vessel.battery.order(what)
		_say(Lang.t("Люков в работе: %d") % n if n > 0 else Lang.t("Люки и так открыты, пушки выкачены") if what == "open" else Lang.t("Люки и так задраены"))
	if F.crews().any(func(c: Squad) -> bool: return is_instance_valid(c.vessel) and not c.vessel.battery.slots.is_empty()):
		_rows(Lang.t("Пушечные люки"), [[Lang.t("Открыть люки"), lids.bind("open")], [Lang.t("Задраить люки"), lids.bind("shut")]], 2)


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


## Казна и торговля: отряд сам продаёт лишнее и покупает нужное, монеты идут в общий запас.
func _purse_rows() -> void:
	var t := _s.trade
	if _s.host != null or _s.mates.is_empty():
		return  # казной распоряжается старший
	_rows(Lang.t("Казна отряда: %d монет") % _s.count("coin") + (". " + Lang.up(t.note()) if not t.now.is_empty() else ""), [[Lang.t("Повернуть торговцев обратно"), func() -> void:
		t.turn_back()
		_say(Lang.t("Возвращайтесь! Что не продали, несите назад"))]] if not t.now.is_empty() else [[Lang.t("Торговать с деревней..."), func() -> void:
		_page = "fair"
		_many.erase("town")
		_show()]], 2)


## Приказ торговать: с кем, что продать, что купить. Касание меняет число: всё, половина, не трогать.
## Набег или суда чужой деревни. Против кого и чем это кончится, видно сразу.
func _foray() -> void:
	var f := _s.foray
	if f.on():
		_box.add_child(Kit.wrap(f.note(), 17))
		_rows("", [[Lang.t("Отозвать"), func() -> void:
			f.recall()
			_say(Lang.t("Зовём назад"))]])
		_back()
		return
	var towns := Foray.towns(G.player.global_position)
	if towns.is_empty():
		_box.add_child(Kit.wrap(Lang.t("Ты пока не знаешь ни одной чужой деревни"), 17))
		_back()
		return
	var i := clampi(int(_many.get("prey", 0)), 0, towns.size() - 1)
	var v: Dictionary = towns[i]
	_rows(Lang.t("Деревня"), range(towns.size()).map(func(n: int) -> Array: return ["%s, %s" % [towns[n].name, Foray.side_word(towns[n])], func() -> void:
		_many.prey = n
		_show(), n == i]))
	var foe := War.stance(G.folk.elder.village(), v) == "foe"
	_box.add_child(Kit.wrap(Lang.t("Твоя деревня с ней воюет: дома за это не спросят") if foe else Lang.t("Войны с ней нет: люди пойдут нехотя, а отвечать тебе"), 16, Color(Kit.IV, 0.85) if foe else Kit.BAD))
	PlunderPage.raid(self, v)
	_back()


func _fair() -> void:
	var t := _s.trade
	var from := _s.depot if _s.depot != Vector3.INF else G.player.global_position
	var towns := Errand.towns(from)
	if towns.is_empty():
		_box.add_child(Kit.wrap(Lang.t("Рядом нет знакомой деревни, куда можно дойти"), 17))
		_back()
		return
	var i := clampi(int(_many.get("town", 0)), 0, towns.size() - 1)
	var v: Dictionary = towns[i]
	var days := int(_many.get("days", Errand.DAYS))
	if not _many.has("sell") or str(_many.get("of", "")) != "%s:%d" % [v.id, days]:
		_many.of = "%s:%d" % [v.id, days]
		_many.sell = t.offer(v, days)
		_many.buy = {}
	_rows(Lang.t("С кем торговать"), range(towns.size()).map(func(n: int) -> Array:
		var q: Dictionary = towns[n]
		return [Lang.t("%s, %d м") % [q.name, roundi(G.flat(q.fire).distance_to(G.flat(from)))], func() -> void:
			_many.town = n
			_show(), n == i]))
	_rows(Lang.t("Оставить еды себе на дней: %d") % days, [["−", func() -> void:
		_many.days = maxi(1, days - 1)
		_show()], ["+", func() -> void:
		_many.days = days + 1
		_show()]], 2)
	var give := t.offer(v, days)
	_picks(Lang.t("Продать: касание меняет число"), give, _many.sell, func(id: String, n: int) -> int: return Market.bid(v, id, n))
	var get := Errand.goods(v)
	var ids := get.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return Folk.price(a) > Folk.price(b))
	var top := {}
	for id: String in ids.slice(0, 18):
		top[id] = mini(int(get[id]), 20)
	_picks(Lang.t("Купить на вырученное и из казны"), top, _many.buy, func(id: String, n: int) -> int: return Market.ask(v, id, n))
	var sum := 0
	for id: String in _many.sell:
		sum += Market.bid(v, id, int(_many.sell[id]))
	var cost := 0
	for id: String in _many.buy:
		cost += Market.ask(v, id, int(_many.buy[id]))
	_box.add_child(Kit.wrap(Lang.t("Продадут примерно на %d, купят на %d. В казне %d, у деревни %d. Несут %d кг, один берёт до %d") % [sum, cost, _s.count("coin"), int(v.coins), ceili(Errand.weigh(_many.sell)), int(Errand.EACH)], 16, Color(Kit.IV, 0.85)))
	_rows("", [[Lang.t("Отправить торговать"), func() -> void:
		var r := t.start(v, _many.sell, _many.buy)
		_page = "" if r[0] else _page
		_many.erase("sell")
		_say(r[1], "ok" if r[0] else "bad"), true]])
	_back()


func _picks(name: String, most: Dictionary, now: Dictionary, price: Callable) -> void:
	if most.is_empty():
		_box.add_child(Kit.wrap(name + ": " + Lang.t("нечего"), 16, Color(Kit.IV, 0.8)))
		return
	var list := []
	for id: String in most:
		var all := int(most[id])
		var n := int(now.get(id, 0))
		list.append([Lang.t("%s: %d из %d") % [Items.title(id), n, all] + (Lang.t(", %d мон.") % int(price.call(id, n)) if n > 0 else ""), func() -> void:
			var next := all if n == 0 else ceili(all * 0.5) if n == all and all > 1 else 0
			if next > 0:
				now[id] = next
			else:
				now.erase(id)
			_show(), n > 0])
	_rows(name, list, 3)


func _land_orders(ship: Vehicle, topic: String) -> void:
	match topic:
		"go":
			_rows(Lang.t("Идти"), [[Lang.t("За мной пешком"), _order.bind("follow"), false], [Lang.t("Ждать здесь"), _order.bind("stay")]])
			_rows("", [[Lang.t("Каждый своим делом"), _order.bind("own")], [Lang.t("Охранять"), _order.bind("guard")]])
			var rest := _s.agenda.idle(_s.mates if _s.only.is_empty() else _s.only)
			if _s.agenda.on() and not _s.agenda.list.is_empty() and not rest.is_empty():
				_rows("", [[Lang.t("За работу: %d") % rest.size(), func() -> void:
					_s.agenda.resume(rest)
					_say(Lang.t("%s: возвращаемся к делам") % _s.word())]])
			_rows(Lang.t("Дело"), [[Lang.t("Чужая деревня..."), func() -> void:
				_page = "foray"
				_show(), _s.foray.on()]])
			_boat_row()
		"deeds":
			_box.add_child(DeedsPage.new(_s, _show))
		"camp":
			_rows(Lang.t("Лагерь"), [[Lang.t("Разбить здесь") if _s.camp.is_empty() else Lang.t("Снять лагерь"), func() -> void:
				var had := not _s.camp.is_empty()
				var wait := G.folk.parcel.warn(null, _s) if had else ""
				if wait != "":
					_say(wait, "bad")
					return
				var bad := _s.strike_camp() if had else _s.make_camp(_s.spot(5.0))
				_say(bad if bad != "" else Lang.t("Снимаем лагерь, идём за тобой") if had else Lang.t("Ставим лагерь: костёр, шалаши, лежанки"), "bad" if bad != "" else "ok")]])
			if _s.post.on():
				_hint(Lang.t("У стройки второй лагерь, в нём живут %d. Кончат строить - вернутся сюда") % _s.post.men.size())
			_rows(Lang.t("Запас"), [[Lang.t("Открыть..."), func() -> void: G.hud.open("chest", Keep.Pool.new(_s, "", G.player.global_position))], [Lang.t("Забрать себе"), _take], [Lang.t("Отдать из рюкзака"), _give]])
			_rows(Lang.t("Охота"), _snare_row())
		"work":
			_rows(Lang.t("Мастерить"), [[Lang.t("Сделать любую вещь..."), func() -> void: G.hud.open("order", {"s": _s, "who": _pick.duplicate()}), not _s.deals.is_empty()]])
			_rows(Lang.t("Готовить и складывать здесь"), [[Lang.t("Материалы..."), func() -> void:
				_page = "make"
				_show()], [Lang.t("Из брёвен..."), func() -> void:
				_page = "big"
				_show()], [Lang.t("Сажать лес"), _order.bind("plant")]])
			_rows(Lang.t("Шахта"), [[Lang.t("Добывать руду..."), func() -> void:
				_page = "mine"
				_show(), not _s.mine.is_empty()]])
			if G.folk.freight.orders.any(func(o: Freight.Order) -> bool: return o.mine and o.pile.origin.distance_to(G.player.global_position) < 90.0):
				_rows(Lang.t("Груз"), [[Lang.t("Помочь с перевозкой"), _order.bind("freight")]])
		"build":
			_rows(Lang.t("Строить"), [[Lang.t("Дом..."), func() -> void: G.hud.open("house", {"s": _s}), _s.cabins.busy()], [Lang.t("Обставить дом..."), func() -> void: G.hud.open("house", {"s": _s, "fit": true}), _s.cabins.fit.busy()], [Lang.t("Избушку здесь"), func() -> void: _lay(_s.lay_house(), "house")], [Lang.t("Судно..."), func() -> void: G.hud.open("ship", _s), not _s.yard.line.is_empty()], [Lang.t("Чистить днище"), _order.bind("scrape")]])
			_rows("", [[Lang.t("Поставить леса..."), func() -> void:
				_page = "scaf"
				_show()], [Lang.t("Разобрать леса"), func() -> void: _lay(Scaffold.unlay(_s), "unscaf")]])
			_rows(Lang.t("Лодка и плот"), [[Lang.t("Построить шлюпку"), _boat], [Lang.t("Связать плот"), func() -> void: _lay(RaftOrder.lay(_s, false), "raft"), not _s.plot.is_empty() and not _s.plot.gun], [Lang.t("Плот с пушкой"), func() -> void: _lay(RaftOrder.lay(_s, true), "raft"), not _s.plot.is_empty() and _s.plot.gun]])
			var dry := _s.mend.dry()
			if Repair.hurt(dry):
				var holes := Repair.survey(dry)
				if not holes.is_empty():
					_rows(Lang.t("Судно на стапеле. %s") % _s.mend.note(holes), [[Lang.t("Заделать пробоины"), func() -> void: _lay(_s.mend.lay(), "mend")]], 2)
			if _s.strip.on() or dry != null or ship != null and _s.can_dock():
				_rows(Lang.t("Конец судна"), [[Lang.t("Разобрать судно..."), _apart_page, _s.strip.on()]], 2)
		"water":
			_boat_row()
			_rows(Lang.t("Запас на борт и на берег"), [[Lang.t("Погрузить запас"), _stow.bind(false), not _s.stowing.is_empty() and not _s.stowing.out], [Lang.t("Выгрузить на берег"), _stow.bind(true), not _s.stowing.is_empty() and _s.stowing.out]], 2)
			_rows(Lang.t("Лодка"), [[Lang.t("Вытащить на берег"), func() -> void: _tug(true)], [Lang.t("Спустить на воду"), func() -> void: _tug(false)]], 2)
			_rows(Lang.t("Своим ходом за мной"), [[Lang.t("На шлюпках колонной"), func() -> void:
				_s.wedge = false
				_say(_s.by_boat()), _s.afloat and not _s.wedge], [Lang.t("На шлюпках клином"), func() -> void:
				_s.wedge = true
				_say(_s.by_boat()), _s.afloat and _s.wedge]], 2)
			if _s.sea and ship:
				_port(ship)
				var list := [[Lang.t("Готовиться к отплытию"), _cmd.bind("load")], [Lang.t("Все на борт"), _cmd.bind("aboard")]]
				if _s.can_dock():
					list.append([Lang.t("Судно на стапель"), _cmd.bind("dock")])
				_rows(Lang.t("Судно на якоре"), list)
				_refit(ship)
				_recoat_row()


## Шлюпки: кто в которой сидит и чем занят, общие приказы и приказ тем, кого выбрали слева.
func _boat_row() -> void:
	var r := _s.rowers
	var all := _s.teams().filter(func(e: Rowers) -> bool: return not e.men.is_empty() and is_instance_valid(e.v))
	if all.is_empty():
		_box.add_child(Kit.label(Lang.t("Шлюпка"), 17, Color(Kit.IV, 0.85), true))
	for e: Rowers in all:
		_box.add_child(Kit.wrap(e.note(), 16, Color(Kit.IV, 0.9)))
	if not r.men.is_empty():
		_rows("", [[Lang.t("Грести туда, куда смотрю"), func() -> void: _row_say(r.row_to(Rowers.aimed())), r.to != Vector3.INF and not r.landing], [Lang.t("К берегу и сойти"), func() -> void: _row_say(r.quit()), r.landing], [Lang.t("Сушить вёсла"), func() -> void: _row_say(r.rest())]])
		_cruise_rows(r.cruise)
	elif not all.is_empty():
		# В первой сам игрок: остальные идут за ним, и к берегу их зовут отсюда.
		_rows("", [[Lang.t("К берегу и сойти"), func() -> void:
			var said := ""
			for e: Rowers in all:
				said = e.quit()
			_row_say(said), all.any(func(e: Rowers) -> bool: return e.landing)]])
	# Приказ поимённо: только то, что кому-то из выбранных ещё не велено.
	var pick := _pick.duplicate()
	var aboard := pick.filter(func(m: Dictionary) -> bool: return Rowers.of(_s, m) != null)
	var tell := func(what: String) -> void: _row_say(Rowers.tell(_s, pick, what), pick)
	var list := []
	if aboard.size() < pick.size():
		list.append([Lang.t("В шлюпку"), tell.bind("in")])
	if pick.any(func(m: Dictionary) -> bool: return Rowers.will(m) != "row"):
		list.append([Lang.t("На вёсла"), tell.bind("row")])
	if pick.any(func(m: Dictionary) -> bool: return Rowers.will(m) != "sit"):
		list.append([Lang.t("Сидеть без вёсел"), tell.bind("sit")])
	if not aboard.is_empty():
		list.append([Lang.t("Сойти на берег"), tell.bind("off")])
	_rows("" if all.is_empty() else Lang.t("Приказ: %s") % _names(pick), list, 4)


## Ответ на приказ шлюпке. who - кому он был поимённо: тогда экран остаётся открытым, чтобы тут же рассадить и остальных.
func _row_say(said: String, who := []) -> void:
	_say("%s: %s" % [who[0].name if who.size() == 1 else _s.word(), said], "ok" if Rowers.good(said) else "bad", not who.is_empty())


func _stow(out: bool) -> void:
	var bad := Stowage.lay(_s, out)
	if bad != "":
		_say(bad, "bad")
		return
	if not out and _s.stowing.get("boats", false):
		_s.stowing = {}
		_order("load")  # у команды свои шлюпки на песке: запас возят они
		return
	_order("stow")


func _snare_row() -> Array:
	var out := [[Lang.t("Ставить силки"), _order.bind("snare"), _s.mates.any(func(m: Dictionary) -> bool: return m.job == "snare")]]
	if not G.snares.of(Trapper.tag(_s)).is_empty():
		out.append([Lang.t("Собрать силки"), func() -> void:
			Trapper.gather(_s)
			_say(Lang.t("Силки соберут и сложат в запас"))])
	return out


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
			if _s.agenda.on():
				_s.agenda.cancel(_s.agenda.of("mine"))  # остальные дела ждут своей очереди
			else:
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
	_box.add_child(Kit.wrap(Lang.t("Стапель, киль и всё остальное под судно нужного размера - на странице «Судно»: там же запас леса и готовые заготовки."), 16, Color(Kit.IV, 0.8)))
	_rows("", [[Lang.t("Судно..."), func() -> void: G.hud.open("ship", _s)]])
	_back()


## Леса вокруг судна на стапеле: с какого борта, вокруг носа и кормы, во сколько ярусов.
func _scaffold() -> void:
	var o := {"sides": int(_many.get("sides", 0)), "bow": _many.get("bow", false), "stern": _many.get("stern", false), "tiers": int(_many.get("tiers", 0))}
	var d := Scaffold.plan(Scaffold._near_ship(_s), o)
	var need: Array[String] = []
	for id: String in d.need:
		need.append(Lang.t("%s %d, есть %d") % [Lang.low(Items.title(id)), int(d.need[id]), _s.count(id)])
	_box.add_child(Kit.wrap(d.bad if d.bad != "" else Lang.t("Леса уже стоят до самого верха") if (d.parts as Array).is_empty() else Lang.t("%s. Нужно: %s. Чего нет - добудут сами, после разборки всё вернётся в запас.") % [d.why, ", ".join(need)], 16, Color(Kit.IV, 0.85)))
	var pick := func(name: String, key: String, v: Variant) -> Array:
		return [name, func() -> void:
			_many[key] = v
			_show(), o[key] == v]
	_rows(Lang.t("С какого борта"), [pick.call(Lang.t("С обоих"), "sides", 0), pick.call(Lang.t("С левого"), "sides", 1), pick.call(Lang.t("С правого"), "sides", 2)])
	var also := []
	for q: Array in [[Lang.t("Вокруг носа"), "bow"], [Lang.t("Вокруг кормы"), "stern"]]:
		also.append([q[0], func() -> void:
			_many[q[1]] = not o[q[1]]
			_show(), o[q[1]]])
	_rows(Lang.t("Обойти"), also)
	_rows(Lang.t("Сколько ярусов"), [pick.call(Lang.t("До верха"), "tiers", 0), pick.call("1", "tiers", 1), pick.call("2", "tiers", 2), pick.call("3", "tiers", 3)], 4)
	_rows("", [[Lang.t("Поставить леса"), func() -> void: _lay(Scaffold.lay(_s, o), "scaffold"), true]])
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
	if _s.court.mutiny.balk(job) != "":
		_say(_s.court.mutiny.balk(job), "bad")
		return
	if job == "follow" and Enlist.at_sea():
		_say(Lang.t("Ты на чужом судне. Люди ждут на берегу"), "bad")
		return
	_s.afloat = false if job != "follow" else _s.afloat
	if _s.afloat:
		_s.land_boats()
	_s.order({}, job, true)
	_say("%s: %s" % [_s.word() if _s.only.is_empty() else _names(_s.only), Squad.JOBS[job]])


func _cmd(what: String) -> void:
	var r := _s.command(what)
	_say(r, "bad" if ["Нужен", "Тюк ещё", "Судн", "Берег", "Чинить нечего", "Осадка", "Здесь глубоко", "Ниже воды чинят", "Сначала", "Стапел", "Рук", "Шлюпок", "К стапелю", "Не время", "Земля", "Приказывать", "К трапу", "На ходу", "Трап спускают", "Борт низкий", "Шлюпбалок", "К талям", "Пустой шлюпки", "Все шлюпки", "Снимать нечего", "Нести нечего", "Снятые"].any(func(w: String) -> bool: return Lang.like(r, w)) else "ok")


func _lay(bad: String, job: String) -> void:
	if bad == "":
		bad = _s.court.mutiny.balk(job)
	if bad != "":
		_say(bad, "bad")
		return
	_s.order({}, job, true)
	_say("%s: %s" % [_s.word(), Squad.JOBS[job]])


func _fire() -> void:
	for m: Dictionary in _s.mates:
		var q := _s.person(m)
		if q and m.role == "gun" and is_instance_valid((q.brain as Mate).ship):
			(q.brain as Mate).fire_all()
			_volley((q.brain as Mate).last)
			return
	_say(Lang.t("Нет артиллериста"), "bad")


## Чем кончился приказ стрелять: сколько ударит, далеко ли цель, а не достали - куда довернуть судно.
func _volley(r: Dictionary, squad := false) -> void:
	if r.has("no"):
		_say(r.no, "bad")
		return
	var n := int(r.get("n", 0))
	var k := int(r.get("wait", 0))
	var ours := int(r.get("ours", 0))
	if n + k == 0:
		if ours > 0:
			_say(Lang.t("На линии огня своё судно: разведи эскадру"), "bad")
		elif r.is_empty() or int(r.get("off", 0)) == 0:
			_say(Lang.t("С этого борта заряженных пушек нет"), "bad")
		else:
			_say((Lang.t("Люк не пускает: доверни судно влево градусов на %d") if float(r.turn) > 0.0 else Lang.t("Люк не пускает: доверни судно вправо градусов на %d")) % maxi(1, ceili(rad_to_deg(absf(r.turn)))), "bad")
		return
	var out := (Lang.t("Залп эскадры: %d") if squad else Lang.t("Залп: %d")) % n if n > 0 else ""
	if k > 0:
		out = Lang.t("%s. Ещё %d ударят, как только выкатят") % [out, k] if n > 0 else Lang.t("Открыть люки, пушки к борту! Заряженных: %d, ударят, как только выкатят") % k
	if r.short:
		out += Lang.t(". До цели %d м, не долетит: подойди ближе") % roundi(r.far)
	if ours > 0:
		out += Lang.t(". Молчат, на линии огня свои: %d") % ours
	_say(out, "ok")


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
				_s.court.drew(id, k)
	_say(Lang.t("Забрал, сколько поместилось"))


func _give() -> void:
	var b := G.player.bag
	for i in range(Bag.BELT, Bag.SIZE):
		var q := b.slots[i]
		if not q.is_empty() and Items.get_def(q.id).c in ["raw", "food", "build"] and not q.has("l") and not Cargo.is_cargo(q.id):
			_s.add(q.id, int(q.n))
			_s.court.drew(q.id, -int(q.n))
			b.slots[i] = {}
	b.touch()
	_say(Lang.t("Сырьё и еда из рюкзака теперь в запасе"))


func _say(text: String, kind := "ok", stay := false) -> void:
	G.say(text, kind)
	if stay:
		_show()
	else:
		G.hud.close()
