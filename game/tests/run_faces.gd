extends RefCounted
## У каждой модели грани смотрят наружу. Вывернутая сетка с контуром заливается краской обводки целиком.


func run(t: Node, _seed: int) -> void:
	var bad: Array[String] = []
	for name: String in G._models:
		var m := G.mesh(name)
		if m == null or m.get_surface_count() == 0:
			continue
		var a := m.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var i: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		var wrong := 0
		var all := 0
		for k in range(0, i.size() - 2, 3):
			var c := (v[i[k + 1]] - v[i[k]]).cross(v[i[k + 2]] - v[i[k]])
			if c.length() < 1e-9:
				continue
			all += 1
			wrong += 1 if c.dot(n[i[k]] + n[i[k + 1]] + n[i[k + 2]]) > 0.0 else 0
		if all > 0 and wrong > all * 0.5:
			bad.append("%s %d из %d" % [name, wrong, all])
	t.ok(bad.is_empty(), "вывернутых моделей: %s" % str(bad))
