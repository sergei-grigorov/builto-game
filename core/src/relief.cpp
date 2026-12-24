#include "builto/relief.hpp"

#include "builto/noise.hpp"

#include <algorithm>
#include <cmath>
#include <unordered_set>

namespace builto {
namespace {

constexpr float HARD =
    0.30F; // с какой твёрдости земля считается каменистой; ту же границу знает шейдер

bool rocky(const MeshData& m, std::size_t t) {
    for (std::size_t k = 0; k < 3; ++k) {
        const auto v = static_cast<std::size_t>(m.idx[t * 3 + k]);
        if (m.uv[v * 2 + 1] > HARD && m.uv[v * 2] < 0.7F)
            return true;
    }
    return false;
}

Vec3 middle(const MeshData& m, std::size_t t) {
    Vec3 c;
    for (std::size_t k = 0; k < 3; ++k) {
        const auto v = static_cast<std::size_t>(m.idx[t * 3 + k]) * 3;
        c.x += m.pos[v] / 3;
        c.y += m.pos[v + 1] / 3;
        c.z += m.pos[v + 2] / 3;
    }
    return c;
}

constexpr float WIDE = 1.10F; // на сколько метров от стены расходится валик
constexpr float ROLL = 0.36F;  // радиус круглой кромки у стены
constexpr float TALL = 0.14F;  // высота валика
constexpr float LIP = 0.09F;   // верх подошвы всегда выглядывает
constexpr float FACE = 0.085F; // камни подошвы выступают за её край

/// Ближайшее вдавленное: u - расстояние от него долями валика (внутри меньше нуля), n - куда от
/// него.
struct Near {
    float d = 1e9F, u = 1e9F, nx = 0, nz = 0, top = 0, k = 1;
};

Near nearest(const std::vector<Wall>& walls, Vec3 p) {
    Near out;
    for (const Wall& w : walls) {
        if (p.y < w.bottom - 0.3F || p.y > w.top + 0.6F)
            continue; // подошва висит над землёй или вся в ней
        const float u = (p.x - w.x) * w.ax + (p.z - w.z) * w.az;
        const float v = -(p.x - w.x) * w.az + (p.z - w.z) * w.ax;
        const float qu = std::abs(u) - w.hx, qv = std::abs(v) - w.hz;
        const float ou = std::max(qu, 0.0F), ov = std::max(qv, 0.0F);
        const float far = std::sqrt(ou * ou + ov * ov);
        const float d = (far > 0 ? far : std::max(qu, qv)) - (w.round > 0 ? w.round : FACE);
        if (d / w.k >= out.u)
            continue;
        float gu = far > 0 ? ou / far : qu > qv ? 1.0F : 0.0F;
        float gv = far > 0 ? ov / far : qu > qv ? 0.0F : 1.0F;
        gu = u < 0 ? -gu : gu;
        gv = v < 0 ? -gv : gv;
        out = {d, d / w.k, gu * w.ax - gv * w.az, gu * w.az + gv * w.ax, w.top, w.k};
    }
    return out;
}

/// Высота валика на расстоянии d: круглая кромка у стены, дальше пологий сход.
float roll(float d, float top, float edge, float wide) {
    if (d <= 0)
        return 0;
    if (d < edge) {
        const float k = 1 - d / edge;
        return top * std::sqrt(std::max(0.0F, 1 - k * k));
    }
    return top * (1 - smooth(edge, wide, d));
}

} // namespace

Relief relief(const MeshData& m, Vec3 lo, Vec3 hi, Fine fine, Vec3 origin,
              const std::vector<Wall>& walls) {
    Relief got;
    MeshData& out = got.mesh;
    for (std::size_t t = 0; t < m.idx.size() / 3; ++t) {
        const Vec3 c = middle(m, t);
        if (c.x < lo.x || c.y < lo.y || c.z < lo.z || c.x >= hi.x || c.y >= hi.y || c.z >= hi.z)
            continue;
        const Vec3 mid{c.x + origin.x, c.y + origin.y, c.z + origin.z};
        const Near by = walls.empty() ? Near{} : nearest(walls, mid);
        const bool rim = by.d > -0.35F && by.d < WIDE * by.k * 1.25F + 0.4F;
        const int n = rim ? fine.rim : rocky(m, t) ? fine.hard : fine.soft;
        if (n < 1)
            continue;
        const std::array<std::size_t, 3> v{static_cast<std::size_t>(m.idx[t * 3]),
                                           static_cast<std::size_t>(m.idx[t * 3 + 1]),
                                           static_cast<std::size_t>(m.idx[t * 3 + 2])};
        const auto base = static_cast<std::int32_t>(out.pos.size() / 3);
        for (int i = 0; i <= n; ++i)
            for (int j = 0; j <= n - i; ++j) {
                const float b = static_cast<float>(i) / static_cast<float>(n),
                            d = static_cast<float>(j) / static_cast<float>(n), a = 1 - b - d;
                auto mix = [&](const std::vector<float>& from, std::vector<float>& to,
                               std::size_t w) {
                    for (std::size_t k = 0; k < w; ++k)
                        to.push_back(from[v[0] * w + k] * a + from[v[1] * w + k] * b +
                                     from[v[2] * w + k] * d);
                };
                mix(m.pos, out.pos, 3);
                mix(m.nrm, out.nrm, 3);
                float* q = &out.nrm[out.nrm.size() - 3];
                const float len = std::sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2]) + 1e-6F;
                q[0] /= len;
                q[1] /= len;
                q[2] /= len;
                mix(m.col, out.col, 4);
                mix(m.uv, out.uv, 2);
                mix(m.uv2, out.uv2, 2);
                for (std::size_t k = 0; k < 4; ++k)
                    out.turf.push_back(static_cast<std::uint8_t>(
                        static_cast<float>(m.turf[v[0] * 4 + k]) * a +
                        static_cast<float>(m.turf[v[1] * 4 + k]) * b +
                        static_cast<float>(m.turf[v[2] * 4 + k]) * d + 0.5F));
                std::uint8_t fold = 0;
                if (rim && q[1] > 0.35F) {
                    float* p = &out.pos[out.pos.size() - 3];
                    const Vec3 w{p[0] + origin.x, p[1] + origin.y, p[2] + origin.z};
                    const Near e = nearest(walls, w);
                    // Валик слепили рукой: где-то он выше и шире.
                    const float rag = noise2(w.x * 0.9F, w.z * 0.9F, 71);
                    const float top = std::clamp(e.top - LIP - w.y, 0.0F,
                                                 TALL * (0.60F + 0.40F * e.k) * (1 + 0.45F * rag));
                    const float wide = WIDE * e.k * (1 + 0.25F * rag), edge = ROLL * e.k;
                    if (e.d < wide) {
                        const float slope = std::clamp((roll(e.d + 0.02F, top, edge, wide) -
                                                        roll(e.d - 0.02F, top, edge, wide)) /
                                                           0.04F,
                                                       -1.0F, 2.2F);
                        p[1] += roll(e.d, top, edge, wide);
                        q[0] -= e.nx * slope;
                        q[2] -= e.nz * slope;
                        const float l = std::sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2]);
                        q[0] /= l;
                        q[1] /= l;
                        q[2] /= l;
                        const float k = clamp01(1 - e.d / (0.10F + 0.10F * e.k));
                        fold = static_cast<std::uint8_t>(k * k * 255.0F);
                    }
                }
                got.nook.insert(got.nook.end(), {fold, 0, 0, 0});
            }
        // Строка i начинается после строк длиной n+1, n, …
        auto at = [&](int i, int j) { return base + i * (n + 1) - i * (i - 1) / 2 + j; };
        for (int i = 0; i < n; ++i)
            for (int j = 0; j < n - i; ++j) {
                out.idx.insert(out.idx.end(), {at(i, j), at(i + 1, j), at(i, j + 1)});
                if (j < n - i - 1)
                    out.idx.insert(out.idx.end(), {at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)});
            }
    }
    return got;
}

std::vector<ChunkKey> ground_cells(const MeshData& m, float cell) {
    std::unordered_set<ChunkKey, KeyHash> got;
    for (std::size_t t = 0; t < m.idx.size() / 3; ++t) {
        const Vec3 c = middle(m, t);
        got.insert({static_cast<std::int32_t>(std::floor(c.x / cell)),
                    static_cast<std::int32_t>(std::floor(c.y / cell)),
                    static_cast<std::int32_t>(std::floor(c.z / cell))});
    }
    return {got.begin(), got.end()};
}

} // namespace builto
