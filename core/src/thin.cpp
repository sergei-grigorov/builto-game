#include "builto/thin.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <queue>
#include <span>

namespace builto {
namespace {

struct V {
    double x = 0, y = 0, z = 0;
};
V sub(V a, V b) {
    return {a.x - b.x, a.y - b.y, a.z - b.z};
}
V cross(V a, V b) {
    return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}
double dot(V a, V b) {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

/// Сумма квадратов расстояний до плоскостей с весом - площадью.
struct Quad {
    std::array<double, 10> q{};
    double w = 0;

    void plane(V n, double d, double k) {
        const std::array<double, 4> p{n.x, n.y, n.z, d};
        std::size_t at = 0;
        for (std::size_t i = 0; i < 4; ++i)
            for (std::size_t j = i; j < 4; ++j)
                q[at++] += p[i] * p[j] * k;
        w += k;
    }
    void add(const Quad& o) {
        for (std::size_t i = 0; i < q.size(); ++i)
            q[i] += o.q[i];
        w += o.w;
    }
    [[nodiscard]] double at(V p) const {
        const double e = q[0] * p.x * p.x + 2 * q[1] * p.x * p.y + 2 * q[2] * p.x * p.z +
                         2 * q[3] * p.x + q[4] * p.y * p.y + 2 * q[5] * p.y * p.z + 2 * q[6] * p.y +
                         q[7] * p.z * p.z + 2 * q[8] * p.z + q[9];
        return std::max(0.0, e) / std::max(w, 1e-9);
    }
};

/// Треугольники вокруг вершины: их почти всегда меньше дюжины, и лежат они тут же, без отдельного
/// запроса памяти. Порядок прежний.
class Few {
public:
    void push_back(std::int32_t v) {
        if (!many_ && n_ < near_.size()) {
            near_[n_++] = v;
            return;
        }
        if (!many_)
            more_.assign(near_.begin(), near_.end());
        many_ = true;
        more_.push_back(v);
    }
    void drop(std::int32_t v) {
        if (many_)
            std::erase(more_, v);
        else
            n_ = static_cast<std::size_t>(
                std::remove(near_.begin(), near_.begin() + static_cast<std::ptrdiff_t>(n_), v) -
                near_.begin());
    }
    void clear() {
        more_.clear();
        n_ = 0;
        many_ = false;
    }
    [[nodiscard]] std::span<const std::int32_t> all() const {
        return many_ ? std::span<const std::int32_t>(more_)
                     : std::span<const std::int32_t>(near_.data(), n_);
    }

private:
    std::array<std::int32_t, 12> near_{};
    std::size_t n_ = 0;
    bool many_ = false;
    std::vector<std::int32_t> more_;
};

struct Step {
    double cost;
    std::int32_t from, to;
    std::uint32_t ver;
    bool operator<(const Step& o) const { return cost > o.cost; }
};

class Thinner {
public:
    explicit Thinner(const MeshData& m) : m_(m), n_(m.pos.size() / 3) {
        tri_.resize(m.idx.size() / 3);
        live_.assign(tri_.size(), true);
        around_.resize(n_);
        quad_.resize(n_);
        ver_.assign(n_, 0);
        for (std::size_t t = 0; t < tri_.size(); ++t) {
            for (std::size_t k = 0; k < 3; ++k) {
                tri_[t][k] = m.idx[t * 3 + k];
                around_[id(tri_[t][k])].push_back(static_cast<std::int32_t>(t));
            }
            const V a = at(tri_[t][0]);
            V nn = cross(sub(at(tri_[t][1]), a), sub(at(tri_[t][2]), a));
            const double len = std::sqrt(dot(nn, nn));
            if (len < 1e-12)
                continue;
            nn = {nn.x / len, nn.y / len, nn.z / len};
            for (const std::int32_t v : tri_[t])
                quad_[id(v)].plane(nn, -dot(nn, a), len);
        }
        lock_.resize(n_);
        for (std::size_t v = 0; v < n_; ++v)
            lock_[v] = fixed(static_cast<std::int32_t>(v));
    }

    void run(double err) {
        limit_ = err * err;
        std::priority_queue<Step> heap;
        for (std::size_t v = 0; v < n_; ++v)
            push(heap, static_cast<std::int32_t>(v));
        while (!heap.empty()) {
            const Step s = heap.top();
            heap.pop();
            if (s.ver != ver_[id(s.from)] + ver_[id(s.to)] || around_[id(s.from)].all().empty() ||
                !collapse(s.from, s.to))
                continue;
            push(heap, s.to);
            ring(s.to, fresh_);
            for (const std::int32_t u : fresh_)
                push(heap, u);
        }
    }

    [[nodiscard]] std::vector<std::int32_t> index() const {
        std::vector<std::int32_t> out;
        for (std::size_t t = 0; t < tri_.size(); ++t)
            if (live_[t])
                out.insert(out.end(), tri_[t].begin(), tri_[t].end());
        return out;
    }

private:
    static std::size_t id(std::int32_t v) { return static_cast<std::size_t>(v); }
    [[nodiscard]] V at(std::int32_t v) const {
        const std::size_t i = id(v) * 3;
        return {m_.pos[i], m_.pos[i + 1], m_.pos[i + 2]};
    }

    /// Соседние вершины. Список отдаём в готовую память: таких вопросов десятки тысяч на кусок.
    void ring(std::int32_t v, std::vector<std::int32_t>& out) const {
        out.clear();
        for (const std::int32_t t : around_[id(v)].all())
            for (const std::int32_t u : tri_[id(t)])
                if (u != v && std::find(out.begin(), out.end(), u) == out.end())
                    out.push_back(u);
    }

    /// Не трогаем край куска (иначе щели между соседями) и границы травы, песка и камня.
    [[nodiscard]] bool fixed(std::int32_t v) {
        std::vector<std::int32_t>& r = near_;
        ring(v, r);
        if (r.size() != around_[id(v)].all().size() || r.size() < 3)
            return true;
        for (const std::int32_t u : r)
            if (std::fabs(m_.uv[id(u) * 2] - m_.uv[id(v) * 2]) > 0.02F ||
                std::fabs(m_.uv[id(u) * 2 + 1] - m_.uv[id(v) * 2 + 1]) > 0.02F ||
                std::fabs(m_.uv2[id(u) * 2] - m_.uv2[id(v) * 2]) > 0.02F ||
                std::fabs(m_.uv2[id(u) * 2 + 1] - m_.uv2[id(v) * 2 + 1]) > 0.02F)
                return true;
        return false;
    }

    void push(std::priority_queue<Step>& heap, std::int32_t v) {
        if (lock_[id(v)])
            return;
        ring(v, near_);
        for (const std::int32_t u : near_) {
            const V d = sub(at(u), at(v));
            const double far = dot(d, d);
            if (far > REACH * REACH || shade_gap(v, u) > 0.07F)
                continue;
            Quad q = quad_[id(v)];
            q.add(quad_[id(u)]);
            const double e = q.at(at(u));
            if (e < limit_)
                heap.push({e + far * 1e-7, v, u, ver_[id(v)] + ver_[id(u)]});
        }
    }

    /// Насколько разный цвет: оттенок породы, глубина под дёрном и оттенок травы.
    [[nodiscard]] float shade_gap(std::int32_t a, std::int32_t b) const {
        float g = 0;
        for (std::size_t k = 0; k < 4; ++k) {
            g = std::max(g, std::fabs(m_.col[id(a) * 4 + k] - m_.col[id(b) * 4 + k]));
            g = std::max(g, std::fabs(static_cast<float>(m_.turf[id(a) * 4 + k]) -
                                      static_cast<float>(m_.turf[id(b) * 4 + k])) /
                                255.0F);
        }
        return g;
    }

    bool collapse(std::int32_t v, std::int32_t u) {
        ring(v, near_);
        ring(u, fresh_);
        int common = 0;
        for (const std::int32_t x : near_)
            common += std::find(fresh_.begin(), fresh_.end(), x) != fresh_.end() ? 1 : 0;
        if (common != 2)
            return false;
        const V pu = at(u);
        for (const std::int32_t t : around_[id(v)].all()) {
            const auto& q = tri_[id(t)];
            if (q[0] == u || q[1] == u || q[2] == u)
                continue;
            std::array<V, 3> a{}, b{};
            for (std::size_t k = 0; k < 3; ++k) {
                a[k] = at(q[k]);
                b[k] = q[k] == v ? pu : a[k];
            }
            const V n0 = cross(sub(a[1], a[0]), sub(a[2], a[0]));
            const V n1 = cross(sub(b[1], b[0]), sub(b[2], b[0]));
            const double l0 = std::sqrt(dot(n0, n0)), l1 = std::sqrt(dot(n1, n1));
            if (l1 < 1e-4 || dot(n0, n1) < 0.86 * l0 * l1)
                return false;
        }
        for (const std::int32_t t : around_[id(v)].all()) {
            auto& q = tri_[id(t)];
            if (q[0] == u || q[1] == u || q[2] == u) {
                live_[id(t)] = false;
                for (const std::int32_t x : q)
                    if (x != v)
                        around_[id(x)].drop(t);
                continue;
            }
            for (std::int32_t& x : q)
                if (x == v)
                    x = u;
            around_[id(u)].push_back(t);
        }
        around_[id(v)].clear();
        quad_[id(u)].add(quad_[id(v)]);
        ++ver_[id(v)];
        ++ver_[id(u)];
        return true;
    }

    static constexpr double REACH = 5.0; // длиннее ребро - туман и тон начнут ломаться
    const MeshData& m_;
    std::size_t n_;
    double limit_ = 0;
    std::vector<std::array<std::int32_t, 3>> tri_;
    std::vector<bool> live_, lock_;
    std::vector<Few> around_;
    std::vector<std::int32_t> near_, fresh_; // черновики, см. ring
    std::vector<Quad> quad_;
    std::vector<std::uint32_t> ver_;
};

} // namespace

std::vector<std::vector<std::int32_t>> thin(const MeshData& m, const std::vector<float>& errors) {
    std::vector<std::vector<std::int32_t>> out;
    if (m.idx.size() < 600)
        return out;
    Thinner t(m);
    for (const float e : errors) {
        t.run(static_cast<double>(e));
        out.push_back(t.index());
    }
    return out;
}

} // namespace builto
