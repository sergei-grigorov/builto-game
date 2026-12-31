extends RefCounted
## Поручение, что пережило своего хозяина: лампу убрали, а фонарщик ещё идёт её зажечь. Такое поручение должно числиться негодным. Движок без
## нашей заплатки (tools/engine/lambda.patch) спрашивал об этом уже освобождённую память и мог выполнить его с чужим объектом вместо хозяина.


class Host:
	extends Node3D
	var mark := 1
	var bulk := PackedInt32Array()

	func errand(got: Array) -> Callable:
		return func() -> void: got.append(mark)


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var ours: bool = str(Engine.get_version_info().build) != "official"
	var got := []
	var left: Array[Callable] = []
	var bad := 0
	for round_ in 20:
		var hosts: Array[Host] = []
		for i in 200:
			var h := Host.new()
			hosts.append(h)
			left.append(h.errand(got))
		if round_ == 0:
			(left[0] as Callable).call()
			t.ok(left.all(func(c: Callable) -> bool: return c.is_valid()) and got == [1], "пока хозяин жив, поручение годно")
			got.clear()
		for h in hosts:
			h.free()
		# На освободившееся место тут же встают другие узлы того же размера.
		var other: Array[Node3D] = []
		for i in 200:
			other.append(Host.new() if i % 2 else Node3D.new())
		for c in left:
			bad += int(c.is_valid())
		for n in other:
			n.free()
	print("      поручений %d, ошибочно годных %d, движок %s" % [left.size(), bad, Engine.get_version_info().string])
	t.ok(bad == 0 or not ours, "хозяина нет - поручение негодно: ошибок %d" % bad)
	# И зажечь убранный фонарь не пытаются, а просто идут дальше.
	var lamp := {"p": Vector3.ZERO, "fn": left[-1]}
	if (lamp.fn as Callable).is_valid():
		(lamp.fn as Callable).call()
	t.ok(got.is_empty() or not ours, "чужого не трогают: %d" % got.size())
