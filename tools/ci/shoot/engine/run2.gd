extends SceneTree
const T := 2
var fs: Array
var at := PackedInt32Array([0,0,0,0])
var bad := 0
func _initialize() -> void:
	fs = load("res://many.gd").all()
	warm()
	var th: Array[Thread] = []
	var gate := [0, 0]
	for k in T:
		var t := Thread.new()
		t.start(work.bind(k))
		th.append(t)
	for t in th: t.wait_to_finish()
	print("bad=", bad, " of ", fs.size())
	quit()
# встреча без замка: каждый пишет свою ячейку, ждёт чужую
var a0 := 0
var a1 := 0
func work(k: int) -> void:
	var s1 := "строка подлиннее, чтобы лежала в куче" + str(k)
	var s2 := " и вторая такая же" + str(k)
	var x1 := Transform3D(Basis.IDENTITY, Vector3(1, 2, 3))
	var x2 := Transform3D(Basis.IDENTITY, Vector3(3, 2, 1))
	for i in fs.size():
		var f: Callable = fs[i]
		var p: Variant = s1
		var q: Variant = s2
		var w := i % 3
		if w == 1:
			p = x1; q = x2
		elif w == 2:
			p = [s1]; q = [s2]
		if k == 0:
			a0 = i + 1
			while a1 < i + 1: pass
			for z in i % 7: pass
		else:
			a1 = i + 1
			while a0 < i + 1: pass
		var r: Variant = f.call(p, q)
		if w == 0 and (typeof(r) != TYPE_STRING or r != s1 + s2) or w == 1 and (typeof(r) != TYPE_TRANSFORM3D or r != x1 * x2) or w == 2 and (typeof(r) != TYPE_ARRAY or r.size() != 2):
			bad += 1
			print("мусор: ", i, " вид ", w, " тип ", typeof(r))
func warm() -> void:
	var x := Transform3D.IDENTITY
	for i in fs.size():
		var w := i % 3
		if w == 0: fs[i].call("а", "б")
		elif w == 1: fs[i].call(x, x)
		else: fs[i].call([1], [2])
