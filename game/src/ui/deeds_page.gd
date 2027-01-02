class_name DeedsPage
extends VBoxContainer
## Вкладка «Дела» на экране отряда: очередь приказов сверху вниз по важности, см. Agenda. У каждого - сколько сделано, кто занят и чего
## ждут. Касание раскрывает дело: подвинуть, отменить, послать людей, а большое - и по частям. Люди работают, пока страница открыта:
## раз в секунду она сверяется и перерисовывается, если что-то изменилось.

const PALE := Color(0.98, 0.96, 0.90, 0.80)
const FEW := 7  # столько частей видно сразу, остальные - по кнопке

static var _open := 0  # какое дело раскрыто
static var _part := ""  # и какой его этап
static var _send := false  # выбирают, кого послать
static var _whole := false  # показать все части

var s: Squad
var a: Agenda
var show_: Callable  # перерисовать экран целиком: люди слева тоже сменили занятие
var _sure := false  # просили отменить, ждём подтверждения
var _sign := 0
var _t := 1.0


func _init(of: Squad, redraw: Callable) -> void:
	s = of
	a = of.agenda
	show_ = redraw
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)


func _ready() -> void:
	_fill()


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return  # палец на кнопке: из-под него её не убирают
	_t = 1.0
	if _stamp() != _sign:
		_fill()


func _stamp() -> int:
	var all := [a.ver, a.idle(s.mates).size()]
	for e: Dictionary in a.list:
		all.append([e.id, a.progress(e).get("text", ""), a.why(e), Agenda.names(a.men(e))])
		if int(e.id) == _open:
			all.append(a.parts(e).map(func(p: Dictionary) -> Array: return [p.key, p.text, p.wait, Agenda.names(p.men)]))
	return hash(all)


func _fill() -> void:
	a.sync()
	_sign = _stamp()
	Kit.clear(self)
	var rest := a.idle(s.mates if s.only.is_empty() else s.only)
	if a.list.is_empty():
		add_child(Kit.wrap(Lang.t("Дел нет. Прикажи что-нибудь на соседних вкладках. Новый приказ встанет первым, а прежний не пропадёт: к нему вернутся сами."), 17))
		return
	if not rest.is_empty():
		_row([[Lang.t("За работу: %d") % rest.size(), func() -> void:
			a.resume(rest)
			_turn(), true]])
		add_child(Kit.wrap(Lang.t("Идут за тобой, стоят или заняты своим: %s. Очередь их не трогает, пока не скажешь.") % Agenda.names(rest), 15, PALE))
	add_child(Kit.wrap(Lang.t("Делают сверху вниз. Коснись дела, чтобы раскрыть."), 15, PALE))
	for i in a.list.size():
		_card(a.list[i], i)


func _turn() -> void:
	_sure = false
	show_.call()


# --- дело


func _card(e: Dictionary, i: int) -> void:
	var on := int(e.id) == _open
	var b := _wide("%d. %s" % [i + 1, a.title(e)], func() -> void:
		_open = 0 if on else int(e.id)
		_part = ""
		_send = false
		_whole = false
		_turn(), on, 17)
	b.set_meta("name", a.title(e))
	add_child(b)
	_bar(a.progress(e))
	var who := a.men(e)
	var why := a.why(e)
	if not who.is_empty():
		_note(Lang.t("Заняты: %s") % _with(who))
	elif why == "":
		_note(Lang.t("Сейчас никого"))
	if why != "":
		_note(Lang.up(why), Kit.BAD)
	if e.job == "ship" and s.yard.asks():
		# Отказались от лесов, а дальше без них никак: два ответа сразу, не раскрывая дела.
		_note(s.yard.ask_text(), Kit.BAD)
		_row([[Lang.t("Продолжить с лесами"), func() -> void:
			G.say(s.yard.with_woods(), "ok")
			_turn(), true], [Lang.t("Отменить стройку"), func() -> void:
			G.say(s.yard.quit(), "ok")
			_turn()]], 2)
	if on:
		_acts(e)
		_parts(e)
	add_child(HSeparator.new())


## Имена, а помощники - при тех, кому помогают.
func _with(who: Array) -> String:
	var held := who.filter(func(m: Dictionary) -> bool: return m.has("aid"))
	return Agenda.names(who, 5) + (". " + ", ".join(held.slice(0, 3).map(func(m: Dictionary) -> String: return "%s %s" % [Agenda.short(m), Aide.word(a, m)])) if not held.is_empty() else "")


func _acts(e: Dictionary) -> void:
	var drop := func() -> void:
		if not _sure:
			_sure = true
			_fill()
			return
		var bad := a.cancel(e)
		if bad != "":
			G.say(bad, "bad")
		_turn()
	if e.job in Agenda.FIXED:
		_row([[Lang.t("Точно?") if _sure else Lang.t("Снять лагерь") if e.job == "camp" else Lang.t("Позвать назад"), drop, _sure]])
		return
	var at := a.list.find(e)
	var top := a._top()
	var go := func(d: int) -> Callable: return func() -> void:
		a.shift(e, d)
		_turn()
	_row([[Lang.t("Первым"), func() -> void:
		a.first(e)
		_turn(), false, at == top and not e.get("hold", false)], [Lang.t("Выше"), go.call(-1), false, at == top], [Lang.t("Ниже"), go.call(1), false, at == a.list.size() - 1]])
	var held: bool = e.get("hold", false)
	var list := [[Lang.t("Кого послать"), func() -> void:
		_send = not _send
		_part = ""
		_turn(), _send and _part == ""], [Lang.t("Вернуть к делу") if held else Lang.t("Отложить"), func() -> void:
		a.hold(e, not held)
		_turn(), held]]
	if e.job != "house":
		list.append([Lang.t("Точно отменить?") if _sure else Lang.t("Отменить"), drop, _sure])
	_row(list)
	if _send and _part == "":
		_men(e)


## Кого послать: касание закрепляет человека за делом, второе - отпускает.
func _men(e: Dictionary, stage := "") -> void:
	_note(Lang.t("Отмеченных с этого не снимут, пока не закончат. Остальных раздаёт сам отряд."))
	_row(s.mates.map(func(m: Dictionary) -> Array: return [Agenda.short(m), func() -> void:
		a.send(m, e, stage)
		_turn(), int(m.get("pin", 0)) == int(e.id) and str(m.get("stage", "")) == stage]), 4)
	if stage == "" and not a.pinned(e).is_empty():
		_row([[Lang.t("Только они, остальных не звать"), func() -> void:
			if e.get("only", false):
				e.erase("only")
			else:
				e.only = true
			a.rouse()
			_turn(), e.get("only", false)]], 1)


# --- части


func _parts(e: Dictionary) -> void:
	var all := a.parts(e)
	if all.is_empty():
		return
	add_child(Kit.label(Lang.t("По частям"), 16, PALE, true))
	var n := 0
	for p: Dictionary in all:
		n += 1
		if n > FEW and not _whole and p.key != _part:
			continue
		_piece(e, p)
	if all.size() > FEW:
		_row([[Lang.t("Свернуть") if _whole else Lang.t("Ещё частей: %d") % (all.size() - FEW), func() -> void:
			_whole = not _whole
			_turn()]], 1)
	if e.job == "ship":
		_row([[Lang.t("Размеры и чертёж судна..."), func() -> void: G.hud.open("ship", s)]], 1)


func _piece(e: Dictionary, p: Dictionary) -> void:
	var key := str(p.key)
	var on: bool = key != "" and key == _part
	var text := str(p.name) + (": " + str(p.text) if str(p.text) != "" else "")
	if key == "":
		_note("%s%s" % [text, ". " + _with(p.men) if not (p.men as Array).is_empty() else ""])
		return
	var b := _wide(text, func() -> void:
		_part = "" if on else key
		_send = false
		_turn(), on, 15)
	b.set_meta("name", p.name)
	add_child(b)
	var fixed := a.pinned(e, key)
	var said: Array[String] = []
	if not (p.men as Array).is_empty():
		said.append(Lang.t("Заняты: %s") % _with(p.men))
	if not fixed.is_empty():
		said.append(Lang.t("Посланы: %s") % Agenda.names(fixed, 5))
	if str(p.wait) != "":
		said.append(Lang.up(str(p.wait)))
	if not said.is_empty():
		_note(". ".join(said), Kit.BAD if str(p.wait) != "" else PALE)
	if not on:
		return
	var y := s.yard
	var at := y.line.find(key)
	var go := func(fn: Callable) -> Callable: return func() -> void:
		fn.call()
		_turn()
	var list := [[Lang.t("Этап выше"), go.call(y.shift.bind(key, -1)), false, at <= 0], [Lang.t("Этап ниже"), go.call(y.shift.bind(key, 1)), false, at == y.line.size() - 1]]
	if not key in ["keel", "ribs", "launch"]:
		list.append([Lang.t("Пропустить"), go.call(y.skip.bind(key))])
	else:
		list.append([Lang.t("Не делать"), go.call(y.cancel.bind(key))])
	_row(list)
	_men(e, key)


# --- кирпичики


func _note(text: String, c := PALE) -> void:
	add_child(Kit.wrap(text, 15, c))


func _bar(p: Dictionary) -> void:
	if p.is_empty():
		return
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	if float(p.all) > 0.0:
		var bar := Control.new()
		var k := clampf(float(p.done) / float(p.all), 0.0, 1.0)
		bar.custom_minimum_size = Vector2(120, 14)
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		bar.draw.connect(func() -> void: Kit.gauge(bar, Rect2(Vector2.ZERO, bar.size), k, Kit.GREEN))
		h.add_child(bar)
	h.add_child(Kit.label(p.text, 16, Kit.IV, true))
	h.add_child(Kit.spacer(2.0))  # не под полосой прокрутки
	add_child(h)


## Кнопка во всю ширину, длинное название переносится.
func _wide(text: String, fn: Callable, on: bool, size: int) -> Button:
	var b := Kit.button(text, fn, on)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(120, 50)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", size)
	b.mouse_filter = MOUSE_FILTER_PASS
	return b


## Ряд кнопок: [[надпись, что сделать, выбрана ли, нельзя ли]].
func _row(list: Array, per := 3) -> void:
	var h: HBoxContainer = null
	for i in list.size():
		if i % per == 0:
			h = HBoxContainer.new()
			h.add_theme_constant_override("separation", 8)
			add_child(h)
		var q: Array = list[i]
		var b := Kit.button(q[0], q[1], q.size() > 2 and q[2])
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(60, 50)
		b.add_theme_font_size_override("font_size", 16)
		b.disabled = q.size() > 3 and q[3]
		b.mouse_filter = MOUSE_FILTER_PASS
		h.add_child(b)
