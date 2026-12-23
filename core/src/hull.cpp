#include "builto/hull.hpp"

#include <algorithm>
#include <cmath>
#include <queue>

namespace builto {

Hull scan_hull(const std::vector<Part>& parts, float cell) {
    Hull out;
    if (parts.empty())
        return out;
    Vec3 lo{1e9F, 1e9F, 1e9F}, hi{-1e9F, -1e9F, -1e9F};
    auto ext = [](const Part& p, int k) {
        auto c = [&](const Vec3& a) { return std::fabs(k == 0 ? a.x : k == 1 ? a.y : a.z); };
        return c(p.ax[0]) * p.half.x + c(p.ax[1]) * p.half.y + c(p.ax[2]) * p.half.z;
    };
    for (const Part& p : parts) {
        lo = {std::min(lo.x, p.pos.x - ext(p, 0)), std::min(lo.y, p.pos.y - ext(p, 1)),
              std::min(lo.z, p.pos.z - ext(p, 2))};
        hi = {std::max(hi.x, p.pos.x + ext(p, 0)), std::max(hi.y, p.pos.y + ext(p, 1)),
              std::max(hi.z, p.pos.z + ext(p, 2))};
    }
    hi.y = std::min(hi.y, lo.y + 9); // мачты в расчёт не нужны
    const int nx = std::min(140, static_cast<int>((hi.x - lo.x) / cell) + 4),
              ny = std::min(48, static_cast<int>((hi.y - lo.y) / cell) + 4),
              nz = std::min(140, static_cast<int>((hi.z - lo.z) / cell) + 4);
    const Vec3 o{lo.x - 1.5F * cell, lo.y - 1.5F * cell, lo.z - 1.5F * cell};
    auto id = [&](int x, int y, int z) { return static_cast<std::size_t>((y * nz + z) * nx + x); };
    std::vector<std::uint8_t> wall(static_cast<std::size_t>(nx * ny * nz), 0);
    const float grow = cell * 0.56F;
    for (const Part& p : parts) {
        const float hx = std::max(p.half.x + 0.03F, grow), hy = std::max(p.half.y + 0.03F, grow),
                    hz = std::max(p.half.z + 0.03F, grow);
        auto range = [&](int k, float base, float pc, int n) {
            const float e = ext(p, k) + grow;
            return std::pair{std::clamp(static_cast<int>((pc - e - base) / cell), 0, n - 1),
                             std::clamp(static_cast<int>((pc + e - base) / cell) + 1, 0, n - 1)};
        };
        const auto [x0, x1] = range(0, o.x, p.pos.x, nx);
        const auto [y0, y1] = range(1, o.y, p.pos.y, ny);
        const auto [z0, z1] = range(2, o.z, p.pos.z, nz);
        for (int y = y0; y <= y1; ++y)
            for (int z = z0; z <= z1; ++z)
                for (int x = x0; x <= x1; ++x) {
                    const Vec3 d{o.x + (static_cast<float>(x) + 0.5F) * cell - p.pos.x,
                                 o.y + (static_cast<float>(y) + 0.5F) * cell - p.pos.y,
                                 o.z + (static_cast<float>(z) + 0.5F) * cell - p.pos.z};
                    auto dt = [&](const Vec3& a) {
                        return std::fabs(d.x * a.x + d.y * a.y + d.z * a.z);
                    };
                    if (dt(p.ax[0]) <= hx && dt(p.ax[1]) <= hy && dt(p.ax[2]) <= hz)
                        wall[id(x, y, z)] = 1;
                }
    }
    // Затопление от краёв: до каждой клетки ищем путь с самым низким порогом.
    std::vector<int> spill(wall.size(), 9999);
    std::vector<std::vector<std::size_t>> bucket(static_cast<std::size_t>(ny));
    auto push = [&](std::size_t c, int s) {
        if (wall[c] != 0 || spill[c] <= s)
            return;
        spill[c] = s;
        bucket[static_cast<std::size_t>(s)].push_back(c);
    };
    for (int y = 0; y < ny; ++y)
        for (int z = 0; z < nz; ++z)
            for (int x = 0; x < nx; ++x)
                if (x == 0 || z == 0 || x == nx - 1 || z == nz - 1 || y == ny - 1 || y == 0)
                    push(id(x, y, z), y);
    for (int s = 0; s < ny; ++s)
        for (std::size_t i = 0; i < bucket[static_cast<std::size_t>(s)].size(); ++i) {
            const std::size_t c = bucket[static_cast<std::size_t>(s)][i];
            if (spill[c] != s)
                continue;
            const int x = static_cast<int>(c) % nx, z = (static_cast<int>(c) / nx) % nz,
                      y = static_cast<int>(c) / nx / nz;
            if (x > 0)
                push(c - 1, s);
            if (x < nx - 1)
                push(c + 1, s);
            if (z > 0)
                push(c - static_cast<std::size_t>(nx), s);
            if (z < nz - 1)
                push(c + static_cast<std::size_t>(nx), s);
            if (y > 0)
                push(id(x, y - 1, z), s);
            if (y < ny - 1)
                push(id(x, y + 1, z), std::max(s, y + 1));
        }
    for (int z = 0; z < nz; ++z)
        for (int x = 0; x < nx; ++x) {
            int f = -1, s = 0;
            for (int y = 0; y < ny; ++y) {
                const std::size_t c = id(x, y, z);
                if (wall[c] == 0 && spill[c] > y) {
                    f = y;
                    s = std::min(spill[c], ny);
                    break;
                }
            }
            if (f < 0)
                continue;
            const HullColumn h{o.x + (static_cast<float>(x) + 0.5F) * cell,
                               o.z + (static_cast<float>(z) + 0.5F) * cell,
                               o.y + static_cast<float>(f) * cell,
                               o.y + static_cast<float>(s) * cell, cell * cell};
            out.volume += (h.spill - h.floor) * h.area;
            out.columns.push_back(h);
        }
    return out;
}

} // namespace builto
