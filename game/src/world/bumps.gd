class_name Bumps
extends RefCounted
## Каменистая земля у самых ног выпуклая по-настоящему: поверх куска ложится мелкая сетка, и её вершины поднимает шейдер
## по той же карте валунов, что рисует камень вдали. Сама земля под ней опущена, поэтому стыков и щелей не видно.

const CELL := 4.0
const REACH := 11.0  # дальше объём незаметно сходит на нет, шейдер узнаёт число из rock_near
const CAVE := 7.0  # под землёй камень со всех сторон, поэтому ближе
const FINE := 4  # на сколько делится сторона треугольника в полметра; у перекопанной земли сетка и так вдвое мельче

var _land: Terrain
var _reach := -2.0
var _flying: Dictionary = {}  # [номер сетки, клетка]
var _done: Array = []
var _lock := Mutex.new()


func _init(land: Terrain) -> void:
	_land = land


static func on() -> bool:
	return int(G.opt.get("quality", 1)) > 0


static func reach() -> float:
	return CAVE if G.player and G.player.deep > 4.0 else REACH


static func _far(at: Vector3, cell: Vector3i, eye: Vector3) -> float:
	var lo := at + Vector3(cell) * CELL
	return eye.distance_to(eye.clamp(lo, lo + Vector3.ONE * CELL))


## Запомнить в сетке куска, где в ней камень. Зовётся в рабочем потоке; near - сразу и клетки у ног, чтобы яма от лопаты
## появилась уже с камнями, а не гладкой.
static func prepare(w: BuiltoWorld, land: Array, mesh: ArrayMesh, at: Vector3, part: bool, eye: Vector3) -> Array:
	if land.is_empty():
		return []
	var cells: Array = w.rocky_cells(land, CELL)
	if cells.is_empty():
		return []
	mesh.set_meta("rock", {"land": land, "cells": cells, "fine": FINE if not part else 2})
	var close: Array = []
	for c: Vector3i in cells:
		if _far(at, c, eye) < 7.0:
			close.append(c)
	return bake(w, mesh.get_meta("rock"), close)


static func bake(w: BuiltoWorld, rock: Dictionary, cells: Array) -> Array:
	var out := []
	var got: Array = w.relief(rock.land, cells, CELL, rock.fine) if not cells.is_empty() else []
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
		arr[Mesh.ARRAY_INDEX] = a[4]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Terrain.TURF)
		out.append([cells[i], m])
	return out


## Поставить готовые клетки под кусок.
static func lay(mi: MeshInstance3D, tiles: Array) -> void:
	for t: Array in tiles:
		var key := "rock%d_%d_%d" % [t[0].x, t[0].y, t[0].z]
		if mi.has_node(key):
			continue
		var o := MeshInstance3D.new()
		o.name = key
		o.mesh = t[1]
		o.set_meta("cell", t[0])
		o.material_override = G.mat("terrain:rock")
		o.sorting_offset = 40.0  # сначала камни, потом земля под ними: закрытое не красится дважды
		Shade.cast(o, false)
		mi.add_child(o)


## Раз в четверть секунды: каким клеткам появиться, каким исчезнуть.
func tick(eye: Vector3) -> void:
	_lock.lock()
	var got := _done
	_done = []
	_lock.unlock()
	for q: Array in got:
		_flying.erase(q[0])
		var mi: MeshInstance3D = instance_from_id(q[1])
		if mi != null and mi.mesh != null and mi.mesh.get_instance_id() == q[0][0]:
			lay(mi, q[2])
	var r := reach() if on() else -1.0
	if r != _reach:
		_reach = r
		RenderingServer.global_shader_parameter_set("rock_near", maxf(r, 0.0))
	for q: Dictionary in _land._chunks.values():
		_around(q, eye, r)
		for i: Vector3i in q.parts:
			_around(q.parts[i], eye, r)


func _around(q: Dictionary, eye: Vector3, r: float) -> void:
	var mi: MeshInstance3D = q.mi
	if mi == null or mi.mesh == null or not mi.mesh.has_meta("rock"):
		return
	var box := mi.mesh.get_aabb()
	box.position += mi.position
	if eye.distance_to(eye.clamp(box.position, box.end)) > r + 4.0 and mi.get_child_count() == 0:
		return
	var rock: Dictionary = mi.mesh.get_meta("rock")
	var id := mi.mesh.get_instance_id()
	for n: Node in mi.get_children():
		if n.has_meta("cell") and _far(mi.position, n.get_meta("cell"), eye) > r + 2.5:
			n.queue_free()
			mi.remove_child(n)
	var need: Array = []
	for c: Vector3i in rock.cells:
		if _far(mi.position, c, eye) < r and not _flying.has([id, c]) and not mi.has_node("rock%d_%d_%d" % [c.x, c.y, c.z]):
			need.append(c)
	if need.is_empty():
		return
	for c: Vector3i in need:
		var key := [id, c]
		_flying[key] = true
		var w := G.world
		var node := mi.get_instance_id()
		G.job(func() -> void:
			var t := bake(w, rock, [c])
			_lock.lock()
			_done.append([key, node, t])
			_lock.unlock())
