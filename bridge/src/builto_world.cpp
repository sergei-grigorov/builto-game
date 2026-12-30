#include "builto_world.hpp"

#include "builto/neat.hpp"
#include "builto/noise.hpp"
#include "builto/relief.hpp"
#include "builto/thin.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <godot_cpp/core/class_db.hpp>

using namespace godot;

namespace builto::bridge {
namespace {

Array to_arrays(const MeshData& m) {
    Array out;
    if (m.idx.empty())
        return out;
    const auto n = static_cast<int64_t>(m.pos.size() / 3);
    PackedVector3Array p, nr;
    PackedColorArray c;
    PackedVector2Array uv, uv2;
    PackedInt32Array idx;
    p.resize(n);
    nr.resize(n);
    c.resize(n);
    uv.resize(n);
    uv2.resize(n);
    idx.resize(static_cast<int64_t>(m.idx.size()));
    // Указатели берём один раз: каждый ptrw() - вызов через границу движка.
    Vector3 *pp = p.ptrw(), *pn = nr.ptrw();
    Color* pc = c.ptrw();
    Vector2 *pu = uv.ptrw(), *pv = uv2.ptrw();
    for (std::size_t q = 0; q < static_cast<std::size_t>(n); ++q) {
        pp[q] = Vector3(m.pos[q * 3], m.pos[q * 3 + 1], m.pos[q * 3 + 2]);
        pn[q] = Vector3(m.nrm[q * 3], m.nrm[q * 3 + 1], m.nrm[q * 3 + 2]);
        pc[q] = Color(m.col[q * 4], m.col[q * 4 + 1], m.col[q * 4 + 2], m.col[q * 4 + 3]);
        pu[q] = Vector2(m.uv[q * 2], m.uv[q * 2 + 1]);
        pv[q] = Vector2(m.uv2[q * 2], m.uv2[q * 2 + 1]);
    }
    std::memcpy(idx.ptrw(), m.idx.data(), m.idx.size() * sizeof(std::int32_t));
    out.push_back(p);
    out.push_back(nr);
    out.push_back(c);
    out.push_back(uv);
    out.push_back(idx);
    PackedByteArray turf;
    turf.resize(static_cast<int64_t>(m.turf.size()));
    std::memcpy(turf.ptrw(), m.turf.data(), m.turf.size());
    out.push_back(uv2);
    out.push_back(turf);
    return out;
}

/// Обратно из массивов движка: то, что отдал to_arrays.
MeshData from_arrays(const Array& a) {
    MeshData m;
    if (a.size() < 7)
        return m;
    const PackedVector3Array p = a[0], nr = a[1];
    const PackedColorArray c = a[2];
    const PackedVector2Array uv = a[3], uv2 = a[5];
    const PackedInt32Array idx = a[4];
    const PackedByteArray turf = a[6];
    const auto n = static_cast<std::size_t>(p.size());
    m.pos.resize(n * 3);
    m.nrm.resize(n * 3);
    m.col.resize(n * 4);
    m.uv.resize(n * 2);
    m.uv2.resize(n * 2);
    const Vector3 *pp = p.ptr(), *pn = nr.ptr();
    const Color* pc = c.ptr();
    const Vector2 *pu = uv.ptr(), *pv = uv2.ptr();
    for (std::size_t q = 0; q < n; ++q) {
        for (int k = 0; k < 3; ++k) {
            m.pos[q * 3 + static_cast<std::size_t>(k)] = pp[q][k];
            m.nrm[q * 3 + static_cast<std::size_t>(k)] = pn[q][k];
        }
        for (int k = 0; k < 4; ++k)
            m.col[q * 4 + static_cast<std::size_t>(k)] = pc[q][k];
        for (int k = 0; k < 2; ++k) {
            m.uv[q * 2 + static_cast<std::size_t>(k)] = pu[q][k];
            m.uv2[q * 2 + static_cast<std::size_t>(k)] = pv[q][k];
        }
    }
    m.idx.assign(idx.ptr(), idx.ptr() + idx.size());
    m.turf.assign(turf.ptr(), turf.ptr() + turf.size());
    return m;
}

PackedInt32Array to_ints(const std::vector<std::int32_t>& from) {
    PackedInt32Array idx;
    idx.resize(static_cast<int64_t>(from.size()));
    std::memcpy(idx.ptrw(), from.data(), from.size() * sizeof(std::int32_t));
    return idx;
}

/// Порядок треугольников для показа, см. builto::neat.
PackedInt32Array rowed(const std::vector<std::int32_t>& idx, const MeshData& m) {
    return to_ints(builto::neat(idx, m.pos.size() / 3));
}

/// Часть сетки: треугольники одного вида.
MeshData pick(const MeshData& m, const std::vector<builto::Cover>& is, builto::Cover want) {
    MeshData out;
    std::vector<std::int32_t> at(m.pos.size() / 3, -1);
    for (std::size_t t = 0; t < is.size(); ++t) {
        if (is[t] != want)
            continue;
        for (std::size_t k = 0; k < 3; ++k) {
            const auto v = static_cast<std::size_t>(m.idx[t * 3 + k]);
            if (at[v] < 0) {
                at[v] = static_cast<std::int32_t>(out.pos.size() / 3);
                auto copy = [v](const auto& from, auto& to, std::size_t n) {
                    to.insert(to.end(), from.begin() + static_cast<std::ptrdiff_t>(v * n),
                              from.begin() + static_cast<std::ptrdiff_t>((v + 1) * n));
                };
                copy(m.pos, out.pos, 3);
                copy(m.nrm, out.nrm, 3);
                copy(m.col, out.col, 4);
                copy(m.uv, out.uv, 2);
                copy(m.uv2, out.uv2, 2);
                copy(m.turf, out.turf, 4);
            }
            out.idx.push_back(at[v]);
        }
    }
    return out;
}

/// Сетка для показа, по видам земли (Cover): каждый рисует свой шейдер, у каждого - две прореженные
/// для дали. Последней идёт россыпь для столкновений. wide - на сколько шагов сетки отступить от
/// края травы. Рядом с прежним списком треугольников - он же в порядке для показа: по прежнему
/// считают руду и мелкую землю у ног, и меняться им незачем.
Array to_view(const MeshData& m, int wide) {
    Array out;
    if (m.idx.empty())
        return out;
    const std::vector<builto::Cover> is = builto::covers(m, wide);
    using enum builto::Cover;
    for (const builto::Cover want : {turf, bare, edge, rock, rest}) {
        const MeshData part = pick(m, is, want);
        Array a = to_arrays(part);
        Array far;
        if (!a.is_empty()) {
            a.resize(7);
            for (const auto& t : thin(part, {0.03F, 0.07F})) {
                far.push_back(rowed(t, part));
            }
            a.push_back(far);
            a.push_back(rowed(part.idx, part));
        }
        out.push_back(a);
    }
    PackedVector3Array soup;
    soup.resize(static_cast<int64_t>(m.idx.size()));
    Vector3* ps = soup.ptrw();
    for (std::size_t i = 0; i < m.idx.size(); ++i) {
        const auto v = static_cast<std::size_t>(m.idx[i]) * 3;
        ps[i] = Vector3(m.pos[v], m.pos[v + 1], m.pos[v + 2]);
    }
    out.push_back(soup);
    return out;
}

Dictionary to_dict(const EditResult& r) {
    Dictionary d;
    PackedFloat32Array vol;
    vol.resize(M_COUNT);
    for (int i = 0; i < M_COUNT; ++i)
        vol.set(i, r.removed[static_cast<std::size_t>(i)]);
    Array chunks;
    for (const ChunkKey& k : r.chunks)
        chunks.push_back(Vector3i(k.x, k.y, k.z));
    Array parts;
    for (const ChunkKey& k : r.parts)
        parts.push_back(Vector3i(k.x, k.y, k.z));
    d["parts"] = parts;
    d["removed"] = vol;
    d["chunks"] = chunks;
    d["blocked"] = r.blocked;
    d["cut"] = r.cut;
    return d;
}

float f(double v) {
    return static_cast<float>(v);
}
Vec3 v3(Vector3 p) {
    return {p.x, p.y, p.z};
}

} // namespace

void BuiltoWorld::setup(int64_t seed, int version) {
    world_ = std::make_unique<World>(static_cast<std::uint32_t>(seed), version);
}
Array BuiltoWorld::build_chunk(Vector3i k) const {
    return to_view(world_->build_chunk({k.x, k.y, k.z}), world_->soft() ? 1 : 0);
}
Array BuiltoWorld::build_part(Vector3i k) const {
    return to_view(world_->build_part({k.x, k.y, k.z}), world_->soft() ? 4 : 0);
}
Array BuiltoWorld::ground_cells(const Array& land, double cell) const {
    Array out;
    for (const ChunkKey& k : builto::ground_cells(from_arrays(land), f(cell)))
        out.push_back(Vector3i(k.x, k.y, k.z));
    return out;
}
namespace {
builto::Lumps lumps; // одна на всю игру: задаётся до первого куска земли
}

void BuiltoWorld::set_lumps(const PackedByteArray& height, int size) {
    if (height.size() == static_cast<int64_t>(size) * size)
        lumps = builto::Lumps(std::vector<std::uint8_t>(height.ptr(), height.ptr() + height.size()),
                              size);
}

Array BuiltoWorld::relief(const Array& land, const Array& cells, double cell, Vector3i fine,
                          Vector3 at, const PackedFloat32Array& walls) const {
    const MeshData m = from_arrays(land);
    std::vector<builto::Wall> w;
    for (int64_t i = 0; i + 9 < walls.size(); i += 10)
        w.push_back({walls[i], walls[i + 1], walls[i + 2], walls[i + 3], walls[i + 4], walls[i + 5],
                     walls[i + 6], walls[i + 7], walls[i + 8], walls[i + 9]});
    Array out;
    for (int64_t i = 0; i < cells.size(); ++i) {
        const Vector3 lo = Vector3(static_cast<Vector3i>(cells[i])) * f(cell);
        const Vector3 hi = lo + Vector3(f(cell), f(cell), f(cell));
        const builto::Relief r =
            builto::relief(m, v3(lo), v3(hi), {fine.x, fine.y, fine.z}, v3(at), w, lumps);
        Array a = to_arrays(r.mesh);
        if (!a.is_empty()) {
            PackedByteArray made;
            made.resize(static_cast<int64_t>(r.made.size()));
            std::memcpy(made.ptrw(), r.made.data(), r.made.size());
            a[4] = rowed(r.mesh.idx, r.mesh);
            a.push_back(made);
            a.push_back(Array::make(rowed(r.half, r.mesh), rowed(r.rare, r.mesh)));
        }
        out.push_back(a);
    }
    return out;
}
bool BuiltoWorld::split(Vector3i k) const {
    return world_->split({k.x, k.y, k.z});
}
Array BuiltoWorld::build_far(double x, double z, double size, int res) const {
    const MeshData m = world_->build_far(f(x), f(z), f(size), res);
    Array a = to_arrays(m);
    if (!a.is_empty()) {
        a.push_back(Array());
        a.push_back(rowed(m.idx, m)); // тем же местом, что у куска, см. to_view
    }
    return a;
}
Dictionary BuiltoWorld::column(double x, double z) const {
    const Column c = world_->gen().column(f(x), f(z));
    Dictionary d;
    d["height"] = c.height;
    d["temp"] = c.temp;
    d["moist"] = c.moist;
    d["rock"] = c.rock;
    d["river"] = c.river;
    d["salt"] = c.salt;
    d["table"] = c.table;
    d["lava"] = c.lava;
    d["biome"] = c.biome;
    return d;
}
double BuiltoWorld::height(double x, double z) const {
    return world_->height(f(x), f(z));
}
int BuiltoWorld::biome(double x, double z) const {
    return world_->gen().column(f(x), f(z)).biome;
}
Color BuiltoWorld::color(double x, double z) const {
    const Rgb c = world_->gen().ground_color(f(x), f(z), world_->gen().column(f(x), f(z)), 0);
    return Color(c.r, c.g, c.b);
}
double BuiltoWorld::density(Vector3 p) const {
    return world_->density(p.x, p.y, p.z);
}
/// Заслон куска земли: самая редкая сетка каждого вида, утопленная в породу на sink. Треугольник
/// берём, когда в породе и углы его, и середина, и середины сторон. land - ответ build_chunk,
/// возвращает [точки, тройки], см. Cover.land.
Array BuiltoWorld::land_cover(Vector3 org, const Array& land, double sink, double firm) const {
    constexpr int64_t kinds = 5;
    PackedVector3Array out;
    PackedInt32Array idx;
    // Короб с запасом: сетка куска на полметра заходит к соседям, а заслон ещё утоплен.
    const Vector3 lo = org - Vector3(1, 1, 1), hi = org + Vector3(CHUNK + 1, CHUNK + 1, CHUNK + 1);
    World::Probe probe(*world_, v3(lo), v3(hi));
    const auto solid = [&](Vector3 p) {
        const Vector3 q = org + p;
        return static_cast<double>(probe.density(q.x, q.y, q.z)) > firm;
    };
    for (int64_t i = 0; i < std::min(land.size(), kinds); ++i) {
        const Array part = land[i];
        if (part.is_empty())
            continue;
        PackedInt32Array thin = part[4];
        if (part.size() > 7) {
            const Array far = part[7];
            for (int64_t k = 0; k < far.size(); ++k) {
                const PackedInt32Array q = far[k];
                if (!q.is_empty() && q.size() < thin.size())
                    thin = q;
            }
        }
        const PackedVector3Array pos = part[0], nrm = part[1];
        const Vector3 *pp = pos.ptr(), *pn = nrm.ptr();
        const std::int32_t* pt = thin.ptr();
        // Вершина ядра -> наша, -1 - в воздухе, -2 - ещё не смотрели.
        std::vector<std::int32_t> at(static_cast<std::size_t>(pos.size()), -2);
        std::vector<Vector3> v;
        std::vector<std::int32_t> made;
        const auto base = static_cast<std::int32_t>(out.size());
        for (int64_t t = 0; t + 2 < thin.size(); t += 3) {
            std::int32_t tri[3];
            for (int e = 0; e < 3; ++e) {
                const std::int32_t o = pt[t + e];
                std::int32_t& to = at[static_cast<std::size_t>(o)];
                if (to == -2) {
                    const Vector3 q = pp[o] - pn[o] * f(sink);
                    to = -1;
                    if (solid(q)) {
                        to = static_cast<std::int32_t>(v.size());
                        v.push_back(q);
                    }
                }
                tri[e] = to;
            }
            if (tri[0] < 0 || tri[1] < 0 || tri[2] < 0)
                continue;
            const Vector3 a = v[static_cast<std::size_t>(tri[0])];
            const Vector3 b = v[static_cast<std::size_t>(tri[1])];
            const Vector3 c = v[static_cast<std::size_t>(tri[2])];
            if (solid((a + b + c) / 3.0F) && solid((a + b) * 0.5F) && solid((b + c) * 0.5F) &&
                solid((c + a) * 0.5F))
                for (const std::int32_t e : tri)
                    made.push_back(base + e);
        }
        out.resize(base + static_cast<int64_t>(v.size()));
        std::copy(v.begin(), v.end(), out.ptrw() + base);
        const int64_t had = idx.size();
        idx.resize(had + static_cast<int64_t>(made.size()));
        std::copy(made.begin(), made.end(), idx.ptrw() + had);
    }
    return Array::make(idx.is_empty() ? PackedVector3Array() : out, idx);
}
int BuiltoWorld::material(Vector3 p) const {
    return world_->material(p.x, p.y, p.z);
}
double BuiltoWorld::surface(double x, double z, double from) const {
    return world_->surface(f(x), f(z), f(from));
}
bool BuiltoWorld::hollow(double x, double z, double deep) const {
    return world_->hollow(f(x), f(z), f(deep));
}
double BuiltoWorld::top(double x, double z) const {
    return world_->top(f(x), f(z));
}
Dictionary BuiltoWorld::dent(Vector3 p, double r, double deep) {
    return to_dict(world_->dent(v3(p), f(r), f(deep)));
}

Dictionary BuiltoWorld::dig(Vector3 p, double r, double max_hard, double squash) {
    return to_dict(world_->dig(v3(p), f(r), f(max_hard), f(squash)));
}
Dictionary BuiltoWorld::pour(Vector3 p, double volume, int mat) {
    return to_dict(world_->pour(v3(p), f(volume), static_cast<Mat>(mat)));
}
Dictionary BuiltoWorld::pack(Vector3 p, double r) {
    return to_dict(world_->pack(v3(p), f(r)));
}
Dictionary BuiltoWorld::paint(Vector3 p, double r, int mat) {
    return to_dict(world_->paint(v3(p), f(r), static_cast<Mat>(mat)));
}
void BuiltoWorld::set_roads(int id, const PackedFloat32Array& data) {
    world_->set_roads(id, std::vector<float>(data.ptr(), data.ptr() + data.size()));
}
void BuiltoWorld::set_soft(bool on) {
    world_->set_soft(on);
}
PackedFloat32Array BuiltoWorld::cobbles(int cx, int cz) const {
    const std::vector<float> v = world_->cobbles(cx, cz);
    PackedFloat32Array out;
    out.resize(static_cast<int64_t>(v.size()));
    std::copy(v.begin(), v.end(), out.ptrw());
    return out;
}
PackedByteArray BuiltoWorld::lawn(int cx, int cz) const {
    const std::vector<std::uint8_t> v = world_->lawn(cx, cz);
    PackedByteArray out;
    out.resize(static_cast<int64_t>(v.size()));
    std::copy(v.begin(), v.end(), out.ptrw());
    return out;
}
Array BuiltoWorld::rims(int cx, int cz) const {
    return to_arrays(world_->rims(cx, cz));
}
double BuiltoWorld::road(double x, double z) const {
    return world_->road(f(x), f(z));
}
Dictionary BuiltoWorld::roof(Vector3 p) const {
    const Roof r = world_->roof(v3(p));
    Dictionary d;
    d["found"] = r.found;
    d["pos"] = Vector3(r.x, r.y, r.z);
    d["span"] = r.span;
    d["limit"] = r.limit;
    d["thick"] = r.thick;
    d["floor"] = r.floor;
    d["mat"] = r.mat;
    return d;
}
double BuiltoWorld::water_level(double x, double z) const {
    return world_->water_level(f(x), f(z));
}
Array BuiltoWorld::flood(double x, double z, double r) {
    Array out;
    for (const ChunkKey& k : world_->flood(f(x), f(z), f(r)))
        out.push_back(Vector2i(k.x, k.z));
    return out;
}
PackedFloat32Array BuiltoWorld::water_tile(int cx, int cz) const {
    PackedFloat32Array out;
    for (const WaterQuad& q : world_->water_tile(cx, cz)) {
        out.push_back(q.x);
        out.push_back(q.z);
        out.push_back(q.level);
        out.push_back(q.size);
        for (const float d : q.depth)
            out.push_back(d);
        for (const float d : q.shore)
            out.push_back(d);
    }
    return out;
}
PackedFloat32Array BuiltoWorld::scatter(int cx, int cz, double size) const {
    auto list = world_->gen().scatter(cx, cz, f(size));
    // На дороге ничего не растёт.
    std::erase_if(list, [this](const Scatter& s) { return world_->on_road(s); });
    PackedFloat32Array out;
    out.resize(static_cast<int64_t>(list.size()) * 8);
    float* w = out.ptrw();
    for (const Scatter& s : list) {
        *w++ = s.x;
        *w++ = s.y;
        *w++ = s.z;
        *w++ = s.scale;
        *w++ = s.angle;
        *w++ = s.tint;
        *w++ = static_cast<float>(s.kind);
        *w++ = static_cast<float>(s.id & 0xFFFFFFU); // целиком помещается в float
    }
    return out;
}
PackedFloat32Array BuiltoWorld::groves(int cx, int cz, double size) const {
    PackedFloat32Array out;
    for (const Scatter& s : world_->gen().groves(cx, cz, f(size)))
        for (const float v : {s.x, s.y, s.z, s.scale, s.angle, static_cast<float>(s.kind)})
            out.push_back(v);
    return out;
}
PackedByteArray BuiltoWorld::render_map(double x, double z, double mpp, int size) const {
    PackedByteArray out;
    out.resize(static_cast<int64_t>(size) * size * 3);
    std::uint8_t* w = out.ptrw();
    const Generator& g = world_->gen();
    for (int j = 0; j < size; ++j)
        for (int i = 0; i < size; ++i) {
            const float px = f(x + (i - size * 0.5) * mpp), pz = f(z + (j - size * 0.5) * mpp);
            const Column c = g.column(px, pz);
            Rgb r = c.height < 0 ? Rgb{0.36F + c.height * 0.006F, 0.72F + c.height * 0.006F,
                                       0.86F + c.height * 0.004F}
                                 : g.ground_color(px, pz, c, 0.05F);
            if (c.lava > -900)
                r = {0.95F, 0.35F, 0.1F};
            const float k = std::clamp(
                1 - (c.height - g.height(px + f(mpp), pz + f(mpp))) * 0.35F / f(mpp), 0.6F, 1.25F);
            for (const float v : {r.r, r.g, r.b})
                *w++ = static_cast<std::uint8_t>(clamp01(v * k) * 255);
        }
    return out;
}
PackedFloat32Array BuiltoWorld::grass(int cx, int cz, int count) const {
    const auto v = world_->grass(cx, cz, count);
    PackedFloat32Array out;
    out.resize(static_cast<int64_t>(v.size()));
    if (!v.empty())
        std::memcpy(out.ptrw(), v.data(), v.size() * sizeof(float));
    return out;
}
Array BuiltoWorld::edited() const {
    Array out;
    for (const ChunkKey& k : world_->edited())
        out.push_back(Vector3i(k.x, k.y, k.z));
    return out;
}
PackedByteArray BuiltoWorld::save_chunk(Vector3i k) const {
    const auto d = world_->save_chunk({k.x, k.y, k.z});
    PackedByteArray out;
    out.resize(static_cast<int64_t>(d.size()));
    if (!d.empty())
        std::memcpy(out.ptrw(), d.data(), d.size());
    return out;
}
void BuiltoWorld::load_chunk(Vector3i k, const PackedByteArray& data) {
    world_->load_chunk({k.x, k.y, k.z}, data.ptr(), static_cast<std::size_t>(data.size()));
}
PackedFloat32Array BuiltoWorld::save_water() const {
    PackedFloat32Array out;
    for (const float v : world_->save_water())
        out.push_back(v);
    return out;
}
void BuiltoWorld::load_water(const PackedFloat32Array& data) {
    world_->load_water({data.ptr(), data.ptr() + data.size()});
}
Color BuiltoWorld::material_color(int m) {
    const Rgb c = builto::material_color(static_cast<Mat>(m));
    return Color(c.r, c.g, c.b);
}
double BuiltoWorld::material_hardness(int m) {
    return builto::material_hardness(static_cast<Mat>(m));
}

void BuiltoWorld::_bind_methods() {
    ClassDB::bind_method(D_METHOD("setup", "seed", "version"), &BuiltoWorld::setup);
    ClassDB::bind_method(D_METHOD("build_chunk", "key"), &BuiltoWorld::build_chunk);
    ClassDB::bind_method(D_METHOD("build_part", "key"), &BuiltoWorld::build_part);
    ClassDB::bind_method(D_METHOD("ground_cells", "land", "cell"), &BuiltoWorld::ground_cells);
    ClassDB::bind_method(D_METHOD("relief", "land", "cells", "cell", "fine", "at", "walls"),
                         &BuiltoWorld::relief);
    ClassDB::bind_method(D_METHOD("split", "key"), &BuiltoWorld::split);
    ClassDB::bind_method(D_METHOD("build_far", "x", "z", "size", "res"), &BuiltoWorld::build_far);
    ClassDB::bind_method(D_METHOD("column", "x", "z"), &BuiltoWorld::column);
    ClassDB::bind_method(D_METHOD("height", "x", "z"), &BuiltoWorld::height);
    ClassDB::bind_method(D_METHOD("biome", "x", "z"), &BuiltoWorld::biome);
    ClassDB::bind_method(D_METHOD("color", "x", "z"), &BuiltoWorld::color);
    ClassDB::bind_method(D_METHOD("density", "p"), &BuiltoWorld::density);
    ClassDB::bind_method(D_METHOD("land_cover", "org", "land", "sink", "firm"),
                         &BuiltoWorld::land_cover);
    ClassDB::bind_method(D_METHOD("material", "p"), &BuiltoWorld::material);
    ClassDB::bind_method(D_METHOD("surface", "x", "z", "from"), &BuiltoWorld::surface);
    ClassDB::bind_method(D_METHOD("top", "x", "z"), &BuiltoWorld::top);
    ClassDB::bind_method(D_METHOD("hollow", "x", "z", "deep"), &BuiltoWorld::hollow);
    ClassDB::bind_method(D_METHOD("dent", "p", "r", "deep"), &BuiltoWorld::dent);
    ClassDB::bind_method(D_METHOD("dig", "p", "r", "max_hard", "squash"), &BuiltoWorld::dig);
    ClassDB::bind_method(D_METHOD("pour", "p", "volume", "mat"), &BuiltoWorld::pour);
    ClassDB::bind_method(D_METHOD("pack", "p", "r"), &BuiltoWorld::pack);
    ClassDB::bind_method(D_METHOD("paint", "p", "r", "mat"), &BuiltoWorld::paint);
    ClassDB::bind_method(D_METHOD("set_roads", "id", "data"), &BuiltoWorld::set_roads);
    ClassDB::bind_method(D_METHOD("set_soft", "on"), &BuiltoWorld::set_soft);
    ClassDB::bind_method(D_METHOD("cobbles", "cx", "cz"), &BuiltoWorld::cobbles);
    ClassDB::bind_method(D_METHOD("lawn", "cx", "cz"), &BuiltoWorld::lawn);
    ClassDB::bind_method(D_METHOD("rims", "cx", "cz"), &BuiltoWorld::rims);
    ClassDB::bind_method(D_METHOD("road", "x", "z"), &BuiltoWorld::road);
    ClassDB::bind_method(D_METHOD("roof", "p"), &BuiltoWorld::roof);
    ClassDB::bind_method(D_METHOD("water_level", "x", "z"), &BuiltoWorld::water_level);
    ClassDB::bind_method(D_METHOD("flood", "x", "z", "r"), &BuiltoWorld::flood);
    ClassDB::bind_method(D_METHOD("water_tile", "cx", "cz"), &BuiltoWorld::water_tile);
    ClassDB::bind_method(D_METHOD("scatter", "cx", "cz", "size"), &BuiltoWorld::scatter);
    ClassDB::bind_method(D_METHOD("groves", "cx", "cz", "size"), &BuiltoWorld::groves);
    ClassDB::bind_method(D_METHOD("render_map", "x", "z", "meters_per_pixel", "size"),
                         &BuiltoWorld::render_map);
    ClassDB::bind_method(D_METHOD("grass", "cx", "cz", "count"), &BuiltoWorld::grass);
    ClassDB::bind_method(D_METHOD("edited"), &BuiltoWorld::edited);
    ClassDB::bind_method(D_METHOD("save_chunk", "key"), &BuiltoWorld::save_chunk);
    ClassDB::bind_method(D_METHOD("load_chunk", "key", "data"), &BuiltoWorld::load_chunk);
    ClassDB::bind_method(D_METHOD("save_water"), &BuiltoWorld::save_water);
    ClassDB::bind_method(D_METHOD("load_water", "data"), &BuiltoWorld::load_water);
    ClassDB::bind_static_method("BuiltoWorld", D_METHOD("set_lumps", "height", "size"),
                                &BuiltoWorld::set_lumps);
    ClassDB::bind_static_method("BuiltoWorld", D_METHOD("material_color", "m"),
                                &BuiltoWorld::material_color);
    ClassDB::bind_static_method("BuiltoWorld", D_METHOD("material_hardness", "m"),
                                &BuiltoWorld::material_hardness);
}

} // namespace builto::bridge
