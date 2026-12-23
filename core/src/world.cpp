#include "builto/world.hpp"

#include "builto/noise.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <deque>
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
        slot = std::make_unique<Edit>();
        for (int z = 0; z < CN; ++z)
            for (int x = 0; x < CN; ++x) {
                const float wx = fl(k.x * CN + x) * VOX, wz = fl(k.z * CN + z) * VOX;
                const Column c = gen_.column(wx, wz);
                for (int y = 0; y < CN; ++y) {
                    const float wy = fl(k.y * CN + y) * VOX;
                    slot->d[at(x, y, z)] = pack_d(gen_.density(wx, wy, wz, c));
                    slot->m[at(x, y, z)] = gen_.material(wx, wy, wz, c);
                }
            }
    }
    return *slot;
}

float World::point_d(std::int32_t ix, std::int32_t iy, std::int32_t iz) const {
    const ChunkKey k = chunk_of(ix, iy, iz);
    if (const Edit* e = find(k))
        return static_cast<float>(e->d[at(ix - k.x * CN, iy - k.y * CN, iz - k.z * CN)]) / QD;
    const float x = fl(ix) * VOX, z = fl(iz) * VOX;
    return gen_.density(x, fl(iy) * VOX, z, gen_.column(x, z));
}
Mat World::point_m(std::int32_t ix, std::int32_t iy, std::int32_t iz) const {
    const ChunkKey k = chunk_of(ix, iy, iz);
    if (const Edit* e = find(k))
        return static_cast<Mat>(e->m[at(ix - k.x * CN, iy - k.y * CN, iz - k.z * CN)]);
    const float x = fl(ix) * VOX, z = fl(iz) * VOX;
    return gen_.material(x, fl(iy) * VOX, z, gen_.column(x, z));
}

void World::set_point(std::int32_t ix, std::int32_t iy, std::int32_t iz, float d, Mat m,
                      EditResult& r) {
    const ChunkKey k = chunk_of(ix, iy, iz);
    Edit& e = touch(k);
    const int lx = ix - k.x * CN, ly = iy - k.y * CN, lz = iz - k.z * CN;
    e.d[at(lx, ly, lz)] = pack_d(d);
    e.m[at(lx, ly, lz)] = m;
    // Соседний кусок тоже видит крайние точки.
    for (int dx = lx == 0 ? -1 : 0; dx <= (lx == CN - 1 ? 1 : 0); ++dx)
        for (int dy = ly == 0 ? -1 : 0; dy <= (ly == CN - 1 ? 1 : 0); ++dy)
            for (int dz = lz == 0 ? -1 : 0; dz <= (lz == CN - 1 ? 1 : 0); ++dz)
                r.chunks.insert({k.x + dx, k.y + dy, k.z + dz});
}

float World::density(float x, float y, float z) const {
    const std::shared_lock lock(mutex_);
    const float fx = x / VOX, fy = y / VOX, fz = z / VOX;
    const std::int32_t ix = cell(fx), iy = cell(fy), iz = cell(fz);
    const float u = fx - fl(ix), v = fy - fl(iy), w = fz - fl(iz);
    float s = 0;
    for (int k = 0; k < 8; ++k) {
        const int a = k & 1, b = (k >> 1) & 1, c = k >> 2;
        s += point_d(ix + a, iy + b, iz + c) * (a ? u : 1 - u) * (b ? v : 1 - v) * (c ? w : 1 - w);
    }
    return s;
}
Mat World::material(float x, float y, float z) const {
    const std::shared_lock lock(mutex_);
    return point_m(near_point(x), near_point(y), near_point(z));
}

float World::surface_nl(float x, float z, float from) const {
    const std::int32_t ix = near_point(x), iz = near_point(z);
    float prev = -1;
    for (std::int32_t iy = near_point(from); fl(iy) * VOX > WORLD_BOTTOM; --iy) {
        const float d = point_d(ix, iy, iz);
        if (d > 0)
            return prev < 0 ? (fl(iy) + d / (d - prev)) * VOX : fl(iy) * VOX;
        prev = std::min(d, -0.001F);
    }
    return WORLD_BOTTOM;
}
float World::surface(float x, float z, float from) const {
    const std::shared_lock lock(mutex_);
    return surface_nl(x, z, from);
}
float World::top(float x, float z) const {
    const std::shared_lock lock(mutex_);
    return surface_nl(x, z, gen_.height(x, z) + 9);
}

MeshData World::build_chunk(ChunkKey key) const {
    constexpr int P = CN + 2; // точки от -1 до CN
    MeshData out;
    const std::int32_t bx = key.x * CN - 1, by = key.y * CN - 1, bz = key.z * CN - 1;
    std::vector<Column> cols(P * P);
    float hi = -1e9F;
    for (int z = 0; z < P; ++z)
        for (int x = 0; x < P; ++x) {
            cols[static_cast<std::size_t>(z * P + x)] =
                gen_.column(fl(bx + x) * VOX, fl(bz + z) * VOX);
            hi = std::max(hi, cols[static_cast<std::size_t>(z * P + x)].height);
        }
    std::vector<float> den(P * P * P);
    std::vector<std::uint8_t> mat(P * P * P, 255);
    auto id = [](int x, int y, int z) { return static_cast<std::size_t>((y * P + z) * P + x); };
    bool any_edit = false;
    {
        const std::shared_lock lock(mutex_);
        const Edit* near[27];
        for (int i = 0; i < 27; ++i) {
            near[i] = find({key.x + i % 3 - 1, key.y + i / 9 - 1, key.z + (i / 3) % 3 - 1});
            any_edit = any_edit || near[i] != nullptr;
        }
        if (!any_edit && hi + 4 < fl(by) * VOX)
            return out;
        if (any_edit)
            for (int y = 0; y < P; ++y)
                for (int z = 0; z < P; ++z)
                    for (int x = 0; x < P; ++x) {
                        const int cx = x == 0       ? 0
                                       : x == P - 1 ? 2
                                                    : 1,
                                  cy = y == 0       ? 0
                                       : y == P - 1 ? 2
                                                    : 1,
                                  cz = z == 0       ? 0
                                       : z == P - 1 ? 2
                                                    : 1;
                        const Edit* e = near[cy * 9 + cz * 3 + cx];
                        if (e == nullptr)
                            continue;
                        const std::size_t q =
                            at((x + CN - 1) % CN, (y + CN - 1) % CN, (z + CN - 1) % CN);
                        den[id(x, y, z)] = static_cast<float>(e->d[q]) / QD;
                        mat[id(x, y, z)] = e->m[q];
                    }
    }
    bool pos = false, neg = false;
    for (int z = 0; z < P; ++z)
        for (int x = 0; x < P; ++x) {
            const Column& c = cols[static_cast<std::size_t>(z * P + x)];
            for (int y = 0; y < P; ++y) {
                const std::size_t q = id(x, y, z);
                if (mat[q] == 255)
                    den[q] = gen_.density(fl(bx + x) * VOX, fl(by + y) * VOX, fl(bz + z) * VOX, c);
                (den[q] > 0 ? pos : neg) = true;
            }
        }
    if (!pos || !neg)
        return out;
    constexpr int C = CN + 1;
    std::vector<std::int32_t> vert(C * C * C, -1);
    auto cid = [](int x, int y, int z) { return static_cast<std::size_t>((y * C + z) * C + x); };
    for (int y = 0; y < C; ++y)
        for (int z = 0; z < C; ++z)
            for (int x = 0; x < C; ++x) {
                float d[8];
                int mask = 0;
                for (int k = 0; k < 8; ++k) {
                    d[k] = den[id(x + (k & 1), y + ((k >> 1) & 1), z + (k >> 2))];
                    if (d[k] > 0)
                        mask |= 1 << k;
                }
                if (mask == 0 || mask == 255)
                    continue;
                float px = 0, py = 0, pz = 0;
                int n = 0;
                for (int a = 0; a < 8; ++a)
                    for (int bit = 0; bit < 3; ++bit) {
                        const int b = a | (1 << bit);
                        if (b == a || ((mask >> a) & 1) == ((mask >> b) & 1))
                            continue;
                        const float t = d[a] / (d[a] - d[b]);
                        px += fl(a & 1) + (bit == 0 ? t : 0);
                        py += fl((a >> 1) & 1) + (bit == 1 ? t : 0);
                        pz += fl(a >> 2) + (bit == 2 ? t : 0);
                        ++n;
                    }
                const float inv = 1.0F / fl(n);
                px *= inv;
                py *= inv;
                pz *= inv;
                float gx = 0, gy = 0, gz = 0;
                for (int k = 0; k < 4; ++k) {
                    gx += d[k * 2] - d[k * 2 + 1];
                    gz += d[k] - d[k + 4];
                    const int q = (k & 1) | ((k >> 1) << 2);
                    gy += d[q] - d[q + 2];
                }
                const float len = std::sqrt(gx * gx + gy * gy + gz * gz) + 1e-6F;
                gx /= len;
                gy /= len;
                gz /= len;
                const float wx = (fl(bx + x) + px) * VOX, wy = (fl(by + y) + py) * VOX,
                            wz = (fl(bz + z) + pz) * VOX;
                // Материал - у самой «крепкой» из твёрдых вершин клетки, ближней к поверхности.
                float best = 1e9F;
                int bk = 0;
                for (int k = 0; k < 8; ++k)
                    if (d[k] > 0 && d[k] < best) {
                        best = d[k];
                        bk = k;
                    }
                const int mx = x + (bk & 1), my = y + ((bk >> 1) & 1), mz = z + (bk >> 2);
                const Column& c = cols[static_cast<std::size_t>(mz * P + mx)];
                const std::uint8_t em = mat[id(mx, my, mz)];
                const Mat m = em != 255 ? static_cast<Mat>(em)
                                        : gen_.material(fl(bx + mx) * VOX, fl(by + my) * VOX,
                                                        fl(bz + mz) * VOX, c);
                const bool skin =
                    std::fabs(c.height - wy) < 1.1F &&
                    (m == M_TURF || m == M_SNOW || m == M_MUD ||
                     (em == 255 && (m == M_SAND || m == M_STONE || m == M_GRAVEL || m == M_CLAY ||
                                    m == M_LIMESTONE || m == M_BASALT)));
                Rgb col;
                const float var = 1 + 0.09F * noise3(wx * 1.3F, wy * 1.9F, wz * 1.3F, 77);
                if (skin) {
                    col = gen_.ground_color(wx, wz, c, 1 - gy);
                } else {
                    col = material_color(m);
                    if (m == M_DIRT) {
                        const float t = smooth(0.4F, 1.6F, c.height - wy);
                        const Rgb deep{0.62F, 0.45F, 0.29F};
                        col = {lerp(col.r * 0.80F, deep.r, t), lerp(col.g * 0.80F, deep.g, t),
                               lerp(col.b * 0.80F, deep.b, t)};
                    }
                    if (m == M_COPPER || m == M_TIN || m == M_IRON || m == M_GOLD || m == M_COAL ||
                        m == M_SULFUR || m == M_SALTPETER || m == M_CRYSTAL) {
                        // Руда - вкрапления в камне.
                        const float t =
                            smooth(-0.15F, 0.25F, noise3(wx * 2.3F, wy * 2.3F, wz * 2.3F, 78));
                        const Rgb s =
                            material_color(m == M_SULFUR || m == M_CRYSTAL ? M_BASALT : M_STONE);
                        col = {lerp(s.r, col.r, t), lerp(s.g, col.g, t), lerp(s.b, col.b, t)};
                    }
                }
                vert[cid(x, y, z)] = static_cast<std::int32_t>(out.pos.size() / 3);
                out.pos.insert(out.pos.end(), {wx - fl(key.x) * CHUNK, wy - fl(key.y) * CHUNK,
                                               wz - fl(key.z) * CHUNK});
                out.nrm.insert(out.nrm.end(), {gx, gy, gz});
                out.col.insert(out.col.end(), {clamp01(col.r * var), clamp01(col.g * var),
                                               clamp01(col.b * var), 1.0F});
                const float hard = material_hardness(m) > 0.3F ? 1.0F : 0.0F;
                const float grass =
                    skin && m == M_TURF && c.biome != B_DESERT
                        ? smooth(1.5F, 2.3F, c.height) * smooth(0.40F, 0.28F, 1 - gy)
                        : 0.0F;
                out.uv.insert(out.uv.end(), {grass, m == M_CRYSTAL ? 2.0F : hard});
            }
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
                const bool s = den[id(x, y, z)] > 0;
                if (s != (den[id(x + 1, y, z)] > 0))
                    quad(vert[cid(x, y - 1, z - 1)], vert[cid(x, y, z - 1)], vert[cid(x, y, z)],
                         vert[cid(x, y - 1, z)], s);
                if (s != (den[id(x, y + 1, z)] > 0))
                    quad(vert[cid(x - 1, y, z - 1)], vert[cid(x - 1, y, z)], vert[cid(x, y, z)],
                         vert[cid(x, y, z - 1)], s);
                if (s != (den[id(x, y, z + 1)] > 0))
                    quad(vert[cid(x - 1, y - 1, z)], vert[cid(x, y - 1, z)], vert[cid(x, y, z)],
                         vert[cid(x - 1, y, z)], s);
            }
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
            out.pos.insert(out.pos.end(), {fl(i) * step, c.height - 0.35F, fl(j) * step});
            out.nrm.insert(out.nrm.end(), {gx, ny, gz});
            const Rgb g = gen_.ground_color(x0 + fl(i) * step, z0 + fl(j) * step, c, 1 - ny);
            out.col.insert(out.col.end(), {clamp01(g.r), clamp01(g.g), clamp01(g.b), 1.0F});
            out.uv.insert(out.uv.end(), {c.biome != B_DESERT ? smooth(1.5F, 2.3F, c.height) *
                                                                   smooth(0.40F, 0.28F, 1 - ny)
                                                             : 0.0F,
                                         0.0F});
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
            for (std::size_t k = 0; k < 3; ++k) {
                const float t = out.nrm[q * 3 + k];
                out.nrm.push_back(t);
            }
            for (std::size_t k = 0; k < 4; ++k) {
                const float t = out.col[q * 4 + k];
                out.col.push_back(t);
            }
            for (std::size_t k = 0; k < 2; ++k) {
                const float t = out.uv[q * 2 + k];
                out.uv.push_back(t);
            }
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
    std::int32_t a = iy0;
    while (a > iy0 - 24 && point_d(ix, a, iz) <= 0)
        --a; // дно пустоты
    std::int32_t b = iy0;
    while (b < iy1 + 3 && point_d(ix, b, iz) <= 0)
        ++b; // начало нависшего
    if (b >= iy1 + 3 || b - a < 2 || !loose(point_m(ix, b, iz)))
        return;
    std::int32_t e = b;
    while (e < b + 24 && point_d(ix, e, iz) > 0 && loose(point_m(ix, e, iz)))
        ++e;
    const Mat m = point_m(ix, b, iz);
    const std::int32_t run = e - b;
    for (std::int32_t y = a + 1; y < e; ++y) {
        const float inside = fl(a + run - y) + 0.5F;
        set_point(ix, y, iz, std::clamp(inside * VOX, -4.0F, 4.0F), m, r);
    }
}

EditResult World::dig(Vec3 p, float r, float max_hard, float squash) {
    EditResult out;
    const std::unique_lock lock(mutex_);
    const float reach = r + 1.0F;
    const std::int32_t x0 = cell((p.x - reach) / VOX), x1 = cell((p.x + reach) / VOX) + 1,
                       y0 = cell((p.y - reach) / VOX), y1 = cell((p.y + reach) / VOX) + 1,
                       z0 = cell((p.z - reach) / VOX), z1 = cell((p.z + reach) / VOX) + 1;
    for (std::int32_t z = z0; z <= z1; ++z)
        for (std::int32_t x = x0; x <= x1; ++x)
            for (std::int32_t y = y0; y <= y1; ++y) {
                const float dx = fl(x) * VOX - p.x, dy = (fl(y) * VOX - p.y) * squash,
                            dz = fl(z) * VOX - p.z;
                const float dist = std::sqrt(dx * dx + dy * dy + dz * dz) - r +
                                   0.10F * noise3(fl(x) * 0.4F, fl(y) * 0.4F, fl(z) * 0.4F, 5);
                if (dist > 0.9F)
                    continue;
                const float old = point_d(x, y, z);
                const float now = std::min(old, dist);
                if (now >= old - 0.01F)
                    continue;
                const Mat m = point_m(x, y, z);
                if (old > 0 && material_hardness(m) > max_hard) {
                    out.blocked += 1;
                    continue;
                }
                const float occ_old = clamp01(old / VOX + 0.5F),
                            occ_new = clamp01(now / VOX + 0.5F);
                out.removed[m] += (occ_old - occ_new) * VOX * VOX * VOX;
                set_point(x, y, z, now, m, out);
            }
    for (std::int32_t z = z0 + 1; z < z1; ++z)
        for (std::int32_t x = x0 + 1; x < x1; ++x) {
            const std::int32_t mid = near_point(p.y);
            if (point_d(x, mid, z) <= 0)
                settle(x, z, mid, y1, out);
        }
    return out;
}

EditResult World::pour(Vec3 p, float volume, Mat m) {
    EditResult out;
    const std::unique_lock lock(mutex_);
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
            if (m != M_DIRT && m != M_TILLED && m != M_SAND && m != M_CLAY && m != M_GRAVEL &&
                m != M_SNOW)
                continue;
            const float down = 0.07F * (1 - d / r);
            for (std::int32_t y = iy - 2; y <= iy + 2; ++y)
                set_point(x, y, z, point_d(x, y, z) - down,
                          y > iy - 2 && m == M_DIRT ? M_PACKED : point_m(x, y, z), out);
        }
    return out;
}

EditResult World::paint(Vec3 p, float r, Mat m) {
    EditResult out;
    const std::unique_lock lock(mutex_);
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
           th,   fy,  point_m(near_point(p.x), near_point(up), near_point(p.z))};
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
    return level_nl(cell(x), cell(z));
}

std::vector<ChunkKey> World::flood(float x, float z, float r) {
    const std::unique_lock lock(mutex_);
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
        if (ground < c.table - 0.3F && c.table > level)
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
    std::vector<WaterQuad> out;
    const std::shared_lock lock(mutex_);
    float h[9][9];
    for (int j = 0; j < 9; ++j)
        for (int i = 0; i < 9; ++i)
            h[j][i] = gen_.height(fl(cx * 16 + i * 2), fl(cz * 16 + j * 2));
    for (int j = 0; j < 8; ++j)
        for (int i = 0; i < 8; ++i) {
            const float lo = std::min({h[j][i], h[j][i + 1], h[j + 1][i], h[j + 1][i + 1]});
            float level = lo < 0.05F ? 0.0F : -1000.0F;
            for (int k = 0; k < 4; ++k) {
                const auto it =
                    wet_.find({cx * 16 + i * 2 + (k & 1), 0, cz * 16 + j * 2 + (k >> 1)});
                if (it != wet_.end())
                    level = std::max(level, it->second);
            }
            if (level > -900)
                out.push_back(
                    {fl(cx * 16 + i * 2), fl(cz * 16 + j * 2), level,
                     level - (h[j][i] + h[j][i + 1] + h[j + 1][i] + h[j + 1][i + 1]) * 0.25F});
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
        const Column c = gen_.column(x, z);
        if (c.height < 1.15F || c.biome == B_DESERT || c.biome == B_TUNDRA || c.biome == B_BEACH)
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
        const Rgb g = gen_.ground_color(x, z, c, 0);
        const float s = (0.75F + 0.6F * r) *
                        (c.biome == B_SAVANNA || c.biome == B_JUNGLE ? 1.35F : 1.0F),
                    cs = std::cos(a) * s, sn = std::sin(a) * s, k = 1.16F;
        out.insert(out.end(), {cs, 0, sn, x, 0, s, 0, y, -sn, 0, cs, z, g.r * k, g.g * k * 1.03F,
                               g.b * k * 0.9F, 1});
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
    auto e = std::make_unique<Edit>();
    std::memcpy(e->d.data(), data, e->d.size());
    std::memcpy(e->m.data(), data + e->d.size(), e->m.size());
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
    for (std::size_t i = 0; i + 2 < v.size(); i += 3)
        wet_[{static_cast<std::int32_t>(v[i]), 0, static_cast<std::int32_t>(v[i + 1])}] = v[i + 2];
}

} // namespace builto
