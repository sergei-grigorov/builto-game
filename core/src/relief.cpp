#include "builto/relief.hpp"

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

} // namespace

MeshData relief(const MeshData& m, Vec3 lo, Vec3 hi, int n) {
    MeshData out;
    for (std::size_t t = 0; t < m.idx.size() / 3; ++t) {
        const Vec3 c = middle(m, t);
        if (c.x < lo.x || c.y < lo.y || c.z < lo.z || c.x >= hi.x || c.y >= hi.y || c.z >= hi.z ||
            !rocky(m, t))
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
    return out;
}

std::vector<ChunkKey> rocky_cells(const MeshData& m, float cell) {
    std::unordered_set<ChunkKey, KeyHash> got;
    for (std::size_t t = 0; t < m.idx.size() / 3; ++t) {
        if (!rocky(m, t))
            continue;
        const Vec3 c = middle(m, t);
        got.insert({static_cast<std::int32_t>(std::floor(c.x / cell)),
                    static_cast<std::int32_t>(std::floor(c.y / cell)),
                    static_cast<std::int32_t>(std::floor(c.z / cell))});
    }
    return {got.begin(), got.end()};
}

} // namespace builto
