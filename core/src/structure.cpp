#include "builto/structure.hpp"

#include <algorithm>
#include <cmath>
#include <deque>
#include <functional>
#include <queue>
#include <unordered_set>

namespace builto {
namespace {

/// Какую долю изгиба цельной детали несёт стык, сбитый гвоздями или клиньями.
constexpr float SPLICE = 1.0F / 3.0F;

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

std::size_t Structure::row(float r) {
    std::size_t k = 0;
    for (float half = 1.0F; r > half && k + 1 < kRows; half *= 2)
        ++k;
    return k;
}

ChunkKey Structure::bucket(Vec3 p, std::size_t row) {
    const float cell = static_cast<float>(2U << row);
    return {static_cast<std::int32_t>(std::floor(p.x / cell)),
            static_cast<std::int32_t>(std::floor(p.y / cell)),
            static_cast<std::int32_t>(std::floor(p.z / cell))};
}

void Structure::place(const Node& n) {
    const float r = radius(n.p);
    const std::size_t k = row(r);
    grid_[k][bucket(n.p.pos, k)].push_back({n.id, r, n.p.pos});
}

std::vector<std::int32_t> Structure::near(Vec3 p, float r) const {
    std::vector<std::int32_t> out;
    for (std::size_t k = 0; k < kRows; ++k) {
        const Row& grid = grid_[k];
        if (grid.empty())
            continue;
        const float w = r + static_cast<float>(1U << k);
        const auto look = [&](const std::vector<Spot>& cell) {
            for (const Spot& q : cell) {
                const Vec3 d = sub(q.pos, p);
                const float far = r + q.r;
                if (dot(d, d) < far * far)
                    out.push_back(q.id);
            }
        };
        const ChunkKey a = bucket({p.x - w, p.y - w, p.z - w}, k),
                       b = bucket({p.x + w, p.y + w, p.z + w}, k);
        const auto wide = [](std::int32_t lo, std::int32_t hi) {
            return static_cast<std::size_t>(hi) - static_cast<std::size_t>(lo) + 1;
        };
        if (wide(a.x, b.x) * wide(a.y, b.y) * wide(a.z, b.z) > grid.size()) {
            for (const auto& [key, cell] : grid) // клеток меньше, чем мест, где их искать
                if (key.x >= a.x && key.x <= b.x && key.y >= a.y && key.y <= b.y && key.z >= a.z &&
                    key.z <= b.z)
                    look(cell);
            continue;
        }
        for (std::int32_t x = a.x; x <= b.x; ++x)
            for (std::int32_t y = a.y; y <= b.y; ++y)
                for (std::int32_t z = a.z; z <= b.z; ++z)
                    if (const auto it = grid.find({x, y, z}); it != grid.end())
                        look(it->second);
    }
    return out;
}

/// Как me касается it: лежит на нём или стоит сбоку и на каком отрезке.
Structure::Link Structure::link(const Node& me, const Node& it) {
    const Vec3 up{0, 1, 0};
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
    // Брус вдоль бруса. Стена и настил шире: на них лежат, а не катаются.
    const auto thick = [](const Node& q) {
        return q.axis == 0   ? std::max(q.p.half.y, q.p.half.z)
               : q.axis == 1 ? std::max(q.p.half.x, q.p.half.z)
                             : std::max(q.p.half.x, q.p.half.y);
    };
    const bool along = std::fabs(dot(ax, it.p.ax[it.axis])) > 0.92F && thick(it) < thick(me) * 2.2F;
    return Link{
        it.id, under, std::max(-hl, c - w), std::min(hl, c + w), std::min(me.p.joint, it.p.joint),
        &it,   along, d.y > 0.35F * ey};
}

void Structure::add(std::int32_t id, const Part& p) {
    remove(id);
    const int axis = p.half.x >= p.half.y && p.half.x >= p.half.z ? 0
                     : p.half.y >= p.half.z                       ? 1
                                                                  : 2;
    Node& n = parts_.emplace(id, Node{p, axis, {}, id}).first->second;
    for (const auto oid : near(p.pos, radius(p) + 0.1F)) {
        Node& o = parts_.at(oid);
        if (!touch_boxes(p, o.p, 0.045F))
            continue;
        n.links.push_back(link(n, o));
        o.links.push_back(link(o, n));
    }
    place(n);
}

void Structure::lay(Structure&& other, const std::vector<std::int32_t>& ids) {
    // Таблица деталей растёт вдвое и при этом перекладывается вся: в городе на это уходил целый
    // кадр. Место берём сразу.
    constexpr std::size_t MANY = 1U << 18U;
    if (parts_.bucket_count() < MANY)
        parts_.reserve(MANY);
    for (std::size_t i = 0; i < ids.size(); ++i) {
        if (ids[i] < 0)
            other.remove(static_cast<std::int32_t>(i));
        else
            remove(ids[i]);
    }
    for (auto& [key, n] : other.parts_) {
        n.id = ids.at(static_cast<std::size_t>(key));
        for (Link& l : n.links)
            l.to = ids.at(static_cast<std::size_t>(l.to));
    }
    while (!other.parts_.empty()) {
        // Узел переезжает, не меняя места в памяти: связи смотрят прямо на него.
        auto h = other.parts_.extract(other.parts_.begin());
        const Node& n = h.mapped();
        n.mark = 0;
        place(n);
        fresh_.push_back(n.id);
        h.key() = n.id;
        parts_.insert(std::move(h));
    }
    other.clear();
}

bool Structure::knit(std::size_t most) {
    // Внутри куска все связи уже есть. Остались те, кто стоял здесь раньше и его касается.
    for (; most > 0 && !fresh_.empty(); --most) {
        const auto it = parts_.find(fresh_.back());
        fresh_.pop_back();
        if (it == parts_.end())
            continue; // убрали, пока ждала
        Node& n = it->second;
        for (const auto oid : near(n.p.pos, radius(n.p) + 0.1F)) {
            if (oid == n.id || std::any_of(n.links.begin(), n.links.end(),
                                           [&](const Link& l) { return l.to == oid; }))
                continue;
            Node& o = parts_.at(oid);
            if (!touch_boxes(n.p, o.p, 0.045F))
                continue;
            n.links.push_back(link(n, o));
            o.links.push_back(link(o, n));
        }
    }
    return fresh_.empty();
}

void Structure::join(Structure&& other, const std::vector<std::int32_t>& ids) {
    lay(std::move(other), ids);
    knit(fresh_.size());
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
    const std::size_t k = row(radius(it->second.p));
    const auto cell = grid_[k].find(bucket(it->second.p.pos, k));
    if (cell != grid_[k].end()) {
        std::erase_if(cell->second, [&](const Spot& q) { return q.id == id; });
        if (cell->second.empty())
            grid_[k].erase(cell);
    }
    parts_.erase(it);
}
void Structure::clear() {
    parts_.clear();
    for (Row& g : grid_)
        g.clear();
    fresh_.clear();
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
void Structure::set_loose(std::int32_t id, std::uint8_t v) {
    const auto it = parts_.find(id);
    if (it != parts_.end())
        it->second.p.loose = v;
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
/// Крыша на одном бревне по отдельным связям держится, а вся вместе - нет. Упавшее вычёркиваем из
/// held.
void Structure::topple(const std::vector<const Node*>& group, std::vector<char>& held) const {
    std::vector<std::pair<float, std::int32_t>> tall;
    for (std::size_t i = 0; i < group.size(); ++i)
        if (held[i])
            tall.emplace_back(group[i]->p.pos.y, static_cast<std::int32_t>(i));
    if (tall.size() < 3)
        return;
    std::sort(tall.begin(), tall.end(), [&](const auto& a, const auto& b) {
        return a.first != b.first ? a.first < b.first : group[a.second]->id < group[b.second]->id;
    });
    std::vector<float> levels;
    for (const auto& [y, i] : tall)
        if (levels.empty() || y - levels.back() > 0.12F)
            levels.push_back(y);
    if (levels.size() > 60)
        return;
    std::vector<std::int32_t> seen(group.size(), -1);
    std::vector<std::int32_t> body;
    std::vector<Flat> feet;
    for (std::int32_t k = 0; k + 1 < static_cast<std::int32_t>(levels.size()); ++k) {
        const float at = (levels[k] + levels[k + 1]) * 0.5F;
        for (auto t = tall.rbegin(); t != tall.rend() && t->first > at; ++t) {
            if (!held[t->second] || seen[t->second] == k)
                continue;
            seen[t->second] = k;
            body.assign(1, t->second);
            feet.clear();
            float m = 0, mx = 0, mz = 0, joint = 0;
            for (std::size_t j = 0; j < body.size(); ++j) {
                const Node& n = *group[body[j]];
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
                    const Node& o = *l.node;
                    if (o.mark != round_ || !held[o.slot])
                        continue;
                    if (o.p.pos.y > at) {
                        if (seen[o.slot] != k) {
                            seen[o.slot] = k;
                            body.push_back(o.slot);
                        }
                        continue;
                    }
                    foot(std::clamp(l.lo, -hl, hl));
                    foot(std::clamp(l.hi, -hl, hl));
                    joint += l.gain;
                }
            }
            if (feet.empty() || m <= 0)
                continue;
            // До оболочки опор не дальше, чем до любой из них: чаще всего этого уже довольно.
            const Flat c{mx / m, mz / m};
            const float spare = 0.14F + joint / m;
            if (std::any_of(feet.begin(), feet.end(), [&](Flat q) {
                    return (q.x - c.x) * (q.x - c.x) + (q.z - c.z) * (q.z - c.z) <= spare * spare;
                }))
                continue;
            if (outside(feet, c) > spare)
                for (const auto i : body)
                    held[i] = 0;
        }
    }
}

std::vector<float> Structure::overhang(const std::vector<const Node*>& group,
                                       const std::vector<char>& held, std::size_t whole) const {
    constexpr float FAR = 1e9F;
    std::vector<float> d(group.size(), FAR);
    const auto in = [&](const Link& l) {
        return l.node->mark == round_ && held[l.node->slot] != 0;
    };
    // Стоит то, под чем до самой земли есть опора.
    std::vector<std::int32_t> line;
    for (std::size_t i = 0; i < group.size(); ++i)
        if (held[i] != 0 && (group[i]->p.grounded || i >= whole)) {
            d[i] = 0;
            line.push_back(static_cast<std::int32_t>(i));
        }
    for (std::size_t k = 0; k < line.size(); ++k)
        for (const Link& l : group[line[k]]->links) {
            if (!in(l) || d[l.node->slot] == 0)
                continue;
            const auto& up = l.node->links;
            if (std::any_of(up.begin(), up.end(), [&](const Link& q) {
                    return q.under && in(q) && d[q.node->slot] == 0;
                })) {
                d[l.node->slot] = 0;
                line.push_back(l.node->slot);
            }
        }
    if (line.size() == group.size())
        return d;
    // Прочее держится за соседей: от опоры идём по ним наружу, ближнее первым.
    const auto arm = [](const Link& l) { return l.lo > 0 ? l.lo : l.hi < 0 ? -l.hi : 0.0F; };
    std::vector<char> alone(group.size(), 0); // держится прямо за того, кто стоит
    using Step = std::pair<float, std::int32_t>;
    std::priority_queue<Step, std::vector<Step>, std::greater<>> next;
    const auto reach_to = [&](const Node& n, const Link& l) {
        // l - связь n с тем, за кого она держится: до касания вдоль себя и на свою ширину поперёк.
        const Node& o = *l.node;
        const Vec3 ax = n.p.ax[n.axis];
        const Vec3 by = sub(o.p.pos, n.p.pos);
        const float along = dot(by, ax);
        Vec3 side{by.x - ax.x * along, 0, by.z - ax.z * along};
        const float wide = std::sqrt(dot(side, side));
        if (wide > 1e-3F)
            side = {side.x / wide, 0, side.z / wide};
        const float across = std::min(wide, 2 * reach(n.p, side));
        const float flat = std::sqrt(ax.x * ax.x + ax.z * ax.z);
        return std::hypot(arm(l) * flat, across);
    };
    const auto relax = [&](std::int32_t from) {
        const Node& o = *group[from];
        for (const Link& l : o.links) {
            if (!in(l) || d[l.node->slot] == 0)
                continue;
            const Node& n = *l.node;
            const auto back = std::find_if(n.links.begin(), n.links.end(),
                                           [&](const Link& q) { return q.node == &o; });
            if (back == n.links.end())
                continue;
            const float to =
                std::max(1e-3F, d[from] + (d[from] > 0 ? arm(l) : 0.0F) + reach_to(n, *back));
            if (to >= d[n.slot])
                continue;
            d[n.slot] = to;
            alone[n.slot] = d[from] == 0 ? 1 : 0;
            next.emplace(to, n.slot);
        }
    };
    for (const auto i : line)
        relax(i);
    while (!next.empty()) {
        const auto [far, i] = next.top();
        next.pop();
        if (far == d[i])
            relax(i);
    }
    for (std::size_t i = 0; i < group.size(); ++i)
        if (alone[i] != 0)
            d[i] = -d[i];
    return d;
}

std::vector<std::pair<std::int32_t, Part>> Structure::list() const {
    std::vector<std::pair<std::int32_t, Part>> out;
    out.reserve(parts_.size());
    for (const auto& [id, n] : parts_)
        out.emplace_back(id, n.p);
    return out;
}

Verdict Structure::solve(const std::vector<std::int32_t>& seeds, std::size_t most) const {
    Verdict v;
    ++round_;
    std::vector<const Node*> group;
    auto take = [&](const Node& n) {
        if (n.mark == round_)
            return;
        n.mark = round_;
        n.slot = static_cast<std::int32_t>(group.size());
        group.push_back(&n);
    };
    for (const auto s : seeds)
        if (const auto it = parts_.find(s); it != parts_.end())
            take(it->second);
    std::size_t whole = 0; // у скольких деталей в расчёте все соседи
    for (; whole < group.size() && group.size() < most; ++whole)
        for (const Link& l : group[whole]->links)
            take(*l.node);
    // Что вообще держится: расходимся от земли. Край слишком большой постройки считаем опорой: что
    // под ним, мы не смотрели.
    std::vector<char> held(group.size(), 0);
    std::vector<std::int32_t> line;
    for (std::size_t i = 0; i < group.size(); ++i)
        if (group[i]->p.grounded || i >= whole) {
            held[i] = 1;
            line.push_back(static_cast<std::int32_t>(i));
        }
    auto has = [&](const Link& l) { return l.node->mark == round_ && held[l.node->slot]; };
    auto stands = [&](const Node& n) {
        float lo = 1e9F, hi = -1e9F, joint = 0;
        float left = 1e9F, right = -1e9F; // за что держится сбоку и сверху
        for (const Link& l : n.links) {
            if (!has(l) || (n.p.roof && l.node->p.roof))
                continue;
            if (l.along && (n.p.loose & STUB) != 0)
                continue;
            if (l.under && (n.p.loose & HEEL) != 0)
                return true;
            if (l.under) {
                lo = std::min(lo, l.lo);
                hi = std::max(hi, l.hi);
                joint += l.gain * 0.5F;
                continue;
            }
            const float hold = !l.along || (n.p.loose & LAID) == 0 ? 1.0F : l.over ? 0.0F : 0.25F;
            if (hold <= 0)
                continue;
            joint += l.gain * hold;
            left = std::min(left, l.lo);
            right = std::max(right, l.hi);
        }
        const float w = n.p.mass + n.p.extra;
        if ((n.p.loose & (SEVERED | BOARD)) != 0)
            joint = std::min(joint,
                             n.p.joint); // сколько бы соседей ни касалось конца, зажат он один раз
        if (n.p.roof)
            joint *= 0.12F; // солома и дранка просто лежат
        if (lo > hi) {
            if ((n.p.loose & SEVERED) == 0 || left > right)
                return joint >= w;
            const float arm = left > 0 ? left : right < 0 ? -right : 0;
            return joint >= w * (arm > 0.06F ? 0.6F + arm * 1.5F : 1.0F);
        }
        if (lo <= 0.06F && hi >= -0.06F)
            return true; // центр тяжести над опорой
        const float over = lo > 0 ? lo : -hi;
        return joint >= w * (0.6F + over * 1.5F);
    };
    for (std::size_t k = 0; k < line.size(); ++k)
        for (const Link& l : group[line[k]]->links)
            if (l.node->mark == round_ && !held[l.node->slot] && stands(*l.node)) {
                held[l.node->slot] = 1;
                line.push_back(l.node->slot);
            }
    if (whole == group.size())
        topple(group, held);
    std::vector<std::int32_t> order;
    for (std::size_t i = 0; i < group.size(); ++i) {
        if (held[i])
            order.push_back(static_cast<std::int32_t>(i));
        else
            v.fall.push_back(group[i]->id);
    }
    std::sort(order.begin(), order.end(), [&](std::int32_t a, std::int32_t b) {
        const Node &p = *group[a], &q = *group[b];
        return p.p.pos.y != q.p.pos.y ? p.p.pos.y > q.p.pos.y : p.id < q.id;
    });
    std::vector<float> load(group.size(), 0.0F);
    const std::vector<float> out = overhang(group, held, whole);
    std::vector<std::pair<float, float>> spans;
    for (const auto i : order) {
        const Node& n = *group[i];
        const float top = load[i], all = top + n.p.mass + n.p.extra;
        float worst = top / n.p.crush;
        if (n.p.pinned) {
            float cap = 0;
            for (const Link& l : n.links)
                if (has(l) && !l.node->p.pinned)
                    cap += l.gain;
            if (cap >= n.p.mass + n.p.extra) {
                for (const Link& l : n.links)
                    if (has(l) && !l.node->p.pinned && l.node->p.pos.y <= n.p.pos.y + 0.01F)
                        load[l.node->slot] += (n.p.mass + n.p.extra) * l.gain / cap;
                continue;
            }
        }
        spans.clear();
        float wsum = 0;
        // Стена стоит на нижней стене, а не на досках, что касаются её края. Дверь и перила - и на
        // них.
        const bool firm =
            all > 120 && std::any_of(n.links.begin(), n.links.end(), [&](const Link& l) {
                return l.under && (l.node->p.loose & BOARD) == 0 && has(l);
            });
        auto bears = [&](const Link& l) {
            return l.under && has(l) && !(firm && (l.node->p.loose & BOARD) != 0);
        };
        for (const Link& l : n.links)
            if (l.under && has(l)) {
                spans.emplace_back(l.lo, l.hi);
                if (!bears(l))
                    continue;
                wsum += 1 / (0.25F + std::fabs(l.lo > 0 ? l.lo : l.hi < 0 ? l.hi : 0.0F));
            }
        const float hl = n.axis == 0 ? n.p.half.x : n.axis == 1 ? n.p.half.y : n.p.half.z;
        const bool flat = std::fabs(n.p.ax[n.axis].y) < 0.6F;
        if (!spans.empty()) {
            // Опора короче - давит сильнее: подрубленная стена держится, пока под ней хватает
            // брёвен.
            float len = 0;
            for (const Link& l : n.links)
                if (l.under && has(l))
                    len += std::max(0.25F, l.hi - l.lo);
            if (flat && !n.p.grounded)
                worst = std::max(worst, all / (n.p.press * len));
            // Балка врублена торцом в поперечину: на изгиб это такая же опора, как стена под ней.
            for (const Link& l : n.links)
                if (!l.under && !l.over && !l.along && l.gain >= all * 0.5F && has(l))
                    spans.emplace_back(l.lo, l.hi);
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
                if (bears(l))
                    load[l.node->slot] += all *
                                          (1 / (0.25F + std::fabs(l.lo > 0   ? l.lo
                                                                  : l.hi < 0 ? l.hi
                                                                             : 0.0F))) /
                                          wsum;
        } else if (!n.p.grounded) {
            float cap = 0;
            for (const Link& l : n.links)
                if (has(l))
                    cap += l.gain;
            worst = std::max(worst, all / std::max(cap, 0.01F));
            for (const Link& l : n.links)
                if (has(l) && l.gain > 0 && l.node->p.pos.y <= n.p.pos.y + 0.01F)
                    load[l.node->slot] += all * l.gain / cap;
        }
        // Без опоры под собой деталь - кусок общего пролёта: чем дальше до опоры, тем сильнее гнёт.
        // Сбитое из кусков на изгиб слабее цельного бруса. Считают свой вес и то, что положили сверху:
        // вес соседей по пролёту уже в его длине.
        if (out[i] != 0 && flat && !n.p.roof) {
            const float gap = 2 * std::fabs(out[i]);
            const float bend = n.p.bend * (out[i] > 0 ? SPLICE : 1.0F);
            worst = std::max(worst, (n.p.mass + n.p.extra) * 0.5F * gap * gap /
                                        (std::max(2 * hl, 0.1F) * bend));
        }
        if (static_cast<std::size_t>(i) >= whole)
            continue;
        if (worst > 1)
            v.crack.push_back(n.id);
        else if (worst > 0.6F)
            v.stress.emplace_back(n.id, worst);
    }
    return v;
}

} // namespace builto
