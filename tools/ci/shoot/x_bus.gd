extends RefCounted
## Звуковые шины: есть ли Music и World, куда они идут, и на них ли играют проигрыватели игры.
func players(n: Node, out: Array) -> void:
	if n is AudioStreamPlayer or n is AudioStreamPlayer3D or n is AudioStreamPlayer2D:
		out.append(n)
	for c in n.get_children():
		players(c, out)

func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	await t.sec(5.0)
	for i in AudioServer.bus_count:
		print("ШИНА %d %s -> %s, громкость %.1f, заглушена %s" % [i, AudioServer.get_bus_name(i), AudioServer.get_bus_send(i), AudioServer.get_bus_volume_db(i), AudioServer.is_bus_mute(i)])
	print("ШИНЫ Music %d, World %d, ждём по одной каждой и всего 3: %d" % [AudioServer.get_bus_index("Music"), AudioServer.get_bus_index("World"), AudioServer.bus_count])
	var all := []
	players(t.get_tree().root, all)
	var by := {}
	for p: Node in all:
		var k := "%s%s" % [p.get("bus"), ", играет" if p.get("playing") else ""]
		by[k] = by.get(k, 0) + 1
	print("ПРОИГРЫВАТЕЛИ %d: %s" % [all.size(), by])
	await t.shot("x_bus")
	await t.sec(1.0)
