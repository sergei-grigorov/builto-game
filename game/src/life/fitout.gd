class_name Fitout
extends RefCounted
## Починка и достройка судна по детали: берут полный чертёж, смотрят, чего на судне нет или что проломлено, и ставят по нескольку штук за
## раз, пока у борта работают люди. Само судно остаётся тем же: ни груз, ни люди на нём никуда не деваются.

const CELL := 0.25
const STEPS := 18  # за столько раз ставят всё недостающее

var ship: Vehicle
var _todo: Array = []  # [деталь чертежа, место в осях судна, что снять]
var _same := {}  # номер детали в чертеже -> её номер на судне
var _by := 1


## rig_ - только рангоут, снасти и паруса. stage - до какой стадии постройки, см. Traders.parts.
func _init(s: Vehicle, plan: String, rig_: bool, stage := 3) -> void:
	ship = s
	var k: Build.Piece = s.bilge.keel_piece
	for p in s.parts if k == null else []:
		if p.data.get("form", "") == "keel":
			k = p  # голый набор без обшивки трюма ещё не имеет, и киля трюм не помнит
			break
	if k == null:
		return
	var have := {}
	for p in s.parts:
		(have.get_or_add(_key(p.item, p.data, p.xf.origin), []) as Array).append(p)
	var used := {}
	var lack := []
	for q: Build.Piece in Traders.parts(plan, stage):
		var xf := (k.xf * q.xf).orthonormalized()
		var old := _find(have, q, xf.origin, used)
		if old == null:
			if not rig_ or q.item == "mast" or Rig.soft(q) or q.fix in ["yard", "boom"]:
				lack.append([q, xf])
			continue
		used[old] = true
		if q.data.has("rid"):
			_same[int(q.data.rid)] = Rig.rid_of(old)
	for e: Array in lack:
		# Обломки доски, что стояла на этом месте.
		var q: Build.Piece = e[0]
		var stubs := [] if rig_ else _near(have, q, (e[1] as Transform3D).origin).filter(func(p: Build.Piece) -> bool: return not used.has(p))
		for p: Build.Piece in stubs:
			used[p] = true
		e.append(stubs)
	lack.sort_custom(func(a: Array, b: Array) -> bool:
		var x := _rank(a[0])
		var y := _rank(b[0])
		return x < y or x == y and (a[1] as Transform3D).origin.y < (b[1] as Transform3D).origin.y)
	_todo = lack
	_by = maxi(1, ceili(lack.size() / float(STEPS)))


static func _key(item: String, data: Dictionary, at: Vector3) -> Array:
	return [item, str(data.get("form", "")), Vector3i((at / CELL).round())]


## Та же деталь на том же месте. Проломленная доска короче: это уже не она.
static func _find(have: Dictionary, q: Build.Piece, at: Vector3, used: Dictionary) -> Build.Piece:
	for p: Build.Piece in _near(have, q, at):
		if not used.has(p) and (p.size - q.size).length() < 0.08 and (p.data.get("e", []) as Array).size() == (q.data.get("e", []) as Array).size() and _alike(p.data.get("e", []), q.data.get("e", [])):
			return p
	return null


static func _alike(a: Array, b: Array) -> bool:
	for i: int in [0, a.size() - 1] if not a.is_empty() else []:
		if absf(float(a[i]) - float(b[i])) > 0.05:
			return false
	return true


static func _near(have: Dictionary, q: Build.Piece, at: Vector3) -> Array:
	var c := Vector3i((at / CELL).round())
	var out := []
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				for p: Build.Piece in have.get([q.item, str(q.data.get("form", "")), c + Vector3i(x, y, z)], []):
					if p.xf.origin.distance_to(at) < 0.12:
						out.append(p)
	return out


## Что за чем ставят: набор, обшивка, палуба, прочее, а потом мачты, реи, снасти и паруса.
static func _rank(p: Build.Piece) -> int:
	if p.data.has("sail") or p.item == "sail":
		return 9
	if p.item == "mast":
		return 6
	if p.fix in ["yard", "boom"]:
		return 7
	if Rig.soft(p):
		return 8
	return int({"rib": 0, "beam": 1, "skin": 2, "deck": 3}.get(str(p.data.get("form", "")), 4))


func done() -> bool:
	return _todo.is_empty()


## Поставить следующие детали.
func step() -> void:
	for i in _by:
		if _todo.is_empty():
			return
		var e: Array = _todo.pop_front()
		var q: Build.Piece = e[0]
		for p: Build.Piece in e[2]:
			if p in ship.parts:
				ship._free_part(p, true)
		var data: Dictionary = _tie(q.data.duplicate(true), q.item == "line")
		ship._shape(ship._join(q.item, e[1], q.size, data))
		if i == 0:
			var at := ship.global_transform * (e[1] as Transform3D).origin
			G.snd.at("nail", at, -4.0)


## В чертеже детали ссылаются друг на друга по номерам: меняем их на номера того, что уже стоит на судне. См. Shipwright.again.
func _tie(d: Dictionary, line: bool) -> Dictionary:
	for k: String in ["keel", "mast", "of"]:
		if d.has(k):
			d[k] = _same.get(int(d[k]), d[k])
	if line:
		for k: String in ["a", "b"]:
			d[k][0] = _same.get(int(d[k][0]), d[k][0])
	return d
