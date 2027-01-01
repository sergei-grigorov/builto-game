class_name TalkScreen
extends Control
## Разговор с жителем: торговля, просьба, учёба, дорога.

var who: Person
var _v: Dictionary
var _text: Label
var _acts: VBoxContainer
var _side: PanelContainer
var _coins: Label
var _dared := false  # предупредили, что деревне без этого человека будет худо


func _ready() -> void:
	_v = who.village
	G.snd.say(who, "hi", -1.0)
	var p := PanelContainer.new()
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = 60
	p.offset_right = 520
	p.offset_top = -325
	p.offset_bottom = 325
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(Kit.label(who.pname, 26, Kit.IV, true))
	v.add_child(Kit.label("%s, %s" % [who.title().split(", ")[1], _v.name], 16, Color(Kit.IV, 0.7)))
	_text = Kit.wrap(_hello(), 18)
	_text.custom_minimum_size = Vector2(0, 84)
	v.add_child(_text)
	# Дел с жителем бывает много: не влезли - список листают, а край панели остаётся на экране.
	var sc := Kit.scroll()
	v.add_child(sc)
	_acts = VBoxContainer.new()
	_acts.size_flags_horizontal = SIZE_EXPAND_FILL
	_acts.add_theme_constant_override("separation", 8)
	_acts.child_entered_tree.connect(func(b: Node) -> void: (b as Control).mouse_filter = MOUSE_FILTER_PASS)
	sc.add_child(_acts)
	_coins = Kit.label("", 16, Kit.AC, true)
	v.add_child(_coins)
	_side = PanelContainer.new()
	_side.anchor_right = 1.0
	_side.anchor_top = 0.5
	_side.anchor_bottom = 0.5
	_side.offset_left = 536
	_side.offset_right = -60
	_side.offset_top = -325
	_side.offset_bottom = 325
	_side.visible = false
	add_child(_side)
	_menu()


func _hello() -> String:
	var r := int(_v.rep)
	var h := G.sky.hour()
	var t := Lang.t("Доброе утро") if h > 4 and h < 11 else Lang.t("Добрый день") if h < 18 else Lang.t("Добрый вечер")
	if _v.has("lord") and G.folk.villages.has(_v.lord) and G.rng.randf() < 0.5:
		return Lang.t("%s. Теперь мы платим дань деревне %s. Тяжело, но живём.") % [t, G.folk.villages[_v.lord].name]
	if G.folk.elder.lives(_v):
		if Larder.hungry(_v):
			return t + Lang.t(". Голодно нам, сосед. Надо что-то делать.")
		return t + (Lang.t("! Что прикажешь?") if G.folk.elder.me.head else [Lang.t(", сосед!"), Lang.t(", сосед! Как спалось на новом месте?"), Lang.t("! Заходи вечером к огню, посидим.")][(who.seed_v + G.sky.day()) % 3])
	var cold := G.folk.grudge.word(_v)
	if cold != "":
		return cold
	if _v.get("bitter", "") == "cast":
		return Lang.t("Ты вышвырнул наших за борт. Уходи, пока цел.")
	if _v.get("bitter", "") == "riot" and r < 25:
		return Lang.t("%s. Слыхали мы, как от тебя свои же взбунтовались. Не жди, что с тобой пойдут.") % t
	if _v.get("bitter", "") == "left" and r < 25:
		return Lang.t("Мы ждали тебя в лагере, а ты не пришёл. Говори, чего надо.") if (_v.get("folks", []) as Array).any(func(f: Dictionary) -> bool: return f.name == who.pname) else Lang.t("Слышали мы, как ты своих бросил. Чего надо?")
	if r < -20:
		return Lang.t("Тебе тут не рады. Говори быстро и уходи.")
	if _v.has("rumor") and G.sky.time - float(_v.rumor.t) < 6.0 and r < 30:
		return Lang.t("Слышали мы, что ты %s. Смотри, у нас без этого.") % Gossip.WHAT[_v.rumor.what]
	if Larder.hungry(_v):
		return t + Lang.t(". Голодно у нас: припасы кончились. Принесёшь еды - не забудем.")
	if G.sky.rain > 0.5:
		return t + Lang.t("! Ну и погода. Заходи под крышу, пока не промок.")
	if r > 40:
		return t + Lang.t(", друг! Без тебя мы бы столько не построили.")
	var a := [Lang.t("%s! Нечасто к нам заходят чужие.") % t, Lang.t("%s. Работы хватает, но поговорить можно.") % t, Lang.t("%s! Если есть чем торговать, показывай.") % t]
	if not (_v.queue as Array).is_empty():
		a.append(Lang.t("%s! Видишь, строимся. Скоро будет ещё просторнее.") % t)
	if G.sky.season() == 2:
		a.append(Lang.t("%s. Осень: запасаемся едой и дровами, и тебе советую.") % t)
	if G.sky.season() == 3:
		a.append(Lang.t("%s! Холодно. Без шубы далеко не уйдёшь.") % t)
	return a[(who.seed_v + G.sky.day()) % a.size()]


func _menu() -> void:
	Kit.clear(_acts)
	_coins.text = Lang.t("Монет у тебя: %d, у деревни: %d") % [G.player.bag.count("coin"), int(_v.coins)]
	var F := G.folk.grudge
	if F.plea(_v):
		_acts.add_child(Kit.button(Lang.t("Пожаловаться: меня ограбили"), func() -> void:
			_text.text = F.complain(_v)
			_menu(), true))
	if not F.owed(_v).is_empty():
		_acts.add_child(Kit.button(Lang.t("Вернуть отнятое"), func() -> void:
			_text.text = F.give_back(_v)
			_menu(), true))
	_own()
	if int(_v.rep) >= -20:
		if not F.shuns(_v):
			_acts.add_child(Kit.button(Lang.t("Торговать"), _trade, true))
			var ship := Freight.ship_at(_v) if not who.guest and not who.kid else null
			if ship:
				var c := G.folk.fleet.of(ship)
				_acts.add_child(Kit.button(Lang.t("Торговать с судна «%s»") % G.folk.fleet.title(c) if c else Lang.t("Торговать с судна"), func() -> void: G.hud.open("deal", [_v, ship])))
		var q := G.folk.quest_of(_v)
		_acts.add_child(Kit.button(Lang.t("Чем помочь?"), _quest.bind(q)))
	var id := G.player.acts.hand_id()
	var k := Folk.lesson(id)
	if k != "" and not _v.knows.has(k):
		_acts.add_child(Kit.button(Lang.t("Научить %s") % Folk.KNOW[k], func() -> void:
			G.folk.teach(_v, k)
			_text.text = Lang.t("Вот оно как! Спасибо, теперь и мы сумеем. Возьми на память.")
			G.player.bag.gain({"id": "coin", "n": 18})
			_menu()))
	if not who.kid and not who.guest and int(_v.rep) >= -20 and not G.folk.elder.is_chief(who):
		var k_ := Squad.chance(_v)
		var hope := Lang.t("пойдут охотно") if k_ > 0.6 else Lang.t("могут согласиться") if k_ > 0.3 else Lang.t("вряд ли пойдут")
		var cost := Kin.toll(_v, who.index)
		_acts.add_child(Kit.button(Lang.t("Позвать в отряд") + " (%s)" % (hope if cost.warn == "" or _dared else cost.warn), func() -> void:
			var no := G.folk.squad.can_hire(who)
			if no != "":
				_text.text = no + "."
				return
			if cost.warn != "" and not _dared:
				# Деревне будет худо: сперва говорят прямо, второе нажатие - согласие.
				_dared = true
				_text.text = "%s. %s" % [cost.warn, Lang.t("Доброе имя здесь пострадает. Всё равно зовёшь?")]
				_menu()
				return
			G.folk.squad.hire(who)
			G.hud.close()))
	var H := G.folk.squad
	if not who.kid and not who.guest and not G.folk.elder.is_chief(who) and H.can_hire(who) != "":
		# По-хорошему не идёт, а за деньги пойдёт любой: доброе имя тут не спрашивают, от него зависит только цена.
		var much := Squad.bribe(_v)
		_acts.add_child(Kit.button(Lang.t("Нанять за деньги: %d монет") % much, func() -> void:
			var no := H.cant_buy(who)
			if no != "":
				_text.text = no + "."
				return
			if not G.player.bag.take("coin", much):
				_text.text = Lang.t("За такие деньги пойду хоть сейчас. Неси %d монет.") % much
				return
			G.folk.exodus.foes.erase(Kin.key(who.village, who.index))
			H.hire(who)
			G.hud.close()))
	if not who.kid and not who.guest and int(_v.rep) >= -20 and not G.folk.elder.is_chief(who):
		var h := G.folk.deeds.find(_v)
		if not h.is_empty():
			var pay := mini(int(h.price), int(_v.coins))
			_acts.add_child(Kit.button(Lang.t("Продать мой дом: %d монет") % pay, func() -> void:
				if pay < 1:
					_text.text = Lang.t("Монеты у нас кончились. Загляни завтра.")
					return
				G.folk.deeds.sell(_v, h)
				_text.text = Lang.t("По рукам! Дом хороший, заселим семью. Вот %d монет.") % pay + ("" if pay >= int(h.price) else Lang.t(" Больше в казне нет."))
				_menu()))
	_acts.add_child(Kit.button(Lang.t("Что слышно вокруг?"), _rumor))
	_acts.add_child(Kit.button(Lang.t("Пока"), G.hud.close))


## Дела своей деревни: попроситься в жители, взять паёк, позвать сход, а старосте - приказывать.
func _own() -> void:
	var E := G.folk.elder
	if who.guest or who.kid:
		return
	var say := func(text: String) -> void:
		_text.text = text + ("" if text.ends_with("!") or text.ends_with(".") else ".")
		_menu()
	if E.heads(_v):
		_acts.add_child(Kit.button(Lang.t("Дела города") if Elder.size(_v) > 0 else Lang.t("Дела деревни"), G.hud.open.bind("village", _v), true))
	if E.lives(_v):
		_acts.add_child(Kit.button(Lang.t("Взять паёк"), func() -> void: say.call(E.ration(_v))))
		if not E.me.head:
			_acts.add_child(Kit.button(Lang.t("Общий запас и мои дела"), G.hud.open.bind("village", _v)))
	if E.lives(_v) and not who.woman and not E.is_chief(who):
		for w: Dictionary in Foray.towns(who.global_position).slice(0, 3):
			_acts.add_child(Kit.button(Lang.t("Пойдём на дело: %s") % w.name + (" (%s)" % Foray.side_word(w)), func() -> void:
				var r := G.folk.squad.foray.ask(who, w)
				_text.text = "%s." % r[1] if not str(r[1]).ends_with("!") else str(r[1])
				if r[0]:
					G.say("%s: %s" % [who.pname, r[1]], "ok")
					G.hud.close()))
	if E.is_chief(who):
		if E.lives(_v):
			_acts.add_child(Kit.button(Lang.t("Предложить себя в старшие") + " (%s)" % Elder.hope_word(E.hope(_v)), func() -> void:
				var no := E.run(_v)
				if no != "":
					say.call(no)
					return
				G.hud.close()))
		elif int(_v.rep) >= 0:
			_acts.add_child(Kit.button(Lang.t("Попроситься в жители"), func() -> void: say.call(E.join(_v))))
	elif not E.lives(_v) and int(_v.rep) >= Elder.JOIN and Elder.chief(_v) >= 0:
		_acts.add_child(Kit.button(Lang.t("Кто у вас старший?"), func() -> void:
			var q := Elder.person(_v, Elder.chief(_v))
			var near := q != null and q.global_position.distance_to(who.global_position) < 200.0
			say.call(Lang.t("Старший у нас %s") % Elder.name_at(_v, Elder.chief(_v)) + (Lang.t(". Ищи на %s, метрах в %d") % [side(q.global_position - who.global_position), maxi(2, roundi(q.global_position.distance_to(who.global_position)))] if near else Lang.t(". Вечером сидит у огня")))))


func _quest(q: Dictionary) -> void:
	var have := G.player.bag.count(q.id)
	_text.text = Lang.t("Нам нужно: %s, %d шт. Заплатим %d %s. У тебя сейчас %d.") % [Lang.low(Items.title(q.id)), int(q.n), int(q.pay), G.plural(int(q.pay), Lang.t("монету"), Lang.t("монеты"), Lang.t("монет")), have]
	Kit.clear(_acts)
	if have >= int(q.n):
		_acts.add_child(Kit.button(Lang.t("Отдать"), func() -> void:
			if G.folk.do_quest(_v):
				_text.text = Lang.t("Выручил! С этим дело пойдёт быстрее.")
			_menu(), true))
	_acts.add_child(Kit.button(Lang.t("Позже"), func() -> void:
		_text.text = _hello()
		_menu()))


func _rumor() -> void:
	G.snd.say(who, "talk", -2.0)
	var out := rumors(who, _v)
	_text.text = out[randi() % out.size()]


## Что рассказывают в этой деревне: соседи, другие земли, советы. Годится и для разговоров в таверне.
static func rumors(who: Person, home: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var a := G.folk.around(who.global_position, 2, true)
	for v in a:
		if v != home and not v.seen:
			var d: Vector3 = v.p - who.global_position
			out.append(Lang.t("Есть ещё одна деревня, %s. Иди на %s, метров %d.") % [v.name, side(d), int(d.length() / 10.0) * 10])
			break
	for i in 14:
		var an := i * 0.9
		var r := 120.0 + i * 40.0
		var p := who.global_position + Vector3(cos(an), 0, sin(an)) * r
		var b := G.world.biome(p.x, p.z)
		if b in [6, 8, 9, 5] and b != G.world.biome(who.global_position.x, who.global_position.z):
			out.append(Lang.t("На %s начинаются %s. Там всё другое.") % [side(p - who.global_position), {6: Lang.t("пески"), 8: Lang.t("джунгли"), 9: Lang.t("горы"), 5: Lang.t("холодные пустоши")}[b]])
			break
	out.append([Lang.t("Железо ищи глубже меди: в тёмных прожилках на скалах и в пещерах."), Lang.t("Глубоко под землёй течёт лава. Туда без опор и воды не ходи."), Lang.t("Угольный дым и камень вокруг огня - и печь плавит даже железо."), Lang.t("Волки боятся огня. Держи факел в руке."), Lang.t("Корпус смолят и прибивают гвоздями, иначе первый же шторм разберёт его по доскам."), Lang.t("Перед штормом темнеет и поднимается ветер. Лучше переждать у берега."), Lang.t("Мясо не хранится, а копчёное и солёное лежит всю зиму.")][(who.seed_v + int(G.sky.time * 6.0)) % 7])
	return out


static func side(d: Vector3) -> String:
	var a := fposmod(atan2(d.x, -d.z), TAU) / TAU * 8.0
	return [Lang.t("север"), Lang.t("северо-восток"), Lang.t("восток"), Lang.t("юго-восток"), Lang.t("юг"), Lang.t("юго-запад"), Lang.t("запад"), Lang.t("северо-запад")][int(round(a)) % 8]


func _trade() -> void:
	_side.visible = true
	Kit.clear(_side)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	_side.add_child(h)
	var b := G.player.bag
	for s in 2:
		var v := VBoxContainer.new()
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 8)
		h.add_child(v)
		v.add_child(Kit.label(Lang.t("Купить") if s == 0 else Lang.t("Продать"), 20, Kit.IV, true))
		var sc := Kit.scroll()
		v.add_child(sc)
		var l := VBoxContainer.new()
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		l.add_theme_constant_override("separation", 6)
		sc.add_child(l)
		var ids := {}
		if s == 0:
			for id: String in _v.stock:
				if int(_v.stock[id]) > 0:
					ids[id] = int(_v.stock[id])
		else:
			for q in b.slots:
				if not q.is_empty() and q.id != "coin" and Folk.price(q.id) > 0:
					ids[q.id] = b.count(q.id)
		for id: String in ids:
			var cost := Market.ask(_v, id, 1) if s == 0 else Market.bid(_v, id, 1)
			var r := Kit.button("", func() -> void:
				if s == 0:
					if not b.take("coin", cost):
						_text.text = Lang.t("Не хватает монет. Принеси что-нибудь на обмен.")
						G.snd.ui("ui_no", -6.0)
						return
					_v.stock[id] = int(_v.stock[id]) - 1
					_v.coins = int(_v.coins) + cost
					b.gain({"id": id, "n": 1})
					G.folk.grudge.traded(_v, id, cost)
				else:
					if int(_v.coins) < cost:
						_text.text = Lang.t("Монеты у нас кончились. Загляни завтра.")
						G.snd.ui("ui_no", -6.0)
						return
					b.take(id, 1)
					_v.coins = int(_v.coins) - cost
					_v.stock[id] = int(_v.stock.get(id, 0)) + 1
					G.folk.feed(_v, id, 1, true)
					G.folk.grudge.traded(_v, id, cost)
					b.gain({"id": "coin", "n": Debt.earn({"village": _v.id}, cost)})
				G.snd.ui("coin", -6.0)
				_menu()
				_trade())
			r.mouse_filter = MOUSE_FILTER_PASS
			r.custom_minimum_size = Vector2(0, 54)
			var row := HBoxContainer.new()
			row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			row.offset_left = 8
			row.offset_right = -12
			row.mouse_filter = MOUSE_FILTER_IGNORE
			row.add_theme_constant_override("separation", 8)
			r.add_child(row)
			var ic := TextureRect.new()
			ic.texture = G.icon(id)
			ic.custom_minimum_size = Vector2(46, 46)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.mouse_filter = MOUSE_FILTER_IGNORE
			row.add_child(ic)
			var n := Kit.label("%s ×%d" % [Items.title(id), ids[id]], 15, Kit.BROWN)
			n.size_flags_horizontal = SIZE_EXPAND_FILL
			n.clip_text = true
			n.mouse_filter = MOUSE_FILTER_IGNORE
			row.add_child(n)
			row.add_child(Kit.label(str(cost), 18, Color("a3541a"), true))
			l.add_child(r)
		if ids.is_empty():
			l.add_child(Kit.wrap(Lang.t("Сегодня пусто") if s == 0 else Lang.t("В рюкзаке нет ничего на продажу"), 15, Color(Kit.IV, 0.6)))


func _process(_dt: float) -> void:
	if not is_instance_valid(who):
		G.hud.close()
		return
	who.listen()
