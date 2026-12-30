class_name Bumps
extends RefCounted
## Земля у самых ног выпуклая по-настоящему: поверх куска ложится мелкая сетка, и её вершины подняты ядром
## по той же карте валунов, что рисует их вдали: камни, комья, бугры дороги и песка. Сама земля под ней опущена, поэтому стыков
## и щелей не видно. Ровной траве хватает своей сетки, кроме полосы у стен, где земля подступает к дому, см. Footing.

const CELL := 4.0
const REACH := 11.0  # дальше объём незаметно сходит на нет, шейдер узнаёт число из rock_near
const CAVE := 7.0  # под землёй камень со всех сторон, поэтому ближе
const FINE := 4  # на сколько делится сторона каменистого треугольника в полметра; у перекопанной земли сетка и так вдвое мельче
const SOFT := 3  # то же для земли и песка: бугры у них крупнее
const RIM := 6  # и у стены дома, где земля загибается к подошве
const THIN: Array[float] = [0.0156, 0.0230]  # метров на две точки экрана (Lens.even): дальше шести метров сетка вдвое реже, дальше восьми - ещё реже
const NEW := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT  # складка у стены

static var _known := false  # ядро уже знает высоты карты валунов
var foot := Footing.new()
var _land: Terrain
var _wait := 0.0
var _turn: Array = []  # куски, которые осталось обойти: по нескольку за кадр, чтобы не запинаться
var _tiled: Dictionary = {}  # номер узла куска -> узел: у кого уже лежат мелкие клетки
var _eye := Vector3.ZERO
var _reach := -2.0
var _flying: Dictionary = {}  # [номер сетки, клетка]
var _done: Array = []
var _lock := Mutex.new()


func _init(land: Terrain) -> void:
	_land = land
	if not _known:
		var pic: Image = (load("res://assets/tex/lumps.png") as Texture2D).get_image()
		if pic != null:  # без экрана картинок нет, там земля просто ровная
			_known = true
			pic.decompress()
			pic.clear_mipmaps()
			pic.convert(Image.FORMAT_RGBA8)
			var all := pic.get_data()
			var tall := PackedByteArray()
			tall.resize(all.size() / 4)
			for i in tall.size():
				tall[i] = all[i * 4 + 3]
			BuiltoWorld.set_lumps(tall, pic.get_width())


static func on() -> bool:
	return int(G.opt.get("quality", 1)) > 0


static func reach() -> float:
	return CAVE if G.player and G.player.deep > 4.0 else REACH


static func _far(at: Vector3, cell: Vector3i, eye: Vector3) -> float:
	var lo := at + Vector3(cell) * CELL
	return eye.distance_to(eye.clamp(lo, lo + Vector3.ONE * CELL))


## Запомнить в сетке куска, где в ней что. Зовётся в рабочем потоке и отдаёт сразу клетки у ног, чтобы яма от лопаты
## появилась уже с комьями, а не гладкой. parts - земля по видам, см. Terrain.KINDS.
static func prepare(w: BuiltoWorld, parts: Array, mesh: ArrayMesh, at: Vector3, part: bool, eye: Vector3, feet: Array) -> Array:
	var out := []
	var kinds := []
	for i in Terrain.KINDS.size():
		var land: Array = parts[i]
		if land.is_empty():
			continue
		var cells: Array = w.ground_cells(land, CELL)
		var fine := Vector3i(0, 0, RIM) if i == 0 else Vector3i(2, 2, RIM / 2) if part else Vector3i(FINE, SOFT, RIM)
		var kind := {"land": land, "cells": cells, "fine": fine, "name": Terrain.KINDS[i], "at": at, "bare": {}}
		kinds.append(kind)
		for c: Vector3i in cells:
			if _far(at, c, eye) > 7.0:
				continue
			var walls := Footing.near(feet, at + Vector3(c) * CELL, CELL)
			if i > 0 or not walls.is_empty():
				out.append_array(bake(w, kind, [c], walls))
	mesh.set_meta("kinds", kinds)
	return out


static func bake(w: BuiltoWorld, rock: Dictionary, cells: Array, walls: PackedFloat32Array) -> Array:
	var out := []
	var got: Array = w.relief(rock.land, cells, CELL, rock.fine, rock.at, walls) if not cells.is_empty() else []
	for i in got.size():
		var a: Array = got[i]
		if a.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = a[0]
		arr[Mesh.ARRAY_NORMAL] = a[1]
		arr[Mesh.ARRAY_COLOR] = a[2]
		arr[Mesh.ARRAY_TEX_UV] = a[3]
		arr[Mesh.ARRAY_TEX_UV2] = a[5]
		arr[Mesh.ARRAY_CUSTOM0] = a[6]
		arr[Mesh.ARRAY_CUSTOM1] = a[7]
		arr[Mesh.ARRAY_INDEX] = a[4]
		var m := ArrayMesh.new()
		var far := {}
		for k in THIN.size():
			if (a[8][k] as PackedInt32Array).size() < (a[4] as PackedInt32Array).size():
				far[THIN[k]] = a[8][k]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], far, Terrain.TURF | NEW)
		out.append([cells[i], m, rock.name, hash(walls)])
	return out


static func _key(name: String, c: Vector3i) -> String:
	return "%s%d_%d_%d" % [name, c.x, c.y, c.z]


## Поставить готовые клетки под кусок.
static func lay(mi: MeshInstance3D, tiles: Array) -> void:
	for t: Array in tiles:
		var key := _key(t[2], t[0])
		if mi.has_node(key):
			var old := mi.get_node(key)
			mi.remove_child(old)
			old.queue_free()
		var o := MeshInstance3D.new()
		o.name = key
		o.mesh = t[1]
		o.set_meta("cell", t[0])
		o.set_meta("walls", t[3])
		o.material_override = G.mat(str(t[2]) + ":fine")
		Shade.cast(o, false)
		mi.add_child(o)


## Раз в четверть секунды: каким клеткам появиться, каким исчезнуть. Сами куски обходит step.
func tick(eye: Vector3) -> void:
	_wait -= 0.25
	if _wait < 0.0 and on():
		_wait = 1.0
		var since := Laps.open()
		foot.tick(eye)
		Laps.shut(&"земля: опоры", since)
	_lock.lock()
	var got := _done
	_done = []
	_lock.unlock()
	for q: Array in got:
		_flying.erase(q[0])
		if (q[2] as Array).is_empty():
			q[3].bare[q[0][2]] = q[4]  # у стены здесь травы нет
		var mi: MeshInstance3D = instance_from_id(q[1])
		if mi != null and mi.mesh != null and mi.mesh.get_instance_id() == q[0][0]:
			lay(mi, q[2])
			if (q[2] as Array).is_empty():
				# Валун унесли, пень выкорчевали: лепить здесь больше нечего, а прежняя клетка с тёмным кругом ещё лежит.
				var old := mi.get_node_or_null(_key(q[0][1], q[0][2]))
				if old != null:
					mi.remove_child(old)
					old.queue_free()
	var r := reach() if on() else -1.0
	if r != _reach:
		_reach = r
		RenderingServer.global_shader_parameter_set("rock_near", maxf(r, 0.0))
	_eye = eye
	if not _turn.is_empty():
		return
	var seen := {}
	var c := Vector3i((eye / Terrain.CHUNK).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var q: Dictionary = _land._chunks.get(c + Vector3i(x, y, z), {})
				if q.is_empty():
					continue
				for p: Dictionary in [q] + (q.parts as Dictionary).values():
					if p.mi != null:
						seen[(p.mi as MeshInstance3D).get_instance_id()] = p.mi
	for id: int in _tiled:
		if is_instance_valid(_tiled[id]) and not seen.has(id):
			seen[id] = _tiled[id]
	_tiled.clear()
	_turn = seen.values()


## Каждый кадр: очередные куски, не дольше четверти миллисекунды.
func step() -> void:
	var began := Time.get_ticks_usec()
	while not _turn.is_empty() and Time.get_ticks_usec() - began < 250:
		var mi: Variant = _turn.pop_back()
		if is_instance_valid(mi):
			_around(mi, _eye, _reach)
			if (mi as Node).get_child_count() > 0:
				_tiled[(mi as Node).get_instance_id()] = mi


func _around(mi: MeshInstance3D, eye: Vector3, r: float) -> void:
	if mi.mesh == null:
		return
	var box := mi.mesh.get_aabb()
	box.position += mi.position
	if eye.distance_to(eye.clamp(box.position, box.end)) > r + 4.0 and mi.get_child_count() == 0:
		return
	for n: Node in mi.get_children():
		if n.has_meta("cell") and _far(mi.position, n.get_meta("cell"), eye) > r + 2.5:
			n.queue_free()
			mi.remove_child(n)
	for kind: Dictionary in mi.mesh.get_meta("kinds", []):
		_grow(mi, kind, eye, r)


func _grow(mi: MeshInstance3D, rock: Dictionary, eye: Vector3, r: float) -> void:
	var id := mi.mesh.get_instance_id()
	for c: Vector3i in rock.cells:
		if _far(mi.position, c, eye) >= r or _flying.has([id, rock.name, c]):
			continue
		# Клетка переделывается, когда рядом поставили или снесли дом.
		var walls := Footing.near(foot.list, mi.position + Vector3(c) * CELL, CELL)
		var o := mi.get_node_or_null(_key(rock.name, c))
		if o == null and rock.name == "turf" and (walls.is_empty() or rock.bare.get(c) == hash(walls)) or o != null and o.get_meta("walls") == hash(walls):
			continue
		var key := [id, rock.name, c]
		_flying[key] = true
		var w := G.world
		var node := mi.get_instance_id()
		G.job(func() -> void:
			var t := bake(w, rock, [c], walls)
			_lock.lock()
			_done.append([key, node, t, rock, hash(walls)])
			_lock.unlock(), false, mi.position + Vector3(c) * CELL)
