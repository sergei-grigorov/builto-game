#include "builto/relief.hpp"

#include "builto/noise.hpp"

#include <algorithm>
#include <cmath>
#include <unordered_map>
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

constexpr float STONE = 2.6F; // метров в карте валунов; числа те же, что в ground.gdshaderinc
constexpr float RISE = 0.17F;  // от щели до макушки валуна
constexpr float SINK = 0.115F; // насколько щель ниже ровной земли
constexpr float LOOSE = 0.12F; // бугры дороги и песка
constexpr float CLOD = 0.17F;  // комья и наплывы на откосе

/// Высота карты валунов со всех трёх сторон: at - место, n - куда смотрит земля, size - метров в
/// карте.
float pile(const Lumps& map, Vec3 at, const float* n, float size, float lod) {
    auto five = [](float v) { return std::abs(v * v * v * v * v); };
    float x = five(n[0]), y = five(n[1]), z = five(n[2]);
    const float s = x + y + z;
    x /= s;
    y /= s;
    z /= s;
    float h = y > 0.02F ? y * map.at(at.x / size, at.z / size, lod) : 0;
    if (x > 0.02F)
        h += x * map.at(at.z / size, -at.y / size, lod);
    if (z > 0.02F)
        h += z * map.at(at.x / size + 0.37F, -at.y / size + 0.37F, lod);
    return h;
}

/// На сколько поднята точка мелкой сетки. at - место в мире, uv - трава и твёрдость, deep - глубина
/// под дёрном, fresh - нетронута ли.
float heave(const Lumps& map, Vec3 at, const float* n, const float* uv, float deep, float fresh,
            float sand) {
    const float stony = smooth(0.34F, 0.66F, uv[1]);
    const float hard = stony * (1 - smooth(0.36F, 0.66F, uv[0]));
    const float loose = (1 - stony) * (1 - smooth(0.40F, 0.70F, uv[0]));
    float up = 0.012F;
    if (map.empty())
        return up;
    if (hard > 0.001F)
        up += ((pile(map, at, n, STONE, 3) - 0.1F) / 0.9F * RISE - SINK) * hard;
    if (loose > 0.001F) {
        // У самой кромки моря песок ровный: иначе бугры торчат из пены островками.
        const float calm = sand > 0.5F ? smooth(0.10F, 0.60F, std::abs(at.y)) : 1.0F;
        // На откосе и в яме бугры со всех сторон, на ровном - только вверх.
        const float slope = (1 - smooth(0.55F, 0.80F, n[1])) * smooth(0.4F, 0.9F, fresh);
        const float dug = (1 - smooth(0.3F, 0.6F, fresh)) * smooth(0, 0.03F, deep);
        const float bank = clamp01(std::max(slope, dug) * 3);
        up += (map.at((at.x * 1.15F + 3.7F) / 3.3F, (at.z * 1.15F + 3.7F) / 3.3F, 3.6F) - 0.90F) *
              LOOSE * loose * (1 - bank) * calm;
        if (bank > 0.01F)
            up +=
                (pile(map, at, n, fresh < 0.5F ? 3.6F : 5.2F, 3.4F) - 0.90F) * CLOD * loose * bank;
    }
    return up;
}

/// Ближайшее вдавленное: u - расстояние от него долями валика (внутри меньше нуля), n - куда от
/// него.
struct Near {
    float d = 1e9F, u = 1e9F, nx = 0, nz = 0, top = 0, k = 1;
    bool round = false;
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
        out = {d, d / w.k, gu * w.ax - gv * w.az, gu * w.az + gv * w.ax, w.top, w.k, w.round > 0};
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

/// Точка на ребре большого треугольника: у двух соседей она одна, с какой стороны ни считай.
struct Seam {
    std::uint64_t edge = 0; // меньшая вершина и большая
    std::uint32_t step = 0; // какая по счёту от меньшей, на сколько ребро делится, у стены ли
    bool operator==(const Seam&) const = default;
};
struct SeamHash {
    std::size_t operator()(const Seam& s) const {
        return static_cast<std::size_t>(
            (s.edge ^ (std::uint64_t{s.step} << 40)) * 0x9E3779B97F4A7C15ULL >> 7);
    }
};

Seam seam(std::size_t a, std::size_t b, int k, int n, bool rim) {
    if (k == 0 || k == n) {
        // Угол один и тот же, как бы мелко ребро ни делили.
        const std::size_t v = k == 0 ? a : b;
        return {(std::uint64_t{v} << 32) | v, rim ? 1U : 0U};
    }
    if (a > b) {
        std::swap(a, b);
        k = n - k;
    }
    return {(std::uint64_t{a} << 32) | b,
            static_cast<std::uint32_t>((k * 64 + n) * 2 + (rim ? 1 : 0))};
}

} // namespace

Relief relief(const MeshData& m, Vec3 lo, Vec3 hi, Fine fine, Vec3 origin,
              const std::vector<Wall>& walls, const Lumps& lumps) {
    Relief got;
    MeshData& out = got.mesh;
    std::unordered_map<Seam, std::int32_t, SeamHash> seams;
    for (std::size_t t = 0; t < m.idx.size() / 3; ++t) {
        const Vec3 c = middle(m, t);
        if (c.x < lo.x || c.y < lo.y || c.z < lo.z || c.x >= hi.x || c.y >= hi.y || c.z >= hi.z)
            continue;
        const Vec3 mid{c.x + origin.x, c.y + origin.y, c.z + origin.z};
        const Near by = walls.empty() ? Near{} : nearest(walls, mid);
        // Под домом мелкая сетка не нужна, а в очаг, под валун и пень видно до середины: там земля
        // темна вся.
        const bool rim = (by.round || by.d > -0.35F) && by.d < WIDE * by.k * 1.25F + 0.4F;
        const int n = rim ? fine.rim : rocky(m, t) ? fine.hard : fine.soft;
        if (n < 1)
            continue;
        const std::array<std::size_t, 3> v{static_cast<std::size_t>(m.idx[t * 3]),
                                           static_cast<std::size_t>(m.idx[t * 3 + 1]),
                                           static_cast<std::size_t>(m.idx[t * 3 + 2])};
        // Вершины на общих рёбрах у соседей одни и те же: повторов в сетке втрое больше, чем точек.
        std::vector<std::int32_t> grid;
        grid.reserve(static_cast<std::size_t>((n + 1) * (n + 2) / 2));
        for (int i = 0; i <= n; ++i)
            for (int j = 0; j <= n - i; ++j) {
                const auto here = static_cast<std::int32_t>(out.pos.size() / 3);
                if (i == 0 || j == 0 || i + j == n) {
                    const Seam at = i == 0   ? seam(v[0], v[2], j, n, rim)
                                    : j == 0 ? seam(v[0], v[1], i, n, rim)
                                             : seam(v[1], v[2], j, n, rim);
                    const auto [it, fresh] = seams.try_emplace(at, here);
                    grid.push_back(it->second);
                    if (!fresh)
                        continue;
                } else {
                    grid.push_back(here);
                }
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
                const Vec3 spot{out.pos[out.pos.size() - 3] + origin.x,
                                out.pos[out.pos.size() - 2] + origin.y,
                                out.pos[out.pos.size() - 1] + origin.z};
                float up =
                    heave(lumps, spot, q, &out.uv[out.uv.size() - 2], out.col.back(),
                          static_cast<float>(out.turf.back()) / 255, out.uv2[out.uv2.size() - 2]);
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
                        // Под стеной складка светлеет к краю мелкой сетки: где стены не видно, он
                        // не должен читаться чёрными зубцами. У ствола и пня в неё смотрят до самой
                        // середины.
                        const float k = clamp01(1 - e.d / (0.10F + 0.10F * e.k)) *
                                        (e.round ? 1.0F : clamp01(1 + (e.d + 0.06F) / 0.18F));
                        fold = static_cast<std::uint8_t>(k * k * 255.0F);
                    }
                }
                up *= 1 - 0.7F * static_cast<float>(fold) / 255;
                got.made.insert(got.made.end(), {fold,
                                                 static_cast<std::uint8_t>(std::clamp(
                                                     (up * 2 + 0.5F) * 255 + 0.5F, 0.0F, 255.0F)),
                                                 0, 0});
            }
        // Строка i начинается после строк длиной n+1, n, …
        auto at = [&](int i, int j) {
            return grid[static_cast<std::size_t>(i * (n + 1) - i * (i - 1) / 2 + j)];
        };
        auto lace = [&](std::vector<std::int32_t>& idx, int k) {
            for (int i = 0; i < n; i += k)
                for (int j = 0; j < n - i; j += k) {
                    idx.insert(idx.end(), {at(i, j), at(i + k, j), at(i, j + k)});
                    if (j < n - i - k)
                        idx.insert(idx.end(), {at(i + k, j), at(i + k, j + k), at(i, j + k)});
                }
        };
        lace(out.idx, 1);
        lace(got.half, n % 2 == 0 ? 2 : 1);
        lace(got.rare, rim && n % 2 == 0 ? n / 2 : n);
    }
    return got;
}

Lumps::Lumps(const std::vector<std::uint8_t>& height, int size) : n_(size / 8) {
    auto shrink = [&](int step) {
        const int n = size / step;
        std::vector<float> to(static_cast<std::size_t>(n * n));
        for (int y = 0; y < size; ++y)
            for (int x = 0; x < size; ++x)
                to[static_cast<std::size_t>(y / step * n + x / step)] +=
                    static_cast<float>(height[static_cast<std::size_t>(y * size + x)]) /
                    static_cast<float>(255 * step * step);
        return to;
    };
    fine_ = shrink(8);
    soft_ = shrink(16);
}

float Lumps::at(float u, float v, float lod) const {
    auto pick = [&](const std::vector<float>& from, int n) {
        const float x = u * static_cast<float>(n) - 0.5F, y = v * static_cast<float>(n) - 0.5F;
        const float fx = std::floor(x), fy = std::floor(y);
        auto cell = [&](int i, int j) {
            const int a = ((static_cast<int>(fx) + i) % n + n) % n;
            const int b = ((static_cast<int>(fy) + j) % n + n) % n;
            return from[static_cast<std::size_t>(b * n + a)];
        };
        return lerp(lerp(cell(0, 0), cell(1, 0), x - fx), lerp(cell(0, 1), cell(1, 1), x - fx),
                    y - fy);
    };
    const float k = clamp01(lod - 3);
    return k <= 0 ? pick(fine_, n_) : lerp(pick(fine_, n_), pick(soft_, n_ / 2), k);
}

std::vector<Cover> covers(const MeshData& m, int wide) {
    const std::size_t verts = m.pos.size() / 3, tris = m.idx.size() / 3;
    std::vector<Cover> out(tris, Cover::rest);
    auto corner = [&](std::size_t t, std::size_t k) {
        return static_cast<std::size_t>(m.idx[t * 3 + k]);
    };
    // Сплошная трава и земля, до которой от травы далеко: и то и другое отступает от края.
    std::vector<bool> lawn(verts), away(verts);
    for (std::size_t v = 0; v < verts; ++v) {
        // Доля травы у дороги меняется на 3,4 м, а круглый край с тенью - полоса в 0,6 м по обе
        // стороны: дальше неё землю и траву рисуют просто. У копаного край рваный, там верим только
        // сплошной траве.
        const bool fresh = m.turf[v * 4 + 3] > 250;
        lawn[v] = m.uv[v * 2] > (wide == 0 ? 0.62F
                                 : fresh   ? 0.70F
                                           : 0.97F) &&
                  m.nrm[v * 3 + 1] > 0.5F;
        away[v] = m.uv[v * 2] < 0.30F;
    }
    auto all = [&](const std::vector<bool>& f, std::size_t t) {
        return f[corner(t, 0)] && f[corner(t, 1)] && f[corner(t, 2)];
    };
    for (int i = 0; i < wide; ++i)
        for (std::vector<bool>* f : {&lawn, &away}) {
            std::vector<bool> ok(tris);
            for (std::size_t t = 0; t < tris; ++t)
                ok[t] = all(*f, t);
            for (std::size_t t = 0; t < tris; ++t)
                for (std::size_t k = 0; !ok[t] && k < 3; ++k)
                    (*f)[corner(t, k)] = false;
        }
    for (std::size_t t = 0; t < tris; ++t) {
        if (all(lawn, t)) {
            out[t] = Cover::turf;
            continue;
        }
        bool stone = true, plain = true;
        for (std::size_t k = 0; k < 3; ++k) {
            const std::size_t v = corner(t, k);
            const float grass = m.uv[v * 2], hard = m.uv[v * 2 + 1], sand = m.uv2[v * 2];
            const bool level = std::abs(m.uv2[v * 2 + 1]) < 0.01F; // ни насыпи, ни вечного снега
            stone = stone && level && grass < 0.03F && sand < 0.03F && hard > 0.6F && hard <= 1.01F;
            // Копаное ровное место (двор деревни, засыпанная яма) с виду та же дорога: тяжело
            // рисовать надо только стенки и дно ям.
            const float deep = m.col[v * 4 + 3];
            const bool whole =
                m.turf[v * 4 + 3] > 250 || (m.nrm[v * 3 + 1] > 0.84F && deep < 0.008F);
            plain = plain && level && hard < 0.35F && sand <= 1.01F && grass + sand <= 1.05F &&
                    deep < 0.02F && whole;
        }
        if (stone)
            out[t] = Cover::rock;
        else if (plain)
            out[t] = all(away, t) ? Cover::bare : Cover::edge;
    }
    return out;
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
