class_name PlunderPage
## Жалованье, доля и согласие на разбой на экране отряда. Строки и кнопки ставит сам экран, здесь - что на них написано.

static var _less := 0  # просили срезать до стольких, ждём подтверждения
static var _force := false  # просили погнать и несогласных


## Вкладка «Люди»: ставка ступенями, во что она обойдётся и надолго ли хватит казны.
static func pay(u: SquadScreen) -> void:
	var s := u._s
	var w := s.wages
	if s.host != null or s.loan != "" or w.due < 0.0:
		return
	u._box.add_child(Kit.wrap(w.note(), 16, Kit.BAD if w.owe > 0 else Color(Kit.IV, 0.9)))
	var list := []
	for n in Wages.STEPS:
		var sure := _less == n and n < w.pay
		list.append([Lang.t("Срезать до %d?") % n if sure else Lang.t("%d, обычное") % n if n == Wages.PAY else str(n), _set_pay.bind(u, n), n == w.pay or sure])
	u._rows(Lang.t("Сколько платить в неделю каждому"), list, 4)
	u._box.add_child(Kit.wrap(Lang.t("На всех в неделю: %d. %s") % [_all(), w.lasts()], 15, Color(Kit.IV, 0.85)))
	u._hint(Lang.t("Ставка одна на всех твоих людей. За щедрую они веселее, а с нею и на разбой согласных больше. Срезать можно, но это запомнят"))
	share(u)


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
	var text := p.lines(got)
	u._box.add_child(Kit.label(text[0], 17, Kit.GREEN if got.go.size() >= got.stay.size() else Kit.BAD, true))
	for i in range(1, text.size()):
		u._box.add_child(Kit.wrap(text[i], 16, Color(Kit.IV, 0.9)))
	if not got.stay.is_empty() and War.stance(G.folk.elder.village(), v) != "foe":
		var more := p.forecast(list, v, kind)
		if more != "":
			u._hint(Lang.t("Прибавишь жалованья - согласных станет больше. %s") % more)
	return got.go.size()


## Страница «Чужая деревня»: спросить людей и послать согласных, а то и всех.
static func raid(u: SquadScreen, v: Dictionary) -> void:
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
	if not foe and n < all.size():
		force(u)
	# На кнопке - сколько пойдёт: чужие суда рубить решаются охотнее, чем грабить дома.
	var boats := Lang.t("Ломать суда")
	var raid_ := Lang.t("Набег")
	if not foe and not _force:
		boats += " (%d)" % u._s.plunder.poll(all, v, "boats").go.size()
		raid_ += " (%d)" % n
	u._rows("", [[boats, send.bind("boats")], [raid_, send.bind("raid")]], 2)


## Идут только согласные или гонят всех.
static func force(u: SquadScreen) -> void:
	u._rows("", [[Lang.t("Только согласные"), func() -> void:
		_force = false
		u._show(), not _force], [Lang.t("Погнать всех силой"), func() -> void:
		_force = true
		u._show(), _force]], 2)
	if _force:
		u._box.add_child(Kit.wrap(Lang.t("Силой пойдут, но дух упадёт, а кто-то после этого уйдёт совсем"), 15, Kit.BAD))
