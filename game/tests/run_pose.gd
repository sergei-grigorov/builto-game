extends RefCounted
## Поза скелета в ядре против прежнего счёта в скрипте: те же повороты, те же придержанные кадры - и во сколько обходится.

const STEP := 1.0 / 60.0
const REST: Array[Vector3] = [Vector3(0, 0.9, 0), Vector3(0, 0.2, 0), Vector3(0, 0.45, 0), Vector3(-0.2, 0.4, 0), Vector3(0.2, 0.4, 0), Vector3(-0.1, 0, 0), Vector3(0.1, 0, 0)]
const HOLD: Array[int] = [-1, 0, 1, 1, 1, 0, 0]  # таз, грудь, голова, руки, ноги


## Прежний счёт, строка в строку.
class Old:
	var sk: Skeleton3D
	var now: Array[Quaternion] = []
	var put: Array[Quaternion] = []
	var at: PackedVector3Array
	var stood: PackedVector3Array
	var fine := 0.0
	var late := false
	var moved := -1

	func pose(i: int, r: Vector3, k: float) -> void:
		var q := now[i].slerp(Quaternion.from_euler(r), k) if k < 1.0 else Quaternion.from_euler(r)
		now[i] = q
		if fine > 0.0 and moved != Engine.get_process_frames():
			if (q - put[i]).length_squared() < fine * fine * 0.25:
				late = true
				return
			moved = Engine.get_process_frames()
			settle()
		put[i] = q
		sk.set_bone_pose_rotation(i, q)

	func shift(i: int, v: Vector3, k: float) -> void:
		var p := at[i].lerp(REST[i] + v, k)
		at[i] = p
		if fine > 0.0 and moved != Engine.get_process_frames():
			if p.distance_squared_to(stood[i]) < fine * fine:
				late = true
				return
			moved = Engine.get_process_frames()
			settle()
		stood[i] = p
		sk.set_bone_pose_position(i, p)

	func settle() -> void:
		if not late:
			return
		late = false
		for i in now.size():
			if put[i] != now[i]:
				put[i] = now[i]
				sk.set_bone_pose_rotation(i, now[i])
			if stood[i] != at[i]:
				stood[i] = at[i]
				sk.set_bone_pose_position(i, at[i])

	func walk(k: float, hk: float, s: float, swing: float, a: float, run: float, leg: float, sole: float, look: float, tm: float, carry: int) -> void:
		shift(0, Vector3(0, -leg * (1.0 - cos(s * swing)) * a - sole, 0), k)
		pose(0, Vector3(-run * 0.08, -s * 0.06 * a, 0), k)
		for q: int in 2:
			pose(5 + q, Vector3(s * swing * a * (-1.0 if q == 1 else 1.0), 0, 0), k)
		pose(1, Vector3(0, s * 0.09 * a, 0), k)
		var calm := sin(tm * 1.7)
		for q: int in 2:
			var o := 1.0 if q == 1 else -1.0
			if carry:
				pose(3 + q, Vector3(2.35 if carry == 2 and q == 1 else 0.5 if carry == 2 else 1.15, 0, 0.10 * o), k)
				continue
			pose(3 + q, Vector3(s * o * swing * 0.95 * a + calm * 0.03, 0, (0.05 + calm * 0.025 + 0.06 * run) * o), k)
		pose(2, Vector3(sin(tm * 0.7) * 0.05 + run * 0.06, look - s * 0.06 * a, sin(tm * 0.43) * 0.03), hk)


static func _bones() -> Skeleton3D:
	var sk := Skeleton3D.new()
	for i in REST.size():
		sk.add_bone("b%d" % i)
		if HOLD[i] >= 0:
			sk.set_bone_parent(i, HOLD[i])
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, REST[i]))
	sk.reset_bone_poses()
	return sk


## [худшая разница поворота, худшая разница места, кадров, мкс прежде, мкс теперь]
static func compare(tree: SceneTree) -> Array:
	var a := _bones()
	var b := _bones()
	tree.root.add_child(a)
	tree.root.add_child(b)
	var old := Old.new()
	old.sk = a
	for i in REST.size():
		old.now.append(Quaternion.IDENTITY)
		old.put.append(Quaternion.IDENTITY)
	old.at = PackedVector3Array(REST)
	old.stood = PackedVector3Array(REST)
	var p := BuiltoPose.new()
	p.setup(b, PackedVector3Array(REST))
	p.track(PackedInt32Array([0, 5, 6, 1, 3, 4, 2]))
	var turn := 0.0
	var place := 0.0
	var was := 0
	var now := 0
	var n := 400
	for f in n:
		var fine: float = [0.0, 0.0008, 0.004, 0.02][f / 25 % 4]
		if old.late and fine < old.fine * 0.5:
			old.settle()
		old.fine = fine
		p.set_fine(fine)
		var go := 0.0 if f / 50 % 3 == 2 else 1.0
		var tm := f * STEP
		var k := 1.0 if f % 97 == 0 else 1.0 - exp(-STEP * 14.0)
		var args := [k, 1.0 - exp(-STEP * 5.0), sin(tm * 7.0) * go, 0.62, go, 0.3 * go, 0.65, 0.022, sin(tm) * 0.4, tm, f / 40 % 3]
		var u := Time.get_ticks_usec()
		old.walk(args[0], args[1], args[2], args[3], args[4], args[5], args[6], args[7], args[8], args[9], args[10])
		was += Time.get_ticks_usec() - u
		u = Time.get_ticks_usec()
		p.walk(args[0], args[1], args[2], args[3], args[4], args[5], args[6], args[7], args[8], args[9], args[10])
		now += Time.get_ticks_usec() - u
		for i in REST.size():
			turn = maxf(turn, (a.get_bone_pose_rotation(i) - b.get_bone_pose_rotation(i)).length() * 2.0)
			place = maxf(place, a.get_bone_pose_position(i).distance_to(b.get_bone_pose_position(i)))
		await tree.process_frame
	a.queue_free()
	b.queue_free()
	return [turn, place, n, float(was) / n, float(now) / n]


## Шаг целиком в ядре против того же счёта в скрипте: [худшая разница поворота, худшая разница места ноги в круге].
static func stride(tree: SceneTree) -> Array:
	var a := _bones()
	var b := _bones()
	tree.root.add_child(a)
	tree.root.add_child(b)
	var p := BuiltoPose.new()
	var q := BuiltoPose.new()
	for r: Array in [[p, a], [q, b]]:
		r[0].setup(r[1], PackedVector3Array(REST))
		r[0].track(PackedInt32Array([0, 5, 6, 1, 3, 4, 2]))
	var one := 1.0
	var two := 1.0
	var turn := 0.0
	var far := 0.0
	for f in 300:
		var dt: float = [STEP, STEP * 2.0, STEP * 3.0][f / 30 % 3]
		var sp: float = [0.0, 0.7, 1.6, 3.2, 5.0][f / 20 % 5]
		var tm := f * 0.05
		var snap := f % 71 == 0
		var go := clampf(sp / 0.9, 0.0, 1.0)
		var run_ := clampf((sp - 2.2) / 2.2, 0.0, 1.0)
		var swing := lerpf(0.55, 0.95, run_) * lerpf(0.6, 1.0, go)
		one = fmod(one + Limbs.turn(sp * dt, 0.65, swing), TAU)
		p.walk(1.0 if snap else 1.0 - exp(-dt * 14.0), 1.0 - exp(-dt * 5.0), sin(one), swing, go, run_, 0.65, 0.022, 0.2, tm, f / 40 % 3)
		two = q.stroll(dt, sp, two, snap, 0.65, 0.022, 0.2, tm, f / 40 % 3).x
		far = maxf(far, absf(angle_difference(one, two)))
		for i in REST.size():
			turn = maxf(turn, (a.get_bone_pose_rotation(i) - b.get_bone_pose_rotation(i)).length() * 2.0)
	a.queue_free()
	b.queue_free()
	return [turn, far]


func run(t: Node, _seed: int) -> void:
	var s := stride(t.get_tree())
	t.ok(s[0] < 0.002 and s[1] < 0.001, "шаг в ядре тот же: поворот до %.6f рад, нога в круге до %.6f рад" % s)
	var r: Array = await compare(t.get_tree())
	print("ПОЗА: прежний счёт %.2f мкс, в ядре %.2f мкс на человека" % [r[3], r[4]])
	t.ok(r[0] < 0.001 and r[1] < 0.0001, "поза идущего в ядре та же: поворот до %.6f рад, место до %.6f м за %d кадров" % [r[0], r[1], r[2]])
