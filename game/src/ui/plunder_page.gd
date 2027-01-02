class_name PlunderPage
## Жалованье, доля и согласие на разбой на экране отряда. Строки и кнопки ставит сам экран, здесь - что на них написано.

static var _less := 0  # просили срезать до стольких, ждём подтверждения
static var _force := false  # просили погнать и несогласных
static var _of := 0  # на каком экране просили: закрыл - забыто


## Просьбы прошлого экрана здесь не действуют.
static func _fresh(u: SquadScreen) -> void:
	if _of != u.get_instance_id():
		_of = u.get_instance_id()
		_less = 0
		_force = false


## Вкладка «Люди»: ставка ступенями, во что она обойдётся и надолго ли хватит казны.
static func pay(u: SquadScreen) -> void:
	_fresh(u)
	var s := u._s
	var w := s.wages
	if s.host != null or s.loan != "" or w.due < 0.0:
		return
	share(u)  # люди ждут: это сверху
	u._box.add_child(Kit.wrap(w.note(), 16, Kit.BAD if w.owe > 0 else Color(Kit.IV, 0.9)))
	var list := []
	for n in Wages.STEPS:
		var sure := _less == n and n < w.pay
		list.append([Lang.t("Срезать до %d?") % n if sure else Lang.t("%d, обычное") % n if n == Wages.PAY else str(n), _set_pay.bind(u, n), n == w.pay or sure])
	u._rows(Lang.t("Сколько платить в неделю каждому"), list, 4)
	u._box.add_child(Kit.wrap(Lang.t("На всех в неделю: %d. %s") % [_all(), w.lasts()], 15, Color(Kit.IV, 0.85)))
	u._hint(Lang.t("Ставка одна на всех твоих людей. За щедрую они веселее, а с нею и на разбой согласных больше. Срезать можно, но это запомнят"))


## Сколько уходит в неделю на всех своих: и на суше, и на судах.
static func _all() -> int:
	var n := 0
	for o: Squad in Wages._own():
		n += o.wages.bill()
	return n


static func _set_pay(u: SquadScreen, n: int) -> void:
	if n < u._s.wages.pay and _less != n and G.sky.time - float(u._s.wages._oops.get("t", -9.0)) > Wages.OOPS:
		_less = n
		u._show()
		return
	_less = 0
	var up := n > u._s.wages.pay
	var said := Wages.set_pay(n)
	if said != "":
		u._say("%s: %s" % [u._s.word(), said], "ok" if up else "", true)


## Ждут долю с прошлого дела: раздать монетами или едой.
static func share(u: SquadScreen) -> void:
	var p := u._s.plunder
	if p.owed() <= 0:
		return
	var give := func(food: bool) -> void:
		var bad := p.pay_share(food)
		u._say(bad if bad != "" else Lang.t("Спасибо! По чести поделил"), "bad" if bad != "" else "ok", true)
	u._rows(Lang.t("Ждут долю: %d чел. по %d монет, всего %d") % [p.waiting().size(), int(p.share.n), p.owed()], [[Lang.t("Раздать монетами"), give.bind(false), true], [Lang.t("Раздать едой"), give.bind(true)]], 2)


## Кто пойдёт на такое дело и что говорят остальные. Возвращает, сколько согласны.
static func consent(u: SquadScreen, list: Array, v: Dictionary, kind: String) -> int:
	var p := u._s.plunder
	var got := p.poll(list, v, kind)
	if list.is_empty():
		u._box.add_child(Kit.wrap(Lang.t("Рядом никого из людей нет: сперва позови их к себе"), 16, Kit.BAD))
		return 0
	var text := p.lines(got, 2)
	u._box.add_child(Kit.label(text[0], 17, Kit.GREEN if got.go.size() >= got.stay.size() else Kit.BAD, true))
	for i in range(1, text.size()):
		u._box.add_child(Kit.wrap(text[i], 16, Color(Kit.IV, 0.9)))
	return got.go.size()


## Под кнопками приказа: сколько добавит прибавка, и можно ли погнать остальных.
static func others(u: SquadScreen, list: Array, v: Dictionary, kind: String) -> void:
	var more := u._s.plunder.forecast(list, v, kind)
	if more != "":
		u._hint(Lang.t("Прибавишь жалованья - согласных станет больше. %s") % more)
	force(u)


## Страница «Чужая деревня»: спросить людей и послать согласных, а то и всех.
static func raid(u: SquadScreen, v: Dictionary) -> void:
	_fresh(u)
	var f := u._s.foray
	var list: Array = u._s.only if not u._s.only.is_empty() else u._s.mates
	var all := f.asked(list)
	var n := consent(u, all, v, "raid")
	var foe := War.stance(G.folk.elder.village(), v) == "foe"
	var send := func(kind: String) -> void:
		var r := f.order(kind, v, list, _force)
		_force = false
		u._page = "" if r[0] else u._page
		u._say(r[1], "ok" if r[0] else "bad")
	# На кнопке - сколько пойдёт: чужие суда рубить решаются охотнее, чем грабить дома.
	var boats := Lang.t("Ломать суда")
	var raid_ := Lang.t("Набег")
	if not foe and not _force:
		boats += " (%d)" % u._s.plunder.poll(all, v, "boats").go.size()
		raid_ += " (%d)" % n
	u._rows("", [[boats, send.bind("boats")], [raid_, send.bind("raid")]], 2)
	if not foe and n < all.size():
		others(u, all, v, "raid")


## Идут только согласные или гонят всех.
static func force(u: SquadScreen) -> void:
	u._rows("", [[Lang.t("Только согласные"), func() -> void:
		_force = false
		u._show(), not _force], [Lang.t("Погнать всех силой"), func() -> void:
		_force = true
		u._show(), _force]], 2)
	if _force:
		u._box.add_child(Kit.wrap(Lang.t("Силой пойдут, но дух упадёт, а кто-то после этого уйдёт совсем"), 15, Kit.BAD))


# --- море


static var aim: Vehicle = null  # какое судно выбрали


## Вкладка «Бой»: дверь на страницу пиратства.
static func door(u: SquadScreen) -> void:
	if u._s.host != null or u._s.loan != "":
		return
	u._rows(Lang.t("Разбой на море"), [[Lang.t("Напасть на чужое судно..."), func() -> void:
		u._page = "plunder"
		u._show(), u._s.plunder.prize.on()]], 1)
	share(u)


## Открыть страницу сразу с этим судном: из моря, глядя на него.
static func open(v: Vehicle) -> void:
	aim = v
	G.hud.open("squad")
	var u := G.hud.screen as SquadScreen
	if u:
		u._page = "plunder"
		u._show()


## Кого взять, кто на это согласен и что с судном, когда груз уже у нас.
static func sea(u: SquadScreen) -> void:
	_fresh(u)
	var p := u._s.plunder.prize
	if p.on():
		u._box.add_child(Kit.wrap(p.note(), 17))
		if p.step == "choose":
			var say := func(keep: bool) -> void:
				p.decide(keep)
				G.hud.close()
			u._rows("", [[Lang.t("Отпустить судно"), say.bind(false)], [Lang.t("Забрать судно себе"), say.bind(true)]], 2)
			u._hint(Lang.t("За отнятое судно спросят строже, чем за груз. Его людей в любом случае отпустят"))
		else:
			u._rows("", [[Lang.t("Отставить погоню") if p.step == "chase" else Lang.t("Отозвать людей"), func() -> void:
				p.recall()
				G.hud.close()]], 1)
		u._back()
		return
	var v := u._s.vessel
	var list := Prize.marks(v.global_position, v) if is_instance_valid(v) else []
	u._box.add_child(Kit.label(Lang.t("Напасть на чужое судно"), 18, Kit.IV, true))
	if list.is_empty():
		u._box.add_child(Kit.wrap(Lang.t("Чужих парусов не видно. Торговцев встречают в открытом море и у портов"), 17))
		u._back()
		return
	var i := 0
	for k in list.size():
		if is_instance_valid(aim) and list[k].v == aim:
			i = k
	u._rows("", range(mini(4, list.size())).map(func(n: int) -> Array: return [Lang.t("%s, %d м") % [list[n].name(), roundi(G.flat(list[n].v.global_position - v.global_position).length())], func() -> void:
		aim = list[n].v
		u._show(), n == i]), 2)
	var m: Prize.Mark = list[i]
	var foe := War.stance(G.folk.elder.village(), m.town) == "foe"
	u._box.add_child(Kit.wrap(Lang.t("Твоя деревня с ней воюет: дома за это не спросят") if foe else Lang.t("Это пиратство: ограбленные дойдут до порта и расскажут"), 16, Color(Kit.IV, 0.85) if foe else Kit.BAD))
	var all := p.asked()
	var n_ := consent(u, all, m.town, "sea")
	u._rows("", [[Lang.t("В погоню!"), func() -> void:
		var r := p.order(m, _force)
		_force = false
		u._page = "" if r[0] else u._page
		u._say(r[1], "ok" if r[0] else "bad"), true]], 1)
	u._hint(Lang.t("Догоним, дадим выстрел под нос и сцепимся бортами. Сдавшихся не тронем"))
	if not foe and n_ < all.size():
		others(u, all, m.town, "sea")
	u._back()
