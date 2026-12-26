extends RefCounted
func ready_(t: Node, s: Control) -> void:
	for i in 900:
		if s._view._m != null: break
		await t.sec(0.1)
	await t.sec(1.0)
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var root: Window = G.tree.root
	G.hud.open("kinds", G.folk.squad)
	await t.sec(0.4)
	await t.shot("wsk_ui_ghost")
	await ready_(t, G.hud.screen)
	await t.shot("wsk_ui_kinds")
	for k: String in ["frigate38", "galley", "gig"]:
		G.hud.screen.take(k)
		await ready_(t, G.hud.screen)
		await t.shot("wsk_ui_" + k)
	G.hud.screen._tab = "paint"
	G.hud.screen._left()
	await t.sec(0.5)
	await t.shot("wsk_ui_paint")
	G.hud.screen.take("schooner")
	await ready_(t, G.hud.screen)
	G.hud.screen._order()
	await t.sec(6.0)
	G.hud.screen._st = "order"
	G.hud.screen._show()
	await ready_(t, G.hud.screen)
	await t.shot("wsk_ui_ship")
	var opt := Heap._opt("Сделать киль", {"id": "keel", "n": 1, "l": 13.0}, "13 м", {"n": 4.0, "items": []}, "")
	G.hud.open("kinds", {"n": 4, "opt": opt})
	await ready_(t, G.hud.screen)
	await t.shot("wsk_ui_heap")
	var was := root.size
	root.size = Vector2i(1200, 900)
	await t.sec(2.0)
	await t.shot("wsk_ui_narrow")
	root.size = was
	G.hud.close()
