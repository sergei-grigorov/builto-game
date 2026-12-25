class_name DealScreen
extends Control
## Торговля с борта: слева то, что на судне, справа товар поселения. Касание добавляет в сделку стопку, половину или по одной, внизу -
## итог, вес и сколько ходок выйдет. Договорились - товар повезут люди, а экран показывает, что уже перевезено.

var v: Dictionary
var ship: Vehicle
var _sell := {}
var _buy := {}
var _have := {}
var _free := 0.0
var _road := false
var _fleet: Array = []
var _lists: Array[VBoxContainer] = []
var _sum: Label
var _deal: Button
var _by: Array[Button] = []
var _box: VBoxContainer
var _t := 0.0
var _note: Label
var _purse := true  # платит казна команды: груз на судне общий, и деньги за него общие


func _ready() -> void:
	Freight.collect(v)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1240, 640)
	c.add_child(p)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	p.add_child(_box)
	if G.folk.freight.dealing(ship):
		_progress()
	else:
		_trade()


func _head(text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_box.add_child(h)
	var l := Kit.label(text, 22, Kit.IV, true)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(l)
	return h


func _close_button(h: HBoxContainer) -> void:
	var b := Kit.button(Lang.t("Закрыть"), G.hud.close)
	b.custom_minimum_size = Vector2(130, 44)
	h.add_child(b)


## Казна команды, если платит она: вырученное и доплата идут через неё.
func _pool() -> Squad:
	var c := G.folk.fleet.of(ship)
	return c if _purse and c != null and c.host == null and not c.mates.is_empty() else null


## Старшему решать, чьи это деньги. Продал общее себе в карман - люди это видят.
func _payer(h: HBoxContainer) -> void:
	var c := G.folk.fleet.of(ship)
	if c == null or c.host != null or c.mates.is_empty():
		return
	var b := Kit.button("", func() -> void: pass)
	var name := func() -> void:
		b.text = Lang.t("Из казны: %d") % c.count("coin") if _purse else Lang.t("Плачу своими")
		Kit.mark(b, _purse)
	b.pressed.connect(func() -> void:
		_purse = not _purse
		name.call()
		_total())
	name.call()
	b.custom_minimum_size = Vector2(190, 44)
	h.add_child(b)


func _title() -> String:
	var s := G.folk.fleet.of(ship)
	return "«%s»" % G.folk.fleet.title(s) if s else Lang.t("Твоё судно")


# --- сделка


func _trade() -> void:
	Kit.clear(_box)
	_lists.clear()
	_by.clear()
	var F := G.folk.freight
	var no := F.refuse(v, ship)
	var h := _head("%s - %s" % [_title(), v.name])
	if no != "":
		_close_button(h)
		_box.add_child(Kit.wrap(no, 18))
		return
	_have = Freight.goods(ship)
	_free = Hold.room(ship)
	_road = Freight.berth(v, ship).is_empty()
	if _road:
		var o := Freight.Order.new()
		o.v = v
		o.ship = ship
		o.mine = true
		o.pile.origin = Freight.gate(v)
		_fleet = F.crafts(o).map(func(q: Dictionary) -> float: return q.kg).slice(0, Freight.FLEET)
	for i in 3:
		var b := Kit.button([Lang.t("Стопкой"), Lang.t("Половиной"), Lang.t("По одной")][i], _how.bind(i), i == ChestScreen.by)
		b.custom_minimum_size = Vector2(130, 44)
		_by.append(b)
		h.add_child(b)
	_payer(h)
	_close_button(h)
	var two := HBoxContainer.new()
	two.add_theme_constant_override("separation", 18)
	two.size_flags_vertical = SIZE_EXPAND_FILL
	_box.add_child(two)
	for s in 2:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 6)
		two.add_child(col)
		col.add_child(Kit.label(Lang.t("На судне: продать") if s == 0 else Lang.t("В поселении: купить"), 18, Kit.IV, true))
		var sc := Kit.scroll()
		col.add_child(sc)
		var l := VBoxContainer.new()
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		l.add_theme_constant_override("separation", 6)
		sc.add_child(l)
		_lists.append(l)
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 14)
	_box.add_child(low)
	_sum = Kit.wrap("", 17)
	_sum.custom_minimum_size = Vector2(0, 74)
	low.add_child(_sum)
	_deal = Kit.button(Lang.t("По рукам"), _agree, true)
	_deal.custom_minimum_size = Vector2(230, 64)
	_deal.size_flags_vertical = SIZE_SHRINK_CENTER
	low.add_child(_deal)
	_fill()


func _how(i: int) -> void:
	ChestScreen.by = i
	for k in _by.size():
		Kit.mark(_by[k], k == i)


## Предел: сколько можно продать или купить этой вещи.
func _most(s: int, id: String) -> int:
	return mini(int(_have.get(id, 0)), Market.need(v, id)) if s == 0 else Market.have(v, id)


func _fill() -> void:
	for s in 2:
		var l := _lists[s]
		Kit.clear(l)
		var ids: Array = (_have.keys() if s == 0 else (v.get("stock", {}) as Dictionary).keys()).filter(func(id: String) -> bool: return id != "coin" and Items.has(id) and Folk.price(id) > 0 and (int(_have[id]) if s == 0 else Market.have(v, id)) > 0)
		# Сперва то, что возьмут, потом остальное.
		ids.sort_custom(func(a: String, b: String) -> bool:
			var x := int(_most(s, a) > 0) * 10000 + Folk.price(a) * mini(_most(s, a), 50)
			var y := int(_most(s, b) > 0) * 10000 + Folk.price(b) * mini(_most(s, b), 50)
			return x > y if x != y else a < b)
		for id: String in ids:
			l.add_child(_row(s, id))
		if ids.is_empty():
			l.add_child(Kit.wrap(Lang.t("В трюме нет ничего на продажу") if s == 0 else Lang.t("Сегодня пусто"), 16, Color(Kit.IV, 0.7)))
	_total()


func _row(s: int, id: String) -> Control:
	var of := _sell if s == 0 else _buy
	var n := int(of.get(id, 0))
	var most := _most(s, id)
	var all := int(_have.get(id, 0)) if s == 0 else Market.have(v, id)
	var one := Market.bid(v, id, n + 1) - Market.bid(v, id, n) if s == 0 else Market.ask(v, id, n + 1) - Market.ask(v, id, n)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var b := Kit.button("", _add.bind(s, id, 1), n > 0)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 56)
	b.mouse_filter = MOUSE_FILTER_PASS
	b.disabled = most <= 0
	h.add_child(b)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	row.offset_left = 8
	row.offset_right = -12
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	b.add_child(row)
	var ic := TextureRect.new()
	ic.texture = G.icon(id)
	ic.custom_minimum_size = Vector2(46, 46)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(ic)
	var dark := Kit.BROWN if most > 0 else Color(Kit.IV, 0.75)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", -4)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = SIZE_EXPAND_FILL
	names.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(names)
	for q: Array in [[Items.title(id), 16], [Lang.t("есть %d") % all if s == 1 or most >= all else Lang.t("есть %d, больше не нужно") % all if most <= 0 else Lang.t("есть %d, возьмут %d") % [all, most], 13]]:
		var t := Kit.label(q[0], q[1], dark if q[1] == 16 else Color(dark, 0.75))
		t.clip_text = true
		t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		t.mouse_filter = MOUSE_FILTER_IGNORE
		names.add_child(t)
	if n > 0:
		row.add_child(Kit.label("×%d" % n, 20, Color("2f6a2a"), true))
	row.add_child(Kit.label(str(maxi(1, one)), 18, Color("a3541a") if most > 0 else dark, true))
	var less := Kit.button("−", _add.bind(s, id, -1))
	less.custom_minimum_size = Vector2(50, 56)
	less.disabled = n <= 0
	h.add_child(less)
	return h


func _add(s: int, id: String, k: int) -> void:
	var of := _sell if s == 0 else _buy
	var n := int(of.get(id, 0))
	var left := _most(s, id) - n if k > 0 else n
	var d := maxi(1, [left, ceili(left * 0.5), 1][ChestScreen.by])
	n = clampi(n + mini(d, left) * k, 0, _most(s, id))
	if n > 0:
		of[id] = n
	else:
		of.erase(id)
	_fill()


## Итог одной строкой: деньги, вес, ходки.
func _total() -> void:
	var p := Freight.price(v, _sell, _buy)
	var coins := Errand.coins(_pool())
	var net := int(p.buy) - int(p.sell)
	var a: Array[String] = []
	var bad := ""
	if p.sell + p.buy <= 0:
		a.append((Lang.t("Выбери, что продать или купить. Монет в казне команды: %d, у них: %d") if _pool() else Lang.t("Выбери, что продать или купить. Монет у тебя: %d, у них: %d")) % [coins, int(v.coins)])
		bad = "-"
	else:
		a.append(Lang.t("Продаёшь на %d, покупаешь на %d: ") % [int(p.sell), int(p.buy)] + (Lang.t("доплатишь %d из %d") % [net, coins] if net > 0 else Lang.t("получишь %d из %d") % [-net, int(v.coins)] if net < 0 else Lang.t("мена ровно")))
		if net > coins:
			bad = Lang.t("Не хватает монет: %d. Добавь товара на обмен") % (net - coins)
		elif -net > int(v.coins):
			bad = Lang.t("У них столько монет нет, только %d. Возьми разницу товаром") % int(v.coins)
	if float(p.kin) > 0.0 or bad == "-":
		var room := _free + float(p.kout)
		a.append(Lang.t("На судно %d кг, войдёт %d") % [ceili(float(p.kin)), int(room)])
		if float(p.kin) > room + 0.5:
			bad = Lang.t("Столько в трюм не войдёт: свободно %d кг") % int(room)
	if bad == "" or bad == "-":
		if not _road:
			a.append(Lang.t("Судно у причала: груз понесут по сходням"))
		elif bad == "":
			a.append(Freight.tell(Freight.reckon(float(p.kin), float(p.kout), _fleet, G.flat(Freight.gate(v)).distance_to(G.flat(ship.global_position)), Freight._hands(v))))
	else:
		a.append(bad)
	_sum.text = ". ".join(a)
	_sum.add_theme_color_override("font_color", Kit.IV if bad in ["", "-"] else Kit.BAD)
	_deal.disabled = bad != ""


func _agree() -> void:
	var bad := G.folk.freight.deal(v, ship, _sell, _buy, _pool())
	if bad != "":
		_sum.text = bad
		_sum.add_theme_color_override("font_color", Kit.BAD)
		G.snd.ui("ui_no", -6.0)
		return
	G.snd.ui("coin", -6.0)
	_progress()


# --- как идёт перевозка


func _progress() -> void:
	Kit.clear(_box)
	_lists.clear()
	_close_button(_head(Lang.t("Груз: %s - %s") % [_title(), v.name]))
	_note = Kit.wrap("", 18)
	_box.add_child(_note)
	var sc := Kit.scroll()
	_box.add_child(sc)
	var l := VBoxContainer.new()
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.add_theme_constant_override("separation", 6)
	sc.add_child(l)
	_lists.append(l)
	var stop := Kit.button(Lang.t("Отменить остаток"), func() -> void:
		var o := G.folk.freight.dealing(ship)
		if o:
			G.folk.freight.cancel(o)
		_t = 0.0)
	_box.add_child(stop)
	_t = 0.0


func _process(dt: float) -> void:
	if not is_instance_valid(ship) or ship.lost:
		G.hud.close()
		return
	if _lists.size() != 1:
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.7
	var o := G.folk.freight.dealing(ship)
	if o == null:
		_sell.clear()
		_buy.clear()
		_trade()  # всё перевезли: можно торговать дальше
		return
	_note.text = G.folk.freight.note(o).get_slice("\n", 1) + (". " + Freight.tell(o.plan) if o.road and o.build > 0 else "")
	var all := {}
	for q: Dictionary in o.lots:
		var key := [q["in"], q.id]
		var r: Array = all.get_or_add(key, [0, 0])
		r[1] = int(r[1]) + int(q.n)
		if q.get("done", false):
			r[0] = int(r[0]) + int(q.n)
	Kit.clear(_lists[0])
	for key: Array in all:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var ic := TextureRect.new()
		ic.texture = G.icon(key[1])
		ic.custom_minimum_size = Vector2(44, 44)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(ic)
		var t := Kit.label((Lang.t("На судно: %s") if key[0] else Lang.t("На берег: %s")) % Items.title(key[1]), 17)
		t.custom_minimum_size = Vector2(430, 0)
		h.add_child(t)
		var g := Gauge.new()
		g.k = float(all[key][0]) / maxf(1.0, all[key][1])
		g.custom_minimum_size = Vector2(420, 18)
		g.size_flags_vertical = SIZE_SHRINK_CENTER
		h.add_child(g)
		h.add_child(Kit.label(Lang.t("%d из %d") % [int(all[key][0]), int(all[key][1])], 17, Kit.IV, true))
		_lists[0].add_child(h)


class Gauge extends Control:
	var k := 0.0

	func _draw() -> void:
		Kit.gauge(self, Rect2(Vector2.ZERO, size), k, Kit.AC)
