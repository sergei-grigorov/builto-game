extends RefCounted
## Страница заказа дома: каталог, цвета, картинка с человеком
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	var n := 0
	for q: Dictionary in [{"kind": "izba", "size": 1}, {"kind": "dutch", "size": 1, "tone": 2}, {"kind": "manor", "size": 1}, {"kind": "pile", "size": 0}, {"kind": "hata", "size": 2, "paint": "bcd3c4", "leaf": "9e3f2e"}, {"kind": "hut", "size": 1}]:
		HouseScreen.last = q
		G.hud.open("house", {"s": G.folk.squad, "o": q.duplicate()})
		await t.sec(6.0)
		await t.shot("sh_screen_%d" % n)
		n += 1
		G.hud.close()
		await t.sec(0.5)
