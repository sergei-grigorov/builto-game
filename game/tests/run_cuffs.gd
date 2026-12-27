extends RefCounted
## Верёвка на связанных руках: у игрока в покое, на бегу и в приседе (m) и у жителя, что стоит, идёт и сидит (v). Мерят от верёвки до
## кожи: луч от каждой точки витка к руке. Кадры cu_*.

const LOOSE := 0.012  # дальше от кожи - уже висит

var T: Node
var R: RefCounted
var P: Player


func run(t: Node, seed_v: int) -> void:
	T = t
	R = load("res://tests/run_rogue.gd").new()
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "mv"
	if not await R.ready(t, seed_v):
		return
	P = R.P
	for c: String in only:
		print("--- ", c)
		await R._calm()
		await call("_" + c)


## Просвет между верёвкой и кожей на внешней стороне обеих рук: [наименьший, наибольший]. arms - [ось, сетка] каждой руки в одних осях.
func _gap(path: PackedVector3Array, rope: float, arms: Array) -> Array:
	var lo := INF
	var hi := -INF
	var n := 0
	for p in path:
		var best := INF
		for e: Array in arms:
			var at: Vector3 = e[0][0]
			var d: Vector3 = e[0][1]
			var foot := at + d * (p - at).dot(d)
			var mid: Vector3 = (arms[0][0][0] + arms[1][0][0]) * 0.5
			if (p - foot).dot((foot - mid) - d * (foot - mid).dot(d)) < 0.0:
				continue  # между руками верёвка натянута по прямой
			var hit: Dictionary = (e[1] as TriangleMesh).intersect_ray(p + (p - foot).normalized() * 0.12, (foot - p).normalized())
			if not hit.is_empty():
				best = minf(best, (p - foot).length() - (hit.position as Vector3).distance_to(foot) - rope)
		if best < INF:
			n += 1
			lo = minf(lo, best)
			hi = maxf(hi, best)
	return [lo, hi, n]


func _tri(faces: PackedVector3Array, t: Transform3D) -> TriangleMesh:
	var m := TriangleMesh.new()
	m.create_from_faces(t * faces)
	return m


## Грани одной руки в этой позе: у всего тела луч снаружи раньше встречал бок или полу кафтана, а не рукав.
func _arm(sk: Limbs, side: String) -> PackedVector3Array:
	var all := sk.still(sk.mi.mesh)
	var own := ["arm", "fore", "hand"].map(func(b: String) -> int: return sk.names.find(b + side))
	var out := PackedVector3Array()
	var at := 0
	for f in sk.mi.mesh.get_surface_count():
		var a := sk.mi.mesh.surface_get_arrays(f)
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var n: int = bones.size() / (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, idx.size(), 3):
			var on := 0.0
			for k in n:
				on += w[idx[i] * n + k] if bones[idx[i] * n + k] in own else 0.0
			if on > 0.5:
				out.append_array([all[at + i], all[at + i + 1], all[at + i + 2]])
		at += idx.size()
	return out


func _m() -> void:
	var J: Jail = R.J
	J.lock(R.v)
	J.on.tied = true
	T.ok(G.folk.culprit.tied(), "руки связаны")
	var H: Hands = P.hands
	await T.till(func() -> bool: return H._bound >= 1.0, 5.0)
	for k: String in ["rest", "run", "crouch"]:
		P.set_physics_process(true)
		P.want_crouch = k == "crouch"
		P.pitch = -0.15
		if k == "run":
			P.stick = Vector2(0, -1)
			P.want_run = true
		await T.sec(0.9)
		J.on.tied = true
		var arms := []
		for e: float in [1.0, -1.0]:
			var n: Node3D = H._r if e > 0.0 else H._l
			var mi: MeshInstance3D = H._ar if e > 0.0 else H._al
			arms.append([[n.position, n.basis * Vector3(0.40 * e, -0.62, 0.62).normalized()], _tri(mi.mesh.get_faces(), n.transform * mi.transform)])
		var a := Cords.my_arm(1.0)
		var b := Cords.my_arm(-1.0)
		var path: PackedVector3Array = H._cord.transform * Cords.winds(a[0], a[1], b[0], b[1], Cords.MINE[0], Cords.MINE[1], Cords.MINE[2], Cords.MINE[3])
		var g := _gap(path, Cords.MINE[3], arms)
		T.ok(H._cord.visible and int(g[2]) > 40 and float(g[1]) < LOOSE and float(g[0]) > -0.012, "%s: верёвка на коже, просвет от %.3f до %.3f, точек %d" % [k, g[0], g[1], g[2]])
		var cam := P.camera
		var o := cam.unproject_position(H.global_transform * path[path.size() / 2])
		T.ok(Rect2(Vector2.ZERO, cam.get_viewport().get_visible_rect().size).has_point(o), "%s: вязка в кадре: %s" % [k, o.round()])
		await T.shot("cu_" + k)
		P.stick = Vector2.ZERO
		P.want_run = false
	P.want_crouch = false


func _v() -> void:
	var q: Person = R._folks()[0]
	q._drop_steps()
	q._get_up()
	var b := Pose.new()
	q.brain = b
	q.tied = true
	for k: String in ["idle", "walk", "sit"]:
		b.what = k
		P.set_physics_process(false)
		await T.sec(1.2)
		for i in 2:
			var fw := Vector3(-sin(q._yaw), 0, -cos(q._yaw))
			P.global_position = q.global_position + fw * 1.25 + Vector3(0.25, -0.35 if k != "sit" else -0.7, 0)
			P.reset_physics_interpolation()
			var d := q.global_position + Vector3(0, 0.95 if k != "sit" else 0.55, 0) - (P.global_position + Vector3(0, P._eye, 0))
			P.yaw = atan2(-d.x, -d.z)
			P.pitch = asin(d.normalized().y)
			await T.sec(0.35)
		await T.till(func() -> bool: return q._cord != null and q._cord.visible, 5.0)
		if q._cord == null:
			T.ok(false, "%s: вязки нет" % k)
			continue
		var to: Transform3D = q._sk.global_transform.affine_inverse() * q._cord.global_transform
		var arms := []
		for e: float in [1.0, -1.0]:
			var a := Cords.their_arm(e)
			arms.append([[to * (a[0] as Vector3), to.basis * (a[1] as Vector3)], _tri(_arm(q._sk, "R" if e > 0.0 else "L"), Transform3D.IDENTITY)])
		var a1 := Cords.their_arm(1.0)
		var a2 := Cords.their_arm(-1.0)
		var g := _gap(to * Cords.winds(a1[0], a1[1], a2[0], a2[1], Cords.girth(q._sk), Cords.THEIR[1], Cords.THEIR[2], Cords.THEIR[3]), Cords.THEIR[3], arms)
		T.ok(q._cord.visible and int(g[2]) > 30 and float(g[1]) < LOOSE and float(g[0]) > -0.015, "житель %s: верёвка на коже, просвет от %.3f до %.3f, точек %d" % [k, g[0], g[1], g[2]])
		await T.shot("cu_man_" + k)
	P.set_physics_process(true)
	q.tied = false
	await T.sec(0.6)
	T.ok(q._cord == null, "развязали - верёвки нет")
	q.brain = null


class Pose extends Brain:
	var what := "idle"

	func drive(q: Person, _dt: float) -> Array:
		if what == "walk":
			q.state = "walk"
			return [Vector3(cos(Time.get_ticks_msec() * 0.0008), 0, sin(Time.get_ticks_msec() * 0.0008)), 0.5]
		q.state = what
		return [Vector3.ZERO, 0.0]
