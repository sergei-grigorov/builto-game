#include "builto/world.hpp"

#include "builto/noise.hpp"

#include <algorithm>
#include <array>
#include <atomic>
#include <bit>
#include <cmath>
#include <cstring>
#include <deque>
#include <limits>
#include <map>

namespace builto {
namespace {

inline std::int32_t fdiv(std::int32_t a, std::int32_t b) {
    return a >= 0 ? a / b : -((-a + b - 1) / b);
}
inline ChunkKey chunk_of(std::int32_t x, std::int32_t y, std::int32_t z) {
    return {fdiv(x, CN), fdiv(y, CN), fdiv(z, CN)};
}
inline std::int32_t cell(float v) {
    return static_cast<std::int32_t>(std::floor(v));
}
inline std::int32_t near_point(float v) {
    return static_cast<std::int32_t>(std::lround(v / VOX));
}
inline float fl(std::int32_t v) {
    return static_cast<float>(v);
}
bool loose(Mat m) {
    return m == M_SAND || m == M_GRAVEL || m == M_SNOW;
}
/// Снаружи насыпь - обычная земля: рыхлость нужна только виду и трамбовке.
Mat plain(Mat m) {
    return m == M_LOOSE ? M_DIRT : m;
}
bool ore(Mat m) {
    return m == M_COPPER || m == M_TIN || m == M_IRON || m == M_GOLD || m == M_COAL ||
           m == M_SULFUR || m == M_SALTPETER || m == M_CRYSTAL;
}

/// Средний цвет каждого рисунка: оттенок считается от него.
constexpr Rgb AVG_GRASS{0.592F, 0.702F, 0.263F}, AVG_SOIL{0.722F, 0.478F, 0.322F},
    AVG_ROCK{0.660F, 0.590F, 0.610F}, AVG_SAND{0.957F, 0.843F, 0.584F};

/// Повторить у новой вершины всё, кроме места.
void copy_tail(MeshData& m, std::size_t q) {
    auto dup = [q](auto& v, std::size_t n) {
        for (std::size_t k = 0; k < n; ++k) {
            const auto t = v[q * n + k];
            v.push_back(t);
        }
    };
    dup(m.nrm, 3);
    dup(m.col, 4);
    dup(m.uv, 2);
    dup(m.uv2, 2);
    dup(m.turf, 4);
}

/// Вершина поверхности внутри клетки: место в долях клетки и нормаль.
struct Node {
    float x = 0, y = 0, z = 0, nx = 0, ny = 0, nz = 0;
};
bool cell_node(const float* d, Node& v) {
    int mask = 0;
    for (int k = 0; k < 8; ++k)
        mask |= d[k] > 0 ? 1 << k : 0;
    if (mask == 0 || mask == 255)
        return false;
    int n = 0;
    for (int a = 0; a < 8; ++a)
        for (int bit = 0; bit < 3; ++bit) {
            const int b = a | (1 << bit);
            if (b == a || ((mask >> a) & 1) == ((mask >> b) & 1))
                continue;
            const float t = d[a] / (d[a] - d[b]);
            v.x += fl(a & 1) + (bit == 0 ? t : 0);
            v.y += fl((a >> 1) & 1) + (bit == 1 ? t : 0);
            v.z += fl(a >> 2) + (bit == 2 ? t : 0);
            ++n;
        }
    v.x /= fl(n);
    v.y /= fl(n);
    v.z /= fl(n);
    for (int k = 0; k < 4; ++k) {
        v.nx += d[k * 2] - d[k * 2 + 1];
        v.nz += d[k] - d[k + 4];
        const int q = (k & 1) | ((k >> 1) << 2);
        v.ny += d[q] - d[q + 2];
    }
    const float len = std::sqrt(v.nx * v.nx + v.ny * v.ny + v.nz * v.nz) + 1e-6F;
    v.nx /= len;
    v.ny /= len;
    v.nz /= len;
    return true;
}

/// Разгладить границы пород: доли травы, камня, песка и рыхлой земли усредняются с соседями.
/// Вершины на краю куска не трогаем - они общие с соседним.
void round_edges(MeshData& m, const std::vector<bool>& border, int passes) {
    const std::size_t n = border.size();
    std::vector<float> a(n * 4), sum(n * 4);
    std::vector<float> cnt(n);
    for (std::size_t i = 0; i < n; ++i) {
        a[i * 4] = m.uv[i * 2];
        a[i * 4 + 1] = m.uv[i * 2 + 1];
        a[i * 4 + 2] = m.uv2[i * 2];
        a[i * 4 + 3] = m.uv2[i * 2 + 1];
    }
    for (int pass = 0; pass < passes; ++pass) {
        std::fill(sum.begin(), sum.end(), 0.0F);
        std::fill(cnt.begin(), cnt.end(), 0.0F);
        for (std::size_t i = 0; i < m.idx.size(); i += 3)
            for (std::size_t k = 0; k < 3; ++k) {
                const auto p = static_cast<std::size_t>(m.idx[i + k]),
                           q = static_cast<std::size_t>(m.idx[i + (k + 1) % 3]);
                for (std::size_t j = 0; j < 4; ++j)
                    sum[p * 4 + j] += a[q * 4 + j];
                cnt[p] += 1;
            }
        for (std::size_t i = 0; i < n; ++i)
            if (!border[i] && cnt[i] > 0)
                for (std::size_t j = 0; j < 4; ++j)
                    a[i * 4 + j] = 0.4F * a[i * 4 + j] + 0.6F * sum[i * 4 + j] / cnt[i];
    }
    for (std::size_t i = 0; i < n; ++i) {
        m.uv[i * 2] = a[i * 4];
        // Кристаллы (2) светятся целиком, их не размываем.
        if (m.uv[i * 2 + 1] < 1.5F)
            m.uv[i * 2 + 1] = std::min(a[i * 4 + 1], 1.4F);
        m.uv2[i * 2] = a[i * 4 + 2];
        m.uv2[i * 2 + 1] = a[i * 4 + 3];
    }
}

/// Сшить вершины клеток гранями: C клеток по стороне, solid - твёрдая ли точка.
/// done(x, y, z) зовётся после каждой грани: у какого ребра она построена.
template <class S, class D>
void faces(MeshData& out, const std::vector<std::int32_t>& vert, int C, S&& solid, D&& done) {
    auto at = [&](int x, int y, int z) {
        return vert[static_cast<std::size_t>((y * C + z) * C + x)];
    };
    auto quad = [&](std::int32_t a, std::int32_t b, std::int32_t c, std::int32_t e, bool flip) {
        if (a < 0 || b < 0 || c < 0 || e < 0)
            return;
        if (flip)
            out.idx.insert(out.idx.end(), {a, c, b, a, e, c});
        else
            out.idx.insert(out.idx.end(), {a, b, c, a, c, e});
    };
    for (int y = 1; y < C; ++y)
        for (int z = 1; z < C; ++z)
            for (int x = 1; x < C; ++x) {
                const bool s = solid(x, y, z);
                if (s != solid(x + 1, y, z))
                    quad(at(x, y - 1, z - 1), at(x, y, z - 1), at(x, y, z), at(x, y - 1, z), s);
                if (s != solid(x, y + 1, z))
                    quad(at(x - 1, y, z - 1), at(x - 1, y, z), at(x, y, z), at(x, y, z - 1), s);
                if (s != solid(x, y, z + 1))
                    quad(at(x - 1, y - 1, z), at(x, y - 1, z), at(x, y, z), at(x - 1, y, z), s);
                done(x, y, z);
            }
}

std::uint64_t edge_key(std::int32_t a, std::int32_t b) {
    const auto p = static_cast<std::uint64_t>(std::min(a, b)),
               q = static_cast<std::uint64_t>(std::max(a, b));
    return p << 32U | q;
}

/// Скруглить кромки: рёбра, через которые проходит край травы, насыпи или резкий перегиб, делятся
/// пополам по правилу Лупа. Ломаная из отрезков в четверть метра становится гладкой дугой, а ровные
/// места остаются как были. own - чьи это треугольники, side - край куска у вершины.
constexpr float BEND = 0.94F; // двадцать градусов: вблизи гранью видно и такой перегиб
void soften(MeshData& m, std::vector<bool>& own, std::vector<std::array<std::int8_t, 3>>& side) {
    struct Edge {
        std::array<std::int32_t, 2> far{-1, -1};
        std::int32_t mid = -1;
        int n = 0;
    };
    const std::size_t count = m.pos.size() / 3;
    auto cut = [&](std::size_t a, std::size_t b) {
        const bool turf = (m.uv[a * 2] - 0.5F) * (m.uv[b * 2] - 0.5F) < 0;
        const bool heap = (m.uv2[a * 2 + 1] - 0.5F) * (m.uv2[b * 2 + 1] - 0.5F) < 0;
        const float bend = m.nrm[a * 3] * m.nrm[b * 3] + m.nrm[a * 3 + 1] * m.nrm[b * 3 + 1] +
                           m.nrm[a * 3 + 2] * m.nrm[b * 3 + 2];
        return turf || heap || bend < BEND;
    };
    std::vector<bool> move(count), rim(count);
    for (std::size_t i = 0; i < m.idx.size(); i += 3)
        for (std::size_t k = 0; k < 3; ++k) {
            const auto a = static_cast<std::size_t>(m.idx[i + k]),
                       b = static_cast<std::size_t>(m.idx[i + (k + 1) % 3]);
            if (cut(a, b))
                move[a] = move[b] = true;
        }
    // Рёбра нужны только у кромки: ровная земля вокруг остаётся как есть.
    std::unordered_map<std::uint64_t, Edge> edges;
    for (std::size_t i = 0; i < m.idx.size(); i += 3) {
        const std::array<std::int32_t, 3> v{m.idx[i], m.idx[i + 1], m.idx[i + 2]};
        if (!move[static_cast<std::size_t>(v[0])] && !move[static_cast<std::size_t>(v[1])] &&
            !move[static_cast<std::size_t>(v[2])])
            continue;
        for (std::size_t k = 0; k < 3; ++k) {
            Edge& e = edges[edge_key(v[k], v[(k + 1) % 3])];
            if (e.n < 2)
                e.far[static_cast<std::size_t>(e.n)] = v[(k + 2) % 3];
            ++e.n;
        }
    }
    std::vector<std::array<float, 8>> sum(count);
    std::vector<int> deg(count);
    auto take = [&](std::size_t v) {
        return std::array<float, 8>{
            m.pos[v * 3],    m.pos[v * 3 + 1], m.pos[v * 3 + 2], m.uv[v * 2],
            m.uv[v * 2 + 1], m.uv2[v * 2],     m.uv2[v * 2 + 1], 0};
    };
    std::vector<std::uint64_t> keys;
    keys.reserve(edges.size());
    for (const auto& [key, e] : edges)
        keys.push_back(key);
    std::sort(keys.begin(), keys.end());
    for (const std::uint64_t key : keys) {
        Edge& e = edges[key];
        const auto a = static_cast<std::size_t>(key >> 32U),
                   b = static_cast<std::size_t>(key & 0xFFFFFFFFU);
        const auto va = take(a), vb = take(b);
        for (std::size_t j = 0; j < 7; ++j) {
            sum[a][j] += vb[j];
            sum[b][j] += va[j];
        }
        ++deg[a];
        ++deg[b];
        if (e.n != 2)
            rim[a] = rim[b] = true;
        if (!cut(a, b))
            continue;
        std::array<float, 8> v{};
        const auto vc = take(static_cast<std::size_t>(e.far[0])),
                   vd = take(static_cast<std::size_t>(e.n == 2 ? e.far[1] : e.far[0]));
        for (std::size_t j = 0; j < 7; ++j)
            v[j] = e.n == 2 ? 0.375F * (va[j] + vb[j]) + 0.125F * (vc[j] + vd[j])
                            : 0.5F * (va[j] + vb[j]);
        e.mid = static_cast<std::int32_t>(m.pos.size() / 3);
        m.pos.insert(m.pos.end(), {v[0], v[1], v[2]});
        m.uv.insert(m.uv.end(), {v[3], v[4]});
        m.uv2.insert(m.uv2.end(), {v[5], v[6]});
        std::array<float, 3> n{};
        for (std::size_t j = 0; j < 3; ++j)
            n[j] = m.nrm[a * 3 + j] + m.nrm[b * 3 + j];
        const float len = std::sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]) + 1e-6F;
        m.nrm.insert(m.nrm.end(), {n[0] / len, n[1] / len, n[2] / len});
        for (std::size_t j = 0; j < 4; ++j) {
            m.col.push_back(0.5F * (m.col[a * 4 + j] + m.col[b * 4 + j]));
            m.turf.push_back(
                static_cast<std::uint8_t>((m.turf[a * 4 + j] + m.turf[b * 4 + j]) / 2));
        }
        std::array<std::int8_t, 3> s{};
        for (std::size_t j = 0; j < 3; ++j)
            s[j] = side[a][j] == side[b][j] ? side[a][j] : std::int8_t{0};
        side.push_back(s);
    }
    for (std::size_t v = 0; v < count; ++v) {
        if (!move[v] || rim[v] || deg[v] < 3)
            continue;
        const float w = 0.375F, k = w / fl(deg[v]);
        const auto old = take(v);
        std::array<float, 8> t{};
        for (std::size_t j = 0; j < 7; ++j)
            t[j] = old[j] * (1 - w) + sum[v][j] * k;
        std::copy_n(t.begin(), 3, m.pos.begin() + static_cast<std::ptrdiff_t>(v * 3));
        m.uv[v * 2] = t[3];
        if (m.uv[v * 2 + 1] < 1.5F)
            m.uv[v * 2 + 1] = std::min(t[4], 1.4F);
        m.uv2[v * 2] = t[5];
        m.uv2[v * 2 + 1] = t[6];
    }
    std::vector<std::int32_t> idx;
    std::vector<bool> mine;
    idx.reserve(m.idx.size() * 2);
    for (std::size_t i = 0; i < m.idx.size(); i += 3) {
        std::array<std::int32_t, 3> v{m.idx[i], m.idx[i + 1], m.idx[i + 2]}, h{};
        int n = 0;
        for (std::size_t k = 0; k < 3; ++k) {
            const auto a = static_cast<std::size_t>(v[k]),
                       b = static_cast<std::size_t>(v[(k + 1) % 3]);
            h[k] = a < count && b < count && move[a] && move[b]
                       ? edges[edge_key(v[k], v[(k + 1) % 3])].mid
                       : -1;
            n += h[k] >= 0 ? 1 : 0;
        }
        auto put = [&](std::int32_t a, std::int32_t b, std::int32_t c) {
            idx.insert(idx.end(), {a, b, c});
            mine.push_back(own[i / 3]);
        };
        if (n == 0) {
            put(v[0], v[1], v[2]);
        } else if (n == 3) {
            put(v[0], h[0], h[2]);
            put(h[0], v[1], h[1]);
            put(h[2], h[1], v[2]);
            put(h[0], h[1], h[2]);
        } else {
            // Повернуть так, чтобы первое ребро было поделено, а при двух - второе тоже.
            std::size_t r = 0;
            while (h[r] < 0 || (n == 2 && h[(r + 1) % 3] < 0))
                ++r;
            const std::int32_t a = v[r], b = v[(r + 1) % 3], c = v[(r + 2) % 3], p = h[r],
                               q = h[(r + 1) % 3];
            if (n == 1) {
                put(a, p, c);
                put(p, b, c);
            } else {
                put(p, b, q);
                put(a, p, q);
                put(a, q, c);
            }
        }
    }
    m.idx = std::move(idx);
    own = std::move(mine);
}

} // namespace

std::int8_t World::pack_d(float d) {
    return static_cast<std::int8_t>(std::clamp(std::lround(d * QD), -127L, 127L));
}

const World::Edit* World::find(ChunkKey k) const {
    const auto it = edits_.find(k);
    return it == edits_.end() ? nullptr : it->second.get();
}

World::Edit& World::touch(ChunkKey k) {
    auto& slot = edits_[k];
    if (!slot) {
        // Нетронутая точка помечена породой NATURAL: её значение знает генератор.
        slot = std::make_unique<Edit>();
        slot->d.fill(0);
        slot->m.fill(NATURAL);
    }
    return *slot;
}

float World::point_d(std::int32_t ix, std::int32_t iy, std::int32_t iz, const Column* c) const {
    const ChunkKey k = chunk_of(ix, iy, iz);
    if (const Edit* e = find(k)) {
        const std::size_t q = at(ix - k.x * CN, iy - k.y * CN, iz - k.z * CN);
        if (e->m[q] != NATURAL)
            return static_cast<float>(e->d[q]) / QD;
    }
    const float x = fl(ix) * VOX, z = fl(iz) * VOX;
    return gen_.density(x, fl(iy) * VOX, z, c != nullptr ? *c : gen_.column(x, z));
}
Mat World::point_m(std::int32_t ix, std::int32_t iy, std::int32_t iz, const Column* c) const {
    const ChunkKey k = chunk_of(ix, iy, iz);
    if (const Edit* e = find(k)) {
        const std::uint8_t m = e->m[at(ix - k.x * CN, iy - k.y * CN, iz - k.z * CN)];
        if (m != NATURAL)
            return static_cast<Mat>(m);
    }
    const float x = fl(ix) * VOX, z = fl(iz) * VOX;
    return gen_.material(x, fl(iy) * VOX, z, c != nullptr ? *c : gen_.column(x, z));
}

/// Точка изменилась: части 8 м, до которых она достаёт, строятся мелкой сеткой заново.
void World::spread(std::int32_t ix, std::int32_t iy, std::int32_t iz, EditResult* r) {
    constexpr std::int32_t REACH = 3;
    auto part = [](std::int32_t v) { return v >= 0 ? v / HN : -((-v + HN - 1) / HN); };
    for (std::int32_t y = part(iy - REACH); y <= part(iy + REACH); ++y)
        for (std::int32_t z = part(iz - REACH); z <= part(iz + REACH); ++z)
            for (std::int32_t x = part(ix - REACH); x <= part(ix + REACH); ++x) {
                const ChunkKey k{x, y, z};
                if (r != nullptr)
                    r->parts.insert(k);
                if (fine_.contains(k))
                    continue;
                const ChunkKey c{x >> 1, y >> 1, z >> 1};
                if (r != nullptr && !split_nl(c))
                    for (int i = 0; i < 8; ++i)
                        r->parts.insert(
                            {c.x * 2 + (i & 1), c.y * 2 + (i >> 2), c.z * 2 + ((i >> 1) & 1)});
                fine_.insert(k);
            }
}

bool World::split_nl(ChunkKey c) const {
    for (int i = 0; i < 8; ++i)
        if (fine_.contains({c.x * 2 + (i & 1), c.y * 2 + (i >> 2), c.z * 2 + ((i >> 1) & 1)}))
            return true;
    return false;
}

bool World::split(ChunkKey c) const {
    const std::shared_lock lock(mutex_);
    return split_nl(c);
}

void World::set_point(std::int32_t ix, std::int32_t iy, std::int32_t iz, float d, Mat m,
                      EditResult& r) {
    const ChunkKey k = chunk_of(ix, iy, iz);
    Edit& e = touch(k);
    const std::size_t q = at(ix - k.x * CN, iy - k.y * CN, iz - k.z * CN);
    e.d[q] = pack_d(d);
    e.m[q] = m;
    r.chunks.insert(k);
    spread(ix, iy, iz, &r);
}

float World::density(float x, float y, float z) const {
    const std::shared_lock lock(mutex_);
    const float fx = x / VOX, fy = y / VOX, fz = z / VOX;
    const std::int32_t ix = cell(fx), iy = cell(fy), iz = cell(fz);
    const float u = fx - fl(ix), v = fy - fl(iy), w = fz - fl(iz);
    // Столбцов под восемью точками всего четыре: каждый считаем один раз на обе высоты.
    std::array<Column, 4> cols;
    for (int k = 0; k < 4; ++k)
        cols[static_cast<std::size_t>(k)] =
            column_seen(fl(ix + (k & 1)) * VOX, fl(iz + (k >> 1)) * VOX);
    float s = 0;
    for (int k = 0; k < 8; ++k) {
        const int a = k & 1, b = (k >> 1) & 1, c = k >> 2;
        s += point_d(ix + a, iy + b, iz + c, &cols[static_cast<std::size_t>(a + 2 * c)]) *
             (a ? u : 1 - u) * (b ? v : 1 - v) * (c ? w : 1 - w);
    }
    return s;
}

World::Probe::Probe(const World& w, Vec3 lo, Vec3 hi) : w_(w) {
    const std::array<float, 3> a{lo.x, lo.y, lo.z}, b{hi.x, hi.y, hi.z};
    for (std::size_t i = 0; i < 3; ++i) {
        lo_[i] = cell(a[i] / VOX);
        n_[i] = cell(b[i] / VOX) - lo_[i] + 2;
    }
    const auto flat = static_cast<std::size_t>(n_[0]) * static_cast<std::size_t>(n_[2]);
    columns_.resize(flat);
    known_.resize(flat);
    points_.resize(flat * static_cast<std::size_t>(n_[1]), std::numeric_limits<float>::quiet_NaN());
}

float World::Probe::point(std::int32_t ix, std::int32_t iy, std::int32_t iz) {
    const std::int32_t x = ix - lo_[0], y = iy - lo_[1], z = iz - lo_[2];
    if (x < 0 || y < 0 || z < 0 || x >= n_[0] || y >= n_[1] || z >= n_[2])
        return w_.point_d(ix, iy, iz);
    const std::size_t flat =
        static_cast<std::size_t>(z) * static_cast<std::size_t>(n_[0]) + static_cast<std::size_t>(x);
    float& d = points_[static_cast<std::size_t>(y) * known_.size() + flat];
    if (std::isnan(d)) {
        if (known_[flat] == 0) {
            known_[flat] = 1;
            columns_[flat] = w_.gen_.column(fl(ix) * VOX, fl(iz) * VOX);
        }
        d = w_.point_d(ix, iy, iz, &columns_[flat]);
    }
    return d;
}

float World::Probe::density(float x, float y, float z) {
    const std::shared_lock lock(w_.mutex_);
    const float fx = x / VOX, fy = y / VOX, fz = z / VOX;
    const std::int32_t ix = cell(fx), iy = cell(fy), iz = cell(fz);
    const float u = fx - fl(ix), v = fy - fl(iy), w = fz - fl(iz);
    float s = 0;
    for (int k = 0; k < 8; ++k) {
        const int a = k & 1, b = (k >> 1) & 1, c = k >> 2;
        s += point(ix + a, iy + b, iz + c) * (a ? u : 1 - u) * (b ? v : 1 - v) * (c ? w : 1 - w);
    }
    return s;
}

Mat World::material(float x, float y, float z) const {
    const std::shared_lock lock(mutex_);
    return plain(point_m(near_point(x), near_point(y), near_point(z)));
}

float World::rough(std::int32_t ix, std::int32_t iz, const Column& c) const {
    if (c.rock <= 0.2F)
        return 0;
    Generator::Shaft shaft(gen_, fl(ix) * VOX, fl(iz) * VOX, c);
    float prev = -1;
    for (std::int32_t iy = near_point(c.height + 3); fl(iy) * VOX > c.height - 3; --iy) {
        const float d = shaft.density(fl(iy) * VOX);
        if (d > 0)
            return (fl(iy) + (prev < 0 ? d / (d - prev) : 0.0F)) * VOX - c.height;
        prev = std::min(d, -0.001F);
    }
    return 0;
}

bool World::edited(std::int32_t ix, std::int32_t iz, float h) const {
    for (std::int32_t iy = near_point(h + 4); fl(iy) * VOX > h - 3;) {
        const ChunkKey k = chunk_of(ix, iy, iz);
        const Edit* e = find(k);
        if (e == nullptr) {
            iy = k.y * CN - 1; // весь кусок не тронут
            continue;
        }
        if (e->m[at(ix - k.x * CN, iy - k.y * CN, iz - k.z * CN)] != NATURAL)
            return true;
        --iy;
    }
    return false;
}

/// Что этот поток уже спрашивал. Люди, звери и сам игрок стоят на месте или идут по полшага и по
/// нескольку раз за решение спрашивают об одном и том же столбце, а столбец - это десятки проб
/// шума. Ответ тот же до последнего бита: столбец зависит только от мира, а земля и вода - ещё и от
/// stamp_, что растёт с правкой.
struct World::Seen {
    struct Col {
        float x = NAN, z = NAN;
        Column c;
    };
    struct Ground {
        std::int32_t ix = 0, iz = 0, iy = 0;
        float y = NAN;
    };
    struct Level {
        std::int32_t cx = 0, cz = 0;
        float y = NAN;
    };
    std::uint64_t whose = 0, stamp = 0;
    std::array<Col, 128> cols;
    std::array<Ground, 128> ground;
    std::array<Level, 128> level;

    static std::size_t slot(std::uint32_t a, std::uint32_t b) {
        return (a * 0x9E3779B1U ^ b * 0x85EBCA6BU) >> 25U;
    }
};

World::Seen& World::seen() const {
    thread_local Seen s;
    if (s.whose != serial_) {
        s = Seen{};
        s.whose = serial_;
        s.stamp = stamp_;
    } else if (s.stamp != stamp_) {
        s.ground.fill({});
        s.level.fill({});
        s.stamp = stamp_;
    }
    return s;
}

std::uint64_t World::next_serial() {
    static std::atomic<std::uint64_t> n{0};
    return ++n;
}

Column World::column_seen(float x, float z) const {
    Seen::Col& q =
        seen().cols[Seen::slot(std::bit_cast<std::uint32_t>(x), std::bit_cast<std::uint32_t>(z))];
    if (q.x != x || q.z != z) {
        q.c = gen_.column(x, z);
        q.x = x;
        q.z = z;
    }
    return q.c;
}

float World::ground_seen(std::int32_t ix, std::int32_t iz, std::int32_t iy) const {
    Seen::Ground& q =
        seen().ground[Seen::slot(static_cast<std::uint32_t>(ix), static_cast<std::uint32_t>(iz))];
    if (std::isnan(q.y) || q.ix != ix || q.iz != iz || q.iy != iy)
        q = {ix, iz, iy, down(ix, iz, iy, column_seen(fl(ix) * VOX, fl(iz) * VOX))};
    return q.y;
}

float World::height(float x, float z) const {
    return column_seen(x, z).height;
}

float World::surface_nl(float x, float z, float from) const {
    const std::int32_t ix = near_point(x), iz = near_point(z);
    return down(ix, iz, near_point(from), gen_.column(fl(ix) * VOX, fl(iz) * VOX));
}

/// Верх земли в столбце, если идти вниз от точки iy.
float World::down(std::int32_t ix, std::int32_t iz, std::int32_t from, const Column& c) const {
    float prev = -1;
    for (std::int32_t iy = from; fl(iy) * VOX > WORLD_BOTTOM; --iy) {
        const float d = point_d(ix, iy, iz, &c);
        if (d > 0)
            return prev < 0 ? (fl(iy) + d / (d - prev)) * VOX : fl(iy) * VOX;
        prev = std::min(d, -0.001F);
    }
    return WORLD_BOTTOM;
}
float World::surface(float x, float z, float from) const {
    const std::shared_lock lock(mutex_);
    return ground_seen(near_point(x), near_point(z), near_point(from));
}
float World::top(float x, float z) const {
    const std::shared_lock lock(mutex_);
    return ground_seen(near_point(x), near_point(z), near_point(height(x, z) + 9));
}

bool World::hollow(float x, float z, float deep) const {
    const std::shared_lock lock(mutex_);
    const std::int32_t ix = near_point(x), iz = near_point(z);
    const float px = fl(ix) * VOX, pz = fl(iz) * VOX;
    // Своды подходят к траве только там, где открыты ворота: остальное место отсекаем одной пробой
    // шума.
    const bool cave = gen_.shallow(px, pz, deep);
    if (!cave && edits_.empty())
        return false;
    const Column c = gen_.column(px, pz);
    for (std::int32_t iy = near_point(c.height - 1); fl(iy) * VOX >= c.height - deep; --iy)
        if ((cave || find(chunk_of(ix, iy, iz)) != nullptr) && point_d(ix, iy, iz, &c) <= 0)
            return true;
    return false;
}

void World::Mix::add(Mat m, float w) {
    all += w;
    const Rgb c = material_color(m);
    if (m == M_TURF) {
        turf += w;
    } else if (m == M_SAND) {
        sand += w;
    } else if (m == M_SNOW) {
        snow += w;
    } else if (m == M_LOOSE) {
        heap += w;
    } else if (material_hardness(m) > 0.3F) {
        hard += w;
        crystal += m == M_CRYSTAL ? w : 0;
        vein += ore(m) ? w : 0;
        rock = {rock.r + c.r * w, rock.g + c.g * w, rock.b + c.b * w};
    } else {
        mud += m == M_MUD ? w : 0;
        soil_w += w;
        soil = {soil.r + c.r * w, soil.g + c.g * w, soil.b + c.b * w};
    }
}

namespace {
std::int64_t road_key(std::int32_t x, std::int32_t z) {
    return (static_cast<std::int64_t>(x) << 32) ^ static_cast<std::uint32_t>(z);
}
} // namespace

void World::set_roads(int id, const std::vector<float>& v) {
    const std::unique_lock lock(road_mutex_);
    for (auto& [k, list] : roads_)
        std::erase_if(list, [id](const Road& r) { return r.id == id; });
    std::erase_if(roads_, [](const auto& q) { return q.second.empty(); });
    for (std::size_t i = 0; i + 4 < v.size(); i += 5) {
        const Road r{v[i], v[i + 1], v[i + 2], v[i + 3], v[i + 4], id};
        const float far = r.w + 2.3F;
        const auto cell = [](float a) {
            return static_cast<std::int32_t>(std::floor(a / ROAD_CELL));
        };
        for (std::int32_t z = cell(std::min(r.z0, r.z1) - far);
             z <= cell(std::max(r.z0, r.z1) + far); ++z)
            for (std::int32_t x = cell(std::min(r.x0, r.x1) - far);
                 x <= cell(std::max(r.x0, r.x1) + far); ++x)
                roads_[road_key(x, z)].push_back(r);
    }
    has_roads_ = !roads_.empty();
}

/// Метров до края дороги: внутри больше нуля, снаружи меньше.
float World::road_gap(float x, float z) const {
    if (!has_roads_)
        return -9;
    const bool soft = soft_;
    float best = -1e9F;
    {
        const std::shared_lock lock(road_mutex_);
        const auto it = roads_.find(road_key(static_cast<std::int32_t>(std::floor(x / ROAD_CELL)),
                                             static_cast<std::int32_t>(std::floor(z / ROAD_CELL))));
        if (it == roads_.end())
            return -9;
        for (const Road& r : it->second) {
            const float dx = r.x1 - r.x0, dz = r.z1 - r.z0, l = dx * dx + dz * dz;
            const float t = l > 0 ? clamp01(((x - r.x0) * dx + (z - r.z0) * dz) / l) : 0.0F;
            const float d = r.w - std::hypot(x - r.x0 - dx * t, z - r.z0 - dz * t);
            // В мягком виде дороги сливаются без углов.
            const float k = soft ? std::max(1.1F - std::fabs(best - d), 0.0F) / 1.1F : 0.0F;
            best = std::max(best, d) + k * k * 0.275F;
        }
    }
    if (best < -2.3F)
        return -9;
    if (soft)
        return best + 0.42F * noise2(x / 3.4F, z / 3.4F, gen_.seed() + 130);
    // Край рваный: трава заходит на дорогу языками.
    best += 0.55F * noise2(x / 2.3F, z / 2.3F, gen_.seed() + 130) +
            0.25F * noise2(x / 0.9F, z / 0.9F, gen_.seed() + 133);
    return best;
}

/// Сколько травы съела дорога. В мягком виде переход широкий: круглому краю дёрна нужно место.
float World::road_share(float x, float z) const {
    return soft_ ? clamp01(0.5F + (road_gap(x, z) + 0.05F) / 3.4F)
                 : smooth(0.30F, 0.62F, road(x, z));
}

float World::road(float x, float z) const {
    return clamp01(0.5F + road_gap(x, z) / 1.1F);
}

bool World::on_road(const Scatter& s) const {
    if (road(s.x, s.z) > 0.35F)
        return true;
    const float r = Generator::girth(s.kind) * s.scale;
    for (int i = 0; r > 0 && i < 8; ++i) {
        const float a = 0.785398F * fl(i);
        if (road(s.x + std::cos(a) * r, s.z + std::sin(a) * r) > 0.35F)
            return true;
    }
    return false;
}

namespace {
/// Камень из-под дёрна: порог тот же, что у породы в генераторе, но с плавным переходом.
float rocky(const Column& c) {
    return clamp01(0.5F + (c.rock - 0.35F) * 4);
}
/// Вечный снег: край у него там же, где кончается тундра.
float snowy(const Column& c) {
    return c.biome == B_BEACH ? 0.0F : clamp01(0.5F + (-0.42F - c.temp) * 40);
}
} // namespace

float World::cover(float x, float z, const Column& c, float slope) const {
    if (c.height < -0.3F || c.lava > -900 || c.biome == B_DESERT)
        return 0;
    return smooth(0.48F, 0.20F, slope) *
           std::min(1 - gen_.beach(x, z, c), std::max(1 - rocky(c), snowy(c)));
}

void World::look(MeshData& out, const Mix& q, const Column& c, float x, float y, float z, float ny,
                 float level) const {
    const float slope = 1 - ny, inv = 1 / std::max(q.all, 1e-6F);
    // На скалах порода бугрится: поверхность гуляет вокруг расчётной высоты на метры, но это всё
    // ещё она.
    const float under = c.height - y - (soft_ && q.natural ? 3.4F * c.rock : 0.0F);
    const bool skin = soft_ && q.natural ? under < 1.1F : std::fabs(c.height - y) < 1.1F;
    // Устье пещеры - та же яма: ниже края дёрна в нём ни травы, ни снега, а срез земли как у
    // вырытой.
    const float sunk = soft_ && q.natural && c.rock < 0.2F && c.height >= 4
                           ? smooth(0.14F, 0.36F, level - y)
                           : 0.0F;
    const float shore = c.height < -0.3F ? 0.0F : q.shore;
    const float top = (q.turf + q.mud + shore) * inv, heap = q.heap * inv;
    float sand = (q.sand + 2 * q.snow) * inv, hard = q.hard * inv, grass = 0;
    // Трава красится отдельно от почвы, иначе на границе выходят грязные пятна.
    const Rgb green = skin ? gen_.grass_color(x, z, c) : AVG_GRASS;
    Rgb dune = AVG_SAND;
    if (skin && c.biome == B_DESERT)
        dune = green;
    if (skin && q.natural && c.height < -0.3F && hard < 0.5F && q.mud * inv < 0.5F) {
        // Дно: песок, на глубине зеленоватый.
        const float t = smooth(-1.0F, -9.0F, c.height);
        sand = 1;
        dune = {lerp(0.957F, 0.66F, t), lerp(0.843F, 0.78F, t), lerp(0.584F, 0.60F, t)};
    } else if (skin && c.lava > -900) {
        hard = std::max(hard, top);
    } else if (skin && c.biome == B_DESERT) {
        sand = std::max(sand, top);
    } else if (skin && q.snow <= 0 && top + (q.natural ? q.sand * inv : 0.0F) > 0.02F) {
        // У нетронутой земли граница песка и травы - плавная линия по высоте над водой.
        const float b = gen_.beach(x, z, c), share = q.natural ? 1.0F : top;
        float flat = smooth(0.48F, 0.20F, slope);
        // Ниже прежней земли дёрна не бывает: недокопанный клочок в яме - уже земля.
        // И выше не бывает: бок насыпи - земля до самой подошвы.
        if (soft_ && !q.natural)
            flat *= smooth(0.34F, 0.16F, c.height - y) *
                    smooth(0.36F, 0.16F, y - c.height - 3.4F * c.rock);
        grass = flat * std::min(share, 1 - b);
        // Обрывчик у пляжа - тоже песок, а не полоса голой земли.
        sand = std::max(
            q.natural ? 0.0F : sand,
            share * std::min(1.0F, b + (q.natural ? (1 - flat) * smooth(0.0F, 0.12F, b) : 0.0F)));
        // Вместе не больше единицы: больше бывает только у снега, и такой берег белел бы полосой.
        sand = std::min(sand, 1 - grass);
        if (c.rock > 0.2F)
            hard = std::max(hard, Generator::cliff(c, slope));
    }
    // Мягкий вид: дёрн и снег - одна пухлая подушка, под ней на горе сразу камень, без рыжей каймы.
    float frost = 0;
    if (soft_ && skin && c.height > -0.3F && c.biome != B_DESERT) {
        if (q.natural) {
            frost = snowy(c) * (1 - sunk);
            grass = cover(x, z, c, slope) * (1 - sunk);
            if (frost > 0)
                sand = std::min(gen_.beach(x, z, c), 1 - grass);
            hard = std::max({hard, rocky(c), c.rock > 0.2F ? Generator::cliff(c, slope) : 0.0F});
        } else if (q.snow > 0) {
            frost = q.snow / std::max(q.snow + q.turf + q.mud, 1e-6F);
            grass =
                std::max(grass, smooth(0.48F, 0.20F, slope) * smooth(0.34F, 0.16F, c.height - y) *
                                    std::min(1.0F, (q.snow + q.turf + q.mud) * inv));
            sand *= 1 - grass;
        }
    }
    Rgb col = q.soil_w > 0 ? Rgb{q.soil.r / q.soil_w, q.soil.g / q.soil_w, q.soil.b / q.soil_w}
                           : material_color(M_DIRT);
    const Rgb* avg = &AVG_SOIL;
    if (hard > 0.5F) {
        avg = &AVG_ROCK;
        const Rgb base = q.hard > 0 ? Rgb{q.rock.r / q.hard, q.rock.g / q.hard, q.rock.b / q.hard}
                                    : gen_.rock_color(x, z, c);
        col = skin && q.natural && q.vein <= 0 ? gen_.rock_color(x, z, c) : base;
        if (q.vein > 0) {
            // Руда - вкрапления в камне: твёрдость больше единицы говорит шейдеру, где жила.
            hard = 1 + 0.4F * q.vein / std::max(q.hard, 1e-6F);
        }
    } else if (sand > 0.5F) {
        avg = &AVG_SAND;
        col = dune;
    } else if (heap > 0.5F) {
        col = AVG_SOIL;
    }
    if (const float rd = skin && hard < 0.5F ? road_share(x, z) : 0.0F; rd > 0) {
        // Разбитая дорога: сбитая трава по краям, посередине грязь посуше и посырее, из неё торчат
        // камни.
        grass *= 1 - rd;
        sand *= 1 - rd;
        if (rd > 0.5F) {
            const float wet = smooth(-0.25F, 0.45F, noise2(x / 3.4F, z / 3.4F, gen_.seed() + 131));
            col = {lerp(0.62F, 0.47F, wet), lerp(0.44F, 0.32F, wet), lerp(0.31F, 0.24F, wet)};
            avg = &AVG_SOIL;
            if (!soft_ && noise2(x / 1.3F, z / 1.3F, gen_.seed() + 132) > 0.40F) {
                hard = 0.7F;
                col = {0.60F, 0.55F, 0.52F};
                avg = &AVG_ROCK;
            }
        }
    }
    // На нетронутом склоне глубины нет, как бы круто он ни шёл: тень под дёрном и слои почвы -
    // только у вырытого.
    float deep = (c.height - y) / 4;
    if (soft_ && q.natural)
        deep *=
            std::max(smooth(1.0F, 5.0F, under), sunk); // на скалах темнеет плавно, а не с порога
    else if (soft_ && skin && gen_.density(x, y, z, c) < 0.12F)
        deep = 0;
    out.col.insert(out.col.end(), {clamp01(col.r / avg->r * 0.5F), clamp01(col.g / avg->g * 0.5F),
                                   clamp01(col.b / avg->b * 0.5F),
                                   clamp01(deep)}); // последнее - глубина под дёрном
    out.uv.insert(out.uv.end(), {grass, q.crystal * inv > 0.5F ? 2.0F : hard});
    out.uv2.insert(out.uv2.end(), {sand, frost > 0.004F ? -frost : heap}); // меньше нуля - снег
    for (const float v : {green.r / AVG_GRASS.r, green.g / AVG_GRASS.g, green.b / AVG_GRASS.b,
                          q.natural ? 2 - 2 * sunk : 0.0F}) // последнее - земля нетронутая
        out.turf.push_back(static_cast<std::uint8_t>(clamp01(v * 0.5F) * 255));
}

/// Перекопанная часть 8 м: сетка вдвое мельче, плотность и породы сглажены - края ям и куч круглые.
/// Считается с запасом E клеток во все стороны, чтобы у соседних частей край вышел одинаковым.
void World::mesh_fine(MeshData& out, ChunkKey part) const {
    constexpr int E = 4;
    constexpr int P = HN + 9;             // крупные точки от -4 до HN+4
    constexpr int F = 2 * HN + 2 + 2 * E; // мелкие, через полклетки
    constexpr int C = F - 1;
    constexpr int LO = E, HI = 2 * HN + E; // свои клетки
    const std::int32_t bx = part.x * HN - 4, by = part.y * HN - 4, bz = part.z * HN - 4;
    std::vector<Column> cols(P * P);
    for (int z = 0; z < P; ++z)
        for (int x = 0; x < P; ++x)
            cols[static_cast<std::size_t>(z * P + x)] =
                gen_.column(fl(bx + x) * VOX, fl(bz + z) * VOX);
    std::vector<float> den(P * P * P);
    std::vector<std::uint8_t> mat(P * P * P, NATURAL);
    std::array<bool, 6> bare{}; // с этой стороны сосед крупной сеткой
    auto id = [](int x, int y, int z) { return static_cast<std::size_t>((y * P + z) * P + x); };
    {
        const std::shared_lock lock(mutex_);
        const ChunkKey c0 = chunk_of(bx, by, bz);
        std::array<const Edit*, 8> near{};
        for (int i = 0; i < 8; ++i)
            near[static_cast<std::size_t>(i)] =
                find({c0.x + (i & 1), c0.y + (i >> 2), c0.z + ((i >> 1) & 1)});
        for (int y = 0; y < P; ++y)
            for (int z = 0; z < P; ++z)
                for (int x = 0; x < P; ++x) {
                    const int gx = bx + x - c0.x * CN, gy = by + y - c0.y * CN,
                              gz = bz + z - c0.z * CN;
                    const Edit* e =
                        near[static_cast<std::size_t>((gy / CN) * 4 + (gz / CN) * 2 + gx / CN)];
                    if (e == nullptr)
                        continue;
                    const std::size_t q = at(gx % CN, gy % CN, gz % CN);
                    den[id(x, y, z)] = static_cast<float>(e->d[q]) / QD;
                    mat[id(x, y, z)] = e->m[q];
                }
        for (int i = 0; i < 6; ++i) {
            const int d = i % 2 == 0 ? -1 : 1;
            bare[static_cast<std::size_t>(i)] =
                !fine_.contains({part.x + (i / 2 == 0 ? d : 0), part.y + (i / 2 == 1 ? d : 0),
                                 part.z + (i / 2 == 2 ? d : 0)});
        }
    }
    bool pos = false, neg = false;
    for (int z = 0; z < P; ++z)
        for (int x = 0; x < P; ++x) {
            Generator::Shaft shaft(gen_, fl(bx + x) * VOX, fl(bz + z) * VOX,
                                   cols[static_cast<std::size_t>(z * P + x)]);
            for (int y = 0; y < P; ++y) {
                float& d = den[id(x, y, z)];
                if (mat[id(x, y, z)] == NATURAL)
                    d = std::clamp(shaft.density(fl(by + y) * VOX), -127 / QD, 127 / QD);
                (d > 0 ? pos : neg) = true;
            }
        }
    if (!pos || !neg)
        return;
    // Мелкая точка i стоит в (i + 3) / 2 крупных. Веса квадратичного сплайна: на целой точке
    // 1/8, 3/4, 1/8, посередине 1/2 и 1/2.
    int k0[F];
    float w0[F][3];
    for (int i = 0; i < F; ++i) {
        const int u = i + 3;
        const bool whole = u % 2 == 0;
        k0[i] = whole ? u / 2 - 1 : u / 2;
        w0[i][0] = whole ? 0.125F : 0.5F;
        w0[i][1] = whole ? 0.75F : 0.5F;
        w0[i][2] = whole ? 0.125F : 0.0F;
    }
    auto blend = [&](int i, auto&& get) {
        float v = w0[i][0] * get(k0[i]) + w0[i][1] * get(k0[i] + 1);
        return w0[i][2] > 0 ? v + w0[i][2] * get(k0[i] + 2) : v;
    };
    std::vector<float> a(P * P * F), b(P * F * F), fine(F * F * F);
    for (int y = 0; y < P; ++y)
        for (int z = 0; z < P; ++z)
            for (int x = 0; x < F; ++x)
                a[static_cast<std::size_t>((y * P + z) * F + x)] =
                    blend(x, [&](int k) { return den[id(k, y, z)]; });
    for (int y = 0; y < P; ++y)
        for (int z = 0; z < F; ++z)
            for (int x = 0; x < F; ++x)
                b[static_cast<std::size_t>((y * F + z) * F + x)] = blend(
                    z, [&](int k) { return a[static_cast<std::size_t>((y * P + k) * F + x)]; });
    auto fid = [](int x, int y, int z) { return static_cast<std::size_t>((y * F + z) * F + x); };
    for (int y = 0; y < F; ++y)
        for (int z = 0; z < F; ++z)
            for (int x = 0; x < F; ++x)
                fine[fid(x, y, z)] = blend(
                    y, [&](int k) { return b[static_cast<std::size_t>((k * F + z) * F + x)]; });
    MeshData m;
    std::vector<std::array<std::int8_t, 3>> side; // у какого края части стоит вершина
    std::vector<bool> border;
    std::vector<std::uint8_t> native(P * P * P,
                                     NATURAL); // порода нетронутых точек, по мере надобности
    std::vector<std::int32_t> vert(C * C * C, -1);
    auto spline = [](float v) {
        v = std::fabs(v);
        return v < 0.5F ? 0.75F - v * v : v < 1.5F ? 0.5F * (1.5F - v) * (1.5F - v) : 0.0F;
    };
    for (int y = 0; y < C; ++y)
        for (int z = 0; z < C; ++z)
            for (int x = 0; x < C; ++x) {
                float d[8];
                for (int k = 0; k < 8; ++k)
                    d[k] = fine[fid(x + (k & 1), y + ((k >> 1) & 1), z + (k >> 2))];
                Node v;
                if (!cell_node(d, v))
                    continue;
                // Место в крупных точках; породы берём чуть глубже поверхности.
                const float ux = (fl(x) + v.x + 3) * 0.5F, uy = (fl(y) + v.y + 3) * 0.5F,
                            uz = (fl(z) + v.z + 3) * 0.5F;
                const float wx = (fl(bx) + ux) * VOX, wy = (fl(by) + uy) * VOX,
                            wz = (fl(bz) + uz) * VOX;
                const float sx = ux - v.nx * 0.35F, sy = uy - v.ny * 0.35F, sz = uz - v.nz * 0.35F;
                const int ix = std::clamp(static_cast<int>(std::lround(sx)), 1, P - 2),
                          iy = std::clamp(static_cast<int>(std::lround(sy)), 1, P - 2),
                          iz = std::clamp(static_cast<int>(std::lround(sz)), 1, P - 2);
                Mix q;
                q.natural = false;
                for (int j = iy - 1; j <= iy + 1; ++j)
                    for (int k = iz - 1; k <= iz + 1; ++k)
                        for (int i = ix - 1; i <= ix + 1; ++i) {
                            const std::size_t p = id(i, j, k);
                            const float w =
                                spline(fl(i) - sx) * spline(fl(j) - sy) * spline(fl(k) - sz);
                            if (den[p] <= 0 || w < 0.002F)
                                continue;
                            if ((mat[p] == NATURAL || mat[p] == M_SAND) && native[p] == NATURAL)
                                native[p] = gen_.material(
                                    fl(bx + i) * VOX, fl(by + j) * VOX, fl(bz + k) * VOX,
                                    cols[static_cast<std::size_t>(k * P + i)]);
                            const Mat here =
                                static_cast<Mat>(mat[p] != NATURAL ? mat[p] : native[p]);
                            q.add(here, w);
                            // Песок, который лежит тут от века: на нём у моря растёт дёрн, и от
                            // копки рядом он никуда не девается.
                            if (here == M_SAND && native[p] == M_SAND)
                                q.shore += w;
                        }
                vert[static_cast<std::size_t>((y * C + z) * C + x)] =
                    static_cast<std::int32_t>(m.pos.size() / 3);
                m.pos.insert(m.pos.end(), {(ux - 4) * VOX, (uy - 4) * VOX, (uz - 4) * VOX});
                m.nrm.insert(m.nrm.end(), {v.nx, v.ny, v.nz});
                auto end = [](int i) {
                    return static_cast<std::int8_t>(i == LO ? -1 : i == HI ? 1 : 0);
                };
                side.push_back({end(x), end(y), end(z)});
                border.push_back(x == 0 || y == 0 || z == 0 || x == C - 1 || y == C - 1 ||
                                 z == C - 1);
                look(m, q, cols[static_cast<std::size_t>(iz * P + ix)], wx, wy, wz, v.ny,
                     cols[static_cast<std::size_t>(iz * P + ix)].height);
            }
    std::vector<bool> own;
    // Грани строятся по рёбрам сетки: своя та, у которой своё ребро.
    faces(
        m, vert, C, [&](int x, int y, int z) { return fine[fid(x, y, z)] > 0; },
        [&](int x, int y, int z) {
            own.resize(m.idx.size() / 3,
                       x > LO && x <= HI && y > LO && y <= HI && z > LO && z <= HI);
        });
    round_edges(m, border, 3);
    soften(m, own, side);
    soften(m, own, side);
    // Оставить только своё.
    std::vector<std::int32_t> turn(m.pos.size() / 3, -1);
    std::unordered_map<std::uint64_t, std::pair<std::int32_t, std::int32_t>> open;
    std::vector<std::array<std::int8_t, 3>> edge;
    for (std::size_t i = 0; i < m.idx.size(); i += 3) {
        if (!own[i / 3])
            continue;
        std::array<std::int32_t, 3> t{};
        for (std::size_t k = 0; k < 3; ++k) {
            const auto v = static_cast<std::size_t>(m.idx[i + k]);
            if (turn[v] < 0) {
                turn[v] = static_cast<std::int32_t>(out.pos.size() / 3);
                out.pos.insert(out.pos.end(), {m.pos[v * 3], m.pos[v * 3 + 1], m.pos[v * 3 + 2]});
                out.nrm.insert(out.nrm.end(), {m.nrm[v * 3], m.nrm[v * 3 + 1], m.nrm[v * 3 + 2]});
                out.uv.insert(out.uv.end(), {m.uv[v * 2], m.uv[v * 2 + 1]});
                out.uv2.insert(out.uv2.end(), {m.uv2[v * 2], m.uv2[v * 2 + 1]});
                for (std::size_t j = 0; j < 4; ++j) {
                    out.col.push_back(m.col[v * 4 + j]);
                    out.turf.push_back(m.turf[v * 4 + j]);
                }
                edge.push_back(side[v]);
            }
            t[k] = turn[v];
        }
        out.idx.insert(out.idx.end(), t.begin(), t.end());
        for (std::size_t k = 0; k < 3; ++k) {
            const auto &p = edge[static_cast<std::size_t>(t[k])],
                       &q = edge[static_cast<std::size_t>(t[(k + 1) % 3])];
            if ((p[0] == 0 || p[0] != q[0]) && (p[1] == 0 || p[1] != q[1]) &&
                (p[2] == 0 || p[2] != q[2]))
                continue;
            const std::uint64_t key = edge_key(t[k], t[(k + 1) % 3]);
            if (open.erase(key) == 0)
                open[key] = {t[k], t[(k + 1) % 3]};
        }
    }
    // Рядом крупная сетка: её крайние вершины лежат в той же полосе в полметра, но не там, где
    // наши. Сшиваем кромку с ними: просто вытянутая наружу губа до них не доставала, и в кольцо
    // стыка было видно небо.
    std::unordered_map<std::int32_t, std::int32_t> knot; // клетка соседа -> наша копия его вершины
    auto sew = [&](std::size_t v, const std::array<int, 3>& fix) {
        std::array<int, 3> c{};
        std::array<float, 3> at{};
        for (std::size_t k = 0; k < 3; ++k) {
            at[k] = out.pos[v * 3 + k] / VOX + 4;
            c[k] = fix[k] != 0 ? (fix[k] < 0 ? 3 : HN + 3) : static_cast<int>(std::floor(at[k]));
        }
        std::int32_t best = -1;
        float near = 1e9F;
        Node got;
        std::array<float, 3> spot{};
        for (int i = 0; i < 27; ++i) {
            const std::array<int, 3> d{i % 3 - 1, i / 9 - 1, i / 3 % 3 - 1};
            std::array<int, 3> q{};
            bool ok = true;
            for (std::size_t k = 0; k < 3; ++k) {
                q[k] = c[k] + d[k];
                ok = ok && (fix[k] == 0 || d[k] == 0) && q[k] >= 0 && q[k] < P - 1;
            }
            if (!ok)
                continue;
            float g[8];
            for (int k = 0; k < 8; ++k)
                g[k] = den[id(q[0] + (k & 1), q[1] + ((k >> 1) & 1), q[2] + (k >> 2))];
            Node n;
            if (!cell_node(g, n))
                continue;
            const std::array<float, 3> to{fl(q[0]) + n.x, fl(q[1]) + n.y, fl(q[2]) + n.z};
            const float far = (to[0] - at[0]) * (to[0] - at[0]) +
                              (to[1] - at[1]) * (to[1] - at[1]) + (to[2] - at[2]) * (to[2] - at[2]);
            if (far < near) {
                near = far;
                got = n;
                spot = to;
                best = (q[1] * P + q[2]) * P + q[0];
            }
        }
        if (best < 0)
            return static_cast<std::int32_t>(v);
        const auto [it, fresh] =
            knot.try_emplace(best, static_cast<std::int32_t>(out.pos.size() / 3));
        if (fresh) {
            for (const float x : spot)
                out.pos.push_back((x - 4) * VOX);
            copy_tail(out, v);
            float* n = &out.nrm[out.nrm.size() - 3];
            n[0] = got.nx;
            n[1] = got.ny;
            n[2] = got.nz;
        }
        return it->second;
    };
    for (const auto& [unused, e] : open) {
        const auto p = static_cast<std::size_t>(e.first), q = static_cast<std::size_t>(e.second);
        std::array<int, 3> fix{};
        for (std::size_t k = 0; k < 3; ++k)
            if (edge[p][k] != 0 && edge[p][k] == edge[q][k] &&
                bare[k * 2 + (edge[p][k] > 0 ? 1U : 0U)])
                fix[k] = edge[p][k];
        if (fix[0] == 0 && fix[1] == 0 && fix[2] == 0)
            continue;
        const std::int32_t a = sew(p, fix), b = sew(q, fix);
        // Полоса видна с обеих сторон: какая из них лицевая, зависит от того, чья кромка выше.
        for (const std::array<std::int32_t, 3>& t :
             {std::array{e.first, a, e.second}, std::array{e.second, a, b}})
            if (t[0] != t[1] && t[1] != t[2] && t[0] != t[2])
                out.idx.insert(out.idx.end(), {t[0], t[1], t[2], t[0], t[2], t[1]});
    }
}

/// Нетронутая земля: одна вершина на клетку полметра. at - угол в точках, n - сторона в клетках.
MeshData World::mesh_plain(ChunkKey corner, int n) const {
    const int P = n + 2; // точки от -1 до n
    MeshData out;
    const std::int32_t bx = corner.x - 1, by = corner.y - 1, bz = corner.z - 1;
    std::vector<Column> cols(static_cast<std::size_t>(P * P));
    float hi = -1e9F;
    for (int z = 0; z < P; ++z)
        for (int x = 0; x < P; ++x) {
            cols[static_cast<std::size_t>(z * P + x)] =
                gen_.column(fl(bx + x) * VOX, fl(bz + z) * VOX);
            hi = std::max(hi, cols[static_cast<std::size_t>(z * P + x)].height);
        }
    if (hi + 4 < fl(by) * VOX)
        return out;
    std::vector<float> den(static_cast<std::size_t>(P * P * P));
    auto id = [P](int x, int y, int z) { return static_cast<std::size_t>((y * P + z) * P + x); };
    bool pos = false, neg = false;
    for (int z = 0; z < P; ++z)
        for (int x = 0; x < P; ++x) {
            Generator::Shaft shaft(gen_, fl(bx + x) * VOX, fl(bz + z) * VOX,
                                   cols[static_cast<std::size_t>(z * P + x)]);
            for (int y = 0; y < P; ++y) {
                const float d = shaft.density(fl(by + y) * VOX);
                den[id(x, y, z)] = d;
                (d > 0 ? pos : neg) = true;
            }
        }
    if (!pos || !neg)
        return out;
    const int C = n + 1;
    std::vector<std::int32_t> vert(static_cast<std::size_t>(C * C * C), -1);
    for (int y = 0; y < C; ++y)
        for (int z = 0; z < C; ++z)
            for (int x = 0; x < C; ++x) {
                float d[8];
                for (int k = 0; k < 8; ++k)
                    d[k] = den[id(x + (k & 1), y + ((k >> 1) & 1), z + (k >> 2))];
                Node v;
                if (!cell_node(d, v))
                    continue;
                // Порода - у твёрдой вершины клетки, ближней к поверхности.
                int bk = -1;
                for (int k = 0; k < 8; ++k)
                    if (d[k] > 0 && (bk < 0 || d[k] < d[bk]))
                        bk = k;
                const int mx = x + (bk & 1), my = y + ((bk >> 1) & 1), mz = z + (bk >> 2);
                const Column& c = cols[static_cast<std::size_t>(mz * P + mx)];
                Mix q;
                q.add(gen_.material(fl(bx + mx) * VOX, fl(by + my) * VOX, fl(bz + mz) * VOX, c), 1);
                const float ox = (fl(x) + v.x - 1) * VOX, oy = (fl(y) + v.y - 1) * VOX,
                            oz = (fl(z) + v.z - 1) * VOX;
                vert[static_cast<std::size_t>((y * C + z) * C + x)] =
                    static_cast<std::int32_t>(out.pos.size() / 3);
                out.pos.insert(out.pos.end(), {ox, oy, oz});
                out.nrm.insert(out.nrm.end(), {v.nx, v.ny, v.nz});
                const std::size_t e = static_cast<std::size_t>(z * P + x),
                                  e1 = e + static_cast<std::size_t>(P);
                const float level = lerp(lerp(cols[e].height, cols[e + 1].height, v.x),
                                         lerp(cols[e1].height, cols[e1 + 1].height, v.x), v.z);
                look(out, q, c, fl(corner.x) * VOX + ox, fl(corner.y) * VOX + oy,
                     fl(corner.z) * VOX + oz, v.ny, level);
            }
    faces(
        out, vert, C, [&](int x, int y, int z) { return den[id(x, y, z)] > 0; },
        [](int, int, int) {});
    std::vector<bool> border(out.pos.size() / 3);
    for (std::size_t i = 0; i < border.size(); ++i)
        for (std::size_t k = 0; k < 3; ++k)
            border[i] = border[i] || out.pos[i * 3 + k] < 0.05F ||
                        out.pos[i * 3 + k] > fl(n) * VOX - VOX - 0.05F;
    round_edges(out, border, 4);
    return out;
}

MeshData World::build_chunk(ChunkKey k) const {
    return mesh_plain({k.x * CN, k.y * CN, k.z * CN}, CN);
}

MeshData World::build_part(ChunkKey k) const {
    bool fine = false;
    {
        const std::shared_lock lock(mutex_);
        fine = fine_.contains(k);
    }
    if (!fine)
        return mesh_plain({k.x * HN, k.y * HN, k.z * HN}, HN);
    MeshData out;
    mesh_fine(out, k);
    return out;
}

MeshData World::build_far(float x0, float z0, float size, int res) const {
    MeshData out;
    const int n = res + 1;
    const float step = size / fl(res);
    std::vector<Column> cols(static_cast<std::size_t>(n * n));
    for (int j = 0; j < n; ++j)
        for (int i = 0; i < n; ++i)
            cols[static_cast<std::size_t>(j * n + i)] =
                gen_.column(x0 + fl(i) * step, z0 + fl(j) * step);
    auto h = [&](int i, int j) {
        return cols[static_cast<std::size_t>(std::clamp(j, 0, n - 1) * n + std::clamp(i, 0, n - 1))]
            .height;
    };
    for (int j = 0; j < n; ++j)
        for (int i = 0; i < n; ++i) {
            const Column& c = cols[static_cast<std::size_t>(j * n + i)];
            float gx = -(h(i + 1, j) - h(i - 1, j)) / (step * (i == 0 || i == n - 1 ? 1.0F : 2.0F)),
                  gz = -(h(i, j + 1) - h(i, j - 1)) / (step * (j == 0 || j == n - 1 ? 1.0F : 2.0F));
            const float len = std::sqrt(gx * gx + gz * gz + 1);
            gx /= len;
            gz /= len;
            const float ny = 1 / len;
            // Дальняя земля чуть ниже ближней, но у воды - вровень: на пологом пляже иначе уезжает
            // кромка.
            const float sink = 0.05F + 0.30F * smooth(0.8F, 2.6F, std::fabs(c.height));
            out.pos.insert(out.pos.end(), {fl(i) * step, c.height - sink, fl(j) * step});
            out.nrm.insert(out.nrm.end(), {gx, ny, gz});
            const float x = x0 + fl(i) * step, z = z0 + fl(j) * step;
            Mix q;
            q.add(gen_.material(x, c.height - 0.2F, z, c), 1);
            look(out, q, c, x, c.height, z, ny, c.height);
        }
    for (int j = 0; j < res; ++j)
        for (int i = 0; i < res; ++i) {
            const int a = j * n + i;
            out.idx.insert(out.idx.end(), {a, a + 1, a + n + 1, a, a + n + 1, a + n});
        }
    // Юбка по краю прячет щели между плитками разной подробности.
    auto skirt = [&](int a, int b) {
        const auto base = static_cast<std::int32_t>(out.pos.size() / 3);
        for (const int v : {a, b}) {
            const auto q = static_cast<std::size_t>(v);
            out.pos.insert(out.pos.end(), {out.pos[q * 3], out.pos[q * 3 + 1] - step * 0.6F - 1,
                                           out.pos[q * 3 + 2]});
            copy_tail(out, q);
        }
        out.idx.insert(out.idx.end(), {a, base, b, b, base, base + 1});
    };
    for (int i = 0; i < res; ++i) {
        skirt(i, i + 1);
        skirt((n - 1) * n + i + 1, (n - 1) * n + i);
        skirt((i + 1) * n, i * n);
        skirt(i * n + n - 1, (i + 1) * n + n - 1);
    }
    return out;
}

void World::settle(std::int32_t ix, std::int32_t iz, std::int32_t iy0, std::int32_t iy1,
                   EditResult& r) {
    // Сыпучее над пустотой падает вниз.
    const Column c = gen_.column(fl(ix) * VOX, fl(iz) * VOX);
    std::int32_t a = iy0;
    while (a > iy0 - 24 && point_d(ix, a, iz, &c) <= 0)
        --a; // дно пустоты
    std::int32_t b = iy0;
    while (b < iy1 + 3 && point_d(ix, b, iz, &c) <= 0)
        ++b; // начало нависшего
    if (b >= iy1 + 3 || b - a < 2 || !loose(point_m(ix, b, iz, &c)))
        return;
    std::int32_t e = b;
    while (e < b + 24 && point_d(ix, e, iz, &c) > 0 && loose(point_m(ix, e, iz, &c)))
        ++e;
    const Mat was = point_m(ix, b, iz, &c),
              m = was == M_TURF ? M_DIRT : was; // упавший дёрн - уже земля
    const std::int32_t run = e - b;
    for (std::int32_t y = a + 1; y < e; ++y) {
        const float inside = fl(a + run - y) + 0.5F;
        set_point(ix, y, iz, std::clamp(inside * VOX, -4.0F, 4.0F), m, r);
    }
}

/// Мягкая земля не держит острых гребней, перемычек и козырьков между двумя соседними выемками: они осыпаются, и край ямы
/// выходит округлым. Ровное и вогнутое остаётся как есть, прибавиться земле неоткуда.
void World::crumble(ChunkKey lo, ChunkKey hi, EditResult& out) {
    const std::int32_t nx = hi.x - lo.x + 3, ny = hi.y - lo.y + 3, nz = hi.z - lo.z + 3;
    const auto id = [&](std::int32_t x, std::int32_t y, std::int32_t z) {
        return static_cast<std::size_t>((y * nz + z) * nx + x);
    };
    std::vector<float> d(static_cast<std::size_t>(nx) * static_cast<std::size_t>(ny) *
                         static_cast<std::size_t>(nz));
    for (std::int32_t z = 0; z < nz; ++z)
        for (std::int32_t x = 0; x < nx; ++x) {
            const Column c = gen_.column(fl(lo.x - 1 + x) * VOX, fl(lo.z - 1 + z) * VOX);
            for (std::int32_t y = 0; y < ny; ++y)
                d[id(x, y, z)] =
                    std::clamp(point_d(lo.x - 1 + x, lo.y - 1 + y, lo.z - 1 + z, &c), -1.0F, 1.0F);
        }
    for (std::int32_t y = 1; y + 1 < ny; ++y)
        for (std::int32_t z = 1; z + 1 < nz; ++z)
            for (std::int32_t x = 1; x + 1 < nx; ++x) {
                const float here = d[id(x, y, z)];
                if (here < -0.1F || here > 0.45F)
                    continue; // пусто или в глубине
                const float mean = (d[id(x - 1, y, z)] + d[id(x + 1, y, z)] + d[id(x, y, z - 1)] +
                                    d[id(x, y, z + 1)] + d[id(x, y - 1, z)] + d[id(x, y + 1, z)]) /
                                   6;
                if (mean > here - 0.06F)
                    continue;
                const std::int32_t px = lo.x - 1 + x, py = lo.y - 1 + y, pz = lo.z - 1 + z;
                const Mat m = point_m(px, py, pz);
                // Дёрн держат корни: пока под ним земля, край срезан ровно. Висит без опоры - обваливается с ней.
                if (material_hardness(m) > 0.3F || (m == M_TURF && d[id(x, y - 1, z)] > 0.2F))
                    continue;
                const float now = here - (here - mean - 0.06F) * 0.7F;
                out.removed[plain(m)] +=
                    (clamp01(here / VOX + 0.5F) - clamp01(now / VOX + 0.5F)) * VOX * VOX * VOX;
                set_point(px, py, pz, now, m == M_TURF ? M_DIRT : m, out);
            }
}

EditResult World::dig(Vec3 p, float r, float max_hard, float squash) {
    EditResult out;
    const std::unique_lock lock(mutex_);
    ++stamp_; // прежние ответы о земле и воде больше не годятся, см. Seen
    const float reach = r + 1.0F;
    const std::int32_t x0 = cell((p.x - reach) / VOX), x1 = cell((p.x + reach) / VOX) + 1,
                       y0 = cell((p.y - reach) / VOX), y1 = cell((p.y + reach) / VOX) + 1,
                       z0 = cell((p.z - reach) / VOX), z1 = cell((p.z + reach) / VOX) + 1;
    for (std::int32_t z = z0; z <= z1; ++z)
        for (std::int32_t x = x0; x <= x1; ++x) {
            const Column c = gen_.column(fl(x) * VOX, fl(z) * VOX);
            const float was = surface_nl(fl(x) * VOX, fl(z) * VOX, p.y + reach);
            for (std::int32_t y = y0; y <= y1; ++y) {
                const float dx = fl(x) * VOX - p.x, dy = (fl(y) * VOX - p.y) * squash,
                            dz = fl(z) * VOX - p.z;
                const float dist = std::sqrt(dx * dx + dy * dy + dz * dz) - r +
                                   0.10F * noise3(fl(x) * 0.4F, fl(y) * 0.4F, fl(z) * 0.4F, 5);
                if (dist > 0.9F)
                    continue;
                const float old = point_d(x, y, z, &c);
                const float now = std::min(old, dist);
                if (now >= old - 0.01F)
                    continue;
                const Mat m = point_m(x, y, z, &c);
                const float occ_old = clamp01(old / VOX + 0.5F),
                            occ_new = clamp01(now / VOX + 0.5F);
                if (old > 0 && material_hardness(m) > max_hard) {
                    // Твёрдое в глубине, куда удар и не доставал, ему не помеха: иначе на рыхлом поверх камня яма встаёт.
                    out.blocked += occ_new < occ_old ? 1.0F : 0.0F;
                    continue;
                }
                out.cut += (occ_old - occ_new) * VOX * VOX * VOX;
                out.removed[plain(m)] += (occ_old - occ_new) * VOX * VOX * VOX;
                set_point(x, y, z, now, m, out);
            }
            // Дёрн срезается с первого же удара целиком: дальше сразу видна земля.
            // Искать с воздуха: от самой земли высота выходит на ладонь ниже, и дёрн пропадал
            // заплатами в двух шагах от ямы.
            if (const float s = surface_nl(fl(x) * VOX, fl(z) * VOX, was + VOX); s < was - 0.03F)
                for (std::int32_t y = near_point(s) - 1; y <= near_point(was) + 1; ++y)
                    if (point_m(x, y, z, &c) == M_TURF)
                        set_point(x, y, z, point_d(x, y, z, &c), M_DIRT, out);
        }
    crumble({x0, y0, z0}, {x1, y1, z1}, out);
    for (std::int32_t z = z0 + 1; z < z1; ++z)
        for (std::int32_t x = x0 + 1; x < x1; ++x) {
            const std::int32_t mid = near_point(p.y);
            if (point_d(x, mid, z) <= 0)
                settle(x, z, mid, y1, out);
        }
    return out;
}

/// Мягкая почва под травой: у воды это глина, местами галька. Вырванный пень рыхлит любую.
static bool earthy(Mat m) {
    return m == M_TURF || m == M_DIRT || m == M_CLAY || m == M_GRAVEL;
}

EditResult World::dent(Vec3 p, float r, float deep) {
    EditResult out;
    const std::unique_lock lock(mutex_);
    ++stamp_; // прежние ответы о земле и воде больше не годятся, см. Seen
    r = std::max(r, 0.45F); // столбцы стоят через полметра: в круг поменьше не попал бы ни один
    const float reach =
        r + 0.45F; // края покатые: до дна земля сходит плавно, а не ступенькой в один столбик
    for (std::int32_t z = cell((p.z - reach) / VOX); z <= cell((p.z + reach) / VOX) + 1; ++z)
        for (std::int32_t x = cell((p.x - reach) / VOX); x <= cell((p.x + reach) / VOX) + 1; ++x) {
            const float dx = fl(x) * VOX - p.x, dz = fl(z) * VOX - p.z;
            const float low =
                deep * smooth(reach, std::max(r - 0.40F, 0.0F), std::sqrt(dx * dx + dz * dz));
            if (low < 0.02F)
                continue;
            const Column c = gen_.column(fl(x) * VOX, fl(z) * VOX);
            const float was = surface_nl(fl(x) * VOX, fl(z) * VOX, p.y + 1), now = was - low;
            const std::int32_t top = near_point(was) + 1;
            if (std::abs(was - p.y) > 1 || material_hardness(point_m(x, top - 2, z, &c)) > 0.5F)
                continue; // здесь обрыв или скала
            for (std::int32_t y = cell(now / VOX) - 1; y <= top; ++y) {
                const Mat m = point_m(x, y, z, &c);
                set_point(x, y, z, std::min(point_d(x, y, z, &c), now - fl(y) * VOX),
                          low > deep * 0.35F && earthy(m) ? M_LOOSE : m, out);
            }
        }
    return out;
}

EditResult World::pour(Vec3 p, float volume, Mat m) {
    EditResult out;
    if (m == M_DIRT)
        m = M_LOOSE;
    const std::unique_lock lock(mutex_);
    ++stamp_; // прежние ответы о земле и воде больше не годятся, см. Seen
    std::map<std::pair<std::int32_t, std::int32_t>, std::pair<float, float>> cols; // было, стало
    auto col = [&](std::int32_t x, std::int32_t z) -> std::pair<float, float>& {
        auto [it, fresh] = cols.try_emplace({x, z});
        if (fresh) {
            const float s = surface_nl(fl(x) * VOX, fl(z) * VOX, p.y + 1.0F);
            it->second = {s, s};
        }
        return it->second;
    };
    const float q = 0.02F, rise = q / (VOX * VOX);
    std::uint32_t salt = hash3(near_point(p.x), near_point(p.z), near_point(p.y), 9);
    while (volume > 0) {
        std::int32_t x = near_point(p.x), z = near_point(p.z);
        salt = salt * 1664525U + 1013904223U;
        x += static_cast<std::int32_t>((salt >> 9U) % 3U) - 1;
        z += static_cast<std::int32_t>((salt >> 14U) % 3U) - 1;
        for (int hop = 0; hop < 24; ++hop) {
            const float here = col(x, z).second;
            float best = here - 0.36F;
            std::int32_t bx = x, bz = z;
            for (int k = 0; k < 8; ++k) {
                static constexpr int DX[8] = {1, -1, 0, 0, 1, 1, -1, -1},
                                     DZ[8] = {0, 0, 1, -1, 1, -1, 1, -1};
                const float t = col(x + DX[k], z + DZ[k]).second + (k > 3 ? 0.15F : 0.0F);
                if (t < best) {
                    best = t;
                    bx = x + DX[k];
                    bz = z + DZ[k];
                }
            }
            if (bx == x && bz == z)
                break;
            x = bx;
            z = bz;
        }
        col(x, z).second += rise;
        volume -= q;
    }
    for (const auto& [k, v] : cols) {
        if (v.second <= v.first + 0.01F)
            continue;
        for (std::int32_t y = near_point(v.first) - 2; y <= near_point(v.second) + 3; ++y) {
            const float s = v.second - fl(y) * VOX, old = point_d(k.first, y, k.second);
            if (s > old)
                set_point(k.first, y, k.second, std::min(s, 4.0F),
                          fl(y) * VOX > v.first - 0.35F ? m : point_m(k.first, y, k.second), out);
        }
    }
    return out;
}

EditResult World::pack(Vec3 p, float r) {
    EditResult out;
    const std::unique_lock lock(mutex_);
    ++stamp_; // прежние ответы о земле и воде больше не годятся, см. Seen
    const std::int32_t n = static_cast<std::int32_t>(r / VOX) + 1, cx = near_point(p.x),
                       cz = near_point(p.z);
    for (std::int32_t z = cz - n; z <= cz + n; ++z)
        for (std::int32_t x = cx - n; x <= cx + n; ++x) {
            const float d = std::hypot(fl(x) * VOX - p.x, fl(z) * VOX - p.z);
            if (d > r)
                continue;
            const float s = surface_nl(fl(x) * VOX, fl(z) * VOX, p.y + 1.0F);
            const std::int32_t iy = near_point(s);
            Mat m = point_m(x, iy, z);
            if (point_d(x, iy, z) <= 0)
                m = point_m(x, iy - 1, z);
            if (m != M_DIRT && m != M_LOOSE && m != M_TILLED && m != M_SAND && m != M_CLAY &&
                m != M_GRAVEL && m != M_SNOW)
                continue;
            // Нетронутая земля слежалась за века: под прыжками она не проседает, утаптывают насыпь и
            // рыхлое.
            const Column c = gen_.column(fl(x) * VOX, fl(z) * VOX);
            if (m != M_LOOSE && m != M_TILLED && s < c.height + rough(x, z, c) + 0.02F)
                continue;
            const float down = 0.07F * (1 - d / r);
            for (std::int32_t y = iy - 2; y <= iy + 2; ++y)
                set_point(x, y, z, point_d(x, y, z) - down,
                          y > iy - 2 && plain(m) == M_DIRT ? M_PACKED : point_m(x, y, z), out);
        }
    return out;
}

EditResult World::paint(Vec3 p, float r, Mat m) {
    EditResult out;
    const std::unique_lock lock(mutex_);
    ++stamp_; // прежние ответы о земле и воде больше не годятся, см. Seen
    const std::int32_t n = static_cast<std::int32_t>(r / VOX) + 1, cx = near_point(p.x),
                       cz = near_point(p.z);
    for (std::int32_t z = cz - n; z <= cz + n; ++z)
        for (std::int32_t x = cx - n; x <= cx + n; ++x) {
            if (std::hypot(fl(x) * VOX - p.x, fl(z) * VOX - p.z) > r)
                continue;
            const std::int32_t iy = near_point(surface_nl(fl(x) * VOX, fl(z) * VOX, p.y + 1.0F));
            for (std::int32_t y = iy - 1; y <= iy + 1; ++y) {
                const Mat old = point_m(x, y, z);
                if (material_hardness(old) < 0.3F)
                    set_point(x, y, z, point_d(x, y, z), m, out);
            }
        }
    return out;
}

Roof World::roof(Vec3 p) const {
    Roof out;
    const std::shared_lock lock(mutex_);
    auto solid = [&](float x, float y, float z) {
        return point_d(near_point(x), near_point(y), near_point(z)) > 0;
    };
    float y = p.y;
    if (solid(p.x, y, p.z))
        y += VOX;
    if (solid(p.x, y, p.z))
        return out;
    float up = y;
    while (up < y + 6 && !solid(p.x, up, p.z))
        up += VOX;
    if (up >= y + 6)
        return out;
    float th = 0;
    while (th < 14 && solid(p.x, up + th, p.z))
        th += VOX;
    float fy = y;
    while (fy > y - 12 && !solid(p.x, fy, p.z))
        fy -= VOX;
    // Меряем пролёт на полметра ниже свода: бугры на потолке - не опора.
    const float level = std::max(up - 1.1F, fy + 0.9F);
    out = {true, p.x, up,
           p.z,  99,  0,
           th,   fy,  plain(point_m(near_point(p.x), near_point(up), near_point(p.z)))};
    for (int k = 0; k < 4; ++k) {
        const float a = 0.7853982F * fl(k), dx = std::cos(a), dz = std::sin(a);
        float s = 0;
        for (const float g : {1.0F, -1.0F}) {
            float t = VOX;
            while (t < 9 && !solid(p.x + dx * t * g, level, p.z + dz * t * g))
                t += VOX;
            s += t;
        }
        out.span = std::min(out.span, s);
    }
    // Тонкая кровля слабее, толстая держит чуть лучше.
    out.limit = material_span(out.mat) * lerp(0.55F, 1.0F, smooth(0.4F, 2.0F, th));
    return out;
}

float World::level_nl(std::int32_t cx, std::int32_t cz) const {
    const auto it = wet_.find({cx, 0, cz});
    if (it != wet_.end())
        return it->second;
    return gen_.height(fl(cx) + 0.5F, fl(cz) + 0.5F) < -0.15F ? 0.0F : -1000.0F;
}
float World::water_level(float x, float z) const {
    const std::shared_lock lock(mutex_);
    const std::int32_t cx = cell(x), cz = cell(z);
    Seen::Level& q =
        seen().level[Seen::slot(static_cast<std::uint32_t>(cx), static_cast<std::uint32_t>(cz))];
    if (std::isnan(q.y) || q.cx != cx || q.cz != cz)
        q = {cx, cz, level_nl(cx, cz)};
    return q.y;
}

std::vector<ChunkKey> World::flood(float x, float z, float r) {
    const std::unique_lock lock(mutex_);
    ++stamp_; // прежние ответы о земле и воде больше не годятся, см. Seen
    std::unordered_set<ChunkKey, KeyHash> tiles;
    std::deque<std::pair<std::int32_t, std::int32_t>> queue;
    for (std::int32_t j = cell(z - r) - 1; j <= cell(z + r) + 1; ++j)
        for (std::int32_t i = cell(x - r) - 1; i <= cell(x + r) + 1; ++i)
            queue.emplace_back(i, j);
    int budget = 3000;
    while (!queue.empty() && budget-- > 0) {
        const auto [i, j] = queue.front();
        queue.pop_front();
        const float now = level_nl(i, j);
        const float wx = fl(i) + 0.5F, wz = fl(j) + 0.5F;
        const Column c = gen_.column(wx, wz);
        const float ground = surface_nl(wx, wz, c.height + 9);
        float level = now;
        static constexpr int DX[4] = {1, -1, 0, 0}, DZ[4] = {0, 0, 1, -1};
        for (int k = 0; k < 4; ++k) {
            const float t = level_nl(i + DX[k], j + DZ[k]);
            if (t > ground + 0.05F && t > level + 0.01F)
                level = t;
        }
        // Грунтовая вода в каждой точке стоит по-своему, но зеркало у ямы одно: уровень задаёт
        // первая затопленная клетка, остальные его только подхватывают. Иначе в овраге вода висит
        // ступенями.
        if (level < -900 && ground < c.table - 0.3F)
            level = c.table;
        if (level > now + 0.01F && level > ground) {
            wet_[{i, 0, j}] = level;
            tiles.insert({fdiv(i, 16), 0, fdiv(j, 16)});
            for (int k = 0; k < 4; ++k)
                queue.emplace_back(i + DX[k], j + DZ[k]);
        }
    }
    return {tiles.begin(), tiles.end()};
}

std::vector<WaterQuad> World::water_tile(std::int32_t cx, std::int32_t cz) const {
    constexpr int N = 16, R = 5; // R - на сколько метров вода может заходить на отмель
    std::vector<WaterQuad> out;
    const std::shared_lock lock(mutex_);
    bool touched = false;
    for (const auto& [k, e] : edits_)
        touched = touched || (std::abs(k.x - cx) < 2 && std::abs(k.z - cz) < 2);
    // Уровень в клетках метр на метр, с запасом на соседей.
    std::array<float, (N + 2 * R) * (N + 2 * R)> wet{};
    float top_level = -1000;
    for (int j = 0; j < N + 2 * R; ++j)
        for (int i = 0; i < N + 2 * R; ++i) {
            const float v = level_nl(cx * N + i - R, cz * N + j - R);
            wet[static_cast<std::size_t>(j * (N + 2 * R) + i)] = v;
            top_level = std::max(top_level, v);
        }
    if (top_level < -900)
        return out;
    auto bottom = [&](float x, float z) {
        const float h = gen_.height(x, z);
        return touched ? surface_nl(x, z, h + 9) : h;
    };
    // У берега клетка полметра: линия пены выходит плавной.
    bool shore = false;
    for (int j = 0; j <= N; j += 2)
        for (int i = 0; i <= N; i += 2) {
            const float h = gen_.height(fl(cx * N + i), fl(cz * N + j));
            shore = shore || (h > top_level - 1.2F && h < top_level + 0.8F);
        }
    const int cut = shore || touched ? 2 : 1, n = N * cut;
    const float size = 1.0F / fl(cut);
    std::vector<float> bed(static_cast<std::size_t>((n + 1) * (n + 1)));
    for (int j = 0; j <= n; ++j)
        for (int i = 0; i <= n; ++i)
            bed[static_cast<std::size_t>(j * (n + 1) + i)] =
                bottom(fl(cx * N) + fl(i) * size, fl(cz * N) + fl(j) * size);
    for (int j = 0; j < n; ++j)
        for (int i = 0; i < n; ++i) {
            const int ci = i / cut, cj = j / cut;
            const auto near = [&](int a, int b) {
                return wet[static_cast<std::size_t>((cj + b + R) * (N + 2 * R) + ci + a + R)];
            };
            float level = near(0, 0);
            for (int r = 1; r <= R && level < -900; ++r) {
                for (int k = -r; k <= r; ++k)
                    level = std::max({level, near(k, -r), near(k, r), near(-r, k), near(r, k)});
                // Дальше метра вода заходит только на мель: сухая яма у берега остаётся сухой.
                const float b = bed[static_cast<std::size_t>(j * (n + 1) + i)];
                if (r > 1 && level > -900 && level - b > 0.35F) {
                    level = -1000;
                    break;
                }
            }
            if (level < -900 && gen_.version() > 1) {
                // Широкая отмель: море лежит на ней сколько угодно далеко от глубины.
                for (int k = 0; k < 4 && level < -900; ++k) {
                    const float px = fl(cx * N) + fl(i + (k & 1)) * size,
                                pz = fl(cz * N) + fl(j + (k >> 1)) * size, h = gen_.height(px, pz);
                    const float b =
                        bed[static_cast<std::size_t>((j + (k >> 1)) * (n + 1) + i + (k & 1))];
                    if (h < 0.06F && std::fabs(h - b) < 0.12F)
                        level = 0;
                }
            }
            if (level < -900)
                continue;
            WaterQuad q{fl(cx * N) + fl(i) * size, fl(cz * N) + fl(j) * size, level, size, {}, {}};
            float most = -1000;
            for (int k = 0; k < 4; ++k) {
                const int u = i + (k & 1), v = j + (k >> 1);
                const auto at = [&](int p, int q2) {
                    return bed[static_cast<std::size_t>(std::clamp(q2, 0, n) * (n + 1) +
                                                        std::clamp(p, 0, n))];
                };
                const float d = level - at(u, v);
                // Уклон дна переводит глубину в метры до кромки: полосы у берега ровной ширины.
                const float gx = (at(u + 1, v) - at(u - 1, v)) / (2 * size),
                            gz = (at(u, v + 1) - at(u, v - 1)) / (2 * size);
                q.depth[static_cast<std::size_t>(k)] = d;
                q.shore[static_cast<std::size_t>(k)] =
                    std::clamp(d / std::max(0.05F, std::sqrt(gx * gx + gz * gz)), -9.0F, 30.0F);
                most = std::max(most, d);
            }
            if (most > -0.12F)
                out.push_back(q);
        }
    return out;
}

std::vector<float> World::grass(std::int32_t cx, std::int32_t cz, int count) const {
    std::vector<float> out;
    const std::shared_lock lock(mutex_);
    std::unordered_set<ChunkKey, KeyHash> touched;
    for (const auto& [k, e] : edits_)
        if (k.x == cx && k.z == cz)
            touched.insert(k);
    for (int i = 0; i < count; ++i) {
        const float x = (fl(cx) + hash01(cx, cz, i * 5, gen_.seed() + 90)) * CHUNK,
                    z = (fl(cz) + hash01(cx, cz, i * 5 + 1, gen_.seed() + 90)) * CHUNK;
        const float r = hash01(cx, cz, i * 5 + 2, gen_.seed() + 90),
                    a = 6.2831853F * hash01(cx, cz, i * 5 + 3, gen_.seed() + 90);
        if (road(x, z) > 0.30F)
            continue;
        const Column c = gen_.column(x, z);
        if (c.height < (gen_.version() > 1 ? 0.35F : 1.15F) || c.biome == B_DESERT ||
            c.biome == B_TUNDRA || c.biome == B_BEACH)
            continue;
        const float thick = 0.62F + 0.5F * noise2(x / 6, z / 6, gen_.seed() + 91) - c.rock * 0.6F -
                            (c.biome == B_TAIGA || c.biome == B_FOREST ? 0.12F : 0.0F);
        if (r > thick)
            continue;
        const float gx = gen_.height(x + 0.6F, z) - c.height,
                    gz = gen_.height(x, z + 0.6F) - c.height;
        if (std::fabs(gx) + std::fabs(gz) > 0.55F)
            continue;
        float y = c.height;
        if (!touched.empty()) {
            y = surface_nl(x, z, c.height + 3);
            if (std::fabs(y - c.height) > 0.55F ||
                point_m(near_point(x), near_point(y - 0.15F), near_point(z)) != M_TURF)
                continue;
        } else if (gen_.density(x, y - 0.6F, z, c) < 0)
            continue;
        if (gen_.beach(x, z, c) > 0.36F)
            continue;
        // Кустики растут островками, между ними чистая земля.
        if (noise2(x / 4.2F, z / 4.2F, gen_.seed() + 93) < 0.10F)
            continue;
        const Rgb g = gen_.grass_color(x, z, c);
        const float s = (0.75F + 0.75F * r) *
                        (c.biome == B_SAVANNA || c.biome == B_JUNGLE ? 1.35F : 1.0F),
                    cs = std::cos(a) * s, sn = std::sin(a) * s;
        out.insert(out.end(),
                   {cs, 0, sn, x, 0, s, 0, y, -sn, 0, cs, z, lerp(1.0F, g.r / AVG_GRASS.r, 0.8F),
                    lerp(1.0F, g.g / AVG_GRASS.g, 0.8F), lerp(1.0F, g.b / AVG_GRASS.b, 0.8F), 1});
    }
    return out;
}

namespace {
constexpr int LM = 10, LN = LAWN + 2 * LM; // карта дёрна с запасом на размытие
constexpr float LSTEP = CHUNK / static_cast<float>(LAWN);
std::size_t lid(int i, int j) {
    return static_cast<std::size_t>(j * LN + i);
}
/// Мягкое размытие: углов у края не остаётся.
void blur(std::vector<float>& g) {
    std::vector<float> t(LN * LN);
    for (int pass = 0; pass < 2; ++pass) {
        for (int j = 0; j < LN; ++j)
            for (int i = 0; i < LN; ++i)
                t[lid(i, j)] = 0.25F * g[lid(std::max(i - 1, 0), j)] + 0.5F * g[lid(i, j)] +
                               0.25F * g[lid(std::min(i + 1, LN - 1), j)];
        for (int j = 0; j < LN; ++j)
            for (int i = 0; i < LN; ++i)
                g[lid(i, j)] = 0.25F * t[lid(i, std::max(j - 1, 0))] + 0.5F * t[lid(i, j)] +
                               0.25F * t[lid(i, std::min(j + 1, LN - 1))];
    }
}
} // namespace

/// Где копали и насыпали: kept - сколько дёрна осталось (край на половине), drop - на сколько земля
/// ушла вниз. grit - песок ли сверху там, где земля не прежняя, fresh - насколько она не прежняя.
bool World::pits(std::int32_t cx, std::int32_t cz, std::vector<float>& kept,
                 std::vector<float>& drop, std::vector<float>* grit, std::vector<float>* fresh,
                 std::vector<float>* mold) const {
    const std::shared_lock lock(mutex_);
    bool touched = false;
    for (const auto& [k, e] : edits_)
        touched = touched || (std::abs(k.x - cx) <= 1 && std::abs(k.z - cz) <= 1);
    const float x0 = fl(cx) * CHUNK + (0.5F - fl(LM)) * LSTEP,
                z0 = fl(cz) * CHUNK + (0.5F - fl(LM)) * LSTEP;
    if (!touched && !gen_.mouths(x0 - 1, z0 - 1, CHUNK + 4))
        return false;
    constexpr int V = CN + 14; // столбики породы с запасом
    const std::int32_t bx = near_point(x0) - 2, bz = near_point(z0) - 2;
    std::vector<Column> cols(V * V);
    std::vector<float> live(V * V, 1.0F), sunk(V * V), sand(V * V), soil(V * V), base(V * V);
    std::vector<bool> hit(V * V), clay(V * V), born(V * V);
    const auto vid = [](int i, int j) { return static_cast<std::size_t>(j * V + i); };
    bool any = false;
    for (int j = 0; j < V; ++j)
        for (int i = 0; i < V; ++i) {
            const float x = fl(bx + i) * VOX, z = fl(bz + j) * VOX;
            cols[vid(i, j)] = gen_.column(x, z);
            // Прежняя земля: на склонах гор она то выше, то ниже расчётной высоты, и ямка мерилась
            // бы не от неё.
            const float h = cols[vid(i, j)].height + rough(bx + i, bz + j, cols[vid(i, j)]);
            base[vid(i, j)] = h;
            // Нетронутая земля проваливается только в пещеры. Рядом могли копать, но круча и скала
            // в двадцати шагах от лопаты от этого ямой не стали.
            const bool ours = touched && edited(bx + i, bz + j, h);
            if (!ours && !gen_.mouth(x, z, cols[vid(i, j)], VOX))
                continue;
            const float y = surface_nl(x, z, h + 4);
            born[vid(i, j)] = !ours;
            const Mat top = point_m(bx + i, near_point(y - 0.15F), bz + j, &cols[vid(i, j)]);
            if (std::fabs(y - h) < 0.12F &&
                (top == M_TURF ||
                 top == gen_.material(x, fl(near_point(y - 0.15F)) * VOX, z, cols[vid(i, j)])))
                continue;
            hit[vid(i, j)] = any = true;
            sand[vid(i, j)] = top == M_SAND ? 1.0F : 0.0F;
            soil[vid(i, j)] = top == M_LOOSE && y < h + 0.05F ? 1.0F : 0.0F;
            clay[vid(i, j)] = (top == M_CLAY || top == M_GRAVEL) && ours && h - y < 0.45F;
            sunk[vid(i, j)] = h - y;
            if (top != M_TURF || h - y > 0.25F)
                live[vid(i, j)] = 0;
        }
    if (!any)
        return false;
    // В прежних мирах дно ямки от пня осталось глиной, рыхлая только кайма: это та же рыхлая ямка.
    for (int j = 1; j + 1 < V; ++j)
        for (int i = 1; i + 1 < V; ++i)
            for (int k = 0; clay[vid(i, j)] && k < 9; ++k)
                if (soil[vid(i + k % 3 - 1, j + k / 3 - 1)] >= 1.0F)
                    soil[vid(i, j)] = 0.99F;
    // Просторная ли тут яма: у неё земля сперва проседает и рвётся дальше, дёрн держится до самого
    // обрыва. У ямки в горсть так край сомкнулся бы над ней.
    std::vector<float> wide(V * V);
    for (int j = 2; j + 2 < V; ++j)
        for (int i = 2; i + 2 < V; ++i) {
            float n = 0;
            for (int k = 0; k < 25; ++k) {
                const auto q = vid(i + k % 5 - 2, j + k / 5 - 2);
                n += hit[q] && !born[q] && sunk[q] > 0.8F ? 1.0F : 0.0F;
            }
            wide[vid(i, j)] = smooth(4.0F, 8.0F, n);
        }
    std::vector<bool> lip(LN * LN); // здесь земля провалилась сама: край у входа в пещеру
    const auto spline = [](float v) {
        v = std::fabs(v);
        return v < 0.5F ? 0.75F - v * v : v < 1.5F ? 0.5F * (1.5F - v) * (1.5F - v) : 0.0F;
    };
    for (int j = 0; j < LN; ++j)
        for (int i = 0; i < LN; ++i) {
            const float u = (x0 + fl(i) * LSTEP) / VOX - fl(bx),
                        v = (z0 + fl(j) * LSTEP) / VOX - fl(bz);
            const int iu = std::clamp(static_cast<int>(std::lround(u)), 1, V - 2),
                      iv = std::clamp(static_cast<int>(std::lround(v)), 1, V - 2);
            float w = 0, most = 0, dug = 0, gold = 0, crumbs = 0, broad = 0, heap = 0;
            bool near = false, wild = true;
            for (int q = iv - 1; q <= iv + 1; ++q)
                for (int r = iu - 1; r <= iu + 1; ++r) {
                    const float one = spline(fl(r) - u) * spline(fl(q) - v);
                    w += one * live[vid(r, q)];
                    broad += one * wide[vid(r, q)];
                    heap += hit[vid(r, q)] && sunk[vid(r, q)] < -0.04F ? one : 0.0F;
                    if (hit[vid(r, q)]) {
                        dug += one;
                        gold += one * sand[vid(r, q)];
                        crumbs += one * soil[vid(r, q)];
                    }
                    near = near || hit[vid(r, q)];
                    wild = wild && (!hit[vid(r, q)] || born[vid(r, q)]);
                    // Чуть осевший дёрн рядом с ямой цел: режем его только там, где земля и правда
                    // ушла.
                    if (live[vid(r, q)] < 0.5F)
                        most = std::max(most, sunk[vid(r, q)]);
                }
            if (!near)
                continue;
            if (grit != nullptr && fresh != nullptr && dug > 0) {
                (*grit)[lid(i, j)] = gold / dug;
                (*fresh)[lid(i, j)] = clamp01(dug);
            }
            if (mold != nullptr)
                (*mold)[lid(i, j)] = clamp01(crumbs);
            // Насколько поверхность здесь ниже прежней: край ямы там, где земля пошла вниз.
            const int a = std::clamp(static_cast<int>(u), 0, V - 2),
                      c = std::clamp(static_cast<int>(v), 0, V - 2);
            const float fu = clamp01(u - fl(a)), fv = clamp01(v - fl(c));
            float h = 0;
            for (int k = 0; k < 4; ++k)
                h += base[vid(a + (k & 1), c + (k >> 1))] * ((k & 1) != 0 ? fu : 1 - fu) *
                     ((k >> 1) != 0 ? fv : 1 - fv);
            float prev = -1, down = 1.5F;
            for (std::int32_t iy = near_point(h) + 2; fl(iy) * VOX > h - 1.5F; --iy) {
                float d = 0;
                for (int k = 0; k < 4; ++k)
                    d += point_d(bx + a + (k & 1), iy, bz + c + (k >> 1),
                                 &cols[vid(a + (k & 1), c + (k >> 1))]) *
                         ((k & 1) != 0 ? fu : 1 - fu) * ((k >> 1) != 0 ? fv : 1 - fv);
                if (d > 0) {
                    down = h - (fl(iy) + (prev < 0 ? d / (d - prev) : 0.0F)) * VOX;
                    break;
                }
                prev = std::min(d, -0.001F);
            }
            drop[lid(i, j)] = down;
            lip[lid(i, j)] = wild;
            // У глубокой ямы край там, где земля сорвалась вниз, у мелкого среза - посередине между
            // столбиками.
            // У входа в пещеру земля сперва прогибается, а рвётся дальше: дёрн держится до самого
            // обрыва.
            const float edge =
                std::clamp(most * 0.35F, 0.03F, wild ? 0.42F : lerp(0.13F, 0.27F, broad));
            kept[lid(i, j)] =
                most > 0.05F ? clamp01(0.5F + (edge - down) / std::clamp(most * 1.2F, 0.12F, 0.5F))
                             : w;
            // Вырванный дёрн рваный: край у рыхлой ямки гуляет, а не идёт ровным кругом.
            if (crumbs > 0)
                kept[lid(i, j)] =
                    clamp01(kept[lid(i, j)] +
                            0.34F * smooth(0, 0.25F, crumbs) * smooth(0.02F, 0.10F, down) *
                                noise2((x0 + fl(i) * LSTEP) / 0.60F, (z0 + fl(j) * LSTEP) / 0.60F,
                                       gen_.seed() + 139));
            // А где лежит насыпь, дёрна не видно: она поверх него. Край - у самой её кромки: пока траву рисовали и на ладони
            // насыпанной земли, казалось, что вспучился сам дёрн.
            if (heap > 0.02F && down < 0)
                kept[lid(i, j)] =
                    std::min(kept[lid(i, j)],
                             clamp01(0.5F + (0.018F + down) / 0.05F + 1 - std::min(heap * 6, 1.0F)));
        }
    // Размытие отнимет у края клетку, и тонкая кромка над входом осталась бы голой плитой: отдаём
    // клетку заранее.
    const std::vector<float> was = kept;
    for (int j = 1; j + 1 < LN; ++j)
        for (int i = 1; i + 1 < LN; ++i)
            for (int k = 0; lip[lid(i, j)] && k < 9; ++k)
                kept[lid(i, j)] = std::max(kept[lid(i, j)], was[lid(i + k % 3 - 1, j + k / 3 - 1)]);
    return true;
}

std::vector<std::uint8_t> World::lawn(std::int32_t cx, std::int32_t cz) const {
    constexpr int LO = LM - 3, HI = LN - LO; // карте хватает размытия вдвое уже, чем валику
    std::vector<Column> cols(LN * LN);
    std::vector<float> g(LN * LN), raw(LN * LN), kept(LN * LN, 1.0F), drop(LN * LN), sand(LN * LN),
        grit(LN * LN), fresh(LN * LN);
    const float x0 = fl(cx) * CHUNK + (0.5F - fl(LM)) * LSTEP,
                z0 = fl(cz) * CHUNK + (0.5F - fl(LM)) * LSTEP;
    for (int j = LO; j < HI; ++j)
        for (int i = LO; i < HI; ++i)
            cols[lid(i, j)] = gen_.column(x0 + fl(i) * LSTEP, z0 + fl(j) * LSTEP);
    const bool touched = pits(cx, cz, kept, drop, &grit, &fresh);
    for (int j = LO; j < HI; ++j)
        for (int i = LO; i < HI; ++i) {
            const Column& c = cols[lid(i, j)];
            const int a = std::max(i - 1, LO), b = std::min(i + 1, HI - 1), d = std::max(j - 1, LO),
                      e = std::min(j + 1, HI - 1);
            const float gx =
                            (cols[lid(b, j)].height - cols[lid(a, j)].height) / (fl(b - a) * LSTEP),
                        gz =
                            (cols[lid(i, e)].height - cols[lid(i, d)].height) / (fl(e - d) * LSTEP);
            const float x = x0 + fl(i) * LSTEP, z = z0 + fl(j) * LSTEP;
            const float slope = 1 - 1 / std::sqrt(1 + gx * gx + gz * gz);
            raw[lid(i, j)] = cover(x, z, c, slope);
            // Доля песка среди того, что не трава, - как в look: по ней стык песка с землёй идёт по
            // краям комьев.
            const float rd = road_share(x, z), lawn = raw[lid(i, j)] * (1 - rd);
            float s = 0;
            if (c.lava <= -900) {
                const float b = gen_.beach(x, z, c), flat = smooth(0.48F, 0.20F, slope);
                s = c.biome == B_DESERT || c.height < -0.3F
                        ? 1.0F
                        : std::min(1.0F, b + (1 - flat) * smooth(0.0F, 0.12F, b));
            }
            s = std::min(s, 1 - raw[lid(i, j)]) * (1 - rd) / std::max(1 - lawn, 0.08F);
            sand[lid(i, j)] = lerp(clamp01(s), grit[lid(i, j)], fresh[lid(i, j)]);
        }
    // Шейдеру нужно расстояние до края: доля дёрна меняется то резко, то на многих метрах, а валик
    // по краю везде одной ширины.
    for (int j = LO; j < HI; ++j)
        for (int i = LO; i < HI; ++i) {
            const float x = x0 + fl(i) * LSTEP, z = z0 + fl(j) * LSTEP;
            const int a = std::max(i - 1, LO), b = std::min(i + 1, HI - 1), d = std::max(j - 1, LO),
                      e = std::min(j + 1, HI - 1);
            const float rx = (raw[lid(b, j)] - raw[lid(a, j)]) / (fl(b - a) * LSTEP),
                        rz = (raw[lid(i, e)] - raw[lid(i, d)]) / (fl(e - d) * LSTEP);
            float v =
                clamp01(0.5F + (raw[lid(i, j)] - 0.5F) /
                                   (std::max(std::sqrt(rx * rx + rz * rz), 0.05F) * LAWN_REACH));
            if (v > 0)
                v = std::min(v, clamp01(0.5F - (road_gap(x, z) + 0.05F) / LAWN_REACH));
            g[lid(i, j)] = std::min(v, kept[lid(i, j)]);
            // У ямы дёрн свисает настоящим валиком (rims), рисованный уступ там лишний.
            kept[lid(i, j)] = clamp01((kept[lid(i, j)] - 0.85F) * 8);
        }
    blur(g);
    if (touched)
        blur(kept);
    std::vector<std::uint8_t> out;
    out.reserve(LAWN * LAWN * 4);
    for (int j = LM; j < LN - LM; ++j)
        for (int i = LM; i < LN - LM; ++i) {
            out.push_back(static_cast<std::uint8_t>(std::lround(clamp01(g[lid(i, j)]) * 255)));
            out.push_back(
                static_cast<std::uint8_t>(127 + std::lround(clamp01(kept[lid(i, j)]) * 128)));
            out.push_back(static_cast<std::uint8_t>(std::lround(sand[lid(i, j)] * 255)));
            out.push_back(255);
        }
    return out;
}

MeshData World::rims(std::int32_t cx, std::int32_t cz) const {
    MeshData m;
    std::vector<float> kept(LN * LN, 1.0F), drop(LN * LN), mold(LN * LN);
    if (!pits(cx, cz, kept, drop, nullptr, nullptr, &mold))
        return m;
    blur(kept);
    const float x0 = fl(cx) * CHUNK, z0 = fl(cz) * CHUNK;
    const auto at = [&](const std::vector<float>& f, float u, float v) {
        const int i = std::clamp(static_cast<int>(u), 0, LN - 2),
                  j = std::clamp(static_cast<int>(v), 0, LN - 2);
        const float a = clamp01(u - fl(i)), b = clamp01(v - fl(j));
        return lerp(lerp(f[lid(i, j)], f[lid(i + 1, j)], a),
                    lerp(f[lid(i, j + 1)], f[lid(i + 1, j + 1)], a), b);
    };
    // Земля, на которой валик лежит, - та самая, что нарисована: плотность сглажена, как в
    // mesh_fine. Высота, посчитанная от прежней земли, между двумя ямами и на склоне врала на
    // метры, и валик висел в воздухе.
    const std::shared_lock lock(mutex_);
    struct Post {
        Column c;
        std::unordered_map<std::int32_t, float> d;
    };
    std::unordered_map<std::int64_t, Post> posts;
    const auto spline = [](float v) {
        v = std::fabs(v);
        return v < 0.5F ? 0.75F - v * v : v < 1.5F ? 0.5F * (1.5F - v) * (1.5F - v) : 0.0F;
    };
    const auto ground = [&](float x, float z, float from) {
        const std::int32_t ix = near_point(x), iz = near_point(z);
        Post* near[9];
        float w[9];
        for (int k = 0; k < 9; ++k) {
            const std::int32_t px = ix + k % 3 - 1, pz = iz + k / 3 - 1;
            const auto [it, fresh] = posts.try_emplace(road_key(px, pz));
            if (fresh)
                it->second.c = gen_.column(fl(px) * VOX, fl(pz) * VOX);
            near[k] = &it->second;
            w[k] = spline(fl(px) - x / VOX) * spline(fl(pz) - z / VOX);
        }
        const auto layer = [&](std::int32_t iy) {
            float sum = 0;
            for (int k = 0; k < 9; ++k) {
                const auto [it, fresh] = near[k]->d.try_emplace(iy);
                if (fresh)
                    it->second = point_d(ix + k % 3 - 1, iy, iz + k / 3 - 1, &near[k]->c);
                sum += w[k] * it->second;
            }
            return sum;
        };
        const auto solid = [&](float y) {
            const std::int32_t iy = near_point(y);
            float sum = 0;
            for (std::int32_t q = iy - 1; q <= iy + 1; ++q)
                sum += spline(fl(q) - y / VOX) * layer(q);
            return sum;
        };
        float prev = solid(from);
        for (int k = 1; k <= 24; ++k) {
            const float y = from - 0.125F * fl(k), d = solid(y);
            if (d > 0)
                return prev > 0 ? from : y + 0.125F * d / (d - prev);
            prev = d;
        }
        return from - 3;
    };
    // Насколько земля у края ниже прежней: только там, где дёрн цел, и только у самого края.
    // Сглажено, чтобы валик не шёл пилой.
    std::vector<float> sag(LN * LN), firm(LN * LN);
    for (int j = 0; j < LN; ++j)
        for (int i = 0; i < LN; ++i) {
            if (kept[lid(i, j)] <= 0.5F)
                continue;
            bool edge = false;
            for (int k = 0; k < 49 && !edge; ++k)
                edge = kept[lid(std::clamp(i + k % 7 - 3, 0, LN - 1),
                                std::clamp(j + k / 7 - 3, 0, LN - 1))] <= 0.5F;
            if (!edge)
                continue;
            const float x = x0 + (fl(i - LM) + 0.5F) * LSTEP, z = z0 + (fl(j - LM) + 0.5F) * LSTEP,
                        h = gen_.height(x, z), low = h - ground(x, z, h + 0.7F);
            if (low > 0.6F)
                continue;
            sag[lid(i, j)] = low;
            firm[lid(i, j)] = 1;
        }
    for (int k = 0; k < 3; ++k) {
        blur(sag);
        blur(firm);
    }
    // Сечение валика: полого поднимается из травы (два первых места), круглый бок, низ под
    // козырьком.
    constexpr int R = 9;
    constexpr float TURN[R] = {0, 0, 1.75F, 1.25F, 0.80F, 0.35F, -0.15F, -0.70F, -1.35F};
    // Край идёт цепочкой мест, и всё, чем они отличаются, сглажено вдоль неё: иначе соседние
    // сечения торчат врозь, и дёрн мнётся гранями.
    struct Spot {
        float u = 0, v = 0, ox = 0, oz = 0; // место на карте и куда смотрит обрыв
        float x = 0, z = 0, fat = 0, high = 0, frost = 0, gx = 0, gz = 0;
        float in = 0, back = 0, dr = 0, db = 0; // отступ от края, длина корня, поправки к высотам
        float lip = 1; // насколько свес уже обычного: в узкой промоине губы сошлись бы
        float end = 0; // метров до места, где валика уже нет
        Rgb g{};
        bool ok = false, ours = false;
        std::int32_t at = -1;
        std::array<int, 2> mate{-1, -1};
    };
    std::vector<Spot> spots;
    std::unordered_map<int, int> ring; // ребро сетки -> место
    std::vector<std::array<int, 3>> links; // два места подряд и своё ли это звено
    const auto spot = [&](int i, int j, bool down) {
        const int key = (j * LN + i) * 2 + (down ? 1 : 0);
        const auto [it, fresh] = ring.try_emplace(key, static_cast<int>(spots.size()));
        if (!fresh)
            return it->second;
        Spot& w = spots.emplace_back();
        const float p = kept[lid(i, j)], q = kept[down ? lid(i, j + 1) : lid(i + 1, j)];
        const float t = clamp01((0.5F - p) / (std::fabs(q - p) < 1e-5F ? 1e-5F : q - p));
        w.u = fl(i) + (down ? 0 : t);
        w.v = fl(j) + (down ? t : 0);
        const float ox = at(kept, w.u - 1, w.v) - at(kept, w.u + 1, w.v),
                    oz = at(kept, w.u, w.v - 1) - at(kept, w.u, w.v + 1);
        const float len = std::max(std::sqrt(ox * ox + oz * oz), 1e-5F);
        w.ox = ox / len;
        w.oz = oz / len;
        w.x = x0 + (w.u - fl(LM) + 0.5F) * LSTEP;
        w.z = z0 + (w.v - fl(LM) + 0.5F) * LSTEP;
        return it->second;
    };
    for (int j = 1; j + 2 < LN; ++j)
        for (int i = 1; i + 2 < LN; ++i) {
            const bool a = kept[lid(i, j)] > 0.5F, b = kept[lid(i + 1, j)] > 0.5F,
                       c = kept[lid(i + 1, j + 1)] > 0.5F, d = kept[lid(i, j + 1)] > 0.5F;
            if (a == b && b == c && c == d)
                continue;
            // Рёбра клетки по кругу: верх, право, низ, лево; край входит в одно и выходит из
            // другого.
            const bool cut[4] = {a != b, b != c, c != d, d != a};
            int ends[4];
            int n = 0;
            for (int e = 0; e < 4; ++e)
                if (cut[e])
                    ends[n++] = e == 0   ? spot(i, j, false)
                                : e == 1 ? spot(i + 1, j, true)
                                : e == 2 ? spot(i, j + 1, false)
                                         : spot(i, j, true);
            const bool ours = i >= LM && i < LM + LAWN && j >= LM && j < LM + LAWN;
            for (int e = 0; e + 1 < n; e += 2) {
                links.push_back({ends[e], ends[e + 1], ours ? 1 : 0});
                for (int k = 0; k < 2; ++k) {
                    auto& mate = spots[static_cast<std::size_t>(ends[e + k])].mate;
                    (mate[0] < 0 ? mate[0] : mate[1]) = ends[e + 1 - k];
                }
            }
        }
    /// Сгладить вдоль края: место и два его соседа.
    const auto even = [&](float Spot::*f, int passes) {
        std::vector<float> t(spots.size());
        for (int pass = 0; pass < passes; ++pass) {
            for (std::size_t k = 0; k < spots.size(); ++k) {
                float sum = 2 * (spots[k].*f), w = 2;
                for (const int e : spots[k].mate)
                    if (e >= 0 && spots[static_cast<std::size_t>(e)].ok == spots[k].ok) {
                        sum += spots[static_cast<std::size_t>(e)].*f;
                        w += 1;
                    }
                t[k] = sum / w;
            }
            for (std::size_t k = 0; k < spots.size(); ++k)
                spots[k].*f = t[k];
        }
    };
    even(&Spot::ox, 2);
    even(&Spot::oz, 2);
    for (Spot& w : spots) {
        const float len = std::max(std::sqrt(w.ox * w.ox + w.oz * w.oz), 1e-5F);
        w.ox /= len;
        w.oz /= len;
        // Чем глубже обрыв впереди, тем толще валик; у мелкого края он сходит на нет.
        const float deep = std::max(at(drop, w.u + w.ox * 1.6F, w.v + w.oz * 1.6F),
                                    at(drop, w.u + w.ox * 2.6F, w.v + w.oz * 2.6F));
        // Козырёк бывает у подрезанного дёрна. Из рыхлой ямки его вырвали с корнем: край сходит
        // полого.
        w.fat = smooth(0.05F, 0.36F, deep) *
                (1 - smooth(0.08F, 0.30F,
                            std::max(at(mold, w.u, w.v),
                                     at(mold, w.u + w.ox * 1.6F, w.v + w.oz * 1.6F))));
        if (w.fat < 0.02F)
            continue;
        const Column c = gen_.column(w.x, w.z);
        w.high = c.height;
        if (c.height < 0.3F)
            continue;
        w.g = gen_.grass_color(w.x, w.z, c);
        w.frost = snowy(c);
        // Наклон самой земли: на склоне валик освещён так же, как трава вокруг, и границы не видно.
        w.gx = gen_.height(w.x + 0.5F, w.z) - gen_.height(w.x - 0.5F, w.z);
        w.gz = gen_.height(w.x, w.z + 0.5F) - gen_.height(w.x, w.z - 0.5F);
        // Свисать может только то, что здесь растёт: на голой скале, песке и дороге валика нет.
        const float slope = 1 - 1 / std::sqrt(1 + w.gx * w.gx + w.gz * w.gz);
        w.fat *= smooth(0.45F, 0.70F, cover(w.x - w.ox * 0.3F, w.z - w.oz * 0.3F, c, slope));
        w.ok = w.fat >= 0.02F && road_gap(w.x, w.z) <= -0.08F;
    }
    even(&Spot::fat, 2);
    // Высота дёрна в стольких метрах от края вглубь луга.
    const auto bed_at = [&](const Spot& w, float off) {
        const float a = w.u - w.ox * off / LSTEP, b = w.v - w.oz * off / LSTEP;
        return gen_.height(w.x - w.ox * off, w.z - w.oz * off) -
               at(sag, a, b) / std::max(at(firm, a, b), 1e-3F);
    };
    // На сколько земля там ниже этого.
    const auto over = [&](const Spot& w, float off) {
        const float y = bed_at(w, off);
        return y - ground(w.x - w.ox * off, w.z - w.oz * off, y + 0.4F);
    };
    for (Spot& w : spots) {
        if (!w.ok)
            continue;
        w.back = 0.25F + 0.33F * w.fat;
        w.ok = at(firm, w.u - w.ox * w.back / LSTEP, w.v - w.oz * w.back / LSTEP) >= 0.05F;
        // Нависший край пещеры цел, и валик на нём идёт как есть.
        w.ours = edited(near_point(w.x), near_point(w.z), w.high) ||
                 edited(near_point(w.x - w.ox * w.back), near_point(w.z - w.oz * w.back), w.high);
        if (!w.ok || !w.ours)
            continue;
        // Карта края сглажена и местами заходит за обрыв: валик отступает туда, где под ним земля.
        while (w.in < 0.65F && over(w, w.in + 0.14F) > 0.22F)
            w.in += 0.08F;
        w.ok = w.in < 0.65F;
    }
    even(&Spot::in, 3);
    even(&Spot::back, 1);
    for (Spot& w : spots) {
        if (!w.ok || !w.ours)
            continue;
        // На узкой перемычке корень попал бы уже в соседнюю яму: там он короче.
        for (int k = 0; k < 4 && over(w, w.in + w.back) > 0.22F; ++k)
            w.back *= 0.7F;
    }
    even(&Spot::back, 2);
    // На мыске корни соседей сходятся: перехлестнулись бы - дёрн смялся бы складкой.
    for (int pass = 0; pass < 10; ++pass) {
        std::vector<bool> cross(spots.size()), tight(spots.size());
        for (const auto& [a, b, own] : links) {
            const Spot &p = spots[static_cast<std::size_t>(a)],
                       &q = spots[static_cast<std::size_t>(b)];
            if (!p.ok || !q.ok)
                continue;
            const float dx = q.x - p.x, dz = q.z - p.z, least = 0.15F * (dx * dx + dz * dz);
            // Идут ли в ту же сторону, что и край, места в стольких метрах от него.
            const auto turns = [&](float fp, float fq) {
                return (dx + q.ox * fq - p.ox * fp) * dx + (dz + q.oz * fq - p.oz * fp) * dz <
                       least;
            };
            if (turns(-p.in - p.back, -q.in - q.back))
                cross[static_cast<std::size_t>(a)] = cross[static_cast<std::size_t>(b)] = true;
            if (turns(0.27F * p.fat * p.lip - p.in, 0.27F * q.fat * q.lip - q.in))
                tight[static_cast<std::size_t>(a)] = tight[static_cast<std::size_t>(b)] = true;
        }
        for (std::size_t k = 0; k < spots.size(); ++k)
            if (cross[k]) {
                spots[k].back *= 0.75F;
                spots[k].in *= pass > 4 ? 0.7F : 1.0F;
            }
        for (std::size_t k = 0; k < spots.size(); ++k)
            if (tight[k])
                spots[k].lip *= 0.75F;
    }
    // Тоньше трети свес не бывает, и к соседям сходит плавно: иначе в кольце была бы перетяжка.
    for (Spot& w : spots)
        w.lip = std::max(w.lip, 0.35F);
    even(&Spot::lip, 3);
    for (Spot& w : spots)
        if (w.ok && w.ours) {
            for (int k = 0; k < 5 && over(w, w.in + w.back) > 0.35F; ++k)
                w.back *= 0.7F; // соседи могли вытянуть корень обратно за обрыв
            // Под ним пусто и у корня, и у самого края: лежать не на чем, и валик сходит на нет
            // раньше.
            const bool held = over(w, w.in + w.back) <= 0.40F;
            bool sole = false;
            for (const float off : {0.06F, 0.14F, 0.22F, 0.34F})
                sole = sole || over(w, w.in + off) < 0.60F;
            w.ok = held && sole;
            w.dr = std::clamp(over(w, w.in + w.back) - 0.02F, -0.10F, 0.35F);
            w.db = std::clamp(over(w, w.in + w.back * 0.5F) - 0.02F, -0.10F, 0.35F);
        }
    even(&Spot::dr, 1);
    even(&Spot::db, 1);
    for (Spot& w : spots)
        if (w.ok && w.ours) {
            // Сглаженное не должно поднять валик над землёй.
            w.dr = std::max(w.dr, over(w, w.in + w.back) - 0.08F);
            w.db = std::max(w.db, over(w, w.in + w.back * 0.5F) - 0.08F);
        }
    // Там, где валик кончается, он сходит на нет, а не обрывается.
    constexpr float FADE = 0.9F;
    for (Spot& w : spots)
        w.end = w.ok ? FADE : 0.0F;
    for (bool more = true; more;) {
        more = false;
        for (const auto& [a, b, own] : links) {
            Spot &p = spots[static_cast<std::size_t>(a)], &q = spots[static_cast<std::size_t>(b)];
            const float far = std::hypot(p.x - q.x, p.z - q.z);
            for (const auto& [to, from] : {std::pair{&p, &q}, std::pair{&q, &p}})
                if (to->end > from->end + far + 1e-4F) {
                    to->end = from->end + far;
                    more = true;
                }
        }
    }
    const auto node = [&](int k) {
        Spot& w = spots[static_cast<std::size_t>(k)];
        if (w.at >= 0)
            return w.at;
        const float ox = w.ox, oz = w.oz, x = w.x - ox * w.in, z = w.z - oz * w.in;
        const float thin = smooth(0, FADE, w.end), fat = w.fat * (0.05F + 0.95F * thin);
        const float lump = 1 + 0.22F * noise2(w.x / 0.55F, w.z / 0.55F, gen_.seed() + 135);
        const float wide = 0.25F * fat * lump * w.lip,
                    tall = 0.165F * (0.35F + 0.65F * fat) * (0.15F + 0.85F * thin) * lump;
        const float root = bed_at(w, w.in + w.back) - w.dr,
                    bed = bed_at(w, w.in + w.back * 0.5F) - w.db;
        const float y = bed + (0.015F + 0.05F * fat) * thin - 0.02F * (1 - thin) - tall;
        // Низ валика уходит в землю под ним: к самому краю она проседает, и под козырьком был бы
        // виден просвет.
        float heel = std::cos(TURN[R - 1]) * wide + 0.02F, foot = y - tall;
        for (const float off : {0.06F, 0.14F, 0.22F, 0.34F}) {
            const float g = ground(x - ox * off, z - oz * off, bed + 0.3F);
            if (g < bed - 0.70F)
                continue;
            heel = -off;
            foot = std::min(foot, g - 0.10F);
            break;
        }
        w.at = static_cast<std::int32_t>(m.pos.size() / 3);
        for (int e = 0; e < R; ++e) {
            const float cs = std::cos(TURN[e]), sn = std::sin(TURN[e]);
            const float off = e == 0       ? -w.back
                              : e == 1     ? -w.back * 0.5F
                              : e == R - 1 ? heel
                                           : cs * wide + 0.02F;
            // Корень уходит под траву: на поверхности его край читался бы тонкой дугой.
            m.pos.insert(m.pos.end(), {x - x0 + ox * off,
                                       e == 0       ? root - 0.07F
                                       : e == 1     ? bed - 0.012F
                                       : e == R - 1 ? foot
                                                    : y + sn * tall,
                                       z - z0 + oz * off});
            const float nx = e < 2 ? 0.0F : cs / std::max(wide, 0.02F),
                        ny = e < 2 ? 1.0F : sn / tall, up = std::max(ny, 0.0F),
                        tx = ox * nx - w.gx * up, tz = oz * nx - w.gz * up,
                        l = std::sqrt(tx * tx + ny * ny + tz * tz);
            m.nrm.insert(m.nrm.end(), {tx / l, ny / l, tz / l});
            // Метка валика (последнее - единица), сколько неба видно (под козырьком темно) и где
            // блик.
            const float open = e < R - 3 ? 1.0F : e == R - 3 ? 0.85F : e == R - 2 ? 0.55F : 0.30F;
            m.col.insert(m.col.end(), {open, open, e < 2 ? 0.0F : e == 2 ? 0.35F : 1.0F, 1});
            m.uv.insert(m.uv.end(), {1, 0});
            m.uv2.insert(m.uv2.end(), {0, -w.frost});
            for (const float q :
                 {w.g.r / AVG_GRASS.r, w.g.g / AVG_GRASS.g, w.g.b / AVG_GRASS.b, 2.0F})
                m.turf.push_back(static_cast<std::uint8_t>(clamp01(q * 0.5F) * 255));
        }
        return w.at;
    };
    for (const auto& [a, b, own] : links) {
        if (own == 0 || !spots[static_cast<std::size_t>(a)].ok ||
            !spots[static_cast<std::size_t>(b)].ok)
            continue;
        const std::int32_t p = node(a), q = node(b);
        for (int k = 0; k + 1 < R; ++k)
            m.idx.insert(m.idx.end(), {p + k, p + k + 1, q + k, q + k, p + k + 1, q + k + 1});
    }
    // Все грани наружу: у куска края направление обхода бывает любым, но на всё звено одно. По
    // каждой грани порознь узкая у складки выходила изнанкой, и в валике зияла щель.
    constexpr std::size_t LINK = static_cast<std::size_t>(R - 1) * 6;
    for (std::size_t at = 0; at + LINK <= m.idx.size(); at += LINK) {
        float dir = 0;
        for (std::size_t t = at; t < at + LINK; t += 3) {
            const auto v = [&](std::size_t k, std::size_t e) {
                return m.pos[static_cast<std::size_t>(m.idx[t + k]) * 3 + e];
            };
            const float ax = v(1, 0) - v(0, 0), ay = v(1, 1) - v(0, 1), az = v(1, 2) - v(0, 2),
                        bx = v(2, 0) - v(0, 0), by = v(2, 1) - v(0, 1), bz = v(2, 2) - v(0, 2);
            const auto n = static_cast<std::size_t>(m.idx[t]) * 3;
            dir += (ay * bz - az * by) * m.nrm[n] + (az * bx - ax * bz) * m.nrm[n + 1] +
                   (ax * by - ay * bx) * m.nrm[n + 2];
        }
        for (std::size_t t = at; dir > 0 && t < at + LINK; t += 3)
            std::swap(m.idx[t + 1], m.idx[t + 2]); // лицевая сторона у движка - по часовой стрелке
    }
    return m;
}

/// Комья на кучах: земля - круглыми комками, щебень и отбитая порода - камешками.
/// Камешки, вросшие в нетронутую землю, как на разбитой дороге: на скалах густо, на дёрне и песке
/// кучками, на снегу - ещё и смёрзшиеся комья.
void World::pebbles(std::int32_t cx, std::int32_t cz, std::vector<float>& out) const {
    const std::uint64_t sd = gen_.seed() + 137;
    constexpr int N = 21;
    const float step = CHUNK / static_cast<float>(N);
    for (int i = 0; i < N * N; ++i) {
        const float lot = hash01(cx, cz, i * 7, sd);
        if (lot > 0.78F)
            continue; // гуще не бывает нигде: дальше можно не считать
        const float a = hash01(cx, cz, i * 7 + 1, sd), b = hash01(cx, cz, i * 7 + 2, sd);
        const float x = fl(cx) * CHUNK + (fl(i % N) + 0.1F + 0.8F * a) * step,
                    z = fl(cz) * CHUNK + (fl(i / N) + 0.1F + 0.8F * b) * step;
        const Column c = gen_.column(x, z);
        if (c.height < 0.25F || c.lava > -900)
            continue;
        const float stone = rocky(c), cold = snowy(c);
        // Кучками: где-то густо, где-то голо.
        const float heap = smooth(-0.30F, 0.70F, noise2(x / 2.9F, z / 2.9F, gen_.seed() + 138));
        const bool sandy = c.biome == B_DESERT || gen_.beach(x, z, c) > 0.5F;
        const float thick = stone > 0.5F  ? 0.16F + 0.62F * heap
                            : cold > 0.5F ? 0.06F + 0.60F * heap
                            : sandy       ? 0.02F + 0.30F * heap * heap
                                          : 0.04F + 0.46F * heap;
        if (lot > thick || (has_roads_ && road_gap(x, z) > -0.35F))
            continue;
        const float y = surface_nl(x, z, c.height + 5.0F);
        if (std::fabs(y - c.height) > (stone > 0.2F ? 3.6F : 0.12F))
            continue; // здесь копали или насыпали
        const float dx = surface_nl(x + 0.3F, z, y + 1.2F) - y,
                    dz = surface_nl(x, z + 0.3F, y + 1.2F) - y;
        if (std::fabs(dx) > 0.42F || std::fabs(dz) > 0.42F)
            continue;
        const float r = hash01(cx, cz, i * 7 + 3, sd), t = hash01(cx, cz, i * 7 + 4, sd),
                    q = hash01(cx, cz, i * 7 + 5, sd);
        const float turn = 6.2831853F * hash01(cx, cz, i * 7 + 6, sd);
        const bool clod = cold > 0.5F && q < 0.72F;
        const float half = stone > 0.5F ? 0.05F + 0.20F * r * r * r + 0.06F * r
                           : clod       ? 0.06F + 0.20F * r * r
                                        : 0.045F + 0.13F * r * r * r + 0.045F * r;
        const float w = half * (0.72F + 0.3F * t), h = half * (0.50F + 0.24F * t);
        // Камень лежит по склону, а не торчит из него ступенькой.
        const float len = std::sqrt(dx * dx + dz * dz + 0.09F), ux = -dx / len, uy = 0.3F / len,
                    uz = -dz / len;
        const float cs = std::cos(turn), sn = std::sin(turn);
        const float fy = (ux * cs + uz * sn) / -uy; // вдоль камня, но в плоскости склона
        const float fl_ = std::sqrt(1 + fy * fy), fx = cs / fl_, fz = sn / fl_, fv = fy / fl_;
        const float gx = uy * fz - uz * fv, gy = uz * fx - ux * fz, gz = ux * fv - uy * fx;
        const float g = 0.86F + 0.28F * t;
        Rgb k{g * (1.0F + 0.05F * a), g, g * (1.0F + 0.06F * b)};
        if (clod) {
            k = {1.36F * g, 1.46F * g, 1.62F * g};
        } else if (stone > 0.2F) {
            const Rgb base = gen_.rock_color(x, z, c);
            const float mild = 0.35F + 0.65F * stone;
            k = {k.r * lerp(1, base.r / AVG_ROCK.r, mild), k.g * lerp(1, base.g / AVG_ROCK.g, mild),
                 k.b * lerp(1, base.b / AVG_ROCK.b, mild)};
        }
        const float lift = h * (clod ? 0.02F : 0.12F);
        out.insert(out.end(),
                   {fx * half, ux * h, -gx * w, x + ux * lift, fv * half, uy * h, -gy * w,
                    y + uy * lift, fz * half, uz * h, -gz * w, z + uz * lift, k.r, k.g, k.b, 1});
    }
}
void World::clods(std::int32_t cx, std::int32_t cz, std::vector<float>& out) const {
    bool touched = false;
    for (const auto& [k, e] : edits_)
        touched = touched || (k.x == cx && k.z == cz);
    if (!touched)
        return;
    const std::uint64_t sd = gen_.seed() + 136;
    constexpr int N = 48;
    const float step = CHUNK / static_cast<float>(N);
    for (int i = 0; i < N * N; ++i) {
        const float a = hash01(cx, cz, i * 6, sd), b = hash01(cx, cz, i * 6 + 1, sd);
        const float x = fl(cx) * CHUNK + (fl(i % N) + a) * step,
                    z = fl(cz) * CHUNK + (fl(i / N) + b) * step;
        const float y = surface_nl(x, z, gen_.height(x, z) + 5.0F);
        const Mat m = point_m(near_point(x), near_point(y - 0.12F), near_point(z));
        const float lot = hash01(cx, cz, i * 6 + 2, sd);
        bool soil = m == M_LOOSE, crumb = false;
        const bool scree = m == M_GRAVEL;
        // Крошки земли раскиданы и по траве у самого края рыхлого.
        for (int k = 0; k < 4 && !soil && m == M_TURF && lot < 0.40F; ++k)
            soil = crumb =
                point_m(near_point(x + (k < 2 ? 0.45F - 0.9F * fl(k) : 0.0F)),
                        near_point(y - 0.25F),
                        near_point(z + (k > 1 ? 0.45F - 0.9F * fl(k - 2) : 0.0F))) == M_LOOSE;
        if (!soil && !scree)
            continue;
        if (lot > (soil ? 0.66F : 0.88F))
            continue;
        const float r = hash01(cx, cz, i * 6 + 3, sd), t = hash01(cx, cz, i * 6 + 4, sd),
                    turn = 6.2831853F * hash01(cx, cz, i * 6 + 5, sd);
        const float half = crumb  ? 0.022F + 0.035F * r
                           : soil ? 0.055F + 0.11F * r * r
                                  : 0.05F + 0.10F * r * r;
        // Высота между столбиками породы - плавная, как у самой сетки.
        const float u = x / VOX, v = z / VOX, u0 = std::floor(u), v0 = std::floor(v);
        float h4 = 0;
        for (int k = 0; k < 4; ++k)
            h4 += surface_nl((u0 + fl(k & 1)) * VOX, (v0 + fl(k >> 1)) * VOX, y + 0.8F) *
                  ((k & 1) != 0 ? u - u0 : 1 - u + u0) * ((k >> 1) != 0 ? v - v0 : 1 - v + v0);
        const float cs = std::cos(turn), sn = std::sin(turn);
        const float w = half * (0.78F + 0.25F * t), h = half * (0.72F + 0.25F * t);
        const float g = 0.88F + 0.24F * t;
        const Rgb c = soil ? Rgb{1.02F * g, 0.71F * g, 0.49F * g} : Rgb{0.98F * g, 0.96F * g, g};
        out.insert(out.end(), {cs * half, 0, sn * w, x, 0, h, 0, h4 + h * 0.10F, -sn * half, 0,
                               cs * w, z, c.r, c.g, c.b, 1});
    }
}

std::vector<float> World::cobbles(std::int32_t cx, std::int32_t cz) const {
    std::vector<float> out;
    const std::shared_lock lock(mutex_);
    const std::uint64_t sd = gen_.seed() + 134;
    clods(cx, cz, out);
    if (soft_)
        pebbles(cx, cz, out);
    if (!has_roads_)
        return out;
    constexpr int N =
        22; // клеток на сторону: в каждой не больше одного камня, друг в друга не лезут
    const float step = CHUNK / static_cast<float>(N);
    for (int i = 0; i < N * N; ++i) {
        const float a = hash01(cx, cz, i * 6, sd), b = hash01(cx, cz, i * 6 + 1, sd);
        const float x = fl(cx) * CHUNK + (fl(i % N) + 0.2F + 0.6F * a) * step,
                    z = fl(cz) * CHUNK + (fl(i / N) + 0.2F + 0.6F * b) * step;
        const float way = road(x, z);
        if (way < 0.42F)
            continue;
        // Лежат кучками: где-то густо, где-то дорога голая.
        const float thick =
            smooth(-0.35F, 0.75F, noise2(x / 2.6F, z / 2.6F, gen_.seed() + 132)) * 0.62F + 0.05F;
        if (hash01(cx, cz, i * 6 + 2, sd) > thick)
            continue;
        const float r = hash01(cx, cz, i * 6 + 3, sd), t = hash01(cx, cz, i * 6 + 4, sd);
        const float turn = 6.2831853F * hash01(cx, cz, i * 6 + 5, sd);
        const float half = 0.055F + 0.17F * r * r * r + 0.05F * r;
        const float y = surface_nl(x, z, gen_.height(x, z) + 3.0F);
        if (y < 0.1F || std::fabs(surface_nl(x + 0.3F, z, y + 1.0F) - y) > 0.22F)
            continue;
        const float cs = std::cos(turn), sn = std::sin(turn);
        const float w = half * (0.72F + 0.3F * t), h = half * (0.50F + 0.22F * t);
        const float g = 0.86F + 0.26F * t;
        out.insert(out.end(), {cs * half, 0, sn * w, x, 0, h, 0, y + h * 0.18F, -sn * half, 0,
                               cs * w, z, g * (1.0F + 0.05F * a), g, g * (1.0F + 0.06F * b), 1});
    }
    return out;
}

std::vector<ChunkKey> World::edited() const {
    const std::shared_lock lock(mutex_);
    std::vector<ChunkKey> out;
    out.reserve(edits_.size());
    for (const auto& [k, e] : edits_)
        out.push_back(k);
    return out;
}
std::vector<std::uint8_t> World::save_chunk(ChunkKey k) const {
    const std::shared_lock lock(mutex_);
    const Edit* e = find(k);
    if (e == nullptr)
        return {};
    std::vector<std::uint8_t> out(CN * CN * CN * 2);
    std::memcpy(out.data(), e->d.data(), e->d.size());
    std::memcpy(out.data() + e->d.size(), e->m.data(), e->m.size());
    return out;
}
void World::load_chunk(ChunkKey k, const std::uint8_t* data, std::size_t size) {
    if (size != CN * CN * CN * 2)
        return;
    const std::unique_lock lock(mutex_);
    ++stamp_; // прежние ответы о земле и воде больше не годятся, см. Seen
    auto e = std::make_unique<Edit>();
    std::memcpy(e->d.data(), data, e->d.size());
    std::memcpy(e->m.data(), data + e->d.size(), e->m.size());
    // До 1.2 кусок сохранялся целиком: совпавшее с генератором - нетронутое.
    const bool old = std::find(e->m.begin(), e->m.end(), NATURAL) == e->m.end();
    for (int z = 0; z < CN; ++z)
        for (int x = 0; x < CN; ++x) {
            const float wx = fl(k.x * CN + x) * VOX, wz = fl(k.z * CN + z) * VOX;
            const Column c = old ? gen_.column(wx, wz) : Column{};
            for (int y = 0; y < CN; ++y) {
                const std::size_t q = at(x, y, z);
                const float wy = fl(k.y * CN + y) * VOX;
                if (old && e->d[q] == pack_d(gen_.density(wx, wy, wz, c)) &&
                    e->m[q] == gen_.material(wx, wy, wz, c))
                    e->m[q] = NATURAL;
                if (e->m[q] != NATURAL)
                    spread(k.x * CN + x, k.y * CN + y, k.z * CN + z, nullptr);
            }
        }
    edits_[k] = std::move(e);
}
std::vector<float> World::save_water() const {
    const std::shared_lock lock(mutex_);
    std::vector<float> out;
    for (const auto& [k, v] : wet_)
        out.insert(out.end(), {fl(k.x), fl(k.z), v});
    return out;
}
void World::load_water(const std::vector<float>& v) {
    const std::unique_lock lock(mutex_);
    ++stamp_; // прежние ответы о земле и воде больше не годятся, см. Seen
    for (std::size_t i = 0; i + 2 < v.size(); i += 3)
        wet_[{static_cast<std::int32_t>(v[i]), 0, static_cast<std::int32_t>(v[i + 1])}] = v[i + 2];
    // Миры до 1.3.0: вода ступенями - выравниваем каждое зеркало по самому низкому месту.
    std::unordered_set<ChunkKey, KeyHash> seen;
    for (const auto& [start, y0] : wet_) {
        if (!seen.insert(start).second)
            continue;
        std::vector<ChunkKey> pool{start};
        float low = y0;
        for (std::size_t q = 0; q < pool.size(); ++q) {
            const ChunkKey k = pool[q];
            low = std::min(low, wet_.at(k));
            for (const ChunkKey n : {ChunkKey{k.x + 1, 0, k.z}, ChunkKey{k.x - 1, 0, k.z},
                                     ChunkKey{k.x, 0, k.z + 1}, ChunkKey{k.x, 0, k.z - 1}})
                if (wet_.contains(n) && std::fabs(wet_.at(n) - wet_.at(k)) < 1.5F &&
                    seen.insert(n).second)
                    pool.push_back(n);
        }
        for (const ChunkKey k : pool)
            wet_.at(k) = low;
    }
}

} // namespace builto
