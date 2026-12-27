#include "builto_structure.hpp"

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
    const Verdict v = s_.solve({seeds.ptr(), seeds.ptr() + seeds.size()});
    Dictionary d;
    d["fall"] = ints(v.fall);
    d["crack"] = ints(v.crack);
    Dictionary st;
    for (const auto& [id, s] : v.stress)
        st[id] = s;
    d["stress"] = st;
    return d;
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
