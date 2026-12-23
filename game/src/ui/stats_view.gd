class_name StatsView
extends Control
## Самочувствие полосками и вес.


func _draw() -> void:
	var p := G.player
	var y := 6.0
	for q: Array in [["heart", "Здоровье", p.health, Kit.RED], ["food", "Сытость", p.food, Color("e8a35c")], ["drop", "Вода", p.thirst, Kit.BLUE], ["bolt", "Силы", p.energy, Color(1, 0.82, 0.32)], ["cold", "Тепло", p.warmth, Color("cfe9ff")]]:
		Kit.glyph(self, q[0], Vector2(16, y + 13), 0.72, q[3])
		draw_string(Kit.font(), Vector2(38, y + 11), q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(Kit.IV, 0.85))
		draw_string(Kit.font(), Vector2(0, y + 11), str(int(q[2])), HORIZONTAL_ALIGNMENT_RIGHT, size.x, 14, Kit.IV)
		draw_style_box(Kit.box(Color(1, 1, 1, 0.12), 4, 0), Rect2(38, y + 19, size.x - 38, 8))
		draw_style_box(Kit.box(q[3], 4, 0), Rect2(38, y + 19, maxf(8, (size.x - 38) * clampf(q[2] / 100.0, 0, 1)), 8))
		y += 44.0
	var w := p.bag.weight()
	Kit.glyph(self, "bag", Vector2(16, y + 13), 0.62)
	draw_string(Kit.font(), Vector2(38, y + 11), "Груз", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(Kit.IV, 0.85))
	draw_string(Kit.font(), Vector2(0, y + 11), "%s из %d кг" % [G.fmt(w), int(Bag.COMFORT)], HORIZONTAL_ALIGNMENT_RIGHT, size.x, 14, Kit.IV if w < Bag.COMFORT else Color("ffb1a4"))
	draw_style_box(Kit.box(Color(1, 1, 1, 0.12), 4, 0), Rect2(38, y + 19, size.x - 38, 8))
	draw_style_box(Kit.box(Kit.GREEN if w < Bag.COMFORT else Kit.RED, 4, 0), Rect2(38, y + 19, maxf(8, (size.x - 38) * clampf(w / Bag.LIMIT, 0, 1)), 8))
	y += 46.0
	var t := G.sky.temperature(p.global_position)
	var s := "Воздух %+d°" % int(round(t))
	if p.ill > 0.0:
		s += ", болеешь"
	if p.warmth < 60.0:
		s += ", мёрзнешь: огонь, еда, шуба"
	draw_multiline_string(Kit.font(false), Vector2(0, y + 12), s, HORIZONTAL_ALIGNMENT_LEFT, size.x, 14, 3, Color(Kit.IV, 0.75))
