#include "builto/structure.hpp"

#include <algorithm>
#include <cmath>
#include <deque>
#include <unordered_set>

namespace builto {
namespace {

float dot(Vec3 a, Vec3 b) {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}
Vec3 sub(Vec3 a, Vec3 b) {
    return {a.x - b.x, a.y - b.y, a.z - b.z};
}
Vec3 cross(Vec3 a, Vec3 b) {
    return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}
float reach(const Part& p, Vec3 n) {
    return std::fabs(dot(p.ax[0], n)) * p.half.x + std::fabs(dot(p.ax[1], n)) * p.half.y +
           std::fabs(dot(p.ax[2], n)) * p.half.z;
}
float radius(const Part& p) {
    return std::sqrt(p.half.x * p.half.x + p.half.y * p.half.y + p.half.z * p.half.z);
}

} // namespace

bool touch_boxes(const Part& a, const Part& b, float gap) {
    const Vec3 d = sub(b.pos, a.pos);
    auto apart = [&](Vec3 n) {
        const float l = std::sqrt(dot(n, n));
        if (l < 1e-3F)
            return false;
        n = {n.x / l, n.y / l, n.z / l};
        return std::fabs(dot(d, n)) > reach(a, n) + reach(b, n) + gap;
    };
    for (int i = 0; i < 3; ++i)
        if (apart(a.ax[i]) || apart(b.ax[i]))
            return false;
    for (int i = 0; i < 3; ++i)
        for (int j = 0; j < 3; ++j)
            if (apart(cross(a.ax[i], b.ax[j])))
                return false;
    return true;
}

ChunkKey Structure::bucket(Vec3 p) {
    return {static_cast<std::int32_t>(std::floor(p.x / 4)),
            static_cast<std::int32_t>(std::floor(p.y / 4)),
            static_cast<std::int32_t>(std::floor(p.z / 4))};
}

std::vector<std::int32_t> Structure::near(Vec3 p, float r) const {
    std::vector<std::int32_t> out;
    const ChunkKey a = bucket({p.x - r - 4, p.y - r - 4, p.z - r - 4}),
                   b = bucket({p.x + r + 4, p.y + r + 4, p.z + r + 4});
    for (std::int32_t x = a.x; x <= b.x; ++x)
        for (std::int32_t y = a.y; y <= b.y; ++y)
            for (std::int32_t z = a.z; z <= b.z; ++z) {
                const auto it = grid_.find({x, y, z});
                if (it == grid_.end())
                    continue;
                for (const auto id : it->second) {
                    const Part& q = parts_.at(id).p;
                    const Vec3 d = sub(q.pos, p);
                    if (std::sqrt(dot(d, d)) < r + radius(q))
                        out.push_back(id);
                }
            }
    return out;
}

void Structure::add(std::int32_t id, const Part& p) {
    remove(id);
    Node n{p, p.half.x >= p.half.y && p.half.x >= p.half.z ? 0 : p.half.y >= p.half.z ? 1 : 2, {}};
    const Vec3 up{0, 1, 0};
    auto link = [&](const Node& me, const Node& it, std::int32_t to) {
        const Vec3 d = sub(it.p.pos, me.p.pos);
        const Vec3 ax = me.p.ax[me.axis];
        const float hl = me.axis == 0 ? me.p.half.x : me.axis == 1 ? me.p.half.y : me.p.half.z;
        const float c = dot(d, ax), w = reach(it.p, ax);
        const float ey = reach(me.p, up) + reach(it.p, up);
        bool under = -d.y > 0.35F * ey;
        if (me.p.roof) {
            // Скат наклонён: конёк выше его середины, но всё равно под ним. Смотрим поперёк ската.
            Vec3 n = me.p.ax[me.p.half.y <= me.p.half.x && me.p.half.y <= me.p.half.z ? 1
                             : me.p.half.z <= me.p.half.x                             ? 2
                                                                                      : 0];
            if (n.y < 0)
                n = {-n.x, -n.y, -n.z};
            under = dot(d, n) < 0;
        }
        return Link{to, under, std::max(-hl, c - w), std::min(hl, c + w),
                    std::min(me.p.joint, it.p.joint)};
    };
    for (const auto oid : near(p.pos, radius(p) + 0.1F)) {
        Node& o = parts_.at(oid);
        if (!touch_boxes(p, o.p, 0.045F))
            continue;
        n.links.push_back(link(n, o, oid));
        o.links.push_back(link(o, n, id));
    }
    parts_.emplace(id, std::move(n));
    grid_[bucket(p.pos)].push_back(id);
}

void Structure::remove(std::int32_t id) {
    const auto it = parts_.find(id);
    if (it == parts_.end())
        return;
    for (const Link& l : it->second.links) {
        const auto o = parts_.find(l.to);
        if (o != parts_.end())
            std::erase_if(o->second.links, [&](const Link& q) { return q.to == id; });
    }
    auto& cell = grid_[bucket(it->second.p.pos)];
    std::erase(cell, id);
    parts_.erase(it);
}
void Structure::clear() {
    parts_.clear();
    grid_.clear();
}
void Structure::set_grounded(std::int32_t id, bool v) {
    const auto it = parts_.find(id);
    if (it != parts_.end())
        it->second.p.grounded = v;
}
void Structure::set_extra(std::int32_t id, float v) {
    const auto it = parts_.find(id);
    if (it != parts_.end())
        it->second.p.extra = v;
}
std::vector<std::int32_t> Structure::neighbors(std::int32_t id) const {
    std::vector<std::int32_t> out;
    const auto it = parts_.find(id);
    if (it != parts_.end())
        for (const Link& l : it->second.links)
            out.push_back(l.to);
    return out;
}
std::vector<std::int32_t> Structure::cluster(std::int32_t id, std::size_t limit) const {
    std::vector<std::int32_t> out;
    std::unordered_set<std::int32_t> seen;
    std::deque<std::int32_t> q;
    if (parts_.contains(id)) {
        q.push_back(id);
        seen.insert(id);
    }
    while (!q.empty() && out.size() < limit) {
        const auto c = q.front();
        q.pop_front();
        out.push_back(c);
        for (const Link& l : parts_.at(c).links)
            if (seen.insert(l.to).second)
                q.push_back(l.to);
    }
    return out;
}

namespace {
struct Flat {
    float x, z;
};
float turn(Flat a, Flat b, Flat c) {
    return (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x);
}
/// Насколько точка вышла за выпуклую оболочку опор, метры; внутри - ноль.
float outside(std::vector<Flat>& p, Flat c) {
    std::sort(p.begin(), p.end(),
              [](Flat a, Flat b) { return a.x != b.x ? a.x < b.x : a.z < b.z; });
    std::vector<Flat> h;
    for (int pass = 0; pass < 2; ++pass) {
        const std::size_t base = h.size();
        for (std::size_t i = 0; i < p.size(); ++i) {
            const Flat q = pass == 0 ? p[i] : p[p.size() - 1 - i];
            while (h.size() >= base + 2 && turn(h[h.size() - 2], h.back(), q) <= 0)
                h.pop_back();
            h.push_back(q);
        }
        h.pop_back();
    }
    if (h.empty())
        h.push_back(p[0]);
    bool in = h.size() > 2;
    float best = 1e9F;
    for (std::size_t i = 0; i < h.size(); ++i) {
        const Flat a = h[i], b = h[(i + 1) % h.size()];
        in = in && turn(a, b, c) >= 0;
        const float dx = b.x - a.x, dz = b.z - a.z, l = dx * dx + dz * dz;
        const float t =
            l > 1e-9F ? std::clamp(((c.x - a.x) * dx + (c.z - a.z) * dz) / l, 0.0F, 1.0F) : 0;
        best = std::min(best, std::hypot(c.x - a.x - dx * t, c.z - a.z - dz * t));
    }
    return in ? 0 : best;
}
} // namespace

/// Опрокидывание целиком: на каждой высоте смотрим, над опорами ли середина веса всего, что выше.
/// Крыша на одном бревне по отдельным связям держится, а вся вместе - нет.
void Structure::topple(const std::vector<std::int32_t>& held,
                       std::vector<std::int32_t>& fall) const {
    if (held.size() < 3)
        return;
    std::vector<std::pair<float, std::int32_t>> tall;
    for (const auto id : held)
        tall.emplace_back(parts_.at(id).p.pos.y, id);
    std::sort(tall.begin(), tall.end());
    std::vector<float> levels;
    for (const auto& [y, id] : tall)
        if (levels.empty() || y - levels.back() > 0.12F)
            levels.push_back(y);
    if (levels.size() > 60)
        return;
    const std::unordered_set<std::int32_t> all(held.begin(), held.end());
    std::unordered_set<std::int32_t> gone;
    for (std::size_t k = 0; k + 1 < levels.size(); ++k) {
        const float at = (levels[k] + levels[k + 1]) * 0.5F;
        std::unordered_set<std::int32_t> seen;
        for (auto i = tall.rbegin(); i != tall.rend() && i->first > at; ++i) {
            if (gone.contains(i->second) || !seen.insert(i->second).second)
                continue;
            std::vector<std::int32_t> body{i->second};
            std::vector<Flat> feet;
            float m = 0, mx = 0, mz = 0, joint = 0;
            for (std::size_t j = 0; j < body.size(); ++j) {
                const Node& n = parts_.at(body[j]);
                const float w = n.p.mass + n.p.extra;
                m += w;
                mx += w * n.p.pos.x;
                mz += w * n.p.pos.z;
                const Vec3 ax = n.p.ax[n.axis];
                const float hl = n.axis == 0 ? n.p.half.x : n.axis == 1 ? n.p.half.y : n.p.half.z;
                auto foot = [&](float s) {
                    feet.push_back({n.p.pos.x + ax.x * s, n.p.pos.z + ax.z * s});
                };
                if (n.p.grounded) {
                    foot(-hl);
                    foot(hl);
                    joint += w;
                }
                for (const Link& l : n.links) {
                    if (!all.contains(l.to) || gone.contains(l.to))
                        continue;
                    const Node& o = parts_.at(l.to);
                    if (o.p.pos.y > at) {
                        if (seen.insert(l.to).second)
                            body.push_back(l.to);
                        continue;
                    }
                    foot(std::clamp(l.lo, -hl, hl));
                    foot(std::clamp(l.hi, -hl, hl));
                    joint += l.gain;
                }
            }
            if (feet.empty() || m <= 0)
                continue;
            if (outside(feet, {mx / m, mz / m}) > 0.14F + joint / m) {
                for (const auto id : body)
                    gone.insert(id);
            }
        }
    }
    fall.assign(gone.begin(), gone.end());
}

Verdict Structure::solve(const std::vector<std::int32_t>& seeds) const {
    Verdict v;
    std::unordered_set<std::int32_t> group;
    std::deque<std::int32_t> q;
    for (const auto s : seeds)
        if (parts_.contains(s) && group.insert(s).second)
            q.push_back(s);
    while (!q.empty() && group.size() < 6000) {
        const auto c = q.front();
        q.pop_front();
        for (const Link& l : parts_.at(c).links)
            if (group.insert(l.to).second)
                q.push_back(l.to);
    }
    // Что вообще держится: расходимся от земли.
    std::unordered_set<std::int32_t> held;
    for (const auto id : group)
        if (parts_.at(id).p.grounded) {
            held.insert(id);
            q.push_back(id);
        }
    auto stands = [&](const Node& n) {
        float lo = 1e9F, hi = -1e9F, joint = 0;
        for (const Link& l : n.links) {
            if (!held.contains(l.to) || (n.p.roof && parts_.at(l.to).p.roof))
                continue;
            if (l.under) {
                lo = std::min(lo, l.lo);
                hi = std::max(hi, l.hi);
                joint += l.gain * 0.5F;
            } else
                joint += l.gain;
        }
        const float w = n.p.mass + n.p.extra;
        if (n.p.roof)
            joint *= 0.12F; // солома и дранка просто лежат
        if (lo > hi)
            return joint >= w;
        if (lo <= 0.06F && hi >= -0.06F)
            return true; // центр тяжести над опорой
        const float over = lo > 0 ? lo : -hi;
        return joint >= w * (0.6F + over * 1.5F);
    };
    while (!q.empty()) {
        const auto c = q.front();
        q.pop_front();
        for (const Link& l : parts_.at(c).links)
            if (!held.contains(l.to) && stands(parts_.at(l.to))) {
                held.insert(l.to);
                q.push_back(l.to);
            }
    }
    {
        std::vector<std::int32_t> up(held.begin(), held.end());
        std::sort(up.begin(), up.end());
        std::vector<std::int32_t> tip;
        topple(up, tip);
        for (const auto id : tip)
            held.erase(id);
    }
    std::vector<std::pair<float, std::int32_t>> order;
    for (const auto id : group) {
        if (held.contains(id))
            order.emplace_back(-parts_.at(id).p.pos.y, id);
        else
            v.fall.push_back(id);
    }
    std::sort(order.begin(), order.end());
    std::unordered_map<std::int32_t, float> load;
    for (const auto& [ky, id] : order) {
        const Node& n = parts_.at(id);
        const float top = load[id], all = top + n.p.mass + n.p.extra;
        float worst = top / n.p.crush;
        if (n.p.pinned) {
            float cap = 0;
            for (const Link& l : n.links)
                if (held.contains(l.to) && !parts_.at(l.to).p.pinned)
                    cap += l.gain;
            if (cap >= n.p.mass + n.p.extra) {
                for (const Link& l : n.links)
                    if (held.contains(l.to) && !parts_.at(l.to).p.pinned &&
                        parts_.at(l.to).p.pos.y <= n.p.pos.y + 0.01F)
                        load[l.to] += (n.p.mass + n.p.extra) * l.gain / cap;
                continue;
            }
        }
        std::vector<std::pair<float, float>> spans;
        float wsum = 0;
        for (const Link& l : n.links)
            if (l.under && held.contains(l.to)) {
                spans.emplace_back(l.lo, l.hi);
                wsum += 1 / (0.25F + std::fabs(l.lo > 0 ? l.lo : l.hi < 0 ? l.hi : 0.0F));
            }
        const float hl = n.axis == 0 ? n.p.half.x : n.axis == 1 ? n.p.half.y : n.p.half.z;
        const bool flat = std::fabs(n.p.ax[n.axis].y) < 0.6F;
        if (!spans.empty()) {
            // Опора короче - давит сильнее: подрубленная стена держится, пока под ней хватает
            // брёвен.
            float len = 0;
            for (const Link& l : n.links)
                if (l.under && held.contains(l.to))
                    len += std::max(0.25F, l.hi - l.lo);
            if (flat && !n.p.grounded)
                worst = std::max(worst, all / (n.p.press * len));
            std::sort(spans.begin(), spans.end());
            float gap = std::max(0.0F, spans.front().first + hl) * 2, end = spans.front().second;
            for (const auto& s : spans) {
                gap = std::max(gap, s.first - end);
                end = std::max(end, s.second);
            }
            gap = std::max(gap, (hl - end) * 2);
            if (flat && !n.p.grounded)
                worst = std::max(worst, (n.p.mass * 0.5F + top + n.p.extra) * gap / n.p.bend);
            for (const Link& l : n.links)
                if (l.under && held.contains(l.to))
                    load[l.to] += all *
                                  (1 / (0.25F + std::fabs(l.lo > 0   ? l.lo
                                                          : l.hi < 0 ? l.hi
                                                                     : 0.0F))) /
                                  wsum;
        } else if (!n.p.grounded) {
            float cap = 0;
            for (const Link& l : n.links)
                if (held.contains(l.to))
                    cap += l.gain;
            worst = std::max(worst, all / std::max(cap, 0.01F));
            for (const Link& l : n.links)
                if (held.contains(l.to) && l.gain > 0 &&
                    parts_.at(l.to).p.pos.y <= n.p.pos.y + 0.01F)
                    load[l.to] += all * l.gain / cap;
        }
        if (worst > 1)
            v.crack.push_back(id);
        else if (worst > 0.6F)
            v.stress.emplace_back(id, worst);
    }
    return v;
}

} // namespace builto
