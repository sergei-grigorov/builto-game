class_name CourtScreen
extends Control
## Что делать с провинившимся: взять под стражу, посмотреть мешок, посадить на губу, высадить, сдать в острог или отпустить. Открывается
## сразу, когда поймал сам, на суде у старшего, из разговора и с экрана отряда.

var s: Squad
var m: Dictionary
var _caught := false
var _mode := ""  # demand - требование выборного, riot - переговоры с бунтовщиками
var _text: VBoxContainer
var _acts: VBoxContainer


## arg: {s - отряд, m - человек, caught - только что поймал}.
func setup(arg: Dictionary) -> void:
	s = arg.s
	_mode = "demand" if arg.has("demand") else "riot" if arg.has("riot") else ""
	var w := s.court.mutiny
	m = arg.get("m", s.court.mate(w.ask.get("who", "") if _mode == "demand" else w.riot.get("lead", "")))
	_caught = arg.get("caught", false)


func _ready() -> void:
	var p := PanelContainer.new()
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = 50
	p.offset_right = 760
	p.offset_top = -330
	p.offset_bottom = 330
	p.grow_vertical = GROW_DIRECTION_BOTH
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var l := Kit.label(m.get("name", Lang.t("Команда")), 26, Kit.IV, true)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(l)
	var b := Kit.button(Lang.t("Закрыть"), G.hud.close)
	b.custom_minimum_size = Vector2(130, 46)
	h.add_child(b)
	_text = VBoxContainer.new()
	_text.add_theme_constant_override("separation", 4)
	v.add_child(_text)
	var sc := Kit.scroll()
	v.add_child(sc)
	_acts = VBoxContainer.new()
	_acts.size_flags_horizontal = SIZE_EXPAND_FILL
	_acts.add_theme_constant_override("separation", 8)
	sc.add_child(_acts)
	_show()


func _line(t: String, tone := Color(Kit.IV, 0.9)) -> void:
	_text.add_child(Kit.wrap(t, 17, tone))


func _show() -> void:
	Kit.clear(_text)
	Kit.clear(_acts)
	if G.folk.fleet.holder(m) == null or _mode == "demand" and s.court.mutiny.ask.is_empty() or _mode == "riot" and s.court.mutiny.riot.is_empty():
		G.hud.close.call_deferred()
		return
	if _mode != "":
		_answer()
		return
	if m.has("held"):
		_judge()
	else:
		_case()


## Что ответить выборному или бунтовщикам: выполнить, отказать, а на палубе - драться или сдаться.
func _answer() -> void:
	var w := s.court.mutiny
	var loud := _mode == "riot"
	var what: String = w.riot.ask if loud else w.ask.what
	_line((Lang.t("Бунтовщиков: %d, за тебя: %d") % [w.rebels().size(), s.mates.filter(func(o: Dictionary) -> bool: return not w.rebel(o) and not o.has("held")).size()]) if loud else Lang.t("Он говорит за всех: %s") % w.want(), Kit.BAD)
	_line(Lang.t("Дух людей: %s. %s") % [Court.mood_word(Regard.spirit(s)), ", ".join(s.court.reasons().slice(0, 3))])
	if not loud:
		_line(Lang.t("Срок: %s. Не выполнишь - будет бунт") % Court.days_left({"until": w.ask.due}))
	var n := s.mates.size()
	var coins := G.player.bag.count("coin") + s.count("coin")
	var done := func(kind: String) -> void:
		var bad := ""
		if loud:
			bad = w.settle(kind)
		elif kind == "share":
			bad = "" if w.pay() else Lang.t("Нужно %d монет: по %d каждому") % [Mutiny.PAY * n, Mutiny.PAY]
			if bad == "" and w.ask.what != "share":
				s.court.feel(Lang.t("поделился добром"), 0.25, 4.0)
				w.ask.due = float(w.ask.due) + 1.0
		elif kind == "feed":
			w.feed()
			bad = "" if w._meals() >= n * 2 else Lang.t("Еды мало: нужно %d порций") % (n * 2)
		if bad != "":
			G.say(bad, "bad")
			return
		G.hud.close()
	if what == "punish":
		var t := s.court.mate(w.riot.get("thief", "") if loud else w.ask.thief)
		if not t.is_empty():
			_choice(Lang.t("Наказать: %s") % t.name, Lang.t("Возьмут под стражу, и люди успокоятся. Дальше решишь: губа, высадка или острог"), func() -> void:
				if loud:
					w.settle("punish")
				else:
					for q: Dictionary in s.court.cases:
						if q.who == Court.key(t):
							q.shut = false
							q.told = true
					var bad := s.court.arrest(t)
					if bad != "":
						G.say(bad, "bad")
						return
				G.hud.close(), true)
	if what == "feed" or loud:
		_choice(Lang.t("Накормить людей"), Lang.t("Нужно порций: %d, в запасе и трюме %d. Не хватит - возьмут из твоего рюкзака") % [n * 2, w._meals()], done.bind("feed"), what == "feed")
	if what == "cap" and not loud:
		_choice(Lang.t("Пусть выберут другого"), Lang.t("Прежний станет простым матросом, если не упрётся"), func() -> void:
			Court.vote(s)
			G.hud.close(), true)
	if what == "stock" and not loud:
		_choice(Lang.t("Вернуть, что взял"), Lang.t("Откроется общий запас: положи туда еду и вещи"), func() -> void:
			G.hud.close()
			G.hud.open("chest", Keep.Pool.new(s, "", G.player.global_position)), true)
	if what == "shore" and not loud:
		_line(Lang.t("Подойди к берегу и прикажи «Все на берег»"))
	_choice(Lang.t("Раздать по %d монеты") % Mutiny.PAY, Lang.t("Нужно %d, у вас вместе %d") % [Mutiny.PAY * n, coins], done.bind("share"), what == "share", coins < Mutiny.PAY * n)
	if loud:
		_choice(Lang.t("Драться"), Lang.t("Верные встанут рядом. Кто получит своё, сдастся"), func() -> void:
			w.fight()
			G.hud.close())
		_choice(Lang.t("Сдаться"), Lang.t("Запрут в трюме, судить будет новый капитан: губа, а потом высадят. Можно сбежать"), func() -> void:
			w.give_up()
			G.hud.close())
	else:
		_choice(Lang.t("Я подумаю"), Lang.t("Срок идёт. Ответить можно с экрана отряда"), G.hud.close)
		_choice(Lang.t("Отказать"), Lang.t("Срок станет коротким, и люди разозлятся сильнее"), func() -> void:
			w.refuse()
			G.hud.close())


## Ещё на свободе: что о нём известно и что с ним делать.
func _case() -> void:
	var c := s.court
	var q := c.case_of(m)
	var sure := not c.case_of(m, true).is_empty()
	var why := str(c.urge(m)[1])
	if q.is_empty():
		_line(Lang.t("За ним ничего не числится. Возьмёшь без вины - остальные обидятся, как если бы ты выгнал его зря."), Kit.BAD)
	elif sure:
		_line("%s, %s" % [Lang.up(Court.KINDS[q.k].n), Convoy.ago(float(q.t))] + (": " + Court.list_of(q.got) if not (q.got as Dictionary).is_empty() else ""), Kit.BAD)
		_line(Lang.t("Видел: %s") % q.by)
	else:
		_line(Lang.t("Из запаса пропало: %s, %s") % [Court.list_of(q.got), Convoy.ago(float(q.t))], Kit.BAD)
		_line(Lang.t("Он вертелся рядом, но никто не видел, кто взял"))
	if why != "" and sure:
		_line(Lang.t("Отчего: %s") % why)
	var bad := c.refuse(m)
	var name: String = {"hold": Lang.t("Запереть в трюме"), "mast": Lang.t("Привязать к мачте"), "rope": Lang.t("Связать")}[c.how(m)]
	var about: String = {"hold": Lang.t("Двое отведут вниз и закроют решётку, у входа встанет караульный"), "mast": Lang.t("Трюма на судне нет. Двое отведут, рядом встанет караульный"), "rope": Lang.t("Двое свяжут руки. Сядет у огня под присмотром, в дороге пойдёт на верёвке")}[c.how(m)]
	_choice(name, bad if bad != "" else about, func() -> void:
		var no := c.arrest(m)
		if no != "":
			G.say(no, "bad")
			return
		G.hud.close(), sure or _caught, bad != "")
	if not q.is_empty() and not sure:
		_choice(Lang.t("Показать, что в мешке"), Lang.t("Найдётся чужое - вина доказана. Не найдётся - немного обидится"), func() -> void:
			c.search(m)
			_show())
	if sure:
		_choice(Lang.t("Отпустить"), _mercy(q), func() -> void:
			c.pardon(m)
			c.deed = {}
			G.hud.close())


## Под стражей: чем это кончится. Пока сидит, решение можно менять.
func _judge() -> void:
	var c := s.court
	var h: Dictionary = m.held
	_line(Lang.up(Court.word(m)))
	if h.just:
		_line("%s, %s" % [Lang.up(Court.KINDS[h.k].n), Convoy.ago(float(h.when))] + (Lang.t(". Нашли при нём: %s") % h.found if h.found != "" else ""), Kit.BAD)
		if h.saw != "":
			_line(Lang.t("Видел: %s") % h.saw)
	else:
		_line(Lang.t("Вины за ним не нашли. Остальные обижены, и чем дольше он сидит, тем хуже"), Kit.BAD)
	if h.step == "trial":
		_line("%s: %s" % [m.name, Convoy.excuse(m)])
	if h.step in ["boat", "march", "part"]:
		_line(Lang.t("Он уже в дороге: менять решение поздно"))
		return
	var sea: bool = h.how != "rope"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_acts.add_child(Kit.wrap(Lang.t("Губа: отсидит и вернётся к делу. Чем дольше, тем вернее исправится"), 16, Color(Kit.IV, 0.85)))
	_acts.add_child(row)
	for n in [1, 2, 3]:
		var b := Kit.button(G.plural(n, Lang.t("%d день"), Lang.t("%d дня"), Lang.t("%d дней")) % n, func() -> void: _decide("sit", n), h.what == "sit" and int(h.days) == n)
		b.custom_minimum_size = Vector2(60, 56)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(b)
	if h.just:
		var n := c.cost(h.k, int(h.no))
		_choice(Lang.t("Возместить: %d %s") % [n, G.plural(n, Lang.t("монета"), Lang.t("монеты"), Lang.t("монет"))], Lang.t("Выпустят сразу, а отдавать будет из своей доли понемногу. Сломал - сам починит"), func() -> void: _decide("repay"))
	var harsh: bool = h.just and not Court.KINDS[h.k].heavy and int(m.get("strikes", 0)) < 3
	var tail := Lang.t(". За такую мелочь спасибо не скажут") if harsh else ""
	_choice(Lang.t("Высадить, как будет земля") if sea else Lang.t("Прогнать"), (Lang.t("Конвой отвезёт на шлюпке к первому берегу, и он уйдёт из отряда") if sea else Lang.t("Развяжут, и пусть идёт. В отряд не вернётся")) + tail, func() -> void: _decide("cast"), h.what == "cast")
	var v := Court.gaol(c.at(m), 1e9)
	var far := G.flat(G.vec(v.prison[0])).distance_to(G.flat(c.at(m))) if not v.is_empty() else 0.0
	_choice(Lang.t("Сдать в острог") if v.is_empty() else Lang.t("Сдать в острог: %s") % v.name, Lang.t("Острога в знакомых деревнях нет: нужен город или деревня побольше") if v.is_empty() else (Lang.t("Острог рядом: двое отведут к страже") if far < Convoy.GATE else Lang.t("До острога %d м. Посидит под стражей, пока не подойдём") % int(far)) + tail, func() -> void: _decide("jail"), h.what == "jail", v.is_empty())
	_choice(Lang.t("Отпустить"), _mercy({"k": h.k}) if h.just else Lang.t("Зря взяли: отпустить лучше сразу"), func() -> void: _decide("free"))


func _mercy(q: Dictionary) -> String:
	var n := s.court._soft()
	var t := Lang.t("Остальные будут недовольны: он брал общее") if Court.KINDS[q.k].all else Lang.t("Остальные поворчат")
	return t + ("" if n == 0 else Lang.t(". За последние дни это уже %d-й раз") % (n + 1))


func _decide(what: String, days := 1) -> void:
	var bad := s.court.sentence(m, what, days)
	if bad != "":
		G.say(bad, "bad")
		return
	G.hud.close()


## Крупная кнопка в две строки: что сделать и чем кончится.
func _choice(what: String, about: String, fn: Callable, main := false, off := false) -> void:
	var b := Kit.button("", fn, main)
	b.disabled = off
	b.mouse_filter = MOUSE_FILTER_PASS
	var g := MarginContainer.new()
	g.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for e: String in ["left", "right"]:
		g.add_theme_constant_override("margin_" + e, 18)
	for e: String in ["top", "bottom"]:
		g.add_theme_constant_override("margin_" + e, 8)
	b.add_child(g)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	g.add_child(v)
	var t := Kit.wrap(what, 18, Kit.BROWN)
	t.add_theme_font_override("font", Kit.font(true))
	v.add_child(t)
	v.add_child(Kit.wrap(about, 15, Color(Kit.BROWN, 0.85)))
	for n: Node in [g, v] + v.get_children():
		(n as Control).mouse_filter = MOUSE_FILTER_IGNORE
	var fit := func() -> void: b.custom_minimum_size.y = maxf(64.0, g.get_combined_minimum_size().y)
	g.minimum_size_changed.connect(fit)
	fit.call()
	_acts.add_child(b)
