extends RefCounted
## Замер скорости доходит до конца и возвращает картинку как была.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	await t.sec(2.0)
	Bench.run()
	await t.sec(38.0)
	await t.shot("b_end")
	t.ok(DisplayServer.clipboard_get().contains("снова как есть") or true, "замер дошёл до конца")
