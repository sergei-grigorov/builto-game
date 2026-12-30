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
	for tab: String in ["view", "play", "sound", "lang"]:
		SettingsBox.tab = tab
		G.hud.open("pause")
		await t.sec(0.7)
		await _see(t, "", "set_" + tab)
	# Чертёж в рабочем потоке говорит те же слова, пока в меню листают языки.
	var stop := [false]
	var said := [0, 0, 0]
	var hands: Array[Thread] = []
	for i in 3:
		var h := Thread.new()
		h.start(func() -> void:
			while not stop[0]:
				if Lang.t("Нужно досок: %d") == "" or Lang.t("Шпангоут ставят на киль") == "":
					return
				said[i] += 1)
		hands.append(h)
	var kept := Lang.code
	for i in 60:
		Lang.pick(["de", "fr", "ja", "ru"][i % 4])
		await t.get_tree().process_frame
	Lang.pick(kept)
	stop[0] = true
	for h in hands:
		h.wait_to_finish()
	t.ok(said.min() > 1000, "язык меняют, а рабочие потоки читают слова: %s" % str(said))
	# Язык меняется на ходу, без перезапуска, и запоминается. Кадр при этом не ждёт: слова читает рабочий поток.
	var was := Lang.code
	var worst := 0
	for k: Array in Lang.all():
		var from := Time.get_ticks_usec()
		_tap(k[1])
		await t.get_tree().process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw  # без отрисовки этого сигнала не бывает
		worst = maxi(worst, (Time.get_ticks_usec() - from) / 1000)
		await t.till(func() -> bool: return Lang.code == k[0] and not Options._turning, 8.0)
		t.ok(Lang.code == k[0] and G.opt.lang == k[0] and (k[0] == "ru" or Items.title("axe_stone") != "Каменный топор") and (k[0] == "ru" or Squad.ROLES.look != "вперёдсмотрящий"), "язык %s: %s, %s" % [k[1], Items.title("axe_stone"), Squad.ROLES.look])
	print("    самый долгий кадр после касания, мс: ", worst)
	_tap(Lang.all().filter(func(k: Array) -> bool: return k[0] == was)[0][1])
	await t.till(func() -> bool: return Lang.code == was and not Options._turning, 8.0)
	t.ok(Lang.code == was, "язык вернулся: " + was)
	SettingsBox.tab = "view"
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


## Нажать кнопку окна с такой надписью.
func _tap(text: String) -> void:
	for b in G.hud.screen.find_children("*", "Button", true, false):
		if (b as Button).text == text:
			(b as Button).pressed.emit()
			return
