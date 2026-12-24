extends RefCounted
## Надписи на экранах: ничего не вылезает за край и не наезжает. Запуск с --lang, буква s - ещё и снимки.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var P := G.player
	for q: Array in [["axe_iron", 1], ["stick", 14], ["stone", 7], ["meat", 3], ["berries", 12], ["log", 2], ["plank", 18], ["brush", 1], ["coins", 30]]:
		t.give(q[0], q[1])
	var s := G.folk.squad
	var v: Dictionary = G.folk.around(P.global_position, 3)[0]
	for i in 6:
		s.mates.append({"village": v.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим"][i], "trade": ["cook", "wood", "build", "hunt", "mine", "guard"][i], "role": "", "job": "follow", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(P.global_position + Vector3(2 + i, 0.5, 2))})
	await t.sec(1.0)
	for what: String in ["bag", "craft", "map", "pause", "paint", "squad"]:
		await _see(t, what)
	for page: String in ["make", "big"]:
		G.hud.open("squad")
		(G.hud.screen as SquadScreen)._page = page
		(G.hud.screen as SquadScreen)._show()
		await _see(t, "", "squad_" + page)
	G.hud.open("guide")
	await t.sec(0.2)
	await _see(t, "", "guide")
	var who := Person.new()
	who.village = v
	who.seed_v = 5
	G.hud.open("talk", who)
	await _see(t, "", "talk")
	G.hud.close()
	who.free()


func _see(t: Node, what: String, name := "") -> void:
	if what != "":
		G.hud.open(what)
	await t.sec(0.4)
	var bad: Array[String] = []
	_walk(G.hud.screen, G.hud.screen.get_viewport_rect().grow(1.0), bad)
	t.ok(bad.is_empty(), "%s: %s" % [what + name, "влезает" if bad.is_empty() else ", ".join(bad.slice(0, 5))])
	if "s" in OS.get_cmdline_user_args():
		await t.shot("w_" + what + name)


## Спускаемся по окну. В прокрутке вниз уходить можно, вбок - нет.
func _walk(n: Node, view: Rect2, bad: Array[String]) -> void:
	var c := n as Control
	if c and not c.is_visible_in_tree():
		return
	if c is Button or c is Label:
		var r := c.get_global_rect()
		if str(c.get("text")) != "" and (r.position.x < view.position.x or r.end.x > view.end.x or r.end.y > view.end.y):
			bad.append("«%s» за краем" % str(c.get("text")).left(30))
		if c is Label and (c as Label).autowrap_mode == TextServer.AUTOWRAP_OFF and c.get_minimum_size().x > c.size.x + 2.0:
			bad.append("«%s» обрезано" % str(c.get("text")).left(30))
	if c is ScrollContainer:
		var r := c.get_global_rect()
		view = Rect2(maxf(r.position.x - 2.0, view.position.x), view.position.y, minf(r.size.x + 4.0, view.size.x), 1e6)
	for k in n.get_children():
		_walk(k, view, bad)
