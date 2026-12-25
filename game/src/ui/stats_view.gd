class_name StatsView
extends Control
## Самочувствие полосками и вес.


func _draw() -> void:
	var p := G.player
	var y := 6.0
	for q: Array in [["heart", Lang.t("Здоровье"), p.health, Kit.RED], ["food", Lang.t("Сытость"), p.food, Color("e8a35c")], ["drop", Lang.t("Вода"), p.thirst, Kit.BLUE], ["bolt", Lang.t("Силы"), p.energy, Color(1, 0.82, 0.32)], ["cold", Lang.t("Тепло"), p.warmth, Color("f2763a")]]:
		var pic: String = {"heart": "heart", "cold": "g_heat"}.get(q[0], "g_" + q[0])
		Kit.put(self, pic, Vector2(16, y + 14), 30.0 / Kit.pic(pic).get_height())
		draw_string(Kit.font(), Vector2(48, y + 11), q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(Kit.IV, 0.85))
		var top := p.top_energy() if q[0] == "bolt" else 100.0
		draw_string(Kit.font(), Vector2(0, y + 11), str(int(q[2])) if top > 98.5 else "%d / %d" % [int(q[2]), int(top)], HORIZONTAL_ALIGNMENT_RIGHT, size.x, 14, Kit.IV)
		Kit.gauge(self, Rect2(48, y + 17, size.x - 48, 12), q[2] / 100.0, q[3])
		if top <= 98.5:
			draw_style_box(Kit.box(Color(0.6, 0.55, 0.5, 0.75), 5, 0), Rect2(48 + (size.x - 48) * top / 100.0, y + 17, (size.x - 48) * (1.0 - top / 100.0), 12))
		y += 44.0
	var w := p.bag.weight()
	Kit.put(self, "bag", Vector2(16, y + 14), 0.24)
	draw_string(Kit.font(), Vector2(48, y + 11), Lang.t("Груз"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(Kit.IV, 0.85))
	draw_string(Kit.font(), Vector2(0, y + 11), Lang.t("%s из %d кг") % [G.fmt(w), int(Bag.COMFORT)], HORIZONTAL_ALIGNMENT_RIGHT, size.x, 14, Kit.IV if w < Bag.COMFORT else Kit.BAD)
	Kit.gauge(self, Rect2(48, y + 17, size.x - 48, 12), w / Bag.LIMIT, Kit.GREEN if w < Bag.COMFORT else Kit.RED)
	y += 46.0
	var t := G.sky.temperature(p.global_position)
	var s := Lang.t("Воздух %+d°") % int(round(t))
	if p.rested > 0.0:
		s += Lang.t(", выспался")
	elif p.fresh < 45.0:
		s += Lang.t(", хочется спать")
	if p.ill > 0.0:
		s += Lang.t(", болеешь")
	if p.warmth < 60.0:
		s += Lang.t(", мёрзнешь: огонь, еда, шуба")
	draw_multiline_string(Kit.font(false), Vector2(0, y + 12), s, HORIZONTAL_ALIGNMENT_LEFT, size.x, 14, 3, Color(Kit.IV, 0.75))
	# Долги под рукой: кому, сколько и до какого срока. Не влезли все - самый срочный и сколько ещё.
	var owe := Debt.lines()
	if owe.is_empty():
		return
	y += 14.0 + Kit.font(false).get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, size.x, 14, 3).y
	var text := owe[0] + (Lang.t(". И ещё долгов: %d") % (owe.size() - 1) if owe.size() > 1 else "")
	draw_multiline_string(Kit.font(false), Vector2(0, y + 12), text, HORIZONTAL_ALIGNMENT_LEFT, size.x, 14, 4, Kit.BAD)
