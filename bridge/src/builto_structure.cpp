#include "builto_structure.hpp"

#include <algorithm>
#include <ctime>

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/error_macros.hpp>

using namespace godot;

namespace builto::bridge {
namespace {

Part make(const Transform3D& xf, Vector3 size) {
    Part p;
    p.pos = {xf.origin.x, xf.origin.y, xf.origin.z};
    for (int i = 0; i < 3; ++i) {
        const Vector3 a = xf.basis.get_column(i).normalized();
        p.ax[i] = {a.x, a.y, a.z};
    }
    p.half = {size.x * 0.5F, size.y * 0.5F, size.z * 0.5F};
    return p;
}
PackedInt32Array ints(const std::vector<std::int32_t>& v) {
    PackedInt32Array out;
    for (const auto i : v)
        out.push_back(i);
    return out;
}
Dictionary told(const Verdict& v) {
    Dictionary d;
    d["fall"] = ints(v.fall);
    d["crack"] = ints(v.crack);
    Dictionary st;
    for (const auto& [id, s] : v.stress)
        st[id] = s;
    d["stress"] = st;
    return d;
}

} // namespace

void BuiltoStructure::home() const {
#ifdef DEBUG_ENABLED
    if (std::this_thread::get_id() != home_)
        ERR_PRINT("прочность построек тронул чужой поток");
#endif
}
void BuiltoStructure::add(int id, const Transform3D& xf, Vector3 size, Vector4 props, bool grounded,
                          double press, bool roof, bool pinned) {
    home();
    Part p = make(xf, size);
    p.mass = props.x;
    p.bend = props.y;
    p.crush = props.z;
    p.joint = props.w;
    p.press = static_cast<float>(press);
    p.grounded = grounded;
    p.roof = roof;
    p.pinned = pinned;
    s_.add(id, p);
    note({What::add, id, p, 0, {}});
}
void BuiltoStructure::add_many(const PackedInt32Array& ids, const PackedFloat32Array& rows,
                               const PackedByteArray& flags) {
    home();
    constexpr int64_t row = 20;
    ERR_FAIL_COND(rows.size() != ids.size() * row || flags.size() != ids.size());
    for (int64_t i = 0; i < ids.size(); ++i) {
        const float* f = rows.ptr() + i * row;
        Part p = make(Transform3D(Basis(Vector3(f[0], f[1], f[2]), Vector3(f[3], f[4], f[5]),
                                        Vector3(f[6], f[7], f[8])),
                                  Vector3(f[9], f[10], f[11])),
                      Vector3(f[12], f[13], f[14]));
        p.mass = f[15];
        p.bend = f[16];
        p.crush = f[17];
        p.joint = f[18];
        p.press = f[19];
        const std::uint8_t g = flags[i];
        p.grounded = (g & 1U) != 0;
        p.roof = (g & 2U) != 0;
        p.pinned = (g & 4U) != 0;
        p.loose = static_cast<std::uint8_t>(g >> 3U);
        s_.add(ids[i], p);
        note({What::add, ids[i], p, 0, {}});
    }
}
void BuiltoStructure::join(const Ref<BuiltoStructure>& other, const PackedInt32Array& ids) {
    lay(other, ids);
    while (!s_.knit(1000)) {
    }
}
void BuiltoStructure::lay(const Ref<BuiltoStructure>& other, const PackedInt32Array& ids) {
    home();
    ERR_FAIL_COND(other.is_null() || other.ptr() == this);
    if (twinned_) {
        Note n{What::join, 0, {}, 0, other->s_.list()};
        std::erase_if(n.many, [&](const auto& q) { return ids[q.first] < 0; });
        for (auto& q : n.many)
            q.first = ids[q.first];
        note(std::move(n));
    }
    s_.lay(std::move(other->s_), {ids.ptr(), ids.ptr() + ids.size()});
}
void BuiltoStructure::twin() {
    home();
    if (twinned_)
        return;
    twinned_ = true;
    note({What::join, 0, {}, 0, s_.list()});
}
int BuiltoStructure::behind() {
    const std::lock_guard lock(notes_lock_);
    return static_cast<int>(notes_.size());
}
Dictionary BuiltoStructure::solve_aside(const PackedInt32Array& seeds) {
    const std::lock_guard work(twin_lock_);
    std::vector<Note> list;
    {
        const std::lock_guard lock(notes_lock_);
        list.swap(notes_);
    }
    for (Note& n : list) {
        switch (n.what) {
        case What::add:
            twin_.add(n.id, n.part);
            break;
        case What::join: {
            Structure one;
            std::vector<std::int32_t> ids;
            for (const auto& [id, p] : n.many) {
                one.add(static_cast<std::int32_t>(ids.size()), p);
                ids.push_back(id);
            }
            twin_.join(std::move(one), ids);
            break;
        }
        case What::remove:
            twin_.remove(n.id);
            break;
        case What::grounded:
            twin_.set_grounded(n.id, n.v > 0.5F);
            break;
        case What::extra:
            twin_.set_extra(n.id, n.v);
            break;
        case What::loose:
            twin_.set_loose(n.id, static_cast<std::uint8_t>(n.v));
            break;
        case What::clear:
            twin_.clear();
            break;
        }
    }
    return told(twin_.solve({seeds.ptr(), seeds.ptr() + seeds.size()}));
}
PackedInt32Array BuiltoStructure::neighbors(int id) const {
    home();
    return ints(s_.neighbors(id));
}
PackedInt32Array BuiltoStructure::cluster(int id, int limit) const {
    home();
    return ints(s_.cluster(id, static_cast<std::size_t>(limit)));
}
PackedInt32Array BuiltoStructure::near(Vector3 p, double r) const {
    home();
    return ints(s_.near({p.x, p.y, p.z}, static_cast<float>(r)));
}
Dictionary BuiltoStructure::solve(const PackedInt32Array& seeds) const {
    home();
    return told(s_.solve({seeds.ptr(), seeds.ptr() + seeds.size()}));
}
Dictionary BuiltoStructure::solve_near(const PackedInt32Array& seeds, int most) const {
    home();
    return told(s_.solve({seeds.ptr(), seeds.ptr() + seeds.size()},
                         static_cast<std::size_t>(std::max(most, 1))));
}
PackedFloat32Array BuiltoStructure::scan_hull(const TypedArray<Transform3D>& xf,
                                              const PackedVector3Array& sizes, double cell) {
    std::vector<Part> parts;
    for (int64_t i = 0; i < xf.size(); ++i)
        parts.push_back(make(xf[i], sizes[i]));
    PackedFloat32Array out;
    for (const HullColumn& c : builto::scan_hull(parts, static_cast<float>(cell)).columns) {
        out.push_back(c.x);
        out.push_back(c.z);
        out.push_back(c.floor);
        out.push_back(c.spill);
        out.push_back(c.area);
    }
    return out;
}

std::int64_t BuiltoStructure::cpu_time() {
#ifdef CLOCK_THREAD_CPUTIME_ID
    timespec t{};
    clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t);
    return static_cast<std::int64_t>(t.tv_sec) * 1000000 + t.tv_nsec / 1000;
#else
    return 0;
#endif
}

void BuiltoStructure::_bind_methods() {
    ClassDB::bind_static_method("BuiltoStructure", D_METHOD("cpu_time"),
                                &BuiltoStructure::cpu_time);
    ClassDB::bind_method(
        D_METHOD("add", "id", "xf", "size", "props", "grounded", "press", "roof", "pinned"),
        &BuiltoStructure::add);
    ClassDB::bind_method(D_METHOD("add_many", "ids", "rows", "flags"), &BuiltoStructure::add_many);
    ClassDB::bind_method(D_METHOD("join", "other", "ids"), &BuiltoStructure::join);
    ClassDB::bind_method(D_METHOD("lay", "other", "ids"), &BuiltoStructure::lay);
    ClassDB::bind_method(D_METHOD("knit", "most"), &BuiltoStructure::knit);
    ClassDB::bind_method(D_METHOD("twin"), &BuiltoStructure::twin);
    ClassDB::bind_method(D_METHOD("behind"), &BuiltoStructure::behind);
    ClassDB::bind_method(D_METHOD("solve_aside", "seeds"), &BuiltoStructure::solve_aside);
    ClassDB::bind_method(D_METHOD("solve_near", "seeds", "most"), &BuiltoStructure::solve_near);
    ClassDB::bind_method(D_METHOD("ground_all", "ids"), &BuiltoStructure::ground_all);
    ClassDB::bind_method(D_METHOD("remove", "id"), &BuiltoStructure::remove);
    ClassDB::bind_method(D_METHOD("set_grounded", "id", "v"), &BuiltoStructure::set_grounded);
    ClassDB::bind_method(D_METHOD("set_extra", "id", "v"), &BuiltoStructure::set_extra);
    ClassDB::bind_method(D_METHOD("set_loose", "id", "v"), &BuiltoStructure::set_loose);
    ClassDB::bind_method(D_METHOD("neighbors", "id"), &BuiltoStructure::neighbors);
    ClassDB::bind_method(D_METHOD("cluster", "id", "limit"), &BuiltoStructure::cluster);
    ClassDB::bind_method(D_METHOD("near", "p", "r"), &BuiltoStructure::near);
    ClassDB::bind_method(D_METHOD("solve", "seeds"), &BuiltoStructure::solve);
    ClassDB::bind_method(D_METHOD("clear"), &BuiltoStructure::clear);
    ClassDB::bind_static_method("BuiltoStructure", D_METHOD("scan_hull", "xf", "sizes", "cell"),
                                &BuiltoStructure::scan_hull);
}

} // namespace builto::bridge
