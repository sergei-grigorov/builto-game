class_name Remains
## Как убывает туша: сперва уходят ноги, от каждой остаётся голая кость, потом мясо с боков - и проступают рёбра.
## Последний кусок - и лежит один остов с черепом: его собирают или выбрасывают.

const BONE := Color("efe3c6")
const SHADE := Color("cdbb94")
const ORDER: Array[String] = ["br", "fl", "bl", "fr"]


static func full(kind: String) -> int:
	var d: Dictionary = Species.ALL[kind]
	return maxi(1, int(d.get("meat", 0)) + int(d.get("poultry", 0)))


## left - сколько мяса осталось, 0..1. Поза ног у туши к этому времени уже не меняется.
static func dress(sk: Limbs, left: float) -> void:
	var gone := clampi(ceili((1.0 - left) * 8.0 - 0.01), 0, 4) if left > 0.0 else 4
	var girth := clampf(left / 0.5, 0.0, 1.0)
	var old := sk.get_node_or_null("Bones")
	if old:
		old.free()
	for b: String in sk.names:
		sk.set_bone_pose_scale(sk._idx[b], Vector3.ONE)
	if gone == 0:
		return
	var s := Shaped.Soup.new()
	for i in gone:
		_leg(s, sk, ORDER[i])
	if girth < 1.0:
		_frame(s, sk, left <= 0.0)
	var n := MeshInstance3D.new()
	n.name = "Bones"
	n.mesh = Shaped.to_mesh(s)
	n.material_override = G.mat("solid")
	Shade.cast(n, true)
	sk.add_child(n)
	for i in gone:
		sk.set_bone_pose_scale(sk._idx[ORDER[i] + "1"], Vector3.ONE * 0.001)
	if left <= 0.0:
		sk.set_bone_pose_scale(sk._idx["root"], Vector3.ONE * 0.001)
	elif girth < 1.0:
		# Худеет поперёк, а голова, хвост и оставшиеся ноги остаются своего размера.
		var k := lerpf(0.46, 1.0, girth)
		var thin := Vector3(k, k, 1.0)
		sk.set_bone_pose_scale(sk._idx["root"], thin)
		for b: String in ["tail", "bl1", "br1"]:
			if sk.get_bone_pose_scale(sk._idx[b]).x > 0.5:
				sk.set_bone_pose_scale(sk._idx[b], Vector3(1.0 / k, 1.0 / k, 1.0))


static func _knob(s: Shaped.Soup, p: Vector3, r: float) -> void:
	Props.bar(s, p - Vector3(r, 0, 0), p + Vector3(r, 0, 0), r, r, SHADE)


static func _leg(s: Shaped.Soup, sk: Limbs, q: String) -> void:
	var a := sk.get_bone_global_pose(sk._idx[q + "1"]).origin
	var k := sk.get_bone_global_pose(sk._idx[q + "2"])
	var b := k.origin
	var c := b + k.basis.orthonormalized() * Vector3(0, -a.distance_to(b) * 0.85, 0)
	var t := maxf(0.012, a.distance_to(b) * 0.10)
	Props.bar(s, a, b, t, t, BONE)
	Props.bar(s, b, c, t * 0.85, t * 0.85, BONE)
	for p: Vector3 in [a, b, c]:
		_knob(s, p, t * 1.6)


## Хребет, рёбра и таз. bare - мяса не осталось совсем: виден и череп.
static func _frame(s: Shaped.Soup, sk: Limbs, bare: bool) -> void:
	var root := sk.joint("root")
	var chest := sk.joint("chest")
	var fore := (chest - root).normalized()
	var side := fore.cross(Vector3.UP).normalized()
	var w := absf((sk.joint("bl1") - root).dot(side)) * 1.28
	var r := maxf(absf(root.y - sk.joint("bl1").y) * 2.6, w * 0.8)
	var t := maxf(0.010, w * 0.10)
	var len := root.distance_to(chest)
	var a := root - fore * len * 0.30 + Vector3(0, r * 0.62, 0)
	var b := chest + fore * len * 0.55 + Vector3(0, r * 0.62, 0)
	Props.bar(s, a, b, t * 1.3, t * 1.3, BONE)
	for i in 7:
		_knob(s, a.lerp(b, (i + 0.5) / 7.0) + Vector3(0, t * 1.2, 0), t * 0.8)
	for i in 5:
		var o := a.lerp(b, 0.42 + i * 0.125)
		var big := 1.0 - 0.10 * absf(i - 1.5)
		for e: float in [-1.0, 1.0]:
			var q := [o, o + side * e * w * 0.86 * big - Vector3(0, r * 0.28, 0), o + side * e * w * 0.94 * big - Vector3(0, r * 0.95, 0), o + side * e * w * 0.38 * big - Vector3(0, r * 1.42 * big, 0) + fore * len * 0.05]
			for j in 3:
				Props.bar(s, q[j], q[j + 1], t * 0.75, t * 0.55, BONE if j != 1 else SHADE.lerp(BONE, 0.5))
	Props.bar(s, a.lerp(b, 0.45) - Vector3(0, r * 1.42, 0), a.lerp(b, 0.96) - Vector3(0, r * 1.36, 0), t * 0.9, t * 0.6, SHADE)
	for e: float in [-1.0, 1.0]:
		Props.bar(s, a + fore * len * 0.12, a + side * e * w * 0.7 - Vector3(0, r * 0.75, 0), t * 1.7, t * 0.9, BONE)
	if not bare:
		return
	var h := sk.joint("head")
	var n := sk.joint("neck")
	Props.bar(s, b, n, t * 1.1, t * 1.1, BONE)
	Props.bar(s, n, h, t * 1.1, t * 1.1, BONE)
	var hs := maxf(0.030, w * 0.42)
	var skull := h + fore * hs * 0.9
	Props.bar(s, skull - fore * hs, skull + fore * hs * 0.8, hs * 0.85, hs * 0.80, BONE)
	Props.bar(s, skull + fore * hs * 0.6 - Vector3(0, hs * 0.25, 0), skull + fore * hs * 2.1 - Vector3(0, hs * 0.35, 0), hs * 0.52, hs * 0.42, SHADE.lerp(BONE, 0.6))
	for e: float in [-1.0, 1.0]:
		Props.bar(s, skull + side * e * hs * 0.80 + fore * hs * 0.25, skull + side * e * hs * 0.92 + fore * hs * 0.25, hs * 0.26, hs * 0.30, Color("4a3b30"))
